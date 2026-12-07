import 'dart:async';

import 'package:flutter/material.dart';

import '../bridge_client.dart';
import '../session_status.dart';
import '../theme/app_colors.dart';
import 'anchored_overlay_panel.dart';

String _text(BuildContext context, String zh, String en) =>
    Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

typedef SessionActivityView = ({
  SessionActivity? snapshot,
  SessionGoal? goal,
  SessionBackgroundTask? selection,
  bool loading,
  bool loadingOutput,
  bool stale,
});

class SessionActivityController {
  SessionActivityController({required this.isVisible}) {
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (isVisible(_panelOpen)) unawaited(refresh());
    });
  }

  final bool Function(bool panelOpen) isVisible;
  final view = ValueNotifier<SessionActivityView>(_initial);
  final _mutating = ValueNotifier<bool>(false);
  static const SessionActivityView _initial = (
    snapshot: null,
    goal: null,
    selection: null,
    loading: true,
    loadingOutput: false,
    stale: false,
  );

  late final Timer _timer;
  BridgeClient? _client;
  String? _sessionId;
  int _connectionRevision = 0;
  int _generation = 0;
  bool _loading = false;
  bool _refreshQueued = false;
  bool _panelOpen = false;

  void bind(BridgeClient client, String? sessionId) {
    if (_client == client && _sessionId == sessionId) return;
    _client?.sessionCacheRevision.removeListener(_connectionChanged);
    _client = client;
    _sessionId = sessionId;
    _connectionRevision = client.connectionRevision;
    client.sessionCacheRevision.addListener(_connectionChanged);
    _reset();
  }

  void _connectionChanged() {
    if (_client?.connectionRevision == _connectionRevision) return;
    _connectionRevision = _client!.connectionRevision;
    _reset();
  }

  void _reset() {
    _generation++;
    _loading = false;
    _refreshQueued = false;
    view.value = _initial;
    _mutating.value = false;
    unawaited(refresh());
  }

  Future<void> refresh() async {
    final client = _client;
    final session = _sessionId;
    if (client == null || session == null) return;
    if (_loading) {
      _refreshQueued = true;
      return;
    }
    final generation = _generation;
    final outputFor = view.value.selection?.id;
    _loading = true;
    try {
      final snapshot =
          await client.loadSessionActivity(session, outputFor: outputFor);
      if (generation != _generation) return;
      final previous = view.value;
      var selection = previous.selection;
      if (outputFor != null && selection?.id == outputFor) {
        final task =
            snapshot?.tasks.where((task) => task.id == outputFor).firstOrNull;
        if (task?.output != null) selection = task;
      }
      view.value = (
        snapshot: snapshot ?? previous.snapshot,
        goal: snapshot?.goalAvailable == true ? snapshot!.goal : previous.goal,
        selection: selection,
        loading: false,
        loadingOutput: previous.loadingOutput && outputFor != selection?.id,
        stale: snapshot == null,
      );
    } on ClientUnauthorizedException {
      if (generation == _generation) {
        view.value = (
          snapshot: null,
          goal: null,
          selection: null,
          loading: false,
          loadingOutput: false,
          stale: true,
        );
      }
    } catch (_) {
      if (generation != _generation) return;
      final previous = view.value;
      view.value = (
        snapshot: previous.snapshot,
        goal: previous.goal,
        selection: previous.selection,
        loading: false,
        loadingOutput:
            previous.loadingOutput && outputFor != previous.selection?.id,
        stale: true,
      );
    } finally {
      if (generation == _generation) {
        _loading = false;
        if (_refreshQueued) {
          _refreshQueued = false;
          unawaited(refresh());
        }
      }
    }
  }

  void _showPanel() {
    _panelOpen = true;
    unawaited(refresh());
  }

  void _closePanel() {
    _panelOpen = false;
    if (_client != null) _select(null);
  }

  void _select(SessionBackgroundTask? task) {
    final current = view.value;
    view.value = (
      snapshot: current.snapshot,
      goal: current.goal,
      selection: task,
      loading: current.loading,
      loadingOutput: task != null && task.output == null,
      stale: current.stale,
    );
    if (task != null) unawaited(refresh());
  }

  Future<void> _perform(
    BuildContext context,
    int generation,
    Future<void> Function(BridgeClient client, String sessionId) action,
  ) async {
    final client = _client;
    final sessionId = _sessionId;
    if (_generation != generation ||
        client == null ||
        sessionId == null ||
        _mutating.value) {
      return;
    }
    _mutating.value = true;
    try {
      await action(client, sessionId);
    } catch (error) {
      if (context.mounted && generation == _generation) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(error is SessionCommandHttpException
              ? error.message
              : _text(context, '操作结果未确认，请刷新状态。',
                  'The operation could not be confirmed. Refresh its status.')),
        ));
      }
    } finally {
      if (generation == _generation) {
        await refresh();
        if (generation == _generation) _mutating.value = false;
      }
    }
  }

  Future<void> createGoal(
      BuildContext context, Future<void> Function(String) runCommand) async {
    final generation = _generation;
    final objective = await _editGoalObjective(context);
    if (!context.mounted || objective == null) return;
    await _perform(context, generation, (_, __) async {
      final status = view.value;
      if (status.goal != null ||
          status.stale ||
          status.snapshot?.goalActions != true) {
        return;
      }
      await runCommand('/goal $objective');
    });
  }

  void dispose() {
    _generation++;
    _timer.cancel();
    _client?.sessionCacheRevision.removeListener(_connectionChanged);
    _client = null;
    view.dispose();
    _mutating.dispose();
  }
}

