import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart'
    show PointerScrollEvent, kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/app_routes.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/models.dart';
import 'package:omni_code/src/widgets/model_selection_panel.dart';
import 'package:omni_code/src/widgets/workspace_agent_panel.dart';
import 'package:omni_code/src/plugins/speech_plugin_models.dart';
import 'package:omni_code/src/screens/session_detail_screen.dart';
import 'package:omni_code/src/screens/project_runtime_screen.dart';
import 'package:omni_code/src/services/audio_recording_service.dart';
import 'package:omni_code/src/services/bridge_realtime_asr_service.dart';
import 'package:omni_code/src/services/local_vad_service.dart';
import 'package:omni_code/src/services/session_outbox/outbox_store.dart';
import 'package:omni_code/src/services/session_outbox/session_outbox.dart';
import 'package:omni_code/src/services/session_preview_destination.dart';
import 'package:omni_code/src/services/speech_input_service.dart';
import 'package:omni_code/src/services/tts_service.dart';
import 'package:omni_code/src/settings/app_settings.dart';
import 'package:omni_code/src/settings/app_settings_store.dart';
import 'package:omni_code/src/theme/app_spacing.dart';
import 'package:omni_code/src/theme/app_theme.dart';
import 'package:omni_code/src/widgets/anchored_overlay_panel.dart';
import 'package:omni_code/src/widgets/app_navigation_scaffold.dart';
import 'package:omni_code/src/widgets/session_call_mode_view.dart';
import 'package:omni_code/src/widgets/session_file_preview.dart';
import 'package:speech_to_text/speech_to_text.dart';

const _localNotificationsChannel =
    MethodChannel('dexterous.com/flutter/local_notifications');

_FakeAndroidFlutterLocalNotificationsPlugin _fakeNotifications() {
  return FlutterLocalNotificationsPlatform.instance
      as _FakeAndroidFlutterLocalNotificationsPlugin;
}

bool _primaryFocusIsWithin(WidgetTester tester, Finder finder) {
  final focusedContext = FocusManager.instance.primaryFocus?.context;
  if (focusedContext == null) {
    return false;
  }
  return find
      .descendant(
        of: finder,
        matching: find.byWidget(focusedContext.widget),
      )
      .evaluate()
      .isNotEmpty;
}

Future<void> _tabUntilFocusWithin(
  WidgetTester tester,
  Finder finder, {
  required int maxTabs,
  bool reverse = false,
}) async {
  for (var i = 0; i < maxTabs; i++) {
    if (_primaryFocusIsWithin(tester, finder)) {
      return;
    }
    if (reverse) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    if (reverse) {
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    }
    await tester.pump();
  }
}

Future<void> _openSessionHeaderMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('session-header-more-button')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> _enterCallModeFromHeader(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('session-call-mode-button')));
  await tester.pump();
}

void main() {
  testWidgets('a cold offline send is visible and survives reopening the session',
      (tester) async {
    const content = 'Save while the project device is offline';
    const epoch = '60a2df3461bc4078a7e9d45cd621fc00';
    final store = _SessionOutboxMemoryStore();
    final posted = <Map<String, dynamic>>[];
    var online = false;
    BridgeClient client() => BridgeClient(
          outboxStore: store,
          httpClient: _FakeHttpClient((request) async {
            if (request.url.path.endsWith('/state')) {
              if (!online) return http.Response('{"error":"Offline"}', 503);
              final format = request.url.queryParameters['format'];
              return http.Response(
                  jsonEncode({
                    'data': {
                      ..._domainStateJson([]),
                      'queued': [],
                      'capabilities': {
                        'durable_commands': true,
                        'ag_ui_events_v1': true,
                      },
                      if (format != null) ...{'format': format, 'cursor': '$epoch.0'},
                    }
                  }),
                  200,
                  headers: {'content-type': 'application/json'});
            }
            if (request.url.path.endsWith('/commands') &&
                request.method == 'POST') {
              posted.add(jsonDecode(request.body) as Map<String, dynamic>);
              return http.Response('{"data":{"status":"queued"}}', 202);
            }
            if (request.url.path.endsWith('/events')) {
              return http.Response('', 200,
                  headers: {'content-type': 'text/event-stream'});
            }
            return http.Response('not found', 404);
          }),
        );
    Future<void> open(BridgeClient bridge) async {
      await tester.pumpWidget(_TestApp(
          home: _sessionScreen(
              session: _session(), client: bridge, enableSpeechServices: false)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
    }
    final first = client();
    await open(first);
    await tester.enterText(find.byKey(const Key('session-message-input')), content);
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final originalId = store.records.values.single['id'];
    expect(find.textContaining(content, findRichText: true), findsOneWidget);
    expect(posted, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    first.dispose();

    final second = client();
    addTearDown(second.dispose);
    await open(second);
    expect(find.textContaining(content, findRichText: true), findsOneWidget);
    expect(posted, isEmpty);
    online = true;
    for (var attempt = 0; attempt < 6 && posted.isEmpty; attempt++) {
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
    }
    expect(posted.single['type'], 'enqueue');
    expect(posted.single['log_epoch'], epoch);
    expect((posted.single['payload'] as Map)['message_id'], originalId);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('unconfirmed delivery stays visible without send failure actions',
      (tester) async {
    const content = 'A message from before the device was restored';
    final original = OutboxMessage(
      id: 'unconfirmed-message',
      commandId: 'original-command',
      sessionId: 'session-1',
      createdAt: DateTime.utc(2026, 5, 9),
      commandType: 'start',
      options: const {},
      textParts: const [MessageTextPart(content)],
      attachments: const [],
    );
    final held = original.next(
      phase: OutboxPhase.needsReconciliation,
      frozenCommand: original.prepareCommand(),
      error: 'stale_log_epoch',
    );
    final store = _SessionOutboxMemoryStore();
    store.records[held.id] = held.toJson();
    final requests = <http.Request>[];
    final client = BridgeClient(
      outboxStore: store,
      httpClient: _FakeHttpClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/state')) {
          return http.Response(jsonEncode({'data': _domainStateJson([])}), 200);
        }
        return http.Response('not found', 404);
      }),
    );
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(home: _sessionScreen(
      session: _session(), client: client, enableSpeechServices: false,
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final l10n = AppLocalizations.of(tester.element(
      find.byKey(const Key('session-message-input')),
    ))!;
    expect(find.textContaining(content, findRichText: true), findsOneWidget);
    expect(find.text(l10n.sessionOutboxDeliveryUnconfirmed), findsOneWidget);
    expect(find.text(l10n.sendFailed('stale_log_epoch')), findsNothing);
    expect(find.text(l10n.retry), findsNothing);
    expect(find.text(l10n.removeMessage), findsNothing);
    expect(find.text(l10n.withdrawMessage), findsNothing);
    expect(requests.where((request) => request.method == 'POST'), isEmpty);
    expect(store.records.keys, [original.id]);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a durable stop leaves the turn active before confirmation',
      (tester) async {
    final state = _domainStateJson([
      _messageJson(id: 'initial', sessionId: 'session-1', role: 'user',
          content: 'Check the login', createdAt: '2026-05-09T10:00:00.000Z'),
    ], status: 'running');
    final turn = (state['turns'] as List<Map<String, dynamic>>).single;
    final sent = <Map<String, dynamic>>[];
    final client = BridgeClient(httpClient: _FakeHttpClient((request) async {
      if (request.url.path.endsWith('/state')) {
        final agUi = request.url.queryParameters['format'] == 'ag-ui-v1';
        return http.Response(jsonEncode({'data': {
          ...state,
          'queued': [],
          'capabilities': {'durable_commands': true, 'ag_ui_events_v1': true, 'durable_cancel': true},
          if (agUi) ...{
            'format': 'ag-ui-v1',
            'cursor': '60a2df3461bc4078a7e9d45cd621fc00.0',
          }
        }}), 200, headers: {'content-type': 'application/json'});
      }
      if (request.url.path.endsWith('/commands') && request.method == 'POST') {
        sent.add(jsonDecode(request.body) as Map<String, dynamic>);
        final now = DateTime.now().toUtc().toIso8601String();
        turn['execution'] = {
          'phase': 'thinking',
          'phase_started_at': now,
          'last_progress_at': now,
          'cancel_pending': true,
        };
        return http.Response('{"data":{"status":"pending"}}', 202);
      }
      if (request.url.path.endsWith('/events')) {
        return http.Response('', 200, headers: {'content-type': 'text/event-stream'});
      }
      return http.Response('not found', 404);
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(home: _sessionScreen(
        session: _session(status: SessionStatus.running),
        client: client, enableSpeechServices: false)));
    await tester.pump();
    await tester.pump();
    final stop = find.byKey(const Key('session-stop-reply-button'));
    await tester.tap(stop);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(sent.single['type'], 'cancel');
    expect((sent.single['payload'] as Map)['turn_id'], turn['id']);
    expect(find.text('Waiting for the stop to be confirmed'), findsOneWidget);
    expect(stop, findsOneWidget);
    expect(find.text('Stopped this reply'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('terminal occupancy locks the existing draft and offers Fork',
      (tester) async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      await tester.binding.setSurfaceSize(const Size(320, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
    }
    const epoch = '60a2df3461bc4078a7e9d45cd621fc00';
    const draft = 'Keep this draft on the original session';
    final state = _domainStateJson([]);
    final session = state['session'] as Map<String, dynamic>;
    final events = StreamController<List<int>>.broadcast();
    var forks = 0;
    var sends = 0;
    final client = BridgeClient(
      outboxStore: _SessionOutboxMemoryStore(),
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.url.path.endsWith('/state')) {
            return http.Response(jsonEncode({
              'data': {
                ...state,
                'capabilities': {
                  'durable_commands': true,
                  'ag_ui_events_v1': true,
                  'codex_fork': true,
                },
                if (request.url.queryParameters['format'] == 'ag-ui-v1') ...{
                  'format': 'ag-ui-v1',
                  'cursor': '$epoch.0',
                },
              },
            }), 200);
          }
          if (request.url.path.endsWith('/fork') && request.method == 'POST') {
            forks++;
            return http.Response(jsonEncode({
              'data': _sessionJson(id: 'branch-1', title: 'Forked session'),
            }), 201);
          }
          if (request.url.path.endsWith('/commands') && request.method == 'POST') {
            sends++;
          }
          return http.Response('not found', 404);
        },
      ),
    );
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(
      routes: {
        AppRoutes.session('project-1', 'branch-1'): (_) =>
            const Scaffold(body: Text('Forked route')),
      },
      home: _sessionScreen(
        session: _session(), client: client, enableSpeechServices: false,
      ),
    ));
    await tester.pump();
    final input = find.byKey(const Key('session-message-input'));
    final fork = find.byKey(const Key('session-terminal-fork'));
    final header = find.byKey(const Key('session-terminal-composer-header'));
    final composer = find.byKey(const Key('session-text-composer-surface'));
    final send = find.byKey(const Key('session-send-button'));
    final l10n = AppLocalizations.of(tester.element(input))!;
    await tester.enterText(input, draft);
    await tester.pump();

    Future<void> setBusy(bool busy, int seq) async {
      events.add(utf8.encode('id: $epoch.$seq\ndata: ${jsonEncode({
        'type': 'CUSTOM',
        'name': 'omni.turn.updated',
        'value': {
          'sessionId': 'session-1',
          'session': {...session, 'terminal_busy': busy, 'version': seq + 1},
        },
      })}\n\n'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    await setBusy(true, 1);
    expect(find.descendant(of: composer, matching: header), findsOneWidget);
    expect(find.descendant(
      of: header,
      matching: find.text(l10n.sessionTerminalBusy),
    ), findsOneWidget);
    expect(find.text(l10n.sessionTerminalBusyDetail), findsOneWidget);
    expect(tester.getBottomLeft(header).dy, lessThanOrEqualTo(tester.getTopLeft(input).dy));
    expect(tester.widget<TextField>(input).enabled, false);
    expect(tester.widget<TextField>(input).controller!.text, draft);
    expect(tester.widget<TextButton>(send).onPressed, isNull);
    expect(fork, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(sends, 0);

    await setBusy(false, 2);
    expect(tester.widget<TextField>(input).enabled, true);
    expect(tester.widget<TextField>(input).controller!.text, draft);
    expect(tester.widget<TextButton>(send).onPressed, isNotNull);
    expect(fork, findsNothing);
    expect(header, findsNothing);

    await setBusy(true, 3);
    await tester.tap(fork);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(forks, 1);
    expect(sends, 0);
    expect(find.text('Forked route'), findsOneWidget);
    expect(client.sessionOutbox!.draftForSession('session-1')?.content, draft);
    await tester.pumpWidget(const SizedBox.shrink());
    await events.close();
  }, variant: const TargetPlatformVariant({
    TargetPlatform.linux,
    TargetPlatform.android,
  }));

  testWidgets('a rejected addition can be sent as the next turn', (tester) async {
    final state = _domainStateJson([
      _messageJson(id: 'initial', sessionId: 'session-1', role: 'user',
          content: 'Run tests', createdAt: DateTime.now().toIso8601String()),
    ], status: 'running');
    final sent = <Map<String, dynamic>>[];
    final client = BridgeClient(
      outboxStore: _SessionOutboxMemoryStore(),
      httpClient: _FakeHttpClient((request) async {
        if (request.url.path.endsWith('/state')) {
          final agUi = request.url.queryParameters['format'] == 'ag-ui-v1';
          return http.Response(jsonEncode({'data': {
            ...state,
            'queued': [],
            'capabilities': {'durable_commands': true, 'ag_ui_events_v1': true, 'durable_steer': true},
            if (agUi) ...{
              'format': 'ag-ui-v1',
              'cursor': '60a2df3461bc4078a7e9d45cd621fc00.0',
            }
          }}), 200, headers: {'content-type': 'application/json'});
        }
        if (request.method == 'POST' && request.url.path.endsWith('/commands')) {
          final command = jsonDecode(request.body) as Map<String, dynamic>;
          sent.add(command);
          return sent.length == 1
              ? http.Response('{"error":"The active turn changed"}', 409)
              : http.Response('{"data":{"status":"queued"}}', 202);
        }
        if (request.url.path.endsWith('/events')) {
          return http.Response('', 200, headers: {'content-type': 'text/event-stream'});
        }
        return http.Response('not found', 404);
      }),
    );
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(home: _sessionScreen(
        session: _session(status: SessionStatus.running),
        client: client, enableSpeechServices: false)));
    await tester.pump();
    await tester.pump();
    await tester.enterText(find.byKey(const Key('session-message-input')), 'Only run login tests');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('session-steer-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(sent.single['type'], 'steer');
    expect((sent.single['payload'] as Map)['turn_id'], (state['session'] as Map)['active_turn_id']);
    expect((sent.single['payload'] as Map)['content'], 'Only run login tests');
    await tester.tap(find.widgetWithText(TextButton, 'Send as next turn'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(sent.last['type'], 'enqueue');
    expect(sent.last['command_id'], isNot(sent.first['command_id']));
    expect((sent.last['payload'] as Map).containsKey('turn_id'), isFalse);
    expect((sent.last['payload'] as Map)['message_id'], (sent.first['payload'] as Map)['message_id']);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('delivered attachment cards load through authenticated uploads',
      (tester) async {
    const fileId = 'session-upload-fixture.txt';
    const imageId = 'session-upload-fixture.png';
    final state = _domainStateJson([
      _messageJson(id: 'user-1', sessionId: 'session-1', role: 'user',
          content: 'Compare [Image1] and [File1]', createdAt: '2026-05-09T10:00:00.000Z'),
    ]);
    final turn = (state['turns'] as List<Map<String, dynamic>>).single;
    final user = turn['user_message'] as Map<String, dynamic>;
    user['body_parts'] = [
      {'type': 'text', 'text': 'Compare '},
      {'type': 'attachment', 'attachment_id': 'image'},
      {'type': 'text', 'text': ' and '},
      {'type': 'attachment', 'attachment_id': 'file'},
    ];
    user['attachments'] = [
      {'id': imageId, 'attachment_id': 'image', 'label': 'Image1', 'kind': 'image',
        'file_name': 'example.png', 'content_type': 'image/png', 'size_bytes': 68,
        'url': '/uploads/$imageId'},
      {'id': fileId, 'attachment_id': 'file', 'label': 'File1', 'kind': 'file',
        'file_name': 'notes.txt', 'content_type': 'text/plain', 'size_bytes': 13,
        'url': '/uploads/$fileId'},
    ];
    final requests = <http.Request>[];
    final client = BridgeClient(httpClient: _FakeHttpClient((request) async {
      if (request.url.path.endsWith('/state')) {
        return http.Response(jsonEncode({'data': state}), 200,
            headers: {'content-type': 'application/json'});
      }
      if (request.url.path.endsWith('/events')) {
        return http.Response('', 200,
            headers: {'content-type': 'text/event-stream'});
      }
      if (request.url.path == '/uploads/$imageId') {
        requests.add(request);
        return http.Response.bytes(base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/p9sAAAAASUVORK5CYII='), 200,
            headers: {'content-type': 'image/png'});
      }
      if (request.url.path == '/uploads/$fileId') {
        requests.add(request);
        return http.Response('example notes', 200,
            headers: {'content-type': 'text/plain'});
      }
      return http.Response('not found', 404);
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(home: _sessionScreen(
        session: _session(), client: client, enableSpeechServices: false)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final image = find.byKey(const ValueKey('sent-attachment-user-1-$imageId'));
    final file = find.byKey(const ValueKey('sent-attachment-user-1-$fileId'));
    expect(image, findsOneWidget);
    expect(file, findsOneWidget);
    expect(find.text('[Image1]'), findsOneWidget);
    expect(find.text('[File1]'), findsOneWidget);
    await tester.tap(file);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('session-attachment-preview')), findsOneWidget);
    expect(find.text('example notes'), findsOneWidget);
    expect(requests.map((request) => request.url.path),
        ['/uploads/$imageId', '/uploads/$fileId']);
    expect(requests.every((request) => request.headers.containsKey('x-omni-code-client-id')), isTrue);
    expect(requests.every((request) => !request.headers.containsKey('x-omni-upload-claim')), isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final rejectFirst in [false, true]) {
    testWidgets(
        'durable send keeps one message through confirmation ($rejectFirst)',
        (tester) async {
      const text = '请检查登录';
      final sent = <Map<String, dynamic>>[];
      final saved = <Map<String, dynamic>>[];
      final acknowledgement = Completer<void>();
      final store = _SessionOutboxMemoryStore();
      final client = BridgeClient(
        outboxStore: store,
        httpClient: _FakeHttpClient((request) async {
          if (request.url.path.endsWith('/state')) {
            final usesAgUi = request.url.queryParameters['format'] == 'ag-ui-v1';
            return http.Response(
              jsonEncode({
                'data': {
                  ..._domainStateJson(saved),
                  'queued': [],
                  'capabilities': {'durable_commands': true, 'ag_ui_events_v1': true},
                  if (usesAgUi) ...{
                    'format': 'ag-ui-v1',
                    'cursor': '60a2df3461bc4078a7e9d45cd621fc00.${saved.length}',
                  },
                }
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/commands') &&
              request.method == 'POST') {
            final command = jsonDecode(request.body) as Map<String, dynamic>;
            sent.add(command);
            await acknowledgement.future;
            if (rejectFirst && sent.length == 1) {
              return http.Response('{"message":"Input was rejected"}', 422,
                  headers: {'content-type': 'application/json'});
            }
            saved.add(_messageJson(
              id: (command['payload'] as Map)['message_id'] as String,
              sessionId: 'session-1',
              role: 'user',
              content: text,
              createdAt: '2026-12-01T12:00:00Z',
            ));
            return http.Response('{"data":{"accepted":true}}', 202,
                headers: {'content-type': 'application/json'});
          }
          if (request.url.path.endsWith('/events')) {
            return http.Response('', 200,
                headers: {'content-type': 'text/event-stream'});
          }
          if (request.url.path.endsWith('/messages')) {
            return http.Response('{"data":[]}', 200,
                headers: {'content-type': 'application/json'});
          }
          return http.Response('Not found', 404);
        }),
      );
      addTearDown(client.dispose);
      await tester.pumpWidget(_TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const Key('session-message-input')), text);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('session-send-button')));
      await tester.pumpAndSettle();
      final messageId = (sent.single['payload'] as Map)['message_id'] as String;
      final bubble = find.byKey(ValueKey('user-message-bubble-$messageId'));
      expect(sent.single['type'], 'start');
      expect(store.records[messageId]?['phase'], 'submitting');
      expect(bubble, findsOneWidget);
      expect(
          find.byKey(ValueKey('user-message-status-$messageId')), findsNothing);

      acknowledgement.complete();
      await tester.pumpAndSettle();
      if (rejectFirst) {
        expect(find.text('Send failed: Input was rejected'), findsOneWidget);
        expect(find.text('Remove message'), findsOneWidget);
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(sent, hasLength(2));
        expect(sent.last['command_id'], isNot(sent.first['command_id']));
        expect((sent.last['payload'] as Map)['message_id'], messageId);
      } else {
        expect(sent, hasLength(1));
      }
      expect(bubble, findsOneWidget);
      expect(
          find.byKey(ValueKey('user-message-status-$messageId')), findsNothing);
      expect(store.records, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
      'a delayed approval save cannot overwrite a different open session',
      (tester) async {
    final pending = Completer<http.Response>();
    final client = BridgeClient(httpClient: _FakeHttpClient((request) async {
      if (request.method == 'PATCH') return pending.future;
      if (request.url.path == '/v2/sessions/session-2/state') {
        final data = _domainStateJson([], sessionId: 'session-2');
        (data['session'] as Map)['config'] = {'approval_mode': 'manual'};
        return http.Response(jsonEncode({'data': data}), 200,
            headers: {'content-type': 'application/json'});
      }
      if (request.url.path.endsWith('/messages')) {
        return http.Response(jsonEncode({'data': []}), 200,
            headers: {'content-type': 'application/json'});
      }
      if (request.url.path.endsWith('/events')) {
        return http.Response('', 200,
            headers: {'content-type': 'text/event-stream'});
      }
      return http.Response('Not found', 404);
    }));
    Future<void> showSession(SessionSummary session) async {
      await tester.pumpWidget(_TestApp(
          home: _sessionScreen(
        session: session,
        client: client,
        enableSpeechServices: false,
      )));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(const Key('session-message-input')));
      await tester.pump(const Duration(milliseconds: 200));
    }

    Future<void> openModes() async {
      await tester.tap(find.byKey(const Key('session-approval-mode-button')));
      await tester.pumpAndSettle();
    }

    await showSession(_session());
    await openModes();
    await tester
        .tap(find.byKey(const Key('session-approval-mode-option-auto')));
    await tester.pump();
    await showSession(
        _session(id: 'session-2').copyWith(approvalMode: ApprovalMode.manual));
    pending.complete(http.Response(
        jsonEncode({
          'data': {..._sessionJson(), 'approval_mode': 'auto'}
        }),
        200,
        headers: {'content-type': 'application/json'}));
    await tester.pump(const Duration(milliseconds: 200));
    await openModes();
    expect(
        find.descendant(
            of: find.byKey(const Key('session-approval-mode-option-manual')),
            matching: find.byIcon(Icons.check_rounded)),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final failSave in [false, true]) {
    testWidgets(
        'session approval mode selector persists its choice, failure=$failSave',
        (tester) async {
      final patches = <Map<String, dynamic>>[];
      final client = BridgeClient(httpClient: _FakeHttpClient((request) async {
        if (request.method == 'PATCH' &&
            request.url.path == '/sessions/session-1') {
          patches.add(jsonDecode(request.body) as Map<String, dynamic>);
          return failSave
              ? http.Response('Cannot save', 500)
              : http.Response(
                  jsonEncode({
                    'data': {..._sessionJson(), 'approval_mode': 'auto'}
                  }),
                  200,
                  headers: {'content-type': 'application/json'});
        }
        if (request.url.path == '/sessions/session-1/messages') {
          return http.Response(jsonEncode({'data': []}), 200,
              headers: {'content-type': 'application/json'});
        }
        if (request.url.path == '/sessions/session-1/events') {
          return http.Response('', 200,
              headers: {'content-type': 'text/event-stream'});
        }
        return http.Response('Not found', 404);
      }));
      await tester.pumpWidget(_TestApp(
          home: _sessionScreen(
        session: _session(),
        client: client,
        enableSpeechServices: false,
      )));
      await tester.pump();
      await tester.tap(find.byKey(const Key('session-message-input')));
      await tester.pump(const Duration(milliseconds: 200));
      Future<void> openMode() async {
        await tester.tap(find.byKey(const Key('session-approval-mode-button')));
        await tester.pumpAndSettle();
      }

      await openMode();
      await tester
          .tap(find.byKey(const Key('session-approval-mode-option-auto')));
      await tester.pumpAndSettle();
      expect(patches, [
        {'approval_mode': 'auto'}
      ]);
      if (failSave) {
        expect(find.text('Could not save approval mode. Please try again.'),
            findsOneWidget);
        ScaffoldMessenger.of(
                tester.element(find.byKey(const Key('session-message-input'))))
            .removeCurrentSnackBar();
        await tester.pumpAndSettle();
      }
      await openMode();
      final selected = find.descendant(
        of: find.byKey(Key(failSave
            ? 'session-approval-mode-option-smart'
            : 'session-approval-mode-option-auto')),
        matching: find.byIcon(Icons.check_rounded),
      );
      expect(selected, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
        variant: const TargetPlatformVariant(
            <TargetPlatform>{TargetPlatform.android, TargetPlatform.linux}));
  }

  for (final agentId in ['pi', 'codex']) {
    testWidgets(
        'remote UI approval resolution closes only its dialog for $agentId',
        (tester) async {
      final events = StreamController<List<int>>.broadcast();
      var submissions = 0;
      final clientCount = agentId == 'codex' ? 2 : 1;
      if (clientCount == 2) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1600, 900);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
      }
      BridgeClient createClient() => BridgeClient(
            httpClient: _StreamingEventHttpClient(
              events: events.stream,
              handler: (request) async {
                if (request.method == 'POST' &&
                    request.url.path.contains('/pi-ui/')) {
                  submissions++;
                  events.add(utf8.encode(_eventStreamBody([
                    {
                      'type': 'pi_extension_ui_resolved',
                      'payload': {'request_id': request.url.pathSegments.last},
                    },
                  ])));
                  return http.Response('', 204);
                }
                if (request.url.path == '/sessions/session-1/messages') {
                  return http.Response(jsonEncode({'data': <Object>[]}), 200);
                }
                if (request.url.path.endsWith('/pi-ui') ||
                    request.url.path.endsWith('/pi-commands')) {
                  return http.Response(jsonEncode({'data': <Object>[]}), 200);
                }
                return http.Response('not found', 404);
              },
            ),
          );
      Widget app() => _TestApp(
            home: _sessionScreen(
              session: _session().copyWith(agentId: agentId),
              client: createClient(),
              enableSpeechServices: false,
            ),
          );
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Row(children: [
          for (var i = 0; i < clientCount; i++) Expanded(child: app()),
        ]),
      ));
      await tester.pumpAndSettle();

      void emit(String type, Map<String, dynamic> payload) {
        events.add(utf8.encode(_eventStreamBody([
          {'type': type, 'payload': payload},
        ])));
      }

      for (final id in ['first', 'second']) {
        emit('pi_extension_ui_requested', {
          'request_id': id,
          'method': 'confirm',
          'payload': {'title': 'Approve $id', 'message': 'Allow access?'},
        });
        await tester.pumpAndSettle();
      }
      expect(find.text('Approve second'), findsNWidgets(clientCount));
      emit('pi_extension_ui_resolved', {'request_id': 'first'});
      await tester.pumpAndSettle();
      expect(find.text('Approve second'), findsNWidgets(clientCount));
      emit('pi_extension_ui_resolved', {'request_id': 'second'});
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(submissions, 0);
      emit('pi_extension_ui_requested', {
        'request_id': 'local',
        'method': 'confirm',
        'payload': {'title': 'Local approval'},
      });
      await tester.pumpAndSettle();
      await tester.tap(find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(FilledButton),
          )
          .first);
      await tester.pumpAndSettle();
      expect(submissions, 1);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await events.close();
    });
  }

  testWidgets('Agent questions render choices and submit answers by question ID',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    Map<String, dynamic>? answer;
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.url.path.contains('/pi-ui/question-')) {
            answer = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response('', 204);
          }
          if (request.url.path == '/sessions/session-1/messages' ||
              request.url.path.endsWith('/pi-ui')) {
            return http.Response('{"data":[]}', 200);
          }
          return http.Response('not found', 404);
        },
      ),
    );
    await tester.pumpWidget(_TestApp(
      home: _sessionScreen(
        session: _session().copyWith(agentId: 'codex'),
        client: client,
        enableSpeechServices: false,
      ),
    ));
    await tester.pumpAndSettle();
    events.add(utf8.encode(_eventStreamBody([
      {
        'type': 'pi_extension_ui_requested',
        'payload': {
          'request_id': 'question-1',
          'method': 'custom',
          'extension_id': 'codex-app-server',
          'payload': {
            'type': 'codex_request_user_input',
            'questions': [
              {
                'id': 'focus',
                'question': 'Which tests?',
                'options': [
                  {'label': 'Unit', 'description': 'Run unit tests'},
                  {'label': 'Widget', 'description': 'Run widget tests'},
                ],
              },
              {'id': 'notes', 'question': 'Any details?'},
            ],
          },
        },
      },
    ])));
    await tester.pumpAndSettle();
    expect(find.text('Which tests?'), findsOneWidget);
    expect(find.text('Run widget tests'), findsOneWidget);
    await tester.tap(find.text('Unit'));
    await tester.pump();
    await tester.tap(find.text('Widget'));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('notes')), 'Check focus');
    await tester.pump();
    final send = find.widgetWithText(FilledButton, 'Send');
    expect(tester.widget<FilledButton>(send).onPressed, isNotNull);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(answer, {
      'value': {
        'focus': ['Widget'],
        'notes': ['Check focus'],
      },
      'cancelled': false,
    });

    events.add(utf8.encode(_eventStreamBody([
      {
        'type': 'pi_extension_ui_requested',
        'payload': {
          'request_id': 'question-2',
          'method': 'custom',
          'extension_id': 'opencode',
          'payload': {
            'type': 'agent_question',
            'questions': [
              {
                'id': '0',
                'question': 'Which suites?',
                'multiple': true,
                'isOther': true,
                'options': [
                  {'label': 'Unit'},
                  {'label': 'Widget'},
                ],
              },
            ],
          },
        },
      },
    ])));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unit'));
    await tester.pump();
    await tester.tap(find.text('Widget'));
    await tester.pump();
    await tester.tap(find.text('Type an answer'));
    await tester.pump();
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    await tester.enterText(find.byKey(const ValueKey('0')), 'Integration');
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(answer, {
      'value': {
        '0': ['Unit', 'Widget', 'Integration'],
      },
      'cancelled': false,
    });
    await tester.pumpWidget(const SizedBox.shrink());
    await events.close();
  });

  test('history refresh resolves only SSE messages present on the server', () {
    final createdAt = DateTime.parse('2026-05-09T10:00:00.000Z');
    final resolved = resolveTransientLiveMessageIdsForServerRefresh(
      isSessionRunning: false,
      transientMessageTurnUserIds: const {
        'live-progress-1': 'user-1',
        'live-progress-2': 'user-1',
        'live-final': 'user-1',
      },
      liveMessages: [
        ChatMessage(
          id: 'live-progress-1',
          sessionId: 'session-1',
          role: MessageRole.assistant,
          content: 'Progress one',
          createdAt: createdAt,
        ),
        ChatMessage(
          id: 'live-progress-2',
          sessionId: 'session-1',
          role: MessageRole.assistant,
          content: 'Progress two',
          createdAt: createdAt,
        ),
        ChatMessage(
          id: 'live-final',
          sessionId: 'session-1',
          role: MessageRole.assistant,
          content: 'Final result',
          createdAt: createdAt,
        ),
      ],
      serverMessages: [
        ChatMessage(
          id: 'user-1',
          sessionId: 'session-1',
          role: MessageRole.user,
          content: 'Inspect it',
          createdAt: createdAt,
        ),
        ChatMessage(
          id: 'server-final',
          sessionId: 'session-1',
          role: MessageRole.assistant,
          content: 'Final result',
          createdAt: createdAt,
        ),
      ],
      contentsAreEquivalent: (existing, incoming) => existing == incoming,
    );

    expect(resolved, {'live-final'});
  });

  test('history refresh does not resolve a prefix-only SSE message', () {
    final createdAt = DateTime.parse('2026-05-09T10:00:00.000Z');
    final resolved = resolveTransientLiveMessageIdsForServerRefresh(
      isSessionRunning: false,
      transientMessageTurnUserIds: const {'live-commentary': 'user-1'},
      liveMessages: [
        ChatMessage(
          id: 'live-commentary',
          sessionId: 'session-1',
          role: MessageRole.assistant,
          content: 'I will inspect the workspace.',
          createdAt: createdAt,
        ),
      ],
      serverMessages: [
        ChatMessage(
          id: 'user-1',
          sessionId: 'session-1',
          role: MessageRole.user,
          content: 'Inspect it',
          createdAt: createdAt,
        ),
        ChatMessage(
          id: 'server-final',
          sessionId: 'session-1',
          role: MessageRole.assistant,
          content: 'I will inspect the workspace. Inspection complete.',
          createdAt: createdAt,
        ),
      ],
      contentsAreEquivalent: (existing, incoming) =>
          existing.trim() == incoming.trim() && existing.trim().isNotEmpty,
    );

    expect(resolved, isEmpty);
  });

  setUp(() {
    appSettingsController.debugReplaceStore(_MemoryAppSettingsStore());
    appSettingsController.debugReplaceSettings(AppSettings.defaults());
    FlutterLocalNotificationsPlatform.instance =
        _FakeAndroidFlutterLocalNotificationsPlugin();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_localNotificationsChannel, (call) async {
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_localNotificationsChannel, null);
  });

  testWidgets('design links in the message and overview use the same preview',
      (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const path = 'designs/main.op';
    const headers = {'content-type': 'application/json'};
    http.Response json(Object? data) =>
        http.Response(jsonEncode({'data': data}), 200, headers: headers);
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        return switch (request.url.path) {
          '/v2/sessions/session-1/state' => json(_domainStateJson([
              _messageJson(
                id: 'design-link',
                sessionId: 'session-1',
                role: 'assistant',
                content: '[Open the mockup]($path)',
                createdAt: '2026-05-09T10:00:01.000',
              ),
            ])),
          '/v2/sessions/session-1/information' => json({
              'repositories': [],
              'overview_sections': [
                {
                  'plugin_id': 'openpencil',
                  'order': 150,
                  'files': [
                    {'path': path},
                  ],
                },
              ],
            }),
          '/v2/sessions/session-1/events' =>
            http.Response('', 200, headers: {'content-type': 'text/event-stream'}),
          '/plugins/built-in' => json([
              {
                'id': 'openpencil',
                'name': 'OpenPencil',
                'installed': true,
                'enabled': true,
                'preview_extensions': ['op'],
              },
            ]),
          '/files/info' => json({'name': 'main.op', 'size': 29}),
          '/files' => http.Response('{"version":"2.0","children":[]}', 200),
          _ => http.Response('not found', 404),
        };
      }),
    );
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(
      home: _sessionScreen(
        session: _session(),
        client: client,
        enableSpeechServices: false,
      ),
    ));
    await tester.pumpAndSettle();
    Future<void> expectDesignPreview() async {
      final format = find.byKey(const ValueKey('plugin-file-preview-openpencil'));
      for (var frame = 0; frame < 5 && format.evaluate().isEmpty; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.widget<SessionFilePreview>(find.byType(SessionFilePreview))
          .access.path, path);
      expect(format, findsOneWidget);
    }

    await tester.tap(find.text('Open the mockup'));
    await expectDesignPreview();
    Navigator.of(tester.element(find.byType(SessionFilePreview))).pop();
    await tester.pumpAndSettle();

    await _openSessionHeaderMenu(tester);
    await tester.tap(find.byKey(const Key('session-header-information')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('session-document-$path')));
    await expectDesignPreview();
  });

  testWidgets('right click opens session file windows and copies link targets',
      (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final clipboard = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    const urlLauncher = MethodChannel('plugins.flutter.io/url_launcher');
    final externalLinks = <Map>[];
    messenger.setMockMethodCallHandler(urlLauncher, (call) async {
      if (call.method != 'launch') return null;
      externalLinks.add(call.arguments as Map);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(urlLauncher, null));

    const root = '/checkout';
    const design = 'designs/main.op';
    const doc = 'docs/Review #1.md';
    const citation = '/agent/output/report.md';
    const website = 'https://example.com/reference?type=design#top';
    final windows = <SessionPreviewDestination>[];
    var projectAvailable = false;
    var fileInfoRequests = 0;
    http.Response json(Object? data) => http.Response(
          jsonEncode({'data': data}),
          200,
          headers: {'content-type': 'application/json'},
        );
    final client = BridgeClient(httpClient: _FakeHttpClient((request) async {
      if (request.url.path == '/files/info') {
        fileInfoRequests++;
        expect(request.url.queryParameters['path'], doc);
        expect(request.url.queryParameters['session_id'], 'session-1');
        return json({'path': '$root/$doc'});
      }
      return switch (request.url.path) {
        '/projects' when projectAvailable => json([
            {
              'id': 'project-1',
              'name': 'Design',
              'root_path': root,
              'updated_at': '2026-05-09T10:00:01Z',
              'session_count': 1,
            },
          ]),
        '/v2/sessions/session-1/state' => json(_domainStateJson([
            _messageJson(
              id: 'document-links',
              sessionId: 'session-1',
              role: 'assistant',
              content: '[**Review notes**](docs/Review%20%231.md#feedback)\n\n'
                  ':codex-file-citation{path="$citation"}\n\n'
                  '| Link |\n| --- |\n| [Reference]($website) |',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ])),
        '/v2/sessions/session-1/information' => json({
            'repositories': [],
            'changed_files': [doc],
            'overview_sections': [
              {
                'plugin_id': 'openpencil',
                'order': 150,
                'files': [
                  {'path': design},
                  {'path': 'designs/other.op'},
                  {'path': 'designs/archive.op'},
                ],
              },
            ],
          }),
        '/v2/sessions/session-1/events' => http.Response(
            '', 200, headers: {'content-type': 'text/event-stream'}),
        _ => http.Response('not found', 404),
      };
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(
      home: _sessionScreen(
        session: _session(),
        client: client,
        enableSpeechServices: false,
        openPreviewWindow: (location) async {
          windows.add(SessionPreviewDestination.parse(location)!);
        },
      ),
    ));
    await tester.pumpAndSettle();

    Future<void> choose(Finder target, String action) async {
      await tester.tap(
        target,
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    const copy = 'Copy link address';
    const copyRelative = 'Copy relative path';
    const copyAbsolute = 'Copy absolute path';
    const open = 'Open in new window';
    final note = find.text('Review notes', findRichText: true);
    expect(client.peekProject('project-1'), isNull);
    await choose(note, copyRelative);
    expect(clipboard.removeLast(), doc);
    expect(client.peekProject('project-1'), isNull);
    await choose(note, copyAbsolute);
    expect(clipboard.removeLast(), '$root/$doc');
    expect(fileInfoRequests, 1);
    projectAvailable = true;
    await choose(note, copyAbsolute);
    expect(clipboard.removeLast(), '$root/$doc');
    expect(fileInfoRequests, 1);
    await choose(note, open);
    expect(windows.last.path, doc);
    expect(windows.last.fragment, 'feedback');
    expect(windows.last.sessionId, 'session-1');
    expect(windows.last.projectId, 'project-1');
    expect(windows.last.absoluteCitation, isFalse);
    final report = find.text('report.md', findRichText: true);
    await choose(report, copyRelative);
    expect(clipboard.removeLast(), '../agent/output/report.md');
    await choose(report, copyAbsolute);
    expect(clipboard.removeLast(), citation);
    await choose(report, open);
    expect(windows.last.path, citation);
    expect(windows.last.absoluteCitation, isTrue);
    await choose(find.text('Reference', findRichText: true), copy);
    expect(clipboard.removeLast(), website);
    await choose(find.text('Reference', findRichText: true), open);
    expect(externalLinks.single['url'], website);
    expect(externalLinks.single['useWebView'], isFalse);

    await _openSessionHeaderMenu(tester);
    await tester.tap(find.byKey(const Key('session-header-information')));
    await tester.pumpAndSettle();
    await choose(find.byKey(const Key('session-document-$doc')), copyRelative);
    expect(clipboard.removeLast(), doc);
    await choose(find.byKey(const Key('session-document-$doc')), copyAbsolute);
    expect(clipboard.removeLast(), '$root/$doc');
    await choose(find.byKey(const Key('session-document-$design')), open);
    expect(windows.last.path, design);
    expect(windows.last.absoluteCitation, isFalse);

    final designs = find.byKey(const Key('session-overview-plugin-openpencil'));
    await tester.tap(
        find.descendant(of: designs, matching: find.text('All files')));
    await tester.pumpAndSettle();
    await choose(
      find.byKey(const Key('session-document-designs/archive.op')),
      copyAbsolute,
    );
    expect(clipboard.removeLast(), '$root/designs/archive.op');
    expect(find.byType(SessionFilePreview), findsNothing);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  for (final width in [390.0, 1600.0]) {
    testWidgets('shows session subagents and their results at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.reset);
      final client = _clientForMessages(
        const [],
        activity: (_) => http.Response(
          jsonEncode({
            'data': {
              'background_tasks': [],
              'subagents': [
                {
                  'id': 'child-1',
                  'name': 'Backend',
                  'role': 'reviewer',
                  'status': 'completed',
                  'result': 'Checks passed.',
                },
                {
                  'id': 'child-2',
                  'name': 'Tests',
                  'status': 'running',
                },
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        ),
      );
      addTearDown(client.dispose);
      await tester.pumpWidget(
        _TestApp(
          home: _sessionScreen(
            session: _session(),
            client: client,
            enableSpeechServices: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final strip = find.byKey(const Key('session-background-tasks'));
      expect(find.descendant(of: strip, matching: find.text('Subagents')),
          findsOneWidget);
      await tester.tap(strip);
      await tester.pumpAndSettle();
      expect(find.text('reviewer'), findsOneWidget);
      expect(find.textContaining('Completed'), findsOneWidget);
      expect(find.textContaining('Last seen running'), findsOneWidget);
      expect(find.text('Checks passed.'), findsNothing);
      await tester.tap(find.text('Backend'));
      await tester.pumpAndSettle();
      expect(find.text('Checks passed.'), findsOneWidget);
    });

    testWidgets('session Goal and background task output at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.reset);
      var empty = false;
      var offline = false;
      var goalStatus = 'active';
      final goalActions = <String>[];
      final client = _clientForMessages(
        const [],
        activity: (request) {
          if (request.method == 'POST') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            if (request.url.path.endsWith('/goal')) {
              expect(body['expected_objective'], 'Verify reconnect behavior');
              expect(body['expected_status'], goalStatus);
              final action = body['action'] as String;
              goalActions.add(action);
              goalStatus = action == 'pause' ? 'paused' : 'active';
            } else {
              expect(body['task_id'], 'test-process');
              empty = true;
            }
            return http.Response('', 204);
          }
          if (offline) return http.Response('', 503);
          return http.Response(
            jsonEncode({
              'data': {
                'goal_available': true,
                'goal_actions': true,
                'live_goal_actions': true,
                'goal': empty
                    ? null
                    : {
                        'objective': 'Verify reconnect behavior',
                        'status': goalStatus,
                      },
                'background_tasks': empty
                    ? []
                    : [
                        {
                          'id': 'test-process',
                          'can_stop': true,
                          'command': 'flutter test test/auth/',
                          if (request.url.queryParameters['output_for'] ==
                              'test-process')
                            'output': 'All reconnect tests passed.',
                        },
                      ],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        },
      );
      addTearDown(client.dispose);
      await tester.pumpWidget(
        _TestApp(
          home: _sessionScreen(
            session: _session(),
            client: client,
            enableSpeechServices: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final goal = find.byKey(const Key('session-goal-card'));
      final strip = find.byKey(const Key('session-background-tasks'));
      final composer = find.byKey(const Key('session-composer'));
      expect(find.text('Verify reconnect behavior'), findsOneWidget);
      expect(tester.getTopLeft(goal).dy, lessThan(tester.getTopLeft(strip).dy));
      expect(
        tester.getBottomLeft(strip).dy,
        lessThanOrEqualTo(tester.getTopLeft(composer).dy),
      );

      final goalMenu = find.byKey(const Key('session-goal-actions'));
      await tester.tap(goalMenu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pause goal'));
      await tester.pumpAndSettle();
      expect(goalActions, ['pause']);
      expect(
        find.descendant(of: goal, matching: find.textContaining('Paused')),
        findsOneWidget,
      );
      await tester.tap(goalMenu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resume goal'));
      await tester.pumpAndSettle();
      expect(goalActions, ['pause', 'resume']);

      await tester.tap(
        find.descendant(of: strip, matching: find.text('View tasks')),
      );
      await tester.pumpAndSettle();
      final panel = find.byKey(const Key('session-background-task-panel'));
      expect(panel, findsOneWidget);
      if (width == 390) {
        expect(find.byType(BottomSheet), findsOneWidget);
      } else {
        expect(find.byType(AnchoredOverlayPanel), findsOneWidget);
      }
      await tester.tap(find.text('View output ›'));
      await tester.pumpAndSettle();
      expect(find.text('All reconnect tests passed.'), findsOneWidget);

      await tester.tap(
        find.descendant(of: panel, matching: find.text('Stop background task')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, 'Stop background task'),
        ),
      );
      await tester.pumpAndSettle();
      expect(strip, findsNothing);
      expect(find.text('All reconnect tests passed.'), findsOneWidget);
      expect(
        find.text('The process is no longer listed as running.'),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(of: panel, matching: find.byTooltip('Close')),
      );
      await tester.pumpAndSettle();
      expect(goal, findsNothing);
      expect(strip, findsNothing);
      expect(find.text('View tasks'), findsNothing);

      offline = true;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(strip, findsNothing);

      empty = false;
      offline = false;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(strip, findsOneWidget);
      offline = true;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: strip, matching: find.text('Last known')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('task analysis setting controls session task entry at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1000);
      addTearDown(tester.view.reset);
      appSettingsController.debugReplaceSettings(
        AppSettings.defaults().copyWith(
          autoTaskAnalysisEnabled: false,
          desktopSessionRailCollapsed: false,
        ),
      );
      final client = _clientForMessages(const []);
      await tester.pumpWidget(
        _TestApp(
          home: _sessionScreen(
            session: _session(),
            client: client,
            enableSpeechServices: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(WorkspaceAgentPanel), findsNothing);
      await _openSessionHeaderMenu(tester);
      expect(
        find.byKey(const Key('session-header-tasks-button')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('session-header-new-session-button')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('session-header-more-button')));
      await tester.pump();

      appSettingsController.debugReplaceSettings(
        appSettingsController.settings.copyWith(autoTaskAnalysisEnabled: true),
      );
      await tester.pumpAndSettle();
      if (width == 1600) {
        expect(find.byType(WorkspaceAgentPanel), findsOneWidget);
      }
      await _openSessionHeaderMenu(tester);
      expect(
        find.byKey(const Key('session-header-tasks-button')),
        findsOneWidget,
      );
      appSettingsController.debugReplaceSettings(
        appSettingsController.settings.copyWith(autoTaskAnalysisEnabled: false),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('session-header-tasks-button')),
        findsNothing,
      );
      expect(find.byType(WorkspaceAgentPanel), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      client.dispose();
    });
  }

  for (final resume in [false, true]) {
    testWidgets(
      '${resume ? 'Resume an idle goal' : 'Set a goal'} preserves the draft',
      (tester) async {
        final commands = <String>[];
        final client = BridgeClient(
          httpClient: _FakeHttpClient((request) async {
            final path = request.url.path;
            if (path == '/v2/sessions/session-1/turns') {
              commands.add(jsonDecode(request.body)['content'] as String);
              return http.Response('{}', 201);
            }
            final data = switch (path) {
              '/v2/sessions/session-1/state' => _domainStateJson(const []),
              '/v2/sessions/session-1/activity-status' => {
                'background_tasks': [],
                'goal_available': true,
                'goal_actions': true,
                if (resume)
                  'goal': {'objective': 'Verify build', 'status': 'paused'},
              },
              _ => null,
            };
            if (data == null) return http.Response('', 404);
            return http.Response(
              jsonEncode({'data': data}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }),
        );
        addTearDown(client.dispose);
        await tester.pumpWidget(
          _TestApp(
            home: _sessionScreen(
              session: _session(),
              client: client,
              enableSpeechServices: false,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('session-message-input')),
          'Draft to keep',
        );
        await tester.pumpAndSettle();
        if (resume) {
          await tester.tap(find.byKey(const Key('session-goal-actions')));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Resume goal'));
        } else {
          await _openSessionHeaderMenu(tester);
          await tester.tap(find.byKey(const Key('session-header-create-goal')));
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextFormField), 'Verify build');
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(FilledButton, 'Start'));
        }
        await tester.pumpAndSettle();
        expect(commands, [
          resume ? '/resume-goal Verify build' : '/goal Verify build',
        ]);
        expect(find.text('Draft to keep'), findsOneWidget);
      },
    );
  }

  testWidgets('shows session title in the session detail header', (
    tester,
  ) async {
    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages(const []),
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Test Session'), findsOneWidget);
  });

  testWidgets('session opens runtime controls for its own project', (
    tester,
  ) async {
    var active = true;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        final path = request.url.path;
        if (path == '/v2/project-runtimes') {
          expect(request.url.queryParameters, {'project_id': 'project-1'});
        }
        final data = switch (path) {
          '/v2/project-runtimes' => [
            if (active)
              {
                'project_id': 'project-1',
                'project_name': 'Project One',
                'runtimes': [
                  {
                    'directory': 'web',
                    'name': 'Development server',
                    'phase': 'running',
                    'location': 'host',
                  },
                ],
              },
          ],
          '/v2/projects/project-1/runtime' => {'targets': [], 'runtimes': []},
          '/v2/sessions/session-1/state' => _domainStateJson(const []),
          _ => [],
        };
        return http.Response(
          jsonEncode({'data': data}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final strip = find.byKey(const Key('project-runtime-status-strip'));
    expect(
      find.descendant(of: strip, matching: find.text('Running')),
      findsOneWidget,
    );
    await tester.tap(find.text('Development server'));
    await tester.pumpAndSettle();
    final runtimes = tester.widget<ProjectRuntimeScreen>(
      find.byType(ProjectRuntimeScreen),
    );
    expect(runtimes.projectId, 'project-1');
    expect(find.byKey(const Key('runtime-auto-configure')), findsOneWidget);

    active = false;
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('project-runtime-status-strip')), findsNothing);
    await _openSessionHeaderMenu(tester);
    await tester.tap(
      find.byKey(const Key('session-header-project-runtime-button')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ProjectRuntimeScreen), findsOneWidget);
  });

  testWidgets('shows diff counts on the owning domain turn', (tester) async {
    final state = _domainStateJson([
      _messageJson(
        id: 'local-user-1',
        sessionId: 'session-1',
        role: 'user',
        content: 'Change the file',
        createdAt: '2026-05-09T10:00:00.000Z',
      ),
    ]);
    final turn = (state['turns'] as List<Map<String, dynamic>>).single;
    (turn['artifacts'] as List<Map<String, dynamic>>).addAll([
      {
        'id': 'diff-1',
        'turn_id': turn['id'],
        'kind': 'turn_cumulative_diff',
        'revision': 1,
        'payload': {
          'conversation_turn_id': 'provider-user-xyz',
          'files': [
            'lib/example.dart',
            'lib/second.dart',
            'test/example_test.dart',
          ],
          'added': 4,
          'removed': 1,
          'patch': '@@ -1 +1 @@\n-old\n+new',
        },
        'created_at': '2026-05-09T10:00:01.000Z',
        'updated_at': '2026-05-09T10:00:01.000Z',
      },
      {
        'id': 'diff-2',
        'turn_id': turn['id'],
        'kind': 'turn_cumulative_diff',
        'revision': 1,
        'payload': {
          'conversation_turn_id': 'provider-user-abc',
          'files': [
            'lib/example.dart',
            'lib/second.dart',
            'test/example_test.dart',
          ],
          'added': 10,
          'removed': 3,
          'patch':
              'diff --git a/lib/example.dart b/lib/example.dart\n'
              '--- a/lib/example.dart\n+++ b/lib/example.dart\n'
              '@@ -1 +1 @@\n-old\n+new\n'
              'diff --git a/lib/second.dart b/lib/second.dart\n'
              '--- a/lib/second.dart\n+++ b/lib/second.dart\n'
              '@@ -0,0 +1,2 @@\n+first\n+second\n'
              'diff --git a/test/example_test.dart b/test/example_test.dart\n'
              '--- a/test/example_test.dart\n+++ b/test/example_test.dart\n'
              '@@ -1 +0,0 @@\n-old test',
        },
        'created_at': '2026-05-09T10:00:02.000Z',
        'updated_at': '2026-05-09T10:00:02.000Z',
      },
    ]);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForDomainState(state),
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('lib/example.dart'), findsOneWidget);
    expect(find.text('+1'), findsOneWidget);
    expect(find.text('-1'), findsOneWidget);
    expect(find.text('lib/second.dart'), findsNothing);
    expect(find.text('test/example_test.dart'), findsNothing);
    expect(find.text('+4'), findsNothing);

    final toggle = find.byKey(const ValueKey('turn-diffs-toggle-local-user-1'));
    expect(toggle, findsOneWidget);
    await tester.tap(toggle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));

    expect(find.text('lib/second.dart'), findsOneWidget);
    expect(find.text('test/example_test.dart'), findsOneWidget);
    expect(find.text('-1'), findsNWidgets(2));
    expect(find.text('+2'), findsOneWidget);
    expect(find.text('+0'), findsOneWidget);

    await tester.tap(find.text('lib/example.dart'));
    await tester.pumpAndSettle();
    expect(find.text('lib/example.dart'), findsNWidgets(2));
    expect(
      find.textContaining('diff --git a/lib/example.dart'),
      findsOneWidget,
    );
    expect(find.textContaining('diff --git a/lib/second.dart'), findsNothing);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();

    await tester.tap(toggle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.text('lib/second.dart'), findsNothing);
    expect(find.text('test/example_test.dart'), findsNothing);
  });

  for (final background in [false, true]) {
    testWidgets(
      background
          ? 'background replies remain unread until session refocus'
          : 'marks a visible v2 assistant reply as read',
      (tester) async {
        if (background) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.paused,
          );
          addTearDown(
            () => tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.resumed,
            ),
          );
        }
        final state = _domainStateJson([
          _messageJson(
            id: 'user-1',
            sessionId: 'session-1',
            role: 'user',
            content: 'Question',
            createdAt: '2026-05-09T10:00:00.000Z',
          ),
          _messageJson(
            id: 'assistant-1',
            sessionId: 'session-1',
            role: 'assistant',
            content: 'Answer',
            createdAt: '2026-05-09T10:00:01.000Z',
          ),
        ]);
        (state['session'] as Map<String, dynamic>)['unread_count'] = 1;
        var readRequests = 0;
        final client = BridgeClient(
          httpClient: _FakeHttpClient((request) async {
            if (request.method == 'GET' &&
                request.url.path == '/v2/sessions/session-1/state') {
              return http.Response(
                jsonEncode({'data': state}),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            if (request.method == 'GET' &&
                request.url.path == '/v2/sessions/session-1/events') {
              return http.Response(
                '',
                200,
                headers: {'content-type': 'text/event-stream'},
              );
            }
            if (request.method == 'PUT' &&
                request.url.path == '/v2/sessions/session-1/read-state') {
              readRequests += 1;
              return http.Response('', 204);
            }
            return http.Response('not found', 404);
          }),
        );

        await tester.pumpWidget(
          _TestApp(
            home: _sessionScreen(
              session: _session(unreadCount: 1),
              client: client,
              enableSpeechServices: false,
            ),
          ),
        );
        await tester.pump();
        await tester.pump();

        if (background) {
          expect(readRequests, 0);
          expect(_fakeNotifications().cancelledIds, isEmpty);
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await tester.pump();
          await tester.pump();
          expect(readRequests, greaterThan(0));
        } else {
          expect(readRequests, 1);
        }
        expect(
          _fakeNotifications().cancelledIds,
          contains('session-1'.hashCode),
        );
      },
    );
  }

  testWidgets(
    'v2 tools stay between the assistant segments that surround them',
    (tester) async {
      final state = _domainStateJson([
        _messageJson(
          id: 'user-1',
          sessionId: 'session-1',
          role: 'user',
          content: 'Inspect it',
          createdAt: '2026-05-09T10:00:00.000Z',
        ),
      ]);
      final turn = (state['turns'] as List<Map<String, dynamic>>).single;
      turn['segments'] = [
        {
          'id': 'assistant-before-segment',
          'turn_id': turn['id'],
          'sequence': 1,
          'revision': 1,
          'kind': 'assistant_message',
          'state': 'completed',
          'message': {
            ..._domainMessageJson(
              _messageJson(
                id: 'assistant-before',
                sessionId: 'session-1',
                role: 'assistant',
                content: 'I will inspect the file.',
                createdAt: '2026-05-09T10:00:01.000Z',
              ),
              purpose: 'commentary',
            ),
          },
          'activities': <Map<String, dynamic>>[],
          'created_at': '2026-05-09T10:00:01.000Z',
          'updated_at': '2026-05-09T10:00:01.000Z',
        },
        {
          'id': 'tool-segment',
          'turn_id': turn['id'],
          'sequence': 2,
          'revision': 1,
          'kind': 'execution',
          'state': 'completed',
          'activities': [
            {
              'id': 'tool-1',
              'turn_id': turn['id'],
              'segment_id': 'tool-segment',
              'sequence': 1,
              'revision': 1,
              'kind': 'tool_result',
              'state': 'completed',
              'title': '[command:completed] rg source (exit 0)',
              'secondary': <String>[],
              'payload': <String, dynamic>{},
              'created_at': '2026-05-09T10:00:02.000Z',
              'updated_at': '2026-05-09T10:00:02.000Z',
            },
          ],
          'latest_activity_id': 'tool-1',
          'created_at': '2026-05-09T10:00:02.000Z',
          'updated_at': '2026-05-09T10:00:02.000Z',
        },
        {
          'id': 'assistant-after-segment',
          'turn_id': turn['id'],
          'sequence': 3,
          'revision': 1,
          'kind': 'assistant_message',
          'state': 'completed',
          'message': {
            ..._domainMessageJson(
              _messageJson(
                id: 'assistant-after',
                sessionId: 'session-1',
                role: 'assistant',
                content: 'Inspection is complete.',
                createdAt: '2026-05-09T10:00:03.000Z',
              ),
              purpose: 'final',
            ),
          },
          'activities': <Map<String, dynamic>>[],
          'created_at': '2026-05-09T10:00:03.000Z',
          'updated_at': '2026-05-09T10:00:03.000Z',
        },
      ];

      await tester.pumpWidget(
        _TestApp(
          home: _sessionScreen(
            session: _session(),
            client: _clientForDomainState(state),
            enableSpeechServices: false,
          ),
        ),
      );
      await tester.pump();

      final before = find.text('I will inspect the file.');
      final tool = find.textContaining('rg source');
      final after = find.text('Inspection is complete.');
      expect(before, findsOneWidget);
      expect(tool, findsOneWidget);
      expect(after, findsOneWidget);
      expect(
        tester.getTopLeft(tool).dy,
        greaterThan(tester.getBottomLeft(before).dy),
      );
      expect(
        tester.getTopLeft(after).dy,
        greaterThan(tester.getBottomLeft(tool).dy),
      );
    },
  );

  testWidgets('completed commentary replaces a cached partial prefix', (
    tester,
  ) async {
    const timestamp = '2026-05-09T10:00:01.000Z';
    const partial = 'I will inspect the';
    const commentary = 'I will inspect the current session title.';
    final state = _domainStateJson([
      _messageJson(
        id: 'user-1',
        sessionId: 'session-1',
        role: 'user',
        content: 'Check the title',
        createdAt: timestamp,
      ),
      _messageJson(
        id: 'assistant-stream',
        sessionId: 'session-1',
        role: 'assistant',
        content: '',
        createdAt: timestamp,
      ),
      _messageJson(
        id: 'assistant-commentary',
        sessionId: 'session-1',
        role: 'assistant',
        content: commentary,
        createdAt: timestamp,
      ),
    ], status: 'running');
    final turn = (state['turns'] as List<Map<String, dynamic>>).single;
    final segments = turn['segments'] as List<Map<String, dynamic>>;
    (segments.first['message'] as Map<String, dynamic>)['state'] = 'running';
    (segments.last['message'] as Map<String, dynamic>)['purpose'] =
        'commentary';
    final client = _clientForDomainState(state);
    client.cacheSessionMessages('session-1', [
      ChatMessage(
        id: 'assistant-stream',
        sessionId: 'session-1',
        role: MessageRole.assistant,
        content: partial,
        createdAt: DateTime.parse(timestamp),
      ),
    ]);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.text(partial), findsNothing);
    expect(find.text(commentary), findsOneWidget);
  });

  testWidgets('shorter v2 snapshot preserves cached streamed assistant reply', (
    tester,
  ) async {
    final state = _domainStateJson([
      _messageJson(
        id: 'user-1',
        sessionId: 'session-1',
        role: 'user',
        content: 'Inspect it',
        createdAt: '2026-05-09T10:00:00.000Z',
      ),
      _messageJson(
        id: 'assistant-1',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'Complete reply',
        createdAt: '2026-05-09T10:00:01.000Z',
      ),
    ]);
    final client = _clientForDomainState(state);
    client.cacheSessionMessages('session-1', [
      ChatMessage(
        id: 'assistant-1',
        sessionId: 'session-1',
        role: MessageRole.assistant,
        content: 'Complete reply with the final tail',
        createdAt: DateTime.parse('2026-05-09T10:00:01.000Z'),
      ),
    ]);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Complete reply with the final tail'), findsOneWidget);
    expect(find.text('Complete reply'), findsNothing);
  });

  testWidgets('session header title pops to previous route', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _sessionScreen(
                      session: _session(),
                      client: _clientForMessages(const []),
                      enableSpeechServices: false,
                    ),
                  ),
                ),
                child: const Text('Project page'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Project page'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Test Session'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('session-header-back-title')),
        matching: find.byType(InkWell),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Project page'), findsOneWidget);
    expect(find.text('Test Session'), findsNothing);
  });

  testWidgets('loads current session title from bridge on first open', (
    tester,
  ) async {
    var detailRequests = 0;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1') {
          detailRequests++;
          if (detailRequests == 1) {
            return http.Response('temporarily unavailable', 503);
          }
          return http.Response(
            jsonEncode({
              'data': {
                'session': _sessionJson(title: 'Bridge Generated Title'),
                'git_status': null,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );
    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(title: 'New session'),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.text('Bridge Generated Title'), findsOneWidget);
    expect(detailRequests, 2);
  });

  testWidgets('syncs updated session summary from parent widget', (
    tester,
  ) async {
    final client = _clientForMessages(const []);
    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(title: 'Stale Title'),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    // The domain snapshot supplies the current title before a parent update.
    expect(find.text('Test Session'), findsOneWidget);
    expect(client.peekSessions()!.single.title, 'Test Session');

    final shared = client.peekSessions()!.single.copyWith(
      title: 'Shared live title',
      updatedAt: DateTime(2026, 5, 9, 10, 0, 30),
    );
    client.syncSessionSummary(shared);
    await tester.pump();
    expect(find.text('Shared live title'), findsOneWidget);
    // A delayed detail response must not roll the shared title back.
    client.syncSessionSummary(
      shared.copyWith(
        title: 'Delayed old title',
        updatedAt: DateTime(2026, 5, 9),
      ),
    );
    await tester.pump();
    expect(find.text('Shared live title'), findsOneWidget);
    expect(client.peekSessionById(shared.id)!.title, 'Shared live title');

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(title: 'Fresh Title', status: SessionStatus.running)
              .copyWith(
                updatedAt: DateTime(2026, 5, 9, 10, 1),
                lastMessagePreview: 'Latest response',
              ),
          client: _clientForMessages(const []),
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Fresh Title'), findsOneWidget);
    expect(find.text('Stale Title'), findsNothing);
  });

  testWidgets('header and sidebar share live session titles', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1600, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final client = _clientForMessages(const []);
    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    client.syncSessionSummary(
      client.peekSessions()!.single.copyWith(
        title: 'Shared sidebar and header title',
        updatedAt: DateTime(2026, 5, 10),
      ),
    );
    await tester.pump();
    expect(find.text('Shared sidebar and header title'), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('stale message load does not overwrite newer session content', (
    tester,
  ) async {
    final sessionOneMessages = Completer<http.Response>();
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return sessionOneMessages.future;
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-2/messages') {
          return http.Response(
            jsonEncode({
              'data': {
                'messages': [
                  _messageJson(
                    id: 'assistant-2',
                    sessionId: 'session-2',
                    role: 'assistant',
                    content: 'Newest message',
                    createdAt: '2026-05-09T10:01:00.000',
                  ),
                ],
                'has_more': false,
                'next_cursor': null,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            (request.url.path == '/sessions/session-1/events' ||
                request.url.path == '/sessions/session-2/events')) {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' &&
            (request.url.path == '/sessions/session-1' ||
                request.url.path == '/sessions/session-2')) {
          final sessionId = request.url.pathSegments.last;
          return http.Response(
            jsonEncode({
              'data': {
                'session': _sessionJson(
                  id: sessionId,
                  projectId: 'project-1',
                  title: sessionId == 'session-1'
                      ? 'Session One'
                      : 'Session Two',
                ),
                'git_status': null,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );
    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(title: 'Session One'),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(
            title: 'Session Two',
          ).copyWith(id: 'session-2', updatedAt: DateTime(2026, 5, 9, 10, 1)),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Newest message'), findsOneWidget);

    sessionOneMessages.complete(
      http.Response(
        jsonEncode({
          'data': {
            'messages': [
              _messageJson(
                id: 'assistant-1',
                sessionId: 'session-1',
                role: 'assistant',
                content: 'Old message',
                createdAt: '2026-05-09T10:00:00.000',
              ),
            ],
            'has_more': false,
            'next_cursor': null,
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Newest message'), findsOneWidget);
    expect(find.text('Old message'), findsNothing);
  });

  testWidgets(
    'loads older same-session messages when latest page is polluted by another session',
    (tester) async {
      final client = BridgeClient(
        httpClient: _FakeHttpClient((request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages' &&
              !request.url.queryParameters.containsKey('before_id') &&
              !request.url.queryParameters.containsKey('after_id')) {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': [
                    _messageJson(
                      id: 'system-1',
                      sessionId: 'session-1',
                      role: 'system',
                      content: '[status] waiting',
                      createdAt: '2026-05-09T10:00:00.000',
                    ),
                    _messageJson(
                      id: 'foreign-user-1',
                      sessionId: 'session-2',
                      role: 'user',
                      content: 'Foreign user message',
                      createdAt: '2026-05-09T10:00:01.000',
                    ),
                    _messageJson(
                      id: 'foreign-assistant-1',
                      sessionId: 'session-2',
                      role: 'assistant',
                      content: 'Foreign assistant message',
                      createdAt: '2026-05-09T10:00:02.000',
                    ),
                  ],
                  'has_more': true,
                  'next_cursor': 'cursor-1',
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages' &&
              request.url.queryParameters['before_id'] == 'cursor-1') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': [
                    _messageJson(
                      id: 'user-1',
                      sessionId: 'session-1',
                      role: 'user',
                      content: 'Actual session question',
                      createdAt: '2026-05-09T09:59:00.000',
                    ),
                    _messageJson(
                      id: 'assistant-1',
                      sessionId: 'session-1',
                      role: 'assistant',
                      content: 'Actual session answer',
                      createdAt: '2026-05-09T09:59:01.000',
                    ),
                  ],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/events') {
            return http.Response(
              '',
              200,
              headers: {'content-type': 'text/event-stream'},
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1') {
            return http.Response(
              jsonEncode({
                'data': {'session': _sessionJson(), 'git_status': null},
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        }),
      );

      await tester.pumpWidget(
        _TestApp(
          home: _sessionScreen(
            session: _session(),
            client: client,
            enableSpeechServices: false,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Actual session question'), findsOneWidget);
      expect(find.text('Actual session answer'), findsOneWidget);
      expect(find.text('Foreign assistant message'), findsNothing);
    },
  );

  for (final width in [390.0, 1600.0]) {
    testWidgets(
      'session information orders plugin files and pins two documents at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        appSettingsController.debugReplaceSettings(
          AppSettings.defaults().copyWith(desktopSessionRailCollapsed: false),
        );
        final client = BridgeClient(
          httpClient: _FakeHttpClient((request) async {
            const headers = {'content-type': 'application/json'};
            switch (request.url.path) {
              case '/v2/sessions/session-1/information':
                return http.Response(
                  jsonEncode({
                    'data': {
                      'repositories': [
                        {
                          'name': 'client',
                          'path': 'apps/client',
                          'status': {
                            'branch': 'feature/ui',
                            'ahead': 2,
                            'changed_count': 3,
                          },
                        },
                        {
                          'name': 'server',
                          'path': 'apps/server',
                          'status': {'branch': 'main'},
                        },
                      ],
                      'changed_files': [
                        'lib/main.dart',
                        'docs/verification.md',
                        'docs/notes.md',
                        'README.md',
                      ],
                      'overview_sections': [
                        {
                          'plugin_id': 'openpencil',
                          'title': 'Project mockups',
                          'order': width == 390 ? 50 : 220,
                          'files': [
                            {'path': 'designs/main.op'},
                          ],
                        },
                      ],
                    },
                  }),
                  200,
                  headers: headers,
                );
              case '/workspace-agent':
                expect(request.url.queryParameters['session_id'], 'session-1');
                Map<String, Object?> task(String id, String title, String updatedAt,
                    {String sessionId = 'session-1', bool archived = false}) => {
                      'session_id': sessionId,
                      'project_id': 'project-1',
                      'archived': archived,
                      'task': {
                        'id': id,
                        'title': title,
                        'summary': 'A full task description',
                        'status': 'completed',
                        'updated_at': updatedAt,
                      },
                    };
                return http.Response(jsonEncode({'data': {
                  'scope': <String, Object?>{}, 'selected_sessions': 1, 'cached_sessions': 1,
                  'tasks': width == 390 ? [] : [
                    task('older', 'Older task', '2026-12-01T12:00:00Z'),
                    task('latest', 'Verify desktop settings', '2026-12-02T12:00:00Z'),
                    task('foreign', 'Another session task', '2026-12-03T12:00:00Z', sessionId: 'foreign'),
                    task('archived', 'Archived task', '2026-12-04T12:00:00Z', archived: true),
                  ],
                }}), 200, headers: headers);
              case '/sessions/session-1':
                return http.Response(
                  jsonEncode({
                    'data': {
                      'session': _sessionJson(
                        runtimeSessionRef: 'runtime-session-1',
                      ),
                    },
                  }),
                  200,
                  headers: headers,
                );
              case '/sessions/session-1/messages':
                return http.Response(
                  jsonEncode({'data': []}),
                  200,
                  headers: headers,
                );
              case '/sessions/session-1/events':
                return http.Response(
                  '',
                  200,
                  headers: {'content-type': 'text/event-stream'},
                );
              case '/files/info':
                return http.Response(
                  jsonEncode({
                    'data': {
                      'name': 'verification.md',
                      'size': 18,
                      'content_type': 'text/plain',
                    },
                  }),
                  200,
                  headers: headers,
                );
              case '/files':
                return http.Response('# Verification result', 200);
              default:
                return http.Response('not found', 404);
            }
          }),
        );
        addTearDown(client.dispose);
        await tester.pumpWidget(
          _TestApp(
            home: _sessionScreen(
              session: _session(runtimeSessionRef: 'runtime-session-1'),
              client: client,
              enableSpeechServices: false,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final heading = find.byKey(const Key('session-header-back-title'));
        expect(
          find.descendant(of: heading, matching: find.text('Git · 2 repositories')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: heading, matching: find.byIcon(Icons.fork_right_rounded)),
          findsOneWidget,
        );
        if (width == 390) {
          await _openSessionHeaderMenu(tester);
          await tester.tap(find.byKey(const Key('session-header-information')));
          await tester.pumpAndSettle();
        }
        expect(find.text('Git state'), findsOneWidget);
        final latestTask = find.byKey(const Key('session-latest-task'));
        expect(find.byKey(const Key('session-agent-tasks')), findsNothing);
        expect(find.text('Older task'), findsNothing);
        expect(find.text('Another session task'), findsNothing);
        expect(find.text('Archived task'), findsNothing);
        expect(find.text('A full task description'), findsNothing);
        if (width == 390) {
          expect(latestTask, findsNothing);
        } else {
          expect(find.descendant(of: latestTask, matching: find.text('Verify desktop settings')), findsOneWidget);
          expect(find.descendant(of: latestTask, matching: find.text('Completed')), findsOneWidget);
          expect(tester.getTopLeft(latestTask).dy,
              lessThan(tester.getTopLeft(find.text('Markdown changed in this session')).dy));
          final controls = find.byKey(const Key('session-rail-open-button'));
          final openStyle = tester.widget<IconButton>(controls).style!;
          expect(openStyle.side!.resolve({WidgetState.selected}), BorderSide.none);
          expect(openStyle.backgroundColor!.resolve({WidgetState.selected}), isNot(Colors.transparent));
          final collapseStyle = tester.widget<IconButton>(find.byKey(
              const Key('session-rail-collapse-button'))).style!;
          expect(collapseStyle.side!.resolve({}), BorderSide.none);
          expect(collapseStyle.backgroundColor!.resolve({}), Colors.transparent);
        }
        final overview = find.text('Project mockups');
        final beforeOrAfter = width == 390
            ? find.text('Markdown changed in this session')
            : find.text('Git state');
        expect(overview, findsOneWidget);
        expect(
          tester.getTopLeft(overview).dy,
          width == 390
              ? lessThan(tester.getTopLeft(beforeOrAfter).dy)
              : greaterThan(tester.getTopLeft(beforeOrAfter).dy),
        );
        expect(find.byKey(const Key('session-document-designs/main.op')),
            findsOneWidget);
        expect(find.text('./apps'), findsOneWidget);
        expect(find.text('feature/ui'), findsOneWidget);
        expect(find.textContaining('3 changed'), findsOneWidget);
        expect(find.text('server'), findsOneWidget);
        expect(
          find.byKey(const Key('session-rail-copy-id-button')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('session-project-ai-approval-prompt-entry')),
          findsNothing,
        );
        expect(find.text('README.md'), findsNothing);
        expect(find.text('main.dart'), findsNothing);
        await tester.tap(
          find.byKey(const Key('session-document-docs/verification.md')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('markdown-file-preview-title')),
          findsOneWidget,
        );
        expect(find.text('Verification result'), findsOneWidget);
      },
    );
  }

  for (final (width, inline) in [
    (820.0, false),
    (950.0, false),
    (1100.0, true),
  ]) {
    testWidgets('title opens session information at desktop width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      appSettingsController.debugReplaceSettings(
        AppSettings.defaults().copyWith(
          desktopSessionRailCollapsed: true,
          desktopNavigationCollapsed: false,
        ),
      );
      final client = _clientForMessages(const []);
      addTearDown(client.dispose);
      await tester.pumpWidget(
        _TestApp(
          home: _sessionScreen(
            session: _session(),
            client: client,
            enableSpeechServices: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final entry = find.byKey(const Key('session-rail-open-button'));
      final rail = find.byKey(const Key('session-information-rail'));
      expect(entry, findsOneWidget);
      expect(rail, findsNothing);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(rail, findsOneWidget);
      expect(tester.getRect(rail).right, width);
      expect(
        appSettingsController.settings.desktopSessionRailCollapsed,
        !inline,
      );
      await tester.tap(find.byKey(const Key('session-rail-collapse-button')));
      await tester.pumpAndSettle();
      expect(rail, findsNothing);
      expect(entry, findsOneWidget);
    }, variant: const TargetPlatformVariant({TargetPlatform.linux}));
  }

  testWidgets(
      'desktop session rail is collapsed by default and persists toggle',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final settingsStore = _MemoryAppSettingsStore();
    appSettingsController.debugReplaceStore(settingsStore);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages(const []),
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(appSettingsController.settings.desktopSessionRailCollapsed, isTrue);
    expect(find.byKey(const Key('session-rail-expand-button')), findsNothing);
    expect(
      find.byKey(const Key('session-rail-collapse-button')),
      findsNothing,
    );
    expect(find.text('Git state'), findsNothing);

    await _openSessionHeaderMenu(tester);
    expect(
      find.byKey(const Key('session-header-toggle-rail-button')),
      findsOneWidget,
    );
    expect(find.text('Show session details'), findsOneWidget);

    await tester
        .tap(find.byKey(const Key('session-header-toggle-rail-button')));
    await tester.pumpAndSettle();

    expect(appSettingsController.settings.desktopSessionRailCollapsed, isFalse);
    expect(jsonDecode(settingsStore.value!)['desktop_session_rail_collapsed'],
        isFalse);
    expect(
      find.byKey(const Key('session-rail-collapse-button')),
      findsOneWidget,
    );
    expect(find.text('Git state'), findsOneWidget);

    await _openSessionHeaderMenu(tester);
    expect(find.text('Hide session details'), findsOneWidget);

    await tester
        .tap(find.byKey(const Key('session-header-toggle-rail-button')));
    await tester.pumpAndSettle();

    expect(appSettingsController.settings.desktopSessionRailCollapsed, isTrue);
    expect(jsonDecode(settingsStore.value!)['desktop_session_rail_collapsed'],
        isTrue);
    expect(find.byKey(const Key('session-rail-expand-button')), findsNothing);
    expect(find.text('Git state'), findsNothing);
  });

  testWidgets('hides copy agent id actions when runtime session ref is absent',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages(const []),
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('session-rail-copy-id-button')), findsNothing);

    await _openSessionHeaderMenu(tester);
    expect(
      find.byKey(const Key('session-header-new-session-button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('session-header-copy-id-button')),
      findsNothing,
    );
  });

  testWidgets('shows copy agent id when runtime session ref arrives later',
      (tester) async {
    final session = ValueNotifier<SessionSummary>(_session());
    addTearDown(session.dispose);

    await tester.pumpWidget(
      _TestApp(
        home: ValueListenableBuilder<SessionSummary>(
          valueListenable: session,
          builder: (context, value, child) => _sessionScreen(
            session: value,
            client: _clientForMessages(const []),
            enableSpeechServices: false,
          ),
        ),
      ),
    );
    await tester.pump();
    await _openSessionHeaderMenu(tester);
    expect(
      find.byKey(const Key('session-header-copy-id-button')),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('session-header-more-button')));
    await tester.pump();

    session.value = _session(runtimeSessionRef: 'agent-thread-1');
    await tester.pump();
    await _openSessionHeaderMenu(tester);

    expect(
      find.byKey(const Key('session-header-copy-id-button')),
      findsOneWidget,
    );
  });

  testWidgets('shows copy resume command for a Codex runtime session',
      (tester) async {
    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(
            runtimeSessionRef: 'thread-123',
            model: 'gpt-5.6-sol',
          ),
          client: _clientForMessages(const []),
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await _openSessionHeaderMenu(tester);

    expect(
      find.byKey(const Key('session-header-copy-resume-command-button')),
      findsOneWidget,
    );
  });

  testWidgets(
      'session menu opens a new session page and retries creation in place',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final requests = <Map<String, dynamic>>[];
    final turnRequests = <(String, Map<String, dynamic>)>[];
    final firstCreation = Completer<void>();
    final recorder =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const recorderChannel = MethodChannel('com.llfbandit.record/messages');
    recorder.setMockMethodCallHandler(recorderChannel, (_) async => null);
    addTearDown(() => recorder.setMockMethodCallHandler(recorderChannel, null));
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        http.Response data(Object value) => http.Response(
              jsonEncode({'data': value}),
              200,
              headers: {'content-type': 'application/json'},
            );
        if (request.method == 'GET' && request.url.path == '/agents') {
          return data([
            {'id': 'codex', 'installed': true}
          ]);
        }
        if (request.method == 'GET' && request.url.path == '/projects') {
          return http.Response(
            jsonEncode({
              'data': [
                for (final project in [
                  ('other-project', 'Other Project'),
                  ('current-project', 'Current Project'),
                ])
                  {
                    'id': project.$1,
                    'name': project.$2,
                    'root_path': '/workspace/${project.$1}',
                    'updated_at': '2026-05-09T10:00:00.000Z',
                    'session_count': 0,
                  },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' && request.url.path == '/v2/sessions') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          requests.add(body);
          if (requests.length == 1) {
            await firstCreation.future;
            return http.Response('Response lost', 503);
          }
          return data(_sessionJson(
              id: body['client_session_id'] as String,
              projectId: body['project_id'] as String,
              title: 'New session ready'));
        }
        final parts = request.url.pathSegments;
        if (request.method == 'POST' && parts.last == 'turns') {
          turnRequests.add(
              (parts[2], jsonDecode(request.body) as Map<String, dynamic>));
          return data({});
        }
        if (request.method == 'GET' &&
            parts.length >= 3 &&
            parts[0] == 'v2' &&
            parts[1] == 'sessions') {
          if (parts.last == 'state') {
            final turn = turnRequests
                .where((entry) => entry.$1 == parts[2])
                .firstOrNull
                ?.$2;
            final state = _domainStateJson([
              if (turn != null)
                _messageJson(
                    id: turn['user_message_id'] as String,
                    sessionId: parts[2],
                    role: 'user',
                    content: turn['content'] as String,
                    createdAt: '2026-05-09T10:00:00.000Z'),
            ], sessionId: parts[2], status: turn == null ? 'idle' : 'running');
            if (BridgeClient.isFirstWorkSessionId(parts[2])) {
              (state['session'] as Map<String, dynamic>)['title'] =
                  'New session ready';
            }
            return data(state);
          }
          if (parts.length == 3 &&
              BridgeClient.isFirstWorkSessionId(parts[2])) {
            return data({
              'session': _sessionJson(
                  id: parts[2],
                  projectId: 'current-project',
                  title: 'New session ready'),
              'diffs': []
            });
          }
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(projectId: 'current-project'),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _openSessionHeaderMenu(tester);
    await tester
        .tap(find.byKey(const Key('session-header-new-session-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Select project'), findsNothing);
    expect(requests.single['project_id'], 'current-project');
    final id = requests.single['client_session_id'] as String;
    expect(id, startsWith('first-work-'));
    final page = find.byWidgetPredicate(
        (widget) => widget is SessionDetailScreen && widget.session.id == id);
    Finder inPage(Key key) =>
        find.descendant(of: page, matching: find.byKey(key));
    final input = inPage(const Key('session-message-input'));
    final send = inPage(const Key('session-send-button'));
    await tester.enterText(input, 'Keep this draft');
    await tester.pump();
    expect(tester.widget<TextButton>(send).onPressed, isNull);

    firstCreation.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('Response lost'), findsOneWidget);
    final originalSettings = appSettingsController.settings;
    addTearDown(
        () => appSettingsController.debugReplaceSettings(originalSettings));
    appSettingsController.debugReplaceSettings(originalSettings.copyWith(
      compressAssistantReplies: !originalSettings.compressAssistantReplies,
    ));
    final retry = find.widgetWithText(TextButton, 'Retry');
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(requests, hasLength(2));
    expect(requests.first, requests.last);
    expect(find.text('New session ready'), findsOneWidget);
    expect(tester.widget<TextField>(input).controller!.text, 'Keep this draft');
    expect(client.peekSessionById(id), isNull);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(turnRequests.single.$1, id);
    expect(turnRequests.single.$2['content'], 'Keep this draft');
    expect(client.peekSessionById(id)?.status, SessionStatus.running);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 7));
    client.dispose();
  });

  testWidgets('pressing enter sends the current draft on desktop',
      (tester) async {
    final sentBodies = <Map<String, dynamic>>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/cancel') {
          return http.Response(
            jsonEncode({
              'data': {'ok': true}
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sentBodies.add(body);
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:00.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byType(TextField);
    await tester.tap(input);
    await tester.pump();
    await tester.enterText(input, 'Hello from enter');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(sentBodies, hasLength(1));
    expect(sentBodies.single['content'], 'Hello from enter');
    expect(sentBodies.single['input_mode'], 'text');
    expect(sentBodies.single['client_message_id'], isA<String>());
    expect(sentBodies.single.containsKey('system_prompt'), isFalse);
  },
      variant: const TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.linux,
      }));

  testWidgets('same-content pending messages keep server ordering stable',
      (tester) async {
    final sendBodies = <Map<String, dynamic>>[];
    final firstSendCompleter = Completer<http.Response>();
    final secondSendCompleter = Completer<http.Response>();
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': const [],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/sessions/session-1/messages') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            sendBodies.add(body);
            if (sendBodies.length == 1) {
              return firstSendCompleter.future;
            }
            return secondSendCompleter.future;
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.enterText(input, 'Same text');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();

    await tester.enterText(input, 'Same text');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();

    expect(sendBodies, hasLength(1));
    expect(sendBodies[0]['client_message_id'], isA<String>());

    firstSendCompleter.complete(
      http.Response(
        jsonEncode({
          'data': {
            'user_message': _messageJson(
              id: 'server-user-1',
              sessionId: 'session-1',
              role: 'user',
              content: 'Same text',
              createdAt: '2026-05-09T10:00:00.000',
            ),
            'reply': _messageJson(
              id: 'server-reply-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: '',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'session.updated',
            'payload': {'status': 'idle'},
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(sendBodies, hasLength(2));
    expect(sendBodies[1]['client_message_id'], isA<String>());
    expect(
      sendBodies[0]['client_message_id'],
      isNot(sendBodies[1]['client_message_id']),
    );

    secondSendCompleter.complete(
      http.Response(
        jsonEncode({
          'data': {
            'user_message': _messageJson(
              id: 'server-user-2',
              sessionId: 'session-1',
              role: 'user',
              content: 'Same text',
              createdAt: '2026-05-09T10:00:02.000',
            ),
            'reply': _messageJson(
              id: 'server-reply-2',
              sessionId: 'session-1',
              role: 'assistant',
              content: '',
              createdAt: '2026-05-09T10:00:03.000',
            ),
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Same text'), findsNWidgets(2));

    await events.close();
  }, skip: true); // Replaced by stable v2 turn and user-message IDs.

  testWidgets('image picker submits an image reference without typed text', (tester) async {
    final photo = await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('omni-code-test-');
      final file = File('${dir.path}/photo.png');
      await file.writeAsBytes([1, 2, 3]);
      return file;
    });
    final sentBodies = <Map<String, dynamic>>[];
    final uploadedPaths = <String>[];
    final client = _UploadingBridgeClient(
      uploadHandler: (path) async {
        uploadedPaths.add(path);
        return const BridgeUploadResponse(
          id: 'uuid-photo.png',
          fileName: 'photo.png',
          contentType: 'image/png',
          sizeBytes: 12345,
          url: '/uploads/uuid-photo.png',
          absoluteUrl: 'http://127.0.0.1:8787/uploads/uuid-photo.png',
          localPath: '/tmp/uuid-photo.png',
        );
      },
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sentBodies.add(body);
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-image-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:00.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-image-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
          pickImages: () async => [photo!.path],
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('session-pending-image-strip')), findsNothing);

    await tester.tap(find.byKey(const Key('session-image-picker-button')));
    await tester.pump();

    expect(
        find.byKey(const Key('session-pending-image-strip')), findsOneWidget);

    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    for (var i = 0; i < 20 && sentBodies.isEmpty; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(sentBodies, hasLength(1));
    expect(uploadedPaths, [photo!.path]);
    expect(sentBodies.single['content'], '[Image1]\n\n![photo.png](/tmp/uuid-photo.png)');
    expect(sentBodies.single['input_mode'], 'text');
    expect(find.byKey(const Key('session-pending-image-strip')), findsNothing);
  });

  testWidgets('text and picked images send together', (tester) async {
    final files = await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('omni-code-test-');
      final photo = File('${dir.path}/photo.png');
      final report = File('${dir.path}/report.pdf');
      await photo.writeAsBytes([1, 2, 3]);
      await report.writeAsBytes([4, 5, 6]);
      return [photo, report];
    });
    final sentBodies = <Map<String, dynamic>>[];
    var uploadCount = 0;
    final uploadedPaths = <String>[];
    final client = _UploadingBridgeClient(
      uploadHandler: (path) async {
        uploadedPaths.add(path);
        uploadCount += 1;
        final fileName = uploadCount == 1 ? 'photo.png' : 'report.pdf';
        final contentType = uploadCount == 1 ? 'image/png' : 'application/pdf';
        return BridgeUploadResponse(
          id: 'uuid-$fileName',
          fileName: fileName,
          contentType: contentType,
          sizeBytes: uploadCount,
          url: '/uploads/uuid-$fileName',
          absoluteUrl: 'http://127.0.0.1:8787/uploads/uuid-$fileName',
          localPath: '/tmp/uuid-$fileName',
        );
      },
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sentBodies.add(body);
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-image-2',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:00.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-image-2',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
          pickImages: () async => files!.map((file) => file.path).toList(),
        ),
      ),
    );
    await tester.pump();

    await tester.enterText(
      find.byKey(const Key('session-message-input')),
      'Please inspect these images',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-image-picker-button')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    for (var i = 0; i < 20 && sentBodies.isEmpty; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(sentBodies, hasLength(1));
    expect(
      sentBodies.single['content'],
      'Please inspect these images[Image1][File1]\n\n'
      '![photo.png](/tmp/uuid-photo.png)\n'
      '[report.pdf](/tmp/uuid-report.pdf)',
    );
    expect(uploadCount, 2);
    expect(uploadedPaths, files!.map((file) => file.path).toList());
  });

  testWidgets('pasted file path is inserted as text', (tester) async {
    final files = await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('omni-code-test-');
      final report = File('${dir.path}/report.pdf');
      await report.writeAsBytes([4, 5, 6]);
      return [report];
    });
    final sentBodies = <Map<String, dynamic>>[];
    var uploadCount = 0;
    final client = _UploadingBridgeClient(
      uploadHandler: (path) async {
        uploadCount += 1;
        return const BridgeUploadResponse(
          id: 'uuid-report.pdf',
          fileName: 'report.pdf',
          contentType: 'application/pdf',
          sizeBytes: 3,
          url: '/uploads/uuid-report.pdf',
          absoluteUrl: 'http://127.0.0.1:8787/uploads/uuid-report.pdf',
        );
      },
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sentBodies.add(body);
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-file-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:00.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-file-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
          readClipboardText: () async => files!.single.path,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('session-message-input')));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    expect(find.byKey(const Key('session-pending-image-strip')), findsNothing);

    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    for (var i = 0; i < 20 && sentBodies.isEmpty; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(uploadCount, 0);
    expect(sentBodies.single['content'], files!.single.path);
  });

  testWidgets('pasted plain text with slash is not treated as file',
      (tester) async {
    final sentBodies = <Map<String, dynamic>>[];
    var uploadCount = 0;
    final client = _UploadingBridgeClient(
      uploadHandler: (path) async {
        uploadCount += 1;
        return const BridgeUploadResponse(
          id: 'unexpected-upload',
          fileName: 'unexpected.txt',
          contentType: 'text/plain',
          sizeBytes: 3,
          url: '/uploads/unexpected-upload',
          absoluteUrl: 'http://127.0.0.1:8787/uploads/unexpected-upload',
        );
      },
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sentBodies.add(body);
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-text-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:00.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-text-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
          readClipboardText: () async => '随便粘贴一点文本 / 不是文件路径',
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('session-message-input')));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    expect(find.byKey(const Key('session-pending-image-strip')), findsNothing);

    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    for (var i = 0; i < 20 && sentBodies.isEmpty; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(uploadCount, 0);
    expect(
      sentBodies.single['content'],
      '随便粘贴一点文本 / 不是文件路径',
    );
  });

  testWidgets('pasted image attachment is queued and uploaded', (tester) async {
    final files = await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('omni-code-test-');
      final image = File('${dir.path}/clipboard.png');
      await image.writeAsBytes([1, 2, 3]);
      return [image];
    });
    final sentBodies = <Map<String, dynamic>>[];
    var uploadCount = 0;
    final client = _UploadingBridgeClient(
      uploadHandler: (path) async {
        uploadCount += 1;
        expect(path, files!.single.path);
        return const BridgeUploadResponse(
          id: 'uuid-clipboard.png',
          fileName: 'clipboard.png',
          contentType: 'image/png',
          sizeBytes: 3,
          url: '/uploads/uuid-clipboard.png',
          absoluteUrl: 'http://127.0.0.1:8787/uploads/uuid-clipboard.png',
          localPath: '/tmp/uuid-clipboard.png',
        );
      },
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sentBodies.add(body);
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-clipboard-image-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:00.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-clipboard-image-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
          readClipboardAttachments: () async =>
              files!.map((file) => file.path).toList(),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('session-message-input')));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    expect(
        find.byKey(const Key('session-pending-image-strip')), findsOneWidget);

    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    for (var i = 0; i < 20 && sentBodies.isEmpty; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(uploadCount, 1);
    expect(sentBodies.single['content'],
        '[Image1]\n\n![clipboard.png](/tmp/uuid-clipboard.png)');
  });

  testWidgets('slash input shows command suggestions', (tester) async {
    var commandRequests = 0;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/agents/commands') {
          commandRequests++;
          if (commandRequests == 1) {
            return http.Response('temporarily unavailable', 503);
          }
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'kind': 'codex',
                  'commands': [
                    {
                      'name': '/review',
                      'description': 'Review the diff',
                      'aliases': ['/rev'],
                    },
                    {
                      'name': '/summarize',
                      'description': 'Summarize the current changes',
                    },
                    for (var index = 0; index < 8; index += 1)
                      {
                        'name': '/command-$index',
                        'description':
                            'A detailed description for command $index.',
                      },
                  ],
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('session-message-input')));
    await tester.enterText(find.byKey(const Key('session-message-input')), '/');
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(
        find.byKey(const Key('session-command-suggestions')), findsOneWidget);
    expect(find.text('/review'), findsOneWidget);
    expect(find.text('Review the diff'), findsOneWidget);
    expect(find.text('/summarize'), findsOneWidget);
    expect(commandRequests, 2);
    final panel = find.byKey(const Key('session-command-suggestions'));
    expect(tester.getSize(panel).height, lessThanOrEqualTo(280));
    expect(
      find.descendant(of: panel, matching: find.byType(Scrollable)),
      findsOneWidget,
    );
  });

  testWidgets('command suggestions overlay does not change composer height',
      (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/agents/commands') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'kind': 'codex',
                  'commands': [
                    {
                      'name': '/review',
                      'description': 'Review the diff',
                    },
                  ],
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final composer = find.byKey(const Key('session-message-composer'));
    final input = find.byKey(const Key('session-message-input'));

    await tester.tap(input);
    await tester.pump();
    final expandedHeight = tester.getSize(composer).height;

    await tester.enterText(input, '/');
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(
      tester.getSize(composer).height,
      expandedHeight,
    );
    expect(
      find.byKey(const Key('session-command-suggestions')),
      findsOneWidget,
    );
  });

  testWidgets('bare dollar opens the slash command popup and supports selection',
      (tester) async {
    final desktop = defaultTargetPlatform == TargetPlatform.linux;
    final stalled = Completer<http.Response>();
    final refreshed = Completer<http.Response>();
    var requests = 0;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.url.path == '/agents/commands') {
          if (++requests == 1) return stalled.future;
          return refreshed.future;
        }
        if (request.url.path == '/sessions/session-1/messages') {
          return _skillFixtureResponse([]);
        }
        if (request.url.path == '/sessions/session-1/events') {
          return http.Response('', 200,
              headers: {'content-type': 'text/event-stream'});
        }
        return http.Response('not found', 404);
      }),
    );
    await tester.pumpWidget(_TestApp(
      home: _sessionScreen(
        session: _session(),
        client: client,
        enableSpeechServices: false,
      ),
    ));
    await tester.pump();
    expect(requests, 1);

    final input = find.byKey(const Key('session-message-input'));
    final panel = find.byKey(const Key('session-command-suggestions'));
    final skeleton = find.byKey(const Key('skill-suggestions-skeleton'));
    final field = tester.widget<TextField>(input);
    await tester.enterText(input, r'$');
    await tester.pump();
    await tester.pump();
    expect(panel, findsOneWidget);
    expect(skeleton, findsOneWidget);
    expect(requests, 1);
    if (desktop) {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(field.controller!.text, r'$');
    }

    await tester.pump(const Duration(seconds: 8));
    await tester.pump();
    expect(find.text('Could not load skills'), findsOneWidget);
    expect(skeleton, findsNothing);
    await tester.pump(const Duration(seconds: 6));
    expect(requests, 1);
    await tester.tap(find.descendant(of: panel, matching: find.text('Retry')));
    await tester.pump();
    expect(requests, 2);
    expect(skeleton, findsOneWidget);
    stalled.complete(_skillFixtureResponse([]));

    refreshed.complete(_skillFixtureResponse([
      {
        'kind': 'codex',
        'commands': [
          {'name': r'$design-draft'},
          {'name': r'$openpencil-design'},
          {'name': '/review'},
        ],
      },
    ]));
    await tester.pump();
    await tester.pump();
    expect(
      find.descendant(of: panel, matching: find.text('/review')),
      findsNothing,
    );
    await tester.tap(
      find.text(r'$design-draft'),
      kind: desktop ? PointerDeviceKind.mouse : PointerDeviceKind.touch,
    );
    await tester.pump();
    expect(field.controller!.text, r'$design-draft ');
    expect(field.focusNode!.hasFocus, isTrue);
    expect(panel, findsNothing);

    if (!desktop) return;
    await tester.enterText(input, r'$missing');
    await tester.pump();
    await tester.pump();
    expect(find.text('No matching skills'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(panel, findsNothing);

    await tester.enterText(input, r'$');
    await tester.pump();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(field.controller!.text, r'$openpencil-design ');
    expect(panel, findsNothing);
  },
      variant: const TargetPlatformVariant({
        TargetPlatform.linux,
        TargetPlatform.android,
      }));

  for (final agent in ['codex', 'claude_code', 'open_code', 'acp', 'pi']) {
    testWidgets('dollar input applies preloaded skills for $agent',
        (tester) async {
      var commandRequestCount = 0;
      final client = BridgeClient(
        httpClient: _FakeHttpClient((request) async {
          if (request.url.path == '/sessions/session-1/messages') {
            return _skillFixtureResponse([]);
          }
          if (request.url.path == '/sessions/session-1/events') {
            return http.Response('', 200,
                headers: {'content-type': 'text/event-stream'});
          }
          if (request.url.path == '/v2/sessions/session-1/pi-commands') {
            return _skillFixtureResponse([
              {'name': '/extension', 'description': 'Pi extension command'},
            ]);
          }
          if (request.url.path == '/agents/commands') {
            commandRequestCount += 1;
            expect(request.url.queryParameters, {'session_id': 'session-1'});
            return _skillFixtureResponse([
              {
                'kind': 'custom',
                'commands': [
                  {'name': r'$design-unrelated', 'description': 'Other agent'},
                ],
              },
              {
                'kind': agent,
                'commands': [
                  {'name': r'$design-draft', 'description': 'Create a draft'},
                  {'name': '/review', 'description': 'Review changes'},
                ],
              },
            ]);
          }
          return http.Response('not found', 404);
        }),
      );

      await tester.pumpWidget(_TestApp(
        home: _sessionScreen(
          session: _session(agentId: agent),
          client: client,
          enableSpeechServices: false,
        ),
      ));
      await tester.pump();

      final input = find.byKey(const Key('session-message-input'));
      Future<void> verifyPiExtensionCommand() async {
        await tester.enterText(input, '/ext');
        await tester.pump();
        await tester.pump();
        expect(find.text('/extension'), findsOneWidget);
      }

      if (agent == 'pi') await verifyPiExtensionCommand();
      await tester.enterText(input, r'$design-wip Keep the task');
      await tester.pump();
      expect(find.text(r'$design-draft'), findsNothing);

      final controller = tester.widget<TextField>(input).controller!;
      controller.selection = const TextSelection.collapsed(offset: 4);
      await tester.pump();
      await tester.pump();
      expect(commandRequestCount, 1);
      expect(find.text(r'$design-draft'), findsOneWidget);
      expect(find.text(r'$design-unrelated'), findsNothing);
      expect(find.text('/review'), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(controller.text, r'$design-draft Keep the task');
      expect(controller.selection.baseOffset, r'$design-draft '.length);
      expect(find.text(r'$design-draft'), findsNothing);

      if (agent == 'pi') await verifyPiExtensionCommand();
    }, variant: const TargetPlatformVariant({TargetPlatform.linux}));
  }

  testWidgets('draft skill lookup yields to the created session catalog',
      (tester) async {
    final draftCommands = Completer<http.Response>();
    final createSession = Completer<SessionSummary>();
    final queries = <Map<String, String>>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.url.path == '/agents/commands') {
          final query = request.url.queryParameters;
          queries.add(query);
          if (query.containsKey('project_id')) return draftCommands.future;
          return _skillFixtureResponse([
            {
              'kind': 'open_code',
              'commands': [
                {'name': r'$design-draft', 'description': 'Session skill'},
              ],
            },
          ]);
        }
        if (request.url.path == '/sessions/session-1/messages') {
          return _skillFixtureResponse([]);
        }
        if (request.url.path == '/sessions/session-1/events') {
          return http.Response('', 200,
              headers: {'content-type': 'text/event-stream'});
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(_TestApp(
      home: SessionDetailScreen(
        session: _session(id: 'draft-session', agentId: 'open_code'),
        client: client,
        enableSpeechServices: false,
        sessionInitializer: () => createSession.future,
      ),
    ));
    await tester.pump();
    expect(queries, [
      {'project_id': 'project-1', 'agent': 'open_code'},
    ]);

    final input = find.byKey(const Key('session-message-input'));
    await tester.enterText(input, r'$design');
    createSession.complete(_session(agentId: 'open_code'));
    await tester.pump();
    await tester.pump();
    expect(queries, [
      {'project_id': 'project-1', 'agent': 'open_code'},
      {'session_id': 'session-1'},
    ]);
    expect(find.text(r'$design-draft'), findsOneWidget);

    draftCommands.complete(_skillFixtureResponse([
      {
        'kind': 'open_code',
        'commands': [
          {'name': r'$design-stale', 'description': 'Draft skill'},
        ],
      },
    ]));
    await tester.pump();
    expect(find.text(r'$design-draft'), findsOneWidget);
    expect(find.text(r'$design-stale'), findsNothing);
  });

  testWidgets('anchored overlay flips above when bottom space is tight',
      (tester) async {
    final targetKey = GlobalKey();

    await tester.pumpWidget(
      _TestApp(
        home: Scaffold(
          body: _AnchoredOverlayTestHost(
            targetKey: targetKey,
            child: Container(
              key: const Key('anchored-overlay-test-panel'),
              height: 120,
              color: Colors.red,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    final targetRect = tester.getRect(find.byKey(targetKey));
    final panelRect =
        tester.getRect(find.byKey(const Key('anchored-overlay-test-panel')));

    expect(panelRect.bottom, lessThanOrEqualTo(targetRect.top));
  });

  testWidgets('anchored overlay keeps tight gap above for short content',
      (tester) async {
    final targetKey = GlobalKey();

    await tester.pumpWidget(
      _TestApp(
        home: Scaffold(
          body: _AnchoredOverlayTestHost(
            targetKey: targetKey,
            child: Container(
              key: const Key('anchored-overlay-short-test-panel'),
              height: 36,
              color: Colors.blue,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    final targetRect = tester.getRect(find.byKey(targetKey));
    final panelRect = tester.getRect(
      find.byKey(const Key('anchored-overlay-short-test-panel')),
    );

    expect(targetRect.top - panelRect.bottom, AppSpacing.compact);
  });

  testWidgets('anchored overlay aligns to target right edge near screen edge',
      (tester) async {
    final targetKey = GlobalKey();

    await tester.pumpWidget(
      _TestApp(
        home: Scaffold(
          body: _AnchoredOverlayTestHost(
            targetKey: targetKey,
            alignment: Alignment.bottomRight,
            child: Container(
              key: const Key('anchored-overlay-right-edge-test-panel'),
              height: 60,
              color: Colors.green,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    final targetRect = tester.getRect(find.byKey(targetKey));
    final panelRect = tester.getRect(
      find.byKey(const Key('anchored-overlay-right-edge-test-panel')),
    );

    expect(panelRect.right, 800 - AppSpacing.screenX);
    expect(panelRect.right, lessThanOrEqualTo(targetRect.right));
    expect(panelRect.left, greaterThanOrEqualTo(AppSpacing.screenX));
  });

  testWidgets('anchored overlay prefers target width before max width',
      (tester) async {
    final targetKey = GlobalKey();

    await tester.pumpWidget(
      _TestApp(
        home: Scaffold(
          body: _AnchoredOverlayTestHost(
            targetKey: targetKey,
            child: Container(
              key: const Key('anchored-overlay-width-test-panel'),
              height: 60,
              color: Colors.orange,
            ),
            overlayBuilder: (targetKey, child) => AnchoredOverlayPanel(
              targetKey: targetKey,
              maxWidth: 760,
              child: child,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    final targetRect = tester.getRect(find.byKey(targetKey));
    final panelRect = tester.getRect(
      find.byKey(const Key('anchored-overlay-width-test-panel')),
    );

    expect(panelRect.width, 240);
    expect(panelRect.width, lessThan(760));
    expect(panelRect.width, greaterThanOrEqualTo(targetRect.width));
  });

  testWidgets('pressing enter accepts selected command suggestion',
      (tester) async {
    final sentBodies = <Map<String, dynamic>>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/agents/commands') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'kind': 'codex',
                  'commands': [
                    {
                      'name': '/review',
                      'description': 'Review the diff',
                    },
                  ],
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          sentBodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: '/review',
                  createdAt: '2026-05-09T10:00:00.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.tap(input);
    await tester.enterText(input, '/');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    expect(tester.widget<TextField>(input).controller!.text, '/review ');
    expect(sentBodies, isEmpty);
  },
      variant:
          const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.linux}));

  testWidgets('at input shows file suggestions', (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/agents/commands') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/files/completions') {
          expect(request.url.queryParameters['prefix'], 'lib/src/scr');
          expect(request.url.queryParameters['session_id'], 'session-1');
          return http.Response(
            jsonEncode({
              'data': [
                {'path': 'lib/src/screens/', 'is_dir': true},
                {
                  'path': 'lib/src/screens/session_detail_screen.dart',
                  'is_dir': false,
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.tap(input);
    await tester.enterText(input, 'open @lib/src/scr');
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('session-file-suggestions')), findsOneWidget);
    expect(find.text('lib/src/screens/'), findsOneWidget);
    expect(
      find.text('lib/src/screens/session_detail_screen.dart'),
      findsOneWidget,
    );
  });

  testWidgets('at input filters broad file suggestions locally', (
    tester,
  ) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/agents/commands') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/files/completions') {
          return http.Response(
            jsonEncode({
              'data': [
                {'path': 'README.md', 'is_dir': false},
                {'path': 'lib/', 'is_dir': true},
                {'path': 'lib/src/screens/', 'is_dir': true},
                {'path': 'assets/app-icon.svg', 'is_dir': false},
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.tap(input);
    await tester.enterText(input, 'open @lib');
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('session-file-suggestions')), findsOneWidget);
    expect(find.text('lib/'), findsOneWidget);
    expect(find.text('lib/src/screens/'), findsOneWidget);
    expect(find.text('README.md'), findsNothing);
    expect(find.text('assets/app-icon.svg'), findsNothing);
  });

  testWidgets('bare at shows root file suggestions', (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/agents/commands') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/files/completions') {
          expect(request.url.queryParameters['prefix'], '');
          expect(request.url.queryParameters['session_id'], 'session-1');
          return http.Response(
            jsonEncode({
              'data': [
                {'path': 'lib/', 'is_dir': true},
                {'path': 'README.md', 'is_dir': false},
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.tap(input);
    await tester.enterText(input, '@');
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('session-file-suggestions')), findsOneWidget);
    expect(find.text('lib/'), findsOneWidget);
    expect(find.text('README.md'), findsOneWidget);
  });

  testWidgets('dot-prefixed at input shows hidden file suggestions', (
    tester,
  ) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/agents/commands') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/files/completions') {
          expect(request.url.queryParameters['prefix'], '.');
          return http.Response(
            jsonEncode({
              'data': [
                {'path': '.github/', 'is_dir': true},
                {'path': '.gitignore', 'is_dir': false},
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.tap(input);
    await tester.enterText(input, '@.');
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('session-file-suggestions')), findsOneWidget);
    expect(find.text('.github/'), findsOneWidget);
    expect(find.text('.gitignore'), findsOneWidget);
  });

  testWidgets('inline at text does not show file suggestions', (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/agents/commands') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/files/completions') {
          fail('should not request file completions for inline @ text');
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.tap(input);
    await tester.enterText(input, 'email foo@bar');
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('session-file-suggestions')), findsNothing);
  });

  testWidgets('pressing enter accepts selected file suggestion',
      (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/agents/commands') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/files/completions') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'path': 'lib/src/screens/session_detail_screen.dart',
                  'is_dir': false,
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.tap(input);
    await tester.enterText(input, 'open @lib/src/scr');
    await tester.pump();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    expect(
      tester.widget<TextField>(input).controller!.text,
      'open @lib/src/screens/session_detail_screen.dart',
    );
  },
      variant:
          const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.linux}));

  testWidgets('composer focus stays in input after send', (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: 'Focus flow',
                  createdAt: '2026-05-09T10:00:00.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.enterText(
      input,
      'Focus flow',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    await tester.pump();

    expect(_primaryFocusIsWithin(tester, input), isTrue);
  });

  testWidgets('composer focus returns to input when reply finishes',
      (tester) async {
    final events = StreamController<List<int>>();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({'data': []}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'user_message': _messageJson(
                    id: 'server-user-1',
                    sessionId: 'session-1',
                    role: 'user',
                    content: 'Focus flow',
                    createdAt: '2026-05-09T10:00:00.000',
                  ),
                  'reply': _messageJson(
                    id: 'server-reply-1',
                    sessionId: 'session-1',
                    role: 'assistant',
                    content: '',
                    createdAt: '2026-05-09T10:00:01.000',
                  ),
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.enterText(
      input,
      'Focus flow',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    await tester.pump();

    expect(_primaryFocusIsWithin(tester, input), isTrue);

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'session.updated',
            'payload': {'status': 'idle'},
          }
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'session-message-input-focus',
    );

    await events.close();
  }, skip: true); // Legacy message_snapshot fixture; v2 applies atomic turns.

  testWidgets(
      'session_status without assistant messages does not break later updates',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': [
                    _messageJson(
                      id: 'user-1',
                      sessionId: 'session-1',
                      role: 'user',
                      content: 'Only user message',
                      createdAt: '2026-05-09T10:00:00.000',
                    ),
                  ],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Only user message'), findsOneWidget);

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'session.updated',
            'payload': {'status': 'idle'},
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Latest assistant reply',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Only user message'), findsOneWidget);
    expect(find.text('Latest assistant reply'), findsOneWidget);

    await events.close();
  });

  testWidgets('streamed delta preserves existing visible messages',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': [
                    _messageJson(
                      id: 'user-1',
                      sessionId: 'session-1',
                      role: 'user',
                      content: 'Existing user message',
                      createdAt: '2026-05-09T10:00:00.000',
                    ),
                  ],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Existing user message'), findsOneWidget);

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-1',
              'content': 'First part',
            },
          },
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-1',
              'content': 'First part and second part',
            },
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Existing user message'), findsOneWidget);
    expect(find.text('First part and second part'), findsOneWidget);
    final markdown = find.descendant(
      of: find.byKey(const ValueKey('assistant-message-bubble-assistant-1')),
      matching: find.bySubtype<MarkdownBody>(),
    );
    expect(markdown, findsOneWidget);
    expect(tester.widget<MarkdownBody>(markdown).data,
        'First part and second part');

    await events.close();
  });

  for (final width in [900.0, 1600.0]) {
    testWidgets(
        'SSE text keeps page chrome and existing markdown stable at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final events = StreamController<List<int>>.broadcast();
      Map<String, dynamic> snapshot(int revision, {String status = 'running'}) {
        final state = _domainStateJson([
          _messageJson(
              id: 'user-1',
              sessionId: 'session-1',
              role: 'user',
              content: 'Keep this question visible',
              createdAt: '2026-05-09T10:00:00.000Z'),
          _messageJson(
              id: 'stable-answer',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Earlier reply stays visible',
              createdAt: '2026-05-09T10:00:01.000Z'),
          _messageJson(
              id: 'live-answer',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Stream $revision\n\n'
                  ':codex-file-citation{path="/tmp/drawing.pdf" '
                  '${status == 'running' ? 'purpose=' : 'purpose="output"}'}',
              createdAt: '2026-05-09T10:00:02.000Z')
            ..['state'] = status == 'running' ? 'running' : 'completed',
        ], cursor: revision, status: status, stableTurnIds: true);
        (state['session'] as Map)
          ..['version'] = revision + 1
          ..['updated_at'] = '2026-05-09T10:00:0${revision + 2}.000Z';
        ((state['turns'] as List).single as Map)['version'] = revision + 1;
        return state;
      }

      final client = BridgeClient(
          httpClient: _StreamingEventHttpClient(
              events: events.stream,
              handler: (request) async {
                if (request.url.path == '/v2/sessions/session-1/state') {
                  return http.Response(jsonEncode({'data': snapshot(0)}), 200,
                      headers: {'content-type': 'application/json'});
                }
                return http.Response('not found', 404);
              }));
      await tester.pumpWidget(_TestApp(
          home: _sessionScreen(
              session: _session().copyWith(status: SessionStatus.running),
              client: client,
              enableSpeechServices: false)));
      await tester.pump();
      await tester.pump();
      final input = find.byKey(const Key('session-message-input'));
      await tester.enterText(input, 'Keep my draft');
      await tester.pump(const Duration(milliseconds: 200));
      final field = tester.widget<TextField>(input);
      field.controller!.selection = const TextSelection.collapsed(offset: 4);
      await tester.pump();
      final chrome = tester
          .widget<AppNavigationScaffold>(find.byType(AppNavigationScaffold));
      final markdown = find.descendant(
          of: find
              .byKey(const ValueKey('assistant-message-bubble-stable-answer')),
          matching: find.bySubtype<MarkdownBody>());
      final existingMarkdown = tester.widget<MarkdownBody>(markdown);
      final cacheRevision = client.sessionCacheRevision.value;
      final scrollable = find.descendant(
          of: find.byType(ListView).first, matching: find.byType(Scrollable));
      final scrollPosition = tester.state<ScrollableState>(scrollable).position;
      final scrollOffset = scrollPosition.pixels;
      for (var revision = 1; revision <= 3; revision++) {
        final state = snapshot(revision);
        events.add(utf8.encode('id: $revision\ndata: ${jsonEncode({
              'event_id': revision,
              'event_type': 'message.updated',
              'payload': {
                'session': state['session'],
                'turn': (state['turns'] as List).single,
              },
            })}\n\n'));
        await tester.pump();
        await tester.pump();
        expect(find.text('Stream $revision'), findsOneWidget);
        expect(find.textContaining(':codex-file-citation'), findsNothing);
        expect(
            tester.widget<AppNavigationScaffold>(
                find.byType(AppNavigationScaffold)),
            same(chrome));
        expect(tester.widget<TextField>(input), same(field));
        expect(tester.widget<MarkdownBody>(markdown), same(existingMarkdown));
        expect(field.controller!.text, 'Keep my draft');
        expect(field.controller!.selection.baseOffset, 4);
        expect(field.focusNode!.hasFocus, isTrue);
        expect(scrollPosition.pixels, closeTo(scrollOffset, 0.5));
        expect(client.sessionCacheRevision.value, cacheRevision);
        expect(find.byKey(const Key('session-chat-skeleton')), findsNothing);
      }
      final completed = snapshot(4, status: 'idle');
      events.add(utf8.encode('id: 4\ndata: ${jsonEncode({
            'event_id': 4,
            'event_type': 'turn.status_changed',
            'payload': {
              'session': completed['session'],
              'turn': (completed['turns'] as List).single,
            },
          })}\n\n'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Stream 4'), findsOneWidget);
      expect(find.text('drawing.pdf'), findsOneWidget);
      expect(find.byKey(const Key('session-stop-reply-button')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await events.close();
      client.dispose();
    });
  }

  for (final width in [900.0, 1600.0]) {
    testWidgets(
        'reused provider message IDs stay visible across turns at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final events = StreamController<List<int>>.broadcast();
      Map<String, dynamic> snapshot(int revision) {
        final messages = _conversationMessages(3);
        // Imported provider history can repeat a reply ID in adjacent turns.
        messages[1]
          ..['id'] = 'shared-provider-reply'
          ..['content'] = 'Imported reply';
        messages[3]
          ..['id'] = 'shared-provider-reply'
          ..['content'] = 'Imported reply';
        messages.last['content'] = 'Live reply $revision';
        final state = _domainStateJson(messages,
            status: 'running', cursor: revision, stableTurnIds: true);
        ((state['turns'] as List).last as Map)['version'] = revision + 1;
        return state;
      }

      final client = BridgeClient(
          httpClient: _StreamingEventHttpClient(
              events: events.stream,
              handler: (request) async {
                if (request.url.path == '/v2/sessions/session-1/state') {
                  return http.Response(jsonEncode({'data': snapshot(0)}), 200,
                      headers: {'content-type': 'application/json'});
                }
                return http.Response('not found', 404);
              }));
      await tester.pumpWidget(_TestApp(
          home: _sessionScreen(
              session: _session().copyWith(status: SessionStatus.running),
              client: client,
              enableSpeechServices: false)));
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      final replies = find.byKey(
          const ValueKey('assistant-message-bubble-shared-provider-reply'));
      expect(replies.hitTestable(), findsNWidgets(2));
      final markdown =
          find.descendant(of: replies, matching: find.bySubtype<MarkdownBody>());
      final originalMarkdown =
          tester.widgetList<MarkdownBody>(markdown).toList();
      for (var revision = 1; revision <= 2; revision++) {
        final state = snapshot(revision);
        events.add(utf8.encode('id: $revision\ndata: ${jsonEncode({
              'event_id': revision,
              'event_type': 'message.updated',
              'payload': {
                'session': state['session'],
                'turn': (state['turns'] as List).last,
              },
            })}\n\n'));
        await tester.pump();
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('Live reply $revision').hitTestable(), findsOneWidget);
        expect(replies.hitTestable(), findsNWidgets(2));
        expect(tester.widgetList<MarkdownBody>(markdown).toList(),
            orderedEquals(originalMarkdown));
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await events.close();
      client.dispose();
    });
  }

  testWidgets('hovering assistant message shows raw markdown copy button',
      (tester) async {
    String? copiedText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText =
              (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });
    const markdown = '**Bold**\n\n- first\n- second';
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': {
                'messages': [
                  _messageJson(
                    id: 'assistant-1',
                    sessionId: 'session-1',
                    role: 'assistant',
                    content: markdown,
                    createdAt: '2026-05-09T10:00:00.000',
                  ),
                ],
                'has_more': false,
                'next_cursor': null,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(_TestApp(
      home: _sessionScreen(
        session: _session(),
        client: client,
        enableSpeechServices: false,
      ),
    ));
    await tester.pump();
    await tester.pump();

    final bubble = find.byKey(
      const ValueKey('assistant-message-bubble-assistant-1'),
    );
    final copyButton = find.byKey(
      const ValueKey('assistant-message-copy-markdown-assistant-1'),
    );
    expect(copyButton, findsNothing);

    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: tester.getCenter(bubble));
    await tester.pump();

    expect(copyButton, findsOneWidget);
    await tester.tap(copyButton);
    await tester.pump();

    expect(copiedText, markdown);
  });

  testWidgets('reopening a session keeps a streamed reply absent from history',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': [
                    _messageJson(
                      id: 'user-1',
                      sessionId: 'session-1',
                      role: 'user',
                      content: 'Question',
                      createdAt: '2026-05-09T10:00:00.000',
                    ),
                  ],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          key: const ValueKey('first-session-page'),
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-1',
              'content': 'Reply received',
            },
          },
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-1',
              'content': 'Reply received from the event stream',
            },
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Reply received from the event stream'), findsOneWidget);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          key: const ValueKey('reopened-session-page'),
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Reply received from the event stream'), findsOneWidget);
    await events.close();
  });

  testWidgets('opening a recent session removes previous session routes',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final firstSession = _session();
    final secondSession = _session(
      id: 'session-2',
      title: 'Second Session',
    );
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' && request.url.path.endsWith('/state')) {
          final id = request.url.pathSegments[2];
          final state = _domainStateJson([], sessionId: id);
          (state['session'] as Map)['title'] =
              id == firstSession.id ? firstSession.title : secondSession.title;
          return http.Response(jsonEncode({'data': state}), 200,
              headers: {'content-type': 'application/json'});
        }
        if (request.method == 'GET' && request.url.path.endsWith('/messages')) {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && request.url.path.endsWith('/events')) {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    )..debugSeedSessions([firstSession, secondSession]);
    final observer = _RecordingNavigatorObserver();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        navigatorObservers: [observer],
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        initialRoute: AppRoutes.session(
          firstSession.projectId,
          firstSession.id,
        ),
        onGenerateRoute: (settings) {
          final session = settings.arguments as SessionSummary? ??
              (settings.name ==
                      AppRoutes.session(firstSession.projectId, firstSession.id)
                  ? firstSession
                  : null);
          if (session == null) {
            return null;
          }
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => _sessionScreen(
              session: session,
              client: client,
              enableSpeechServices: false,
            ),
          );
        },
      ),
    );
    await tester.pump();
    await tester.pump();
    final initialPushes = observer.pushes;

    await tester.tap(find.text('Second Session').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Second Session'), findsWidgets);
    expect(observer.replacements, 0);
    expect(observer.pushes, initialPushes + 1);
    expect(observer.removals, 1);
  });

  testWidgets('streamed delta stays after latest restored messages',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': [
                    _messageJson(
                      id: 'user-1',
                      sessionId: 'session-1',
                      role: 'user',
                      content: 'Existing user message',
                      createdAt: '2099-05-09T10:00:00.000',
                    ),
                    _messageJson(
                      id: 'assistant-newer',
                      sessionId: 'session-1',
                      role: 'assistant',
                      content: 'Newer restored assistant message',
                      createdAt: '2099-05-09T10:00:01.000',
                    ),
                  ],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-live',
              'content': 'Live streamed assistant message',
            },
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    final restoredBubble = find.byKey(
      const ValueKey('assistant-message-bubble-assistant-newer'),
    );
    final liveBubble = find.byKey(
      const ValueKey('assistant-message-bubble-assistant-live'),
    );

    expect(restoredBubble, findsOneWidget);
    expect(liveBubble, findsOneWidget);
    expect(
      tester.getTopLeft(liveBubble).dy,
      greaterThan(tester.getTopLeft(restoredBubble).dy),
    );

    await events.close();
  });

  testWidgets('streamed delta is not cleared by empty message_created',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': const [],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-1',
              'content': 'First part',
            },
          },
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-1',
              'content': 'First part and second part',
            },
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: '',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('First part and second part'), findsOneWidget);
    final markdown = find.descendant(
      of: find.byKey(const ValueKey('assistant-message-bubble-assistant-1')),
      matching: find.bySubtype<MarkdownBody>(),
    );
    expect(markdown, findsOneWidget);
    expect(tester.widget<MarkdownBody>(markdown).data,
        'First part and second part');

    await events.close();
  });

  testWidgets('cumulative message_delta replaces instead of duplicating',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': const [],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-1',
              'content': 'First part',
            },
          },
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-1',
              'content': 'First part and second part',
            },
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('First part and second part'), findsOneWidget);
    expect(find.text('First partFirst part and second part'), findsNothing);

    await events.close();
  });

  testWidgets('message_snapshot replaces non-prefix streamed content',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': const [],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-1',
              'content': 'Old wording',
            },
          },
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-1',
              'content': 'Revised wording',
            },
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Revised wording'), findsOneWidget);
    expect(find.text('Old wordingRevised wording'), findsNothing);

    await events.close();
  });

  testWidgets('provider final reply replaces empty assistant placeholder',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': const [],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'bridge-user-1',
              sessionId: 'session-1',
              role: 'user',
              content: 'Inspect the workspace',
              createdAt: '2026-05-09T10:00:00.000',
            ),
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'bridge-assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: '',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'provider-assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'I found two changed files.',
              createdAt: '2026-05-09T10:00:02.000',
            ),
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('I found two changed files.'), findsOneWidget);
    expect(
        find.byKey(
            const ValueKey('assistant-message-bubble-bridge-assistant-1')),
        findsNothing);
    expect(
      find.byKey(
          const ValueKey('assistant-message-bubble-provider-assistant-1')),
      findsOneWidget,
    );

    await events.close();
  });

  testWidgets('provider final reply replaces non-prefix streaming reply',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': const [],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'bridge-user-1',
              sessionId: 'session-1',
              role: 'user',
              content: 'Inspect the workspace',
              createdAt: '2026-05-09T10:00:00.000',
            ),
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'bridge-assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: '',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          },
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'bridge-assistant-1',
              'content': 'Looking through the repository now.',
            },
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'provider-assistant-1',
              replacesId: 'bridge-assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'I found two changed files and one untracked directory.',
              createdAt: '2026-05-09T10:00:02.000',
            ),
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.text('I found two changed files and one untracked directory.'),
      findsOneWidget,
    );
    expect(find.text('Looking through the repository now.'), findsNothing);
    expect(
      find.byKey(
          const ValueKey('assistant-message-bubble-provider-assistant-1')),
      findsOneWidget,
    );

    await events.close();
  });

  testWidgets('stale assistant snapshot does not remove newer streamed text',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': const [],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-1',
              'content': 'First segment. Second',
            },
          },
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-1',
              'content': 'First segment.',
            },
          },
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-1',
              'content': 'First segment. Second segment. Third segment.',
            },
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.text('First segment. Second segment. Third segment.'),
      findsOneWidget,
    );
    expect(find.text('First segment.'), findsNothing);

    await events.close();
  });

  testWidgets('message snapshot replaces in-flight assistant content',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': const [],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.updated',
            'payload': {
              'session_id': 'session-1',
              'message_id': 'assistant-1',
              'content': 'First snapshot',
            },
          },
          {
            'type': 'message.updated',
            'payload': {
              'session_id': 'session-1',
              'message_id': 'assistant-1',
              'content': 'Corrected final snapshot',
            },
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Corrected final snapshot'), findsOneWidget);
    expect(find.text('First snapshot'), findsNothing);

    await events.close();
  });

  testWidgets(
      'same assistant message_created snapshot replaces existing content',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': const [],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'First part',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'First part and second part',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('First part and second part'), findsOneWidget);
    final markdown = find.descendant(
      of: find.byKey(const ValueKey('assistant-message-bubble-assistant-1')),
      matching: find.bySubtype<MarkdownBody>(),
    );
    expect(markdown, findsOneWidget);
    expect(tester.widget<MarkdownBody>(markdown).data,
        'First part and second part');

    await events.close();
  });

  testWidgets(
      'same assistant message_created canonical markdown renders divider',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': const [],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'First block',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'First block\n\n---\n\nSecond block',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('First block'), findsOneWidget);
    expect(find.text('Second block'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('assistant-message-bubble-assistant-1')),
        matching: find.byKey(const ValueKey('markdown-horizontal-rule')),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .getSize(find.byKey(const ValueKey('markdown-horizontal-rule')))
          .width,
      greaterThan(0),
    );

    await events.close();
  });

  testWidgets('assistant message_delta blocks render divider', (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': const [],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-1',
              'content': 'First block',
            },
          },
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-1',
              'content': 'First block\n\n---\n\nSecond block',
            },
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('First block'), findsOneWidget);
    expect(find.text('Second block'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('assistant-message-bubble-assistant-1')),
        matching: find.byKey(const ValueKey('markdown-horizontal-rule')),
      ),
      findsOneWidget,
    );

    await events.close();
  });

  testWidgets('cumulative assistant message_delta blocks render divider',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': const [],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-1',
              'content': 'First block',
            },
          },
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-1',
              'content': 'First block\n\n---\n\nSecond block',
            },
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('First block'), findsOneWidget);
    expect(find.text('Second block'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('assistant-message-bubble-assistant-1')),
        matching: find.byKey(const ValueKey('markdown-horizontal-rule')),
      ),
      findsOneWidget,
    );

    await events.close();
  });

  testWidgets('message_created replaces matching local placeholder messages',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final sendCompleter = Completer<http.Response>();
    String? sentUserId;
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': const [],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/sessions/session-1/messages') {
            sentUserId = (jsonDecode(request.body)
                as Map<String, dynamic>)['client_message_id'] as String;
            return sendCompleter.future;
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.enterText(
      find.byKey(const Key('session-message-input')),
      'Repeat me once',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    await tester.pump();

    expect(find.text('Repeat me once'), findsOneWidget);
    expect(find.text('Only one assistant bubble'), findsNothing);

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: sentUserId!,
              sessionId: 'session-1',
              role: 'user',
              content: 'Repeat me once',
              createdAt: '2026-05-09T10:00:00.000',
            ),
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'server-reply-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Only one assistant bubble',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Repeat me once'), findsOneWidget);
    expect(find.text('Only one assistant bubble'), findsOneWidget);

    sendCompleter.complete(
      http.Response(
        jsonEncode({
          'data': {
            'user_message': _messageJson(
              id: sentUserId!,
              sessionId: 'session-1',
              role: 'user',
              content: 'Repeat me once',
              createdAt: '2026-05-09T10:00:00.000',
            ),
            'reply': _messageJson(
              id: 'server-reply-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Only one assistant bubble',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    await tester.pump();
    await tester.pump();

    await events.close();
  });

  testWidgets('post response does not insert timeline messages before sse',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    String? sentUserId;
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': const [],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/sessions/session-1/messages') {
            sentUserId = (jsonDecode(request.body)
                as Map<String, dynamic>)['client_message_id'] as String;
            return http.Response(
              jsonEncode({
                'data': {
                  'user_message': _messageJson(
                    id: 'bridge-user-1',
                    sessionId: 'session-1',
                    role: 'user',
                    content: 'Repeat me once',
                    createdAt: '2026-05-09T10:00:00.000',
                  ),
                  'reply': _messageJson(
                    id: 'bridge-reply-1',
                    sessionId: 'session-1',
                    role: 'assistant',
                    content: 'Only one assistant bubble',
                    createdAt: '2026-05-09T10:00:01.000',
                  ),
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.enterText(
      find.byKey(const Key('session-message-input')),
      'Repeat me once',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    await tester.pump();

    expect(find.text('Repeat me once'), findsOneWidget);
    expect(find.text('Only one assistant bubble'), findsNothing);

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: sentUserId!,
              sessionId: 'session-1',
              role: 'user',
              content: 'Repeat me once',
              createdAt: '2026-05-09T10:00:02.000',
            ),
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'provider-reply-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Only one assistant bubble',
              createdAt: '2026-05-09T10:00:03.000',
            ),
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Repeat me once'), findsOneWidget);
    expect(find.text('Only one assistant bubble'), findsOneWidget);

    await events.close();
  });

  testWidgets('live duplicate prefix assistant keeps longer reply',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': const [],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'local-user-1',
              sessionId: 'session-1',
              role: 'user',
              content: '提交推送',
              createdAt: '2026-05-09T10:00:00.000',
            ),
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'local-assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: '我先检查当前工作区状态和分支，确认要提交的改动范围，然后再提交并推送。',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'local-user-1',
              sessionId: 'session-1',
              role: 'user',
              content: '提交推送',
              createdAt: '2026-05-09T10:00:00.000',
            ),
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'local-assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: '我先检查当前工作区状态和分支，确认要提交的改动范围，然后再提交并推送。当前分支是 feat/desktop。',
              createdAt: '2026-05-09T10:00:03.000',
            ),
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('提交推送'), findsOneWidget);
    expect(
      find.text('我先检查当前工作区状态和分支，确认要提交的改动范围，然后再提交并推送。'),
      findsNothing,
    );
    expect(
      find.text('我先检查当前工作区状态和分支，确认要提交的改动范围，然后再提交并推送。当前分支是 feat/desktop。'),
      findsOneWidget,
    );

    await events.close();
  });

  testWidgets('live prefix user messages stay distinct', (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': const [],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'user-1',
              sessionId: 'session-1',
              role: 'user',
              content: 'please inspect the workspace',
              createdAt: '2026-05-09T10:00:00.000',
            ),
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'user-2',
              sessionId: 'session-1',
              role: 'user',
              content: 'please inspect the workspace and push',
              createdAt: '2026-05-09T10:00:03.000',
            ),
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('please inspect the workspace'), findsOneWidget);
    expect(find.text('please inspect the workspace and push'), findsOneWidget);

    await events.close();
  });

  testWidgets('reload prefers server page over stale local message content',
      (tester) async {
    final initialMessages = [
      _messageJson(
        id: 'assistant-1',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'Stale local content',
        createdAt: '2026-05-09T10:00:01.000',
      ),
    ];
    final refreshedMessages = [
      _messageJson(
        id: 'assistant-1',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'Fresh server content',
        createdAt: '2026-05-09T10:00:01.000',
      ),
    ];
    final messageResponses = <http.Response>[
      http.Response(
        jsonEncode({
          'data': {
            'messages': initialMessages,
            'has_more': false,
            'next_cursor': null,
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
      http.Response(
        jsonEncode({
          'data': {
            'messages': refreshedMessages,
            'has_more': false,
            'next_cursor': null,
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    ];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return messageResponses.removeAt(0);
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/projects/project-1/sessions') {
          return http.Response(
            jsonEncode({
              'data': [_sessionJson()],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1') {
          return http.Response(
            jsonEncode({
              'data': {
                'session': _sessionJson(),
                'git_status': null,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Stale local content'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();

    expect(find.text('Fresh server content'), findsOneWidget);
    expect(find.text('Stale local content'), findsNothing);
  });

  testWidgets('resume refresh deduplicates in-flight final turn',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final messageResponses = <http.Response>[
      http.Response(
        jsonEncode({
          'data': {
            'messages': const [],
            'has_more': false,
            'next_cursor': null,
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
      http.Response(
        jsonEncode({
          'data': {
            'messages': [
              _messageJson(
                id: 'local-user-1',
                sessionId: 'session-1',
                role: 'user',
                content: '提交推送',
                createdAt: '2026-05-09T10:00:00.000',
              ),
              _messageJson(
                id: 'local-assistant-1',
                sessionId: 'session-1',
                role: 'assistant',
                content: '我先检查当前工作区状态和分支，然后提交并推送。当前分支是 feat/desktop。',
                createdAt: '2026-05-09T09:59:59.000',
              ),
            ],
            'has_more': false,
            'next_cursor': null,
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
      http.Response(
        jsonEncode({
          'data': {
            'messages': [
              _messageJson(
                id: 'local-user-1',
                sessionId: 'session-1',
                role: 'user',
                content: '提交推送',
                createdAt: '2026-05-09T10:00:00.000',
              ),
              _messageJson(
                id: 'local-assistant-1',
                sessionId: 'session-1',
                role: 'assistant',
                content: '我先检查当前工作区状态和分支，然后提交并推送。当前分支是 feat/desktop。',
                createdAt: '2026-05-09T09:59:59.000',
              ),
            ],
            'has_more': false,
            'next_cursor': null,
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    ];
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return messageResponses.removeAt(0);
          }
          if (request.method == 'GET' &&
              request.url.path == '/projects/project-1/sessions') {
            return http.Response(
              jsonEncode({
                'data': [_sessionJson()],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'local-user-1',
              sessionId: 'session-1',
              role: 'user',
              content: '提交推送',
              createdAt: '2026-05-09T10:00:00.000',
            ),
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'local-assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: '我先检查当前工作区状态和分支，然后提交并推送。',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();

    expect(find.text('提交推送'), findsOneWidget);
    expect(find.text('我先检查当前工作区状态和分支，然后提交并推送。'), findsNothing);
    expect(
      find.text('我先检查当前工作区状态和分支，然后提交并推送。当前分支是 feat/desktop。'),
      findsOneWidget,
    );

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'session.updated',
            'payload': {'status': 'idle'},
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    expect(
      find.text('我先检查当前工作区状态和分支，然后提交并推送。'),
      findsNothing,
    );
    expect(
      find.text('我先检查当前工作区状态和分支，然后提交并推送。当前分支是 feat/desktop。'),
      findsOneWidget,
    );
    expect(
      tester
          .getTopLeft(find.text('我先检查当前工作区状态和分支，然后提交并推送。当前分支是 feat/desktop。'))
          .dy,
      greaterThan(tester.getTopLeft(find.text('提交推送')).dy),
    );

    await events.close();
  });

  testWidgets('resume refresh does not merge assistant across user turns',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final messageResponses = <http.Response>[
      http.Response(
        jsonEncode({
          'data': {
            'messages': const [],
            'has_more': false,
            'next_cursor': null,
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
      http.Response(
        jsonEncode({
          'data': {
            'messages': [
              _messageJson(
                id: 'local-user-2',
                sessionId: 'session-1',
                role: 'user',
                content: 'Second prompt',
                createdAt: '2026-05-09T10:00:04.000',
              ),
              _messageJson(
                id: 'provider-assistant-2',
                sessionId: 'session-1',
                role: 'assistant',
                content: 'I will check repo. Pushed latest changes.',
                createdAt: '2026-05-09T10:00:05.000',
              ),
            ],
            'has_more': false,
            'next_cursor': null,
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    ];
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return messageResponses.removeAt(0);
          }
          if (request.method == 'GET' &&
              request.url.path == '/projects/project-1/sessions') {
            return http.Response(
              jsonEncode({
                'data': [_sessionJson()],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'user-1',
              sessionId: 'session-1',
              role: 'user',
              content: 'First prompt',
              createdAt: '2026-05-09T10:00:00.000',
            ),
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'I will check repo.',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'local-user-2',
              sessionId: 'session-1',
              role: 'user',
              content: 'Second prompt',
              createdAt: '2026-05-09T10:00:03.000',
            ),
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();

    expect(find.text('First prompt'), findsOneWidget);
    expect(find.text('Second prompt'), findsOneWidget);
    expect(find.text('I will check repo.'), findsOneWidget);
    expect(
      find.text('I will check repo. Pushed latest changes.'),
      findsOneWidget,
    );

    await events.close();
  });

  testWidgets('resume refresh does not merge assistant snapshots across ids',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    final messageResponses = <http.Response>[
      http.Response(
        jsonEncode({
          'data': {
            'messages': const [],
            'has_more': false,
            'next_cursor': null,
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
      http.Response(
        jsonEncode({
          'data': {
            'messages': [
              _messageJson(
                id: 'provider-assistant-1',
                sessionId: 'session-1',
                role: 'assistant',
                content:
                    'I checked the resource id and found the latest setting.',
                createdAt: '2026-05-09T10:00:04.000',
              ),
            ],
            'has_more': false,
            'next_cursor': 'provider-assistant-1',
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    ];
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return messageResponses.removeAt(0);
          }
          if (request.method == 'GET' &&
              request.url.path == '/projects/project-1/sessions') {
            return http.Response(
              jsonEncode({
                'data': [_sessionJson()],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'local-user-1',
              sessionId: 'session-1',
              role: 'user',
              content: 'Resource ID 应该填什么',
              createdAt: '2026-05-09T10:00:00.000',
            ),
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'local-assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'I checked the resource id',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();

    expect(find.text('Resource ID 应该填什么'), findsOneWidget);
    expect(find.text('I checked the resource id'), findsOneWidget);
    expect(
      find.text('I checked the resource id and found the latest setting.'),
      findsOneWidget,
    );

    await events.close();
  });

  for (final update in [
    'event',
    'recovery',
    'late-submit',
    'new-request',
    'two-clients',
  ]) {
    testWidgets('approval resolution sync clears cards with $update', (
      tester,
    ) async {
      Map<String, dynamic> snapshot(String? requestId, int cursor) =>
          _approvalDomainState(
            requestId == null
                ? null
                : _approvalRequest(
                    requestId: requestId,
                    command: requestId == 'approval-2'
                        ? 'second command'
                        : 'first command',
                  ),
            cursor: cursor,
          );
      var currentState = snapshot('approval-1', 0);
      final events = StreamController<List<int>>.broadcast();
      final submitGate = Completer<http.Response>();
      final submitting = update == 'late-submit' ||
          update == 'new-request' ||
          update == 'two-clients';
      BridgeClient createClient() => BridgeClient(
            httpClient: _StreamingEventHttpClient(
              events: events.stream,
              handler: (request) async {
                if (request.method == 'GET' &&
                    request.url.path.endsWith('/state')) {
                  return http.Response(
                    jsonEncode({'data': currentState}),
                    200,
                    headers: {'content-type': 'application/json'},
                  );
                }
                if (request.method == 'POST' &&
                    request.url.path.contains('/approvals/')) {
                  return submitGate.future;
                }
                return http.Response('not found', 404);
              },
            ),
          );
      Widget screen() => _sessionScreen(
            session: _session(),
            client: createClient(),
            enableSpeechServices: false,
          );
      if (update == 'two-clients') {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1600, 900);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
      }
      await tester.pumpWidget(
        _TestApp(
          home: update == 'two-clients'
              ? Row(
                  children: [
                    Expanded(child: screen()),
                    Expanded(child: screen()),
                  ],
                )
              : screen(),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const Key('session-approval-accept-button')),
        findsNWidgets(update == 'two-clients' ? 2 : 1),
      );
      if (submitting) {
        await tester.tap(
          find.byKey(const Key('session-approval-accept-button')).first,
        );
        await tester.pump();
      }
      currentState = snapshot(update == 'new-request' ? 'approval-2' : null, 1);
      events.add(
        utf8.encode(
          'id: 1\ndata: ${jsonEncode({
                'event_id': 1,
                'event_type': 'activity.updated',
                'payload': update == 'recovery'
                    ? <String, dynamic>{}
                    : {
                        'session': currentState['session'],
                        'turn': (currentState['turns'] as List).single,
                      },
              })}\n\n',
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      if (submitting) {
        submitGate.complete(http.Response('', 204));
        await tester.pump();
        await tester.pump();
      }
      expect(
        find.byKey(const Key('session-approval-accept-button')),
        update == 'new-request' ? findsOneWidget : findsNothing,
      );
      expect(find.text('first command'), findsNothing);
      if (update == 'new-request') {
        expect(find.text('second command'), findsWidgets);
        expect(
            tester
                .widget<FilledButton>(
                    find.byKey(const Key('session-approval-accept-button')))
                .onPressed,
            isNotNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await events.close();
    });
  }

  testWidgets('approval focus moves to primary action then back to input',
      (tester) async {
    var approvalSubmitCalls = 0;
    final approval = _approvalRequest(
      requestId: 'approval-1',
      command: 'run tests',
    );
    final events = StreamController<List<int>>();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({'data': []}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'POST' &&
              request.url.path ==
                  '/sessions/session-1/approvals/${approval.requestId}') {
            approvalSubmitCalls += 1;
            return http.Response(
              jsonEncode({
                'data': {'ok': true}
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    void sendApprovalEvent(Map<String, dynamic> event) {
      events.add(utf8.encode(_eventStreamBody([event])));
    }

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    sendApprovalEvent({
      'type': 'approval_requested',
      'payload': {
        'request': {
          'request_id': approval.requestId,
          'kind': approval.kind,
          'command': approval.command,
          'reason': approval.reason,
          'allow_accept_for_session': approval.allowAcceptForSession,
          'allow_cancel': approval.allowCancel,
          'resolvable': approval.resolvable,
        },
      },
    });
    await tester.pump();
    await tester.pump();

    for (var i = 0;
        i < 8 &&
            FocusManager.instance.primaryFocus?.debugLabel !=
                'session-approval-primary-focus';
        i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'session-approval-primary-focus',
    );

    await tester.tap(find.byKey(const Key('session-approval-accept-button')));
    await tester.pump();
    await tester.pump();

    expect(approvalSubmitCalls, 1);

    sendApprovalEvent({
      'type': 'approval_resolved',
      'payload': {
        'request_id': approval.requestId,
        'choice': 'accept',
      },
    });
    await tester.pump();
    await tester.pump();

    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'session-message-input-focus',
    );

    await events.close();
  });

  testWidgets('voice input action is embedded at the end of the message field',
      (tester) async {
    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages([
            _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Reply ready',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ]),
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('session-voice-mode-toggle')), findsOneWidget);
    expect(find.byKey(const Key('session-voice-input-button')), findsOneWidget);
    expect(
        find.byKey(const Key('session-image-picker-button')), findsOneWidget);
    expect(find.byKey(const Key('session-send-button')), findsNothing);
    expect(
      tester.getSize(find.byKey(const Key('session-voice-mode-toggle'))).height,
      tester
          .getSize(find.byKey(const Key('session-text-composer-surface')))
          .height,
    );

    await tester.enterText(
      find.byKey(const Key('session-message-input')),
      'Ready to send',
    );
    await tester.pump();

    expect(find.byKey(const Key('session-voice-mode-toggle')), findsNothing);
    expect(find.byKey(const Key('session-voice-input-button')), findsNothing);
    expect(find.byKey(const Key('session-send-button')), findsOneWidget);
  });

  testWidgets('can queue another message while waiting for bridge reply',
      (tester) async {
    final sendBodies = <Map<String, dynamic>>[];
    final firstSendCompleter = Completer<http.Response>();
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sendBodies.add(body);
          if (sendBodies.length == 1) {
            return firstSendCompleter.future;
          }
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-${sendBodies.length}',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:0${sendBodies.length}.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-${sendBodies.length}',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:1${sendBodies.length}.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.enterText(input, 'First message');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();

    expect(sendBodies, hasLength(1));
    expect(find.text('First message'), findsOneWidget);

    await tester.enterText(input, 'Second message');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();

    final l10n = AppLocalizations.of(tester.element(input))!;
    expect(sendBodies, hasLength(1));
    expect(find.text('Second message'), findsOneWidget);
    expect(find.text(l10n.draftPending), findsOneWidget);
    expect(find.text(l10n.draftQueued), findsOneWidget);
  });

  testWidgets('submitting a message immediately shows pending state',
      (tester) async {
    final firstSendCompleter = Completer<http.Response>();
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          return firstSendCompleter.future;
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.enterText(input, 'First message');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();

    final l10n = AppLocalizations.of(tester.element(input))!;
    expect(find.text('First message'), findsOneWidget);
    expect(find.text(l10n.draftPending), findsOneWidget);
    expect(find.byKey(const Key('session-stop-reply-button')), findsOneWidget);
  });

  testWidgets('composer tab navigation still works while waiting for reply',
      (tester) async {
    final sendBodies = <Map<String, dynamic>>[];
    final firstSendCompleter = Completer<http.Response>();
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sendBodies.add(body);
          if (sendBodies.length == 1) {
            return firstSendCompleter.future;
          }
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-${sendBodies.length}',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:0${sendBodies.length}.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-${sendBodies.length}',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:1${sendBodies.length}.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.tap(input);
    await tester.pump();
    await tester.enterText(input, 'First message');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();

    expect(sendBodies, hasLength(1));
    expect(
        find.byKey(const Key('session-image-picker-button')), findsOneWidget);
    expect(find.byKey(const Key('session-stop-reply-button')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      _primaryFocusIsWithin(
        tester,
        find.byKey(const Key('session-stop-reply-button')),
      ),
      isTrue,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      _primaryFocusIsWithin(
        tester,
        find.byKey(const Key('session-image-picker-button')),
      ),
      isTrue,
    );
  },
      variant:
          const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.linux}));

  testWidgets('stopping a waiting local message restores it to the composer',
      (tester) async {
    final sendBodies = <Map<String, dynamic>>[];
    final firstSendCompleter = Completer<http.Response>();
    var cancelCalls = 0;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sendBodies.add(body);
          return firstSendCompleter.future;
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/cancel') {
          cancelCalls += 1;
          return http.Response('', 204);
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.enterText(input, 'Interrupt me');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();

    expect(sendBodies, hasLength(1));
    expect(find.text('Interrupt me'), findsOneWidget);
    expect(find.byKey(const Key('session-stop-reply-button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('session-stop-reply-button')));
    await tester.pump();

    expect(cancelCalls, 0);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>)
                .value
                .startsWith('user-message-bubble-local-'),
      ),
      findsNothing,
    );
    expect(tester.widget<TextField>(input).controller?.text, 'Interrupt me');
  });

  testWidgets('stopping after reply starts sends cancel request',
      (tester) async {
    final sendBodies = <Map<String, dynamic>>[];
    var cancelCalls = 0;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sendBodies.add(body);
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:01.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:02.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/cancel') {
          cancelCalls += 1;
          return http.Response('', 204);
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.enterText(input, 'Interrupt after running');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();

    expect(sendBodies, hasLength(1));
    expect(find.byKey(const Key('session-stop-reply-button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('session-stop-reply-button')));
    await tester.pump();

    expect(cancelCalls, 1);
  });

  for (final failure in ['response', 'timeout', 'recovery timeout']) {
    testWidgets('send reconciles $failure without duplicating the input',
        (tester) async {
      final events = StreamController<List<int>>.broadcast();
      final requests = <Map<String, dynamic>>[];
      var stalledRecovery = false;
      var state = _domainStateJson([]);
      final client = BridgeClient(
        httpClient: _StreamingEventHttpClient(
          events: events.stream,
          handler: (request) async {
            if (request.url.path == '/v2/sessions/session-1/state') {
              if (failure == 'recovery timeout' &&
                  requests.length == 1 &&
                  !stalledRecovery) {
                stalledRecovery = true;
                return Completer<http.Response>().future;
              }
              return http.Response(jsonEncode({'data': state}), 200);
            }
            if (request.method == 'POST' &&
                request.url.path == '/v2/sessions/session-1/turns') {
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              requests.add(body);
              if (requests.length == 1) {
                return switch (failure) {
                  'timeout' => Completer<http.Response>().future,
                  'recovery timeout' => http.Response('{"data":{}}', 202),
                  _ => http.Response('message rejected', 422),
                };
              }
              state = _domainStateJson([
                _messageJson(
                  id: body['user_message_id'] as String,
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:10.000Z',
                ),
              ], status: 'running');
              (state['turns'] as List).single['id'] = body['turn_id'];
              (state['session'] as Map)['active_turn_id'] = body['turn_id'];
              return http.Response('{"data":{}}', 202);
            }
            return http.Response('not found', 404);
          },
        ),
      );
      await tester.pumpWidget(_TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ));
      await tester.pump();
      final input = find.byKey(const Key('session-message-input'));
      await tester.enterText(input, 'Retry this request');
      await tester.pump();
      await tester.tap(find.byKey(const Key('session-send-button')));
      await tester.pump();
      if (failure != 'response') {
        await tester.pump(const Duration(seconds: 36));
      }
      await tester.pump();
      final l10n = AppLocalizations.of(tester.element(input))!;
      if (failure != 'response') {
        expect(find.text(l10n.draftFailed), findsNothing);
        expect(requests, hasLength(1));
        expect(find.text('Retry this request'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        await events.close();
        client.dispose();
        return;
      }
      expect(find.text(l10n.draftFailed), findsOneWidget);
      final messageId = requests.single['user_message_id'] as String;
      expect(
        find.byKey(ValueKey('user-message-dismiss-action-$messageId')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('user-message-retry-action')));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(requests, hasLength(2));
      expect(requests.last['user_message_id'], requests.first['user_message_id']);
      expect(find.text('Retry this request'), findsOneWidget);
      expect(find.text(l10n.draftFailed), findsNothing);
      expect(find.text(l10n.draftPending), findsNothing);
      expect(find.text(l10n.draftQueued), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await events.close();
      client.dispose();
    });
  }

  testWidgets('failed follow-up stays after live output and can be removed',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final events = StreamController<List<int>>.broadcast();
    final state = _domainStateJson(
      _conversationMessages(1),
      status: 'running',
    );
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.url.path == '/v2/sessions/session-1/state') {
            return http.Response(jsonEncode({'data': state}), 200);
          }
          if (request.method == 'POST' && request.url.path.endsWith('/steer')) {
            return http.Response('temporarily unavailable', 503);
          }
          return http.Response('not found', 404);
        },
      ),
    );
    await tester.pumpWidget(_TestApp(
      home: _sessionScreen(
        session: _session().copyWith(status: SessionStatus.running),
        client: client,
        enableSpeechServices: false,
      ),
    ));
    await tester.pump();
    final input = find.byKey(const Key('session-message-input'));
    await tester.enterText(input, 'Failed follow-up');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const Key('user-message-retry-action')));
    await tester.pump();
    await tester.pump();
    final turn = (state['turns'] as List).single as Map<String, dynamic>;
    ((turn['segments'] as List).single['message'] as Map)['content'] =
        'The original reply continues';
    turn['version'] = 2;
    events.add(utf8.encode('id: 1\ndata: ${jsonEncode({
          'event_id': 1,
          'event_type': 'message.updated',
          'payload': {'session': state['session'], 'turn': turn},
        })}\n\n'));
    await tester.pump();
    await tester.pump();
    expect(
      tester.getTopLeft(find.text('Failed follow-up')).dy,
      greaterThan(
          tester.getTopLeft(find.text('The original reply continues')).dy),
    );
    final dismiss = find.byWidgetPredicate((widget) =>
        widget is IconButton &&
        widget.key is ValueKey<String> &&
        (widget.key! as ValueKey<String>)
            .value
            .startsWith('user-message-dismiss-action-'));
    expect(dismiss, findsOneWidget);
    await tester.tap(dismiss);
    await tester.pump();
    expect(find.text('Failed follow-up'), findsNothing);
    expect(find.text('The original reply continues'), findsOneWidget);
    expect(find.text('Question 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await events.close();
    client.dispose();
  });

  for (final action in ['dismiss', 'retry']) {
    testWidgets('failed domain input $action stays resolved on refresh',
        (tester) async {
      tester.view.physicalSize = const Size(1000, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final events = StreamController<List<int>>.broadcast();
      final state = _domainStateJson(_conversationMessages(2));
      final turn = (state['turns'] as List).first as Map<String, dynamic>;
      (turn['segments'] as List).add({
        'id': 'failed-input',
        'sequence': 2,
        'revision': 1,
        'kind': 'user_message',
        'state': 'failed',
        'message': _domainMessageJson(
          _messageJson(
            id: 'failed-input',
            sessionId: 'session-1',
            role: 'user',
            content: 'Failed earlier input',
            createdAt: '2026-05-09T10:00:01.500Z',
          )..['state'] = 'failed',
          purpose: 'user',
        ),
        'activities': <Map<String, dynamic>>[],
      });
      final client = BridgeClient(
        httpClient: _StreamingEventHttpClient(
          events: events.stream,
          handler: (request) async {
            if (request.url.path == '/v2/sessions/session-1/state') {
              return http.Response(jsonEncode({'data': state}), 200);
            }
            if (request.method == 'POST' &&
                request.url.path.endsWith('/turns')) {
              return http.Response('temporarily unavailable', 503);
            }
            return http.Response('not found', 404);
          },
        ),
      );
      await tester.pumpWidget(_TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ));
      await tester.pump();
      expect(
        tester.getTopLeft(find.text('Failed earlier input')).dy,
        lessThan(tester.getTopLeft(find.text('Question 2')).dy),
      );
      await tester.tap(
        action == 'dismiss'
            ? find.byKey(
                const ValueKey('user-message-dismiss-action-failed-input'))
            : find.byKey(const Key('user-message-retry-action')),
      );
      await tester.pump();
      turn['version'] = 2;
      events.add(utf8.encode('id: 1\ndata: ${jsonEncode({
            'event_id': 1,
            'event_type': 'message.updated',
            'payload': {'session': state['session'], 'turn': turn},
          })}\n\n'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Failed earlier input'),
          action == 'dismiss' ? findsNothing : findsOneWidget);
      expect(
        find.byKey(const ValueKey('user-message-dismiss-action-failed-input')),
        findsNothing,
      );
      expect(find.text('Answer 1'), findsOneWidget);
      expect(find.text('Question 2'), findsOneWidget);
      expect(find.text('Answer 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await events.close();
      client.dispose();
    });
  }

  testWidgets('Codex input stays queued until the runtime consumes it', (
    tester,
  ) async {
    final events = StreamController<List<int>>.broadcast();
    final state = _domainStateJson(
      _conversationMessages(1),
      status: 'running',
      stableTurnIds: true,
    );
    final turn = (state['turns'] as List).single as Map<String, dynamic>;
    final segments = turn['segments'] as List<Map<String, dynamic>>;
    final steers = <Map<String, dynamic>>[];
    var turnCreates = 0;
    var cancellations = 0;
    var cursor = 0;
    void publish() {
      cursor += 1;
      state['cursor'] = cursor;
      turn['version'] = cursor + 1;
      events.add(
        utf8.encode(
          'id: $cursor\ndata: ${jsonEncode({
                'event_id': cursor,
                'event_type': 'message.updated',
                'payload': {'session': state['session'], 'turn': turn},
              })}\n\n',
        ),
      );
    }

    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.url.path == '/v2/sessions/session-1/state') {
            return http.Response(
              jsonEncode({'data': state}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'POST' && request.url.path.endsWith('/steer')) {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            steers.add(body);
            segments.add({
              'id': 'queued-input',
              'sequence': segments.length + 1,
              'revision': 1,
              'kind': 'user_message',
              'state': 'pending',
              'message': _domainMessageJson(
                _messageJson(
                  id: body['user_message_id'] as String,
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:10.000Z',
                ),
                purpose: 'user',
              )..['state'] = 'pending',
              'activities': <Map<String, dynamic>>[],
            });
            publish();
            return http.Response('{"data":{}}', 202);
          }
          if (request.method == 'POST' && request.url.path.endsWith('/turns')) {
            turnCreates += 1;
          }
          if (request.url.path.endsWith('/cancel')) cancellations += 1;
          return http.Response('not found', 404);
        },
      ),
    );
    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    final input = find.byKey(const Key('session-message-input'));
    await tester.enterText(input, 'Additional instructions');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    final l10n = AppLocalizations.of(tester.element(input))!;
    expect(steers, hasLength(1));
    expect(turnCreates, 0);
    expect(cancellations, 0);
    expect(find.text('Additional instructions'), findsOneWidget);
    expect(find.text(l10n.draftQueued), findsOneWidget);
    expect(find.text('Answer 1'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Additional instructions')).dy,
      greaterThan(tester.getTopLeft(find.text('Answer 1')).dy),
    );
    final queued = segments.last;
    queued['state'] = 'completed';
    (queued['message'] as Map)['state'] = 'completed';
    segments.add({
      'id': 'follow-up-answer',
      'sequence': segments.length + 1,
      'revision': 1,
      'kind': 'assistant_message',
      'state': 'running',
      'message': _domainMessageJson(
        _messageJson(
          id: 'follow-up-answer',
          sessionId: 'session-1',
          role: 'assistant',
          content: 'Follow-up answer',
          createdAt: '2026-05-09T10:00:11.000Z',
        ),
        purpose: 'commentary',
      ),
      'activities': <Map<String, dynamic>>[],
    });
    publish();
    await tester.pump();
    await tester.pump();
    expect(find.text(l10n.draftQueued), findsNothing);
    expect(find.text('Follow-up answer'), findsOneWidget);
    expect(find.text('Answer 1'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Additional instructions')).dy,
      greaterThan(tester.getTopLeft(find.text('Answer 1')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Follow-up answer')).dy,
      greaterThan(tester.getTopLeft(find.text('Additional instructions')).dy),
    );
    expect(steers, hasLength(1));
    expect(turnCreates, 0);
    expect(cancellations, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await events.close();
    client.dispose();
  });

  testWidgets(
    'domain completion automatically sends queued messages in order',
    (tester) async {
      final events = StreamController<List<int>>.broadcast();
      final steeringRace = Completer<http.Response>();
      var steerAttempts = 0;
      final sent = <String>[];
      final messages = _conversationMessages(1);
      var cursor = 0;
      var status = 'running';
      Map<String, dynamic> snapshot() => _domainStateJson(
            messages,
            status: status,
            cursor: cursor,
            stableTurnIds: true,
          );
      final client = BridgeClient(
        httpClient: _StreamingEventHttpClient(
          events: events.stream,
          handler: (request) async {
            if (request.method == 'POST' &&
                request.url.path.endsWith('/steer')) {
              steerAttempts += 1;
              return steerAttempts == 1
                  ? steeringRace.future
                  : http.Response('unsupported runtime', 501);
            }
            if (request.url.path == '/v2/sessions/session-1/state') {
              return http.Response(
                jsonEncode({'data': snapshot()}),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            if (request.method == 'POST' &&
                request.url.path == '/v2/sessions/session-1/turns') {
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              sent.add(body['content'] as String);
              messages.add(
                _messageJson(
                  id: body['user_message_id'] as String,
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:10.000Z',
                ),
              );
              status = 'running';
              return http.Response(
                '{"data":{}}',
                202,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response('not found', 404);
          },
        ),
      );
      await tester.pumpWidget(
        _TestApp(
          home: _sessionScreen(
            session: _session().copyWith(status: SessionStatus.running),
            client: client,
            enableSpeechServices: false,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      final input = find.byKey(const Key('session-message-input'));
      for (final content in ['First follow-up', 'Second follow-up']) {
        await tester.enterText(input, content);
        await tester.pump();
        await tester.tap(find.byKey(const Key('session-send-button')));
        await tester.pump();
      }
      expect(sent, isEmpty);
      for (var index = 0; index < 2; index++) {
        status = 'idle';
        cursor += 1;
        final state = snapshot();
        final turn = (state['turns'] as List).last as Map;
        turn['version'] = cursor + 1;
        events.add(
          utf8.encode(
            'id: $cursor\ndata: ${jsonEncode({
                  'event_id': cursor,
                  'event_type': 'turn.status_changed',
                  'payload': {'session': state['session'], 'turn': turn},
                })}\n\n',
          ),
        );
        await tester.pump();
        await tester.pump();
        await tester.pump();
        if (index == 0) {
          // Completion arrived while native input submission was in flight.
          expect(sent, isEmpty);
          steeringRace.complete(http.Response('active turn changed', 409));
          await tester.pump();
          await tester.pump();
          await tester.pump();
        }
        expect(
          sent,
          ['First follow-up', 'Second follow-up'].take(index + 1).toList(),
        );
        await tester.pump();
        expect(sent, hasLength(index + 1));
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await events.close();
      client.dispose();
    },
  );

  testWidgets('queued message can be edited back into the composer',
      (tester) async {
    final sendBodies = <Map<String, dynamic>>[];
    final firstSendCompleter = Completer<http.Response>();
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sendBodies.add(body);
          if (sendBodies.length == 1) {
            return firstSendCompleter.future;
          }
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-${sendBodies.length}',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:0${sendBodies.length}.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-${sendBodies.length}',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:1${sendBodies.length}.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.enterText(input, 'First message');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();

    await tester.enterText(input, 'Queued draft');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();

    expect(sendBodies, hasLength(1));
    expect(find.text('Queued draft'), findsOneWidget);

    await tester.tap(
      find.ancestor(
        of: find.text('Queued draft'),
        matching: find.byType(GestureDetector),
      ),
    );
    await tester.pump();

    final l10n = AppLocalizations.of(tester.element(input))!;
    expect(find.text('Queued draft'), findsOneWidget);
    expect(
      tester.widget<TextField>(input).controller?.text,
      'Queued draft',
    );
    expect(find.text(l10n.draftPending), findsOneWidget);
  });

  for (final staysDisconnected in [false, true]) {
    testWidgets(
        'reply recovery notice for a sustained outage: $staysDisconnected',
        (tester) async {
      final state =
          _domainStateJson(_conversationMessages(1), status: 'running');
      final subscriptions = <StreamController<List<int>>>[];
      final refresh = Completer<void>();
      var offline = false;
      var delaySnapshot = false;
      var snapshotLoads = 0;
      final client = BridgeClient(
        httpClient: MockClient.streaming((request, _) async {
          http.StreamedResponse respond(int status, String body) =>
              http.StreamedResponse(Stream.value(utf8.encode(body)), status);
          final path = request.url.path;
          if (path == '/v2/sessions/session-1/events') {
            final events = StreamController<List<int>>();
            subscriptions.add(events);
            return http.StreamedResponse(events.stream, 200);
          }
          if (path.endsWith('/check')) {
            return respond(200, '{"data":{"requested":true}}');
          }
          if (!path.endsWith('/state')) return respond(404, 'not found');
          snapshotLoads++;
          if (delaySnapshot) await refresh.future;
          if (offline) return respond(503, 'offline');
          return respond(200, jsonEncode({'data': state}));
        }),
      );
      await tester.pumpWidget(_TestApp(
        home: _sessionScreen(
          session: _session(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ));
      await tester.pump();
      final card = find.text('Unable to retrieve the reply');
      expect(find.text('Answer 1'), findsOneWidget);

      delaySnapshot = true;
      await tester.tap(find.byKey(const Key('session-execution-check')));
      await tester.pump();
      expect(snapshotLoads, 2);
      await tester.pump(const Duration(seconds: 2));
      expect(card, findsNothing);
      delaySnapshot = false;
      refresh.complete();
      await tester.pump();
      await tester.pump();
      expect(subscriptions, hasLength(2));

      offline = staysDisconnected;
      expect(subscriptions.last.hasListener, isTrue);
      unawaited(subscriptions.last.close());
      await tester.pump();
      expect(card, findsNothing);
      await tester.pump(const Duration(milliseconds: 250));
      expect(snapshotLoads, 3);
      await tester.pump(const Duration(milliseconds: 500));
      expect(snapshotLoads, staysDisconnected ? 4 : 3);
      await tester.pump(const Duration(milliseconds: 249));
      expect(card, findsNothing);
      await tester.pump(const Duration(milliseconds: 1));

      expect(find.text('Answer 1'), findsOneWidget);
      expect(card, staysDisconnected ? findsOneWidget : findsNothing);
      if (staysDisconnected) {
        expect(
            find.textContaining('Retrying automatically in'), findsOneWidget);
        offline = false;
        await tester.tap(find.text('Retry now'));
        await tester.pump();
        expect(card, findsNothing);
        expect(find.text('Answer 1'), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      for (final stream in subscriptions) {
        if (!stream.isClosed) unawaited(stream.close());
      }
      client.dispose();
    });
  }

  for (final hasPartial in [false, true]) {
    testWidgets('failed reply with partial output: $hasPartial keeps one user row',
      (tester) async {
    Map<String, dynamic> message(String id, String role, String content) =>
        _messageJson(id: id, sessionId: 'session-1', role: role,
            content: content, createdAt: '2026-05-09T10:00:00.000Z');
    final state = _domainStateJson([
      message('original-user', 'user', 'Run the verification'),
      if (hasPartial)
        message('partial-answer', 'assistant', 'I started checking the files.'),
    ], status: 'failed');
    final turns = (state['turns'] as List);
    final failed = turns.single as Map<String, dynamic>;
    failed['status'] = 'failed';
    failed['terminal_error'] = 'Execution process exited';
    state['queued'] = [];
    final commands = <Map<String, dynamic>>[];
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(httpClient: _StreamingEventHttpClient(
      events: events.stream,
      handler: (request) async {
        if (request.url.path.endsWith('/state')) {
          return http.Response(jsonEncode({'data': state}), 200);
        }
        if (request.url.path.endsWith('/commands') && request.method == 'POST') {
          commands.add(jsonDecode(request.body) as Map<String, dynamic>);
          final retry = (_domainStateJson([
            message('retry-user', 'user', 'Run the verification'),
            message('retry-answer', 'assistant', 'Verification passed.'),
          ])['turns'] as List).single as Map<String, dynamic>;
          retry['retry_of'] = failed['id'];
          retry['reply_to_message_id'] = 'original-user';
          retry['id'] = 'retry-turn';
          retry['sequence'] = 2;
          turns.add(retry);
          return http.Response('{"data":{}}', 202);
        }
        return http.Response('not found', 404);
      },
    ));
    await tester.pumpWidget(_TestApp(home: _sessionScreen(
      session: _session(status: SessionStatus.failed), client: client,
      enableSpeechServices: false,
    )));
    await tester.pump();
    expect(find.byKey(ValueKey('session-reply-failure-${failed['id']}')), findsOneWidget);
    expect(find.byKey(const ValueKey('session-error-banner')), findsNothing);
    expect(find.text('Execution process exited'), findsOneWidget);

    await tester.tap(find.text('Retry reply'));
    await tester.pump();
    await tester.pump();
    expect(commands.single['type'], 'retry_reply');
    expect(commands.single['payload'], {'failed_turn_id': failed['id']});
    expect(find.text('Run the verification'), findsOneWidget);
    expect(find.text('I started checking the files.'),
        hasPartial ? findsOneWidget : findsNothing);
    expect(find.text('Verification passed.'), findsOneWidget);
    expect(find.text('Retry reply'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await events.close();
    client.dispose();
  });
  }

  testWidgets('busy session queues on Bridge and withdraw restores the draft',
      (tester) async {
    final state = _domainStateJson(_conversationMessages(1), status: 'running');
    final commands = <Map<String, dynamic>>[];
    final queued = <Map<String, dynamic>>[];
    state['queued'] = queued;
    final events = StreamController<List<int>>.broadcast();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.url.path.endsWith('/state')) {
            return http.Response(jsonEncode({'data': state}), 200);
          }
          if (request.url.path.endsWith('/commands') && request.method == 'POST') {
            final command = jsonDecode(request.body) as Map<String, dynamic>;
            final payload = command['payload'] as Map<String, dynamic>;
            commands.add(command);
            if (command['type'] == 'enqueue') {
              queued.add({
                'queue_id': command['command_id'],
                'message_id': payload['message_id'],
                'content': payload['content'],
                'attachments': [],
                'input_mode': 'text',
                'created_at': '2026-05-09T10:00:00Z',
              });
              return http.Response(jsonEncode({'data': {'queued_turn': queued.single}}), 202);
            }
            expect(payload['queue_id'], queued.single['queue_id']);
            final withdrawn = queued.removeLast();
            return http.Response(jsonEncode({'data': {'queued_turn': withdrawn}}), 200);
          }
          return http.Response('not found', 404);
        },
      ),
    );
    await tester.pumpWidget(_TestApp(home: _sessionScreen(
      session: _session(status: SessionStatus.running),
      client: client,
      enableSpeechServices: false,
    )));
    await tester.pump();
    final input = find.byKey(const Key('session-message-input'));
    await tester.enterText(input, 'Another task');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    await tester.pump();
    expect(commands.single['type'], 'enqueue');
    expect(find.text('Another task'), findsOneWidget);

    await tester.enterText(input, 'Existing draft');
    await tester.pump();
    final id = queued.single['message_id'];
    final bubble = find.byKey(ValueKey('user-message-bubble-$id'));
    expect(bubble, findsOneWidget);
    final l10n = AppLocalizations.of(tester.element(input))!;
    await tester.longPress(bubble);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.withdrawMessage).last);
    await tester.pumpAndSettle();
    expect(commands.map((command) => command['type']), ['enqueue', 'withdraw']);
    expect(tester.widget<TextField>(input).controller!.text,
        'Existing draft\n\nAnother task');
    expect(bubble, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await events.close();
    client.dispose();
  });

  for (final claimWon in [false, true]) {
    testWidgets('reopening reconciles a lost withdrawal reply (claimed: $claimWon)',
        (tester) async {
      final store = _SessionOutboxMemoryStore();
      final responsePending = Completer<http.Response>();
      final commands = <Map<String, dynamic>>[];
      final receiptReads = <String>[];
      final queued = <Map<String, dynamic>>[
        {
          'queue_id': 'queue-item',
          'message_id': 'queued-message',
          'content': 'Another task',
          'attachments': [],
          'input_mode': 'text',
          'created_at': '2026-05-09T10:00:00Z',
        },
      ];
      Map<String, dynamic>? receipt;
      BridgeClient connect() => BridgeClient(
        outboxStore: store,
        httpClient: _FakeHttpClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/state')) {
            return http.Response(jsonEncode({'data': {
              ..._domainStateJson([], status: 'running'), 'queued': queued,
            }}), 200, headers: {'content-type': 'application/json'});
          }
          if (path.endsWith('/commands') && request.method == 'POST') {
            final command = jsonDecode(request.body) as Map<String, dynamic>;
            commands.add(command);
            receipt = {
        'status': claimWon ? 'claimed' : 'withdrawn',
        'queued_turn': queued.removeLast(),
        if (claimWon) 'current_turn': {'id': 'queue-item', 'status': 'running'},
      };
            return responsePending.future;
          }
          if (path.contains('/commands/')) {
            receiptReads.add(request.url.pathSegments.last);
            if (receipt != null) return http.Response(jsonEncode({'data': receipt}), 200);
          }
          if (path.endsWith('/events')) {
            return http.Response('', 200, headers: {'content-type': 'text/event-stream'});
          }
          if (path.endsWith('/messages')) return http.Response('{"data":[]}', 200);
          return http.Response('Not found', 404);
        }),
      );
      Future<void> show(BridgeClient client) async {
        await tester.pumpWidget(_TestApp(home: _sessionScreen(
          session: _session(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        )));
        await tester.pumpAndSettle();
      }
      final client = connect();
      await show(client);
      final input = find.byKey(const Key('session-message-input'));
      await tester.enterText(input, 'Existing draft');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('user-message-withdraw-action-queued-message')));
      await tester.pumpAndSettle();
      expect(commands.single['type'], 'withdraw');
      expect(tester.widget<TextField>(input).controller!.text, 'Existing draft');
      await tester.enterText(input, 'Edited draft');
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      client.dispose();
      responsePending.complete(http.Response('Reply lost', 503));
      await tester.pump();
      final reconnected = connect();
      await show(reconnected);
      expect(tester.widget<TextField>(input).controller!.text, claimWon ? 'Edited draft' : 'Edited draft\n\nAnother task');
      expect(commands, hasLength(1));
      expect(receiptReads, [commands.single['command_id'], commands.single['command_id']]);
      expect(find.byKey(const ValueKey('user-message-bubble-queued-message')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      reconnected.dispose();
    });
  }

  for (final action in ['withdraw', 'dismiss']) {
    testWidgets(
        '$action queued message preserves the expected following messages',
        (tester) async {
      final sendBodies = <Map<String, dynamic>>[];
      final firstSendCompleter = Completer<http.Response>();
      final client = BridgeClient(
        httpClient: _FakeHttpClient((request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({'data': []}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/events') {
            return http.Response(
              '',
              200,
              headers: {'content-type': 'text/event-stream'},
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/sessions/session-1/messages') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            sendBodies.add(body);
            if (sendBodies.length == 1) {
              return firstSendCompleter.future;
            }
            return http.Response(
              jsonEncode({
                'data': {
                  'user_message': _messageJson(
                    id: 'server-user-${sendBodies.length}',
                    sessionId: 'session-1',
                    role: 'user',
                    content: body['content'] as String,
                    createdAt: '2026-05-09T10:00:0${sendBodies.length}.000',
                  ),
                  'reply': _messageJson(
                    id: 'server-reply-${sendBodies.length}',
                    sessionId: 'session-1',
                    role: 'assistant',
                    content: '',
                    createdAt: '2026-05-09T10:00:1${sendBodies.length}.000',
                  ),
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        }),
      );

      await tester.pumpWidget(
        _TestApp(
          home: _sessionScreen(
            session: _session(),
            client: client,
            enableSpeechServices: false,
          ),
        ),
      );
      await tester.pump();

      final input = find.byKey(const Key('session-message-input'));
      await tester.enterText(input, 'First message');
      await tester.pump();
      await tester.tap(find.byKey(const Key('session-send-button')));
      await tester.pump();

      await tester.enterText(input, 'Queued one');
      await tester.pump();
      await tester.tap(find.byKey(const Key('session-send-button')));
      await tester.pump();

      await tester.enterText(input, 'Queued two');
      await tester.pump();
      await tester.tap(find.byKey(const Key('session-send-button')));
      await tester.pump();

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer();
      final queuedHoverRegion = find.ancestor(
        of: find.text('Queued one'),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget.key is ValueKey<String> &&
              (widget.key! as ValueKey<String>)
                  .value
                  .startsWith('user-message-hover-'),
        ),
      );
      await mouse.moveTo(tester.getCenter(queuedHoverRegion));
      await tester.pump();

      final queuedMessageBubble = tester.widget<Container>(
        find
            .ancestor(
              of: find.text('Queued one'),
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is Container &&
                    widget.key is ValueKey<String> &&
                    (widget.key! as ValueKey<String>).value.startsWith(
                          'user-message-bubble-local-',
                        ),
              ),
            )
            .first,
      );
      final queuedMessageId =
          (queuedMessageBubble.key! as ValueKey<String>).value.substring(
                'user-message-bubble-'.length,
              );
      final withdrawAction = find.byKey(
        ValueKey('user-message-$action-action-$queuedMessageId'),
      );
      expect(withdrawAction, findsOneWidget);
      await tester.tap(withdrawAction);
      await tester.pump();

      expect(find.text('First message'), findsOneWidget);
      expect(find.text('Queued one'),
          action == 'withdraw' ? findsOneWidget : findsNothing);
      expect(find.text('Queued two'), findsOneWidget);
      expect(tester.widget<TextField>(input).controller?.text,
          action == 'withdraw' ? 'Queued one' : isEmpty);
    },
        variant: const TargetPlatformVariant(
            <TargetPlatform>{TargetPlatform.linux}));
  }

  testWidgets('composer action icons are reachable by tab', (tester) async {
    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages(const <Map<String, dynamic>>[]),
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.tap(input);
    await tester.pump();
    await tester.enterText(input, 'Tab flow');
    await tester.pump();

    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'session-message-input-focus',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      isNot('session-message-input-focus'),
    );
    expect(
      _primaryFocusIsWithin(
        tester,
        find.byKey(const Key('session-image-picker-button')),
      ),
      isTrue,
    );

    await _tabUntilFocusWithin(
      tester,
      find.byKey(const Key('session-send-button')),
      maxTabs: 3,
    );
    expect(
      _primaryFocusIsWithin(
        tester,
        find.byKey(const Key('session-send-button')),
      ),
      isTrue,
    );

    await _tabUntilFocusWithin(
      tester,
      input,
      maxTabs: 3,
    );
    expect(
      _primaryFocusIsWithin(tester, input),
      isTrue,
    );
  },
      variant:
          const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.linux}));

  testWidgets('composer stays expanded while action buttons are focused',
      (tester) async {
    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages(const <Map<String, dynamic>>[]),
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.tap(input);
    await tester.pump();

    expect(find.byKey(const Key('session-send-button')), findsNothing);

    await tester.enterText(input, 'Tab flow');
    await tester.pump();
    expect(find.byKey(const Key('session-send-button')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    expect(find.byKey(const Key('session-send-button')), findsOneWidget);
    expect(
      _primaryFocusIsWithin(
        tester,
        find.byKey(const Key('session-image-picker-button')),
      ),
      isTrue,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    expect(find.byKey(const Key('session-send-button')), findsOneWidget);
    expect(
      _primaryFocusIsWithin(
        tester,
        find.byKey(const Key('session-send-button')),
      ),
      isTrue,
    );
  },
      variant:
          const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.linux}));

  testWidgets('composer action icons are reachable by shift tab in reverse',
      (tester) async {
    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages(const <Map<String, dynamic>>[]),
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.tap(input);
    await tester.pump();
    await tester.enterText(input, 'Reverse tab flow');
    await tester.pump();

    await _tabUntilFocusWithin(
      tester,
      find.byKey(const Key('session-send-button')),
      maxTabs: 4,
    );

    expect(
      _primaryFocusIsWithin(
        tester,
        find.byKey(const Key('session-send-button')),
      ),
      isTrue,
    );

    await _tabUntilFocusWithin(
      tester,
      find.byKey(const Key('session-image-picker-button')),
      maxTabs: 3,
      reverse: true,
    );
    expect(
      _primaryFocusIsWithin(
        tester,
        find.byKey(const Key('session-image-picker-button')),
      ),
      isTrue,
    );

    await _tabUntilFocusWithin(
      tester,
      input,
      maxTabs: 3,
      reverse: true,
    );
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'session-message-input-focus',
    );
  },
      variant:
          const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.linux}));

  testWidgets(
      'tool activity stays with active reply turn when a queued message exists',
      (tester) async {
    final events = StreamController<List<int>>();
    final sendBodies = <Map<String, dynamic>>[];
    final firstSendCompleter = Completer<http.Response>();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({'data': []}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/events') {
            return http.Response(
              '',
              200,
              headers: {'content-type': 'text/event-stream'},
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/sessions/session-1/messages') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            sendBodies.add(body);
            if (sendBodies.length == 1) {
              return firstSendCompleter.future;
            }
            return http.Response(
              jsonEncode({
                'data': {
                  'user_message': _messageJson(
                    id: 'server-user-${sendBodies.length}',
                    sessionId: 'session-1',
                    role: 'user',
                    content: body['content'] as String,
                    createdAt: '2026-05-09T10:00:0${sendBodies.length}.000',
                  ),
                  'reply': _messageJson(
                    id: 'server-reply-${sendBodies.length}',
                    sessionId: 'session-1',
                    role: 'assistant',
                    content: '',
                    createdAt: '2026-05-09T10:00:1${sendBodies.length}.000',
                  ),
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.enterText(input, 'First message');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();

    await tester.enterText(input, 'Second message');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'assistant-tool-anchor',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Still working',
              createdAt: '2026-05-09T10:00:02.000',
            ),
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'system-tool-1',
              sessionId: 'session-1',
              role: 'system',
              content: '[command:completed] ls',
              createdAt: '2026-05-09T10:00:03.000',
            ),
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    final toolChip = find
        .ancestor(
          of: find.textContaining('ls'),
          matching: find.byType(InkWell),
        )
        .first;
    final firstMessageBubble = find
        .ancestor(
          of: find.text('First message'),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget.key is ValueKey<String> &&
                (widget.key! as ValueKey<String>)
                    .value
                    .startsWith('user-message-bubble-'),
          ),
        )
        .first;
    final secondMessageBubble = find
        .ancestor(
          of: find.text('Second message'),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget.key is ValueKey<String> &&
                (widget.key! as ValueKey<String>)
                    .value
                    .startsWith('user-message-bubble-'),
          ),
        )
        .first;

    expect(find.descendant(of: firstMessageBubble, matching: toolChip),
        findsNothing);
    expect(find.descendant(of: secondMessageBubble, matching: toolChip),
        findsNothing);
    expect(tester.getTopLeft(toolChip).dy, greaterThan(0));

    await events.close();
  });

  testWidgets(
      'queued follow-up message stays visually after the active reply turn',
      (tester) async {
    final events = StreamController<List<int>>();
    final sendBodies = <Map<String, dynamic>>[];
    final firstSendCompleter = Completer<http.Response>();
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({'data': []}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/events') {
            return http.Response(
              '',
              200,
              headers: {'content-type': 'text/event-stream'},
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/sessions/session-1/messages') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            sendBodies.add(body);
            if (sendBodies.length == 1) {
              return firstSendCompleter.future;
            }
            return http.Response(
              jsonEncode({
                'data': {
                  'user_message': _messageJson(
                    id: 'server-user-${sendBodies.length}',
                    sessionId: 'session-1',
                    role: 'user',
                    content: body['content'] as String,
                    createdAt: '2026-05-09T10:00:0${sendBodies.length}.000',
                  ),
                  'reply': _messageJson(
                    id: 'server-reply-${sendBodies.length}',
                    sessionId: 'session-1',
                    role: 'assistant',
                    content: '',
                    createdAt: '2026-05-09T10:00:1${sendBodies.length}.000',
                  ),
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.enterText(input, 'First message');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();

    await tester.enterText(input, 'Second message');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'assistant-tool-anchor-2',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Still working',
              createdAt: '2026-05-09T10:00:02.000',
            ),
          },
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'system-tool-2',
              sessionId: 'session-1',
              role: 'system',
              content: '[command:completed] ls',
              createdAt: '2026-05-09T10:00:03.000',
            ),
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    final firstMessageBubble = find
        .ancestor(
          of: find.text('First message'),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget.key is ValueKey<String> &&
                (widget.key! as ValueKey<String>)
                    .value
                    .startsWith('user-message-bubble-'),
          ),
        )
        .first;
    final secondMessageBubble = find
        .ancestor(
          of: find.text('Second message'),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget.key is ValueKey<String> &&
                (widget.key! as ValueKey<String>)
                    .value
                    .startsWith('user-message-bubble-'),
          ),
        )
        .first;

    expect(
      tester.getTopLeft(secondMessageBubble).dy,
      greaterThan(tester.getTopLeft(firstMessageBubble).dy),
    );

    await events.close();
  });

  testWidgets('hovering queued message shows edit action', (tester) async {
    final sendBodies = <Map<String, dynamic>>[];
    final firstSendCompleter = Completer<http.Response>();
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sendBodies.add(body);
          if (sendBodies.length == 1) {
            return firstSendCompleter.future;
          }
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-${sendBodies.length}',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:0${sendBodies.length}.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-${sendBodies.length}',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:1${sendBodies.length}.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byKey(const Key('session-message-input'));
    await tester.enterText(input, 'First message');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();

    await tester.enterText(input, 'Queued draft');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer();
    final queuedHoverRegion = find.ancestor(
      of: find.text('Queued draft'),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>)
                .value
                .startsWith('user-message-hover-'),
      ),
    );
    await mouse.moveTo(
      tester.getCenter(queuedHoverRegion),
    );
    await tester.pump();

    final withdrawAction = find.byKey(
      const Key('user-message-withdraw-action'),
    );
    final editAction = find.byKey(const Key('user-message-edit-action'));
    expect(withdrawAction.first, findsOneWidget);
    expect(editAction.first, findsOneWidget);

    await tester.tap(editAction.first);
    await tester.pump();

    expect(
      tester.widget<TextField>(input).controller?.text,
      'Queued draft',
    );
  },
      variant:
          const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.linux}));

  testWidgets('voice mode toggle switches composer to hold-to-talk',
      (tester) async {
    final speechService = _FakeSpeechInputService(initializeResult: true);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages(const <Map<String, dynamic>>[]),
          speechInputService: speechService,
          ttsService: _FakeTtsService(systemAvailable: true),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('session-message-input')), findsOneWidget);
    expect(
      find.byKey(const Key('session-hold-to-talk-button')),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('session-voice-mode-toggle')));
    await tester.pump();

    expect(find.byKey(const Key('session-message-input')), findsNothing);
    expect(
      find.byKey(const Key('session-hold-to-talk-button')),
      findsOneWidget,
    );
    expect(speechService.startListeningCalls, 0);
    expect(
      tester
          .getSize(find.byKey(const Key('session-hold-to-talk-button')))
          .height,
      tester.getSize(find.byKey(const Key('session-voice-mode-toggle'))).height,
    );

    final holdButton = find.byKey(const Key('session-hold-to-talk-button'));
    final start = tester.getCenter(holdButton);
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(find.text('Slide up for text or cancel'), findsOneWidget);
    expect(speechService.startListeningCalls, 1);

    await gesture.moveTo(Offset(start.dx - 120, start.dy - 120));
    await tester.pump();

    expect(
        find.byKey(const Key('session-voice-release-insert')), findsOneWidget);
    expect(
        find.byKey(const Key('session-voice-release-cancel')), findsOneWidget);

    await gesture.up();
    await tester.pump();
  });

  testWidgets('pressing enter keeps the current draft on mobile',
      (tester) async {
    final sentBodies = <Map<String, dynamic>>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          sentBodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response('unexpected send', 500);
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byType(TextField);
    await tester.tap(input);
    await tester.pump();
    await tester.enterText(input, 'Hello');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    final field = tester.widget<TextField>(input);
    expect(field.keyboardType, TextInputType.multiline);
    expect(field.textInputAction, TextInputAction.newline);
    expect(sentBodies, isEmpty);
    expect(field.controller!.text, 'Hello');
  },
      variant: const TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.android,
      }));

  testWidgets('focusing the mobile composer keeps the latest history visible',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages(_conversationMessages(12)),
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('session-message-input')));
    await tester.pump();

    expect(find.text('Answer 12'), findsOneWidget);
    expect(
      tester
          .getSize(find.byKey(const Key('session-text-composer-surface')))
          .height,
      greaterThan(48),
    );
  },
      variant: const TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.android,
      }));

  testWidgets('keyboard insets resize the mobile session without rebuilding its body',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(_TestApp(
      home: _sessionScreen(
        session: _session(),
        client: _clientForMessages(_conversationMessages(12)),
        enableSpeechServices: false,
      ),
    ));
    await tester.pumpAndSettle();
    final input = find.byKey(const Key('session-message-input'));
    await tester.tap(input);
    await tester.enterText(input, 'draft');
    await tester.pumpAndSettle();

    final composer = find.byKey(const Key('session-composer'));
    final before = tester.widget(composer);
    for (final inset in <double>[64, 180, 336, 160, 0, 336, 0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      await tester.pump();
      expect(tester.widget(composer), same(before));
      expect(tester.getRect(input).bottom, lessThanOrEqualTo(844 - inset));
      expect(tester.widget<TextField>(input).controller!.text, 'draft');
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('mobile composer settings opens the model panel after focus',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages(const <Map<String, dynamic>>[]),
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('session-message-input')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-composer-settings-button')));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-model-button')));
    await tester.pump();

    final modelInput = find.byKey(const Key('session-model-custom-input'));
    expect(modelInput, findsOneWidget);
    expect(tester.getRect(modelInput).bottom, lessThanOrEqualTo(508));
  },
      variant: const TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.android,
      }));

  testWidgets('assistant reply refreshes generated session title',
      (tester) async {
    var refreshedSession = false;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/v2/sessions/session-1/state') {
          final state = _domainStateJson([]);
          (state['session'] as Map)['title'] = 'Generated title';
          return http.Response(jsonEncode({'data': state}), 200);
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:00.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Done',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1') {
          refreshedSession = true;
          return http.Response(
            jsonEncode({
              'data': {
                'session': _sessionJson(title: 'Generated title'),
                'git_status': null,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(title: 'New session'),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Generated title'), findsOneWidget);

    final input = find.byType(TextField);
    await tester.tap(input);
    await tester.enterText(input, 'Name this session');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(refreshedSession, isTrue);
    expect(find.text('Generated title'), findsOneWidget);
  },
      variant: const TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.linux,
      }));

  testWidgets('auto speak sends speech playback system prompt', (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(autoSpeakReplies: true),
    );
    final sentBodies = <Map<String, dynamic>>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/cancel') {
          return http.Response(
            jsonEncode({
              'data': {'ok': true}
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sentBodies.add(body);
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-auto-speak-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:00.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-auto-speak-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byType(TextField);
    await tester.enterText(input, 'Read this back');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(sentBodies, hasLength(1));
    expect(sentBodies.single['input_mode'], 'text');
    expect(
      sentBodies.single['system_prompt'],
      allOf(
        isA<String>(),
        contains('played aloud with text-to-speech'),
        contains('unless the user explicitly asks'),
      ),
    );
  });

  testWidgets('brief reply session sends compression system prompt',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        compressAssistantReplies: true,
        compressAssistantReplyMaxChars: 80,
      ),
    );
    final sentBodies = <Map<String, dynamic>>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/cancel') {
          return http.Response(
            jsonEncode({
              'data': {'ok': true}
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sentBodies.add(body);
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-brief-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:00.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-brief-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(briefReplyMode: true),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byType(TextField);
    await tester.enterText(input, 'Summarize this');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(sentBodies, hasLength(1));
    expect(sentBodies.single['input_mode'], 'text');
    expect(
      sentBodies.single['system_prompt'],
      allOf(
        isA<String>(),
        contains('Keep the assistant reply brief'),
        contains('ideally within 80 characters'),
        contains('unless the user explicitly asks for detail'),
      ),
    );
  });

  testWidgets('disabled compression setting omits compression system prompt',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(compressAssistantReplies: false),
    );
    final sentBodies = <Map<String, dynamic>>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/cancel') {
          return http.Response(
            jsonEncode({
              'data': {'ok': true}
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sentBodies.add(body);
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-compression-disabled-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:00.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-compression-disabled-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(briefReplyMode: true),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byType(TextField);
    await tester.enterText(input, 'Do not compress this');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(sentBodies, hasLength(1));
    expect(sentBodies.single['input_mode'], 'text');
    expect(sentBodies.single.containsKey('system_prompt'), isFalse);
  });

  testWidgets('disabled speech playback prompt omits system prompt',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        autoSpeakReplies: true,
        speechPlaybackPromptEnabled: false,
      ),
    );
    final sentBodies = <Map<String, dynamic>>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sentBodies.add(body);
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-no-playback-prompt-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:00.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-no-playback-prompt-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byType(TextField);
    await tester.enterText(input, 'Read this back');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(sentBodies, hasLength(1));
    expect(sentBodies.single['input_mode'], 'text');
    expect(sentBodies.single.containsKey('system_prompt'), isFalse);
  });

  testWidgets('session shows chat skeleton while loading messages',
      (tester) async {
    final gate = Completer<void>();
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          await gate.future;
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'assistant-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Loaded reply',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('session-chat-skeleton')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    gate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Loaded reply'), findsOneWidget);
  });

  testWidgets('session chat skeleton is constrained on desktop while loading',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1600, 1200);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final gate = Completer<void>();
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          await gate.future;
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('session-chat-skeleton')), findsOneWidget);
    final frames = find.byKey(const Key('session-chat-skeleton-frame'));
    expect(frames, findsNWidgets(4));
    expect(tester.getSize(frames.first).width, 860);

    gate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('pressing shift enter inserts a newline without sending',
      (tester) async {
    final sentBodies = <Map<String, dynamic>>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          sentBodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response('unexpected send', 500);
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final input = find.byType(TextField);
    await tester.tap(input);
    await tester.pump();
    await tester.enterText(input, 'Hello');
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();

    final field = tester.widget<TextField>(input);
    expect(sentBodies, isEmpty);
    expect(field.controller!.text, 'Hello\n');
    expect(
        field.controller!.selection, const TextSelection.collapsed(offset: 6));
  },
      variant:
          const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.linux}));

  testWidgets('tool activity is shown below assistant replies', (tester) async {
    final client = _clientForMessages([
      _messageJson(
        id: 'user-1',
        sessionId: 'session-1',
        role: 'user',
        content: 'Inspect this project',
        createdAt: '2026-05-09T10:00:00.000',
      ),
      _messageJson(
        id: 'assistant-1',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'I checked the relevant files.',
        createdAt: '2026-05-09T10:00:01.000',
      ),
      _messageJson(
        id: 'system-1',
        sessionId: 'session-1',
        role: 'system',
        content: '[command:completed] rg -n "tool" lib/src (exit 0)',
        createdAt: '2026-05-09T10:00:02.000',
      ),
    ]);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final assistantReply = find.text('I checked the relevant files.');
    final toolActivity = find.textContaining('rg -n "tool" lib/src');
    expect(assistantReply, findsOneWidget);
    expect(toolActivity, findsOneWidget);
    expect(find.byIcon(Icons.build_outlined), findsNothing);
    expect(
      find.byKey(const ValueKey('tool-entry-loading-indicator')),
      findsNothing,
    );
    expect(
      tester.getTopLeft(toolActivity.first).dy,
      greaterThan(tester.getBottomLeft(assistantReply).dy),
    );
  });

  testWidgets('tool activity follows message order within a turn',
      (tester) async {
    final client = _clientForMessages([
      _messageJson(
        id: 'user-1',
        sessionId: 'session-1',
        role: 'user',
        content: 'Inspect this project',
        createdAt: '2026-05-09T10:00:00.000',
      ),
      _messageJson(
        id: 'system-1',
        sessionId: 'session-1',
        role: 'system',
        content: '[command:started] rg -n "tool" lib/src',
        createdAt: '2026-05-09T10:00:01.000',
      ),
      _messageJson(
        id: 'system-2',
        sessionId: 'session-1',
        role: 'system',
        content: '[command:completed] rg -n "tool" lib/src (exit 0)',
        createdAt: '2026-05-09T10:00:02.000',
      ),
      _messageJson(
        id: 'assistant-1',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'I found the relevant files.',
        createdAt: '2026-05-09T10:00:03.000',
      ),
    ]);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final assistantReply = find.text('I found the relevant files.');
    final toolActivity = find.textContaining('rg -n "tool" lib/src');
    expect(assistantReply, findsOneWidget);
    expect(toolActivity, findsOneWidget);
    final toolActivityText = tester.widget<Text>(toolActivity);
    expect(toolActivityText.maxLines, 1);
    expect(toolActivityText.overflow, TextOverflow.ellipsis);
    expect(find.textContaining('rg -n "tool" lib/src'), findsOneWidget);
    expect(find.byIcon(Icons.build_outlined), findsNothing);
    expect(find.text('2'), findsNothing);
    final toolSurface = tester.widget<Material>(
      find.ancestor(of: toolActivity, matching: find.byType(Material)).first,
    );
    expect(toolSurface.color, isNot(Colors.transparent));
    expect(toolSurface.shape, isNull);
    expect(
      toolSurface.borderRadius,
      BorderRadius.circular(AppSpacing.radiusCapsule),
    );
    expect(
      tester.getBottomLeft(toolActivity).dy,
      lessThan(tester.getTopLeft(assistantReply).dy),
    );

    await tester.tap(toolActivity);
    await tester.pumpAndSettle();
    expect(find.textContaining('Command · Started'), findsNothing);
    expect(find.textContaining('Command · Completed'), findsNWidgets(2));
  });

  testWidgets('reasoning detail remains visible after completion',
      (tester) async {
    final client = _clientForMessages([
      _messageJson(
        id: 'user-1',
        sessionId: 'session-1',
        role: 'user',
        content: 'Inspect this project',
        createdAt: '2026-05-09T10:00:00.000',
      ),
      _messageJson(
        id: 'system-1',
        sessionId: 'session-1',
        role: 'system',
        content: '[reasoning] Comparing the two implementations',
        createdAt: '2026-05-09T10:00:01.000',
      ),
      _messageJson(
        id: 'system-2',
        sessionId: 'session-1',
        role: 'system',
        content: '[reasoning] complete',
        createdAt: '2026-05-09T10:00:02.000',
      ),
    ]);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(
      find.textContaining('Comparing the two implementations'),
      findsOneWidget,
    );
    expect(find.text('Reasoning · complete'), findsNothing);
  });

  for (final status in ['idle', 'running']) {
    testWidgets('runtime status summaries follow domain state when $status',
        (tester) async {
      final state = _domainStateJson([
        _messageJson(
          id: 'user-1',
          sessionId: 'session-1',
          role: 'user',
          content: 'Fix remote desktop',
          createdAt: '2026-05-09T10:00:00.000',
        ),
        _messageJson(
          id: 'thread-status',
          sessionId: 'session-1',
          role: 'system',
          content: '[thread] active',
          createdAt: '2026-05-09T10:00:01.000',
        ),
        _messageJson(
          id: 'assistant-1',
          sessionId: 'session-1',
          role: 'assistant',
          content: 'Tests passed',
          createdAt: '2026-05-09T10:00:02.000',
        ),
        _messageJson(
          id: 'command-status',
          sessionId: 'session-1',
          role: 'system',
          content: '[status] command still running',
          createdAt: '2026-05-09T10:00:03.000',
        ),
      ], status: status);
      for (final turn in state['turns'] as List) {
        for (final segment in turn['segments'] as List) {
          for (final activity in segment['activities'] as List) {
            activity['state'] = status == 'running' ? 'running' : 'completed';
          }
        }
      }
      await tester.pumpWidget(_TestApp(
          home: _sessionScreen(
        session: _session(),
        client: _clientForDomainState(state),
        enableSpeechServices: false,
      )));
      await tester.pump();
      expect(find.textContaining('command still running'),
          status == 'running' ? findsOneWidget : findsNothing);
      expect(find.textContaining('active'),
          status == 'running' ? findsOneWidget : findsNothing);
      if (status == 'idle') {
        expect(find.textContaining('Completed'), findsNWidgets(2));
      }
    });
  }

  for (final terminalStatus in ['completed', 'cancelled']) {
    for (final update in ['snapshot', 'event', 'recovery']) {
      testWidgets(
          'terminal domain $update clears stale running state when $terminalStatus',
          (tester) async {
        final messages = [
          _messageJson(
            id: 'user-1',
            sessionId: 'session-1',
            role: 'user',
            content: 'Build Android APK',
            createdAt: '2026-05-09T10:00:00.000',
          ),
          _messageJson(
            id: 'assistant-1',
            sessionId: 'session-1',
            role: 'assistant',
            content: 'Waiting for Android build',
            createdAt: '2026-05-09T10:00:01.000',
          ),
          _messageJson(
            id: 'command-1',
            sessionId: 'session-1',
            role: 'system',
            content: '[command:completed] ps -eo pid,ppid,comm',
            createdAt: '2026-05-09T10:00:02.000',
          ),
        ];
        final running = _domainStateJson(messages, status: 'running');
        final terminal = _domainStateJson(messages, cursor: 1);
        final terminalTurn = (terminal['turns'] as List).single as Map;
        terminalTurn['status'] = terminalStatus;
        terminalTurn['version'] = 2;
        // Older Bridge snapshots can leave the nested partial reply running
        // after its owning turn has already ended.
        final assistantSegment =
            (terminalTurn['segments'] as List).first as Map;
        (assistantSegment['message'] as Map)['state'] = 'running';
        var currentState = update == 'snapshot' ? terminal : running;
        var snapshotLoads = 0;
        final events = StreamController<List<int>>.broadcast();
        final client = BridgeClient(
          httpClient: _StreamingEventHttpClient(
            events: events.stream,
            handler: (request) async {
              if (request.method == 'GET' &&
                  request.url.path == '/v2/sessions/session-1/state') {
                snapshotLoads += 1;
                return http.Response(
                  jsonEncode({'data': currentState}),
                  200,
                  headers: {'content-type': 'application/json'},
                );
              }
              return http.Response('not found', 404);
            },
          ),
        );
        await tester.pumpWidget(_TestApp(
          home: _sessionScreen(
            session: _session().copyWith(status: SessionStatus.running),
            client: client,
            enableSpeechServices: false,
          ),
        ));
        await tester.pump();
        await tester.pump();

        if (update != 'snapshot') {
          expect(find.byKey(const Key('session-stop-reply-button')),
              findsOneWidget);
          currentState = terminal;
          events.add(utf8.encode('id: 1\ndata: ${jsonEncode({
                'event_id': 1,
                'event_type': 'turn.status_changed',
                'payload': update == 'recovery'
                    ? <String, dynamic>{}
                    : {
                        'session': terminal['session'],
                        'turn': terminalTurn,
                      },
              })}\n\n'));
          await tester.pump();
          await tester.pump();
          for (var attempt = 0;
              attempt < 10 &&
                  find
                      .byKey(const Key('session-stop-reply-button'))
                      .evaluate()
                      .isNotEmpty;
              attempt += 1) {
            await tester.pump(const Duration(milliseconds: 20));
          }
        }

        expect(snapshotLoads, update == 'recovery' ? 2 : 1);
        expect(find.text('Waiting for Android build'), findsOneWidget);
        expect(
            find.byKey(const Key('session-stop-reply-button')), findsNothing);
        expect(find.byKey(const ValueKey('tool-entry-loading-indicator')),
            findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        await events.close();
      });
    }
  }

  for (final action in ['check', 'recover']) {
    testWidgets('execution health $action preserves history and composer draft',
        (tester) async {
      await tester.binding.setSurfaceSize(
        action == 'check' ? const Size(390, 844) : const Size(1280, 840),
      );
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final started = DateTime.now().subtract(const Duration(minutes: 10));
      final messages = [
        _messageJson(
            id: 'original-user',
            sessionId: 'session-1',
            role: 'user',
            content: 'Build the APK',
            createdAt: started.toIso8601String()),
        _messageJson(
            id: 'original-reply',
            sessionId: 'session-1',
            role: 'assistant',
            content: 'Library build already completed',
            createdAt:
                started.add(const Duration(seconds: 1)).toIso8601String()),
        _messageJson(
            id: 'original-command',
            sessionId: 'session-1',
            role: 'system',
            content: '[command:completed] build library',
            createdAt:
                started.add(const Duration(seconds: 2)).toIso8601String()),
      ];
      var state = _domainStateJson(messages, status: 'running');
      (state['turns'] as List).single['execution'] = {
        'phase': 'waiting_for_tool',
        'phase_started_at': started.toIso8601String(),
        'last_progress_at': started.toIso8601String(),
      };
      var checks = 0;
      var cancellations = 0;
      final continuations = <Map<String, dynamic>>[];
      final events = StreamController<List<int>>.broadcast();
      final client = BridgeClient(
          httpClient: _StreamingEventHttpClient(
              events: events.stream,
              handler: (request) async {
                if (request.method == 'GET' &&
                    request.url.path == '/v2/sessions/session-1/state') {
                  return http.Response(jsonEncode({'data': state}), 200,
                      headers: {'content-type': 'application/json'});
                }
                if (request.method == 'POST' &&
                    request.url.path ==
                        '/v2/sessions/session-1/turns/turn-1/check') {
                  checks += 1;
                  ((state['turns'] as List).single['execution']
                          as Map)['last_checked_at'] =
                      DateTime.now().toIso8601String();
                  state['cursor'] = 1;
                  return http.Response(
                      jsonEncode({
                        'data': {'requested': true}
                      }),
                      202);
                }
                if (request.method == 'POST' &&
                    request.url.path ==
                        '/v2/sessions/session-1/turns/turn-1/cancel') {
                  cancellations += 1;
                  state = _domainStateJson(messages, cursor: 1);
                  (state['turns'] as List).single['status'] = 'cancelled';
                  return http.Response(
                      jsonEncode({
                        'data': {'cancelled': true}
                      }),
                      200);
                }
                if (request.method == 'POST' &&
                    request.url.path ==
                        '/v2/sessions/session-1/turns/turn-1/recover') {
                  cancellations += 1;
                  final body = jsonDecode(request.body) as Map<String, dynamic>;
                  continuations.add(body);
                  state = _domainStateJson([
                    ...messages,
                    _messageJson(
                        id: body['user_message_id'] as String,
                        sessionId: 'session-1',
                        role: 'user',
                        content: body['content'] as String,
                        createdAt: DateTime.now().toIso8601String())
                  ], status: 'running', cursor: 2);
                  final turns = state['turns'] as List;
                  turns.first['status'] = 'cancelled';
                  turns.last['id'] = body['turn_id'];
                  (state['session'] as Map)['active_turn_id'] = body['turn_id'];
                  return http.Response(
                      jsonEncode({
                        'data': {'accepted': true, 'turn_id': body['turn_id']}
                      }),
                      202);
                }
                return http.Response('not found', 404);
              }));
      await tester.pumpWidget(_TestApp(
          home: _sessionScreen(
              session: _session().copyWith(status: SessionStatus.running),
              client: client,
              enableSpeechServices: false)));
      await tester.pump();
      await tester.pump();
      final status = find.byKey(const Key('session-execution-status'));
      final input = find.byKey(const Key('session-message-input'));
      expect(status, findsOneWidget);
      expect(
        tester.getBottomLeft(status).dy,
        lessThan(tester.getTopLeft(input).dy),
      );
      expect(find.textContaining('Waiting for tool results'), findsOneWidget);
      await tester.enterText(input, 'Unsent scratch draft');
      await tester.pump();
      await tester.tap(find.byKey(Key(action == 'check'
          ? 'session-execution-check'
          : 'session-execution-stop-continue')));
      for (var i = 0; i < 8; i += 1) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(find.text('Library build already completed'), findsOneWidget);
      final editable = tester.widget<EditableText>(
          find.descendant(of: input, matching: find.byType(EditableText)));
      expect(editable.controller.text, 'Unsent scratch draft');
      expect(checks, action == 'check' ? 1 : 0);
      expect(cancellations, action == 'recover' ? 1 : 0);
      expect(continuations, hasLength(action == 'recover' ? 1 : 0));
      if (action == 'recover') {
        expect(continuations.single['turn_id'], isNot('turn-1'));
        expect(continuations.single['content'],
            contains('without repeating completed operations'));
        expect(status, findsNothing);
      } else {
        expect(status, findsOneWidget);
        final turn = (state['turns'] as List).single as Map<String, dynamic>;
        (turn['execution'] as Map)['last_progress_at'] =
            DateTime.now().toIso8601String();
        turn['version'] = (turn['version'] as int) + 1;
        events.add(utf8.encode('id: 2\ndata: ${jsonEncode({
              'event_id': 2,
              'event_type': 'turn.execution_changed',
              'payload': {'session': state['session'], 'turn': turn},
            })}\n\n'));
        await tester.pump();
        await tester.pump();
        expect(status, findsNothing);
        expect(editable.controller.text, 'Unsent scratch draft');

        await tester.tap(find.byKey(const Key('session-header-more-button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(
            find.byKey(const Key('session-header-execution-status')));
        await tester.pump();
        expect(status, findsOneWidget);
        expect(find.textContaining('Recent progress received'), findsOneWidget);
        await tester.tap(find.byKey(const Key('session-execution-dismiss')));
        await tester.pump();
        expect(status, findsNothing);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await events.close();
    });
  }

  for (final stalled in [false, true]) {
    testWidgets(
        stalled
            ? 'execution health stalled tool shows a waiting marker'
            : 'active tool activity shows a loading indicator', (tester) async {
      final messages = [
        _messageJson(
          id: 'user-1',
          sessionId: 'session-1',
          role: 'user',
          content: 'Inspect this project',
          createdAt: '2026-05-09T10:00:00.000',
        ),
        _messageJson(
          id: 'assistant-1',
          sessionId: 'session-1',
          role: 'assistant',
          content: '',
          createdAt: '2026-05-09T10:00:00.500',
        ),
        _messageJson(
          id: 'system-1',
          sessionId: 'session-1',
          role: 'system',
          content: '[command:started] rg -n "tool" lib/src',
          createdAt: '2026-05-09T10:00:01.000',
        ),
      ];
      final state = _domainStateJson(messages, status: 'running');
      if (stalled) {
        final lastProgress = DateTime.now()
            .subtract(const Duration(minutes: 10))
            .toIso8601String();
        (state['turns'] as List).single['execution'] = {
          'phase': 'waiting_for_tool',
          'phase_started_at': lastProgress,
          'last_progress_at': lastProgress
        };
      }
      final client = _clientForDomainState(state);

      await tester.pumpWidget(
        _TestApp(
          home: _sessionScreen(
            session: _session().copyWith(status: SessionStatus.running),
            client: client,
            enableSpeechServices: false,
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('rg -n "tool" lib/src'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('tool-entry-loading-indicator')),
        stalled ? findsNothing : findsOneWidget,
      );
      expect(find.byKey(const ValueKey('tool-entry-waiting-indicator')),
          stalled ? findsOneWidget : findsNothing);
      expect(find.text('Working...'), findsNothing);
      expect(find.byType(CircularProgressIndicator),
          stalled ? findsNothing : findsOneWidget);
      expect(find.byIcon(Icons.build_outlined), findsNothing);
    });
  }

  testWidgets('session initially shows only the most recent turns',
      (tester) async {
    final requests = <http.Request>[];
    final client = _clientForPaginatedMessages(
      _conversationMessages(30),
      requests: requests,
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Question 1'), findsNothing);
    expect(find.text('Answer 1'), findsNothing);
    expect(find.text('Answer 30'), findsOneWidget);
    expect(requests.first.url.queryParameters['limit'], '50');
  });

  testWidgets('initial page backfills when latest messages are only tools',
      (tester) async {
    final messages = <Map<String, dynamic>>[
      _messageJson(
        id: 'user-1',
        sessionId: 'session-1',
        role: 'user',
        content: 'Question before tools',
        createdAt: '2026-05-09T10:00:00.000',
      ),
      _messageJson(
        id: 'assistant-1',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'Answer before tools',
        createdAt: '2026-05-09T10:00:01.000',
      ),
      for (var index = 1; index <= 12; index += 1)
        _messageJson(
          id: 'system-$index',
          sessionId: 'session-1',
          role: 'system',
          content: 'Tool event $index',
          createdAt:
              '2026-05-09T10:00:${(index + 1).toString().padLeft(2, '0')}.000',
        ),
    ];
    final requests = <http.Request>[];
    final client = _clientForPaginatedMessages(
      messages,
      requests: requests,
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Question before tools'), findsOneWidget);
    expect(find.text('Answer before tools'), findsOneWidget);
    expect(requests, hasLength(1));
    expect(requests.first.url.queryParameters['limit'], '50');
  });

  testWidgets(
      'initial page advances to newer messages when API defaults oldest-first',
      (tester) async {
    final requests = <http.Request>[];
    final messages = _conversationMessages(18);
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          requests.add(request);
          final afterId = request.url.queryParameters['after_id'];
          if (afterId == null) {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': messages.sublist(0, 12),
                  'has_more': true,
                  'next_cursor': 'assistant-6',
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          final start =
              messages.indexWhere((message) => message['id'] == afterId) + 1;
          final end = math.min(start + 12, messages.length);
          final pageMessages = messages.sublist(start, end);
          return http.Response(
            jsonEncode({
              'data': {
                'messages': pageMessages,
                'has_more': end < messages.length,
                'next_cursor':
                    pageMessages.isEmpty ? afterId : pageMessages.last['id'],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Answer 18'), findsOneWidget);
    expect(find.text('Answer 6'), findsNothing);
    expect(
      requests.any((request) =>
          request.url.queryParameters['after_id'] == 'assistant-6'),
      isTrue,
    );
  });

  testWidgets('latest assistant-only page is still shown on first load',
      (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': {
                'messages': [
                  _messageJson(
                    id: 'assistant-99',
                    sessionId: 'session-1',
                    role: 'assistant',
                    content: 'Newest assistant reply',
                    createdAt: '2026-05-09T10:09:00.000',
                  ),
                ],
                'has_more': true,
                'next_cursor': 'assistant-99',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Newest assistant reply'), findsOneWidget);
  });

  testWidgets('initial page backfills when content does not fill viewport',
      (tester) async {
    final requests = <http.Request>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          requests.add(request);
          final beforeId = request.url.queryParameters['before_id'];
          if (beforeId == null) {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': [
                    _messageJson(
                      id: 'user-3',
                      sessionId: 'session-1',
                      role: 'user',
                      content: 'Question 3',
                      createdAt: '2026-05-09T10:00:04.000',
                    ),
                    _messageJson(
                      id: 'assistant-3',
                      sessionId: 'session-1',
                      role: 'assistant',
                      content: 'Answer 3',
                      createdAt: '2026-05-09T10:00:05.000',
                    ),
                  ],
                  'has_more': true,
                  'next_cursor': 'user-3',
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          expect(beforeId, 'user-3');
          return http.Response(
            jsonEncode({
              'data': {
                'messages': [
                  _messageJson(
                    id: 'user-2',
                    sessionId: 'session-1',
                    role: 'user',
                    content: 'Question 2',
                    createdAt: '2026-05-09T10:00:02.000',
                  ),
                  _messageJson(
                    id: 'assistant-2',
                    sessionId: 'session-1',
                    role: 'assistant',
                    content: 'Answer 2',
                    createdAt: '2026-05-09T10:00:03.000',
                  ),
                ],
                'has_more': false,
                'next_cursor': null,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Question 2'), findsOneWidget);
    expect(find.text('Answer 2'), findsOneWidget);
    expect(find.text('Question 3'), findsOneWidget);
    expect(find.text('Answer 3'), findsOneWidget);
    expect(
      requests
          .where(
              (request) => request.url.queryParameters['before_id'] == 'user-3')
          .length,
      1,
    );
  });

  testWidgets('message page ignores entries from other sessions',
      (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': {
                'messages': [
                  _messageJson(
                    id: 'assistant-1',
                    sessionId: 'session-1',
                    role: 'assistant',
                    content: 'Current session reply',
                    createdAt: '2026-05-09T10:09:00.000',
                  ),
                  _messageJson(
                    id: 'foreign-1',
                    sessionId: 'session-2',
                    role: 'assistant',
                    content: 'Foreign session reply',
                    createdAt: '2026-05-09T10:09:01.000',
                  ),
                ],
                'has_more': false,
                'next_cursor': null,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Current session reply'), findsOneWidget);
    expect(find.text('Foreign session reply'), findsNothing);
  });

  testWidgets('scrolling to the top loads older message page', (tester) async {
    final requests = <http.Request>[];
    final client = _clientForPaginatedMessages(
      _conversationMessages(30),
      requests: requests,
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Question 1'), findsNothing);
    expect(find.byKey(const ValueKey('session-history-loader')), findsNothing);

    final messageList = find.byType(ListView).first;
    for (var attempt = 0;
        attempt < 6 && find.text('Question 1').evaluate().isEmpty;
        attempt += 1) {
      await tester.drag(messageList, const Offset(0, 1200));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(
      requests
          .where((request) =>
              request.url.queryParameters['before_sequence'] == '28')
          .length,
      1,
    );
  });

  testWidgets('loading older messages preserves the visible message position',
      (tester) async {
    final requests = <http.Request>[];
    final messages = _conversationMessages(30);
    final olderPage = Completer<http.Response>();
    final all = _domainStateJson(messages);
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/v2/sessions/session-1/state') {
          requests.add(request);
          final beforeId = request.url.queryParameters['before_sequence'];
          if (beforeId == null) {
            return http.Response(
              jsonEncode({
                'data': {
                  ...all,
                  'turns': (all['turns'] as List).sublist(27, 30),
                  'has_more_turns': true,
                  'next_before_sequence': 28,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return olderPage.future;
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final messageList = find.byType(ListView).first;
    await tester.drag(messageList, const Offset(0, 1200));
    await tester.pump();

    final scroll = tester
        .state<ScrollableState>(find
            .descendant(of: messageList, matching: find.byType(Scrollable))
            .first)
        .position;
    scroll.jumpTo(
        scroll.pixels.clamp(scroll.minScrollExtent, scroll.maxScrollExtent));
    await tester.pump();
    final anchor = find.byKey(const ValueKey('user-message-bubble-user-28'));
    expect(anchor, findsOneWidget);
    final anchorTopBefore = tester.getTopLeft(anchor).dy;
    expect(
        find.byKey(const ValueKey('session-history-loader')), findsOneWidget);

    olderPage.complete(
      http.Response(
        jsonEncode({
          'data': {
            ...all,
            'turns': (all['turns'] as List).sublist(24, 27),
            'has_more_turns': true,
            'next_before_sequence': 25,
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const ValueKey('session-history-loader')), findsNothing);
    expect(anchor, findsOneWidget);
    expect(tester.getTopLeft(anchor).dy, closeTo(anchorTopBefore, 1));
    expect(find.text('Question 28'), findsOneWidget);
    expect(requests.last.url.queryParameters['before_sequence'], '28');
  });

  testWidgets('overlapping history page does not render duplicate messages',
      (tester) async {
    final requests = <http.Request>[];
    final messages = _conversationMessages(8);
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          requests.add(request);
          final beforeId = request.url.queryParameters['before_id'];
          if (beforeId == null) {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': messages.sublist(10, 16),
                  'has_more': true,
                  'next_cursor': 'user-6',
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({
              'data': {
                'messages': messages.sublist(8, 14),
                'has_more': true,
                'next_cursor': 'user-5',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Question 6'), findsOneWidget);
    expect(find.text('Answer 6'), findsOneWidget);

    final messageList = find.byType(ListView).first;
    await tester.drag(messageList, const Offset(0, 1200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();

    expect(find.text('Question 6'), findsOneWidget);
    expect(find.text('Answer 6'), findsOneWidget);

    await tester.drag(messageList, const Offset(0, 500));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Question 5'), findsOneWidget);
    expect(find.text('Answer 5'), findsOneWidget);
    expect(find.text('Question 6'), findsOneWidget);
    expect(find.text('Answer 6'), findsOneWidget);
  });

  testWidgets('empty stale history page keeps loaded messages visible',
      (tester) async {
    final requests = <http.Request>[];
    final messages = _conversationMessages(8);
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          requests.add(request);
          final beforeId = request.url.queryParameters['before_id'];
          if (beforeId == null) {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': messages.sublist(10, 16),
                  'has_more': true,
                  'next_cursor': 'user-6',
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({
              'data': {
                'messages': <Map<String, dynamic>>[],
                'has_more': true,
                'next_cursor': beforeId,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Question 6'), findsOneWidget);
    expect(find.text('Answer 8'), findsOneWidget);

    final messageList = find.byType(ListView).first;
    await tester.drag(messageList, const Offset(0, 1200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Question 6'), findsOneWidget);
    expect(find.text('Answer 8'), findsOneWidget);
    expect(find.byKey(const ValueKey('session-history-loader')), findsNothing);
    expect(
      requests
          .where(
              (request) => request.url.queryParameters['before_id'] == 'user-6')
          .length,
      1,
    );
  });

  testWidgets('restore keeps event messages that arrive before reload finishes',
      (tester) async {
    final initialMessages = [
      _messageJson(
        id: 'assistant-1',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'Initial reply',
        createdAt: '2026-05-09T10:00:01.000',
      ),
    ];
    final restoreMessages = Completer<http.Response>();
    final eventController = StreamController<List<int>>.broadcast();
    var messageRequestCount = 0;
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: eventController.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            messageRequestCount += 1;
            if (messageRequestCount == 1) {
              return http.Response(
                jsonEncode({
                  'data': {
                    'messages': initialMessages,
                    'has_more': false,
                    'next_cursor': null,
                  },
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return restoreMessages.future;
          }
          if (request.method == 'GET' &&
              request.url.path == '/projects/project-1/sessions') {
            return http.Response(
              jsonEncode({
                'data': [
                  _sessionJson(),
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1') {
            return http.Response(
              jsonEncode({
                'data': {
                  'session': _sessionJson(),
                  'git_status': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Initial reply'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();

    eventController.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.completed',
            'payload': _messageJson(
              id: 'assistant-2',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Reply from event',
              createdAt: '2026-05-09T10:00:02.000',
            ),
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Reply from event'), findsNothing);

    restoreMessages.complete(
      http.Response(
        jsonEncode({
          'data': {
            'messages': initialMessages,
            'has_more': false,
            'next_cursor': null,
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Initial reply'), findsOneWidget);
    expect(find.text('Reply from event'), findsOneWidget);

    await eventController.close();
  });

  testWidgets('restore merges latest page without dropping loaded history',
      (tester) async {
    final initialMessages = [
      _messageJson(
        id: 'user-1',
        sessionId: 'session-1',
        role: 'user',
        content: 'Older question',
        createdAt: '2026-05-09T10:00:00.000',
      ),
      _messageJson(
        id: 'assistant-1',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'Older answer',
        createdAt: '2026-05-09T10:00:01.000',
      ),
      _messageJson(
        id: 'user-2',
        sessionId: 'session-1',
        role: 'user',
        content: 'Latest question',
        createdAt: '2026-05-09T10:00:02.000',
      ),
      _messageJson(
        id: 'assistant-2',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'Latest answer',
        createdAt: '2026-05-09T10:00:03.000',
      ),
    ];
    final latestPage = [
      _messageJson(
        id: 'user-2',
        sessionId: 'session-1',
        role: 'user',
        content: 'Latest question',
        createdAt: '2026-05-09T10:00:02.000',
      ),
      _messageJson(
        id: 'assistant-2',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'Latest answer from refresh',
        createdAt: '2026-05-09T10:00:03.000',
      ),
    ];
    var messageRequestCount = 0;
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          messageRequestCount += 1;
          if (messageRequestCount == 1) {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': initialMessages,
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({
              'data': {
                'messages': request.url.queryParameters['after_id'] == null
                    ? latestPage
                    : const <Map<String, dynamic>>[],
                'has_more': request.url.queryParameters['after_id'] == null,
                'next_cursor': request.url.queryParameters['after_id'] == null
                    ? 'user-2'
                    : null,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/projects/project-1/sessions') {
          return http.Response(
            jsonEncode({
              'data': [_sessionJson()],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1') {
          return http.Response(
            jsonEncode({
              'data': {
                'session': _sessionJson(),
                'git_status': null,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Older question'), findsOneWidget);
    expect(find.text('Latest answer'), findsOneWidget);
    expect(find.byKey(const ValueKey('session-history-loader')), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Older question'), findsOneWidget);
    expect(find.text('Older answer'), findsOneWidget);
    expect(find.text('Latest answer from refresh'), findsOneWidget);
    expect(find.byKey(const ValueKey('session-history-loader')), findsNothing);
  });

  testWidgets('restore does not clear streamed assistant content',
      (tester) async {
    final initialMessages = [
      _messageJson(
        id: 'user-1',
        sessionId: 'session-1',
        role: 'user',
        content: 'Older question',
        createdAt: '2026-05-09T10:00:00.000',
      ),
      _messageJson(
        id: 'assistant-1',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'Older answer',
        createdAt: '2026-05-09T10:00:01.000',
      ),
    ];
    final events = StreamController<List<int>>.broadcast();
    var messageRequestCount = 0;
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            messageRequestCount += 1;
            if (messageRequestCount == 1) {
              return http.Response(
                jsonEncode({
                  'data': {
                    'messages': initialMessages,
                    'has_more': false,
                    'next_cursor': null,
                  },
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': [
                    _messageJson(
                      id: 'assistant-2',
                      sessionId: 'session-1',
                      role: 'assistant',
                      content: '',
                      createdAt: '2026-05-09T10:00:03.000',
                    ),
                  ],
                  'has_more': true,
                  'next_cursor': 'assistant-2',
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/projects/project-1/sessions') {
            return http.Response(
              jsonEncode({
                'data': [_sessionJson()],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1') {
            return http.Response(
              jsonEncode({
                'data': {
                  'session': _sessionJson(),
                  'git_status': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-2',
              'content': 'Streamed first part',
            },
          },
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-2',
              'content': 'Streamed first part and final part',
            },
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Streamed first part and final part'), findsOneWidget);
    final markdown = find.descendant(
      of: find.byKey(const ValueKey('assistant-message-bubble-assistant-2')),
      matching: find.bySubtype<MarkdownBody>(),
    );
    expect(markdown, findsOneWidget);
    expect(
      tester.widget<MarkdownBody>(markdown).data,
      'Streamed first part and final part',
    );

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Streamed first part and final part'), findsOneWidget);
    final markdownAfterRestore = find.descendant(
      of: find.byKey(const ValueKey('assistant-message-bubble-assistant-2')),
      matching: find.bySubtype<MarkdownBody>(),
    );
    expect(markdownAfterRestore, findsOneWidget);
    expect(
      tester.widget<MarkdownBody>(markdownAfterRestore).data,
      'Streamed first part and final part',
    );
    expect(find.byKey(const ValueKey('session-history-loader')), findsNothing);

    await events.close();
  });

  testWidgets(
      'restore prefers server content over stale streamed assistant content',
      (tester) async {
    final events = StreamController<List<int>>.broadcast();
    var messageRequestCount = 0;
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            messageRequestCount += 1;
            final messages = messageRequestCount == 1
                ? const <Map<String, dynamic>>[]
                : <Map<String, dynamic>>[
                    _messageJson(
                      id: 'assistant-2',
                      sessionId: 'session-1',
                      role: 'assistant',
                      content: 'Fresh server content',
                      createdAt: '2026-05-09T10:00:01.000',
                    ),
                  ];
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': messages,
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/projects/project-1/sessions') {
            return http.Response(
              jsonEncode({
                'data': [_sessionJson()],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1') {
            return http.Response(
              jsonEncode({
                'data': {
                  'session': _sessionJson(),
                  'git_status': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'message.updated',
            'payload': {
              'message_id': 'assistant-2',
              'content': 'Stale streamed content',
            },
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Stale streamed content'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Fresh server content'), findsOneWidget);
    expect(find.text('Stale streamed content'), findsNothing);

    await events.close();
  });

  testWidgets('scroll to bottom button appears after reading older history',
      (tester) async {
    final client = _clientForMessages(_conversationMessages(30));

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    final button = find.byKey(const Key('session-scroll-to-bottom-button'));
    double buttonOpacity() => tester
        .widget<AnimatedOpacity>(
          find
              .ancestor(
                of: button,
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        )
        .opacity;

    await tester.pumpAndSettle();
    expect(buttonOpacity(), 0);

    final messageList = find.byType(ListView).first;
    await tester.drag(messageList, const Offset(0, 900));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(buttonOpacity(), 1);

    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));

    expect(buttonOpacity(), 0);
  });

  testWidgets('assistant replies render markdown content', (tester) async {
    final client = _clientForMessages([
      _messageJson(
        id: 'assistant-1',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'Read the **guide** at [docs](https://example.com/docs).',
        createdAt: '2026-05-09T10:00:01.000',
      ),
    ]);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Read the guide at docs.'), findsOneWidget);
    expect(
      find.text('Read the **guide** at [docs](https://example.com/docs).'),
      findsNothing,
    );
  });

  testWidgets('user messages render markdown content', (tester) async {
    final client = _clientForMessages([
      _messageJson(
        id: 'user-1',
        sessionId: 'session-1',
        role: 'user',
        content: 'Please check **this** [image](assets/result.png).',
        createdAt: '2026-05-09T10:00:00.000',
      ),
    ]);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Please check this image.'), findsOneWidget);
    expect(
      find.text('Please check **this** [image](assets/result.png).'),
      findsNothing,
    );
  });

  testWidgets('user image path shows preview card and loads via bridge',
      (tester) async {
    final requests = <http.Request>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        requests.add(request);
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'user-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: 'Please check assets/result.png',
                  createdAt: '2026-05-09T10:00:00.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/files') {
          return http.Response.bytes(
            _tinyPngBytes,
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(
        find.byKey(const ValueKey('user-image-card-user-1-assets/result.png')),
        findsOneWidget);

    await tester.tap(find.byKey(
      const ValueKey('user-image-card-user-1-assets/result.png'),
    ));
    await tester.pump();
    await tester.pump();

    expect(find.text('Image preview'), findsNothing);
    expect(find.byKey(const ValueKey('image-preview-dialog')), findsNothing);
    expect(
      find.byKey(const ValueKey('image-preview-fullscreen')),
      findsOneWidget,
    );

    final fileRequests =
        requests.where((request) => request.url.path == '/files').toList();
    expect(fileRequests, isNotEmpty);
    expect(
      fileRequests.map((request) => request.url.queryParameters),
      everyElement(
        equals({
          'path': 'assets/result.png',
          'session_id': 'session-1',
        }),
      ),
    );
  });

  testWidgets('assistant image path shows preview card and loads via bridge',
      (tester) async {
    final requests = <http.Request>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        requests.add(request);
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'assistant-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Saved image at assets/result.png',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/files') {
          return http.Response.bytes(
            _tinyPngBytes,
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(
        find.byKey(const ValueKey(
            'assistant-image-card-assistant-1-assets/result.png')),
        findsOneWidget);

    await tester.tap(find.byKey(
      const ValueKey('assistant-image-card-assistant-1-assets/result.png'),
    ));
    await tester.pump();
    await tester.pump();

    expect(find.text('Image preview'), findsNothing);
    expect(find.byKey(const ValueKey('image-preview-dialog')), findsNothing);
    expect(
      find.byKey(const ValueKey('image-preview-fullscreen')),
      findsOneWidget,
    );

    final fileRequests =
        requests.where((request) => request.url.path == '/files').toList();
    expect(fileRequests, isNotEmpty);
    expect(
      fileRequests.map((request) => request.url.queryParameters),
      everyElement(
        equals({
          'path': 'assets/result.png',
          'session_id': 'session-1',
        }),
      ),
    );
  });

  testWidgets('assistant mp4 path shows video preview card', (tester) async {
    final requests = <http.Request>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        requests.add(request);
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'assistant-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Saved video at assets/demo.mp4',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/files') {
          return http.Response.bytes(
            const <int>[0, 0, 0, 0],
            200,
            headers: {'content-type': 'video/mp4'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(
        const ValueKey('assistant-image-card-assistant-1-assets/demo.mp4'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey(
          'video-thumbnail-icon-assistant-1-assets/demo.mp4',
        ),
      ),
      findsOneWidget,
    );

    final fileRequest = requests.singleWhere(
      (request) => request.url.path == '/files',
    );
    expect(fileRequest.url.queryParameters, {
      'path': 'assets/demo.mp4',
      'session_id': 'session-1',
    });
  });

  testWidgets('same image path in separate assistant messages reloads file',
      (tester) async {
    final requests = <http.Request>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        requests.add(request);
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'assistant-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'First image at assets/result.png',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
                _messageJson(
                  id: 'assistant-2',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Updated image at assets/result.png',
                  createdAt: '2026-05-09T10:00:02.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/files') {
          return http.Response.bytes(
            _tinyPngBytes,
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(
        const ValueKey('assistant-image-card-assistant-1-assets/result.png'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('assistant-image-card-assistant-2-assets/result.png'),
      ),
      findsOneWidget,
    );
    expect(
      requests.where((request) => request.url.path == '/files'),
      hasLength(2),
    );
  });

  testWidgets(
      'same remote image url in separate assistant messages is distinct',
      (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'assistant-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'First image at https://example.com/result.png',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
                _messageJson(
                  id: 'assistant-2',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Updated image at https://example.com/result.png',
                  createdAt: '2026-05-09T10:00:02.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(
        const ValueKey(
          'assistant-image-card-assistant-1-https://example.com/result.png',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey(
          'assistant-image-card-assistant-2-https://example.com/result.png',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey(
          'remote-image-thumbnail-assistant-1-https://example.com/result.png',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey(
          'remote-image-thumbnail-assistant-2-https://example.com/result.png',
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('absolute image path preview does not send session scope',
      (tester) async {
    final requests = <http.Request>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        requests.add(request);
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'assistant-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Saved image at /tmp/result.png',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/files') {
          return http.Response.bytes(
            _tinyPngBytes,
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(
      const ValueKey('assistant-image-card-assistant-1-/tmp/result.png'),
    ));
    await tester.pump();
    await tester.pump();

    final fileRequests =
        requests.where((request) => request.url.path == '/files').toList();
    expect(fileRequests, isNotEmpty);
    expect(
      fileRequests.map((request) => request.url.queryParameters),
      everyElement(
        equals({
          'path': '/tmp/result.png',
        }),
      ),
    );
  });

  testWidgets('base64 image markdown shows preview card without bridge file',
      (tester) async {
    final requests = <http.Request>[];
    const dataUri = 'data:image/png;base64,'
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQImWP4z8AA'
        'AAMBAQAY3Y2xAAAAAElFTkSuQmCC';
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        requests.add(request);
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'assistant-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Preview inline image ![preview]($dataUri)',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final imageCard = find.byWidgetPredicate(
      (widget) =>
          widget is InkWell &&
          widget.key is ValueKey &&
          (widget.key as ValueKey<String>)
              .value
              .startsWith('assistant-image-card-assistant-1-data-image-'),
    );
    expect(imageCard, findsOneWidget);

    await tester.tap(imageCard);
    await tester.pump();
    await tester.pump();

    expect(find.text('Image preview'), findsNothing);
    expect(find.byKey(const ValueKey('image-preview-dialog')), findsNothing);
    expect(
      find.byKey(const ValueKey('image-preview-fullscreen')),
      findsOneWidget,
    );
    expect(
      requests.where((request) => request.url.path == '/files'),
      isEmpty,
    );
  });

  testWidgets('markdown image renders only the preview card', (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'assistant-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Preview:\n\n![result](assets/result.png)',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/files') {
          return http.Response.bytes(
            _tinyPngBytes,
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(Image), findsOneWidget);
    expect(
      find.byKey(
          const ValueKey('assistant-image-card-assistant-1-assets/result.png')),
      findsOneWidget,
    );
  });

  testWidgets('image preview opens directly fullscreen', (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'assistant-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Saved image at assets/result.png',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/files') {
          return http.Response.bytes(
            _tinyPngBytes,
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(
      const ValueKey('assistant-image-card-assistant-1-assets/result.png'),
    ));
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey('image-preview-fullscreen')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('image-preview-dialog')), findsNothing);
    expect(find.text('Dark'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Checker'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey(
      'image-preview-bg-_ImagePreviewBackdropMode.light',
    )));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('image-preview-fullscreen')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));

    expect(
      find.byKey(const ValueKey('image-preview-fullscreen')),
      findsNothing,
    );
  });

  testWidgets('image preview can navigate images in the same message',
      (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'assistant-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Saved images at assets/one.png and assets/two.png',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/files') {
          return http.Response.bytes(
            _tinyPngBytes,
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(
      const ValueKey('assistant-image-card-assistant-1-assets/one.png'),
    ));
    await tester.pump();
    await tester.pump();

    final previousButton = find.byKey(const ValueKey('image-preview-previous'));
    final nextButton = find.byKey(const ValueKey('image-preview-next'));
    expect(previousButton, findsOneWidget);
    expect(nextButton, findsOneWidget);
    expect(tester.widget<IconButton>(previousButton).onPressed, isNull);
    expect(tester.widget<IconButton>(nextButton).onPressed, isNotNull);

    await tester.tap(nextButton);
    await tester.pump();

    expect(tester.widget<IconButton>(previousButton).onPressed, isNotNull);
    expect(tester.widget<IconButton>(nextButton).onPressed, isNull);
  });

  testWidgets('invalid local image path hides preview card', (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'assistant-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Saved image at assets/missing.png',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/files') {
          return http.Response('missing', 404);
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey(
          'assistant-image-card-assistant-1-assets/missing.png')),
      findsNothing,
    );
    expect(find.text('Image attachment'), findsNothing);
  });

  testWidgets('svg image path opens preview', (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'assistant-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Saved image at assets/diagram.svg',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' && request.url.path == '/files') {
          return http.Response(
            _tinySvg,
            200,
            headers: {'content-type': 'image/svg+xml'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(
        find.byKey(const ValueKey(
            'assistant-image-card-assistant-1-assets/diagram.svg')),
        findsOneWidget);

    await tester.tap(find.byKey(
      const ValueKey('assistant-image-card-assistant-1-assets/diagram.svg'),
    ));
    await tester.pump();
    await tester.pump();

    expect(find.text('Image preview'), findsNothing);
    expect(find.byKey(const ValueKey('image-preview-dialog')), findsNothing);
    expect(
      find.byKey(const ValueKey('image-preview-fullscreen')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('image-preview-surface')), findsOneWidget);
  });

  for (final fileExists in [true, false]) {
    testWidgets(
        'session visualization opens the HTML preview, file exists: $fileExists',
        (tester) async {
      const recorderChannel = MethodChannel('com.llfbandit.record/messages');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(recorderChannel, (_) async => null);
      addTearDown(
          () => messenger.setMockMethodCallHandler(recorderChannel, null));
      final directory = Directory.systemTemp.createTempSync('visualization-');
      addTearDown(() => directory.deleteSync(recursive: true));
      const name = 'Drawing #1 (50%).html';
      final file = File('${directory.path}${Platform.pathSeparator}$name');
      if (fileExists) file.writeAsStringSync('<h1>Drawing motion</h1>');
      final payload = jsonEncode({'path': file.path});
      final client = _clientForMessages([
        _messageJson(
          id: 'assistant-visualization',
          sessionId: 'session-1',
          role: 'assistant',
          content: 'Drawing example\n\n\uE200visualize\uE202$payload\uE201',
          createdAt: '2026-05-09T10:00:01.000',
        ),
      ]);
      addTearDown(client.dispose);
      await tester.pumpWidget(_TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ));
      await tester.pump();
      await tester.pump();

      expect(find.text('Drawing example'), findsOneWidget);
      expect(find.textContaining('\uE200visualize'), findsNothing);
      await tester.tap(find.text('Open visualization'));
      await tester.runAsync(() async {
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }
      });
      await tester.pumpAndSettle();

      final preview = find.byType(SessionFilePreview);
      expect(tester.widget<SessionFilePreview>(preview).access.file.path,
          file.path);
      expect(find.text(name), findsOneWidget);
      if (fileExists) {
        expect(find.byType(SessionHtmlPreview), findsOneWidget);
      } else {
        expect(find.textContaining('not found'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('session PDF citation opens file details and download',
      (tester) async {
    const recorderChannel = MethodChannel('com.llfbandit.record/messages');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(recorderChannel, (_) async => null);
    addTearDown(
        () => messenger.setMockMethodCallHandler(recorderChannel, null));
    final directory = Directory.systemTemp.createTempSync('file-citation-');
    addTearDown(() => directory.deleteSync(recursive: true));
    const name = '图纸 #1 (50%).pdf';
    final file = File('${directory.path}${Platform.pathSeparator}$name')
      ..writeAsStringSync('%PDF-1.7\n');
    final client = _clientForMessages([
      _messageJson(
        id: 'assistant-file-citation',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'Drawing ready.\n\n'
            ':codex-file-citation{path="${file.path}" purpose="output"}',
        createdAt: '2026-05-09T10:00:01.000',
      ),
    ]);
    addTearDown(client.dispose);
    await tester.pumpWidget(_TestApp(
      home: _sessionScreen(
        session: _session(),
        client: client,
        enableSpeechServices: false,
      ),
    ));
    await tester.pump();
    await tester.pump();

    expect(find.text('Drawing ready.'), findsOneWidget);
    expect(find.textContaining(':codex-file-citation'), findsNothing);
    final download = find.byKey(const ValueKey('file-preview-download'));
    await tester.runAsync(() async {
      await tester.tap(find.text(name));
      await tester.pump(const Duration(milliseconds: 300));
      for (var i = 0; i < 8; i++) {
        if (download.evaluate().isNotEmpty &&
            tester.widget<FilledButton>(download).onPressed != null) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 30));
        await tester.pump(const Duration(milliseconds: 100));
      }
    });
    await tester.pumpAndSettle();

    final preview = tester.widget<SessionFilePreview>(
      find.byType(SessionFilePreview),
    );
    expect(preview.access.file.path, file.path);
    expect(find.text('File information'), findsOneWidget);
    expect(tester.widget<FilledButton>(download).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Markdown file preview defaults to rendered and can show source',
      (tester) async {
    // File IO completes in the real async zone, including after tab transitions.
    Future<void> settlePreview() async {
      await tester.runAsync(() async {
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }
      });
      await tester.pumpAndSettle();
    }

    const recorderChannel = MethodChannel('com.llfbandit.record/messages');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(recorderChannel, (_) async => null);
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(recorderChannel, null));
    final directory = Directory.systemTemp.createTempSync('markdown-preview-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final paragraphs =
        List.generate(24, (index) => 'Paragraph $index').join('\n\n');
    final file = File('${directory.path}/notes.md')
      ..writeAsStringSync('# Heading\n\n**Bold content**\n\n$paragraphs\n\n'
          '[Open child](./docs/child%20notes.md)\n\n$paragraphs');
    Directory('${directory.path}/docs').createSync();
    File('${directory.path}/docs/child notes.md').writeAsStringSync(
      '# Child document\n\n[Open sibling](../sibling.md#sibling-details)\n\n'
      '$paragraphs',
    );
    File('${directory.path}/sibling.md').writeAsStringSync(
      '# Sibling document\n\n$paragraphs\n\n## Sibling details\n\n$paragraphs',
    );
    final client = _clientForMessages([
      _messageJson(
          id: 'assistant-file',
          sessionId: 'session-1',
          role: 'assistant',
          content: '[Open notes](${file.path})',
          createdAt: '2026-05-09T10:00:01.000'),
    ]);
    await tester.pumpWidget(_TestApp(
        home: _sessionScreen(
      session: _session(),
      client: client,
      enableSpeechServices: false,
    )));
    await tester.pump();
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('Open notes'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await settlePreview();
    expect(find.byKey(const ValueKey('markdown-file-preview-rendered')),
        findsOneWidget);
    expect(find.text('Heading'), findsOneWidget);
    final document =
        find.byKey(const PageStorageKey('markdown-document-scroll'));
    final rendered =
        find.byKey(const ValueKey('markdown-file-preview-rendered'));
    ScrollPosition position() =>
        Scrollable.of(tester.element(rendered)).position;
    Future<void> wheel(double delta) async {
      await tester.sendEventToBinding(PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        position: tester.getCenter(document),
        scrollDelta: Offset(0, delta),
      ));
      await tester.pumpAndSettle();
    }

    await wheel(360);
    expect(position().pixels, greaterThan(0));
    expect(tester.takeException(), isNull);
    await wheel(-360);
    expect(position().pixels, 0);
    await tester.tap(find.text('Source'));
    await settlePreview();
    expect(find.byKey(const ValueKey('markdown-file-preview-content')),
        findsOneWidget);
    expect(find.textContaining('# Heading'), findsOneWidget);
    await tester.tap(find.text('Preview'));
    await settlePreview();
    await tester.ensureVisible(find.text('Open child'));
    await tester.pumpAndSettle();
    final notesOffset = position().pixels;
    expect(notesOffset, greaterThan(0));
    await tester.runAsync(() async {
      await tester.tap(find.text('Open child'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await settlePreview();
    expect(find.text('child notes.md'), findsOneWidget);
    expect(position().pixels, 0);
    expect(find.text('Child document').hitTestable(), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('Open sibling'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await settlePreview();
    expect(find.text('sibling.md'), findsOneWidget);
    expect(position().pixels, greaterThan(0));
    expect(find.text('Sibling details').hitTestable(), findsOneWidget);
    await wheel(-position().pixels);
    await tester.tap(find.text('Source'));
    await settlePreview();
    await tester.tap(find.text('Preview'));
    await settlePreview();
    expect(position().pixels, 0);
    expect(find.text('Sibling document').hitTestable(), findsOneWidget);
    for (final fileName in ['child notes.md', 'notes.md']) {
      await tester.tap(find.byKey(const Key('file-preview-back')));
      await settlePreview();
      expect(find.text(fileName), findsOneWidget);
    }
    expect(position().pixels, notesOffset);
    await tester.tap(find.byTooltip('Close').last);
    await settlePreview();
    final input = find.byKey(const Key('session-message-input'));
    expect(_primaryFocusIsWithin(tester, input), isTrue);
    await tester.enterText(input, 'draft');
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    expect(tester.widget<TextField>(input).controller!.text, 'draf');
  },
      variant:
          const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.linux}));

  testWidgets('assistant replies render styled code blocks', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      final client = _clientForMessages([
        _messageJson(
          id: 'assistant-code',
          sessionId: 'session-1',
          role: 'assistant',
          content: '''
```dart
void main() {
  print("hi");
}
```
''',
          createdAt: '2026-05-09T10:00:01.000',
        ),
      ]);

      await tester.pumpWidget(
        _TestApp(
          home: _sessionScreen(
            session: _session(),
            client: client,
            enableSpeechServices: false,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('void main() {'), findsOneWidget);
      expect(find.byType(Scrollbar), findsWidgets);
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('markdown message body uses one selection area per message',
      (tester) async {
    final client = _clientForMessages([
      _messageJson(
        id: 'assistant-multiline',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'First paragraph\n\nSecond paragraph',
        createdAt: '2026-05-09T10:00:01.000',
      ),
    ]);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final markdown = find.descendant(
      of: find.byKey(
          const ValueKey('assistant-message-bubble-assistant-multiline')),
      matching: find.bySubtype<MarkdownBody>(),
    );
    expect(markdown, findsOneWidget);
    expect(
      find.ancestor(of: markdown, matching: find.byType(SelectionArea)),
      findsOneWidget,
    );
    expect(tester.widget<MarkdownBody>(markdown).selectable, isFalse);
  });

  testWidgets('markdown horizontal rules remain visible after scrolling',
      (tester) async {
    final messages = _conversationMessages(11);
    messages[messages.length - 1] = _messageJson(
      id: 'assistant-11',
      sessionId: 'session-1',
      role: 'assistant',
      content: 'Before divider\n\n---\n\nAfter divider',
      createdAt: '2026-05-09T10:00:23.000',
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages(messages),
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
        find.byKey(const ValueKey('markdown-horizontal-rule')), findsOneWidget);

    final messageList = find.byType(ListView).first;
    await tester.drag(messageList, const Offset(0, 900));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));

    final scrollToBottomButton =
        find.byKey(const Key('session-scroll-to-bottom-button'));
    expect(scrollToBottomButton, findsOneWidget);
    await tester.tap(scrollToBottomButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));

    expect(
        find.byKey(const ValueKey('markdown-horizontal-rule')), findsOneWidget);
  });

  testWidgets('consecutive assistant messages render divider between bubbles',
      (tester) async {
    final client = _clientForMessages([
      _messageJson(
        id: 'user-1',
        sessionId: 'session-1',
        role: 'user',
        content: 'Start',
        createdAt: '2026-05-09T10:00:00.000',
      ),
      _messageJson(
        id: 'assistant-1',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'First assistant block',
        createdAt: '2026-05-09T10:00:01.000',
      ),
      _messageJson(
        id: 'assistant-2',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'Second assistant block',
        createdAt: '2026-05-09T10:00:02.000',
      ),
    ]);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('First assistant block'), findsOneWidget);
    expect(find.text('Second assistant block'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('assistant-message-divider')),
      findsOneWidget,
    );
  });

  testWidgets('assistant messages separated by user do not share divider',
      (tester) async {
    final client = _clientForMessages([
      _messageJson(
        id: 'user-1',
        sessionId: 'session-1',
        role: 'user',
        content: 'First prompt',
        createdAt: '2026-05-09T10:00:00.000',
      ),
      _messageJson(
        id: 'assistant-1',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'First reply',
        createdAt: '2026-05-09T10:00:01.000',
      ),
      _messageJson(
        id: 'user-2',
        sessionId: 'session-1',
        role: 'user',
        content: 'Second prompt',
        createdAt: '2026-05-09T10:00:02.000',
      ),
      _messageJson(
        id: 'assistant-2',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'Second reply',
        createdAt: '2026-05-09T10:00:03.000',
      ),
    ]);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('First reply'), findsOneWidget);
    expect(find.text('Second reply'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('assistant-message-divider')),
      findsNothing,
    );
  });

  testWidgets('assistant reply bubble expands on wider layouts',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1280, 1600);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final client = _clientForMessages([
      _messageJson(
        id: 'assistant-wide',
        sessionId: 'session-1',
        role: 'assistant',
        content:
            'This is a long assistant reply that should use more horizontal space on wider layouts. '
            'It includes enough text to wrap across multiple lines so the message bubble can grow '
            'close to its responsive maximum width instead of staying pinned to the old fixed width.',
        createdAt: '2026-05-09T10:00:01.000',
      ),
    ]);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final bubbleFinder =
        find.byKey(const ValueKey('assistant-message-bubble-assistant-wide'));
    expect(bubbleFinder, findsOneWidget);
    expect(tester.getSize(bubbleFinder).width, greaterThan(500));
    expect(tester.getSize(bubbleFinder).width, lessThanOrEqualTo(800));
  });

  testWidgets('user reply bubble expands on wider layouts', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1280, 1600);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final client = _clientForMessages([
      _messageJson(
        id: 'user-wide',
        sessionId: 'session-1',
        role: 'user',
        content:
            'This is a long user message that should use more horizontal space on wider layouts. '
            'It includes enough text to wrap across multiple lines so the message bubble can grow '
            'close to its responsive maximum width instead of staying pinned to the old fixed width.',
        createdAt: '2026-05-09T10:00:00.000',
      ),
    ]);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final bubbleFinder =
        find.byKey(const ValueKey('user-message-bubble-user-wide'));
    expect(bubbleFinder, findsOneWidget);
    expect(tester.getSize(bubbleFinder).width, greaterThan(500));
    expect(tester.getSize(bubbleFinder).width, lessThanOrEqualTo(800));
  });

  testWidgets('user image message bubble shrinks around image preview',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1280, 1600);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    const dataUri = 'data:image/png;base64,'
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/p9sAAAAASUVORK5CYII=';
    final client = _clientForMessages([
      _messageJson(
        id: 'user-image',
        sessionId: 'session-1',
        role: 'user',
        content: '你现在能看到这个图片吗\n\n![image]($dataUri)',
        createdAt: '2026-05-09T10:00:00.000',
      ),
    ]);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    final bubbleFinder =
        find.byKey(const ValueKey('user-message-bubble-user-image'));
    expect(bubbleFinder, findsOneWidget);
    expect(tester.getSize(bubbleFinder).width, lessThan(360));
  });

  testWidgets(
      'system speech stays disabled when system providers are unavailable',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.system,
        ttsProvider: TtsProvider.system,
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final speechService = _FakeSpeechInputService(initializeResult: false);
    final ttsService = _FakeTtsService(systemAvailable: false);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages([
            _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Reply ready',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ]),
          audioRecordingService: audioService,
          speechInputService: speechService,
          ttsService: ttsService,
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('session-voice-input-button')), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Play'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Stop playback'), findsNothing);
    expect(audioService.hasPermissionCalls, 0);
    expect(
      find.text(
        'System speech is unavailable on this device. Switch providers in Settings to use cloud speech.',
      ),
      findsNothing,
    );

    await _openSessionHeaderMenu(tester);

    final callModeButton = tester.widget<IconButton>(
      find.byKey(const Key('session-call-mode-button')),
    );
    expect(callModeButton.onPressed, isNull);
  });

  testWidgets(
      'disabled voice input shows system speech unavailable tooltip on tap and hides it',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.system,
        ttsProvider: TtsProvider.system,
      ),
    );
    final speechService = _FakeSpeechInputService(initializeResult: false);
    final ttsService = _FakeTtsService(systemAvailable: false);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages([
            _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Reply ready',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ]),
          speechInputService: speechService,
          ttsService: ttsService,
        ),
      ),
    );
    await tester.pump();

    const message =
        'System speech is unavailable on this device. Switch providers in Settings to use cloud speech.';
    expect(find.text(message), findsNothing);

    final voiceButtonFinder =
        find.byKey(const Key('session-voice-input-button'));
    await tester.tap(voiceButtonFinder);
    await tester.pump();

    expect(find.text(message), findsOneWidget);

    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text(message), findsNothing);
  });

  testWidgets('call mode entry is shown in the app bar instead of composer',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
        ttsProvider: TtsProvider.bridgeLocal,
        callModeAllowInterruptions: false,
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final ttsService = _FakeTtsService(systemAvailable: false);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages([
            _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Reply ready',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ]),
          audioRecordingService: audioService,
          ttsService: ttsService,
        ),
      ),
    );
    await tester.pump();

    await _openSessionHeaderMenu(tester);

    final callModeButton = tester.widget<IconButton>(
      find.byKey(const Key('session-call-mode-button')),
    );

    expect(find.byKey(const Key('session-call-mode-button')), findsOneWidget);
    expect(
        find.widgetWithText(OutlinedButton, 'Start call mode'), findsNothing);
    expect(callModeButton.onPressed, isNotNull);
  });

  testWidgets('bridge local ASR also enables the call mode entry',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
        ttsProvider: TtsProvider.bridgeLocal,
        callModeAllowInterruptions: false,
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final ttsService = _FakeTtsService(systemAvailable: false);
    final client = _clientForMessages([
      _messageJson(
        id: 'assistant-1',
        sessionId: 'session-1',
        role: 'assistant',
        content: 'Reply ready',
        createdAt: '2026-05-09T10:00:01.000',
      ),
    ]);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          audioRecordingService: audioService,
          ttsService: ttsService,
        ),
      ),
    );
    await tester.pump();

    await _openSessionHeaderMenu(tester);

    final callModeButton = tester.widget<IconButton>(
      find.byKey(const Key('session-call-mode-button')),
    );

    expect(find.byKey(const Key('session-call-mode-button')), findsOneWidget);
    expect(callModeButton.onPressed, isNotNull);
  });

  testWidgets(
      'system ASR call mode submits a final system-recognized utterance',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.system,
        callModeAllowInterruptions: false,
      ),
    );
    final sentBodies = <Map<String, dynamic>>[];
    final speechService = _FakeSpeechInputService(initializeResult: true);
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sentBodies.add(body);
          return http.Response(
            jsonEncode({'data': {}}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          speechInputService: speechService,
          ttsService: _FakeTtsService(systemAvailable: true),
        ),
      ),
    );
    await tester.pump();

    await _openSessionHeaderMenu(tester);
    final callModeButton = tester.widget<IconButton>(
      find.byKey(const Key('session-call-mode-button')),
    );
    expect(callModeButton.onPressed, isNotNull);

    await _enterCallModeFromHeader(tester);
    expect(speechService.startListeningCalls, 1);

    speechService.emitResult('system final transcript', isFinal: true);
    await tester.pump();
    await tester.pump();

    expect(speechService.stopListeningCalls, 1);
    expect(sentBodies, hasLength(1));
    expect(sentBodies.single['content'], 'system final transcript');
    expect(sentBodies.single['input_mode'], 'voice');
  });

  testWidgets(
      'selected realtime ASR plugin enables voice controls without system ASR',
      (tester) async {
    final plugin = InstalledSpeechPlugin(
      installedAt: DateTime(2026),
      manifest: const SpeechPluginManifest(
        id: 'websocket-asr',
        name: 'Websocket ASR',
        version: '1.0.0',
        capabilities: [SpeechPluginCapability.realtimeAsr],
        transport: SpeechPluginTransport.realtimeWebsocket,
        realtimeWebsocketUrl: 'wss://speech.example.com/realtime',
      ),
    );
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.system,
        installedPlugins: [plugin.toJson()],
        selectedPluginByCapability: const {
          'speech.realtime_asr': 'websocket-asr',
        },
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final speechService = _FakeSpeechInputService(initializeResult: false);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages(const []),
          audioRecordingService: audioService,
          speechInputService: speechService,
          bridgeRealtimeAsrService: _FakeBridgeRealtimeAsrService(),
          ttsService: _FakeTtsService(systemAvailable: false),
        ),
      ),
    );
    await tester.pump();

    expect(audioService.hasPermissionCalls, 1);
    expect(speechService.initializeCalls, 0);
    await tester.tap(find.byKey(const Key('session-voice-input-button')));
    await tester.pump();
    expect(audioService.startStreamCalls, 1);

    await _openSessionHeaderMenu(tester);
    final callModeButton = tester.widget<IconButton>(
      find.byKey(const Key('session-call-mode-button')),
    );
    expect(callModeButton.onPressed, isNotNull);
  });

  testWidgets('speech controls refresh after selecting an ASR plugin',
      (tester) async {
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final speechService = _FakeSpeechInputService(initializeResult: false);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages(const []),
          audioRecordingService: audioService,
          speechInputService: speechService,
          ttsService: _FakeTtsService(systemAvailable: false),
        ),
      ),
    );
    await tester.pump();

    final plugin = InstalledSpeechPlugin(
      installedAt: DateTime(2026),
      manifest: const SpeechPluginManifest(
        id: 'websocket-asr',
        name: 'Websocket ASR',
        version: '1.0.0',
        capabilities: [SpeechPluginCapability.realtimeAsr],
        transport: SpeechPluginTransport.realtimeWebsocket,
        realtimeWebsocketUrl: 'wss://speech.example.com/realtime',
      ),
    );
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        installedPlugins: [plugin.toJson()],
        selectedPluginByCapability: const {
          'speech.realtime_asr': 'websocket-asr',
        },
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(audioService.hasPermissionCalls, 1);
    expect(speechService.initializeCalls, 1);

    await _openSessionHeaderMenu(tester);
    final callModeButton = tester.widget<IconButton>(
      find.byKey(const Key('session-call-mode-button')),
    );
    expect(callModeButton.onPressed, isNotNull);
  });

  testWidgets('bridge local call mode sends final realtime transcript',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
        ttsProvider: TtsProvider.bridgeLocal,
        callModeAllowInterruptions: false,
      ),
    );
    final sentBodies = <Map<String, dynamic>>[];
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService();
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'assistant-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Reply ready',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sentBodies.add(body);
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-bridge-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:02.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-bridge-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:03.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          ttsService: _FakeTtsService(
            systemAvailable: false,
            completeOnSpeak: true,
          ),
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);

    expect(bridgeRealtimeService.startCalls, 1);
    expect(bridgeRealtimeService.lastConfig?.enableVad, isFalse);
    expect(bridgeRealtimeService.lastConfig?.endpointTrailingSilenceMs, isNull);
    expect(bridgeRealtimeService.lastConfig?.vadMinSilenceMs, isNull);
    bridgeRealtimeService.emitFinal('。');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(sentBodies, isEmpty);

    bridgeRealtimeService.emitPartial('Bridge partial transcript');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1300));

    expect(sentBodies, isEmpty);
    bridgeRealtimeService.emitFinal('Bridge final transcript');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();

    expect(sentBodies, hasLength(1));
    expect(sentBodies.single['content'], 'Bridge final transcript');
    expect(sentBodies.single['input_mode'], 'voice');
    expect(
      sentBodies.single['system_prompt'],
      allOf(
        isA<String>(),
        contains('A voice call is active'),
        contains('in a separate paragraph'),
      ),
    );
    expect(bridgeRealtimeService.startCalls, 1);
    expect(
      find.text('Thinking through your request').evaluate().length,
      greaterThanOrEqualTo(1),
    );
    expect(find.text('Preparing microphone'), findsNothing);
    expect(find.text('Preparing to listen'), findsNothing);
    expect(
      tester
          .widget<SessionCallModeView>(find.byType(SessionCallModeView))
          .isStarting,
      isFalse,
    );
  });

  testWidgets('bridge local call mode does not fill composer text',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
        ttsProvider: TtsProvider.bridgeLocal,
        callModeAllowInterruptions: false,
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService();
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': <Object?>[]}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response('', 200,
              headers: {'content-type': 'text/event-stream'});
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-bridge-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:02.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-bridge-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:03.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          ttsService: _FakeTtsService(
            systemAvailable: false,
            completeOnSpeak: true,
          ),
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);

    bridgeRealtimeService.emitPartial('Bridge partial transcript');
    await tester.pump();
    bridgeRealtimeService.emitFinal('Bridge final transcript');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byKey(const Key('call-mode-close-button')));
    await tester.pump();

    final field = find.byType(TextField);
    if (field.evaluate().isNotEmpty) {
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    }
  });

  testWidgets('bridge realtime startup failure cancels active recorder',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService(
      startError: StateError('websocket rejected'),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages([
            _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Reply ready',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ]),
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          ttsService: _FakeTtsService(
            systemAvailable: false,
            completeOnSpeak: true,
          ),
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);
    await tester.pump(const Duration(milliseconds: 50));

    expect(bridgeRealtimeService.startCalls, 1);
    expect(bridgeRealtimeService.cancelCalls, greaterThanOrEqualTo(1));
    expect(audioService.cancelCalls, greaterThanOrEqualTo(1));
    expect(find.byKey(const Key('session-voice-input-button')), findsOneWidget);
  });

  testWidgets(
      'bridge local call mode stops realtime ASR before submitting without interruptions',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
        ttsProvider: TtsProvider.bridgeLocal,
        callModeAllowInterruptions: false,
      ),
    );
    final events = <String>[];
    final sentBodies = <Map<String, dynamic>>[];
    final audioService = _FakeAudioRecordingService(
      hasPermissionResult: true,
      events: events,
    );
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService(
      events: events,
    );
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'assistant-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Reply ready',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          events.add('submit-message');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sentBodies.add(body);
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-bridge-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:02.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-bridge-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:03.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          ttsService: _FakeTtsService(
            systemAvailable: false,
            completeOnSpeak: true,
          ),
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);

    bridgeRealtimeService.emitFinal('Bridge final transcript');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();

    expect(sentBodies, hasLength(1));
    expect(sentBodies.single['content'], 'Bridge final transcript');
    expect(bridgeRealtimeService.cancelCalls, greaterThanOrEqualTo(1));
    expect(audioService.cancelCalls, greaterThanOrEqualTo(1));
    expect(
      events,
      containsAllInOrder([
        'bridge-cancel',
        'audio-cancel',
        'submit-message',
      ]),
    );
  });

  testWidgets('closing active call mode immediately leaves voice input state',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
        ttsProvider: TtsProvider.bridgeLocal,
        callModeAllowInterruptions: false,
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService();

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages([
            _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Reply ready',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ]),
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          ttsService: _FakeTtsService(
            systemAvailable: false,
            completeOnSpeak: true,
          ),
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);

    expect(find.byKey(const Key('call-mode-screen')), findsOneWidget);
    expect(bridgeRealtimeService.startCalls, 1);

    await tester.ensureVisible(find.byKey(const Key('call-mode-close-button')));
    await tester.tap(find.byKey(const Key('call-mode-close-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('call-mode-screen')), findsNothing);
    expect(find.byKey(const Key('session-voice-input-button')), findsOneWidget);
    expect(bridgeRealtimeService.cancelCalls, 1);
  });

  testWidgets('bridge local call mode can interrupt an in-flight reply',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
        ttsProvider: TtsProvider.bridgeLocal,
        callModeAllowInterruptions: true,
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService();
    final ttsService = _FakeTtsService(systemAvailable: false);
    final cancelledSessionIds = <String>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient.running((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'assistant-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Reply ready',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/cancel') {
          cancelledSessionIds.add('session-1');
          return http.Response(
            jsonEncode({
              'data': {'ok': true}
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(status: SessionStatus.running),
          client: client,
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          ttsService: ttsService,
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);

    bridgeRealtimeService.emitSpeechStarted();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(cancelledSessionIds, isEmpty);

    bridgeRealtimeService.emitPartial('interrupt now');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(cancelledSessionIds, ['session-1']);
    expect(ttsService.stopCalls, 0);
  });

  testWidgets('entering call mode keeps the conversation visible above the call bar',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final ttsService = _FakeTtsService(systemAvailable: false);
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService();

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages([
            _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Reply ready',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ]),
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          ttsService: ttsService,
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);

    expect(find.text('Voice chat'), findsNothing);
    expect(find.text('Reply ready'), findsOneWidget);
    expect(find.byKey(const Key('call-mode-screen')), findsOneWidget);
    expect(find.byKey(const ValueKey('session-composer')), findsOneWidget);
    expect(
      tester.getBottomLeft(find.byKey(const Key('call-mode-screen'))).dy,
      lessThanOrEqualTo(tester.getTopLeft(find.byKey(const ValueKey('session-composer'))).dy),
    );
    expect(find.text('Listening now'), findsOneWidget);
    expect(
      find.byKey(const Key('call-mode-subtitle-toggle-button')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('call-mode-primary-button')), findsOneWidget);
    expect(find.byKey(const Key('session-voice-input-button')), findsNothing);
    expect(find.byKey(const Key('session-send-button')), findsNothing);

    await tester.tap(find.byKey(const Key('call-mode-subtitle-toggle-button')));
    await tester.pump();

    expect(
      tester
          .widget<SessionCallModeView>(find.byType(SessionCallModeView))
          .subtitlesVisible,
      isFalse,
    );
    expect(find.byIcon(Icons.closed_caption_off_outlined), findsOneWidget);

    await tester.tap(find.byKey(const Key('call-mode-subtitle-toggle-button')));
    await tester.pump();

    expect(
      tester
          .widget<SessionCallModeView>(find.byType(SessionCallModeView))
          .subtitlesVisible,
      isTrue,
    );
    expect(find.byIcon(Icons.closed_caption_outlined), findsOneWidget);
  });

  testWidgets('call mode realtime hint updates during bridge speech capture',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService();

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages([
            _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Reply ready',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ]),
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          ttsService: _FakeTtsService(
            systemAvailable: false,
            completeOnSpeak: true,
          ),
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);

    expect(find.text('Listening now'), findsOneWidget);

    bridgeRealtimeService.emitPartial('hello there');
    await tester.pump();

    expect(find.text('Speech detected'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 700));

    expect(find.text('Waiting for you to finish'), findsOneWidget);
  });

  testWidgets('call mode mute cancels recognition while leaving the transcript visible',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
        ttsProvider: TtsProvider.bridgeLocal,
        callModeAllowInterruptions: true,
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService();
    final ttsService = _FakeTtsService(systemAvailable: false);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages([
            _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: '**Reply** ready\n\n'
                  ':codex-file-citation{path="/tmp/drawing.pdf" purpose="output"}',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ]),
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          ttsService: ttsService,
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);

    await tester.tap(find.byKey(const Key('call-mode-primary-button')));
    await tester.pump();

    expect(ttsService.spokenTexts, isEmpty);
    expect(find.byIcon(Icons.mic_off_outlined), findsOneWidget);
    expect(find.text('drawing.pdf'), findsOneWidget);
    expect(find.textContaining(':codex-file-citation'), findsNothing);

    bridgeRealtimeService.emitPartial('bad subtitle from speaker');
    await tester.pump();

    expect(find.text('bad subtitle from speaker'), findsNothing);
    expect(find.byKey(const Key('call-mode-body-text')), findsNothing);
  });

  testWidgets(
      'call mode shows pending speaker transcript but does not interrupt until matched',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
        ttsProvider: TtsProvider.bridgeLocal,
        callModeAllowInterruptions: true,
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService();
    final ttsService = _FakeTtsService(systemAvailable: false);
    final cancelledSessionIds = <String>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient.running((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'assistant-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Reply ready',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response('', 200,
              headers: {'content-type': 'text/event-stream'});
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/cancel') {
          cancelledSessionIds.add('session-1');
          return http.Response(
            jsonEncode({
              'data': {'ok': true}
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(status: SessionStatus.running),
          client: client,
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          ttsService: ttsService,
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);

    bridgeRealtimeService.emitPartial(
      'other speaker',
      speakerFilterActive: true,
    );
    await tester.pump();

    expect(cancelledSessionIds, isEmpty);
    final pendingText =
        tester.widget<Text>(find.byKey(const Key('call-mode-body-text')));
    expect(pendingText.data, 'other speaker');
    expect(pendingText.style?.fontWeight, FontWeight.w600);
    expect(pendingText.style?.color?.a, lessThan(1));

    bridgeRealtimeService.emitFinal(
      'other speaker',
      speakerFilterActive: true,
      speakerVerified: true,
      speakerMatched: false,
    );
    await tester.pump();

    expect(cancelledSessionIds, isEmpty);
    final rejectedText =
        tester.widget<Text>(find.byKey(const Key('call-mode-body-text')));
    expect(rejectedText.data, 'other speaker (not selected speaker)');
    expect(rejectedText.style?.fontWeight, FontWeight.w600);
    expect(rejectedText.style?.color?.a, lessThan(1));

    bridgeRealtimeService.emitFinal(
      'target speaker',
      speakerFilterActive: true,
      speakerVerified: true,
      speakerMatched: true,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(cancelledSessionIds, ['session-1']);
    ttsService.completeSpeech();
    await tester.pump();
  });

  testWidgets('call mode requires speaker filtering to interrupt spoken reply',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
        ttsProvider: TtsProvider.bridgeLocal,
        callModeAllowInterruptions: true,
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService();
    final ttsService = _FakeTtsService(systemAvailable: false);
    final cancelledSessionIds = <String>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient.running((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({
              'data': [
                _messageJson(
                  id: 'assistant-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Reply ready',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response('', 200,
              headers: {'content-type': 'text/event-stream'});
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/cancel') {
          cancelledSessionIds.add('session-1');
          return http.Response(
            jsonEncode({
              'data': {'ok': true}
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(status: SessionStatus.running),
          client: client,
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          ttsService: ttsService,
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);

    expect(bridgeRealtimeService.startCalls, 1);

    ttsService.startSpeech();
    await tester.pump();

    bridgeRealtimeService.emitPartial('Reply ready');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(cancelledSessionIds, isEmpty);

    bridgeRealtimeService.emitPartial('interrupt now');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(cancelledSessionIds, isEmpty);

    bridgeRealtimeService.emitPartial(
      'interrupt now',
      speakerFilterActive: true,
      speakerVerified: true,
      speakerMatched: true,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(cancelledSessionIds, ['session-1']);
  });

  testWidgets('call mode pauses bridge ASR while speaking command accepted',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
        ttsProvider: TtsProvider.bridgeLocal,
        callModeAllowInterruptions: true,
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService();
    final ttsService = _FakeTtsService(systemAvailable: false);
    final sentBodies = <Map<String, dynamic>>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': <Object?>[]}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response('', 200,
              headers: {'content-type': 'text/event-stream'});
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sentBodies.add(body);
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:02.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:03.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          ttsService: ttsService,
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);

    bridgeRealtimeService.emitFinal('帮我总结这个项目');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(sentBodies, isEmpty);
    expect(ttsService.spokenTexts, isNotEmpty);
    expect(audioService.cancelCalls, 1);
    expect(bridgeRealtimeService.cancelCalls, 1);

    bridgeRealtimeService.emitFinal(ttsService.spokenTexts.last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(sentBodies, isEmpty);

    ttsService.completeSpeech();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(sentBodies, hasLength(1));
    expect(sentBodies.single['content'], '帮我总结这个项目');
    expect(bridgeRealtimeService.startCalls, 2);
  });

  testWidgets(
      'call mode resumes bridge ASR after command ack before send returns',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
        ttsProvider: TtsProvider.bridgeLocal,
        callModeAllowInterruptions: true,
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService();
    final ttsService = _FakeTtsService(systemAvailable: false);
    final sendCompleter = Completer<http.Response>();
    final sentBodies = <Map<String, dynamic>>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': <Object?>[]}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response('', 200,
              headers: {'content-type': 'text/event-stream'});
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sentBodies.add(body);
          return sendCompleter.future;
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          ttsService: ttsService,
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);

    bridgeRealtimeService.emitFinal('帮我总结这个项目');
    await tester.pump();

    expect(bridgeRealtimeService.startCalls, 1);
    expect(bridgeRealtimeService.cancelCalls, 1);
    expect(sentBodies, isEmpty);

    ttsService.completeSpeech();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(sentBodies, hasLength(1));
    expect(bridgeRealtimeService.startCalls, 2);

    final body = sentBodies.single;
    sendCompleter.complete(
      http.Response(
        jsonEncode({
          'data': {
            'user_message': _messageJson(
              id: 'server-user-1',
              sessionId: 'session-1',
              role: 'user',
              content: body['content'] as String,
              createdAt: '2026-05-09T10:00:02.000',
            ),
            'reply': _messageJson(
              id: 'server-reply-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: '',
              createdAt: '2026-05-09T10:00:03.000',
            ),
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    await tester.pump();
  });

  testWidgets('call mode submits command that starts with and', (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
        ttsProvider: TtsProvider.bridgeLocal,
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService();
    final sentBodies = <Map<String, dynamic>>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': <Object?>[]}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response('', 200,
              headers: {'content-type': 'text/event-stream'});
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sentBodies.add(body);
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-wake-and-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:02.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-wake-and-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:03.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          ttsService: _FakeTtsService(
            systemAvailable: false,
            completeOnSpeak: true,
          ),
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);

    bridgeRealtimeService.emitSpeechStarted();
    bridgeRealtimeService.emitPartial('and');
    bridgeRealtimeService.emitPartial('and 这个项目有几个页面');
    bridgeRealtimeService.emitFinal('and 这个项目有几个页面');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();

    expect(sentBodies, hasLength(1));
    expect(sentBodies.single['content'], 'and 这个项目有几个页面');
  });

  testWidgets('call mode ignores stale wake word setting', (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
        callModeWakeWordEnabled: true,
        callModeWakeWords: '你好小欧',
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService();

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages([
            _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Reply ready',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ]),
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          ttsService: _FakeTtsService(systemAvailable: false),
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);

    expect(find.text('Listening now'), findsOneWidget);
    expect(find.text('Waiting for wake word'), findsNothing);
    expect(bridgeRealtimeService.lastConfig?.enableWakeWord, isFalse);
    expect(bridgeRealtimeService.lastConfig?.wakeWordDetector, isNull);
    expect(bridgeRealtimeService.lastConfig?.wakeWords, isEmpty);
    expect(audioService.startStreamCalls, 1);
  });

  testWidgets('call mode starts local VAD beside bridge realtime ASR',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
        callModeAllowInterruptions: true,
      ),
    );
    final vadBackend = _FakeLocalVadBackend();
    final localVadService = LocalVadService(
      backendFactory: () async => vadBackend,
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService();

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages([
            _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Reply ready',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ]),
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          localVadService: localVadService,
          ttsService: _FakeTtsService(systemAvailable: false),
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);
    await tester.pump();

    expect(localVadService.isListening, isTrue);
    expect(bridgeRealtimeService.lastConfig?.enableVad, isFalse);
    vadBackend.detectedValue = true;
    audioService.addAudio(Uint8List.fromList([0, 0, 0, 64]));
    await tester.pump();

    expect(vadBackend.acceptedChunks, hasLength(1));
    expect(find.text('Speech detected'), findsOneWidget);

    vadBackend.segments.add(
      LocalVadSpeechSegment(start: 0, samples: Float32List(0)),
    );
    audioService.addAudio(Uint8List.fromList([0, 0, 0, 0]));
    await tester.pump();

    expect(bridgeRealtimeService.finishCalls, 1);

    await localVadService.cancel();

    expect(localVadService.isListening, isFalse);
    expect(vadBackend.disposed, isTrue);
  });

  testWidgets('call mode shows preparing state until realtime ASR starts',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
      ),
    );
    final startStreamCompleter = Completer<void>();
    final audioService = _FakeAudioRecordingService(
      hasPermissionResult: true,
      startStreamCompleter: startStreamCompleter,
    );
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService();

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages([
            _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Reply ready',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ]),
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          ttsService: _FakeTtsService(systemAvailable: false),
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);

    expect(find.text('Preparing to listen'), findsOneWidget);
    expect(
      find.text(
          'Speak naturally. I will listen, send, and read the reply back.'),
      findsNothing,
    );
    expect(find.text('Listening now'), findsNothing);
    expect(
      find.byKey(const Key('call-mode-realtime-starting-spinner')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<SessionCallModeView>(find.byType(SessionCallModeView))
          .isStarting,
      isTrue,
    );

    startStreamCompleter.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Listening now'), findsOneWidget);
    expect(
      find.byKey(const Key('call-mode-realtime-starting-spinner')),
      findsNothing,
    );
    expect(
      tester
          .widget<SessionCallModeView>(find.byType(SessionCallModeView))
          .isStarting,
      isFalse,
    );
  });

  testWidgets('closing call mode while preparing does not show startup error',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
      ),
    );
    final startStreamCompleter = Completer<void>();
    final audioService = _FakeAudioRecordingService(
      hasPermissionResult: true,
      startStreamCompleter: startStreamCompleter,
    );
    final bridgeRealtimeService = _FakeBridgeRealtimeAsrService();

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages([
            _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Reply ready',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ]),
          audioRecordingService: audioService,
          bridgeRealtimeAsrService: bridgeRealtimeService,
          ttsService: _FakeTtsService(systemAvailable: false),
        ),
      ),
    );
    await tester.pump();

    await _enterCallModeFromHeader(tester);

    expect(find.text('Preparing to listen'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('call-mode-close-button')));
    await tester.tap(find.byKey(const Key('call-mode-close-button')));
    await tester.pump();

    expect(find.byKey(const Key('call-mode-screen')), findsNothing);
    expect(find.byKey(const Key('session-voice-input-button')), findsOneWidget);

    startStreamCompleter.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('call-mode-screen')), findsNothing);
    expect(find.textContaining('Failed to start voice input'), findsNothing);
    expect(find.textContaining('Bridge realtime'), findsNothing);
  });

  testWidgets('bridge local speech can be enabled explicitly from settings',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        asrProvider: AsrProvider.bridgeLocal,
        ttsProvider: TtsProvider.bridgeLocal,
      ),
    );
    final audioService = _FakeAudioRecordingService(hasPermissionResult: true);
    final speechService = _FakeSpeechInputService(initializeResult: false);
    final ttsService = _FakeTtsService(systemAvailable: false);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages([
            _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Reply ready',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ]),
          audioRecordingService: audioService,
          speechInputService: speechService,
          ttsService: ttsService,
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('session-voice-input-button')), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Play'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Stop playback'), findsNothing);
    expect(audioService.hasPermissionCalls, 1);
    expect(speechService.initializeCalls, 0);
  });

  testWidgets('voice transcription inserts at cursor without replacing draft',
      (tester) async {
    final speechService = _FakeSpeechInputService(initializeResult: true);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages([
            _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Reply ready',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ]),
          speechInputService: speechService,
          ttsService: _FakeTtsService(systemAvailable: true),
        ),
      ),
    );
    await tester.pump();

    final input = find.byType(TextField);
    await tester.enterText(input, 'before after');
    final field = tester.widget<TextField>(input);
    field.controller!.selection = const TextSelection.collapsed(offset: 6);

    await tester.tap(find.byKey(const Key('session-voice-input-button')));
    await tester.pump();
    expect(speechService.startListeningCalls, 1);
    speechService.emitResult('spoken words', isFinal: true);
    await tester.pump();

    expect(field.controller!.text, 'before spoken words after');
    expect(field.controller!.selection.baseOffset, 19);
    expect(find.byKey(const Key('session-voice-input-button')), findsOneWidget);
    expect(find.byKey(const Key('session-send-button')), findsOneWidget);
  });

  testWidgets('hold voice sends transcript when released in place',
      (tester) async {
    final sentBodies = <Map<String, dynamic>>[];
    final speechService = _FakeSpeechInputService(initializeResult: true);
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sentBodies.add(body);
          return http.Response(
            jsonEncode({
              'data': {
                'user_message': _messageJson(
                  id: 'server-user-1',
                  sessionId: 'session-1',
                  role: 'user',
                  content: body['content'] as String,
                  createdAt: '2026-05-09T10:00:00.000',
                ),
                'reply': _messageJson(
                  id: 'server-reply-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: '',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          speechInputService: speechService,
          ttsService: _FakeTtsService(systemAvailable: true),
        ),
      ),
    );
    await tester.pump();

    final holdButton = find.byKey(const Key('session-voice-input-button'));
    final gesture = await tester.startGesture(tester.getCenter(holdButton));
    await tester.pump(const Duration(milliseconds: 600));
    expect(speechService.startListeningCalls, 1);
    speechService.emitResult('spoken words', isFinal: true);
    await gesture.up();
    await tester.pump();
    await tester.pump();

    expect(sentBodies, hasLength(1));
    expect(sentBodies.single['content'], 'spoken words');
    expect(sentBodies.single['input_mode'], 'voice');
    expect(speechService.stopListeningCalls, 1);
  });

  testWidgets('hold voice waits for microphone warmup then records',
      (tester) async {
    final initializeCompleter = Completer<bool>();
    final speechService = _FakeSpeechInputService(
      initializeResult: true,
      initializeCompleter: initializeCompleter,
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages(const <Map<String, dynamic>>[]),
          speechInputService: speechService,
          ttsService: _FakeTtsService(systemAvailable: true),
        ),
      ),
    );
    await tester.pump();

    expect(speechService.initializeCalls, 1);
    expect(speechService.startListeningCalls, 0);

    final holdButton = find.byKey(const Key('session-voice-input-button'));
    final gesture = await tester.startGesture(tester.getCenter(holdButton));
    await tester.pump(const Duration(milliseconds: 600));

    expect(speechService.initializeCalls, 1);
    expect(speechService.startListeningCalls, 0);

    initializeCompleter.complete(true);
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(speechService.initializeCalls, 1);
    expect(speechService.startListeningCalls, 1);

    await gesture.up();
    await tester.pump();
  });

  testWidgets('warmed hold voice does not show microphone loading',
      (tester) async {
    final speechService = _FakeSpeechInputService(initializeResult: true);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages(const <Map<String, dynamic>>[]),
          speechInputService: speechService,
          ttsService: _FakeTtsService(systemAvailable: true),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(speechService.initializeCalls, 1);

    final holdButton = find.byKey(const Key('session-voice-input-button'));
    final gesture = await tester.startGesture(tester.getCenter(holdButton));
    await tester.pump(const Duration(milliseconds: 600));

    expect(speechService.startListeningCalls, 1);
    expect(find.text('Preparing microphone'), findsNothing);
    expect(speechService.startListeningCalls, 1);

    await gesture.up();
    await tester.pump();
  });

  testWidgets('hold voice slide up left inserts transcript without sending',
      (tester) async {
    final sentBodies = <Map<String, dynamic>>[];
    final speechService = _FakeSpeechInputService(initializeResult: true);
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/messages') {
          sentBodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode({'data': {}}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          speechInputService: speechService,
          ttsService: _FakeTtsService(systemAvailable: true),
        ),
      ),
    );
    await tester.pump();

    final holdButton = find.byKey(const Key('session-voice-input-button'));
    final start = tester.getCenter(holdButton);
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(speechService.startListeningCalls, 1);
    speechService.emitResult('draft words', isFinal: true);
    await tester.pump();
    await gesture.moveTo(Offset(start.dx - 120, start.dy - 120));
    await tester.pump();

    expect(
        find.byKey(const Key('session-voice-release-insert')), findsOneWidget);

    await gesture.up();
    await tester.pump();
    await tester.pump();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'draft words');
    expect(sentBodies, isEmpty);
    expect(speechService.stopListeningCalls, 1);
  });

  testWidgets('voice input action is reachable from keyboard tab order',
      (tester) async {
    final speechService = _FakeSpeechInputService(initializeResult: true);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages([
            _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Reply ready',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ]),
          speechInputService: speechService,
          ttsService: _FakeTtsService(systemAvailable: true),
        ),
      ),
    );
    await tester.pump();

    var focusedVoiceInput = false;
    for (var i = 0; i < 20; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focusedContext = FocusManager.instance.primaryFocus?.context;
      if (focusedContext != null &&
          find
              .descendant(
                of: find.byKey(const Key('session-voice-input-button')),
                matching: find.byWidget(focusedContext.widget),
              )
              .evaluate()
              .isNotEmpty) {
        focusedVoiceInput = true;
        break;
      }
    }

    expect(focusedVoiceInput, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();

    expect(speechService.startListeningCalls, 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final nextFocusedContext = FocusManager.instance.primaryFocus?.context;
    final stillFocusedVoiceInput = nextFocusedContext != null &&
        find
            .descendant(
              of: find.byKey(const Key('session-voice-input-button')),
              matching: find.byWidget(nextFocusedContext.widget),
            )
            .evaluate()
            .isNotEmpty;

    expect(stillFocusedVoiceInput, isFalse);
  });

  testWidgets('assistant replies do not show manual playback buttons',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        ttsProvider: TtsProvider.bridgeLocal,
      ),
    );
    final ttsService = _FakeTtsService(systemAvailable: false);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: _clientForMessages([
            _messageJson(
              id: 'assistant-1',
              sessionId: 'session-1',
              role: 'assistant',
              content: 'Reply ready',
              createdAt: '2026-05-09T10:00:01.000',
            ),
          ]),
          ttsService: ttsService,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.widgetWithText(OutlinedButton, 'Play'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Stop playback'), findsNothing);
  });

  testWidgets('selected TTS plugin auto speaks when system TTS is unavailable',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        autoSpeakReplies: true,
        installedPlugins: const [
          {
            'installed_at': '2026-01-01T00:00:00.000Z',
            'manifest': {
              'id': 'selected-tts',
              'name': 'Selected TTS',
              'version': '1.0.0',
              'capabilities': ['speech.tts'],
              'transport': 'openai_compatible',
              'base_url': 'https://tts.example.com/v1',
            },
          },
        ],
        selectedPluginByCapability: const {
          'speech.tts': 'selected-tts',
        },
      ),
    );
    final eventGate = Completer<void>();
    final ttsService = _FakeTtsService(systemAvailable: false);
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          await eventGate.future;
          return http.Response(
            _eventStreamBody([
              {
                'type': 'session.updated',
                'payload': {'status': 'running'}
              },
              {
                'type': 'message.completed',
                'payload': _messageJson(
                  id: 'assistant-speaking-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Reply being spoken',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              },
            ]),
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          ttsService: ttsService,
          audioRecordingService:
              _FakeAudioRecordingService(hasPermissionResult: true),
          speechInputService: _FakeSpeechInputService(initializeResult: true),
          enableSpeechServices: true,
        ),
      ),
    );
    await tester.pump();

    eventGate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(ttsService.spokenTexts, ['Reply being spoken']);
    expect(find.widgetWithText(OutlinedButton, 'Play'), findsNothing);
    expect(
        find.widgetWithText(OutlinedButton, 'Stop playback'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Stop playback'));
    await tester.pump();

    expect(ttsService.stopCalls, 1);
  });

  testWidgets('auto speak still triggers while app is backgrounded',
      (tester) async {
    appSettingsController.debugReplaceSettings(
      AppSettings.defaults().copyWith(
        autoSpeakReplies: true,
        asrProvider: AsrProvider.bridgeLocal,
        ttsProvider: TtsProvider.bridgeLocal,
      ),
    );
    final eventGate = Completer<void>();
    final ttsService = _FakeTtsService(systemAvailable: false);
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          await eventGate.future;
          return http.Response(
            _eventStreamBody([
              {
                'type': 'session.updated',
                'payload': {'status': 'running'}
              },
              {
                'type': 'message.completed',
                'payload': _messageJson(
                  id: 'assistant-lockscreen-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'Reply while locked',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              },
            ]),
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          ttsService: ttsService,
          audioRecordingService:
              _FakeAudioRecordingService(hasPermissionResult: true),
          speechInputService: _FakeSpeechInputService(initializeResult: false),
          enableSpeechServices: true,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();

    eventGate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(ttsService.spokenTexts, ['Reply while locked']);
  });

  testWidgets(
      'approval request triggers notification while app is backgrounded',
      (tester) async {
    final eventGate = Completer<void>();
    final approval = _approvalRequest(
      requestId: 'approval-lockscreen-1',
      command: 'git push origin main',
      reason: 'Needs network access',
    );
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          await eventGate.future;
          return http.Response(
            _eventStreamBody([
              {
                'type': 'message.completed',
                'payload': _messageJson(
                  id: 'assistant-before-approval-1',
                  sessionId: 'session-1',
                  role: 'assistant',
                  content: 'I need permission before I can continue.',
                  createdAt: '2026-05-09T10:00:01.000',
                ),
              },
              {
                'type': 'approval_requested',
                'payload': {
                  'request': {
                    'request_id': approval.requestId,
                    'kind': approval.kind,
                    'command': approval.command,
                    'reason': approval.reason,
                    'allow_accept_for_session': approval.allowAcceptForSession,
                    'allow_cancel': approval.allowCancel,
                    'resolvable': approval.resolvable,
                  },
                },
              },
            ]),
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    final notifications = _fakeNotifications();

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();

    eventGate.complete();
    await tester.pump(const Duration(milliseconds: 400));

    for (var i = 0; i < 8 && notifications.shownNotifications.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(notifications.shownNotifications, hasLength(1));
    final notification = notifications.shownNotifications.single;
    expect(notification.title, 'Waiting for approval');
    expect(notification.body, 'Needs network access');
  },
      variant: const TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.android,
      }));

  testWidgets('awaiting approval shows pending approval card', (tester) async {
    final approval = _approvalRequest(
      requestId: 'approval-1',
      command: 'rm -rf /tmp/safe-test',
      reason: 'Needs escalation',
      autoApprovalReason: 'Risk exceeds the configured threshold',
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(
            status: SessionStatus.awaitingApproval,
            pendingApproval: approval,
          ),
          client: _clientForDomainState(_approvalDomainState(approval)),
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Needs escalation'), findsOneWidget);
    expect(find.text('AI recommends your review'), findsOneWidget);
    expect(
      find.text('Risk exceeds the configured threshold'),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('session-approval-always-allow-button')),
      findsOneWidget,
    );
    expect(find.text('Waiting to process approval...'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Approve'), findsOneWidget);
  });

  testWidgets('sse approval request is visible without desktop rail',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1000, 720);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final events = StreamController<List<int>>.broadcast();
    final approval = _approvalRequest(
      requestId: 'approval-1',
      command: 'git status',
      reason: 'Needs repository access',
    );
    final client = BridgeClient(
      httpClient: _StreamingEventHttpClient(
        events: events.stream,
        handler: (request) async {
          if (request.method == 'GET' &&
              request.url.path == '/sessions/session-1/messages') {
            return http.Response(
              jsonEncode({
                'data': {
                  'messages': const [],
                  'has_more': false,
                  'next_cursor': null,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        },
      ),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    events.add(
      utf8.encode(
        _eventStreamBody([
          {
            'type': 'approval_requested',
            'payload': {
              'request_id': approval.requestId,
              'kind': approval.kind,
              'command': approval.command,
              'reason': approval.reason,
              'allow_accept_for_session': approval.allowAcceptForSession,
              'allow_cancel': approval.allowCancel,
              'resolvable': approval.resolvable,
            },
          },
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Needs repository access'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Approve'), findsOneWidget);

    await events.close();
  });

  testWidgets('pending approval card does not overflow on short windows',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(668, 298);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final approval = _approvalRequest(
      requestId: 'approval-1',
      command: 'git reset --soft HEAD~1',
      reason: '你想用哪个方案？如果选 reset --soft，我可以先帮你看看'
          '哪些文件该归到哪个提交里。',
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(
            status: SessionStatus.awaitingApproval,
            pendingApproval: approval,
          ),
          client: _clientForDomainState(_approvalDomainState(approval)),
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.widgetWithText(FilledButton, 'Approve'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'submitting approval enters waiting processing state and hides actions',
      (tester) async {
    final submitGate = Completer<http.Response>();
    var approvalSubmitCalls = 0;
    final approval = _approvalRequest(
      requestId: 'approval-1',
      command: 'rm -rf /tmp/safe-test',
      reason: 'Needs escalation',
    );
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/v2/sessions/session-1/state') {
          return http.Response(
              jsonEncode({'data': _approvalDomainState(approval)}), 200,
              headers: {'content-type': 'application/json'});
        }

        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path ==
                '/sessions/session-1/approvals/${approval.requestId}') {
          approvalSubmitCalls += 1;
          return submitGate.future;
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(
            status: SessionStatus.awaitingApproval,
            pendingApproval: approval,
          ),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.widgetWithText(FilledButton, 'Approve'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Approve'));
    await tester.pump();

    expect(approvalSubmitCalls, 1);
    expect(find.text('Processing...'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);

    submitGate.complete(http.Response('', 204));
    await tester.pump();
    await tester.pump();

    expect(approvalSubmitCalls, 1);
    expect(find.text('Waiting for approval processing...'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Approve'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Reject'), findsNothing);
    expect(find.text('rm -rf /tmp/safe-test'), findsOneWidget);
  });

  testWidgets('stopped reply status does not show duplicate snackbar',
      (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/projects/project-1/sessions') {
          return http.Response(
            jsonEncode({
              'data': [
                _sessionJson(
                  status: 'idle',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/sessions/session-1/cancel') {
          return http.Response('', 204);
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(status: SessionStatus.running),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('session-stop-reply-button')));
    await tester.pump();
    await tester.pump();

    expect(find.text('Stopped this reply'), findsNothing);
  });

  testWidgets('error banner can be dismissed manually', (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/v2/sessions/session-1/state') {
          return http.Response(jsonEncode({'data': _domainStateJson([])}), 200,
              headers: {'content-type': 'application/json'});
        }
        if (request.method == 'POST' &&
            request.url.path == '/v2/sessions/session-1/turns') {
          return http.Response('boom', 422);
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    await tester.enterText(
        find.byKey(const Key('session-message-input')), 'Send a message');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey('session-error-banner')),
      findsOneWidget,
    );
    expect(find.textContaining('boom'), findsOneWidget);
    expect(find.byType(SelectableText), findsWidgets);
    expect(find.byIcon(Icons.copy), findsNothing);
    expect(find.byTooltip('Copy'), findsNothing);

    await tester.tap(find.byTooltip('Close'));
    await tester.pump();

    expect(
      find.byKey(const ValueKey('session-error-banner')),
      findsNothing,
    );
  });

  testWidgets('mobile composer keeps compact spacing above the screen bottom',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/v2/sessions/session-1/state') {
          return http.Response(jsonEncode({'data': _domainStateJson([])}), 200,
              headers: {'content-type': 'application/json'});
        }
        if (request.method == 'POST' &&
            request.url.path == '/v2/sessions/session-1/turns') {
          return http.Response('boom', 422);
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    await tester.enterText(
        find.byKey(const Key('session-message-input')), 'Send a message');
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-send-button')));
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey('session-error-banner')),
      findsOneWidget,
    );
    final composerRect = tester.getRect(
      find.byKey(const Key('session-message-composer')),
    );
    final screenBottom =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    expect(composerRect.bottom, screenBottom - AppSpacing.compact);
  });

  testWidgets(
      'session profile selector inherits CLI profile and persists changes',
      (tester) async {
    final patches = <Map<String, dynamic>>[];
    var catalogRequests = 0;
    final client = BridgeClient(httpClient: _FakeHttpClient((request) async {
      if (request.url.path == '/agents/commands') {
        catalogRequests++;
        return _skillFixtureResponse([]);
      }
      if (request.url.path == '/v2/codex/profiles') {
        return http.Response(
            jsonEncode({
              'data': [
                {'id': 'default', 'name': 'default'},
                {'id': 'work', 'name': 'Work'},
              ]
            }),
            200);
      }
      if (request.method == 'PATCH' &&
          request.url.path == '/v2/sessions/session-1') {
        patches.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response('', 204);
      }
      return http.Response('not found', 404);
    }));
    await tester.pumpWidget(_TestApp(
        home: _sessionScreen(
      session: _session().copyWith(profileId: 'work', profileName: 'Work'),
      client: client,
      enableSpeechServices: false,
    )));
    await tester.pump();
    expect(catalogRequests, 1);
    await tester.tap(find.byKey(const Key('session-message-input')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('session-composer-settings-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('session-profile-settings-button')));
    await tester.pump();
    final work = find.byKey(const Key('session-profile-option-work'));
    expect(
        find.descendant(of: work, matching: find.byIcon(Icons.check_rounded)),
        findsOneWidget);
    await tester.tap(find.byKey(const Key('session-profile-option-default')));
    await tester.pump();
    expect(patches, [
      {'profile_id': 'default'}
    ]);
    expect(client.peekSessions()?.single.profileId, 'default');
    expect(catalogRequests, 2);
  });

  testWidgets(
      'session uses the shared picker for catalog, custom and default models',
      (tester) async {
    final patches = <Map<String, dynamic>>[];
    final requests = <String>[];
    final client = BridgeClient(httpClient: _FakeHttpClient((request) async {
      requests.add(request.url.toString());
      if (request.url.path == '/v2/sessions/session-1/state') {
        final state = _domainStateJson([]);
        (state['session'] as Map<String, dynamic>)['provider_id'] = 'service';
        return http.Response(jsonEncode({'data': state}), 200,
            headers: {'content-type': 'application/json'});
      }
      if (request.url.path == '/settings') {
        return http.Response(
            jsonEncode({
              'data': {
                'model_providers': [
                  {
                    'id': 'service',
                    'name': 'Service',
                    'base_url': 'https://models.test/v1',
                    'format': 'codex',
                    'model': 'configured-model',
                    'enabled': true
                  }
                ]
              }
            }),
            200);
      }
      if (request.url.path == '/v1/models') {
        return http.Response(
            jsonEncode({
              'data': [
                {'id': 'catalog-model'}
              ]
            }),
            200);
      }
      if (request.url.path == '/sessions/session-1/messages') {
        return http.Response(jsonEncode({'data': []}), 200,
            headers: {'content-type': 'application/json'});
      }
      if (request.url.path == '/sessions/session-1/events') {
        return http.Response('', 200,
            headers: {'content-type': 'text/event-stream'});
      }
      if (request.method == 'PATCH' &&
          request.url.path == '/sessions/session-1') {
        patches.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response('', 204);
      }
      return http.Response('not found', 404);
    }));
    await tester.pumpWidget(_TestApp(
        home: _sessionScreen(
            session: _session().copyWith(providerId: 'service'),
            client: client,
            enableSpeechServices: false)));
    await tester.pump();
    await tester.tap(find.byKey(const Key('session-message-input')));
    await tester.pump(const Duration(milliseconds: 200));
    Future<void> openModels() async {
      await tester
          .tap(find.byKey(const Key('session-composer-settings-button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(const Key('session-model-button')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
    }

    await openModels();
    expect(find.byType(ModelSelectionPanel), findsOneWidget);
    expect(
        tester
            .widget<ModelSelectionPanel>(find.byType(ModelSelectionPanel))
            .provider
            ?.id,
        'service',
        reason: requests.join('\n'));
    await tester
        .tap(find.byKey(const Key('session-model-option-catalog-model')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(patches.last['model'], 'catalog-model');
    await openModels();
    await tester.tap(find.byKey(const Key('session-model-option-default')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(patches.last.containsKey('model'), isTrue);
    expect(patches.last['model'], isNull);
    await openModels();
    await tester.enterText(
        find.byKey(const Key('session-model-custom-input')), 'manual-model');
    await tester.pump();
    expect(
        tester
            .widget<TextField>(
                find.byKey(const Key('session-model-custom-input')))
            .controller!
            .text,
        'manual-model');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(milliseconds: 200));
    expect(patches.last['model'], 'manual-model');
    expect(patches, hasLength(3));
    expect(tester.takeException(), isNull);
  },
      variant: const TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.android,
        TargetPlatform.linux,
      }));

  testWidgets('session reasoning effort selector patches session default',
      (tester) async {
    final patchBodies = <Map<String, dynamic>>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'PATCH' &&
            request.url.path == '/sessions/session-1') {
          patchBodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response('', 204);
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('session-message-input')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('session-composer-settings-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('session-reasoning-effort-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('session-reasoning-option-high')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(patchBodies, hasLength(1));
    expect(patchBodies.single['reasoning_effort'], 'high');
  });

  testWidgets('session reasoning effort selector only exposes common efforts',
      (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('session-message-input')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('session-composer-settings-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('session-reasoning-effort-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Default'), findsWidgets);
    expect(find.text('Low'), findsOneWidget);
    expect(find.text('Medium'), findsOneWidget);
    expect(find.text('High'), findsOneWidget);
    expect(find.text('Xhigh'), findsNothing);
    expect(find.text('Max'), findsNothing);
  });

  testWidgets('session reasoning effort selector can clear back to default',
      (tester) async {
    final patchBodies = <Map<String, dynamic>>[];
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'PATCH' &&
            request.url.path == '/sessions/session-1') {
          patchBodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response('', 204);
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(reasoningEffort: ReasoningEffort.high),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('session-message-input')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('session-composer-settings-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('session-reasoning-effort-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('session-reasoning-option-default')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(patchBodies, hasLength(1));
    expect(patchBodies.single.containsKey('reasoning_effort'), isTrue);
    expect(patchBodies.single['reasoning_effort'], isNull);
  });

  testWidgets('clearing reasoning effort updates cached session summary',
      (tester) async {
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            '',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.method == 'PATCH' &&
            request.url.path == '/sessions/session-1') {
          return http.Response('', 204);
        }
        return http.Response('not found', 404);
      }),
    );
    client.debugSeedSessions([
      _session(reasoningEffort: ReasoningEffort.high),
    ]);

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session(reasoningEffort: ReasoningEffort.high),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('session-message-input')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('session-composer-settings-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('session-reasoning-effort-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('session-reasoning-option-default')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final cached = client.peekSessions();
    expect(cached, isNotNull);
    expect(cached!.single.reasoningEffort, isNull);
  });

  testWidgets('approval resolved does not show approval granted banner',
      (tester) async {
    final approval = _approvalRequest(
      requestId: 'approval-1',
      command: 'rm -rf /tmp/safe-test',
    );
    final client = BridgeClient(
      httpClient: _FakeHttpClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/messages') {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/sessions/session-1/events') {
          return http.Response(
            _eventStreamBody([
              {
                'type': 'approval_resolved',
                'payload': {
                  'request_id': approval.requestId,
                  'choice': 'accept',
                },
              },
            ]),
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(
      _TestApp(
        home: _sessionScreen(
          session: _session().copyWith(
            status: SessionStatus.awaitingApproval,
            pendingApproval: approval,
          ),
          client: client,
          enableSpeechServices: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Approval granted'), findsNothing);
    expect(find.text('Waiting for approval processing...'), findsNothing);
    expect(find.text('rm -rf /tmp/safe-test'), findsNothing);
  });
}

SessionDetailScreen _sessionScreen({
  Key? key,
  required SessionSummary session,
  BridgeClient? client,
  bool enableSpeechServices = true,
  AudioRecordingService? audioRecordingService,
  SpeechInputService? speechInputService,
  TtsService? ttsService,
  BridgeRealtimeAsrService? bridgeRealtimeAsrService,
  LocalVadService? localVadService,
  Future<List<String>> Function()? pickImages,
  Future<String?> Function()? readClipboardText,
  Future<List<String>> Function()? readClipboardAttachments,
  Future<void> Function(Uri)? openPreviewWindow,
}) =>
    SessionDetailScreen(
      key: key,
      session: session,
      client: client,
      enableSpeechServices: enableSpeechServices,
      audioRecordingService: audioRecordingService,
      speechInputService: speechInputService,
      ttsService: ttsService,
      bridgeRealtimeAsrService: bridgeRealtimeAsrService,
      localVadService: localVadService ??
          LocalVadService(backendFactory: () async => _FakeLocalVadBackend()),
      pickImages: pickImages,
      readClipboardText: readClipboardText,
      readClipboardAttachments: readClipboardAttachments,
      openPreviewWindow: openPreviewWindow,
    );

class _TestApp extends StatelessWidget {
  const _TestApp({
    required this.home,
    this.routes = const {},
  });

  final Widget home;
  final Map<String, WidgetBuilder> routes;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      home: home,
      routes: routes,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}

http.Response _skillFixtureResponse(Object data) => http.Response(
      jsonEncode({'data': data}),
      200,
      headers: {'content-type': 'application/json'},
    );

SessionSummary _session({
  String id = 'session-1',
  String projectId = 'project-1',
  String agentId = 'codex',
  SessionStatus status = SessionStatus.idle,
  bool briefReplyMode = false,
  String title = 'Test Session',
  ReasoningEffort? reasoningEffort,
  String? model,
  String? runtimeSessionRef,
  int unreadCount = 0,
}) {
  return SessionSummary(
    id: id,
    projectId: projectId,
    title: title,
    agentId: agentId,
    briefReplyMode: briefReplyMode,
    status: status,
    updatedAt: DateTime(2026, 5, 9, 10),
    unreadCount: unreadCount,
    lastMessagePreview: null,
    pendingApproval: null,
    reasoningEffort: reasoningEffort,
    model: model,
    runtimeSessionRef: runtimeSessionRef,
  );
}

class _RecordingNavigatorObserver extends NavigatorObserver {
  int pushes = 0;
  int replacements = 0;
  int removals = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes += 1;
    super.didPush(route, previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    replacements += 1;
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    removals += 1;
    super.didRemove(route, previousRoute);
  }
}

Map<String, dynamic> _approvalDomainState(
  ApprovalRequest? approval, {
  int cursor = 0,
}) {
  final state = _domainStateJson(
    [
      _messageJson(
        id: 'user-1',
        sessionId: 'session-1',
        role: 'user',
        content: 'Run tests',
        createdAt: '2026-05-09T10:00:00.000Z',
      ),
      _messageJson(
        id: 'approval-activity',
        sessionId: 'session-1',
        role: 'system',
        content: 'Approval activity',
        createdAt: '2026-05-09T10:00:01.000Z',
      ),
    ],
    status: approval == null ? 'running' : 'awaiting_approval',
    cursor: cursor,
  );
  final session = state['session'] as Map;
  session['pending_approval_id'] = approval?.requestId;
  session['active_turn_id'] = 'turn-1';
  session['version'] = cursor + 1;
  final turn = (state['turns'] as List).single as Map;
  turn['status'] = approval == null ? 'running' : 'awaiting_approval';
  turn['version'] = cursor + 1;
  final activity =
      (((turn['segments'] as List).single as Map)['activities'] as List).single
          as Map;
  activity['id'] = approval?.requestId ?? 'approval-1';
  activity['kind'] = 'approval';
  activity['state'] = approval == null ? 'completed' : 'awaiting_approval';
  activity['payload'] = approval == null
      ? <String, dynamic>{}
      : {
          'request_id': approval.requestId,
          'kind': approval.kind,
          'command': approval.command,
          'reason': approval.reason,
          'auto_approval_reason': approval.autoApprovalReason,
          'auto_approval_reason_kind': approval.autoApprovalReasonKind,
          'allow_accept_for_session': approval.allowAcceptForSession,
          'allow_cancel': approval.allowCancel,
          'resolvable': approval.resolvable,
        };
  return state;
}

BridgeClient _clientForMessages(
  List<Map<String, dynamic>> messages, {
  http.Response Function(http.Request)? activity,
}) {
  return BridgeClient(
    httpClient: _FakeHttpClient((request) async {
      if (activity != null && const {
        '/v2/sessions/session-1/activity-status',
        '/v2/sessions/session-1/goal',
        '/v2/sessions/session-1/background-tasks/stop',
      }.contains(request.url.path)) {
        return activity(request);
      }
      if (request.method == 'GET' &&
          request.url.path == '/v2/sessions/session-1/state') {
        return http.Response(
          jsonEncode({'data': _domainStateJson(messages)}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.method == 'GET' &&
          request.url.path == '/v2/sessions/session-1/events') {
        return http.Response(
          '',
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      }
      return http.Response('not found', 404);
    }),
  );
}

BridgeClient _clientForDomainState(Map<String, dynamic> state) {
  return BridgeClient(
    httpClient: _FakeHttpClient((request) async {
      if (request.method == 'GET' &&
          request.url.path == '/v2/sessions/session-1/state') {
        return http.Response(
          jsonEncode({'data': state}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.method == 'GET' &&
          request.url.path == '/v2/sessions/session-1/events') {
        return http.Response(
          '',
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      }
      return http.Response('not found', 404);
    }),
  );
}

Map<String, dynamic> _domainStateJson(
  List<Map<String, dynamic>> messages, {
  int cursor = 0,
  String status = 'idle',
  String sessionId = 'session-1',
  bool stableTurnIds = false,
}) {
  final turns = <Map<String, dynamic>>[];
  Map<String, dynamic>? currentTurn;
  var turnSequence = 0;
  for (final message in messages) {
    final role = message['role'] as String? ?? 'system';
    if (role == 'user' || currentTurn == null) {
      turnSequence += 1;
      final user = role == 'user'
          ? message
          : _messageJson(
              id: stableTurnIds
                  ? 'synthetic-user-${message['id']}'
                  : 'synthetic-user-$turnSequence',
              sessionId: sessionId,
              role: 'user',
              content: '',
              createdAt: message['created_at'] as String,
            );
      currentTurn = {
        'id': stableTurnIds ? 'turn-${user['id']}' : 'turn-$turnSequence',
        'session_id': sessionId,
        'sequence': turnSequence,
        'version': 1,
        'status': status == 'running' ? 'running' : 'completed',
        'input_mode': 'text',
        'user_message': _domainMessageJson(user, purpose: 'user'),
        'segments': <Map<String, dynamic>>[],
        'artifacts': <Map<String, dynamic>>[],
        'created_at': user['created_at'],
      };
      turns.add(currentTurn);
      if (role == 'user') continue;
    }
    final segments = currentTurn['segments'] as List<Map<String, dynamic>>;
    if (role == 'assistant') {
      segments.add({
        'id': 'segment-${message['id']}',
        'turn_id': currentTurn['id'],
        'sequence': segments.length + 1,
        'revision': 1,
        'kind': 'assistant_message',
        'state': 'completed',
        'message': _domainMessageJson(message, purpose: 'final'),
        'activities': <Map<String, dynamic>>[],
        'created_at': message['created_at'],
        'updated_at': message['created_at'],
      });
    } else {
      final last = segments.lastOrNull;
      final segment = last != null && last['kind'] == 'execution'
          ? last
          : <String, dynamic>{
              'id': 'segment-execution-${message['id']}',
              'turn_id': currentTurn['id'],
              'sequence': segments.length + 1,
              'revision': 1,
              'kind': 'execution',
              'state': 'completed',
              'activities': <Map<String, dynamic>>[],
              'created_at': message['created_at'],
              'updated_at': message['created_at'],
            };
      if (!identical(segment, last)) segments.add(segment);
      final activities = segment['activities'] as List<Map<String, dynamic>>;
      activities.add({
        'id': message['id'],
        'turn_id': currentTurn['id'],
        'segment_id': segment['id'],
        'sequence': activities.length + 1,
        'revision': 1,
        'kind': 'progress',
        'state': 'completed',
        'title': message['content'],
        'secondary': <String>[],
        'payload': <String, dynamic>{},
        'created_at': message['created_at'],
        'updated_at': message['created_at'],
      });
      segment['latest_activity_id'] = message['id'];
    }
  }
  return {
    'session': {
      ..._sessionJson(id: sessionId, status: status),
      'version': 1,
      'active_turn_id':
          status == 'running' && turns.isNotEmpty ? turns.last['id'] : null,
      'pending_approval_id': null,
      'created_at': '2026-05-09T10:00:00.000Z',
    },
    'turns': turns,
    'cursor': cursor,
  };
}

Map<String, dynamic> _domainMessageJson(
  Map<String, dynamic> message, {
  required String purpose,
}) =>
    {
      'id': message['id'],
      'turn_id': 'turn-${message['id']}',
      'sequence': 1,
      'revision': 1,
      'purpose': purpose,
      'state': message['state'] ?? 'completed',
      'content': message['content'],
      'attachments': <Map<String, dynamic>>[],
      'created_at': message['created_at'],
      'updated_at': message['created_at'],
    };

BridgeClient _clientForPaginatedMessages(
  List<Map<String, dynamic>> messages, {
  required List<http.Request> requests,
}) {
  final all = _domainStateJson(messages);
  final turns = (all['turns'] as List).cast<Map<String, dynamic>>();
  return BridgeClient(httpClient: _FakeHttpClient((request) async {
    if (request.method == 'GET' &&
        request.url.path == '/v2/sessions/session-1/state') {
      requests.add(request);
      final before =
          int.tryParse(request.url.queryParameters['before_sequence'] ?? '');
      final eligible = turns
          .where((turn) => before == null || (turn['sequence'] as int) < before)
          .toList();
      final page = eligible.skip(math.max(0, eligible.length - 3)).toList();
      return http.Response(
          jsonEncode({
            'data': {
              ...all,
              'turns': page,
              'has_more_turns': eligible.length > page.length,
              'next_before_sequence':
                  eligible.length > page.length ? page.first['sequence'] : null,
            }
          }),
          200,
          headers: {'content-type': 'application/json'});
    }
    if (request.method == 'GET' && request.url.path.endsWith('/events')) {
      return http.Response('', 200,
          headers: {'content-type': 'text/event-stream'});
    }
    return http.Response('not found', 404);
  }));
}

List<Map<String, dynamic>> _conversationMessages(int turnCount) {
  final messages = <Map<String, dynamic>>[];
  for (var index = 1; index <= turnCount; index += 1) {
    messages
      ..add(
        _messageJson(
          id: 'user-$index',
          sessionId: 'session-1',
          role: 'user',
          content: 'Question $index',
          createdAt:
              '2026-05-09T10:00:${(index * 2).toString().padLeft(2, '0')}.000',
        ),
      )
      ..add(
        _messageJson(
          id: 'assistant-$index',
          sessionId: 'session-1',
          role: 'assistant',
          content: 'Answer $index',
          createdAt:
              '2026-05-09T10:00:${(index * 2 + 1).toString().padLeft(2, '0')}.000',
        ),
      );
  }
  return messages;
}

Map<String, dynamic> _messageJson({
  required String id,
  required String sessionId,
  required String role,
  required String content,
  required String createdAt,
  String? replacesId,
}) {
  return {
    if (replacesId != null) 'replaces_id': replacesId,
    'id': id,
    'session_id': sessionId,
    'role': role,
    'content': content,
    'created_at': createdAt,
  };
}

Map<String, dynamic> _sessionJson({
  String id = 'session-1',
  String projectId = 'project-1',
  String status = 'idle',
  String title = 'Test Session',
  String? reasoningEffort,
  String? runtimeSessionRef,
}) {
  return {
    'id': id,
    'project_id': projectId,
    'title': title,
    'agent': 'codex',
    'brief_reply_mode': false,
    'status': status,
    'updated_at': '2026-05-09T10:00:00.000',
    'unread_count': 0,
    'last_message_preview': null,
    'pending_approval': null,
    'reasoning_effort': reasoningEffort,
    'runtime_session_ref': runtimeSessionRef,
  };
}

ApprovalRequest _approvalRequest({
  required String requestId,
  String? command,
  String? reason,
  String? autoApprovalReason,
  String? autoApprovalReasonKind,
}) {
  return ApprovalRequest(
    requestId: requestId,
    kind: 'command',
    command: command,
    reason: reason,
    autoApprovalReason: autoApprovalReason,
    autoApprovalReasonKind: autoApprovalReasonKind,
    allowAcceptForSession: true,
    allowCancel: true,
    resolvable: true,
  );
}

String _eventStreamBody(List<Map<String, dynamic>> events) => events
    .map((event) => 'event: session\ndata: ${jsonEncode(event)}\n\n')
    .join();

// The HTTP fixtures below expose the same atomic turn snapshots as the v2
// Bridge API. Message contents are complete revisions, never provider deltas.
class _DomainFixtureEvents {
  final messages = <Map<String, dynamic>>[];
  var cursor = 0;
  var status = 'idle';
  ApprovalRequest? approval;

  Map<String, dynamic> snapshot(List<Map<String, dynamic>> initial,
      {String sessionId = 'session-1'}) {
    final persisted = {for (final message in messages) message['id']: message};
    for (final message in initial) {
      persisted[message['id']] = Map<String, dynamic>.from(message);
    }
    messages
      ..clear()
      ..addAll(persisted.values);
    return _domainStateJson(messages,
        sessionId: sessionId,
        cursor: cursor,
        status: status,
        stableTurnIds: true);
  }

  Stream<List<int>> stream(Stream<List<int>> input) async* {
    await for (final line
        in input.transform(utf8.decoder).transform(const LineSplitter())) {
      if (!line.startsWith('data:')) continue;
      final event = jsonDecode(line.substring(5)) as Map<String, dynamic>;
      if (event.containsKey('event_type')) {
        yield utf8
            .encode('id: ${event['event_id']}\ndata: ${jsonEncode(event)}\n\n');
        continue;
      }
      final payload = event['payload'] as Map<String, dynamic>? ?? {};
      switch (event['type']) {
        case 'message.updated':
        case 'message.completed':
          if (payload['replaces_id'] != null) {
            messages.removeWhere(
                (message) => message['id'] == payload['replaces_id']);
          }
          final id = (payload['id'] ?? payload['message_id']) as String;
          final index = messages.indexWhere((message) => message['id'] == id);
          final completed = event['type'] == 'message.completed';
          final message = <String, dynamic>{
            'id': id,
            'session_id': 'session-1',
            'role': 'assistant',
            'created_at': '2026-05-09T10:00:01.000Z',
            if (index >= 0) ...messages[index],
            ...payload,
            'state': completed ? 'completed' : 'running',
          };
          if (index >= 0) {
            messages[index] = message;
          } else {
            messages.add(message);
          }
          status = completed ? 'idle' : 'running';
        case 'session.updated':
          status = payload['status'] as String;
        case 'approval_requested':
          approval = ApprovalRequest.fromJson(
              (payload['request'] as Map<String, dynamic>?) ?? payload);
        case 'approval_resolved':
          approval = null;
        default:
          // Pi extension UI requests travel on their separate legacy channel.
          continue;
      }
      final state = event['type'] == 'approval_requested' ||
              event['type'] == 'approval_resolved'
          ? _approvalDomainState(approval, cursor: cursor)
          : _domainStateJson(messages,
              cursor: cursor, status: status, stableTurnIds: true);
      final turns = state['turns'] as List;
      for (final turn in turns.isEmpty ? [null] : turns) {
        cursor += 1;
        final session = state['session'] as Map<String, dynamic>;
        session['version'] = cursor + 1;
        if (turn != null) turn['version'] = cursor + 1;
        final data = {
          'event_id': cursor,
          'event_type': 'turn.updated',
          'payload': {
            'coalesced': true,
            'session': session,
            if (turn != null) 'turn': turn,
          },
        };
        yield utf8.encode('id: $cursor\ndata: ${jsonEncode(data)}\n\n');
      }
    }
  }
}

class _SessionOutboxMemoryStore implements OutboxStore {
  final records = <String, Map<String, dynamic>>{};

  @override
  Future<List<Map<String, dynamic>>> load(String scope) async =>
      records.values.toList();

  @override
  Future<void> create(String scope, String id, Map<String, dynamic> record,
      Map<String, Uint8List> blobs) async {
    if (records.containsKey(id)) throw StateError('Duplicate message');
    records[id] = record;
  }

  @override
  Future<bool> replace(
      String scope, String id, int revision, Map<String, dynamic> record,
      {Map<String, Uint8List> blobs = const {}}) async {
    if (records[id]?['revision'] != revision) return false;
    records[id] = record;
    return true;
  }

  @override
  Future<bool> remove(String scope, String id, int revision) async {
    if (records[id]?['revision'] != revision) return false;
    records.remove(id);
    return true;
  }

  @override
  Future<Uint8List> readBlob(String scope, String id, String blobId) async =>
      throw StateError('This test store has no attachments');
}

class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this._handler);
  _FakeHttpClient.running(this._handler) {
    _domainEvents.status = 'running';
  }

  final Future<http.Response> Function(http.Request request) _handler;
  final _domainEvents = _DomainFixtureEvents();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final nextRequest = http.Request(request.method, request.url)
      ..headers.addAll(request.headers);
    if (request is http.Request) {
      nextRequest.body = request.body;
      nextRequest.encoding = request.encoding;
    }
    var response = await _handler(nextRequest);
    if (response.statusCode == 404 &&
        request.url.path.startsWith('/v2/sessions/')) {
      response = await _bridgeLegacyFixture(nextRequest);
    }
    final isEventStream =
        response.headers['content-type']?.startsWith('text/event-stream') ??
            false;
    return http.StreamedResponse(
      isEventStream
          ? (request.url.path.startsWith('/v2/')
              ? _domainEvents.stream(_openEventStream(response.bodyBytes))
              : _openEventStream(response.bodyBytes))
          : Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
      reasonPhrase: response.reasonPhrase,
      request: request,
    );
  }

  Future<http.Response> _bridgeLegacyFixture(http.Request request) async {
    final segments = request.url.pathSegments;
    final sessionId = segments[2];
    if (request.method == 'GET' && segments.length == 3) {
      return _handler(http.Request(
        'GET',
        request.url.replace(path: '/sessions/$sessionId'),
      ));
    }
    if (request.method == 'PATCH' && segments.length == 3) {
      return _handler(http.Request(
        'PATCH',
        request.url.replace(path: '/sessions/$sessionId'),
      )
        ..headers.addAll(request.headers)
        ..body = request.body);
    }
    if (request.method == 'POST' && segments.last == 'cancel') {
      return _handler(http.Request(
        'POST',
        request.url.replace(path: '/sessions/$sessionId/cancel'),
      ));
    }
    if (request.method == 'POST' && segments.contains('approvals')) {
      final legacyResponse = await _handler(http.Request(
        'POST',
        request.url.replace(path: request.url.path.replaceFirst('/v2', '')),
      )
        ..headers.addAll(request.headers)
        ..body = request.body);
      return http.Response(
        '',
        legacyResponse.statusCode < 300 ? 204 : legacyResponse.statusCode,
      );
    }
    if (request.method == 'GET' && segments.last == 'state') {
      final legacy = http.Request(
        'GET',
        request.url.replace(path: '/sessions/$sessionId/messages'),
      );
      final response = await _handler(legacy);
      if (response.statusCode == 404) return response;
      final payload = jsonDecode(response.body) as Map<String, dynamic>;
      final data = payload['data'];
      final messages = data is List
          ? data.cast<Map<String, dynamic>>()
          : ((data as Map<String, dynamic>?)?['messages'] as List<dynamic>? ??
                  const [])
              .cast<Map<String, dynamic>>();
      messages.removeWhere((message) => message['session_id'] != sessionId);
      if (data is Map<String, dynamic> && data['has_more'] == true) {
        var cursor = data['next_cursor'] as String?;
        var useAfterCursor = false;
        final seenCursors = <String>{};
        while (cursor != null) {
          if (!seenCursors
              .add('${useAfterCursor ? 'after' : 'before'}:$cursor')) {
            break;
          }
          final page = await _handler(http.Request(
            'GET',
            request.url.replace(
              path: '/sessions/$sessionId/messages',
              queryParameters: {
                useAfterCursor ? 'after_id' : 'before_id': cursor,
              },
            ),
          ));
          if (page.statusCode == 404) break;
          final pageData = (jsonDecode(page.body)
              as Map<String, dynamic>)['data'] as Map<String, dynamic>;
          final pageMessages = (pageData['messages'] as List<dynamic>)
              .cast<Map<String, dynamic>>()
              .where((message) => message['session_id'] == sessionId)
              .toList();
          final pageCursor = pageData['next_cursor'] as String?;
          final repeatsCurrentPage = pageCursor == cursor &&
              pageMessages.isNotEmpty &&
              messages
                  .any((message) => message['id'] == pageMessages.first['id']);
          if (repeatsCurrentPage && !useAfterCursor) {
            useAfterCursor = true;
            continue;
          }
          if (useAfterCursor) {
            messages.addAll(pageMessages);
          } else {
            messages.insertAll(0, pageMessages);
          }
          if (pageData['has_more'] != true) break;
          cursor = pageCursor;
        }
      }
      return http.Response(
        jsonEncode({
          'data': _domainEvents.snapshot(messages, sessionId: sessionId),
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    if (request.method == 'GET' && segments.last == 'events') {
      return _handler(http.Request(
        'GET',
        request.url.replace(path: '/sessions/$sessionId/events'),
      ));
    }
    if (request.method == 'POST' && segments.last == 'turns') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final links = <String>[];
      for (final item in body['attachments'] as List<dynamic>? ?? const []) {
        final attachment = item as Map<String, dynamic>;
        final name = attachment['file_name'] as String;
        final path = attachment['url'] as String;
        final mime = attachment['content_type'] as String? ?? '';
        links.add(
            mime.startsWith('image/') ? '![$name]($path)' : '[$name]($path)');
      }
      final plainContent = body['content'] as String? ?? '';
      final content = [
        if (plainContent.isNotEmpty) plainContent,
        if (links.isNotEmpty) links.join('\n'),
      ].join('\n\n');
      final legacy = http.Request(
        'POST',
        request.url.replace(path: '/sessions/$sessionId/messages'),
      )
        ..headers.addAll(request.headers)
        ..body = jsonEncode({
          ...body,
          'content': content,
          'client_message_id': body['user_message_id'],
        });
      final response = await _handler(legacy);
      if (response.statusCode == 404) return response;
      return http.Response(
        jsonEncode({
          'data': {
            'command_id': body['command_id'],
            'turn_id': body['turn_id'],
            'accepted': true,
          },
        }),
        202,
        headers: {'content-type': 'application/json'},
      );
    }
    return http.Response('not found', 404);
  }

  Stream<List<int>> _openEventStream(List<int> initialBytes) {
    final controller = StreamController<List<int>>();
    controller.onListen = () {
      if (initialBytes.isNotEmpty) controller.add(initialBytes);
    };
    return controller.stream;
  }
}

class _UploadingBridgeClient extends BridgeClient {
  _UploadingBridgeClient({
    required this.uploadHandler,
    required super.httpClient,
  });

  final Future<BridgeUploadResponse> Function(String path) uploadHandler;

  @override
  Future<BridgeUploadResponse> uploadFile(String path) => uploadHandler(path);
}

class _StreamingEventHttpClient extends http.BaseClient {
  _StreamingEventHttpClient({
    required Stream<List<int>> events,
    required this.handler,
  }) : events = events.asBroadcastStream() {
    _domainEvents.stream(this.events).listen((chunk) {
      _eventHistory.add(chunk);
      _domainStream.add(chunk);
    }, onError: _domainStream.addError, onDone: _domainStream.close);
  }

  final _eventHistory = <List<int>>[];
  final _domainStream = StreamController<List<int>>.broadcast();

  Stream<List<int>> _replayDomainEvents(int after) =>
      Stream.multi((controller) {
        for (final chunk in _eventHistory) {
          final id =
              int.parse(utf8.decode(chunk).split('\n').first.substring(4));
          if (id > after) controller.add(chunk);
        }
        final subscription = _domainStream.stream.listen(controller.add,
            onError: controller.addError, onDone: controller.close);
        controller.onCancel = subscription.cancel;
      });

  final Stream<List<int>> events;
  final Future<http.Response> Function(http.Request request) handler;
  final _domainEvents = _DomainFixtureEvents();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.method == 'GET' &&
        (request.url.path == '/sessions/session-1/events' ||
            request.url.path == '/v2/sessions/session-1/events')) {
      return http.StreamedResponse(
        request.url.path.startsWith('/v2/') &&
                request.url.queryParameters['format'] != 'ag-ui-v1'
            ? _replayDomainEvents(
                int.parse(request.url.queryParameters['after'] ?? '0'))
            : events,
        200,
        headers: {'content-type': 'text/event-stream'},
        request: request,
      );
    }

    final nextRequest = http.Request(request.method, request.url)
      ..headers.addAll(request.headers);
    if (request is http.Request) {
      nextRequest.body = request.body;
      nextRequest.encoding = request.encoding;
    }
    var response = await handler(nextRequest);
    if (response.statusCode == 404 &&
        request.method == 'GET' &&
        request.url.path == '/v2/sessions/session-1/state') {
      final legacy = await handler(http.Request(
          'GET', request.url.replace(path: '/sessions/session-1/messages')));
      final data = (jsonDecode(legacy.body) as Map<String, dynamic>)['data'];
      final messages = data is List
          ? data.cast<Map<String, dynamic>>()
          : ((data as Map<String, dynamic>)['messages'] as List<dynamic>)
              .cast<Map<String, dynamic>>();
      response = http.Response(
        jsonEncode({'data': _domainEvents.snapshot(messages)}),
        200,
        headers: {'content-type': 'application/json'},
      );
    } else if (response.statusCode == 404 &&
        request.method == 'POST' &&
        request.url.path == '/v2/sessions/session-1/turns') {
      final body = jsonDecode(nextRequest.body) as Map<String, dynamic>;
      final legacy = http.Request(
        'POST',
        request.url.replace(path: '/sessions/session-1/messages'),
      )..body = jsonEncode({
          ...body,
          'client_message_id': body['user_message_id'],
        });
      final legacyResponse = await handler(legacy);
      response = http.Response(
        jsonEncode({
          'data': {
            'command_id': body['command_id'],
            'turn_id': body['turn_id'],
            'accepted': true,
          }
        }),
        legacyResponse.statusCode < 300 ? 202 : legacyResponse.statusCode,
        headers: {'content-type': 'application/json'},
      );
    } else if (response.statusCode == 404 &&
        request.method == 'POST' &&
        request.url.path.startsWith('/v2/sessions/session-1/approvals/')) {
      final legacyResponse = await handler(http.Request(
        'POST',
        request.url.replace(path: request.url.path.replaceFirst('/v2', '')),
      )..body = nextRequest.body);
      response = http.Response(
        '',
        legacyResponse.statusCode < 300 ? 204 : legacyResponse.statusCode,
      );
    } else if (response.statusCode == 404 &&
        request.method == 'POST' &&
        request.url.path == '/v2/sessions/session-1/cancel') {
      response = await handler(http.Request(
        'POST',
        request.url.replace(path: '/sessions/session-1/cancel'),
      ));
    } else if (response.statusCode == 404 &&
        request.method == 'PATCH' &&
        request.url.path == '/v2/sessions/session-1') {
      response = await handler(http.Request(
        'PATCH',
        request.url.replace(path: '/sessions/session-1'),
      )
        ..headers.addAll(nextRequest.headers)
        ..body = nextRequest.body);
    }
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
      reasonPhrase: response.reasonPhrase,
      request: request,
    );
  }
}

class _FakeAudioRecordingService extends AudioRecordingService {
  _FakeAudioRecordingService({
    required this.hasPermissionResult,
    this.startStreamCompleter,
    this.events,
  });

  final bool hasPermissionResult;
  final Completer<void>? startStreamCompleter;
  final List<String>? events;
  int hasPermissionCalls = 0;
  int startStreamCalls = 0;
  int cancelCalls = 0;
  final StreamController<Uint8List> _audioStreamController =
      StreamController<Uint8List>.broadcast();

  @override
  Future<bool> hasPermission() async {
    hasPermissionCalls += 1;
    return hasPermissionResult;
  }

  @override
  Future<Stream<Uint8List>> startStream() async {
    startStreamCalls += 1;
    await startStreamCompleter?.future;
    events?.add('audio-start-stream');
    return _audioStreamController.stream;
  }

  @override
  Future<void> cancel() async {
    cancelCalls += 1;
    events?.add('audio-cancel');
  }

  void addAudio(Uint8List chunk) {
    _audioStreamController.add(chunk);
  }
}

class _FakeLocalVadBackend implements LocalVadBackend {
  bool detectedValue = false;
  bool disposed = false;
  final List<Float32List> acceptedChunks = <Float32List>[];
  final List<LocalVadSpeechSegment> segments = <LocalVadSpeechSegment>[];

  @override
  bool get detected => detectedValue;

  @override
  void acceptWaveform(Float32List samples) {
    acceptedChunks.add(samples);
  }

  @override
  List<LocalVadSpeechSegment> drainSegments() {
    final drained = List<LocalVadSpeechSegment>.of(segments);
    segments.clear();
    return drained;
  }

  @override
  void reset() {}

  @override
  void dispose() {
    disposed = true;
  }
}

class _FakeBridgeRealtimeAsrService extends BridgeRealtimeAsrService {
  _FakeBridgeRealtimeAsrService({
    this.startError,
    this.events,
  });

  final Object? startError;
  final List<String>? events;
  void Function(BridgeRealtimeAsrUtterance utterance)? _onUtterance;
  void Function()? _onSpeechStarted;
  void Function(String error)? _onError;
  int startCalls = 0;
  int cancelCalls = 0;
  int finishCalls = 0;
  BridgeRealtimeAsrConfig? lastConfig;

  @override
  Future<void> start({
    required Stream<Uint8List> audioStream,
    required void Function(BridgeRealtimeAsrUtterance utterance) onUtterance,
    void Function()? onSpeechStarted,
    void Function(String keyword)? onWakeWordDetected,
    void Function(String error)? onError,
    BridgeRealtimeAsrConfig? config,
  }) async {
    startCalls += 1;
    events?.add('bridge-start');
    if (startError != null) {
      throw startError!;
    }
    _onUtterance = onUtterance;
    _onSpeechStarted = onSpeechStarted;
    _onError = onError;
    lastConfig = config;
  }

  @override
  Future<void> cancel() async {
    cancelCalls += 1;
    events?.add('bridge-cancel');
  }

  @override
  Future<void> finish() async {
    finishCalls += 1;
  }

  void emitPartial(
    String text, {
    bool speakerFilterActive = false,
    bool speakerVerified = false,
    bool? speakerMatched,
    bool wakeWordActive = false,
    bool wakeWordVerified = false,
    bool? wakeWordMatched,
  }) {
    _onUtterance?.call(
      BridgeRealtimeAsrUtterance(
        text: text,
        isFinal: false,
        speakerFilterActive: speakerFilterActive,
        speakerVerified: speakerVerified,
        speakerMatched: speakerMatched,
        wakeWordActive: wakeWordActive,
        wakeWordVerified: wakeWordVerified,
        wakeWordMatched: wakeWordMatched,
      ),
    );
  }

  void emitSpeechStarted() {
    _onSpeechStarted?.call();
  }

  void emitFinal(
    String text, {
    bool speakerFilterActive = false,
    bool speakerVerified = false,
    bool? speakerMatched,
    bool wakeWordActive = false,
    bool wakeWordVerified = false,
    bool? wakeWordMatched,
  }) {
    _onUtterance?.call(
      BridgeRealtimeAsrUtterance(
        text: text,
        isFinal: true,
        speakerFilterActive: speakerFilterActive,
        speakerVerified: speakerVerified,
        speakerMatched: speakerMatched,
        wakeWordActive: wakeWordActive,
        wakeWordVerified: wakeWordVerified,
        wakeWordMatched: wakeWordMatched,
      ),
    );
  }

  void emitError(String message) {
    _onError?.call(message);
  }
}

class _FakeAndroidFlutterLocalNotificationsPlugin
    extends AndroidFlutterLocalNotificationsPlugin {
  final List<_ShownNotification> shownNotifications = <_ShownNotification>[];
  final List<int> cancelledIds = [];

  @override
  Future<void> cancel({required int id, String? tag}) async {
    cancelledIds.add(id);
  }

  @override
  Future<List<ActiveNotification>> getActiveNotifications() async => [];

  @override
  Future<bool> initialize({
    required AndroidInitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
        onDidReceiveBackgroundNotificationResponse,
  }) async {
    return true;
  }

  @override
  Future<bool?> requestNotificationsPermission() async {
    return true;
  }

  @override
  Future<void> createNotificationChannel(
    AndroidNotificationChannel notificationChannel,
  ) async {}

  @override
  Future<void> show({
    required int id,
    String? title,
    String? body,
    AndroidNotificationDetails? notificationDetails,
    String? payload,
  }) async {
    shownNotifications.add(
      _ShownNotification(
        id: id,
        title: title,
        body: body,
        payload: payload,
      ),
    );
  }
}

class _ShownNotification {
  const _ShownNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.payload,
  });

  final int id;
  final String? title;
  final String? body;
  final String? payload;
}

class _FakeSpeechInputService extends SpeechInputService {
  _FakeSpeechInputService({
    required this.initializeResult,
    this.initializeCompleter,
  });

  final bool initializeResult;
  final Completer<bool>? initializeCompleter;
  int initializeCalls = 0;
  int startListeningCalls = 0;
  int stopListeningCalls = 0;
  int cancelCalls = 0;
  void Function(String words, bool isFinal)? _onResult;

  @override
  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String error, bool permanent)? onError,
  }) async {
    initializeCalls += 1;
    final completer = initializeCompleter;
    if (completer != null) {
      return completer.future;
    }
    return initializeResult;
  }

  @override
  Future<List<LocaleName>> availableLocales() async {
    return const <LocaleName>[];
  }

  @override
  Future<void> startListening({
    required void Function(String words, bool isFinal) onResult,
    String? localeId,
  }) async {
    startListeningCalls += 1;
    _onResult = onResult;
  }

  @override
  Future<void> stopListening() async {
    stopListeningCalls += 1;
  }

  @override
  Future<void> cancel() async {
    cancelCalls += 1;
  }

  void emitResult(String words, {required bool isFinal}) {
    _onResult?.call(words, isFinal);
  }
}

class _MemoryAppSettingsStore implements AppSettingsStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async {
    this.value = value;
  }
}

class _FakeTtsService extends TtsService {
  _FakeTtsService({
    required this.systemAvailable,
    this.completeOnSpeak = false,
  });

  final bool systemAvailable;
  final bool completeOnSpeak;
  final List<String> spokenTexts = <String>[];
  void Function()? _onStart;
  void Function()? _onComplete;
  int initializeCalls = 0;
  int stopCalls = 0;

  @override
  bool get isSystemTtsAvailable => systemAvailable;

  @override
  Future<void> initialize({
    void Function()? onStart,
    void Function()? onComplete,
    void Function()? onCancel,
    void Function(String message)? onError,
  }) async {
    initializeCalls += 1;
    _onStart = onStart;
    _onComplete = onComplete;
  }

  @override
  Future<void> speak(String text) async {
    spokenTexts.add(text);
    _onStart?.call();
    if (completeOnSpeak) {
      _onComplete?.call();
    }
  }

  void startSpeech() {
    _onStart?.call();
  }

  void completeSpeech() {
    _onComplete?.call();
  }

  @override
  Future<void> stop({bool notifyCancel = true}) async {
    stopCalls += 1;
  }
}

const List<int> _tinyPngBytes = <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0xF8,
  0xCF,
  0xC0,
  0x00,
  0x00,
  0x03,
  0x01,
  0x01,
  0x00,
  0x18,
  0xDD,
  0x8D,
  0xB1,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];

const String _tinySvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10">'
    '<rect width="10" height="10" fill="#66C8FF"/>'
    '</svg>';

class _AnchoredOverlayTestHost extends StatefulWidget {
  const _AnchoredOverlayTestHost({
    required this.targetKey,
    required this.child,
    this.alignment = Alignment.bottomLeft,
    this.overlayBuilder,
  });

  final GlobalKey targetKey;
  final Widget child;
  final Alignment alignment;
  final Widget Function(GlobalKey targetKey, Widget child)? overlayBuilder;

  @override
  State<_AnchoredOverlayTestHost> createState() =>
      _AnchoredOverlayTestHostState();
}

class _AnchoredOverlayTestHostState extends State<_AnchoredOverlayTestHost> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Align(
          alignment: widget.alignment,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: KeyedSubtree(
              key: widget.targetKey,
              child: const SizedBox(width: 220, height: 44),
            ),
          ),
        ),
        (widget.overlayBuilder ?? _defaultOverlayBuilder)(
          widget.targetKey,
          widget.child,
        ),
      ],
    );
  }

  Widget _defaultOverlayBuilder(GlobalKey targetKey, Widget child) {
    return AnchoredOverlayPanel(
      targetKey: targetKey,
      child: child,
    );
  }
}
