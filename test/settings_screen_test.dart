import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/bridge_compatibility.dart';
import 'package:omni_code/src/models.dart';
import 'package:omni_code/src/screens/model_provider_screen.dart';
import 'package:omni_code/src/screens/settings_screen.dart';
import 'package:omni_code/src/settings/app_settings.dart';
import 'package:omni_code/src/settings/app_settings_store.dart';
import 'package:omni_code/src/theme/app_theme.dart';

void main() {
  setUp(() {
    appSettingsController.debugReplaceStore(_MemoryAppSettingsStore());
    appSettingsController.debugReplaceSettings(AppSettings.defaults());
  });

  test('automatic analysis migration respects the saved Bridge setting',
      () async {
    final client = BridgeClient(httpClient: MockClient((request) async {
      expect(request.url.path, '/workspace-agent/automatic-analysis');
      expect(
          jsonDecode(request.body), {'enabled': true, 'initialize_only': true});
      return http.Response(
          jsonEncode({
            'data': {'enabled': false}
          }),
          200);
    }));
    addTearDown(client.dispose);

    expect(await client.setAutomaticTaskAnalysis(true, initializeOnly: true),
        isTrue);
    expect(appSettingsController.settings.autoTaskAnalysisEnabled, isFalse);
  });

  testWidgets('Android remote debugging starts with a user-selected port',
      (tester) async {
    await tester.pumpWidget(const _TestApp(home: SettingsScreen()));
    await tester.pumpAndSettle();
    await _selectSettingsCategory(tester, 'connection');
    final entry = find.text('Android remote debugging');
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.text('Six-digit pairing code'), findsNothing);
    await tester.tap(find.text('Start remote debugging'));
    await tester.pump();
    expect(find.text('Check the port and pairing code.'), findsOneWidget);
    await tester.tap(find.text('First-time pairing'));
    await tester.pumpAndSettle();
    expect(find.text('Six-digit pairing code'), findsOneWidget);
    expect(find.text('Port in the pairing dialog'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('HTTP debugging shows the destination before connecting',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(bridgeUrl: 'http://bridge.example:8787'),
    );
    await tester.pumpWidget(const _TestApp(home: SettingsScreen()));
    await tester.pumpAndSettle();
    await _selectSettingsCategory(tester, 'connection');
    final entry = find.text('Android remote debugging');
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '44444');
    final start = find.text('Start remote debugging');
    await tester.ensureVisible(start);
    await tester.tap(start);
    await tester.pumpAndSettle();
    expect(find.textContaining('http://bridge.example:8787'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Stopped.'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('manual scanner fallback focuses the unchanged Bridge address',
      (tester) async {
    await tester.pumpWidget(const _TestApp(home: SettingsScreen()));
    await tester.pumpAndSettle();
    await _selectSettingsCategory(tester, 'connection');
    await _openDirectAddressEditor(tester);
    final field = find.byKey(const Key('settings-bridge-url'));
    await tester.ensureVisible(field);
    final before = tester.widget<TextField>(field).controller!.text;
    await tester.tap(find.byTooltip('Scan connection QR code'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enter address manually'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    expect(tester.widget<TextField>(field).controller!.text, before);
    expect(appSettingsController.settings.pendingClientAuthRequestId, isEmpty);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  for (final width in [390.0, 1280.0]) {
    testWidgets('settings opens current connection from navigation at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.reset);
      const address = 'http://studio.example:8787';
      appSettingsController.debugReplaceSettings(
        AppSettings.defaults().copyWith(bridgeUrl: address),
      );
      final client = BridgeClient(httpClient: MockClient((request) async {
        if (request.url.path == '/health') {
          return http.Response(
              '{"ok":true,"service":"omni-code-bridge","hostname":"Studio Mac"}',
              200);
        }
        return _settingsResponse();
      }));
      addTearDown(client.dispose);
      await tester.pumpWidget(_TestApp(home: SettingsScreen(client: client)));
      await tester.pumpAndSettle();

      expect(
        tester.widgetList<RichText>(find.byType(RichText)).any(
              (widget) => widget.text.toPlainText().startsWith('$address\n'),
            ),
        isFalse,
      );
      if (width == 390) {
        await tester.tap(find.byIcon(Icons.menu_rounded));
        await tester.pumpAndSettle();
      }
      final footer = find.byKey(const Key('navigation-account-connection'));
      expect(footer.hitTestable(), findsOneWidget);
      await tester.tap(footer);
      await tester.pumpAndSettle();
      expect(find.text('Current connection'), findsOneWidget);
      expect(find.byKey(const Key('account-sign-in')), findsOneWidget);

      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      await _selectSettingsCategory(tester, 'connection');
      expect(find.byKey(const Key('settings-direct-address-entry')),
          findsOneWidget);
    });

    testWidgets('automatic analysis saves immediately and reloads at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1000);
      addTearDown(tester.view.reset);
      final store = _MemoryAppSettingsStore();
      appSettingsController.debugReplaceStore(store);
      final updates = <bool>[];
      final client = BridgeClient(httpClient: MockClient((request) async {
        if (request.url.path != '/workspace-agent/automatic-analysis') {
          return http.Response('', 404);
        }
        expect(request.method, 'PUT');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['initialize_only'], false);
        final enabled = body['enabled'] as bool;
        updates.add(enabled);
        return http.Response(
            jsonEncode({
              'data': {'enabled': enabled}
            }),
            200);
      }));
      addTearDown(client.dispose);
      for (final enabled in [false, true]) {
        await tester.pumpWidget(_TestApp(home: SettingsScreen(client: client)));
        await tester.pumpAndSettle();
        await _selectSettingsCategory(tester, 'tools');
        final toggle = find.byKey(const Key('automatic-task-analysis-toggle'));
        await tester.ensureVisible(toggle);
        expect(tester.widget<SwitchListTile>(toggle).value, !enabled);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(appSettingsController.settings.autoTaskAnalysisEnabled, enabled);
        expect(tester.widget<SwitchListTile>(toggle).value, enabled);
        expect(
            AppSettings.fromJson(jsonDecode((await store.read())!))
                .autoTaskAnalysisEnabled,
            enabled);
        await tester.pumpWidget(const SizedBox());
        await appSettingsController.load();
      }
      expect(updates, [false, true]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('agent runtime process limit is editable from tools settings',
      (tester) async {
    final client = _AgentRuntimeSettingsBridgeClient();
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(home: SettingsScreen(client: client)));
    await tester.pumpAndSettle();
    await _selectSettingsCategory(tester, 'tools');

    final entry = find.byKey(const Key('settings-agent-runtime-max-processes'));
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();

    final field =
        find.byKey(const Key('settings-agent-runtime-max-processes-field'));
    await tester.enterText(field, '5');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(client.savedMaxProcesses, 5);
  });

  testWidgets(
    'uses the same value text style for settings dropdowns and text fields',
    (tester) async {
      await tester.pumpWidget(
        const _TestApp(
          home: SettingsScreen(),
        ),
      );
      await tester.pump();

      await _selectSettingsCategory(tester, 'connection');
      await _openDirectAddressEditor(tester);
      final textField = tester.widget<TextField>(find.byType(TextField).first);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _selectSettingsCategory(tester, 'preferences');
      final dropdown = tester.widget<DropdownButton<String>>(
        find
            .byWidgetPredicate(
              (widget) => widget is DropdownButton<String>,
            )
            .first,
      );

      expect(textField.style, isNotNull);
      expect(dropdown.style, equals(textField.style));
    },
  );

  testWidgets('saves notification sound preference', (tester) async {
    await tester.pumpWidget(const _TestApp(home: SettingsScreen()));
    await tester.pump();

    await _selectSettingsCategory(tester, 'preferences');
    final dropdown = find.byKey(const Key('notification-sound-mode'));
    await tester.ensureVisible(dropdown);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Muted').last);
    await tester.pumpAndSettle();

    expect(
      appSettingsController.settings.notificationSoundMode,
      NotificationSoundMode.muted,
    );
  });

  testWidgets('can disable anonymous error diagnostics', (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(errorReportingEnabled: true),
    );
    await tester.pumpWidget(const _TestApp(home: SettingsScreen()));
    await tester.pump();

    await _selectSettingsCategory(tester, 'diagnostics');
    final toggle = find.byKey(const Key('error-reporting-toggle'));
    await tester.ensureVisible(toggle);
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);

    await tester.tap(toggle);
    await tester.pump();

    expect(appSettingsController.settings.errorReportingEnabled, isFalse);
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
  });

  testWidgets('notification preferences persist independently', (tester) async {
    final store = _MemoryAppSettingsStore();
    appSettingsController.debugReplaceStore(store);
    await tester.pumpWidget(const _TestApp(home: SettingsScreen()));
    await tester.pumpAndSettle();
    await _selectSettingsCategory(tester, 'preferences');
    final notifications = find.text('Notifications');
    await tester.ensureVisible(notifications);
    await tester.tap(notifications);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('notification-approval')));
    await tester.pumpAndSettle();

    final saved = AppSettings.fromJson(jsonDecode((await store.read())!));
    expect(saved.allowsNotification(SettingsNotification.approval), isFalse);
    expect(saved.allowsNotification(SettingsNotification.reply), isTrue);
    expect(saved.allowsNotification(SettingsNotification.deviceAccess), isTrue);
    expect(saved.notificationSoundMode, NotificationSoundMode.importantOnly);
  });

  testWidgets('does not restore target update version from saved settings',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(updateTargetVersion: '0.2.1'),
    );

    await tester.pumpWidget(
      const _TestApp(
        home: SettingsScreen(),
      ),
    );
    await tester.pump();

    await _selectSettingsCategory(tester, 'diagnostics');
    final matchingFields = tester.widgetList<TextField>(find.byType(TextField));
    expect(
      matchingFields.any(
        (field) => field.controller?.text == '0.2.1',
      ),
      isFalse,
    );
  });

  testWidgets('shows compressed reply max chars instead of notification chars',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
          compressAssistantReplies: true, compressAssistantReplyMaxChars: 75),
    );

    await tester.pumpWidget(
      const _TestApp(
        home: SettingsScreen(),
      ),
    );
    await tester.pump();

    await _selectSettingsCategory(tester, 'preferences');
    expect(find.text('Compressed reply max chars'), findsOneWidget);
    expect(find.text('Notification max chars'), findsNothing);

    expect(find.text('75 characters'), findsOneWidget);
    final row = find.byKey(const Key('settings-reply-limit'));
    expect(tester.getSize(row).height, greaterThanOrEqualTo(52));
    expect(
      tester
          .getSize(find.byKey(const Key('settings-notifications-entry')))
          .height,
      greaterThanOrEqualTo(62),
    );
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('settings-reply-limit-input'));
    final save = find.widgetWithText(FilledButton, 'Save');
    await tester.enterText(field, '0');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Enter a positive whole number.'), findsOneWidget);
    expect(appSettingsController.settings.compressAssistantReplyMaxChars, 75);
    await tester.enterText(field, '120');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('120 characters'), findsOneWidget);
    expect(appSettingsController.settings.compressAssistantReplyMaxChars, 120);
    final compress = find.widgetWithText(ListTile, 'Compress AI replies');
    final switchControl =
        find.descendant(of: compress, matching: find.byType(Switch));
    final edit = find.descendant(
      of: row,
      matching: find.byIcon(Icons.edit_outlined),
    );
    expect(tester.getRect(switchControl).right - 4.5,
        closeTo(tester.getRect(edit).right, .01));
    await tester.tap(find.text('Compress AI replies'));
    await tester.pumpAndSettle();
    expect(appSettingsController.settings.compressAssistantReplies, isFalse);
  });

  testWidgets('desktop settings form does not overflow at narrow widths',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const _TestApp(
        home: SettingsScreen(),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(
        find.byKey(const Key('settings-category-preferences')), findsOneWidget);
  });

  testWidgets('connection value aligns with its label and trailing arrow',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 730);
    addTearDown(tester.view.reset);
    const address = 'http://bridge-with-a-long-hostname.example:8787';
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(bridgeUrl: address),
    );
    await _openSettings(tester, _RecordingSettingsBridgeClient());
    final row = find.byKey(const Key('settings-direct-address-entry'));
    final value = find.descendant(of: row, matching: find.text(address));
    final arrow = find.descendant(
        of: row, matching: find.byIcon(Icons.chevron_right_rounded));
    final label = find.descendant(
      of: row,
      matching: find.text('Direct connection address'),
    );
    expect(
        tester.getTopLeft(label).dy, closeTo(tester.getTopLeft(value).dy, .01));
    expect(tester.getRect(arrow).left - tester.getRect(value).right, 9);
    expect(tester.getRect(arrow).right, 370);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow Chinese settings remain usable with enlarged text',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 780);
    addTearDown(tester.view.reset);
    final client = _RecordingSettingsBridgeClient();
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(
      locale: const Locale('zh'),
      textScale: 2.5,
      home: SettingsScreen(client: client),
    ));
    await tester.pumpAndSettle();
    await _selectSettingsCategory(tester, 'preferences');
    final sound = find.byKey(const Key('notification-sound-mode'));
    await tester.ensureVisible(sound);
    await tester.tap(sound);
    await tester.pumpAndSettle();
    await tester.tap(find.text('仅重要消息').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(sound).right, 300);
  });

  testWidgets('corrupt settings expose a working client reset on mobile',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 730);
    addTearDown(tester.view.reset);
    final store = _MemoryAppSettingsStore();
    await store.write('damaged');
    appSettingsController.debugReplaceStore(store);
    await appSettingsController.load();
    await tester.pumpWidget(
      _TestApp(home: SettingsScreen(client: _RecordingSettingsBridgeClient())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recover client settings'));
    await tester.pumpAndSettle();
    expect(find.text('No readable backup is available.'), findsOneWidget);
    final restore = find.widgetWithText(FilledButton, 'Restore backup');
    expect(tester.widget<FilledButton>(restore).onPressed, isNull);
    await tester.tap(find.text('Reset client settings'));
    await tester.pumpAndSettle();
    expect(find.text('Recover client settings'), findsNothing);
    expect(appSettingsController.loadFailed, isFalse);
    expect(jsonDecode((await store.read())!), isA<Map<String, dynamic>>());
  });

  testWidgets(
      'incompatible Bridge keeps diagnostics and local preferences usable',
      (tester) async {
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.url.path == '/health') {
        return http.Response(
            jsonEncode({
              'ok': true,
              'service': 'omni-code-bridge',
              'version': '2.0.0',
              'min_client_protocol': bridgeClientProtocol + 1,
            }),
            200);
      }
      return _settingsResponse();
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(home: SettingsScreen(client: client)));
    await tester.pumpAndSettle();
    expect(find.text('Bridge version is incompatible'), findsOneWidget);
    expect(find.textContaining('Bridge 2.0.0'), findsOneWidget);

    await _selectSettingsCategory(tester, 'preferences');
    final volume = find.byKey(const Key('notification-sound-mode'));
    await tester.ensureVisible(volume);
    await tester.tap(volume);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Muted').last);
    await tester.pumpAndSettle();
    expect(appSettingsController.settings.notificationSoundMode,
        NotificationSoundMode.muted);

    final update = find.text('Open update options');
    await tester.ensureVisible(update);
    await tester.tap(update);
    await tester.pumpAndSettle();
    expect(find.text('Diagnostics and error details'), findsOneWidget);
  });

  testWidgets('diagnostics copies safe fields and refreshes the Bridge version',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.reset);
    var version = '/private/settings.md token=storage-secret';
    const address = 'http://private-bridge.example:8787';
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(bridgeUrl: address),
    );
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.url.path == '/speech') {
        return http.Response('{"error":"/private/speech.cfg"}', 503);
      }
      if (request.url.path != '/health') return _settingsResponse();
      return http.Response(
        jsonEncode({
          'ok': true,
          'service': 'omni-code-bridge',
          'version': version,
        }),
        200,
      );
    }));
    addTearDown(client.dispose);
    String? copied;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await _openSettings(tester, client);
    await _selectSettingsCategory(tester, 'diagnostics');
    final entry = find.text('Diagnostics and error details');
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    final copy = find.text('Copy diagnostics summary');
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    expect(copied, contains('Connection mode: Direct'));
    expect(copied, isNot(contains(address)));
    expect(copied, isNot(contains('storage-secret')));
    expect(copied, isNot(contains('/private/settings.md')));

    version = '2.0.0';
    final recheck = find.text('Recheck Bridge connection');
    await tester.ensureVisible(recheck);
    await tester.tap(recheck);
    await tester.pumpAndSettle();
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    expect(copied, contains('Bridge version: 2.0.0'));
    expect(copied, contains('MODEL PROVIDERS: Status reachable'));
    expect(copied, contains('Speech: Status unavailable'));
    expect(copied, isNot(contains('/private/speech.cfg')));
  });

  testWidgets(
      'provider editor keeps its draft and checks a lost write on retry',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 730);
    addTearDown(tester.view.reset);
    var writes = 0;
    var catalogRequests = 0;
    List<dynamic> remote = [];
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.url.path == '/v1/models') {
        expect(request.url.host, 'models.example');
        expect(request.headers['authorization'], 'Bearer test-api-key');
        catalogRequests++;
        if (catalogRequests == 1) return http.Response('Unavailable', 503);
        return http.Response(
          jsonEncode({
            'data': [
              {'id': 'model-a'},
              {'id': 'model-b'},
            ],
          }),
          200,
        );
      }
      if (request.method == 'PUT' && request.url.path == '/settings') {
        writes++;
        remote = jsonDecode(request.body)['model_providers'] as List<dynamic>;
        throw http.ClientException('Connection closed after commit');
      }
      return http.Response(
        jsonEncode({
          'data': {'model_providers': remote}
        }),
        200,
      );
    }));
    addTearDown(client.dispose);
    await tester
        .pumpWidget(_TestApp(home: ModelProviderScreen(client: client)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Provider'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    final name = find.byKey(const Key('provider-editor-name'));
    final url = find.byKey(const Key('provider-editor-url'));
    final model = find.byKey(const Key('provider-editor-model'));
    final save = find.widgetWithText(FilledButton, 'Save');
    await tester.enterText(name, 'Draft provider');
    await tester.enterText(url, 'https://models.example/v1');
    await tester.enterText(
        find.byKey(const Key('provider-editor-key')), 'test-api-key');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(writes, 0);
    expect(find.text('This field is required'), findsOneWidget);

    final pick = find.widgetWithText(TextButton, 'Choose model from API');
    await tester.ensureVisible(pick);
    await tester.tap(pick);
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not load models'), findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Cancel')));
    await tester.pumpAndSettle();
    await tester.tap(pick);
    await tester.pumpAndSettle();
    final search = find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(TextField));
    await tester.enterText(search, 'model-b');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'model-a'), findsNothing);
    await tester.tap(find.widgetWithText(ListTile, 'model-b'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(model).controller?.text, 'model-b');

    tester.view.viewInsets = const FakeViewPadding(bottom: 310);
    await tester.pumpAndSettle();
    expect(save.hitTestable(), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Cancel').hitTestable(),
        findsOneWidget);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(writes, 1);
    expect(remote.single['model'], 'model-b');
    expect(
        find.text(
            'The settings operation failed. Review the setting and try again.'),
        findsOneWidget);
    expect(
        tester.widget<TextFormField>(name).controller?.text, 'Draft provider');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(writes, 1);
    expect(name, findsNothing);
    expect(find.text('Draft provider'), findsOneWidget);
  });

  testWidgets('mobile back restores the settings category scroll position',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 320);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const _TestApp(home: SettingsScreen()));
    await tester.pumpAndSettle();

    final list = find.byKey(const Key('settings-mobile-category-list'));
    final scroller = find.descendant(
      of: list,
      matching: find.byType(Scrollable),
    );
    final category = find.byKey(const Key('settings-category-diagnostics'));
    await tester.scrollUntilVisible(category, 120, scrollable: scroller);
    await tester.pumpAndSettle();
    final offset = tester.state<ScrollableState>(scroller).position.pixels;
    expect(offset, greaterThan(0));
    await tester.tap(category);
    await tester.pumpAndSettle();
    expect(find.text('Diagnostics and error details'), findsOneWidget);
    final back = find.byType(BackButton);
    final toolbar = find.byType(AppBar);
    final title = find.descendant(of: toolbar, matching: find.byType(Text));
    expect(tester.getSize(back), const Size.square(48));
    expect(tester.getTopLeft(back).dx, 4);
    expect(tester.getTopLeft(title).dx, 56);
    expect(
      tester.getCenter(find.descendant(of: back, matching: find.byType(Icon))),
      tester.getCenter(back),
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(category, findsOneWidget);
    expect(tester.state<ScrollableState>(scroller).position.pixels, offset);
    expect(find.text('Diagnostics and error details'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'desktop keyboard restores focus after leaving a settings subpage',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const _TestApp(home: SettingsScreen()));
    await tester.pumpAndSettle();

    final category = find.byKey(const Key('settings-category-preferences'));
    final tile = tester.element(category);
    for (var i = 0; i < 35; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focused = FocusManager.instance.primaryFocus?.context;
      if (focused == tile ||
          focused?.findAncestorWidgetOfExactType<ListTile>() == tile.widget) {
        break;
      }
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(tester.widget<ListTile>(category).selected, isTrue);
    expect(find.byKey(const Key('notification-sound-mode')), findsOneWidget);
    bool notificationHasFocus() =>
        FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<ListTile>()
            ?.key ==
        const Key('settings-notifications-entry');
    for (var i = 0; i < 35 && !notificationHasFocus(); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(notificationHasFocus(), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('notification-approval')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(notificationHasFocus(), isTrue);
  });

  testWidgets('shows an error instead of throwing when bridge sync fails',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 730);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _TestApp(
        home: SettingsScreen(client: _FailingSettingsBridgeClient()),
      ),
    );
    await tester.pump();

    await _openApprovalEditor(tester);
    final approvalToggle = find.text('Enable AI-assisted approval');
    await tester.ensureVisible(approvalToggle);
    await tester.tap(approvalToggle);
    await tester.pump();
    final provider = find.byKey(const ValueKey('ai-approval-provider-'));
    await tester.ensureVisible(provider);
    await tester.tap(provider);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Primary').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Failed to save settings'), findsWidgets);
    expect(appSettingsController.settings.aiApprovalEnabled, isFalse);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-approval-entry')), findsOneWidget);
    expect(find.text('Enable AI-assisted approval'), findsNothing);
  });

  testWidgets('approval client copy can retry without another Bridge write',
      (tester) async {
    final store = _MemoryAppSettingsStore()..rejectWrites = true;
    appSettingsController.debugReplaceStore(store);
    final client = _RecordingSettingsBridgeClient();
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(home: SettingsScreen(client: client)));
    await tester.pumpAndSettle();
    await _openApprovalEditor(tester);
    final provider = find.byKey(const ValueKey('ai-approval-provider-'));
    await tester.ensureVisible(provider);
    await tester.tap(provider);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Primary').last);
    await tester.pumpAndSettle();
    final save = find.text('Save');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(client.updateCalls, 1);
    expect(find.text('Check saved settings'), findsNothing);
    expect(appSettingsController.settings.aiApprovalProviderId, isEmpty);

    store.rejectWrites = false;
    final retry = find.text('Retry saving client copy');
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(client.updateCalls, 1);
    expect(appSettingsController.settings.aiApprovalProviderId, 'primary');
  });

  testWidgets('checks a lost approval write without submitting it again',
      (tester) async {
    final client = _RecordingSettingsBridgeClient(loseApprovalResponse: true);
    await tester.pumpWidget(_TestApp(home: SettingsScreen(client: client)));
    await tester.pumpAndSettle();
    await _openApprovalEditor(tester);

    final provider = find.byKey(const ValueKey('ai-approval-provider-'));
    await tester.ensureVisible(provider);
    await tester.tap(provider);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Primary').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(client.updateCalls, 1);
    expect(appSettingsController.settings.aiApprovalProviderId, isEmpty);
    final verify = find.text('Check saved settings');
    await tester.ensureVisible(verify);
    await tester.tap(verify);
    await tester.pumpAndSettle();

    expect(client.updateCalls, 1);
    expect(appSettingsController.settings.aiApprovalProviderId, 'primary');
  });

  testWidgets('saves a default agent and model for the current Bridge',
      (tester) async {
    final client = _RecordingSettingsBridgeClient();
    final store = _MemoryAppSettingsStore();
    appSettingsController.debugReplaceStore(store);
    await tester.pumpWidget(_TestApp(home: SettingsScreen(client: client)));
    await tester.pumpAndSettle();
    await _selectSettingsCategory(tester, 'tools');
    await tester.tap(find.text('Default agent and model'));
    await tester.pumpAndSettle();

    final provider = find.byKey(const Key('new-session-provider-selector'));
    await tester.tap(provider);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Primary').last);
    await tester.pumpAndSettle();
    final model = find.byKey(const Key('new-session-model-selector'));
    await tester.tap(model);
    await tester.pumpAndSettle();
    await tester.tap(find.text('gpt-test').last);
    await tester.pumpAndSettle();
    final saveDefault = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(FilledButton, 'Save'),
    );
    store.rejectWrites = true;
    await tester.tap(saveDefault);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
        find.textContaining('The settings operation failed'), findsOneWidget);
    expect(appSettingsController.settings.defaultSessionOptions, isNull);
    store.rejectWrites = false;
    await tester.tap(saveDefault);
    await tester.pumpAndSettle();

    final saved = AppSettings.fromJson(jsonDecode((await store.read())!));
    expect(saved.defaultSessionOptions,
        (agent: 'codex', provider: 'primary', model: 'gpt-test'));
    final row = find.byKey(const Key('settings-default-session-options'));
    final value =
        find.descendant(of: row, matching: find.textContaining('gpt-test'));
    final arrow = find.descendant(
      of: row,
      matching: find.byIcon(Icons.chevron_right_rounded),
    );
    expect(tester.getRect(arrow).left - tester.getRect(value).right, 9);
    appSettingsController.debugReplaceSettings(
      saved.copyWith(bridgeUrl: 'https://another-bridge.example'),
    );
    await tester.pumpAndSettle();
    expect(value, findsNothing);
    expect(find.text('Choose an agent and model'), findsOneWidget);
    appSettingsController.debugReplaceSettings(saved);
    await tester.pumpAndSettle();
    expect(value, findsOneWidget);
  });

  testWidgets(
      'approval editor requires a verified Bridge policy before editing',
      (tester) async {
    final client = _RecordingSettingsBridgeClient()..approvalReadFails = true;
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(home: SettingsScreen(client: client)));
    await tester.pumpAndSettle();
    await _openApprovalEditor(tester);
    expect(find.textContaining('Could not verify the approval policy'),
        findsOneWidget);
    expect(find.text('Enable AI-assisted approval'), findsNothing);
    client.approvalReadFails = false;
    await tester.tap(find.text('Reload approval settings'));
    await tester.pumpAndSettle();
    expect(find.text('Enable AI-assisted approval'), findsOneWidget);
    expect(client.updateCalls, 0);
  });

  testWidgets('approval editor shows the current Bridge policy on open',
      (tester) async {
    final client = _RecordingSettingsBridgeClient()
      .._savedApprovalPolicy = (
        enabled: true,
        baseUrl: 'https://example.test/v1',
        model: 'gpt-test',
        maxRisk: 'high',
        prompt: '',
      );
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(home: SettingsScreen(client: client)));
    await tester.pumpAndSettle();
    await _openApprovalEditor(tester);
    final enabled =
        find.widgetWithText(SwitchListTile, 'Enable AI-assisted approval');
    expect(tester.widget<SwitchListTile>(enabled).value, isTrue);
    expect(find.byKey(const ValueKey('ai-approval-risk-high')), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-approval-provider-primary')),
        findsOneWidget);
    expect(client.updateCalls, 0);
  });

  testWidgets('selects a configured model for AI approval', (tester) async {
    final client = _RecordingSettingsBridgeClient();
    await tester.pumpWidget(
      _TestApp(home: SettingsScreen(client: client)),
    );
    await tester.pumpAndSettle();

    await _openApprovalEditor(tester);
    expect(find.text('Approval model'), findsOneWidget);
    expect(find.text('Base URL'), findsNothing);
    expect(find.text('API Key'), findsNothing);
    expect(find.byKey(const Key('ai-approval-prompt-entry')), findsOneWidget);
    expect(find.byKey(const Key('ai-approval-prompt-field')), findsNothing);

    final approvalModel = find.byKey(
      const ValueKey('ai-approval-provider-'),
    );
    await tester.ensureVisible(approvalModel);
    await tester.tap(approvalModel);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Primary').last);
    await tester.pumpAndSettle();
    expect(find.text('gpt-test'), findsWidgets);
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(client.includeAiApproval, isTrue);
    expect(client.aiApprovalProvider?.id, 'primary');
    expect(client.aiApprovalProvider?.model, 'gpt-test');
    expect(appSettingsController.settings.aiApprovalProviderId, 'primary');
    expect(appSettingsController.settings.aiApprovalApiKey, isEmpty);
  });

  testWidgets('connection changes are saved only in their editor',
      (tester) async {
    final client = _RecordingSettingsBridgeClient();
    await tester.pumpWidget(
      _TestApp(home: SettingsScreen(client: client)),
    );
    await tester.pumpAndSettle();

    await _selectSettingsCategory(tester, 'connection');
    final connectionChecksBeforeSave = client.connectionChecks;
    expect(find.text('Save'), findsNothing);
    expect(find.text('Reconnect to Bridge'), findsNothing);
    await _openDirectAddressEditor(tester);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(client.updateCalls, 0);
    expect(client.connectionChecks, connectionChecksBeforeSave);
  });

  testWidgets('closing the direct editor discards its address draft',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 730);
    addTearDown(tester.view.reset);
    final client = _RecordingSettingsBridgeClient();
    await _openSettings(tester, client);
    final original = appSettingsController.settings.bridgeUrl;
    await _openDirectAddressEditor(tester);
    final field = find.byKey(const Key('settings-bridge-url'));
    await tester.enterText(field, 'http://10.0.0.8:8787');
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();
    expect(field.hitTestable(), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Save').hitTestable(),
        findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Cancel').hitTestable(),
        findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(appSettingsController.settings.bridgeUrl, original);
    await _openDirectAddressEditor(tester);
    expect(tester.widget<TextField>(field).controller!.text, original);
  });

  testWidgets(
      'regenerating the client ID confirms before resetting direct access',
      (tester) async {
    final settings = AppSettings.defaults().copyWith(
      bridgeUrl: 'http://10.0.0.8:8787',
      bridgeToken: 'previous-device-token',
      pendingClientAuthRequestId: 'previous-request',
      notificationSoundMode: NotificationSoundMode.muted,
    );
    appSettingsController.debugReplaceSettings(settings);
    final client = _RecordingSettingsBridgeClient();
    await _openSettings(tester, client);
    final action = find.byKey(const Key('settings-reset-client-id'));
    for (final confirm in [false, true]) {
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(appSettingsController.settings.clientId, settings.clientId);
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(confirm ? FilledButton : TextButton),
      ));
      await tester.pumpAndSettle();
    }
    final result = appSettingsController.settings;
    expect(result.clientId, isNot(settings.clientId));
    expect(result.bridgeUrl, settings.bridgeUrl);
    expect(result.bridgeToken, isEmpty);
    expect(result.pendingClientAuthRequestId, isEmpty);
    expect(result.notificationSoundMode, NotificationSoundMode.muted);
  });

  testWidgets(
      'switching Bridge verifies without old credentials and submits only after confirmation',
      (tester) async {
    const nextUrl = 'http://10.0.0.8:8787';
    final old = AppSettings.defaults().copyWith(
        bridgeToken: 'old-token', pendingClientAuthRequestId: 'old-request');
    appSettingsController.debugReplaceSettings(old);
    var submissions = 0;
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.url.origin == nextUrl) {
        expect(request.headers['authorization'], isNull);
        expect(appSettingsController.settings.bridgeUrl, old.bridgeUrl);
        if (request.url.path == '/health')
          return http.Response('{"ok":true,"service":"omni-code-bridge"}', 200);
        expect(request.url.path, '/client-auth/requests');
        submissions++;
        return http.Response(
            '{"data":{"request_id":"new-request","status":"pending"}}', 201);
      }
      return _settingsResponse();
    }));
    await _openSettings(tester, client);
    await _openDirectAddressEditor(tester);
    for (final confirm in [false, true]) {
      final field = find.byKey(const Key('settings-bridge-url'));
      await tester.ensureVisible(field);
      await tester.enterText(field, nextUrl);
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();
      expect(submissions, 0);
      final dialog = find.byType(AlertDialog);
      expect(dialog, findsOneWidget);
      if (confirm) {
        final button =
            find.descendant(of: dialog, matching: find.byType(FilledButton));
        final target = tester.element(button);
        for (var attempts = 0; attempts < 8; attempts++) {
          final focus = FocusManager.instance.primaryFocus?.context;
          if (focus is Element &&
              (focus == target ||
                  focus.findAncestorWidgetOfExactType<FilledButton>() ==
                      target.widget)) break;
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      } else {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      }
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      if (!confirm)
        expect(appSettingsController.settings.bridgeToken, 'old-token');
    }
    expect(submissions, 1);
    expect(appSettingsController.settings.bridgeUrl, nextUrl);
    expect(appSettingsController.settings.bridgeToken, isEmpty);
    expect(appSettingsController.settings.pendingClientAuthRequestId,
        'new-request');
  });

  testWidgets('first request to the saved address verifies before submitting',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(bridgeUrl: 'http://10.0.0.8:8787'),
    );
    var verified = false;
    var submissions = 0;
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.url.path == '/health') {
        verified = true;
        return http.Response('{"ok":true,"service":"omni-code-bridge"}', 200);
      }
      if (request.url.path == '/client-auth/requests') {
        submissions++;
        return http.Response(
            '{"data":{"request_id":"first-id","status":"pending"}}', 201);
      }
      if (request.url.path.endsWith('/first-id'))
        return http.Response(
            '{"data":{"request_id":"first-id","status":"pending"}}', 200);
      return _settingsResponse();
    }));
    await _openSettings(tester, client);
    final button = find.text('Request access to this Bridge');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(verified, isTrue);
    expect(submissions, 0);
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(submissions, 1);
    expect(
        appSettingsController.settings.pendingClientAuthRequestId, 'first-id');
    expect(button, findsNothing);
  });

  testWidgets(
      'expired direct request can be replaced only after confirming the original target',
      (tester) async {
    appSettingsController.debugReplaceSettings(AppSettings.defaults().copyWith(
      bridgeUrl: 'http://10.0.0.8:8787',
      pendingClientAuthRequestId: 'expired-id',
    ));
    var submissions = 0;
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.url.path == '/client-auth/requests/expired-id')
        return http.Response(
            '{"data":{"request_id":"expired-id","status":"expired"}}', 200);
      if (request.url.path == '/client-auth/requests') {
        expect(request.method, 'POST');
        submissions++;
        return http.Response(
            '{"data":{"request_id":"fresh-id","status":"pending"}}', 201);
      }
      if (request.url.path == '/client-auth/requests/fresh-id')
        return http.Response(
            '{"data":{"request_id":"fresh-id","status":"pending"}}', 200);
      return _settingsResponse();
    }));
    await _openSettings(tester, client);
    for (final confirm in [false, true]) {
      final button = find.text('Request access again');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(appSettingsController.settings.pendingClientAuthRequestId,
          'expired-id');
      expect(submissions, 0);
      await tester.tap(find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(confirm ? FilledButton : TextButton)));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    }
    expect(submissions, 1);
    expect(
        appSettingsController.settings.pendingClientAuthRequestId, 'fresh-id');
    expect(find.text('Awaiting approval'), findsOneWidget);
  });

  testWidgets(
      'settings claims the approved credential for the current direct request',
      (tester) async {
    appSettingsController.debugReplaceSettings(AppSettings.defaults()
        .copyWith(pendingClientAuthRequestId: 'current-request'));
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.url.path.endsWith('/current-request'))
        return http.Response(
            '{"data":{"request_id":"current-request","status":"approved","token":"test-credential"}}',
            200);
      return _settingsResponse();
    }));
    await _openSettings(tester, client);
    expect(appSettingsController.settings.bridgeToken, 'test-credential');
    expect(appSettingsController.settings.pendingClientAuthRequestId, isEmpty);
    expect(find.text('test-credential'), findsNothing);
  });

  for (final timeout in [false, true]) {
    testWidgets(
        'failed Bridge verification preserves old connection (timeout=$timeout)',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 640);
      addTearDown(tester.view.reset);
      final old = AppSettings.defaults().copyWith(
          bridgeToken: 'old-token', pendingClientAuthRequestId: 'old-request');
      appSettingsController.debugReplaceSettings(old);
      final client = BridgeClient(httpClient: MockClient((request) async {
        if (request.url.path != '/health') return _settingsResponse();
        if (timeout) return Completer<http.Response>().future;
        return http.Response('{"ok":true,"service":"different-service"}', 200);
      }));
      await _openSettings(tester, client);
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      await _saveBridgeUrl(tester, 'http://10.0.0.8:8787');
      if (timeout) await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();
      expect(appSettingsController.settings.bridgeUrl, old.bridgeUrl);
      expect(appSettingsController.settings.bridgeToken, old.bridgeToken);
      expect(appSettingsController.settings.pendingClientAuthRequestId,
          old.pendingClientAuthRequestId);
      expect(find.byType(SettingsScreen, skipOffstage: false), findsOneWidget);
      expect(find.byKey(const Key('settings-bridge-url')), findsOneWidget);
      final error = find.textContaining('Failed to save settings');
      expect(error, findsOneWidget);
      expect(tester.getRect(error).bottom, lessThanOrEqualTo(300));
      expect(find.widgetWithText(FilledButton, 'Save').hitTestable(),
          findsOneWidget);
      final cancel = find.widgetWithText(TextButton, 'Cancel');
      expect(cancel.hitTestable(), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings-bridge-url')), findsNothing);
    });
  }
}

