int _asInt(dynamic value) => (value as num?)?.toInt() ?? 0;

double _asDouble(dynamic value) => (value as num?)?.toDouble() ?? 0.0;

class UsageTokenCounts {
  const UsageTokenCounts({
    this.inputTokens = 0,
    this.cachedInputTokens = 0,
    this.cacheWriteTokens = 0,
    this.outputTokens = 0,
    this.reasoningTokens = 0,
    this.totalTokens = 0,
  });

  factory UsageTokenCounts.fromJson(Map<String, dynamic>? json) {
    final data = json ?? const <String, dynamic>{};
    return UsageTokenCounts(
      inputTokens: _asInt(data['input_tokens']),
      cachedInputTokens: _asInt(data['cached_input_tokens']),
      cacheWriteTokens: _asInt(data['cache_write_tokens']),
      outputTokens: _asInt(data['output_tokens']),
      reasoningTokens: _asInt(data['reasoning_tokens']),
      totalTokens: _asInt(data['total_tokens']),
    );
  }

  static const UsageTokenCounts zero = UsageTokenCounts();

  final int inputTokens;
  final int cachedInputTokens;
  final int cacheWriteTokens;
  final int outputTokens;
  final int reasoningTokens;
  final int totalTokens;
}

class UsageTotals {
  const UsageTotals({
    this.tokens = UsageTokenCounts.zero,
    this.costUsd = 0,
    this.sessions = 0,
    this.turns = 0,
    this.steps = 0,
    this.toolCalls = 0,
  });

  factory UsageTotals.fromJson(Map<String, dynamic>? json) {
    final data = json ?? const <String, dynamic>{};
    return UsageTotals(
      tokens:
          UsageTokenCounts.fromJson(data['tokens'] as Map<String, dynamic>?),
      costUsd: _asDouble(data['cost_usd']),
      sessions: _asInt(data['sessions']),
      turns: _asInt(data['turns']),
      steps: _asInt(data['steps']),
      toolCalls: _asInt(data['tool_calls']),
    );
  }

  final UsageTokenCounts tokens;
  final double costUsd;
  final int sessions;
  final int turns;
  final int steps;
  final int toolCalls;
}

class ModelUsageBucket {
  const ModelUsageBucket({
    required this.model,
    required this.agent,
    this.tokens = UsageTokenCounts.zero,
    this.costUsd = 0,
    this.costReported = false,
    this.sessions = 0,
    this.turns = 0,
    this.steps = 0,
    this.toolCalls = 0,
  });

  factory ModelUsageBucket.fromJson(Map<String, dynamic> json) {
    return ModelUsageBucket(
      model: json['model'] as String? ?? 'unknown',
      agent: json['agent'] as String? ?? 'unknown',
      tokens:
          UsageTokenCounts.fromJson(json['tokens'] as Map<String, dynamic>?),
      costUsd: _asDouble(json['cost_usd']),
      costReported: json['cost_reported'] == true,
      sessions: _asInt(json['sessions']),
      turns: _asInt(json['turns']),
      steps: _asInt(json['steps']),
      toolCalls: _asInt(json['tool_calls']),
    );
  }

  final String model;
  final String agent;
  final UsageTokenCounts tokens;
  final double costUsd;
  final bool costReported;
  final int sessions;
  final int turns;
  final int steps;
  final int toolCalls;
}

class ProjectUsageBucket {
  const ProjectUsageBucket({
    required this.projectId,
    required this.name,
    this.tokens = UsageTokenCounts.zero,
    this.costUsd = 0,
    this.sessions = 0,
    this.turns = 0,
    this.steps = 0,
    this.toolCalls = 0,
  });

