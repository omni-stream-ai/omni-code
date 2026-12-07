import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/models.dart';
import 'package:omni_code/src/screens/pi_plugins_screen.dart';
import 'package:omni_code/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('project-scoped Pi install requires a selected project',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 730);
    addTearDown(tester.view.reset);
    final requests = <http.Request>[];
    final client = BridgeClient(httpClient: _Client((request) async {
      requests.add(request);
      if (request.method == 'POST') {
        return http.Response('{"error":"Installation rejected"}', 400);
      }
      return http.Response('{"data":[]}', 200);
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: PiPluginsScreen(client: client),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.text('Scope'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Install'));
    await tester.pumpAndSettle();
    final error = find.text('Select at least one project.');
    await tester.ensureVisible(error);
    expect(error, findsOneWidget);
    expect(requests.where((request) => request.method == 'POST'), isEmpty);
    final scope = find.byType(SwitchListTile);
    await tester.ensureVisible(scope);
    await tester.tap(scope);
    await tester.pumpAndSettle();
    final source = find.widgetWithText(TextField, 'Source');
    await tester.ensureVisible(source);
    await tester.enterText(source, 'npm:example-plugin');
    tester.view.viewInsets = const FakeViewPadding(bottom: 310);
    await tester.pumpAndSettle();
    final install = find.widgetWithText(FilledButton, 'Install');
    expect(install.hitTestable(), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Cancel').hitTestable(),
        findsOneWidget);
    await tester.tap(install);
    await tester.pumpAndSettle();
    expect(requests.where((request) => request.method == 'POST'), hasLength(1));
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.widget<TextField>(source).controller?.text,
        'npm:example-plugin');
    expect(
        find.text(
            'The settings operation failed. Review the setting and try again.'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pi install checks its stable ID after losing the response',
      (tester) async {
    var writes = 0;
    Map<String, dynamic>? installed;
    final client = BridgeClient(httpClient: _Client((request) async {
      if (request.method == 'POST') {
        writes++;
        installed = {
          ..._pluginJson(),
          'id': jsonDecode(request.body)['id'],
        };
        throw http.ClientException('Response lost');
      }
      return http.Response(
        jsonEncode({
          'data': [
            if (request.url.path == '/v2/pi/plugins' && installed != null)
              installed,
          ],
        }),
        200,
      );
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: PiPluginsScreen(client: client),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    final source = find.widgetWithText(TextField, 'Source');
    await tester.enterText(source, 'npm:example-plugin');
    final install = find.widgetWithText(FilledButton, 'Install');
    await tester.tap(install);
    await tester.pumpAndSettle();
    expect(writes, 1);
    expect(installed?['id'], matches(r'^plugin-[a-f0-9]{12}$'));
    expect(source, findsOneWidget);
    await tester.tap(install);
    await tester.pumpAndSettle();
    expect(writes, 1);
    expect(source, findsNothing);
    expect(find.text('Formatter'), findsOneWidget);
  });

  test('infers plugin source kind from the source value', () {
    expect(inferPiPluginSourceKind('npm:@scope/plugin@1', false),
        PiPluginSourceKind.npm);
    expect(inferPiPluginSourceKind('https://example.test/plugin.js', false),
        PiPluginSourceKind.url);
    expect(inferPiPluginSourceKind('git@github.com:org/plugin.git', false),
        PiPluginSourceKind.git);
    expect(inferPiPluginSourceKind('/tmp/plugin', false),
        PiPluginSourceKind.local);
    expect(inferPiPluginSourceKind('', true), PiPluginSourceKind.upload);
  });

  test('lists Pi plugins from the v2 API', () async {
    final client = BridgeClient(httpClient: _Client((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/v2/pi/plugins');
      return http.Response(
          jsonEncode({
            'data': [_pluginJson()]
          }),
          200,
          headers: {'content-type': 'application/json'});
    }));
    final plugins = await client.getPiPlugins();
    expect(plugins.single.id, 'formatter');
    expect(plugins.single.projectIds, ['project-a']);
  });

  test('installs, updates, validates and removes a Pi plugin', () async {
    final requests = <http.Request>[];
    final client = BridgeClient(httpClient: _Client((request) async {
      requests.add(request);
      if (request.method == 'DELETE') return http.Response('', 204);
      return http.Response(
          jsonEncode({'data': _pluginJson()}),
          request.method == 'POST' && request.url.path == '/v2/pi/plugins'
              ? 201
              : 200,
          headers: {'content-type': 'application/json'});
    }));
    await client.installPiPlugin(
        source: const PiPluginSource(
            kind: PiPluginSourceKind.url, value: 'https://example.test/ext.js'),
        sha256: 'abc',
        projectIds: ['project-a']);
    await client
        .updatePiPlugin('formatter', enabled: false, config: {'level': 2});
    await client.validatePiPlugin('formatter');
    await client.removePiPlugin('formatter');
    expect(requests.map((r) => r.method), ['POST', 'PATCH', 'POST', 'DELETE']);
    expect(jsonDecode(requests[0].body)['source']['kind'], 'url');
    expect(jsonDecode(requests[1].body), {
      'enabled': false,
      'config': {'level': 2}
    });
  });
}

Map<String, dynamic> _pluginJson() => {
      'id': 'formatter',
      'name': 'Formatter',
      'version': '1.0.0',
      'source': {'kind': 'url', 'value': 'https://example.test/ext.js'},
      'entry_path': 'installed/formatter/ext.js',
      'sha256': 'abc',
      'enabled': true,
      'project_ids': ['project-a'],
      'config': {},
      'installed_at': '2026-08-20T00:00:00Z',
      'validation_error': null,
      'permissions': ['fs.read'],
    };

class _Client extends http.BaseClient {
  _Client(this.handler);
  final Future<http.Response> Function(http.Request) handler;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copied = http.Request(request.method, request.url)
      ..headers.addAll(request.headers);
    copied.bodyBytes = await request.finalize().toBytes();
    final response = await handler(copied);
    return http.StreamedResponse(
        Stream.value(response.bodyBytes), response.statusCode,
        headers: response.headers, request: request);
  }
}
