import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart' as flutter_test;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/acceptance_models.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/models.dart';
import 'package:omni_code/src/project_runtime_models.dart';
import 'package:omni_code/src/screens/acceptance_environment_screen.dart';
import 'package:omni_code/src/screens/acceptance_screen.dart';
import 'package:omni_code/src/screens/acceptance_video_screen.dart';
import 'package:omni_code/src/screens/ai_approval_prompt_screen.dart';
import 'package:omni_code/src/screens/bridge_setup_agent_screen.dart';
import 'package:omni_code/src/screens/device_access_screen.dart';
import 'package:omni_code/src/screens/home_screen.dart';
import 'package:omni_code/src/screens/keyboard_shortcuts_screen.dart';
import 'package:omni_code/src/screens/mcp_servers_screen.dart';
import 'package:omni_code/src/screens/model_provider_screen.dart';
import 'package:omni_code/src/screens/pi_plugins_screen.dart';
import 'package:omni_code/src/screens/project_ai_approval_prompt_screen.dart';
import 'package:omni_code/src/screens/project_detail_screen.dart';
import 'package:omni_code/src/screens/project_runtime_screen.dart';
import 'package:omni_code/src/screens/session_detail_screen.dart';
import 'package:omni_code/src/screens/settings_screen.dart';
import 'package:omni_code/src/screens/speech_settings_screen.dart';
import 'package:omni_code/src/services/audio_recording_service.dart';
import 'package:omni_code/src/services/bridge_realtime_asr_service.dart';
import 'package:omni_code/src/services/bridge_setup_agent_host.dart';
import 'package:omni_code/src/services/bridge_setup_agent_model.dart';
import 'package:omni_code/src/services/local_bridge_setup.dart';
import 'package:omni_code/src/services/notification_service.dart';
import 'package:omni_code/src/services/speech_input_service.dart';
import 'package:omni_code/src/services/tts_service.dart';
import 'package:omni_code/src/settings/app_settings.dart';
import 'package:omni_code/src/settings/app_settings_store.dart';
import 'package:omni_code/src/theme/app_theme.dart';
import 'package:omni_code/src/shortcuts/desktop_shortcut.dart';
import 'package:omni_code/src/shortcuts/desktop_shortcut_scope.dart';
import 'package:omni_code/src/widgets/desktop_window_appearance.dart';
import 'package:omni_code/src/responsive/app_responsive_layout.dart';
import 'package:omni_code/src/widgets/desktop_navigation_sidebar.dart';
import 'package:omni_code/src/widgets/session_call_mode_view.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

part 'app_preview_scenes.dart';

const _enabled = bool.fromEnvironment('UPDATE_README_PREVIEWS');
const _recordChannel = MethodChannel('com.llfbandit.record/messages');
const _previewAudioPlayerId = 'preview-player';
const _audioPlayersChannel = MethodChannel('xyz.luan/audioplayers');
const _audioPlayersGlobalChannel =
    MethodChannel('xyz.luan/audioplayers.global');
const _audioPlayersGlobalEventsChannel =
    MethodChannel('xyz.luan/audioplayers.global/events');
