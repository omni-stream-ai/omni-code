import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/widgets/workspace_assistant_session_action.dart';
import 'package:omni_code/src/widgets/workspace_assistant_settings_card.dart';
import 'package:omni_code/src/settings/app_settings.dart';
import 'workspace_assistant_settings_test.dart' show MemoryStore;

http.Response response(dynamic data) =>
    http.Response(jsonEncode({'data': data}), 200,
        headers: {'content-type': 'application/json'});

void main() {
  for (final cancelled in [true, false]) {
    testWidgets(
        'device writes reserve first and recover results (cancelled: $cancelled)',
        (tester) async {
      appSettingsController.debugReplaceStore(MemoryStore());
      appSettingsController.debugReplaceSettings(AppSettings.defaults());
      final journal = MemoryStore();
      var prepareCount = 0;
      var reports = 0;
      var enabled = false;
      var deviceWrites = 0;
      var failReport = true;
      final proposal = <String, dynamic>{
        'client_id': appSettingsController.settings.clientId,
        'cancelled': false,
        'changes': [
          {
            'key': 'external/speech/filter/enabled',
            'label': 'Voice filter',
            'scope': 'Bridge',
            'before': false,
            'value': true,
            'status': 'pending'
          }
        ]
      };
      final client = BridgeClient(httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/speaker-filter')) {
          if (request.method == 'PUT') {
            deviceWrites++;
            enabled = jsonDecode(request.body)['enabled'] as bool;
          }
          return response(
              {'enabled': enabled, 'speaker_id': null, 'threshold': 0.5});
        }
        if (!request.url.path.endsWith('/settings')) return response({});
        final body = jsonDecode(request.body) as Map;
        if (body['prepare'] == true) {
          prepareCount++;
          if (prepareCount == 1) expect(enabled, false);
          return response({
            ...proposal,
            'cancelled': cancelled,
            'execution_id': cancelled ? null : body['execution_id']
          });
        }
        reports++;
        expect(enabled, true);
        expect(
            body['local_results']['external/speech/filter/enabled'], 'applied');
        if (failReport) {
          failReport = false;
          return http.Response('offline', 503);
        }
        return response({
          ...proposal,
          'changes': [
            {
              ...(proposal['changes'] as List).single as Map,
              'status': 'applied'
            }
          ]
        });
      }));
      addTearDown(client.dispose);
      Future<void> show() async {
        await tester.pumpWidget(MaterialApp(
            home: Scaffold(
                body: WorkspaceAssistantSettingsCard(
                    client: client,
                    messageId: 'local-confirmation',
                    proposal: proposal,
                    resultStore: journal,
                    onRefresh: () async {}))));
        await tester.pumpAndSettle();
      }

      await show();
      await tester.tap(find.text('Confirm changes'));
      await tester.pumpAndSettle();
      for (var i = 0;
          i < 80 && find.text('Saving…').evaluate().isNotEmpty;
          i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      if (cancelled) {
        expect(enabled, false);
        expect(deviceWrites, 0);
        expect(reports, 0);
      } else {
        expect(find.textContaining('Actual write results'), findsOneWidget,
            reason:
                'reports=$reports prepares=$prepareCount journal=${journal.data} text=${tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).toList()}');
        expect(
            jsonDecode(journal.data!)['results']
                ['external/speech/filter/enabled'],
            'applied');
        // Destroy the card: result recovery must survive a page refresh.
        await tester.pumpWidget(const SizedBox());
        await show();
        await tester.tap(find.text('Confirm changes'));
        await tester.pumpAndSettle();
        for (var i = 0;
            i < 80 && find.text('Saving…').evaluate().isNotEmpty;
            i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(reports, 2);
        expect(deviceWrites, 1);
        expect(jsonDecode(journal.data!), isEmpty);
        expect(find.textContaining('✓ Updated'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
  for (final width in [390.0, 1280.0]) {
    testWidgets('settings confirmation and results fit width $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var writes = 0;
      var queries = 0;
      final proposal = <String, dynamic>{
        'cancelled': false,
        'changes': [
          {
            'key': 'bridge/ai_approval/enabled',
            'label': 'Automatic approval',
            'scope': 'Current Bridge',
            'before': false,
            'value': true,
            'status': 'pending',
            'error': null
          },
        ]
      };
      final client = BridgeClient(httpClient: MockClient((request) async {
        writes++;
        expect(jsonDecode(request.body)['confirm'], true);
        expect(request.url.path, endsWith('/settings'));
        return response({
          ...proposal,
          'changes': [
            {
              ...(proposal['changes'] as List).single as Map,
              'status': 'applied'
            },
          ]
        });
      }));
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
        child: WorkspaceAssistantSettingsCard(
            client: client,
            messageId: 'proposal',
            onViewSettings: () async {
              queries++;
            },
            proposal: proposal,
            onRefresh: () async {}),
      ))));
      expect(writes, 0);
      expect(tester.widget<Text>(find.text('Off')).style?.decoration, isNull);
      await tester.tap(find.text('Confirm changes'));
      await tester.pumpAndSettle();
      expect(writes, 1);
      expect(find.textContaining('✓ Updated'), findsOneWidget);
      expect(tester.widget<Text>(find.text('Off')).style?.decoration,
          TextDecoration.lineThrough);
      expect(find.text('Confirm changes'), findsNothing);
      await tester.tap(find.text('View current settings'));
      await tester.pumpAndSettle();
      expect(queries, 1);
      expect(writes, 1,
          reason: 'Viewing the result must not repeat the write.');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('cancelling a session action never confirms the operation',
      (tester) async {
    var requests = 0;
    final proposal = <String, dynamic>{
      'action': 'archive',
      'project_id': 'project',
      'project_name': 'Client',
      'before': 'Draft recovery',
      'status': 'pending'
    };
    final client = BridgeClient(httpClient: MockClient((request) async {
      requests++;
      expect(jsonDecode(request.body)['confirm'], false);
      return response({...proposal, 'status': 'cancelled'});
    }));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: WorkspaceAssistantSessionAction(
      client: client,
      messageId: 'proposal',
      proposal: proposal,
      onRefresh: () async {},
    ))));
    expect(requests, 0);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(requests, 1);
    expect(find.text('Cancelled without changes'), findsOneWidget);
    expect(find.byKey(const Key('assistant-confirm-session-action')),
        findsNothing);
  });
}
