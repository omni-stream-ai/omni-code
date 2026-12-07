import 'package:flutter/material.dart';

import '../app_routes.dart';
import '../bridge_client.dart';
import '../models.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'navigation_panel.dart';

class DesktopNavigationSidebar extends StatelessWidget {
  const DesktopNavigationSidebar({
    super.key,
    required this.activeRoute,
    required this.onNavigateHome,
    required this.onNavigateProjects,
    required this.onNavigateSettings,
    this.recentProjects = const [],
    this.recentSessions = const [],
    this.activeProjectId,
    this.activeSessionId,
    this.onOpenProject,
    this.onOpenSession,
    this.onNewSession,
    this.onNewSessionForProject,
    this.onNewSessionForSession,
    this.agentLabelFor,
    this.collapsed = false,
    this.onToggleCollapsed,
    this.scheduledTasksClient,
    this.footer,
  });

  final AppRouteKind activeRoute;
  final VoidCallback onNavigateHome;
  final VoidCallback onNavigateProjects;
  final VoidCallback onNavigateSettings;
  final List<ProjectSummary> recentProjects;
  final List<SessionSummary> recentSessions;
  final String? activeProjectId;
  final String? activeSessionId;
  final ValueChanged<ProjectSummary>? onOpenProject;
  final ValueChanged<SessionSummary>? onOpenSession;
  final VoidCallback? onNewSession;
  final ValueChanged<ProjectSummary>? onNewSessionForProject;
  final ValueChanged<SessionSummary>? onNewSessionForSession;
  final AgentLabelResolver? agentLabelFor;
  final bool collapsed;
  final VoidCallback? onToggleCollapsed;
  final BridgeClient? scheduledTasksClient;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Material(
      color: AppColors.boardFor(brightness),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: collapsed ? AppSpacing.compact : AppSpacing.block,
          vertical: AppSpacing.block,
        ),
      child: NavigationPanel(
        activeRoute: activeRoute,
        scheduledTasksClient: scheduledTasksClient,
        footer: footer,
        onNavigateHome: onNavigateHome,
        onNavigateProjects: onNavigateProjects,
        onNavigateSettings: onNavigateSettings,
        recentProjects: recentProjects,
        recentSessions: recentSessions,
        activeProjectId: activeProjectId,
        activeSessionId: activeSessionId,
        onOpenProject: onOpenProject,
        onOpenSession: onOpenSession,
        onNewSession: onNewSession,
        onNewSessionForProject: onNewSessionForProject,
        onNewSessionForSession: onNewSessionForSession,
        agentLabelFor: agentLabelFor,
        collapsed: collapsed,
        onToggleCollapsed: onToggleCollapsed,
        headerStyle: NavigationHeaderStyle.compact,
        showDesktopShortcuts: true,
      ),
      ),
    );
  }
}
