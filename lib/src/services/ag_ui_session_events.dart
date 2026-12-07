import 'dart:convert';

import '../models.dart';

class AgUiCursor {
  const AgUiCursor(this.epoch, this.sequence);

  factory AgUiCursor.parse(Object? value) {
    final match = value is String ? _pattern.firstMatch(value) : null;
    final sequence = int.tryParse(match?.group(2) ?? '');
    if (match == null || sequence == null) {
      throw const FormatException('Invalid AG-UI session cursor');
    }
    return AgUiCursor(match.group(1)!, sequence);
  }

  static final _pattern = RegExp(r'^([a-fA-F0-9]{32})\.([0-9]+)$');
  final String epoch;
  final int sequence;
}

class AgUiCursorGap implements Exception {
  const AgUiCursorGap();
}

class AgUiHistoryChanged implements Exception {
  const AgUiHistoryChanged();
}

class AgUiIncompatibleEvent implements Exception {
  const AgUiIncompatibleEvent(this.cause);
  final Object cause;

  @override
  String toString() => 'Unable to read session events: $cause';
}

/// Retains standard AG-UI text and tools separately from presentation metadata.
/// A snapshot seeds the same entities so replay can start mid-message or tool.
class AgUiSessionEvents {
  AgUiSessionEvents(DomainSessionState snapshot)
      : _sessionId = snapshot.session.id {
    addSnapshotTurns(snapshot.turns);
  }

  final String _sessionId;
  final _texts = <String, String>{};
  final _messageTurns = <String, String>{};
  final _openMessages = <String>{};
  final _toolArguments = <String, String>{};
  final _decodedToolArguments = <String, Object?>{};
  final _toolOutput = <String, Map<String, dynamic>>{};
  final _tools = <String>{};
  final _openArguments = <String>{};

  void addSnapshotTurns(Iterable<DomainTurn> turns) {
    for (final turn in turns) {
      for (final segment in turn.segments) {
        final message = segment.message;
        if (segment.kind == DomainSegmentKind.assistantMessage &&
            message != null &&
            !_texts.containsKey(message.id)) {
          _texts[message.id] = message.content;
          _messageTurns[message.id] = turn.id;
          if (_isOpen(segment.state) && _isOpen(message.state)) {
            _openMessages.add(message.id);
          }
        }
        for (final activity in segment.activities.where(_isTool)) {
          if (!_tools.add(activity.id)) continue;
          final args = activity.payload['args'];
          if (args != null) {
            _toolArguments[activity.id] = jsonEncode(args);
            _decodedToolArguments[activity.id] = args;
          } else if (activity.kind == DomainActivityKind.toolCall &&
              _isOpen(activity.state)) {
            _openArguments.add(activity.id);
          }
          if (activity.kind == DomainActivityKind.toolResult ||
              !_isOpen(activity.state)) {
            _toolOutput[activity.id] = {
              'result': activity.payload['result'],
              'partial_result': activity.payload['partial_result'],
              'primary': activity.primary,
              'secondary': activity.secondary,
            };
          }
        }
      }
    }
  }

  DomainSessionState apply(
      DomainSessionState current, Map<String, dynamic> frame) {
    final previous = AgUiCursor.parse(current.agUiCursor);
    final next = AgUiCursor.parse(frame['id']);
    if (next.epoch != previous.epoch) throw const AgUiHistoryChanged();
    if (next.sequence <= previous.sequence) return current;
    if (next.sequence != previous.sequence + 1) throw const AgUiCursorGap();

    var session = current.session;
    var turns = current.turns;
    var queue = current.queued;
    switch (frame['type']) {
      case 'RUN_STARTED' || 'RUN_FINISHED':
        _requireSession(frame['threadId']);
        _field(frame, 'runId');
      case 'RUN_ERROR':
        if (frame.containsKey('threadId')) _requireSession(frame['threadId']);
        _field(frame, 'message');
      case 'TEXT_MESSAGE_START':
        final id = _field(frame, 'messageId');
        if (!_messageTurns.containsKey(id) || _texts.containsKey(id)) {
          throw const AgUiHistoryChanged();
        }
        _field(frame, 'role');
        _texts[id] = '';
        _openMessages.add(id);
      case 'TEXT_MESSAGE_CONTENT':
        final id = _field(frame, 'messageId');
        final delta = _field(frame, 'delta');
        if (!_openMessages.contains(id)) throw const AgUiHistoryChanged();
        _texts[id] = _texts[id]! + delta;
      case 'TEXT_MESSAGE_END':
        if (!_openMessages.remove(_field(frame, 'messageId'))) {
          throw const AgUiHistoryChanged();
        }
      case 'TOOL_CALL_START':
        final id = _field(frame, 'toolCallId');
        _field(frame, 'toolCallName');
        if (!_tools.add(id)) throw const AgUiHistoryChanged();
        _openArguments.add(id);
        _decodedToolArguments.remove(id);
      case 'TOOL_CALL_ARGS':
        final id = _field(frame, 'toolCallId');
        final delta = _field(frame, 'delta');
        if (!_openArguments.contains(id)) throw const AgUiHistoryChanged();
        _toolArguments[id] = (_toolArguments[id] ?? '') + delta;
        _decodedToolArguments.remove(id);
      case 'TOOL_CALL_END':
        final id = _field(frame, 'toolCallId');
        if (!_openArguments.contains(id)) throw const AgUiHistoryChanged();
        // Decode once per completed call. Turn assembly can otherwise parse
        // the same (potentially very large) argument blob on every frame.
        if (_toolArguments[id] case final arguments?) {
          _decodedToolArguments[id] = jsonDecode(arguments);
        }
        _openArguments.remove(id);
      case 'TOOL_CALL_RESULT':
        final id = _field(frame, 'toolCallId');
        _field(frame, 'messageId');
        final content = _field(frame, 'content');
        if (!_tools.contains(id)) throw const AgUiHistoryChanged();
        final decoded = jsonDecode(content);
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException('Invalid AG-UI tool result');
        }
        _toolOutput[id] = decoded;
      case 'CUSTOM':
        switch (_field(frame, 'name')) {
          case 'omni.history.changed':
            throw const AgUiHistoryChanged();
          case 'omni.message.bound':
            final value = _object(frame['value']);
            _requireSession(value['sessionId']);
            _field(value, 'purpose');
            _messageTurns[_field(value, 'messageId')] = _field(value, 'turnId');
          case 'omni.turn.updated' || 'omni.command.updated':
            final value = _object(frame['value']);
            _requireSession(value['sessionId']);
            final metadata = _object(value['session']);
            final previewId = value['previewMessageId'];
            final incoming = DomainSession.fromJson({
              'last_message_preview': session.lastMessagePreview,
              ...metadata,
              if (previewId is String && _texts.containsKey(previewId))
                'last_message_preview': _texts[previewId],
            });
            _requireSession(incoming.id);
            if (session.version <= incoming.version) session = incoming;
            if (value['turn'] case final Map<String, dynamic> turn?) {
              final projected = _assembleTurn(turn);
              turns = _mergeTurn(turns, projected);
            }
            if (value['queued'] case final List<dynamic> items) {
              queue = items
                  .map((item) => DomainQueuedTurn.fromJson(_object(item)))
                  .toList(growable: false);
            }
        }
      default:
        throw const FormatException('Unknown AG-UI event type');
    }

