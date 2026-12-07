import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import '../services/session_file_access.dart';

class PlatformOpenPencilPreview extends StatefulWidget {
  const PlatformOpenPencilPreview({
    super.key,
    required this.access,
    required this.revision,
  });

  final SessionFileAccess access;
  final int revision;

  @override
  State<PlatformOpenPencilPreview> createState() =>
      _PlatformOpenPencilPreviewState();
}

class _PlatformOpenPencilPreviewState extends State<PlatformOpenPencilPreview> {
  late final JSFunction _messageListener = _onMessage.toJS;
  web.HTMLIFrameElement? _frame;
  Timer? _readyTimeout;
  bool _ready = false;
  bool _loading = true;
  String? _error;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    web.window.addEventListener('message', _messageListener);
  }

  @override
  void didUpdateWidget(covariant PlatformOpenPencilPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_ready &&
        (widget.revision != oldWidget.revision ||
            widget.access != oldWidget.access)) {
      unawaited(_loadDocument());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final brightness = Theme.of(context).brightness;
    if (_ready) _sendTheme(brightness);
  }

  void _sendTheme(Brightness brightness) {
    _frame?.contentWindow?.postMessage(
      {
        'type': 'omni-openpencil-theme',
        'theme': brightness.name,
      }.jsify(),
      web.window.location.origin.toJS,
    );
  }

  void _onMessage(web.Event event) {
    final message = event as web.MessageEvent;
    final frame = _frame?.contentWindow;
    if (frame == null ||
        message.source != frame ||
        message.origin != web.window.location.origin) {
      return;
    }
    final data = message.data.dartify();
    if (!_ready && data is Map && data['type'] == 'omni-openpencil-ready') {
      _ready = true;
      _readyTimeout?.cancel();
      _sendTheme(Theme.of(context).brightness);
      unawaited(_loadDocument());
    }
  }

  Future<void> _loadDocument() async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // The ordinary source preview caps text files at 2 MiB. OpenPencil
      // documents can be larger because they include embedded design assets.
      final document = await utf8.decoder
          .bind(await widget.access.open())
          .timeout(const Duration(seconds: 20))
          .join();
      if (!mounted || generation != _loadGeneration) return;
      _frame?.contentWindow?.postMessage(
        {
          'type': 'omni-openpencil-document',
          'document': document,
        }.jsify(),
        web.window.location.origin.toJS,
      );
      setState(() => _loading = false);
    } catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loading = false;
        _error = '$error';
      });
    }
  }

  @override
  void dispose() {
    _readyTimeout?.cancel();
    web.window.removeEventListener('message', _messageListener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      HtmlElementView.fromTagName(
        tagName: 'iframe',
        onElementCreated: (element) {
          final frame = element as web.HTMLIFrameElement;
          _frame = frame;
          _ready = false;
          _readyTimeout?.cancel();
          _readyTimeout = Timer(const Duration(seconds: 15), () {
            if (!mounted || _ready) return;
            final chinese =
                Localizations.localeOf(context).languageCode == 'zh';
            setState(() {
              _loading = false;
              _error = chinese
                  ? '无法加载 OpenPencil 预览。'
                  : 'Could not load the OpenPencil preview.';
            });
          });
          frame
            ..title = 'OpenPencil'
            ..setAttribute('sandbox', 'allow-same-origin allow-scripts')
            ..referrerPolicy = 'no-referrer'
            ..style.border = '0'
            ..src = Uri.parse(web.document.baseURI)
                .resolve('assets/assets/openpencil_preview/index.html')
                .replace(queryParameters: {
                  'v': '3',
                  'theme': Theme.of(context).brightness.name,
                  'lang': Localizations.localeOf(context).languageCode,
                })
                .toString();
        },
      ),
      if (_loading) const Center(child: CircularProgressIndicator()),
      if (_error case final error?)
        ColoredBox(
          color: Theme.of(context).colorScheme.surface,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: SelectableText(error),
            ),
          ),
        ),
    ]);
  }
}
