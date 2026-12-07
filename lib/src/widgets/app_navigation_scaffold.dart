import 'package:flutter/material.dart';

import '../app_routes.dart';
import '../bridge_client.dart';
import '../models.dart';
import '../settings/app_settings.dart';
import '../shortcuts/desktop_shortcut_scope.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';
import 'account_connection.dart';
import 'desktop_navigation_sidebar.dart';
import 'mobile_navigation_drawer.dart';
import 'navigation_panel.dart';

typedef NavigationBodyBuilder = Widget Function(
  BuildContext context,
  bool useDesktop,
  BoxConstraints constraints,
);

class AppNavigationScaffold extends StatelessWidget {
  const AppNavigationScaffold({
    super.key,
    required this.activeRoute,
    required this.onNavigateHome,
    required this.onNavigateProjects,
    required this.onNavigateSettings,
    required this.bodyBuilder,
    required this.client,
    this.activeProjectId,
    this.activeSessionId,
    this.onOpenProject,
    this.onOpenSession,
    this.onNewSession,
    this.onNewSessionForProject,
    this.onNewSessionForSession,
    this.agentLabelFor,
    this.backgroundColor,
    this.floatingActionButton,
    this.appBar,
    this.desktopBreakpoint = 1180,
    this.desktopSidebarWidth = 232,
    this.desktopSidebarCollapsedWidth,
    this.desktopSidebarCollapsed = false,
    this.onToggleDesktopSidebar,
    this.showDesktopSidebar = true,
    this.onAccountConnectionChanged,
  });

  final BridgeClient client;
  final AppRouteKind activeRoute;
  final VoidCallback onNavigateHome;
  final VoidCallback onNavigateProjects;
  final VoidCallback onNavigateSettings;
  final String? activeProjectId;
  final String? activeSessionId;
  final ValueChanged<ProjectSummary>? onOpenProject;
  final ValueChanged<SessionSummary>? onOpenSession;
  final VoidCallback? onNewSession;
  final ValueChanged<ProjectSummary>? onNewSessionForProject;
  final ValueChanged<SessionSummary>? onNewSessionForSession;
  final AgentLabelResolver? agentLabelFor;
  final Color? backgroundColor;
  final Widget? floatingActionButton;
  final PreferredSizeWidget? appBar;
  final double desktopBreakpoint;
  final double desktopSidebarWidth;
  final double? desktopSidebarCollapsedWidth;
  final bool desktopSidebarCollapsed;
  final VoidCallback? onToggleDesktopSidebar;
  final bool showDesktopSidebar;
  final VoidCallback? onAccountConnectionChanged;
  final NavigationBodyBuilder bodyBuilder;

  @override
  Widget build(BuildContext context) {
    final source = client;
    return _layout(context, source);
  }