    return DomainSessionState(
      session: session,
      turns: turns,
      cursor: current.cursor,
      agUiCursor: frame['id'] as String,
      hasDurableSessionEvents: current.hasDurableSessionEvents,
      supportsDurableSteering: current.supportsDurableSteering,
      supportsDurableCancellation: current.supportsDurableCancellation,
      supportsDurableApproval: current.supportsDurableApproval,
      supportsDurableAnswer: current.supportsDurableAnswer,
      supportsCodexFork: current.supportsCodexFork,
      queued: queue,
      hasMoreTurns: current.hasMoreTurns,
      nextBeforeSequence: current.nextBeforeSequence,
    );
  }

  DomainTurn _assembleTurn(Map<String, dynamic> metadata) {
    final segments = (metadata['segments'] as List).map((raw) {
      final segment = _object(raw);
      final activities = (segment['activities'] as List).map((raw) {
        final activity = _object(raw);
        if (activity['kind'] != 'tool_call' &&
            activity['kind'] != 'tool_result') {
          return activity;
        }
        final id = _field(activity, 'id');
        if (!_tools.contains(id)) throw const AgUiHistoryChanged();
        final result = _toolOutput[id];
        return {
          ...activity,
          if (result != null) ...{
            'primary': result['primary'],
            'secondary': result['secondary'],
          },
          'payload': {
            if (activity['payload'] != null) ..._object(activity['payload']),
            if (!_openArguments.contains(id) && _toolArguments.containsKey(id))
              'args': _decodedArguments(id),
            if (result?['result'] != null) 'result': result!['result'],
            if (result?['partial_result'] != null)
              'partial_result': result!['partial_result'],
          },
        };
      }).toList(growable: false);
      final message = segment['message'];
      if (segment['kind'] == 'assistant_message' && message != null) {
        final metadata = _object(message);
        final id = _field(metadata, 'id');
        final content = _texts[id];
        if (content == null || _messageTurns[id] != metadata['turn_id']) {
          throw const AgUiHistoryChanged();
        }
        return {
          ...segment,
          'message': {...metadata, 'content': content},
          'activities': activities
        };
      }
      return {...segment, 'activities': activities};
    }).toList(growable: false);
    return DomainTurn.fromJson({...metadata, 'segments': segments});
  }

  List<DomainTurn> _mergeTurn(List<DomainTurn> turns, DomainTurn incoming) {
    final index = turns.indexWhere((turn) => turn.id == incoming.id);
    if (index == -1) {
      return [...turns, incoming]
        ..sort((left, right) => left.sequence.compareTo(right.sequence));
    }
    if (turns[index].version > incoming.version) return turns;
    return turns.toList(growable: false)..[index] = incoming;
  }

  Object? _decodedArguments(String id) {
    if (_decodedToolArguments.containsKey(id)) {
      return _decodedToolArguments[id];
    }
    final decoded = jsonDecode(_toolArguments[id]!);
    _decodedToolArguments[id] = decoded;
    return decoded;
  }

  void _requireSession(Object? id) {
    if (id != _sessionId) throw const FormatException('Event session mismatch');
  }

  static bool _isTool(DomainActivity activity) =>
      activity.kind == DomainActivityKind.toolCall ||
      activity.kind == DomainActivityKind.toolResult;

  static bool _isOpen(DomainEntityState state) =>
      state == DomainEntityState.pending ||
      state == DomainEntityState.running ||
      state == DomainEntityState.awaitingApproval;

  static Map<String, dynamic> _object(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid AG-UI event metadata');
    }
    return value;
  }

  static String _field(Map<String, dynamic> value, String key) {
    final field = value[key];
    if (field is! String) throw FormatException('Missing AG-UI field $key');
    return field;
  }
}
