import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/models.dart';
import 'package:omni_code/src/services/ag_ui_session_events.dart';
import 'package:omni_code/src/session_controller.dart';

void main() {
  testWidgets('quiet stream restarts keep the cursor and reset reconnect delay',
      (tester) async {
    final active = _state(
      cursor: 7,
      activeTurnId: 'turn-1',
      turns: [DomainTurn.fromJson(_agTurn(1, 'Already received'))],
      agUiCursor: '$_epoch.7',
      supportsAgUi: true,
    );
    final client = _DomainClient(active)..agUiSnapshot = active;
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
      client.dispose();
    });

    await controller.start();
    for (var restart = 1; restart <= 2; restart++) {
      await client.endEventStream();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(controller.connectionState, SessionConnectionState.connected);
      expect(controller.state, same(active));
      expect(controller.showReplyRecovery, isFalse);
      expect(client.snapshotLoads, 1);
      expect(client.agUiSnapshotLoads, 0);
      expect(client.agUiSubscriptions, List.filled(restart + 1, '$_epoch.7'));
    }
  });

  testWidgets('clean stream close retries before showing the recovery card',
      (tester) async {
    final active = _state(
      cursor: 7,
      activeTurnId: 'turn-1',
      turns: [DomainTurn.fromJson(_agTurn(1, 'Already received'))],
      agUiCursor: '$_epoch.7',
      supportsAgUi: true,
    );
    final client = _DomainClient(active)..agUiSnapshot = active;
    final controller = SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
      client.dispose();
    });
    await controller.start();

    client.reportAgUiConnected = false;
    await client.endEventStream();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(client.agUiSubscriptions, ['$_epoch.7', '$_epoch.7']);
    expect(controller.showReplyRecovery, isFalse);
    await tester.pump(const Duration(milliseconds: 2249));
    expect(controller.showReplyRecovery, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    expect(controller.showReplyRecovery, isTrue);
    expect(controller.state, same(active));
  });

  testWidgets('AG-UI reconnects from the last contiguous frame',
      (tester) async {
    final first = _agTurn(1, '中');
    final client = _DomainClient(_state(cursor: 1, supportsAgUi: true))
      ..agUiSnapshot = _state(
        cursor: 1,
        activeTurnId: 'turn-1',
        turns: [DomainTurn.fromJson(first)],
        agUiCursor: '$_epoch.7',
        supportsAgUi: true,
      );
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    await controller.start();
    expect(client.snapshotLoads, 1);
    expect(client.agUiSnapshotLoads, 1);
    expect(client.legacySubscriptions, 0);
    expect(client.agUiSubscriptions, ['$_epoch.7']);

    final second = {
      'type': 'TEXT_MESSAGE_CONTENT',
      'messageId': 'reply',
      'delta': '中'
    };
    final metadata = {
      'type': 'CUSTOM',
      'name': 'omni.turn.updated',
      'value': {
        'sessionId': 'session-1',
        'session': _sessionJson(version: 2, activeTurnId: 'turn-1'),
        'turn': _agTurn(2, ''),
      },
    };
    client.events.add({'id': '$_epoch.9', ...metadata});
    await tester.pump();
    expect(controller.state!.agUiCursor, '$_epoch.7');
    expect(controller.showReplyRecovery, isFalse);
    await tester.pump(const Duration(milliseconds: 250));
    expect(client.agUiSubscriptions, ['$_epoch.7', '$_epoch.7']);
    client.events.add({'id': '$_epoch.8', ...second});
    client.events.add({'id': '$_epoch.8', ...second});
    client.events.add({'id': '$_epoch.9', ...metadata});
    await tester.pump();

    expect(controller.state!.agUiCursor, '$_epoch.9');
    expect(
        controller.state!.turns.single.segments.single.message!.content, '中中');
    expect(client.agUiSnapshotLoads, 1);
    expect(client.turnCreates, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(controller.showReplyRecovery, isFalse);
    controller.dispose();
    await client.close();
  });

  for (final accessRevoked in [false, true]) {
    testWidgets('sustained AG-UI interruption, access revoked: $accessRevoked',
        (tester) async {
      final client = _DomainClient(_state(cursor: 1, supportsAgUi: true))
        ..agUiSnapshot = _state(
          cursor: 1,
          activeTurnId: 'turn-1',
          turns: [DomainTurn.fromJson(_agTurn(1, 'First part'))],
          agUiCursor: '$_epoch.7',
          supportsAgUi: true,
        );
      final controller =
          SessionController(client: client, sessionId: 'session-1');
      addTearDown(() async {
        controller.dispose();
        await client.close();
        client.dispose();
      });
      await controller.start();

      client.reportAgUiConnected = false;
      client.events.addError(StateError('Lost the event stream'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(client.agUiSubscriptions, ['$_epoch.7', '$_epoch.7']);
      expect(controller.showReplyRecovery, isFalse);
      await tester.pump(const Duration(milliseconds: 750));
      expect(controller.showReplyRecovery, isTrue);
      expect(controller.state!.turns.single.segments.single.message!.content,
          'First part');

      if (accessRevoked) {
        client.events.addError(const SessionAccessException(403, 'Revoked'));
      } else {
        client.events.add({
          'id': '$_epoch.8',
          'type': 'TEXT_MESSAGE_CONTENT',
          'messageId': 'reply',
          'delta': ' continues',
        });
        client.events.add({
          'id': '$_epoch.9',
          'type': 'CUSTOM',
          'name': 'omni.turn.updated',
          'value': {
            'sessionId': 'session-1',
            'session': _sessionJson(version: 2, activeTurnId: 'turn-1'),
            'turn': _agTurn(2, ''),
          },
        });
      }
      await tester.pump();
      expect(controller.showReplyRecovery, isFalse);
      expect(controller.canRecover, !accessRevoked);
      expect(controller.nextRecoveryAt, isNull);
      expect(controller.state!.turns.single.segments.single.message!.content,
          accessRevoked ? 'First part' : 'First part continues');
      expect(client.turnCreates, 0);
    });
  }

  testWidgets(
      'AG-UI reloads an expired cursor and blocks repeated invalid data',
      (tester) async {
    final client = _DomainClient(_state(cursor: 1, supportsAgUi: true))
      ..agUiSnapshot =
          _state(cursor: 1, agUiCursor: '$_epoch.1', supportsAgUi: true);
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    await controller.start();
    client.agUiSnapshot =
        _state(cursor: 2, agUiCursor: '$_epoch.20', supportsAgUi: true);
    client.events.addError(const SessionCursorExpired('Out of history'));
    await tester.pump();
    expect(client.agUiSubscriptions.last, '$_epoch.20');
    final bad = {
      'id': '$_epoch.21',
      'type': 'TEXT_MESSAGE_CONTENT',
      'messageId': 'unknown'
    };
    client.events.add(bad);
    await tester.pump();
    expect(client.agUiSnapshotLoads, 3);
    client.events.add(bad);
    await tester.pump();
    expect(controller.error, isA<AgUiIncompatibleEvent>());
    expect(controller.canRecover, isFalse);
    expect(controller.state!.agUiCursor, '$_epoch.20');
    expect(controller.nextRecoveryAt, isNull);
    controller.dispose();
    await client.close();
  });

  test('AG-UI pairs a replayed result with a call already in the snapshot',
      () async {
    final client = _DomainClient(_state(cursor: 1, supportsAgUi: true))
      ..agUiSnapshot = _state(
        cursor: 1,
        activeTurnId: 'turn-1',
        agUiCursor: '$_epoch.10',
        supportsAgUi: true,
        turns: [DomainTurn.fromJson(_agToolTurn(false))],
      );
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
      client.dispose();
    });
    await controller.start();
    client.events.add({
      'id': '$_epoch.11',
      'type': 'TOOL_CALL_RESULT',
      'toolCallId': 'tool',
      'messageId': 'result',
      'content':
          '{"result":{"exit_status":1},"primary":"Failed", "secondary":["details"]}',
    });
    client.events.add({
      'id': '$_epoch.12',
      'type': 'CUSTOM',
      'name': 'omni.turn.updated',
      'value': {
        'sessionId': 'session-1',
        'session': _sessionJson(version: 2, activeTurnId: 'turn-1'),
        'turn': _agToolTurn(true),
      },
    });
    await Future<void>.delayed(Duration.zero);
    final turn = controller.state!.turns.single;
    final tool = turn.segments.single.activities.single;
    expect(turn.status, DomainTurnStatus.running);
    expect(tool.state, DomainEntityState.failed);
    expect(tool.payload, containsPair('args', {'command': 'false'}));
    expect(tool.payload, containsPair('result', {'exit_status': 1}));
    expect(tool.primary, 'Failed');
    expect(tool.secondary, ['details']);
    expect(client.agUiSnapshotLoads, 1);
  });

  test('applies a contiguous turn event without reloading the snapshot',
      () async {
    final client = _DomainClient(_state(cursor: 1));
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
    });

    await controller.start();
    client.events.add({
      'event_id': 2,
      'payload': {
        'session': _sessionJson(version: 2, activeTurnId: 'turn-1'),
        'turn': _turnJson(),
      },
    });
    await Future<void>.delayed(Duration.zero);

    expect(client.snapshotLoads, 1);
    expect(controller.state!.cursor, 2);
    expect(controller.state!.turns.single.id, 'turn-1');
  });

  test('a coalesced cursor jump applies its authoritative snapshot', () async {
    final client = _DomainClient(_state(cursor: 1));
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
    });

    await controller.start();
    client.events.add({
      'event_id': 4,
      'payload': {
        'coalesced': true,
        'session': _sessionJson(version: 4, activeTurnId: 'turn-1'),
        'turn': _turnJson(),
      },
    });
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(client.snapshotLoads, 1);
    expect(controller.state!.cursor, 4);
    expect(controller.state!.turns.single.id, 'turn-1');
  });

  test('an unmarked cursor gap still triggers snapshot recovery', () async {
    final client = _DomainClient(_state(cursor: 1));
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
    });

    await controller.start();
    client.nextState =
        _state(cursor: 4, turns: [DomainTurn.fromJson(_turnJson())]);
    client.events.add({'event_id': 4, 'payload': <String, dynamic>{}});
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(client.snapshotLoads, 2);
    expect(controller.state!.cursor, 4);
  });

  test('reset event recovers even when its id is behind the current cursor',
      () async {
    final client = _DomainClient(_state(cursor: 20));
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
    });

    await controller.start();
    client.nextState = _state(cursor: 30);
    client.events.add({
      'event_id': 2,
      'event_type': 'stream.reset_required',
      'payload': <String, dynamic>{},
    });
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(client.snapshotLoads, 2);
    expect(controller.state!.cursor, 30);
  });

  test('send reconciles an accepted turn when its stream event is missed',
      () async {
    final client = _DomainClient(_state(cursor: 1));
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
    });

    await controller.start();
    client.nextState =
        _state(cursor: 2, turns: [DomainTurn.fromJson(_turnJson())]);
    await controller.send(
      'hello',
      commandId: 'command-1',
      turnId: 'turn-1',
      userMessageId: 'user-1',
    );

    await controller.recover();
    expect(client.turnCreates, 1);
    expect(client.snapshotLoads, 2);
    expect(controller.state!.turns.single.userMessage.id, 'user-1');
    expect(controller.queuedCommands, isEmpty);
  });
  test('a successful receipt survives a failed snapshot reconciliation',
      () async {
    final client = _DomainClient(_state(cursor: 1));
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
    });
    await controller.start();
    final snapshot = Completer<DomainSessionState>();
    client.snapshotResponse = snapshot.future;

    final receipt = await controller.send('hello', commandId: 'accepted');
    expect(receipt.commandId, 'accepted');
    expect(controller.connectionState, SessionConnectionState.recovering);
    snapshot.completeError(StateError('connection lost'));
    await controller.recover();

    expect(controller.connectionState, SessionConnectionState.disconnected);
    expect(controller.nextRecoveryAt, isNotNull);
    expect(client.turnCreates, 1);
    expect(controller.queuedCommands, isEmpty);
  });

  test('an ambiguous send reads its accepted receipt without a second POST',
      () async {
    final client = _DomainClient(_state(cursor: 1));
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
    });
    await controller.start();
    final response = Completer<Map<String, dynamic>>();
    client.createResponse = response.future;
    client.commandResult = {'turn': _turnJson()};
    final sending = controller.send('hello', commandId: 'first');
    response
        .completeError(const SessionCommandHttpException(503, 'response lost'));
    expect((await sending).commandId, 'first');
    expect(client.lookedUpCommand, 'first');
    expect(client.turnCreates, 1);
  });

  test('an ambiguous send without a receipt stays available for reconciliation',
      () async {
    final client = _DomainClient(_state(cursor: 1));
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
    });
    await controller.start();
    final response = Completer<Map<String, dynamic>>();
    client.createResponse = response.future;
    final sending = controller.send('hello', commandId: 'first');
    final expectation =
        expectLater(sending, throwsA(isA<SessionDeliveryUnconfirmed>()));
    response
        .completeError(const SessionCommandHttpException(503, 'response lost'));
    await expectation;
    expect(client.lookedUpCommand, 'first');
    expect(controller.queuedCommands.single.commandId, 'first');
    expect(client.turnCreates, 1);
  });

  testWidgets('recovery exposes the next attempt and combines manual requests',
      (tester) async {
    final client = _DomainClient(_state(cursor: 1));
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    await controller.start();
    client.events.addError(StateError('broken SSE'));
    await tester.pump();
    expect(controller.nextRecoveryAt, isNotNull);

    final snapshot = Completer<DomainSessionState>();
    client.snapshotResponse = snapshot.future;
    final first = controller.recover();
    final second = controller.recover();
    expect(identical(first, second), isTrue);
    expect(controller.nextRecoveryAt, isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(client.snapshotLoads, 2);

    snapshot.complete(_state(cursor: 4));
    await first;
    expect(controller.state?.cursor, 4);
    expect(client.turnCreates, 0);
    controller.dispose();
    await client.close();
  });

  testWidgets('initial snapshot times out and auth failures stop retrying',
      (tester) async {
    final client = _DomainClient(_state(cursor: 1));
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    client.snapshotResponse = Completer<DomainSessionState>().future;
    final starting = controller.start();
    await tester.pump(const Duration(seconds: 35));
    await starting;
    expect(controller.nextRecoveryAt, isNotNull);
    client.snapshotResponse =
        Future.error(const SessionAccessException(403, 'Access revoked'));
    await controller.recover();
    expect(controller.canRecover, isFalse);
    expect(controller.nextRecoveryAt, isNull);
    await tester.pump(const Duration(seconds: 10));
    expect(client.snapshotLoads, 2);
    controller.dispose();
    await client.close();
  });

  test(
      'execution check refreshes authoritative state without creating another turn',
      () async {
    final client = _DomainClient(_state(
        cursor: 1,
        activeTurnId: 'turn-1',
        turns: [DomainTurn.fromJson(_turnJson())]));
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
    });
    await controller.start();
    expect(await controller.checkExecution('turn-1'), isTrue);
    expect(client.executionChecks, ['turn-1']);
    expect(client.snapshotLoads, 2);
    expect(client.cancelledTurns, isEmpty);
    expect(client.turnCreates, 0);
  });

  test('retrying a command preserves its turn identity', () async {
    final client = _DomainClient(_state(cursor: 1));
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
    });
    await controller.start();
    client.createResponse = Future.error(StateError('connection lost'));
    await expectLater(
      controller.send('hello', commandId: 'command-1', userMessageId: 'user-1'),
      throwsStateError,
    );
    client.createResponse = null;
    client.acceptCreatedTurns = true;
    await controller.send(
      'hello',
      commandId: 'command-1',
      userMessageId: 'user-1',
    );
    expect(client.createdCommands, hasLength(2));
    expect(client.createdCommands.first.turnId,
        client.createdCommands.last.turnId);
    expect(controller.queuedCommands, isEmpty);
  });

  test('stream acknowledgement wins over a failed send response', () async {
    final client = _DomainClient(_state(cursor: 1));
    final response = Completer<Map<String, dynamic>>();
    client.createResponse = response.future;
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
    });
    await controller.start();
    final send = controller.send(
      'hello',
      commandId: 'command-1',
      turnId: 'turn-1',
      userMessageId: 'user-1',
    );
    client.events.add({
      'event_id': 2,
      'payload': {
        'session': _sessionJson(version: 2, activeTurnId: 'turn-1'),
        'turn': _turnJson(),
      },
    });
    await Future<void>.delayed(Duration.zero);
    response.completeError(StateError('connection lost'));
    await send;
    expect(controller.error, isNull);
    expect(controller.queuedCommands, isEmpty);
    expect(client.turnCreates, 1);
  });

  test('stream acknowledgement wins over a failed steering response', () async {
    final client = _DomainClient(_state(
      cursor: 1,
      activeTurnId: 'turn-1',
      turns: [DomainTurn.fromJson(_turnJson())],
    ));
    final response = Completer<SessionSteeringResult>();
    client.steeringResponse = response.future;
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
    });
    await controller.start();
    final steer = controller.steer(
      'turn-1',
      'follow-up',
      commandId: 'command-2',
      userMessageId: 'user-2',
    );
    final turn = _turnJson();
    (turn['segments'] as List).add({
      'id': 'input-2',
      'kind': 'user_message',
      'state': 'pending',
      'message': {
        ...(turn['user_message'] as Map<String, dynamic>),
        'id': 'user-2',
        'content': 'follow-up',
        'state': 'pending',
      },
    });
    client.events.add({
      'event_id': 2,
      'payload': {
        'session': _sessionJson(version: 2, activeTurnId: 'turn-1'),
        'turn': turn,
      },
    });
    await Future<void>.delayed(Duration.zero);
    response.completeError(StateError('connection lost'));
    expect(await steer, SessionSteeringResult.accepted);
    expect(controller.error, isNull);
    expect(client.turnCreates, 0);
  });

  test(
      'recovery conditionally cancels the selected turn then sends one fresh continuation',
      () async {
    final original = DomainTurn.fromJson(_turnJson());
    final client = _DomainClient(
        _state(cursor: 1, activeTurnId: 'turn-1', turns: [original]));
    client.acceptCreatedTurns = true;
    client.stateAfterCancel = _state(cursor: 2, turns: [
      DomainTurn.fromJson({..._turnJson(), 'status': 'cancelled', 'version': 2})
    ]);
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
    });
    await controller.start();
    await controller.stopAndContinue('turn-1',
        'Continue remaining work without repeating completed commands');
    expect(client.cancelledTurns, ['turn-1']);
    expect(client.turnCreates, 1);
    expect(client.createdCommands.single.content,
        startsWith('Continue remaining'));
    expect(client.createdCommands.single.turnId, isNot('turn-1'));
    expect(client.createdCommands.single.userMessageId, isNot('user-1'));
    expect(controller.state!.turns.first.userMessage.content,
        original.userMessage.content);
    expect(controller.state!.turns.first.status, DomainTurnStatus.cancelled);
    expect(controller.state!.turns, hasLength(2));
  });

  test('an old recovery action never cancels or resends the current turn',
      () async {
    final client = _DomainClient(_state(cursor: 2, activeTurnId: 'turn-2'));
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
    });
    await controller.start();
    await expectLater(
        controller.stopAndContinue('turn-1', 'continue'), throwsStateError);
    expect(client.cancelledTurns, isEmpty);
    expect(client.turnCreates, 0);
  });

  test('an unconfirmed cancellation never starts another turn', () async {
    final client = _DomainClient(_state(
        cursor: 1,
        activeTurnId: 'turn-1',
        turns: [DomainTurn.fromJson(_turnJson())]));
    final controller =
        SessionController(client: client, sessionId: 'session-1');
    addTearDown(() async {
      controller.dispose();
      await client.close();
    });
    await controller.start();
    await expectLater(
        controller.stopAndContinue('turn-1', 'continue'), throwsStateError);
    expect(client.cancelledTurns, ['turn-1']);
    expect(client.turnCreates, 0);
  });
}

