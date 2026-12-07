import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_routes.dart';
import '../bridge_client.dart';
import '../models.dart';
import '../session_status.dart';
import '../theme/app_colors.dart';

String _text(BuildContext context, String zh, String en) =>
    Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

String _title(BuildContext context) => _text(context, '会话状态', 'Session status');

Color _accent(Brightness brightness) => brightness == Brightness.light
    ? const Color(0xff17655f)
    : const Color(0xff80cdc4);

typedef _StatusView = ({
  SessionStatusOverview? overview,
  bool loading,
  bool failed,
});

class SessionStatusBar extends StatefulWidget {
  const SessionStatusBar({
    super.key,
    required this.client,
    required this.desktop,
    required this.projects,
    required this.refreshRevision,
  });

  final BridgeClient client;
  final bool desktop;
  final List<ProjectSummary> projects;
  final int refreshRevision;

  @override
  State<SessionStatusBar> createState() => _SessionStatusBarState();
}

class _SessionStatusBarState extends State<SessionStatusBar> {
  final _view = ValueNotifier<_StatusView>((
    overview: null,
    loading: true,
    failed: false,
  ));
  Timer? _poll;
  int _generation = 0;
  late int _connectionRevision;
  bool _requesting = false;
  bool _panelOpen = false;

  @override
  void initState() {
    super.initState();
    _listen();
    unawaited(_refresh());
    _poll = Timer.periodic(const Duration(seconds: 12), (_) {
      if (_panelOpen || ModalRoute.isCurrentOf(context) == true) {
        unawaited(_refresh());
      }
    });
  }

  void _listen() {
    _connectionRevision = widget.client.connectionRevision;
    widget.client.sessionCacheRevision.addListener(_connectionChanged);
  }

  void _connectionChanged() {
    if (_connectionRevision == widget.client.connectionRevision) return;
    _connectionRevision = widget.client.connectionRevision;
    _reset();
  }

  void _reset() {
    _generation++;
    _requesting = false;
    _view.value = (overview: null, loading: true, failed: false);
    unawaited(_refresh());
  }

