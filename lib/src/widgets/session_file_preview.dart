import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_all_linux/webview_all_linux.dart';
import 'package:webview_windows/webview_windows.dart' as windows;
import 'app_snack_bar.dart';
import '../services/agent_file_updates.dart';
import '../services/session_file_access.dart';
import '../services/desktop_window_service.dart';
import '../services/session_preview_destination.dart';
import 'workspace_assistant_style.dart';
import 'session_html_document_stub.dart'
    if (dart.library.html) 'session_html_document_web.dart';
import '../theme/app_colors.dart';
import 'message_markdown.dart';
import 'plugin_file_previews.dart';
import 'session_markdown_table.dart';

class SessionFilePreview extends StatefulWidget {
  const SessionFilePreview(
      {super.key,
      required this.access,
      required this.onOpenLink,
      this.initialFragment = '',
      this.initialSource = false,
      this.initialScrollOffset = 0,
      this.standalone = false,
      this.openWindow,
      this.sourceBuilder,
      this.onClose,
      this.onBack,
      this.onToggleFullscreen,
      this.onMovePanel,
      this.active = true,
      this.panelOnLeft = false,
      this.fullscreen = true});
  final SessionFileAccess access;
  final void Function(String) onOpenLink;
  final String initialFragment;
  final bool initialSource, standalone;
  final double initialScrollOffset;
  final Future<void> Function(Uri location)? openWindow;
  final Widget Function(BuildContext, String)? sourceBuilder;
  final VoidCallback? onClose, onBack, onToggleFullscreen, onMovePanel;
  final bool active, fullscreen, panelOnLeft;
  @override
  State<SessionFilePreview> createState() => _SessionFilePreviewState();
}

