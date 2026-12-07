import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/agent_plugin_models.dart';
import 'package:omni_code/src/app_routes.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/plugins/speech_plugin_models.dart';
import 'package:omni_code/src/plugins/speech_plugin_registry.dart';
import 'package:omni_code/src/screens/pi_plugins_screen.dart';
import 'package:omni_code/src/screens/plugin_center_screen.dart';
import 'package:omni_code/src/screens/speech_settings_screen.dart';
import 'package:omni_code/src/widgets/app_page_header.dart';
import 'package:omni_code/src/widgets/mobile_navigation_drawer.dart';
import 'package:omni_code/src/widgets/navigation_panel.dart';
import 'package:omni_code/src/widgets/plugin_list.dart';

void main() {
  testWidgets('plugin center exposes agent and design categories',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 840);
    addTearDown(tester.view.reset);
    final client = _bridge(
      onRuntime: (request) => _json([
        {
          'manifest': {
            'schema_version': 1,
            'id': 'acp',
            'name': 'ACP',
            'version': '1.0.0',
            'description': 'Agent Client Protocol',
            'capabilities': ['agent_runtime'],
            'capability_configs': {
              'agent_runtime': {
                'contract': 'acp/1',
                'command': 'example-acp',
              },
            },
          },
          'installed': true,
          'enabled': true,
          'ready': true,
          'provider_id': 'plugin:acp',
          'acp': {
            'profile': 'stdio',
            'command': 'example-acp',
            'args': [],
            'has_token': false,
          },
        }
      ]),
      onOmni: (request) => _json([
        {
          'id': 'openpencil',
          'name': 'OpenPencil',
          'description': 'Design preview',
          'installed': true,
          'enabled': true,
          'preview_extensions': ['op'],
        }
      ]),
    );
    addTearDown(client.dispose);
    await tester.pumpWidget(
        _app(home: PluginCenterScreen(client: client, registry: _Registry())));
    await tester.pumpAndSettle();
    expect(find.text('Agent'), findsWidgets);
    expect(find.text('Design'), findsWidgets);
    await tester.tap(find.text('Agent').first);
    await tester.pumpAndSettle();
    expect(find.text('ACP'), findsOneWidget);
    await tester.tap(find.text('ACP'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(OutlinedButton, 'Add ACP configuration'),
        findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Design').first);
    await tester.pumpAndSettle();
    expect(find.text('OpenPencil'), findsOneWidget);
  });

  testWidgets('codex adapter exposes the device-code login flow',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 840);
    addTearDown(tester.view.reset);
    final codex = {
      'manifest': {
        'schema_version': 1,
        'id': 'codex',
        'name': 'Codex',
        'version': '1.0.0',
        'description': 'OpenAI Codex',
        'capabilities': ['agent_runtime'],
        'capability_configs': {
          'agent_runtime': {
            'contract': 'omni-agent-adapter/1',
            'command': 'omni-codex-adapter',
          },
        },
      },
      'installed': true,
      'enabled': true,
      'ready': true,
      'provider_id': 'plugin:codex',
      'capabilities': ['streaming', 'approvals', 'diff', 'reasoning', 'auth'],
      'policy': {
        'lifecycle': 'session',
        'idle_timeout_seconds': 600,
        'shutdown_grace_seconds': 5,
        'max_processes_per_plugin': 2,
      },
    };
    final client = _bridge(onRuntime: (request) {
      final path = request.url.path;
      if (path.endsWith('/auth/start')) {
        return _json({
          'login_id': 'login-1',
          'kind': 'device_code',
          'verification_url': 'https://auth.openai.com/codex/device',
          'user_code': 'PF39-ZZGUV',
          'expires_at': '2026-12-08T02:27:07Z',
          'interval_seconds': 2,
        });
      }
      if (path.endsWith('/auth')) {
        return _json({'status': 'unauthenticated'});
      }
      if (path.endsWith('/auth/cancel') || path.endsWith('/auth/logout')) {
        return _json({'status': 'cancelled'});
      }
      return _json([codex]);
    });
    addTearDown(client.dispose);
    await tester.pumpWidget(
        _app(home: PluginCenterScreen(client: client, registry: _Registry())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agent').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('agent-runtime-codex')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(OutlinedButton, 'Sign in'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in with ChatGPT'), findsOneWidget);
    await tester.tap(find.byKey(const Key('agent-auth-start')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('PF39-ZZGUV'), findsOneWidget);
    expect(find.text('https://auth.openai.com/codex/device'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Close').last);
    await tester.pump();
  });

  testWidgets('an installed but unready runtime offers reinstall',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 840);
    addTearDown(tester.view.reset);
    Map<String, dynamic> plugin({required bool ready}) => {
          'manifest': {
            'schema_version': 1,
            'id': 'codex',
            'name': 'Codex',
            'version': '1.0.1',
            'description': 'OpenAI Codex',
            'capabilities': ['agent_runtime'],
            'capability_configs': {
              'agent_runtime': {
                'contract': 'omni-agent-adapter/1',
                'command': 'omni-codex-adapter',
              },
            },
          },
          'installed': true,
          'enabled': true,
          'ready': ready,
          'provider_id': 'plugin:codex',
          'capabilities':
              ready ? ['streaming', 'auth'] : const <String>[],
          'message': ready
              ? null
              : 'omni-codex-adapter is missing on this Bridge host',
        };
    var installCalls = 0;
    final client = _bridge(onRuntime: (request) {
      if (request.method == 'POST' && request.url.path.endsWith('/codex/install')) {
        installCalls++;
        return _json(plugin(ready: true));
      }
      return _json([plugin(ready: false)]);
    });
    addTearDown(client.dispose);
    await tester.pumpWidget(
        _app(home: PluginCenterScreen(client: client, registry: _Registry())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agent').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('agent-runtime-codex')));
    await tester.pumpAndSettle();
    expect(find.text('omni-codex-adapter is missing on this Bridge host'),
        findsOneWidget);
    final reinstall = find.widgetWithText(FilledButton, 'Reinstall');
    expect(reinstall, findsOneWidget);
    await tester.tap(reinstall);
    await tester.pumpAndSettle();
    expect(installCalls, 1);
  });

  test('a native plugin selection keeps its model provider independent',
      () async {
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.url.path == '/agents') {
        return _json([
          {
            'id': 'plugin:custom-codex',
            'kind': 'codex',
            'label': 'Custom Codex',
            'installed': true,
          },
        ]);
      }
      expect(request.url.path, '/v2/sessions');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['agent'], 'codex');
      expect(body['runtime_plugin_id'], 'custom-codex');
      expect(body['provider_id'], 'my-model-provider');
      return _json({
        'id': 'created',
        'project_id': 'project',
        'title': 'Test',
        'agent': 'codex',
        'status': 'idle',
        'unread_count': 0,
        'updated_at': '2026-12-04T00:00:00Z',
      });
    }));
    addTearDown(client.dispose);
    final session = await client.createSession(
      projectId: 'project',
      agent: 'plugin:custom-codex',
      providerId: 'my-model-provider',
      publishOnCreate: false,
    );
    expect(session.agentId, 'codex');
  });

  testWidgets('installs and manages an ACP runtime from the repository',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 840);
    addTearDown(tester.view.reset);
    const manifest = <String, dynamic>{
      'schema_version': 1,
      'id': 'example-acp',
      'name': 'Example ACP',
      'version': '1.0.0',
      'capabilities': ['agent_runtime'],
      'capability_configs': {
        'agent_runtime': {'contract': 'acp/1', 'command': 'example-acp'},
      },
    };
    bool installed = false;
    bool enabled = false;
    var probes = 0;
    Map<String, dynamic>? lifecyclePolicy;
    final client = _bridge(onRuntime: (request) {
      if (request.method == 'POST' &&
          request.url.path == '/v2/agent-runtime-plugins') {
        expect(jsonDecode(request.body), manifest);
        installed = enabled = true;
      } else if (request.method == 'PATCH' &&
          request.url.path.endsWith('/config')) {
        // ACP configuration is saved through the same detail dialog.
      } else if (request.method == 'PATCH' &&
          request.url.path.endsWith('/policy')) {
        lifecyclePolicy = jsonDecode(request.body) as Map<String, dynamic>;
      } else if (request.method == 'PATCH') {
        enabled = (jsonDecode(request.body) as Map)['enabled'] as bool;
      } else if (request.url.path.endsWith('/probe')) {
        probes++;
        return _json({'success': true});
      } else if (request.method == 'DELETE') {
        installed = enabled = false;
        return http.Response('', 204);
      }
      return _json([
        if (installed)
          {
            'manifest': manifest,
            'installed': installed,
            'enabled': enabled,
            'ready': enabled,
            'provider_id': 'plugin:example-acp',
          }
      ]);
    });
    addTearDown(client.dispose);
    await tester.pumpWidget(_app(
      home: PluginCenterScreen(
        client: client,
        registry: _Registry(runtimeManifest: manifest),
      ),
    ));
    await tester.enterText(
        find.byKey(const Key('plugin-center-search')), 'example-acp');
    await tester.pumpAndSettle();
    expect(find.text('1 result'), findsOneWidget);
    await tester.tap(find.byKey(const Key('agent-runtime-example-acp')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Install'));
    await tester.pumpAndSettle();
    expect(installed, isTrue);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Configure'));
    await tester.pumpAndSettle();
    expect(find.text('Default model'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Lifecycle'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(lifecyclePolicy, isNotNull);
    expect(lifecyclePolicy!['lifecycle'], 'session');
    await tester.tap(find.widgetWithText(OutlinedButton, 'Test connection'));
    await tester.pumpAndSettle();
    expect(probes, 1);
    await tester.tap(find.widgetWithText(SwitchListTile, 'Enable plugin'));
    await tester.pumpAndSettle();
    expect(enabled, isFalse);
    await tester.tap(find.widgetWithText(TextButton, 'Uninstall'));
    await tester.pumpAndSettle();
    expect(installed, isFalse);
  });

  testWidgets('OpenPencil installs its bundled skills and copies a local path',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 650);
    addTearDown(tester.view.reset);
    const skillPath =
        '/home/bridge/.agents/skills/omni-code-openpencil/skills/design-draft/SKILL.md';
    var configured = <String, dynamic>{
      'id': 'openpencil',
      'name': 'OpenPencil',
      'installed': false,
      'enabled': false,
      'overview': {'title': null, 'order': 150},
      'preview_extensions': ['op'],
      'skills_available': true,
      'skills': [],
    };
    String? copied;
    var installs = 0;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final client = _bridge(onOmni: (request) {
      if (request.method == 'POST') {
        expect(request.url.path, '/plugins/built-in/openpencil/install');
        installs++;
        if (installs == 1) {
          return http.Response('{"error":"Temporary install failure"}', 503);
        }
        configured = {
          ...configured,
          'installed': true,
          'enabled': true,
          'skills': [
            {'name': 'design-draft', 'path': skillPath},
          ],
        };
        return _json(configured);
      }
      expect(request.url.path, '/plugins/built-in');
      return _json([configured]);
    });
    addTearDown(client.dispose);
    await tester.pumpWidget(
        _app(home: PluginCenterScreen(client: client, registry: _Registry())));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('plugin-center-search')), '.op');
    await tester.pumpAndSettle();
    expect(find.text('Not installed'), findsOneWidget);
    await tester.tap(find.text('OpenPencil'));
    await tester.pumpAndSettle();
    final install = find.widgetWithText(FilledButton, 'Install');
    final copy = find.byKey(const Key('omni-plugin-copy-skill-design-draft'));
    expect(find.text('Design files in the session overview'), findsOneWidget);
    expect(find.text('Read-only preview in the session'), findsOneWidget);
    expect(find.text('openpencil-design'), findsOneWidget);
    expect(find.text('design-draft'), findsOneWidget);
    expect(install.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.byType(SwitchListTile), findsNothing);
    await tester.tap(install);
    await tester.pumpAndSettle();
    expect(install, findsOneWidget);
    expect(copy, findsNothing);
    await tester.tap(install);
    await tester.pumpAndSettle();
    expect(install, findsNothing);
    expect(find.byType(SwitchListTile), findsOneWidget);
    expect(
        find.text(
            'Updating the plugin package may replace skill files you edit manually.'),
        findsOneWidget);
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pump();
    expect(copied, skillPath);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Installed'), findsOneWidget);
    expect(installs, 2);
  });

  testWidgets('OpenPencil settings persist the overview title and order',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 840);
    addTearDown(tester.view.reset);
    var configured = <String, dynamic>{
      'id': 'openpencil',
      'name': 'OpenPencil',
      'installed': true,
      'enabled': true,
      'overview': {'title': null, 'order': 150},
      'preview_extensions': ['op'],
    };
    final client = _bridge(onOmni: (request) {
      if (request.method == 'PUT') {
        expect(request.url.path, '/plugins/built-in/openpencil');
        final update = jsonDecode(request.body) as Map<String, dynamic>;
        expect(update['enabled'], isFalse);
        expect(update['overview'], {'title': 'Latest designs', 'order': 210});
        configured = {...configured, ...update};
        return _json(configured);
      }
      return _json([configured]);
    });
    addTearDown(client.dispose);
    await tester.pumpWidget(
        _app(home: PluginCenterScreen(client: client, registry: _Registry())));
    await tester.pumpAndSettle();
    final search = find.byKey(const Key('plugin-center-search'));
    await tester.enterText(search, '.op');
    await tester.pumpAndSettle();
    await tester.tap(find.text('OpenPencil'));
    await tester.pumpAndSettle();
    final title = find.byKey(const Key('omni-plugin-overview-title'));
    final order = find.byKey(const Key('omni-plugin-overview-order'));
    await tester.tap(find.widgetWithText(SwitchListTile, 'Enable plugin'));
    await tester.enterText(title, 'Latest designs');
    await tester.enterText(order, '210');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Disabled'), findsOneWidget);
    await tester.tap(find.text('OpenPencil'));
    await tester.pumpAndSettle();
    expect(
        tester.widget<TextFormField>(title).controller!.text, 'Latest designs');
    expect(tester.widget<TextFormField>(order).controller!.text, '210');
    expect(
        tester
            .widget<SwitchListTile>(
              find.widgetWithText(SwitchListTile, 'Enable plugin'),
            )
            .value,
        isFalse);
  });

  testWidgets('mobile drawer opens the plugin center and selects its entry',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final client = _bridge();
    addTearDown(client.dispose);
    await tester.pumpWidget(_app(
      routes: {
        AppRoutes.plugins: (_) =>
            PluginCenterScreen(client: client, registry: _Registry()),
      },
      home: Scaffold(
        appBar: AppBar(),
        drawer: MobileNavigationDrawer(
          activeRoute: AppRouteKind.home,
          onNavigateHome: () {},
          onNavigateProjects: () {},
          onNavigateSettings: () {},
        ),
      ),
    ));
    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('navigation-plugins')));
    await tester.pumpAndSettle();
    expect(find.byType(PluginCenterScreen), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Voice'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Pi'), findsOneWidget);
    await tester.tap(find.byType(OpenNavigationButton));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<NavigationPrimaryItem>(
              find.byKey(const Key('navigation-plugins')),
            )
            .active,
        isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('speech catalog entry opens its existing configuration workflow',
      (tester) async {
    final client = _bridge(piUnavailable: true);
    addTearDown(client.dispose);
    await tester.pumpWidget(
        _app(home: PluginCenterScreen(client: client, registry: _Registry())));
    await tester.pumpAndSettle();
    expect(find.text('Doubao Speech'), findsOneWidget);
    expect(find.text('Sample Speech'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('plugin-center-install-pi')),
            )
            .onPressed,
        isNull);
    await tester.tap(find.text('Sample Speech'));
    await tester.pumpAndSettle();
    expect(find.text('Speech plugin settings'), findsOneWidget);
    expect(
        tester
            .widget<SpeechSettingsScreen>(find.byType(SpeechSettingsScreen))
            .pluginId,
        'sample-voice');
    await tester.tap(find.widgetWithText(FilledButton, 'Install'));
    await tester.pumpAndSettle();
    expect(find.text('Could not install the speech plugin.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'desktop center opens individual Pi management and the shared installer',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 840);
    addTearDown(tester.view.reset);
    final client = _bridge();
    addTearDown(client.dispose);
    await tester.pumpWidget(
        _app(home: PluginCenterScreen(client: client, registry: _Registry())));
    await tester.pumpAndSettle();
    expect(find.text('Formatter'), findsOneWidget);
    await tester.tap(find.text('Formatter'));
    await tester.pumpAndSettle();
    expect(
        tester.widget<PiPluginsScreen>(find.byType(PiPluginsScreen)).pluginId,
        'formatter');
    expect(find.byType(Switch), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plugin-center-install-pi')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Source'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'search merges sources, manages an Agent match and restores the selected tab',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final changes = <Map<String, dynamic>>[];
    var claudeEnabled = true;
    final client = _bridge(
      piName: 'Local Formatter',
      onAgent: (request, agent) {
        if (request.method == 'POST') {
          expect(agent, PluginAgent.claude);
          changes.add(jsonDecode(request.body) as Map<String, dynamic>);
          claudeEnabled = false;
          return _json({'needs_auth': false});
        }
        return _json({
          'plugins': [
            {
              'id': 'local@${agent.name}',
              'name':
                  agent == PluginAgent.codex ? 'Local History' : 'Local Review',
              'source': 'market',
              'scope': 'user',
              'installed': true,
              'enabled': agent == PluginAgent.codex || claudeEnabled,
              'can_toggle': true,
            },
          ],
        });
      },
    );
    addTearDown(client.dispose);
    await tester.pumpWidget(_app(
      home: PluginCenterScreen(
          client: client, registry: _Registry(extra: ['Local Speech'])),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Claude Code'));
    await tester.pumpAndSettle();
    expect(find.text('Local Review'), findsOneWidget);
    expect(find.text('Local History'), findsNothing);

    final searchField = find.byKey(const Key('plugin-center-search'));
    final searchSize = tester.getSize(searchField);
    await tester.enterText(searchField, '  LoCaL ');
    await tester.pumpAndSettle();
    expect(tester.getSize(searchField), searchSize);
    expect(find.byType(TabBar), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byType(PluginList), findsOneWidget);
    expect(find.text('4 results'), findsOneWidget);
    expect(
      {
        for (final row in tester.widgetList<PluginRow>(find.byType(PluginRow)))
          row.title: row.source
      },
      {
        'Local Formatter': 'Pi',
        'Local History': 'Codex',
        'Local Review': 'Claude Code',
        'Local Speech': 'Omni Code',
      },
    );

    await tester.tap(find
        .byKey(const ValueKey((PluginAgent.claude, 'local@claude', 'user'))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Disable'));
    await tester.pumpAndSettle();
    expect(changes, [
      {'id': 'local@claude', 'operation': 'disable'}
    ]);
    expect(find.text('Disabled'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(
        DefaultTabController.of(tester.element(find.byType(TabBar))).index, 2);
    expect(find.text('Local Review'), findsOneWidget);
    expect(find.text('4 results'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'empty search clears the query and an incomplete search stays distinct',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 640);
    addTearDown(tester.view.reset);
    var codexUnavailable = false;
    final client = _bridge(onAgent: (_, agent) {
      if (codexUnavailable && agent == PluginAgent.codex) {
        return http.Response('{"error":"unavailable"}', 503);
      }
      return _json({'plugins': []});
    });
    addTearDown(client.dispose);
    await tester.pumpWidget(
        _app(home: PluginCenterScreen(client: client, registry: _Registry())));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('plugin-center-search'));
    await tester.enterText(field, 'missing plugin');
    await tester.pumpAndSettle();
    expect(find.byType(PluginEmptyState), findsOneWidget);
    expect(find.text('No matches found'), findsOneWidget);
    final clear = find.widgetWithText(OutlinedButton, 'Clear search');
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller?.text, isEmpty);
    expect(find.byType(TabBar), findsOneWidget);
    expect(find.byType(PluginEmptyState), findsNothing);

    codexUnavailable = true;
    await tester.tap(find.widgetWithText(Tab, 'Codex'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(field, -240,
        scrollable: find.byType(Scrollable).first);
    await tester.enterText(field, 'missing plugin');
    await tester.pumpAndSettle();
    expect(find.byType(PluginEmptyState), findsNothing);
    expect(find.textContaining('Some plugins could not be searched'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty Pi list offers the existing installer once',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 640);
    addTearDown(tester.view.reset);
    final client = _bridge(piEmpty: true);
    addTearDown(client.dispose);
    await tester.pumpWidget(
        _app(home: PluginCenterScreen(client: client, registry: _Registry())));
    await tester.pumpAndSettle();
    final install = find.byKey(const Key('plugin-center-install-pi'));
    expect(
        find.descendant(of: find.byType(PluginEmptyState), matching: install),
        findsOneWidget);
    expect(find.byTooltip('Refresh'), findsOneWidget);
    await tester.ensureVisible(install);
    await tester.pumpAndSettle();
    await tester.tap(install);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Source'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'the five-item preview can open and search the complete Omni Code directory',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 840);
    addTearDown(tester.view.reset);
    final client = _bridge();
    addTearDown(client.dispose);
    await tester.pumpWidget(_app(
      home: PluginCenterScreen(
        client: client,
        registry: _Registry(extra: [
          'Voice A',
          'Voice B',
          'Voice C',
          'Voice D',
          'Hidden Voice'
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byType(PluginList).first,
            matching: find.byType(PluginRow)),
        findsNWidgets(5));
    expect(find.text('Hidden Voice'), findsNothing);
    final count = builtInSpeechPluginRepositoryEntries.length + 6;
    await tester.tap(find.text('View all $count'));
    await tester.pumpAndSettle();
    expect(find.text('Plugin directory'), findsOneWidget);
    expect(find.byType(TabBar), findsNothing);
    expect(find.text('Hidden Voice'), findsOneWidget);

    await tester.enterText(
        find.byKey(const Key('plugin-center-search')), 'hidden');
    await tester.pumpAndSettle();
    expect(find.text('1 result'), findsOneWidget);
    expect(find.text('Hidden Voice'), findsOneWidget);
    expect(find.text('Formatter'), findsNothing);
    await tester.tap(find.text('Back to plugins'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('plugin-center-search')), 'hidden');
    await tester.pumpAndSettle();
    expect(find.text('Hidden Voice'), findsOneWidget);
    expect(find.byType(TabBar), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

MaterialApp _app(
        {required Widget home, Map<String, WidgetBuilder> routes = const {}}) =>
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
      routes: routes,
    );

BridgeClient _bridge({
  bool piUnavailable = false,
  bool piEmpty = false,
  String piName = 'Formatter',
  http.Response Function(http.Request, PluginAgent)? onAgent,
  http.Response Function(http.Request)? onOmni,
  http.Response Function(http.Request)? onRuntime,
}) =>
    BridgeClient(httpClient: MockClient((request) async {
      if (request.url.path.startsWith('/plugins/built-in')) {
        return onOmni?.call(request) ?? _json([]);
      }
      if (request.url.path.startsWith('/v2/agent-runtime-plugins')) {
        return onRuntime?.call(request) ?? http.Response('', 404);
      }
      if (request.url.path == '/v2/pi/plugins') {
        return piUnavailable
            ? http.Response('{"error":"unavailable"}', 503)
            : _json([
                if (!piEmpty)
                  {'id': 'formatter', 'name': piName, 'enabled': true}
              ]);
      }
      for (final agent in PluginAgent.values) {
        if (request.url.path == '/v2/agent-plugins/${agent.name}') {
          return onAgent?.call(request, agent) ?? _json({'plugins': []});
        }
      }
      if (request.url.path.contains('speech')) return http.Response('{}', 404);
      return http.Response('{"data":[]}', 200);
    }));

http.Response _json(Object payload) =>
    http.Response(jsonEncode({'data': payload}), 200);

class _Registry extends SpeechPluginRegistry {
  _Registry({this.extra = const [], this.runtimeManifest});

  final List<String> extra;
  final Map<String, dynamic>? runtimeManifest;

  @override
  Future<List<SpeechPluginRepositoryIndex>> fetchRepositoryIndexes(
          {List<SpeechPluginSource>? sources}) async =>
      [
        SpeechPluginRepositoryIndex(
          source:
              const SpeechPluginSource(id: 'test', name: 'Test', indexUrl: ''),
          plugins: [
            if (runtimeManifest case final manifest?)
              SpeechPluginRepositoryEntry(
                id: manifest['id'] as String,
                name: manifest['name'] as String,
                version: manifest['version'] as String,
                author: 'Test',
                repo: '',
                sourceId: 'test',
                manifestUrl: 'https://example.test/manifest.json',
                declaredCapabilities: const ['agent_runtime'],
              ),
            const SpeechPluginRepositoryEntry(
              id: 'sample-voice',
              name: 'Sample Speech',
              author: '',
              repo: '',
              sourceId: 'test',
              capabilities: [SpeechPluginCapability.realtimeAsr],
            ),
            for (final (index, name) in extra.indexed)
              SpeechPluginRepositoryEntry(
                id: 'extra-$index',
                name: name,
                author: '',
                repo: '',
                sourceId: 'test',
                capabilities: const [SpeechPluginCapability.realtimeAsr],
              ),
          ],
        ),
      ];

  @override
  Future<void> installFromRepositoryEntry(
          SpeechPluginRepositoryEntry entry) async =>
      throw StateError('Unavailable in this test');

  @override
  Future<Map<String, dynamic>> readManifest(String manifestUrl) async =>
      runtimeManifest!;
}