class SessionGoalCard extends StatelessWidget {
  const SessionGoalCard({
    super.key,
    required this.controller,
    required this.maxWidth,
    required this.showUnavailable,
    this.runGoalCommand,
  });

  final SessionActivityController controller;
  final double maxWidth;
  final bool showUnavailable;
  final Future<void> Function(String)? runGoalCommand;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: controller.view,
        builder: (context, view, _) {
          final goal = view.goal;
          final unavailable = view.snapshot?.goalAvailable == false;
          if (goal == null && !(showUnavailable && unavailable)) {
            return const SizedBox.shrink();
          }
          final theme = Theme.of(context);
          final dark = theme.brightness == Brightness.dark;
          final accent = AppColors.assistantActionFor(theme.brightness);
          final (label, active) =
              switch (goal?.status.toLowerCase().replaceAll('_', '')) {
            'active' => (_text(context, '进行中', 'Active'), true),
            'paused' => (_text(context, '已暂停', 'Paused'), false),
            'blocked' => (_text(context, '受阻', 'Blocked'), false),
            'budgetlimited' || 'usagelimited' => (
                _text(context, '已达上限', 'Limit reached'),
                false
              ),
            _ => (_text(context, '状态未知', 'Unknown'), false),
          };
          final statusColor =
              active ? accent : AppColors.mutedSoftFor(theme.brightness);
          final status = _StatusLabel(
            text: view.stale || unavailable
                ? _text(context, '$label · 上次状态', '$label · Last known')
                : label,
            color: statusColor,
          );
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: DecoratedBox(
                  key: const Key('session-goal-card'),
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xff172c2a)
                        : const Color(0xfff0f7f5),
                    border: Border.all(
                      color: dark
                          ? const Color(0xff36544e)
                          : const Color(0xffd7e8e2),
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(13),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: .09),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(Icons.track_changes,
                              size: 19, color: accent),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final wide = constraints.maxWidth >= 430;
                              return Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text('Goal',
                                                  style: theme
                                                      .textTheme.labelSmall
                                                      ?.copyWith(
                                                          color: accent)),
                                            ),
                                            if (!wide && goal != null)
                                              Flexible(child: status),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        if (goal == null)
                                          Text(_text(context, '暂时无法读取 Goal',
                                              'Goal unavailable'))
                                        else
                                          _GoalObjective(
                                              objective: goal.objective),
                                      ],
                                    ),
                                  ),
                                  if (wide && goal != null) ...[
                                    const SizedBox(width: 16),
                                    status,
                                  ],
                                ],
                              );
                            },
                          ),
                        ),
                        if (goal != null &&
                            !view.stale &&
                            view.snapshot?.goalActions == true &&
                            !unavailable)
                          _GoalMenu(
                            key: ValueKey((
                              controller._generation,
                              goal.objective,
                              goal.status
                            )),
                            controller: controller,
                            goal: goal,
                            live: view.snapshot!.liveGoalActions,
                            runGoalCommand: runGoalCommand,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
}

enum _GoalAction { edit, pause, resume, complete, clear }

class _GoalMenu extends StatelessWidget {
  const _GoalMenu(
      {super.key,
      required this.controller,
      required this.goal,
      required this.live,
      required this.runGoalCommand});