  Widget _layout(BuildContext context, BridgeClient source) {
    final zenMode = DesktopShortcutScope.zenModeOf(context);
    final sidebarWidth =
        desktopSidebarCollapsedWidth != null && desktopSidebarCollapsed
            ? desktopSidebarCollapsedWidth!
            : desktopSidebarWidth;

    Widget buildMobileNavigation(
      BuildContext navigationContext,
      List<ProjectSummary> recentProjects,
      List<SessionSummary> recentSessions,
    ) {
      return MobileNavigationDrawer(
        footer: Builder(builder: (drawerContext) {
          return AccountConnectionEntry(
            client: client,
            collapsed: false,
            onPressed: () {
              final scaffold = Scaffold.of(drawerContext);
              if (scaffold.isEndDrawerOpen) {
                scaffold.closeEndDrawer();
              } else {
                scaffold.closeDrawer();
              }
              _openAccount(navigationContext);
            },
          );
        }),
        scheduledTasksClient: client,
        activeRoute: activeRoute,
        recentProjects: recentProjects,
        recentSessions: recentSessions,
        activeProjectId: activeProjectId,
        activeSessionId: activeSessionId,
        onNavigateHome: onNavigateHome,
        onNavigateProjects: onNavigateProjects,
        onNavigateSettings: onNavigateSettings,
        onOpenProject: onOpenProject,
        onOpenSession: onOpenSession,
        onNewSession: onNewSession,
        onNewSessionForProject: onNewSessionForProject,
        onNewSessionForSession: onNewSessionForSession,
        agentLabelFor: agentLabelFor,
      );
    }

    final home = activeRoute == AppRouteKind.home;
    return Scaffold(
      backgroundColor: backgroundColor,
      floatingActionButton: floatingActionButton,
      appBar: zenMode ? null : appBar,
      drawer: home || zenMode
          ? null
          : _NavigationDirectory(
              key: ValueKey(source.connectionRevision),
              client: source,
              builder: buildMobileNavigation,
            ),
      endDrawer: !zenMode && home &&
              showDesktopSidebar &&
              MediaQuery.sizeOf(context).width < desktopBreakpoint
          ? _NavigationDirectory(
              key: ValueKey(source.connectionRevision),
              client: source,
              builder: buildMobileNavigation,
            )
          : null,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final useDesktop = constraints.maxWidth >= desktopBreakpoint;
            final useDesktopSidebar = useDesktop && showDesktopSidebar;
            final showSidebar = useDesktopSidebar && !zenMode;
            final theme = Theme.of(context);
            final contentTheme =
                useDesktop ? AppTheme.desktopContent(theme) : theme;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showSidebar)
                  SizedBox(
                    width: sidebarWidth,
                    child: _NavigationDirectory(
                      key: ValueKey(source.connectionRevision),
                      client: source,
                      builder: (context, recentProjects, recentSessions) =>
                          DesktopNavigationSidebar(
                        footer: AccountConnectionEntry(
                          client: client,
                          collapsed: desktopSidebarCollapsed,
                          onPressed: () => _openAccount(context),
                        ),
                        scheduledTasksClient: client,
                        activeRoute: activeRoute,
                        recentProjects: recentProjects,
                        recentSessions: recentSessions,
                        activeProjectId: activeProjectId,
                        activeSessionId: activeSessionId,
                        onNavigateHome: onNavigateHome,
                        onNavigateProjects: onNavigateProjects,
                        onNavigateSettings: onNavigateSettings,
                        onOpenProject: onOpenProject,
                        onOpenSession: onOpenSession,
                        onNewSession: onNewSession,
                        onNewSessionForProject: onNewSessionForProject,
                        onNewSessionForSession: onNewSessionForSession,
                        agentLabelFor: agentLabelFor,
                        collapsed: desktopSidebarCollapsed,
                        onToggleCollapsed: onToggleDesktopSidebar,
                      ),
                    ),
                  ),
                Expanded(
                  child: Theme(
                    data: contentTheme,
                    child: ColoredBox(
                      color: showSidebar
                          ? AppColors.boardFor(theme.brightness)
                          : Colors.transparent,
                      child: Material(
                        color: useDesktop
                            ? contentTheme.scaffoldBackgroundColor
                            : backgroundColor ?? theme.scaffoldBackgroundColor,
                        borderRadius: showSidebar
                            ? const BorderRadius.only(
                                topLeft: Radius.circular(AppSpacing.radiusCard),
                              )
                            : BorderRadius.zero,
                        clipBehavior:
                            showSidebar ? Clip.antiAlias : Clip.none,
                        child: Builder(
                          builder: (context) => bodyBuilder(
                            context,
                            useDesktopSidebar,
                            constraints,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _openAccount(BuildContext context) async {
    final revision = client.connectionRevision;
    final useAddress = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AccountConnectionDialog(client: client),
    );
    if (!context.mounted) return;
    final navigator = Navigator.of(context);
    if (useAddress == true) {
      await appSettingsController.updateIf(
        (settings) => settings.relay.enabled && !settings.relay.signedIn,
        (settings) =>
            settings.copyWith(relay: settings.relay.copyWith(enabled: false)),
      );
      if (!context.mounted) return;
      await navigator.pushNamed(
        AppRoutes.settings,
        arguments: SettingsEntry.directAddress,
      );
    }
    if (!context.mounted || revision == client.connectionRevision) return;
    if (onAccountConnectionChanged case final callback?) {
      callback();
    } else {
      navigator.pushNamedAndRemoveUntil(AppRoutes.home, (_) => false);
    }
  }
}

class _NavigationDirectory extends StatefulWidget {
  const _NavigationDirectory({
    super.key,
    required this.client,
    required this.builder,
  });
  final BridgeClient client;
  final Widget Function(
    BuildContext context,
    List<ProjectSummary> recentProjects,
    List<SessionSummary> recentSessions,
  ) builder;
  @override
  State<_NavigationDirectory> createState() => _NavigationDirectoryState();
}

class _NavigationDirectoryState extends State<_NavigationDirectory> {
  late Future<void> load = widget.client.loadNavigationDirectory();
  @override
  void didUpdateWidget(_NavigationDirectory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client) load = widget.client.loadNavigationDirectory();
  }
  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
        future: load,
        builder: (context, _) => ListenableBuilder(
          listenable: widget.client.sessionCacheRevision,
          builder: (context, _) => widget.builder(
            context,
            widget.client.peekRecentProjects(),
            widget.client.peekRecentSessions() ?? const <SessionSummary>[],
          ),
        ),
      );
}
