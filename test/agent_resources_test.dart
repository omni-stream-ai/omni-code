import 'dart:convert';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/models.dart';
import 'package:omni_code/src/screens/agent_resources_screen.dart';
import 'package:omni_code/src/widgets/desktop_navigation_sidebar.dart';

http.Response _ok(Map<String, dynamic> data) => http.Response(
      jsonEncode({'data': data}),
      200,
      headers: {'content-type': 'application/json'},
    );

void main() {
  testWidgets('inventory shows all sources and expands the remaining projects',
      (tester) async {
    final projects = [
      {'id': 'a', 'name': 'omni-code'},
      {'id': 'b', 'name': 'omni-code-bridge'},
      {'id': 'c', 'name': 'demo-workspace'},
    ];
    final client = BridgeClient(httpClient: MockClient((request) async {
      expect(request.url.path, '/v2/agent-resources');
      return _ok({
        'projects': projects,
        'entries': [
          {
            'id': 1,
            'name': 'repo-review',
            'description': 'Review changes in a project.',
            'source': 'project',
            'kind': 'skill',
            'enabled': true,
            'agents': ['codex'],
            'projects': projects,
          },
          {
            'id': 2,
            'name': 'Context7',
            'source': 'global',
            'kind': 'mcp',
            'enabled': true,
            'agents': ['open_code'],
            'projects': [],
          },
        ],
      });
    }));
    addTearDown(client.dispose);
    final theme = ThemeData.dark();
    await tester.pumpWidget(MaterialApp(
      theme: theme,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: AgentResourcesScreen(client: client),
    ));
    await tester.pumpAndSettle();
    final searchContext =
        tester.element(find.byKey(const Key('agent-resources-search')));
    expect(Theme.of(searchContext).colorScheme, theme.colorScheme);
    expect(Theme.of(searchContext).scaffoldBackgroundColor,
        theme.scaffoldBackgroundColor);
    expect(find.text('All sources'), findsOneWidget);
    expect(find.text('Context7'), findsOneWidget);
    expect(find.text('omni-code'), findsOneWidget);
    expect(find.text('+2'), findsOneWidget);
    expect(find.text('omni-code-bridge'), findsNothing);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.text('+2')));
    await tester.pumpAndSettle();
    expect(find.text('omni-code-bridge'), findsOneWidget);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.text('omni-code-bridge'), findsNothing);
    await mouse.removePointer();

    await tester.tap(find.text('+2'));
    await tester.pumpAndSettle();
    expect(find.text('omni-code-bridge'), findsOneWidget);
    expect(find.text('demo-workspace'), findsOneWidget);
    await tester.tap(find.text('+2'));
    await tester.pumpAndSettle();
    expect(find.text('demo-workspace'), findsNothing);

    await tester.tap(find.text('repo-review'));
    await tester.pumpAndSettle();
    expect(find.text('Skill description'), findsOneWidget);
    final descriptionContext =
        tester.element(find.text('Review changes in a project.'));
    expect(Theme.of(descriptionContext).colorScheme, theme.colorScheme);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('All agents'));
    await tester.pumpAndSettle();
    await tester
        .tap(find.widgetWithText(CheckedPopupMenuItem<String>, 'OpenCode'));
    await tester.pumpAndSettle();
    expect(find.text('Context7'), findsOneWidget);
    expect(find.text('repo-review'), findsNothing);
  });

  testWidgets('project defaults save Skill and MCP separately', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 840);
    addTearDown(tester.view.reset);
    Map<String, dynamic>? saved;
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.url.path == '/v2/agent-resources') {
        return _ok({
          'entries': [],
          'projects': [
            {'id': 'a', 'name': 'omni-code'}
          ],
        });
      }
      expect(request.url.path, '/v2/agent-resources/defaults');
      expect(request.url.queryParameters['agent'], 'codex');
      if (request.method == 'PUT') {
        expect(request.url.queryParameters['project_id'], 'a');
        saved = jsonDecode(request.body) as Map<String, dynamic>;
      }
      return _ok({
        'policy': saved ??
            {
              'skills': {'mode': 'inherit'},
              'mcp': {'mode': 'inherit'}
            },
        'inherited': {
          'skills': {'mode': 'inherit'},
          'mcp': {'mode': 'inherit'}
        },
        'choices': {
          'skills': [
            {'name': 'review', 'source': 'project', 'source_name': 'omni-code'},
            {'name': 'refactor', 'source': 'global', 'source_name': ''},
          ],
          'mcp': [
            {'name': 'GitHub', 'source': 'profile', 'source_name': 'default'},
          ],
        },
        'mcp_editable': true,
        'skill_scope': 'runtime',
      });
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: AgentResourcesScreen(client: client),
    ));
    await tester.pumpAndSettle();
    final sidebar = find.byType(DesktopNavigationSidebar);
    expect(sidebar, findsOneWidget);
    await tester.tap(find.text('Defaults'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Skill')).dx,
        greaterThan(tester.getTopRight(sidebar).dx));
    expect(tester.getTopLeft(find.text('Skill')).dy,
        tester.getTopLeft(find.text('MCP')).dy);
    await tester.tap(find.text('Global').hitTestable().first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(
        CheckedPopupMenuItem<String>, 'Project · omni-code'));
    await tester.pumpAndSettle();
    expect(find.text('Inherit global · 1'), findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('resource-skills-mode')),
        matching: find.text('Select only')));
    await tester.pumpAndSettle();
    final refactor = find.byKey(const ValueKey(('skills', 'refactor')));
    expect(tester.getSize(refactor).height, greaterThanOrEqualTo(52));
    await tester.tap(refactor);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('resource-mcp-mode')),
        matching: find.text('Turn off')));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(sidebar, findsNothing);
    expect(find.text('1 selected'), findsOneWidget);
    tester.view.physicalSize = const Size(1280, 840);
    await tester.pumpAndSettle();
    expect(sidebar, findsOneWidget);
    await tester.tap(find.text('Save defaults'));
    await tester.pumpAndSettle();
    expect(saved, {
      'skills': {
        'mode': 'only',
        'names': ['review']
      },
      'mcp': {'mode': 'off'},
    });
  });

  testWidgets(
      'session resources show inherited sources and save only to that session',
      (tester) async {
    final session = SessionSummary(
        id: 'session-id',
        projectId: 'a',
        title: 'Review changes',
        agentId: 'codex',
        briefReplyMode: false,
        status: SessionStatus.idle,
        updatedAt: DateTime(2026),
        unreadCount: 0);
    Map<String, dynamic>? saved;
    final client = BridgeClient(httpClient: MockClient((request) async {
      expect(request.url.path, '/v2/sessions/session-id/agent-resources');
      expect(request.url.queryParameters, isEmpty);
      if (request.method == 'PUT') {
        saved = jsonDecode(request.body) as Map<String, dynamic>;
      }
      return _ok({
        'policy': saved ??
            {
              'skills': {'mode': 'inherit'},
              'mcp': {'mode': 'inherit'}
            },
        'inherited': {
          'skills': {
            'mode': 'only',
            'names': ['review']
          },
          'mcp': {'mode': 'off'}
        },
        'inherited_from_project': {'skills': true, 'mcp': false},
        'choices': {
          'skills': [
            {'name': 'review', 'source': 'project', 'source_name': 'Project A'}
          ],
          'mcp': []
        },
        'skill_scope': 'runtime',
        'mcp_editable': true,
      });
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: AgentResourcePolicyEditor(
      client: client,
      session: session,
      onCancel: () {},
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Project defaults'), findsOneWidget);
    expect(find.text('Global defaults'), findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('resource-skills-mode')),
        matching: find.text('Turn off')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save settings'));
    await tester.pumpAndSettle();
    expect(saved, {
      'skills': {'mode': 'off'},
      'mcp': {'mode': 'inherit'}
    });
  });
}