  factory ProjectUsageBucket.fromJson(Map<String, dynamic> json) {
    return ProjectUsageBucket(
      projectId: json['project_id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      tokens:
          UsageTokenCounts.fromJson(json['tokens'] as Map<String, dynamic>?),
      costUsd: _asDouble(json['cost_usd']),
      sessions: _asInt(json['sessions']),
      turns: _asInt(json['turns']),
      steps: _asInt(json['steps']),
      toolCalls: _asInt(json['tool_calls']),
    );
  }

  final String projectId;
  final String name;
  final UsageTokenCounts tokens;
  final double costUsd;
  final int sessions;
  final int turns;
  final int steps;
  final int toolCalls;
}

class SessionUsageBucket {
  const SessionUsageBucket({
    required this.sessionId,
    required this.projectId,
    required this.projectName,
    required this.title,
    required this.agent,
    required this.model,
    required this.updatedAt,
    this.tokens = UsageTokenCounts.zero,
    this.costUsd = 0,
    this.costReported = false,
    this.turns = 0,
    this.steps = 0,
    this.toolCalls = 0,
  });

  factory SessionUsageBucket.fromJson(Map<String, dynamic> json) {
    return SessionUsageBucket(
      sessionId: json['session_id'] as String? ?? '',
      projectId: json['project_id'] as String? ?? '',
      projectName: json['project_name'] as String? ?? '',
      title: json['title'] as String? ?? '',
      agent: json['agent'] as String? ?? 'unknown',
      model: json['model'] as String? ?? 'unknown',
      updatedAt:
          DateTime.tryParse(json['updated_at'] as String? ?? '')?.toLocal() ??
              DateTime.fromMillisecondsSinceEpoch(0),
      tokens:
          UsageTokenCounts.fromJson(json['tokens'] as Map<String, dynamic>?),
      costUsd: _asDouble(json['cost_usd']),
      costReported: json['cost_reported'] == true,
      turns: _asInt(json['turns']),
      steps: _asInt(json['steps']),
      toolCalls: _asInt(json['tool_calls']),
    );
  }

  final String sessionId;
  final String projectId;
  final String projectName;
  final String title;
  final String agent;
  final String model;
  final DateTime updatedAt;
  final UsageTokenCounts tokens;
  final double costUsd;
  final bool costReported;
  final int turns;
  final int steps;
  final int toolCalls;
}

class OperationUsageBucket {
  const OperationUsageBucket({
    required this.kind,
    this.calls = 0,
    this.estimatedTokens = UsageTokenCounts.zero,
    this.estimatedCostUsd = 0,
  });

  factory OperationUsageBucket.fromJson(Map<String, dynamic> json) {
    return OperationUsageBucket(
      kind: json['kind'] as String? ?? 'other',
      calls: _asInt(json['calls']),
      estimatedTokens: UsageTokenCounts.fromJson(
          json['estimated_tokens'] as Map<String, dynamic>?),
      estimatedCostUsd: _asDouble(json['estimated_cost_usd']),
    );
  }

  final String kind;
  final int calls;
  final UsageTokenCounts estimatedTokens;
  final double estimatedCostUsd;
}

class UsageSummary {
  const UsageSummary({
    required this.generatedAt,
    this.totals = const UsageTotals(),
    this.models = const [],
    this.projects = const [],
    this.sessions = const [],
    this.operations = const [],
    this.costEstimated = false,
  });

  factory UsageSummary.fromJson(Map<String, dynamic> json) {
    List<T> parse<T>(dynamic value, T Function(Map<String, dynamic>) build) {
      if (value is! List) return <T>[];
      return value
          .whereType<Map<String, dynamic>>()
          .map(build)
          .toList(growable: false);
    }

    return UsageSummary(
      generatedAt:
          DateTime.tryParse(json['generated_at'] as String? ?? '')?.toLocal() ??
              DateTime.now(),
      totals: UsageTotals.fromJson(json['totals'] as Map<String, dynamic>?),
      models: parse(json['models'], ModelUsageBucket.fromJson),
      projects: parse(json['projects'], ProjectUsageBucket.fromJson),
      sessions: parse(json['sessions'], SessionUsageBucket.fromJson),
      operations: parse(json['operations'], OperationUsageBucket.fromJson),
      costEstimated: json['cost_estimated'] == true,
    );
  }

  final DateTime generatedAt;
  final UsageTotals totals;
  final List<ModelUsageBucket> models;
  final List<ProjectUsageBucket> projects;
  final List<SessionUsageBucket> sessions;
  final List<OperationUsageBucket> operations;
  final bool costEstimated;

  bool get isEmpty => totals.sessions == 0 && totals.tokens.totalTokens == 0;
}