  final SessionActivityController controller;
  final SessionGoal goal;
  final bool live;
  final Future<void> Function(String)? runGoalCommand;

  String _label(BuildContext context, _GoalAction action) => switch (action) {
        _GoalAction.edit => _text(context, '编辑目标', 'Edit goal'),
        _GoalAction.pause => _text(context, '暂停 Goal', 'Pause goal'),
        _GoalAction.resume => _text(context, '继续 Goal', 'Resume goal'),
        _GoalAction.complete => _text(context, '标记完成', 'Mark complete'),
        _GoalAction.clear => _text(context, '清除 Goal', 'Clear goal'),
      };

  Future<void> _apply(BuildContext context, _GoalAction action) async {
    final generation = controller._generation;
    String? objective;
    if (action == _GoalAction.edit) {
      objective = await _editGoalObjective(context, initial: goal.objective);
      if (objective == null) return;
    } else if (action == _GoalAction.clear &&
        !await _confirmActivityAction(context, _label(context, action),
            _text(context, '清除当前目标？', 'Clear the current goal?'))) {
      return;
    }
    if (!context.mounted) return;
    await controller._perform(context, generation, (client, session) async {
      if (action == _GoalAction.resume && !live) {
        final current = controller.view.value;
        if (!current.stale &&
            current.goal?.objective == goal.objective &&
            current.goal?.status == goal.status) {
          await runGoalCommand?.call('/resume-goal ${goal.objective}');
        }
        return;
      }
      await client.updateSessionGoal(session, goal, action.name,
          objective: objective);
    });
  }

  @override
  Widget build(BuildContext context) {
    final active = goal.status.toLowerCase() == 'active';
    final actions = [
      _GoalAction.edit,
      if (active) _GoalAction.pause,
      if ((!active && live) || (!live && runGoalCommand != null))
        _GoalAction.resume,
      _GoalAction.complete,
      _GoalAction.clear,
    ];
    return ValueListenableBuilder(
      valueListenable: controller._mutating,
      builder: (context, busy, _) => PopupMenuButton<_GoalAction>(
        key: const Key('session-goal-actions'),
        tooltip: _text(context, 'Goal 操作', 'Goal actions'),
        enabled: !busy,
        onSelected: (action) => unawaited(_apply(context, action)),
        itemBuilder: (context) => [
          for (final action in actions)
            PopupMenuItem(value: action, child: Text(_label(context, action))),
        ],
      ),
    );
  }
}

Future<String?> _editGoalObjective(BuildContext context, {String? initial}) {
  var objective = initial ?? '';
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: Text(initial == null
            ? _text(context, '设置 Goal', 'Set goal')
            : _text(context, '编辑目标', 'Edit goal')),
        content: TextFormField(
          initialValue: objective,
          autofocus: true,
          minLines: 3,
          maxLines: 6,
          decoration:
              InputDecoration(labelText: _text(context, '目标', 'Objective')),
          onChanged: (value) => update(() => objective = value),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
          FilledButton(
            onPressed: objective.trim().isEmpty
                ? null
                : () => Navigator.pop(context, objective.trim()),
            child: Text(initial == null
                ? _text(context, '开始', 'Start')
                : _text(context, '保存', 'Save')),
          ),
        ],
      ),
    ),
  );
}

Future<bool> _confirmActivityAction(
    BuildContext context, String title, String body) async {
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(body)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child:
                    Text(MaterialLocalizations.of(context).cancelButtonLabel)),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(title)),
          ],
        ),
      ) ??
      false;
}

class _GoalObjective extends StatelessWidget {
  const _GoalObjective({required this.objective});

  final String objective;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context)
        .textTheme
        .bodyMedium
        ?.copyWith(fontWeight: FontWeight.w600);
    return LayoutBuilder(builder: (context, constraints) {
      final painter = TextPainter(
        text: TextSpan(text: objective, style: style),
        maxLines: 2,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: constraints.maxWidth);
      final truncated = painter.didExceedMaxLines;
      painter.dispose();
      final preview = Text(objective,
          maxLines: 2, overflow: TextOverflow.ellipsis, style: style);
      if (!truncated) return preview;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          preview,
          TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Goal'),
                content:
                    SingleChildScrollView(child: SelectableText(objective)),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                        MaterialLocalizations.of(context).closeButtonLabel),
                  ),
                ],
              ),
            ),
            child: Text(_text(context, '查看完整目标', 'View full goal')),
          ),
        ],
      );
    });
  }
}