class _SessionFilePreviewState extends State<SessionFilePreview>
    with WidgetsBindingObserver {
  static const _readTimeout = Duration(seconds: 15);

  final _pageStorage = PageStorageBucket();
  late final _sourceScroll = ScrollController(
      initialScrollOffset: widget.initialSource ||
              !(isMarkdownFile(widget.access.path) ||
                  isHtmlFile(widget.access.path))
          ? widget.initialScrollOffset
          : 0);
  late final _renderedScroll = ScrollController(
      initialScrollOffset:
          widget.initialSource ? 0 : widget.initialScrollOffset);
  final _htmlPreview = GlobalKey<_SessionHtmlPreviewState>();
  late final _pluginFormats = PluginFilePreview.forPath(widget.access.path);
  PluginFilePreview? _pluginFormat;
  double Function()? _webHtmlScroll;
  late String _initialFragment = widget.initialFragment;
  Map<String, dynamic>? _info;
  Future<String>? _text;
  bool _textFailed = false;
  late final StreamSubscription<AgentFileUpdate> _fileUpdates;
  late final int _connectionRevision;
  final _pendingReads = <VoidCallback>{};
  bool _routeVisible = true;
  bool _appVisible = true;
  bool _checking = false;
  bool? _pendingUpdate;
  bool _manualRefresh = false;
  bool _manualRefreshQueued = false;
  int _renderRevision = 0;
  Object? _loadError;
  String? _refreshError;
  bool _saving = false;
  String? _saveError;
  TextEditingController? _sourceEditor;
  String? _sourceOriginal;
  bool _sourceDirty = false;
  String t(String en, String zh) =>
      Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

  bool get _canAutoRefresh => widget.active && _routeVisible && _appVisible;

  String _takeInitialFragment() {
    final fragment = _initialFragment;
    _initialFragment = '';
    return fragment;
  }

  @override
  void initState() {
    super.initState();
    final client = widget.access.client;
    _connectionRevision = client.connectionRevision;
    _fileUpdates = client.agentFileUpdates.listen(_handleFileUpdate);
    if (_pluginFormats.isNotEmpty) {
      client.omniPluginsRevision.addListener(_handlePluginOptions);
    }
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    didChangeAppLifecycleState(
        binding.lifecycleState ?? AppLifecycleState.resumed);
    unawaited(_refresh());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeVisible = ModalRoute.isCurrentOf(context) ?? true;
    _refreshWhenVisible();
  }

  @override
  void didUpdateWidget(covariant SessionFilePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _refreshWhenVisible();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appVisible = state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    _refreshWhenVisible();
  }

  void _handleFileUpdate(AgentFileUpdate update) {
    if (_connectionRevision != widget.access.client.connectionRevision ||
        !widget.access.isAffectedBy(update)) {
      return;
    }
    _pendingUpdate = _pendingUpdate == true || update.paths != null;
    _refreshWhenVisible();
  }

  void _handlePluginOptions() {
    _pendingUpdate = true;
    _refreshWhenVisible();
  }

  void _refreshWhenVisible() {
    if (_checking || !_canAutoRefresh) return;
    if (_pendingUpdate case final force?) {
      _pendingUpdate = null;
      if (_connectionRevision == widget.access.client.connectionRevision) {
        unawaited(_refresh(force: force));
      }
    }
  }

  bool _canReadText(Map<String, dynamic> info) =>
      isPreviewTextFile(widget.access.path) &&
      (info['size'] as num? ?? 0) <= 2 * 1024 * 1024;

  Future<T> _readWithTimeout<T>(Future<T> read) async {
    final limit = Completer<T>();
    final timer = Timer(_readTimeout, () {
      limit.completeError(TimeoutException('File preview read timed out'));
    });
    void cancel() {
      timer.cancel();
      if (!limit.isCompleted) limit.completeError(StateError('Preview closed'));
    }

    _pendingReads.add(cancel);
    try {
      return await Future.any([read, limit.future]);
    } finally {
      timer.cancel();
      _pendingReads.remove(cancel);
    }
  }

  Future<String> _readText() async {
    try {
      return await _readWithTimeout(widget.access.text());
    } catch (_) {
      _textFailed = true;
      rethrow;
    }
  }

  Future<PluginFilePreview?> _findPluginFormat() async {
    if (_pluginFormats.isEmpty) return null;
    try {
      final plugins =
          await _readWithTimeout(widget.access.client.getOmniPlugins());
      final extension = sessionFileExtension(widget.access.path);
      for (final registration in _pluginFormats) {
        if (plugins.any((plugin) =>
            plugin.id == registration.pluginId &&
            plugin.supportsFilePreview(extension))) {
          return registration;
        }
      }
      return null;
    } catch (_) {
      return _pluginFormat;
    }
  }

  Future<void> _refresh({bool manual = false, bool force = false}) async {
    if (_checking) {
      if (manual) _manualRefreshQueued = true;
      return;
    }
    _checking = true;
    if (manual) {
      setState(() {
        _manualRefresh = true;
        _refreshError = null;
      });
    }
    try {
      final info = await _readWithTimeout(widget.access.info());
      if (!mounted) return;
      final pluginFormat = await _findPluginFormat();
      if (!mounted) return;
      final previous = _info;
      final changed = previous?['modified'] != info['modified'] ||
          previous?['size'] != info['size'] ||
          previous?['name'] != info['name'] ||
          previous?['content_type'] != info['content_type'];
      final html = isHtmlFile(widget.access.path);
      final retryText = !html && _textFailed && _canReadText(info);
      if (!manual &&
          !force &&
          previous != null &&
          !changed &&
          !retryText &&
          pluginFormat == _pluginFormat) {
        return;
      }

      final readText = !html && _text != null && _canReadText(info);
      final text =
          readText ? await _readWithTimeout(widget.access.text()) : null;
      if (!mounted) return;
      setState(() {
        _info = info;
        _loadError = null;
        _refreshError = null;
        _text = text == null ? null : Future.value(text);
        _textFailed = false;
        _pluginFormat = pluginFormat;
        if ((html || pluginFormat != null) && previous != null) {
          _renderRevision++;
        }
      });
    } catch (error) {
      if (!mounted) return;
      if (_info == null || manual) {
        setState(() {
          if (_info == null) {
            _loadError = error;
          } else {
            _refreshError =
                '${t('Could not refresh preview', '无法刷新预览')}\n$error';
          }
        });
      }
    } finally {
      _checking = false;
      if (mounted) {
        if (manual) setState(() => _manualRefresh = false);
        if (_manualRefreshQueued) {
          _manualRefreshQueued = false;
          unawaited(_refresh(manual: true));
        } else {
          _refreshWhenVisible();
        }
      }
    }
  }

  @override
  void dispose() {
    unawaited(_fileUpdates.cancel());
    if (_pluginFormats.isNotEmpty) {
      widget.access.client.omniPluginsRevision
          .removeListener(_handlePluginOptions);
    }
    _sourceScroll.dispose();
    _renderedScroll.dispose();
    _sourceEditor?.dispose();
    for (final cancel in _pendingReads) {
      cancel();
    }
    WidgetsBinding.instance.removeObserver(this);
    unawaited(widget.access.close());
    super.dispose();
  }

  Future<void> _download(String name) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final target = await saveSessionFile(name, sessionFileMime(name),
          write: widget.access.saveTo,
          read: () async => Uint8List.fromList(
                await (await widget.access.open())
                    .expand((chunk) => chunk)
                    .toList(),
              ));
      if (mounted && target != null) {
        ScaffoldMessenger.of(context).showSnackBar(
            AppSnackBar(content: Text('${t('Saved to', '已保存到')} $target')));
      }
    } catch (error) {
      if (mounted) setState(() => _saveError = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _prepareSourceEditor(String source) {
    final editor = _sourceEditor;
    if (editor == null) {
      final editor = TextEditingController(text: source)
        ..addListener(_handleSourceControllerChanged);
      _sourceEditor = editor;
      _sourceOriginal = source;
      return;
    }
    if (!_sourceDirty && editor.text != source) {
      _sourceOriginal = source;
      editor.value = TextEditingValue(
        text: source,
        selection: TextSelection.collapsed(offset: source.length),
      );
    }
  }

  void _handleSourceControllerChanged() {
    final dirty = _sourceEditor?.text != _sourceOriginal;
    if (_sourceDirty == dirty) return;
    setState(() => _sourceDirty = dirty);
  }

  Future<void> _saveSource() async {
    final editor = _sourceEditor;
    if (_saving || editor == null || !_sourceDirty) return;
    final source = editor.text;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await widget.access.writeText(source);
      if (!mounted) return;
      setState(() {
        _sourceOriginal = source;
        _sourceDirty = false;
        _text = Future.value(source);
      });
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(AppSnackBar(content: Text(t('Saved', '已保存'))));
    } catch (error) {
      if (mounted) setState(() => _saveError = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _source() => FutureBuilder<String>(
      future: _text ??= _readText(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
              child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: SelectableText('${snapshot.error}')));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final source = snapshot.data!;
        if (isMarkdownFile(widget.access.path)) {
          _prepareSourceEditor(source);
          final editor = _sourceEditor!;
          return SingleChildScrollView(
            controller: _sourceScroll,
            padding: const EdgeInsets.all(16),
            child: KeyedSubtree(
              key: const ValueKey('markdown-file-preview-content'),
              child: TextField(
                key: const ValueKey('markdown-file-preview-editor'),
                controller: editor,
                maxLines: null,
                minLines: 24,
                textAlignVertical: TextAlignVertical.top,
                style: const TextStyle(fontFamily: 'monospace', height: 1.5),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
            ),
          );
        }
        return SingleChildScrollView(
            controller: _sourceScroll,
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: widget.sourceBuilder?.call(context, snapshot.data!) ??
                    SelectableText.rich(
                      MessageCodeSyntaxHighlighter(Theme.of(context))
                          .format(source),
                      key: const ValueKey('markdown-file-preview-content'),
                    )));
      });

  Widget _details(Map<String, dynamic> info) => SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Icon(Icons.insert_drive_file_outlined, size: 56),
        const SizedBox(height: 20),
        Text(t('File information', '文件信息'),
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        Text(t(
            'Preview is unavailable for this file. You can download it to your device.',
            '此文件暂不支持预览，可下载到设备后打开。')),
        const SizedBox(height: 20),
        for (final entry in {
          t('Name', '名称'): info['name'],
          t('Type', '类型'):
              info['content_type'] ?? sessionFileMime(widget.access.path),
          t('Size', '大小'): '${info['size']} bytes',
          t('Modified', '修改时间'): info['modified'],
          t('Path', '路径'): info['path'],
        }.entries)
          Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SelectableText('${entry.key}: ${entry.value ?? '—'}')),
      ]));

  bool get _canOpenWindow =>
      !widget.standalone &&
      widget.access.sessionId != null &&
      widget.access.projectId != null &&
      supportsDesktopWindows;

  Future<void> _openWindow(bool source) async {
    final access = widget.access;
    final scroll = source ? _sourceScroll : _renderedScroll;
    try {
      var offset = scroll.hasClients ? scroll.offset : 0.0;
      if (!source && isHtmlFile(access.path)) {
        if (kIsWeb) {
          offset = _webHtmlScroll?.call() ?? 0;
        } else {
          try {
            offset = await _htmlPreview.currentState?.scrollOffset() ?? 0;
          } catch (_) {
            // Some WebView implementations do not expose their scroll offset.
          }
        }
      }
      final location = SessionPreviewDestination.forFile(
        access,
        source: source,
        scrollOffset: offset,
        fragment: _initialFragment,
      ).toUri();
      await (widget.openWindow?.call(location) ??
          openDesktopWindow(location: location));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(AppSnackBar(
            isError: true,
            content: Text(t('Could not open the preview window', '无法打开预览窗口'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final paper = AppColors.boardFor(brightness);
    final accent = WorkspaceAssistantStyle.accent(brightness);
    final muted = AppColors.mutedSoftFor(brightness);
    final outline = AppColors.outlineFor(brightness);
    final info = _info;
    final path = widget.access.path;
    final name =
        info?['name'] as String? ?? widget.access.displayPath.split('/').last;
    final html = isHtmlFile(path);
    final markdown = isMarkdownFile(path);
    final text = info != null && _canReadText(info);
    final pluginFormat = _pluginFormat;
    final hasSource = text || html;
    final rendered = html || (text && markdown) || pluginFormat != null;
    final tabsVisible = rendered && hasSource;
    final style = IconButton.styleFrom(
        foregroundColor: muted,
        minimumSize: const Size.square(44),
        iconSize: 19,
        backgroundColor: Colors.transparent,
        side: BorderSide.none);
    final close = IconButton(
        style: style,
        tooltip: t('Close', '关闭'),
        onPressed: widget.onClose ?? () => Navigator.pop(context),
        icon: const Icon(Icons.close_rounded));
    final toolbar = <Widget>[
      IconButton(
          style: style,
          key: const Key('file-preview-refresh'),
          tooltip: _manualRefresh
              ? t('Refreshing…', '正在刷新…')
              : t('Refresh preview', '刷新预览'),
          onPressed:
              _manualRefresh ? null : () => unawaited(_refresh(manual: true)),
          icon: _manualRefresh
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.refresh_rounded)),
      if (hasSource || pluginFormat != null || isPreviewTextFile(path))
        IconButton(
            style: style,
            key: const ValueKey('file-preview-download'),
            tooltip: _saving ? t('Downloading…', '下载中…') : t('Download', '下载'),
            onPressed: info != null && !_saving ? () => _download(name) : null,
            icon: _saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.download_outlined)),
      if (widget.onMovePanel case final move?)
        IconButton(
            style: style,
            key: const Key('file-preview-move-panel'),
            tooltip: widget.panelOnLeft
                ? t('Move preview to the right', '将预览移到右侧')
                : t('Move preview to the left', '将预览移到左侧'),
            onPressed: move,
            icon: Icon(widget.panelOnLeft
                ? Icons.keyboard_double_arrow_right_rounded
                : Icons.keyboard_double_arrow_left_rounded)),
      if (widget.onToggleFullscreen case final toggle?)
        IconButton(
            style: style,
            key: const Key('file-preview-toggle-fullscreen'),
            tooltip: widget.fullscreen
                ? t('Restore side panel', '还原侧栏')
                : t('Fullscreen', '全屏'),
            onPressed: toggle,
            icon: Icon(widget.fullscreen
                ? Icons.fullscreen_exit_rounded
                : Icons.fullscreen_rounded)),
    ];
    final content = Material(
        color: paper,
        child: SafeArea(
          child: DefaultTabController(
            key: ValueKey(tabsVisible),
            length: tabsVisible ? 2 : 1,
            initialIndex: tabsVisible && widget.initialSource ? 1 : 0,
            child: Builder(builder: (context) {
              final tabs = DefaultTabController.of(context);
              void openWindow() =>
                  unawaited(_openWindow(!rendered || tabs.index == 1));
              Widget saveButton() => IconButton(
                  style: style,
                  key: const Key('file-preview-save'),
                  tooltip: _saving ? t('Saving…', '正在保存…') : t('Save', '保存'),
                  onPressed: _sourceDirty && !_saving ? _saveSource : null,
                  icon: _saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.save_outlined));
              final windowLabel = t('Open in new window', '在新窗口打开');
              return Column(children: [
                Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 6),
                    child: LayoutBuilder(
                        builder: (context, space) => Row(children: [
                              if (widget.onBack case final back?)
                                IconButton(
                                    style: style,
                                    key: const Key('file-preview-back'),
                                    tooltip: t('Previous file', '上一个文件'),
                                    onPressed: back,
                                    icon: const Icon(Icons.arrow_back_rounded))
                              else
                                Container(
                                    padding: const EdgeInsets.all(9),
                                    decoration: BoxDecoration(
                                        color: WorkspaceAssistantStyle.tint(
                                            brightness),
                                        borderRadius: BorderRadius.circular(9)),
                                    child: Icon(
                                        html
                                            ? Icons.code_rounded
                                            : Icons.description_outlined,
                                        size: 19,
                                        color: accent)),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text(name,
                                        key: const ValueKey(
                                            'markdown-file-preview-title'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleMedium),
                                    const SizedBox(height: 2),
                                    Tooltip(
                                        message: widget.access.displayPath,
                                        child: Text(widget.access.displayPath,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                    color: muted,
                                                    fontFamily: 'monospace'))),
                                  ])),
                              if (_canOpenWindow)
                                if (space.maxWidth >= 420)
                                  OutlinedButton.icon(
                                      key: const Key('file-preview-new-window'),
                                      onPressed: openWindow,
                                      style: OutlinedButton.styleFrom(
                                          foregroundColor: accent,
                                          side: BorderSide(color: outline)),
                                      icon: const Icon(
                                          Icons.open_in_new_rounded,
                                          size: 16),
                                      label: Text(windowLabel))
                                else
                                  IconButton(
                                      style: style,
                                      key: const Key('file-preview-new-window'),
                                      tooltip: windowLabel,
                                      onPressed: openWindow,
                                      icon: Icon(Icons.open_in_new_rounded,
                                          color: accent)),
                              if (!widget.standalone) close,
                            ]))),
                Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 12, 6),
                    child: Row(children: [
                      if (tabsVisible)
                        Flexible(
                            child: DecoratedBox(
                                decoration: BoxDecoration(
                                    color: AppColors.surfaceFor(brightness),
                                    borderRadius: BorderRadius.circular(9)),
                                child: TabBar(
                                    isScrollable: true,
                                    tabAlignment: TabAlignment.start,
                                    dividerColor: Colors.transparent,
                                    indicatorSize: TabBarIndicatorSize.tab,
                                    indicator: BoxDecoration(
                                        color: paper,
                                        borderRadius: BorderRadius.circular(7)),
                                    indicatorPadding: const EdgeInsets.all(3),
                                    automaticIndicatorColorAdjustment: false,
                                    labelColor: accent,
                                    unselectedLabelColor: muted,
                                    labelPadding: const EdgeInsets.symmetric(
                                        horizontal: 14),
                                    tabs: [
                                      Tab(height: 38, text: t('Preview', '预览')),
                                      Tab(height: 38, text: t('Source', '原文'))
                                    ]))),
                      const Spacer(),
                      ...toolbar,
                      if (markdown)
                        AnimatedBuilder(
                            animation: tabs,
                            builder: (context, _) => tabs.index == 1
                                ? saveButton()
                                : const SizedBox.shrink()),
                    ])),
                const Divider(height: 1),
                Expanded(
                    child: _loadError != null
                        ? Center(child: SelectableText('$_loadError'))
                        : info == null
                            ? const Center(child: CircularProgressIndicator())
                            : TabBarView(children: [
                                if (pluginFormat != null)
                                  pluginFormat.build(
                                      widget.access, _renderRevision)
                                else if (html)
                                  if (kIsWeb)
                                    FutureBuilder<String>(
                                        future: _text ??= _readText(),
                                        builder: (context, snapshot) => snapshot
                                                .hasError
                                            ? Center(
                                                child: SelectableText(
                                                    '${snapshot.error}'))
                                            : snapshot.hasData
                                                ? KeyedSubtree(
                                                    key:
                                                        ValueKey(snapshot.data),
                                                    child: sessionHtmlDocument(
                                                      snapshot.data!,
                                                      initialOffset: widget
                                                              .initialSource
                                                          ? 0
                                                          : widget
                                                              .initialScrollOffset,
                                                      onScrollReader: (read) =>
                                                          _webHtmlScroll = read,
                                                    ))
                                                : const Center(
                                                    child:
                                                        CircularProgressIndicator()))
                                  else
                                    SessionHtmlPreview(
                                        key: _htmlPreview,
                                        access: widget.access,
                                        onOpenLink: widget.onOpenLink,
                                        revision: _renderRevision,
                                        initialScrollOffset:
                                            widget.initialSource
                                                ? 0
                                                : widget.initialScrollOffset),
                                if (pluginFormat == null && text && markdown)
                                  FutureBuilder<String>(
                                      future: _text ??= _readText(),
                                      builder: (context, data) => data.hasError
                                          ? Center(child: Text('${data.error}'))
                                          : !data.hasData
                                              ? const Center(
                                                  child:
                                                      CircularProgressIndicator())
                                              : _MarkdownDocument(
                                                  data: data.data!,
                                                  document:
                                                      widget.access.documentUri,
                                                  scroll: _renderedScroll,
                                                  onOpenLink: widget.onOpenLink,
                                                  takeInitialFragment:
                                                      _initialFragment.isEmpty
                                                          ? null
                                                          : _takeInitialFragment)),
                                if (hasSource)
                                  _source()
                                else if (pluginFormat == null)
                                  _details(info),
                              ])),
                if (info != null && !hasSource && pluginFormat == null)
                  Padding(
                      padding: const EdgeInsets.all(16),
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: FilledButton.icon(
                            key: const ValueKey('file-preview-download'),
                            onPressed: _saving ? null : () => _download(name),
                            icon: const Icon(Icons.download_outlined),
                            label: Text(_saving
                                ? t('Downloading…', '下载中…')
                                : t('Download', '下载'))),
                      )),
                for (final error in [_refreshError, _saveError].nonNulls)
                  Padding(
                      padding: const EdgeInsets.all(12),
                      child: SelectableText(error,
                          style: TextStyle(color: theme.colorScheme.error))),
              ]);
            }),
          ),
        ));
    final page = PageStorage(bucket: _pageStorage, child: content);
    return widget.onClose == null && !widget.standalone
        ? Dialog.fullscreen(child: page)
        : page;
  }
}