const _audioPlayersEventsChannel =
    MethodChannel('xyz.luan/audioplayers/events/$_previewAudioPlayerId');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await _loadPreviewFonts();

    final current = flutter_test.goldenFileComparator;
    if (current is flutter_test.LocalFileComparator) {
      flutter_test.goldenFileComparator = flutter_test.LocalFileComparator(
        Uri.file('${Directory.current.path}/preview_base.dart'),
      );
    }
  });

  setUp(() {
    appSettingsController.debugReplaceStore(_MemoryAppSettingsStore());
    appSettingsController.debugReplaceSettings(AppSettings.defaults());
    FlutterLocalNotificationsPlatform.instance =
        _FakeFlutterLocalNotificationsPlatform();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_recordChannel, (call) async {
      return switch (call.method) {
        'create' => 'preview-recorder',
        'hasPermission' => true,
        'cancel' || 'stop' || 'dispose' => null,
        _ => null,
      };
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_audioPlayersChannel, (call) async {
      return switch (call.method) {
        'create' => _previewAudioPlayerId,
        'dispose' || 'stop' || 'release' => null,
        _ => null,
      };
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_audioPlayersGlobalChannel, (call) async {
      return null;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      _audioPlayersGlobalEventsChannel,
      (call) async => null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      _audioPlayersEventsChannel,
      (call) async => null,
    );
  });

  testWidgets(
    'generate README showcase image',
    (tester) async {
      final outputDir = Directory('preview');
      if (!outputDir.existsSync()) {
        outputDir.createSync(recursive: true);
      }

      tester.view.physicalSize = const Size(1600, 1980);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _PreviewApp(
          home: _ShowcaseCanvas(
            items: [
              _ShowcaseItem(
                title: 'Home',
                child: HomeScreen(client: _PreviewBridge(), now: _previewNow),
              ),
              _ShowcaseItem(
                title: 'Session',
                child: SessionDetailScreen(
                  session: _previewSession.copyWith(
                    id: _imagePreviewSession.id,
                    title: _imagePreviewSession.title,
                    status: SessionStatus.idle,
                  ),
                  client: _imagePreviewSessionClient(),
                  enableSpeechServices: false,
                  audioRecordingService: _FakeAudioRecordingService(),
                  speechInputService: _FakeSpeechInputService(),
                  ttsService: _FakeTtsService(),
                  bridgeRealtimeAsrService: _FakeBridgeRealtimeAsrService(),
                ),
              ),
              _ShowcaseItem(
                title: 'Call',
                child: const _CallPreviewScreen(),
              ),
              _ShowcaseItem(
                title: 'Settings',
                child: const SettingsScreen(),
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 500));

      await expectLater(
        find.byType(_ShowcaseCanvas),
        matchesGoldenFile('preview/omni-code-showcase.png'),
      );
    },
    skip: !_enabled,
  );
  testWidgets(
      'desktop home collapses to a centered navigation rail without resetting its draft',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 840);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    _enableWindowHeader();
    final client = _PreviewBridge();
    addTearDown(client.dispose);
    await tester.pumpWidget(_PreviewApp(
        windowAction: (action) {
          if (action == DesktopShortcutAction.toggleNavigation)
            unawaited(toggleDesktopNavigationCollapsed());
        },
        home: HomeScreen(client: client, now: _previewNow)));
    await tester.pumpAndSettle();
    final rail = find.byType(DesktopNavigationSidebar);
    final input = find.byKey(const Key('home-assistant-input'));
    final toggle = find.byKey(const Key('desktop-window-navigation'));
    expect(tester.getSize(rail).width, 208);
    await tester.enterText(input, 'Check the reconnect flow');
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.getSize(rail).width, 64);
    for (final icon in [
      Icons.home_rounded,
      Icons.folder_outlined,
      Icons.tune
    ]) {
      expect(
          tester
              .getCenter(find.descendant(of: rail, matching: find.byIcon(icon)))
              .dx,
          tester.getCenter(rail).dx);
    }
    if (const bool.fromEnvironment('UPDATE_CURRENT_APP_PREVIEWS')) {
      await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
              'designs/current/previews/desktop-home-collapsed-light.png'));
    }
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.getSize(rail).width, 208);
    expect(tester.widget<TextField>(input).controller!.text,
        'Check the reconnect flow');
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets(
      'short workspace window keeps composer fixed and exposes file menu',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    _enableWindowHeader();
    final client = _PreviewBridge('home-short-window');
    addTearDown(client.dispose);
    DesktopShortcutAction? selected;
    await tester.pumpWidget(_PreviewApp(
        windowAction: (action) => selected = action,
        home: HomeScreen(client: client, now: _previewNow)));
    await tester.pumpAndSettle();
    final input = find.byKey(const Key('home-assistant-input'));
    final initial = tester.getRect(input);
    await tester.tap(find.text('File'));
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(tester.element(input))!;
    await tester.tap(find.text(l10n.shortcutNewWindow));
    await tester.pumpAndSettle();
    expect(selected, DesktopShortcutAction.newWindow);
    final more = find.byKey(const Key('home-view-more'));
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    final last = find.byKey(const ValueKey('home-work-short-9'));
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    expect(tester.getRect(input), initial);
    expect(tester.getRect(last).bottom, lessThan(initial.top));
    expect(last.hitTestable(), findsOneWidget);
    if (const bool.fromEnvironment('UPDATE_CURRENT_APP_PREVIEWS')) {
      await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
              'designs/current/previews/desktop-home-short-light.png'));
    }
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('mobile home filter sheet and searchable project picker', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _PreviewBridge();
    addTearDown(client.dispose);
    await tester.pumpWidget(_PreviewApp(home: HomeScreen(client: client, now: _previewNow)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-filter-button')));
    await tester.pumpAndSettle();
    expect(find.text('Session source'), findsOneWidget);
    if (const bool.fromEnvironment('UPDATE_CURRENT_APP_PREVIEWS')) {
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('designs/current/previews/mobile-home-filters-light.png'));
    }
    await tester.tap(find.text('Project'));
    await tester.pumpAndSettle();
    expect(find.text('Select project'), findsOneWidget);
    if (const bool.fromEnvironment('UPDATE_CURRENT_APP_PREVIEWS')) {
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('designs/current/previews/mobile-home-filter-projects-light.png'));
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets(
      'mobile home navigation slides from right and preserves list position',
      (tester) async {
    tester.view.physicalSize = const Size(390, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _PreviewBridge('home-short-window');
    addTearDown(client.dispose);
    await tester.pumpWidget(
        _PreviewApp(home: HomeScreen(client: client, now: _previewNow)));
    await tester.pumpAndSettle();
    final more = find.byKey(const Key('home-view-more'));
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    final last = find.byKey(const ValueKey('home-work-short-9'));
    await tester.ensureVisible(last);
    final before = tester.getRect(last);
    await tester.tap(find.byKey(const Key('home-navigation-button')));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(Drawer)).right, 390);
    if (const bool.fromEnvironment('UPDATE_CURRENT_APP_PREVIEWS')) {
      await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
              'designs/current/previews/mobile-home-navigation-light.png'));
    }
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(tester.getRect(last), before);
    await tester.tap(find.byKey(const Key('home-navigation-button')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(35, 300));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
    expect(tester.getRect(last), before);
    await tester.tap(find.byIcon(Icons.search).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('desktop-search-field')), findsOneWidget);
    expect(find.text('Esc'), findsNothing);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(tester.getRect(last), before);
    expect(find.byKey(const Key('home-history-button')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  for (final desktop in [false, true]) {
    for (final dark in [false, true]) {
      for (final page in [
        'home',
        'session',
        'project',
        'settings',
        'session-markdown',
        'session-tools',
        'session-tools-history',
        'session-tools-detail',
        'session-diff-summary',
        'session-diff',
        'session-running',
        'session-failed',
        'session-commands',
        'session-command-filter',
        'session-command-applied',
        'session-skills',
        'session-files',
        ..._additionalPreviewScenes
      ]) {
        final name =
            '${desktop ? 'desktop' : 'mobile'}-$page-${dark ? 'dark' : 'light'}';
        testWidgets('capture current app $name', (tester) async {
          // Render actual blurred shadows instead of solid test silhouettes.
          debugDisableShadows = false;
          addTearDown(() => debugDisableShadows = true);
          final deviceReview = page.startsWith('device-access-');
          tester.view.physicalSize = deviceReview
              ? (desktop ? const Size(1280, 840) : const Size(390, 832))
              : (desktop ? const Size(1440, 900) : const Size(390, 844));
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final Widget screen = switch (page) {
            'home' => HomeScreen(client: _PreviewBridge(), now: _previewNow),
            'project' => ProjectDetailScreen(
                project: _projects.first, client: _dashboardClient()),
            'settings' => SettingsScreen(client: _PreviewBridge()),
            _ when _additionalPreviewScenes.contains(page) =>
              _additionalPreviewScreen(tester, page, desktop),
            _ when page.startsWith('session') => SessionDetailScreen(
                session: _previewSession.copyWith(
                  id: _imagePreviewSession.id,
                  title: _imagePreviewSession.title,
                  status: SessionStatus.idle,
                ),
                client: _imagePreviewSessionClient(scene: page),
                enableSpeechServices: false,
                audioRecordingService: _FakeAudioRecordingService(),
                speechInputService: _FakeSpeechInputService(),
                ttsService: _FakeTtsService(),
                bridgeRealtimeAsrService: _FakeBridgeRealtimeAsrService(),
              ),
            _ => const SettingsScreen(),
          };
          final showWindow = desktop && (page == 'home' || deviceReview);
          if (showWindow) _enableWindowHeader();
          await tester.pumpWidget(_PreviewApp(
            locale: deviceReview ? const Locale('zh') : const Locale('en'),
            windowAction: showWindow ? (_) {} : null,
            themeMode: dark ? ThemeMode.dark : ThemeMode.light,
            home: screen,
          ));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          await tester.pump(const Duration(milliseconds: 500));
          await _interactWithPreview(tester, page);
          if (deviceReview) {
            await tester.pumpAndSettle();
            if (page == 'device-access-empty') {
              expect(find.text('没有待处理申请'), findsOneWidget);
              if (desktop) {
                expect(find.byTooltip(MaterialLocalizations.of(tester.element(find.byType(DeviceAccessScreen))).backButtonTooltip), findsOneWidget);
              }
              expect(find.text('新的设备访问申请会显示在这里。'), findsOneWidget);
              expect(find.textContaining('(0)'), findsNothing);
            } else {
              expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
                  isNotNull);
            }
          }
          if (showWindow)
            expect(
                find.byKey(const Key('desktop-window-search')), findsOneWidget);
          if ([
            'session-commands',
            'session-command-filter',
            'session-command-applied',
            'session-skills',
            'session-files'
          ].contains(page)) {
            final input = find.byKey(const Key('session-message-input'));
            await tester.tap(input);
            await tester.enterText(
                input,
                switch (page) {
                  'session-command-filter' => '/rev',
                  'session-skills' => r'$skill',
                  'session-files' => 'Open @lib/',
                  _ => '/',
                });
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            await tester.pump();
            expect(
                find.byKey(Key(page == 'session-files'
                    ? 'session-file-suggestions'
                    : 'session-command-suggestions')),
                findsOneWidget);
            if (page == 'session-command-applied') {
              await tester.tap(find.text('/review'));
              await tester.pump();
              expect(
                  tester.widget<TextField>(input).controller!.text, '/review ');
              expect(find.byKey(const Key('session-command-suggestions')),
                  findsNothing);
            }
          }
          if (page == 'session-tools-history' ||
              page == 'session-tools-detail') {
            await tester.tap(find.textContaining('Command · Completed'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            expect(find.byType(AlertDialog), findsOneWidget);
            if (page == 'session-tools-detail') {
              await tester.tap(find.descendant(
                  of: find.byType(AlertDialog),
                  matching: find.textContaining('All tests passed!')));
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 300));
              expect(find.text('Tool activity detail'), findsOneWidget);
            }
          }
          if (page == 'session-diff') {
            await tester.tap(find.text('lib/greeting.dart'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            expect(find.textContaining('diff --git'), findsOneWidget);
          }
          try {
            await expectLater(find.byType(MaterialApp),
                matchesGoldenFile('designs/current/previews/$name.png'));
          } finally {
            debugDisableShadows = true;
          }
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        },
            variant: TargetPlatformVariant.only(
                desktop ? TargetPlatform.linux : TargetPlatform.android),
            skip: !const bool.fromEnvironment('UPDATE_CURRENT_APP_PREVIEWS'));
      }
    }
  }
}

Future<void> _loadPreviewFonts() async {
  // Flutter widget tests use Ahem for styles with no explicit font family.
  // Register the app's preview fonts for both paths without changing AppTheme.
  for (final family in ['Roboto', 'Ahem']) {
    await _loadFontFamily(family, [
      'designs/assets/fonts/Roboto-Regular.ttf',
      'designs/assets/fonts/Roboto-Medium.ttf',
      'designs/assets/fonts/Roboto-Bold.ttf',
      'designs/assets/fonts/Roboto-Black.ttf',
    ]);
  }
  final bodyFontFamily = AppTheme.bodyFontFamily;
  if (Platform.environment['PREVIEW_CJK_FONT'] case final String path) {
    await _loadFontFamily('Preview CJK', [path]);
  }
  if (bodyFontFamily != null) {
    await _loadFontFamily(bodyFontFamily, const [
      '/usr/share/fonts/OTF/NotoSansCJKsc-Regular.otf',
      '/usr/share/fonts/OTF/NotoSansCJKsc-Bold.otf',
    ]);
  }
  await _loadFontFamily('monospace', const [
    'designs/assets/fonts/Roboto-Regular.ttf',
    '/usr/share/fonts/OTF/NotoSansMonoCJKsc-Regular.otf',
  ]);

  final iconFile = File(
    '${Platform.environment['FLUTTER_ROOT'] ?? '/home/junjie/Flutter/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (iconFile.existsSync()) {
    final bytes = await iconFile.readAsBytes();
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    await loader.load();
  }
}

Future<void> _loadFontFamily(String family, List<String> paths) async {
  final loader = FontLoader(family);
  var hasFont = false;
  for (final path in paths) {
    final file = File(path);
    if (!file.existsSync()) {
      continue;
    }
    final bytes = await file.readAsBytes();
    loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    hasFont = true;
  }
  if (hasFont) {
    await loader.load();
  }
}

// Resolve null button font families for offscreen test rendering only.
ThemeData _previewTheme(ThemeData theme, {String family = 'Roboto'}) {
  ButtonStyle? normalize(ButtonStyle? style) => style?.copyWith(
        textStyle: WidgetStateProperty.resolveWith((states) =>
            style.textStyle?.resolve(states)?.copyWith(fontFamily: family)),
      );
  return theme.copyWith(
    textTheme: theme.textTheme.apply(fontFamily: family),
    appBarTheme: theme.appBarTheme.copyWith(
      titleTextStyle:
          theme.appBarTheme.titleTextStyle?.copyWith(fontFamily: family),
    ),
    filledButtonTheme:
        FilledButtonThemeData(style: normalize(theme.filledButtonTheme.style)),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: normalize(theme.outlinedButtonTheme.style)),
    textButtonTheme:
        TextButtonThemeData(style: normalize(theme.textButtonTheme.style)),
  );
}

void _enableWindowHeader() {
  const channel = MethodChannel('omni_code/window');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
      channel,
      (call) async =>
          call.method == 'getState' ? {'customHeader': true} : null);
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
}

class _PreviewApp extends StatelessWidget {
  const _PreviewApp(
      {required this.home,
      this.locale = const Locale('en'),
      this.themeMode = ThemeMode.light,
      this.windowAction});
  final ValueChanged<DesktopShortcutAction>? windowAction;

  final ThemeMode themeMode;
  final Locale locale;

  final Widget home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: notificationService.navigatorKey,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: _previewTheme(AppTheme.lightTheme, family: locale.languageCode == 'zh' ? 'Preview CJK' : 'Roboto'),
      darkTheme: _previewTheme(AppTheme.darkTheme, family: locale.languageCode == 'zh' ? 'Preview CJK' : 'Roboto'),
      themeMode: themeMode,
      builder: (context, child) => DefaultTextStyle(
        style: Theme.of(context).textTheme.bodyMedium!,
        child: windowAction == null
            ? child!
            : DesktopShortcutScope(
                routeShortcuts: DesktopRouteShortcutRegistry(),
                onInvoke: windowAction!,
                child: DesktopWindowAppearance(child: child!)),
      ),
      home: home,
    );
  }
}

