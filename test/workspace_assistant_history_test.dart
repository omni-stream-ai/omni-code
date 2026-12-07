import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/widgets/session_file_preview.dart';
import 'package:omni_code/src/widgets/workspace_assistant_history_dialog.dart';

void main() {
  testWidgets(
      'read-only history only reads messages and paginates earlier records',
      (tester) async {
    final reads = <String?>[];
    final client = BridgeClient(httpClient: MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, endsWith('/session/messages'));
      final before = request.url.queryParameters['before_id'];
      reads.add(before);
      return http.Response(
          jsonEncode({
            'data': {
              'messages': [
                {
                  'id': before == null ? 'recent' : 'earlier',
                  'session_id': 'session',
                  'role': 'user',
                  'content':
                      before == null ? 'Recent request' : 'Earlier context',
                  'created_at': '2026-11-30T09:00:00Z'
                }
              ],
              'has_more': before == null,
              'next_cursor': before == null ? 'recent' : null,
            }
          }),
          200,
          headers: {'content-type': 'application/json'});
    }));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: WorkspaceAssistantHistoryDialog(
      client: client,
      sessionId: 'session',
      title: 'Draft recovery',
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Recent request'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Load earlier messages'));
    await tester.pumpAndSettle();
    expect(find.text('Earlier context'), findsOneWidget);
    expect(find.text('Recent request'), findsOneWidget);
    expect(reads, [null, 'recent']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('read-only history opens a file citation', (tester) async {
    const path = '/tmp/missing-citation/history.pdf';
    final reads = <Uri>[];
    final client = BridgeClient(httpClient: MockClient((request) async {
      expect(request.method, 'GET');
      reads.add(request.url);
      final data = request.url.path == '/files/info'
          ? {'name': 'history.pdf', 'size': 4}
          : {
              'messages': [
                {
                  'id': 'reply',
                  'session_id': 'session',
                  'role': 'assistant',
                  'content':
                      ':codex-file-citation{path="$path" purpose="output"}',
                  'created_at': '2026-11-30T09:00:00Z',
                },
              ],
            };
      return http.Response(jsonEncode({'data': data}), 200);
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: WorkspaceAssistantHistoryDialog(
          client: client,
          sessionId: 'session',
          title: 'Review drawing',
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('history.pdf'));
      for (var i = 0; i < 8 && reads.length < 2; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
    });
    await tester.pumpAndSettle();
    expect(find.byType(SessionFilePreview), findsOneWidget);
    expect(reads.map((uri) => uri.path),
        ['/v2/sessions/session/messages', '/files/info']);
    expect(reads.last.queryParameters, {'path': path});
    await tester.pumpWidget(const SizedBox());
  });
}
