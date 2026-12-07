import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/message_file_citation.dart';
import 'package:omni_code/src/models.dart';
import 'package:omni_code/src/widgets/message_markdown.dart';
import 'package:omni_code/src/widgets/session_file_preview.dart';
import 'package:omni_code/src/widgets/workspace_agent_panel.dart';

import 'workspace_agent_test.dart' as fixtures;

class _MarkdownServer {
  List<Map<String, dynamic>> chat = [];
  final files = <String, String>{};
  final fileRequests = <http.Request>[];
  final sent = <String>[];
  int revision = 0;

  Future<http.Response> call(http.Request request) async {
    switch (request.url.path) {
      case '/settings':
        return fixtures.ok({'model_providers': []});
      case '/workspace-agent/model':
        return fixtures.ok({'selection': null});
      case '/workspace-agent/dispatch/settings':
        return fixtures.ok({'agent': 'pi'});
      case '/workspace-agent/chat' when request.method == 'POST':
        final message = jsonDecode(request.body)['message'] as String;
        sent.add(message);
        chat.addAll([
          {'id': 'question', 'role': 'user', 'content': message},
          {'id': 'reply', 'role': 'assistant', 'content': 'I can explain it.'},
        ]);
        return fixtures.ok(chat);
      case '/files/info':
      case '/files':
        fileRequests.add(request);
        final path = request.url.queryParameters['path']!;
        final content = files[path];
        if (content == null) return http.Response('File not found', 404);
        return request.url.path.endsWith('/info')
            ? fixtures.ok({
                'name': path.split('/').last,
                'path': path,
                'size': content.length,
              })
            : http.Response(content, 200);
      default:
        return fixtures.ok({
          ...fixtures.snapshot(chat: chat),
          'cached_sessions': 3 + revision,
        });
    }
  }
}

Future<void> _showChat(WidgetTester tester, _MarkdownServer server,
    {bool inline = false, ProjectSummary? project}) async {
  final client = BridgeClient(httpClient: MockClient(server.call));
  addTearDown(client.dispose);
  final chat = WorkspaceAgentChat(
    client: client,
    fullPage: !inline,
    inline: inline,
    projectId: project?.id,
    projects: project == null ? const [] : [project],
  );
  await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home:
          inline ? Scaffold(body: SingleChildScrollView(child: chat)) : chat));
  await tester.pumpAndSettle();
}

Future<void> _settleFilePreview(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
  });
  await tester.pumpAndSettle();
}