class _ShowcaseCanvas extends StatelessWidget {
  const _ShowcaseCanvas({required this.items});

  final List<_ShowcaseItem> items;

  @override
  Widget build(BuildContext context) {
    final lightItems = items;
    final darkItems = [
      for (final item in items) item.copyWith(themeMode: ThemeMode.dark),
    ];

    return Scaffold(
      backgroundColor: const Color(0xfff4f7fb),
      body: SizedBox.expand(
        child: Stack(
          children: [
            const Positioned.fill(child: _ShowcaseBackdrop()),
            Padding(
              padding: const EdgeInsets.fromLTRB(68, 56, 68, 54),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Omni Code',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontSize: 42,
                          fontWeight: FontWeight.w900,
                          color: const Color(0xff111827),
                        ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Local-first agent workspace with sessions, voice calls, approvals, and device settings.',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          fontSize: 18,
                          color: const Color(0xff475569),
                        ),
                  ),
                  const SizedBox(height: 46),
                  _ShowcaseSection(
                    label: 'Light',
                    items: lightItems,
                  ),
                  const SizedBox(height: 40),
                  _ShowcaseSection(
                    label: 'Dark',
                    items: darkItems,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShowcaseItem {
  const _ShowcaseItem({
    required this.title,
    required this.child,
    this.themeMode = ThemeMode.light,
  });

  final String title;
  final Widget child;
  final ThemeMode themeMode;

  _ShowcaseItem copyWith({
    String? title,
    Widget? child,
    ThemeMode? themeMode,
  }) {
    return _ShowcaseItem(
      title: title ?? this.title,
      child: child ?? this.child,
      themeMode: themeMode ?? this.themeMode,
    );
  }
}

class _ShowcaseSection extends StatelessWidget {
  const _ShowcaseSection({
    required this.label,
    required this.items,
  });

  final String label;
  final List<_ShowcaseItem> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.74),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: const Color(0xFFD6E0F0),
            ),
          ),
          child: Text(
            '$label mode',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: const Color(0xFF334155),
                  fontWeight: FontWeight.w900,
                ),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: items.map((item) => _PhoneMockup(item: item)).toList(),
        ),
      ],
    );
  }
}

