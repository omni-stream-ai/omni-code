import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../l10n/generated/app_localizations.dart';
import 'app_routes.dart';
import 'bridge_client.dart';
import 'l10n/app_locale.dart';
import 'models.dart';
import 'providers/api_providers.dart';
import 'responsive/app_responsive_layout.dart';
import 'screens/project_detail_screen.dart';
import 'screens/session_detail_screen.dart';
import 'screens/home_screen.dart';
import 'screens/model_provider_screen.dart';
import 'screens/pi_plugins_screen.dart';
import 'screens/plugin_center_screen.dart';
import 'screens/acceptance_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/scheduled_tasks_screen.dart';
import 'screens/statistics_screen.dart';
import 'screens/keyboard_shortcuts_screen.dart';
import 'shortcuts/app_desktop_shortcuts.dart';
import 'screens/speech_settings_screen.dart';
import 'services/notification_service.dart';
import 'services/session_event_service.dart';
import 'theme/app_colors.dart';
import 'theme/app_spacing.dart';
import 'theme/app_theme.dart';
import 'settings/app_settings.dart';
import 'widgets/app_skeleton.dart';
import 'widgets/desktop_window_appearance.dart';
import 'widgets/session_cache_scope.dart';
import 'widgets/device_request_reminders.dart';
import 'services/local_bridge_setup.dart';

class OmniCodeApp extends StatefulWidget {
  const OmniCodeApp({super.key});

  @override
  State<OmniCodeApp> createState() => _OmniCodeAppState();
}

class _OmniCodeAppState extends State<OmniCodeApp> {
  final _desktopShortcutObserver = DesktopShortcutNavigatorObserver();
  final SentryNavigatorObserver _sentryNavigatorObserver =
      SentryNavigatorObserver();
  int? _compatibilityRevision;
  Timer? _automaticAnalysisRetry;

