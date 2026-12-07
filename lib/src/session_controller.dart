import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' show ClientException;
import 'package:uuid/uuid.dart';

import 'bridge_client.dart';
import 'models.dart';
import 'services/ag_ui_session_events.dart';

enum SessionConnectionState { disconnected, connecting, connected, recovering }

class SessionDeliveryUnconfirmed implements Exception {
  const SessionDeliveryUnconfirmed(this.cause);
  final Object cause;

  @override
  String toString() => cause.toString();
}

class PendingSessionCommand {
  const PendingSessionCommand(
      {required this.commandId,
      required this.turnId,
      required this.userMessageId,
      required this.content});
  final String commandId, turnId, userMessageId, content;
}

class SessionController extends ChangeNotifier {
  SessionController({required BridgeClient client, required this.sessionId})
      : _client = client;

  final BridgeClient _client;
  final String sessionId;
  DomainSessionState? _state;
  DomainSessionState? get state => _state;
  final Map<String, int> _turnIndexById = <String, int>{};
  SessionConnectionState connectionState = SessionConnectionState.disconnected;
  Object? error;
  final List<PendingSessionCommand> queuedCommands = [];
  StreamSubscription<Map<String, dynamic>>? _subscription;
  Timer? _reconnectTimer;
  Timer? _replyRecoveryNoticeTimer;
  bool _showReplyRecovery = false;
  final Set<Timer> _requestTimers = {};
  int _reconnectAttempt = 0;
  int _generation = 0;
  bool _disposed = false;
  bool _notificationScheduled = false;
  Future<void>? _recovery;
  DateTime? nextRecoveryAt;
  bool get showReplyRecovery => _showReplyRecovery && canRecover;
  bool get canRecover =>
      !_disposed &&
      error is! SessionAccessException &&
      error is! AgUiIncompatibleEvent;
  bool _loadingOlderTurns = false;
  bool _turnRecoveryInFlight = false;
  AgUiSessionEvents? _agUiEvents;
  String? _lastInvalidAgUiPosition;
  bool get loadingOlderTurns => _loadingOlderTurns;

  void _reindexTurns(List<DomainTurn> turns) {
    _turnIndexById
      ..clear()
      ..addEntries(
        turns.indexed.map((entry) => MapEntry(entry.$2.id, entry.$1)),
      );
  }

  Future<void> start() => _loadSnapshot(recovering: false);

  Future<void> _loadSnapshot({required bool recovering}) async {
    final generation = ++_generation;
    connectionState = recovering
        ? SessionConnectionState.recovering
        : SessionConnectionState.connecting;
    error = null;
    notifyListeners();
    try {
      final alreadyNegotiated = _state?.agUiCursor != null;
      var snapshot = alreadyNegotiated
          ? await _request(_client.getAgUiSessionState(sessionId))
          : await _request(_client.getDomainSessionState(sessionId));
      if (_disposed || generation != _generation) return;
      final usesAgUi = alreadyNegotiated || snapshot.hasDurableSessionEvents;
      if (!alreadyNegotiated && usesAgUi && snapshot.agUiCursor == null) {
        snapshot = await _request(_client.getAgUiSessionState(sessionId));
      }
      if (_disposed || generation != _generation) return;
      if (usesAgUi) {
        try {
          AgUiCursor.parse(snapshot.agUiCursor);
        } on FormatException catch (error) {
          throw AgUiIncompatibleEvent(error);
        }
      }
      _state = snapshot;
      _reindexTurns(snapshot.turns);
      _agUiEvents =
          snapshot.agUiCursor == null ? null : AgUiSessionEvents(snapshot);
      final acceptedTurnIds = snapshot.turns.map((turn) => turn.id).toSet();
      queuedCommands.removeWhere(
        (command) => acceptedTurnIds.contains(command.turnId),
      );
      connectionState = SessionConnectionState.connected;
      _clearReplyRecoveryNotice();
      notifyListeners();
      if (snapshot.agUiCursor case final cursor?) {
        _subscribeAgUi(generation, cursor);
      } else {
        _subscribe(generation, snapshot.cursor);
      }
    } catch (value) {
      if (_disposed || generation != _generation) return;
      error = value;
      _scheduleRecovery(generation);
    }
  }