class SessionBackgroundTasks extends StatefulWidget {
  const SessionBackgroundTasks({
    super.key,
    required this.controller,
    required this.desktop,
    required this.maxWidth,
  });

  final SessionActivityController controller;
  final bool desktop;
  final double maxWidth;

  @override
  State<SessionBackgroundTasks> createState() => _SessionBackgroundTasksState();
}

class _SessionBackgroundTasksState extends State<SessionBackgroundTasks> {
  final _anchor = GlobalKey();
  final _focus = FocusNode();
  bool _open = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _showTasks() async {
    if (_open) return;
    final controller = widget.controller;
    final generation = controller._generation;
    final title = _activityTitle(context, controller.view.value.snapshot);
    setState(() => _open = true);
    controller._showPanel();
    Widget panel(BuildContext context) => _BackgroundTasksPanel(
          controller: controller,
          generation: generation,
          onClose: () => Navigator.of(context).pop(),
        );
    try {
      if (widget.desktop) {
        await showGeneralDialog<void>(
          context: context,
          barrierDismissible: true,
          barrierLabel:
              MaterialLocalizations.of(context).modalBarrierDismissLabel,
          barrierColor: Colors.transparent,
          pageBuilder: (context, _, __) => AnchoredOverlayPanel(
            targetKey: _anchor,
            maxWidth: 426,
            maxHeight: 400,
            preferBelow: false,
            alignRight: true,
            child: panel(context),
          ),
        );
      } else {
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          routeSettings: RouteSettings(name: title),
          builder: (context) => ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .65),
            child: panel(context),
          ),
        );
      }
    } finally {
      controller._closePanel();
      if (mounted) {
        setState(() => _open = false);
        if (widget.desktop && _focus.context != null) _focus.requestFocus();
      }
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: widget.controller.view,
        builder: (context, view, _) {
          final snapshot = view.snapshot;
          final tasksAvailable = snapshot?.tasksAvailable != false;
          final observedCount = snapshot == null
              ? null
              : snapshot.tasks.length + snapshot.subagents.length;
          final count =
              tasksAvailable || (observedCount ?? 0) > 0 ? observedCount : null;
          if (count == 0) {
            // Keep the open desktop panel anchored while its task output is read.
            return _open && widget.desktop
                ? SizedBox(key: _anchor, width: widget.maxWidth, height: 0)
                : const SizedBox.shrink();
          }
          final theme = Theme.of(context);
          final muted = AppColors.mutedSoftFor(theme.brightness);
          final label = _activityTitle(context, snapshot);
          final status = view.loading
              ? _text(context, '读取中', 'Loading')
              : count == null
                  ? _text(context, '暂不可用', 'Unavailable')
                  : view.stale ||
                          (!tasksAvailable && snapshot!.tasks.isNotEmpty)
                      ? _text(context, '上次状态', 'Last known')
                      : null;
          final action = _open
              ? _text(context, '收起任务', 'Close tasks')
              : _text(context, '查看任务', 'View tasks');
          final canOpen = count != null && count > 0;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: widget.maxWidth),
                child: Material(
                  key: _anchor,
                  color: AppColors.boardFor(theme.brightness),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                        color: AppColors.outlineFor(theme.brightness)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: const Key('session-background-tasks'),
                    focusNode: _focus,
                    onTap: canOpen ? _showTasks : null,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        child: Row(
                          children: [
                            Icon(Icons.terminal, size: 17, color: muted),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(label,
                                      style: theme.textTheme.labelLarge),
                                  if (count != null)
                                    DecoratedBox(
                                      key: const Key(
                                          'session-background-task-count'),
                                      decoration: BoxDecoration(
                                        color: AppColors.panelAltFor(
                                            theme.brightness),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        child: Text('$count',
                                            style: theme.textTheme.labelSmall),
                                      ),
                                    ),
                                  if (status != null)
                                    Text(status,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(color: muted)),
                                ],
                              ),
                            ),
                            if (canOpen) ...[
                              Text(action,
                                  style: theme.textTheme.labelMedium
                                      ?.copyWith(color: muted)),
                              const SizedBox(width: 6),
                              Icon(
                                _open
                                    ? Icons.keyboard_arrow_down
                                    : Icons.keyboard_arrow_up,
                                size: 16,
                                color: muted,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
}

class _StatusLabel extends StatelessWidget {
  const _StatusLabel({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          ),
          TextSpan(text: ' $text'),
        ]),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color),
      );
}