  @override
  void initState() {
    super.initState();
    appSettingsController.addListener(_refreshBridgeCompatibility);
    _refreshBridgeCompatibility();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      notificationService.flushPendingNavigation();
      sessionEventService.start();
    });
  }

  void _refreshBridgeCompatibility() {
    final revision = bridgeClient.connectionRevision;
    if (revision == _compatibilityRevision) return;
    _compatibilityRevision = revision;
    unawaited(bridgeClient.refreshCompatibility());
    _automaticAnalysisRetry?.cancel();
    unawaited(_syncAutomaticAnalysis(revision));
  }

  Future<void> _syncAutomaticAnalysis(int revision) async {
    if (!mounted ||
        revision != bridgeClient.connectionRevision ||
        appSettingsController.loadFailed) {
      return;
    }
    try {
      await bridgeClient.setAutomaticTaskAnalysis(
        appSettingsController.settings.autoTaskAnalysisEnabled,
        initializeOnly: true,
      );
    } catch (error) {
      if (mounted &&
          revision == bridgeClient.connectionRevision &&
          BridgeClient.isWorkspaceAgentConnectionError(error)) {
        _automaticAnalysisRetry = Timer(const Duration(seconds: 15),
            () => unawaited(_syncAutomaticAnalysis(revision)));
      }
    }
  }

  @override
  void dispose() {
    appSettingsController.removeListener(_refreshBridgeCompatibility);
    _automaticAnalysisRetry?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appSettingsController,
      builder: (context, _) {
        final locale = localeFromSetting(
          appSettingsController.settings.appLanguage,
        );
        final themeMode = switch (appSettingsController.settings.themeMode) {
          AppThemeModeSetting.system => ThemeMode.system,
          AppThemeModeSetting.light => ThemeMode.light,
          AppThemeModeSetting.dark => ThemeMode.dark,
        };
        return MaterialApp(
          onGenerateTitle: (context) => context.l10n.appTitle,
          debugShowCheckedModeBanner: false,
          navigatorKey: notificationService.navigatorKey,
          navigatorObservers: [
            _desktopShortcutObserver,
            sessionEventService,
            _sentryNavigatorObserver,
          ],
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          builder: (context, child) {
            final theme = Theme.of(context);
            final useDesktop = AppResponsiveLayout.isDesktopWidth(
              MediaQuery.sizeOf(context).width,
            );
            return Theme(
              data: useDesktop ? AppTheme.desktopContent(theme) : theme,
              child: SessionCacheScope(
                notifier: bridgeClient.sessionCacheRevision,
                child: AppDesktopShortcuts(
                  navigatorKey: notificationService.navigatorKey,
                  observer: _desktopShortcutObserver,
                  child: DesktopWindowAppearance(
                    child: DeviceRequestReminders(
                      navigatorKey: notificationService.navigatorKey,
                      access: localDeviceAccess(),
                      child: child ?? const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            );
          },
          onGenerateInitialRoutes: _generateInitialRoutes,
          onGenerateRoute: _buildRoute,
          onUnknownRoute: _buildUnknownRoute,
        );
      },
    );
  }

  List<Route<dynamic>> _generateInitialRoutes(String initialRouteName) {
    return <Route<dynamic>>[
      if (AppRoutes.parse(initialRouteName).kind != AppRouteKind.home)
        _resolveRoute(const RouteSettings(name: AppRoutes.home)),
      _resolveRoute(RouteSettings(name: initialRouteName)),
    ];
  }

  Route<dynamic> _buildRoute(RouteSettings settings) {
    return _resolveRoute(settings);
  }

  Route<dynamic> _buildUnknownRoute(RouteSettings settings) {
    return _pageRoute(
      settings,
      Builder(
          builder: (context) => _RouteStateScreen(
                title: context.l10n.appTitle,
                message:
                    context.l10n.unknownRoute(settings.name ?? AppRoutes.home),
              )),
    );
  }

  Route<dynamic> _resolveRoute(RouteSettings settings) {
    if (settings.name == KeyboardShortcutsScreen.routeName) {
      return _pageRoute(settings, const KeyboardShortcutsScreen());
    }
    final arguments = settings.arguments;
    if (settings.name == ProjectDetailScreen.routeName &&
        arguments is ProjectSummary) {
      return _pageRoute(
        settings,
        ProjectDetailScreen(project: arguments),
      );
    }
    if (settings.name == SessionDetailScreen.routeName &&
        arguments is SessionSummary) {
      return _pageRoute(
        settings,
        SessionDetailScreen(session: arguments),
      );
    }
    if (settings.name == SpeechSettingsScreen.routeName) {
      return _pageRoute(settings, const SpeechSettingsScreen());
    }
    if (settings.name == ModelProviderScreen.routeName) {
      return _pageRoute(settings, const ModelProviderScreen());
    }
    if (settings.name == AcceptanceScreen.routeName) {
      return _pageRoute(settings, const AcceptanceScreen());
    }
    if (settings.name == PiPluginsScreen.routeName) {
      return _pageRoute(settings, const PiPluginsScreen());
    }

    final match = AppRoutes.parse(settings.name);
    switch (match.kind) {
      case AppRouteKind.home:
        return _pageRoute(settings, const HomeScreen());
      case AppRouteKind.settings:
        return _pageRoute(
          settings,
          SettingsScreen(
            openDirectAddress: settings.arguments == SettingsEntry.directAddress,
          ),
        );
      case AppRouteKind.scheduledTasks:
        return _pageRoute(settings, ScheduledTasksScreen(client: bridgeClient));
      case AppRouteKind.statistics:
        return _pageRoute(settings, StatisticsScreen(client: bridgeClient));
      case AppRouteKind.plugins:
        return _pageRoute(settings, PluginCenterScreen(client: bridgeClient));
      case AppRouteKind.projects:
        return _pageRoute(settings, const ProjectsScreen());
      case AppRouteKind.project:
        final projectId = match.projectId!;
        if (arguments is ProjectSummary && arguments.id == projectId) {
          return _pageRoute(
            settings,
            ProjectDetailScreen(project: arguments),
          );
        }
        return _pageRoute(
          settings,
          _ProjectRouteLoaderScreen(projectId: projectId),
        );
      case AppRouteKind.session:
        final projectId = match.projectId!;
        final sessionId = match.sessionId!;
        if (arguments is SessionSummary &&
            arguments.projectId == projectId &&
            arguments.id == sessionId) {
          return _pageRoute(
            settings,
            SessionDetailScreen(session: arguments),
          );
        }
        return _pageRoute(
          settings,
          _SessionRouteLoaderScreen(
            projectId: projectId,
            sessionId: sessionId,
          ),
        );
      case AppRouteKind.unknown:
        return _buildUnknownRoute(settings);
    }
  }

  MaterialPageRoute<void> _pageRoute(RouteSettings settings, Widget child) {
    return MaterialPageRoute<void>(
      settings: settings,
      builder: (_) => child,
    );
  }
}

class _ProjectRouteLoaderScreen extends ConsumerWidget {
  const _ProjectRouteLoaderScreen({required this.projectId});

  final String projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(projectProvider(projectId)).when(
          loading: () => _RouteStateScreen(
            title: context.l10n.projectsTitle,
            progress: true,
          ),
          error: (error, _) => _RouteStateScreen(
            title: context.l10n.projectsTitle,
            message: context.l10n.loadProjectsFailed(error),
            onRetry: () => ref.invalidate(projectProvider(projectId)),
          ),
          data: (project) => ProjectDetailScreen(project: project),
        );
  }
}

class _SessionRouteLoaderScreen extends ConsumerWidget {
  const _SessionRouteLoaderScreen({
    required this.projectId,
    required this.sessionId,
  });

  final String projectId;
  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (projectId: projectId, sessionId: sessionId);
    return ref.watch(sessionProvider(key)).when(
          loading: () => _RouteStateScreen(
            title: context.l10n.sessionsTitle,
            progress: true,
          ),
          error: (error, _) => _RouteStateScreen(
            title: context.l10n.sessionsTitle,
            message: context.l10n.loadSessionsFailed(error),
            onRetry: () => ref.invalidate(sessionProvider(key)),
          ),
          data: (session) => SessionDetailScreen(session: session),
        );
  }
}

