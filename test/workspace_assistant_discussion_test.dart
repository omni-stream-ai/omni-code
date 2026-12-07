import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/widgets/workspace_assistant_discussion.dart';

Map<String, dynamic> discussion(int count, {bool incomplete = false}) => {
      'project_id': 'project',
      'instruction': 'Restore offline drafts',
      'project_name': 'Client',
      'search_incomplete': incomplete,
      'related_sessions': List.generate(
          count,
          (index) => <String, dynamic>{
                'session_id': 'session-$index',
                'title': 'History $index',
                'reason':
                    'Compared the offline cache and recovery strategy $index',
              }),
    };

void main() {
  for (final width in [390.0, 1280.0]) {
    testWidgets('related cards expand and navigate at width $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = BridgeClient(
          httpClient: MockClient((_) async => http.Response('{}', 500)));
      final opened = <String>[];
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
        child: WorkspaceAssistantDiscussion(
            client: client,
            messageId: 'reply',
            discussion: discussion(4),
            onOpenSession: (project, session) async {
              opened.add('$project/$session');
            }),
      ))));
      expect(find.text('History 2'), findsOneWidget);
      expect(find.text('History 3'), findsNothing);
      expect(find.textContaining('strategy 0'), findsOneWidget);
      await tester.tap(find.byKey(const Key('assistant-related-view-more')));
      await tester.pump();
      expect(find.text('History 3'), findsOneWidget);
      await tester.tap(find.text('History 3'));
      expect(opened, ['project/session-3']);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'create is explicit, prevents duplicate clicks and preserves failed request',
      (tester) async {
    final pending = Completer<http.Response>();
    var creates = 0;
    final client = BridgeClient(httpClient: MockClient((request) {
      creates++;
      expect(request.url.path, endsWith('/chat/reply/create-session'));
      expect(request.url.queryParameters['project_id'], 'project');
      return pending.future;
    }));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: WorkspaceAssistantDiscussion(
      client: client,
      messageId: 'reply',
      discussion: discussion(0),
      onOpenSession: (project, session) async =>
          fail('A rejected request must not navigate'),
    ))));
    expect(creates, 0);
    expect(find.text('No related conversations found'), findsOneWidget);
    final button =
        find.byKey(const Key('assistant-create-requirement-session'));
    await tester.tap(button);
    await tester.pump();
    await tester.tap(button);
    expect(creates, 1);
    pending.complete(http.Response(jsonEncode({'error': 'unavailable'}), 503,
        headers: {'content-type': 'application/json'}));
    await tester.pumpAndSettle();
    expect(find.textContaining('Your request is preserved'), findsOneWidget);
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
  });

  testWidgets('incomplete search is not presented as no history',
      (tester) async {
    final client = BridgeClient(
        httpClient: MockClient((_) async => http.Response('{}', 500)));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: WorkspaceAssistantDiscussion(
      client: client,
      messageId: 'reply',
      discussion: discussion(0, incomplete: true),
      onOpenSession: (project, session) async {},
    ))));
    expect(find.textContaining('could not be fully checked'), findsOneWidget);
    expect(find.text('No related conversations found'), findsNothing);
    expect(find.byKey(const Key('assistant-create-requirement-session')),
        findsOneWidget);
  });

  testWidgets('archived card restores without creating execution work',
      (tester) async {
    final methods = <String>[];
    var refreshed = false;
    final client = BridgeClient(httpClient: MockClient((request) async {
      methods.add('${request.method} ${request.url.path}');
      final data = request.url.path.endsWith('/session-actions')
          ? {'id': 'restore-proposal'}
          : request.url.path.endsWith('/session-action')
              ? {'status': 'applied'}
              : [];
      return http.Response(jsonEncode({'data': data}), 200,
          headers: {'content-type': 'application/json'});
    }));
    final data = discussion(1)..['instruction'] = '';
    ((data['related_sessions'] as List).single as Map)['archived'] = true;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: WorkspaceAssistantDiscussion(
      client: client,
      messageId: 'reply',
      discussion: data,
      onOpenSession: (project, session) async {},
      onRefresh: () async {
        refreshed = true;
      },
    ))));
    expect(find.byKey(const Key('assistant-create-requirement-session')),
        findsNothing);
    await tester.tap(find.text('Restore to conversation list'));
    await tester.pumpAndSettle();
    expect(methods, [
      'POST /workspace-agent/session-actions',
      'POST /workspace-agent/chat/restore-proposal/session-action',
      'GET /v2/sessions'
    ]);
    expect(refreshed, true);
    expect(tester.takeException(), isNull);
  });
}