  Future<void> recover() {
    if (_disposed) return Future.value();
    if (_recovery case final active?) return active;
    final completion = Completer<void>();
    _recovery = completion.future;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    nextRecoveryAt = null;
    final subscription = _subscription;
    _subscription = null;
    // A stopped stream may remain idle while cancellation propagates.
    unawaited(subscription?.cancel());
    unawaited(_loadSnapshot(recovering: true).whenComplete(() {
      _recovery = null;
      completion.complete();
    }));
    return completion.future;
  }

  Future<T> _request<T>(
    Future<T> request, {
    Duration timeout = const Duration(seconds: 35),
  }) {
    final completer = Completer<T>();
    late final Timer timer;
    timer = Timer(timeout, () {
      _requestTimers.remove(timer);
      completer.completeError(TimeoutException('Session request timed out'));
    });
    _requestTimers.add(timer);
    unawaited(request.then<void>((value) {
      timer.cancel();
      _requestTimers.remove(timer);
      if (!completer.isCompleted) completer.complete(value);
    }, onError: (Object error, StackTrace stack) {
      timer.cancel();
      _requestTimers.remove(timer);
      if (!completer.isCompleted) completer.completeError(error, stack);
    }));
    return completer.future;
  }

  void _subscribe(int generation, int cursor) {
    _subscription?.cancel();
    _subscription =
        _client.subscribeToDomainSessionEvents(sessionId, after: cursor).listen(
      (event) {
        if (_disposed || generation != _generation) return;
        try {
          _applyEvent(event);
        } on Object catch (value) {
          error = value;
          _recoverMissingEvents();
        }
      },
      onError: (Object value) {
        if (_disposed || generation != _generation) return;
        error = value;
        _scheduleRecovery(generation);
      },
      onDone: () {
        if (!_disposed && generation == _generation) {
          _scheduleRecovery(generation);
        }
      },
      cancelOnError: true,
    );
  }

  void _subscribeAgUi(int generation, String cursor) {
    unawaited(_subscription?.cancel());
    _subscription = _client.subscribeToAgUiSessionEvents(
      sessionId,
      after: cursor,
      onConnected: () {
        if (_disposed || generation != _generation) return;
        _markConnectionHealthy();
        notifyListeners();
      },
    ).listen((frame) {
      if (_disposed || generation != _generation) return;
      try {
        final current = _state!;
        final next = _agUiEvents!.apply(current, frame);
        if (identical(current, next)) return;
        _state = next;
        _reindexTurns(next.turns);
        _lastInvalidAgUiPosition = null;
        queuedCommands.removeWhere(
            (command) => next.turns.any((turn) => turn.id == command.turnId));
        final wasShowingRecovery = showReplyRecovery;
        _markConnectionHealthy();
        if (wasShowingRecovery ||
            current.session != next.session ||
            current.turns != next.turns ||
            current.queued != next.queued) {
          _notifyCoalesced();
        }
      } on AgUiCursorGap {
        _retryAgUiStream(generation);
      } on Object catch (failure) {
        _recoverAgUiSnapshot(generation, failure);
      }
    }, onError: (Object failure) {
      if (_disposed || generation != _generation) return;
      if (failure is SessionCursorExpired || failure is FormatException) {
        _recoverAgUiSnapshot(generation, failure);
      } else {
        error = failure;
        _retryAgUiStream(generation);
      }
    }, onDone: () {
      if (!_disposed && generation == _generation) {
        _retryAgUiStream(
          generation,
          noticeDelay: const Duration(milliseconds: 2500),
        );
      }
    }, cancelOnError: true);
  }

  void _retryAgUiStream(
    int generation, {
    Duration noticeDelay = const Duration(seconds: 1),
  }) {
    if (_disposed || generation != _generation) return;
    unawaited(_subscription?.cancel());
    _subscription = null;
    _scheduleRecovery(++_generation,
        resumeEvents: true, noticeDelay: noticeDelay);
  }

  void _recoverAgUiSnapshot(int generation, Object failure) {
    final position = _state!.agUiCursor;
    if (_lastInvalidAgUiPosition == position) {
      error = AgUiIncompatibleEvent(failure);
      _retryAgUiStream(generation);
      return;
    }
    _lastInvalidAgUiPosition = position;
    _recoverMissingEvents();
  }