class _RouteStateScreen extends StatelessWidget {
  const _RouteStateScreen({
    required this.title,
    this.message,
    this.onRetry,
    this.progress = false,
  });

  final String title;
  final String? message;
  final VoidCallback? onRetry;
  final bool progress;

  @override
  Widget build(BuildContext context) {
    if (progress) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const _RouteLoadingSkeleton(key: Key('route-loading-skeleton')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (message != null) ...[
                  Text(
                    message!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(height: 1.5),
                  ),
                  if (onRetry != null) ...[
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: onRetry,
                      child: Text(context.l10n.retry),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RouteLoadingSkeleton extends StatelessWidget {
  const _RouteLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final useDesktop = AppResponsiveLayout.isDesktopWidth(
      MediaQuery.sizeOf(context).width,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: useDesktop ? null : AppColors.boardGradientFor(brightness),
      ),
      child: ListView(
        padding: AppSpacing.screenPadding,
        children: const [
          AppSkeletonBlock(width: 160, height: 26),
          SizedBox(height: AppSpacing.compact),
          AppSkeletonBlock(width: 220, height: 10),
          SizedBox(height: AppSpacing.section),
          AppSkeletonCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppSkeletonBlock(width: 104, height: 10),
                SizedBox(height: AppSpacing.compact),
                AppSkeletonBlock(height: 12),
                SizedBox(height: AppSpacing.textStack),
                AppSkeletonBlock(width: 180, height: 10),
              ],
            ),
          ),
          SizedBox(height: AppSpacing.compact),
          AppSkeletonCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppSkeletonBlock(height: 12),
                SizedBox(height: AppSpacing.textStack),
                AppSkeletonBlock(height: 10),
                SizedBox(height: AppSpacing.textStack),
                AppSkeletonBlock(width: 140, height: 10),
              ],
            ),
          ),
          SizedBox(height: AppSpacing.compact),
          AppSkeletonCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppSkeletonBlock(height: 12),
                SizedBox(height: AppSpacing.textStack),
                AppSkeletonBlock(width: 200, height: 10),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