Future<void> _selectSettingsCategory(WidgetTester tester, String name) async {
  final category = find.byKey(ValueKey('settings-category-$name'));
  await tester.ensureVisible(category);
  await tester.tap(category);
  await tester.pumpAndSettle();
}

Future<void> _openSettings(WidgetTester tester, BridgeClient client) async {
  await tester.pumpWidget(
    const _TestApp(home: Scaffold(body: Text('Home'))),
  );
  unawaited(
    Navigator.of(tester.element(find.text('Home'))).push<void>(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(client: client),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await _selectSettingsCategory(tester, 'connection');
}

Future<void> _saveBridgeUrl(WidgetTester tester, String url) async {
  await _openDirectAddressEditor(tester);
  final field = find.byKey(const Key('settings-bridge-url'));
  await tester.ensureVisible(field);
  await tester.enterText(field, url);
  await tester.ensureVisible(find.text('Save'));
  await tester.tap(find.text('Save'));
  await tester.pump();
}

Future<void> _openApprovalEditor(WidgetTester tester) async {
  await _selectSettingsCategory(tester, 'tools');
  expect(find.text('Enable AI-assisted approval'), findsNothing);
  final entry = find.byKey(const Key('settings-approval-entry'));
  await tester.ensureVisible(entry);
  await tester.tap(entry);
  await tester.pumpAndSettle();
}

Future<void> _openDirectAddressEditor(WidgetTester tester) async {
  final entry = find.byKey(const Key('settings-direct-address-entry'));
  await tester.ensureVisible(entry);
  await tester.tap(entry);
  await tester.pumpAndSettle();
}

http.Response _settingsResponse() {
  return http.Response(
    jsonEncode({
      'data': {'model_providers': [], 'prompt': ''},
    }),
    200,
  );
}

class _TestApp extends StatelessWidget {
  const _TestApp({
    required this.home,
    this.locale,
    this.textScale = 1,
  });

  final Widget home;
  final Locale? locale;
  final double textScale;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      home: home,
      locale: locale,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}

const BridgeApprovalPolicy _defaultApprovalPolicy = (
  enabled: false,
  baseUrl: '',
  model: '',
  maxRisk: 'low',
  prompt: '',
);

class _FailingSettingsBridgeClient extends BridgeClient {
  @override
  Future<BridgeApprovalPolicy> getAiApprovalPolicy() async =>
      _defaultApprovalPolicy;

  @override
  Future<List<ModelProviderConfig>> getModelProviders() async => [
        const ModelProviderConfig(
          id: 'primary',
          name: 'Primary',
          baseUrl: 'https://example.test/v1',
        ),
      ];

  @override
  Future<List<String>> getProviderModels(ModelProviderConfig provider) async =>
      ['gpt-test'];

  @override
  Future<void> updateBridgeSettings(
    AppSettings settings, {
    List<ModelProviderConfig>? modelProviders,
    bool includeAiApproval = false,
    ModelProviderConfig? aiApprovalProvider,
    String? aiApprovalPrompt,
  }) async {
    throw Exception('bridge unavailable');
  }
}

class _RecordingSettingsBridgeClient extends BridgeClient {
  _RecordingSettingsBridgeClient({this.loseApprovalResponse = false});

  final bool loseApprovalResponse;
  bool approvalReadFails = false;
  BridgeApprovalPolicy? _savedApprovalPolicy;
  int updateCalls = 0;
  int connectionChecks = 0;
  bool? includeAiApproval;
  ModelProviderConfig? aiApprovalProvider;

  @override
  Future<List<AgentSummary>> listAgents({bool forceRefresh = false}) async => [
        const AgentSummary(
          descriptor: AgentDescriptor(
              id: 'codex', label: 'Codex', defaultSelected: true),
          installed: true,
          installHint: '',
        ),
      ];

  @override
  Future<List<ProjectSummary>> listProjects({bool forceRefresh = false}) async {
    connectionChecks++;
    return [];
  }

  @override
  Future<List<ModelProviderConfig>> getModelProviders() async => [
        const ModelProviderConfig(
          id: 'primary',
          name: 'Primary',
          baseUrl: 'https://example.test/v1',
          apiKey: 'bridge-secret',
        ),
      ];

  @override
  Future<List<String>> getProviderModels(ModelProviderConfig provider) async =>
      ['gpt-test'];

  @override
  Future<BridgeApprovalPolicy> getAiApprovalPolicy() async {
    if (approvalReadFails) throw StateError('Bridge unavailable');
    return _savedApprovalPolicy ?? _defaultApprovalPolicy;
  }

  @override
  Future<void> updateBridgeSettings(
    AppSettings settings, {
    List<ModelProviderConfig>? modelProviders,
    bool includeAiApproval = false,
    ModelProviderConfig? aiApprovalProvider,
    String? aiApprovalPrompt,
  }) async {
    updateCalls++;
    this.includeAiApproval = includeAiApproval;
    this.aiApprovalProvider = aiApprovalProvider;
    _savedApprovalPolicy = (
      enabled: settings.aiApprovalEnabled,
      baseUrl: aiApprovalProvider?.baseUrl ?? '',
      model: settings.aiApprovalModel,
      maxRisk: settings.aiApprovalMaxRisk,
      prompt: aiApprovalPrompt ?? '',
    );
    if (loseApprovalResponse) throw TimeoutException('response lost');
  }
}

class _AgentRuntimeSettingsBridgeClient extends BridgeClient {
  int? savedMaxProcesses;
  BridgeAgentRuntimePolicy _policy = (
    lifecycle: 'session',
    idleTimeoutSeconds: 600,
    shutdownGraceSeconds: 5,
    maxProcessesPerPlugin: 2,
  );

  @override
  Future<List<ModelProviderConfig>> getModelProviders() async => const [];

  @override
  Future<BridgeAgentRuntimePolicy> getAgentRuntimePolicy() async => _policy;

  @override
  Future<void> updateAgentRuntimeDefaults({
    required String lifecycle,
    required int idleTimeoutSeconds,
    required int shutdownGraceSeconds,
    required int maxProcessesPerPlugin,
    Map<String, Map<String, dynamic>>? overrides,
  }) async {
    savedMaxProcesses = maxProcessesPerPlugin;
    _policy = (
      lifecycle: lifecycle,
      idleTimeoutSeconds: idleTimeoutSeconds,
      shutdownGraceSeconds: shutdownGraceSeconds,
      maxProcessesPerPlugin: maxProcessesPerPlugin,
    );
  }
}

class _MemoryAppSettingsStore implements AppSettingsStore {
  String? _body;
  bool rejectWrites = false;

  @override
  Future<String?> read() async => _body;

  @override
  Future<void> write(String body) async {
    if (rejectWrites) throw http.ClientException('Client storage unavailable');
    _body = body;
  }
}
