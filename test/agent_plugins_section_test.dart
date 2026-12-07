import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/agent_plugin_models.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/theme/app_theme.dart';
import 'package:omni_code/src/widgets/agent_plugins_section.dart';
import 'package:omni_code/src/widgets/plugin_list.dart';

void main() {
  testWidgets(
      'Claude management refreshes after disable and confirms update or uninstall',
      (tester) async {
    final changes = <Map<String, dynamic>>[];
    var enabled = true;
    var installed = true;
    final client = BridgeClient(httpClient: MockClient((request) async {
      expectSync(request.url.path, '/v2/agent-plugins/claude');
      if (request.method == 'POST') {
        final change = jsonDecode(request.body) as Map<String, dynamic>;
        changes.add(change);
        if (change['operation'] == 'disable') enabled = false;
        if (change['operation'] == 'uninstall') installed = false;
        return _json({'needs_auth': false});
      }
      return _json({
        'plugins': [
          if (installed)
            _plugin('Formatter',
                installed: true, enabled: enabled, update: true),
          _plugin('Project helper',
              installed: true,
              enabled: true,
              id: 'project@market',
              scope: 'project'),
        ]
      });
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(_page(client, PluginAgent.claude));
    await tester.pumpAndSettle();
    final menu = find.byKey(
        const ValueKey((PluginAgent.claude, 'formatter@market', 'user')));
    expect(find.byType(PopupMenuButton<AgentPluginAction>), findsOneWidget);
    expect(
        find.descendant(
            of: menu, matching: find.byIcon(Icons.more_horiz_rounded)),
        findsOneWidget);
    final trigger = tester.widget<IconButton>(
        find.descendant(of: menu, matching: find.byType(IconButton)));
    expect(trigger.style?.backgroundColor?.resolve({}), Colors.transparent);
    expect(trigger.style?.side?.resolve({}), BorderSide.none);
    expect(tester.getSize(menu).shortestSide, greaterThanOrEqualTo(44));
    final refresh = find.byTooltip('Refresh');
    expect(tester.getSize(refresh).shortestSide, greaterThanOrEqualTo(44));
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.toggle_off_outlined), findsOneWidget);
    final uninstall = tester.widget<Text>(find.text('Uninstall'));
    expect(uninstall.style?.color, AppTheme.lightTheme.colorScheme.error);
    await tester.tap(find.text('Disable'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Disabled'), findsOneWidget);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    expect(changes, hasLength(1));
    await tester.tap(find.widgetWithText(FilledButton, 'Update'));
    await tester.pumpAndSettle();
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Uninstall'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Uninstall'));
    await tester.pumpAndSettle();
    expect(find.text('Formatter'), findsNothing);
    expect(find.text('Project helper'), findsOneWidget);
    expect(changes.map((change) => change['operation']),
        ['disable', 'update', 'uninstall']);
    expect(
        changes.every((change) => change['id'] == 'formatter@market'), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Codex installs a chosen marketplace plugin after a separate confirmation',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 760);
    addTearDown(tester.view.reset);
    var installed = false;
    var reads = 0;
    final client = BridgeClient(httpClient: MockClient((request) async {
      expectSync(request.url.path, '/v2/agent-plugins/codex');
      if (request.method == 'POST') {
        expectSync(jsonDecode(request.body),
            {'id': 'formatter@market', 'operation': 'install'});
        installed = true;
        return _json({'needs_auth': true});
      }
      if (request.url.queryParameters['available'] == 'true') {
        reads++;
        return _json({
          'plugins': [_plugin('Formatter')]
        });
      }
      return _json({
        'plugins': [
          if (installed) _plugin('Formatter', installed: true, enabled: true)
        ]
      });
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(_page(client, PluginAgent.codex));
    await tester.pumpAndSettle();
    final browse = find.descendant(
        of: find.byType(PluginEmptyState),
        matching: find.text('Browse plugins'));
    expect(browse, findsOneWidget);
    await tester.tap(browse);
    await tester.pumpAndSettle();
    expect(find.text('Codex marketplace'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'missing');
    await tester.pumpAndSettle();
    expect(find.text('No matching marketplace plugins.'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Clear search'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Install'));
    await tester.pumpAndSettle();
    expect(reads, 1);
    expect(installed, isFalse);
    expect(find.textContaining('formatter@market'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Install'));
    await tester.pumpAndSettle();
    expect(installed, isTrue);
    expect(find.text('Formatter'), findsOneWidget);
    expect(
        find.text('Finish authorizing this plugin in Codex.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

MaterialApp _page(BridgeClient client, PluginAgent agent) {
  final manager = AgentPluginManager(client: client, agent: agent)..load();
  addTearDown(manager.dispose);
  return MaterialApp(
    theme: AppTheme.lightTheme,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
        body: SingleChildScrollView(
            child: AgentPluginsSection(manager: manager))),
  );
}

http.Response _json(Map<String, dynamic> data) =>
    http.Response(jsonEncode({'data': data}), 200);

Map<String, Object?> _plugin(
  String name, {
  String id = 'formatter@market',
  String scope = 'user',
  bool installed = false,
  bool? enabled,
  bool update = false,
}) =>
    {
      'id': id,
      'name': name,
      'source': 'market',
      'scope': scope,
      'installed': installed,
      'enabled': enabled,
      'can_install': !installed,
      'can_toggle': installed && scope == 'user',
      'can_update': update,
      'can_uninstall': installed && scope == 'user',
    };