String _activityTitle(BuildContext context, SessionActivity? snapshot) {
  if (snapshot?.subagents.isNotEmpty != true) {
    return _text(context, '后台任务', 'Background tasks');
  }
  return snapshot!.tasks.isEmpty
      ? _text(context, '子代理', 'Subagents')
      : _text(context, '后台任务和子代理', 'Background tasks and subagents');
}

class _BackgroundTasksPanel extends StatelessWidget {
  const _BackgroundTasksPanel({
    required this.controller,
    required this.generation,
    required this.onClose,
  });

  final SessionActivityController controller;
  final int generation;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: controller.view,
        builder: (context, view, _) {
          final theme = Theme.of(context);
          final muted = AppColors.mutedSoftFor(theme.brightness);
          final current = controller._generation == generation;
          final tasksUnavailable = view.snapshot?.tasksAvailable != true;
          final tasks = current
              ? view.snapshot?.tasks ?? const <SessionBackgroundTask>[]
              : const <SessionBackgroundTask>[];
          final subagents = current
              ? view.snapshot?.subagents ?? const <SessionSubagent>[]
              : const <SessionSubagent>[];
          final task = current ? view.selection : null;
          final selected =
              tasks.where((item) => item.id == task?.id).firstOrNull;
          final canStopTasks = !view.stale && !tasksUnavailable;
          return Material(
            key: const Key('session-background-task-panel'),
            elevation: 8,
            color: AppColors.boardFor(theme.brightness),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: AppColors.outlineFor(theme.brightness)),
            ),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.all(14),
              child: ListView(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                children: [
                  Row(
                    children: [
                      if (task != null)
                        IconButton(
                          tooltip: _text(context, '返回任务列表', 'Back to tasks'),
                          icon: const Icon(Icons.arrow_back),
                          onPressed: () => controller._select(null),
                        ),
                      Expanded(
                        child: Text(
                          task == null
                              ? _activityTitle(context, view.snapshot)
                              : _text(context, '任务输出', 'Task output'),
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: MaterialLocalizations.of(context)
                            .closeButtonTooltip,
                        icon: const Icon(Icons.close),
                        onPressed: onClose,
                      ),
                    ],
                  ),
                  if (!current)
                    Text(_text(context, '会话或连接已切换。',
                        'The session or connection changed.'))
                  else if (task != null) ...[
                    if (task.command case final String command)
                      SelectableText(command,
                          style: theme.textTheme.titleSmall),
                    if (canStopTasks && selected?.canStop == true)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: _StopTaskButton(
                            controller: controller,
                            generation: generation,
                            task: selected!,
                            labeled: true),
                      ),
                    if (selected == null)
                      Text(_text(context, '进程已离开运行列表。',
                          'The process is no longer listed as running.')),
                    if (view.stale || tasksUnavailable)
                      Text(_text(
                          context, '暂时无法更新输出。', 'Could not refresh output.')),
                    if (task.outputTruncated)
                      Text(_text(context, '显示最近收到的部分输出。',
                          'Showing the latest portion of the output.')),
                    const Divider(),
                    if (view.loadingOutput)
                      Text(_text(context, '正在读取输出…', 'Loading output…'))
                    else if (task.output?.isNotEmpty == true)
                      SelectableText(
                        task.output!,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(fontFamily: 'monospace'),
                      )
                    else if (!view.stale && !tasksUnavailable)
                      Text(_text(
                          context, '还没有收到输出。', 'No output has been received.')),
                  ] else ...[
                    if (subagents.isNotEmpty) ...[
                      if (view.stale)
                        Text(
                          _text(context, '上次状态', 'Last known'),
                          style:
                              theme.textTheme.bodySmall?.copyWith(color: muted),
                        ),
                      if (tasks.isNotEmpty)
                        Text(_text(context, '子代理', 'Subagents'),
                            style: theme.textTheme.titleSmall),
                      for (final agent in subagents)
                        _SubagentTile(agent: agent),
                      if (tasks.isNotEmpty) const Divider(),
                    ],
                    if (tasks.isNotEmpty || subagents.isEmpty) ...[
                      Text(
                        tasks.isNotEmpty && (view.stale || tasksUnavailable)
                            ? _text(context, '显示上次获取的进程。',
                                'Showing the last fetched tasks.')
                            : _text(context, '当前会话的进程',
                                'Processes in this session'),
                        style:
                            theme.textTheme.bodySmall?.copyWith(color: muted),
                      ),
                      const Divider(),
                      if (tasks.isEmpty)
                        Text(tasksUnavailable
                            ? _text(context, '暂时无法读取后台任务。',
                                'Background tasks are unavailable.')
                            : _text(context, '没有运行中的后台任务。',
                                'No background tasks are running.')),
                      for (final (index, task) in tasks.indexed) ...[
                        if (index > 0) const Divider(),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.panelAltFor(theme.brightness),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(Icons.terminal, size: 16, color: muted),
                          ),
                          title: Text(
                            task.command ??
                                _text(context, '后台进程 ${index + 1}',
                                    'Background process ${index + 1}'),
                            style: theme.textTheme.titleSmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  _StatusLabel(
                                    text: _text(context, '运行中', 'Running'),
                                    color: AppColors.assistantActionFor(
                                        theme.brightness),
                                  ),
                                  Text(
                                      _text(context, '查看输出 ›', 'View output ›'),
                                      style: theme.textTheme.bodySmall),
                                ],
                              ),
                              if (canStopTasks && task.canStop)
                                _StopTaskButton(
                                    controller: controller,
                                    generation: generation,
                                    task: task),
                            ],
                          ),
                          onTap: () => controller._select(task),
                        ),
                      ],
                    ],
                  ],
                ],
              ),
            ),
          );
        },
      );
}