class _DomainClient extends BridgeClient {
  _DomainClient(this.nextState);

  DomainSessionState nextState;
  int snapshotLoads = 0;
  int agUiSnapshotLoads = 0;
  int legacySubscriptions = 0;
  DomainSessionState? agUiSnapshot;
  final agUiSubscriptions = <String>[];
  bool reportAgUiConnected = true;
  int turnCreates = 0;
  final executionChecks = <String>[];
  final cancelledTurns = <String?>[];
  final createdCommands = <PendingSessionCommand>[];
  DomainSessionState? stateAfterCancel;
  bool acceptCreatedTurns = false;
  Future<DomainSessionState>? snapshotResponse;
  Future<Map<String, dynamic>>? createResponse;
  Future<SessionSteeringResult>? steeringResponse;
  var events = StreamController<Map<String, dynamic>>.broadcast();

  Map<String, dynamic>? commandResult;
  String? lookedUpCommand;

  @override
  Future<Map<String, dynamic>?> getSessionCommandResult(
      String sessionId, String commandId) async {
    lookedUpCommand = commandId;
    return commandResult;
  }

  @override
  Future<DomainSessionState> getDomainSessionState(
    String sessionId, {
    int limit = 50,
    int? beforeSequence,
  }) async {
    snapshotLoads += 1;
    return snapshotResponse ?? nextState;
  }

