class SessionStatusEntry {
  SessionStatusEntry.fromJson(Map<String, dynamic> json)
      : sessionId = json['session_id'] as String,
        projectId = json['project_id'] as String,
        sessionTitle = json['session_title'] as String,
        processCount = json['process_count'] as int?,
        needsApproval = json['needs_approval'] == true,
        objective = json['objective'] as String?,
        goalStatus = json['status'] as String?;

  final String sessionId;
  final String projectId;
  final String sessionTitle;
  final int? processCount;
  final bool needsApproval;
  final String? objective;
  final String? goalStatus;
}

class SessionStatusOverview {
  SessionStatusOverview.fromJson(Map<String, dynamic> json)
      : backgroundTasks = _entries(json['background_tasks'] as List),
        goals = (json['goals'] as List?)?.map(_entry).toList(growable: false);

  final List<SessionStatusEntry> backgroundTasks;
  final List<SessionStatusEntry>? goals;

  int get backgroundTaskCount => backgroundTasks.fold(
        0,
        (count, task) => count + (task.processCount ?? 0),
      );

  static SessionStatusEntry _entry(dynamic item) =>
      SessionStatusEntry.fromJson(item as Map<String, dynamic>);

  static List<SessionStatusEntry> _entries(List<dynamic> items) =>
      items.map(_entry).toList(growable: false);
}

class SessionActivity {
  SessionActivity.fromJson(Map<String, dynamic> json)
      : tasks = (json['background_tasks'] as List)
            .map((item) =>
                SessionBackgroundTask.fromJson(item as Map<String, dynamic>))
            .toList(growable: false),
        subagents = (json['subagents'] as List? ?? const [])
            .map((item) =>
                SessionSubagent.fromJson(item as Map<String, dynamic>))
            .toList(growable: false),
        goal = switch (json['goal']) {
          final Map<String, dynamic> goal => SessionGoal.fromJson(goal),
          _ => null,
        },
        tasksAvailable = json['background_tasks_available'] != false,
        goalAvailable = json['goal_available'] == true,
        goalActions = json['goal_actions'] == true,
        liveGoalActions = json['live_goal_actions'] == true;

  final List<SessionBackgroundTask> tasks;
  final List<SessionSubagent> subagents;
  final bool tasksAvailable;
  final SessionGoal? goal;
  final bool goalAvailable;
  final bool goalActions;
  final bool liveGoalActions;
}

class SessionSubagent {
  SessionSubagent.fromJson(Map<String, dynamic> json)
      : id = json['id'] as String,
        name = json['name'] as String?,
        role = json['role'] as String?,
        status = json['status'] as String,
        result = json['result'] as String?;

  final String id;
  final String? name;
  final String? role;
  final String status;
  final String? result;
}

class SessionBackgroundTask {
  SessionBackgroundTask.fromJson(Map<String, dynamic> json)
      : id = json['id'] as String,
        command = json['command'] as String?,
        output = json['output'] as String?,
        outputTruncated = json['output_truncated'] == true,
        canStop = json['can_stop'] == true;

  final String id;
  final String? command;
  final String? output;
  final bool outputTruncated;
  final bool canStop;
}

class SessionGoal {
  SessionGoal.fromJson(Map<String, dynamic> json)
      : objective = json['objective'] as String,
        status = json['status'] as String;

  final String objective;
  final String status;
}
