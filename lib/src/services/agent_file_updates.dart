/// File paths reported by an Agent, or a completed turn whose files are unknown.
class AgentFileUpdate {
  const AgentFileUpdate._(this.sessionId, this.projectId, this.paths);

  final String sessionId;
  final String? projectId;
  final Set<String>? paths;

  static AgentFileUpdate? fromDomainEvent(Map<String, dynamic> event) {
    final sessionId = event['session_id'];
    final payload = event['payload'];
    if (sessionId is! String || payload is! Map) return null;
    final turn = payload['turn'];
    if (turn is! Map) return null;
    final session = payload['session'];
    final project = session is Map ? session['project_id'] : null;
    final projectId = project is String ? project : null;

    switch (event['event_type']) {
      case 'artifact.updated':
        final artifacts = turn['artifacts'];
        final id = event['entity_id'];
        if (artifacts is! List || id is! String) return null;
        final artifact = artifacts.whereType<Map>().firstWhere(
              (item) => item['id'] == id,
              orElse: () => const {},
            );
        final data = artifact['payload'];
        if (data is! Map) return null;
        final paths = switch (artifact['kind']) {
          'turn_cumulative_diff' when data['files'] is List =>
            (data['files'] as List).whereType<String>().toSet(),
          'generated_file' when data['path'] is String => {
              data['path'] as String
            },
          _ => <String>{},
        };
        paths.removeWhere((path) => path.trim().isEmpty);
        return paths.isEmpty
            ? null
            : AgentFileUpdate._(sessionId, projectId, paths);
      case 'activity.updated':
        final path = _completedPiEdit(turn, event['entity_id']);
        return path == null
            ? null
            : AgentFileUpdate._(sessionId, projectId, {path});
      case 'turn.status_changed':
        if (const {'completed', 'cancelled', 'failed'}
            .contains(turn['status'])) {
          return AgentFileUpdate._(sessionId, projectId, null);
        }
    }
    return null;
  }

  static String? _completedPiEdit(Map turn, Object? id) {
    final segments = turn['segments'];
    if (segments is! List || id is! String) return null;
    final activities = [
      for (final segment in segments.whereType<Map>())
        if (segment['activities'] case final List activities)
          ...activities.whereType<Map>(),
    ];
    final result = activities.firstWhere((activity) => activity['id'] == id,
        orElse: () => const {});
    final output = result['payload'];
    if (result['kind'] != 'tool_result' ||
        result['state'] != 'completed' ||
        output is! Map ||
        output['source'] != 'pi' ||
        output['is_error'] == true ||
        !const {'write', 'edit'}.contains(output['tool_name'])) {
      return null;
    }
    final toolCallId = output['tool_call_id'];
    var args = output['args'];
    if (args == null && toolCallId is String) {
      final invocation = activities
          .where((activity) => activity['kind'] == 'tool_call')
          .map((activity) => activity['payload'])
          .whereType<Map>()
          .where((payload) =>
              payload['source'] == 'pi' &&
              payload['tool_call_id'] == toolCallId)
          .firstOrNull;
      args = invocation?['args'];
    }
    final path = args is Map ? args['path'] : null;
    return path is String && path.trim().isNotEmpty ? path : null;
  }
}
