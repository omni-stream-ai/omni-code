enum AppRouteKind {
  home,
  settings,
  statistics,
  scheduledTasks,
  plugins,
  projects,
  project,
  session,
  unknown
}

enum SettingsEntry { directAddress }

class AppRouteMatch {
  const AppRouteMatch._({
    required this.kind,
    this.projectId,
    this.sessionId,
  });

  const AppRouteMatch.home() : this._(kind: AppRouteKind.home);

  const AppRouteMatch.settings() : this._(kind: AppRouteKind.settings);

  const AppRouteMatch.statistics()
      : this._(kind: AppRouteKind.statistics);

  const AppRouteMatch.scheduledTasks()
      : this._(kind: AppRouteKind.scheduledTasks);

  const AppRouteMatch.plugins() : this._(kind: AppRouteKind.plugins);

  const AppRouteMatch.projects() : this._(kind: AppRouteKind.projects);

  const AppRouteMatch.project(String projectId)
      : this._(kind: AppRouteKind.project, projectId: projectId);

  const AppRouteMatch.session({
    required String projectId,
    required String sessionId,
  }) : this._(
          kind: AppRouteKind.session,
          projectId: projectId,
          sessionId: sessionId,
        );

  const AppRouteMatch.unknown() : this._(kind: AppRouteKind.unknown);

  final AppRouteKind kind;
  final String? projectId;
  final String? sessionId;
}

abstract final class AppRoutes {
  static const home = '/';
  static const settings = '/settings';
  static const statistics = '/statistics';
  static const scheduledTasks = '/scheduled-tasks';
  static const plugins = '/plugins';
  static const projects = '/projects';
  static const sessions = 'sessions';

  static String project(String projectId) {
    return '$projects/${Uri.encodeComponent(projectId)}';
  }

  static String session(String projectId, String sessionId) {
    return '${project(projectId)}/${Uri.encodeComponent(sessionId)}';
  }

  static AppRouteMatch parse(String? location) {
    final rawLocation = location?.trim();
    if (rawLocation == null || rawLocation.isEmpty) {
      return const AppRouteMatch.home();
    }

    final uri = Uri.tryParse(rawLocation);
    if (uri == null) {
      return const AppRouteMatch.unknown();
    }

    final path = uri.path.isEmpty ? home : uri.path;
    final segments = uri.pathSegments.toList();
    if (path == home || segments.isEmpty) {
      return const AppRouteMatch.home();
    }

    if (path == settings) {
      return const AppRouteMatch.settings();
    }

    if (path == statistics) {
      return const AppRouteMatch.statistics();
    }

    if (path == scheduledTasks) {
      return const AppRouteMatch.scheduledTasks();
    }

    if (path == plugins) {
      return const AppRouteMatch.plugins();
    }

    if (segments.length == 1 && segments.first == 'projects') {
      return const AppRouteMatch.projects();
    }

    if (segments.length == 2 && segments.first == 'projects') {
      return AppRouteMatch.project(segments[1]);
    }

    if (segments.length == 3 && segments.first == 'projects') {
      return AppRouteMatch.session(
        projectId: segments[1],
        sessionId: segments[2],
      );
    }

    if (segments.length == 4 &&
        segments.first == 'projects' &&
        segments[2] == sessions) {
      return AppRouteMatch.session(
        projectId: segments[1],
        sessionId: segments[3],
      );
    }

    return const AppRouteMatch.unknown();
  }
}
