class AgentScheduledTasks {
  AgentScheduledTasks.fromJson(Map<String, dynamic> json)
      : codex =
            ScheduledTaskSource.fromJson(json['codex'] as Map<String, dynamic>),
        claude = ScheduledTaskSource.fromJson(
            json['claude'] as Map<String, dynamic>);

  final ScheduledTaskSource codex;
  final ScheduledTaskSource claude;

  int get count => codex.tasks.length + claude.tasks.length;
}

class ScheduledTaskSource {
  ScheduledTaskSource.fromJson(Map<String, dynamic> json)
      : tasks = (json['tasks'] as List)
            .map((task) => ScheduledTask.fromJson(task as Map<String, dynamic>))
            .toList(growable: false),
        incomplete = json['incomplete'] == true;

  final List<ScheduledTask> tasks;
  final bool incomplete;
}

class ScheduledTask {
  ScheduledTask.fromJson(Map<String, dynamic> json)
      : nativeId = json['native_id'] as String?,
        title = json['title'] as String,
        schedule = json['schedule'] as String,
        project = json['project'] as String?,
        status = json['status'] as String?;

  final String? nativeId;
  final String title;
  final String schedule;
  final String? project;
  final String? status;
}