  void _recoverMissingEvents() {
    _scheduleReplyRecoveryNotice();
    unawaited(recover());
  }

  void _scheduleReplyRecoveryNotice({
    Duration delay = const Duration(seconds: 1),
  }) {
    if (_state?.session.activeTurnId == null ||
        _showReplyRecovery ||
        _replyRecoveryNoticeTimer != null) {
      return;
    }
    // Reconnect immediately and give short interruptions time to clear.
    _replyRecoveryNoticeTimer = Timer(delay, () {
      _replyRecoveryNoticeTimer = null;
      _showReplyRecovery = true;
      notifyListeners();
    });
  }

  void _clearReplyRecoveryNotice() {
    _replyRecoveryNoticeTimer?.cancel();
    _replyRecoveryNoticeTimer = null;
    _showReplyRecovery = false;
  }

  void _scheduleRecovery(
    int generation, {
    bool resumeEvents = false,
    Duration noticeDelay = const Duration(seconds: 1),
  }) {
    if (_disposed ||
        generation != _generation ||
        (_reconnectTimer?.isActive ?? false)) {
      return;
    }
    connectionState = SessionConnectionState.disconnected;
    if (!canRecover) {
      nextRecoveryAt = null;
      _clearReplyRecoveryNotice();
      notifyListeners();
      return;
    }
    _scheduleReplyRecoveryNotice(delay: noticeDelay);
    final exponent = _reconnectAttempt.clamp(0, 5);
    final delay = Duration(milliseconds: 250 * (1 << exponent));
    _reconnectAttempt += 1;
    nextRecoveryAt = DateTime.now().add(delay);
    _reconnectTimer = Timer(delay, () {
      if (_disposed || generation != _generation) return;
      if (resumeEvents && _state?.agUiCursor != null) {
        nextRecoveryAt = null;
        connectionState = SessionConnectionState.recovering;
        notifyListeners();
        _subscribeAgUi(generation, _state!.agUiCursor!);
      } else {
        unawaited(recover());
      }
    });
    notifyListeners();
  }

  void _applyEvent(Map<String, dynamic> event) {
    if (event['event_type'] == 'stream.reset_required') {
      _recoverMissingEvents();
      return;
    }
    final current = _state;
    final eventId = (event['event_id'] as num?)?.toInt();
    if (current == null || eventId == null) return;
    if (eventId <= current.cursor) return;
    final payload = event['payload'] as Map<String, dynamic>?;
    if (eventId != current.cursor + 1 && payload?['coalesced'] != true) {
      _recoverMissingEvents();
      return;
    }
    final turnJson = payload?['turn'] as Map<String, dynamic>?;
    final sessionJson = payload?['session'] as Map<String, dynamic>?;
    final queued = (payload?['queued'] as List<dynamic>?)
            ?.map((item) =>
                DomainQueuedTurn.fromJson(item as Map<String, dynamic>))
            .toList(growable: false) ??
        current.queued;
    if (sessionJson != null && turnJson == null) {
      _state = DomainSessionState(
        session: DomainSession.fromJson(sessionJson),
        turns: current.turns,
        cursor: eventId,
        hasMoreTurns: current.hasMoreTurns,
        nextBeforeSequence: current.nextBeforeSequence,
        supportsDurableSteering: current.supportsDurableSteering,
        supportsDurableCancellation: current.supportsDurableCancellation,
        supportsDurableApproval: current.supportsDurableApproval,
        supportsDurableAnswer: current.supportsDurableAnswer,
        supportsCodexFork: current.supportsCodexFork,
        queued: queued,
      );
      _markConnectionHealthy();
      _notifyCoalesced();
      return;
    }
    if (turnJson == null || sessionJson == null) {
      _recoverMissingEvents();
      return;
    }
    final incoming = DomainTurn.fromJson(turnJson);
    final turns = current.turns.toList(growable: true);
    final index = _turnIndexById[incoming.id] ?? -1;
    if (index >= 0) {
      if (turns[index].version <= incoming.version) turns[index] = incoming;
    } else {
      turns.add(incoming);
      turns.sort((left, right) => left.sequence.compareTo(right.sequence));
    }
    _reindexTurns(turns);
    _state = DomainSessionState(
      session: DomainSession.fromJson(sessionJson),
      turns: turns,
      cursor: eventId,
      hasMoreTurns: current.hasMoreTurns,
      nextBeforeSequence: current.nextBeforeSequence,
      supportsDurableSteering: current.supportsDurableSteering,
      supportsDurableCancellation: current.supportsDurableCancellation,
      supportsDurableApproval: current.supportsDurableApproval,
      supportsDurableAnswer: current.supportsDurableAnswer,
      supportsCodexFork: current.supportsCodexFork,
      queued: queued,
    );
    queuedCommands.removeWhere((command) => command.turnId == incoming.id);
    _markConnectionHealthy();
    _notifyCoalesced();
  }

