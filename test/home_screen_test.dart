import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/app_routes.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/shortcuts/desktop_shortcut.dart';
import 'package:omni_code/src/shortcuts/desktop_shortcut_scope.dart';
import 'package:omni_code/src/models.dart';
import 'package:omni_code/src/widgets/project_avatar.dart';
import 'package:omni_code/src/widgets/first_work_composer.dart';
import 'package:omni_code/src/widgets/session_cache_scope.dart';
import 'package:omni_code/src/services/speech_input_service.dart';
import 'package:omni_code/src/screens/home_screen.dart';
import 'package:omni_code/src/screens/project_runtime_screen.dart';
import 'package:omni_code/src/screens/scheduled_tasks_screen.dart';
import 'package:omni_code/src/screens/settings_screen.dart';
import 'package:omni_code/src/settings/app_settings.dart';
import 'package:omni_code/src/settings/app_settings_store.dart';
import 'package:omni_code/src/theme/app_theme.dart';
import 'package:omni_code/src/widgets/desktop_navigation_sidebar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    appSettingsController.debugReplaceStore(_MemoryAppSettingsStore());
    appSettingsController.debugReplaceSettings(AppSettings.defaults());
  });

  for (final desktop in [true, false]) {
    testWidgets(
      '${desktop ? 'desktop' : 'phone'} status opens the original session and scheduling stays in navigation',
      (tester) async {
        tester.view.physicalSize = desktop
            ? const Size(1280, 900)
            : const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        appSettingsController.debugReplaceSettings(
          AppSettings.defaults().copyWith(
            bridgeUrl: 'http://studio.lan:8787',
            bridgeToken: 'fixture-client-token',
          ),
        );
        const link = {
          'session_id': 'session-status',
          'project_id': 'alpha',
          'session_title': 'Indexing workspace',
        };
        var dispatchLoads = 0;
        var hasScheduledTasks = true;
        final client = _RemoteHomeBridgeClient(
          httpClient: _FakeHttpClient((request) async {
            if (request.url.path == '/v2/connection') {
              expect(request.headers['authorization'], 'Bearer fixture-client-token');
              return http.Response('{"computer_name":"Studio Mac"}', 200);
            }
            if (request.url.path == '/workspace-agent/dispatch') {
              dispatchLoads++;
            }
            final data = switch (request.url.path) {
              '/projects' => [
                _projectJson(
                  id: 'alpha',
                  name: 'Alpha',
                  updatedAt: '2026-05-05T11:00:00Z',
                ),
              ],
              '/v2/sessions' => [
                _sessionJson(
                  id: 'session-status',
                  projectId: 'alpha',
                  title: 'Indexing workspace',
                  updatedAt: '2026-05-05T11:00:00Z',
                ),
              ],
              '/v2/session-status' => {
                'background_tasks': [
                  {...link, 'process_count': 2, 'needs_approval': true},
                ],
                'goals': [
                  {
                    ...link,
                    'objective': 'Recover the draft',
                    'status': 'paused',
                  },
                ],
              },
              '/v2/scheduled-tasks' => {
                'codex': {
                  'tasks': [
                    if (hasScheduledTasks)
                      {
                        'title': 'Review recent changes',
                        'schedule': 'RRULE:FREQ=DAILY;BYHOUR=9',
                        'status': 'paused',
                      },
                  ],
                },
                'claude': {
                  'tasks': [
                    if (hasScheduledTasks)
                      {
                        'title': 'Check release notes',
                        'schedule': '0 10 * * 1',
                        'project': 'Alpha',
                        'status': 'recurring',
                      },
                  ],
                },
              },
              _ => [],
            };
            return http.Response(
              jsonEncode({'data': data}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }),
        );
        addTearDown(client.dispose);
        await tester.pumpWidget(
          _TestApp(
            home: HomeScreen(client: client),
            onGenerateRoute: (settings) {
              if (settings.name == AppRoutes.scheduledTasks) {
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) => ScheduledTasksScreen(client: client),
                );
              }
              expect(
                settings.name,
                AppRoutes.session('alpha', 'session-status'),
              );
              return MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Original session')),
                ),
              );
            },
          ),
        );
        await tester.pumpAndSettle();

        if (!desktop) {
          await tester.tap(find.byKey(const Key('home-navigation-button')));
          await tester.pumpAndSettle();
        }
        final footer = find.byKey(const Key('navigation-account-connection'));
        expect(find.descendant(of: footer, matching: find.text('Studio Mac')),
            findsOneWidget);
        await tester.tap(footer);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        expect(find.text('Current connection'), findsOneWidget);
        expect(find.text('studio.lan:8787'), findsOneWidget);
        expect(find.text('Sign in'), findsOneWidget);
        expect(find.byKey(const Key('home-relay-entry')), findsNothing);
        if (!desktop) expect(find.byType(Drawer), findsNothing);
        await tester.tap(find.byType(CloseButton));
        await tester.pumpAndSettle();

        final summary = find.byKey(const Key('home-session-status'));
        expect(
          tester.getTopLeft(summary).dy,
          lessThan(tester.getTopLeft(find.text('Recent work')).dy),
        );
        expect(
          find.descendant(of: summary, matching: find.text('2')),
          findsOneWidget,
        );
        await tester.tap(summary);
        await tester.pumpAndSettle();
        expect(find.text('Needs approval'), findsOneWidget);
        expect(find.text('Paused'), findsOneWidget);
        await tester.tap(find.text('Recover the draft'));
        await tester.pumpAndSettle();
        expect(find.text('Original session'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        if (!desktop) {
          await tester.tap(find.byKey(const Key('home-navigation-button')));
          await tester.pumpAndSettle();
        }
        final scheduled = find.byKey(const Key('navigation-scheduled-tasks'));
        expect(find.descendant(of: scheduled, matching: find.text('2')),
            findsOneWidget);
        await tester.tap(scheduled);
        await tester.pumpAndSettle();
        expect(find.text('Review recent changes'), findsOneWidget);
        expect(find.text('RRULE:FREQ=DAILY;BYHOUR=9'), findsOneWidget);
        expect(find.text('Paused'), findsOneWidget);
        expect(find.text('Check release notes'), findsOneWidget);
        expect(find.textContaining(' · Alpha'), findsOneWidget);
        expect(find.text('Recurring'), findsOneWidget);

        hasScheduledTasks = false;
        await tester.tap(find.byTooltip('Refresh'));
        await tester.pumpAndSettle();
        expect(find.text('No local scheduled tasks.'), findsOneWidget);
        expect(find.text('No scheduled tasks saved to a project.'), findsOneWidget);
        expect(dispatchLoads, 0);
      },
    );
  }

  testWidgets('scheduled task management identifies the native task', (tester) async {
    final client = BridgeClient(httpClient: _FakeHttpClient((request) async {
      final data = request.url.path == '/v2/scheduled-tasks'
          ? {
              'codex': {
                'tasks': [
                  {'title': 'Review changes', 'native_id': 'review-changes',
                    'schedule': 'RRULE:FREQ=DAILY', 'status': 'active'},
                ],
              },
              'claude': {'tasks': []},
            }
          : [];
      return http.Response(jsonEncode({'data': data}), 200,
          headers: {'content-type': 'application/json'});
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(home: ScheduledTasksScreen(client: client)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Manage in agent'));
    await tester.pumpAndSettle();
    expect(find.text('review-changes'), findsOneWidget);
    expect(find.text('Copy management instructions'), findsOneWidget);
  });

  testWidgets('phone can open sign-in and the address editor before connecting',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _RemoteHomeBridgeClient(
      httpClient: _FakeHttpClient((_) async => http.Response('{}', 403)),
    );
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(
      home: HomeScreen(client: client),
      onGenerateRoute: (settings) {
        expect(settings.name, AppRoutes.settings);
        expect(settings.arguments, SettingsEntry.directAddress);
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => SettingsScreen(client: client, openDirectAddress: true),
        );
      },
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-navigation-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('navigation-account-connection')));
    await tester.pumpAndSettle();
    expect(find.text('No computer connected'), findsOneWidget);
    final address = find.text('Use computer address');
    final signIn = find.byKey(const Key('account-sign-in'));
    expect(tester.getCenter(signIn).dx, greaterThan(tester.getCenter(address).dx));
    await tester.tap(address);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-bridge-url')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-navigation-button')), findsOneWidget);
  });

  for (final (description, statusCode, goals, zeroCount, message) in [
    ('empty', 200, <Object>[], 2, null),
    ('missing Goals data', 200, null, 1, 'Goals unavailable'),
    ('unsupported Bridge', 404, null, 0, 'Status unavailable'),
    ('failed request', 500, null, 0, 'Status unavailable'),
  ]) {
    testWidgets('home session status handles $description', (tester) async {
      final response = Completer<http.Response>();
      final client = BridgeClient(
        httpClient: _FakeHttpClient((request) async {
          if (request.url.path == '/v2/session-status') return response.future;
          return http.Response('{"data":[]}', 200,
              headers: {'content-type': 'application/json'});
        }),
      );
      addTearDown(client.dispose);
      await tester.pumpWidget(_TestApp(home: HomeScreen(client: client)));
      await tester.pump();

      final status = find.byKey(const Key('home-session-status'));
      Finder inStatus(String text) =>
          find.descendant(of: status, matching: find.text(text));
      expect(inStatus('Loading status'), findsOneWidget);
      expect(inStatus('0'), findsNothing);

      response.complete(http.Response(
        jsonEncode({
          'data': {'background_tasks': [], 'goals': goals},
        }),
        statusCode,
        headers: {'content-type': 'application/json'},
      ));
      await tester.pumpAndSettle();

      expect(inStatus('Loading status'), findsNothing);
      expect(inStatus('—'), findsNothing);
      expect(inStatus('0'), findsNWidgets(zeroCount));
      if (message != null) expect(inStatus(message), findsOneWidget);
    });
  }

  testWidgets('home shows active project services and opens runtime management',
      (tester) async {
    var active = true;
    final client = BridgeClient(httpClient: _FakeHttpClient((request) async {
      final data = switch (request.url.path) {
        '/projects' => [
            _projectJson(id: 'alpha', name: 'Alpha', updatedAt: '2026-05-05T11:00:00Z'),
          ],
        '/v2/project-runtimes' => [
            if (active)
              {
                'project_id': 'alpha',
                'project_name': 'Alpha',
                'runtimes': [
                  {'directory': 'api', 'name': 'Alpha API', 'phase': 'running', 'location': 'host'},
                ],
              },
          ],
        '/v2/projects/alpha/runtime' => {'runtimes': [], 'targets': []},
        '/v2/session-status' => {'background_tasks': [], 'goals': []},
        _ => [],
      };
      return http.Response(jsonEncode({'data': data}), 200,
          headers: {'content-type': 'application/json'});
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(home: HomeScreen(client: client)));
    await tester.pumpAndSettle();

    final strip = find.byKey(const Key('project-runtime-status-strip'));
    expect(find.descendant(of: strip, matching: find.text('Alpha · Alpha API')), findsOneWidget);
    expect(find.descendant(of: strip, matching: find.text('Running')), findsOneWidget);
    await tester.tap(strip);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alpha API'));
    await tester.pumpAndSettle();
    expect(tester.widget<ProjectRuntimeScreen>(find.byType(ProjectRuntimeScreen)).projectId, 'alpha');

    active = false;
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(strip, findsNothing);
  });

  testWidgets(
      'dictation updates only the selected draft text and never submits',
      (tester) async {
    final speech = _DraftSpeech();
    var writes = 0;
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.method != 'GET') writes++;
      return http.Response('', 500);
    }));
    final project = ProjectSummary.fromJson(
        _projectJson(id: 'p', name: 'App', updatedAt: '2026-05-05T10:00:00Z'));
    await tester.pumpWidget(_TestApp(
        home: Scaffold(
            body: FirstWorkComposer(
                client: client,
                projects: [project],
                speech: speech,
                onAccepted: (_) => fail('Unexpected submission'),
                onProjectAdded: (_) => fail('Unexpected project')))));
    await tester.enterText(find.byType(TextField), 'Check old tests');
    final field = tester.widget<TextField>(find.byType(TextField)).controller!;
    field.selection = const TextSelection(baseOffset: 6, extentOffset: 9);
    await tester.tap(find.byKey(const Key('first-work-dictate')));
    await tester.pumpAndSettle();
    speech.result!('unit', false);
    speech.result!('layout', true);
    await tester.pump();
    expect(field.text, 'Check layout tests');
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);
    expect(writes, 0);
  });

  testWidgets('the first message completes skills for the suggested agent',
      (tester) async {
    final requests = <String>[];
    final agents = Completer<http.Response>();
    final skills = Completer<http.Response>();
    final client = BridgeClient(httpClient: MockClient((request) async {
      expectSync(request.method, 'GET');
      final path = request.url.path;
      requests.add(path);
      switch (path) {
        case '/agents':
          return agents.future;
        case '/agents/commands':
          expectSync(request.url.queryParameters,
              {'project_id': 'alpha', 'agent': 'open_code'});
          return skills.future;
        default:
          fail('Unexpected request to $path');
      }
    }));
    addTearDown(client.dispose);
    final project = ProjectSummary.fromJson(_projectJson(
        id: 'alpha', name: 'Alpha', updatedAt: '2026-05-05T10:00:00Z'));
    await tester.pumpWidget(_TestApp(
        home: Scaffold(
            body: FirstWorkComposer(
                client: client,
                projects: [project],
                onAccepted: (_) => fail('Unexpected submission'),
                onProjectAdded: (_) => fail('Unexpected project')))));
    expect(requests, ['/agents']);

    agents.complete(http.Response(
      jsonEncode({
        'data': [
          {'id': 'codex', 'label': 'Codex', 'installed': false},
          {'id': 'open_code', 'label': 'OpenCode', 'installed': true},
        ],
      }),
      200,
      headers: {'content-type': 'application/json'},
    ));
    await tester.pump();
    expect(requests, ['/agents', '/agents/commands']);

    final input = find.byType(TextField);
    final panel = find.byKey(const Key('assistant-composer-suggestions'));
    await tester.enterText(input, r'$');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('skill-suggestions-skeleton')), findsOneWidget);
    skills.complete(http.Response(
      jsonEncode({
        'data': [
          {
            'kind': 'open_code',
            'commands': [
              {'name': r'$design-draft'},
              {'name': '/review'},
            ],
          },
        ],
      }),
      200,
      headers: {'content-type': 'application/json'},
    ));
    await tester.pumpAndSettle();
    expect(find.text(r'$design-draft'), findsOneWidget);
    expect(find.text('/review'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input).controller!.text, r'$design-draft ');
    expect(panel, findsNothing);
    expect(requests, ['/agents', '/agents/commands']);
  });

  testWidgets('empty home selects a project and examples only edit the draft',
      (tester) async {
    final shortcuts = DesktopRouteShortcutRegistry();
    final writes = <String>[];
    final client = BridgeClient(httpClient: _FakeHttpClient((request) async {
      if (request.method != 'GET') writes.add(request.url.path);
      final data = request.url.path == '/projects'
          ? [
              for (final name in ['Alpha', 'Beta'])
                _projectJson(
                    id: name, name: name, updatedAt: '2026-05-05T11:00:00Z')
            ]
          : [];
      return http.Response(jsonEncode({'data': data}), 200,
          headers: {'content-type': 'application/json'});
    }));
    await tester.pumpWidget(_TestApp(
        home: DesktopShortcutScope(
            onInvoke: (_) {},
            routeShortcuts: shortcuts,
            child: HomeScreen(client: client))));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    final route = ModalRoute.of(tester.element(find.byType(HomeScreen)));
    await tester.tap(find.descendant(
        of: find.byType(FirstWorkComposer), matching: find.text('Beta')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Explain the project structure'));
    await tester.pump();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Explain the project structure');
    expect(find.text('Current project: Beta'), findsOneWidget);
    expect(shortcuts.invoke(route, DesktopShortcutAction.newSession), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Select project'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Explain the project structure');
    expect(writes, isEmpty);
  });

  testWidgets('home pins outstanding requests and opens their original session',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final pending = _sessionJson(
        id: 'pending',
        projectId: 'alpha',
        title: 'Approve the layout test',
        updatedAt: '2026-05-01T10:00:00Z')
      ..addAll({
        'status': 'awaiting_approval',
        'pending_approval': {
          'request_id': 'review',
          'reason': 'Review the layout test'
        }
      });
    final running = _sessionJson(
        id: 'running',
        projectId: 'alpha',
        title: 'Investigate reconnects',
        updatedAt: '2026-05-05T10:00:00Z');
    var resolved = false;
    final client = BridgeClient(httpClient: _FakeHttpClient((request) async {
      final data = switch (request.url.path) {
        '/v2/sessions' => [
            running,
            if (resolved)
              {...pending, 'pending_approval': null, 'status': 'running'}
            else
              pending
          ],
        '/projects' => [
            _projectJson(
                id: 'alpha', name: 'Alpha', updatedAt: '2026-05-05T10:00:00Z')
          ],
        _ => []
      };
      return http.Response(jsonEncode({'data': data}), 200,
          headers: {'content-type': 'application/json'});
    }));
    await tester.pumpWidget(_TestApp(
        home: SessionCacheScope(
            notifier: client.sessionCacheRevision,
            child: HomeScreen(client: client)),
        onGenerateRoute: (settings) {
          expect(settings.name, AppRoutes.session('alpha', 'pending'));
          expect(
              (settings.arguments as SessionSummary).pendingApproval?.requestId,
              'review');
          return MaterialPageRoute<void>(
              builder: (context) => Scaffold(
                  body: TextButton(
                      onPressed: () {
                        resolved = true;
                        Navigator.pop(context);
                      },
                      child: const Text('Resolve and return'))));
        }));
    await tester.pumpAndSettle();
    final priority = find.byKey(const ValueKey('home-work-pending'));
    final ordinary = find.byKey(const ValueKey('home-work-running'));
    client.syncSessionSummary(
        SessionSummary.fromJson({...running, 'status': 'waiting', 'unread_count': 2}),
        authoritative: true);
    await tester.pump();
    expect(find.descendant(of: ordinary, matching: find.text('Waiting')),
        findsOneWidget);
    final unread = find.byWidgetPredicate((widget) =>
        widget is Semantics && widget.properties.label == 'Unread');
    expect(find.descendant(of: ordinary, matching: unread), findsOneWidget);
    client.syncSessionSummary(
        SessionSummary.fromJson({
          ...running,
          'unread_count': 0,
          'status': 'awaiting_approval',
          'updated_at': '2026-05-04T00:00:00Z'
        }),
        authoritative: true);
    await tester.pump();
    expect(find.descendant(of: ordinary, matching: unread), findsNothing);
    expect(
        find.text('1 awaiting approval · 2 recent sessions'), findsOneWidget);
    expect(tester.getTopLeft(priority).dy,
        lessThan(tester.getTopLeft(ordinary).dy));
    await tester.tap(find.text('View request'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resolve and return'));
    await tester.pumpAndSettle();
    expect(find.text('View request'), findsNothing);
    expect(
        find.text('0 awaiting approval · 2 recent sessions'), findsOneWidget);
    expect(tester.getTopLeft(priority).dy,
        greaterThan(tester.getTopLeft(ordinary).dy));
  });

  for (final configure in [false, true]) {
    testWidgets(
        'unacknowledged first turn keeps draft and retries the same operation (configured: $configure)',
        (tester) async {
      if (!configure) {
        appSettingsController.debugReplaceSettings(AppSettings.defaults()
            .copyWith(
                lastSelectedProviderByProject: {'alpha': 'preferred'},
                lastSelectedAgent: 'codex',
                lastSelectedModelByProject: {'alpha': 'preferred-model'}));
      }
      final sessionIds = <String>[];
      final turns = <String>[];
      final firstReply = Completer<void>();
      var opened = 0;
      final client = BridgeClient(httpClient: MockClient((request) async {
        dynamic data = [];
        final path = request.url.path;
        if (path == '/projects') {
          data = [
            _projectJson(
                id: 'alpha', name: 'Alpha', updatedAt: '2026-05-05T11:00:00Z')
          ];
        }
        if (path == '/agents') {
          data = [
            {'id': 'codex', 'label': 'Codex', 'installed': true},
            {'id': 'open_code', 'label': 'OpenCode', 'installed': true}
          ];
        }
        if (path == '/settings') {
          data = {
            'model_providers': [
              {'id': 'preferred', 'name': 'Preferred', 'base_url': 'https://provider.example/v1', 'enabled': true},
            ],
          };
        }
        if (path == '/v1/models') data = [{'id': 'preferred-model'}];
        if (path == '/v2/sessions' && request.method == 'POST') {
          final payload = jsonDecode(request.body) as Map;
          expect(
              payload['title'], configure ? 'Layout check' : null);
          if (!configure) {
            expect(payload['provider_id'], 'preferred');
            expect(payload['model'], 'preferred-model');
          }
          expect(payload['agent'], 'codex');
          expect(payload['reasoning_effort'], configure ? 'high' : null);
          final id = payload['client_session_id'] as String;
          sessionIds.add(id);
          data = _sessionJson(
              id: id,
              projectId: 'alpha',
              title: 'Inspect layout',
              updatedAt: '2026-05-05T11:00:00Z');
        }
        if (path.endsWith('/turns')) {
          expect(jsonDecode(request.body)['reasoning_effort'],
              configure ? 'high' : null);
          turns.add(request.body);
          if (turns.length == 1) {
            if (configure) await firstReply.future;
            return configure
                ? http.Response(
                    jsonEncode({
                      'data': {
                        'turn': {
                          'id': 'another-turn',
                          'session_id': sessionIds.last
                        }
                      }
                    }),
                    200)
                : http.Response('response unavailable', 503);
          }
          data = {
            'created': false,
            'turn': {
              'id': jsonDecode(request.body)['turn_id'],
              'session_id': sessionIds.last
            }
          };
        }
        return http.Response(jsonEncode({'data': data}), 200,
            headers: {'content-type': 'application/json'});
      }));
      await tester.pumpWidget(_TestApp(
          home: HomeScreen(client: client),
          onGenerateRoute: (settings) {
            opened++;
            return MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Accepted session')));
          }));
      await tester.pumpAndSettle();
      final draftField = find.descendant(of: find.byType(FirstWorkComposer), matching: find.byType(TextField));
      await tester.enterText(draftField, 'Inspect layout');
      await tester.pump();
      if (configure) {
        final settings = find.byKey(const Key('first-work-settings'));
        await tester.ensureVisible(settings);
        await tester.tap(settings);
        await tester.pumpAndSettle();
        await tester.enterText(
            find.descendant(
                of: find.byType(AlertDialog).last, matching: find.byType(TextField)),
            'Layout check');
        final effort = find.byKey(const Key('first-work-reasoning'));
        await tester.ensureVisible(find.text('Codex').last);
        await tester.tap(find.text('Codex').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('OpenCode').last);
        await tester.pumpAndSettle();
        expect(effort, findsNothing);
        await tester.tap(find.text('OpenCode').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Codex').last);
        await tester.pumpAndSettle();
        await tester.ensureVisible(effort);
        await tester.tap(effort);
        await tester.pumpAndSettle();
        await tester.tap(find.text('High').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
      }
      expect(sessionIds, isEmpty);
      expect(turns, isEmpty);
      expect(tester.widget<TextField>(draftField).controller!.text,
          'Inspect layout');
      final send = find.widgetWithText(FilledButton, 'Send');
      await tester.ensureVisible(send);
      await tester.tap(send);
      if (configure) {
        await tester.pump();
        expect(tester.widget<TextField>(draftField).readOnly, isTrue);
        expect(opened, 0);
        firstReply.complete();
      }
      await tester.pumpAndSettle();
      expect(sessionIds.single, startsWith('first-work-'));
      expect(opened, 0);
      expect(client.peekSessionById(sessionIds.single), isNull);
      if (!configure) {
        expect(jsonDecode(turns.single)['model'], 'preferred-model');
        expect(jsonDecode(turns.single)['provider_id'], 'preferred');
        appSettingsController.debugReplaceSettings(
          appSettingsController.settings.copyWith(
            lastSelectedProviderByProject: const {},
            lastSelectedModelByProject: const {},
          ),
        );
      }
      expect(tester.widget<TextField>(draftField).controller!.text,
          'Inspect layout');
      final retry = find.widgetWithText(FilledButton, 'Retry');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(opened, 1);
      expect(sessionIds.length, 2);
      expect(sessionIds.first, sessionIds.last);
      expect(turns.length, 2);
      expect(turns.first, turns.last);
    });
  }

  testWidgets('explicit rejection leaves first-work input editable',
      (tester) async {
    final creates = <Map>[];
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.method == 'POST') {
        creates.add(jsonDecode(request.body) as Map);
        return http.Response('{"error":"Invalid selection"}', 422);
      }
      return http.Response(
          jsonEncode({
            'data': [
              {'id': 'codex', 'installed': true}
            ]
          }),
          200);
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(
        home: Scaffold(
            body: FirstWorkComposer(
                client: client,
                projects: [
                  ProjectSummary.fromJson(_projectJson(
                      id: 'alpha',
                      name: 'Alpha',
                      updatedAt: '2026-05-05T11:00:00Z'))
                ],
                onAccepted: (_) => fail('Unexpected acceptance'),
                onProjectAdded: (_) => fail('Unexpected project')))));
    final field = find.byType(TextField);
    final send = find.widgetWithText(FilledButton, 'Send');
    for (final text in ['Inspect layout', 'Inspect mobile layout']) {
      await tester.enterText(field, text);
      await tester.pump();
      await tester.tap(send);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this selection'));
      await tester.pumpAndSettle();
      expect(find.text('Invalid selection'), findsOneWidget);
      expect(tester.widget<TextField>(field).readOnly, isFalse);
      expect(tester.widget<TextField>(field).controller!.text, text);
    }
    expect(
        creates.map((body) => body['client_session_id']).toSet(), hasLength(2));
  });

  testWidgets('home opens projects from navigation', (tester) async {
    String? pushedRouteName;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                _projectJson(
                  id: 'alpha',
                  name: 'Alpha',
                  updatedAt: '2026-05-05T11:00:00.000',
                ),
                _projectJson(
                  id: 'beta',
                  name: 'Beta',
                  updatedAt: '2026-05-05T10:00:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/v2/sessions') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: HomeScreen(client: client),
        onGenerateRoute: (settings) {
          if (settings.name == AppRoutes.projects) {
            pushedRouteName = settings.name;
            return MaterialPageRoute<void>(
              builder: (_) => ProjectsScreen(client: client),
            );
          }
          return null;
        },
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final l10n = AppLocalizations.of(
      tester.element(find.byType(HomeScreen)),
    )!;

    expect(find.byKey(const Key('home-app-logo')), findsOneWidget);
    await tester.tap(find.byKey(const Key('home-navigation-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.projectsTitle));
    await tester.pumpAndSettle();

    expect(pushedRouteName, AppRoutes.projects);
    expect(find.byType(ProjectsScreen), findsOneWidget);
    expect(
        tester
            .widgetList<ProjectAvatar>(find.byType(ProjectAvatar))
            .map((avatar) => avatar.name),
        containsAll(['Alpha', 'Beta']));
  });

  testWidgets('home mobile shows recent sessions before recent projects',
      (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                _projectJson(
                  id: 'alpha',
                  name: 'Alpha',
                  updatedAt: '2026-05-05T15:00:00.000',
                ),
                _projectJson(
                  id: 'beta',
                  name: 'Beta',
                  updatedAt: '2026-05-05T14:00:00.000',
                ),
                _projectJson(
                  id: 'gamma',
                  name: 'Gamma',
                  updatedAt: '2026-05-05T13:00:00.000',
                ),
                _projectJson(
                  id: 'delta',
                  name: 'Delta',
                  updatedAt: '2026-05-05T12:00:00.000',
                ),
                _projectJson(
                  id: 'epsilon',
                  name: 'Epsilon',
                  updatedAt: '2026-05-05T11:00:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/v2/sessions') {
          return http.Response(
            jsonEncode({
              'data': [
                _sessionJson(
                  id: 'session-1',
                  projectId: 'alpha',
                  title: 'Session One',
                  updatedAt: '2026-05-05T11:30:00.000',
                  preview:
                      ':codex-file-citation{path="/tmp/drawing.pdf" purpose="output"}',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(_TestApp(home: HomeScreen(history: true, client: client)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(HomeScreen)),
    )!;
    final sessionsTitle = find.text(l10n.recentSessionsTitle);
    final projectsTitle = find.text('Recent projects');

    expect(sessionsTitle, findsOneWidget);
    expect(find.text('drawing.pdf'), findsOneWidget);
    expect(
      tester.getTopLeft(sessionsTitle).dy,
      lessThan(tester.getTopLeft(projectsTitle).dy),
    );
    expect(find.text('Recent projects'), findsOneWidget);
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsOneWidget);
    expect(find.text('Gamma'), findsOneWidget);
    expect(find.text('Delta'), findsOneWidget);
    expect(find.text('Epsilon'), findsNothing);
  });

  testWidgets('home search filters both projects and sessions', (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                _projectJson(
                  id: 'alpha',
                  name: 'Alpha',
                  updatedAt: '2026-05-05T11:00:00.000',
                ),
                _projectJson(
                  id: 'beta',
                  name: 'Beta',
                  updatedAt: '2026-05-05T10:00:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/v2/sessions') {
          return http.Response(
            jsonEncode({
              'data': [
                _sessionJson(
                  id: 'session-1',
                  projectId: 'alpha',
                  title: 'Fix compile error',
                  updatedAt: '2026-05-05T11:30:00.000',
                  preview: 'Investigate analyzer output',
                ),
                _sessionJson(
                  id: 'session-2',
                  projectId: 'beta',
                  title: 'Review PR',
                  updatedAt: '2026-05-05T12:30:00.000',
                  preview: 'Check beta release notes',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(_TestApp(home: HomeScreen(history: true, client: client)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    final searchField = find.byType(TextField).first;
    await tester.enterText(searchField, 'beta');

    expect(find.text('Alpha'), findsAtLeastNWidgets(1));
    expect(find.text('Fix compile error'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 299));

    expect(find.text('Alpha'), findsAtLeastNWidgets(1));
    expect(find.text('Fix compile error'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1));

    expect(find.text('Beta'), findsAtLeastNWidgets(1));
    expect(find.text('Alpha'), findsNothing);
    expect(find.text('Review PR'), findsOneWidget);
    expect(find.text('Fix compile error'), findsNothing);
  });

  testWidgets('home search caps visible results and can load more sessions',
      (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                _projectJson(
                  id: 'alpha',
                  name: 'Match Alpha',
                  updatedAt: '2026-05-05T15:00:00.000',
                ),
                _projectJson(
                  id: 'beta',
                  name: 'Match Beta',
                  updatedAt: '2026-05-05T14:00:00.000',
                ),
                _projectJson(
                  id: 'gamma',
                  name: 'Match Gamma',
                  updatedAt: '2026-05-05T13:00:00.000',
                ),
                _projectJson(
                  id: 'delta',
                  name: 'Match Delta',
                  updatedAt: '2026-05-05T12:00:00.000',
                ),
                _projectJson(
                  id: 'epsilon',
                  name: 'Match Epsilon',
                  updatedAt: '2026-05-05T11:00:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/v2/sessions') {
          return http.Response(
            jsonEncode({
              'data': [
                for (var i = 6; i >= 1; i--)
                  _sessionJson(
                    id: 'match-session-$i',
                    projectId: 'alpha',
                    title: 'Match Session $i',
                    updatedAt: '2026-05-05T${10 + i}:00:00.000',
                    preview: 'Match Preview $i',
                  ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(_TestApp(home: HomeScreen(history: true, client: client)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    final searchField = find.byType(TextField).first;
    await tester.enterText(searchField, 'match');
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Match Session 6'), findsOneWidget);
    expect(find.text('Match Session 5'), findsOneWidget);
    expect(find.text('Match Session 4'), findsOneWidget);
    expect(find.text('Match Session 3'), findsOneWidget);
    expect(find.text('Match Session 2'), findsOneWidget);
    expect(find.text('Match Session 1'), findsNothing);

    expect(find.text('Match Alpha'), findsOneWidget);
    expect(find.text('Match Beta'), findsOneWidget);
    expect(find.text('Match Gamma'), findsOneWidget);
    expect(find.text('Match Delta'), findsOneWidget);
    expect(find.text('Match Epsilon'), findsNothing);

    final l10n = AppLocalizations.of(
      tester.element(find.byType(HomeScreen)),
    )!;
    final loadMore = find.text(l10n.loadMoreSessionsLabel);
    expect(loadMore, findsOneWidget);

    await tester.ensureVisible(loadMore);
    await tester.tap(loadMore);
    await tester.pumpAndSettle();

    expect(find.text('Match Session 1'), findsOneWidget);
  });

  testWidgets('history search aligns with content width', (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                _projectJson(
                  id: 'alpha',
                  name: 'Alpha',
                  updatedAt: '2026-05-05T11:00:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/v2/sessions') {
          return http.Response(
            jsonEncode({
              'data': [
                _sessionJson(
                  id: 'session-1',
                  projectId: 'alpha',
                  title: 'Session One',
                  updatedAt: '2026-05-05T11:30:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(_TestApp(home: HomeScreen(history: true, client: client)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    final searchField = find.byKey(const Key('home-dashboard-search-field'));
    final featuredCard = find.byKey(const Key('home-history-projects'));

    expect(searchField, findsOneWidget);
    expect(featuredCard, findsOneWidget);

    final searchRect = tester.getRect(searchField);
    final featuredRect = tester.getRect(featuredCard);

    expect(searchRect.left, equals(featuredRect.left));
    expect(searchRect.right, equals(featuredRect.right));
  });

  testWidgets('home recent project row can start a new session directly',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var projectRequests = 0;
    final created = <Map<String, dynamic>>[];
    String? sessionId;
    const recorderChannel = MethodChannel('com.llfbandit.record/messages');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(recorderChannel, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(recorderChannel, null));
    final client = BridgeClient(
      httpClient: MockClient((request) async {
        http.Response data(Object value) => http.Response(
            jsonEncode({'data': value}), 200,
            headers: {'content-type': 'application/json'});
        Map<String, Object?> newSession(String id) => _sessionJson(
            id: id, projectId: 'alpha', title: 'New conversation',
            updatedAt: '2026-05-05T11:30:00.000');
        if (request.method == 'POST' && request.url.path == '/v2/sessions') {
          final payload = jsonDecode(request.body) as Map<String, dynamic>;
          created.add(payload);
          final id = sessionId = payload['client_session_id'] as String;
          return data(newSession(id));
        }
        if (sessionId != null && request.url.path == '/v2/sessions/$sessionId/state') {
          return data({'session': {...newSession(sessionId!), 'version': 1},
              'turns': [], 'cursor': 0});
        }
        if (sessionId != null && request.url.path == '/v2/sessions/$sessionId') {
          return data({'session': newSession(sessionId!), 'diffs': []});
        }
        if (request.method == 'GET' && request.url.path == '/projects') {
          projectRequests += 1;
          return http.Response(
            jsonEncode({
              'data': [
                _projectJson(
                  id: 'alpha',
                  name: 'Alpha',
                  updatedAt: '2026-05-05T11:00:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/v2/sessions') {
          return http.Response(
            jsonEncode({
              'data': [
                _sessionJson(
                  id: 'session-1',
                  projectId: 'alpha',
                  title: 'Session One',
                  updatedAt: '2026-05-05T11:30:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/agents') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'codex',
                  'label': 'Codex',
                  'aliases': ['codex'],
                  'selectable': true,
                  'default_selected': true,
                  'compatible_formats': ['codex'],
                  'installed': true,
                  'installed_path': '/usr/local/bin/codex',
                  'install_hint': 'manual',
                },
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

    await tester.pumpWidget(_TestApp(home: HomeScreen(history: true, client: client)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    await tester
        .ensureVisible(find.byKey(const Key('home-project-new-session-alpha')));
    await tester.tap(find.byKey(const Key('home-project-new-session-alpha')));
    await tester.pumpAndSettle();

    expect(projectRequests, 1);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('New conversation'), findsOneWidget);
    expect(created.single['project_id'], 'alpha');
    final draft = find.byKey(const Key('session-message-input'));
    await tester.enterText(draft, 'Check mobile layout');
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    final send = find.byKey(const Key('session-send-button'));
    await tester.ensureVisible(send);
    await tester.pumpAndSettle();
    expect(send.hitTestable(), findsOneWidget);
    expect(tester.getBottomLeft(send).dy, lessThanOrEqualTo(360));
    expect(tester.widget<TextField>(draft).controller!.text,
        'Check mobile layout');
    Navigator.of(tester.element(draft)).pop();
    await tester.pumpAndSettle();
    expect(draft, findsNothing);
    expect(client.peekSessionById(sessionId!), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 7));
    client.dispose();
  });

  testWidgets('desktop filters paginate only matching sessions and distinguish no matches from first work', (tester) async {
    tester.view.physicalSize = const Size(1440,900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const stamp = '2026-11-16T10:00:00Z';
    final client = BridgeClient(httpClient: MockClient((request) async {
      final data = switch(request.url.path) {
        '/projects' => [for(final id in ['Alpha','Beta']) _projectJson(id:id,name:id,updatedAt:stamp)],
        '/v2/sessions' => [for(var index=0;index<8;index++)
          {..._sessionJson(id:'s$index',projectId:'Alpha',title:'Work $index',updatedAt:'2026-11-16T10:0$index:00Z'),'app_created':index!=7}],
        _ => [],
      };
      return http.Response(jsonEncode({'data':data}),200,headers:{'content-type':'application/json'});
    }));
    await tester.pumpWidget(_TestApp(home:HomeScreen(client:client,filterStore:_MemoryAppSettingsStore())));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Session source')); await tester.pumpAndSettle();
    await tester.tap(find.text('Omni Code').last); await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-work-s7')),findsNothing);
    final more=find.byKey(const Key('home-view-more'));await tester.ensureVisible(more);await tester.tap(more);await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-work-s0')),findsOneWidget);expect(more,findsNothing);
    final project=find.byTooltip('Project');await tester.ensureVisible(project);await tester.tap(project);await tester.pumpAndSettle();
    await tester.tap(find.text('Beta').last);await tester.pumpAndSettle();
    expect(find.text('No matching sessions'),findsOneWidget);expect(find.byType(FirstWorkComposer),findsNothing);expect(more,findsNothing);
  });

  testWidgets('mobile filters apply together, persist only for new home pages and clear independently', (tester) async {
    tester.view.physicalSize = const Size(390,844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = _MemoryAppSettingsStore();
    const stamp = '2026-11-16T10:00:00Z';
    final client = BridgeClient(httpClient: MockClient((request) async {
      final data = switch(request.url.path) {
        '/projects' => [for(final id in ['Alpha','Beta']) _projectJson(id:id,name:id,updatedAt:stamp)],
        '/v2/sessions' => [for(final (title,id,app) in [('A native','Alpha',true),('B native','Beta',true),('B external','Beta',false)])
          {..._sessionJson(id:title,projectId:id,title:title,updatedAt:stamp),'app_created':app}],
        _ => [],
      };
      return http.Response(jsonEncode({'data':data}),200,headers:{'content-type':'application/json'});
    }));
    Widget page() => HomeScreen(client:client,filterStore:store);
    await tester.pumpWidget(_TestApp(home:page()));
    await tester.pumpAndSettle();
    final navigator=Navigator.of(tester.element(find.byType(HomeScreen)));
    Future<void> openPage() async {
      unawaited(navigator.push(MaterialPageRoute<void>(builder:(_)=>page())));
      await tester.pumpAndSettle();
    }
    await openPage();
    final filter=find.byKey(const Key('home-filter-button'));
    await tester.tap(filter); await tester.pumpAndSettle();
    await tester.tap(find.text('Project')); await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last,'Bet'); await tester.pumpAndSettle();
    await tester.tap(find.text('Beta').last); await tester.pumpAndSettle();
    await tester.tap(find.text('Omni Code').last); await tester.tap(find.text('Apply')); await tester.pumpAndSettle();
    expect(find.text('B native'),findsOneWidget); expect(find.text('B external'),findsNothing); expect(find.text('A native'),findsNothing);
    await tester.tap(filter); await tester.pumpAndSettle(); await tester.tap(find.text('Reset')); await tester.tap(find.text('Cancel')); await tester.pumpAndSettle();
    expect(find.text('B external'),findsNothing);
    navigator.pop(); await tester.pumpAndSettle();
    expect(find.text('A native'),findsOneWidget); expect(find.text('B external'),findsOneWidget);
    await openPage(); expect(find.text('B external'),findsNothing); expect(find.text('A native'),findsNothing);
    final sourceChip = tester.widgetList<InputChip>(find.byType(InputChip)).last;
    sourceChip.onDeleted!(); await tester.pumpAndSettle();
    expect(find.text('B external'),findsOneWidget); expect(find.text('A native'),findsNothing);
  });

  for (final width in [390.0, 1400.0]) {
    for (final analysis in [true, false]) {
      testWidgets(
          'session rows and optional progress at width $width with analysis $analysis',
          (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        appSettingsController.debugReplaceSettings(AppSettings.defaults()
            .copyWith(
                autoTaskAnalysisEnabled: analysis,
                homeShowMainAgent: false,
                homeShowRecentSessions: false,
                homeShowRecentTasks: false));
        final progress = Completer<http.Response>();
        final reads = <String>[];
        const stamp = '2026-11-16T10:00:00Z';
        http.Response ok(Object data) =>
            http.Response(jsonEncode({'data': data}), 200,
                headers: {'content-type': 'application/json'});
        final client =
            BridgeClient(httpClient: _FakeHttpClient((request) async {
          reads.add(request.url.path);
          if (request.url.path == '/v2/sessions') {
            return ok([
              for (final id in ['a', 'b', 'c'])
                _sessionJson(
                    id: id,
                    projectId: 'alpha',
                    title: 'Session $id',
                    updatedAt: stamp)
            ]);
          }
          if (request.url.path == '/projects') {
            return ok(
                [_projectJson(id: 'alpha', name: 'Alpha', updatedAt: stamp)]);
          }
          if (request.url.path == '/workspace-agent') return progress.future;
          return ok([]);
        }));
        await tester.pumpWidget(_TestApp(home: HomeScreen(client: client)));
        await tester.pumpAndSettle();
        expect(find.text('Session a'), findsOneWidget);
        expect(find.text('Session b'), findsOneWidget);
        final homeInput = find.byKey(const Key('home-assistant-input'));
        expect(homeInput, findsOneWidget);
        if (width < 900) {
          expect(tester.widget<TextField>(homeInput).textInputAction, TextInputAction.newline);
          expect(find.byKey(const Key('home-assistant-attach')), findsOneWidget);
        }
        expect(reads.where((path) => path == '/workspace-agent').length,
            analysis ? 1 : 0);
        progress.complete(ok({
          'scope': {},
          'selected_sessions': 2,
          'cached_sessions': 2,
          'tasks': [
            for (final (project, evidenceStamp) in [
              ('other', stamp),
              ('alpha', '2026-11-15T10:00:00Z')
            ])
              {
                'session_id': 'a',
                'project_id': project,
                'updated_at': evidenceStamp,
                'task': {
                  'id': 'late-edit',
                  'title': 'Edited task',
                  'summary': 'Unrelated or superseded evidence',
                  'updated_at': '2026-11-17T10:00:00Z',
                  'status': 'active'
                }
              },
            for (final id in ['a', 'b'])
              {
                'session_id': id,
                'project_id': 'alpha',
                'updated_at': id == 'b' && width == 390 ? '2026-11-15T10:00:00Z' : stamp,
                'stale': id == 'b' && width != 390,
                'task': {
                  'id': 'task-$id',
                  'title': id == 'b' ? 'Review layout' : 'Implement layout',
                  'summary': 'Summary $id',
                  'status': 'in_progress'
                }
              },
            {
              'session_id': 'a', 'project_id': 'alpha', 'updated_at': stamp,
              'task': {'id': 'last', 'title': 'Finished work', 'summary': '',
                'updated_at': stamp, 'status': 'completed'}
            },
            for (final day in [15, 14])
              {
                'session_id': 'c', 'project_id': 'alpha', 'updated_at': stamp,
                'task': {'id': 'done-$day', 'title': 'Completed on $day',
                  'summary': '', 'completed_at': '2026-11-${day}T09:00:00Z',
                  'status': 'completed'}
              }
          ]
        }));
        await tester.pumpAndSettle();
        expect(find.textContaining('Summary a'),
            analysis ? findsOneWidget : findsNothing);
        expect(find.textContaining('Summary b'), findsNothing);
        expect(find.textContaining('Unrelated or superseded evidence'),
            findsNothing);
        expect(find.text('Implement layout'), findsNothing);
        expect(find.text('Session a'), findsOneWidget);
        expect(find.text('Session b'), findsOneWidget);
        expect(find.text('Review layout'), findsNothing);
        expect(find.text('Finished work'), findsNothing);
        expect(find.text('Completed on 15'), findsNothing);
        expect(find.text('Session c'), findsOneWidget);
        expect(find.text('Completed on 14'), findsNothing);
        expect(reads.where((path) => path.endsWith('/analyze')), isEmpty);
        expect(find.byKey(const Key('home-display-settings')), findsNothing);
      });
    }
  }

  testWidgets(
      'empty sections finish while project metadata fails and profiles wait',
      (tester) async {
    final profiles = Completer<http.Response>();
    final client = BridgeClient(httpClient: _FakeHttpClient((request) async {
      dynamic data;
      switch (request.url.path) {
        case '/projects':
          return http.Response(
              jsonEncode({'error': 'project catalog unavailable'}), 500);
        case '/v2/codex/profiles':
          return profiles.future;
        case '/v2/sessions':
          data = [];
        case '/settings':
          data = {'model_providers': []};
        case '/workspace-agent':
          data = {
            'scope': {},
            'tasks': [],
            'selected_sessions': 0,
            'cached_sessions': 0,
            'running': false,
            'errors': {}
          };
        default:
          data = {'selection': null, 'agent': 'pi', 'running': false};
      }
      return http.Response(jsonEncode({'data': data}), 200,
          headers: {'content-type': 'application/json'});
    }));
    await tester.pumpWidget(_TestApp(home: HomeScreen(client: client)));
    await tester.pumpAndSettle();
    for (final key in [
      'home-main-agent-skeleton',
      'home-recent-skeleton',
      'home-tasks-skeleton'
    ]) {
      expect(find.byKey(Key(key)), findsNothing);
    }
    final l10n = AppLocalizations.of(tester.element(find.byType(HomeScreen)))!;
    expect(find.byKey(const Key('home-assistant-input')), findsNothing);
    expect(find.text(l10n.noSessionsYet), findsOneWidget);
    expect(find.text('Add your first project'), findsNothing);
    expect(find.textContaining('project catalog unavailable'), findsOneWidget);
    profiles.complete(http.Response(jsonEncode({'data': []}), 200));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    client.dispose();
  });

  testWidgets('home exposes bridge settings when the configured bridge fails',
      (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        throw Exception('bridge unavailable');
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: HomeScreen(client: client),
        onGenerateRoute: (settings) {
          if (settings.name == AppRoutes.settings) {
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => SettingsScreen(client: client),
            );
          }
          return null;
        },
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final l10n = AppLocalizations.of(
      tester.element(find.byType(HomeScreen)),
    )!;
    final changeBridge = find.text(l10n.changeBridge);
    expect(changeBridge, findsOneWidget);

    await tester.tap(changeBridge);
    await tester.pumpAndSettle();

    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('saving a new Bridge returns home with the submitted request',
      (tester) async {
    const nextUrl = 'http://10.0.0.8:8787';
    var submissions = 0;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.url.origin == nextUrl) {
          if (request.url.path == '/health') {
            return http.Response('{"ok":true,"service":"omni-code-bridge"}', 200);
          }
          if (request.url.path.startsWith('/client-auth/requests')) {
            if (request.method == 'POST') submissions++;
            return http.Response('{"data":{"request_id":"new-request","status":"pending"}}', 200);
          }
        }
        if (request.url.path == '/projects') {
          if (request.url == Uri.parse('$nextUrl/projects')) {
            return http.Response('unauthorized', 401);
          }
          throw http.ClientException('bridge unavailable');
        }
        return http.Response(
          jsonEncode({
            'data': {'model_providers': [], 'prompt': ''},
          }),
          200,
        );
      }),
    );
    await tester.pumpWidget(
      _TestApp(
        home: HomeScreen(client: client),
        onGenerateRoute: (settings) {
          if (settings.name == AppRoutes.settings) {
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => SettingsScreen(client: client),
            );
          }
          return null;
        },
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(HomeScreen)),
    )!;
    await tester.tap(find.text(l10n.changeBridge));
    await tester.pumpAndSettle();

    final category = find.byKey(const ValueKey('settings-category-connection'));
    await tester.ensureVisible(category);
    await tester.tap(category);
    await tester.pumpAndSettle();
    final addressEntry = find.byKey(const Key('settings-direct-address-entry'));
    await tester.ensureVisible(addressEntry);
    await tester.tap(addressEntry);
    await tester.pumpAndSettle();
    final bridgeUrl = find.byKey(const Key('settings-bridge-url'));
    await tester.ensureVisible(bridgeUrl);
    await tester.enterText(bridgeUrl, nextUrl);
    await tester.ensureVisible(find.text(l10n.save));
    await tester.tap(find.text(l10n.save));
    await tester.pumpAndSettle();
    expect(submissions, 0);
    final confirmation = find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton));
    expect(find.text(l10n.directSubmitRequest), findsWidgets);
    await tester.tap(confirmation);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(submissions, 1);
    expect(appSettingsController.settings.bridgeUrl, nextUrl);
    expect(appSettingsController.settings.pendingClientAuthRequestId, 'new-request');
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.text(l10n.waitingApprovalTitle), findsOneWidget);
    expect(find.textContaining('Failed to save settings'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop keeps assistant draft when returning from history',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                _projectJson(
                  id: 'alpha',
                  name: 'Alpha',
                  updatedAt: '2026-05-05T11:00:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/v2/sessions') {
          return http.Response(
            jsonEncode({
              'data': [
                _sessionJson(
                  id: 'session-1',
                  projectId: 'alpha',
                  title: 'Session One',
                  updatedAt: '2026-05-05T11:30:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(_TestApp(home: HomeScreen(client: client)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(DesktopNavigationSidebar), findsOneWidget);
    expect(find.byKey(const Key('home-navigation-button')), findsNothing);
    expect(find.byKey(const Key('home-main-agent-conversation')), findsNothing);
    expect(find.byKey(const Key('home-agent-tasks')), findsNothing);
    expect(find.byKey(const Key('home-assistant-input')), findsOneWidget);
    expect(find.text('Recent projects'), findsNothing);
    expect(find.text('Session One'), findsOneWidget);
    await tester.enterText(
        find.byKey(const Key('home-assistant-input')), 'Keep this draft');
    expect(find.byKey(const Key('home-history-button')), findsNothing);
    expect(find.byKey(const Key('home-main-agent-conversation')), findsNothing);
    expect(find.text('Session One'), findsOneWidget);
    expect(
        tester
            .widget<TextField>(find.byKey(const Key('home-assistant-input')))
            .controller!
            .text,
        'Keep this draft');
  });

  testWidgets('projects screen keeps the active project at the top',
      (tester) async {
    final alpha = _project(
      id: 'alpha',
      name: 'Alpha',
      updatedAt: DateTime(2026, 5, 5, 11),
    );
    final beta = _project(
      id: 'beta',
      name: 'Beta',
      updatedAt: DateTime(2026, 5, 5, 10),
    );
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                _projectJson(
                  id: alpha.id,
                  name: alpha.name,
                  updatedAt: alpha.updatedAt.toIso8601String(),
                ),
                _projectJson(
                  id: beta.id,
                  name: beta.name,
                  updatedAt: beta.updatedAt.toIso8601String(),
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );
    client.debugSeedProjects([alpha, beta]);

    await tester.pumpWidget(
      _TestApp(
        home: ProjectsScreen(client: client),
        onGenerateRoute: (settings) {
          if (settings.arguments is ProjectSummary) {
            final project = settings.arguments! as ProjectSummary;
            if (settings.name != AppRoutes.project(project.id)) {
              return null;
            }
            return MaterialPageRoute<void>(
              builder: (_) => _FakeProjectDetailScreen(
                client: client,
                project: project,
              ),
            );
          }
          return null;
        },
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(_projectNames(tester), ['Alpha', 'Beta']);

    await tester.tap(find.text('Beta'));
    await tester.pumpAndSettle();

    expect(find.text('模拟项目详情'), findsOneWidget);
    await tester.tap(find.text('触发活动并返回'));
    await tester.pumpAndSettle();

    expect(_projectNames(tester), ['Beta', 'Alpha']);
  });

  testWidgets('projects screen shows drawer menu button on mobile',
      (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                _projectJson(
                  id: 'alpha',
                  name: 'Alpha',
                  updatedAt: '2026-05-05T11:00:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(_TestApp(home: ProjectsScreen(client: client)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byIcon(Icons.menu_rounded), findsOneWidget);
  });

  testWidgets('direct /projects load redirects unauthorized users to home',
      (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response('unauthorized', 401);
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        initialRoute: AppRoutes.projects,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        onGenerateRoute: (settings) {
          switch (settings.name) {
            case AppRoutes.home:
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => HomeScreen(client: client),
              );
            case AppRoutes.projects:
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => ProjectsScreen(client: client),
              );
          }
          return null;
        },
      ),
    );

    await tester.pump();
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(HomeScreen)),
    )!;
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text(l10n.connectWelcomeTitle), findsOneWidget);
    expect(find.byType(ProjectsScreen), findsNothing);
  });

  testWidgets('home shows recent sessions in groups of five', (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                _projectJson(
                  id: 'project-1',
                  name: 'Project One',
                  updatedAt: '2026-05-05T11:00:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/v2/sessions') {
          return http.Response(
            jsonEncode({
              'data': [
                for (var i = 7; i >= 1; i--)
                  _sessionJson(
                    id: 'session-$i',
                    projectId: 'project-1',
                    title: 'Session $i',
                    updatedAt: '2026-05-05T${10 + i}:00:00.000',
                    preview: 'Preview $i',
                  ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(_TestApp(home: HomeScreen(history: true, client: client)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(find.text('Session 7'), findsOneWidget);
    expect(find.text('Session 6'), findsOneWidget);
    expect(find.text('Session 5'), findsOneWidget);
    expect(find.text('Session 4'), findsOneWidget);
    expect(find.text('Session 3'), findsOneWidget);
    expect(find.text('Session 2'), findsNothing);
    expect(find.text('Session 1'), findsNothing);

    final l10n = AppLocalizations.of(
      tester.element(find.byType(HomeScreen)),
    )!;
    final loadMore = find.text(l10n.loadMoreSessionsLabel);
    expect(loadMore, findsOneWidget);

    await tester.ensureVisible(loadMore);
    await tester.tap(loadMore);
    await tester.pumpAndSettle();

    expect(find.text('Session 2'), findsOneWidget);
    expect(find.text('Session 1'), findsOneWidget);
    expect(find.text(l10n.loadMoreSessionsLabel), findsNothing);
  });

  testWidgets('home shows fork source for forked sessions', (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                _projectJson(
                  id: 'project-1',
                  name: 'Project One',
                  updatedAt: '2026-05-05T11:00:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/v2/sessions') {
          return http.Response(
            jsonEncode({
              'data': [
                _sessionJson(
                  id: 'child-session',
                  projectId: 'project-1',
                  title: 'Child Session',
                  updatedAt: '2026-05-05T12:00:00.000',
                  forkedFromSessionId: 'parent-session',
                ),
                _sessionJson(
                  id: 'parent-session',
                  projectId: 'project-1',
                  title: 'Parent Session',
                  updatedAt: '2026-05-05T11:00:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(_TestApp(home: HomeScreen(history: true, client: client)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(HomeScreen)),
    )!;
    expect(
      find.text(l10n.forkedFromSession('Parent Session')),
      findsOneWidget,
    );
  });

  testWidgets('home refresh keeps expanded recent session count',
      (tester) async {
    var sessionsRequestCount = 0;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                _projectJson(
                  id: 'project-1',
                  name: 'Project One',
                  updatedAt: '2026-05-05T11:00:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/v2/sessions') {
          sessionsRequestCount += 1;
          return http.Response(
            jsonEncode({
              'data': [
                for (var i = 7; i >= 1; i--)
                  _sessionJson(
                    id: 'session-$i',
                    projectId: 'project-1',
                    title: 'Session $i',
                    updatedAt: '2026-05-05T${10 + i}:00:00.000',
                    preview: 'Refresh $sessionsRequestCount · Preview $i',
                  ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(_TestApp(home: HomeScreen(history: true, client: client)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(HomeScreen)),
    )!;
    final loadMore = find.text(l10n.loadMoreSessionsLabel);
    expect(loadMore, findsOneWidget);

    await tester.ensureVisible(loadMore);
    await tester.tap(loadMore);
    await tester.pumpAndSettle();

    expect(find.text('Session 2'), findsOneWidget);
    expect(find.text('Session 1'), findsOneWidget);

    final refreshButton = find.byIcon(Icons.refresh_rounded).last;
    await tester.ensureVisible(refreshButton);
    await tester.tap(refreshButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(sessionsRequestCount, 2);
    expect(find.text('Session 2'), findsOneWidget);
    expect(find.text('Session 1'), findsOneWidget);
    expect(find.text(l10n.loadMoreSessionsLabel), findsNothing);
  });

  testWidgets('home refreshes recent sessions when app resumes after throttle',
      (tester) async {
    final binding = tester.binding;
    final now = _FakeNow(DateTime(2026, 5, 10, 9, 0, 0));
    var sessionsRequestCount = 0;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                _projectJson(
                  id: 'project-1',
                  name: 'Project One',
                  updatedAt: '2026-05-05T11:00:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/v2/sessions') {
          sessionsRequestCount += 1;
          return http.Response(
            jsonEncode({
              'data': [
                _sessionJson(
                  id: 'session-$sessionsRequestCount',
                  projectId: 'project-1',
                  title: 'Session $sessionsRequestCount',
                  updatedAt: '2026-05-05T13:00:00.000',
                  preview: 'Latest $sessionsRequestCount',
                ),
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
      _TestApp(home: HomeScreen(history: true, client: client, now: now.call)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(sessionsRequestCount, 1);
    expect(find.text('Session 1'), findsOneWidget);

    now.advance(const Duration(seconds: 16));
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.detached);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(sessionsRequestCount, 2);
    expect(find.text('Session 2'), findsOneWidget);
  });

  testWidgets('home refresh keeps expanded recent sessions visible',
      (tester) async {
    var sessionsRequestCount = 0;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                _projectJson(
                  id: 'project-1',
                  name: 'Project One',
                  updatedAt: '2026-05-05T11:00:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/v2/sessions') {
          sessionsRequestCount += 1;
          return http.Response(
            jsonEncode({
              'data': [
                for (var i = 7; i >= 1; i--)
                  _sessionJson(
                    id: 'session-$i',
                    projectId: 'project-1',
                    title: sessionsRequestCount == 1
                        ? 'Session $i'
                        : 'Refreshed Session $i',
                    updatedAt: '2026-05-05T${10 + i}:00:00.000',
                    preview: 'Preview $i',
                  ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(_TestApp(home: HomeScreen(history: true, client: client)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(HomeScreen)),
    )!;
    final loadMore = find.text(l10n.loadMoreSessionsLabel);

    await tester.ensureVisible(loadMore);
    await tester.tap(loadMore);
    await tester.pumpAndSettle();

    expect(find.text('Session 2'), findsOneWidget);
    expect(find.text('Session 1'), findsOneWidget);
    expect(find.text(l10n.loadMoreSessionsLabel), findsNothing);

    final refreshButton = find.byIcon(Icons.refresh_rounded).last;
    await tester.ensureVisible(refreshButton);
    await tester.tap(refreshButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(sessionsRequestCount, 2);
    expect(find.text('Refreshed Session 2'), findsOneWidget);
    expect(find.text('Refreshed Session 1'), findsOneWidget);
    expect(find.text(l10n.loadMoreSessionsLabel), findsNothing);
  });

  testWidgets('home skips resumed refresh inside throttle window',
      (tester) async {
    final binding = tester.binding;
    final now = _FakeNow(DateTime(2026, 5, 10, 9, 0, 0));
    var sessionsRequestCount = 0;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                _projectJson(
                  id: 'project-1',
                  name: 'Project One',
                  updatedAt: '2026-05-05T11:00:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/v2/sessions') {
          sessionsRequestCount += 1;
          return http.Response(
            jsonEncode({
              'data': [
                _sessionJson(
                  id: 'session-$sessionsRequestCount',
                  projectId: 'project-1',
                  title: 'Session $sessionsRequestCount',
                  updatedAt: '2026-05-05T13:00:00.000',
                  preview: 'Latest $sessionsRequestCount',
                ),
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
      _TestApp(home: HomeScreen(history: true, client: client, now: now.call)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(sessionsRequestCount, 1);
    expect(find.text('Session 1'), findsOneWidget);

    now.advance(const Duration(seconds: 10));
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.detached);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(sessionsRequestCount, 1);
    expect(find.text('Session 1'), findsOneWidget);
  });

  testWidgets('home opens session detail from a recent session card',
      (tester) async {
    String? pushedSessionRouteName;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                _projectJson(
                  id: 'project-1',
                  name: 'Project One',
                  updatedAt: '2026-05-05T11:00:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/v2/sessions') {
          return http.Response(
            jsonEncode({
              'data': [
                _sessionJson(
                  id: 'session-a',
                  projectId: 'project-1',
                  title: '根据 https://github.com/example/mobile.git',
                  updatedAt: '2026-05-05T13:00:00.000',
                  preview: 'Latest',
                ),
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
        home: HomeScreen(client: client),
        onGenerateRoute: (settings) {
          if (settings.arguments is SessionSummary) {
            final session = settings.arguments! as SessionSummary;
            if (settings.name !=
                AppRoutes.session(session.projectId, session.id)) {
              return null;
            }
            pushedSessionRouteName = settings.name;
            return MaterialPageRoute<void>(
              builder: (_) => const Scaffold(
                body: Center(child: Text('模拟会话详情')),
              ),
            );
          }
          return null;
        },
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('根据 https://github.com/example/mobile.git'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('根据 https://github.com/example/mobile.git'));
    await tester.tap(find.text('根据 https://github.com/example/mobile.git'));
    await tester.pumpAndSettle();

    expect(pushedSessionRouteName, AppRoutes.session('project-1', 'session-a'));
    expect(find.text('模拟会话详情'), findsOneWidget);
  });

  testWidgets('home shows connect state before requesting authorization',
      (tester) async {
    const requestId = '9c509a93-e16f-476a-9c7e-dec7ca3dcd23';
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(bridgeUrl: 'http://10.0.0.8:8787'),
    );
    var registerRequestCount = 0;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response('unauthorized', 401);
        }
        if (request.method == 'POST' &&
            request.url.path == '/client-auth/requests') {
          registerRequestCount += 1;
          return http.Response(
            jsonEncode({
              'data': {
                'request_id': requestId,
                'status': 'pending',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(_TestApp(home: HomeScreen(client: client)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final l10n = AppLocalizations.of(
      tester.element(find.byType(HomeScreen)),
    )!;
    expect(find.text(l10n.connectWelcomeTitle), findsOneWidget);
    expect(
      find.widgetWithText(FilledButton, l10n.authorizeThisDevice),
      findsOneWidget,
    );
    expect(find.text(l10n.waitingApprovalTitle), findsNothing);
    expect(registerRequestCount, 0);

    final authorizeButton =
        find.widgetWithText(FilledButton, l10n.authorizeThisDevice);
    await tester.ensureVisible(authorizeButton);
    await tester.tap(authorizeButton);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(registerRequestCount, 1);
    expect(find.text(l10n.waitingApprovalTitle), findsOneWidget);
    expect(
      find.text(
        'omni-code-bridge client-auth approve --request-id $requestId',
      ),
      findsOneWidget,
    );
  });

  testWidgets('home can edit bridge url inline before authorization',
      (tester) async {
    const requestId = 'inline-config-request-id';
    final requestedUris = <Uri>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        requestedUris.add(request.url);
        if (request.method == 'GET' &&
            request.url == Uri.parse('http://127.0.0.1:8787/projects')) {
          return http.Response('unauthorized', 401);
        }
        if (request.method == 'POST' &&
            request.url ==
                Uri.parse('http://10.0.0.8:8787/client-auth/requests')) {
          return http.Response(
            jsonEncode({
              'data': {
                'request_id': requestId,
                'status': 'pending',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(_TestApp(home: HomeScreen(client: client)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final l10n = AppLocalizations.of(
      tester.element(find.byType(HomeScreen)),
    )!;

    await tester.enterText(
      find.byType(TextField).first,
      'http://10.0.0.8:8787',
    );
    await tester.pump();

    final authorizeButton =
        find.widgetWithText(FilledButton, l10n.authorizeThisDevice);
    await tester.ensureVisible(authorizeButton);
    await tester.tap(authorizeButton);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(
      appSettingsController.settings.bridgeUrl,
      'http://10.0.0.8:8787',
    );
    expect(
      requestedUris,
      contains(Uri.parse('http://10.0.0.8:8787/client-auth/requests')),
    );
    expect(find.text(l10n.waitingApprovalTitle), findsOneWidget);
  });

  testWidgets('pending auth request resumes waiting approval state',
      (tester) async {
    const requestId = 'existing-request-id';
    var registerRequestCount = 0;
    var statusRequestCount = 0;

    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        bridgeToken: '',
        pendingClientAuthRequestId: requestId,
      ),
    );

    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response('unauthorized', 401);
        }
        if (request.method == 'GET' &&
            request.url.path == '/client-auth/requests/$requestId') {
          statusRequestCount += 1;
          return http.Response(
            jsonEncode({
              'data': {
                'request_id': requestId,
                'status': 'pending',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/client-auth/requests') {
          registerRequestCount += 1;
          return http.Response('unexpected register', 500);
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(_TestApp(home: HomeScreen(client: client)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final l10n = AppLocalizations.of(
      tester.element(find.byType(HomeScreen)),
    )!;
    expect(statusRequestCount, 1);
    expect(registerRequestCount, 0);
    expect(find.text(l10n.waitingApprovalTitle), findsOneWidget);
    expect(find.text(l10n.connectWelcomeTitle), findsNothing);
    expect(
      find.text(
        'omni-code-bridge client-auth approve --request-id $requestId',
      ),
      findsOneWidget,
    );
  });

  testWidgets('request again forces a new auth request', (tester) async {
    const pendingRequestId = 'existing-request-id';
    const freshRequestId = 'fresh-request-id';
    var registerRequestCount = 0;
    var statusRequestCount = 0;

    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        bridgeUrl: 'http://10.0.0.8:8787',
        bridgeToken: '',
        pendingClientAuthRequestId: pendingRequestId,
      ),
    );

    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response('unauthorized', 401);
        }
        if (request.method == 'GET' &&
            request.url.path == '/client-auth/requests/$pendingRequestId') {
          statusRequestCount += 1;
          return http.Response(
            jsonEncode({
              'data': {
                'request_id': pendingRequestId,
                'status': 'pending',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/client-auth/requests') {
          registerRequestCount += 1;
          return http.Response(
            jsonEncode({
              'data': {
                'request_id': freshRequestId,
                'status': 'pending',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(_TestApp(home: HomeScreen(client: client)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final l10n = AppLocalizations.of(
      tester.element(find.byType(HomeScreen)),
    )!;
    expect(statusRequestCount, 1);
    expect(registerRequestCount, 0);
    expect(find.text(l10n.waitingApprovalTitle), findsOneWidget);
    expect(find.text(l10n.backToWelcome), findsOneWidget);

    final requestAgainButton =
        find.widgetWithText(OutlinedButton, l10n.waitingApprovalRequestAgain);
    tester.widget<OutlinedButton>(requestAgainButton).onPressed!.call();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(registerRequestCount, 1);
    expect(
      find.text(
        'omni-code-bridge client-auth approve --request-id $freshRequestId',
      ),
      findsOneWidget,
    );
  });

  testWidgets('waiting approval back button returns to the welcome page',
      (tester) async {
    final pendingRequestId = 'existing-request-id';
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response('unauthorized', 401);
        }
        if (request.method == 'GET' &&
            request.url.path == '/client-auth/requests/$pendingRequestId') {
          return http.Response(
            jsonEncode({
              'data': {
                'request_id': pendingRequestId,
                'status': 'pending',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        bridgeUrl: 'http://10.0.0.8:8787',
        pendingClientAuthRequestId: pendingRequestId,
      ),
    );

    await tester.pumpWidget(_TestApp(home: HomeScreen(client: client)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final l10n = AppLocalizations.of(
      tester.element(find.byType(HomeScreen)),
    )!;
    await tester.tap(find.text(l10n.backToWelcome));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text(l10n.waitingApprovalTitle), findsNothing);
    expect(find.text(l10n.connectWelcomeTitle), findsOneWidget);
    expect(find.text(l10n.authorizeThisDevice), findsOneWidget);
  });
}

class _TestApp extends StatelessWidget {
  const _TestApp({
    required this.home,
    this.onGenerateRoute,
  });

  final Widget home;
  final Route<dynamic>? Function(RouteSettings settings)? onGenerateRoute;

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
      onGenerateRoute: onGenerateRoute,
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

class _RemoteHomeBridgeClient extends BridgeClient {
  _RemoteHomeBridgeClient({super.httpClient});

  @override
  String? get relayHostOrigin => null;
}

class _FakeNow {
  _FakeNow(this.value);

  DateTime value;

  DateTime call() => value;

  void advance(Duration duration) {
    value = value.add(duration);
  }
}

List<String> _projectNames(WidgetTester tester) {
  final names = tester
      .widgetList<Text>(find.byType(Text))
      .map((widget) => widget.data)
      .whereType<String>()
      .where((text) => text == 'Alpha' || text == 'Beta')
      .toList();
  final unique = <String>[];
  for (final name in names) {
    if (!unique.contains(name)) {
      unique.add(name);
    }
  }
  return unique;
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

Map<String, Object?> _projectJson({
  required String id,
  required String name,
  required String updatedAt,
}) {
  return {
    'id': id,
    'name': name,
    'root_path': '/tmp/$id',
    'updated_at': updatedAt,
    'session_count': 0,
    'last_session_preview': null,
  };
}

Map<String, Object?> _sessionJson({
  required String id,
  required String projectId,
  required String title,
  required String updatedAt,
  String? preview,
  String? forkedFromSessionId,
  String? reasoningEffort,
}) {
  return {
    'id': id,
    'project_id': projectId,
    'title': title,
    'agent': 'codex',
    'brief_reply_mode': false,
    'status': 'running',
    'updated_at': updatedAt,
    'unread_count': 0,
    'last_message_preview': preview,
    'pending_approval': null,
    'forked_from_session_id': forkedFromSessionId,
    'reasoning_effort': reasoningEffort,
  };
}

class _FakeProjectDetailScreen extends StatelessWidget {
  const _FakeProjectDetailScreen({
    required this.client,
    required this.project,
  });

  final BridgeClient client;
  final ProjectSummary project;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('模拟项目详情')),
      body: Center(
        child: FilledButton(
          onPressed: () {
            client.syncSessionSummary(
              SessionSummary(
                id: 'session-${project.id}',
                projectId: project.id,
                title: 'session-${project.id}',
                agentId: 'codex',
                briefReplyMode: false,
                status: SessionStatus.running,
                updatedAt: DateTime(2026, 5, 5, 12),
                unreadCount: 0,
                lastMessagePreview: 'new activity',
                pendingApproval: null,
              ),
            );
            Navigator.of(context).pop();
          },
          child: const Text('触发活动并返回'),
        ),
      ),
    );
  }
}

class _DraftSpeech implements SpeechInputService {
  void Function(String, bool)? result;
  @override
  Future<bool> initialize(
          {void Function(String)? onStatus,
          void Function(String, bool)? onError}) async =>
      true;
  @override
  Future<void> startListening(
      {required void Function(String, bool) onResult, String? localeId}) async {
    result = onResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this._handler);

  final Future<http.Response> Function(http.Request request) _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final nextRequest = http.Request(request.method, request.url)
      ..headers.addAll(request.headers);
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
