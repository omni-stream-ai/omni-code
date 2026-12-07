import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/plugins/speech_plugin_models.dart';
import 'package:omni_code/src/plugins/speech_plugin_registry.dart';
import 'package:omni_code/src/screens/speech_settings_screen.dart';
import 'package:omni_code/src/services/audio_recording_service.dart';
import 'package:omni_code/src/settings/app_settings.dart';
import 'package:omni_code/src/settings/app_settings_store.dart';
import 'package:omni_code/src/theme/app_theme.dart';
import 'package:record/record.dart';

void main() {
  setUp(() {
    appSettingsController.debugReplaceStore(_MemoryAppSettingsStore());
    appSettingsController.debugReplaceSettings(AppSettings.defaults());
  });

  testWidgets('Qwen setup opens with links for Beijing credentials',
      (tester) async {
    const launcherChannel = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger = tester.binding.defaultBinaryMessenger;
    final openedUrls = <String>[];
    messenger.setMockMethodCallHandler(launcherChannel, (call) async {
      expect(call.method, 'launch');
      openedUrls.add(call.arguments['url'] as String);
      return true;
    });
    addTearDown(
        () => messenger.setMockMethodCallHandler(launcherChannel, null));
    tester.binding.platformDispatcher.localesTestValue = const [Locale('zh')];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(appLanguage: 'zh'),
    );

    final id = qwenSpeechManifest.id;
    await tester.pumpWidget(_TestApp(
      home: SpeechSettingsScreen(
        speechPluginRegistry: _testSpeechPluginRegistry(),
        pluginId: id,
        pluginEntry: builtInSpeechPluginRepositoryEntries.singleWhere(
          (entry) => entry.id == id,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(MarkdownBody),
        matching: find.textContaining('查看如何获取业务空间 ID', findRichText: true),
      ),
      findsOneWidget,
    );
    final getApiKey = find.text('获取 API Key');
    await tester.ensureVisible(getApiKey);
    await tester.tap(getApiKey);
    await tester.pumpAndSettle();
    expect(openedUrls, [
      'https://bailian.console.aliyun.com/cn-beijing/model/settings/api-key',
    ]);
  });

  testWidgets('Qwen offers Token Plan as an explicit billing mode',
      (tester) async {
    await _useTallTestViewport(tester);
    final id = qwenSpeechManifest.id;
    appSettingsController.debugReplaceSettings(AppSettings.defaults().copyWith(
      appLanguage: 'zh',
      speechPluginApiKeysByPluginId: {id: 'sk-sp-test'},
      speechPluginSettingsByPluginId: {
        id: {'billing_mode': 'token_plan'},
      },
    ));
    await tester.pumpWidget(_TestApp(
      home: SpeechSettingsScreen(
        speechPluginRegistry: _testSpeechPluginRegistry(),
        pluginId: id,
        pluginEntry: builtInSpeechPluginRepositoryEntries.singleWhere(
          (entry) => entry.id == id,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(
      find.byKey(ValueKey('speech-plugin-field-$id-billing_mode')),
      findsOneWidget,
    );
    expect(find.text('Token 套餐'), findsWidgets);
    expect(find.text('业务空间 ID'), findsOneWidget);
    expect(find.text('业务空间 ID *'), findsNothing);
  });

  testWidgets('Qwen offers Harness MCP without requiring a workspace ID',
      (tester) async {
    await _useTallTestViewport(tester);
    final id = qwenSpeechManifest.id;
    appSettingsController.debugReplaceSettings(AppSettings.defaults().copyWith(
      appLanguage: 'zh',
      speechPluginApiKeysByPluginId: {id: 'sk-test'},
      speechPluginSettingsByPluginId: {
        id: {'billing_mode': 'harness_mcp'},
      },
    ));
    await tester.pumpWidget(_TestApp(
      home: SpeechSettingsScreen(
        speechPluginRegistry: _testSpeechPluginRegistry(),
        pluginId: id,
        pluginEntry: builtInSpeechPluginRepositoryEntries.singleWhere(
          (entry) => entry.id == id,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Harness MCP（赠送额度）'), findsWidgets);
    expect(
      find.byKey(ValueKey('speech-plugin-field-$id-tool_name')),
      findsOneWidget,
    );
    expect(find.text('MCP 工具名'), findsOneWidget);
    expect(find.text('业务空间 ID'), findsOneWidget);
    expect(find.text('业务空间 ID *'), findsNothing);
  });

  testWidgets('Qwen opens all three tests directly from the plugin page',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final id = qwenSpeechManifest.id;
    appSettingsController.debugReplaceSettings(AppSettings.defaults().copyWith(
      speechPluginApiKeysByPluginId: {id: 'test-key'},
      speechPluginSettingsByPluginId: {
        id: {'workspace_id': 'test-workspace'},
      },
    ));
    final availableTools = <String>{};
    final checkedTools = <String>[];
    await tester.pumpWidget(_TestApp(
      home: SpeechSettingsScreen(
        speechPluginRegistry: _testSpeechPluginRegistry(),
        pluginId: id,
        pluginEntry: builtInSpeechPluginRepositoryEntries.singleWhere(
          (entry) => entry.id == id,
        ),
        debugAudioRecordingServiceFactory: () => AudioRecordingService(
          recorder: _InactiveAudioRecorder(),
          debugLinuxToolAvailable: (tool) async {
            checkedTools.add(tool);
            return availableTools.contains(tool);
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();

    Future<void> testRecording(String test, String button) async {
      await tester.tap(find.widgetWithText(OutlinedButton, test));
      await tester.pumpAndSettle();
      final start = find.widgetWithText(FilledButton, button);
      expect(tester.widget<FilledButton>(start).onPressed, isNotNull);
      await tester.tap(start);
      await tester.pumpAndSettle();
    }

    final dialog = find.byType(AlertDialog);
    Finder feedback(String text) => find.descendant(
          of: dialog,
          matching: find.textContaining(text),
        );

    await testRecording('Test Realtime ASR', 'Start');
    expect(checkedTools, ['parecord']);
    expect(feedback('missing or unavailable (parecord)'), findsOneWidget);
    expect(feedback('sudo apt install pulseaudio-utils'), findsOneWidget);
    expect(feedback('ProcessException'), findsNothing);
    await tester.tap(find.widgetWithText(TextButton, 'Close'));
    await tester.pumpAndSettle();

    availableTools.add('parecord');
    checkedTools.clear();
    await testRecording('Test Batch ASR', 'Record');
    expect(checkedTools, ['parecord', 'ffmpeg']);
    expect(feedback('missing or unavailable (ffmpeg)'), findsOneWidget);
    expect(feedback('sudo apt install ffmpeg'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(OutlinedButton, 'Test TTS'));
    await tester.pumpAndSettle();
    expect(feedback('Test TTS'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Play'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Close'));
    await tester.pumpAndSettle();
    expect(appSettingsController.settings.selectedSpeechPluginByCapability,
        isEmpty);
  });

  testWidgets('Doubao opens with shared ASR and both playback fields visible',
      (tester) async {
    await _useTallTestViewport(tester);
    final id = doubaoSpeechManifest.id;
    final entry = builtInSpeechPluginRepositoryEntries.singleWhere(
      (item) => item.id == id,
    );
    appSettingsController.debugReplaceSettings(AppSettings.defaults().copyWith(
      speechPluginApiKeysByPluginId: {id: 'shared-key'},
      speechPluginSettingsByPluginId: {
        id: {'resource_id': 'volc.seedasr.sauc.duration'},
      },
    ));
    await tester.pumpWidget(_TestApp(
      home: SpeechSettingsScreen(
        speechPluginRegistry: _testSpeechPluginRegistry(),
        pluginId: id,
        pluginEntry: entry,
      ),
    ));
    await tester.pumpAndSettle();

    Finder field(String key) =>
        find.byKey(ValueKey('speech-plugin-field-$id-$key'));
    expect(field('resource_id'), findsOneWidget);
    expect(field('tts_model'), findsOneWidget);
    expect(field('voice'), findsOneWidget);
    final activationPicker =
        find.byType(DropdownButtonFormField<SpeechPluginCapability>);
    final activation =
        tester.widget<DropdownButtonFormField<SpeechPluginCapability>>(
            activationPicker);
    expect(activation.initialValue, SpeechPluginCapability.realtimeAsr);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Test Batch ASR'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(FilledButton, 'Record'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Test TTS'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Fill in the required settings before testing.'),
        findsOneWidget);
    expect(field('resource_id'), findsOneWidget);
    expect(field('tts_model'), findsOneWidget);
    expect(field('voice'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pumpAndSettle();

    await tester.ensureVisible(field('tts_model'));
    await tester.tap(field('tts_model'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Doubao TTS 2.0').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(field('voice'));
    await tester.enterText(field('voice'), 'zh_female_vv_uranus_bigtts');
    final save = find.widgetWithText(OutlinedButton, 'Save plugin settings');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(appSettingsController.settings.speechPluginSettingsByPluginId[id], {
      'resource_id': 'volc.seedasr.sauc.duration',
      'tts_model': 'seed-tts-2.0',
      'voice': 'zh_female_vv_uranus_bigtts',
    });
    expect(appSettingsController.settings.selectedSpeechPluginByCapability,
        isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Doubao opens the official voice list from mobile settings',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    tester.binding.platformDispatcher.localesTestValue = const [Locale('zh')];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(appLanguage: 'zh'),
    );
    const launcherChannel = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger = tester.binding.defaultBinaryMessenger;
    final openedUrls = <String>[];
    messenger.setMockMethodCallHandler(launcherChannel, (call) async {
      expect(call.method, 'launch');
      openedUrls.add(call.arguments['url'] as String);
      return true;
    });
    addTearDown(
        () => messenger.setMockMethodCallHandler(launcherChannel, null));

    await tester.pumpWidget(_TestApp(
      home: SpeechSettingsScreen(
        speechPluginRegistry: _testSpeechPluginRegistry(),
        pluginId: doubaoSpeechManifest.id,
        pluginEntry: builtInSpeechPluginRepositoryEntries.singleWhere(
          (entry) => entry.id == doubaoSpeechManifest.id,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final link = find.text('查看官方音色列表');
    expect(link, findsOneWidget);
    await tester.ensureVisible(link);
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(openedUrls, [
      'https://docs.volcengine.com/docs/doubao-voice/tone-list-3?lang=zh',
    ]);
  });

  testWidgets('speech settings save the opt-in silence trimming switch',
      (tester) async {
    await _useTallTestViewport(tester);
    await tester.pumpWidget(_TestApp(home: _speechSettingsScreen()));
    await tester.pumpAndSettle();

    final row = find
        .ancestor(
          of: find.text('Trim silence before upload'),
          matching: find.byType(Row),
        )
        .first;
    final toggle = find.descendant(of: row, matching: find.byType(Switch));
    expect(tester.widget<Switch>(toggle).value, isFalse);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(toggle).value, isTrue);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(appSettingsController.settings.trimAsrSilence, isTrue);
  });

  testWidgets('speech save failure leaves the page open for retry',
      (tester) async {
    final store = _MemoryAppSettingsStore()..rejectWrite = true;
    appSettingsController.debugReplaceStore(store);
    await tester.pumpWidget(_TestApp(home: _speechSettingsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byType(SpeechSettingsScreen), findsOneWidget);
    expect(
        find.text(
            'The settings operation failed. Review the setting and try again.'),
        findsOneWidget);
    expect(await store.read(), isNull);
    store.rejectWrite = false;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await store.read(), isNotNull);
  });

  testWidgets('Linux supports system TTS and explains unavailable system ASR',
      (tester) async {
    await tester.pumpWidget(
      _TestApp(
        home: _speechSettingsScreen(
          debugPlatformOverride: TargetPlatform.linux,
          debugIsWebOverride: false,
        ),
      ),
    );
    await tester.pump();

    expect(
      find.text(
        'System TTS is not available on Linux yet. Choose a cloud provider to enable playback.',
      ),
      findsNothing,
    );
    expect(
      find.text(
        'System ASR is not available on Linux yet. Choose a cloud provider to enable voice input.',
      ),
      findsWidgets,
    );
  });

  testWidgets('speech settings use system defaults without route pickers',
      (tester) async {
    await tester.pumpWidget(
      _TestApp(
        home: _speechSettingsScreen(),
      ),
    );
    await tester.pump();

    expect(find.text('System default'), findsWidgets);
    expect(find.text('Route'), findsNothing);
    expect(find.text('Find plugins'), findsNothing);
    expect(find.text('Available'), findsNothing);
    expect(find.byIcon(Icons.chevron_right_rounded), findsNWidgets(3));

    await tester.tap(find.text('Realtime ASR').first);
    await tester.pumpAndSettle();

    expect(find.text('Catalog Realtime ASR'), findsOneWidget);
    expect(find.text('Install'), findsOneWidget);
  });

  testWidgets('does not show bridge local model settings', (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        ttsProvider: TtsProvider.bridgeLocal,
        asrProvider: AsrProvider.bridgeLocal,
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _speechSettingsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('LOCAL BRIDGE MODELS'), findsNothing);
    expect(find.text('TTS VOICE'), findsNothing);
  });

  testWidgets('exposes model management when the Bridge advertises speech',
      (tester) async {
    final client = BridgeClient(httpClient: _FakeHttpClient((request) async {
      if (request.url.path == '/speech') {
        return http.Response('{"data":{"root_dir":"/fixture/models"}}', 200);
      }
      return http.Response('', 404);
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(
      home: SpeechSettingsScreen(
        client: client,
        speechPluginRegistry: _testSpeechPluginRegistry(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Local Bridge Models'), findsOneWidget);
    expect(find.text('Installed models'), findsOneWidget);
  });

  testWidgets('shows plugin lifecycle fields in capability flow',
      (tester) async {
    await _useTallTestViewport(tester);
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        installedSpeechPlugins: const [
          {
            'installed_at': '2026-01-01T00:00:00.000Z',
            'manifest': {
              'id': 'doubao-tts',
              'name': 'Doubao TTS',
              'vendor': 'doubao',
              'version': '0.1.0',
              'registration_url': 'https://example.com/doubao-signup',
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
                  'model': 'ep-test',
                  'path': '/audio/speech',
                },
              },
            },
          },
        ],
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _speechSettingsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('TTS').first);
    await tester.tap(find.text('TTS').first);
    await tester.pumpAndSettle();

    expect(find.text('Doubao TTS'), findsOneWidget);
    expect(find.text('OpenAI Compatible Speech'), findsOneWidget);
    expect(find.text('Install'), findsNothing);
    expect(_pluginUseButton('Doubao TTS'), findsOneWidget);
    expect(find.text('Installed'), findsNothing);
  });

  testWidgets(
      'opens capability page and sorts installed plugins before install',
      (tester) async {
    await _useTallTestViewport(tester);
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        installedSpeechPlugins: const [
          {
            'installed_at': '2026-01-01T00:00:00.000Z',
            'manifest': {
              'id': 'installed-tts',
              'name': 'Installed TTS',
              'vendor': 'local',
              'version': '0.1.0',
              'description': 'already ready',
              'capabilities': ['speech.tts'],
              'transport': 'openai_compatible',
            },
          },
        ],
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _speechSettingsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('TTS').first);
    await tester.tap(find.text('TTS').first);
    await tester.pumpAndSettle();

    expect(
        find.text(
            'Choose system default or pick a plugin for this capability.'),
        findsOneWidget);
    expect(find.text('Installed TTS'), findsOneWidget);
    expect(find.text('OpenAI Compatible Speech'), findsOneWidget);
    expect(_pluginUseButton('Installed TTS'), findsOneWidget);
    expect(_pluginMenuButton('OpenAI Compatible Speech'), findsOneWidget);
    expect(_pluginMenuButton('Installed TTS'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('OpenAI Compatible Speech')).dy,
      lessThan(tester.getTopLeft(find.text('Installed TTS')).dy),
    );
  });

  testWidgets('disables capability test when current selection is unsupported',
      (tester) async {
    await _useTallTestViewport(tester);
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        selectedSpeechPluginByCapability: const {
          'speech.tts': 'metadata-tts',
        },
        installedSpeechPlugins: const [
          {
            'installed_at': '2026-01-01T00:00:00.000Z',
            'manifest': {
              'id': 'metadata-tts',
              'name': 'Metadata TTS',
              'vendor': 'local',
              'version': '0.1.0',
              'capabilities': ['speech.tts'],
              'transport': 'metadata_only',
              'capability_configs': {
                'speech.tts': {
                  'transport': 'metadata_only',
                },
              },
            },
          },
        ],
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _speechSettingsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('TTS').first);
    await tester.tap(find.text('TTS').first);
    await tester.pumpAndSettle();

    expect(find.text('Metadata TTS'), findsOneWidget);
  });

  testWidgets('keeps Test available for the selected plugin', (tester) async {
    await _useTallTestViewport(tester);
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        selectedSpeechPluginByCapability: const {
          'speech.tts': 'selected-tts',
        },
        installedSpeechPlugins: const [
          {
            'installed_at': '2026-01-01T00:00:00.000Z',
            'manifest': {
              'id': 'selected-tts',
              'name': 'Selected TTS',
              'vendor': 'local',
              'version': '0.1.0',
              'capabilities': ['speech.tts'],
              'transport': 'openai_compatible',
              'capability_configs': {
                'speech.tts': {
                  'transport': 'openai_compatible',
                  'base_url': 'https://example.com/v1',
                  'model': 'test-model',
                },
              },
            },
          },
        ],
      ),
    );

    await tester.pumpWidget(_TestApp(home: _speechSettingsScreen()));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('TTS').first);
    await tester.tap(find.text('TTS').first);
    await tester.pumpAndSettle();

    expect(find.text('Selected TTS'), findsOneWidget);
    await tester.tap(_pluginMenuButton('Selected TTS'));
    await tester.pumpAndSettle();

    expect(find.text('Test'), findsOneWidget);
  });

  testWidgets('tests a realtime plugin inferred from its websocket endpoint',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        selectedSpeechPluginByCapability: const {
          'speech.realtime_asr': 'doubao-realtime-asr',
        },
        speechPluginApiKeysByPluginId: const {
          'doubao-realtime-asr': 'test-api-key',
        },
        installedSpeechPlugins: const [
          {
            'installed_at': '2026-01-01T00:00:00.000Z',
            'manifest': {
              'id': 'doubao-realtime-asr',
              'name': 'Doubao Realtime ASR',
              'vendor': 'volcengine',
              'version': '0.3.0',
              'capabilities': ['speech.realtime_asr'],
              'capability_configs': {
                'speech.realtime_asr': {
                  'websocket_url':
                      'wss://openspeech.bytedance.com/api/v3/sauc/bigmodel_async',
                },
              },
            },
          },
        ],
      ),
    );

    await tester.pumpWidget(_TestApp(home: _speechSettingsScreen()));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Realtime ASR').first);
    await tester.tap(find.text('Realtime ASR').first);
    await tester.pumpAndSettle();

    await tester.tap(_pluginMenuButton('Doubao Realtime ASR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test'));
    await tester.pumpAndSettle();

    expect(find.text('Test Realtime ASR'), findsOneWidget);
    expect(
      find.text(
        'Current selection does not provide a realtime websocket endpoint, so it cannot be tested.',
      ),
      findsNothing,
    );
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Start'))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('plugin settings support dropdown options and inline test',
      (tester) async {
    await _useTallTestViewport(tester);
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        installedSpeechPlugins: const [
          {
            'installed_at': '2026-01-01T00:00:00.000Z',
            'manifest': {
              'id': 'doubao-realtime-asr',
              'name': 'Doubao Realtime ASR',
              'vendor': 'volcengine',
              'version': '0.3.0',
              'capabilities': ['speech.realtime_asr'],
              'transport': 'realtime_websocket',
              'realtime_websocket_url':
                  'wss://openspeech.bytedance.com/api/v3/sauc/bigmodel_async',
              'setting_fields': [
                {
                  'key': 'resource_id',
                  'label': 'Resource ID',
                  'required': true,
                  'capabilities': ['speech.realtime_asr'],
                  'options': [
                    {
                      'value': 'volc.bigasr.sauc.duration',
                      'label': '流式语音识别模型 2.0 - 小时版',
                      'help': 'Resource ID: volc.bigasr.sauc.duration',
                    },
                    {
                      'value': 'volc.bigasr.sauc.concurrent',
                      'label': '流式语音识别模型 2.0 - 并发版',
                      'help': 'Resource ID: volc.bigasr.sauc.concurrent',
                    },
                  ],
                },
              ],
              'capability_configs': {
                'speech.realtime_asr': {
                  'transport': 'realtime_websocket',
                  'websocket_url':
                      'wss://openspeech.bytedance.com/api/v3/sauc/bigmodel_async',
                },
              },
            },
          },
        ],
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _speechSettingsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Realtime ASR').first);
    await tester.tap(find.text('Realtime ASR').first);
    await tester.pumpAndSettle();

    expect(_pluginMenuButton('Doubao Realtime ASR'), findsOneWidget);

    await tester.tap(find.text('Doubao Realtime ASR · API Key'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'API Key'),
      'secret-key',
    );
    await tester.pumpAndSettle();

    expect(find.text('Resource ID *'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();

    expect(find.text('流式语音识别模型 2.0 - 小时版'), findsWidgets);
    expect(find.text('Resource ID: volc.bigasr.sauc.duration'), findsOneWidget);
    expect(find.text('流式语音识别模型 2.0 - 并发版'), findsOneWidget);

    await tester.tap(find.text('流式语音识别模型 2.0 - 小时版').last);
    await tester.pumpAndSettle();

    expect(_pluginMenuButton('Doubao Realtime ASR'), findsOneWidget);
  });

  testWidgets(
      'use expands config instead of selecting when plugin info missing',
      (tester) async {
    await _useTallTestViewport(tester);
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        installedSpeechPlugins: const [
          {
            'installed_at': '2026-01-01T00:00:00.000Z',
            'manifest': {
              'id': 'doubao-tts',
              'name': 'Doubao TTS',
              'vendor': 'doubao',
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
            },
          },
        ],
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _speechSettingsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('TTS').first);
    await tester.tap(find.text('TTS').first);
    await tester.pumpAndSettle();

    expect(find.text('Additional plugin settings'), findsNothing);
    expect(find.text('Start command'), findsNothing);

    await tester.tap(_pluginUseButton('Doubao TTS'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 1700));

    expect(find.text('Doubao TTS · API Key'), findsOneWidget);
    expect(find.text('Additional plugin settings'), findsOneWidget);
    expect(find.text('Start command'), findsNothing);
    expect(
      appSettingsController.settings.selectedSpeechPluginByCapability,
      isEmpty,
    );
  });

  testWidgets('does not show wake word settings', (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        callModeWakeWordEnabled: true,
        callModeWakeWords: 'legacy wake word',
      ),
    );
    await tester.pumpWidget(
      _TestApp(
        home: _speechSettingsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Require wake word'), findsNothing);
    expect(find.widgetWithText(TextField, 'Wake words'), findsNothing);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(appSettingsController.settings.callModeWakeWordEnabled, isFalse);
    expect(appSettingsController.settings.callModeWakeWords, 'hey omni');
  });
}

Future<void> _useTallTestViewport(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(800, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

SpeechSettingsScreen _speechSettingsScreen({
  TargetPlatform? debugPlatformOverride,
  bool? debugIsWebOverride,
}) {
  return SpeechSettingsScreen(
    speechPluginRegistry: _testSpeechPluginRegistry(),
    debugPlatformOverride: debugPlatformOverride,
    debugIsWebOverride: debugIsWebOverride,
  );
}

Finder _pluginUseButton(String pluginName) => find.descendant(
      of: _pluginCard(pluginName),
      matching: find.widgetWithText(TextButton, 'Use'),
    );

Finder _pluginMenuButton(String pluginName) => find.descendant(
      of: _pluginCard(pluginName),
      matching: find.byIcon(Icons.more_horiz_rounded),
    );

Finder _pluginCard(String pluginName) => find
    .ancestor(
      of: find.text(pluginName),
      matching: find.byType(Material),
    )
    .first;

SpeechPluginRegistry _testSpeechPluginRegistry() {
  return SpeechPluginRegistry(
    httpClient: _FakeHttpClient((request) async {
      return http.Response(
        jsonEncode([
          {
            'id': 'catalog-realtime-asr',
            'name': 'Catalog Realtime ASR',
            'author': 'Catalog',
            'description': 'Realtime ASR from catalog',
            'manifest_url': 'https://example.com/catalog-realtime-asr.json',
            'capabilities': ['speech.realtime_asr'],
          },
        ]),
        200,
        headers: {'content-type': 'application/json'},
      );
    }),
  );
}

class _MemoryAppSettingsStore implements AppSettingsStore {
  Map<String, Object?> _json = <String, Object?>{};
  bool rejectWrite = false;

  @override
  Future<String?> read() async {
    if (_json.isEmpty) {
      return null;
    }
    return jsonEncode(_json);
  }

  @override
  Future<void> write(String value) async {
    if (rejectWrite) throw StateError('Write rejected');
    _json = Map<String, Object?>.from(jsonDecode(value) as Map);
  }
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

class _InactiveAudioRecorder implements AudioRecorder {
  @override
  Future<bool> hasPermission({bool request = true}) async => true;

  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected recorder call ${invocation.memberName}');
}

class _TestApp extends StatelessWidget {
  const _TestApp({
    required this.home,
  });

  final Widget home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.lightTheme,
      home: home,
    );
  }
}
