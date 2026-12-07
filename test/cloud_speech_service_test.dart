import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:omni_code/src/plugins/speech_plugin_models.dart';
import 'package:omni_code/src/services/cloud_speech_service.dart';
import 'package:omni_code/src/services/realtime_socket.dart';
import 'package:omni_code/src/settings/app_settings.dart';

void main() {
  setUp(() {
    appSettingsController.debugReplaceSettings(AppSettings.defaults());
  });

  test('Doubao uses the shared key for recorded speech and TTS', () async {
    final id = doubaoSpeechManifest.id;
    appSettingsController.debugReplaceSettings(AppSettings.defaults().copyWith(
      selectedPluginByCapability: {
        SpeechPluginCapability.batchAsr.id: id,
        SpeechPluginCapability.tts.id: id,
      },
      speechPluginApiKeysByPluginId: {id: 'shared-key'},
      speechPluginSettingsByPluginId: {
        id: {
          'resource_id': 'volc.seedasr.sauc.duration',
          'tts_model': 'seed-icl-2.0',
          'voice': 'voice-clone',
        },
      },
    ));
    final directory = await Directory.systemTemp.createTemp('doubao-recording');
    addTearDown(() => directory.delete(recursive: true));
    final audioBytes = List<int>.generate(6430, (i) => i % 256);
    final audio =
        await File('${directory.path}/recording.wav').writeAsBytes(audioBytes);
    final socket = _RecordingSocket();
    final service = CloudSpeechService(
      connector: (uri, {headers}) async {
        expect(uri.toString(),
            'wss://openspeech.bytedance.com/api/v3/sauc/bigmodel_nostream');
        expect(headers?['X-Api-Key'], 'shared-key');
        expect(headers?['X-Api-Resource-Id'], 'volc.seedasr.sauc.duration');
        expect(headers?['X-Api-Request-Id'], isNotEmpty);
        return socket;
      },
      httpClient: _FakeHttpClient((request) async {
        expect(request.url.path, '/api/v3/tts/unidirectional');
        expect(request.headers['x-api-key'], 'shared-key');
        expect(request.headers['x-api-resource-id'], 'seed-icl-2.0');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['req_params']['speaker'], 'voice-clone');
        expect(body['req_params']['text'], 'Hello');
        return http.Response(
          '{"code":0,"data":"AQI="}\n'
          '{"code":0,"data":null,"sentence":{"text":"Hello"}}\n'
          '{"code":0,"data":"Aw=="}\n'
          '{"code":20000000,"message":"OK","data":null}',
          200,
          headers: {'content-type': 'text/plain; charset=utf-8'},
        );
      }),
    );

    expect(await service.transcribeAudio(audio), '你好，世界。');
    expect(socket.closed, isTrue);
    expect(socket.frames.map((frame) => frame[1]), [0x11, 0x21, 0x23]);
    expect(
        socket.frames.map((frame) => ByteData.sublistView(frame).getInt32(4)),
        [1, 2, -3]);
    final request =
        jsonDecode(utf8.decode(gzip.decode(socket.frames.first.sublist(12))));
    expect(request['audio']['format'], 'wav');
    expect(request['request']['model_name'], 'bigmodel');
    expect(
        socket.frames.skip(1).expand((frame) => gzip.decode(frame.sublist(12))),
        audioBytes);
    final speech = await service.synthesizeSpeech('Hello');
    expect(speech.bytes, [1, 2, 3]);
    expect(speech.contentType, 'audio/mpeg');
  });

  group('Doubao TTS errors', () {
    setUp(() {
      final id = doubaoSpeechManifest.id;
      appSettingsController
          .debugReplaceSettings(AppSettings.defaults().copyWith(
        appLanguage: 'zh',
        selectedPluginByCapability: {SpeechPluginCapability.tts.id: id},
        speechPluginApiKeysByPluginId: {id: 'test-key'},
        speechPluginSettingsByPluginId: {
          id: {'tts_model': 'seed-tts-2.0', 'voice': 'test-voice'},
        },
      ));
    });

    test('explains an incompatible voice reported in an HTTP 200 response',
        () async {
      final service = CloudSpeechService(
        httpClient: _FakeHttpClient((_) async => http.Response(
              '{"reqid":"test-request","code":55000000,'
              '"message":"resource ID is mismatched with speaker related resource"}',
              200,
              headers: {'x-tt-logid': 'test-log'},
            )),
      );

      await expectLater(
        service.synthesizeSpeech('Hello'),
        throwsA(isA<Exception>().having(
          (error) => error.toString(),
          'message',
          allOf(
            contains('音色 ID 与所选播报模型不匹配'),
            contains('55000000'),
            contains('X-Tt-Logid=test-log'),
          ),
        )),
      );
    });

    test('includes HTTP and provider status while filtering credentials',
        () async {
      final service = CloudSpeechService(
        httpClient: _FakeHttpClient((_) async => http.Response(
              '{"code":45000000,"message":"speaker permission denied for test-key"}',
              403,
              headers: {'x-tt-logid': 'test-log'},
            )),
      );

      await expectLater(
        service.synthesizeSpeech('Hello'),
        throwsA(isA<Exception>().having(
          (error) => error.toString(),
          'message',
          allOf(
            contains('HTTP 403'),
            contains('45000000'),
            contains('speaker permission denied'),
            contains('X-Tt-Logid=test-log'),
            isNot(contains('test-key')),
          ),
        )),
      );
    });
  });

  test('silence-only recording is not submitted to the batch ASR provider',
      () async {
    final id = qwenSpeechManifest.id;
    appSettingsController.debugReplaceSettings(AppSettings.defaults().copyWith(
      trimAsrSilence: true,
      selectedSpeechPluginByCapability: {
        SpeechPluginCapability.batchAsr.id: id
      },
      speechPluginApiKeysByPluginId: {id: 'test-key'},
      speechPluginSettingsByPluginId: {
        id: {'workspace_id': 'ws-test'}
      },
    ));
    final directory = await Directory.systemTemp.createTemp('asr-silence-');
    addTearDown(() => directory.delete(recursive: true));
    final wav = Uint8List(44 + 16000 * 2 * 2);
    wav.setAll(0, 'RIFF'.codeUnits);
    wav.setAll(8, 'WAVEfmt '.codeUnits);
    wav.setAll(36, 'data'.codeUnits);
    ByteData.sublistView(wav)
      ..setUint32(4, wav.length - 8, Endian.little)
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little)
      ..setUint16(22, 1, Endian.little)
      ..setUint32(24, 16000, Endian.little)
      ..setUint32(28, 32000, Endian.little)
      ..setUint16(32, 2, Endian.little)
      ..setUint16(34, 16, Endian.little)
      ..setUint32(40, wav.length - 44, Endian.little);
    final file = await File('${directory.path}/silent.wav').writeAsBytes(wav);
    final service = CloudSpeechService(
      httpClient: _FakeHttpClient((_) async => fail('Silent WAV was uploaded')),
    );
    await expectLater(service.transcribeAudio(file), throwsStateError);
    expect(await file.length(), wav.length);
  });

  group('Qwen TTS', () {
    const audioHost = 'dashscope-result-bj.oss-cn-beijing.aliyuncs.com';
    const signedPath =
        '/speech/sample.wav?Signature=a%2Bb%3D&Expires=1800000000';

    setUp(() {
      const id = 'qwen-speech';
      appSettingsController
          .debugReplaceSettings(AppSettings.defaults().copyWith(
        appLanguage: 'zh',
        installedSpeechPlugins: [
          {
            'installed_at': '2026-01-01T00:00:00.000Z',
            'manifest': qwenSpeechManifest.toJson(),
          },
        ],
        selectedPluginByCapability: {SpeechPluginCapability.tts.id: id},
        speechPluginApiKeysByPluginId: const {id: 'test-key'},
        speechPluginSettingsByPluginId: const {
          id: {'workspace_id': 'ws-test'},
        },
      ));
    });

    test('upgrades a signed DashScope URL and downloads without the API key',
        () async {
      final methods = <String>[];
      final service = CloudSpeechService(
        httpClient: _FakeHttpClient((request) async {
          methods.add(request.method);
          if (request.method == 'POST') {
            expect(request.url.toString(),
                'https://ws-test.cn-beijing.maas.aliyuncs.com/api/v1/services/audio/tts/SpeechSynthesizer');
            expect(request.headers['authorization'], 'Bearer test-key');
            expect(jsonDecode(request.body), {
              'model': 'qwen-audio-3.1-tts-flash',
              'input': {
                'text': '你好。',
                'voice': 'longanhuan_v3.1',
                'format': 'wav',
                'sample_rate': 24000,
              },
            });
            return http.Response(
                jsonEncode({
                  'output': {
                    'audio': {
                      'data': '',
                      'url': 'http://$audioHost$signedPath'
                    },
                    'finish_reason': 'stop',
                  },
                  'request_id': 'synthesis-request',
                }),
                200);
          }
          expect(request.url.toString(), 'https://$audioHost$signedPath');
          expect(request.headers['authorization'], isNull);
          return http.Response.bytes([1, 2, 3], 200);
        }),
      );

      final speech = await service.synthesizeSpeech('你好。');
      expect(speech.bytes, [1, 2, 3]);
      expect(speech.contentType, 'audio/wav');
      expect(methods, ['POST', 'GET']);
    });

    test('rejects an unsigned host substitution before attempting download',
        () async {
      final service = CloudSpeechService(
        httpClient: _FakeHttpClient((request) async {
          expect(request.method, 'POST');
          return http.Response(
              jsonEncode({
                'output': {
                  'audio': {'url': 'http://$audioHost.example.com/audio.wav'},
                },
              }),
              200);
        }),
      );

      await expectLater(service.synthesizeSpeech('你好。'),
          throwsA(predicate((error) => error.toString().contains('可用的音频链接'))));
    });

    for (final statusCode in [200, 403]) {
      test('reports the provider error and request ID from HTTP $statusCode',
          () async {
        final service = CloudSpeechService(
          httpClient: _FakeHttpClient((request) async {
            expect(request.method, 'POST');
            return http.Response(
                jsonEncode({
                  'code': 'AccessDenied',
                  'message': 'Workspace access denied for test-key. '
                      'https://$audioHost$signedPath',
                  'request_id': 'provider-request',
                }),
                statusCode);
          }),
        );

        await expectLater(
          service.synthesizeSpeech('你好。'),
          throwsA(predicate((error) {
            final message = error.toString();
            return message.contains('AccessDenied') &&
                message.contains('Workspace access denied') &&
                message.contains('provider-request') &&
                !message.contains('test-key') &&
                !message.contains('Signature=');
          })),
        );
      });
    }
  });

  group('Qwen Token Plan', () {
    const id = 'qwen-speech';
    const audioHost = 'dashscope-result-bj.oss-cn-beijing.aliyuncs.com';

    test('batch ASR uses the token-plan host without a workspace ID', () async {
      appSettingsController.debugReplaceSettings(
        AppSettings.defaults().copyWith(
          appLanguage: 'zh',
          selectedSpeechPluginByCapability: {
            SpeechPluginCapability.batchAsr.id: id,
          },
          speechPluginApiKeysByPluginId: const {id: 'sk-sp-test'},
          speechPluginSettingsByPluginId: const {
            id: {'billing_mode': 'token_plan'},
          },
        ),
      );
      final directory = await Directory.systemTemp.createTemp('token-asr-');
      addTearDown(() => directory.delete(recursive: true));
      final audio = await File('${directory.path}/recording.wav')
          .writeAsBytes([1, 2, 3, 4]);

      final service = CloudSpeechService(
        httpClient: _FakeHttpClient((request) async {
          expect(request.method, 'POST');
          expect(
            request.url.toString(),
            'https://token-plan.cn-beijing.maas.aliyuncs.com'
            '/api/v1/services/aigc/multimodal-generation/generation',
          );
          expect(request.headers['authorization'], 'Bearer sk-sp-test');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['model'], 'qwen-audio-3.0-asr-flash');
          expect(body['parameters'], {'format': 'wav'});
          return http.Response(
            jsonEncode({
              'output': {'text': '你好'}
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );

      expect(await service.transcribeAudio(audio), '你好');
    });

    test('TTS uses token-plan defaults and upgrades the signed audio URL',
        () async {
      appSettingsController.debugReplaceSettings(
        AppSettings.defaults().copyWith(
          selectedSpeechPluginByCapability: {
            SpeechPluginCapability.tts.id: id,
          },
          speechPluginApiKeysByPluginId: const {id: 'sk-sp-test'},
          speechPluginSettingsByPluginId: const {
            id: {'billing_mode': 'token_plan'},
          },
        ),
      );
      const signedPath = '/speech/token.wav?Signature=a%2Bb&Expires=1';
      final methods = <String>[];
      final service = CloudSpeechService(
        httpClient: _FakeHttpClient((request) async {
          methods.add(request.method);
          if (request.method == 'POST') {
            expect(
              request.url.toString(),
              'https://token-plan.cn-beijing.maas.aliyuncs.com'
              '/api/v1/services/audio/tts/SpeechSynthesizer',
            );
            expect(jsonDecode(request.body), {
              'model': 'qwen-audio-3.0-tts-plus',
              'input': {
                'text': '你好。',
                'voice': 'longanhuan_v3.6',
                'format': 'wav',
                'sample_rate': 22050,
              },
            });
            return http.Response(
              jsonEncode({
                'output': {
                  'audio': {'url': 'http://$audioHost$signedPath'},
                },
              }),
              200,
            );
          }
          expect(request.url.toString(), 'https://$audioHost$signedPath');
          return http.Response.bytes([7, 8], 200);
        }),
      );

      final speech = await service.synthesizeSpeech('你好。');
      expect(speech.bytes, [7, 8]);
      expect(methods, ['POST', 'GET']);
    });

    test('respects an explicitly configured Token Plan model and voice',
        () async {
      appSettingsController.debugReplaceSettings(
        AppSettings.defaults().copyWith(
          selectedSpeechPluginByCapability: {
            SpeechPluginCapability.tts.id: id,
          },
          speechPluginApiKeysByPluginId: const {id: 'sk-sp-test'},
          speechPluginSettingsByPluginId: const {
            id: {
              'billing_mode': 'token_plan',
              'tts_model': 'qwen-audio-custom',
              'voice': 'custom-voice',
            },
          },
        ),
      );
      final service = CloudSpeechService(
        httpClient: _FakeHttpClient((request) async {
          if (request.method == 'POST') {
            expect(jsonDecode(request.body), {
              'model': 'qwen-audio-custom',
              'input': {
                'text': '你好。',
                'voice': 'custom-voice',
                'format': 'wav',
                'sample_rate': 22050,
              },
            });
            return http.Response(
              jsonEncode({
                'output': {
                  'audio': {'url': 'https://$audioHost/audio.wav'},
                },
              }),
              200,
            );
          }
          return http.Response.bytes([1], 200);
        }),
      );

      await service.synthesizeSpeech('你好。');
    });

    test('workspace mode still requires a workspace ID', () async {
      appSettingsController.debugReplaceSettings(
        AppSettings.defaults().copyWith(
          appLanguage: 'zh',
          selectedSpeechPluginByCapability: {
            SpeechPluginCapability.batchAsr.id: id,
          },
          speechPluginApiKeysByPluginId: const {id: 'sk-test'},
          speechPluginSettingsByPluginId: const {
            id: {'billing_mode': 'workspace'},
          },
        ),
      );
      final directory = await Directory.systemTemp.createTemp('ws-asr-');
      addTearDown(() => directory.delete(recursive: true));
      final audio = await File('${directory.path}/recording.wav')
          .writeAsBytes([1, 2, 3, 4]);
      final service = CloudSpeechService(
        httpClient: _FakeHttpClient((_) async => fail('missing workspace')),
      );

      await expectLater(
        service.transcribeAudio(audio),
        throwsA(predicate(
          (error) => error.toString().contains('业务空间 ID'),
        )),
      );
    });
  });

  group('Qwen Harness MCP', () {
    const id = 'qwen-speech';
    const ttsEndpoint =
        'https://dashscope.aliyuncs.com/api/v1/mcps/TextGenerateSpeech/mcp';
    const audioHost = 'dashscope-result-bj.oss-cn-beijing.aliyuncs.com';
    const ttsTool = <String, dynamic>{
      'name': 'text_to_speech',
      'description': 'Synthesize text into speech audio',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'text': {'type': 'string'},
          'voice': {'type': 'string'},
          'format': {'type': 'string'},
        },
        'required': ['text'],
      },
    };

    test('batch ASR reports Harness MCP as unsupported', () async {
      appSettingsController.debugReplaceSettings(
        AppSettings.defaults().copyWith(
          appLanguage: 'zh',
          selectedSpeechPluginByCapability: {
            SpeechPluginCapability.batchAsr.id: id,
          },
          speechPluginApiKeysByPluginId: const {id: 'sk-test'},
          speechPluginSettingsByPluginId: const {
            id: {'billing_mode': 'harness_mcp'},
          },
        ),
      );
      final directory = await Directory.systemTemp.createTemp('harness-asr-');
      addTearDown(() => directory.delete(recursive: true));
      final audio = await File('${directory.path}/recording.wav')
          .writeAsBytes([1, 2, 3, 4]);
      final service = CloudSpeechService(
        httpClient:
            _FakeHttpClient((_) async => fail('must not call the MCP server')),
      );

      await expectLater(
        service.transcribeAudio(audio),
        throwsA(predicate(
          (error) => error.toString().contains('Harness MCP 赠送额度仅支持语音合成'),
        )),
      );
    });

    test('TTS uses Harness MCP and downloads the returned audio', () async {
      appSettingsController.debugReplaceSettings(
        AppSettings.defaults().copyWith(
          selectedSpeechPluginByCapability: {
            SpeechPluginCapability.tts.id: id,
          },
          speechPluginApiKeysByPluginId: const {id: 'sk-test'},
          speechPluginSettingsByPluginId: const {
            id: {
              'billing_mode': 'harness_mcp',
              'voice': 'custom-voice',
            },
          },
        ),
      );
      final methods = <String>[];
      final service = CloudSpeechService(
        httpClient: _FakeHttpClient((request) async {
          methods.add(request.method);
          if (request.method == 'GET') {
            expect(request.url.toString(), 'https://$audioHost/audio.wav');
            return http.Response.bytes([7, 8], 200);
          }
          return _mcpResponse(
            request,
            endpoint: ttsEndpoint,
            tool: ttsTool,
            onCall: (arguments) {
              expect(arguments['text'], '你好。');
              expect(arguments['voice'], 'custom-voice');
              expect(arguments['format'], 'wav');
            },
            callResult: {
              'content': [
                {
                  'type': 'text',
                  'text': jsonEncode({
                    'output': {
                      'audio': {'url': 'https://$audioHost/audio.wav'},
                    },
                  }),
                },
              ],
            },
          );
        }),
      );

      final speech = await service.synthesizeSpeech('你好。');
      expect(speech.bytes, [7, 8]);
      expect(methods, ['POST', 'POST', 'POST', 'POST', 'GET']);
    });

    test('rejects sk-sp keys with a clear message', () async {
      appSettingsController.debugReplaceSettings(
        AppSettings.defaults().copyWith(
          appLanguage: 'zh',
          selectedSpeechPluginByCapability: {
            SpeechPluginCapability.tts.id: id,
          },
          speechPluginApiKeysByPluginId: const {id: 'sk-sp-test'},
          speechPluginSettingsByPluginId: const {
            id: {'billing_mode': 'harness_mcp'},
          },
        ),
      );
      final service = CloudSpeechService(
        httpClient:
            _FakeHttpClient((_) async => fail('must not call the MCP server')),
      );

      await expectLater(
        service.synthesizeSpeech('你好'),
        throwsA(predicate(
          (error) => error.toString().contains('Harness MCP 需要使用 sk- 开头'),
        )),
      );
    });
  });

  test('bridge local synthesizeSpeech uses bridge model voice binding',
      () async {
    late Map<String, dynamic> body;
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        ttsProvider: TtsProvider.bridgeLocal,
      ),
    );

    final service = CloudSpeechService(
      httpClient: _FakeHttpClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/v1/audio/speech');
        body = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response.bytes(
          [1, 2, 3],
          200,
          headers: {'content-type': 'audio/wav'},
        );
      }),
    );

    await service.synthesizeSpeech('Reply for call mode');

    expect(body['input'], 'Reply for call mode');
    expect(body.containsKey('voice'), isFalse);
    expect(body.containsKey('stream'), isFalse);
  });

  test('bridge local synthesizeSpeech forwards streaming preference', () async {
    late Map<String, dynamic> body;
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        ttsProvider: TtsProvider.bridgeLocal,
        bridgeLocalTtsStreaming: true,
      ),
    );

    final service = CloudSpeechService(
      httpClient: _FakeHttpClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/v1/audio/speech');
        body = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'data': {
              'stream_url': '/v1/audio/speech/streams/test-token',
              'content_type': 'audio/wav',
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final speech = await service.synthesizeSpeech('Reply for call mode');

    expect(body['stream'], isTrue);
    expect(speech.streamUrl,
        'http://127.0.0.1:8787/v1/audio/speech/streams/test-token');
  });

  test('bridge local synthesizeSpeech strips emoji unsupported by lexicon',
      () async {
    late Map<String, dynamic> body;
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(ttsProvider: TtsProvider.bridgeLocal),
    );

    final service = CloudSpeechService(
      httpClient: _FakeHttpClient((request) async {
        body = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response.bytes(
          [1, 2, 3],
          200,
          headers: {'content-type': 'audio/wav'},
        );
      }),
    );

    await service.synthesizeSpeech('Why ❓ now');

    expect(body['input'], 'Why now');
  });

  test('speech plugin tts uses configured model field', () async {
    late Map<String, dynamic> body;
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        installedSpeechPlugins: const [
          {
            'installed_at': '2026-01-01T00:00:00.000Z',
            'manifest': {
              'id': 'volcengine-ark-tts',
              'name': 'Volcengine Ark TTS',
              'vendor': 'volcengine',
              'version': '0.1.0',
              'capabilities': ['speech.tts'],
              'transport': 'openai_compatible',
              'capability_configs': {
                'speech.tts': {
                  'transport': 'openai_compatible',
                  'base_url': 'https://ark.cn-beijing.volces.com/api/v3',
                  'model': 'doubao-tts-test',
                  'path': '/audio/speech',
                },
              },
            },
          },
        ],
        selectedSpeechPluginByCapability: const {
          'speech.tts': 'volcengine-ark-tts',
        },
        speechPluginApiKeysByPluginId: const {
          'volcengine-ark-tts': 'test-key',
        },
      ),
    );

    final service = CloudSpeechService(
      httpClient: _FakeHttpClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.toString(),
            'https://ark.cn-beijing.volces.com/api/v3/audio/speech');
        expect(request.headers['authorization'], 'Bearer test-key');
        body = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response.bytes(
          [1, 2, 3],
          200,
          headers: {'content-type': 'audio/wav'},
        );
      }),
    );

    await service.synthesizeSpeech('hello');

    expect(body['model'], 'doubao-tts-test');
  });

  test('OpenAI-compatible TTS plugin sends its configured voice', () async {
    late Map<String, dynamic> body;
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        installedSpeechPlugins: [
          {
            'installed_at': '2026-01-01T00:00:00.000Z',
            'manifest': openAiCompatibleSpeechManifest.toJson(),
          },
        ],
        selectedSpeechPluginByCapability: const {
          'speech.tts': 'openai-compatible-speech',
        },
        speechPluginApiKeysByPluginId: const {
          'openai-compatible-speech': 'test-key',
        },
        speechPluginSettingsByPluginId: const {
          'openai-compatible-speech': {
            'resource_id': 'nova',
            'tts_model': 'custom-tts-model',
          },
        },
      ),
    );

    final service = CloudSpeechService(
      httpClient: _FakeHttpClient((request) async {
        expect(
            request.url.toString(), 'https://api.openai.com/v1/audio/speech');
        expect(request.headers['authorization'], 'Bearer test-key');
        body = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response.bytes(
          [1, 2, 3],
          200,
          headers: {'content-type': 'audio/wav'},
        );
      }),
    );

    await service.synthesizeSpeech('Hello');

    expect(body, {
      'model': 'custom-tts-model',
      'input': 'Hello',
      'voice': 'nova',
      'response_format': 'wav',
    });
  });

  test('speech plugin tts allows app setting model override', () async {
    late Map<String, dynamic> body;
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        installedSpeechPlugins: const [
          {
            'installed_at': '2026-01-01T00:00:00.000Z',
            'manifest': {
              'id': 'volcengine-ark-tts',
              'name': 'Volcengine Ark TTS',
              'vendor': 'volcengine',
              'version': '0.1.0',
              'setting_fields': [
                {
                  'key': 'model',
                  'label': 'Ark endpoint ID',
                  'required': true,
                  'capabilities': ['speech.tts'],
                },
              ],
              'capabilities': ['speech.tts'],
              'transport': 'openai_compatible',
              'capability_configs': {
                'speech.tts': {
                  'transport': 'openai_compatible',
                  'base_url': 'https://ark.cn-beijing.volces.com/api/v3',
                  'model': 'placeholder-model',
                  'path': '/audio/speech',
                },
              },
            },
          },
        ],
        selectedSpeechPluginByCapability: const {
          'speech.tts': 'volcengine-ark-tts',
        },
        speechPluginApiKeysByPluginId: const {
          'volcengine-ark-tts': 'test-key',
        },
        speechPluginSettingsByPluginId: const {
          'volcengine-ark-tts': {
            'model': 'ep-production-tts',
          },
        },
      ),
    );

    final service = CloudSpeechService(
      httpClient: _FakeHttpClient((request) async {
        body = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response.bytes(
          [1, 2, 3],
          200,
          headers: {'content-type': 'audio/wav'},
        );
      }),
    );

    await service.synthesizeSpeech('hello');

    expect(body['model'], 'ep-production-tts');
  });

  test('speech plugin batch asr uses configured model field', () async {
    final file =
        File('${Directory.systemTemp.path}/cloud-speech-service-test.wav');
    await file.writeAsBytes([1, 2, 3]);
    addTearDown(() async {
      if (await file.exists()) {
        await file.delete();
      }
    });

    late Uri requestUri;
    late String authorization;
    late List<int> requestBytes;
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        installedSpeechPlugins: const [
          {
            'installed_at': '2026-01-01T00:00:00.000Z',
            'manifest': {
              'id': 'volcengine-ark-batch-asr',
              'name': 'Volcengine Ark Batch ASR',
              'vendor': 'volcengine',
              'version': '0.1.0',
              'capabilities': ['speech.batch_asr'],
              'transport': 'openai_compatible',
              'capability_configs': {
                'speech.batch_asr': {
                  'transport': 'openai_compatible',
                  'base_url': 'https://ark.cn-beijing.volces.com/api/v3',
                  'model': 'doubao-asr-test',
                  'path': '/audio/transcriptions',
                },
              },
            },
          },
        ],
        selectedSpeechPluginByCapability: const {
          'speech.batch_asr': 'volcengine-ark-batch-asr',
        },
        speechPluginApiKeysByPluginId: const {
          'volcengine-ark-batch-asr': 'test-key',
        },
      ),
    );

    final service = CloudSpeechService(
      httpClient: _FakeHttpClient((request) async {
        requestUri = request.url;
        authorization = request.headers['authorization'] ?? '';
        requestBytes = request.bodyBytes;
        return http.Response(
          jsonEncode({'text': 'ok'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final result = await service.transcribeAudio(file);

    expect(result, 'ok');
    expect(
      requestUri.toString(),
      'https://ark.cn-beijing.volces.com/api/v3/audio/transcriptions',
    );
    expect(authorization, 'Bearer test-key');
    expect(utf8.decode(requestBytes), contains('name="model"'));
    expect(utf8.decode(requestBytes), contains('doubao-asr-test'));
  });

  test('speech plugin batch asr uses configured resource ID in async requests',
      () async {
    final file =
        File('${Directory.systemTemp.path}/cloud-speech-service-test.wav');
    await file.writeAsBytes([1, 2, 3]);
    addTearDown(() async {
      if (await file.exists()) {
        await file.delete();
      }
    });

    late Map<String, dynamic> body;
    late Map<String, String> headers;
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        installedSpeechPlugins: const [
          {
            'installed_at': '2026-01-01T00:00:00.000Z',
            'manifest': {
              'id': 'volcengine-async-batch-asr',
              'name': 'Volcengine Async Batch ASR',
              'version': '0.1.0',
              'capabilities': ['speech.batch_asr'],
              'capability_configs': {
                'speech.batch_asr': {
                  'base_url': 'https://openspeech.bytedance.com',
                  'model': 'vc.async.default',
                  'path': '/api/v3/submit',
                  'request_content_type': 'application/json',
                  'extra_headers': {
                    'X-Api-Resource-Id': r'${resource_id}',
                  },
                  'request_body': {
                    'resource_id': r'${resource_id}',
                    'model': r'${model}',
                    'audio': r'${audio_data_uri}',
                  },
                },
              },
              'setting_fields': [
                {
                  'key': 'resource_id',
                  'label': 'Resource ID',
                  'required': true,
                  'capabilities': ['speech.batch_asr'],
                },
              ],
            },
          },
        ],
        selectedSpeechPluginByCapability: const {
          'speech.batch_asr': 'volcengine-async-batch-asr',
        },
        speechPluginApiKeysByPluginId: const {
          'volcengine-async-batch-asr': 'test-key',
        },
        speechPluginSettingsByPluginId: const {
          'volcengine-async-batch-asr': {
            'resource_id': 'vc.async.authorized',
          },
        },
      ),
    );

    final service = CloudSpeechService(
      httpClient: _FakeHttpClient((request) async {
        headers = request.headers;
        body = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({'text': 'ok'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final result = await service.transcribeAudio(file);

    expect(result, 'ok');
    expect(headers['x-api-resource-id'], 'vc.async.authorized');
    expect(body['resource_id'], 'vc.async.authorized');
    expect(body['model'], 'vc.async.default');
  });

  test('legacy Volcengine batch ASR submits with documented authorization',
      () async {
    final file =
        File('${Directory.systemTemp.path}/cloud-speech-service-test.wav');
    await file.writeAsBytes([1, 2, 3]);
    addTearDown(() async {
      if (await file.exists()) {
        await file.delete();
      }
    });

    late http.Request request;
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        installedSpeechPlugins: const [
          {
            'installed_at': '2026-01-01T00:00:00.000Z',
            'manifest': {
              'id': 'doubao-batch-asr',
              'name': 'Doubao Batch ASR',
              'version': '0.3.0',
              'capabilities': ['speech.batch_asr'],
              'setting_fields': [
                {
                  'key': 'model',
                  'label': 'APPID',
                  'required': true,
                  'capabilities': ['speech.batch_asr'],
                },
              ],
              'capability_configs': {
                'speech.batch_asr': {
                  'base_url': 'https://openspeech.bytedance.com',
                  'auth_header': 'Authorization',
                  'auth_scheme': 'Bearer;',
                  'path':
                      r'/api/v1/vc/submit?appid=${model}&language=${language}',
                  'request_content_type': 'audio/wav',
                },
              },
            },
          },
        ],
        selectedSpeechPluginByCapability: const {
          'speech.batch_asr': 'doubao-batch-asr',
        },
        speechPluginApiKeysByPluginId: const {
          'doubao-batch-asr': 'test-access-token',
        },
        speechPluginSettingsByPluginId: const {
          'doubao-batch-asr': {
            'model': '4701558018',
            'resource_id': 'zh-CN',
          },
        },
      ),
    );

    final service = CloudSpeechService(
      httpClient: _FakeHttpClient((nextRequest) async {
        request = nextRequest;
        return http.Response('denied', 403);
      }),
    );

    await expectLater(
      service.transcribeAudio(file),
      throwsA(isA<Exception>()),
    );

    expect(
      request.url.toString(),
      'https://openspeech.bytedance.com/api/v1/vc/submit?appid=4701558018&language=zh-CN',
    );
    expect(request.headers['authorization'], 'Bearer; test-access-token');
    expect(request.headers['content-type'], 'audio/wav');
  });

  test('legacy Volcengine batch ASR reads wrapped utterances from polling',
      () async {
    final file =
        File('${Directory.systemTemp.path}/cloud-speech-service-test.wav');
    await file.writeAsBytes([1, 2, 3]);
    addTearDown(() async {
      if (await file.exists()) {
        await file.delete();
      }
    });

    var requestCount = 0;
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        installedSpeechPlugins: const [
          {
            'installed_at': '2026-01-01T00:00:00.000Z',
            'manifest': {
              'id': 'doubao-batch-asr',
              'name': 'Doubao Batch ASR',
              'version': '0.3.0',
              'capabilities': ['speech.batch_asr'],
              'capability_configs': {
                'speech.batch_asr': {
                  'base_url': 'https://openspeech.bytedance.com',
                  'auth_header': 'Authorization',
                  'auth_scheme': 'Bearer;',
                  'path':
                      r'/api/v1/vc/submit?appid=${model}&language=${language}',
                  'poll_path': r'/api/v1/vc/query?appid=${model}&id=${task_id}',
                  'request_content_type': 'audio/wav',
                  'response_text_path': 'utterances.0.text',
                },
              },
            },
          },
        ],
        selectedSpeechPluginByCapability: const {
          'speech.batch_asr': 'doubao-batch-asr',
        },
        speechPluginApiKeysByPluginId: const {
          'doubao-batch-asr': 'test-access-token',
        },
        speechPluginSettingsByPluginId: const {
          'doubao-batch-asr': {
            'model': '4701558018',
          },
        },
      ),
    );

    final service = CloudSpeechService(
      httpClient: _FakeHttpClient((request) async {
        requestCount++;
        if (requestCount == 1) {
          return http.Response(jsonEncode({'id': 'task-id'}), 200);
        }
        return http.Response(
          jsonEncode({
            'code': 0,
            'data': {
              'utterances': [
                {'text': 'recognized text'},
              ],
            },
          }),
          200,
        );
      }),
    );

    await expectLater(
        service.transcribeAudio(file), completion('recognized text'));
  });
}

class _RecordingSocket implements BridgeRealtimeSocket {
  final _messages = StreamController<Uint8List>();
  final frames = <Uint8List>[];
  bool closed = false;

  @override
  Stream<Uint8List> get messages => _messages.stream;

  @override
  void add(dynamic data) {
    final frame = data as Uint8List;
    frames.add(frame);
    if (frames.length == 1) {
      _emit(const {});
    } else if (frame[1] & 0x2 != 0) {
      _emit(const {
        'result': {'text': '你好'}
      });
      _emit(const {
        'result': {'text': '你好，世界。'}
      }, isLast: true);
    }
  }

  void _emit(Map<String, dynamic> data, {bool isLast = false}) {
    final payload = gzip.encode(utf8.encode(jsonEncode(data)));
    final header = ByteData(12)
      ..setUint8(0, 0x11)
      ..setUint8(1, isLast ? 0x93 : 0x91)
      ..setUint8(2, 0x11)
      ..setInt32(4, isLast ? -3 : 1)
      ..setUint32(8, payload.length);
    _messages
        .add(Uint8List.fromList([...header.buffer.asUint8List(), ...payload]));
  }

  @override
  Future<void> close() async {
    closed = true;
    await _messages.close();
  }
}

http.Response _mcpResponse(
  http.Request request, {
  required String endpoint,
  required Map<String, dynamic> tool,
  required Map<String, dynamic> callResult,
  void Function(Map<String, dynamic> arguments)? onCall,
}) {
  expect(request.url.toString(), endpoint);
  expect(request.headers['authorization'], 'Bearer sk-test');
  final body = jsonDecode(request.body) as Map<String, dynamic>;
  switch (body['method']) {
    case 'initialize':
      return http.Response(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': body['id'],
          'result': {
            'protocolVersion': '2025-06-18',
            'capabilities': <String, dynamic>{},
            'serverInfo': {'name': 'test'},
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    case 'notifications/initialized':
      return http.Response('', 202);
    case 'tools/list':
      return http.Response(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': body['id'],
          'result': {
            'tools': [tool],
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    case 'tools/call':
      final params = body['params'] as Map<String, dynamic>;
      onCall?.call(params['arguments'] as Map<String, dynamic>);
      return http.Response(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': body['id'],
          'result': callResult,
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
  }
  fail('unexpected MCP method: ${body['method']}');
}

class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this._handler);

  final Future<http.Response> Function(http.Request request) _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final nextRequest = http.Request(request.method, request.url)
      ..headers.addAll(request.headers);
    if (request is http.Request) {
      nextRequest.body = request.body;
      nextRequest.encoding = request.encoding;
    } else {
      nextRequest.bodyBytes = await request.finalize().toBytes();
    }
    final response = await _handler(nextRequest);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
      reasonPhrase: response.reasonPhrase,
      request: request,
    );
  }
}