class _PhoneMockup extends StatelessWidget {
  const _PhoneMockup({required this.item});

  final _ShowcaseItem item;

  @override
  Widget build(BuildContext context) {
    const phoneWidth = 320.0;
    const phoneHeight = 694.0;
    const screenWidth = 296.0;
    const screenHeight = 670.0;
    const statusBarHeight = 28.0;
    final isDark = item.themeMode == ThemeMode.dark;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            const Positioned(
              left: -3,
              top: 116,
              child: _PhoneSideButton(height: 58),
            ),
            const Positioned(
              right: -3,
              top: 184,
              child: _PhoneSideButton(height: 86),
            ),
            Container(
              width: phoneWidth,
              height: phoneHeight,
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xff334155),
                    Color(0xff0f172a),
                    Color(0xff020617),
                    Color(0xff475569),
                  ],
                  stops: [0, 0.34, 0.74, 1],
                ),
                borderRadius: BorderRadius.circular(48),
                border: Border.all(
                  color: const Color(0xffffffff).withValues(alpha: 0.16),
                  width: 1.2,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x3a0f172a),
                    blurRadius: 42,
                    offset: Offset(0, 28),
                  ),
                  BoxShadow(
                    color: Color(0x1a0f172a),
                    blurRadius: 8,
                    offset: Offset(0, 5),
                  ),
                ],
              ),
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: const Color(0xff020617),
                  borderRadius: BorderRadius.circular(42),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x66000000),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(37),
                  child: Stack(
                    children: [
                      Column(
                        children: [
                          _PhoneStatusBar(isDark: isDark),
                          Expanded(
                            child: MediaQuery(
                              data: const MediaQueryData(
                                size: Size(
                                  screenWidth,
                                  screenHeight - statusBarHeight,
                                ),
                                devicePixelRatio: 1,
                                textScaler: TextScaler.noScaling,
                                padding: EdgeInsets.zero,
                                viewPadding: EdgeInsets.zero,
                              ),
                              child: FittedBox(
                                fit: BoxFit.cover,
                                alignment: Alignment.topCenter,
                                child: Theme(
                                  data: isDark
                                      ? AppTheme.darkTheme
                                      : AppTheme.lightTheme,
                                  child: SizedBox(
                                    width: 390,
                                    height: 844,
                                    child: item.child,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Positioned.fill(
                        top: statusBarHeight,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Colors.white.withValues(alpha: 0.18),
                                  Colors.white.withValues(alpha: 0.02),
                                  Colors.black.withValues(alpha: 0.05),
                                ],
                                stops: const [0, 0.32, 1],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          item.title,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: const Color(0xff111827),
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
        ),
      ],
    );
  }
}

class _PhoneStatusBar extends StatelessWidget {
  const _PhoneStatusBar({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [
                  Color(0xff111827),
                  Color(0xff0f172a),
                ]
              : const [
                  Color(0xfff8fafc),
                  Color(0xffeef2f7),
                ],
        ),
      ),
      child: Row(
        children: [
          Text(
            '9:41',
            style: TextStyle(
              color: isDark ? const Color(0xfff8fafc) : const Color(0xff111827),
              fontSize: 11,
              fontWeight: FontWeight.w900,
              height: 1,
            ),
          ),
          const Spacer(),
          Icon(
            Icons.signal_cellular_4_bar_rounded,
            size: 12,
            color: isDark ? const Color(0xfff8fafc) : const Color(0xff111827),
          ),
          const SizedBox(width: 4),
          Icon(
            Icons.wifi_rounded,
            size: 13,
            color: isDark ? const Color(0xfff8fafc) : const Color(0xff111827),
          ),
          const SizedBox(width: 5),
          Container(
            width: 18,
            height: 9,
            decoration: BoxDecoration(
              border: Border.all(
                color:
                    isDark ? const Color(0xfff8fafc) : const Color(0xff111827),
                width: 1.2,
              ),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 13,
                margin: const EdgeInsets.all(1.4),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xfff8fafc)
                      : const Color(0xff111827),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
          const SizedBox(width: 3),
          Container(
            width: 2,
            height: 4,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xfff8fafc) : const Color(0xff111827),
              borderRadius: BorderRadius.circular(1),
            ),
          ),
        ],
      ),
    );
  }
}

class _PhoneSideButton extends StatelessWidget {
  const _PhoneSideButton({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 5,
      height: height,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xff64748b),
            Color(0xff111827),
            Color(0xff475569),
          ],
        ),
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }
}

