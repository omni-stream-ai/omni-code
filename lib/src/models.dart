import 'omni_plugin_models.dart';

enum ApiFormat {
  openaiCompatible('open-ai-compatible', 'OpenAI Compatible',
      ['openai', 'openai-compatible']),
  anthropicMessages(
      'anthropic-messages', 'Anthropic', ['anthropic', 'anthropic-messages']),
  codex('codex', 'Codex', ['codex']),
  acp('acp', 'ACP');

  const ApiFormat(this.id, this.label, [this.aliases = const []]);

  final String id;
  final String label;
  final List<String> aliases;

  static ApiFormat parse(String value) {
    for (final format in ApiFormat.values) {
      if (format.id == value || format.aliases.contains(value)) {
        return format;
      }
    }
    return ApiFormat.openaiCompatible;
  }
}

enum PiPluginSourceKind { npm, url, git, upload, local }

class PiPluginSource {
  const PiPluginSource({required this.kind, required this.value});
  final PiPluginSourceKind kind;
  final String value;
  Map<String, dynamic> toJson() => {'kind': kind.name, 'value': value};
  factory PiPluginSource.fromJson(Map<String, dynamic> json) => PiPluginSource(
        kind: PiPluginSourceKind.values.firstWhere(
          (value) => value.name == json['kind'],
          orElse: () => PiPluginSourceKind.local,
        ),
        value: json['value'] as String? ?? '',
      );
}