class _MarkdownDocument extends StatefulWidget {
  const _MarkdownDocument(
      {required this.data,
      required this.document,
      required this.scroll,
      required this.onOpenLink,
      this.takeInitialFragment});

  final String data;
  final Uri document;
  final ScrollController scroll;
  final void Function(String) onOpenLink;
  final String Function()? takeInitialFragment;

  @override
  State<_MarkdownDocument> createState() => _MarkdownDocumentState();
}

class _MarkdownDocumentState extends State<_MarkdownDocument> {
  ScrollController get _scroll => widget.scroll;

  @override
  void initState() {
    super.initState();
    if (widget.takeInitialFragment case final take?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final fragment = take();
        if (fragment.isNotEmpty) _scrollToFragment(fragment, Duration.zero);
      });
    }
  }

  void _openLink(String href) {
    final uri = Uri.tryParse(href);
    final source = widget.document.normalizePath();
    final target = uri == null ? null : source.resolveUri(uri).normalizePath();
    if (target == null ||
        target.scheme != source.scheme ||
        target.authority != source.authority ||
        target.path != source.path) {
      widget.onOpenLink(href);
      return;
    }
    _scrollToFragment(
        target.fragment,
        MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220));
  }

  void _scrollToFragment(String encodedFragment, Duration duration) {
    if (!_scroll.hasClients) return;
    final String fragment;
    try {
      fragment = Uri.decodeComponent(encodedFragment);
    } on FormatException {
      return;
    }
    final anchor = fragment.isEmpty ? null : _findAnchor(fragment);
    if (anchor != null) {
      unawaited(_scroll.position.ensureVisible(anchor,
          alignment: .08, duration: duration, curve: Curves.easeOutCubic));
    } else if (fragment.isEmpty || fragment.toLowerCase() == 'top') {
      final start = _scroll.position.minScrollExtent;
      if (duration == Duration.zero) {
        _scroll.jumpTo(start);
      } else {
        unawaited(_scroll.animateTo(start,
            duration: duration, curve: Curves.easeOutCubic));
      }
    }
  }

  RenderObject? _findAnchor(String fragment) {
    final used = <String>{};
    final nextSuffix = <String, int>{};
    RenderObject? anchor;

    void visit(Element element) {
      if (anchor != null) return;
      if (element.widget.key case _MarkdownAnchorKey(:final value)) {
        var id = value;
        var suffix = nextSuffix[value] ?? 1;
        while (!used.add(id)) {
          id = '$value-${suffix++}';
        }
        nextSuffix[value] = suffix;
        if (id == fragment) anchor = element.findRenderObject();
      } else {
        element.visitChildElements(visit);
      }
    }

    context.visitChildElements(visit);
    return anchor;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final linkColor = AppColors.linkFor(theme.brightness);
    final body = theme.textTheme.bodyLarge!.copyWith(
      fontSize: 16,
      height: 1.75,
      color: colors.onSurface,
    );
    TextStyle heading(double size) => body.copyWith(
          fontSize: size,
          height: 1.35,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        );

    final document = LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 600;
      return ColoredBox(
        color: AppColors.boardFor(theme.brightness),
        child: Scrollbar(
          controller: _scroll,
          child: SingleChildScrollView(
            key: const PageStorageKey('markdown-document-scroll'),
            controller: _scroll,
            primary: false,
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 0 : 32,
              vertical: compact ? 0 : 28,
            ),
            child: Center(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 736),
                width: double.infinity,
                padding: compact
                    ? const EdgeInsets.fromLTRB(20, 24, 20, 48)
                    : const EdgeInsets.fromLTRB(56, 48, 56, 64),
                child: MarkdownBody(
                  key: const ValueKey('markdown-file-preview-rendered'),
                  data: widget.data,
                  selectable: true,
                  blockSyntaxes: const [SessionTableSyntax()],
                  paddingBuilders: {
                    'h1': _HeadingAnchorPadding(
                        const EdgeInsets.only(bottom: 12)),
                    'h2': _HeadingAnchorPadding(
                        const EdgeInsets.only(top: 20, bottom: 8)),
                    'h3': _HeadingAnchorPadding(
                        const EdgeInsets.only(top: 8, bottom: 4)),
                    for (final tag in ['h4', 'h5', 'h6'])
                      tag: _HeadingAnchorPadding(EdgeInsets.zero),
                  },
                  builders: {
                    _MarkdownAnchorBuilder.tag: _MarkdownAnchorBuilder(),
                    'session-table': SessionTableBuilder(
                      _openLink,
                      alwaysShowCardToggle: true,
                    ),
                  },
                  styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
                    p: body,
                    h1: heading(compact ? 28 : 32),
                    h2: heading(24),
                    h3: heading(20),
                    h4: heading(18),
                    h5: heading(16),
                    h6: heading(16).copyWith(color: colors.onSurfaceVariant),
                    blockSpacing: 16,
                    listIndent: 24,
                    listBullet: body.copyWith(color: colors.onSurfaceVariant),
                    a: body.copyWith(
                      color: linkColor,
                      decoration: TextDecoration.underline,
                      decorationColor: linkColor,
                    ),
                    code: body.copyWith(
                      fontFamily: 'monospace',
                      fontSize: 13,
                      height: 1.6,
                      backgroundColor: colors.surfaceContainerHighest,
                    ),
                    codeblockPadding: const EdgeInsets.all(16),
                    codeblockDecoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: colors.outlineVariant.withValues(alpha: 0.6)),
                    ),
                    blockquote: body.copyWith(color: colors.onSurfaceVariant),
                    blockquotePadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    blockquoteDecoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      border: Border(
                        left: BorderSide(color: colors.primary, width: 3),
                      ),
                    ),
                    tableHead: body.copyWith(
                        fontSize: 14, fontWeight: FontWeight.w600),
                    tableBody: body.copyWith(fontSize: 14),
                    tableCellsPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    tableBorder: TableBorder.all(
                        color: colors.outlineVariant, width: 0.5),
                    horizontalRuleDecoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: colors.outlineVariant),
                      ),
                    ),
                  ),
                  onTapLink: (_, href, __) {
                    if (href != null) _openLink(href);
                  },
                ),
              ),
            ),
          ),
        ),
      );
    });
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: document,
    );
  }
}

