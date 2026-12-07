import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/services/speech_input_service.dart';
import 'package:omni_code/src/services/tts_service.dart';
import 'package:omni_code/src/settings/app_settings.dart';
import 'package:omni_code/src/widgets/workspace_agent_composer.dart';
import 'package:omni_code/src/widgets/workspace_agent_panel.dart';

import 'workspace_agent_test.dart' as fixtures;

void main() {
  testWidgets(
      'workspace call keeps drafts and speaks only receipt and final dispatch result',
      (tester) async {
    final previous = appSettingsController.settings;
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(callModeResultsOnly: true),
    );
    addTearDown(() => appSettingsController.debugReplaceSettings(previous));
    final speech = _Speech();
    final tts = _Tts();
    final requests = <Map<String, dynamic>>[];
    final messages = <Map<String, dynamic>>[];
    var status = 'running';
    var reportPending = true;
    final client = BridgeClient(httpClient: MockClient((request) async {
      switch (request.url.path) {
        case '/workspace-agent/chat':
          requests.add(jsonDecode(request.body) as Map<String, dynamic>);
          messages.addAll([
            {
              'id': 'voice-user',
              'role': 'user',
              'content': requests.last['message'],
              'presentation': {'voice_transcript': true},
            },
            {
              'id': 'dispatch-start',
              'role': 'assistant',
              'dispatch_request_id': 'request-1',
              'content': 'I am checking the search behavior.',
            },
          ]);
          return fixtures.ok(messages);
        case '/workspace-agent':
          return fixtures.ok({
            ...fixtures.snapshot(chat: messages),
            if (messages.isNotEmpty) ...{
              'dispatch_tasks': [
                {
                  'id': 'task',
                  'request_id': 'request-1',
                  'session_id': 'execution',
                  'project_id': 'p',
                  'title': 'Fix search',
                  'status': status,
                },
              ],
              'dispatch_reports': [
                {'request_id': 'request-1', 'pending': reportPending},
              ],
            },
          });
        case '/settings':
        case '/workspace-agent/model':
        case '/workspace-agent/dispatch/settings':
          return fixtures.ok(<String, dynamic>{});
        default:
          return fixtures.ok([]);
      }
    }));
    final composer = WorkspaceAgentComposerController(client);
    composer.text.text = 'Unsent draft';
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: WorkspaceAgentChat(
          client: client,
          inline: true,
          composerController: composer,
          voiceSpeech: speech,
          voiceTts: tts,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('workspace-voice-call-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('call-mode-screen')), findsOneWidget);
    speech.emit('Fix the search issue');
    await tester.pumpAndSettle();
    expect(requests.single['voice_call'], isTrue);
    expect(requests.single['message'], 'Fix the search issue');
    expect(composer.text.text, 'Unsent draft');
    expect(find.text('Voice transcript'), findsOneWidget);
    expect(tts.spoken, ['Received.']);

    messages.add({
      'id': 'dispatch-return-partial',
      'role': 'assistant',
      'dispatch_request_id': 'request-1',
      'content': 'The first check finished.',
    });
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(tts.spoken, ['Received.']);

    status = 'awaiting_review';
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(tts.spoken, ['Received.']);

    reportPending = false;
    messages.add({
      'id': 'dispatch-return-final',
      'role': 'assistant',
      'dispatch_request_id': 'request-1',
      'content': 'The fix passed regression checks.\n\nSee `lib/search.dart`.',
    });
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(tts.spoken, ['Received.', 'The fix passed regression checks.']);

    await tester.tap(find.byKey(const Key('call-mode-close-button')));
    await tester.pumpAndSettle();
    speech.emit('A stale transcription');
    await tester.pump();
    expect(requests, hasLength(1));

    await tester.pumpWidget(const SizedBox());
    composer.dispose();
    client.dispose();
  });
}

class _Speech extends SpeechInputService {
  void Function(String, bool)? _result;

  @override
  bool get isListening => false;

  @override
  Future<bool> initialize({
    void Function(String)? onStatus,
    void Function(String, bool)? onError,
  }) async =>
      true;

  @override
  Future<void> startListening({
    required void Function(String, bool) onResult,
    String? localeId,
  }) async =>
      _result = onResult;

  @override
  Future<void> cancel() async {}

  void emit(String text) => _result?.call(text, true);
}

class _Tts extends TtsService {
  final spoken = <String>[];
  void Function()? _complete;

  @override
  Future<void> initialize({
    void Function()? onStart,
    void Function()? onComplete,
    void Function()? onCancel,
    void Function(String)? onError,
  }) async =>
      _complete = onComplete;

  @override
  Future<void> speak(String text) async {
    spoken.add(text);
    _complete?.call();
  }

  @override
  Future<void> stop({bool notifyCancel = true}) async {}
}