  /// Applies frames synchronously but lets listeners observe a burst as one
  /// state revision, so a fast tool-heavy stream cannot queue a projection per
  /// event frame.
  void _notifyCoalesced() {
    if (_disposed || _notificationScheduled) return;
    _notificationScheduled = true;
    scheduleMicrotask(() {
      _notificationScheduled = false;
      if (!_disposed) notifyListeners();
    });
  }

  void _markConnectionHealthy() {
    _reconnectAttempt = 0;
    error = null;
    connectionState = SessionConnectionState.connected;
    _clearReplyRecoveryNotice();
  }

  Future<SessionSteeringResult> steer(
    String turnId,
    String content, {
    required String commandId,
    required String userMessageId,
    List<DomainAttachment> attachments = const [],
    List<MessageBodyPart>? bodyParts,
  }) async {
    if (_disposed || _state?.session.activeTurnId != turnId) {
      return SessionSteeringResult.stale;
    }
    final SessionSteeringResult result;
    try {
      result = await _request(_client.steerDomainTurn(
        sessionId,
        turnId,
        content,
        commandId: commandId,
        userMessageId: userMessageId,
        attachments: attachments,
        bodyParts: bodyParts,
      ));
    } catch (_) {
      // The event stream may acknowledge input before its HTTP response fails.
      if (_hasUserMessage(userMessageId)) {
        return SessionSteeringResult.accepted;
      }
      rethrow;
    }
    if (result == SessionSteeringResult.accepted && !_disposed) {
      final visible = _state?.turns.any(
            (turn) => turn.segments.any(
              (segment) => segment.message?.id == userMessageId,
            ),
          ) ??
          false;
      if (!visible) unawaited(recover());
    }
    return result;
  }

  bool _hasUserMessage(String messageId) =>
      _state?.turns.any((turn) =>
          turn.userMessage.id == messageId ||
          turn.segments.any((segment) =>
              segment.message?.purpose == DomainMessagePurpose.user &&
              segment.message?.id == messageId)) ??
      false;

  Future<PendingSessionCommand> send(
    String content, {
    String inputMode = 'text',
    String? systemPrompt,
    String? providerId,
    ReasoningEffort? reasoningEffort,
    String? model,
    String? commandId,
    String? turnId,
    String? userMessageId,
    List<DomainAttachment> attachments = const [],
    List<MessageBodyPart>? bodyParts,
  }) async {
    final uuid = const Uuid();
    final command = PendingSessionCommand(
      commandId: commandId ?? uuid.v4(),
      turnId: turnId ?? commandId ?? uuid.v4(),
      userMessageId: userMessageId ?? uuid.v4(),
      content: content,
    );
    queuedCommands
        .removeWhere((pending) => pending.commandId == command.commandId);
    queuedCommands.add(command);
    notifyListeners();
    try {
      await _request(_client.createDomainTurn(
        sessionId,
        content,
        commandId: command.commandId,
        turnId: command.turnId,
        userMessageId: command.userMessageId,
        inputMode: inputMode,
        systemPrompt: systemPrompt,
        attachments: attachments,
        bodyParts: bodyParts,
        providerId: providerId,
        reasoningEffort: reasoningEffort,
        model: model,
      ));
      final acceptedByStream = _state?.turns.any(
            (turn) =>
                turn.id == command.turnId ||
                turn.userMessage.id == command.userMessageId,
          ) ??
          false;
      if (!acceptedByStream && !_disposed) unawaited(recover());
      queuedCommands.remove(command);
    } catch (value) {
      if (_hasUserMessage(command.userMessageId)) {
        queuedCommands.remove(command);
        return command;
      }
      if (!_disposed &&
          (value is ClientException ||
              value is TimeoutException ||
              (value is SessionCommandHttpException && value.outcomeUnknown))) {
        try {
          final receipt = await _request(
            _client.getSessionCommandResult(sessionId, command.commandId),
            timeout: const Duration(seconds: 5),
          );
          if (receipt != null || _hasUserMessage(command.userMessageId)) {
            queuedCommands.remove(command);
            unawaited(recover());
            return command;
          }
        } catch (_) {
          if (_hasUserMessage(command.userMessageId)) {
            queuedCommands.remove(command);
            return command;
          }
        }
        // A missing receipt can also mean the original request is still in flight.
        // Keep its identity available for reconciliation.
        unawaited(recover());
        throw SessionDeliveryUnconfirmed(value);
      }
      queuedCommands.remove(command);
      rethrow;
    }
    return command;
  }

