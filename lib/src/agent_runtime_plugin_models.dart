class AgentRuntimePlugin {
  AgentRuntimePlugin.fromJson(Map<String, dynamic> json)
      : manifest = json['manifest'] as Map<String, dynamic>,
        installed = json['installed'] == true,
        enabled = json['enabled'] == true,
        ready = json['ready'] == true,
        providerId = json['provider_id'] as String?,
        acp = json['acp'] as Map<String, dynamic>?,
        policy = json['policy'] as Map<String, dynamic>? ?? const {},
        capabilities = (json['capabilities'] as List? ?? const [])
            .whereType<String>()
            .toList(growable: false),
        message = json['message'] as String?;

  final Map<String, dynamic> manifest;
  final bool installed;
  final bool enabled;
  final bool ready;
  final String? providerId;
  final Map<String, dynamic>? acp;
  final Map<String, dynamic> policy;
  final List<String> capabilities;
  final String? message;

  String get id => manifest['id'] as String;
  String get name => manifest['name'] as String;
  String get version => manifest['version'] as String;
  String get description => manifest['description'] as String? ?? '';

  Map<String, dynamic> get _agentRuntimeConfig {
    final configs = manifest['capability_configs'];
    if (configs is Map) {
      final config = configs['agent_runtime'];
      if (config is Map<String, dynamic>) return config;
      if (config is Map) return config.cast<String, dynamic>();
    }
    final legacy = manifest['runtime'];
    if (legacy is Map<String, dynamic>) return legacy;
    if (legacy is Map) return legacy.cast<String, dynamic>();
    return const {};
  }

  /// The adapter contract announced by the manifest. Installed records made
  /// before the capability-based manifest format fall back to their legacy
  /// `runtime.protocol` value.
  String get contract {
    final value = _agentRuntimeConfig['contract'];
    if (value is String && value.trim().isNotEmpty) return value.trim();
    return _agentRuntimeConfig['protocol'] as String? ?? '';
  }

  bool get isAcp => contract == 'acp/1' || contract.startsWith('acp');
  bool get isAdapter => contract == 'omni-agent-adapter/1';
  bool get supportsProbe => isAcp || isAdapter;
  bool get supportsNativeExtensions => id == 'codex' || id == 'claude_code';
  bool get supportsAuth => capabilities.contains('auth');

  /// Legacy alias kept for callers that still describe the transport.
  String get protocol => contract;

  String? get manifestCommand {
    final value = _agentRuntimeConfig['command'];
    return value is String && value.trim().isNotEmpty ? value.trim() : null;
  }

  List<String> get manifestArgs =>
      (_agentRuntimeConfig['args'] as List? ?? const [])
          .whereType<String>()
          .toList(growable: false);

  String? get manifestEndpoint {
    final value = _agentRuntimeConfig['endpoint'];
    return value is String && value.trim().isNotEmpty ? value.trim() : null;
  }

  bool get hasToken => acp?['has_token'] == true;
  String? get defaultModel => acp?['default_model'] as String?;
  String get acpProfile => acp?['profile'] as String? ?? 'stdio';
  String? get acpEndpoint => acp?['endpoint'] as String? ?? manifestEndpoint;
  String? get acpCommand => acp?['command'] as String? ?? manifestCommand;
  List<String> get acpArgs =>
      (acp?['args'] as List? ?? manifestArgs).whereType<String>().toList();
  String get lifecycle => policy['lifecycle'] as String? ?? 'session';
  int get idleTimeoutSeconds =>
      (policy['idle_timeout_seconds'] as num?)?.toInt() ?? 600;
  int get shutdownGraceSeconds =>
      (policy['shutdown_grace_seconds'] as num?)?.toInt() ?? 5;
  int get maxProcessesPerPlugin =>
      (policy['max_processes_per_plugin'] as num?)?.toInt() ?? 2;
}

class AgentRuntimeAuthStatus {
  AgentRuntimeAuthStatus.fromJson(Map<String, dynamic> json)
      : status = json['status'] as String? ?? 'unauthenticated',
        accountLabel = json['account_label'] as String?,
        login = switch (json['login']) {
          final Map<String, dynamic> value => AgentRuntimeLogin.fromJson(value),
          final Map value =>
            AgentRuntimeLogin.fromJson(value.cast<String, dynamic>()),
          _ => null,
        },
        message = json['message'] as String?;

  final String status;
  final String? accountLabel;
  final AgentRuntimeLogin? login;
  final String? message;

  bool get authenticated => status == 'authenticated';
  bool get pending => status == 'pending';
  bool get expired => status == 'expired';
}

class AgentRuntimeLogin {
  AgentRuntimeLogin.fromJson(Map<String, dynamic> json)
      : loginId = json['login_id'] as String? ?? '',
        kind = json['kind'] as String? ?? 'browser',
        verificationUrl = json['verification_url'] as String? ?? '',
        userCode = json['user_code'] as String? ?? '',
        expiresAt = json['expires_at'] as String?,
        intervalSeconds = (json['interval_seconds'] as num?)?.toInt() ?? 2;

  final String loginId;
  final String kind;
  final String verificationUrl;
  final String userCode;
  final String? expiresAt;
  final int intervalSeconds;
}