  @override
  Future<DomainSessionState> getAgUiSessionState(String sessionId,
      {int limit = 50, int? beforeSequence}) async {
    agUiSnapshotLoads += 1;
    return agUiSnapshot!;
  }

  @override
  Stream<Map<String, dynamic>> subscribeToAgUiSessionEvents(String sessionId,
      {required String after, required VoidCallback onConnected}) {
    agUiSubscriptions.add(after);
    if (reportAgUiConnected) scheduleMicrotask(onConnected);
    return events.stream;
  }

  @override
  Future<Map<String, dynamic>> createDomainTurn(
    String sessionId,
    String content, {
    required String commandId,
    required String turnId,
    required String userMessageId,
    List<DomainAttachment> attachments = const [],
    List<MessageBodyPart>? bodyParts,
    String inputMode = 'text',
    String? systemPrompt,
    String? providerId,
    ReasoningEffort? reasoningEffort,
    String? model,
  }) async {
    turnCreates += 1;
    createdCommands.add(PendingSessionCommand(
        commandId: commandId,
        turnId: turnId,
        userMessageId: userMessageId,
        content: content));
    final response = createResponse;
    if (response != null) return response;
    if (acceptCreatedTurns) {
      nextState =
          _state(cursor: nextState.cursor + 1, activeTurnId: turnId, turns: [
        ...nextState.turns,
        DomainTurn.fromJson({
          ..._turnJson(),
          'id': turnId,
          'sequence': nextState.turns.length + 1,
          'user_message': {
            ...(_turnJson()['user_message'] as Map<String, dynamic>),
            'id': userMessageId,
            'turn_id': turnId,
            'content': content
          }
        }),
      ]);
    }
    return {
      'data': {'accepted': true, 'turn_id': turnId},
    };
  }