  Future<void> loadOlderTurns() async {
    final current = _state;
    final before = current?.nextBeforeSequence;
    if (_disposed ||
        current == null ||
        !current.hasMoreTurns ||
        before == null ||
        _loadingOlderTurns) {
      return;
    }
    _loadingOlderTurns = true;
    notifyListeners();
    final generation = _generation;
    try {
      final page = current.agUiCursor == null
          ? await _client.getDomainSessionState(sessionId,
              beforeSequence: before)
          : await _client.getAgUiSessionState(sessionId,
              beforeSequence: before);
      final latest = _state;
      if (_disposed || latest == null || generation != _generation) return;
      if (latest.agUiCursor != null &&
          AgUiCursor.parse(page.agUiCursor).epoch !=
              AgUiCursor.parse(latest.agUiCursor).epoch) {
        return;
      }
      final byId = <String, DomainTurn>{
        for (final turn in page.turns) turn.id: turn,
        for (final turn in latest.turns) turn.id: turn,
      };
      final turns = byId.values.toList()
        ..sort((left, right) => left.sequence.compareTo(right.sequence));
      _agUiEvents?.addSnapshotTurns(turns);
      _state = DomainSessionState(
        session: latest.session,
        turns: turns,
        cursor: latest.cursor,
        agUiCursor: latest.agUiCursor,
        hasDurableSessionEvents: latest.hasDurableSessionEvents,
        supportsDurableSteering: latest.supportsDurableSteering,
        supportsDurableCancellation: latest.supportsDurableCancellation,
        supportsDurableApproval: latest.supportsDurableApproval,
        supportsDurableAnswer: latest.supportsDurableAnswer,
        supportsCodexFork: latest.supportsCodexFork,
        hasMoreTurns: page.hasMoreTurns,
        nextBeforeSequence: page.nextBeforeSequence,
        queued: latest.queued,
      );
      _reindexTurns(turns);
    } finally {
      _loadingOlderTurns = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> checkExecution(String turnId) async {
    try {
      return await _client
          .checkSessionExecution(sessionId, turnId)
          .timeout(const Duration(seconds: 15));
    } finally {
      if (!_disposed) await recover().timeout(const Duration(seconds: 15));
    }
  }

  Future<void> stopAndContinue(String turnId, String content) async {
    if (_disposed || _turnRecoveryInFlight) {
      throw StateError(
          'A recovery is already in progress or the session was closed.');
    }
    _turnRecoveryInFlight = true;
    try {
      if (_state?.session.activeTurnId != turnId) {
        await recover();
        throw StateError(
            'The active turn changed. Refresh the session before recovering it.');
      }
      if (queuedCommands.isNotEmpty) {
        throw StateError(
            'The session is still busy. Check its status before continuing.');
      }
      await _client
          .recoverSessionExecution(sessionId, turnId, content)
          .timeout(const Duration(seconds: 30));
      if (!_disposed) await recover().timeout(const Duration(seconds: 15));
    } catch (_) {
      if (!_disposed) await recover().timeout(const Duration(seconds: 15));
      rethrow;
    } finally {
      _turnRecoveryInFlight = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation += 1;
    _reconnectTimer?.cancel();
    _clearReplyRecoveryNotice();
    for (final timer in _requestTimers) {
      timer.cancel();
    }
    _requestTimers.clear();
    _subscription?.cancel();
    super.dispose();
  }
}
