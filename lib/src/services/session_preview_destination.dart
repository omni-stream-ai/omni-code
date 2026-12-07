import 'session_file_access.dart';

class SessionPreviewDestination {
  const SessionPreviewDestination(
      {required this.path,
      required this.sessionId,
      required this.projectId,
      this.fragment = '',
      this.source = false,
      this.scrollOffset = 0,
      this.absoluteCitation = false});

  factory SessionPreviewDestination.forFile(
    SessionFileAccess access, {
    String fragment = '',
    bool source = false,
    double scrollOffset = 0,
  }) =>
      SessionPreviewDestination(
        path: access.absoluteCitation ? access.path : access.displayPath,
        sessionId: access.sessionId!,
        projectId: access.projectId!,
        fragment: fragment,
        source: source,
        scrollOffset: scrollOffset,
        absoluteCitation: access.absoluteCitation,
      );

  static const route = '/file-preview';
  final String path, sessionId, projectId, fragment;
  final bool source, absoluteCitation;
  final double scrollOffset;

  Uri toUri() => Uri(path: route, queryParameters: {
        'view': 'session-file',
        'path': path,
        'session': sessionId,
        'project': projectId,
        if (fragment.isNotEmpty) 'fragment': fragment,
        if (source) 'source': '1',
        if (scrollOffset > 0) 'scroll': scrollOffset.toString(),
        if (absoluteCitation) 'citation': '1',
      });

  static SessionPreviewDestination? fromBrowserLocation(Uri uri) {
    if (uri.path == route) return parse(uri);
    if (uri.queryParameters['view'] != 'session-file') return null;
    return parse(uri.replace(path: route));
  }

  static SessionPreviewDestination? parse(Uri? uri) {
    if (uri?.path != route) return null;
    final fields = uri!.queryParameters;
    final path = fields['path'];
    final session = fields['session'];
    final project = fields['project'];
    if (path == null ||
        path.isEmpty ||
        path.contains('\u0000') ||
        session == null ||
        session.isEmpty ||
        project == null ||
        project.isEmpty) {
      return null;
    }
    final scroll = double.tryParse(fields['scroll'] ?? '') ?? 0;
    return SessionPreviewDestination(
        path: path,
        sessionId: session,
        projectId: project,
        fragment: fields['fragment'] ?? '',
        source: fields['source'] == '1',
        scrollOffset: scroll.isFinite && scroll > 0 ? scroll : 0,
        absoluteCitation: fields['citation'] == '1');
  }
}
