import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/screens/device_access_screen.dart';
import 'package:omni_code/src/services/local_bridge_setup.dart';
import 'package:omni_code/src/settings/app_settings.dart';
import 'package:omni_code/src/services/notification_service.dart';
import 'package:omni_code/src/widgets/device_request_reminders.dart';
import 'package:omni_code/src/widgets/desktop_navigation_sidebar.dart';

class _Owner implements LocalDeviceAccess {
  @override
  Future<List<String>> localNetworkAddresses() async {
    if (networkError) throw StateError('Network unavailable');
    return [networkAddress];
  }

  bool networkError = false;
  String networkAddress = '192.168.1.8';
  @override
  Future<void> changeGrant(String requestId, DirectGrantAction action) async {
    expect(requestId, 'request-id');
    if (action == DirectGrantAction.remove) removed = true;
    disabled = action == DirectGrantAction.disable;
  }

  bool removed = false;
  bool disabled = false;
  bool approved = false;
  String? terminalStatus;
  String? kind;
  String name = 'Phone';

  @override
  Future<List<Map<String, dynamic>>> listDevices() async => [
        if (!removed)
          {
            'device_name': name,
            'device_kind': kind,
            'created_at': '2026-11-28T12:00:00Z',
            'client_id': 'device-id',
            'request_id': 'request-id',
            'status': terminalStatus ??
                (disabled
                    ? 'disabled'
                    : approved
                        ? 'approved'
                        : 'pending')
          },
      ];

  @override
  Future<void> decide(String requestId, {required bool allow}) async {
    expect(requestId, 'request-id');
    approved = allow;
  }
}

class _RelayOwner extends _Owner implements LocalRelayAccess {
  Completer<Map<String, dynamic>>? delayedHost;
  final operations = <List<String>>[];
  bool failApproval = false;
  bool revokeVisible = false;

  @override
  Future<Map<String, dynamic>> relayHostStatus() async => delayedHost == null
      ? {'service_id': 'service', 'name': 'Studio'}
      : await delayedHost!.future;

  @override
  Future<Map<String, dynamic>> relayDevices(String service) async => {
        'clients': [
          {
            'id': 'relay-client',
            'name': 'Phone',
            'grant_state': revokeVisible
                ? 'revoked'
                : operations.isEmpty || failApproval
                    ? 'pending'
                    : 'allowed'
          }
        ]
      };

  @override
  Future<void> manageRelayDevice(
      String service, String action, String target) async {
    operations.add([service, action, target]);
    if (failApproval) throw StateError('Unavailable');
  }
}

class _GroupedOwner extends _RelayOwner {
  @override
  Future<List<Map<String, dynamic>>> listDevices() async => [
        for (final id in ['first', 'second'])
          {'request_id': id, 'client_id': 'relay-client', 'device_name': 'Phone', 'status': 'approved'},
      ];

  @override
  Future<Map<String, dynamic>> relayDevices(String service) async => {
        'clients': [
          {'id': 'relay-client', 'name': 'Phone', 'grant_state': 'approved'}
        ]
      };
}

class _TestNotifications extends NotificationService {
  final delivered = <String?>[];
  Completer<void>? response;

  @override
  Future<void> showDeviceRequestNotification(String? requestId,
      {required String title, required String body}) async {
    delivered.add(requestId);
    await response?.future;
  }
}