class _SubagentTile extends StatelessWidget {
  const _SubagentTile({required this.agent});

  final SessionSubagent agent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final muted = AppColors.mutedSoftFor(brightness);
    final (status, color) = switch (agent.status) {
      'running' => (
          _text(context, '记录为运行中', 'Last seen running'),
          AppColors.assistantActionFor(brightness),
        ),
      'completed' => (_text(context, '已完成', 'Completed'), muted),
      'failed' => (
          _text(context, '失败', 'Failed'),
          AppColors.errorFor(brightness)
        ),
      'cancelled' => (_text(context, '已取消', 'Cancelled'), muted),
      _ => (_text(context, '状态未知', 'Unknown status'), muted),
    };
    final icon = Icon(Icons.account_tree_outlined, size: 18, color: muted);
    final title = Text(
      agent.name ?? _text(context, '子代理', 'Subagent'),
      style: theme.textTheme.titleSmall,
    );
    final subtitle = Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (agent.role case final role?) Text(role),
        _StatusLabel(text: status, color: color),
      ],
    );
    final result = agent.result;
    if (result == null) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: icon,
        title: title,
        subtitle: subtitle,
      );
    }
    return ExpansionTile(
      key: PageStorageKey('session-subagent-${agent.id}'),
      tilePadding: EdgeInsets.zero,
      leading: icon,
      title: title,
      subtitle: subtitle,
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 34, bottom: 12),
          child: SelectionArea(
            child: Text(result, style: theme.textTheme.bodySmall),
          ),
        ),
      ],
    );
  }
}

class _StopTaskButton extends StatelessWidget {
  const _StopTaskButton(
      {required this.controller,
      required this.generation,
      required this.task,
      this.labeled = false});

  final SessionActivityController controller;
  final int generation;
  final SessionBackgroundTask task;
  final bool labeled;

  @override
  Widget build(BuildContext context) {
    final label = _text(context, '停止后台任务', 'Stop background task');
    Future<void> stop() async {
      if (!await _confirmActivityAction(
              context,
              label,
              task.command ??
                  _text(context, '停止选中的后台进程？',
                      'Stop the selected background process?')) ||
          !context.mounted) {
        return;
      }
      await controller._perform(
          context,
          generation,
          (client, session) =>
              client.stopSessionBackgroundTask(session, task.id));
    }

    return ValueListenableBuilder(
      valueListenable: controller._mutating,
      builder: (context, busy, _) => labeled
          ? TextButton.icon(
              onPressed: busy ? null : stop,
              icon: const Icon(Icons.stop_circle_outlined),
              label: Text(label))
          : IconButton(
              onPressed: busy ? null : stop,
              tooltip: label,
              icon: const Icon(Icons.stop_circle_outlined)),
    );
  }
}
