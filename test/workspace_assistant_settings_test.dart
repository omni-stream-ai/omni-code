import 'dart:convert';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:omni_code/src/services/workspace_assistant_settings.dart';
import 'package:omni_code/src/settings/app_settings.dart';
import 'package:omni_code/src/settings/app_settings_store.dart';

class MemoryStore implements AppSettingsStore {
  String? data;
  bool fail = false;
  @override
  Future<String?> read() async => data;
  @override
  Future<void> write(String value) async {
    if (fail) throw StateError('Storage unavailable');
    data = value;
  }
}

class BlockingStore extends MemoryStore {
  final entered = Completer<void>();
  final release = Completer<void>();
  @override
  Future<void> write(String value) async {
    if (!entered.isCompleted) {
      entered.complete();
      await release.future;
    }
    await super.write(value);
  }
}

void main() {
  late MemoryStore store;
  setUp(() {
    store = MemoryStore();
    appSettingsController.debugReplaceStore(store);
    appSettingsController.debugReplaceSettings(AppSettings.defaults());
  });

  test('catalog only exposes credential configuration status', () {
    final settings =
        AppSettings.defaults().copyWith(whisperApiKey: 'private-asr-key');
    final catalog = WorkspaceAssistantSettings.catalog(settings);
    final key =
        catalog.singleWhere((item) => item['key'] == 'app/whisper_api_key');
    expect(key['value'], '已配置');
    expect(key['sensitive'], true);
    expect(jsonEncode(catalog), isNot(contains('private-asr-key')));
    expect(jsonEncode(WorkspaceAssistantSettings.catalog(settings)),
        jsonEncode(catalog));
  });

  test('connection changes cannot migrate a batch to another Bridge', () async {
    final result = await WorkspaceAssistantSettings.applyLocal([
      {
        'key': 'app/bridge_url',
        'before': 'http://old',
        'value': 'http://new',
        'status': 'pending'
      },
      {
        'key': 'app/theme_mode',
        'before': 'system',
        'value': 'dark',
        'status': 'pending'
      },
    ]);
    expect(result.values, everyElement('failed'));
    expect(
        appSettingsController.settings.themeMode, AppThemeModeSetting.system);
    expect(store.data, isNull);
  });

  test('confirmed local changes persist and reject stale before values',
      () async {
    final result = await WorkspaceAssistantSettings.applyLocal([
      {
        'key': 'app/theme_mode',
        'before': 'system',
        'value': 'dark',
        'status': 'pending'
      },
      {
        'key': 'app/app_language',
        'before': 'outdated',
        'value': 'en',
        'status': 'pending'
      },
    ]);
    expect(result['app/theme_mode'], 'applied');
    expect(result['app/app_language'], 'conflict');
    expect(appSettingsController.settings.themeMode, AppThemeModeSetting.dark);
    expect(jsonDecode(store.data!)['theme_mode'], 'dark');
    final restored =
        AppSettings.fromJson(jsonDecode(store.data!) as Map<String, dynamic>);
    expect(restored.themeMode, AppThemeModeSetting.dark);
  });

  test('invalid values and failed saves keep the actual current value',
      () async {
    final initial = appSettingsController.settings.themeMode;
    final invalid = await WorkspaceAssistantSettings.applyLocal([
      {
        'key': 'app/theme_mode',
        'before': 'system',
        'value': 'invented',
        'status': 'pending'
      },
    ]);
    expect(invalid['app/theme_mode'], 'failed');
    store.fail = true;
    final failed = await WorkspaceAssistantSettings.applyLocal([
      {
        'key': 'app/theme_mode',
        'before': 'system',
        'value': 'dark',
        'status': 'pending'
      },
    ]);
    expect(failed['app/theme_mode'], 'failed');
    expect(appSettingsController.settings.themeMode, initial);
    expect(store.data, isNull);
  });

  test('credentials require masked input and do not appear in the catalog',
      () async {
    final item = WorkspaceAssistantSettings.catalog()
        .singleWhere((item) => item['key'] == 'app/whisper_api_key');
    final change = {
      'key': 'app/whisper_api_key',
      'before': item['value'],
      'before_revision': item['revision'],
      'sensitive': true,
      'clear_secret': false,
      'value': 'Enter a credential',
      'status': 'pending'
    };
    final missing = await WorkspaceAssistantSettings.applyLocal([change]);
    expect(missing['app/whisper_api_key'], 'failed');
    expect(appSettingsController.settings.whisperApiKey, isEmpty);
    final saved = await WorkspaceAssistantSettings.applyLocal([change],
        secretValues: {'app/whisper_api_key': 'new-private-credential'});
    expect(saved['app/whisper_api_key'], 'applied');
    expect(
        appSettingsController.settings.whisperApiKey, 'new-private-credential');
    expect(jsonEncode(WorkspaceAssistantSettings.catalog()),
        isNot(contains('new-private-credential')));
  });

  for (final conflict in [false, true]) {
    test('queued updates preserve concurrent settings (conflict: $conflict)',
        () async {
      final blocked = BlockingStore();
      appSettingsController.debugReplaceStore(blocked);
      final first =
          appSettingsController.save(appSettingsController.settings.copyWith(
        autoSpeakReplies: true,
        themeMode:
            conflict ? AppThemeModeSetting.light : AppThemeModeSetting.system,
      ));
      await blocked.entered.future;
      final updating = WorkspaceAssistantSettings.applyLocal([
        {
          'key': 'app/theme_mode',
          'before': 'system',
          'value': 'dark',
          'status': 'pending'
        },
      ]);
      blocked.release.complete();
      await first;
      final result = await updating;
      expect(result['app/theme_mode'], conflict ? 'conflict' : 'applied');
      expect(appSettingsController.settings.autoSpeakReplies, true);
      expect(appSettingsController.settings.themeMode,
          conflict ? AppThemeModeSetting.light : AppThemeModeSetting.dark);
    });
  }
}