class _ShowcaseBackdrop extends StatelessWidget {
  const _ShowcaseBackdrop();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _ShowcaseBackdropPainter());
  }
}

class _ShowcaseBackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xffffffff),
          Color(0xffedf4ff),
          Color(0xfff8fafc),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, paint);

    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xffcbd5e1).withValues(alpha: 0.42);
    for (var x = -160.0; x < size.width + 260; x += 72) {
      canvas.drawLine(Offset(x, 0), Offset(x + 360, size.height), linePaint);
    }

    final accentPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0xff2563eb).withValues(alpha: 0.16);
    for (var index = 0; index < 4; index += 1) {
      final y = 210 + index * 118.0;
      final path = Path()..moveTo(0, y);
      for (var x = 0.0; x <= size.width; x += 24) {
        path.lineTo(x, y + math.sin((x / 96) + index) * 14);
      }
      canvas.drawPath(path, accentPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CallPreviewScreen extends StatelessWidget {
  const _CallPreviewScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const ListTile(title: Text('Project conversation')),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SessionCallModeView(
                statusText: 'Listening',
                subtitle: 'How did the regression tests go?',
                subtitlesVisible: true,
                muted: false,
                muteTooltip: 'Mute microphone',
                subtitleToggleTooltip: 'Hide captions',
                closeTooltip: 'End call',
                onMutePressed: () {},
                onSubtitleTogglePressed: () {},
                onClosePressed: () {},
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(16),
              child: TextField(decoration: InputDecoration(hintText: 'Message')),
            ),
          ],
        ),
      ),
    );
  }
}

BridgeClient _dashboardClient() {
  return BridgeClient(
    httpClient: _FakeHttpClient((request) async {
      if (request.method == 'GET' && request.url.path == '/projects') {
        return _jsonResponse(_projects.map(_projectJson).toList());
      }
      if (request.method == 'GET' && request.url.path == '/v2/sessions') {
        return _jsonResponse(_sessions.map(_sessionJson).toList());
      }
      if (request.url.path == '/v2/codex/profiles') return _jsonResponse([]);
      return http.Response('not found', 404);
    }),
  );
}

