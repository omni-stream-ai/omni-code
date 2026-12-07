import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/app_routes.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/models.dart';
import 'package:omni_code/src/screens/device_access_screen.dart';
import 'package:omni_code/src/screens/session_detail_screen.dart';
import 'package:omni_code/src/services/local_bridge_setup.dart';
import 'package:omni_code/src/settings/app_settings.dart';
import 'package:omni_code/src/settings/app_settings_store.dart';
import 'package:omni_code/src/shortcuts/app_desktop_shortcuts.dart';
import 'package:omni_code/src/widgets/desktop_navigation_sidebar.dart';
import 'package:omni_code/src/shortcuts/desktop_shortcut.dart';
import 'package:omni_code/src/shortcuts/desktop_shortcut_scope.dart';
import 'package:omni_code/src/theme/app_theme.dart';
import 'package:omni_code/src/widgets/app_navigation_scaffold.dart';
import 'package:omni_code/src/widgets/desktop_window_appearance.dart';
import 'package:omni_code/src/widgets/navigation_panel.dart';

class _WindowTestStore implements AppSettingsStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String next) async { value = next; }
}

class _WindowTestDeviceAccess implements LocalDeviceAccess {
  @override
  Future<List<Map<String, dynamic>>> listDevices() async => [];
  @override
  Future<List<String>> localNetworkAddresses() async => ['192.168.1.28'];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const channel = MethodChannel('omni_code/window');
  final calls = <MethodCall>[];
  final actions = <DesktopShortcutAction>[];
  var customHeader = false;

  setUp(() {
    calls.clear();
    actions.clear();
    customHeader = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getState') {
        return customHeader ? {'customHeader': true, 'maximized': false} : null;
      }
      calls.add(call);
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Widget app(ThemeMode mode, {Widget? home}) => MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: mode,
        builder: (context, child) => DesktopShortcutScope(
          onInvoke: actions.add,
          routeShortcuts: DesktopRouteShortcutRegistry(),
          child: DesktopWindowAppearance(child: child!),
        ),
        home: home ?? const Scaffold(body: Text('Window content')),
      );