  @override
  void didUpdateWidget(covariant SessionStatusBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client) {
      oldWidget.client.sessionCacheRevision.removeListener(_connectionChanged);
      _listen();
      _reset();
    } else if (oldWidget.refreshRevision != widget.refreshRevision) {
      unawaited(_refresh());
    }
  }

  Future<void> _refresh() async {
    if (_requesting) return;
    final generation = _generation;
    _requesting = true;
    try {
      final overview = await widget.client.loadSessionStatus();
      if (!mounted || generation != _generation) return;
      _view.value = (overview: overview, loading: false, failed: false);
    } catch (_) {
      if (!mounted || generation != _generation) return;
      _view.value =
          (overview: _view.value.overview, loading: false, failed: true);
    } finally {
      if (generation == _generation) _requesting = false;
    }
  }

  Future<void> _open() async {
    if (_panelOpen) return;
    _panelOpen = true;
    final generation = _generation;
    unawaited(_refresh());
    final projects = {
      for (final project in widget.projects) project.id: project.name
    };
    Widget panel() => _StatusPanel(
          view: _view,
          projects: projects,
          onRefresh: _refresh,
        );
    SessionStatusEntry? entry;
    try {
      if (widget.desktop) {
        entry = await showGeneralDialog<SessionStatusEntry>(
          context: context,
          barrierColor: Colors.transparent,
          barrierDismissible: true,
          barrierLabel:
              MaterialLocalizations.of(context).modalBarrierDismissLabel,
          pageBuilder: (context, animation, secondaryAnimation) => SafeArea(
            child: Align(
              alignment: AlignmentDirectional.topEnd,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(maxWidth: 440, maxHeight: 560),
                  child: panel(),
                ),
              ),
            ),
          ),
        );
      } else {
        entry = await Navigator.of(context).push<SessionStatusEntry>(
          MaterialPageRoute(
            builder: (_) => Scaffold(body: SafeArea(child: panel())),
          ),
        );
      }
    } finally {
      _panelOpen = false;
    }
    if (!mounted || entry == null || generation != _generation) return;
    await Navigator.of(context).pushNamed(
      AppRoutes.session(entry.projectId, entry.sessionId),
    );
  }

  @override
  void dispose() {
    _poll?.cancel();
    widget.client.sessionCacheRevision.removeListener(_connectionChanged);
    _view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final accent = _accent(brightness);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: BorderSide(
          color: AppColors.outlineFor(brightness).withValues(alpha: .65)),
    );
    return ValueListenableBuilder(
      valueListenable: _view,
      builder: (context, view, _) => Material(
        elevation: 0,
        color: AppColors.boardFor(brightness),
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('home-session-status'),
          onTap: _open,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final overview = view.overview;
                  final goalCount = overview?.goals?.length;
                  final statusStyle = theme.textTheme.bodySmall
                      ?.copyWith(color: AppColors.textSoftFor(brightness));
                  final summary = overview == null
                      ? Text(
                          view.loading
                              ? _text(context, '正在读取状态', 'Loading status')
                              : _text(context, '状态暂不可用', 'Status unavailable'),
                          style: statusStyle,
                        )
                      : Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _StatusCount(
                              label: _text(context, '后台任务', 'Background tasks'),
                              count: overview.backgroundTaskCount,
                            ),
                            if (goalCount == null)
                              Text(
                                _text(
                                    context, 'Goals 暂不可用', 'Goals unavailable'),
                                style: statusStyle,
                              )
                            else
                              _StatusCount(label: 'Goals', count: goalCount),
                          ],
                        );
                  final wide = constraints.maxWidth >= 560;
                  return Row(children: [
                    _StatusIcon(
                        icon: Icons.monitor_heart_outlined, color: accent),
                    const SizedBox(width: 10),
                    if (wide) ...[
                      Text(_title(context), style: theme.textTheme.titleSmall),
                      Container(
                        width: 1,
                        height: 18,
                        margin: const EdgeInsets.symmetric(horizontal: 14),
                        color: AppColors.outlineFor(brightness),
                      ),
                      Expanded(child: summary),
                      Text(_text(context, '查看状态', 'View status'),
                          style: theme.textTheme.labelLarge
                              ?.copyWith(color: accent)),
                    ] else
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_title(context),
                                style: theme.textTheme.titleSmall),
                            summary,
                          ],
                        ),
                      ),
                    const SizedBox(width: 8),
                    Icon(Icons.chevron_right, size: 18, color: accent),
                  ]);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusCount extends StatelessWidget {
  const _StatusCount({required this.label, required this.count});
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: theme.textTheme.bodyMedium),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.panelAltFor(theme.brightness),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(count.toString(), style: theme.textTheme.labelSmall),
        ),
      ],
    );
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon({required this.icon, required this.color});
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: color.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: color, size: 17),
      );
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.view,
    required this.projects,
    required this.onRefresh,
  });

  final ValueListenable<_StatusView> view;
  final Map<String, String> projects;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    return Material(
      color: AppColors.boardFor(brightness),
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.outlineFor(brightness)),
      ),
      clipBehavior: Clip.antiAlias,
      child: ValueListenableBuilder(
        valueListenable: view,
        builder: (context, snapshot, _) {
          final overview = snapshot.overview;
          final attention = overview?.backgroundTasks
                  .where((task) => task.needsApproval)
                  .length ??
              0;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 10),
                child: Row(children: [
                  _StatusIcon(
                      icon: Icons.monitor_heart_outlined,
                      color: _accent(brightness)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_title(context),
                            style: theme.textTheme.titleLarge),
                        if (attention > 0)
                          Text(
                            _text(context, '$attention 项待审批',
                                '$attention awaiting approval'),
                            style: theme.textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip:
                        MaterialLocalizations.of(context).closeButtonTooltip,
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ]),
              ),
              const Divider(height: 1, indent: 20, endIndent: 20),
              if (snapshot.loading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                    children: [
                      if (snapshot.failed) ...[
                        Text(
                          overview == null
                              ? _text(context, '暂时无法加载状态。',
                                  'Could not load session status.')
                              : _text(context, '显示上次获取的状态。',
                                  'Showing the last fetched status.'),
                          style: theme.textTheme.bodyMedium,
                        ),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton(
                            onPressed: onRefresh,
                            child: Text(_text(context, '重试', 'Retry')),
                          ),
                        ),
                      ],
                      if (overview == null && !snapshot.failed)
                        Text(_text(context, '当前 Bridge 暂未提供会话状态。',
                            'Session status is unavailable on this Bridge.')),
                      if (overview != null) ...[
                        _section(
                          context,
                          _text(context, '会话后台任务', 'Background tasks'),
                          overview.backgroundTasks,
                          _text(context, '没有运行中的后台任务。',
                              'No background tasks are running.'),
                        ),
                        const SizedBox(height: 12),
                        const Divider(height: 1),
                        const SizedBox(height: 16),
                        _section(
                          context,
                          'Goals',
                          overview.goals ?? const [],
                          overview.goals == null
                              ? _text(context, '暂时无法读取 Codex Goals。',
                                  'Codex Goals are unavailable.')
                              : _text(
                                  context, '没有进行中的 Goal。', 'No current goals.'),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _section(BuildContext context, String title,
      List<SessionStatusEntry> entries, String empty) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(title, style: theme.textTheme.titleSmall),
      const SizedBox(height: 6),
      if (entries.isEmpty) Text(empty, style: theme.textTheme.bodyMedium),
      for (final (index, item) in entries.indexed) ...[
        if (index > 0) const Divider(height: 1, indent: 42),
        Builder(builder: (context) {
          final (label, color) = switch (item.goalStatus) {
            _ when item.needsApproval => (
                _text(context, '待审批', 'Needs approval'),
                AppColors.warningMutedFor(brightness),
              ),
            null => (_text(context, '运行中', 'Running'), _accent(brightness)),
            'active' => (_text(context, '进行中', 'Active'), _accent(brightness)),
            'paused' => (
                _text(context, '已暂停', 'Paused'),
                AppColors.mutedSoftFor(brightness)
              ),
            'blocked' => (
                _text(context, '受阻', 'Blocked'),
                AppColors.warningMutedFor(brightness)
              ),
            'budget_limited' || 'usage_limited' => (
                _text(context, '已达上限', 'Limit reached'),
                AppColors.warningMutedFor(brightness),
              ),
            _ => (
                _text(context, '未知', 'Unknown'),
                AppColors.mutedSoftFor(brightness)
              ),
          };
          final project = projects[item.projectId];
          final detail = switch (item.processCount) {
            final int count => _text(context, '$count 个进程',
                '$count ${count == 1 ? 'process' : 'processes'}'),
            null => item.sessionTitle,
          };
          return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: _StatusIcon(
              icon: item.processCount == null
                  ? Icons.track_changes
                  : Icons.terminal,
              color: AppColors.mutedSoftFor(brightness),
            ),
            title: Text(item.objective ?? item.sessionTitle,
                maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              project == null ? detail : '$project · $detail',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(label,
                  style: theme.textTheme.labelMedium?.copyWith(color: color)),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right,
                  size: 16, color: AppColors.mutedSoftFor(brightness)),
            ]),
            onTap: () => Navigator.of(context).pop(item),
          );
        }),
      ],
    ]);
  }
}