BridgeClient _imagePreviewSessionClient(
    {String scene = 'session', String? previewFile}) {
  final running = const {
    'session-running',
    'session-streaming',
    'session-queued',
    'session-retrying'
  }.contains(scene);
  final awaitingApproval = scene == 'session-approval';
  final failed = scene == 'session-failed';
  final streaming = scene == 'session-streaming';
  final status = awaitingApproval
      ? 'awaiting_approval'
      : running
          ? 'running'
          : failed
              ? 'failed'
              : 'idle';
  final messages = const {
    'session',
    'session-image-fullscreen',
    'session-media-error'
  }.contains(scene)
      ? _imagePreviewMessages
      : [
          _messageJson(
              id: 'scene-user',
              sessionId: _imagePreviewSession.id,
              role: 'user',
              content: 'Update the greeting and verify the change.',
              createdAt: '2026-05-29T09:14:00.000Z'),
          _messageJson(
              id: 'scene-answer',
              sessionId: _imagePreviewSession.id,
              role: 'assistant',
              content: scene == 'session-markdown'
                  ? '## Implementation\n\nUpdated **greeting** with `name` support.\n\n- Preserve the default greeting\n- Add a named greeting\n\n```dart\nString greet(String name) {\n  return "Hello!";\n}\n```\n\n| Check | Result |\n| --- | --- |\n| Analyze | Passed |\n| Tests | 12 passed |\n\n> Ready for review.\n\n[Flutter documentation](https://flutter.dev)'
                  : streaming
                      ? 'The greeting now takes a name. I am reviewing the remaining edge cases…'
                      : running
                          ? 'Inspecting the greeting implementation and running checks.'
                          : scene == 'session-failed'
                              ? 'The test command failed. Review the output before retrying.'
                              : previewFile != null
                                  ? '[Open verification report](${Uri.file(previewFile)})'
                                  : 'Updated the greeting. The change is ready for review.',
              createdAt: '2026-05-29T09:14:08.000Z'),
        ];
  return BridgeClient(
    httpClient: _FakeHttpClient((request) async {
      if (request.url.path == '/agents/commands') {
        return _jsonResponse([
          {
            'kind': 'codex',
            'commands': [
              {
                'name': '/review',
                'description': 'Review the current changes',
                'aliases': ['/rev']
              },
              {
                'name': '/compact',
                'description': 'Summarize the conversation to save context'
              },
              {
                'name': '/status',
                'description': 'Show session status and token usage'
              },
              {
                'name': '/model',
                'description': 'Choose the model for this session'
              },
              {
                'name': r'$skill-creator',
                'description': 'Create or update a Codex skill'
              },
              {
                'name': r'$skill-installer',
                'description': 'Install skills from a repository'
              },
            ],
          }
        ]);
      }
      if (request.url.path == '/files/completions') {
        return _jsonResponse([
          {'path': 'lib/src/', 'is_dir': true},
          {'path': 'lib/main.dart', 'is_dir': false},
          {'path': 'lib/bootstrap.dart', 'is_dir': false},
        ]);
      }
      if (request.url.path == '/v2/codex/profiles') return _jsonResponse([]);
      if (request.url.path == '/v2/sessions/${_imagePreviewSession.id}/state') {
        final date = '2026-05-29T09:14:00.000Z';
        Map<String, Object?> message(
                Map<String, Object?> source, String purpose,
                {String state = 'completed'}) =>
            {
              ...source,
              'turn_id': 'preview-turn',
              'sequence': 1,
              'revision': 1,
              'purpose': purpose,
              'state': state,
              'updated_at': source['created_at'],
              'attachments': <Object>[],
            };
        return _jsonResponse({
          'session': {
            ..._sessionJson(_imagePreviewSession),
            'created_at': date,
            'version': 1,
            'status': status,
            'active_turn_id':
                running || awaitingApproval ? 'preview-turn' : null,
            'pending_approval_id':
                awaitingApproval ? _previewApproval.requestId : null
          },
          'cursor': 0,
          'turns': [
            if (scene != 'session-empty')
              {
                'id': 'preview-turn',
                'sequence': 1,
                'version': 1,
                'status': status == 'idle' ? 'completed' : status,
                if (running)
                  'execution': {
                    'phase': switch (scene) {
                      'session-retrying' => 'retrying',
                      'session-running' => 'running_command',
                      _ => 'thinking',
                    },
                    'phase_started_at': DateTime.now()
                        .toUtc()
                        .subtract(Duration(
                            seconds: scene == 'session-retrying' ? 185 : 20))
                        .toIso8601String(),
                    'last_progress_at': DateTime.now()
                        .toUtc()
                        .subtract(Duration(
                            seconds: scene == 'session-retrying' ? 185 : 20))
                        .toIso8601String(),
                    if (scene == 'session-retrying')
                      'check_error':
                          'The runtime has not reported new progress.',
                  },
                'input_mode': 'text',
                'user_message': message(messages.first, 'user'),
                'segments': [
                  for (final item in messages.skip(1))
                    {
                      'id': 'segment-${item['id']}',
                      'sequence': 1,
                      'revision': 1,
                      'kind': 'assistant_message',
                      'state': streaming ? 'running' : 'completed',
                      'message': message(
                          item, streaming ? 'commentary' : 'final',
                          state: streaming ? 'running' : 'completed'),
                      'activities': <Object>[],
                    },
                  if (scene == 'session-queued')
                    {
                      'id': 'queued-input',
                      'sequence': 2,
                      'revision': 1,
                      'kind': 'user_message',
                      'state': 'pending',
                      'message': message(
                          _messageJson(
                              id: 'followup',
                              role: 'user',
                              sessionId: _imagePreviewSession.id,
                              content: 'Also verify the empty-name case.',
                              createdAt: date),
                          'user',
                          state: 'pending'),
                    },
                  if (awaitingApproval)
                    {
                      'id': 'approval-step',
                      'sequence': 3,
                      'revision': 1,
                      'kind': 'execution',
                      'state': 'awaiting_approval',
                      'activities': [
                        {
                          'id': _previewApproval.requestId,
                          'turn_id': 'preview-turn',
                          'segment_id': 'approval-step',
                          'sequence': 1,
                          'revision': 1,
                          'kind': 'approval',
                          'state': 'awaiting_approval',
                          'title': 'Run the greeting test',
                          'payload': _previewApprovalJson,
                          'created_at': date,
                          'updated_at': date,
                        }
                      ],
                    },
                  if ((scene.startsWith('session-tools') ||
                      ['session-running', 'session-failed'].contains(scene)))
                    {
                      'id': 'execution',
                      'sequence': 3,
                      'revision': 1,
                      'kind': 'execution',
                      'state':
                          scene == 'session-running' ? 'running' : 'completed',
                      'activities': [
                        for (final (index, title) in [
                          '[command:completed] rg -n greet lib (exit 0)',
                          scene == 'session-running'
                              ? '[command:running] flutter test'
                              : scene == 'session-failed'
                                  ? '[command:completed] flutter test (exit 1)\nExpected: Hello, Alex!\nActual: Hello!'
                                  : '[command:completed] flutter test (exit 0)\n00:02 +12: All tests passed!',
                        ].indexed)
                          {
                            'id': 'tool-$index',
                            'turn_id': 'preview-turn',
                            'segment_id': 'execution',
                            'sequence': index + 1,
                            'revision': 1,
                            'kind': 'tool_result',
                            'state': scene == 'session-running' && index == 1
                                ? 'running'
                                : scene == 'session-failed' && index == 1
                                    ? 'failed'
                                    : 'completed',
                            'title': title,
                            'secondary': <String>[],
                            'payload': <String, Object?>{},
                            'created_at': date,
                            'updated_at': date,
                          }
                      ],
                    }
                ],
                'artifacts': [
                  if (scene.startsWith('session-diff'))
                    {
                      'id': 'diff',
                      'turn_id': 'preview-turn',
                      'kind': 'turn_cumulative_diff',
                      'revision': 1,
                      'created_at': date,
                      'updated_at': date,
                      'payload': {
                        'files': ['lib/greeting.dart'],
                        'added': 1,
                        'removed': 1,
                        'patch':
                            'diff --git a/lib/greeting.dart b/lib/greeting.dart\n--- a/lib/greeting.dart\n+++ b/lib/greeting.dart\n@@ -1 +1 @@\n-String greet() => "Hello!";\n+String greet(String name) => name;'
                      },
                    }
                ],
              }
          ],
        });
      }
      if (request.method == 'GET' &&
          request.url.path ==
              '/v2/sessions/${_imagePreviewSession.id}/messages') {
        return _jsonResponse(_imagePreviewMessages);
      }
      if (request.method == 'GET' &&
          request.url.path ==
              '/v2/sessions/${_imagePreviewSession.id}/events') {
        return http.Response(
          '',
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      }
      if (request.method == 'GET' && request.url.path == '/files') {
        final path = request.url.queryParameters['path'];
        if (scene == 'session-media-error' &&
            (path?.endsWith('result-ocean.svg') ?? false)) {
          return http.Response('Preview file is unavailable', 404);
        }
        return http.Response.bytes(
          utf8.encode(_previewSvgForPath(path)),
          200,
          headers: {'content-type': 'image/svg+xml'},
        );
      }
      return http.Response('not found', 404);
    }),
  );
}

http.Response _jsonResponse(Object data) {
  return http.Response(
    jsonEncode({'data': data}),
    200,
    headers: {'content-type': 'application/json'},
  );
}

final _projects = <ProjectSummary>[
  ProjectSummary(
    id: 'omni-code-client',
    name: 'omni-code-client',
    rootPath: '/workspace/omni-code-client',
    updatedAt: DateTime(2026, 5, 28, 13, 48),
    sessionCount: 12,
    lastSessionPreview:
        'Finished the immersive voice chat screen and regression tests.',
  ),
  ProjectSummary(
    id: 'release-tools',
    name: 'release-tools',
    rootPath: '/workspace/release-tools',
    updatedAt: DateTime(2026, 5, 28, 11, 20),
    sessionCount: 5,
    lastSessionPreview:
        'Waiting on the Android APK and macOS zip release check.',
  ),
  ProjectSummary(
    id: 'bridge',
    name: 'omni-code-bridge',
    rootPath: '/workspace/omni-code-bridge',
    updatedAt: DateTime(2026, 5, 27, 19, 5),
    sessionCount: 8,
    lastSessionPreview: 'SSE has recovered; checking the auth fallback next.',
  ),
];

final _previewSession = SessionSummary(
  id: 'session-voice-mode',
  projectId: _projects.first.id,
  title: 'Continuous voice conversations',
  agentId: 'codex',
  briefReplyMode: false,
  status: SessionStatus.running,
  updatedAt: DateTime(2026, 5, 28, 13, 48),
  unreadCount: 2,
  lastMessagePreview: 'The call mode view is now stable.',
);

final _imagePreviewSession = SessionSummary(
  id: 'session-image-preview',
  projectId: _projects.first.id,
  title: 'Review generated concept art',
  agentId: 'codex',
  briefReplyMode: false,
  status: SessionStatus.idle,
  updatedAt: DateTime(2026, 5, 29, 9, 16),
  unreadCount: 0,
  lastMessagePreview: 'Saved 3 preview images for the concept pass.',
);

final _sessions = <SessionSummary>[
  _previewSession,
  SessionSummary(
    id: 'session-release-check',
    projectId: _projects[1].id,
    title: 'Release checklist',
    agentId: 'codex',
    briefReplyMode: false,
    status: SessionStatus.waiting,
    updatedAt: DateTime(2026, 5, 28, 11, 20),
    unreadCount: 0,
    lastMessagePreview: 'Confirm version, changelog, and release notes.',
  ),
  SessionSummary(
    id: 'session-approval',
    projectId: _projects[2].id,
    title: 'Bridge approval flow',
    agentId: 'claude_code',
    briefReplyMode: true,
    status: SessionStatus.awaitingApproval,
    updatedAt: DateTime(2026, 5, 27, 19, 5),
    unreadCount: 1,
    lastMessagePreview: 'Waiting for approval to run the local build command.',
  ),
];

final _imagePreviewMessages = <Map<String, Object?>>[
  _messageJson(
    id: 'preview-message-1',
    sessionId: _imagePreviewSession.id,
    role: 'user',
    content: 'Please refine the landing illustration and export a preview.',
    createdAt: '2026-05-29T09:14:00.000Z',
  ),
  _messageJson(
    id: 'preview-message-2',
    sessionId: _imagePreviewSession.id,
    role: 'assistant',
    content:
        'Saved images at assets/result-sunrise.svg, assets/result-ocean.svg, and assets/result-poster.svg.\n\n'
        '![Sunrise concept](assets/result-sunrise.svg) '
        '![Ocean concept](assets/result-ocean.svg) '
        '![Poster concept](assets/result-poster.svg)\n\n'
        'The latest pass sharpens the wave shapes and lifts contrast around the title.',
    createdAt: '2026-05-29T09:14:08.000Z',
  ),
  _messageJson(
    id: 'preview-message-3',
    sessionId: _imagePreviewSession.id,
    role: 'assistant',
    content:
        'You can tap the image card in this session to open the fullscreen preview.',
    createdAt: '2026-05-29T09:14:12.000Z',
  ),
];

Map<String, Object?> _projectJson(ProjectSummary project) {
  return {
    'id': project.id,
    'name': project.name,
    'root_path': project.rootPath,
    'updated_at': project.updatedAt.toIso8601String(),
    'session_count': project.sessionCount,
    'last_session_preview': project.lastSessionPreview,
  };
}

Map<String, Object?> _sessionJson(SessionSummary session) {
  return {
    'id': session.id,
    'project_id': session.projectId,
    'title': session.title,
    'agent': session.agentId,
    'brief_reply_mode': session.briefReplyMode,
    'status': switch (session.status) {
      SessionStatus.idle => 'idle',
      SessionStatus.running => 'running',
      SessionStatus.awaitingApproval => 'awaiting_approval',
      SessionStatus.interrupted => 'interrupted',
      SessionStatus.waiting => 'waiting',
      SessionStatus.failed => 'failed',
    },
    'updated_at': session.updatedAt.toIso8601String(),
    'unread_count': session.unreadCount,
    'last_message_preview': session.lastMessagePreview,
    'pending_approval': null,
    'reasoning_effort': session.reasoningEffort?.apiValue,
  };
}

Map<String, Object?> _messageJson({
  required String id,
  String? sessionId,
  required String role,
  required String content,
  required String createdAt,
}) {
  return {
    'id': id,
    'session_id': sessionId ?? _previewSession.id,
    'role': role,
    'content': content,
    'created_at': createdAt,
  };
}

String _previewSvgForPath(String? path) {
  return switch (path) {
    'assets/result-sunrise.svg' => _previewImageSunriseSvg,
    'assets/result-ocean.svg' => _previewImageOceanSvg,
    'assets/result-poster.svg' => _previewImagePosterSvg,
    _ => _previewImageSunriseSvg,
  };
}

const String _previewImageSunriseSvg = '''
<svg width="768" height="1024" viewBox="0 0 768 1024" fill="none" xmlns="http://www.w3.org/2000/svg">
  <rect width="768" height="1024" rx="48" fill="url(#bg)"/>
  <rect x="64" y="72" width="640" height="104" rx="28" fill="white" fill-opacity="0.7"/>
  <circle cx="180" cy="256" r="72" fill="#FBBF24"/>
  <path d="M0 772C132 716 228 656 324 640C420 624 506 654 580 618C654 582 704 508 768 452V976C598 1024 194 1024 0 976V772Z" fill="url(#sea)"/>
  <path d="M112 612C192 512 272 474 352 496C416 514 454 570 502 600C550 630 604 666 670 656V844H88C88 760 98 688 112 612Z" fill="#1E293B"/>
  <path d="M408 286C470 246 556 268 602 326C648 384 648 468 602 524C556 580 470 602 408 562C346 522 322 436 354 368C368 338 384 306 408 286Z" fill="#38BDF8"/>
  <path d="M184 706C282 640 382 626 486 652C576 674 638 730 696 804V864H120V794C140 760 160 730 184 706Z" fill="#FFF7ED"/>
  <defs>
    <linearGradient id="bg" x1="96" y1="96" x2="660" y2="928" gradientUnits="userSpaceOnUse">
      <stop stop-color="#FFFFFF"/>
      <stop offset="1" stop-color="#E2E8F0"/>
    </linearGradient>
    <linearGradient id="sea" x1="384" y1="620" x2="384" y2="976" gradientUnits="userSpaceOnUse">
      <stop stop-color="#2563EB"/>
      <stop offset="1" stop-color="#0F172A"/>
    </linearGradient>
  </defs>
</svg>
''';

const String _previewImageOceanSvg = '''
<svg width="768" height="1024" viewBox="0 0 768 1024" fill="none" xmlns="http://www.w3.org/2000/svg">
  <rect width="768" height="1024" rx="48" fill="url(#bg)"/>
  <rect x="84" y="96" width="600" height="320" rx="40" fill="#0F172A"/>
  <circle cx="584" cy="194" r="56" fill="#F8FAFC"/>
  <path d="M80 566C162 522 250 512 334 542C420 574 494 632 580 648C646 660 702 650 768 620V976H0V666C28 626 52 594 80 566Z" fill="url(#sea)"/>
  <path d="M84 670C180 618 284 610 382 644C480 678 574 746 684 786V864H92L84 670Z" fill="#E0F2FE"/>
  <path d="M104 748C184 700 268 690 348 716C430 742 512 798 604 840H96L104 748Z" fill="#7DD3FC"/>
  <defs>
    <linearGradient id="bg" x1="112" y1="88" x2="648" y2="936" gradientUnits="userSpaceOnUse">
      <stop stop-color="#E0F2FE"/>
      <stop offset="1" stop-color="#BAE6FD"/>
    </linearGradient>
    <linearGradient id="sea" x1="384" y1="542" x2="384" y2="976" gradientUnits="userSpaceOnUse">
      <stop stop-color="#0EA5E9"/>
      <stop offset="1" stop-color="#082F49"/>
    </linearGradient>
  </defs>
</svg>
''';

const String _previewImagePosterSvg = '''
<svg width="768" height="1024" viewBox="0 0 768 1024" fill="none" xmlns="http://www.w3.org/2000/svg">
  <rect width="768" height="1024" rx="48" fill="#FFF7ED"/>
  <rect x="92" y="92" width="584" height="840" rx="44" fill="#111827"/>
  <rect x="140" y="140" width="488" height="240" rx="32" fill="url(#hero)"/>
  <circle cx="520" cy="258" r="74" fill="#FDE68A"/>
  <path d="M164 736C244 650 316 620 396 632C474 644 534 694 604 776V864H156L164 736Z" fill="#F8FAFC"/>
  <rect x="140" y="430" width="308" height="36" rx="18" fill="#F8FAFC"/>
  <rect x="140" y="490" width="430" height="24" rx="12" fill="#94A3B8"/>
  <rect x="140" y="534" width="390" height="24" rx="12" fill="#94A3B8"/>
  <rect x="140" y="612" width="176" height="56" rx="28" fill="#F97316"/>
  <defs>
    <linearGradient id="hero" x1="140" y1="140" x2="628" y2="380" gradientUnits="userSpaceOnUse">
      <stop stop-color="#38BDF8"/>
      <stop offset="1" stop-color="#1D4ED8"/>
    </linearGradient>
  </defs>
</svg>
''';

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

class _FakeAudioRecordingService implements AudioRecordingService {
  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<Stream<Uint8List>> startStream() async {
    return const Stream<Uint8List>.empty();
  }

  @override
  Future<Stream<Uint8List>> startRealtimeModelStream(int sampleRate) => startStream();

  @override
  Future<void> cancel() async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<String> start() async => '/tmp/preview.wav';

  @override
  Future<String?> stop() async => null;
}

class _FakeSpeechInputService implements SpeechInputService {
  @override
  bool get isListening => false;

  @override
  Future<List<LocaleName>> availableLocales() async => const <LocaleName>[];

  @override
  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String error, bool permanent)? onError,
  }) async {
    return true;
  }

  @override
  Future<void> cancel() async {}

  @override
  Future<void> startListening({
    required void Function(String words, bool isFinal) onResult,
    String? localeId,
  }) async {}

  @override
  Future<void> stopListening() async {}
}

