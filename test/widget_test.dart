import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:omni_code/src/app.dart';
import 'package:omni_code/src/app_routes.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/providers/api_providers.dart';
import 'package:omni_code/src/models.dart';
import 'package:omni_code/src/screens/home_screen.dart';
import 'package:omni_code/src/screens/session_detail_screen.dart';
import 'package:omni_code/src/settings/app_settings.dart';
import 'package:omni_code/src/services/session_event_service.dart';
import 'package:omni_code/src/settings/app_settings_store.dart';

void main() {
  setUp(() {
    appSettingsController.debugReplaceStore(_MemoryAppSettingsStore());
    appSettingsController.debugReplaceSettings(AppSettings.defaults());
  });

  testWidgets('Omni Code home screen renders', (WidgetTester tester) async {
    await tester.pumpWidget(const OmniCodeApp());

    expect(find.byType(Scaffold), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    sessionEventService.dispose();
    await tester.pump();
  });

  testWidgets('cold invalid link displays the target and returns to home',
      (tester) async {
    tester.platformDispatcher.defaultRouteNameTestValue = '/unknown-target';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    await tester.pumpWidget(const OmniCodeApp());
    await tester.pump();
    expect(find.textContaining('/unknown-target'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(HomeScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    sessionEventService.dispose();
    await tester.pump();
  });

  for (final forbidden in [false, true]) {
    testWidgets('unavailable session link returns to home (forbidden: $forbidden)',
        (tester) async {
      final client = BridgeClient(httpClient: MockClient((request) async {
        expect(request.url.path, '/v2/sessions');
        expect(request.url.queryParameters['project_id'], 'demo');
        return forbidden
            ? http.Response('{"message":"Permission denied"}', 403)
            : http.Response('{"data":[]}', 200);
      }));
      addTearDown(client.dispose);
      tester.platformDispatcher.defaultRouteNameTestValue =
          AppRoutes.session('demo', 'missing');
      addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
      await tester.pumpWidget(ProviderScope(
          overrides: [bridgeClientProvider.overrideWithValue(client)],
          child: const OmniCodeApp()));
      final retry = find.widgetWithText(FilledButton, 'Retry');
      for (var attempt = 0; attempt < 32 && retry.evaluate().isEmpty; attempt++) {
        await tester.pump(const Duration(seconds: 8));
      }
      expect(retry, findsOneWidget);
      expect(find.textContaining(forbidden ? 'Permission denied' : 'Session not found: missing'), findsOneWidget);
      expect(find.byType(SessionDetailScreen), findsNothing);
      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(HomeScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      sessionEventService.dispose();
      await tester.pump();
    });
  }

  testWidgets('session route uses passed summary without route loader',
      (WidgetTester tester) async {
    await tester.pumpWidget(const OmniCodeApp());
    await tester.pump();

    final session = SessionSummary(
      id: 'session-1',
      projectId: 'project-1',
      title: 'Session One',
      agentId: 'codex',
      briefReplyMode: false,
      status: SessionStatus.idle,
      updatedAt: DateTime(2026, 5, 5, 11),
      unreadCount: 0,
    );

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed(
      AppRoutes.session(session.projectId, session.id),
      arguments: session,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(SessionDetailScreen), findsOneWidget);
    expect(find.byKey(const Key('route-loading-skeleton')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(seconds: 7));
  });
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
