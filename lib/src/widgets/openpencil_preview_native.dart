import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_all_linux/webview_all_linux.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_windows/webview_windows.dart' as windows;

import '../l10n/app_locale.dart';
import '../services/session_file_access.dart';

class PlatformOpenPencilPreview extends StatelessWidget {
  const PlatformOpenPencilPreview({
    super.key,
    required this.access,
    required this.revision,
  });

  final SessionFileAccess access;
  final int revision;

  @override
  Widget build(BuildContext context) => _NativeOpenPencilView(
        key: ObjectKey(access),
        access: access,
        revision: revision,
        brightness: Theme.of(context).brightness,
        language: Localizations.localeOf(context).languageCode,
      );
}

class _NativeOpenPencilView extends StatefulWidget {
  const _NativeOpenPencilView({
    super.key,
    required this.access,
    required this.revision,
    required this.brightness,
    required this.language,
  });

  final SessionFileAccess access;
  final int revision;
  final Brightness brightness;
  final String language;

  @override
  State<_NativeOpenPencilView> createState() => _NativeOpenPencilViewState();
}

class _NativeOpenPencilViewState extends State<_NativeOpenPencilView> {
  static const _assets = {
    'index.html': 'text/html; charset=utf-8',
    'preview.js': 'application/javascript; charset=utf-8',
    'document_worker.js': 'application/javascript; charset=utf-8',
    'preview.css': 'text/css; charset=utf-8',
    'viewer.js': 'application/javascript; charset=utf-8',
    'viewer.wasm': 'application/wasm',
    'canvaskit/canvaskit.js': 'application/javascript; charset=utf-8',
    'canvaskit/canvaskit.wasm': 'application/wasm',
  };

  static const _document = 'document.op';
  static const _contentPolicy = "default-src 'none'; "
      "script-src 'self' 'wasm-unsafe-eval'; "
      "style-src 'self' 'unsafe-inline'; connect-src 'self'; "
      "img-src 'self' data: blob:; font-src 'self' data: blob:; "
      "worker-src 'self' blob:; base-uri 'none'; form-action 'none'; "
      "frame-ancestors 'none'";

  final _token = _makeToken();
  HttpServer? _server;
  Uri? _page;
  WebViewController? _native;
  windows.WebviewController? _windows;
  StreamSubscription<String>? _windowsNavigation;
  StreamSubscription<windows.WebErrorStatus>? _windowsErrors;
  bool _busy = false;
  bool _ready = false;
  bool _failed = false;

  static String _makeToken() {
    final secure = Random.secure();
    return List.generate(
      24,
      (_) => secure.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant _NativeOpenPencilView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision != oldWidget.revision) {
      unawaited(_load());
    } else if (_ready && widget.brightness != oldWidget.brightness) {
      unawaited(_syncTheme());
    }
  }

  Future<void> _syncTheme() async {
    final script =
        "document.documentElement.style.colorScheme = '${widget.brightness.name}';";
    try {
      if (_windows case final controller?) {
        await controller.executeScript(script);
      } else {
        await _native?.runJavaScript(script);
      }
    } catch (_) {
      // The next navigation carries the theme if the page is being replaced.
    }
  }

  Future<void> _load() async {
    if (!mounted || _busy) return;
    _busy = true;
    if (_failed) setState(() => _failed = false);
    try {
      if (_page == null) await _initialize();
      while (mounted && _page != null) {
        final revision = widget.revision;
        final uri = _page!.replace(queryParameters: {
          'revision': '$revision',
          'theme': widget.brightness.name,
          'lang': widget.language,
        });
        if (_windows case final controller?) {
          await controller.loadUrl(uri.toString());
        } else if (_native case final controller?) {
          await controller.loadRequest(uri);
        }
        if (!mounted) return;
        if (revision != widget.revision) continue;
        if (!_ready) setState(() => _ready = true);
        break;
      }
    } catch (_) {
      if (!_ready) _release();
      _showFailure();
    } finally {
      _busy = false;
    }
  }

  Future<void> _initialize() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    if (!mounted) {
      await server.close(force: true);
      return;
    }
    _server = server;
    final page = Uri(
      scheme: 'http',
      host: server.address.address,
      port: server.port,
      path: '/$_token/index.html',
    );
    final access = widget.access;
    server.listen((request) => unawaited(_serve(request, access, page)));

