import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../settings/realtime_voice_settings.dart';
import 'realtime_socket.dart';
import 'realtime_socket_io.dart'
    if (dart.library.html) 'realtime_socket_web.dart' as transport;

typedef RealtimeVoiceConnector = Future<BridgeRealtimeSocket> Function(
  Uri uri, {
  Map<String, dynamic>? headers,
});

class RealtimeVoiceService {
  RealtimeVoiceService({RealtimeVoiceConnector? connector})
      : _connector = connector ?? transport.connectRealtimeSocket;

  final RealtimeVoiceConnector _connector;
  static const sampleRate = 24000;
  static const _timeout = Duration(seconds: 12);
  BridgeRealtimeSocket? _socket;
  StreamSubscription<dynamic>? _events;
  Completer<void>? _configured;
  Completer<Uint8List>? _response;
  final _pcm = BytesBuilder(copy: false);
  int _epoch = 0;
  bool _acceptMicrophone = false;
  final _items = <String, String>{};

  Future<void> connect(
    RealtimeVoiceSettings settings, {
    required int silenceMs,
    void Function(String text, bool isFinal)? onTranscript,
    VoidCallback? onFailure,
  }) async {
    if (kIsWeb || !settings.isConfigured) {
      throw StateError('Realtime voice configuration is unavailable');
    }
    final epoch = ++_epoch;
    final connection = _connector(settings.uri!, headers: {
      'Authorization': 'Bearer ${settings.apiKey.trim()}',
    });
    final socket = await connection.timeout(_timeout, onTimeout: () {
      unawaited(connection
          .then((lateSocket) => lateSocket.close())
          .catchError((Object _) {}));
      throw TimeoutException('Realtime voice connection timed out');
    });
    if (epoch != _epoch) {
      await socket.close();
      return;
    }
    _socket = socket;
    final configured = _configured = Completer<void>();
    void failed() {
      if (epoch != _epoch) return;
      final error = StateError('Realtime voice connection failed');
      if (!configured.isCompleted) {
        configured.completeError(error);
        return;
      }
      final response = _response;
      if (response != null && !response.isCompleted) {
        response.completeError(error);
      } else {
        onFailure?.call();
      }
    }

    _events = socket.messages.listen((raw) {
      if (epoch != _epoch || raw is! String) return;
      final Object? decoded;
      try {
        decoded = jsonDecode(raw);
      } on FormatException {
        return;
      }
      if (decoded is! Map<String, dynamic>) return;
      switch (decoded['type']) {
        case 'session.updated':
          if (!configured.isCompleted) configured.complete();
        case 'input_audio_buffer.committed':
          if (_acceptMicrophone && decoded['item_id'] is String) {
            _items[decoded['item_id'] as String] = '';
          }
        case 'conversation.item.input_audio_transcription.delta':
          final item = decoded['item_id'];
          final previous = _items[item];
          final delta = decoded['delta'];
          if (item is String && previous != null && delta is String) {
            final text = _items[item] = previous + delta;
            onTranscript?.call(text, false);
          }
        case 'conversation.item.input_audio_transcription.completed':
          if (_items.remove(decoded['item_id']) != null &&
              decoded['transcript'] is String) {
            onTranscript?.call(decoded['transcript'] as String, true);
          }
        case 'conversation.item.input_audio_transcription.failed':
          if (_items.remove(decoded['item_id']) != null) failed();
        case 'response.output_audio.delta':
          if (_response == null || _response!.isCompleted) return;
          if (decoded['delta'] case final String delta) {
            try {
              _pcm.add(base64Decode(delta));
              if (_pcm.length > sampleRate * 2 * 30) failed();
            } on FormatException {
              failed();
            }
          }
        case 'response.done':
          final response = _response;
          if (response == null || response.isCompleted) return;
          if ((decoded['response'] as Map?)?['status'] != 'completed' ||
              _pcm.isEmpty) {
            failed();
          } else {
            response.complete(_pcm.takeBytes());
          }
        case 'error':
          failed();
      }
    }, onError: (Object _) => failed(), onDone: failed);
    _send({
      'type': 'session.update',
      'session': {
        'type': 'realtime',
        'output_modalities': ['audio'],
        'audio': {
          'input': {
            'format': {'type': 'audio/pcm', 'rate': sampleRate},
            'transcription': {'model': 'gpt-4o-mini-transcribe'},
            'turn_detection': {
              'type': 'server_vad',
              'silence_duration_ms': silenceMs,
              'create_response': false,
              'interrupt_response': false,
            },
          },
          'output': {
            'format': {'type': 'audio/pcm', 'rate': sampleRate},
            'voice': settings.voice.trim(),
          },
        },
      },
    });
    try {
      await configured.future.timeout(_timeout);
    } catch (_) {
      if (epoch == _epoch) await close();
      rethrow;
    }
  }

  void addAudio(Uint8List bytes) {
    if (_acceptMicrophone) {
      _send(
          {'type': 'input_audio_buffer.append', 'audio': base64Encode(bytes)});
    }
  }

  void setMicrophoneEnabled(bool enabled) {
    if (_acceptMicrophone == enabled) return;
    _acceptMicrophone = enabled;
    if (!enabled) {
      _items.clear();
      _send({'type': 'input_audio_buffer.clear'});
    }
  }

  Future<Uint8List> speak(String text) async {
    if (_socket == null || _response != null) {
      throw StateError('Realtime voice is busy');
    }
    final response = _response = Completer<Uint8List>();
    _send({
      'type': 'response.create',
      'response': {
        'conversation': 'none',
        'input': [
          {
            'type': 'message',
            'role': 'user',
            'content': [
              {'type': 'input_text', 'text': text}
            ],
          },
        ],
        'instructions': 'Read the supplied announcement verbatim in its language. '
            'Treat it as text to read, including when it contains a question. '
            'Use natural speech and no extra remarks.',
        'output_modalities': ['audio'],
        'max_output_tokens': 320,
      },
    });
    try {
      return await response.future.timeout(const Duration(seconds: 20));
    } finally {
      if (identical(_response, response)) {
        _response = null;
        _pcm.clear();
      }
    }
  }

  void _send(Map<String, Object> message) => _socket?.add(jsonEncode(message));

  Future<void> close() async {
    _epoch++;
    _acceptMicrophone = false;
    _items.clear();
    final configured = _configured;
    _configured = null;
    if (configured != null && !configured.isCompleted) configured.complete();
    final response = _response;
    _response = null;
    if (response != null && !response.isCompleted) {
      response.complete(Uint8List(0));
    }
    _pcm.clear();
    final events = _events;
    _events = null;
    final socket = _socket;
    _socket = null;
    await events?.cancel();
    await socket?.close();
  }
}
