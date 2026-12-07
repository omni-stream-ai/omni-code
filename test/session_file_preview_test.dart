import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/services/session_file_access.dart';
import 'package:omni_code/src/services/session_preview_destination.dart';
import 'package:omni_code/src/settings/app_settings.dart';
import 'package:omni_code/src/theme/app_theme.dart';
import 'package:omni_code/src/widgets/session_file_preview.dart';

void main() {
  test(
      'clipboard paths use the workspace host style and handle separate drives',
      () {
    final client = BridgeClient();
    addTearDown(client.dispose);
    ({String? relative, String? absolute}) filePaths(
            String path, String? root) =>
        SessionFileAccess.fromPath(path: path, client: client)
            .pathsFromProject(root);

    expect(filePaths('designs/main.op', null),
        (relative: 'designs/main.op', absolute: null));
    expect(filePaths(r'c:\Checkout\designs\main.op', r'C:\checkout'), (
      relative: r'designs\main.op',
      absolute: r'c:\Checkout\designs\main.op'
    ));
    expect(filePaths(r'D:\designs\main.op', r'C:\checkout'),
        (relative: null, absolute: r'D:\designs\main.op'));
  });

  test(
      'file classification distinguishes HTML, source and unsupported binaries',
      () {
    expect(isHtmlFile('/tmp/design.HTML'), isTrue);
    expect(isHtmlFile('/tmp/design.htm'), isTrue);
    expect(isPreviewTextFile('/tmp/config.toml'), isTrue);
    expect(isPreviewTextFile('/tmp/app.apk'), isFalse);
    expect(isPreviewTextFile('/tmp/archive.zip'), isFalse);
    expect(
        sessionFileMime('app.apk'), 'application/vnd.android.package-archive');
    expect(sessionFileMime('drawing.pdf'), 'application/pdf');
  });
  test('HTML serves relative assets and rejects traversal and symlinks',
      () async {
    await HttpOverrides.runWithHttpOverrides(() async {
      final dir = await Directory.systemTemp.createTemp('omni-html-test-');
      final outside = await Directory.systemTemp.createTemp('omni-outside-');
      final file = File('${dir.path}/index.html');
      await file.writeAsString('<link href="assets/theme.css">');
      await Directory('${dir.path}/assets').create();
      await File('${dir.path}/assets/theme.css')
          .writeAsString('body{color:red}');
      await File('${outside.path}/secret.txt').writeAsString('secret');
      await Link('${dir.path}/escape').create(outside.path);
      final access = SessionFileAccess(
          file: file, client: BridgeClient(), sessionId: 'chat');
      final browser = HttpClient();
      try {
        final url = await access.htmlUrl();
        expect(await access.htmlUrl(), url);
        final css =
            await (await browser.getUrl(url.resolve('assets/theme.css')))
                .close();
        expect(css.headers.contentType?.mimeType, 'text/css');
        expect(await css.transform(const SystemEncoding().decoder).join(),
            'body{color:red}');
        final denied =
            await (await browser.getUrl(url.resolve('escape/secret.txt')))
                .close();
        expect(denied.statusCode, 403);
        await denied.drain<void>();
        final traversal =
            await (await browser.getUrl(url.resolve('../secret.txt'))).close();
        expect(traversal.statusCode, 403);
        await traversal.drain<void>();
      } finally {
        browser.close(force: true);
        await access.close();
        await dir.delete(recursive: true);
        await outside.delete(recursive: true);
      }
    }, _RealHttp());
  });
  test('remote file metadata and downloads retain session authorization',
      () async {
    final requests = <Uri>[];
    final client = BridgeClient(httpClient: MockClient((request) async {
      requests.add(request.url);
      expect(request.headers.containsKey('X-Omni-Code-Client-Id'), isTrue);
      expect(request.url.queryParameters['session_id'], 'chat');
      return request.url.path.endsWith('/info')
          ? http.Response(
              '{"data":{"name":"app.apk","size":4,"path":"/missing/app.apk"}}',
              200)
          : http.Response.bytes([0, 1, 2, 3], 200);
    }));
    final dir = await Directory.systemTemp.createTemp('omni-save-test-');
    final access = SessionFileAccess(
        file: File('/missing/app.apk'), client: client, sessionId: 'chat');
    try {
      expect((await access.info())['size'], 4);
      await access.saveTo('${dir.path}/saved.apk');
      expect(await File('${dir.path}/saved.apk').readAsBytes(), [0, 1, 2, 3]);
      expect(requests.map((uri) => uri.path), ['/files/info', '/files']);
    } finally {
      await access.close();
      await dir.delete(recursive: true);
    }
  });
  test('remote citation reads the explicit absolute file through Bridge',
      () async {
    appSettingsController.pushEphemeralSettings(
      AppSettings.defaults().copyWith(bridgeUrl: 'http://remote.example:8787'),
    );
    addTearDown(appSettingsController.popEphemeralSettings);
    final directory = await Directory.systemTemp.createTemp('citation-save-');
    addTearDown(() => directory.delete(recursive: true));
    final localCollision = File('${directory.path}/drawing.pdf');
    await localCollision.writeAsBytes([9]);
    final path = localCollision.path;
    final otherPath = '${directory.path}/other.pdf';
    final requests = <Uri>[];
    final client = BridgeClient(httpClient: MockClient((request) async {
      requests.add(request.url);
      return request.url.path.endsWith('/info')
          ? http.Response('{"data":{"name":"drawing.pdf","size":4}}', 200)
          : http.Response.bytes([0, 1, 2, 3], 200);
    }));
    final access = SessionFileAccess(
        file: File(path),
        client: client,
        sessionId: 'chat',
        absoluteCitation: true);
    addTearDown(client.dispose);
    addTearDown(access.close);

    expect((await access.info())['size'], 4);
    final saved = File('${directory.path}/drawing.pdf');
    await access.saveTo(saved.path);
    expect(await saved.readAsBytes(), [0, 1, 2, 3]);
    await (await access.open(File(otherPath))).drain<void>();
    expect(
        requests.map((uri) => uri.path), ['/files/info', '/files', '/files']);
    expect(requests.map((uri) => uri.queryParameters), [
      {'path': path},
      {'path': path},
      {'path': otherPath, 'session_id': 'chat'},
    ]);
  });
  testWidgets(
      'APK shows file information and download without reading binary as text',
      (tester) async {
    final dir = Directory.systemTemp.createTempSync('omni-apk-widget-');
    final file = File('${dir.path}/app.apk');
    file.writeAsBytesSync([0, 1, 2, 3]);
    await tester.pumpWidget(MaterialApp(
        home: SessionFilePreview(
      access: _WidgetAccess(file, 'binary'),
      onOpenLink: (_) {},
      sourceBuilder: (_, text) => Text(text),
    )));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await tester.pumpAndSettle();
    expect(find.text('File information'), findsOneWidget);
    expect(find.textContaining('4 bytes'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    expect(find.byType(TabBar), findsNothing);
    await tester.pumpWidget(const SizedBox());
    dir.deleteSync(recursive: true);
  });
  testWidgets('HTML defaults to native WebView and can switch to exact source',
      (tester) async {
    final platform = _WebPlatform();
    WebViewPlatform.instance = platform;
    final dir = Directory.systemTemp.createTempSync('omni-html-widget-');
    const source = '<!doctype html><h1>Hello HTML</h1>';
    final file = File('${dir.path}/index.html');
    file.writeAsStringSync(source);
    await tester.pumpWidget(MaterialApp(
        home: SessionFilePreview(
      access: _WidgetAccess(file, source),
      onOpenLink: (_) {},
      sourceBuilder: (_, text) => SelectableText(text),
    )));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(find.text('Native WebView'), findsOneWidget);
    expect(platform.controller.url?.host, '127.0.0.1');
    await tester.tap(find.byKey(const Key('file-preview-refresh')));
    await tester.pumpAndSettle();
    expect(platform.controller.reloads, 1);
    await tester.tap(find.text('Source'));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await tester.pumpAndSettle();
    expect(find.text(source), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    dir.deleteSync(recursive: true);
  });

  testWidgets('opening a new window passes the active tab and reading position',
      (tester) async {
    final document = List.generate(100, (i) => 'Paragraph $i').join('\n\n');
    final access = _WidgetAccess(File('/project/docs/Review #1.md'), document,
        rootPath: '/project');
    addTearDown(access.client.dispose);
    SessionPreviewDestination? destination;
    await tester.pumpWidget(MaterialApp(
        home: SessionFilePreview(
      access: access,
      onOpenLink: (_) {},
      openWindow: (location) async => destination =
          SessionPreviewDestination.fromBrowserLocation(
              Uri.https('example.com', '/code/', location.queryParameters)),
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Source'));
    await tester.pumpAndSettle();
    final vertical = find.byWidgetPredicate((widget) =>
        widget is Scrollable &&
        widget.axisDirection == AxisDirection.down &&
        widget.controller != null);
    final scrollable = tester.state<ScrollableState>(vertical.first);
    scrollable.position.jumpTo(160);
    await tester.pump();
    await tester.tap(find.byKey(const Key('file-preview-new-window')));
    await tester.pump();
    expect(destination?.path, 'docs/Review #1.md');
    expect(destination?.sessionId, 'chat');
    expect(destination?.projectId, 'project');
    expect(destination?.source, isTrue);
    expect(destination?.scrollOffset, 160);
    expect(find.text('Review #1.md'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    final restored = destination!;
    final newAccess =
        _WidgetAccess(access.file, document, rootPath: '/project');
    addTearDown(newAccess.client.dispose);
    await tester.pumpWidget(MaterialApp(
        home: SessionFilePreview(
      access: newAccess,
      standalone: true,
      onOpenLink: (_) {},
      initialSource: restored.source,
      initialScrollOffset: restored.scrollOffset,
    )));
    await tester.pumpAndSettle();
    expect(
        DefaultTabController.of(tester.element(find.text('Source'))).index, 1);
    expect(tester.state<ScrollableState>(vertical.first).position.pixels, 160);
    expect(find.byKey(const Key('file-preview-new-window')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets('Markdown refresh follows agent events without polling',
      (tester) async {
    String document(String revision) => '# Version $revision\n\n'
        '${List.generate(60, (index) => 'Paragraph $index').join('\n\n')}';
    final access = _WidgetAccess(File('/project/docs/notes.md'), document('A'),
        rootPath: '/project');
    addTearDown(access.client.dispose);
    void reportDiff(String path, {String project = 'project'}) {
      access.client.reportAgentFileUpdate({
        'event_type': 'artifact.updated',
        'entity_id': 'changed-files',
        'session_id': 'task-session',
        'payload': {
          'session': {'project_id': project},
          'turn': {
            'artifacts': [
              {
                'id': 'changed-files',
                'kind': 'turn_cumulative_diff',
                'payload': {
                  'files': [path]
                },
              },
            ],
          },
        },
      });
    }

    Widget app({bool active = true}) => MaterialApp(
          home: SessionFilePreview(
            access: access,
            active: active,
            onOpenLink: (_) {},
            sourceBuilder: (_, text) => SelectableText(text),
          ),
        );
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Version A'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(access.checks, 1);
    expect(access.reads, 1);

    final scroll = tester
        .widget<SingleChildScrollView>(
            find.byKey(const PageStorageKey('markdown-document-scroll')))
        .controller!;
    scroll.jumpTo(250);
    await tester.pumpAndSettle();
    access.source = document('B');
    reportDiff('notes.md');
    reportDiff('docs/notes.md', project: 'other-project');
    await tester.pumpAndSettle();
    expect(access.checks, 1);
    reportDiff('./docs/notes.md');
    await tester.pumpAndSettle();
    expect(find.text('Version B'), findsOneWidget);
    expect(scroll.offset, 250);

    await tester.tap(find.text('Source'));
    await tester.pumpAndSettle();
    final refresh = find.byKey(const Key('file-preview-refresh'));
    access.source = document('C');
    access.failRead = true;
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    expect(find.text(document('B')), findsOneWidget);
    expect(find.textContaining('Could not refresh preview'), findsOneWidget);
    access.failRead = false;
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    expect(find.text(document('C')), findsOneWidget);
    expect(find.textContaining('Could not refresh preview'), findsNothing);

    await tester.pumpWidget(app(active: false));
    final checksBeforeHide = access.checks;
    access.source = document('D');
    access.revision++;
    access.client.reportAgentFileUpdate({
      'event_type': 'turn.status_changed',
      'session_id': 'task-session',
      'payload': {
        'session': {'project_id': 'project'},
        'turn': {'status': 'completed'},
      },
    });
    await tester.pumpAndSettle();
    expect(access.checks, checksBeforeHide);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text(document('D')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Markdown source can be edited and saved', (tester) async {
    final access = _WidgetAccess(File('/project/notes.md'), '# Original');
    addTearDown(access.client.dispose);
    await tester.pumpWidget(MaterialApp(
      home: SessionFilePreview(access: access, onOpenLink: (_) {}),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Source'));
    await tester.pumpAndSettle();

    final editor = find.byKey(const Key('markdown-file-preview-editor'));
    await tester.enterText(editor, '# Updated');
    await tester.pump();
    final save = find.byKey(const Key('file-preview-save'));
    expect(tester.widget<IconButton>(save).onPressed, isNotNull);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(access.written, '# Updated');
    expect(tester.widget<IconButton>(save).onPressed, isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Markdown links to the same file scroll within the preview',
      (tester) async {
    final paragraphs =
        List.generate(24, (index) => 'Paragraph $index').join('\n\n');
    final access = _WidgetAccess(File('/project/docs/Release notes.md'), '''
# Contents

[Jump to settings](#${Uri.encodeComponent('界面-与-设置')})

[Jump to second overview](./drafts/../Release%20notes.md#overview-1)

[Missing section](#missing)

[Open the guide](./guide.md#details)

| Section |
| --- |
| [Jump from table](./Release%20notes.md#final-check) |

$paragraphs

## **界面** 与 `设置`

$paragraphs

## Overview

$paragraphs

## Overview

This is the second overview.

$paragraphs

Final check
-----------

[Return to top](file:///project/docs/Release%20notes.md)

$paragraphs
''');
    addTearDown(access.client.dispose);
    final opened = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: SessionFilePreview(access: access, onOpenLink: opened.add),
    ));
    await tester.pumpAndSettle();
    final scroll = tester
        .widget<SingleChildScrollView>(
            find.byKey(const PageStorageKey('markdown-document-scroll')))
        .controller!;
    Future<void> tapLink(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tapLink('Jump to settings');
    expect(scroll.offset, greaterThan(500));
    expect(find.text('界面 与 设置').hitTestable(), findsOneWidget);
    expect(opened, isEmpty);

    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    await tapLink('Jump to second overview');
    expect(find.text('Overview').first.hitTestable(), findsNothing);
    expect(find.text('Overview').last.hitTestable(), findsOneWidget);
    expect(find.text('This is the second overview.').hitTestable(),
        findsOneWidget);

    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    await tapLink('Missing section');
    expect(scroll.offset, 0);
    expect(opened, isEmpty);
    await tapLink('Jump from table');
    expect(find.text('Final check').hitTestable(), findsOneWidget);
    await tapLink('Return to top');
    expect(scroll.offset, 0);
    expect(opened, isEmpty);
    expect(access.reads, 1);

    await tapLink('Open the guide');
    expect(opened, ['./guide.md#details']);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final brightness in Brightness.values) {
    testWidgets('Markdown preview links have readable contrast in $brightness',
        (tester) async {
      final theme = brightness == Brightness.light
          ? AppTheme.lightTheme
          : AppTheme.darkTheme;
      final access = _WidgetAccess(File('/notes.md'), '''
[Document link](./guide.md)

| File |
| --- |
| [Table link](./guide.md) |
''');
      addTearDown(access.client.dispose);
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: SessionFilePreview(access: access, onOpenLink: (_) {}),
      ));
      await tester.pumpAndSettle();

      for (final label in ['Document link', 'Table link']) {
        final text = tester.widget<SelectableText>(find.ancestor(
          of: find.text(label),
          matching: find.byType(SelectableText),
        ));
        TextStyle? style;
        text.textSpan!.visitChildren((span) {
          if (span is TextSpan && span.text == label) {
            style = span.style;
            return false;
          }
          return true;
        });
        expect(style?.decoration, TextDecoration.underline, reason: label);
        final foreground = style!.color!.computeLuminance() + 0.05;
        final background = theme.colorScheme.surface.computeLuminance() + 0.05;
        final contrast = foreground > background
            ? foreground / background
            : background / foreground;
        expect(contrast, greaterThanOrEqualTo(4.5), reason: label);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
}

class _WebPlatform extends WebViewPlatform {
  late _Controller controller;
  @override
  PlatformWebViewController createPlatformWebViewController(
          PlatformWebViewControllerCreationParams params) =>
      controller = _Controller(params);
  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
          PlatformNavigationDelegateCreationParams params) =>
      _Delegate(params);
  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
          PlatformWebViewWidgetCreationParams params) =>
      _View(params);
}

class _Controller extends PlatformWebViewController {
  _Controller(super.params) : super.implementation();
  Uri? url;
  int reloads = 0;
  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}
  @override
  Future<void> setPlatformNavigationDelegate(
      PlatformNavigationDelegate delegate) async {}
  @override
  Future<void> loadRequest(LoadRequestParams params) async {
    url = params.uri;
  }

  @override
  Future<void> reload() async => reloads++;
}

class _Delegate extends PlatformNavigationDelegate {
  _Delegate(super.params) : super.implementation();
  @override
  Future<void> setOnNavigationRequest(
      NavigationRequestCallback callback) async {}
  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback callback) async {}
}

class _View extends PlatformWebViewWidget {
  _View(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const Text('Native WebView');
}

class _RealHttp extends HttpOverrides {}

class _WidgetAccess extends SessionFileAccess {
  _WidgetAccess(File file, this.source, {super.rootPath})
      : super(
          file: file,
          client: BridgeClient(),
          sessionId: 'chat',
          projectId: 'project',
        );
  String source;
  int revision = 0;
  int checks = 0;
  int reads = 0;
  bool failRead = false;
  String? written;
  @override
  Future<Map<String, dynamic>> info() async {
    checks++;
    return {
      'name': file.uri.pathSegments.last,
      'path': file.path,
      'size': isPreviewTextFile(file.path) ? source.length : 4,
      'modified': revision.toString(),
    };
  }

  @override
  Future<String> text() async {
    reads++;
    if (failRead) throw const FileSystemException('File is being written');
    return source;
  }

  @override
  Future<void> writeText(String value) async {
    written = value;
    source = value;
  }

  @override
  Future<Uri> htmlUrl() async =>
      Uri.parse('http://127.0.0.1:1234/preview/index.html');
}
