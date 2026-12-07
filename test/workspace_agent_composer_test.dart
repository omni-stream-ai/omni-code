import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/services/composer_attachments.dart';
import 'package:omni_code/src/widgets/composer_settings_dropdown.dart';
import 'package:omni_code/src/widgets/message_bubble.dart';
import 'package:omni_code/src/widgets/workspace_agent_composer.dart';
import 'package:omni_code/src/widgets/workspace_agent_panel.dart';

http.Response ok(dynamic data) => http.Response(jsonEncode({'data': data}), 200,
    headers: {'content-type': 'application/json'});
Map<String, dynamic> snapshot({List<dynamic> chat = const []}) => {
      'scope': {
        'include_other_sessions': true,
        'recent_days': 5,
        'max_sessions': 15
      },
      'tasks': [],
      'selected_sessions': 0,
      'cached_sessions': 0,
      'running': false,
      'errors': {},
      'chat': chat,
    };

void main() {
  testWidgets(
      'assistant mode stays with its conversation and shows returned work',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final modes = <String, String>{};
    final messages = <Map<String, dynamic>>[];
    final tasks = <Map<String, dynamic>>[];
    late final String origin;
    final client = BridgeClient(httpClient: MockClient((request) async {
      final id = request.headers['x-omni-code-conversation-id'];
      switch (request.url.path) {
        case '/settings':
          return ok({'model_providers': []});
        case '/workspace-agent/model':
          return ok({'selection': null});
        case '/workspace-agent/mode':
          expect(request.method, 'PUT');
          expect(id, origin);
          modes[id!] = jsonDecode(request.body)['assistant_mode'] as String;
          if (modes[id] == 'discuss') {
            return http.Response('Mode was saved but the response was lost', 503);
          }
          return ok({'assistant_mode': modes[id]});
        case '/workspace-agent/dispatch/settings':
          return ok({'assistant_mode': modes[id] ?? 'discuss'});
        case '/workspace-agent':
          return ok({
            ...snapshot(chat: id == origin ? messages : []),
            'dispatch_tasks': tasks,
          });
        default:
          return ok([]);
      }
    }));
    origin = client.workspaceConversationId;
    await tester.pumpWidget(MaterialApp(
      home: WorkspaceAgentChat(client: client, fullPage: true),
    ));
    await tester.pumpAndSettle();
    final mode = find.byKey(const Key('assistant-mode-button'));
    String? currentMode() => tester
        .widget<PopupMenuButton<WorkspaceAssistantMode>>(mode)
        .initialValue
        ?.value;
    expect(currentMode(), 'discuss');
    await tester.tap(mode);
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const Key('assistant-mode-option-auto_dispatch')));
    await tester.pumpAndSettle();
    expect(currentMode(), 'auto_dispatch');
    client.startWorkspaceConversation();
    await tester.pumpAndSettle();
    expect(currentMode(), 'discuss');
    client.openWorkspaceConversation(origin);
    await tester.pumpAndSettle();
    expect(currentMode(), 'auto_dispatch');

    messages.addAll([
      {
        'id': 'user',
        'role': 'user',
        'content': 'Implement CSV export',
        'dispatch_request_id': 'export',
      },
      {
        'id': 'queued',
        'role': 'assistant',
        'content': 'Work queued.',
        'dispatch_request_id': 'export',
      },
    ]);
    tasks.add({
      'id': 'task',
      'request_id': 'export',
      'title': 'Export to CSV',
      'status': 'running',
      'agent': 'pi',
      'project_id': 'project',
      'session_id': 'execution',
    });
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('conversation-progress-export')),
        findsOneWidget);
    expect(find.text('Export to CSV'), findsOneWidget);
    await tester.tap(mode);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assistant-mode-option-discuss')));
    await tester.pumpAndSettle();
    expect(currentMode(), 'discuss');

    tasks.single['status'] = 'awaiting_review';
    messages.add({
      'id': 'dispatch-return-export-result',
      'role': 'assistant',
      'content': 'CSV export is ready and verified.',
      'dispatch_request_id': 'export',
    });
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('CSV export is ready and verified.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    client.dispose();
  });

  testWidgets('pasted image can be sent alone and opened from the user bubble',
      (tester) async {
    final png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJ'
        'AAAADUlEQVQImWP4z8AAAAMBAQAY3Y2xAAAAAElFTkSuQmCC');
    final directory = Directory.systemTemp.createTempSync('workspace-image-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/screenshot.png')
      ..writeAsBytesSync(png);
    const uploadId = 'uploaded-screenshot.png';
    final chat = <Map<String, dynamic>>[];
    var uploads = 0;
    var reads = 0;
    final client = BridgeClient(httpClient: MockClient((request) async {
      switch (request.url.path) {
        case '/uploads':
          uploads++;
          return ok({
            'id': uploadId,
            'file_name': 'screenshot.png',
            'content_type': 'image/png',
            'url': '/uploads/$uploadId',
          });
        case '/uploads/$uploadId':
          reads++;
          return http.Response.bytes(png, 200,
              headers: {'content-type': 'image/png'});
      }
      if (request.url.path.endsWith('/chat') && request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['message'], isEmpty);
        final attachment = (body['attachments'] as List).single as Map;
        expect(attachment['id'], uploadId);
        expect(attachment['kind'], 'image');
        chat.addAll([
          {'id': 'user', 'role': 'user', 'attachments': body['attachments']},
          {'id': 'reply', 'role': 'assistant', 'content': 'Image received.'},
        ]);
        return ok(chat);
      }
      return ok(snapshot(chat: chat));
    }));
    final draft = WorkspaceAgentComposerController(client);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: WorkspaceAgentComposer(
                controller: draft,
                onSend: () {},
                readClipboardAttachments: () async => [
                      ComposerAttachment.local(file.path),
                    ]))));
    await tester.pumpAndSettle();
    await tester.showKeyboard(find.byKey(const Key('agent-chat-input')));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(draft.paths, [file.path]);
    expect(find.byKey(const Key('agent-chat-pending-image-strip')),
        findsOneWidget);

    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: WorkspaceAgentChat(
                client: client, composerController: draft))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('agent-chat-send')));
    for (var i = 0; i < 100 && reads == 0; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(uploads, 1);
    expect(reads, 1);
    expect(draft.paths, isEmpty);
    expect(find.byType(AssistantMessageBubble), findsOneWidget);
    final thumbnail =
        find.byKey(const ValueKey('user-image-card-user-$uploadId'));
    expect(
        find.ancestor(of: thumbnail, matching: find.byType(UserMessageBubble)),
        findsOneWidget);
    await tester.tap(thumbnail);
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(reads, 1);
    await tester.pumpWidget(const SizedBox());
    draft.dispose();
    client.dispose();
  });

  testWidgets('assistant clears the draft and shows the latest message on send',
      (tester) async {
    final sent = <String>[];
    final history = List.generate(
      64,
      (index) => <String, dynamic>{
        'id': 'history-$index',
        'role': index.isEven ? 'assistant' : 'user',
        'content':
            List.filled(index % 5 + 1, 'History message $index').join('\n\n'),
      },
    );
    late Completer<http.Response> reply;
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.url.path.endsWith('/chat') && request.method == 'POST') {
        sent.add(jsonDecode(request.body)['message'] as String);
        return reply.future;
      }
      return ok(snapshot(chat: history));
    }));
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: WorkspaceAgentChat(client: client))));
    await tester.pumpAndSettle();

    final input = find.byKey(const Key('agent-chat-input'));
    final focus = tester.widget<TextField>(input).focusNode!;
    final send = find.byKey(const Key('agent-chat-send'));
    final scroll = tester
        .widget<ListView>(find.byKey(const Key('agent-chat-messages')))
        .controller!;
    await tester.showKeyboard(input);
    final submit = <Future<void> Function()>[
      () async {
        final click = await tester.startGesture(tester.getCenter(send),
            kind: PointerDeviceKind.mouse);
        await tester.pump();
        expect(focus.hasPrimaryFocus, isTrue);
        await click.up();
      },
      () => tester.sendKeyEvent(LogicalKeyboardKey.enter),
      () => tester.testTextInput.receiveAction(TextInputAction.send),
    ];
    for (final (index, sendMessage) in submit.indexed) {
      reply = Completer<http.Response>();
      final message = 'Message ${index + 1}';
      tester.testTextInput.enterText(message);
      await tester.pump();
      scroll.jumpTo(0);
      await tester.pump();
      expect(scroll.position.extentAfter, greaterThan(800));
      await sendMessage();
      await tester.pump();
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(sent, hasLength(index + 1));
      expect(sent.last, message);
      expect(focus.hasPrimaryFocus, isTrue);
      expect(tester.widget<TextField>(input).readOnly, isTrue);
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);
      expect(scroll.position.extentAfter, lessThan(1));
      expect(find.text(message).hitTestable(), findsOneWidget);

      history.addAll([
        {'id': 'user-$index', 'role': 'user', 'content': message},
        {'id': 'reply-$index', 'role': 'assistant', 'content': 'Reply $index'},
      ]);
      reply.complete(ok(history));
      await tester.pumpAndSettle();
      expect(focus.hasPrimaryFocus, isTrue);
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);
      expect(scroll.position.extentAfter, lessThan(1));
      expect(find.text('Reply $index').hitTestable(), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox());
    client.dispose();
  });

  for (final inline in [false, true]) {
    testWidgets(
        'stop restores the draft and retires the request (inline: $inline)',
        (tester) async {
      final original = Completer<http.Response>();
      final cancellation = Completer<http.Response>();
      final sent = <String>[];
      final cancelled = <String>[];
      late final String clientConversationId;
      final client = BridgeClient(httpClient: MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/cancel')) {
          expect(request.method, 'POST');
          expect(request.url.pathSegments.first, 'workspace-agent');
          expect(request.url.pathSegments[1], 'chat');
          expect(request.headers['x-omni-code-conversation-id'],
              clientConversationId);
          cancelled.add(request.url.pathSegments[2]);
          if (!inline && cancelled.length == 1) {
            return http.Response('Temporary stop failure', 500);
          }
          return cancellation.future;
        }
        if (path.endsWith('/chat') && request.method == 'POST') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['message'], 'Check the export');
          sent.add(body['request_id'] as String);
          if (sent.length == 1) return original.future;
          return ok([
            {'id': 'user', 'role': 'user', 'content': 'Check the export'},
            {'id': 'reply', 'role': 'assistant', 'content': 'Export checked.'},
          ]);
        }
        return ok(snapshot());
      }));
      clientConversationId = client.workspaceConversationId;
      final chat =
          WorkspaceAgentChat(client: client, inline: inline, fullPage: !inline);
      await tester.pumpWidget(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: inline
              ? Scaffold(body: SingleChildScrollView(child: chat))
              : chat));
      await tester.pumpAndSettle();
      final prefix = inline ? 'home-assistant' : 'agent-chat';
      final input = find.byKey(Key('$prefix-input'));
      final send = find.byKey(Key('$prefix-send'));
      final stop = find.byKey(Key('$prefix-stop-reply'));
      expect(stop, findsNothing);

      await tester.enterText(input, 'Check the export');
      await tester.pump();
      await tester.tap(send);
      await tester.pump();
      expect(sent, hasLength(1));
      expect(stop, findsOneWidget);
      expect(send, findsNothing);
      await tester.tap(stop);
      await tester.pump();
      expect(cancelled, [sent.single]);
      if (!inline) {
        expect(find.textContaining('Temporary stop failure'), findsOneWidget);
        expect(tester.widget<TextField>(input).readOnly, isTrue);
        expect(tester.widget<IconButton>(stop).onPressed, isNotNull);
        await tester.tap(stop);
        await tester.pump();
        expect(cancelled, [sent.single, sent.single]);
      }
      expect(tester.widget<IconButton>(stop).onPressed, isNull);

      if (inline) {
        original.complete(ok({'cancelled': true}));
      } else {
        cancellation.complete(ok({'cancelled': true}));
      }
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(input);
      expect(field.readOnly, isFalse);
      expect(field.focusNode!.hasPrimaryFocus, isTrue);
      expect(field.controller!.text, 'Check the export');
      expect(stop, findsNothing);
      expect(find.text('Stopped this reply'), findsOneWidget);

      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(sent, hasLength(2));
      expect(sent.last, isNot(sent.first));
      if (inline) {
        cancellation.complete(ok({'cancelled': true}));
      } else {
        original.complete(ok([
          {'id': 'late', 'role': 'assistant', 'content': 'Late answer.'},
        ]));
      }
      await tester.pumpAndSettle();
      expect(find.text('Export checked.'), findsOneWidget);
      expect(find.text('Late answer.'), findsNothing);
      expect(field.controller!.text, isEmpty);
      await tester.pumpWidget(const SizedBox());
      client.dispose();
    });
  }

  testWidgets(
      'model picker saves provider and model and restores them on reopen',
      (tester) async {
    Map<String, dynamic>? saved;
    final client = BridgeClient(httpClient: MockClient((r) async {
      if (r.url.path == '/settings') {
        return ok({
          'model_providers': [
            {
              'id': 'service',
              'name': 'My provider',
              'enabled': true,
              'base_url': 'https://model.test/v1',
              'format': 'codex'
            },
            {
              'id': 'disabled',
              'name': 'Disabled provider',
              'enabled': false,
              'base_url': 'https://unused.test/v1'
            },
          ]
        });
      }
      if (r.url.path == '/v1/models') {
        return ok([
          {'id': 'model-one'},
          {'id': 'model-two'}
        ]);
      }
      if (r.url.path.endsWith('/workspace-agent/model')) {
        if (r.method == 'PUT') {
          saved = jsonDecode(r.body)['selection'] as Map<String, dynamic>?;
        }
        return ok({'selection': saved});
      }
      return ok(snapshot());
    }));
    final first = WorkspaceAgentComposerController(client);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: WorkspaceAgentChat(
                client: client, composerController: first))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('agent-chat-model')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('agent-provider-settings-button')));
    await tester.pumpAndSettle();
    expect(find.text('Disabled provider'), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.byKey(const Key('agent-provider-option-service')));
    await tester.pumpAndSettle();
    expect(saved, isNull);
    await tester.tap(find.text('model-two'));
    await tester.pump();
    expect(saved, {'provider_id': 'service', 'model': 'model-two'});
    expect(find.textContaining('My provider • model-two'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    first.dispose();
    final reopened = WorkspaceAgentComposerController(client);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: WorkspaceAgentChat(
                client: client, composerController: reopened))));
    await tester.pumpAndSettle();
    expect(find.textContaining('My provider • model-two'), findsOneWidget);
    await tester.tap(find.byKey(const Key('agent-chat-model')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('agent-provider-settings-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('agent-provider-option-auto')));
    await tester.pumpAndSettle();
    expect(saved, isNull);
    expect(find.text('Automatic model'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    reopened.dispose();
    client.dispose();
  });

  for (final width in [360.0, 1100.0]) {
    testWidgets(
        'home dropdown includes task agents, providers and models at width $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Map<String, dynamic>? saved = {
        'provider_id': 'first',
        'model': 'previous-model'
      };
      var writes = 0;
      var taskAgent = 'pi';
      var agentWrites = 0;
      var failAgentSave = false;
      final client = BridgeClient(httpClient: MockClient((r) async {
        if (r.url.path.endsWith('/dispatch/settings')) {
          if (r.method == 'PUT') {
            if (failAgentSave) {
              return http.Response('Cannot save task agent', 500);
            }
            taskAgent = jsonDecode(r.body)['agent'] as String;
            agentWrites++;
          }
          return ok({'agent': taskAgent});
        }
        if (r.url.path == '/settings') {
          return ok({
            'model_providers': [
              {
                'id': 'first',
                'name': 'First service',
                'enabled': true,
                'base_url': 'https://first.test/v1',
                'model': 'default-model'
              },
              {
                'id': 'second',
                'name': 'Second service',
                'enabled': true,
                'base_url': 'https://second.test/v1'
              },
            ]
          });
        }
        if (r.url.path.endsWith('/workspace-agent/model')) {
          if (r.method == 'PUT') {
            saved = jsonDecode(r.body)['selection'] as Map<String, dynamic>?;
            writes++;
          }
          return ok({'selection': saved});
        }
        if (r.url.path == '/v1/models') {
          return http.Response('Catalog unavailable', 503);
        }
        return ok(
            r.url.path.endsWith('/analyze') ? {'running': false} : snapshot());
      }));
      Widget home() => MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child:
                      WorkspaceAgentPanel(client: client, homeSurface: true))));
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      expect(find.textContaining('Run: '), findsNothing);
      Future<void> chooseSecondService() async {
        await tester.tap(find.byKey(const Key('home-assistant-model')));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byKey(const Key('agent-model-settings-button')),
            findsOneWidget);
        expect(find.byKey(const Key('agent-dispatch-settings-button')),
            findsOneWidget);
        await tester
            .tap(find.byKey(const Key('agent-provider-settings-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('agent-provider-option-second')));
        await tester.pumpAndSettle();
      }

      await chooseSecondService();
      expect(writes, 0);
      expect(saved!['provider_id'], 'first');
      // Dismissing a partially chosen service does not change the saved route.
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.textContaining('First service • previous-model'),
          findsOneWidget);
      await chooseSecondService();
      await tester.enterText(
          find.byKey(const Key('agent-model-custom-input')), 'manual-model');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(writes, 1);
      expect(saved, {'provider_id': 'second', 'model': 'manual-model'});
      expect(
          find.textContaining('Second service • manual-model'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      expect(
          find.textContaining('Second service • manual-model'), findsOneWidget);
      Future<void> openAgentMenu(String trigger) async {
        await tester.tap(find.byKey(Key(trigger)));
        await tester.pumpAndSettle();
        await tester
            .tap(find.byKey(const Key('agent-dispatch-settings-button')));
        await tester.pumpAndSettle();
      }

      bool selectedAgent(String value) => tester
          .widget<ComposerSettingsOption>(
              find.byKey(ValueKey('agent-dispatch-option-$value')))
          .selected;
      await openAgentMenu('home-assistant-model');
      expect(selectedAgent('pi'), isTrue);
      await tester.tap(find.byKey(const Key('agent-dispatch-option-codex')));
      await tester.pumpAndSettle();
      expect(taskAgent, 'codex');
      expect(agentWrites, 1);
      expect(writes, 1);
      expect(
          find.byKey(const Key('agent-dispatch-option-codex')), findsNothing);
      expect(
          find.textContaining('Second service • manual-model'), findsOneWidget);
      await openAgentMenu('home-assistant-model');
      expect(selectedAgent('codex'), isTrue);
      failAgentSave = true;
      await tester
          .tap(find.byKey(const Key('agent-dispatch-option-claude_code')));
      await tester.pumpAndSettle();
      expect(taskAgent, 'codex');
      expect(agentWrites, 1);
      expect(selectedAgent('codex'), isTrue);
      expect(find.textContaining('Cannot save task agent'), findsOneWidget);
      expect(saved, {'provider_id': 'second', 'model': 'manual-model'});
      expect(writes, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      final chatDraft = WorkspaceAgentComposerController(client);
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: WorkspaceAgentChat(
                  client: client, composerController: chatDraft))));
      await tester.pumpAndSettle();
      await openAgentMenu('agent-chat-model');
      expect(selectedAgent('codex'), isTrue);
      expect(find.textContaining('Run: '), findsNothing);
      expect(writes, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      chatDraft.dispose();
      client.dispose();
    },
        variant: TargetPlatformVariant(
            {width < 600 ? TargetPlatform.android : TargetPlatform.linux}));
  }

  testWidgets('failed model save keeps the previous selection', (tester) async {
    final client = BridgeClient(httpClient: MockClient((r) async {
      if (r.url.path == '/settings') {
        return ok({
          'model_providers': [
            {
              'id': 'service',
              'name': 'My provider',
              'enabled': true,
              'base_url': 'https://model.test/v1',
              'model': 'previous-model'
            }
          ]
        });
      }
      if (r.url.path.endsWith('/workspace-agent/model')) {
        if (r.method == 'PUT') return http.Response('Cannot save model', 500);
        return ok({
          'selection': {'provider_id': 'service', 'model': 'previous-model'}
        });
      }
      if (r.url.path == '/v1/models') {
        return ok([
          {'id': 'next-model'}
        ]);
      }
      return ok(snapshot());
    }));
    final draft = WorkspaceAgentComposerController(client);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: WorkspaceAgentChat(
                client: client, composerController: draft))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('agent-chat-model')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('agent-model-settings-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('next-model'));
    await tester.pump();
    expect(draft.model, 'previous-model');
    expect(find.textContaining('My provider • previous-model'), findsOneWidget);
    expect(find.textContaining('Cannot save model'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    draft.dispose();
    client.dispose();
  });

  testWidgets(
      'home attachment-only draft survives failure and uploads once on retry',
      (tester) async {
    final directory = Directory.systemTemp.createTempSync('agent-composer-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file =
        File([directory.path, 'notes.txt'].join(Platform.pathSeparator))
          ..writeAsStringSync('Export is pending.');
    var uploads = 0;
    var attempts = 0;
    final firstReply = Completer<http.Response>();
    final sent = <Map<String, dynamic>>[];
    final client = BridgeClient(httpClient: MockClient((r) async {
      if (r.url.path == '/settings') return ok({'model_providers': []});
      if (r.url.path.endsWith('/workspace-agent/model')) {
        return ok({'selection': null});
      }
      if (r.url.path == '/uploads') {
        uploads++;
        return ok({
          'id': 'uploaded-notes.txt',
          'file_name': 'notes.txt',
          'content_type': 'text/plain',
          'size_bytes': 18,
          'url': '/uploads/uploaded-notes.txt',
          'absolute_url': 'http://bridge/uploads/uploaded-notes.txt'
        });
      }
      if (r.url.path.endsWith('/chat') && r.method == 'POST') {
        sent.add(jsonDecode(r.body) as Map<String, dynamic>);
        attempts++;
        if (attempts == 1) return firstReply.future;
        return ok([
          {
            'id': 'user',
            'role': 'user',
            'content': '',
            'attachments': sent.last['attachments']
          },
          {
            'id': 'reply',
            'role': 'assistant',
            'content': 'The export is pending.'
          }
        ]);
      }
      return ok(
          r.url.path.endsWith('/analyze') ? {'running': false} : snapshot());
    }));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child:
                    WorkspaceAgentPanel(client: client, homeSurface: true)))));
    await tester.pumpAndSettle();
    final home = tester
        .widget<WorkspaceAgentComposer>(find.byType(WorkspaceAgentComposer));
    home.controller.addFiles([file.path]);
    await tester.pump();
    expect(find.text('notes.txt'), findsOneWidget);
    await tester.tap(find.byKey(const Key('home-assistant-send')));
    for (var i = 0; i < 100 && attempts < 1; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(attempts, 1);
    expect(home.controller.paths, isEmpty);
    expect(
        find.byKey(const Key('agent-chat-pending-image-strip')), findsNothing);
    expect(sent.single['message'], '');
    expect((sent.single['attachments'] as List).single['id'],
        'uploaded-notes.txt');
    // The pending reply animates continuously; finish the route transition
    // before tapping a control at the far edge of the new page.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const Key('main-agent-conversation-back')));
    await tester.pumpAndSettle();
    firstReply.complete(http.Response('Temporary failure', 503));
    await tester.pumpAndSettle();
    expect(home.controller.paths, [file.path]);
    await tester.tap(find.byKey(const Key('home-assistant-send')));
    for (var i = 0; i < 100 && attempts < 2; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(uploads, 1);
    expect(sent.last['request_id'], sent.first['request_id']);
    expect(home.controller.paths, isEmpty);
    expect(find.text('The export is pending.'), findsOneWidget);
    expect(find.text('notes.txt'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    client.dispose();
  });

  testWidgets('composer adds and removes files using the attachment button',
      (tester) async {
    final client = BridgeClient(
        httpClient: MockClient((r) async => ok(r.url.path == '/settings'
            ? {'model_providers': []}
            : {'selection': null})));
    final draft = WorkspaceAgentComposerController(client);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: WorkspaceAgentComposer(
                controller: draft,
                onSend: () {},
                pickAttachments: () async => ['/tmp/report.md']))));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Upload file or image'));
    await tester.pumpAndSettle();
    expect(find.text('report.md'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove attachment'));
    await tester.pump();
    expect(draft.paths, isEmpty);
    expect(find.text('report.md'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    draft.dispose();
    client.dispose();
  });
}