  @override
  Future<SessionSteeringResult> steerDomainTurn(
    String sessionId,
    String turnId,
    String content, {
    required String commandId,
    required String userMessageId,
    List<DomainAttachment> attachments = const [],
    List<MessageBodyPart>? bodyParts,
  }) =>
      steeringResponse ?? Future.value(SessionSteeringResult.unavailable);

  @override
  Stream<Map<String, dynamic>> subscribeToDomainSessionEvents(
    String sessionId, {
    required int after,
  }) {
    legacySubscriptions += 1;
    return events.stream;
  }

  Future<void> endEventStream() {
    final oldEvents = events;
    events = StreamController<Map<String, dynamic>>.broadcast();
    return oldEvents.close();
  }

  Future<void> close() => events.close();

  @override
  Future<void> recoverSessionExecution(
      String sessionId, String turnId, String content) async {
    final cancelled = await cancelReply(sessionId, expectedTurnId: turnId);
    if (!cancelled || nextState.session.activeTurnId != null) {
      throw StateError('The session is still busy');
    }
    await createDomainTurn(sessionId, content,
        commandId: 'recovery-command',
        turnId: 'recovery-turn',
        userMessageId: 'recovery-user');
  }

  @override
  Future<bool> checkSessionExecution(String sessionId, String turnId) async {
    executionChecks.add(turnId);
    return true;
  }