void main() {
  for (final inline in [false, true]) {
    for (final width in [320.0, 1000.0]) {
      testWidgets(
          'assistant renders rich messages at width $width, inline $inline',
          (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final server = _MarkdownServer()
          ..chat = [
            {
              'id': 'user',
              'role': 'user',
              'content': 'Need **review**.',
            },
            {
              'id': 'answer',
              'role': 'assistant',
              'content': '# Review\n\n'
                  '**Ready** with `inline`.\n\n'
                  '- First item\n- Second item\n\n'
                  '> A quoted note.\n\n'
                  '```dart\nfinal count = 2;\n```\n\n'
                  '| Task | Status |\n| --- | --- |\n| Review | Done |\n\n'
                  '[Documentation](https://example.com/docs)',
            },
          ];
        await _showChat(tester, server, inline: inline);

        expect(find.text('Need review.'), findsOneWidget);
        expect(find.text('Ready with inline.'), findsOneWidget);
        expect(find.text('First item'), findsOneWidget);
        expect(find.text('A quoted note.'), findsOneWidget);
        expect(find.textContaining('final count = 2;'), findsOneWidget);
        expect(find.byType(Table), findsOneWidget);
        expect(find.text('Done'), findsOneWidget);
        expect(find.text(server.chat.last['content'] as String), findsNothing);
        final markdown = find.descendant(
            of: find.byKey(const ValueKey('assistant-message-markdown-answer')),
            matching: find.byType(MarkdownBody));
        expect(markdown, findsOneWidget);
        expect(
            find.ancestor(of: markdown, matching: find.byType(SelectionArea)),
            findsOneWidget);
        expect(tester.widget<MarkdownBody>(markdown).selectable, isFalse);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('polling preserves existing markdown and renders changed replies',
      (tester) async {
    final server = _MarkdownServer()
      ..chat = [
        {'id': 'answer', 'role': 'assistant', 'content': 'First **answer**.'}
      ];
    await _showChat(tester, server);
    final markdown = find.byType(MarkdownBody);
    final original = tester.widget<MarkdownBody>(markdown);
    final selection = tester.state(find.byType(SelectionArea));

    server.revision++;
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(tester.widget<MarkdownBody>(markdown), same(original));
    expect(tester.state(find.byType(SelectionArea)), same(selection));

    server.chat.single['content'] = 'Updated **answer**.\n\n- Verified';
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Updated answer.'), findsOneWidget);
    expect(find.text('Verified'), findsOneWidget);
    expect(find.text('First answer.'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('rules preserve fenced code, headings and reference links',
      (tester) async {
    String? openedLink;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (context) => MessageMarkdown(
                      data: 'Setext heading\n---\n\n'
                          '```text\nbefore\n---\nafter\n```\n\n'
                          '[guide][docs]\n\n---\n\n'
                          '[docs]: https://example.com/guide',
                      theme: Theme.of(context),
                      textColor: Theme.of(context).colorScheme.onSurface,
                      onTapLink: (href) => openedLink = href,
                    )))));
    await tester.pumpAndSettle();

    expect(find.text('Setext heading'), findsOneWidget);
    expect(find.textContaining('before\n---\nafter'), findsOneWidget);
    expect(
        find.byKey(const ValueKey('markdown-horizontal-rule')), findsOneWidget);
    final rule =
        tester.getSize(find.byKey(const ValueKey('markdown-horizontal-rule')));
    expect(rule.width, greaterThan(0));
    expect(rule.height, 1);
    expect(find.byType(SelectionArea), findsOneWidget);
    await tester.tap(find.text('guide'));
    expect(openedLink, 'https://example.com/guide');
    expect(tester.takeException(), isNull);
  });

  testWidgets('streamed visualization becomes a localized HTML preview link',
      (tester) async {
    const path = '/project/previews/绘图 #1 (50%).html';
    final reference = '\uE200visualize\uE202${jsonEncode({
          'path': path,
          'mode': 'inline',
          'title': 'Drawing',
        })}\uE201';
    final reply = ValueNotifier('');
    addTearDown(reply.dispose);
    String? openedLink;

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ValueListenableBuilder(
          valueListenable: reply,
          builder: (context, data, _) => MessageMarkdown(
            data: data,
            theme: Theme.of(context),
            textColor: Theme.of(context).colorScheme.onSurface,
            onTapLink: (href) => openedLink = href,
          ),
        ),
      ),
    ));

    final label = find.text('打开可视化');
    final rawReference = find.textContaining(RegExp(r'[\uE200-\uE202]|"path"'));
    for (final length in [1, 5, 10, 18, reference.length - 1]) {
      reply.value = '前面的回复\n\n${reference.substring(0, length)}';
      await tester.pump();
      expect(find.text('前面的回复'), findsOneWidget);
      expect(label, findsNothing);
      expect(rawReference, findsNothing);
    }

    reply.value = '前面的回复\n\n$reference\n\n**后面的回复**';
    await tester.pump();
    expect(find.text('前面的回复'), findsOneWidget);
    expect(find.text('后面的回复'), findsOneWidget);
    expect(rawReference, findsNothing);
    await tester.tap(label);
    expect(openedLink, Uri.file(path).toString());
    expect(Uri.parse(openedLink!).toFilePath(), path);

    reply.value = '前面的回复 \uE200visualize\uE202{"path":$reference 后面的回复';
    await tester.pump();
    expect(find.text('前面的回复 打开可视化 后面的回复'), findsOneWidget);
    expect(rawReference, findsNothing);
  });

  testWidgets('invalid visualization references preserve the surrounding text',
      (tester) async {
    const prefix = '\uE200visualize\uE202';
    const unknown = '\uE200other';
    const literal = '$prefix{"path":"/shown-in-code.html"}\uE201';
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => MessageMarkdown(
            data: 'Before\n\n'
                '$prefix{"path":\uE201'
                '$prefix[]\uE201'
                '$prefix{"path":7}\uE201'
                '$prefix{"path":"relative.html"}\uE201'
                '$prefix{"path":"https://example.com/view.html"}\uE201'
                '$prefix{"path":"/project/notes.md"}\uE201\n\n'
                '**After**\n\n'
                '```text\n$literal\n```\n\n'
                '$unknown',
            theme: Theme.of(context),
            textColor: Theme.of(context).colorScheme.onSurface,
            onTapLink: (_) => fail('Invalid references must not open a link'),
          ),
        ),
      ),
    ));

    expect(find.text('Before'), findsOneWidget);
    expect(find.text('After'), findsOneWidget);
    expect(find.textContaining(prefix), findsOneWidget);
    expect(find.textContaining(literal), findsOneWidget);
    expect(find.text(unknown), findsOneWidget);
    expect(find.text('Open visualization'), findsNothing);
  });

  testWidgets('assistant file links preview project files and nested links',
      (tester) async {
    final server = _MarkdownServer()
      ..chat = [
        {
          'id': 'answer',
          'role': 'assistant',
          'content': '[Open guide](docs/guide.md)'
        }
      ]
      ..files.addAll({
        '/missing/workspace/docs/guide.md':
            '# Linked guide\n\n[Details](../src/detail.dart#L2)',
        '/missing/workspace/src/detail.dart': 'final details = 1;',
      });
    final project = ProjectSummary(
      id: 'project',
      name: 'Workspace',
      rootPath: '/missing/workspace',
      updatedAt: DateTime(2026, 11, 16),
      sessionCount: 0,
    );
    await _showChat(tester, server, project: project);
    await tester.tap(find.text('Open guide'));
    await _settleFilePreview(tester);
    expect(find.byType(SessionFilePreview), findsOneWidget);
    expect(find.text('Linked guide'), findsOneWidget);
    await tester.tap(find.text('Details'));
    await _settleFilePreview(tester);
    expect(find.textContaining('final details = 1;'), findsOneWidget);
    expect(server.fileRequests.map((r) => r.url.queryParameters['path']), [
      '/missing/workspace/docs/guide.md',
      '/missing/workspace/docs/guide.md',
      '/missing/workspace/src/detail.dart',
      '/missing/workspace/src/detail.dart',
    ]);
    for (final request in server.fileRequests) {
      expect(request.url.queryParameters['project_id'], 'project');
      expect(request.url.queryParameters.containsKey('session_id'), isFalse);
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('file citations hide streamed fragments and keep code literal',
      (tester) async {
    const citation = ':codex-file-citation{purpose="source" '
        'path="/tmp/report.pdf"}';
    final reply = ValueNotifier('');
    addTearDown(reply.dispose);
    String? path;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ValueListenableBuilder(
          valueListenable: reply,
          builder: (context, data, _) => MessageMarkdown(
            data: data,
            streaming: true,
            theme: Theme.of(context),
            textColor: Theme.of(context).colorScheme.onSurface,
            onTapLink: (href) =>
                path = CodexFileCitationSyntax.pathFromLink(href),
          ),
        ),
      ),
    ));

    for (final length in [8, 21, 25, 50, citation.length - 1]) {
      reply.value = 'Source\n\n${citation.substring(0, length)}';
      await tester.pump();
      expect(find.text('Source'), findsOneWidget);
      expect(find.textContaining(':codex-'), findsNothing);
    }

    reply.value = 'Source\n\n$citation\n\n`$citation`';
    await tester.pump();
    expect(find.text(citation), findsOneWidget);
    await tester.tap(find.text('report.pdf'));
    expect(path, '/tmp/report.pdf');
  });

  testWidgets('workspace chat opens a cited file outside its project',
      (tester) async {
    const path = '/tmp/missing-citation/图纸 #1 (50%).pdf';
    final server = _MarkdownServer()
      ..chat = [
        {
          'id': 'drawing',
          'role': 'assistant',
          'content': ':codex-file-citation{path="$path" purpose="output"}',
        },
      ]
      ..files[path] = '%PDF-1.7';
    await _showChat(tester, server,
        project: ProjectSummary(
          id: 'project',
          name: 'Workspace',
          rootPath: '/missing/workspace',
          updatedAt: DateTime(2026, 11, 16),
          sessionCount: 0,
        ));
    await tester.tap(find.text('图纸 #1 (50%).pdf'));
    await _settleFilePreview(tester);
    expect(find.byType(SessionFilePreview), findsOneWidget);
    expect(find.text('File information'), findsOneWidget);
    expect(server.fileRequests.single.url.queryParameters, {'path': path});
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('desktop file preview docks, resizes and keeps chat available',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final server = _MarkdownServer()
      ..chat = [
        {
          'id': 'answer',
          'role': 'assistant',
          'content': '[Open guide](docs/guide.md)',
        },
      ]
      ..files['/missing/workspace/docs/guide.md'] = '# Linked guide\n\n'
          '| Item | Status |\n| --- | --- |\n'
          '| Design | Ready |\n| Implementation | In progress |';
    await _showChat(tester, server,
        project: ProjectSummary(
          id: 'project',
          name: 'Workspace',
          rootPath: '/missing/workspace',
          updatedAt: DateTime(2026),
          sessionCount: 0,
        ));
    final input = find.byKey(const Key('agent-chat-input'));
    final chat = find.ancestor(of: input, matching: find.byType(Scaffold));
    final pane = find.byKey(const Key('session-file-preview-pane'));
    final divider = find.byKey(const Key('file-preview-divider'));
    final fullscreen = find.byKey(const Key('file-preview-toggle-fullscreen'));
    final cards = find.widgetWithText(TextButton, 'Cards');
    final table = find.widgetWithText(TextButton, 'Table');
    const draft = 'Explain this guide';
    await tester.enterText(input, draft);
    await tester.tap(find.text('Open guide'));
    await tester.pump();
    expect(tester.getRect(chat).right, closeTo(1200, 1));
    await tester.pump(const Duration(milliseconds: 60));
    final movingEdge = tester.getRect(pane).left;
    expect(movingEdge, lessThan(1200));
    expect(tester.getRect(chat).right, closeTo(movingEdge, 1));
    await _settleFilePreview(tester);
    expect(tester.getRect(pane).right, 1200);
    expect(tester.getRect(input).right, lessThan(tester.getRect(pane).left));
    expect(find.byType(Table), findsOneWidget);
    await tester.tap(cards);
    await tester.pumpAndSettle();
    expect(find.byType(Table), findsNothing);
    expect(find.text('Item'), findsNWidgets(2));
    final initialWidth = tester.getSize(pane).width;

    await tester.drag(divider, const Offset(-120, 0));
    await tester.pumpAndSettle();
    final adjustedWidth = tester.getSize(pane).width;
    expect(adjustedWidth, greaterThan(initialWidth));
    await tester.tap(find.byKey(const Key('file-preview-move-panel')));
    await tester.pumpAndSettle();
    expect(tester.getRect(pane).left, 0);
    expect(tester.getRect(input).left, greaterThan(tester.getRect(pane).right));
    await tester.tap(fullscreen);
    await tester.pumpAndSettle();
    expect(tester.getSize(pane).width, 1200);
    expect(divider, findsNothing);
    expect(table, findsOneWidget);
    expect(find.byType(Table), findsNothing);
    await tester.tap(table);
    await tester.pumpAndSettle();
    expect(find.byType(Table), findsOneWidget);
    expect(cards, findsOneWidget);
    await tester.tap(fullscreen);
    await tester.pumpAndSettle();
    expect(tester.getSize(pane).width, adjustedWidth);
    expect(tester.getRect(pane).left, 0);
    expect(find.text('Linked guide'), findsOneWidget);
    expect(server.fileRequests, hasLength(2));

    expect(tester.widget<TextField>(input).controller!.text, draft);
    await tester.tap(find.byKey(const Key('agent-chat-send')));
    await tester.pumpAndSettle();
    expect(server.sent, [draft]);
    expect(find.text('I can explain it.'), findsOneWidget);
    expect(find.text('Linked guide'), findsOneWidget);
    await tester
        .tap(find.descendant(of: pane, matching: find.byTooltip('Close')));
    await tester.pumpAndSettle();
    expect(pane, findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  },
      variant:
          const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.linux}));
}