class PiPlugin {
  const PiPlugin(
      {required this.id,
      required this.name,
      required this.source,
      required this.entryPath,
      required this.sha256,
      required this.enabled,
      required this.projectIds,
      required this.config,
      required this.installedAt,
      required this.permissions,
      this.version,
      this.validationError});
  final String id;
  final String name;
  final String? version;
  final PiPluginSource source;
  final String entryPath;
  final String sha256;
  final bool enabled;
  final List<String> projectIds;
  final Map<String, dynamic> config;
  final DateTime installedAt;
  final String? validationError;
  final List<String> permissions;
  factory PiPlugin.fromJson(Map<String, dynamic> json) => PiPlugin(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      version: json['version'] as String?,
      source: PiPluginSource.fromJson(
          json['source'] as Map<String, dynamic>? ?? const {}),
      entryPath: json['entry_path'] as String? ?? '',
      sha256: json['sha256'] as String? ?? '',
      enabled: json['enabled'] as bool? ?? false,
      projectIds: (json['project_ids'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(),
      config: Map<String, dynamic>.from(json['config'] as Map? ?? const {}),
      installedAt: DateTime.tryParse(json['installed_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      validationError: json['validation_error'] as String?,
      permissions: (json['permissions'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList());
}

List<ApiFormat> parseApiFormats(Iterable<dynamic>? values) {
  if (values == null) {
    return const [];
  }
  final formats = <ApiFormat>[];
  for (final value in values) {
    if (value is! String) {
      continue;
    }
    final format = ApiFormat.parse(value);
    if (!formats.contains(format)) {
      formats.add(format);
    }
  }
  return List.unmodifiable(formats);
}

const autoProviderId = 'AUTO';

bool isAutoProviderId(String? providerId) =>
    providerId != null && providerId.toUpperCase() == autoProviderId;

class ModelProviderConfig {
  const ModelProviderConfig({
    required this.id,
    required this.name,
    required this.baseUrl,
    this.apiKey = '',
    this.model,
    this.format = ApiFormat.openaiCompatible,
    this.enabled = true,
    this.priority = 0,
  });

  final String id;
  final String name;
  final String baseUrl;
  final String apiKey;
  final String? model;
  final ApiFormat format;
  final bool enabled;
  final int priority;

  ModelProviderConfig copyWith({
    String? id,
    String? name,
    String? baseUrl,
    String? apiKey,
    String? model,
    bool clearModel = false,
    ApiFormat? format,
    bool? enabled,
    int? priority,
  }) {
    return ModelProviderConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      model: clearModel ? null : (model ?? this.model),
      format: format ?? this.format,
      enabled: enabled ?? this.enabled,
      priority: priority ?? this.priority,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'base_url': baseUrl,
      if (apiKey.isNotEmpty) 'api_key': apiKey,
      if (model != null) 'model': model,
      'format': format.id,
      'enabled': enabled,
      'priority': priority,
    };
  }

  factory ModelProviderConfig.fromJson(Map<String, dynamic> json) {
    return ModelProviderConfig(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      baseUrl: json['base_url'] as String? ?? '',
      apiKey: _visibleSecret(json['api_key'] as String?),
      model: json['model'] as String?,
      format: ApiFormat.parse(json['format'] as String? ?? 'openai-compatible'),
      enabled: json['enabled'] as bool? ?? true,
      priority: json['priority'] as int? ?? 0,
    );
  }
}

/// Bridge settings store secrets encrypted at rest. A raw settings file read
/// by the desktop app must never forward the ciphertext as an API key.
String _visibleSecret(String? value) =>
    value != null && !value.startsWith('enc:v1:') ? value : '';

enum SessionStatus {
  idle,
  running,
  awaitingApproval,
  interrupted,
  waiting,
  failed,
}

enum MessageRole { user, assistant, system }

enum DomainSessionStatus { idle, running, awaitingApproval, interrupted, failed }

enum DomainTurnStatus {
  accepted,
  running,
  awaitingApproval,
  completed,
  cancelled,
  failed,
}

enum DomainSegmentKind { userMessage, assistantMessage, execution }

enum SessionSteeringResult { accepted, unavailable, stale }

enum DomainMessagePurpose { user, commentary, finalReply }

enum DomainEntityState {
  pending,
  running,
  awaitingApproval,
  completed,
  cancelled,
  failed,
}

enum DomainActivityKind { reasoning, progress, toolCall, toolResult, approval, question }

enum DomainArtifactKind { turnCumulativeDiff, generatedFile, otherResult }

DomainSessionStatus parseDomainSessionStatus(String value) => switch (value) {
      'running' => DomainSessionStatus.running,
      'awaiting_approval' => DomainSessionStatus.awaitingApproval,
      'interrupted' => DomainSessionStatus.interrupted,
      'failed' => DomainSessionStatus.failed,
      _ => DomainSessionStatus.idle,
    };

DomainTurnStatus parseDomainTurnStatus(String value) => switch (value) {
      'running' => DomainTurnStatus.running,
      'awaiting_approval' => DomainTurnStatus.awaitingApproval,
      'completed' => DomainTurnStatus.completed,
      'cancelled' => DomainTurnStatus.cancelled,
      'failed' => DomainTurnStatus.failed,
      _ => DomainTurnStatus.accepted,
    };

DomainSegmentKind parseDomainSegmentKind(String value) => switch (value) {
      'user_message' => DomainSegmentKind.userMessage,
      'assistant_message' => DomainSegmentKind.assistantMessage,
      _ => DomainSegmentKind.execution,
    };

DomainEntityState parseDomainEntityState(String value) => switch (value) {
      'running' => DomainEntityState.running,
      'awaiting_approval' => DomainEntityState.awaitingApproval,
      'completed' => DomainEntityState.completed,
      'cancelled' => DomainEntityState.cancelled,
      'failed' => DomainEntityState.failed,
      _ => DomainEntityState.pending,
    };

DomainActivityKind parseDomainActivityKind(String value) => switch (value) {
      'reasoning' => DomainActivityKind.reasoning,
      'tool_call' => DomainActivityKind.toolCall,
      'tool_result' => DomainActivityKind.toolResult,
      'approval' => DomainActivityKind.approval,
  'question' => DomainActivityKind.question,
      _ => DomainActivityKind.progress,
    };

DomainArtifactKind parseDomainArtifactKind(String value) => switch (value) {
      'turn_cumulative_diff' => DomainArtifactKind.turnCumulativeDiff,
      'generated_file' => DomainArtifactKind.generatedFile,
      _ => DomainArtifactKind.otherResult,
    };

sealed class MessageBodyPart {
  const MessageBodyPart();

  factory MessageBodyPart.fromJson(Map<String, dynamic> json) =>
      switch (json['type']) {
        'text' => MessageTextPart(json['text'] as String),
        'attachment' => MessageAttachmentPart(json['attachment_id'] as String),
        _ => throw FormatException('Unknown message body part: ${json['type']}'),
      };

  Map<String, dynamic> toJson();
}

final class MessageTextPart extends MessageBodyPart {
  const MessageTextPart(this.text);
  final String text;

  @override
  Map<String, dynamic> toJson() => {'type': 'text', 'text': text};
}

final class MessageAttachmentPart extends MessageBodyPart {
  const MessageAttachmentPart(this.attachmentId);
  final String attachmentId;

  @override
  Map<String, dynamic> toJson() =>
      {'type': 'attachment', 'attachment_id': attachmentId};
}

class DomainAttachment {
  const DomainAttachment(
      {required this.id,
      required this.kind,
      required this.fileName,
      required this.contentType,
      required this.sizeBytes,
      required this.url,
      this.attachmentId,
      this.label});
  final String id;
  final String? attachmentId, label;
  final String kind;
  final String fileName;
  final String contentType;
  final int sizeBytes;
  final String url;
  factory DomainAttachment.fromJson(Map<String, dynamic> json) =>
      DomainAttachment(
        id: (json['id'] ?? json['upload_id']) as String,
        attachmentId: json['attachment_id'] as String?,
        label: json['label'] as String?,
        kind: json['kind'] as String? ?? 'file',
        fileName: json['file_name'] as String? ?? '',
        contentType:
            json['content_type'] as String? ?? 'application/octet-stream',
        sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
        url: json['url'] as String? ?? '',
      );
  Map<String, dynamic> toJson() => {
        'id': id,
        if (attachmentId != null) 'attachment_id': attachmentId,
        if (label != null) 'label': label,
        'kind': kind,
        'file_name': fileName,
        'content_type': contentType,
        'size_bytes': sizeBytes,
        'url': url,
      };
}

class DomainMessage {
  const DomainMessage(
      {required this.id,
      required this.turnId,
      required this.sequence,
      required this.revision,
      required this.purpose,
      required this.state,
      required this.content,
      required this.attachments,
      required this.createdAt,
      required this.updatedAt,
      this.bodyParts});
  final String id, turnId, content;
  final int sequence, revision;
  final DomainMessagePurpose purpose;
  final DomainEntityState state;
  final List<DomainAttachment> attachments;
  final List<MessageBodyPart>? bodyParts;
  final DateTime createdAt, updatedAt;
  factory DomainMessage.fromJson(Map<String, dynamic> json) => DomainMessage(
        id: json['id'] as String,
        turnId: json['turn_id'] as String,
        sequence: (json['sequence'] as num?)?.toInt() ?? 0,
        revision: (json['revision'] as num?)?.toInt() ?? 0,
        purpose: switch (json['purpose'] as String? ?? 'commentary') {
          'user' => DomainMessagePurpose.user,
          'final' => DomainMessagePurpose.finalReply,
          _ => DomainMessagePurpose.commentary,
        },
        state: parseDomainEntityState(json['state'] as String? ?? 'pending'),
        content: json['content'] as String? ?? '',
        bodyParts: (json['body_parts'] as List<dynamic>?)
            ?.map((part) => MessageBodyPart.fromJson(part as Map<String, dynamic>))
            .toList(growable: false),
        attachments: (json['attachments'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(DomainAttachment.fromJson)
            .toList(growable: false),
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );
}

class DomainActivity {
  const DomainActivity(
      {required this.id,
      required this.segmentId,
      required this.revision,
      required this.kind,
      required this.state,
      required this.title,
      this.primary,
      required this.secondary,
      required this.payload,
      required this.createdAt,
      this.updatedAt});
  final String id, segmentId, title;
  final int revision;
  final DomainActivityKind kind;
  final DomainEntityState state;
  final String? primary;
  final List<String> secondary;
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  final DateTime? updatedAt;
  factory DomainActivity.fromJson(Map<String, dynamic> json) => DomainActivity(
        id: json['id'] as String,
        segmentId: json['segment_id'] as String,
        revision: (json['revision'] as num?)?.toInt() ?? 0,
        kind: parseDomainActivityKind(json['kind'] as String? ?? 'progress'),
        state: parseDomainEntityState(json['state'] as String? ?? 'pending'),
        title: json['title'] as String? ?? '',
        primary: json['primary'] as String?,
        secondary: (json['secondary'] as List<dynamic>? ?? const [])
            .whereType<String>()
            .toList(growable: false),
        payload: json['payload'] as Map<String, dynamic>? ?? const {},
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
      );
}

class DomainSegment {
  const DomainSegment(
      {required this.id,
      required this.sequence,
      required this.revision,
      required this.kind,
      required this.state,
      this.message,
      required this.activities,
      this.latestActivityId});
  final String id;
  final int sequence, revision;
  final DomainSegmentKind kind;
  final DomainEntityState state;
  final DomainMessage? message;
  final List<DomainActivity> activities;
  final String? latestActivityId;
  factory DomainSegment.fromJson(Map<String, dynamic> json) => DomainSegment(
        id: json['id'] as String,
        sequence: (json['sequence'] as num?)?.toInt() ?? 0,
        revision: (json['revision'] as num?)?.toInt() ?? 0,
        kind: parseDomainSegmentKind(json['kind'] as String? ?? 'execution'),
        state: parseDomainEntityState(json['state'] as String? ?? 'pending'),
        message: json['message'] == null
            ? null
            : DomainMessage.fromJson(json['message'] as Map<String, dynamic>),
        activities: (json['activities'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(DomainActivity.fromJson)
            .toList(growable: false),
        latestActivityId: json['latest_activity_id'] as String?,
      );
}

class DomainArtifact {
  const DomainArtifact(
      {required this.id,
      required this.revision,
      required this.kind,
      required this.state,
      required this.payload});
  final String id;
  final int revision;
  final DomainArtifactKind kind;
  final DomainEntityState state;
  final Map<String, dynamic> payload;
  factory DomainArtifact.fromJson(Map<String, dynamic> json) => DomainArtifact(
        id: json['id'] as String,
        revision: (json['revision'] as num?)?.toInt() ?? 0,
        kind:
            parseDomainArtifactKind(json['kind'] as String? ?? 'other_result'),
        state: parseDomainEntityState(json['state'] as String? ?? 'pending'),
        payload: json['payload'] as Map<String, dynamic>? ?? const {},
      );
}

enum ExecutionPhase {
  starting,
  thinking,
  runningCommand,
  awaitingApproval,
  retrying,
  waitingForTool,
  background,
  unconfirmed,
}

class ExecutionHealth {
  const ExecutionHealth(
      {required this.phase,
      required this.phaseStartedAt,
      required this.lastProgressAt,
      this.lastCheckedAt,
      this.checkStartedAt,
      this.checkError,
      this.cancelPending = false,
      this.cancelError});
  final ExecutionPhase phase;
  final DateTime phaseStartedAt, lastProgressAt;
  final DateTime? lastCheckedAt, checkStartedAt;
  final String? checkError;
  final bool cancelPending;
  final String? cancelError;

  factory ExecutionHealth.fromJson(Map<String, dynamic> json) =>
      ExecutionHealth(
        phase: switch (json['phase']) {
          'starting' => ExecutionPhase.starting,
          'thinking' => ExecutionPhase.thinking,
          'running_command' => ExecutionPhase.runningCommand,
          'awaiting_approval' => ExecutionPhase.awaitingApproval,
          'retrying' => ExecutionPhase.retrying,
          'waiting_for_tool' => ExecutionPhase.waitingForTool,
          'background' => ExecutionPhase.background,
          _ => ExecutionPhase.unconfirmed,
        },
        phaseStartedAt: DateTime.parse(json['phase_started_at'] as String),
        lastProgressAt: DateTime.parse(json['last_progress_at'] as String),
        lastCheckedAt:
            DateTime.tryParse(json['last_checked_at'] as String? ?? ''),
        checkStartedAt:
            DateTime.tryParse(json['check_started_at'] as String? ?? ''),
        checkError: json['check_error'] as String?,
        cancelPending: json['cancel_pending'] == true,
        cancelError: json['cancel_error'] as String?,
      );

  bool needsAttention(DateTime now) {
    final seconds = switch (phase) {
      ExecutionPhase.awaitingApproval => null,
      ExecutionPhase.starting => 60,
      ExecutionPhase.unconfirmed => 30,
      ExecutionPhase.waitingForTool || ExecutionPhase.retrying => 120,
      ExecutionPhase.thinking => 180,
      ExecutionPhase.runningCommand || ExecutionPhase.background => 300,
    };
    return seconds != null &&
        now.difference(lastProgressAt).inSeconds >= seconds &&
        now.difference(phaseStartedAt).inSeconds >= seconds;
  }

  // Older Bridges have no execution metadata. Derive a conservative display
  // from actual replies and tool events, excluding watchdog observations.
  static ExecutionHealth forTurn(DomainTurn turn) {
    if (turn.execution != null) return turn.execution!;
    var phase = ExecutionPhase.starting;
    var phaseAt = turn.userMessage.createdAt;
    var progressAt = phaseAt;
    void observe(ExecutionPhase next, DateTime at, {bool progress = true}) {
      if (phase != next && !at.isBefore(phaseAt)) {
        phase = next;
        phaseAt = at;
      }
      if (progress && at.isAfter(progressAt)) progressAt = at;
    }

    for (final segment in turn.segments) {
      final message = segment.message;
      if (message != null && message.content.trim().isNotEmpty) {
        observe(ExecutionPhase.thinking, message.updatedAt);
      }
      for (final activity in segment.activities) {
        final title = activity.title;
        if (title.startsWith('[codex:retry]')) {
          observe(ExecutionPhase.retrying, activity.createdAt, progress: false);
          continue;
        }
        if (title.startsWith('[command:stalled]')) {
          observe(ExecutionPhase.unconfirmed, activity.createdAt,
              progress: false);
          continue;
        }
        if ([
          '[status]',
          '[thread]',
          '[debug:',
          '[moderation]',
          '[codex:watchdog]'
        ].any(title.startsWith)) {
          continue;
        }
        final at = activity.updatedAt ?? activity.createdAt;
        if (activity.kind == DomainActivityKind.approval &&
            activity.state == DomainEntityState.awaitingApproval) {
          observe(ExecutionPhase.awaitingApproval, at);
        } else if (activity.kind == DomainActivityKind.toolCall &&
            activity.state == DomainEntityState.running) {
          observe(
              activity.payload['process_id'] == null
                  ? ExecutionPhase.waitingForTool
                  : ExecutionPhase.runningCommand,
              at);
        } else if (activity.kind != DomainActivityKind.progress) {
          observe(ExecutionPhase.thinking, at);
        }
      }
    }
    if (turn.status == DomainTurnStatus.awaitingApproval) {
      phase = ExecutionPhase.awaitingApproval;
    }
    return ExecutionHealth(
        phase: phase, phaseStartedAt: phaseAt, lastProgressAt: progressAt);
  }
}

class DomainTurn {
  const DomainTurn(
      {required this.id,
      required this.sequence,
      required this.version,
      required this.status,
      required this.inputMode,
      required this.userMessage,
      required this.segments,
      required this.artifacts,
      this.finalAssistantMessageId,
      this.retryOf,
      this.replyToMessageId,
      this.terminalError,
      this.outputIncomplete = false,
      this.execution});
  final String id;
  final int sequence, version;
  final DomainTurnStatus status;
  final String inputMode;
  final DomainMessage userMessage;
  final List<DomainSegment> segments;
  final List<DomainArtifact> artifacts;
  final String? finalAssistantMessageId;
  final String? retryOf, replyToMessageId, terminalError;
  final bool outputIncomplete;
  final ExecutionHealth? execution;
  factory DomainTurn.fromJson(Map<String, dynamic> json) => DomainTurn(
        id: json['id'] as String,
        sequence: (json['sequence'] as num?)?.toInt() ?? 0,
        version: (json['version'] as num?)?.toInt() ?? 0,
        status: parseDomainTurnStatus(json['status'] as String? ?? 'accepted'),
        inputMode: json['input_mode'] as String? ?? 'text',
        userMessage: DomainMessage.fromJson(
            json['user_message'] as Map<String, dynamic>),
        segments: (json['segments'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(DomainSegment.fromJson)
            .toList(growable: false),
        artifacts: (json['artifacts'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(DomainArtifact.fromJson)
            .toList(growable: false),
        finalAssistantMessageId: json['final_assistant_message_id'] as String?,
        retryOf: json['retry_of'] as String?,
        replyToMessageId: json['reply_to_message_id'] as String?,
        terminalError: json['terminal_error'] as String?,
        outputIncomplete: json['output_incomplete'] == true,
        execution: json['execution'] is Map<String, dynamic>
            ? ExecutionHealth.fromJson(
                json['execution'] as Map<String, dynamic>)
            : null,
      );
}

class DomainSession {
  const DomainSession(
      {required this.id,
      required this.projectId,
      required this.title,
      required this.agentId,
      required this.status,
      required this.version,
      this.terminalBusy = false,
      this.approvalMode = ApprovalMode.smart,
      this.activeTurnId,
      this.pendingApprovalId,
      required this.unreadCount,
      this.lastMessagePreview,
      required this.createdAt,
      required this.updatedAt});
  final String id, projectId, title, agentId;
  final DomainSessionStatus status;
  final bool terminalBusy;
  final ApprovalMode approvalMode;
  final int version, unreadCount;
  final String? activeTurnId, pendingApprovalId, lastMessagePreview;
  final DateTime createdAt, updatedAt;
  factory DomainSession.fromJson(Map<String, dynamic> json) => DomainSession(
        id: json['id'] as String,
        projectId: json['project_id'] as String,
        title: json['title'] as String,
        agentId: json['agent'] as String,
        status: parseDomainSessionStatus(json['status'] as String? ?? 'idle'),
        version: (json['version'] as num?)?.toInt() ?? 0,
        terminalBusy: json['terminal_busy'] == true,
        approvalMode: ApprovalMode.fromJson(
            (json['config'] as Map<String, dynamic>?)?['approval_mode']),
        activeTurnId: json['active_turn_id'] as String?,
        pendingApprovalId: json['pending_approval_id'] as String?,
        unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
        lastMessagePreview: json['last_message_preview'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );
}

class DomainQueuedTurn {
  const DomainQueuedTurn({
    required this.queueId,
    required this.messageId,
    required this.content,
    required this.inputMode,
    required this.createdAt,
    required this.attachments,
    this.bodyParts,
  });

  final String queueId, messageId, content, inputMode;
  final DateTime createdAt;
  final List<DomainAttachment> attachments;
  final List<MessageBodyPart>? bodyParts;

  factory DomainQueuedTurn.fromJson(Map<String, dynamic> json) => DomainQueuedTurn(
        queueId: json['queue_id'] as String,
        messageId: json['message_id'] as String,
        content: json['content'] as String,
        inputMode: json['input_mode'] as String? ?? 'text',
        createdAt: DateTime.parse(json['created_at'] as String),
        attachments: (json['attachments'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(DomainAttachment.fromJson)
            .toList(growable: false),
        bodyParts: (json['body_parts'] as List<dynamic>?)
            ?.map((part) => MessageBodyPart.fromJson(part as Map<String, dynamic>))
            .toList(growable: false),
      );
}

class DomainSessionState {
  const DomainSessionState(
      {required this.session,
      required this.turns,
      required this.cursor,
      this.hasMoreTurns = false,
      this.nextBeforeSequence,
      this.queued,
      this.agUiCursor,
      this.hasDurableSessionEvents = false,
      this.supportsDurableSteering = false,
      this.supportsDurableCancellation = false,
      this.supportsDurableApproval = false,
      this.supportsDurableAnswer = false,
      this.supportsCodexFork = false});
  final DomainSession session;
  final List<DomainTurn> turns;
  final int cursor;
  final String? agUiCursor;
  final bool hasDurableSessionEvents;
  final bool supportsDurableSteering;
  final bool supportsDurableCancellation;
  final bool supportsDurableApproval;
  final bool supportsDurableAnswer;
  final bool supportsCodexFork;
  final List<DomainQueuedTurn>? queued;
  final bool hasMoreTurns;
  final int? nextBeforeSequence;
  factory DomainSessionState.fromJson(Map<String, dynamic> json) =>
      DomainSessionState(
        session:
            DomainSession.fromJson(json['session'] as Map<String, dynamic>),
        turns: (json['turns'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(DomainTurn.fromJson)
            .toList(growable: false),
        queued: (json['queued'] as List<dynamic>?)
            ?.map((entry) => DomainQueuedTurn.fromJson(entry as Map<String, dynamic>))
            .toList(growable: false),
        cursor: switch (json['cursor']) { final num value => value.toInt(), _ => 0 },
        agUiCursor: json['format'] == 'ag-ui-v1'
            ? json['cursor'] as String
            : json['ag_ui_cursor'] as String?,
        hasDurableSessionEvents: switch (json['capabilities']) {
          {'durable_commands': true, 'ag_ui_events_v1': true} => true,
          _ => false,
        },
        supportsDurableSteering: switch (json['capabilities']) {
          {'durable_steer': true} => true,
          _ => false,
        },
        supportsDurableCancellation: switch (json['capabilities']) {
          {'durable_cancel': true} => true,
          _ => false,
        },
        supportsDurableApproval: switch (json['capabilities']) {
          {'durable_approval': true} => true,
          _ => false,
        },
        supportsDurableAnswer: switch (json['capabilities']) {
          {'durable_answer': true} => true,
          _ => false,
        },
        supportsCodexFork: switch (json['capabilities']) {
          {'codex_fork': true} => true,
          _ => false,
        },
        hasMoreTurns: json['has_more_turns'] as bool? ?? false,
        nextBeforeSequence: (json['next_before_sequence'] as num?)?.toInt(),
      );
}

enum ReasoningEffort {
  low('low'),
  medium('medium'),
  high('high'),
  xhigh('xhigh'),
  max('max');

  const ReasoningEffort(this.apiValue);

  final String apiValue;
}

const selectableReasoningEfforts = [
  ReasoningEffort.low,
  ReasoningEffort.medium,
  ReasoningEffort.high,
];

enum ApprovalMode {
  manual,
  smart,
  auto;

  static ApprovalMode fromJson(Object? value) =>
      values.where((mode) => mode.name == value).firstOrNull ?? smart;
}

enum ApprovalChoice {
  accept,
  acceptForSession,
  alwaysAllow,
  decline,
  cancel,
}

class AgentDescriptor {
  const AgentDescriptor({
    required this.id,
    required this.label,
    this.runtimeKind,
    this.aliases = const [],
    this.selectable = true,
    this.defaultSelected = false,
    this.compatibleFormats = const [],
  });

  final String id;
  final String label;
  final String? runtimeKind;
  String get engineId => runtimeKind ?? id;
  String? get runtimePluginId =>
      runtimeKind != null && id.startsWith('plugin:')
          ? id.substring('plugin:'.length)
          : null;
  final List<String> aliases;
  final bool selectable;
  final bool defaultSelected;
  final List<ApiFormat> compatibleFormats;

  bool matches(String value) {
    return value == id || aliases.contains(value);
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'label': label,
      if (runtimeKind != null) 'kind': runtimeKind,
      'aliases': aliases,
      'selectable': selectable,
      'default_selected': defaultSelected,
      'compatible_formats': compatibleFormats.map((format) => format.id).toList(
            growable: false,
          ),
    };
  }

  factory AgentDescriptor.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String?)?.trim();
    final legacyKind = (json['kind'] as String?)?.trim();
    final resolvedId = (id != null && id.isNotEmpty) ? id : (legacyKind ?? '');
    final compatibleFormats = parseApiFormats(
      json['compatible_formats'] as List<dynamic>?,
    );
    final trimmedLabel = (json['label'] as String?)?.trim();
    return AgentDescriptor(
      id: resolvedId.isNotEmpty ? resolvedId : 'unknown',
      runtimeKind: legacyKind,
      label: trimmedLabel?.isNotEmpty == true
          ? trimmedLabel!
          : (resolvedId.isNotEmpty ? resolvedId : 'Agent'),
      aliases: _readStringList(json['aliases']) ?? const [],
      selectable: json['selectable'] as bool? ?? true,
      defaultSelected: json['default_selected'] as bool? ?? false,
      compatibleFormats: compatibleFormats,
    );
  }
}

AgentDescriptor fallbackAgentDescriptor(String? resolvedId) {
  final normalized = resolvedId?.trim() ?? '';
  return AgentDescriptor(
    id: normalized.isEmpty ? 'unknown' : normalized,
    label: normalized.isEmpty ? 'Agent' : normalized,
    compatibleFormats: const [],
  );
}

List<String>? _readStringList(Object? value) {
  if (value is! List) {
    return null;
  }
  return List.unmodifiable(
    value.whereType<String>().map((item) => item.trim()).where((item) {
      return item.isNotEmpty;
    }),
  );
}

class ApprovalRequest {
  const ApprovalRequest({
    required this.requestId,
    required this.kind,
    required this.allowAcceptForSession,
    required this.allowCancel,
    required this.resolvable,
    this.command,
    this.reason,
    this.autoApprovalReason,
    this.autoApprovalReasonKind,
  });

  final String requestId;
  final String kind;
  final String? command;
  final String? reason;
  final String? autoApprovalReason;
  final String? autoApprovalReasonKind;
  final bool allowAcceptForSession;
  final bool allowCancel;
  final bool resolvable;

  factory ApprovalRequest.fromJson(Map<String, dynamic> json) {
    return ApprovalRequest(
      // JSON-RPC ids may be numbers (for example Codex app-server uses 0).
      // Keep the UI and approval endpoint on the same string representation.
      requestId: '${json['request_id']}',
      // Older/partial approval payloads may omit the request kind. Keep the
      // request renderable instead of failing while projecting session state.
      kind: json['kind'] as String? ?? 'approval',
      command: json['command'] as String?,
      reason: json['reason'] as String?,
      autoApprovalReason: json['auto_approval_reason'] as String?,
      autoApprovalReasonKind: json['auto_approval_reason_kind'] as String?,
      allowAcceptForSession: json['allow_accept_for_session'] as bool? ?? false,
      allowCancel: json['allow_cancel'] as bool? ?? false,
      resolvable: json['resolvable'] as bool? ?? true,
    );
  }
}

class PiExtensionUiRequest {
  const PiExtensionUiRequest({
    required this.requestId,
    required this.method,
    required this.payload,
    this.extensionId,
    this.timeoutMs,
  });

  final String requestId;
  final String method;
  final Map<String, dynamic> payload;
  final String? extensionId;
  final int? timeoutMs;

  factory PiExtensionUiRequest.fromJson(Map<String, dynamic> json) {
    return PiExtensionUiRequest(
      requestId: '${json['request_id']}',
      method: json['method'] as String? ?? '',
      payload: json['payload'] is Map<String, dynamic>
          ? json['payload'] as Map<String, dynamic>
          : const <String, dynamic>{},
      extensionId: json['extension_id'] as String?,
      timeoutMs: (json['timeout_ms'] as num?)?.toInt(),
    );
  }
}

class ProjectAiApprovalSettings {
  const ProjectAiApprovalSettings({
    this.prompt = '',
  });

  final String prompt;

  factory ProjectAiApprovalSettings.fromJson(Map<String, dynamic> json) {
    return ProjectAiApprovalSettings(
      prompt: json['prompt'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'prompt': prompt,
      };
}

class ClientAuthRequest {
  const ClientAuthRequest({
    required this.requestId,
    required this.status,
    this.token,
    this.createdAt,
    this.serverDeadline,
  });

  final String requestId;
  final String status;
  final String? token;
  final DateTime? createdAt;
  final DateTime? serverDeadline;
  DateTime? get expiresAt => serverDeadline ?? createdAt?.add(const Duration(minutes: 15));

  bool get isPending => status == 'pending';
  bool get isApproved => token != null && token!.isNotEmpty;

  factory ClientAuthRequest.fromJson(Map<String, dynamic> json) {
    return ClientAuthRequest(
      requestId: (json['request_id'] as String?) ?? '',
      status: (json['status'] as String?) ?? 'pending',
      token: json['token'] as String?,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
      serverDeadline: DateTime.tryParse(json['expires_at'] as String? ?? ''),
    );
  }
}

class AgentSummary {
  const AgentSummary({
    required this.descriptor,
    required this.installed,
    required this.installHint,
    this.installedPath,
  });

  final AgentDescriptor descriptor;
  final bool installed;
  final String installHint;
  final String? installedPath;

  String get id => descriptor.id;
  String get label => descriptor.label;
  List<String> get aliases => descriptor.aliases;
  bool get selectable => descriptor.selectable;
  bool get defaultSelected => descriptor.defaultSelected;
  List<ApiFormat> get compatibleFormats => descriptor.compatibleFormats;

  Map<String, dynamic> toJson() {
    return {
      ...descriptor.toJson(),
      'installed': installed,
      'install_hint': installHint,
      if (installedPath != null) 'installed_path': installedPath,
    };
  }

  factory AgentSummary.fromJson(Map<String, dynamic> json) {
    return AgentSummary(
      descriptor: AgentDescriptor.fromJson(json),
      installed: json['installed'] as bool? ?? false,
      installHint: json['install_hint'] as String? ?? '',
      installedPath: json['installed_path'] as String?,
    );
  }
}

class AgentInstallResult {
  const AgentInstallResult({
    required this.agentId,
    required this.success,
    this.message,
    this.installedPath,
  });

  final String agentId;
  final bool success;
  final String? message;
  final String? installedPath;

  factory AgentInstallResult.fromJson(Map<String, dynamic> json) {
    return AgentInstallResult(
      agentId: json['agent'] as String? ?? '',
      success: json['success'] as bool? ?? false,
      message: json['message'] as String?,
      installedPath: json['installed_path'] as String?,
    );
  }
}

class AgentCommand {
  const AgentCommand({
    required this.name,
    this.description,
    this.agentId,
    this.aliases = const [],
  });

  final String name;
  final String? description;
  final String? agentId;
  final List<String> aliases;

  factory AgentCommand.fromJson(Map<String, dynamic> json) {
    return AgentCommand(
      name: json['name'] as String? ?? '',
      description: json['description'] as String?,
      agentId: json['agent_id'] as String? ?? json['agent'] as String?,
      aliases: _readStringList(json['aliases']) ?? const [],
    );
  }
}

class FileCompletionItem {
  const FileCompletionItem({
    required this.path,
    required this.isDir,
  });

  final String path;
  final bool isDir;

  factory FileCompletionItem.fromJson(Map<String, dynamic> json) {
    return FileCompletionItem(
      path: json['path'] as String? ?? '',
      isDir: json['is_dir'] as bool? ?? false,
    );
  }
}

class ProjectSummary {
  const ProjectSummary({
    required this.id,
    required this.name,
    required this.rootPath,
    required this.updatedAt,
    required this.sessionCount,
    this.lastSessionPreview,
    this.gitBranch,
    this.gitStatus,
    this.iconDataUri,
  });

  final String? iconDataUri;
  final String id;
  final String name;
  final String rootPath;
  final DateTime updatedAt;
  final int sessionCount;
  final String? lastSessionPreview;
  final String? gitBranch;
  final ProjectGitStatus? gitStatus;

  ProjectSummary copyWith({
    String? id,
    String? name,
    String? rootPath,
    DateTime? updatedAt,
    int? sessionCount,
    String? lastSessionPreview,
    String? gitBranch,
    bool clearGitBranch = false,
    ProjectGitStatus? gitStatus,
    bool clearGitStatus = false,
    String? iconDataUri,
    bool clearIcon = false,
  }) {
    return ProjectSummary(
      iconDataUri: clearIcon ? null : iconDataUri ?? this.iconDataUri,
      id: id ?? this.id,
      name: name ?? this.name,
      rootPath: rootPath ?? this.rootPath,
      updatedAt: updatedAt ?? this.updatedAt,
      sessionCount: sessionCount ?? this.sessionCount,
      lastSessionPreview: lastSessionPreview ?? this.lastSessionPreview,
      gitBranch: clearGitBranch ? null : gitBranch ?? this.gitBranch,
      gitStatus: clearGitStatus ? null : gitStatus ?? this.gitStatus,
    );
  }

  factory ProjectSummary.fromJson(Map<String, dynamic> json) {
    return ProjectSummary(
      iconDataUri: json['icon_data_uri'] as String?,
      id: json['id'] as String,
      name: json['name'] as String,
      rootPath: json['root_path'] as String,
      updatedAt: DateTime.parse(json['updated_at'] as String),
      sessionCount: json['session_count'] as int,
      lastSessionPreview: json['last_session_preview'] as String?,
      gitBranch: json['git_branch'] as String?,
      gitStatus: parseProjectGitStatus(json['git_status'] as String?),
    );
  }
}

class CodexProfileSummary {
  const CodexProfileSummary(
      {required this.id, required this.name, this.baseUrl, this.model});

  final String id;
  final String name;
  final String? baseUrl;
  final String? model;

  factory CodexProfileSummary.fromJson(Map<String, dynamic> json) =>
      CodexProfileSummary(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        baseUrl: json['base_url'] as String?,
        model: json['model'] as String?,
      );
}

enum ProjectGitStatus { clean, dirty }

ProjectGitStatus? parseProjectGitStatus(String? value) {
  switch (value) {
    case 'clean':
      return ProjectGitStatus.clean;
    case 'dirty':
      return ProjectGitStatus.dirty;
    default:
      return null;
  }
}

SessionStatus parseSessionStatus(String value) {
  switch (value) {
    case 'idle':
      return SessionStatus.idle;
    case 'running':
      return SessionStatus.running;
    case 'awaiting_approval':
      return SessionStatus.awaitingApproval;
    case 'interrupted':
      return SessionStatus.interrupted;
    case 'waiting':
      return SessionStatus.waiting;
    case 'failed':
      return SessionStatus.failed;
    default:
      return SessionStatus.idle;
  }
}

MessageRole parseMessageRole(String value) {
  switch (value) {
    case 'user':
      return MessageRole.user;
    case 'system':
      return MessageRole.system;
    default:
      return MessageRole.assistant;
  }
}

ReasoningEffort? parseReasoningEffort(String? value) {
  switch (value) {
    case 'low':
      return ReasoningEffort.low;
    case 'medium':
      return ReasoningEffort.medium;
    case 'high':
      return ReasoningEffort.high;
    case 'xhigh':
      return ReasoningEffort.xhigh;
    case 'max':
      return ReasoningEffort.max;
    default:
      return null;
  }
}

ApprovalChoice parseApprovalChoice(String value) {
  switch (value) {
    case 'accept':
      return ApprovalChoice.accept;
    case 'accept_for_session':
      return ApprovalChoice.acceptForSession;
    case 'always_allow':
      return ApprovalChoice.alwaysAllow;
    case 'decline':
      return ApprovalChoice.decline;
    case 'cancel':
      return ApprovalChoice.cancel;
    default:
      return ApprovalChoice.accept;
  }
}

class SessionSummary {
  const SessionSummary({
    required this.id,
    this.appCreated,
    required this.projectId,
    required this.title,
    required this.agentId,
    required this.briefReplyMode,
    this.approvalMode = ApprovalMode.smart,
    required this.status,
    required this.updatedAt,
    required this.unreadCount,
    this.lastMessagePreview,
    this.pendingApproval,
    this.errorMessage,
    this.providerId,
    this.reasoningEffort,
    this.model,
    this.forkedFromSessionId,
    this.runtimeSessionRef,
    this.profileId,
    this.profileName,
  });

  final String id;
  final bool? appCreated;
  final String projectId;
  final String title;
  final String agentId;
  final bool briefReplyMode;
  final ApprovalMode approvalMode;
  final SessionStatus status;
  final DateTime updatedAt;
  final int unreadCount;
  final String? lastMessagePreview;
  final ApprovalRequest? pendingApproval;
  final String? errorMessage;
  final String? providerId;
  final ReasoningEffort? reasoningEffort;
  final String? model;
  final String? forkedFromSessionId;
  final String? runtimeSessionRef;
  final String? profileId;
  final String? profileName;

  SessionSummary copyWith({
    bool? appCreated,
    String? id,
    String? projectId,
    String? title,
    String? agentId,
    bool? briefReplyMode,
    ApprovalMode? approvalMode,
    SessionStatus? status,
    DateTime? updatedAt,
    int? unreadCount,
    String? lastMessagePreview,
    ApprovalRequest? pendingApproval,
    bool clearPendingApproval = false,
    String? errorMessage,
    bool clearErrorMessage = false,
    String? providerId,
    bool clearProviderId = false,
    ReasoningEffort? reasoningEffort,
    bool clearReasoningEffort = false,
    String? model,
    bool clearModel = false,
    String? forkedFromSessionId,
    bool clearForkedFromSessionId = false,
    String? runtimeSessionRef,
    bool clearRuntimeSessionRef = false,
    String? profileId,
    String? profileName,
  }) {
    return SessionSummary(
      appCreated: appCreated ?? this.appCreated,
      id: id ?? this.id,
      projectId: projectId ?? this.projectId,
      title: title ?? this.title,
      agentId: agentId ?? this.agentId,
      briefReplyMode: briefReplyMode ?? this.briefReplyMode,
      approvalMode: approvalMode ?? this.approvalMode,
      status: status ?? this.status,
      updatedAt: updatedAt ?? this.updatedAt,
      unreadCount: unreadCount ?? this.unreadCount,
      lastMessagePreview: lastMessagePreview ?? this.lastMessagePreview,
      pendingApproval:
          clearPendingApproval ? null : pendingApproval ?? this.pendingApproval,
      errorMessage:
          clearErrorMessage ? null : errorMessage ?? this.errorMessage,
      providerId: clearProviderId ? null : providerId ?? this.providerId,
      reasoningEffort:
          clearReasoningEffort ? null : reasoningEffort ?? this.reasoningEffort,
      model: clearModel ? null : model ?? this.model,
      forkedFromSessionId: clearForkedFromSessionId
          ? null
          : forkedFromSessionId ?? this.forkedFromSessionId,
      runtimeSessionRef: clearRuntimeSessionRef
          ? null
          : runtimeSessionRef ?? this.runtimeSessionRef,
      profileId: profileId ?? this.profileId,
      profileName: profileName ?? this.profileName,
    );
  }

  factory SessionSummary.fromJson(Map<String, dynamic> json) {
    return SessionSummary(
      appCreated: json['app_created'] as bool?,
      id: json['id'] as String,
      projectId: json['project_id'] as String,
      title: json['title'] as String,
      agentId: json['agent'] as String,
      briefReplyMode: json['brief_reply_mode'] as bool? ?? false,
      approvalMode: ApprovalMode.fromJson(json['approval_mode']),
      status: parseSessionStatus(json['status'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      unreadCount: json['unread_count'] as int,
      lastMessagePreview: json['last_message_preview'] as String?,
      errorMessage: json['error_message'] as String?,
      providerId: json['provider_id'] as String?,
      reasoningEffort:
          parseReasoningEffort(json['reasoning_effort'] as String?),
      model: json['model'] as String?,
      forkedFromSessionId: json['forked_from_session_id'] as String?,
      runtimeSessionRef: json['runtime_session_ref'] as String?,
      profileId: json['profile_id'] as String?,
      profileName: json['profile_name'] as String?,
      pendingApproval: json['pending_approval'] == null
          ? null
          : ApprovalRequest.fromJson(
              json['pending_approval'] as Map<String, dynamic>,
            ),
    );
  }
}

class SessionDetail {
  const SessionDetail({
    required this.session,
    this.gitStatus,
    this.diffs = const <Map<String, dynamic>>[],
  });

  final SessionSummary session;
  final GitStatusDetail? gitStatus;
  final List<Map<String, dynamic>> diffs;

  factory SessionDetail.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>? ?? json;
    final gitStatus = data['git_status'];
    return SessionDetail(
      session: SessionSummary.fromJson(data['session'] as Map<String, dynamic>),
      gitStatus: gitStatus == null
          ? null
          : GitStatusDetail.fromJson(gitStatus as Map<String, dynamic>),
      diffs: (data['diffs'] as List<dynamic>? ?? const <dynamic>[])
          .whereType<Map<String, dynamic>>()
          .toList(growable: false),
    );
  }
}

class SessionInformation {
  const SessionInformation({
    required this.repositories,
    required this.changedFiles,
    this.overviewSections = const [],
  });

  final List<SessionRepository>? repositories;
  final List<String> changedFiles;
  final List<SessionPluginOverview> overviewSections;

  factory SessionInformation.fromJson(Map<String, dynamic> json) =>
      SessionInformation(
        repositories: (json['repositories'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .map(SessionRepository.fromJson)
            .toList(growable: false),
        changedFiles: (json['changed_files'] as List? ?? const [])
            .whereType<String>()
            .toList(growable: false),
        overviewSections: (json['overview_sections'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(SessionPluginOverview.fromJson)
            .toList(growable: false),
      );
}

class SessionRepository {
  const SessionRepository({
    required this.name,
    required this.path,
    this.status,
  });

  final String name, path;
  final GitStatusDetail? status;

  factory SessionRepository.fromJson(Map<String, dynamic> json) =>
      SessionRepository(
        name: json['name'] as String,
        path: json['path'] as String,
        status: json['status'] is Map<String, dynamic>
            ? GitStatusDetail.fromJson(json['status'] as Map<String, dynamic>)
            : null,
      );
}

class GitStatusDetail {
  const GitStatusDetail({
    required this.dirty,
    required this.staged,
    required this.unstaged,
    required this.untracked,
    this.stagedCount,
    this.unstagedCount,
    this.untrackedCount,
    this.changedCount,
    this.ahead,
    this.branch,
    this.behind,
  });

  final bool dirty;
  final bool staged;
  final bool unstaged;
  final bool untracked;
  final int? stagedCount;
  final int? unstagedCount;
  final int? untrackedCount;
  final int? changedCount;
  final int? ahead;
  final String? branch;
  final int? behind;

  String get label {
    final parts = <String>[];
    final aheadCount = ahead;
    if (aheadCount != null && aheadCount > 0) {
      parts.add('ahead $aheadCount');
    }
    final behindCount = behind;
    if (behindCount != null && behindCount > 0) {
      parts.add('behind $behindCount');
    }
    final totalChanged = changedCount;
    if (totalChanged != null && totalChanged > 0) {
      parts.add('$totalChanged changed');
    } else if (dirty) {
      parts.add('dirty');
    }
    return parts.join(' · ');
  }

  factory GitStatusDetail.fromJson(Map<String, dynamic> json) {
    return GitStatusDetail(
      dirty: json['dirty'] as bool? ?? false,
      staged: json['staged'] as bool? ?? false,
      unstaged: json['unstaged'] as bool? ?? false,
      untracked: json['untracked'] as bool? ?? false,
      stagedCount: _readOptionalInt(json['staged_count']),
      unstagedCount: _readOptionalInt(json['unstaged_count']),
      untrackedCount: _readOptionalInt(json['untracked_count']),
      changedCount: _readOptionalInt(json['changed_count']),
      ahead: _readOptionalInt(json['ahead']),
      branch: json['branch'] as String?,
      behind: _readOptionalInt(json['behind']),
    );
  }

  static int? _readOptionalInt(Object? value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    return null;
  }
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.sessionId,
    required this.role,
    required this.content,
    required this.createdAt,
    this.activityPayload,
    this.replyToMessageId,
    this.failedTurnId,
  });

  final String id;
  final String sessionId;
  final MessageRole role;
  final String content;
  final DateTime createdAt;

  /// Provider activity data kept on local/domain-projected system messages.
  /// Compatibility API messages do not include this field.
  final Map<String, dynamic>? activityPayload;
  final String? replyToMessageId, failedTurnId;

  ChatMessage copyWith({
    String? id,
    String? sessionId,
    MessageRole? role,
    String? content,
    DateTime? createdAt,
    Map<String, dynamic>? activityPayload,
    String? replyToMessageId,
    String? failedTurnId,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      role: role ?? this.role,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
      activityPayload: activityPayload ?? this.activityPayload,
      replyToMessageId: replyToMessageId ?? this.replyToMessageId,
      failedTurnId: failedTurnId ?? this.failedTurnId,
    );
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] as String,
      sessionId: json['session_id'] as String,
      role: parseMessageRole(json['role'] as String),
      content: json['content'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}
