import 'package:flutter/material.dart';

import '../app_routes.dart';
import '../bridge_client.dart';
import '../responsive/app_responsive_layout.dart';
import '../settings/app_settings.dart';
import 'app_navigation_scaffold.dart';
import 'app_page_header.dart';
import 'new_session_flow.dart';
import '../shortcuts/desktop_shortcut.dart';
import '../shortcuts/desktop_shortcut_scope.dart';

class WorkspacePageNavigation extends StatelessWidget {
  const WorkspacePageNavigation(
      {super.key,
      required this.child,
      this.projectId,
      this.sessionId,
      this.client,
      this.activeRoute});
  final Widget child;
  final String? projectId, sessionId;
  final BridgeClient? client;
  final AppRouteKind? activeRoute;

  @override
  Widget build(BuildContext context) {
    final navigator = Navigator.of(context);
    final source = client ?? bridgeClient;
    Future<void> newSession() =>
        startNewSessionFlow(context, client: source, projectId: projectId);
    return DesktopRouteShortcuts(
        actions: {DesktopShortcutAction.newSession: newSession},
        child: ListenableBuilder(
            listenable: appSettingsController,
            builder: (_, __) => AppNavigationScaffold(
                  client: source,
                  activeRoute: activeRoute ??
                      (projectId == null
                          ? AppRouteKind.settings
                          : AppRouteKind.project),
                  activeProjectId: projectId,
                  activeSessionId: sessionId,
                  onNewSession: newSession,
                  onNewSessionForProject: (project) => startNewSessionFlow(
                      context,
                      client: source,
                      projectId: project.id),
                  onNewSessionForSession: (session) => startNewSessionFlow(
                      context,
                      client: source,
                      projectId: session.projectId),
                  onOpenProject: (project) => navigator.pushNamed(
                      AppRoutes.project(project.id),
                      arguments: project),
                  onOpenSession: (session) => navigator.pushNamed(
                      AppRoutes.session(session.projectId, session.id),
                      arguments: session),
                  desktopBreakpoint: AppResponsiveLayout.desktopBreakpoint,
                  desktopSidebarWidth: AppResponsiveLayout.desktopSidebarWidth,
                  desktopSidebarCollapsedWidth:
                      AppResponsiveLayout.desktopSidebarCollapsedWidth,
                  desktopSidebarCollapsed:
                      appSettingsController.settings.desktopNavigationCollapsed,
                  onToggleDesktopSidebar: toggleDesktopNavigationCollapsed,
                  onNavigateHome: () => navigator.popUntil((route) =>
                      route.settings.name == AppRoutes.home || route.isFirst),
                  onNavigateProjects: () =>
                      navigator.pushNamed(AppRoutes.projects),
                  onNavigateSettings: () {
                    var found = false;
                    navigator.popUntil((route) {
                      found = route.settings.name == AppRoutes.settings;
                      return found || route.isFirst;
                    });
                    if (!found) navigator.pushNamed(AppRoutes.settings);
                  },
                  bodyBuilder: (context, desktop, _) {
                    if (desktop) return child;
                    return WorkspaceDrawerScope(
                      openDrawer: Scaffold.of(context).openDrawer,
                      child: child,
                    );
                  },
                )));
  }
}
