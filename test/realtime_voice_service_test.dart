import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:omni_code/src/services/call_spoken_reply.dart';
import 'package:omni_code/src/services/realtime_socket.dart';
import 'package:omni_code/src/services/realtime_voice_service.dart';
import 'package:omni_code/src/settings/app_settings.dart';

void main() {
  test('legacy settings keep the existing voice route', () {
    final settings = AppSettings.fromJson({});
    expect(settings.realtimeVoice.enabled, isFalse);
    expect(settings.callModeResultsOnly, isFalse);
    final configured = settings.copyWith(
      callModeResultsOnly: true,
      realtimeVoice: const RealtimeVoiceSettings(enabled: true, apiKey: 'test'),
    );
    final restored = AppSettings.fromJson(configured.toJson());
    expect(restored.callModeResultsOnly, isTrue);
    expect(restored.realtimeVoice.isConfigured, isTrue);
  });

  test('spoken summary keeps the result and skips technical details', () {
    expect(
      callSpokenReply(
        'The search fix passed regression checks. You can try it again.\n\n'
        'See `lib/search.dart` and https://example.com/log.\n'
        '```dart\nthrow StateError("error");\n```',
        fallback: 'See the conversation.',
      ),
      'The search fix passed regression checks. You can try it again.',
    );
    expect(
      callSpokenReply('```dart\nfinal secret = "test";\n```',
          fallback: 'See the conversation.'),
      'See the conversation.',
    );
  });

  test(
      'direct voice configures audio, rejects muted transcripts, and plays provider audio',
      () async {
    final socket = _SocketFixture();
    final transcripts = <String>[];
    final service = RealtimeVoiceService(connector: (uri, {headers}) async {
      expect(uri.scheme, 'wss');
      expect(uri.queryParameters['model'], 'gpt-realtime');
      expect(headers, {'Authorization': 'Bearer test'});
      return socket;
    });
    addTearDown(service.close);
    await service.connect(
      const RealtimeVoiceSettings(enabled: true, apiKey: 'test'),
      silenceMs: 1000,
      onTranscript: (text, _) => transcripts.add(text),
    );
    final session = socket.sent.single['session'] as Map;
    final input = (session['audio'] as Map)['input'] as Map;
    expect((input['turn_detection'] as Map)['create_response'], isFalse);

    service.setMicrophoneEnabled(true);
    service.addAudio(Uint8List.fromList([0, 1]));
    socket.emit('input_audio_buffer.committed', {'item_id': 'old'});
    await Future<void>.delayed(Duration.zero);
    service.setMicrophoneEnabled(false);
    service.setMicrophoneEnabled(true);
    socket.emit('conversation.item.input_audio_transcription.completed',
        {'item_id': 'old', 'transcript': 'Late result'});
    socket.emit('input_audio_buffer.committed', {'item_id': 'new'});
    socket.emit('conversation.item.input_audio_transcription.completed',
        {'item_id': 'new', 'transcript': 'Check the project'});
    await Future<void>.delayed(Duration.zero);
    expect(transcripts, ['Check the project']);

    expect(await service.speak('The checks passed.'), [1, 0, 2, 0]);
    expect(socket.sent.last['type'], 'response.create');
  });
}

class _SocketFixture implements BridgeRealtimeSocket {
  final _stream = StreamController<String>();
  final sent = <Map<String, dynamic>>[];

  @override
  Stream<String> get messages => _stream.stream;

  void emit(String type, Map<String, Object> fields) {
    _stream.add(jsonEncode({'type': type, ...fields}));
  }

  @override
  void add(dynamic data) {
    final message = jsonDecode(data as String) as Map<String, dynamic>;
    sent.add(message);
    if (message['type'] == 'session.update') {
      emit('session.updated', {});
    }
    if (message['type'] == 'response.create') {
      emit('response.output_audio.delta', {'delta': 'AQACAA=='});
      emit('response.done', {
        'response': {'status': 'completed'}
      });
    }
  }

  @override
  Future<void> close() => _stream.close();
}
