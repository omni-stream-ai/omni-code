import 'package:flutter/material.dart';

import '../bridge_client.dart';
import '../models.dart';
import 'workspace_assistant_style.dart';
import 'workspace_conversation_actions.dart';

class WorkspaceAssistantPageHeader extends StatelessWidget {
  const WorkspaceAssistantPageHeader({
    super.key,
    required this.client,
    required this.projects,
    required this.onProjectSelected,
    required this.onConversationOpened,
    this.projectId,
    this.callAction,
    this.enabled = true,
    this.mobile = false,
  });

  final BridgeClient client;
  final List<ProjectSummary> projects;
  final String? projectId;
  final Widget? callAction;
  final ValueChanged<String> onProjectSelected;
  final VoidCallback onConversationOpened;
  final bool enabled, mobile;

  @override
  Widget build(BuildContext context) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final project =
        projects.where((project) => project.id == projectId).firstOrNull;
    return Padding(
      padding: EdgeInsets.only(top: mobile ? 8 : 48, bottom: 4),
      child: Row(
        children: [
          IconButton(
            key: const Key('main-agent-conversation-back'),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_rounded, size: 20),
          ),
          Expanded(
            child: Text(
              zh ? '工作区助手' : 'Workspace assistant',
              key: const Key('assistant-page-title'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: (mobile
                      ? theme.textTheme.titleMedium
                      : theme.textTheme.headlineSmall)
                  ?.copyWith(
                fontWeight: FontWeight.w700,
                color: WorkspaceAssistantStyle.text(theme.brightness),
              ),
            ),
          ),
          if (projects.isNotEmpty)
            PopupMenuButton<String>(
              tooltip: zh ? '当前项目' : 'Current project',
              initialValue: projectId ?? '',
              enabled: enabled,
              icon: const Icon(Icons.folder_outlined, size: 20),
              onSelected: onProjectSelected,
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: '',
                  child: Text(zh ? '全部项目' : 'All projects'),
                ),
                for (final project in projects)
                  PopupMenuItem(value: project.id, child: Text(project.name)),
              ],
            ),
          if (project != null && !mobile)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: Text(project.name,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          if (mobile)
            IconButton(
              tooltip: MaterialLocalizations.of(context).openAppDrawerTooltip,
              onPressed: () => Scaffold.of(context).openDrawer(),
              icon: const Icon(Icons.menu_rounded, size: 20),
            ),
          WorkspaceConversationActions(
            client: client,
            showNewButton: false,
            enabled: enabled,
            projectId: projectId,
            onConversationOpened: onConversationOpened,
            projects: projects,
          ),
          if (callAction != null) callAction!,
        ],
      ),
    );
  }
}
