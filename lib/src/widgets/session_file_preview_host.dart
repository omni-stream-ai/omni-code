import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/session_file_access.dart';
import 'session_file_preview.dart';

/// Keeps the conversation mounted while a desktop file preview is open.
class SessionFilePreviewHost extends StatefulWidget {
  const SessionFilePreviewHost({
    super.key,
    required this.builder,
    this.onClose,
  });

  final Widget Function(BuildContext context, bool previewOpen) builder;
  final VoidCallback? onClose;

  @override
  State<SessionFilePreviewHost> createState() => SessionFilePreviewHostState();
}

typedef _Preview = ({
  SessionFileAccess access,
  ValueChanged<String> onOpenLink,
  String initialFragment,
});

class SessionFilePreviewHostState extends State<SessionFilePreviewHost>
    with SingleTickerProviderStateMixin {
  static const _minSplitWidth = 700.0;
  static const _minPanelWidth = 320.0;
  static const _minChatWidth = 350.0;
  final _files = <_Preview>[];
  bool _fullscreen = false;
  bool _panelOnLeft = false;
  double? _preferredWidth;
  late final _slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );
  late final _slideProgress =
      _slide.drive(CurveTween(curve: Curves.easeOutCubic));

  bool get _supportsPreviewPane => switch (Theme.of(context).platform) {
        TargetPlatform.linux ||
        TargetPlatform.macOS ||
        TargetPlatform.windows =>
          true,
        _ => false,
      };

  bool open({
    required SessionFileAccess access,
    required ValueChanged<String> onOpenLink,
    bool followLink = false,
    String initialFragment = '',
  }) {
    if (!_supportsPreviewPane) return false;

    final wasClosed = _files.isEmpty;
    setState(() {
      if (!followLink) _files.clear();
      _files.add((
        access: access,
        onOpenLink: onOpenLink,
        initialFragment: initialFragment,
      ));
    });
    if (wasClosed) _slide.forward(from: 0);
    return true;
  }

  void _close() {
    setState(() {
      _files.clear();
      _fullscreen = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _files.isEmpty) widget.onClose?.call();
    });
  }

  void _back(bool canSplit) {
    if (_fullscreen && canSplit) {
      setState(() => _fullscreen = false);
    } else if (_files.length > 1) {
      setState(() => _files.removeLast());
    } else {
      _close();
    }
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_supportsPreviewPane) return widget.builder(context, false);
    final previewOpen = _files.isNotEmpty;
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final canSplit = width >= _minSplitWidth;
      final fullscreen = previewOpen && (_fullscreen || !canSplit);
      final maxPanelWidth = width - _minChatWidth;
      final sideWidth = previewOpen && canSplit
          ? (_preferredWidth ?? (width * .43).clamp(_minPanelWidth, 760.0))
              .clamp(_minPanelWidth, maxPanelWidth)
          : 0.0;
      final theme = Theme.of(context);
      return PopScope(
        canPop: !previewOpen,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && previewOpen) _back(canSplit);
        },
        child: CallbackShortcuts(
          bindings: {
            if (previewOpen)
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  _back(canSplit),
          },
          child: ClipRect(
            child: AnimatedBuilder(
              animation: _slideProgress,
              child: previewOpen
                  ? Positioned(
                      top: 0,
                      bottom: 0,
                      left: _panelOnLeft ? 0 : null,
                      right: _panelOnLeft ? null : 0,
                      width: fullscreen ? width : sideWidth,
                      child: SlideTransition(
                        position: _slideProgress.drive(Tween(
                          begin: Offset(_panelOnLeft ? -1 : 1, 0),
                          end: Offset.zero,
                        )),
                        child: Material(
                          key: const Key('session-file-preview-pane'),
                          color: theme.colorScheme.surface,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              for (final (index, file) in _files.indexed)
                                Offstage(
                                  key: ObjectKey(file.access),
                                  offstage: index != _files.length - 1,
                                  child: ExcludeFocus(
                                    excluding: index != _files.length - 1,
                                    child: SessionFilePreview(
                                      access: file.access,
                                      onOpenLink: file.onOpenLink,
                                      initialFragment: file.initialFragment,
                                      active: index == _files.length - 1,
                                      onClose: _close,
                                      onBack: index > 0
                                          ? () => setState(_files.removeLast)
                                          : null,
                                      onToggleFullscreen: canSplit
                                          ? () => setState(() {
                                                _fullscreen = !_fullscreen;
                                              })
                                          : null,
                                      onMovePanel: fullscreen
                                          ? null
                                          : () => setState(() {
                                                _panelOnLeft = !_panelOnLeft;
                                              }),
                                      panelOnLeft: _panelOnLeft,
                                      fullscreen: fullscreen,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : null,
              builder: (context, preview) {
                // Leave room for exactly the part of the panel already in view.
                final visibleSideWidth = sideWidth * _slideProgress.value;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned.fill(
                      left: _panelOnLeft ? visibleSideWidth : 0,
                      right: _panelOnLeft ? 0 : visibleSideWidth,
                      child: AbsorbPointer(
                        absorbing: fullscreen,
                        child: ExcludeFocus(
                          excluding: fullscreen,
                          child: ExcludeSemantics(
                            excluding: fullscreen,
                            child: MediaQuery(
                              data: MediaQuery.of(context).copyWith(
                                size: Size(
                                  width - visibleSideWidth,
                                  MediaQuery.sizeOf(context).height,
                                ),
                              ),
                              child: Builder(
                                builder: (context) =>
                                    widget.builder(context, previewOpen),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (preview != null) preview,
                    if (previewOpen && !fullscreen && _slide.isCompleted)
                      Positioned(
                        top: 0,
                        bottom: 0,
                        left:
                            (_panelOnLeft ? sideWidth : width - sideWidth) - 6,
                        width: 12,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.resizeLeftRight,
                          child: GestureDetector(
                            key: const Key('file-preview-divider'),
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragStart: (_) {
                              _preferredWidth = sideWidth;
                            },
                            onHorizontalDragUpdate: (details) {
                              final delta = _panelOnLeft
                                  ? details.delta.dx
                                  : -details.delta.dx;
                              setState(() {
                                _preferredWidth = (_preferredWidth! + delta)
                                    .clamp(_minPanelWidth, maxPanelWidth);
                              });
                            },
                            child: VerticalDivider(
                              width: 12,
                              color: theme.colorScheme.outlineVariant,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      );
    });
  }
}