  @override
  Future<bool> cancelReply(String sessionId, {String? expectedTurnId}) async {
    cancelledTurns.add(expectedTurnId);
    if (stateAfterCancel != null) nextState = stateAfterCancel!;
    return true;
  }
}

DomainSessionState _state({
  required int cursor,
  String? activeTurnId,
  List<DomainTurn> turns = const [],
  String? agUiCursor,
  bool supportsAgUi = false,
}) =>
    DomainSessionState(
      session: DomainSession.fromJson(
          _sessionJson(version: cursor, activeTurnId: activeTurnId)),
      turns: turns,
      cursor: cursor,
      agUiCursor: agUiCursor,
      hasDurableSessionEvents: supportsAgUi,
    );

const _epoch = '60a2df3461bc4078a7e9d45cd621fc00';
const _time = '2026-08-11T00:00:00Z';

Map<String, dynamic> _agTurn(int version, String body) => {
      ..._turnJson(),
      'status': 'running',
      'version': version,
      'segments': [
        {
          'id': 'segment',
          'kind': 'assistant_message',
          'state': 'running',
          'activities': [],
          'message': {
            'id': 'reply',
            'turn_id': 'turn-1',
            'state': 'running',
            'purpose': 'final',
            'content': body,
            'created_at': _time,
            'updated_at': _time,
          },
        },
      ],
    };

