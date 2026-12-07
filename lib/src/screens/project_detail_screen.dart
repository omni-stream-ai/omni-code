import 'acceptance_screen.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../shortcuts/desktop_shortcut.dart';
import '../shortcuts/desktop_shortcut_scope.dart';

import '../app_routes.dart';
import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../message_file_citation.dart';
import '../models.dart';
import '../responsive/app_responsive_layout.dart';
import '../settings/app_settings.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';
import '../widgets/app_page_header.dart';
import '../widgets/app_card.dart';
import '../widgets/app_navigation_scaffold.dart';
import '../widgets/app_skeleton.dart';
import '../widgets/copyable_message.dart';
import '../widgets/new_session_flow.dart';
import '../widgets/project_runtime_status_strip.dart';
import 'project_ai_approval_prompt_screen.dart';
import 'project_runtime_screen.dart';

class ProjectDetailScreen extends StatefulWidget {
  const ProjectDetailScreen({super.key, required this.project, this.client});

  static const routeName = '/project';

  final ProjectSummary project;
  final BridgeClient? client;

  @override
  State<ProjectDetailScreen> createState() => _ProjectDetailScreenState();
}

class _ProjectDetailScreenState extends State<ProjectDetailScreen>
    with WidgetsBindingObserver {
  static const _pageSize = 7;
  static const _autoRefreshInterval = Duration(seconds: 5);
  static const _searchDebounceDuration = Duration(milliseconds: 300);
  static const _progressMinHeight = AppSpacing.textStack + AppSpacing.hairline;

  late ProjectSummary _project;
  List<SessionSummary>? _sessions;
  Object? _error;
  bool _isLoading = true;
  bool _isRefreshing = false;
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  String _searchQuery = '';
  int _visibleCount = _pageSize;
  Timer? _autoRefreshTimer;
  Timer? _searchDebounceTimer;
  bool _appIsActive = true;

  BridgeClient get _client => widget.client ?? bridgeClient;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoRefreshTimer?.cancel();
    _searchDebounceTimer?.cancel();
    _searchFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _project = widget.project;
    final hasCachedProject = _client.peekProject(_project.id) != null;
    final hasCachedSessions = _client.peekProjectSessions(_project.id) != null;
    if (hasCachedProject && hasCachedSessions) {
      unawaited(_loadCachedSessionsThenRefresh());
    } else {
      unawaited(_loadSessions(forceRefresh: true));
    }
    _autoRefreshTimer = Timer.periodic(_autoRefreshInterval, (_) {
      if (!mounted || !_appIsActive || _isRefreshing || _isLoading) {
        return;
      }
      unawaited(_loadSessions(forceRefresh: true));
    });
  }

  Future<void> _loadCachedSessionsThenRefresh() async {
    await _loadSessions();
    if (mounted) {
      await _loadSessions(forceRefresh: true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasActive = _appIsActive;
    _appIsActive = state == AppLifecycleState.resumed;
    if (!wasActive &&
        _appIsActive &&
        mounted &&
        !_isRefreshing &&
        !_isLoading) {
      unawaited(_loadSessions(forceRefresh: true));
    }
  }

  Future<void> _loadSessions({bool forceRefresh = false}) async {
    final previousVisibleCount = _visibleCount;
    setState(() {
      _error = null;
      final availableCount = _sessions?.length ?? previousVisibleCount;
      _visibleCount = availableCount == 0
          ? 0
          : availableCount < _pageSize
              ? availableCount
              : previousVisibleCount;
      if (_sessions == null) {
        _isLoading = true;
      } else {
        _isRefreshing = true;
      }
    });
    try {
      final results = await Future.wait<Object>([
        _client.listDomainSessions(
          projectId: _project.id,
          forceRefresh: forceRefresh,
        ),
        _client.getProject(_project.id, forceRefresh: forceRefresh),
      ]);
      if (!mounted) {
        return;
      }
      final sessions = results[0] as List<SessionSummary>;
      final project = results[1] as ProjectSummary;
      setState(() {
        _sessions = sessions;
        _project = project;
        final availableCount = sessions.length;
        _visibleCount = availableCount == 0
            ? 0
            : availableCount < _pageSize
                ? availableCount
                : previousVisibleCount;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    }
  }

  void _scheduleSearchQueryUpdate(String value) {
    _searchDebounceTimer?.cancel();
    _searchDebounceTimer = Timer(_searchDebounceDuration, () {
      if (!mounted) {
        return;
      }
      setState(() {
        _searchQuery = value.trim().toLowerCase();
        _visibleCount = _pageSize;
      });
    });
  }

  void _clearSearchQuery() {
    _searchDebounceTimer?.cancel();
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _visibleCount = _pageSize;
    });
  }

  Future<void> _reloadSessions() {
    return _loadSessions(forceRefresh: true);
  }

  Widget _buildRuntimeEntry(BuildContext context) => ProjectRuntimeStatusStrip(
        client: _client,
        projectId: _project.id,
        showWhenEmpty: true,
        flat: true,
        openProject: (id) => ProjectRuntimeScreen.open(context, _client, id),
      );

  Widget _buildGitInfoRow(
    String branch,
    ProjectGitStatus? status,
    Brightness brightness,
  ) {
    final l10n = context.l10n;
    final statusColor = status == ProjectGitStatus.dirty
        ? AppColors.warningFor(brightness)
        : AppColors.successFor(brightness);
    final statusLabel =
        status == ProjectGitStatus.dirty ? l10n.gitDirty : l10n.gitClean;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.source_outlined,
          size: 12,
          color: AppColors.mutedSoftFor(brightness),
        ),
        const SizedBox(width: AppSpacing.micro),
        Flexible(
          child: Text(
            branch,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontFamily: AppTheme.bodyFontFamily,
                  fontFamilyFallback: AppTheme.monoFontFamilyFallback,
                  color: AppColors.mutedSoftFor(brightness),
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
        if (status != null) ...[
          const SizedBox(width: AppSpacing.compact),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.micro,
              vertical: 1,
            ),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
            ),
            child: Text(
              statusLabel,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: statusColor,
              ),
            ),
          ),
        ],
      ],
    );
  }

  String _formatSessionUpdatedAt(DateTime value) {
    final local = value.toLocal();
    String pad(int number) => number.toString().padLeft(2, '0');
    return '${local.year}-${pad(local.month)}-${pad(local.day)} '
        '${pad(local.hour)}:${pad(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    if (ModalRoute.isCurrentOf(context) == true) {
      _client.recordProjectVisit(_project.id);
    }
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final sessions = (_sessions ?? const <SessionSummary>[]).map((session) {
      final current = _client.peekSessionById(session.id);
      return current == null || current.title == session.title
          ? session
          : session.copyWith(title: current.title);
    }).toList();
    final filteredSessions = _filteredSessions(sessions);
    final visibleSessions = _visibleSessions(filteredSessions);
    final desktopSidebarCollapsed =
        appSettingsController.settings.desktopNavigationCollapsed;
    return DesktopRouteShortcuts(
      actions: {DesktopShortcutAction.newSession: _createSession},
      child: AppNavigationScaffold(
        client: _client,
        backgroundColor: AppColors.boardFor(brightness),
        activeRoute: AppRouteKind.project,
        activeProjectId: _project.id,
        desktopBreakpoint: AppResponsiveLayout.desktopBreakpoint,
        desktopSidebarWidth: AppResponsiveLayout.desktopSidebarWidth,
        desktopSidebarCollapsedWidth:
            AppResponsiveLayout.desktopSidebarCollapsedWidth,
        desktopSidebarCollapsed: desktopSidebarCollapsed,
        onToggleDesktopSidebar: _toggleDesktopSidebarCollapsed,
        onNavigateHome: () => Navigator.of(context).popUntil(
          (route) => route.settings.name == AppRoutes.home || route.isFirst,
        ),
        onNavigateProjects: () =>
            Navigator.of(context).pushNamed(AppRoutes.projects),
        onNavigateSettings: () =>
            Navigator.of(context).pushNamed(AppRoutes.settings),
        onOpenProject: (project) {
          Navigator.of(context).pushNamed(
            AppRoutes.project(project.id),
            arguments: project,
          );
        },
        onOpenSession: (session) {
          debugPrint(
            '[nav] project rail open session id=${session.id} '
            'project=${session.projectId} title=${session.title}',
          );
          Navigator.of(context).pushNamed(
            AppRoutes.session(session.projectId, session.id),
            arguments: session,
          );
        },
        onNewSession: _createSession,
        onNewSessionForProject: _createSessionForRecentProject,
        onNewSessionForSession: _createSessionForRecentSession,
        agentLabelFor: _client.agentLabelFor,
        bodyBuilder: (context, useDesktop, constraints) {
          final header = appPageHeader(
            context,
            title: Text(_project.name,
                maxLines: 1, overflow: TextOverflow.ellipsis),
            primary: false,
            actions: [
              OpenNavigationButton(onPressed: Scaffold.of(context).openDrawer),
            ],
          );
          return Column(
            children: [
              if (!useDesktop)
                SizedBox(height: header.preferredSize.height, child: header),
              Expanded(
                child: Stack(
                  children: [
                    RefreshIndicator(
                      onRefresh: _reloadSessions,
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          useDesktop ? 32 : 20,
                          useDesktop ? 32 : 20,
                          useDesktop ? 32 : 20,
                          AppSpacing.section,
                        ),
                        child: _buildProjectContent(
                          context,
                          desktop: useDesktop,
                          sessions: sessions,
                          filteredSessions: filteredSessions,
                          visibleSessions: visibleSessions,
                        ),
                      ),
                    ),
                    if (_isRefreshing)
                      const Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: IgnorePointer(
                          child: LinearProgressIndicator(
                            minHeight: _progressMinHeight,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _toggleDesktopSidebarCollapsed() async {
    await toggleDesktopNavigationCollapsed();
    if (!mounted) {
      return;
    }
    setState(() {});
  }

  Widget _buildProjectContent(
    BuildContext context, {
    required bool desktop,
    required List<SessionSummary> sessions,
    required List<SessionSummary> filteredSessions,
    required List<SessionSummary> visibleSessions,
  }) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final zenMode = DesktopShortcutScope.zenModeOf(context);
    final newSession = FilledButton.icon(
      onPressed: _createSession,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.assistantActionFor(theme.brightness),
        foregroundColor: theme.brightness == Brightness.dark
            ? AppColors.desktopContentFor(theme.brightness)
            : Colors.white,
      ),
      icon: const Icon(Icons.add_rounded, size: 18),
      label: Text(l10n.newSession),
    );
    final projectLocation = Wrap(
      spacing: AppSpacing.compact,
      runSpacing: AppSpacing.micro,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(_project.rootPath, style: theme.textTheme.bodyMedium),
        if (_project.gitBranch case final branch?)
          _buildGitInfoRow(branch, _project.gitStatus, theme.brightness),
      ],
    );
    return Center(
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(maxWidth: AppSpacing.workspaceContentMaxWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (desktop)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: zenMode
                        ? const SizedBox.shrink()
                        : Text(_project.name,
                            style: theme.textTheme.headlineMedium),
                  ),
                  const SizedBox(width: AppSpacing.block),
                  newSession,
                ],
              ),
            if (!zenMode) projectLocation,
            if (!desktop) ...[
              const SizedBox(height: AppSpacing.stack),
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: newSession),
            ],
            const SizedBox(height: AppSpacing.section),
            Text(l10n.projectDesk, style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.micro),
            _buildRuntimeEntry(context),
            const Divider(height: 1),
            ListTile(
              minTileHeight: 52,
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.acceptanceTitle),
              trailing: const Icon(Icons.chevron_right_rounded, size: 18),
              onTap: _openAcceptance,
            ),
            const Divider(height: 1),
            _buildAiApprovalSettingsRow(context),
            const SizedBox(height: AppSpacing.section),
            Text(l10n.recentSessionsTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.stack),
            _buildSearchSection(context),
            const SizedBox(height: AppSpacing.compact),
            _buildSessionsSection(
              context,
              sessions: sessions,
              filteredSessions: filteredSessions,
              visibleSessions: visibleSessions,
            ),
          ],
        ),
      ),
    );
  }

  void _openAcceptance() {
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => AcceptanceScreen(
            client: _client, projectId: widget.project.id, automatic: false)));
  }

  Widget _buildSearchSection(BuildContext context) {
    final l10n = context.l10n;
    return _buildSearchBar(
      context,
      controller: _searchController,
      focusNode: _searchFocusNode,
      hintText: l10n.searchSessions,
      onChanged: (value) {
        _scheduleSearchQueryUpdate(value);
      },
      onClear: _clearSearchQuery,
    );
  }

  Widget _buildSessionsSection(
    BuildContext context, {
    required List<SessionSummary> sessions,
    required List<SessionSummary> filteredSessions,
    required List<SessionSummary> visibleSessions,
  }) {
    final l10n = context.l10n;
    final brightness = Theme.of(context).brightness;
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.only(top: AppSpacing.compact),
        child: _ProjectSessionListSkeleton(
          key: Key('project-sessions-skeleton'),
        ),
      );
    }
    if (_error != null && (_sessions == null || _sessions!.isEmpty)) {
      return _ProjectErrorCard(
        message: l10n.loadSessionsFailed('$_error'),
        onRetry: _reloadSessions,
      );
    }
    if (_sessions == null || _sessions!.isEmpty) {
      return _ProjectEmptyCard(
        onCreateSession: _createSession,
      );
    }
    if (filteredSessions.isEmpty) {
      return const _ProjectSearchEmptyCard();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...visibleSessions.map(
          (session) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (session != visibleSessions.first) const Divider(height: 1),
              _SessionSummaryCard(
                key: ValueKey(session.id),
                autofocus: session.id == visibleSessions.first.id,
                session: session,
                statusLabel: _statusLabel(session.status),
                statusColor: _statusColor(session.status, brightness),
                forkSourceLabel: _forkSourceLabel(session, sessions),
                updatedAtLabel: _formatSessionUpdatedAt(session.updatedAt),
                onTap: () async {
                  debugPrint(
                    '[nav] project list open session id=${session.id} '
                    'project=${session.projectId} title=${session.title}',
                  );
                  await Navigator.of(context).pushNamed(
                    AppRoutes.session(_project.id, session.id),
                    arguments: session,
                  );
                  if (!mounted) {
                    return;
                  }
                  unawaited(_reloadSessions());
                },
              ),
            ],
          ),
        ),
        if (_shouldShowLoadMore(filteredSessions))
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.micro),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () {
                  setState(() {
                    _visibleCount += _pageSize;
                  });
                },
                child: Text(l10n.loadMoreSessionsLabel),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAiApprovalSettingsRow(BuildContext context) => ListTile(
        key: const Key('project-ai-approval-prompt-entry'),
        minTileHeight: 52,
        contentPadding: EdgeInsets.zero,
        title: Text(context.l10n.projectAiApprovalPrompt),
        trailing: const Icon(Icons.chevron_right_rounded, size: 18),
        onTap: () => showProjectAiApprovalPromptDialog(
          context,
          client: _client,
          projectId: _project.id,
        ),
      );

  Widget _buildSearchBar(
    BuildContext context, {
    required TextEditingController controller,
    required FocusNode focusNode,
    required String hintText,
    required ValueChanged<String> onChanged,
    required VoidCallback onClear,
  }) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    return AppCard(
      flat: true,
      color: AppColors.panelDeepFor(brightness),
      padding: EdgeInsets.zero,
      borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
      child: SizedBox(
        height: 40,
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.only(
                  left: AppSpacing.insetWide,
                  right: AppSpacing.insetWide,
                ),
                child: Center(
                  child: TextField(
                    key: const Key('project-session-search-field'),
                    focusNode: focusNode,
                    controller: controller,
                    onChanged: onChanged,
                    cursorColor: theme.colorScheme.onSurface,
                    decoration: InputDecoration(
                      hintText: hintText,
                      hintStyle: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.mutedFor(brightness),
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      isDense: true,
                      filled: false,
                      contentPadding: EdgeInsets.zero,
                    ),
                    textAlignVertical: TextAlignVertical.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: AppSpacing.tileX,
              top: 0,
              bottom: 0,
              child: IgnorePointer(
                child: Center(
                  child: Icon(
                    Icons.search_rounded,
                    size: 14,
                    color: AppColors.mutedFor(brightness),
                  ),
                ),
              ),
            ),
            if (controller.text.isNotEmpty)
              Positioned(
                right: AppSpacing.compact,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _SearchClearButton(
                    onTap: onClear,
                    iconColor: AppColors.mutedFor(brightness),
                    hoverColor: AppColors.textSoftFor(brightness),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _createSession() => startNewSessionFlow(
        context,
        client: _client,
        projectId: _project.id,
        onSessionClosed: _reloadSessions,
      );

  Future<void> _createSessionForRecentProject(ProjectSummary project) async {
    if (project.id == _project.id) {
      await _createSession();
      return;
    }
    await startNewSessionFlow(
      context,
      client: _client,
      projectId: project.id,
    );
  }

  Future<void> _createSessionForRecentSession(SessionSummary session) async {
    await startNewSessionFlow(
      context,
      client: _client,
      projectId: session.projectId,
    );
  }

  String _statusLabel(SessionStatus status) {
    switch (status) {
      case SessionStatus.idle:
        return context.l10n.sessionStatusIdle;
      case SessionStatus.running:
        return context.l10n.sessionStatusRunning;
      case SessionStatus.awaitingApproval:
        return context.l10n.sessionStatusAwaitingApproval;
      case SessionStatus.interrupted:
        return context.l10n.sessionStatusInterrupted;
      case SessionStatus.waiting:
        return context.l10n.sessionStatusWaiting;
      case SessionStatus.failed:
        return context.l10n.sessionStatusFailed;
    }
  }

  Color _statusColor(SessionStatus status, Brightness brightness) {
    switch (status) {
      case SessionStatus.idle:
        return AppColors.successFor(brightness);
      case SessionStatus.running:
        return AppColors.primaryFor(brightness);
      case SessionStatus.awaitingApproval:
        return AppColors.warningFor(brightness);
      case SessionStatus.interrupted:
        return AppColors.mutedFor(brightness);
      case SessionStatus.waiting:
        return AppColors.mutedFor(brightness);
      case SessionStatus.failed:
        return AppColors.errorFor(brightness);
    }
  }

  List<SessionSummary> _filteredSessions(List<SessionSummary> sessions) {
    final query = _searchQuery;
    if (query.isEmpty) {
      return sessions;
    }
    return sessions.where((session) {
      final haystack = '${session.title} ${session.lastMessagePreview ?? ''} '
              '${_client.agentLabelFor(session.agentId)}'
          .toLowerCase();
      return haystack.contains(query);
    }).toList(growable: false);
  }

  List<SessionSummary> _visibleSessions(List<SessionSummary> sessions) {
    if (_searchQuery.isNotEmpty) {
      return sessions;
    }
    return sessions.take(_visibleCount).toList(growable: false);
  }

  bool _shouldShowLoadMore(List<SessionSummary> sessions) {
    return _searchQuery.isEmpty && sessions.length > _visibleCount;
  }

  String? _forkSourceLabel(
    SessionSummary session,
    List<SessionSummary> sessions,
  ) {
    final sourceId = session.forkedFromSessionId;
    if (sourceId == null || sourceId.isEmpty) {
      return null;
    }
    final sourceSession = sessions
        .where((candidate) => candidate.id == sourceId)
        .cast<SessionSummary?>()
        .firstOrNull;
    final sourceTitle = sourceSession?.title.trim();
    final source = sourceTitle != null && sourceTitle.isNotEmpty
        ? sourceTitle
        : _shortSessionId(sourceId);
    return context.l10n.forkedFromSession(source);
  }

  String _shortSessionId(String sessionId) {
    if (sessionId.length <= 12) {
      return sessionId;
    }
    return '${sessionId.substring(0, 8)}...';
  }
}

class _SessionSummaryCard extends StatelessWidget {
  const _SessionSummaryCard({
    super.key,
    required this.autofocus,
    required this.session,
    required this.statusLabel,
    required this.statusColor,
    required this.forkSourceLabel,
    required this.updatedAtLabel,
    required this.onTap,
  });

  final bool autofocus;
  final SessionSummary session;
  final String statusLabel;
  final Color statusColor;
  final String? forkSourceLabel;
  final String updatedAtLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final theme = Theme.of(context);

    return Focus(
      canRequestFocus: false,
      onKeyEvent: (node, event) {
        if (HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed ||
            HardwareKeyboard.instance.isAltPressed) {
          return KeyEventResult.ignored;
        }
        final key = event.logicalKey;
        if (key != LogicalKeyboardKey.arrowUp &&
            key != LogicalKeyboardKey.arrowDown) {
          return KeyEventResult.ignored;
        }
        if (event is KeyDownEvent || event is KeyRepeatEvent) {
          final siblings = node.parent?.traversalDescendants
                  .where((candidate) =>
                      candidate.canRequestFocus &&
                      candidate.context?.findAncestorWidgetOfExactType<
                              _SessionSummaryCard>() !=
                          null)
                  .toList() ??
              [];
          final current =
              siblings.indexWhere((candidate) => candidate.hasPrimaryFocus);
          final next = current + (key == LogicalKeyboardKey.arrowDown ? 1 : -1);
          if (current >= 0 && next >= 0 && next < siblings.length) {
            siblings[next].requestFocus();
            final targetContext = siblings[next].context;
            if (targetContext != null) {
              Scrollable.ensureVisible(targetContext);
            }
          }
        }
        return KeyEventResult.handled;
      },
      child: AppCard(
        autofocus: autofocus,
        flat: true,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.tileY),
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(
                          session.title,
                          style: textTheme.bodyLarge,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.compact),
                      Expanded(
                        child: Text(
                          statusLabel,
                          textAlign: TextAlign.end,
                          style:
                              textTheme.bodySmall?.copyWith(color: statusColor),
                        ),
                      ),
                      if (session.status == SessionStatus.awaitingApproval ||
                          session.unreadCount > 0) ...[
                        const SizedBox(width: AppSpacing.textTight),
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color:
                                session.status == SessionStatus.awaitingApproval
                                    ? AppColors.warningFor(theme.brightness)
                                    : AppColors.accentBlueFor(theme.brightness),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.textTight),
                  Text(
                    '${bridgeClient.agentLabelFor(session.agentId)} · $updatedAtLabel',
                    style: textTheme.bodySmall,
                  ),
                  if (session.lastMessagePreview?.trim().isNotEmpty ==
                      true) ...[
                    const SizedBox(height: AppSpacing.textTight),
                    Text(
                      CodexFileCitationSyntax.plainText(
                          session.lastMessagePreview!),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(fontSize: 10),
                    ),
                  ],
                  if (forkSourceLabel != null) ...[
                    const SizedBox(height: AppSpacing.textTight),
                    _ForkSourceLabel(label: forkSourceLabel!),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.compact),
            const Icon(Icons.chevron_right_rounded, size: 18),
          ],
        ),
      ),
    );
  }
}