  testWidgets(
      'desktop session paints a rounded content surface beside the sidebar',
      (tester) async {
    customHeader = true;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 840);
    addTearDown(tester.view.reset);
    final client = BridgeClient(httpClient: MockClient((_) async {
      return http.Response('{"data":[]}', 200);
    }));
    addTearDown(client.dispose);
    final capture = GlobalKey();
    const bodyKey = Key('workspace-body');
    await tester.pumpWidget(RepaintBoundary(
      key: capture,
      child: app(ThemeMode.light,
          home: AppNavigationScaffold(
            client: client,
            activeRoute: AppRouteKind.session,
            desktopSidebarWidth: 208,
            onNavigateHome: () {},
            onNavigateProjects: () {},
            onNavigateSettings: () {},
            bodyBuilder: (_, __, ___) => const Scaffold(key: bodyKey),
          )),
    ));
    await tester.pumpAndSettle();

    final content = tester.widget<Material>(find.ancestor(
      of: find.byKey(bodyKey),
      matching: find.byWidgetPredicate(
        (widget) => widget is Material && widget.clipBehavior == Clip.antiAlias,
      ),
    ));
    expect(content.borderRadius,
        const BorderRadius.only(topLeft: Radius.circular(14)));
    final workspace = tester.getRect(find.byKey(bodyKey));
    final boundary =
        capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      try {
        final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        int colorAt(int x, int y) => rgba.getUint32((y * image.width + x) * 4);
        final left = workspace.left.toInt();
        final top = workspace.top.toInt();
        expect(colorAt(left + 20, top - 2), 0xFFFFFFFF); // Window header.
        expect(colorAt(left - 2, top + 20), 0xFFFFFFFF); // Sidebar.
        expect(colorAt(left + 1, top + 1), 0xFFFFFFFF); // Outside the corner.
        expect(colorAt(left + 20, top + 20), 0xFAFBFCFF); // Content.
      } finally {
        image.dispose();
      }
    });
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets('device access and QR routes share one working Linux titlebar',
      (tester) async {
    customHeader = true;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 840);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(app(ThemeMode.dark, home: DeviceAccessScreen(access: _WindowTestDeviceAccess())));
    await tester.pumpAndSettle();
    final header = find.byKey(const Key('desktop-window-header'));
    final original = tester.element(header);
    await tester.tap(find.text('Show connection QR code'));
    await tester.pumpAndSettle();
    expect(tester.element(header), same(original));
    expect(find.byType(DesktopNavigationSidebar), findsOneWidget);
    await tester.tap(find.byKey(const Key('desktop-window-search')));
    expect(actions, hasLength(1));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.element(header), same(original));
    expect(find.text('Device access'), findsOneWidget);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets('titlebar toggles the shared sidebar across device and QR pages',
      (tester) async {
    customHeader = true;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 840);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final previous = appSettingsController.settings;
    appSettingsController.debugReplaceStore(_WindowTestStore());
    appSettingsController.debugReplaceSettings(AppSettings.defaults());
    addTearDown(() {
      appSettingsController.debugReplaceStore(createAppSettingsStore());
      appSettingsController.debugReplaceSettings(previous);
    });
    final navigator = GlobalKey<NavigatorState>();
    final observer = DesktopShortcutNavigatorObserver();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigator,
      navigatorObservers: [observer],
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (_, child) => AppDesktopShortcuts(
        navigatorKey: navigator,
        observer: observer,
        child: DesktopWindowAppearance(child: child!),
      ),
      home: DeviceAccessScreen(access: _WindowTestDeviceAccess()),
    ));
    await tester.pumpAndSettle();
    final sidebar = find.byType(DesktopNavigationSidebar);
    final expandedWidth = tester.getSize(sidebar).width;
    final toggle = find.byKey(const Key('desktop-window-navigation'));
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    final collapsedWidth = tester.getSize(sidebar).width;
    expect(collapsedWidth, lessThan(expandedWidth));
    await tester.tap(find.text('Show connection QR code'));
    await tester.pumpAndSettle();
    expect(tester.getSize(sidebar).width, collapsedWidth);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.getSize(sidebar).width, expandedWidth);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.getSize(sidebar).width, expandedWidth);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets('Zen Mode hides session chrome and keeps the current draft',
      (tester) async {
    customHeader = true;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 840);
    addTearDown(tester.view.reset);
    final previous = appSettingsController.settings;
    final store = _WindowTestStore();
    appSettingsController.debugReplaceStore(store);
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(desktopSessionRailCollapsed: false),
    );
    addTearDown(() {
      appSettingsController.debugReplaceStore(createAppSettingsStore());
      appSettingsController.debugReplaceSettings(previous);
    });
    final client = BridgeClient(httpClient: MockClient((_) async {
      return http.Response('{"error":"not found"}', 404);
    }));
    addTearDown(client.dispose);

    Widget sessionWindow() {
      final navigator = GlobalKey<NavigatorState>();
      final observer = DesktopShortcutNavigatorObserver();
      return MaterialApp(
        key: ObjectKey(navigator),
        navigatorKey: navigator,
        navigatorObservers: [observer],
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => AppDesktopShortcuts(
          navigatorKey: navigator,
          observer: observer,
          client: client,
          child: DesktopWindowAppearance(child: child!),
        ),
        home: SessionDetailScreen(
          session: SessionSummary(
            id: 'zen-session',
            projectId: 'project',
            title: 'Zen session title',
            agentId: 'codex',
            briefReplyMode: false,
            status: SessionStatus.idle,
            updatedAt: DateTime(2026),
            unreadCount: 0,
          ),
          client: client,
          enableSpeechServices: false,
        ),
      );
    }

    Future<void> chord(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
    }

    final header = find.byKey(const Key('desktop-window-header'));
    final sidebar = find.byType(DesktopNavigationSidebar);
    final status = find.byKey(const Key('session-project-runtime-status'));
    final rail = find.byKey(const Key('session-rail-collapse-button'));
    final title = find.text('Zen session title');
    final input = find.byKey(const Key('session-message-input'));
    final exit = find.byKey(const Key('desktop-exit-zen-mode'));

    await tester.pumpWidget(sessionWindow());
    await tester.pumpAndSettle();
    expect(rail, findsOneWidget);
    expect(status, findsOneWidget);
    await tester.enterText(input, 'Keep this draft');
    final draft = tester.element(input);
    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<MenuItemButton>(
        find.widgetWithText(MenuItemButton, 'Exit Zen Mode'),
      ).onPressed,
      isNull,
    );
    await tester.tap(find.widgetWithText(MenuItemButton, 'Enter Zen Mode'));
    await tester.pumpAndSettle();
    for (final chrome in [header, sidebar, status, rail, title]) {
      expect(chrome, findsNothing);
    }
    expect(tester.element(input), same(draft));
    expect(find.text('Keep this draft'), findsOneWidget);
    expect(exit, findsOneWidget);

    await tester.tap(exit);
    await tester.pumpAndSettle();
    expect(header, findsOneWidget);
    expect(rail, findsOneWidget);
    expect(title, findsWidgets);
    await tester.tap(input);
    await chord(LogicalKeyboardKey.keyZ);
    expect(header, findsNothing);
    await chord(LogicalKeyboardKey.keyX);
    expect(header, findsOneWidget);
    expect(find.text('Keep this draft'), findsOneWidget);
    expect(store.value, isNull);

    await chord(LogicalKeyboardKey.keyZ);
    await tester.pumpWidget(sessionWindow());
    await tester.pumpAndSettle();
    expect(header, findsOneWidget);
    expect(exit, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets('Linux titlebar follows the selected and system themes',
      (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(app(ThemeMode.dark));
    await tester.pumpAndSettle();
    expect(calls.single.method, 'setAppearance');
    expect(calls.single.arguments, {
      'dark': true,
      'background': '#17181d',
      'foreground': '#9aa9b8',
      'border': '#27313c',
    });

    await tester.pumpWidget(app(ThemeMode.dark));
    await tester.pumpAndSettle();
    expect(calls, hasLength(1));

    await tester.pumpWidget(app(ThemeMode.light));
    await tester.pumpAndSettle();
    expect(calls, hasLength(2));
    expect(calls.last.arguments, {
      'dark': false,
      'background': '#ffffff',
      'foreground': '#536170',
      'border': '#cdd6e0',
    });

    await tester.pumpWidget(app(ThemeMode.system));
    await tester.pumpAndSettle();
    expect(calls, hasLength(2));
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(calls, hasLength(3));
    expect((calls.last.arguments as Map)['dark'], isTrue);
    expect(find.text('Window content'), findsOneWidget);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets('other platforms retain their existing window decorations',
      (tester) async {
    await tester.pumpWidget(app(ThemeMode.dark));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(find.text('Window content'), findsOneWidget);
  },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.macOS,
        TargetPlatform.windows,
      }));

  testWidgets('Linux previews work when the native channel is unavailable',
      (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await tester.pumpWidget(app(ThemeMode.dark));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Window content'), findsOneWidget);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets('header search and window buttons do not start a window drag',
      (tester) async {
    customHeader = true;
    await tester.pumpWidget(app(ThemeMode.dark,
        home: Scaffold(
            body: SizedBox(
                width: 232,
                child: NavigationPanel(
                  activeRoute: AppRouteKind.home,
                  onNavigateHome: () {},
                  onNavigateProjects: () {},
                  onNavigateSettings: () {},
                  showDesktopShortcuts: true,
                )))));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('desktop-window-header')), findsOneWidget);
    expect(find.byKey(const Key('navigation-open-search')), findsNothing);
    expect(find.text('A quieter desk for active sessions.'), findsNothing);
    expect(find.byKey(const Key('navigation-new-window')), findsNothing);
    await tester.tap(find.byKey(const Key('desktop-window-search')));
    expect(actions, [DesktopShortcutAction.search]);
    await tester.tap(find.byKey(const Key('desktop-window-navigation')));
    expect(actions,
        [DesktopShortcutAction.search, DesktopShortcutAction.toggleNavigation]);
    final barCenter = tester.getCenter(find.byKey(const Key('desktop-window-header')));
    for (final action in ['minimize', 'maximize', 'close']) {
      final button = find.byKey(Key('desktop-window-$action'));
      final icon = find.descendant(of: button, matching: find.byType(Icon));
      expect(tester.getSize(button), const Size.square(40));
      expect(tester.getCenter(icon), tester.getCenter(button));
      expect(tester.getCenter(icon).dy, barCenter.dy);
      await tester.tap(button);
      await tester.pump();
    }
    expect(
        calls
            .where((call) => call.method != 'setAppearance')
            .map((call) => call.method),
        ['minimize', 'toggleMaximize', 'close']);
    expect(tester.takeException(), isNull);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets(
      'blank header supports drag and double click and tracks restore state',
      (tester) async {
    customHeader = true;
    await tester.pumpWidget(app(ThemeMode.dark));
    await tester.pumpAndSettle();
    final search =
        tester.getRect(find.byKey(const Key('desktop-window-search')));
    final minimize =
        tester.getRect(find.byKey(const Key('desktop-window-minimize')));
    final blank = Offset((search.right + minimize.left) / 2, search.center.dy);
    final gesture = await tester.startGesture(blank);
    await gesture.moveBy(const Offset(35, 0));
    await tester.pump();
    await gesture.up();
    expect(calls.where((call) => call.method == 'startDragging'), hasLength(1));
    await tester.tapAt(blank);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(blank);
    await tester.pumpAndSettle();
    expect(
        calls.where((call) => call.method == 'toggleMaximize'), hasLength(1));
    tester.binding.channelBuffers.push(
      'omni_code/window',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('stateChanged', {'maximized': true}),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(
        find.descendant(
          of: find.byKey(const Key('desktop-window-maximize')),
          matching: find.byIcon(Icons.filter_none_rounded),
        ),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets('header hover switches menus only after a click', (tester) async {
    customHeader = true;
    await tester.pumpWidget(app(ThemeMode.light));
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('File')));
    await tester.pumpAndSettle();
    expect(find.byType(MenuItemButton), findsNothing);
    await tester.tap(find.text('File'));
    await tester.pumpAndSettle();
    expect(find.byType(MenuItemButton), findsNWidgets(5));
    expect(find.text('Open Folder…'), findsOneWidget);
    await mouse.moveTo(tester.getCenter(find.text('Edit')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.byType(MenuItemButton), findsOneWidget);
    await tester.tap(find.byType(MenuItemButton));
    await tester.pumpAndSettle();
    expect(actions, [DesktopShortcutAction.search]);
    expect(find.byType(MenuItemButton), findsNothing);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets('integrated header fits narrow and wide windows', (tester) async {
    customHeader = true;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final width in [240.0, 360.0, 600.0, 1280.0]) {
      tester.view.physicalSize = Size(width, 600);
      await tester.pumpWidget(app(ThemeMode.dark));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('desktop-window-close')), findsOneWidget);
      expect(find.text('Window content'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));
}