class _MarkdownAnchorKey extends ValueKey<String> {
  const _MarkdownAnchorKey(super.value);
}

class _HeadingAnchorPadding extends MarkdownPaddingBuilder {
  _HeadingAnchorPadding(this.padding);

  final EdgeInsets padding;
  static final _punctuation = RegExp(r'[^\p{L}\p{M}\p{N}_\s-]', unicode: true);
  static final _space = RegExp(r'\s');

  @override
  void visitElementBefore(md.Element element) {
    final slug = element.textContent
        .trim()
        .toLowerCase()
        .replaceAll(_punctuation, '')
        .replaceAll(_space, '-');
    if (slug.isEmpty) return;
    // Add a scroll target alongside the renderer's existing heading text.
    element.children!.insert(0,
        md.Element.empty(_MarkdownAnchorBuilder.tag)..attributes['id'] = slug);
  }

  @override
  EdgeInsets getPadding() => padding;
}

class _MarkdownAnchorBuilder extends MarkdownElementBuilder {
  static const tag = 'preview-heading-anchor';

  @override
  Widget visitElementAfterWithContext(BuildContext context, md.Element element,
      TextStyle? preferredStyle, TextStyle? parentStyle) {
    return SizedBox.shrink(key: _MarkdownAnchorKey(element.attributes['id']!));
  }
}

