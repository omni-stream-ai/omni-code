class WorkspaceComposerReference {
  const WorkspaceComposerReference({
    required this.kind,
    required this.projectId,
    required this.projectName,
    required this.value,
    this.agentId,
  });

  final String kind, projectId, projectName, value;
  final String? agentId;
  String get token => kind == 'skill'
      ? r'$' + value
      : value.contains(RegExp(r'\s'))
          ? '@"$value"'
          : '@$value';
  Map<String, dynamic> toJson() => {
        'kind': kind,
        'project_id': projectId,
        kind == 'skill' ? 'name' : 'path': value,
      };
  bool isUsedIn(String text) =>
      RegExp(r'(^|\s)' + RegExp.escape(token) + r'(?=\s|$)').hasMatch(text);
}