void main() {
  testWidgets('bulk revocation preserves this computer even when device names match', (tester) async {
    final previous = appSettingsController.settings;
    addTearDown(() => appSettingsController.debugReplaceSettings(previous));
    appSettingsController.debugReplaceSettings(previous.copyWith(clientId: 'device-id', relay: previous.relay.copyWith(clientId: 'other-relay-id')));
    final owner = _RelayOwner()..approved = true;
    owner.operations.add(['service', 'approve', 'relay-client']);
    await tester.pumpWidget(MaterialApp(localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales, home: DeviceAccessScreen(access: owner)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Authorizations'));
    await tester.pumpAndSettle();
    expect(find.text('Local access'), findsOneWidget);
    expect(find.text('Remote authorizations'), findsOneWidget);
    await tester.tap(find.text('Revoke all remote authorizations'));
    await tester.pumpAndSettle();
    expect(find.textContaining('these 1 removable'), findsOneWidget);
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(owner.removed, isFalse);
    expect(owner.operations.last, ['service', 'revoke', 'relay-client']);
    owner.revokeVisible = true;
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('Local access'), findsOneWidget);
    expect(find.text('Revoke all remote authorizations'), findsNothing);
  });
  testWidgets('bulk revoke requires confirmation and reconciles each source', (tester) async {
    final owner = _RelayOwner()..approved = true;
    owner.operations.add(['service', 'approve', 'relay-client']);
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DeviceAccessScreen(access: owner)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Authorizations'));
    await tester.pumpAndSettle();
    for (final decision in ['Cancel', 'Confirm']) {
      await tester.tap(find.text('Revoke all remote authorizations'));
      await tester.pumpAndSettle();
      expect(find.textContaining('these 2 removable'), findsOneWidget);
      expect(owner.removed, isFalse);
      expect(owner.operations.length, 1);
      await tester.tap(find.text(decision));
      await tester.pumpAndSettle();
    }
    expect(owner.removed, isTrue);
    expect(owner.operations.last, ['service', 'revoke', 'relay-client']);
    expect(find.text('Revocation confirmed: 1. Not confirmed: 1.'), findsOneWidget);
    owner.revokeVisible = true;
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('Revocation confirmed: 2. Not confirmed: 0.'), findsOneWidget);
    expect(find.text('Revoke all remote authorizations'), findsNothing);
  });
  testWidgets('groups grant rows by scoped identity, not by display name',
      (tester) async {
    final owner = _GroupedOwner();
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DeviceAccessScreen(access: owner)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Authorizations'));
    await tester.pumpAndSettle();
    expect(find.text('Phone'), findsNWidgets(2));
    expect(find.byType(PopupMenuButton<DirectGrantAction>), findsNWidgets(3));
  });
  testWidgets(
      'unresponsive system notification does not block foreground review',
      (tester) async {
    final owner = _Owner()..removed = true;
    final notifications = _TestNotifications()..response = Completer<void>();
    final navigator = GlobalKey<NavigatorState>();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(MaterialApp(
        navigatorKey: navigator,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (_, child) => DeviceRequestReminders(
            access: owner,
            navigatorKey: navigator,
            notifications: notifications,
            child: child!),
        home: const Scaffold()));
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    owner.removed = false;
    await tester.pump(const Duration(seconds: 15));
    expect(notifications.delivered, ['request-id']);
    await tester.pump(const Duration(seconds: 12));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Review'), findsOneWidget);
    expect(owner.approved, isFalse);
  });
  testWidgets('Relay timeout leaves direct queue available for review',
      (tester) async {
    final owner = _RelayOwner()
      ..delayedHost = Completer<Map<String, dynamic>>();
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DeviceAccessScreen(access: owner)));
    await tester.pump();
    expect(find.text('Phone'), findsOneWidget);
    await tester.pump(const Duration(seconds: 12));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phone'));
    await tester.pumpAndSettle();
    expect(find.text('Allow direct access'), findsOneWidget);
    expect(owner.operations, isEmpty);
  });
  testWidgets(
      'background polls notify once per source without suppressing foreground review',
      (tester) async {
    final owner = _RelayOwner()
      ..removed = true
      ..revokeVisible = true;
    final notifications = _TestNotifications();
    final navigator = GlobalKey<NavigatorState>();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(MaterialApp(
        navigatorKey: navigator,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (_, child) => DeviceRequestReminders(
            access: owner,
            navigatorKey: navigator,
            notifications: notifications,
            child: child!),
        home: const Scaffold()));
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    owner
      ..removed = false
      ..delayedHost = Completer<Map<String, dynamic>>()
      ..revokeVisible = false;
    await tester.pump(const Duration(seconds: 15));
    expect(notifications.delivered, ['request-id']);
    await tester.pump(const Duration(seconds: 12));
    owner.delayedHost = null;
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 15));
    expect(notifications.delivered, unorderedEquals(['request-id', null]));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Review'), findsOneWidget);
    expect(owner.approved, isFalse);
    expect(owner.operations, isEmpty);
  });
  testWidgets(
      'stale Relay reminder opens the current queue without managing grants',
      (tester) async {
    final owner = _RelayOwner()..removed = true;
    final navigator = GlobalKey<NavigatorState>();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(MaterialApp(
        navigatorKey: navigator,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (_, child) => DeviceRequestReminders(
            access: owner, navigatorKey: navigator, child: child!),
        home: const Scaffold(body: Text('Other page'))));
    await tester.pumpAndSettle();
    expect(find.text('Phone is requesting Relay access to Studio.'),
        findsOneWidget);
    owner.revokeVisible = true;
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text('No pending requests'), findsOneWidget);
    expect(owner.operations, isEmpty);
  });
  testWidgets(
      'foreground reminder opens the original request without approving it',
      (tester) async {
    final owner = _Owner();
    final navigator = GlobalKey<NavigatorState>();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(MaterialApp(
        navigatorKey: navigator,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (_, child) => DeviceRequestReminders(
            access: owner, navigatorKey: navigator, child: child!),
        home: const Scaffold(body: Text('Other page'))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Phone is requesting direct access'),
        findsOneWidget);
    owner.terminalStatus = 'withdrawn';
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text('Withdrawn'), findsOneWidget);
    expect(owner.approved, isFalse);
  });
  testWidgets(
      'cold-start notification opens an expired request once and stays read-only',
      (tester) async {
    final owner = _Owner()..terminalStatus = 'expired';
    final reference = directRequestReference('request-id');
    expect(reference, isNot(contains('request-id')));
    final notifications = NotificationService(resolveDeviceAccess: () => owner);
    notifications.handleNotificationPayload(
        '{"kind":"device_access","reference":"$reference"}');
    await tester.pumpWidget(MaterialApp(
        navigatorKey: notifications.navigatorKey,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: Text('Start page'))));
    notifications.flushPendingNavigation();
    notifications.flushPendingNavigation();
    await tester.pumpAndSettle();
    expect(find.text('Expired'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Allow direct access'))
            .onPressed,
        isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Expired'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Start page'), findsOneWidget);
    expect(owner.approved, isFalse);
  });
  testWidgets(
      'expired direct notification opens without waiting for Relay',
      (tester) async {
    final host = Completer<Map<String, dynamic>>();
    final owner = _RelayOwner()
      ..terminalStatus = 'expired'
      ..delayedHost = host;
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DeviceAccessScreen(
            access: owner,
            initialDirectReference: directRequestReference('request-id'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Expired'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);
    host.complete({'service_id': 'service', 'name': 'Studio'});
    await tester.pumpAndSettle();
    expect(owner.operations, isEmpty);
  });
  testWidgets(
      'confirmed direct decision survives an unfinished Relay refresh',
      (tester) async {
    final host = Completer<Map<String, dynamic>>();
    final owner = _RelayOwner()..delayedHost = host;
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DeviceAccessScreen(
            access: owner,
            initialDirectReference: directRequestReference('request-id'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Allow direct access'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Approve'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    host.complete({'service_id': 'service', 'name': 'Studio'});
    await tester.pumpAndSettle();
    expect(owner.approved, isTrue);
    expect(owner.operations, isEmpty);
    expect(find.textContaining('Approved Phone ·'), findsOneWidget);
  });
  testWidgets(
      'visible queue discovers a new direct request without manual refresh',
      (tester) async {
    final owner = _Owner()..removed = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DeviceAccessScreen(access: owner)));
    await tester.pumpAndSettle();
    expect(find.text('No pending requests'), findsOneWidget);
    owner.removed = false;
    expect(find.text('New device access requests will appear here.'), findsOneWidget);
    expect(find.text('Pending (0)'), findsNothing);
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(find.text('Phone'), findsOneWidget);
    expect(owner.approved, isFalse);
  });
  for (final wide in [false, true]) {
    testWidgets(
        'open direct request becomes read-only when it expires elsewhere (wide: $wide)',
        (tester) async {
      if (wide) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1200, 800);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
      }
      final owner = _Owner();
      await tester.pumpWidget(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DeviceAccessScreen(access: owner)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Phone'));
      await tester.pumpAndSettle();
      expect(find.text('Awaiting approval'), findsOneWidget);
      owner.terminalStatus = 'expired';
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(find.text('Expired'), findsOneWidget);
      expect(
          tester
              .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Allow direct access'))
              .onPressed,
          isNull);
      expect(
          tester
              .widget<OutlinedButton>(
                  find.widgetWithText(OutlinedButton, 'Reject request'))
              .onPressed,
          isNull);
      if (!wide) await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('No pending requests'), findsOneWidget);
    });
  }
  for (final fails in [false, true]) {
    testWidgets(
        'Relay decision is isolated from same-name direct request (failure: $fails)',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final owner = _RelayOwner()..failApproval = fails;
      await tester.pumpWidget(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DeviceAccessScreen(access: owner)));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Relay · Studio · relay-client'));
      await tester.pumpAndSettle();
      expect(find.text('Not provided'), findsOneWidget);
      await tester.tap(find.text('Allow Relay access'));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byType(AlertDialog),
              matching: find.textContaining('relay-client')),
          findsOneWidget);
      await tester.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Approve')));
      await tester.pumpAndSettle();
      expect(owner.operations, [
        ['service', 'approve', 'relay-client']
      ]);
      expect(owner.approved, isFalse);
      final direct = find.textContaining(' · device-id');
      expect(direct, findsOneWidget);
      if (fails) {
        expect(
            tester
                .widget<FilledButton>(
                    find.widgetWithText(FilledButton, 'Allow Relay access'))
                .onPressed,
            isNull);
        await tester.tap(direct);
        await tester.pumpAndSettle();
        expect(
            tester
                .widget<FilledButton>(
                    find.widgetWithText(FilledButton, 'Allow direct access'))
                .onPressed,
            isNotNull);
      } else {
        expect(find.textContaining(' · relay-client'), findsNothing);
        await tester.tap(find.text('Authorizations'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Relay · Studio · relay-client'),
            findsOneWidget);
        await tester.tap(find.byType(PopupMenuButton<DirectGrantAction>));
        await tester.pumpAndSettle();
        expect(find.text('Ban'), findsNothing);
        await tester.tap(find.text('Revoke'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Phone · Relay · Studio'), findsOneWidget);
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();
        expect(owner.operations.last, ['service', 'revoke', 'relay-client']);
        expect(find.textContaining('Status not confirmed'), findsOneWidget);
        owner.revokeVisible = true;
        await tester.tap(find.byIcon(Icons.refresh));
        await tester.pumpAndSettle();
        expect(find.textContaining('Authorization removed'), findsOneWidget);
        expect(find.textContaining('Status not confirmed'), findsNothing);
        expect(owner.operations.length, 2);
        expect(owner.disabled, isFalse);
      }
    });
  }
  testWidgets('connection code uses only the local address and validated port',
      (tester) async {
    final owner = _Owner();
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DeviceAccessScreen(access: owner)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show connection QR code'));
    await tester.pumpAndSettle();
    Finder address(String value) => find.byWidgetPredicate(
        (widget) => widget is SelectableText && widget.data == value);
    await tester.scrollUntilVisible(address('http://192.168.1.8:8787'), 120,
        scrollable: find.byType(Scrollable).first);
    expect(address('http://192.168.1.8:8787'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '65536');
    await tester.pumpAndSettle();
    expect(address('http://192.168.1.8:8787'), findsNothing);
    expect(find.text('Enter a port between 1 and 65535.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '9000');
    await tester.pumpAndSettle();
    expect(address('http://192.168.1.8:9000'), findsOneWidget);
    owner.networkError = true;
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(address('http://192.168.1.8:9000'), findsNothing);
    expect(find.textContaining('Could not read'), findsOneWidget);
    owner.networkError = false;
    owner.networkAddress = '192.168.1.20';
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(address('http://192.168.1.20:9000'), findsOneWidget);
    expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField))
            .controller!
            .text,
        '9000');
    expect(owner.approved, isFalse);
  });
  testWidgets(
      'device illustrations follow metadata rather than the display name',
      (tester) async {
    for (final kind in [
      'tablet',
      'phone',
      'laptop',
      'desktop',
      null,
      'unsupported'
    ]) {
      final owner = _Owner()..kind = kind;
      await tester.pumpWidget(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DeviceAccessScreen(key: ValueKey(kind), access: owner)));
      await tester.pumpAndSettle();
      final svg = tester.widget<SvgPicture>(find.byType(SvgPicture));
      final expected = kind == null || kind == 'unsupported' ? 'unknown' : kind;
      expect((svg.bytesLoader as SvgAssetLoader).assetName,
          'assets/device_access/$expected.svg');
    }
  });
  testWidgets('wide layout keeps the queue beside the dated approval details',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final name = List.filled(12, 'Studio workstation').join(' ');
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DeviceAccessScreen(access: _Owner()..name = name)));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text(name)).maxLines, 1);
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
    expect(find.text(name), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    final tile = find.widgetWithText(ListTile, name);
    expect(tester.widget<ListTile>(tile).selected, isTrue);
    final requested = find.textContaining('Requested at');
    expect(
        tester.getTopRight(tile).dx, lessThan(tester.getTopLeft(requested).dx));
    expect(find.byType(TabBar), findsOneWidget);
    expect(find.byType(DesktopNavigationSidebar), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Show connection QR code'),
        findsOneWidget);
    expect(tester.getSize(tile).width, lessThan(400));
    expect(find.textContaining('Expires at'), findsOneWidget);
    expect(find.text('Device access'), findsOneWidget);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.byType(DesktopNavigationSidebar), findsNothing);
    expect(requested, findsNothing);
    expect(tile, findsOneWidget);
    tester.view.physicalSize = const Size(1200, 800);
    await tester.pumpAndSettle();
    expect(find.byType(DesktopNavigationSidebar), findsOneWidget);
    expect(tester.widget<ListTile>(tile).selected, isTrue);
    expect(requested, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'cancelling removal preserves access; confirming removes only the selected grant',
      (tester) async {
    final owner = _Owner()..approved = true;
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DeviceAccessScreen(access: owner)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Authorizations'));
    await tester.pumpAndSettle();
    for (final confirm in [false, true]) {
      await tester.tap(find.byType(PopupMenuButton<DirectGrantAction>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove authorization'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Direct → this computer'), findsOneWidget);
      await tester
          .tap(confirm ? find.byType(FilledButton) : find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(owner.removed, confirm);
    }
    expect(find.text('No authorized devices'), findsOneWidget);
    expect(find.textContaining('Authorization removed'), findsOneWidget);
  });
  testWidgets('approval requires confirmation and stays on the pending tab',
      (tester) async {
    final owner = _Owner();
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DeviceAccessScreen(access: owner)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phone'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(owner.approved, isFalse);
    expect(find.descendant(of: find.byType(AlertDialog), matching:
        find.textContaining('on this computer, read sessions, and start tasks')), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(owner.approved, isFalse);
    expect(find.text('Allow direct access'), findsOneWidget);
    await tester.tap(find.text('Allow direct access'));
    await tester.pumpAndSettle();
    owner.terminalStatus = 'pending';
    await tester.tap(find.widgetWithText(FilledButton, 'Approve'));
    await tester.pumpAndSettle();
    expect(owner.approved, isTrue);
    expect(find.textContaining('Status not confirmed'), findsOneWidget);
    expect(find.textContaining('Approved Phone ·'), findsNothing);
    owner.terminalStatus = 'approved';
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Approved Phone ·'), findsOneWidget);
    expect(find.text('No pending requests'), findsOneWidget);
    await tester.tap(find.text('Authorizations'));
    await tester.pumpAndSettle();
    expect(find.text('Phone'), findsOneWidget);
  });
  testWidgets('withdrawal while confirmation is open prevents submission',
      (tester) async {
    final owner = _Owner();
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DeviceAccessScreen(access: owner)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phone'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Allow direct access'));
    await tester.pumpAndSettle();
    owner.terminalStatus = 'withdrawn';
    await tester.tap(find.widgetWithText(FilledButton, 'Approve'));
    await tester.pumpAndSettle();
    expect(owner.approved, isFalse);
    expect(find.text('Withdrawn'), findsOneWidget);
    expect(find.text('No pending requests'), findsOneWidget);
  });
  testWidgets('open Relay details reflect revocation without a decision',
      (tester) async {
    final owner = _RelayOwner()..removed = true;
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DeviceAccessScreen(access: owner)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phone'));
    await tester.pumpAndSettle();
    expect(find.text('Awaiting approval'), findsOneWidget);
    owner.delayedHost = Completer<Map<String, dynamic>>();
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 12));
    await tester.pump();
    expect(find.textContaining('Status not confirmed'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Allow Relay access'))
            .onPressed,
        isNull);
    owner.delayedHost = null;
    owner.revokeVisible = true;
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.text('Authorization removed'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Allow Relay access'))
            .onPressed,
        isNull);
    expect(owner.operations, isEmpty);
  });
  testWidgets('revoked Relay grant is not approved from a stale confirmation',
      (tester) async {
    final owner = _RelayOwner()..removed = true;
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DeviceAccessScreen(access: owner)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phone'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Allow Relay access'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(AlertDialog), matching:
        find.textContaining('does not grant direct access')), findsOneWidget);
    owner.revokeVisible = true;
    await tester.tap(find.widgetWithText(FilledButton, 'Approve'));
    await tester.pumpAndSettle();
    expect(owner.operations, isEmpty);
    expect(find.text('No pending requests'), findsOneWidget);
    expect(find.text('Relay · Studio · Phone · Authorization removed'),
        findsOneWidget);
    expect(find.textContaining('Approved Phone'), findsNothing);
  });
}
