import 'package:flutter/material.dart';

import '../models.dart';
import '../l10n/app_locale.dart';
import '../omni_plugin_models.dart';
import '../plugins/omni_plugin_labels.dart';
import '../theme/app_colors.dart';
import 'link_context_menu.dart';
import 'workspace_assistant_style.dart';
import 'workspace_agent_panel.dart' show agentText;

String sessionGitSummary(BuildContext context, GitStatusDetail status) {
  final l10n = context.l10n;
  return [
    if (status.ahead case final count? when count > 0) l10n.gitAhead(count),
    if (status.behind case final count? when count > 0) l10n.gitBehind(count),
    if (status.changedCount case final count? when count > 0)
      l10n.gitChangedCount(count)
    else
      status.dirty ? l10n.gitDirty : l10n.gitClean,
  ].join(' · ');
}

class SessionInformationPanel extends StatelessWidget {
  const SessionInformationPanel(
      {super.key,
      required this.files,
      required this.repositories,
      required this.loading,
      required this.failed,
      required this.onRetry,
      required this.onOpenFile,
      required this.onSecondaryTapFile,
      required this.onOpenFiles,
      this.pluginSections = const [],
      this.onOpenPluginFiles,
      this.latestTask});

  final List<String> files;
  final List<SessionRepository>? repositories;
  final bool loading, failed;
  final VoidCallback onRetry, onOpenFiles;
  final ValueChanged<String> onOpenFile;
  final LinkSecondaryTapCallback onSecondaryTapFile;
  final List<SessionPluginOverview> pluginSections;
  final ValueChanged<SessionPluginOverview>? onOpenPluginFiles;
  final Widget? latestTask;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = WorkspaceAssistantStyle.accent(theme.brightness);
    final muted = AppColors.mutedSoftFor(theme.brightness);
    final repos = repositories;
    final siblings = repos != null && repos.any((repo) => repo.path != '.');
    final parent =
        siblings ? (repos.first.path.split('/')..removeLast()) : <String>[];
    final sections =
        pluginSections.where((section) => section.files.isNotEmpty).toList()
          ..sort((a, b) {
            final byOrder = a.order.compareTo(b.order);
            return byOrder != 0 ? byOrder : a.pluginId.compareTo(b.pluginId);
          });
    final beforeMarkdown = sections
        .where((section) => section.order < OmniPluginOverview.markdownOrder)
        .toList(growable: false);
    final markdown = [
      if (files.isNotEmpty) ...[
        Row(children: [
          Icon(Icons.push_pin_outlined, size: 16, color: accent),
          const SizedBox(width: 8),
          Expanded(
              child: Text(
                  agentText(context, '本会话修改的 Markdown',
                      'Markdown changed in this session'),
                  style: theme.textTheme.titleSmall)),
          TextButton(
              onPressed: onOpenFiles,
              child: Text(agentText(context, '全部文件', 'All files'),
                  style: TextStyle(color: accent))),
        ]),
        for (final path in files.take(2)) _fileLink(path),
      ],
    ];
    final header =
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (latestTask case final task?) task,
      if (beforeMarkdown.isEmpty) ...markdown,
    ]);
    final git =
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (files.isNotEmpty ||
          sections.any(
              (section) => section.order < OmniPluginOverview.gitOrder)) ...[
        const SizedBox(height: 12),
        const Divider(),
        const SizedBox(height: 8),
      ],
      Row(children: [
        Expanded(
            child:
                Text(context.l10n.gitState, style: theme.textTheme.titleSmall)),
        if (siblings)
          Text(
              agentText(context, '${repos.length} 个仓库',
                  '${repos.length} repositories'),
              style: theme.textTheme.bodySmall?.copyWith(color: muted)),
      ]),
      const SizedBox(height: 8),
      if (repos == null)
        if (loading)
          const LinearProgressIndicator()
        else
          Row(children: [
            Expanded(
                child: Text(agentText(
                    context, '无法读取 Git 状态', 'Could not read Git status'))),
            TextButton(onPressed: onRetry, child: Text(context.l10n.retry)),
          ])
      else if (repos.isEmpty)
        Text(
            agentText(context, '3 层子目录内未找到 Git 仓库',
                'No Git repositories found within 3 levels'),
            style: theme.textTheme.bodySmall?.copyWith(color: muted))
      else ...[
        if (siblings)
          Row(children: [
            Icon(Icons.folder_outlined, size: 16, color: muted),
            const SizedBox(width: 8),
            Expanded(
                child: Text(parent.isEmpty ? './' : './${parent.join('/')}',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: muted, fontFamily: 'monospace'))),
          ]),
        for (final repo in repos)
          ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(Icons.fork_right_rounded, size: 19, color: accent),
              title: Text(repo.name,
                  style: theme.textTheme.labelLarge
                      ?.copyWith(fontFamily: 'monospace')),
              subtitle: Text(repo.status == null
                  ? agentText(context, '状态暂不可用', 'Status unavailable')
                  : sessionGitSummary(context, repo.status!)),
              trailing: repo.status?.branch == null
                  ? null
                  : ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 110),
                      child: Text(repo.status!.branch!,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(fontFamily: 'monospace')))),
        if (failed || repos.any((repo) => repo.status == null))
          Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                  onPressed: loading ? null : onRetry,
                  child: Text(context.l10n.retry))),
      ],
    ]);
    final pinned = Material(
      color: AppColors.boardFor(theme.brightness),
      child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0), child: header),
    );
    return LayoutBuilder(builder: (context, constraints) {
      final canPin = constraints.maxHeight >= 420 &&
          MediaQuery.textScalerOf(context).scale(14) <= 20;
      return CustomScrollView(slivers: [
        if (canPin)
          PinnedHeaderSliver(child: pinned)
        else
          SliverToBoxAdapter(child: pinned),
        SliverToBoxAdapter(
            child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (index, section) in beforeMarkdown.indexed)
                      _pluginSection(context, section, separate: index > 0),
                    if (beforeMarkdown.isNotEmpty && markdown.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Divider(),
                      ...markdown,
                    ],
                    for (final section in sections)
                      if (section.order >= OmniPluginOverview.markdownOrder &&
                          section.order < OmniPluginOverview.gitOrder)
                        _pluginSection(context, section),
                    git,
                    for (final section in sections)
                      if (section.order >= OmniPluginOverview.gitOrder &&
                          section.order <
                              OmniPluginOverview.workspaceAgentOrder)
                        _pluginSection(context, section),
                    for (final section in sections)
                      if (section.order >=
                          OmniPluginOverview.workspaceAgentOrder)
                        _pluginSection(context, section),
                  ],
                ))),
      ]);
    });
  }

  Widget _pluginSection(BuildContext context, SessionPluginOverview section,
      {bool separate = true}) {
    final theme = Theme.of(context);
    final accent = WorkspaceAssistantStyle.accent(theme.brightness);
    return Column(
      key: ValueKey('session-overview-plugin-${section.pluginId}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (separate) ...[const SizedBox(height: 12), const Divider()],
        Row(children: [
          Icon(Icons.folder_open_outlined, size: 16, color: accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              omniPluginOverviewTitle(
                context,
                section.pluginId,
                section.title,
                section.defaultTitle,
              ),
              style: theme.textTheme.titleSmall,
            ),
          ),
          if (section.files.length > 2 && onOpenPluginFiles != null)
            TextButton(
              onPressed: () => onOpenPluginFiles!(section),
              child: Text(agentText(context, '全部文件', 'All files'),
                  style: TextStyle(color: accent)),
            ),
        ]),
        for (final path in section.files
            .take(onOpenPluginFiles == null ? section.files.length : 2))
          _fileLink(path),
      ],
    );
  }

  Widget _fileLink(String path) => SessionDocumentLink(
        path: path,
        onTap: () => onOpenFile(path),
        onSecondaryTap: (position) => onSecondaryTapFile(path, position),
      );
}

class SessionDocumentLink extends StatelessWidget {
  const SessionDocumentLink(
      {super.key,
      required this.path,
      required this.onTap,
      required this.onSecondaryTap});

  final String path;
  final VoidCallback onTap;
  final ValueChanged<Offset> onSecondaryTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onSecondaryTapUp: (details) => onSecondaryTap(details.globalPosition),
      child: ListTile(
        key: ValueKey('session-document-$path'),
        contentPadding: EdgeInsets.zero,
        dense: true,
        onTap: onTap,
        leading: const Icon(Icons.description_outlined, size: 20),
        title: Text(path.split('/').last,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(path,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style:
                theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace')),
        trailing: const Icon(Icons.chevron_right_rounded, size: 18),
      ),
    );
  }
}
