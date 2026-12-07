import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/models.dart';

void main() {
  test('archived sessions stay out of all caches when runtime events arrive',
      () async {
    final session = <String, dynamic>{
      'id': 'archived',
      'project_id': 'project',
      'title': 'Draft recovery',
      'agent': 'pi',
      'brief_reply_mode': false,
      'status': 'idle',
      'updated_at': '2026-11-30T10:00:00Z',
      'unread_count': 0
    };
    var hidden = true;
    final client = BridgeClient(
        httpClient: MockClient((request) async => http.Response(
            jsonEncode({
              'data': hidden ? [] : [session],
              'hidden_session_ids': hidden ? ['archived'] : []
            }),
            200,
            headers: {'content-type': 'application/json'})));
    addTearDown(client.dispose);
    final summary = SessionSummary.fromJson(session);
    client.debugSeedSessions([summary]);
    expect(client.peekProjectSessions('project'), hasLength(1));
    await client.listSessions(forceRefresh: true);
    client.syncSessionSummary(summary, authoritative: true);
    expect(client.peekSessions(), isEmpty);
    expect(client.peekProjectSessions('project'), isEmpty);
    hidden = false;
    await client.listSessions(forceRefresh: true);
    expect(client.peekSessions()!.single.id, 'archived');
    expect(client.peekProjectSessions('project')!.single.id, 'archived');
  });
}