class _FakeTtsService implements TtsService {
  @override
  bool get isSystemTtsAvailable => true;

  @override
  Future<void> initialize({
    void Function()? onStart,
    void Function()? onComplete,
    void Function()? onCancel,
    void Function(String message)? onError,
  }) async {}

  @override
  Future<void> stop({bool notifyCancel = true}) async {}

  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> playPcm(Uint8List pcm, int sampleRate, {required VoidCallback onComplete}) async {
    onComplete();
  }
}

class _FakeBridgeRealtimeAsrService implements BridgeRealtimeAsrService {
  @override
  bool get isRunning => false;

  @override
  Future<void> cancel() async {}

  @override
  Future<void> finish() async {}

  @override
  Future<void> start({
    required Stream<Uint8List> audioStream,
    required void Function(BridgeRealtimeAsrUtterance utterance) onUtterance,
    void Function()? onSpeechStarted,
    void Function(String keyword)? onWakeWordDetected,
    void Function(String error)? onError,
    BridgeRealtimeAsrConfig? config,
  }) async {}
}

class _MemoryAppSettingsStore implements AppSettingsStore {
  String? _value;

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String value) async {
    _value = value;
  }
}

class _FakeFlutterLocalNotificationsPlatform
    extends FlutterLocalNotificationsPlatform {
  Future<bool?> initialize(
    InitializationSettings initializationSettings, {
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
        onDidReceiveBackgroundNotificationResponse,
  }) async {
    return true;
  }
}