    if (Platform.isWindows) {
      final controller = windows.WebviewController();
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      _windows = controller;
      await controller
          .setPopupWindowPolicy(windows.WebviewPopupWindowPolicy.deny);
      await controller.addScriptToExecuteOnDocumentCreated(r'''
        document.addEventListener('click', event => {
          if (event.target?.closest?.('a')) event.preventDefault();
        }, true);
        document.addEventListener('submit', event => event.preventDefault(), true);
        window.navigation?.addEventListener('navigate', event => {
          if (event.cancelable &&
              new URL(event.destination.url).origin !== window.location.origin) {
            event.preventDefault();
          }
        });
      ''');
      if (!mounted) return;
      // The Windows plugin reports URL changes rather than navigation decisions.
      _windowsNavigation = controller.url.listen((url) {
        if (url.isNotEmpty && url != 'about:blank' && !_isViewerPage(url)) {
          unawaited(_stopUnexpectedNavigation(controller));
        }
      });
      _windowsErrors = controller.onLoadError.listen((_) => _showFailure());
    } else {
      final controller = WebViewController();
      _native = controller;
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      if (!mounted) return;
      await controller.setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (request) => _isViewerPage(request.url)
            ? NavigationDecision.navigate
            : NavigationDecision.prevent,
        onWebResourceError: (error) {
          if (error.isForMainFrame == true) _showFailure();
        },
      ));
    }
    if (mounted) _page = page;
  }

  bool _isViewerPage(String url) {
    final page = _page;
    final uri = Uri.tryParse(url);
    return page != null &&
        uri != null &&
        uri.scheme == page.scheme &&
        uri.host == page.host &&
        uri.port == page.port &&
        uri.path == page.path &&
        uri.userInfo.isEmpty;
  }

  Future<void> _stopUnexpectedNavigation(
      windows.WebviewController controller) async {
    try {
      await controller.stop();
    } catch (_) {}
    _showFailure();
  }

  Future<void> _serve(
    HttpRequest request,
    SessionFileAccess access,
    Uri page,
  ) async {
    final response = request.response;
    var sending = false;
    try {
      final origin = request.headers.value('origin');
      final segments = request.uri.pathSegments;
      if ((request.method != 'GET' && request.method != 'HEAD') ||
          request.headers.value(HttpHeaders.hostHeader) != page.authority ||
          (origin != null && origin != page.origin) ||
          request.headers.value('sec-fetch-site') == 'cross-site' ||
          segments.length < 2 ||
          segments.first != _token ||
          segments.any((segment) =>
              segment == '.' ||
              segment == '..' ||
              segment.contains('/') ||
              segment.contains('\\'))) {
        response.statusCode = HttpStatus.forbidden;
        return;
      }
      final asset = segments.skip(1).join('/');
      final mime = asset == _document
          ? 'application/json; charset=utf-8'
          : _assets[asset];
      if (mime == null) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      response.headers
        ..set(HttpHeaders.contentTypeHeader, mime)
        ..set(HttpHeaders.cacheControlHeader, 'no-store')
        ..set('content-security-policy', _contentPolicy)
        ..set('cross-origin-resource-policy', 'same-origin')
        ..set('referrer-policy', 'no-referrer')
        ..set('x-content-type-options', 'nosniff');
      if (request.method == 'HEAD') return;

      if (asset == _document) {
        final stream = await access.open();
        sending = true;
        await response.addStream(stream);
      } else {
        final content =
            await rootBundle.load('assets/openpencil_preview/$asset');
        response.contentLength = content.lengthInBytes;
        response.add(
          content.buffer
              .asUint8List(content.offsetInBytes, content.lengthInBytes),
        );
      }
    } catch (_) {
      if (!sending) response.statusCode = HttpStatus.notFound;
    } finally {
      try {
        await response.close();
      } catch (_) {
        // The viewer can close while the file is being streamed.
      }
    }
  }

  void _showFailure() {
    if (mounted && !_failed) setState(() => _failed = true);
  }

  void _release() {
    unawaited(_server?.close(force: true));
    unawaited(_windowsNavigation?.cancel());
    unawaited(_windowsErrors?.cancel());
    unawaited(_windows?.dispose());
    if (_native?.platform case final LinuxWebViewController platform) {
      unawaited(
        WidgetsBinding.instance.endOfFrame.then((_) => platform.dispose()),
      );
    }
    _server = null;
    _page = null;
    _native = null;
    _windows = null;
    _windowsNavigation = null;
    _windowsErrors = null;
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      final chinese = Localizations.localeOf(context).languageCode == 'zh';
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(chinese
                ? '无法预览 OpenPencil 文件'
                : 'Could not preview the OpenPencil file'),
            TextButton(onPressed: _load, child: Text(context.l10n.retry)),
          ],
        ),
      );
    }
    if (!_ready) return const Center(child: CircularProgressIndicator());
    if (_windows case final controller?) {
      return windows.Webview(
        controller,
        permissionRequested: (url, kind, initiated) async =>
            windows.WebviewPermissionDecision.deny,
      );
    }
    return WebViewWidget(controller: _native!);
  }
}
