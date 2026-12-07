import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/services/speech_input_service.dart';
import 'package:omni_code/src/widgets/workspace_agent_composer.dart';

class FakeSpeech extends SpeechInputService {
  void Function(String words, bool finalResult)? result;
  @override
  Future<bool> initialize(
          {void Function(String status)? onStatus,
          void Function(String error, bool permanent)? onError}) async =>
      true;
  @override
  Future<void> startListening(
      {required void Function(String words, bool isFinal) onResult,
      String? localeId}) async {
    result = onResult;
  }

  @override
  Future<void> cancel() async {}
  @override
  Future<void> stopListening() async {}
}

void main() {
  for (final width in [390.0, 1280.0]) {
    testWidgets('same microphone and send states at width $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = BridgeClient(httpClient: MockClient((request) async {
        final data = request.url.path.endsWith('/model')
            ? {'selection': null}
            : request.url.path.endsWith('/dispatch/settings')
                ? {'agent': 'pi', 'approval_mode': 'smart'}
                : [];
        return http.Response(jsonEncode({'data': data}), 200,
            headers: {'content-type': 'application/json'});
      }));
      final draft = WorkspaceAgentComposerController(client);
      final speech = FakeSpeech();
      var sends = 0;
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: WorkspaceAgentComposer(
        controller: draft,
        onSend: () => sends++,
        speech: speech,
        home: true,
        prominent: width > 600,
        mobileHome: width < 600,
      ))));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.mic_none_rounded), findsOneWidget);
      expect(find.byIcon(Icons.send_rounded), findsNothing);
      expect(find.byIcon(Icons.attach_file_rounded), findsOneWidget);
      await tester.enterText(find.byKey(const Key('home-assistant-input')),
          'Review the offline draft');
      await tester.pump();
      expect(find.byIcon(Icons.send_rounded), findsOneWidget);
      expect(find.byIcon(Icons.mic_none_rounded), findsNothing);
      await tester.tap(find.byKey(const Key('home-assistant-send')));
      expect(sends, 1);
      draft.text.clear();
      await tester.pump();
      await tester.tap(find.byKey(const Key('home-assistant-dictate')));
      await tester.pumpAndSettle();
      speech.result!('Dictated request', true);
      await tester.pump();
      expect(draft.text.text, 'Dictated request');
      expect(find.byIcon(Icons.send_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      draft.dispose();
      client.dispose();
    });
  }
}