class SessionHtmlPreview extends StatefulWidget {
  const SessionHtmlPreview(
      {super.key,
      required this.access,
      required this.onOpenLink,
      this.revision = 0,
      this.initialScrollOffset = 0});
  final SessionFileAccess access;
  final void Function(String) onOpenLink;
  final int revision;
  final double initialScrollOffset;
  @override
  State<SessionHtmlPreview> createState() => _SessionHtmlPreviewState();
}

class _SessionHtmlPreviewState extends State<SessionHtmlPreview> {
  WebViewController? _controller;
  windows.WebviewController? _windows;
  StreamSubscription<dynamic>? _windowsMessages;
  String? _error;
  bool _loading = true;
  @override
  void initState() {
    super.initState();
    unawaited(_initialize());
  }

  @override
  void didUpdateWidget(covariant SessionHtmlPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_loading && oldWidget.revision != widget.revision) {
      unawaited(_reload());
    }
  }

  Future<void> _reload() async {
    if (_error != null) setState(() => _error = null);
    try {
      if (_windows case final controller?) {
        await controller.reload();
      } else if (_controller case final controller?) {
        await controller.reload();
      } else {
        setState(() => _loading = true);
        await _initialize();
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  Future<void> _initialize() async {
    final revision = widget.revision;
    try {
      final uri = await widget.access.htmlUrl();
      if (!mounted) return;
      if (Platform.isWindows) {
        final controller = windows.WebviewController();
        _windows = controller;
        await controller.initialize();
        if (!mounted) return;
        await controller
            .setPopupWindowPolicy(windows.WebviewPopupWindowPolicy.deny);
        await controller.addScriptToExecuteOnDocumentCreated(
            r'''document.addEventListener('click', function(e) {
          var a=e.target.closest && e.target.closest('a[href]');
          if(a) { e.preventDefault(); window.chrome.webview.postMessage({omniLink:a.href}); }
        }, true);''');
        _windowsMessages = controller.webMessage.listen((message) async {
          if (message is Map && message['omniLink'] is String) {
            final href = message['omniLink'] as String;
            if (_allowNavigation(href)) await controller.loadUrl(href);
          }
        });
        if (widget.initialScrollOffset > 0) {
          await controller.addScriptToExecuteOnDocumentCreated(
              'window.addEventListener("load",()=>window.scrollTo(0,${widget.initialScrollOffset}),{once:true});');
        }
        await controller.loadUrl(uri.toString());
      } else {
        final controller = WebViewController();
        _controller = controller;
        await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
        var restoreScroll = widget.initialScrollOffset;
        await controller.setNavigationDelegate(NavigationDelegate(
          onPageFinished: restoreScroll <= 0
              ? null
              : (_) {
                  if (restoreScroll <= 0) return;
                  final offset = restoreScroll.round();
                  restoreScroll = 0;
                  unawaited(controller.scrollTo(0, offset));
                },
          onNavigationRequest: (request) =>
              _allowNavigation(request.url, mainFrame: request.isMainFrame)
                  ? NavigationDecision.navigate
                  : NavigationDecision.prevent,
          onWebResourceError: (error) {
            if (mounted && error.isForMainFrame == true) {
              setState(() => _error = error.description);
            }
          },
        ));
        await controller.loadRequest(uri);
      }
      if (mounted) {
        setState(() => _loading = false);
        if (revision != widget.revision) await _reload();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '$error';
        });
      }
    }
  }

  Future<double?> scrollOffset() async {
    if (_loading || _error != null) return null;
    if (_windows case final controller?) {
      final value = await controller.executeScript('window.scrollY');
      return value is num ? value.toDouble() : double.tryParse('$value');
    }
    final position = await _controller?.getScrollPosition();
    return position?.dy;
  }

  bool _allowNavigation(String url, {bool mainFrame = true}) {
    final destination = Uri.tryParse(url);
    if (destination == null) return false;
    final file = widget.access.fileForPreviewUrl(destination);
    if (file != null) {
      if (isHtmlFile(file.path)) return true;
      widget.onOpenLink(file.uri.toString());
      return false;
    }
    if (destination.scheme == 'about' || destination.scheme == 'data') {
      return true;
    }
    if (mainFrame) {
      if ({'http', 'https', 'mailto'}.contains(destination.scheme)) {
        unawaited(launchUrl(destination, mode: LaunchMode.externalApplication));
      }
      return false;
    }
    return true;
  }

  @override
  void dispose() {
    unawaited(_windowsMessages?.cancel());
    unawaited(_windows?.dispose());
    final platform = _controller?.platform;
    if (platform is LinuxWebViewController) {
      // The plugin widget and render object hide their native frame during
      // teardown. Keep the controller alive until those calls have completed.
      unawaited(
          WidgetsBinding.instance.endOfFrame.then((_) => platform.dispose()));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: SelectableText(_error!)));
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    return KeyedSubtree(
        key: const ValueKey('html-file-preview-rendered'),
        child: _windows != null
            ? windows.Webview(_windows!)
            : WebViewWidget(controller: _controller!));
  }
}
