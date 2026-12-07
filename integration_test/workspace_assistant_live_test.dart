import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/settings/app_settings.dart';
import 'package:omni_code/src/settings/app_settings_store.dart';
import 'package:omni_code/src/theme/app_theme.dart';
import 'package:omni_code/src/widgets/workspace_agent_panel.dart';
import 'package:omni_code/src/widgets/workspace_assistant_discussion.dart';

/// Run only against the opt-in isolated Bridge fixture, with adb reverse 19847.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
      'native assistant with real model, history, and confirmed persistence',
      (tester) async {
    const url = String.fromEnvironment('WA_BRIDGE_URL');
    const token = String.fromEnvironment('WA_TOKEN');
    const clientId = String.fromEnvironment('WA_CLIENT_ID');
    const projectId = String.fromEnvironment('WA_PROJECT_ID');
    expect(url, 'http://127.0.0.1:19847');
    expect(token, isNotEmpty);
    final store = createAppSettingsStore(name: 'wa-isolated-device-settings');
    appSettingsController.debugReplaceStore(store);
    await appSettingsController.save(AppSettings.defaults().copyWith(
        bridgeUrl: url,
        bridgeToken: token,
        clientId: clientId,
        appLanguage: 'zh',
        autoTaskAnalysisEnabled: false));
    final captureKey = GlobalKey();
    final client = BridgeClient();
    addTearDown(client.dispose);
    await client.workspaceAgentRequest(action: '/model', method: 'PUT', body: {
      'selection': {
        'provider_id': const String.fromEnvironment('WA_MODEL_PROVIDER'),
        'model': const String.fromEnvironment('WA_MODEL'),
      }
    });
    final projects = await client.listProjects();
    await tester.pumpWidget(AnimatedBuilder(
        animation: appSettingsController,
        builder: (context, _) => RepaintBoundary(
            key: captureKey,
            child: MaterialApp(
              locale: const Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: appSettingsController.settings.themeMode ==
                      AppThemeModeSetting.dark
                  ? AppTheme.darkTheme
                  : AppTheme.lightTheme,
              home: WorkspaceAgentChat(
                  client: client,
                  projectId: projectId,
                  projects: projects,
                  fullPage: true),
            ))));
    Future<void> waitFor(bool Function() ready) async {
      final clock = Stopwatch()..start();
      while (!ready() && clock.elapsed < const Duration(seconds: 110)) {
        await tester.pump(const Duration(milliseconds: 200));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(ready(), isTrue,
          reason: 'Native UI did not reach the expected real-service state');
    }

    await waitFor(() =>
        find.byIcon(Icons.mic_none_rounded).evaluate().isNotEmpty &&
        find.textContaining('正在检查历史会话并准备答复').evaluate().isEmpty);
    final directory = await getApplicationDocumentsDirectory();
    Future<void> archive(String name, List<int> bytes) async {
      await File('${directory.path}/$name').writeAsBytes(bytes);
      const destination = String.fromEnvironment('WA_ARTIFACT_URL');
      if (destination.isNotEmpty) {
        expect(destination, 'http://127.0.0.1:19848');
        final connection = HttpClient()
          ..connectionTimeout = const Duration(seconds: 10);
        try {
          final request =
              await connection.postUrl(Uri.parse('$destination/$name'));
          request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
          request.add(bytes);
          final response = await request.close();
          expect(response.statusCode, 201,
              reason: 'Evidence must be archived before test-app cleanup');
          await response.drain<void>();
        } finally {
          connection.close(force: true);
        }
      }
    }

    Future<void> screenshot(String name) async {
      await tester.pumpAndSettle();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      final image = await (captureKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary)
          .toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await archive('$name.png', bytes!.buffer.asUint8List());
      image.dispose();
    }

    await screenshot('wa-native-empty');
    final input = find.byKey(const Key('agent-chat-input'));
    await tester.tap(input);
    await tester.enterText(input, '只讨论离线草稿恢复需求');
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byIcon(Icons.send_rounded), findsOneWidget);
    expect(find.byIcon(Icons.mic_none_rounded), findsNothing);
    await screenshot('wa-native-draft');
    Future<void> send(String text) async {
      await waitFor(() => tester.widget<TextField>(input).enabled != false);
      await tester.tap(input);
      await tester.enterText(input, text);
      await waitFor(() =>
          find.byIcon(Icons.send_rounded).hitTestable().evaluate().isNotEmpty);
      await tester.tap(find.byIcon(Icons.send_rounded).hitTestable());
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> tapVisible(Finder target) async {
      FocusManager.instance.primaryFocus?.unfocus();
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      for (var attempt = 0; attempt < 6; attempt++) {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        if (target.hitTestable().evaluate().isNotEmpty) break;
        await tester.drag(find.byKey(const Key('agent-chat-messages')),
            const Offset(0, -220));
        await tester.pumpAndSettle();
      }
      expect(target.hitTestable(), findsOneWidget,
          reason:
              'Confirm/cancel must be visibly tappable after dismissing the real IME');
      await tester.tap(target.hitTestable());
      await tester.pump(const Duration(milliseconds: 300));
    }

    await send(
        '我有一个需求：让编辑草稿在断网后可以恢复。请回答恢复的注意事项，列出本项目讨论过离线草稿恢复的相关会话供参考，并保留这个尚未执行的需求。现在仅讨论，不执行。');
    await waitFor(
        () => find.byType(WorkspaceAssistantDiscussion).evaluate().isNotEmpty);
    final discussion = tester.widget<WorkspaceAssistantDiscussion>(
        find.byType(WorkspaceAssistantDiscussion).last);
    final related = discussion.discussion['related_sessions'] as List;
    expect(related.length, greaterThanOrEqualTo(1));
    expect(discussion.discussion['project_id'], projectId);
    expect(find.byKey(const Key('assistant-create-requirement-session')),
        findsOneWidget);
    if (related.length > 3) {
      final more = find.byKey(const Key('assistant-related-view-more'));
      await tapVisible(more);
      expect(
          find.byKey(ValueKey(
              'assistant-related-${(related.last as Map)['session_id']}')),
          findsOneWidget);
    }
    await screenshot('wa-native-discussion');
    expect((await client.listSessions(forceRefresh: true)).length, 4,
        reason: 'Discussion must not create work');
    await send('只把本机界面主题改为深色，先展示差异等待确认，其他设置不动。');
    await waitFor(() => find.text('确认修改').evaluate().isNotEmpty);
    expect(
        appSettingsController.settings.themeMode, AppThemeModeSetting.system);
    await tapVisible(find.text('取消').last);
    await waitFor(() => find.textContaining('已取消未完成').evaluate().isNotEmpty);
    expect(
        appSettingsController.settings.themeMode, AppThemeModeSetting.system);
    await send('现在仍只把本机界面主题改为深色，请重新生成待确认方案。');
    await waitFor(() => find.text('确认修改').evaluate().isNotEmpty);
    await tapVisible(find.text('确认修改'));
    await waitFor(() =>
        appSettingsController.settings.themeMode == AppThemeModeSetting.dark);
    await waitFor(() => find.textContaining('✓ 已更新').evaluate().isNotEmpty);
    expect(jsonDecode((await store.read())!)['theme_mode'], 'dark');
    FocusManager.instance.primaryFocus?.unfocus();
    await screenshot('wa-native-settings-applied');
    expect(tester.takeException(), isNull);
    await archive(
        'wa-native-report.json',
        utf8.encode(jsonEncode({
          'passed': true,
          'captured_at': DateTime.now().toUtc().toIso8601String(),
          'related_sessions': related.length,
          'no_implicit_session': true,
          'cancel_preserved_value': true,
          'confirmed_device_setting_persisted': true,
          'real_model': const String.fromEnvironment('WA_MODEL'),
        })));
    await tester.pumpWidget(const SizedBox());
  }, timeout: const Timeout(Duration(minutes: 12)));
}
