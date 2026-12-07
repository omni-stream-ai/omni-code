import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_routes.dart';
import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../scheduled_tasks.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_page_header.dart';
import '../responsive/app_responsive_layout.dart';
import '../shortcuts/desktop_shortcut_scope.dart';
import '../widgets/workspace_page_navigation.dart';

class ScheduledTasksScreen extends StatefulWidget {
  const ScheduledTasksScreen({super.key, required this.client});

  final BridgeClient client;

  @override
  State<ScheduledTasksScreen> createState() => _ScheduledTasksScreenState();
}

class _ScheduledTasksScreenState extends State<ScheduledTasksScreen> {
  late int _connectionRevision;
  late Future<AgentScheduledTasks?> _tasks;

  @override
  void initState() {
    super.initState();
    _bind();
  }

  @override
  void didUpdateWidget(covariant ScheduledTasksScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client) {
      oldWidget.client.sessionCacheRevision.removeListener(_connectionChanged);
      _bind();
    }
  }

  @override
  void dispose() {
    widget.client.sessionCacheRevision.removeListener(_connectionChanged);
    super.dispose();
  }

  void _bind() {
    _connectionRevision = widget.client.connectionRevision;
    _tasks = widget.client.loadScheduledTasks();
    widget.client.sessionCacheRevision.addListener(_connectionChanged);
  }

  void _connectionChanged() {
    final revision = widget.client.connectionRevision;
    if (revision == _connectionRevision) return;
    _connectionRevision = revision;
    _refresh();
  }

  void _refresh() {
    final tasks = widget.client.loadScheduledTasks();
    setState(() {
      _tasks = tasks;
    });
  }

  @override
  Widget build(BuildContext context) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final title = zh ? '定时任务' : 'Scheduled tasks';
    final desktop = AppResponsiveLayout.isDesktopWidth(
      MediaQuery.sizeOf(context).width,
    );
    final theme = Theme.of(context);
    final refresh = IconButton(
      tooltip: context.l10n.refresh,
      onPressed: _refresh,
      style: pageHeaderButtonStyle(),
      icon: const Icon(Icons.refresh),
    );
    return WorkspacePageNavigation(
      client: widget.client,
      activeRoute: AppRouteKind.scheduledTasks,
      child: Scaffold(
        appBar: desktop
            ? null
            : appPageHeader(
                context,
                title: Text(title),
                actions: [refresh],
                showDrawer: true,
              ),
        body: Padding(
          padding: EdgeInsets.symmetric(horizontal: desktop ? 32 : 20),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                  maxWidth: AppSpacing.workspaceContentMaxWidth),
              child: FutureBuilder(
                key: ValueKey((widget.client, _connectionRevision)),
                future: _tasks,
                builder: (context, snapshot) => ListView(
                  padding: EdgeInsets.only(top: desktop ? 32 : 20, bottom: 24),
                  children: [
                    if (desktop) ...[
                      Row(children: [
                        Expanded(
                            child: DesktopShortcutScope.zenModeOf(context)
                                ? const SizedBox.shrink()
                                : Text(title,
                                    style: theme.textTheme.headlineMedium)),
                        refresh,
                      ]),
                      const SizedBox(height: AppSpacing.block),
                    ],
                    if (snapshot.connectionState != ConnectionState.done)
                      const LinearProgressIndicator(),
                    if (snapshot.hasError)
                      Text(zh
                          ? '暂时无法读取定时任务。'
                          : 'Could not load scheduled tasks.')
                    else if (snapshot.data case final tasks?) ...[
                      _SourceSection(
                        title: 'Codex',
                        source: tasks.codex,
                        codex: true,
                        empty: zh ? '没有本地定时任务。' : 'No local scheduled tasks.',
                      ),
                      const SizedBox(height: AppSpacing.section),
                      _SourceSection(
                        title: 'Claude Code',
                        source: tasks.claude,
                        codex: false,
                        empty: zh
                            ? '没有已保存到项目的定时任务。'
                            : 'No scheduled tasks saved to a project.',
                      ),
                    ] else if (snapshot.connectionState == ConnectionState.done)
                      Text(zh
                          ? '更新 Bridge 后可查看 Agent 的定时任务。'
                          : 'Update Bridge to see agent scheduled tasks.'),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SourceSection extends StatelessWidget {
  const _SourceSection({
    required this.title,
    required this.source,
    required this.codex,
    required this.empty,
  });

  final String title;
  final ScheduledTaskSource source;
  final bool codex;
  final String empty;

  @override
  Widget build(BuildContext context) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleLarge),
        if (source.incomplete) ...[
          const SizedBox(height: AppSpacing.compact),
          Text(zh ? '部分任务无法读取。' : 'Some tasks could not be read.'),
        ] else if (source.tasks.isEmpty) ...[
          const SizedBox(height: AppSpacing.compact),
          Text(empty),
        ],
        for (final (index, task) in source.tasks.indexed) ...[
          if (index > 0) const Divider(height: 1),
          _TaskTile(task: task, codex: codex),
        ],
      ],
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.task, required this.codex});

  final ScheduledTask task;
  final bool codex;

  Future<void> _manage(BuildContext context) async {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final command = codex
        ? (zh
            ? '在 Codex 的「定时任务」中查看 ID 为 ${task.nativeId} 的任务。'
            : 'Find scheduled task ${task.nativeId} in Codex Scheduled.')
        : (zh
            ? '在 ${task.project ?? '此项目'} 的 Claude Code 中使用 CronList 查找 ${task.nativeId}，或使用 CronDelete 取消。'
            : 'In Claude Code for ${task.project ?? 'this project'}, use CronList to find ${task.nativeId} or CronDelete to cancel it.');
    final text = codex
        ? (zh
            ? '在 Codex 的「定时任务」中，可以运行、编辑、暂停或删除此任务。'
            : 'Open Scheduled in Codex to run, edit, pause, or delete this task.')
        : (zh
            ? '在所属项目的 Claude Code 中，用 CronList 找到此任务，用 CronDelete 取消。'
            : 'Open Claude Code in the project. Use CronList to find the task or CronDelete to cancel it.');
    final copied = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(task.title),
        content: SingleChildScrollView(
            child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(text),
            const SizedBox(height: AppSpacing.compact),
            SelectableText(task.nativeId!)
          ],
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(MaterialLocalizations.of(context).closeButtonLabel)),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(zh ? '复制管理提示' : 'Copy management instructions')),
        ],
      ),
    );
    if (copied != true) return;
    await Clipboard.setData(ClipboardData(text: command));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(zh ? '已复制管理提示' : 'Management instructions copied')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final status = switch (task.status) {
      'active' => zh ? '已启用' : 'Enabled',
      'paused' => zh ? '已暂停' : 'Paused',
      'recurring' => zh ? '重复' : 'Recurring',
      'once' => zh ? '一次性' : 'One-time',
      _ => null,
    };
    final details = [
      task.schedule,
      if (task.project case final project?) project,
    ];
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minTileHeight: 62,
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(flex: 3, child: Text(task.title)),
          if (status != null) ...[
            const SizedBox(width: AppSpacing.compact),
            Expanded(
                child: Text(status,
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.bodySmall)),
          ],
        ],
      ),
      trailing: task.nativeId == null
          ? null
          : IconButton(
              tooltip: zh ? '在 Agent 中管理' : 'Manage in agent',
              icon: const Icon(Icons.more_horiz),
              style: pageHeaderButtonStyle(),
              onPressed: () => _manage(context),
            ),
      subtitle: Text(details.join(' · ')),
    );
  }
}
