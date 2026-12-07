import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/models.dart';
import 'package:omni_code/src/screens/project_detail_screen.dart';
import 'package:omni_code/src/settings/app_settings.dart';
import 'package:omni_code/src/settings/app_settings_store.dart';
import 'package:omni_code/src/theme/app_theme.dart';
import 'package:omni_code/src/widgets/create_session_dialog.dart';
import 'package:omni_code/src/widgets/app_card.dart';

Map<String, dynamic> _agentJson({
  required String id,
  required String label,
  required bool installed,
  required List<String> aliases,
  required List<String> compatibleFormats,
  bool selectable = true,
  bool defaultSelected = false,
  String? installedPath,
  String installHint = '',
}) {
  return {
    'id': id,
    'label': label,
    'aliases': aliases,
    'selectable': selectable,
    'default_selected': defaultSelected,
    'compatible_formats': compatibleFormats,
    'installed': installed,
    'installed_path': installedPath,
    'install_hint': installHint,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    appSettingsController.debugReplaceStore(_MemoryAppSettingsStore());
    appSettingsController.debugReplaceSettings(AppSettings.defaults());
  });

  testWidgets('project detail load more shows all sessions', (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    var requestCount = 0;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/v2/sessions' &&
            request.url.queryParameters['project_id'] == 'project-1') {
          requestCount += 1;
          return http.Response(
            jsonEncode({
              'data': [
                for (var i = 8; i >= 1; i--)
                  _sessionJson(
                    id: 'session-$i',
                    projectId: 'project-1',
                    title: 'Session $i',
                    updatedAt: '2026-05-05T${10 + i}:00:00.000',
                    preview: i == 8
                        ? ':codex-file-citation{path="/tmp/drawing.pdf" purpose="output"}'
                        : 'Preview $i',
                  ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'project-1',
                  'name': 'Project One',
                  'root_path': '/tmp/project-1',
                  'updated_at': '2026-05-05T11:00:00.000',
                  'session_count': 8,
                  'last_session_preview': 'Preview 8',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/v2/project-runtimes') {
          expect(request.url.queryParameters['project_id'], 'project-1');
          return http.Response(
            '{"data":[{"project_id":"project-1","project_name":"Project One",'
            '"runtimes":[{"directory":"web","name":"Web server","phase":"starting","location":"host"}]}]}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: ProjectDetailScreen(
          client: client,
          project: _project(
            id: 'project-1',
            name: 'Project One',
            updatedAt: DateTime(2026, 5, 5, 11),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final runtimeStrip = find.byKey(const Key('project-runtime-status-strip'));
    expect(find.descendant(of: runtimeStrip, matching: find.text('Web server')), findsOneWidget);
    expect(find.descendant(of: runtimeStrip, matching: find.text('Starting')), findsOneWidget);

    final l10n = AppLocalizations.of(
      tester.element(find.byType(ProjectDetailScreen)),
    )!;
    final loadMore = find.text(l10n.loadMoreSessionsLabel);

    expect(find.text('drawing.pdf'), findsOneWidget);
    final firstFocus = FocusManager.instance.primaryFocus;
    expect(firstFocus?.hasPrimaryFocus, isTrue);
    expect(
      find.descendant(
        of: find.byWidget(
            firstFocus!.context!.findAncestorWidgetOfExactType<AppCard>()!),
        matching: find.text('Session 8'),
      ),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, isNot(same(firstFocus)));
    expect(
      find.descendant(
        of: find.byWidget(FocusManager.instance.primaryFocus!.context!
            .findAncestorWidgetOfExactType<AppCard>()!),
        matching: find.text('Session 7'),
      ),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, same(firstFocus));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, isNot(same(firstFocus)));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, same(firstFocus));

    expect(find.text('Session 8'), findsWidgets);
    expect(find.text('Session 2'), findsWidgets);
    expect(find.text('Session 1'), findsNothing);
    expect(loadMore, findsOneWidget);
    expect(
      find.byKey(const Key('project-ai-approval-prompt-entry')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('project-ai-approval-prompt-field')),
      findsNothing,
    );

    await tester.ensureVisible(loadMore);
    await tester.tap(loadMore);
    await tester.pumpAndSettle();

    expect(find.text('Session 2'), findsWidgets);
    expect(find.text('Session 1'), findsWidgets);
    expect(find.text(l10n.loadMoreSessionsLabel), findsNothing);

    expect(requestCount, 1);
    expect(find.text(l10n.loadMoreSessionsLabel), findsNothing);
  });

  testWidgets('project detail shows cache then refreshes in background',
      (tester) async {
    var sessionRequests = 0;
    final refreshResponse = Completer<http.Response>();
    final project = _project(
      id: 'project-1',
      name: 'Project One',
      updatedAt: DateTime(2026, 5, 5, 11),
    );
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/v2/sessions' &&
            request.url.queryParameters['project_id'] == 'project-1') {
          sessionRequests += 1;
          if (sessionRequests == 1) {
            return http.Response(
              jsonEncode({
                'data': [
                  _sessionJson(
                    id: 'cached-session',
                    projectId: 'project-1',
                    title: 'Cached Session',
                    updatedAt: '2026-05-05T10:00:00.000',
                    preview: 'Cached preview',
                  ),
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return refreshResponse.future;
        }
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': project.id,
                  'name': project.name,
                  'root_path': project.rootPath,
                  'updated_at': project.updatedAt.toIso8601String(),
                  'session_count': 1,
                  'last_session_preview': 'Fresh preview',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    )..debugSeedProjects([project]);

    await client.listDomainSessions(
      projectId: project.id,
      forceRefresh: true,
    );
    await tester.pumpWidget(
      _TestApp(
        home: ProjectDetailScreen(client: client, project: project),
      ),
    );
    await tester.pump();

    expect(find.text('Cached Session'), findsWidgets);
    expect(sessionRequests, 2);

    refreshResponse.complete(
      http.Response(
        jsonEncode({
          'data': [
            _sessionJson(
              id: 'fresh-session',
              projectId: 'project-1',
              title: 'Fresh Session',
              updatedAt: '2026-05-05T12:00:00.000',
              preview: 'Fresh preview',
            ),
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Fresh Session'), findsWidgets);
    expect(find.text('Cached Session'), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();

    expect(sessionRequests, 3);
  });

  testWidgets('project detail updates sidebar collapse immediately',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/v2/sessions' &&
            request.url.queryParameters['project_id'] == 'project-1') {
          return http.Response(
            jsonEncode({
              'data': [
                _sessionJson(
                  id: 'session-1',
                  projectId: 'project-1',
                  title: 'Session 1',
                  updatedAt: '2026-05-05T11:00:00.000',
                  preview: 'Preview 1',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'project-1',
                  'name': 'Project One',
                  'root_path': '/tmp/project-1',
                  'updated_at': '2026-05-05T11:00:00.000',
                  'session_count': 1,
                  'last_session_preview': 'Preview 1',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: ProjectDetailScreen(
          client: client,
          project: _project(
            id: 'project-1',
            name: 'Project One',
            updatedAt: DateTime(2026, 5, 5, 11),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byTooltip('Collapse navigation'), findsOneWidget);
    expect(appSettingsController.settings.desktopNavigationCollapsed, isFalse);

    await tester.tap(find.byTooltip('Collapse navigation'));
    await tester.pump();

    expect(appSettingsController.settings.desktopNavigationCollapsed, isTrue);
    expect(find.byTooltip('Expand navigation'), findsOneWidget);
  });

  testWidgets('project detail search is debounced', (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/v2/sessions' &&
            request.url.queryParameters['project_id'] == 'project-1') {
          return http.Response(
            jsonEncode({
              'data': [
                _sessionJson(
                  id: 'session-1',
                  projectId: 'project-1',
                  title: 'Alpha Session',
                  updatedAt: '2026-05-05T11:00:00.000',
                  preview: 'Build alpha',
                ),
                _sessionJson(
                  id: 'session-2',
                  projectId: 'project-1',
                  title: 'Beta Session',
                  updatedAt: '2026-05-05T10:00:00.000',
                  preview: 'Build beta',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'project-1',
                  'name': 'Project One',
                  'root_path': '/tmp/project-1',
                  'updated_at': '2026-05-05T11:00:00.000',
                  'session_count': 2,
                  'last_session_preview': 'Build alpha',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: ProjectDetailScreen(
          client: client,
          project: _project(
            id: 'project-1',
            name: 'Project One',
            updatedAt: DateTime(2026, 5, 5, 11),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Alpha Session'), findsWidgets);
    expect(find.text('Beta Session'), findsWidgets);

    await tester.enterText(
      find.byKey(const Key('project-session-search-field')),
      'alpha',
    );
    await tester.pump();

    expect(find.text('Alpha Session'), findsWidgets);
    expect(find.text('Beta Session'), findsWidgets);

    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Alpha Session'), findsWidgets);
    expect(find.text('Beta Session'), findsNothing);
  });

  testWidgets('create session dialog includes provider selection',
      (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/agents') {
          return http.Response(
            jsonEncode({
              'data': [
                _agentJson(
                  id: 'codex',
                  label: 'Codex',
                  aliases: const ['codex'],
                  compatibleFormats: const ['codex'],
                  defaultSelected: true,
                  installed: true,
                  installedPath: '/usr/local/bin/codex',
                  installHint: 'manual',
                ),
                _agentJson(
                  id: 'claude_code',
                  label: 'Claude Code',
                  aliases: const ['claude_code', 'claudecode'],
                  compatibleFormats: const ['anthropic-messages'],
                  installed: true,
                  installedPath: '/usr/local/bin/claude',
                  installHint: 'manual',
                ),
                _agentJson(
                  id: 'open_code',
                  label: 'OpenCode',
                  aliases: const ['open_code', 'opencode'],
                  compatibleFormats: const [
                    'openai-compatible',
                    'anthropic-messages',
                    'codex',
                  ],
                  installed: false,
                  installHint: 'install via brew',
                ),
                _agentJson(
                  id: 'custom',
                  label: 'Custom Agent',
                  aliases: const ['fallback'],
                  compatibleFormats: const ['openai-compatible'],
                  selectable: false,
                  installed: false,
                  installHint: 'n/a',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/settings') {
          return http.Response(
            jsonEncode({
              'data': {
                'model_providers': [
                  {
                    'id': 'codex-provider',
                    'name': 'Codex Provider',
                    'base_url': 'https://example.com/v1',
                    'format': 'codex',
                    'enabled': true,
                    'priority': 0,
                    'model': 'gpt-5.4',
                  },
                ],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  showDialog<CreateSessionDialogResult>(
                    context: context,
                    builder: (_) => CreateSessionDialog(client: client),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(tester.element(find.byType(AlertDialog)))!;
    expect(find.text(l10n.providerSessionLabel), findsOneWidget);
    expect(find.text(l10n.modelSessionLabel), findsOneWidget);
    expect(find.text(l10n.reasoningEffortSessionLabel), findsNothing);
    expect(find.text(l10n.agentInstalledStatus), findsNothing);

    await tester.tap(find.byKey(const Key('new-session-provider-selector')));
    await tester.pumpAndSettle();
    expect(find.text(l10n.providerAuto).last, findsOneWidget);
    expect(find.text(l10n.providerDefault).last, findsOneWidget);
    await tester.tap(find.text('Codex Provider').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-session-model-selector')));
    await tester.pumpAndSettle();
    expect(find.text('gpt-5.4'), findsOneWidget);
    await tester.tap(find.text('gpt-5.4'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'New Session');
    await tester.tap(find.text(l10n.create));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('create session dialog blocks create until agent is installed',
      (tester) async {
    var installCalls = 0;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/agents') {
          return http.Response(
            jsonEncode({
              'data': [
                _agentJson(
                  id: 'codex',
                  label: 'Codex',
                  aliases: const ['codex'],
                  compatibleFormats: const ['codex'],
                  defaultSelected: true,
                  installed: false,
                  installHint: 'npm install -g @openai/codex',
                ),
                _agentJson(
                  id: 'claude_code',
                  label: 'Claude Code',
                  aliases: const ['claude_code', 'claudecode'],
                  compatibleFormats: const ['anthropic-messages'],
                  installed: true,
                  installedPath: '/usr/local/bin/claude',
                  installHint: 'manual',
                ),
                _agentJson(
                  id: 'open_code',
                  label: 'OpenCode',
                  aliases: const ['open_code', 'opencode'],
                  compatibleFormats: const [
                    'openai-compatible',
                    'anthropic-messages',
                    'codex',
                  ],
                  installed: true,
                  installedPath: '/usr/local/bin/opencode',
                  installHint: 'manual',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' && request.url.path == '/agents/install') {
          installCalls += 1;
          return http.Response(
            jsonEncode({
              'data': {
                'agent': 'codex',
                'success': true,
                'message': 'installed successfully',
                'installed_path': '/usr/local/bin/codex',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/settings') {
          return http.Response(
            jsonEncode({
              'data': {
                'model_providers': [],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  showDialog<CreateSessionDialogResult>(
                    context: context,
                    builder: (_) => CreateSessionDialog(client: client),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(tester.element(find.byType(AlertDialog)))!;
    expect(find.text(l10n.agentNotInstalledStatus), findsOneWidget);
    expect(find.text('npm install -g @openai/codex'), findsOneWidget);
    expect(
        find.text('Codex (${l10n.agentNotInstalledStatus})'), findsOneWidget);

    final installButton = tester.widget<FilledButton>(
      find.byKey(const Key('create-or-install-agent-button')),
    );
    expect(installButton.onPressed, isNotNull);
    expect(find.text(l10n.installAgent), findsOneWidget);

    await tester.tap(find.byKey(const Key('create-or-install-agent-button')));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(installCalls, 1);
    expect(find.text(l10n.agentInstalledStatus), findsNothing);

    final enabledCreateButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, l10n.create),
    );
    expect(enabledCreateButton.onPressed, isNotNull);
  });

  testWidgets(
      'create session dialog shows install error and keeps install button',
      (tester) async {
    var installCalls = 0;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/agents') {
          return http.Response(
            jsonEncode({
              'data': [
                _agentJson(
                  id: 'codex',
                  label: 'Codex',
                  aliases: const ['codex'],
                  compatibleFormats: const ['codex'],
                  defaultSelected: true,
                  installed: false,
                  installHint: 'npm install -g @openai/codex',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' && request.url.path == '/agents/install') {
          installCalls += 1;
          return http.Response(
            jsonEncode({
              'data': {
                'agent': 'codex',
                'success': false,
                'message': 'install failed',
                'installed_path': null,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/settings') {
          return http.Response(
            jsonEncode({
              'data': {
                'model_providers': [],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  showDialog<CreateSessionDialogResult>(
                    context: context,
                    builder: (_) => CreateSessionDialog(client: client),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(tester.element(find.byType(AlertDialog)))!;
    await tester.tap(find.byKey(const Key('create-or-install-agent-button')));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(installCalls, 1);
    expect(find.text('install failed'), findsOneWidget);
    expect(find.byKey(const Key('agent-install-error')), findsOneWidget);
    expect(find.text(l10n.installAgent), findsOneWidget);
    expect(find.text(l10n.agentNotInstalledStatus), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('create session dialog restores provider and model for project',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        lastSelectedProviderByProject: const {
          'project-1': 'provider-2',
        },
        lastSelectedModelByProject: const {'project-1': 'saved-model'},
      ),
    );
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/agents') {
          return http.Response(
            jsonEncode({
              'data': [
                _agentJson(
                  id: 'codex',
                  label: 'Codex',
                  aliases: const ['codex'],
                  compatibleFormats: const ['codex'],
                  defaultSelected: true,
                  installed: true,
                  installedPath: '/usr/local/bin/codex',
                  installHint: 'manual',
                ),
                _agentJson(
                  id: 'claude_code',
                  label: 'Claude Code',
                  aliases: const ['claude_code', 'claudecode'],
                  compatibleFormats: const ['anthropic-messages'],
                  installed: true,
                  installedPath: '/usr/local/bin/claude',
                  installHint: 'manual',
                ),
                _agentJson(
                  id: 'open_code',
                  label: 'OpenCode',
                  aliases: const ['open_code', 'opencode'],
                  compatibleFormats: const [
                    'openai-compatible',
                    'anthropic-messages',
                    'codex',
                  ],
                  installed: true,
                  installedPath: '/usr/local/bin/opencode',
                  installHint: 'manual',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/settings') {
          return http.Response(
            jsonEncode({
              'data': {
                'model_providers': [
                  {
                    'id': 'provider-1',
                    'name': 'Provider One',
                    'base_url': 'https://example.com/v1',
                    'format': 'codex',
                    'enabled': true,
                    'priority': 0,
                  },
                  {
                    'id': 'provider-2',
                    'model': 'saved-model',
                    'name': 'Provider Two',
                    'base_url': 'https://example.com/v2',
                    'format': 'codex',
                    'enabled': true,
                    'priority': 1,
                  },
                ],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    // Reopening normally has cached agents before providers load.
    // The saved provider must survive the still-empty provider list.
    await client.listAgents();

    await tester.pumpWidget(
      _TestApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  showDialog<CreateSessionDialogResult>(
                    context: context,
                    builder: (_) => CreateSessionDialog(
                      client: client,
                      initialProviderId: appSettingsController
                          .settings.lastSelectedProviderByProject['project-1'],
                      initialModel: appSettingsController
                          .settings.lastSelectedModelByProject['project-1'],
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Provider Two'), findsOneWidget);
    final modelField = tester.widget<DropdownButtonFormField<String?>>(
      find.byKey(const Key('new-session-model-selector')),
    );
    expect(modelField.initialValue, 'saved-model');
  });

  testWidgets(
      'create session dialog defaults to default when project has no saved provider',
      (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/agents') {
          return http.Response(
            jsonEncode({
              'data': [
                _agentJson(
                  id: 'codex',
                  label: 'Codex',
                  aliases: const ['codex'],
                  compatibleFormats: const ['codex'],
                  defaultSelected: true,
                  installed: true,
                  installedPath: '/usr/local/bin/codex',
                  installHint: 'manual',
                ),
                _agentJson(
                  id: 'claude_code',
                  label: 'Claude Code',
                  aliases: const ['claude_code', 'claudecode'],
                  compatibleFormats: const ['anthropic-messages'],
                  installed: true,
                  installedPath: '/usr/local/bin/claude',
                  installHint: 'manual',
                ),
                _agentJson(
                  id: 'open_code',
                  label: 'OpenCode',
                  aliases: const ['open_code', 'opencode'],
                  compatibleFormats: const [
                    'openai-compatible',
                    'anthropic-messages',
                    'codex',
                  ],
                  installed: true,
                  installedPath: '/usr/local/bin/opencode',
                  installHint: 'manual',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/settings') {
          return http.Response(
            jsonEncode({
              'data': {
                'model_providers': [
                  {
                    'id': 'provider-1',
                    'name': 'Provider One',
                    'base_url': 'https://example.com/v1',
                    'format': 'codex',
                    'enabled': true,
                    'priority': 0,
                  },
                ],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  showDialog<CreateSessionDialogResult>(
                    context: context,
                    builder: (_) => CreateSessionDialog(
                      client: client,
                      initialProviderId: appSettingsController
                          .settings.lastSelectedProviderByProject['project-1'],
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(tester.element(find.byType(AlertDialog)))!;
    final providerField = tester.widget<DropdownButtonFormField<String>>(
      find.byType(DropdownButtonFormField<String>).at(1),
    );
    expect(providerField.initialValue, '__default_provider__');
    expect(find.text(l10n.providerDefault), findsWidgets);
  });

  testWidgets('create session dialog uses selectable agents and server default',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(lastSelectedAgent: 'unknown-agent'),
    );
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/agents') {
          return http.Response(
            jsonEncode({
              'data': [
                _agentJson(
                  id: 'custom',
                  label: 'Custom Agent',
                  aliases: const ['fallback'],
                  compatibleFormats: const ['openai-compatible'],
                  selectable: false,
                  installed: false,
                  installHint: 'n/a',
                ),
                _agentJson(
                  id: 'open_code',
                  label: 'OpenCode',
                  aliases: const ['open_code', 'opencode'],
                  compatibleFormats: const [
                    'openai-compatible',
                    'anthropic-messages',
                    'codex',
                  ],
                  defaultSelected: true,
                  installed: true,
                  installedPath: '/usr/local/bin/opencode',
                  installHint: 'manual',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/settings') {
          return http.Response(
            jsonEncode({
              'data': {
                'model_providers': [],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  showDialog<CreateSessionDialogResult>(
                    context: context,
                    builder: (_) => CreateSessionDialog(client: client),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('OpenCode'), findsOneWidget);
    expect(find.text('Custom Agent'), findsNothing);
  });

  testWidgets(
      'create session dialog shows cached agents before background refresh completes',
      (tester) async {
    final refreshResponse = Completer<http.Response>();
    var agentRequests = 0;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/agents') {
          agentRequests += 1;
          if (agentRequests == 1) {
            return http.Response(
              jsonEncode({
                'data': [
                  _agentJson(
                    id: 'cached_agent',
                    label: 'Cached Agent',
                    aliases: const ['cached_agent'],
                    compatibleFormats: const ['codex'],
                    defaultSelected: true,
                    installed: true,
                    installedPath: '/usr/local/bin/cached-agent',
                    installHint: 'manual',
                  ),
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return refreshResponse.future;
        }
        if (request.method == 'GET' && request.url.path == '/settings') {
          return http.Response(
            jsonEncode({
              'data': {
                'model_providers': [],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await client.listAgents();

    await tester.pumpWidget(
      _TestApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  showDialog<CreateSessionDialogResult>(
                    context: context,
                    builder: (_) => CreateSessionDialog(client: client),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('open'));
    await tester.pump();

    expect(find.text('Cached Agent'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    refreshResponse.complete(
      http.Response(
        jsonEncode({
          'data': [
            _agentJson(
              id: 'updated_agent',
              label: 'Updated Agent',
              aliases: const ['updated_agent'],
              compatibleFormats: const ['codex'],
              defaultSelected: true,
              installed: true,
              installedPath: '/usr/local/bin/updated-agent',
              installHint: 'manual',
            ),
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    await tester.pumpAndSettle();

    expect(agentRequests, 2);
    expect(find.text('Updated Agent'), findsOneWidget);
    expect(find.text('Cached Agent'), findsNothing);
  });

  testWidgets(
      'create session dialog shows persisted cached agents before initial refresh completes',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        cachedAgents: const [
          AgentSummary(
            descriptor: AgentDescriptor(
              id: 'persisted_agent',
              label: 'Persisted Agent',
              aliases: ['persisted_agent'],
              defaultSelected: true,
              compatibleFormats: [ApiFormat.codex],
            ),
            installed: true,
            installHint: 'manual',
            installedPath: '/usr/local/bin/persisted-agent',
          ),
        ],
      ),
    );

    final refreshResponse = Completer<http.Response>();
    var agentRequests = 0;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/agents') {
          agentRequests += 1;
          return refreshResponse.future;
        }
        if (request.method == 'GET' && request.url.path == '/settings') {
          return http.Response(
            jsonEncode({
              'data': {
                'model_providers': [],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  showDialog<CreateSessionDialogResult>(
                    context: context,
                    builder: (_) => CreateSessionDialog(client: client),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('open'));
    await tester.pump();

    expect(agentRequests, 1);
    expect(find.text('Persisted Agent'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    refreshResponse.complete(
      http.Response(
        jsonEncode({
          'data': [
            _agentJson(
              id: 'fresh_agent',
              label: 'Fresh Agent',
              aliases: const ['fresh_agent'],
              compatibleFormats: const ['codex'],
              defaultSelected: true,
              installed: true,
              installedPath: '/usr/local/bin/fresh-agent',
              installHint: 'manual',
            ),
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Fresh Agent'), findsOneWidget);
    expect(find.text('Persisted Agent'), findsNothing);
  });
}

class _TestApp extends StatelessWidget {
  const _TestApp({required this.home});

  final Widget home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      home: home,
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

class _MemoryAppSettingsStore implements AppSettingsStore {
  String? _value;

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String value) async {
    _value = value;
  }
}

ProjectSummary _project({
  required String id,
  required String name,
  required DateTime updatedAt,
}) {
  return ProjectSummary(
    id: id,
    name: name,
    rootPath: '/tmp/$id',
    updatedAt: updatedAt,
    sessionCount: 0,
    lastSessionPreview: null,
  );
}

Map<String, Object?> _sessionJson({
  required String id,
  required String projectId,
  required String title,
  required String updatedAt,
  String? preview,
  String? reasoningEffort,
}) {
  return {
    'id': id,
    'project_id': projectId,
    'title': title,
    'agent': 'codex',
    'brief_reply_mode': false,
    'status': 'idle',
    'updated_at': updatedAt,
    'unread_count': 0,
    'last_message_preview': preview,
    'pending_approval': null,
    'reasoning_effort': reasoningEffort,
  };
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