class _ForkSourceLabel extends StatelessWidget {
  const _ForkSourceLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.call_split_rounded,
          size: 12,
          color: AppColors.mutedSoftFor(brightness),
        ),
        const SizedBox(width: AppSpacing.micro),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.mutedSoftFor(brightness),
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
      ],
    );
  }
}

class _ProjectSessionListSkeleton extends StatelessWidget {
  const _ProjectSessionListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: const [
        _ProjectSessionCardSkeleton(),
        SizedBox(height: AppSpacing.compact),
        _ProjectSessionCardSkeleton(),
        SizedBox(height: AppSpacing.compact),
        _ProjectSessionCardSkeleton(),
        SizedBox(height: AppSpacing.compact),
        _ProjectSessionCardSkeleton(),
      ],
    );
  }
}

class _ProjectSessionCardSkeleton extends StatelessWidget {
  const _ProjectSessionCardSkeleton();

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return AppSkeletonCard(
      padding: AppSpacing.tilePadding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: AppSpacing.stackTight,
            height: AppSpacing.section,
            margin: const EdgeInsets.only(top: AppSpacing.textStack),
            decoration: BoxDecoration(
              color: AppColors.skeletonHighlightFor(brightness),
              borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
            ),
          ),
          const SizedBox(width: AppSpacing.tileY),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: AppSkeletonBlock(height: 12)),
                    SizedBox(width: AppSpacing.tileY),
                    AppSkeletonBlock(width: 60, height: 9),
                  ],
                ),
                SizedBox(height: AppSpacing.textTight),
                AppSkeletonBlock(width: 180, height: 9),
                SizedBox(height: AppSpacing.textTight),
                AppSkeletonBlock(height: 10),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProjectErrorCard extends StatelessWidget {
  const _ProjectErrorCard({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Container(
      padding: AppSpacing.blockPadding,
      decoration: BoxDecoration(
        color: AppColors.errorBgFor(brightness),
        borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
        border: Border.all(color: AppColors.errorBorderFor(brightness)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CopyableMessage(
            message: message,
            copyLabel: context.l10n.copy,
            copiedLabel: context.l10n.copied,
            backgroundColor: AppColors.errorBgFor(brightness),
            borderColor: AppColors.errorBorderFor(brightness),
            iconColor: AppColors.errorIconFor(brightness),
            textColor: AppColors.errorTextFor(brightness),
          ),
          const SizedBox(height: AppSpacing.stack),
          FilledButton(onPressed: onRetry, child: Text(context.l10n.retry)),
        ],
      ),
    );
  }
}

class _ProjectEmptyCard extends StatelessWidget {
  const _ProjectEmptyCard({required this.onCreateSession});

  final Future<void> Function() onCreateSession;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Container(
      padding: AppSpacing.blockPadding,
      decoration: BoxDecoration(
        color: AppColors.panelDeepFor(brightness),
        borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
        border: Border.all(color: AppColors.outlineFor(brightness)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.noSessionsYet),
          const SizedBox(height: AppSpacing.compact),
          Text(
            context.l10n.noSessionsHelp,
            style: TextStyle(
              color: AppColors.mutedSoftFor(brightness),
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppSpacing.stack),
          FilledButton(
            onPressed: onCreateSession,
            child: Text(context.l10n.newSession),
          ),
        ],
      ),
    );
  }
}

class _ProjectSearchEmptyCard extends StatelessWidget {
  const _ProjectSearchEmptyCard();

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Container(
      padding: AppSpacing.blockPadding,
      decoration: BoxDecoration(
        color: AppColors.panelDeepFor(brightness),
        borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
        border: Border.all(color: AppColors.outlineFor(brightness)),
      ),
      child: Text(
        context.l10n.noSessionsMatched,
        style: TextStyle(
          color: AppColors.mutedSoftFor(brightness),
          height: 1.4,
        ),
      ),
    );
  }
}

class _SearchClearButton extends StatefulWidget {
  const _SearchClearButton({
    required this.onTap,
    required this.iconColor,
    required this.hoverColor,
  });

  final VoidCallback onTap;
  final Color iconColor;
  final Color hoverColor;

  @override
  State<_SearchClearButton> createState() => _SearchClearButtonState();
}

class _SearchClearButtonState extends State<_SearchClearButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() {
          _hovered = true;
        });
      },
      onExit: (_) {
        setState(() {
          _hovered = false;
        });
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.controlTight),
          child: Icon(
            Icons.close_rounded,
            size: 16,
            color: _hovered ? widget.hoverColor : widget.iconColor,
          ),
        ),
      ),
    );
  }
}
