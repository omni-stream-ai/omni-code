import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/services/workspace_assistant_settings.dart';

void main() {
  test('MCP writes use revision checks and never expose credentials in catalog',
      () async {
    var config = <String, dynamic>{
      'enabled': true,
      'command': 'server',
      'env': {'TOKEN': 'private-value'}
    };
    var writes = 0;
    final client = BridgeClient(httpClient: MockClient((request) async {
      dynamic data = {'models': [], 'voices': {}};
      if (request.url.path == '/v2/codex/profiles') data = [];
      if (request.url.path == '/v2/mcp/config') {
        data = {
          'servers': {'test': config},
          'revision': 'r$writes'
        };
      }
      if (request.url.path == '/v2/mcp/servers/test') {
        final body = jsonDecode(request.body) as Map;
        expect(body['expected_revision'], 'r$writes');
        config = Map<String, dynamic>.from(body['config'] as Map);
        writes++;
        data = {};
      }
      return http.Response(jsonEncode({'data': data}), 200,
          headers: {'content-type': 'application/json'});
    }));
    addTearDown(client.dispose);
    final catalog =
        await WorkspaceAssistantSettings.context(client, includeRemote: true);
    expect(jsonEncode(catalog), isNot(contains('private-value')));
    final secret = catalog.singleWhere(
        (item) => '${item['key']}'.contains('secret_%2Fenv%2FTOKEN'));
    final command =
        catalog.singleWhere((item) => '${item['key']}'.endsWith('/%2Fcommand'));
    expect(command['value'], 'server');
    final result = await WorkspaceAssistantSettings.applyLocal([
      {
        'key': secret['key'],
        'before_revision': secret['revision'],
        'status': 'pending'
      }
    ], secretValues: {
      secret['key'] as String: 'new-private'
    }, client: client);
    expect(result[secret['key']], 'applied');
    expect(config['command'], 'server');
    expect((config['env'] as Map)['TOKEN'], 'new-private');
    expect(writes, 1);
    final stale = await WorkspaceAssistantSettings.applyLocal([
      {
        'key': secret['key'],
        'before_revision': secret['revision'],
        'status': 'pending'
      }
    ], secretValues: {
      secret['key'] as String: '{}'
    }, client: client);
    expect(stale[secret['key']], 'conflict');
    expect(writes, 1);
  });
  test('speech settings use existing endpoint and reject stale current values',
      () async {
    var filter = <String, dynamic>{
      'enabled': false,
      'speaker_id': null,
      'threshold': 0.5
    };
    var updates = 0;
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.url.path.endsWith('/speaker-filter')) {
        if (request.method == 'PUT') {
          updates++;
          filter = Map<String, dynamic>.from(jsonDecode(request.body) as Map);
        }
        return http.Response(jsonEncode({'data': filter}), 200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response(
          jsonEncode({
            'data': {'models': [], 'voices': {}}
          }),
          200,
          headers: {'content-type': 'application/json'});
    }));
    addTearDown(client.dispose);
    const key = 'external/speech/filter/enabled';
    final context =
        await WorkspaceAssistantSettings.context(client, includeRemote: true);
    expect(context.singleWhere((item) => item['key'] == key)['value'], false);
    expect(updates, 0);
    final result = await WorkspaceAssistantSettings.applyLocal([
      {'key': key, 'before': false, 'value': true, 'status': 'pending'},
    ], client: client);
    expect(result[key], 'applied');
    expect(updates, 1);
    expect(filter['enabled'], true);
    final conflict = await WorkspaceAssistantSettings.applyLocal([
      {'key': key, 'before': false, 'value': false, 'status': 'pending'},
    ], client: client);
    expect(conflict[key], 'conflict');
    expect(updates, 1);
  });
}
