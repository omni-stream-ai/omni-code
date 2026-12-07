import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/widgets/workspace_assistant_context_card.dart';

void main() {
  for (final width in [390.0, 1280.0]) {
    testWidgets('query and target cards preserve exact selections at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var writes = 0;
      final client = BridgeClient(httpClient: MockClient((_) async {
        writes++;
        return http.Response('{}', 500);
      }));
      addTearDown(client.dispose);
      final selected = <List<String?>>[];
      final opened = <String>[];
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child: WorkspaceAssistantContextCard(
        client: client,
        data: {
          'projects': [
            {'id': 'p', 'name': 'Client', 'root_path': '/work/client'}
          ],
          'sessions': [
            {
              'session_id': 'exact-session',
              'project_id': 'p',
              'project_name': 'Client',
              'title': 'Draft recovery',
              'updated_at': '2026-12-01 09:20'
            }
          ],
          'settings': [
            {
              'key': 'bridge/version',
              'label': 'Bridge version',
              'scope': 'Bridge',
              'value': '1.0',
              'editable': false
            },
            {
              'key': 'app/theme_mode',
              'label': 'Theme',
              'scope': 'Device',
              'value': 'dark',
              'editable': true
            },
          ],
          'read_session': {
            'session_id': 'history',
            'project_id': 'p',
            'title': 'Earlier discussion'
          },
        },
        onChoose: (text, project, session) async {
          selected.add([project, session]);
        },
        onOpen: (project, session) async {
          opened.add('$project/$session');
        },
      )))));
      expect(writes, 0);
      expect(find.text('Read only'), findsOneWidget);
      await tester.tap(find.text('Client'));
      expect(selected.last, ['p', null]);
      await tester.tap(find.text('Draft recovery'));
      expect(selected.last, ['p', 'exact-session']);
      await tester.ensureVisible(find.text('Open conversation'));
      await tester.tap(find.text('Open conversation'));
      expect(opened, ['p/history']);
      expect(writes, 0);
      expect(tester.takeException(), isNull);
    });
  }
}