Map<String, dynamic> _agToolTurn(bool completed) => {
      ..._turnJson(),
      'status': 'running',
      'version': completed ? 2 : 1,
      'segments': [
        {
          'id': 'tools',
          'kind': 'execution',
          'state': completed ? 'failed' : 'running',
          'activities': [
            {
              'id': 'tool',
              'segment_id': 'tools',
              'kind': completed ? 'tool_result' : 'tool_call',
              'state': completed ? 'failed' : 'running',
              'created_at': _time,
              'payload': {
                if (!completed) 'args': {'command': 'false'},
              },
            },
          ],
        },
      ],
    };

Map<String, dynamic> _sessionJson({
  required int version,
  String? activeTurnId,
}) =>
    {
      'id': 'session-1',
      'project_id': 'project-1',
      'title': 'Session',
      'agent': 'codex',
      'status': activeTurnId == null ? 'idle' : 'running',
      'version': version,
      'active_turn_id': activeTurnId,
      'unread_count': 0,
      'created_at': '2026-08-11T00:00:00Z',
      'updated_at': '2026-08-11T00:00:01Z',
    };

Map<String, dynamic> _turnJson() => {
      'id': 'turn-1',
      'session_id': 'session-1',
      'sequence': 1,
      'version': 1,
      'status': 'accepted',
      'input_mode': 'text',
      'user_message': {
        'id': 'user-1',
        'turn_id': 'turn-1',
        'sequence': 1,
        'revision': 1,
        'purpose': 'user',
        'state': 'completed',
        'content': 'hello',
        'attachments': <dynamic>[],
        'created_at': '2026-08-11T00:00:00Z',
        'updated_at': '2026-08-11T00:00:00Z',
      },
      'segments': <dynamic>[],
      'artifacts': <dynamic>[],
      'created_at': '2026-08-11T00:00:00Z',
    };
