import '../services/call_spoken_reply.dart';
import '../services/conversation_voice_call.dart';
import '../services/ag_ui_session_events.dart';
import '../services/session_outbox/session_outbox.dart';
import '../widgets/outbox_attachment_preview.dart';
import '../widgets/reply_recovery_card.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/workspace_agent_panel.dart';
import '../widgets/model_selection_panel.dart';
import '../widgets/composer_settings_dropdown.dart';
import '../widgets/approval_mode_selector.dart';
import '../widgets/message_composer.dart';
import '../widgets/message_bubble.dart';
import '../widgets/message_media_card.dart';
import '../widgets/attachment_draft_controller.dart';
import '../widgets/message_markdown.dart';
import 'acceptance_screen.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../app_routes.dart';
import '../widgets/agent_skill_input.dart';
import '../widgets/skill_suggestion_status.dart';
import '../services/session_file_access.dart';
import '../services/composer_attachments.dart';
import '../widgets/session_file_preview.dart';
import '../widgets/session_file_preview_host.dart';
import '../widgets/session_attachment_preview.dart';
import '../widgets/agent_question_dialog.dart';
import '../widgets/mcp_elicitation_dialog.dart';
import '../widgets/mcp_content_view.dart';
import 'agent_resources_screen.dart';
import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../message_file_citation.dart';
import '../message_image_paths.dart';
import '../models.dart';
import '../responsive/app_responsive_layout.dart';
import '../session_controller.dart';
import '../plugins/omni_plugin_labels.dart';
import '../plugins/speech_plugin_models.dart';
import '../plugins/speech_plugin_registry.dart';
import '../services/cloud_speech_service.dart';
import '../services/notification_service.dart';
import '../services/push_service.dart';
import '../services/audio_recording_service.dart';
import '../services/bridge_realtime_asr_service.dart';
import '../services/local_vad_service.dart';
import '../services/speech_input_service.dart';
import '../services/tts_service.dart';
import '../settings/app_settings.dart';
import '../shortcuts/recent_session_shortcuts.dart';
import '../shortcuts/desktop_shortcut_scope.dart';
import '../services/desktop_window_service.dart';
import '../services/session_preview_destination.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/anchored_overlay_panel.dart';
import '../widgets/app_back_header.dart';
import '../widgets/app_page_header.dart';
import '../widgets/app_navigation_scaffold.dart';
import '../widgets/app_skeleton.dart';
import '../widgets/link_context_menu.dart';
import '../widgets/new_session_flow.dart';
import '../widgets/session_call_mode_view.dart';
import '../widgets/session_activity.dart';
import '../widgets/project_runtime_status_strip.dart';
import '../widgets/session_execution_status_card.dart';
import '../widgets/session_information_panel.dart';
import '../widgets/session_agent_options.dart';
import '../services/agent_file_updates.dart';
import '../widgets/workspace_assistant_style.dart';
import 'project_runtime_screen.dart';
import '../../l10n/generated/app_localizations.dart';

String _shellQuote(String value) => "'${value.replaceAll("'", "'\\''")}'";

@visibleForTesting
Set<String> resolveTransientLiveMessageIdsForServerRefresh({
  required bool isSessionRunning,
  required Map<String, String> transientMessageTurnUserIds,
  required Iterable<ChatMessage> liveMessages,
  required Iterable<ChatMessage> serverMessages,
  required bool Function(String existing, String incoming)
      contentsAreEquivalent,
}) {
  if (isSessionRunning || transientMessageTurnUserIds.isEmpty) {
    return const <String>{};
  }
  final liveMessagesById = <String, ChatMessage>{
    for (final message in liveMessages) message.id: message,
  };
  final serverAssistantMessagesByTurnUserId = <String, List<ChatMessage>>{};
  String? currentTurnUserId;
  for (final message in serverMessages) {
    if (message.role == MessageRole.user) {
      currentTurnUserId = message.id;
    } else if (message.role == MessageRole.assistant &&
        currentTurnUserId != null) {
      serverAssistantMessagesByTurnUserId
          .putIfAbsent(currentTurnUserId, () => <ChatMessage>[])
          .add(message);
    }
  }
  return transientMessageTurnUserIds.entries
      .where((entry) {
        final liveMessage = liveMessagesById[entry.key];
        return liveMessage != null &&
            (serverAssistantMessagesByTurnUserId[entry.value] ?? const []).any(
              (serverMessage) =>
                  serverMessage.sessionId == liveMessage.sessionId &&
                  contentsAreEquivalent(
                    serverMessage.content,
                    liveMessage.content,
                  ),
            );
      })
      .map((entry) => entry.key)
      .toSet();
}

class _ThrottledAnimation extends ChangeNotifier implements Animation<double> {
  _ThrottledAnimation(this._parent, {required this.interval})
      : _value = _parent.value {
    _parent.addListener(_handleTick);
  }

  final Animation<double> _parent;
  final Duration interval;
  final Stopwatch _stopwatch = Stopwatch()..start();
  late double _value;
  Duration _lastNotification = Duration.zero;

  void _handleTick() {
    final elapsed = _stopwatch.elapsed;
    if (elapsed - _lastNotification < interval) return;
    _lastNotification = elapsed;
    _value = _parent.value;
    notifyListeners();
  }

  @override
  double get value => _value;

  @override
  AnimationStatus get status => _parent.status;

  @override
  bool get isDismissed => status == AnimationStatus.dismissed;

  @override
  bool get isCompleted => status == AnimationStatus.completed;

  @override
  bool get isAnimating =>
      status == AnimationStatus.forward || status == AnimationStatus.reverse;

  @override
  bool get isForwardOrCompleted =>
      status == AnimationStatus.forward || status == AnimationStatus.completed;

  @override
  Animation<U> drive<U>(Animatable<U> child) => child.animate(this);

  @override
  String toStringDetails() => '$status ${value.toStringAsFixed(3)}';

  @override
  void addStatusListener(AnimationStatusListener listener) {
    _parent.addStatusListener(listener);
  }

  @override
  void removeStatusListener(AnimationStatusListener listener) {
    _parent.removeStatusListener(listener);
  }

  @override
  void dispose() {
    _parent.removeListener(_handleTick);
    super.dispose();
  }
}

class SessionDetailScreen extends StatefulWidget {
  const SessionDetailScreen({
    super.key,
    required this.session,
    this.sessionInitializer,
    this.initialDraft,
    this.client,
    this.enableSpeechServices = true,
    this.audioRecordingService,
    this.speechInputService,
    this.ttsService,
    this.bridgeRealtimeAsrService,
    this.localVadService,
    this.pickImages,
    this.readClipboardText,
    this.readClipboardAttachments,
    this.openPreviewWindow,
  });

  static const routeName = '/session';

  final SessionSummary session;
  final String? initialDraft;
  final Future<SessionSummary> Function()? sessionInitializer;
  final BridgeClient? client;
  final bool enableSpeechServices;
  final AudioRecordingService? audioRecordingService;
  final SpeechInputService? speechInputService;
  final TtsService? ttsService;
  final BridgeRealtimeAsrService? bridgeRealtimeAsrService;
  final LocalVadService? localVadService;
  final Future<List<String>> Function()? pickImages;
  final Future<String?> Function()? readClipboardText;
  final Future<List<String>> Function()? readClipboardAttachments;
  final Future<void> Function(Uri)? openPreviewWindow;

  @override
  State<SessionDetailScreen> createState() => _SessionDetailScreenState();
}

enum _ComposerSettingsPanelSection {
  agent,
  profile,
  provider,
  reasoning,
  model,
}

typedef _AgentCommandsScope = ({
  BridgeClient client,
  int revision,
  String sessionId,
  String projectId,
  String agentId,
  String? profileId,
  bool draft,
});

class _SessionDetailScreenState extends State<SessionDetailScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static int _webSessionCount = 0;
  static const double _desktopRailWidth = 340;
  static const double _minConversationWidthForInlineRail = 460;
  static const double _desktopContentMaxWidth = 860;
  static const double _desktopComposerMaxWidth = 760;
  static const double _bottomAutoScrollThreshold = 96;
  static const double _topHistoryExpandThreshold = 72;
  static const double _messageBubbleMaxWidth = 320;
  static const double _assistantMessageBubbleWidthFactor = 0.92;
  static const double _callModeSpeechHintDelayRatio = 0.55;
  static const Duration _callModeTtsEchoGracePeriod = Duration(seconds: 6);
  static const Duration _callModeCommandAcceptedSpeechTimeout = Duration(
    seconds: 4,
  );
  static const int _messagePageLimit = 12;
  static const int _initialVisibleMessageLimit = 6;
  static const String _defaultProviderMenuValue =
      '__session_default_provider__';
  static const String _defaultReasoningEffortMenuValue =
      '__session_default_reasoning_effort__';
  static const String _defaultModelMenuValue = '__session_default_model__';
  late final _controller = AttachmentDraftController(text: widget.initialDraft)
    ..onOpenAttachment =
        ((_, attachment) => unawaited(_openDraftAttachment(attachment)))
    ..onAttachmentMenu = ((context, attachment) =>
        unawaited(_showDraftAttachmentMenu(context, attachment)));
  final _modelCustomController = TextEditingController();
  final _messageInputFocusNode = FocusNode(
    debugLabel: 'session-message-input-focus',
  );
  final _composerTextFieldKey = GlobalKey();
  final _composerSuggestionsOverlayController = OverlayPortalController();
  final _composerSettingsOverlayController = OverlayPortalController();
  final _imagePickerFocusNode = FocusNode(
    debugLabel: 'session-image-picker-focus',
  );
  final _sendButtonFocusNode = FocusNode(
    debugLabel: 'session-send-button-focus',
  );
  final _stopReplyFocusNode = FocusNode(
    debugLabel: 'session-stop-reply-focus',
  );
  final _voiceInputButtonFocusNode = FocusNode(
    debugLabel: 'session-voice-input-button-focus',
  );
  final _holdToTalkButtonKey = GlobalKey();
  final _approvalPrimaryFocusNode = FocusNode(
    debugLabel: 'session-approval-primary-focus',
  );
  final _scrollController = ScrollController();
  final _filePreviewHost = GlobalKey<SessionFilePreviewHostState>();
  late final AudioRecordingService _audioRecordingService;
  late final SpeechInputService _speechInputService;
  late final TtsService _ttsService;
  late final BridgeRealtimeAsrService _bridgeRealtimeAsrService;
  late final LocalVadService _localVadService;
  final Set<String> _autoSpokenAssistantMessageIds = <String>{};
  final Set<String> _notifiedAssistantMessageIds = <String>{};
  final Map<String, Timer> _pendingAssistantNotificationTimers = {};
  final Set<String> _streamingAssistantMessageIds = <String>{};
  final Map<String, String> _transientLiveMessageTurnUserIds =
      <String, String>{};
  final Map<String, _LocalMessageDraft> _localMessageStates = {};
  final _projectedOutboxIds = <String>{};
  final _outboxRecoveryRequested = <String>{};
  bool _savingOutboxMessage = false;
  bool _terminalBusy = false;
  bool _forkingSession = false;
  OutboxMessage? _savedComposerDraft;
  OutboxMessage? _applyingComposerDraft;
  String _savedComposerText = '';
  bool _applyingSavedComposerText = false;
  Future<void> _composerDraftWrites = Future<void>.value();
  int _composerDraftGeneration = 0;
  int _composerDraftApplyVersion = 0;
  int? _composerDraftConnectionRevision;
  final _shownWithdrawalFailures = <String>{};
  final Map<String, DomainEntityState> _domainInputStates = {};
  final Map<String, DomainQueuedTurn> _domainQueuedMessages = {};
  final _domainAttachmentMessages = <String,
      ({
    List<MessageBodyPart>? parts,
    List<DomainAttachment> attachments,
  })>{};
  final Set<String> _withdrawingQueueIds = {};
  final Set<String> _retryingReplyIds = {};
  final Set<String> _knownRetriedTurnIds = {};
  final Map<String, String> _retryReplyCommandIds = {};
  final Map<String, String> _retryReplyRequestErrors = {};
  final Map<String, String> _withdrawalCommandIds = {};
  final Set<String> _dismissedFailedInputIds = {};
  bool _steeringUnavailable = false;
  final Map<String, Future<File>> _videoFileFutures = {};
  final Map<String, _MessageImageReferencesCacheEntry> _imageReferencesCache =
      {};
  late SessionSummary _session;
  SessionController? _domainController;
  ({String turnId, DateTime progressAt})? _requestedExecutionDetails;
  final _conversationRevision = ValueNotifier<int>(0);
  final List<ChatMessage> _messages = [];
  final Map<String, int> _messageIndexById = <String, int>{};
  final Map<String, ChatMessage> _messageById = <String, ChatMessage>{};
  final List<_SessionDiffEntry> _sessionDiffs = <_SessionDiffEntry>[];
  late String _speechRouteSignature;
  bool _autoTaskAnalysisEnabled =
      appSettingsController.settings.autoTaskAnalysisEnabled;
  List<_ConversationTurn>? _cachedTurns;
  int? _cachedTurnsFingerprint;
  final List<Map<String, dynamic>> _pendingBridgeEventsDuringRestore = [];
  bool _domainProjectionScheduled = false;
  int? _domainProjectionCallbackId;
  StreamSubscription<Map<String, dynamic>>? _eventsSubscription;
  Timer? _eventsReconnectTimer;
  late final AnimationController _callModeOrbController;
  late final _ThrottledAnimation _callModeOrbAnimation;
  Timer? _speechStatusAutoDismissTimer;
  Timer? _callModeSpeechHintTimer;
  Timer? _refreshSessionSummaryDebounce;
  Timer? _refreshMessagesAfterIdleDebounce;
  Timer? _sessionIdCopiedResetTimer;
  Timer? _streamingMessageCacheDebounce;
  bool _callModeOrbAnimationSyncScheduled = false;
  bool _refreshSessionSummaryInFlight = false;
  bool _dispatchingQueuedLocalMessage = false;
  bool _returnFocusToComposerAfterReply = false;
  String? _cancellingPendingLocalMessageId;
  bool _composerSuggestionsOverlayShown = false;
  bool _pickingAttachments = false;
  bool _uploadingAttachments = false;
  bool _composerDraftFromVoice = false;
  bool _composerTextHasSendableDraft = false;
  bool _markNextComposerChangeAsVoice = false;
  List<String> _visibleDraftAttachmentIds = const [];

  String? _recordingPath;
  String _recognizedSpeech = '';
  bool _recognizedSpeechPendingSpeakerVerification = false;
  bool _recognizedSpeechRejectedSpeaker = false;
  bool _recognizedSpeechRejectedWakeWord = false;
  bool _recognizedSpeechRejectedOther = false;
  String? _systemAsrLocaleId;
  bool _systemAsrUnavailable = false;
  bool _loadingMessages = true;
  bool _speechReady = false;
  bool _ttsReady = false;
  bool _isListening = false;
  bool _voiceInputStarting = false;
  Future<void>? _speechInitializationFuture;
  bool _isSpeaking = false;
  String? _speakingMessageId;
  bool _callModeEnabled = false;
  bool _callModeSubtitlesVisible = true;
  bool _callModeMuted = false;
  int _callGeneration = 0;
  int _callInputGeneration = 0;
  ConversationVoiceCall? _directVoiceCall;
  bool _callModeAwaitingPlaybackCompletion = false;
  String? _callModeSpokenReplyText;
  String? _callModeCurrentTtsText;
  String? _callModeRecentTtsText;
  DateTime? _callModeRecentTtsExpiresAt;
  bool _systemTranscriptCompleting = false;
  bool _streamingAsrActive = false;
  bool _localVadActive = false;
  bool _localVadFinalizingUtterance = false;
  bool _callModeInterrupting = false;
  bool _callModeInterruptedCurrentReply = false;
  Future<void>? _callModeInterruptFuture;
  bool _callModeSubmittingVoiceUtterance = false;
  bool _callModeSendingVoiceUtterance = false;
  bool _voiceComposerMode = false;
  bool _voiceHoldActive = false;
  bool _voiceHoldLifted = false;
  Offset? _voiceHoldGlobalPosition;
  Future<void>? _voiceHoldStartFuture;
  Completer<void>? _callModeCommandAcceptedSpeechCompleter;
  _CallModeSpeechHintState? _callModeSpeechHintState;
  final Map<String, int> _unreadToolCounts = <String, int>{};
  final Set<String> _expandedDiffTurnIds = <String>{};
  String? _speechStatus;
  String? _speechError;
  ApprovalRequest? _pendingApproval;
  final Set<String> _handledPiUiRequestIds = <String>{};
  final Map<String, DialogRoute<Object?>> _piUiDialogRoutes = {};
  List<AgentCommand>? _agentCommands;
  List<AgentCommand> _piExtensionCommands = const [];
  bool _loadingAgentCommands = false;
  bool _agentCommandsLoadFailed = false;
  _AgentCommandsScope? _agentCommandsScope;
  int _agentCommandsRequest = 0;
  bool? _agentCommandsRouteVisible;
  Timer? _sessionDetailRetryTimer;
  List<FileCompletionItem> _fileCompletions = const [];
  int _selectedCommandSuggestionIndex = 0;
  int _selectedFileCompletionIndex = 0;
  bool _commandSuggestionsDismissed = false;
  bool _fileSuggestionsDismissed = false;
  String _lastCommandQuery = '';
  String? _lastFileCompletionQuery;
  int _fileCompletionRequestToken = 0;
  bool _loadingFileCompletions = false;
  bool _restoringSession = false;
  String? _sessionRestoreError;
  bool _expandingHistory = false;
  bool _appInForeground = true;
  int _messageLoadRequestToken = 0;
  int _sessionDetailRequestToken = 0;
  int _readStateUpdateGeneration = 0;
  int _diffRevision = 0;
  bool _creatingSession = false;
  bool _resourcePanelOpen = false;
  late final SessionActivityController _sessionActivity;
  Object? _sessionCreationError;
  bool _submittingApproval = false;
  String? _submittingApprovalChoice;
  String? _submittedApprovalRequestId;
  bool _approvalServerPending = false;
  String? _approvalServerError;
  final _approvalCommandIds = <(String, String, String), String>{};
  final _answerCommandIds = <(String, String, String), String>{};
  final _settledOrSubmittedQuestions = <String>{};
  bool _sessionIdCopied = false;
  bool _resumeCommandCopied = false;
  bool _cancellingReply = false;
  bool _nativeStopPending = false;
  String? _stopCommandId;
  String? _stopCommandTurnId;
  String? _stopRequestError;
  bool _showScrollToBottomAction = false;
  bool? _pendingShowScrollToBottomAction;
  bool _hasMoreOlderMessages = false;
  bool _autoBackfillHistoryScheduled = false;
  final Map<String, GlobalKey> _turnKeys = <String, GlobalKey>{};
  final Map<(String, String), GlobalKey> _messageAnchorKeys = {};
  String? _olderMessagesCursor;
  String? _dismissedErrorBannerMessage;
  String? _overrideProviderId;
  ReasoningEffort? _overrideReasoningEffort;
  String? _overrideModel;
  Future<void>? _pendingModelUpdate;
  int _modelUpdateGeneration = 0;
  List<ModelProviderConfig> _providers = const [];
  List<CodexProfileSummary> _profiles = const [];
  GitStatusDetail? _gitStatus;
  final _informationRevision = ValueNotifier<int>(0);
  SessionInformation? _information;
  StreamSubscription<AgentFileUpdate>? _informationUpdates;
  Timer? _informationDebounce;
  int _informationRequest = 0;
  bool _informationLoading = false;
  bool _informationFailed = false;
  int? _informationConnectionRevision;
  final MenuController _sessionHeaderMenuController = MenuController();
  _ComposerSettingsPanelSection? _composerSettingsPanelSection;
  bool _savingApprovalMode = false;
  int _approvalModeUpdateGeneration = 0;
  Future<void>? _pendingApprovalModeUpdate;

  BridgeClient get _client => widget.client ?? bridgeClient;

  String get _sessionTitle =>
      _client.peekSessionById(_session.id)?.title ?? _session.title;

  void _handleSessionCacheChanged() {
    if (!mounted) return;
    if (_agentCommandsScope case final scope?
        when scope.revision != _client.connectionRevision) {
      _piExtensionCommands = const [];
      if (!_creatingSession && _session.agentId == 'pi') {
        unawaited(_loadPiExtensionCommands());
      }
      unawaited(_loadAgentCommands());
    }
    if (_informationConnectionRevision != null &&
        _informationConnectionRevision != _client.connectionRevision) {
      _information = null;
      _gitStatus = null;
      _informationDebounce?.cancel();
      unawaited(_loadSessionInformation());
    }
    setState(() {});
  }

  String? get _gitStatusLabel {
    final repositories = _information?.repositories;
    if (repositories != null && repositories.length > 1) {
      return agentText(
        context,
        'Git · ${repositories.length} 个仓库',
        'Git · ${repositories.length} repositories',
      );
    }
    final status =
        _information == null ? _gitStatus : repositories?.firstOrNull?.status;
    if (status == null) return null;
    final branch = status.branch ??
        (_information == null
            ? _client.peekProject(_session.projectId)?.gitBranch
            : null);
    return [
      if (branch != null && branch.isNotEmpty) branch,
      sessionGitSummary(context, status),
    ].join(' · ');
  }

  void _observeSessionInformation() {
    unawaited(_informationUpdates?.cancel());
    _informationUpdates = _client.agentFileUpdates.listen((update) {
      if (update.sessionId != _session.id &&
          update.projectId != _session.projectId) {
        return;
      }
      _scheduleSessionInformationRefresh();
    });
  }

  void _scheduleSessionInformationRefresh() {
    _informationDebounce?.cancel();
    _informationDebounce = Timer(
      const Duration(milliseconds: 450),
      _loadSessionInformation,
    );
  }

  void _handleOmniPluginsChanged() {
    _scheduleSessionInformationRefresh();
    unawaited(_loadAgentCommands());
  }

  Future<void> _loadSessionInformation() async {
    if (_creatingSession) return;
    final request = ++_informationRequest;
    final id = _session.id;
    final client = _client;
    final revision = client.connectionRevision;
    _informationConnectionRevision = revision;
    if (!_informationLoading) {
      _informationLoading = true;
      _informationRevision.value++;
    }
    SessionInformation? result;
    var failed = false;
    try {
      result = await client.getSessionInformation(id);
    } catch (_) {
      failed = true;
    }
    if (!mounted ||
        request != _informationRequest ||
        id != _session.id ||
        client != _client ||
        revision != client.connectionRevision) {
      return;
    }
    setState(() {
      if (!failed) _information = result;
      _informationFailed = failed;
      _informationLoading = false;
    });
    _informationRevision.value++;
  }

  List<String> get _sessionChangedPaths =>
      _information?.changedFiles ??
      _sessionDiffs.reversed
          .expand((diff) => diff.files)
          .toSet()
          .toList(growable: false);

  List<String> get _sessionMarkdownPaths =>
      _sessionChangedPaths.where(isMarkdownFile).toList(growable: false);

  String _systemSpeechUnavailableLabel() =>
      context.l10n.systemSpeechUnavailable;
  String? get _systemSpeechUnavailableStatus =>
      _shouldUseSystemSpeechForInput() &&
              _speechError == null &&
              _speechStatus == _systemSpeechUnavailableLabel()
          ? _speechStatus
          : null;
  String? get _callModeUnavailableMessage {
    if (_terminalBusy) return context.l10n.sessionTerminalBusy;
    if (!widget.enableSpeechServices) {
      return context.l10n.callModeUnavailable;
    }
    final realtime = appSettingsController.settings.realtimeVoice;
    if (!kIsWeb && realtime.enabled) {
      return realtime.isConfigured ? null : context.l10n.callModeUnavailable;
    }
    if (_shouldUseSystemSpeechForInput() && _systemAsrUnavailable) {
      return _systemSpeechUnavailableLabel();
    }
    if (!_supportsCallModeAsrProvider()) {
      return context.l10n.callModeRequiresStreamingAsr;
    }
    return null;
  }

  String _reinitializingTtsLabel() => context.l10n.reinitializingTts;

  bool get _shouldShowErrorBanner {
    final message = _speechError?.trim();
    if (message == null || message.isEmpty) {
      _dismissedErrorBannerMessage = null;
      return false;
    }
    return message != _dismissedErrorBannerMessage;
  }

  bool _isAutoDismissableSpeechStatus(String? status) {
    return status == context.l10n.voiceTranscriptionComplete ||
        status == context.l10n.replyStopped;
  }

  bool _isMeaningfulVoiceTranscript(String transcript) {
    return _meaningfulVoiceTranscriptCharacterCount(transcript) >= 2;
  }

  bool _isSubstantialVoiceTranscript(String transcript) {
    return _meaningfulVoiceTranscriptCharacterCount(transcript) >= 3;
  }

  int _meaningfulVoiceTranscriptCharacterCount(String transcript) {
    final trimmed = transcript.trim();
    if (trimmed.isEmpty) {
      return 0;
    }

    var meaningfulCharacterCount = 0;
    for (final rune in trimmed.runes) {
      if (_isVoiceTranscriptMeaningfulRune(rune)) {
        meaningfulCharacterCount += 1;
      }
    }
    return meaningfulCharacterCount;
  }

  bool _isVoiceTranscriptMeaningfulRune(int rune) {
    return (rune >= 0x30 && rune <= 0x39) ||
        (rune >= 0x41 && rune <= 0x5A) ||
        (rune >= 0x61 && rune <= 0x7A) ||
        (rune >= 0x3400 && rune <= 0x4DBF) ||
        (rune >= 0x4E00 && rune <= 0x9FFF) ||
        (rune >= 0xAC00 && rune <= 0xD7AF);
  }

  void _syncSpeechStatusAutoDismiss() {
    _speechStatusAutoDismissTimer?.cancel();
    _speechStatusAutoDismissTimer = null;

    final status = _speechStatus;
    if (!mounted || !_isAutoDismissableSpeechStatus(status)) {
      return;
    }

    _speechStatusAutoDismissTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted || _speechStatus != status) {
        return;
      }
      setState(() {
        _setSpeechStatus(null);
      });
    });
  }

  void _setSpeechStatus(String? status) {
    _speechStatus = status;
    _syncSpeechStatusAutoDismiss();
  }

  void _clearRecognizedSpeechState() {
    _recognizedSpeech = '';
    _recognizedSpeechPendingSpeakerVerification = false;
    _recognizedSpeechRejectedSpeaker = false;
    _recognizedSpeechRejectedWakeWord = false;
    _recognizedSpeechRejectedOther = false;
  }

  void _resetBridgeRealtimeUtteranceGateState() {
    // Wake word gating is disabled.
  }

  void _dismissErrorBanner() {
    final message = _speechError?.trim();
    if (message == null || message.isEmpty) {
      return;
    }
    setState(() {
      _dismissedErrorBannerMessage = message;
    });
  }

  bool get _isAwaitingSubmittedApprovalResolution {
    final requestId = _submittedApprovalRequestId;
    if (requestId == null ||
        _session.status != SessionStatus.awaitingApproval) {
      return false;
    }
    final approval = _pendingApproval;
    return approval == null || approval.requestId == requestId;
  }

  void _reconcileSubmittedApprovalState() {
    final requestId = _submittedApprovalRequestId;
    if (requestId == null) {
      return;
    }
    if (_session.status != SessionStatus.awaitingApproval) {
      _submittedApprovalRequestId = null;
      return;
    }
    final approval = _pendingApproval;
    if (approval != null && approval.requestId != requestId) {
      _submittedApprovalRequestId = null;
    }
  }

  bool get _isMessageInputComposing {
    final composing = _controller.value.composing;
    return composing.isValid && !composing.isCollapsed;
  }

  void _insertVoiceTranscriptAtSelection(String transcript) {
    final trimmedTranscript = transcript.trim();
    if (trimmedTranscript.isEmpty) {
      return;
    }

    final value = _controller.value;
    final text = value.text;
    final selection = value.selection;
    final start = selection.isValid
        ? math.min(selection.baseOffset, selection.extentOffset)
        : text.length;
    final end = selection.isValid
        ? math.max(selection.baseOffset, selection.extentOffset)
        : text.length;
    final replaceStart = math.max(0, math.min(start, text.length));
    final replaceEnd = math.max(replaceStart, math.min(end, text.length));
    final before = text.substring(0, replaceStart);
    final after = text.substring(replaceEnd);
    final endsWithWhitespace = RegExp(r'\s$');
    final startsWithWhitespace = RegExp(r'^\s');
    final needsLeadingSpace = before.isNotEmpty &&
        !endsWithWhitespace.hasMatch(before) &&
        !startsWithWhitespace.hasMatch(trimmedTranscript);
    final needsTrailingSpace = after.isNotEmpty &&
        !startsWithWhitespace.hasMatch(after) &&
        !endsWithWhitespace.hasMatch(trimmedTranscript);
    final insertedText = '${needsLeadingSpace ? ' ' : ''}'
        '$trimmedTranscript'
        '${needsTrailingSpace ? ' ' : ''}';
    final updatedText = '$before$insertedText$after';
    final caretOffset = before.length + insertedText.length;

    _markNextComposerChangeAsVoice = true;
    _controller.value = TextEditingValue(
      text: updatedText,
      selection: TextSelection.collapsed(offset: caretOffset),
    );
  }

  void _clearTransientTtsStatus() {
    if (_speechStatus == _reinitializingTtsLabel() ||
        _speechStatus == context.l10n.requestingTts) {
      _setSpeechStatus(null);
    }
  }

  void _requestComposerFocusAfterFrame({required bool consumeReturnRequest}) {
    if (consumeReturnRequest && !_returnFocusToComposerAfterReply) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _callModeEnabled ||
          _creatingSession ||
          _loadingMessages ||
          _session.status != SessionStatus.idle ||
          _pendingApproval != null) {
        return;
      }
      if (consumeReturnRequest) {
        _returnFocusToComposerAfterReply = false;
      }
      _messageInputFocusNode.requestFocus();
    });
  }

  void _requestComposerFocusWhileActiveTurnAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _callModeEnabled ||
          _creatingSession ||
          _loadingMessages ||
          (_session.status != SessionStatus.running &&
              _session.status != SessionStatus.waiting) ||
          _pendingApproval != null) {
        return;
      }
      _messageInputFocusNode.requestFocus();
    });
  }

  void _requestApprovalFocusAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _callModeEnabled ||
          _pendingApproval == null ||
          _isAwaitingSubmittedApprovalResolution ||
          _submittingApproval) {
        return;
      }
      _approvalPrimaryFocusNode.requestFocus();
    });
  }

  void _syncComposerFocusForSessionStatus(SessionStatus status) {
    if (status == SessionStatus.idle || status == SessionStatus.interrupted) {
      _requestComposerFocusAfterFrame(consumeReturnRequest: true);
    }
    unawaited(_dispatchQueuedLocalMessageIfPossible());
  }

  Widget _buildComposerActionIconButton({
    required FocusNode focusNode,
    required Key buttonKey,
    required String? tooltip,
    required VoidCallback? onPressed,
    required ButtonStyle style,
    required Widget icon,
    FocusNode? nextFocusNode,
  }) {
    return ListenableBuilder(
      listenable: focusNode,
      builder: (context, _) {
        final brightness = Theme.of(context).brightness;
        final isFocused = focusNode.hasFocus;
        final focusColor = AppColors.primaryFor(brightness).withValues(
          alpha: brightness == Brightness.dark ? 0.2 : 0.14,
        );
        final focusOutline = AppColors.primaryFor(brightness).withValues(
          alpha: brightness == Brightness.dark ? 0.72 : 0.34,
        );
        return CallbackShortcuts(
          bindings: nextFocusNode == null
              ? const <ShortcutActivator, VoidCallback>{}
              : <ShortcutActivator, VoidCallback>{
                  const SingleActivator(LogicalKeyboardKey.tab): () {
                    nextFocusNode.requestFocus();
                  },
                },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: isFocused ? focusColor : Colors.transparent,
              shape: BoxShape.circle,
              border: Border.all(
                color: isFocused ? focusOutline : Colors.transparent,
              ),
            ),
            child: TextButton(
              key: buttonKey,
              focusNode: focusNode,
              onPressed: onPressed,
              style: style,
              child: Tooltip(
                message: tooltip ?? '',
                child: icon,
              ),
            ),
          ),
        );
      },
    );
  }

  bool get _composerActionButtonsHaveFocus =>
      _imagePickerFocusNode.hasFocus ||
      _sendButtonFocusNode.hasFocus ||
      _stopReplyFocusNode.hasFocus ||
      _voiceInputButtonFocusNode.hasFocus;

  bool get _composerHasInteractiveFocus =>
      _messageInputFocusNode.hasFocus ||
      _composerActionButtonsHaveFocus ||
      _composerSettingsOverlayController.isShowing;

  @override
  void initState() {
    super.initState();
    if (kIsWeb && _webSessionCount++ == 0) {
      unawaited(BrowserContextMenu.disableContextMenu());
    }
    _callModeOrbController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
    _callModeOrbAnimation = _ThrottledAnimation(
      _callModeOrbController,
      interval: const Duration(milliseconds: 80),
    );
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _appInForeground =
        lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _audioRecordingService =
        widget.audioRecordingService ?? AudioRecordingService();
    _speechInputService = widget.speechInputService ?? SpeechInputService();
    _ttsService = widget.ttsService ?? TtsService();
    _bridgeRealtimeAsrService = widget.bridgeRealtimeAsrService ??
        BridgeRealtimeAsrService(client: _client);
    _localVadService = widget.localVadService ?? LocalVadService();
    _session = widget.session;
    _client.sessionOutbox?.addListener(_handleOutboxChanged);
    _client.sessionCacheRevision.addListener(_handleSessionCacheChanged);
    _client.omniPluginsRevision.addListener(_handleOmniPluginsChanged);
    _client.agentResourcesRevision.addListener(_loadAgentCommands);
    _speechRouteSignature = _currentSpeechRouteSignature();
    _voiceComposerMode = appSettingsController.settings.voiceComposerMode;
    _overrideProviderId = _session.providerId;
    _overrideReasoningEffort = _session.reasoningEffort;
    _overrideModel = _session.model;
    _pendingApproval = _session.pendingApproval;
    if (_pendingApproval != null) _requestApprovalFocusAfterFrame();
    _creatingSession = widget.sessionInitializer != null;
    _sessionActivity = SessionActivityController(
      isVisible: (panelOpen) =>
          _appInForeground &&
          (panelOpen || ModalRoute.isCurrentOf(context) == true),
    )..bind(_client, _creatingSession ? null : _session.id);
    _scrollController.addListener(_handleMessageScrollChanged);
    _controller.addListener(_handleComposerTextChanged);
    _messageInputFocusNode.addListener(_handleComposerFocusChanged);
    _imagePickerFocusNode.addListener(_handleComposerFocusChanged);
    _sendButtonFocusNode.addListener(_handleComposerFocusChanged);
    _stopReplyFocusNode.addListener(_handleComposerFocusChanged);
    _voiceInputButtonFocusNode.addListener(_handleComposerFocusChanged);
    appSettingsController.addListener(_handleSpeechSettingsChanged);
    if (widget.enableSpeechServices) {
      _initializeSpeech();
      _initializeTts();
    }
    _observeSessionInformation();
    if (_creatingSession) {
      _loadingMessages = false;
      unawaited(_createSessionAndHydrate());
    } else {
      _startDomainController();
      _handleOutboxChanged();
      _subscribeToPiExtensionEvents();
      unawaited(_loadSessionDetail());
    }
    _loadProfiles();
    _loadProviders();
    _loadAgentCommands();
    // Keep the compatibility entry point referenced without using it in the v2 flow.
    assert(() {
      final compatibilityLoader = _loadMessages;
      compatibilityLoader;
      return true;
    }());
  }

  void _startDomainController() {
    _cancelScheduledDomainProjection();
    _disposeDomainController();
    _requestedExecutionDetails = null;
    _steeringUnavailable = false;
    _nativeStopPending = false;
    _stopCommandId = null;
    _stopCommandTurnId = null;
    _stopRequestError = null;
    _approvalServerPending = false;
    _approvalServerError = null;
    _approvalCommandIds.clear();
    _answerCommandIds.clear();
    _settledOrSubmittedQuestions.clear();
    _domainInputStates.clear();
    _domainQueuedMessages.clear();
    _domainAttachmentMessages.clear();
    _withdrawalCommandIds.clear();
    _dismissedFailedInputIds.clear();
    final controller =
        SessionController(client: _client, sessionId: _session.id)
          ..addListener(_handleDomainStateChanged);
    _domainController = controller;
    unawaited(controller.start());
  }

  void _subscribeToPiExtensionEvents() {
    _eventsReconnectTimer?.cancel();
    unawaited(_eventsSubscription?.cancel());
    _eventsSubscription = null;
    // Codex user input and MCP elicitation also use this UI event channel.
    _eventsSubscription = _client.subscribeToSessionEvents(_session.id).listen(
      (event) {
        final data = event['data'];
        if (data is! Map<String, dynamic>) return;
        final type = data['type'];
        if (type == 'pi_extension_ui_requested' ||
            type == 'pi_extension_ui_resolved' ||
            type == 'pi_extension_commands_updated' ||
            type == 'pi_ui_requested' ||
            type == 'pi_ui_resolved' ||
            type == 'pi_commands_updated') {
          _handleBridgeEvent(event);
        }
      },
      onError: (_) => _schedulePiExtensionEventsReconnect(),
      onDone: _schedulePiExtensionEventsReconnect,
      cancelOnError: true,
    );
    unawaited(_loadPendingPiExtensionUi());
    if (_session.agentId == 'pi') {
      unawaited(_loadPiExtensionCommands());
    }
  }

  Future<void> _loadPiExtensionCommands() async {
    final client = _client;
    final revision = client.connectionRevision;
    final sessionId = _session.id;
    try {
      final commands = await client.listPiExtensionCommands(sessionId);
      if (!mounted ||
          _client != client ||
          client.connectionRevision != revision ||
          _session.id != sessionId ||
          _session.agentId != 'pi') {
        return;
      }
      _setPiExtensionCommands(commands);
    } catch (_) {
      // The live command snapshot event remains the fallback.
    }
  }

  void _setPiExtensionCommands(List<AgentCommand> commands) {
    setState(() {
      _piExtensionCommands = commands;
    });
    _syncComposerSuggestionsOverlayAfterFrame();
  }

  Future<void> _loadPendingPiExtensionUi() async {
    final sessionId = _session.id;
    try {
      final requests = await _client.listPendingPiExtensionUi(sessionId);
      if (!mounted || _session.id != sessionId) {
        return;
      }
      for (final request in requests) {
        if (!_settledOrSubmittedQuestions.contains(request.requestId) &&
            _handledPiUiRequestIds.add(request.requestId)) {
          unawaited(_showPiExtensionUi(request));
        }
      }
    } catch (_) {
      // A live event still delivers new requests when recovery is unavailable.
    }
  }

  void _schedulePiExtensionEventsReconnect() {
    if (!mounted || _creatingSession) return;
    _eventsReconnectTimer?.cancel();
    _eventsReconnectTimer = Timer(
      const Duration(seconds: 2),
      _subscribeToPiExtensionEvents,
    );
  }

  void _disposeDomainController() {
    _cancelScheduledDomainProjection();
    final controller = _domainController;
    if (controller == null) return;
    controller.removeListener(_handleDomainStateChanged);
    controller.dispose();
    _domainController = null;
  }

  void _reindexMessages() {
    _messageIndexById.clear();
    for (var index = 0; index < _messages.length; index += 1) {
      _messageIndexById.putIfAbsent(_messages[index].id, () => index);
    }
    _messageById
      ..clear()
      ..addEntries(_messages.map((message) => MapEntry(message.id, message)));
  }

  int _messageIndex(String messageId) =>
      _messageIndexById[messageId] ??
      _messages.indexWhere((message) => message.id == messageId);

  void _replaceMessageAt(int index, ChatMessage message) {
    final previous = _messages[index];
    _messages[index] = message;
    if (previous.id != message.id) {
      _reindexMessages();
      return;
    }
    _messageById[message.id] = message;
    if (!_messageIndexById.containsKey(message.id)) {
      _messageIndexById[message.id] = index;
    }
  }

  List<OutboxMessage> get _outboxMessages =>
      _client.sessionOutbox?.forSession(_session.id) ?? const [];

  OutboxMessage? _outboxMessage(String id) =>
      _outboxMessages.where((item) => item.id == id).firstOrNull;

  Iterable<ChatMessage> _projectOutbox(Set<String> visibleServerIds) sync* {
    _projectedOutboxIds.clear();
    final outbox = _client.sessionOutbox;
    if (outbox == null) return;
    for (final message in _outboxMessages) {
      if (visibleServerIds.contains(message.id)) {
        if (message.phase == OutboxPhase.accepted ||
            message.phase == OutboxPhase.submitting ||
            message.phase == OutboxPhase.needsReconciliation) {
          unawaited(outbox.confirmVisible(message.id).catchError((Object _) {
            // Keep the original command available for reconciliation.
          }));
          _outboxRecoveryRequested.remove(message.id);
        }
        continue;
      }
      if (message.phase == OutboxPhase.accepted &&
          _outboxRecoveryRequested.add(message.id)) {
        // A command can be acknowledged before its event arrives.
        scheduleMicrotask(() {
          if (mounted && _session.id == message.sessionId) {
            unawaited(_domainController?.recover());
          }
        });
      }
      _projectedOutboxIds.add(message.id);
      yield ChatMessage(
        id: message.id,
        sessionId: message.sessionId,
        role: MessageRole.user,
        content: message.content,
        createdAt: message.createdAt,
      );
    }
  }

  void _handleOutboxChanged() {
    if (!mounted) return;
    _restoreSavedComposerDraft();
    final outbox = _client.sessionOutbox;
    if (outbox != null) {
      for (final failure in outbox.withdrawalFailures(_session.id).toList()) {
        if (!_shownWithdrawalFailures.add(failure.id)) continue;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _session.id != failure.sessionId) return;
          setState(() =>
              _speechError = context.l10n.sendFailed(failure.error ?? ''));
          unawaited(outbox.acknowledgeWithdrawalFailure(failure.id));
          unawaited(_domainController?.recover());
        });
      }
    }
    if (_domainController?.state != null) {
      _handleDomainStateChanged();
      return;
    }
    final priorIds = _projectedOutboxIds.toSet();
    _messages.removeWhere((message) => priorIds.contains(message.id));
    final visibleServerIds = _messages.map((message) => message.id).toSet();
    _messages.addAll(_projectOutbox(visibleServerIds));
    _reindexMessages();
    if (_projectedOutboxIds.isNotEmpty) _loadingMessages = false;
    _conversationRevision.value++;
  }

  void _resetSavedComposerDraft({required bool clear}) {
    _composerDraftGeneration++;
    _savedComposerDraft = null;
    _applyingComposerDraft = null;
    _shownWithdrawalFailures.clear();
    _savedComposerText = '';
    if (clear) _controller.clear();
  }

  void _restoreSavedComposerDraft() {
    final revision = _client.connectionRevision;
    if (_composerDraftConnectionRevision != null &&
        _composerDraftConnectionRevision != revision) {
      _resetSavedComposerDraft(
          clear: _savedComposerDraft != null || _applyingComposerDraft != null);
    }
    _composerDraftConnectionRevision = revision;
    final outbox = _client.sessionOutbox;
    final draft = outbox?.draftForSession(_session.id);
    if (outbox == null ||
        draft == null ||
        identical(draft, _savedComposerDraft) ||
        identical(draft, _applyingComposerDraft)) {
      return;
    }
    _applyingComposerDraft = draft;
    final generation = _composerDraftGeneration;
    unawaited(_applySavedComposerDraft(outbox, draft, generation)
        .catchError((Object error) {
      if (mounted && generation == _composerDraftGeneration) {
        setState(() => _speechError = context.l10n.sendFailed('$error'));
      }
    }).whenComplete(() {
      if (identical(_applyingComposerDraft, draft)) {
        _applyingComposerDraft = null;
      }
    }));
  }

  Future<void> _applySavedComposerDraft(
      SessionOutbox outbox, OutboxMessage draft, int generation) async {
    final previous = _savedComposerDraft;
    final attachmentList = <DraftAttachment>[];
    for (final file in draft.attachments) {
      ComposerAttachment? local;
      try {
        local = ComposerAttachment.persisted(
            file.fileName, await outbox.readAttachment(draft.id, file.id));
      } catch (_) {
        if (file.uploaded == null) rethrow;
      }
      attachmentList.add(DraftAttachment.persisted(
          file.id, file.label, local, file.uploaded,
          uploadClaim: file.uploadClaim));
    }
    if (!mounted ||
        generation != _composerDraftGeneration ||
        !identical(outbox.draftForSession(draft.sessionId), draft)) {
      return;
    }
    final hasEditorChanges = _controller.text != _savedComposerText;
    var parts = draft.textParts;
    var attachments = attachmentList;
    if (hasEditorChanges && previous != null && previous.id == draft.id) {
      final base = previous.textParts;
      if (parts.length < base.length ||
          !List.generate(base.length,
                  (i) => mapEquals(base[i].toJson(), parts[i].toJson()))
              .every((match) => match)) {
        return; // Another editor replaced the saved content. Preserve current edits.
      }
      parts = parts.skip(base.length + (previous.hasContent ? 1 : 0)).toList();
      attachments = attachmentList.skip(previous.attachments.length).toList();
    }
    _savedComposerDraft = draft;
    _composerDraftApplyVersion++;
    _applyingSavedComposerText = true;
    try {
      _controller.applySavedDraft(parts, attachments,
          images: draft.options['images'] as int? ?? 0,
          files: draft.options['files'] as int? ?? 0,
          append: hasEditorChanges);
    } finally {
      _applyingSavedComposerText = false;
    }
    if (hasEditorChanges) {
      _scheduleComposerDraftSave();
    } else {
      _savedComposerText = _controller.text;
    }
    setState(() {});
    if ((draft.options['applied_withdrawals'] as List?)?.isNotEmpty == true) {
      _requestComposerFocusAfterFrame(consumeReturnRequest: false);
      unawaited(_domainController?.recover());
    }
  }

  Future<void> _saveComposerDraft({bool force = false}) async {
    final client = _client;
    final outbox = client.sessionOutbox;
    final generation = _composerDraftGeneration;
    final applyVersion = _composerDraftApplyVersion;
    if (outbox == null) return;
    final sessionId = _session.id;
    final connectionRevision = client.connectionRevision;
    final cursor = _domainController?.state?.agUiCursor;
    final logEpoch = cursor == null ? null : AgUiCursor.parse(cursor).epoch;
    final draftText = _controller.text;
    final parts = _controller.bodyParts;
    final references = _controller.attachments;
    final attachments = references.map(_outboxAttachmentFor).toList();
    final images = _controller.imageNumber;
    final files = _controller.fileNumber;
    final saved = _composerDraftWrites.then((_) async {
      if (generation != _composerDraftGeneration ||
          _savingOutboxMessage ||
          connectionRevision != client.connectionRevision) {
        return;
      }
      if (applyVersion != _composerDraftApplyVersion) {
        if (force) {
          throw StateError('The draft changed while preparing the withdrawal');
        }
        return;
      }
      final previous = _savedComposerDraft;
      if (!force && (previous == null || draftText == _savedComposerText)) {
        return;
      }
      final savedFiles = previous?.attachments.map((file) => file.id).toSet() ??
          const <String>{};
      final blobs = <String, Uint8List>{};
      for (final reference in references) {
        if (reference.local case final local?
            when !savedFiles.contains(reference.id)) {
          blobs[reference.id] = await local.file.readAsBytes();
        }
      }
      if (generation != _composerDraftGeneration ||
          connectionRevision != client.connectionRevision) {
        return;
      }
      if (applyVersion != _composerDraftApplyVersion) {
        if (force) {
          throw StateError('The draft changed while preparing the withdrawal');
        }
        return;
      }
      final updated = await outbox.saveDraft(
          sessionId,
          (
            parts: parts,
            attachments: attachments,
            blobs: blobs,
            images: images,
            files: files,
          ),
          previous: previous,
          logEpoch: logEpoch);
      if (generation == _composerDraftGeneration) {
        _savedComposerDraft = updated;
        _savedComposerText = draftText;
      }
    });
    _composerDraftWrites =
        saved.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    await saved;
  }

  void _scheduleComposerDraftSave() {
    unawaited(_saveComposerDraft().catchError((Object error) {
      if (!mounted) return;
      _restoreSavedComposerDraft();
      if (_applyingComposerDraft == null) {
        setState(() => _speechError = context.l10n.sendFailed('$error'));
      }
    }));
  }

  void _handleDomainStateChanged() {
    if (!mounted) {
      _cancelScheduledDomainProjection();
      return;
    }
    final state = _domainController?.state;
    if (state == null) {
      _cancelScheduledDomainProjection();
      _applyDomainStateChanged();
      return;
    }
    final isActiveStream = state.session.activeTurnId != null &&
        state.session.status == DomainSessionStatus.running;
    if (isActiveStream) {
      _scheduleDomainProjection();
      return;
    }
    _cancelScheduledDomainProjection();
    _applyDomainStateChanged();
  }

  /// Coalesces a burst of streaming state notifications into at most one
  /// transcript projection per rendered frame. A time-based debounce keeps
  /// getting pushed back while a fast stream is active, which is exactly when
  /// the UI needs to make progress.
  void _scheduleDomainProjection() {
    if (_domainProjectionScheduled) return;
    _domainProjectionScheduled = true;
    _domainProjectionCallbackId =
        WidgetsBinding.instance.scheduleFrameCallback((_) {
      _domainProjectionCallbackId = null;
      _domainProjectionScheduled = false;
      if (mounted) _applyDomainStateChanged();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _cancelScheduledDomainProjection() {
    final callbackId = _domainProjectionCallbackId;
    _domainProjectionCallbackId = null;
    _domainProjectionScheduled = false;
    if (callbackId != null) {
      WidgetsBinding.instance.cancelFrameCallbackWithId(callbackId);
    }
  }

  void _applyDomainStateChanged() {
    final controller = _domainController;
    final state = controller?.state;
    if (!mounted) return;
    if (state == null) {
      final error = controller?.error;
      if (error != null) {
        setState(() {
          _sessionRestoreError = error.toString();
          _loadingMessages = false;
        });
      }
      return;
    }
    if (state.session.id != _session.id) return;
    final mergeCachedMessages = _loadingMessages || _messageById.isEmpty;
    final existingMessagesById = mergeCachedMessages
        ? <String, ChatMessage>{..._messageById}
        : _messageById;
    if (mergeCachedMessages) {
      for (final message in _client.peekSessionMessages(_session.id) ??
          const <ChatMessage>[]) {
        existingMessagesById[message.id] = message;
      }
    }
    _domainActivityStates.clear();
    _domainInputStates.clear();
    _domainAttachmentMessages.clear();
    final messages = <ChatMessage>[];
    final diffsByKey = <String, _SessionDiffEntry>{};
    ApprovalRequest? pendingApproval;
    bool approvalServerPending = false;
    String? approvalServerError;
    final closedQuestions = <String>{};
    final renderedUserIds = <String>{};
    _knownRetriedTurnIds
      ..clear()
      ..addAll(state.turns.map((turn) => turn.retryOf).whereType<String>());
    for (final turn in state.turns) {
      final queuedInputs = <ChatMessage>[];
      final anchor = turn.replyToMessageId ?? turn.userMessage.id;
      if (renderedUserIds.add(anchor)) {
        messages.add(_domainMessageToChat(turn.userMessage, MessageRole.user)
            .copyWith(id: anchor));
      }
      final projectedAssistantSegments = <String, DomainSegment>{};
      for (final segment in turn.segments) {
        final message = segment.message;
        if (message != null && message.purpose != DomainMessagePurpose.user) {
          final baseId = message.id.replaceFirst(RegExp(r':\d+$'), '');
          final key = message.purpose == DomainMessagePurpose.finalReply &&
                  message.state == DomainEntityState.completed
              ? '$baseId:final'
              : '$baseId:stream';
          final existing = projectedAssistantSegments[key]?.message;
          if (existing == null ||
              message.content.length >= existing.content.length) {
            projectedAssistantSegments[key] = segment;
          }
        }
      }
      final completedCommentary = projectedAssistantSegments.values
          .map((segment) => segment.message!)
          .where((message) =>
              message.purpose == DomainMessagePurpose.commentary &&
              message.state == DomainEntityState.completed)
          .map((message) => message.content.trim())
          .toSet();
      final visibleAssistantSegmentIds = projectedAssistantSegments.values
          .map((segment) => segment.id)
          .toSet();
      for (final segment in turn.segments) {
        final message = segment.message;
        if (message != null && message.purpose == DomainMessagePurpose.user) {
          _domainInputStates[message.id] = message.state;
          final projected = _domainMessageToChat(message, MessageRole.user);
          if (message.state == DomainEntityState.pending ||
              message.state == DomainEntityState.failed) {
            if (message.state != DomainEntityState.failed ||
                !_dismissedFailedInputIds.contains(message.id)) {
              queuedInputs.add(projected);
            }
          } else {
            messages.add(projected);
          }
        }
        if (message != null &&
            visibleAssistantSegmentIds.contains(segment.id)) {
          var projected = _domainMessageToChat(message, MessageRole.assistant);
          // Recover streamed text before filtering empty placeholder snapshots.
          final existing = existingMessagesById[projected.id];
          final streamedText = existing?.content.trim() ?? '';
          final replacedByCommentary = projected.content.isEmpty &&
              (message.state == DomainEntityState.running ||
                  message.state == DomainEntityState.completed) &&
              streamedText.isNotEmpty &&
              completedCommentary.any((text) => text.startsWith(streamedText));
          if (existing != null && !replacedByCommentary) {
            projected = _preserveStreamingAssistantContent(
              existing: existing,
              incoming: projected,
            );
          }
          if (projected.content.trim().isNotEmpty) {
            messages.add(
                projected.copyWith(replyToMessageId: turn.replyToMessageId));
          }
        }
        for (final activity in segment.activities) {
          if (turn.id == state.session.activeTurnId &&
              activity.state == DomainEntityState.awaitingApproval &&
              activity.id == state.session.pendingApprovalId &&
              activity.payload.isNotEmpty) {
            pendingApproval = ApprovalRequest.fromJson(activity.payload);
            approvalServerPending =
                activity.payload['submitted_choice'] != null;
            approvalServerError =
                activity.payload['submission_error'] as String?;
          }
        }
        // Keep the complete activity history in the local message projection.
        // The conversation view still groups these into one compact tool entry,
        // while the activity dialog can show every call/result after a reload.
        for (final activity in segment.activities) {
          if (activity.kind == DomainActivityKind.question) {
            final relevantTurn =
                state.session.activeTurnId ?? state.turns.lastOrNull?.id;
            final requestId = activity.payload['request_id'];
            if (turn.id == relevantTurn &&
                requestId is String &&
                (activity.state != DomainEntityState.pending ||
                    activity.payload['answer_pending'] != null)) {
              closedQuestions.add(requestId);
            }
            continue;
          }
          _domainActivityStates[activity.id] = activity.state;
          messages.add(ChatMessage(
            id: activity.id,
            sessionId: _session.id,
            role: MessageRole.system,
            content: activity.title,
            createdAt: activity.createdAt,
            activityPayload: activity.payload,
            replyToMessageId: turn.replyToMessageId,
          ));
        }
      }
      if (state.queued != null && turn.status == DomainTurnStatus.failed) {
        messages.add(ChatMessage(
          id: 'failure:${turn.id}',
          sessionId: state.session.id,
          role: MessageRole.system,
          content: turn.terminalError ?? '',
          createdAt: turn.userMessage.updatedAt,
          replyToMessageId: anchor,
          failedTurnId: turn.id,
        ));
      }
      messages.addAll(queuedInputs);
      for (final artifact in turn.artifacts) {
        if (artifact.kind == DomainArtifactKind.turnCumulativeDiff) {
          final cumulativeDiff = _SessionDiffEntry.fromJson(
            artifact.payload,
            // Artifacts are already nested under their owning domain turn.
            // Provider message IDs are not stable UI turn identifiers.
            turnId: turn.userMessage.id,
          );
          for (final diff in _splitSessionDiffByFile(cumulativeDiff)) {
            final key = _diffKey(diff);
            // A cumulative diff may have several historical provider snapshots.
            // Keep only the latest snapshot for each file in this domain turn.
            diffsByKey.remove(key);
            diffsByKey[key] = diff;
          }
        }
      }
    }
    _domainQueuedMessages
      ..clear()
      ..addEntries((state.queued ?? const <DomainQueuedTurn>[])
          .map((entry) => MapEntry(entry.messageId, entry)));
    for (final entry in _domainQueuedMessages.values) {
      _domainInputStates[entry.messageId] = DomainEntityState.pending;
      if (entry.attachments
          .any((file) => BridgeClient.isScopedUpload(file.id))) {
        _domainAttachmentMessages[entry.messageId] =
            (parts: entry.bodyParts, attachments: entry.attachments);
      }
      messages.add(ChatMessage(
        id: entry.messageId,
        sessionId: state.session.id,
        role: MessageRole.user,
        content: _contentWithDomainAttachments(entry.content, entry.attachments,
            bodyParts: entry.bodyParts),
        createdAt: entry.createdAt,
      ));
    }
    final domainStatus = switch (state.session.status) {
      DomainSessionStatus.running => SessionStatus.running,
      DomainSessionStatus.awaitingApproval => SessionStatus.awaitingApproval,
      DomainSessionStatus.failed => SessionStatus.failed,
      DomainSessionStatus.interrupted => SessionStatus.interrupted,
      DomainSessionStatus.idle
          when state.turns.lastOrNull?.status == DomainTurnStatus.cancelled =>
        SessionStatus.interrupted,
      DomainSessionStatus.idle => SessionStatus.idle,
    };
    final streamingSession = state.session.activeTurnId != null &&
        state.session.status == DomainSessionStatus.running;
    final latestTurnStatus = state.turns.lastOrNull?.status;
    final hasTerminalTurn = latestTurnStatus == DomainTurnStatus.completed ||
        latestTurnStatus == DomainTurnStatus.cancelled ||
        latestTurnStatus == DomainTurnStatus.failed;
    final terminalSnapshot =
        state.session.activeTurnId == null && hasTerminalTurn;
    final acceptedUserMessageIds = {
      ...state.turns.map((turn) => turn.userMessage.id),
      ..._domainInputStates.keys,
    };
    final hasPendingLocalMessage = _localMessageStates.entries.any(
      (entry) =>
          !acceptedUserMessageIds.contains(entry.key) &&
          (entry.value.state == _LocalMessageState.pending ||
              entry.value.state == _LocalMessageState.unconfirmed ||
              entry.value.state == _LocalMessageState.submitted),
    );
    // A cleared domain approval is authoritative on every connected client.
    final effectivePendingApproval = pendingApproval ??
        (state.session.pendingApprovalId != null &&
                state.session.pendingApprovalId == _pendingApproval?.requestId
            ? _pendingApproval
            : null);
    final preserveActiveSessionStatus = domainStatus == SessionStatus.idle &&
        !terminalSnapshot &&
        (_session.status == SessionStatus.running ||
            _session.status == SessionStatus.waiting);
    final status = effectivePendingApproval != null
        ? SessionStatus.awaitingApproval
        : (domainStatus == SessionStatus.idle ||
                    domainStatus == SessionStatus.interrupted) &&
                hasPendingLocalMessage
            ? SessionStatus.waiting
            : preserveActiveSessionStatus
                ? _session.status
                : domainStatus;
    for (var index = 0; index < messages.length; index += 1) {
      final incoming = messages[index];
      final existing = existingMessagesById[incoming.id];
      if (existing != null) {
        messages[index] = _preserveStreamingAssistantContent(
          existing: existing,
          incoming: incoming,
        );
      }
    }
    final serverMessageIds = messages.map((message) => message.id).toSet();
    final localMessages = _messages.where((message) {
      final local = _localMessageStates[message.id];
      return local != null && !serverMessageIds.contains(message.id);
    });
    messages.addAll(localMessages);
    messages.addAll(_projectOutbox(serverMessageIds));
    final refreshSessionInformation = _loadingMessages && _information != null;
    final previousStatus = _session.status;
    final previousApprovalId = _pendingApproval?.requestId;
    final summaryChanged = _session.title != state.session.title ||
        _session.approvalMode != state.session.approvalMode ||
        previousStatus != status ||
        _session.unreadCount != state.session.unreadCount ||
        _session.lastMessagePreview != state.session.lastMessagePreview ||
        !_sameApproval(_pendingApproval, effectivePendingApproval);
    final restoreError = controller?.error?.toString();
    final activeExecution = state.turns
        .where((turn) => turn.id == state.session.activeTurnId)
        .firstOrNull
        ?.execution;
    final stopPending = activeExecution?.cancelPending == true;
    final rebuildPage = summaryChanged ||
        _loadingMessages ||
        _sessionRestoreError != restoreError ||
        _nativeStopPending != stopPending ||
        _approvalServerPending != approvalServerPending ||
        _approvalServerError != approvalServerError ||
        _terminalBusy != state.session.terminalBusy ||
        _callModeEnabled;
    void applyProjection() {
      for (final messageId in serverMessageIds) {
        _localMessageStates.remove(messageId);
      }
      _messages
        ..clear()
        ..addAll(messages);
      _reindexMessages();
      _settledOrSubmittedQuestions
        ..clear()
        ..addAll(closedQuestions);
      _answerCommandIds
          .removeWhere((key, _) => key.$1 != state.session.activeTurnId);
      for (final requestId in closedQuestions) {
        _handledPiUiRequestIds.remove(requestId);
        final route = _piUiDialogRoutes.remove(requestId);
        if (route != null && route.isActive) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (route.isActive) route.navigator?.removeRoute(route);
          });
        }
      }
      _hasMoreOlderMessages = state.hasMoreTurns;
      _olderMessagesCursor = state.nextBeforeSequence?.toString();
      _sessionDiffs
        ..clear()
        ..addAll(diffsByKey.values);
      _session = _session.copyWith(
        title: state.session.title,
        approvalMode: state.session.approvalMode,
        status: status,
        updatedAt: state.session.updatedAt,
        unreadCount: state.session.unreadCount,
        lastMessagePreview: state.session.lastMessagePreview,
        pendingApproval: effectivePendingApproval,
        clearPendingApproval: effectivePendingApproval == null,
      );
      _pendingApproval = effectivePendingApproval;
      _approvalServerPending = approvalServerPending;
      _approvalServerError = approvalServerError;
      _nativeStopPending = stopPending;
      _terminalBusy = state.session.terminalBusy;
      if (_stopCommandTurnId != state.session.activeTurnId ||
          activeExecution?.cancelError != null) {
        _stopCommandId = null;
        _stopRequestError = null;
      }
      if (previousApprovalId != effectivePendingApproval?.requestId) {
        _submittingApproval = false;
        _submittingApprovalChoice = null;
        _submittedApprovalRequestId = null;
        _approvalCommandIds.clear();
      }
      if (approvalServerPending) {
        _submittedApprovalRequestId = effectivePendingApproval?.requestId;
      } else if (approvalServerError != null) {
        _submittedApprovalRequestId = null;
        _approvalCommandIds.clear();
      }
      _loadingMessages = false;
      _sessionRestoreError = restoreError;
      _reconcileSubmittedApprovalState();
    }

    // Streaming revisions change the transcript and execution card. Keep the
    // navigation, composer and session details intact until metadata changes.
    if (rebuildPage) {
      setState(applyProjection);
    } else {
      applyProjection();
    }
    if (_terminalBusy && _callModeEnabled) {
      unawaited(_disableCallMode());
    }
    _conversationRevision.value++;
    if (refreshSessionInformation) _scheduleSessionInformationRefresh();
    if (streamingSession) {
      _scheduleStreamingMessageCache();
    } else {
      _streamingMessageCacheDebounce?.cancel();
      _streamingMessageCacheDebounce = null;
      _cacheCurrentSessionMessages();
    }
    if (rebuildPage) {
      _syncSessionSummaryCache();
      unawaited(_markVisibleBridgeReplyRead());
    }
    if (previousApprovalId != effectivePendingApproval?.requestId) {
      if (previousApprovalId != null) {
        unawaited(notificationService.cancelApprovalRequestNotification(
            _session.id,
            requestId: previousApprovalId));
      }
      if (effectivePendingApproval != null) {
        _announcePendingApproval(effectivePendingApproval);
      } else {
        _requestComposerFocusWhileActiveTurnAfterFrame();
      }
    }
    if (previousStatus != status && status == SessionStatus.idle) {
      final finalMessage = _lastMatchingMessage(
        (message) => message.role == MessageRole.assistant,
      );
      if (finalMessage != null) {
        _maybeAutoSpeakAssistantMessage(finalMessage.id);
        _maybeNotifyAssistantMessage(finalMessage.id);
      }
    }
    // Pagination changes the transcript without requesting a jump to the reply.
    if (!_expandingHistory && controller?.loadingOlderTurns != true) {
      _maybeAutoScrollToBottom();
    }
    _syncComposerFocusForSessionStatus(status);
  }

  bool _sameApproval(ApprovalRequest? left, ApprovalRequest? right) =>
      left?.requestId == right?.requestId &&
      left?.kind == right?.kind &&
      left?.command == right?.command &&
      left?.reason == right?.reason &&
      left?.autoApprovalReason == right?.autoApprovalReason &&
      left?.autoApprovalReasonKind == right?.autoApprovalReasonKind &&
      left?.allowAcceptForSession == right?.allowAcceptForSession &&
      left?.allowCancel == right?.allowCancel &&
      left?.resolvable == right?.resolvable;

  ChatMessage _domainMessageToChat(
    DomainMessage message,
    MessageRole role,
  ) {
    if (role == MessageRole.user &&
        message.attachments
            .any((file) => BridgeClient.isScopedUpload(file.id))) {
      _domainAttachmentMessages[message.id] =
          (parts: message.bodyParts, attachments: message.attachments);
    }
    final content = _contentWithDomainAttachments(
      message.content,
      message.attachments,
      bodyParts: message.bodyParts,
    );
    return ChatMessage(
      id: message.id,
      sessionId: _session.id,
      role: role,
      content: content,
      createdAt: message.createdAt,
    );
  }

  @override
  void dispose() {
    if (kIsWeb && --_webSessionCount == 0) {
      unawaited(BrowserContextMenu.enableContextMenu());
    }
    _client.sessionOutbox?.removeListener(_handleOutboxChanged);
    _sessionActivity.dispose();
    _client.sessionCacheRevision.removeListener(_handleSessionCacheChanged);
    _client.omniPluginsRevision.removeListener(_handleOmniPluginsChanged);
    _client.agentResourcesRevision.removeListener(_loadAgentCommands);
    _flushStreamingMessageCache();
    _sessionDetailRetryTimer?.cancel();
    for (final future in _videoFileFutures.values) {
      unawaited(future.then((file) {
        if (file.existsSync()) {
          unawaited(file.delete());
        }
      }));
    }
    _directVoiceCall?.dispose();
    _callModeOrbAnimation.dispose();
    _callModeOrbController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _eventsSubscription?.cancel();
    _disposeDomainController();
    _conversationRevision.dispose();
    _informationRevision.dispose();
    _informationDebounce?.cancel();
    unawaited(_informationUpdates?.cancel());
    _eventsReconnectTimer?.cancel();
    _speechStatusAutoDismissTimer?.cancel();
    _callModeSpeechHintTimer?.cancel();
    _refreshSessionSummaryDebounce?.cancel();
    _refreshMessagesAfterIdleDebounce?.cancel();
    _sessionIdCopiedResetTimer?.cancel();
    for (final timer in _pendingAssistantNotificationTimers.values) {
      timer.cancel();
    }
    _pendingAssistantNotificationTimers.clear();
    _completeCallModeCommandAcceptedSpeech();
    if (widget.audioRecordingService == null) {
      unawaited(_audioRecordingService.dispose());
    } else {
      unawaited(_audioRecordingService.cancel());
    }
    unawaited(_speechInputService.cancel());
    unawaited(_bridgeRealtimeAsrService.cancel());
    unawaited(_localVadService.cancel());
    _ttsService.stop();
    appSettingsController.removeListener(_handleSpeechSettingsChanged);
    _controller.removeListener(_handleComposerTextChanged);
    _messageInputFocusNode.removeListener(_handleComposerFocusChanged);
    _imagePickerFocusNode.removeListener(_handleComposerFocusChanged);
    _sendButtonFocusNode.removeListener(_handleComposerFocusChanged);
    _stopReplyFocusNode.removeListener(_handleComposerFocusChanged);
    _voiceInputButtonFocusNode.removeListener(_handleComposerFocusChanged);
    _scrollController.removeListener(_handleMessageScrollChanged);
    _controller.dispose();
    _modelCustomController.dispose();
    _messageInputFocusNode.dispose();
    _imagePickerFocusNode.dispose();
    _sendButtonFocusNode.dispose();
    _stopReplyFocusNode.dispose();
    _voiceInputButtonFocusNode.dispose();
    _approvalPrimaryFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SessionDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previousClient = oldWidget.client ?? bridgeClient;
    if (previousClient != _client) {
      previousClient.sessionOutbox?.removeListener(_handleOutboxChanged);
      _client.sessionOutbox?.addListener(_handleOutboxChanged);
      previousClient.sessionCacheRevision
          .removeListener(_handleSessionCacheChanged);
      _client.sessionCacheRevision.addListener(_handleSessionCacheChanged);
      previousClient.omniPluginsRevision
          .removeListener(_handleOmniPluginsChanged);
      previousClient.agentResourcesRevision.removeListener(_loadAgentCommands);
      _client.omniPluginsRevision.addListener(_handleOmniPluginsChanged);
      _client.agentResourcesRevision.addListener(_loadAgentCommands);
      _observeSessionInformation();
    }
    final previousSession = oldWidget.session;
    final nextSession = widget.session;
    if (oldWidget.client != widget.client ||
        previousSession.id != nextSession.id) {
      _resourcePanelOpen = false;
      if (_callModeEnabled) unawaited(_disableCallMode());
      _directVoiceCall?.dispose();
      _directVoiceCall = null;
      _sessionActivity.bind(_client, _creatingSession ? null : nextSession.id);
      _information = null;
      _informationRequest++;
      _informationLoading = false;
      _informationFailed = false;
      _informationDebounce?.cancel();
      _approvalModeUpdateGeneration++;
      _savingApprovalMode = false;
      _pendingApprovalModeUpdate = null;
    }
    if (previousClient == _client &&
        previousSession.id == nextSession.id &&
        previousSession.projectId == nextSession.projectId &&
        previousSession.agentId == nextSession.agentId &&
        previousSession.updatedAt.isAtSameMomentAs(nextSession.updatedAt) &&
        previousSession.title == nextSession.title &&
        previousSession.status == nextSession.status &&
        previousSession.lastMessagePreview == nextSession.lastMessagePreview &&
        previousSession.pendingApproval?.requestId ==
            nextSession.pendingApproval?.requestId &&
        previousSession.runtimeSessionRef == nextSession.runtimeSessionRef &&
        previousSession.providerId == nextSession.providerId &&
        previousSession.reasoningEffort == nextSession.reasoningEffort &&
        previousSession.model == nextSession.model &&
        previousSession.approvalMode == nextSession.approvalMode &&
        previousSession.profileId == nextSession.profileId &&
        previousSession.profileName == nextSession.profileName) {
      return;
    }

    final sessionChanged = previousSession.id != nextSession.id;
    if (sessionChanged || previousClient != _client) {
      _resetSavedComposerDraft(
          clear: _savedComposerDraft != null || _applyingComposerDraft != null);
    }
    if (sessionChanged) {
      _flushStreamingMessageCache();
    }
    setState(() {
      _session = nextSession;
      _overrideProviderId = nextSession.providerId;
      _overrideReasoningEffort = nextSession.reasoningEffort;
      _overrideModel = nextSession.model;
      _pendingApproval = nextSession.pendingApproval;
      _reconcileSubmittedApprovalState();
      if (sessionChanged) {
        _terminalBusy = false;
        _forkingSession = false;
        _messages.clear();
        _messageIndexById.clear();
        _messageById.clear();
        _localMessageStates.clear();
        _unreadToolCounts.clear();
        _hasMoreOlderMessages = false;
        _olderMessagesCursor = null;
        _loadingMessages = true;
        _gitStatus = null;
      }
    });

    if (sessionChanged || previousClient != _client) {
      _piExtensionCommands = const [];
      _startDomainController();
      _subscribeToPiExtensionEvents();
    }
    _syncSessionSummaryCache();
    _restoreSavedComposerDraft();
    unawaited(_loadSessionDetail());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = ModalRoute.isCurrentOf(context) != false;
    final returningToSession = visible && _agentCommandsRouteVisible == false;
    _agentCommandsRouteVisible = visible;
    if (visible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_markVisibleBridgeReplyRead());
        if (returningToSession) unawaited(_loadAgentCommands());
      });
    } else if (_callModeEnabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _callModeEnabled &&
            ModalRoute.isCurrentOf(context) == false) {
          unawaited(_disableCallMode());
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _appInForeground = true;
      unawaited(_sessionActivity.refresh());
      _syncCallModeOrbAnimation();
      unawaited(_markVisibleBridgeReplyRead());
      if (_agentCommandsRouteVisible != false) unawaited(_loadAgentCommands());
      if (_creatingSession) {
        return;
      }
      unawaited(_restoreSessionAfterResume());
      return;
    }
    _appInForeground = false;
    if (_callModeEnabled &&
        (state == AppLifecycleState.hidden ||
            state == AppLifecycleState.paused ||
            state == AppLifecycleState.detached)) {
      unawaited(_disableCallMode());
    }
    _syncCallModeOrbAnimation();
  }

  void _syncCallModeOrbAnimation() {
    final shouldAnimate = _shouldAnimateCallModeOrb;
    if (shouldAnimate && !_callModeOrbController.isAnimating) {
      _callModeOrbController.repeat(reverse: true);
    } else if (!shouldAnimate && _callModeOrbController.isAnimating) {
      _callModeOrbController.stop();
    }
  }

  bool get _shouldAnimateCallModeOrb =>
      _callModeEnabled &&
      _appInForeground &&
      (_isListening ||
          _streamingAsrActive ||
          _isSpeaking ||
          _callModeAwaitingPlaybackCompletion);

  void _scheduleCallModeOrbAnimationSync() {
    final shouldAnimate = _shouldAnimateCallModeOrb;
    if (shouldAnimate == _callModeOrbController.isAnimating) {
      return;
    }
    if (_callModeOrbAnimationSyncScheduled) {
      return;
    }
    _callModeOrbAnimationSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _callModeOrbAnimationSyncScheduled = false;
      if (mounted) {
        _syncCallModeOrbAnimation();
      }
    });
  }

  void _syncSessionSummaryCache() {
    final state = _domainController?.state;
    if (_agentCommandsScope != null &&
        _agentCommandsScope != _currentAgentCommandsScope) {
      unawaited(_loadAgentCommands());
    }
    _client.syncSessionSummary(_session,
        publishFirstWork: state?.turns.isNotEmpty == true);
  }

  Future<void> _loadProfiles() async {
    if (_session.agentId != 'codex') return;
    try {
      final profiles = await _client.listCodexProfiles();
      if (mounted) setState(() => _profiles = profiles);
    } catch (error) {
      debugPrint('Failed to load Codex profiles: $error');
    }
  }

  Future<void> _applyProfile(CodexProfileSummary profile) async {
    try {
      await _client.updateSessionDefaults(_session.id, profileId: profile.id);
      if (!mounted) return;
      setState(() {
        _overrideProviderId = null;
        _session = _session.copyWith(
            profileId: profile.id,
            profileName: profile.name,
            clearProviderId: true);
        _composerSettingsPanelSection = null;
        _composerSettingsOverlayController.hide();
      });
      _syncSessionSummaryCache();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(AppSnackBar(isError: true, content: Text('$error')));
      }
    }
  }

  Future<void> _loadProviders() async {
    try {
      final providers = await _client.getModelProviders();
      if (!mounted) return;
      final compatible =
          _client.agentDescriptorFor(_session.agentId).compatibleFormats;
      setState(() {
        _providers = compatible.isEmpty
            ? providers
            : providers.where((p) => compatible.contains(p.format)).toList();
      });
    } catch (_) {
      // Silently ignore — provider selector just won't show
    }
  }

  _AgentCommandsScope get _currentAgentCommandsScope => (
        client: _client,
        revision: _client.connectionRevision,
        sessionId: _session.id,
        projectId: _session.projectId,
        agentId: _session.agentId,
        profileId: _session.profileId,
        draft: _creatingSession,
      );

  Future<void> _loadAgentCommands() async {
    if (!mounted) return;
    final scope = _currentAgentCommandsScope;
    final previous = _agentCommandsScope;
    final sessionId = scope.draft ? null : scope.sessionId;
    final projectId = scope.draft ? scope.projectId : null;
    final agent = scope.draft ? scope.agentId : null;
    setState(() {
      if (previous != scope) {
        final sameProjectDraft = previous != null &&
            previous.draft &&
            !scope.draft &&
            previous.client == scope.client &&
            previous.revision == scope.revision &&
            previous.projectId == scope.projectId &&
            previous.agentId == scope.agentId &&
            previous.profileId == scope.profileId;
        _agentCommands = scope.client.peekAgentCommands(
              sessionId: sessionId,
              projectId: projectId,
              agent: agent,
              profileId: scope.profileId,
            ) ??
            (sameProjectDraft ? _agentCommands : null);
      }
      _agentCommandsScope = scope;
      _loadingAgentCommands = true;
      _agentCommandsLoadFailed = false;
    });
    final request = ++_agentCommandsRequest;
    bool current() =>
        mounted &&
        request == _agentCommandsRequest &&
        scope == _currentAgentCommandsScope;
    try {
      final commands = await scope.client.listAgentCommands(
        sessionId: sessionId,
        projectId: projectId,
        agent: agent,
        profileId: scope.profileId,
      );
      if (!current()) return;
      setState(() {
        final selected = _matchingCommandSuggestions
            .elementAtOrNull(_selectedCommandSuggestionIndex)
            ?.name;
        _agentCommands = commands;
        _loadingAgentCommands = false;
        final index = _matchingCommandSuggestions
            .indexWhere((item) => item.name == selected);
        _selectedCommandSuggestionIndex = index < 0 ? 0 : index;
      });
      _syncComposerSuggestionsOverlayAfterFrame();
    } catch (_) {
      if (current()) {
        setState(() {
          _loadingAgentCommands = false;
          _agentCommandsLoadFailed = true;
        });
        _syncComposerSuggestionsOverlayAfterFrame();
      }
    }
  }

  void _handleComposerTextChanged() {
    if (mounted &&
        !_applyingSavedComposerText &&
        !_savingOutboxMessage &&
        _savedComposerDraft != null &&
        _controller.text != _savedComposerText) {
      _scheduleComposerDraftSave();
    }
    final attachmentIds =
        _controller.attachments.map((attachment) => attachment.id).toList();
    var needsRebuild = !listEquals(_visibleDraftAttachmentIds, attachmentIds);
    _visibleDraftAttachmentIds = attachmentIds;
    final hasSendableText = _controller.text.trim().isNotEmpty;
    if (hasSendableText != _composerTextHasSendableDraft) {
      _composerTextHasSendableDraft = hasSendableText;
      needsRebuild = true;
    }
    if (_markNextComposerChangeAsVoice) {
      _markNextComposerChangeAsVoice = false;
      if (_composerDraftFromVoice != hasSendableText) {
        _composerDraftFromVoice = hasSendableText;
        needsRebuild = true;
      }
    } else if (_composerDraftFromVoice) {
      _composerDraftFromVoice = false;
      needsRebuild = true;
    }
    final query = _commandQuery;
    final queryChanged = query != _lastCommandQuery;
    _lastCommandQuery = query;
    if (queryChanged) {
      _commandSuggestionsDismissed = false;
      _selectedCommandSuggestionIndex = 0;
      needsRebuild = true;
      if (query.startsWith('/') && (_agentCommands?.isEmpty ?? true)) {
        unawaited(_loadAgentCommands());
      }
    }
    final fileQuery = _fileCompletionQuery;
    final fileQueryChanged = fileQuery != _lastFileCompletionQuery;
    _lastFileCompletionQuery = fileQuery;
    if (fileQueryChanged) {
      _fileSuggestionsDismissed = false;
      _selectedFileCompletionIndex = 0;
      needsRebuild = true;
      if (fileQuery == null) {
        _fileCompletionRequestToken += 1;
        _fileCompletions = const [];
        _loadingFileCompletions = false;
      } else {
        unawaited(_loadFileCompletions(fileQuery));
      }
    }
    if (mounted && needsRebuild) {
      setState(() {});
      _syncComposerSuggestionsOverlayAfterFrame();
    } else if (mounted && (_showCommandSuggestions || _showFileSuggestions)) {
      _syncComposerSuggestionsOverlayAfterFrame();
    }
  }

  void _handleComposerFocusChanged() {
    if (!mounted) {
      return;
    }
    setState(() {});
    if (_composerHasInteractiveFocus) {
      unawaited(_markVisibleBridgeReplyRead());
    }
    _syncComposerSuggestionsOverlayAfterFrame();
  }

  String get _commandQuery {
    final text = _controller.text;
    if (!text.startsWith('/')) {
      return readLeadingSkillQuery(_controller.value)?.prefix ?? '';
    }
    final firstWhitespace = text.indexOf(RegExp(r'\s'));
    final token =
        firstWhitespace >= 0 ? text.substring(0, firstWhitespace) : text;
    return token.trim();
  }

  List<AgentCommand> get _matchingCommandSuggestions {
    final query = _commandQuery.toLowerCase();
    if (query.isEmpty) {
      return const [];
    }
    final currentAgent = _client.agentDescriptorFor(_session.agentId).id;
    final catalog = _agentCommands ?? const <AgentCommand>[];
    final commands = currentAgent == 'pi' &&
            query.startsWith('/') &&
            _piExtensionCommands.isNotEmpty
        ? [
            ...catalog.where((command) =>
                command.agentId != 'pi' ||
                !_piExtensionCommands.any((item) => item.name == command.name)),
            ..._piExtensionCommands,
          ]
        : catalog;
    final suggestions = commands.where((command) {
      final agentId = command.agentId?.trim();
      if (agentId != null &&
          agentId.isNotEmpty &&
          _client.agentDescriptorFor(agentId).id != currentAgent) {
        return false;
      }
      if (command.name.toLowerCase().startsWith(query)) {
        return true;
      }
      return command.aliases
          .any((alias) => alias.toLowerCase().startsWith(query));
    }).toList(growable: false);
    if (_selectedCommandSuggestionIndex >= suggestions.length &&
        suggestions.isNotEmpty) {
      _selectedCommandSuggestionIndex = suggestions.length - 1;
    }
    return suggestions;
  }

  String? get _fileCompletionQuery {
    final selection = _controller.selection;
    if (!selection.isValid || !selection.isCollapsed) {
      return null;
    }
    final text = _controller.text;
    final offset = selection.baseOffset;
    if (offset < 0 || offset > text.length) {
      return null;
    }
    final beforeCursor = text.substring(0, offset);
    final tokenMatch =
        RegExp(r'(^|\s)(@([A-Za-z0-9._\-/]*))$').firstMatch(beforeCursor);
    if (tokenMatch == null) {
      return null;
    }
    final token = tokenMatch.group(3)?.trim() ?? '';
    if (token.startsWith('/')) {
      return null;
    }
    if (token.startsWith('../')) {
      return null;
    }
    return token.startsWith('./') ? token.substring(2) : token;
  }

  bool get _showCommandSuggestions {
    if (!_composerSuggestionsOverlayAvailable ||
        !_messageInputFocusNode.hasFocus ||
        _commandSuggestionsDismissed) {
      return false;
    }
    return _commandQuery.startsWith(r'$') ||
        _matchingCommandSuggestions.isNotEmpty;
  }

  bool get _showFileSuggestions {
    if (!_messageInputFocusNode.hasFocus ||
        _fileSuggestionsDismissed ||
        _showCommandSuggestions) {
      return false;
    }
    return _loadingFileCompletions || _matchingFileCompletions.isNotEmpty;
  }

  bool get _showComposerSuggestions =>
      _showCommandSuggestions || _showFileSuggestions;

  bool get _composerSuggestionsOverlayAvailable =>
      _session.status != SessionStatus.awaitingApproval &&
      _pendingApproval == null;

  bool get _hasPendingLocalMessage => _localMessageStates.values.any(
        (draft) =>
            draft.state == _LocalMessageState.pending ||
            draft.state == _LocalMessageState.unconfirmed,
      );

  List<FileCompletionItem> get _matchingFileCompletions {
    final query = _fileCompletionQuery ?? '';
    if (query.isEmpty) {
      return _fileCompletions;
    }
    final normalizedQuery = query.toLowerCase();
    final suggestions = _fileCompletions.where((item) {
      final path = item.path.toLowerCase();
      return path.contains(normalizedQuery);
    }).toList(growable: false);
    if (_selectedFileCompletionIndex >= suggestions.length &&
        suggestions.isNotEmpty) {
      _selectedFileCompletionIndex = suggestions.length - 1;
    }
    return suggestions;
  }

  void _moveSelectedCommandSuggestion(int delta) {
    final suggestions = _matchingCommandSuggestions;
    if (suggestions.isEmpty) {
      return;
    }
    setState(() {
      final nextIndex =
          (_selectedCommandSuggestionIndex + delta) % suggestions.length;
      _selectedCommandSuggestionIndex =
          nextIndex < 0 ? suggestions.length - 1 : nextIndex;
    });
  }

  void _moveSelectedFileCompletion(int delta) {
    final suggestions = _matchingFileCompletions;
    if (suggestions.isEmpty) {
      return;
    }
    setState(() {
      final nextIndex =
          (_selectedFileCompletionIndex + delta) % suggestions.length;
      _selectedFileCompletionIndex =
          nextIndex < 0 ? suggestions.length - 1 : nextIndex;
    });
  }

  void _dismissCommandSuggestions() {
    if (!_showCommandSuggestions) {
      return;
    }
    setState(() {
      _commandSuggestionsDismissed = true;
    });
    _syncComposerSuggestionsOverlay();
  }

  void _dismissFileSuggestions() {
    if (!_showFileSuggestions) {
      return;
    }
    setState(() {
      _fileSuggestionsDismissed = true;
    });
    _syncComposerSuggestionsOverlay();
  }

  void _syncComposerSuggestionsOverlay() {
    if (!_composerSuggestionsOverlayAvailable) {
      _composerSuggestionsOverlayShown = false;
      return;
    }
    if (_showComposerSuggestions) {
      _composerSuggestionsOverlayController.show();
      _composerSuggestionsOverlayShown = true;
    } else {
      if (!_composerSuggestionsOverlayShown) {
        return;
      }
      _composerSuggestionsOverlayController.hide();
      _composerSuggestionsOverlayShown = false;
    }
  }

  void _syncComposerSuggestionsOverlayAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _syncComposerSuggestionsOverlay();
    });
  }

  void _applyCommandSuggestion(AgentCommand command) {
    if (command.name.startsWith(r'$')) {
      final value = _controller.value;
      final skill = readLeadingSkillQuery(value);
      if (skill == null) return;
      _controller.value = replaceLeadingSkill(value, skill, command.name);
    } else {
      final text = _controller.text;
      final firstWhitespace = text.indexOf(RegExp(r'\s'));
      final suffix = firstWhitespace >= 0
          ? text.substring(firstWhitespace).trimLeft()
          : '';
      final replacement =
          suffix.isEmpty ? '${command.name} ' : '${command.name} $suffix';
      _controller.value = TextEditingValue(
        text: replacement,
        selection: TextSelection.collapsed(offset: replacement.length),
      );
    }
    setState(() {
      _commandSuggestionsDismissed = true;
      _selectedCommandSuggestionIndex = 0;
    });
    _syncComposerSuggestionsOverlay();
    _messageInputFocusNode.requestFocus();
  }

  void _applyFileCompletion(FileCompletionItem item) {
    final selection = _controller.selection;
    if (!selection.isValid || !selection.isCollapsed) {
      return;
    }
    final text = _controller.text;
    final offset = selection.baseOffset;
    final beforeCursor = text.substring(0, offset);
    final tokenMatch =
        RegExp(r'(^|\s)(@([A-Za-z0-9._\-/]*))$').firstMatch(beforeCursor);
    if (tokenMatch == null) {
      return;
    }
    final leading = tokenMatch.group(1) ?? '';
    final start = tokenMatch.start + leading.length;
    final replacement = '@${item.path}';
    final nextText =
        '${text.substring(0, start)}$replacement${text.substring(offset)}';
    final nextOffset = start + replacement.length;
    _controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextOffset),
    );
    setState(() {
      _fileSuggestionsDismissed = true;
      _selectedFileCompletionIndex = 0;
      _fileCompletions = const [];
      _loadingFileCompletions = false;
    });
    _syncComposerSuggestionsOverlay();
  }

  Future<void> _loadFileCompletions(String query) async {
    final normalized = query.trim();
    final requestToken = ++_fileCompletionRequestToken;
    setState(() {
      _loadingFileCompletions = true;
    });
    try {
      final items = await _client.listFileCompletions(
        prefix: normalized,
        sessionId: _session.id,
        limit: 8,
      );
      if (!mounted || requestToken != _fileCompletionRequestToken) {
        return;
      }
      setState(() {
        _fileCompletions = items;
        _loadingFileCompletions = false;
        final matchingItems = _matchingFileCompletions;
        if (_selectedFileCompletionIndex >= matchingItems.length) {
          _selectedFileCompletionIndex =
              matchingItems.isEmpty ? 0 : matchingItems.length - 1;
        }
      });
      _syncComposerSuggestionsOverlayAfterFrame();
    } catch (_) {
      if (!mounted || requestToken != _fileCompletionRequestToken) {
        return;
      }
      setState(() {
        _fileCompletions = const [];
        _loadingFileCompletions = false;
      });
      _syncComposerSuggestionsOverlayAfterFrame();
    }
  }

  Widget _buildCommandSuggestionsPanel(Color deepSurface, Color outlineStrong) {
    final suggestions = _matchingCommandSuggestions;
    if (!_showCommandSuggestions) {
      return const SizedBox.shrink();
    }
    return _buildSuggestionPanel(
      key: const Key('session-command-suggestions'),
      deepSurface: deepSurface,
      outlineStrong: outlineStrong,
      status: suggestions.isEmpty
          ? SkillSuggestionStatus(
              loading: _agentCommands == null && _loadingAgentCommands,
              onRetry: _agentCommands == null && _agentCommandsLoadFailed
                  ? _loadAgentCommands
                  : null,
            )
          : null,
      itemCount: suggestions.length,
      itemBuilder: (context, index, brightness) {
        final suggestion = suggestions[index];
        return _buildSuggestionTile(
          brightness: brightness,
          selected: index == _selectedCommandSuggestionIndex,
          itemKey: Key('session-command-suggestion-$index'),
          onTap: () => _applyCommandSuggestion(suggestion),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      suggestion.name,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    if ((suggestion.description ?? '').trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(
                          top: AppSpacing.textStack,
                        ),
                        child: Text(
                          suggestion.description!.trim(),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
              if (suggestion.aliases.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: AppSpacing.compact),
                  child: Text(
                    suggestion.aliases.first,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFileSuggestionsPanel(Color deepSurface, Color outlineStrong) {
    if (!_showFileSuggestions) {
      return const SizedBox.shrink();
    }
    final suggestions = _matchingFileCompletions;
    return _buildSuggestionPanel(
      key: const Key('session-file-suggestions'),
      deepSurface: deepSurface,
      outlineStrong: outlineStrong,
      loading: _loadingFileCompletions,
      itemCount: suggestions.length,
      itemBuilder: (context, index, brightness) {
        final suggestion = suggestions[index];
        return _buildSuggestionTile(
          brightness: brightness,
          selected: index == _selectedFileCompletionIndex,
          itemKey: Key('session-file-suggestion-$index'),
          onTap: () => _applyFileCompletion(suggestion),
          child: Row(
            children: [
              Icon(
                suggestion.isDir
                    ? Icons.folder_outlined
                    : Icons.insert_drive_file_outlined,
                size: 16,
                color: AppColors.textSoftFor(brightness),
              ),
              const SizedBox(width: AppSpacing.compact),
              Expanded(
                child: Text(
                  suggestion.path,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSuggestionPanel({
    required Key key,
    required Color deepSurface,
    required Color outlineStrong,
    required int itemCount,
    required Widget Function(BuildContext, int, Brightness) itemBuilder,
    bool loading = false,
    Widget? status,
  }) {
    final brightness = Theme.of(context).brightness;
    return Container(
      key: key,
      decoration: BoxDecoration(
        color: deepSurface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
        border: Border.all(color: outlineStrong),
        boxShadow: [
          BoxShadow(
            color: Colors.black
                .withValues(alpha: brightness == Brightness.dark ? 0.32 : 0.12),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: status ??
          (loading
              ? const Padding(
                  padding: EdgeInsets.all(AppSpacing.card),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  primary: false,
                  padding: EdgeInsets.zero,
                  itemCount: itemCount,
                  itemBuilder: (context, index) =>
                      itemBuilder(context, index, brightness),
                )),
    );
  }

  Widget _buildSuggestionTile({
    required Brightness brightness,
    required bool selected,
    required Key itemKey,
    required VoidCallback onTap,
    required Widget child,
  }) {
    return Material(
      color: selected
          ? AppColors.primaryFor(brightness).withValues(
              alpha: brightness == Brightness.dark ? 0.18 : 0.1,
            )
          : Colors.transparent,
      child: InkWell(
        key: itemKey,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.card,
            vertical: AppSpacing.compact,
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _buildComposerSuggestionsOverlay(
    Color deepSurface,
    Color outlineStrong,
  ) {
    if (!_showComposerSuggestions) {
      return const SizedBox.shrink();
    }
    final panel = _showCommandSuggestions
        ? _buildCommandSuggestionsPanel(deepSurface, outlineStrong)
        : _buildFileSuggestionsPanel(deepSurface, outlineStrong);
    return Material(
      color: Colors.transparent,
      child: AnchoredOverlayPanel(
        targetKey: _composerTextFieldKey,
        maxWidth: _desktopContentMaxWidth,
        child: TextFieldTapRegion(child: panel),
      ),
    );
  }

  void _scheduleRefreshSessionSummary() {
    if (_creatingSession) {
      return;
    }
    _refreshSessionSummaryDebounce?.cancel();
    _refreshSessionSummaryDebounce = Timer(
      const Duration(milliseconds: 500),
      _refreshSessionSummaryFromBridge,
    );
  }

  Future<void> _refreshSessionSummaryFromBridge() async {
    if (_creatingSession || _refreshSessionSummaryInFlight) {
      return;
    }
    _refreshSessionSummaryInFlight = true;
    final diffRevision = _diffRevision;
    try {
      final detail = await _client.getSession(_session.id);
      if (!mounted || detail.session.id != _session.id) {
        return;
      }
      setState(() {
        _session = detail.session;
        if (diffRevision == _diffRevision) {
          _sessionDiffs
            ..clear()
            ..addAll(detail.diffs.map((diff) => _SessionDiffEntry.fromJson(
                  diff,
                  turnId: diff['conversation_turn_id'] as String? ?? '',
                )));
        }
        _overrideProviderId = detail.session.providerId;
        _overrideReasoningEffort = detail.session.reasoningEffort;
        _overrideModel = detail.session.model;
        _pendingApproval = detail.session.pendingApproval;
        _gitStatus = detail.gitStatus;
        _reconcileSubmittedApprovalState();
      });
      _syncSessionSummaryCache();
    } catch (_) {
      // Best effort: message delivery should not surface title refresh errors.
    } finally {
      _refreshSessionSummaryInFlight = false;
    }
  }

  Future<void> _loadSessionDetail() async {
    if (_creatingSession) {
      return;
    }
    _sessionDetailRetryTimer?.cancel();
    unawaited(_loadSessionInformation());
    final requestToken = ++_sessionDetailRequestToken;
    final sessionId = _session.id;
    try {
      final detail = await _client.getSession(sessionId);
      if (!mounted ||
          requestToken != _sessionDetailRequestToken ||
          sessionId != _session.id ||
          detail.session.id != _session.id) {
        return;
      }
      setState(() {
        _session = detail.session;
        _sessionRestoreError = null;
        _pendingApproval = detail.session.pendingApproval;
        _gitStatus = detail.gitStatus;
        _reconcileSubmittedApprovalState();
      });
      _syncSessionSummaryCache();
    } catch (_) {
      if (mounted &&
          sessionId == _session.id &&
          requestToken == _sessionDetailRequestToken) {
        _sessionDetailRetryTimer =
            Timer(const Duration(seconds: 5), _loadSessionDetail);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (ModalRoute.isCurrentOf(context) == true) {
      _client.recordProjectVisit(_session.projectId);
    }
    return RecentSessionShortcuts(
      activeProjectId: _session.projectId,
      activeSessionId: _session.id,
      recentSessions: _client.peekRecentSessions() ?? const <SessionSummary>[],
      onOpenSession: _openRecentSession,
      child: SessionFilePreviewHost(
        key: _filePreviewHost,
        onClose: _restoreFilePreviewFocus,
        builder: _buildScreen,
      ),
    );
  }

  void _openRecentSession(SessionSummary session) {
    if (session.id == _session.id) return;
    final currentRoute = ModalRoute.of(context);
    Navigator.of(context).pushNamedAndRemoveUntil(
      AppRoutes.session(session.projectId, session.id),
      (route) =>
          route != currentRoute &&
          AppRoutes.parse(route.settings.name).kind != AppRouteKind.session,
      arguments: session,
    );
  }

  Widget _buildScreen(BuildContext context, bool filePreviewOpen) {
    _scheduleCallModeOrbAnimationSync();
    final theme = Theme.of(context);
    final isSessionBusy =
        _uploadingAttachments || _savingOutboxMessage || _terminalBusy;
    final isWaitingForBridgeReply = _session.status == SessionStatus.running ||
        _session.status == SessionStatus.waiting;
    final hasActiveTurn = _session.status == SessionStatus.running ||
        _session.status == SessionStatus.waiting ||
        _session.status == SessionStatus.awaitingApproval ||
        _pendingApproval != null;
    final canCancelReply = !_terminalBusy &&
        hasActiveTurn &&
        !_cancellingReply &&
        !_nativeStopPending;
    final approvalCardMaxHeight = MediaQuery.sizeOf(context).height * 0.36;
    final systemSpeechUnavailableMessage = _systemSpeechUnavailableStatus;
    final callModeUnavailableMessage = _callModeUnavailableMessage;
    final showVoiceInputUnavailableTooltip =
        systemSpeechUnavailableMessage != null &&
            !isSessionBusy &&
            !_speechReady &&
            !_isListening;
    final desktopSidebarCollapsed =
        appSettingsController.settings.desktopNavigationCollapsed;

    // Reuse the mobile subtree when only the keyboard's height changes.
    Widget? mobileBody;
    return AppNavigationScaffold(
      client: _client,
      activeRoute: AppRouteKind.session,
      activeProjectId: _session.projectId,
      activeSessionId: _session.id,
      onNavigateHome: () => Navigator.of(context).popUntil(
        (route) => route.settings.name == AppRoutes.home || route.isFirst,
      ),
      onNavigateProjects: () =>
          Navigator.of(context).pushNamed(AppRoutes.projects),
      onNavigateSettings: () =>
          Navigator.of(context).pushNamed(AppRoutes.settings),
      onOpenProject: (project) {
        Navigator.of(context)
            .pushNamed(AppRoutes.project(project.id), arguments: project);
      },
      onOpenSession: _openRecentSession,
      onNewSession: _startNewSession,
      onNewSessionForProject: (project) =>
          startNewSessionFlow(context, client: _client, projectId: project.id),
      onNewSessionForSession: _startNewSessionFromRecentSession,
      agentLabelFor: _client.agentLabelFor,
      desktopBreakpoint: AppResponsiveLayout.desktopBreakpoint,
      desktopSidebarWidth: AppResponsiveLayout.desktopSidebarWidth,
      desktopSidebarCollapsedWidth:
          AppResponsiveLayout.desktopSidebarCollapsedWidth,
      desktopSidebarCollapsed: desktopSidebarCollapsed,
      onToggleDesktopSidebar: _toggleDesktopSidebarCollapsed,
      bodyBuilder: (context, useDesktopSidebar, constraints) {
        if (useDesktopSidebar ||
            (filePreviewOpen &&
                AppResponsiveLayout.isDesktopWidth(
                  MediaQuery.sizeOf(this.context).width,
                ))) {
          return LayoutBuilder(
            builder: (context, content) {
              final canShowInlineInformation = !filePreviewOpen &&
                  content.maxWidth >=
                      _desktopRailWidth + _minConversationWidthForInlineRail;
              return _buildDesktopBody(
                showDesktopRail: canShowInlineInformation,
                approvalCardMaxHeight: approvalCardMaxHeight,
                canCancelReply: canCancelReply,
                hasActiveTurn: hasActiveTurn,
                isSessionBusy: isSessionBusy,
                isWaitingForBridgeReply: isWaitingForBridgeReply,
                showVoiceInputUnavailableTooltip:
                    showVoiceInputUnavailableTooltip,
                systemSpeechUnavailableMessage: systemSpeechUnavailableMessage,
                callModeUnavailableMessage: callModeUnavailableMessage,
                theme: theme,
              );
            },
          );
        }
        return mobileBody ??= _buildMobileBody(
          approvalCardMaxHeight: approvalCardMaxHeight,
          canCancelReply: canCancelReply,
          hasActiveTurn: hasActiveTurn,
          isSessionBusy: isSessionBusy,
          isWaitingForBridgeReply: isWaitingForBridgeReply,
          showVoiceInputUnavailableTooltip: showVoiceInputUnavailableTooltip,
          systemSpeechUnavailableMessage: systemSpeechUnavailableMessage,
          callModeUnavailableMessage: callModeUnavailableMessage,
          theme: theme,
        );
      },
    );
  }

  Widget _buildDesktopSessionTopBar({
    required ThemeData theme,
    required String? callModeUnavailableMessage,
    required bool showInlineInformation,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.outlineFor(theme.brightness)),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 68),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.block,
            vertical: 6,
          ),
          child: Row(
            children: [
              Expanded(child: _buildSessionHeading(theme)),
              const SizedBox(width: AppSpacing.compact),
              if (!_creatingSession)
                IconButton(
                  key: const Key('session-resources-button'),
                  tooltip: agentText(context, 'Skill 与 MCP', 'Skills and MCP'),
                  isSelected: _resourcePanelOpen && showInlineInformation,
                  icon: const Icon(Icons.tune),
                  onPressed: () =>
                      _openSessionResources(inline: showInlineInformation),
                ),
              if (!_callModeEnabled)
                _buildCallModeActionButton(
                  unavailableMessage: callModeUnavailableMessage,
                ),
              _buildSessionHeaderMoreButton(
                desktop: true,
                inlineInformation: showInlineInformation,
              ),
              _buildInformationButton(inline: showInlineInformation),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileSessionTopBar({
    required ThemeData theme,
    required String? callModeUnavailableMessage,
  }) {
    final showDesktopControls = !_isMobilePlatform;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: AppSpacing.compact),
      child: Row(
        children: [
          Expanded(child: _buildSessionHeading(theme, compact: true)),
          if (!_callModeEnabled)
            _buildCallModeActionButton(
              unavailableMessage: callModeUnavailableMessage,
            ),
          _buildSessionHeaderMoreButton(desktop: showDesktopControls),
          if (showDesktopControls) _buildInformationButton(inline: false),
          Builder(
            builder: (context) => OpenNavigationButton(
              onPressed: Scaffold.of(context).openDrawer,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionHeading(ThemeData theme, {bool compact = false}) {
    final muted = AppColors.mutedSoftFor(theme.brightness);
    return Tooltip(
      message: _sessionRestoreError ?? '',
      excludeFromSemantics: _sessionRestoreError == null,
      child: AppBackHeader(
        key: const Key('session-header-back-title'),
        title: _sessionTitle,
        subtitle: _gitStatusLabel,
        subtitleIcon: Icons.fork_right_rounded,
        leadingIcon: Icons.chevron_left_rounded,
        onTap: _goBackFromSession,
        toolbar: compact,
        titleStyle: theme.textTheme.titleMedium?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          height: 1.12,
          color: _sessionRestoreError == null
              ? AppColors.textFor(theme.brightness)
              : AppColors.errorTextFor(theme.brightness),
        ),
        subtitleStyle: theme.textTheme.labelSmall?.copyWith(color: muted),
      ),
    );
  }

  Widget _buildInformationButton({required bool inline}) {
    final brightness = Theme.of(context).brightness;
    final selected =
        inline && !appSettingsController.settings.desktopSessionRailCollapsed;
    return IconButton(
      key: const Key('session-rail-open-button'),
      tooltip: agentText(context, '会话信息', 'Session information'),
      isSelected: selected,
      style: _headerIconButtonStyle(
        active: true,
        activeColor: WorkspaceAssistantStyle.accent(brightness),
      ).copyWith(
        backgroundColor: WidgetStatePropertyAll(
          selected
              ? WorkspaceAssistantStyle.tint(brightness)
              : Colors.transparent,
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        ),
      ),
      onPressed:
          inline ? _toggleDesktopSessionRailCollapsed : _showDesktopInformation,
      icon: const _SessionInformationIcon(),
    );
  }

  void _goBackFromSession() {
    final navigator = Navigator.of(context, rootNavigator: true);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }
    unawaited(navigator.maybePop());
  }

  Future<void> _startNewSessionFromRecentSession(
    SessionSummary session,
  ) async {
    await startNewSessionFlow(
      context,
      client: _client,
      projectId: session.projectId,
    );
  }

  Future<void> _startNewSession() async {
    await startNewSessionFlow(
      context,
      client: _client,
      projectId: _session.projectId,
    );
  }

  void _startSessionWithAgent(String agentId) {
    if (!mounted) return;
    setState(() {
      _composerSettingsPanelSection = null;
      _composerSettingsOverlayController.hide();
    });
    if (agentId == _session.agentId) {
      return;
    }
    unawaited(startNewSessionFlow(
      context,
      client: _client,
      projectId: _session.projectId,
      initialOptions: (
        agent: agentId,
        provider: null,
        model: null,
      ),
    ));
  }

  Future<void> _toggleDesktopSidebarCollapsed() async {
    await toggleDesktopNavigationCollapsed();
    if (!mounted) {
      return;
    }
    setState(() {});
  }

  Future<void> _toggleDesktopSessionRailCollapsed() async {
    await toggleDesktopSessionRailCollapsed();
    if (!mounted) {
      return;
    }
    setState(() {});
  }

  Widget _buildSessionHeaderMoreButton({
    bool desktop = false,
    bool inlineInformation = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.compact),
      child: MenuAnchor(
        controller: _sessionHeaderMenuController,
        crossAxisUnconstrained: false,
        alignmentOffset: const Offset(-8, 10),
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(
            AppColors.surfaceFor(Theme.of(context).brightness),
          ),
          side: const WidgetStatePropertyAll(BorderSide.none),
          elevation: const WidgetStatePropertyAll(0),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
            ),
          ),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        ),
        menuChildren: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.compact,
              vertical: AppSpacing.compact,
            ),
            child: SizedBox(
              width: 172,
              child: ValueListenableBuilder<int>(
                valueListenable: _conversationRevision,
                builder: (context, _, child) => _buildSessionHeaderOptionsPanel(
                  desktop: desktop,
                  inlineInformation: inlineInformation,
                ),
              ),
            ),
          ),
        ],
        builder: (context, controller, child) => IconButton(
          key: const Key('session-header-more-button'),
          tooltip: context.l10n.sessionOptions,
          style: _headerIconButtonStyle(),
          onPressed: () {
            if (controller.isOpen) {
              controller.close();
            } else {
              controller.open();
            }
          },
          icon: const Icon(Icons.more_horiz_rounded),
        ),
      ),
    );
  }

  Future<void> _chooseAdbPhone() async {
    _sessionHeaderMenuController.close();
    final sessionId = _session.id;
    final revision = _client.connectionRevision;
    final labels = context.l10n;
    try {
      final phones = await _client.listAdbPhones();
      if (!mounted ||
          sessionId != _session.id ||
          revision != _client.connectionRevision) return;
      final selected = _client.selectedAdbPhone(sessionId);
      final id = await showDialog<String>(
          context: context,
          builder: (context) =>
              SimpleDialog(title: Text(labels.mobileAdbChoose), children: [
                ListTile(
                    title: Text(labels.mobileAdbNone),
                    trailing: selected == null ? const Icon(Icons.check) : null,
                    onTap: () => Navigator.pop(context, '')),
                if (phones.isEmpty)
                  Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(labels.mobileAdbEmpty)),
                for (final phone in phones)
                  ListTile(
                      title: Text(phone.model.isEmpty
                          ? labels.mobileAdbThisPhone
                          : phone.model),
                      subtitle: Text(phone.address),
                      trailing: selected?.id == phone.id
                          ? const Icon(Icons.check)
                          : null,
                      onTap: () => Navigator.pop(context, phone.id)),
              ]));
      if (!mounted ||
          id == null ||
          sessionId != _session.id ||
          revision != _client.connectionRevision) return;
      final phone = phones.where((p) => p.id == id).firstOrNull;
      if (phone?.id == 'local' &&
          phone?.address != _client.mobileAdbAddress.value) return;
      _client.selectAdbPhone(sessionId, phone);
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(AppSnackBar(isError: true, content: Text('$error')));
    }
  }

  bool get _canRunGoalCommand {
    final domain = _domainController?.state;
    return _session.agentId == 'codex' &&
        !_creatingSession &&
        !_terminalBusy &&
        domain != null &&
        domain.session.activeTurnId == null &&
        !_hasPendingLocalMessage &&
        _domainQueuedMessages.isEmpty &&
        _outboxMessages.isEmpty &&
        _pendingApproval == null &&
        _session.status != SessionStatus.running &&
        _session.status != SessionStatus.waiting &&
        _session.status != SessionStatus.awaitingApproval;
  }

  Future<void> _runGoalCommand(String command) async {
    if (!_canRunGoalCommand) {
      throw const SessionCommandHttpException(
          409, 'The session is busy. Try again when it is idle.');
    }
    await _submitLocalMessage(command,
        inputMode: 'text', preserveComposer: true);
  }

  Widget _buildSessionHeaderOptionsPanel(
      {required bool desktop, required bool inlineInformation}) {
    final runtimeSessionRef = _session.runtimeSessionRef;
    final agentLabel = _client.agentLabelFor(_session.agentId);
    final desktopRailCollapsed =
        appSettingsController.settings.desktopSessionRailCollapsed;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!inlineInformation && !_creatingSession)
          _buildSessionHeaderActionTile(
            key: const Key('session-header-information'),
            label: agentText(context, '会话信息', 'Session information'),
            icon: Icons.view_sidebar_outlined,
            onTap: () {
              _sessionHeaderMenuController.close();
              unawaited(desktop
                  ? _showDesktopInformation()
                  : _showSessionInformation());
            },
          ),
        if (_sessionChangedPaths.isNotEmpty)
          _buildSessionHeaderActionTile(
            key: const Key('session-header-files'),
            label: agentText(context, '会话文件', 'Session files'),
            icon: Icons.folder_open_outlined,
            onTap: () {
              _sessionHeaderMenuController.close();
              unawaited(_showSessionDocuments());
            },
          ),
        if (_activeTurnForExecutionStatus(_domainController?.state)
            case final turn?)
          _buildSessionHeaderActionTile(
            key: const Key('session-header-execution-status'),
            label: context.l10n.executionStatusTitle,
            icon: Icons.schedule_outlined,
            onTap: () {
              _sessionHeaderMenuController.close();
              setState(() => _requestedExecutionDetails = (
                    turnId: turn.id,
                    progressAt: ExecutionHealth.forTurn(turn).lastProgressAt,
                  ));
            },
          ),
        _buildSessionHeaderActionTile(
          key: const Key('session-adb-prompt'),
          label: context.l10n.mobileAdbChoose,
          icon: Icons.phonelink_setup,
          onTap: _chooseAdbPhone,
        ),
        if (appSettingsController.settings.autoTaskAnalysisEnabled)
          _buildSessionHeaderActionTile(
            key: const Key('session-header-tasks-button'),
            label: agentText(context, '会话任务与助手', 'Tasks and workspace agent'),
            icon: Icons.auto_awesome_outlined,
            onTap: () {
              _sessionHeaderMenuController.close();
              showDialog<void>(
                  context: context,
                  builder: (_) => Dialog(
                      child: SizedBox(
                          width: 480,
                          child: SingleChildScrollView(
                              padding: const EdgeInsets.all(16),
                              child: WorkspaceAgentPanel(
                                  client: _client,
                                  projectId: _session.projectId,
                                  sessionId: _session.id)))));
            },
          ),
        _buildSessionHeaderActionTile(
          key: const Key('session-header-new-session-button'),
          label: context.l10n.newSession,
          icon: Icons.add_comment_outlined,
          onTap: _startNewSession,
        ),
        if (!_creatingSession)
          _buildSessionHeaderActionTile(
            key: const Key('session-header-project-runtime-button'),
            label: context.l10n.projectRuntimeTitle,
            icon: Icons.terminal,
            onTap: () {
              _sessionHeaderMenuController.close();
              unawaited(ProjectRuntimeScreen.open(
                  context, _client, _session.projectId));
            },
          ),
        if (_canRunGoalCommand)
          ValueListenableBuilder(
            valueListenable: _sessionActivity.view,
            builder: (context, activity, _) {
              if (activity.stale ||
                  activity.goal != null ||
                  activity.snapshot?.goalActions != true ||
                  activity.snapshot?.goalAvailable != true) {
                return const SizedBox.shrink();
              }
              return _buildSessionHeaderActionTile(
                key: const Key('session-header-create-goal'),
                label: agentText(context, '设置 Goal', 'Set goal'),
                icon: Icons.track_changes,
                onTap: () {
                  _sessionHeaderMenuController.close();
                  unawaited(_sessionActivity.createGoal(
                      this.context, _runGoalCommand));
                },
              );
            },
          ),
        if (!_creatingSession)
          _buildSessionHeaderActionTile(
            key: const Key('session-header-resources-button'),
            label: agentText(context, 'Skill 与 MCP', 'Skills and MCP'),
            icon: Icons.tune,
            onTap: () => _openSessionResources(inline: inlineInformation),
          ),
        _buildSessionHeaderActionTile(
          key: const Key('session-header-acceptance-button'),
          label: context.l10n.acceptanceTitle,
          icon: Icons.fact_check_outlined,
          onTap: () {
            _sessionHeaderMenuController.close();
            Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => AcceptanceScreen(
                    client: _client,
                    projectId: _session.projectId,
                    sessionId: _session.id)));
          },
        ),
        if (inlineInformation && !_creatingSession) ...[
          const SizedBox(height: AppSpacing.micro),
          _buildSessionHeaderActionTile(
            key: const Key('session-header-toggle-rail-button'),
            label: desktopRailCollapsed
                ? agentText(context, '显示会话信息', 'Show session details')
                : agentText(context, '隐藏会话信息', 'Hide session details'),
            icon: desktopRailCollapsed
                ? Icons.info_outline_rounded
                : Icons.remove_circle_outline_rounded,
            onTap: () {
              _sessionHeaderMenuController.close();
              unawaited(_toggleDesktopSessionRailCollapsed());
            },
          ),
        ],
        if (runtimeSessionRef != null && runtimeSessionRef.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.micro),
          _buildSessionHeaderActionTile(
            key: const Key('session-header-copy-id-button'),
            label: _sessionIdCopied
                ? context.l10n.copied
                : context.l10n.copySessionId(agentLabel),
            icon: _sessionIdCopied
                ? Icons.check_rounded
                : Icons.content_copy_rounded,
            onTap: _copySessionId,
          ),
          if (_session.agentId == 'codex') ...[
            const SizedBox(height: AppSpacing.micro),
            _buildSessionHeaderActionTile(
              key: const Key('session-header-copy-resume-command-button'),
              label: _resumeCommandCopied
                  ? context.l10n.copied
                  : context.l10n.copyResumeCommand,
              icon: _resumeCommandCopied
                  ? Icons.check_rounded
                  : Icons.terminal_rounded,
              onTap: _copyResumeCommand,
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildSessionHeaderActionTile({
    Key? key,
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.compact,
            vertical: AppSpacing.compact,
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: AppColors.mutedFor(brightness),
              ),
              const SizedBox(width: AppSpacing.compact),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _copySessionId() async {
    final runtimeSessionRef = _session.runtimeSessionRef;
    if (runtimeSessionRef == null || runtimeSessionRef.isEmpty) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: runtimeSessionRef));
    if (!mounted) {
      return;
    }
    _sessionIdCopiedResetTimer?.cancel();
    setState(() {
      _sessionIdCopied = true;
    });
    _sessionIdCopiedResetTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) {
        return;
      }
      setState(() {
        _sessionIdCopied = false;
      });
    });
  }

  Future<void> _copyResumeCommand() async {
    final runtimeSessionRef = _session.runtimeSessionRef;
    if (runtimeSessionRef == null || runtimeSessionRef.isEmpty) return;
    final projectRoot = _client.peekProject(_session.projectId)?.rootPath;
    final parts = <String>['codex', 'resume'];
    if (projectRoot != null && projectRoot.trim().isNotEmpty) {
      parts.addAll(['-C', _shellQuote(projectRoot.trim())]);
    }
    final model = _session.model?.trim();
    if (model != null && model.isNotEmpty) {
      parts.addAll(['-m', _shellQuote(model)]);
    }
    parts.add(_shellQuote(runtimeSessionRef));
    await Clipboard.setData(ClipboardData(text: parts.join(' ')));
    if (!mounted) return;
    _sessionHeaderMenuController.close();
    setState(() => _resumeCommandCopied = true);
    Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _resumeCommandCopied = false);
    });
  }

  Widget _buildMobileBody({
    required double approvalCardMaxHeight,
    required bool canCancelReply,
    required bool hasActiveTurn,
    required bool isSessionBusy,
    required bool isWaitingForBridgeReply,
    required bool showVoiceInputUnavailableTooltip,
    required String? systemSpeechUnavailableMessage,
    required String? callModeUnavailableMessage,
    required ThemeData theme,
  }) {
    final zenMode = DesktopShortcutScope.zenModeOf(context);
    final activityWidth =
        _isMobilePlatform ? _desktopContentMaxWidth : _desktopComposerMaxWidth;
    return Column(
      children: [
        if (!zenMode)
          _buildMobileSessionTopBar(
            theme: theme,
            callModeUnavailableMessage: callModeUnavailableMessage,
          ),
        _buildSessionConversationArea(
          approvalCardMaxHeight,
          activityWidth,
          zenMode: zenMode,
        ),
        if (!zenMode && !_creatingSession)
          SessionBackgroundTasks(
            controller: _sessionActivity,
            desktop: false,
            maxWidth: activityWidth,
          ),
        if (_callModeEnabled) _buildCallBar(activityWidth),
        RepaintBoundary(
          key: const ValueKey('session-composer-boundary'),
          child: KeyedSubtree(
            key: const ValueKey('session-composer'),
            child: _buildMessageComposer(
              canCancelReply: canCancelReply,
              hasActiveTurn: hasActiveTurn,
              isSessionBusy: isSessionBusy,
              isWaitingForBridgeReply: isWaitingForBridgeReply,
              showVoiceInputUnavailableTooltip:
                  showVoiceInputUnavailableTooltip,
              systemSpeechUnavailableMessage: systemSpeechUnavailableMessage,
            ),
          ),
        ),
      ],
    );
  }

  void _openSessionResources({required bool inline}) {
    _sessionHeaderMenuController.close();
    if (inline) {
      setState(() => _resourcePanelOpen = !_resourcePanelOpen);
      return;
    }
    final session = _session;
    final client = _client;
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (pageContext) {
      void close() => Navigator.of(pageContext).pop();
      return Scaffold(
        appBar: AppBar(
            title: Text(agentText(pageContext, '会话资源', 'Session resources'))),
        body: AgentResourcePolicyEditor(
            client: client, session: session, onCancel: close, onSaved: close),
      );
    }));
  }

  Widget _buildResourceRail() {
    void close() => setState(() => _resourcePanelOpen = false);
    return SizedBox(
        width: 400,
        child: Material(
          child: Column(children: [
            ListTile(
                title: Text(agentText(context, '会话资源', 'Session resources')),
                trailing: IconButton(
                    onPressed: close,
                    icon: const Icon(Icons.close),
                    tooltip: agentText(context, '关闭', 'Close'))),
            const Divider(height: 1),
            Expanded(
                child: AgentResourcePolicyEditor(
              key: ValueKey((_session.id, _session.profileId)),
              client: _client,
              session: _session,
              onCancel: close,
              onSaved: close,
            )),
          ]),
        ));
  }

  Widget _buildDesktopBody({
    required bool showDesktopRail,
    required double approvalCardMaxHeight,
    required bool canCancelReply,
    required bool hasActiveTurn,
    required bool isSessionBusy,
    required bool isWaitingForBridgeReply,
    required bool showVoiceInputUnavailableTooltip,
    required String? systemSpeechUnavailableMessage,
    required String? callModeUnavailableMessage,
    required ThemeData theme,
  }) {
    final zenMode = DesktopShortcutScope.zenModeOf(context);
    final brightness = Theme.of(context).brightness;
    final desktopRailCollapsed =
        appSettingsController.settings.desktopSessionRailCollapsed;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Column(
            children: [
              if (!zenMode)
                _buildDesktopSessionTopBar(
                  theme: theme,
                  callModeUnavailableMessage: callModeUnavailableMessage,
                  showInlineInformation: showDesktopRail,
                ),
              _buildSessionConversationArea(
                approvalCardMaxHeight,
                _desktopComposerMaxWidth,
                zenMode: zenMode,
              ),
              if (!zenMode && !_creatingSession)
                SessionBackgroundTasks(
                  controller: _sessionActivity,
                  desktop: true,
                  maxWidth: _desktopComposerMaxWidth,
                ),
              if (_callModeEnabled) _buildCallBar(_desktopComposerMaxWidth),
              RepaintBoundary(
                key: const ValueKey('session-composer-boundary'),
                child: KeyedSubtree(
                  key: const ValueKey('session-composer'),
                  child: _buildMessageComposer(
                    canCancelReply: canCancelReply,
                    hasActiveTurn: hasActiveTurn,
                    isSessionBusy: isSessionBusy,
                    isWaitingForBridgeReply: isWaitingForBridgeReply,
                    showVoiceInputUnavailableTooltip:
                        showVoiceInputUnavailableTooltip,
                    systemSpeechUnavailableMessage:
                        systemSpeechUnavailableMessage,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!zenMode && showDesktopRail && _resourcePanelOpen)
          _buildResourceRail()
        else if (!zenMode && showDesktopRail && !desktopRailCollapsed)
          _buildDesktopRailShell(brightness),
      ],
    );
  }

  Widget _buildSessionConversationArea(
      double approvalMaxHeight, double activityWidth,
      {required bool zenMode}) {
    return Expanded(
      key: const ValueKey('session-conversation-area'),
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            ConstrainedBox(
              constraints:
                  BoxConstraints(maxHeight: constraints.maxHeight * .5),
              child: SingleChildScrollView(
                primary: false,
                child: Column(
                  children: [
                    if (!zenMode && !_creatingSession)
                      SessionGoalCard(
                        controller: _sessionActivity,
                        maxWidth: activityWidth,
                        showUnavailable: _session.agentId == 'codex',
                        runGoalCommand:
                            _canRunGoalCommand ? _runGoalCommand : null,
                      ),
                    if (!zenMode && !_creatingSession)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Center(
                          child: ConstrainedBox(
                            constraints:
                                BoxConstraints(maxWidth: activityWidth),
                            child: ProjectRuntimeStatusStrip(
                              key: const Key('session-project-runtime-status'),
                              client: _client,
                              projectId: _session.projectId,
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              openProject: (id) => ProjectRuntimeScreen.open(
                                  context, _client, id),
                            ),
                          ),
                        ),
                      ),
                    _buildLiveTopBanners(),
                  ],
                ),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => Column(
                  children: [
                    Expanded(
                        child:
                            RepaintBoundary(child: _buildConversationPane())),
                    if (_pendingApproval != null)
                      _buildFittedComposerApprovalCard(
                        approvalMaxHeight,
                        constraints.maxHeight,
                      )
                    else if (!zenMode)
                      _buildLiveExecutionStatus(
                        maxWidth: activityWidth,
                        availableHeight: constraints.maxHeight,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFittedComposerApprovalCard(double maxHeight, double available) {
    const verticalChrome = AppSpacing.stack + 2 * AppSpacing.tileY + 2;
    final availableInside = available - verticalChrome;
    if (availableInside >= kMinInteractiveDimension) {
      return _buildComposerApprovalCard(math.min(maxHeight, availableInside));
    }
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: available),
      child: SingleChildScrollView(
          primary: false, child: _buildComposerApprovalCard(maxHeight)),
    );
  }

  Widget _buildDesktopRailShell(
    Brightness brightness, {
    VoidCallback? dismiss,
  }) {
    return Container(
      key: const Key('session-information-rail'),
      width: _desktopRailWidth,
      decoration: BoxDecoration(
        color: AppColors.boardFor(brightness),
        border: Border(
          left: BorderSide(color: AppColors.outlineFor(brightness)),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 20, right: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      agentText(context, '会话信息', 'Session information'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    key: const Key('session-rail-collapse-button'),
                    tooltip: context.l10n.collapseSessionDetails,
                    style: _headerIconButtonStyle(),
                    onPressed: dismiss ?? _toggleDesktopSessionRailCollapsed,
                    icon: const _SessionInformationIcon(close: true),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: dismiss == null
                  ? _buildInformationPanel()
                  : ValueListenableBuilder<int>(
                      valueListenable: _informationRevision,
                      builder: (_, __, ___) =>
                          _buildInformationPanel(dismiss: dismiss),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInformationPanel({VoidCallback? dismiss}) {
    final project = _client.peekProject(_session.projectId);
    final legacy = _gitStatus;
    final repositories = _information?.repositories ??
        (_information == null && !_informationFailed && legacy != null
            ? [
                SessionRepository(
                  name: project?.name ?? '.',
                  path: '.',
                  status: legacy,
                ),
              ]
            : null);
    return SessionInformationPanel(
      latestTask: _creatingSession
          ? null
          : WorkspaceAgentPanel(
              client: _client,
              projectId: _session.projectId,
              sessionId: _session.id,
              revision: _session.updatedAt,
              latestTaskOnly: true,
            ),
      files: _sessionMarkdownPaths,
      pluginSections: _information?.overviewSections ?? const [],
      repositories: repositories,
      loading: _informationLoading,
      failed: _informationFailed,
      onRetry: _loadSessionInformation,
      onOpenFile: (path) {
        dismiss?.call();
        unawaited(_openSessionDocument(path));
      },
      onSecondaryTapFile: _showSessionFileLinkMenu,
      onOpenFiles: () {
        dismiss?.call();
        unawaited(_showSessionDocuments());
      },
      onOpenPluginFiles: (section) {
        final title = omniPluginOverviewTitle(
          context,
          section.pluginId,
          section.title,
          section.defaultTitle,
        );
        dismiss?.call();
        unawaited(_showSessionDocuments(files: section.files, title: title));
      },
    );
  }

  Future<void> _showDesktopInformation() async {
    unawaited(_loadSessionInformation());
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return Align(
          alignment: Alignment.centerRight,
          child: SizedBox(
            height: double.infinity,
            child: _buildDesktopRailShell(
              Theme.of(dialogContext).brightness,
              dismiss: () => Navigator.of(dialogContext).pop(),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showSessionInformation() async {
    unawaited(_loadSessionInformation());
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => Scaffold(
          appBar: AppBar(
            title: Text(agentText(routeContext, '会话信息', 'Session information')),
          ),
          body: SafeArea(
            child: ValueListenableBuilder<int>(
              valueListenable: _informationRevision,
              builder: (_, __, ___) => _buildInformationPanel(
                dismiss: () => Navigator.of(routeContext).pop(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showSessionDocuments(
      {List<String>? files, String? title}) async {
    final sessionId = _session.id;
    final paths = files ?? _sessionChangedPaths;
    final path = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(title ?? agentText(dialogContext, '会话文件', 'Session files')),
        children: [
          for (final path in paths)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SessionDocumentLink(
                path: path,
                onTap: () => Navigator.of(dialogContext).pop(path),
                onSecondaryTap: (position) =>
                    _showSessionFileLinkMenu(path, position),
              ),
            ),
        ],
      ),
    );
    if (mounted && sessionId == _session.id && path != null) {
      await _openSessionDocument(path);
    }
  }

  Future<void> _openSessionDocument(String path) async {
    final projectId = _session.projectId;
    final sessionId = _session.id;
    var root = _client.peekProject(projectId)?.rootPath;
    if (root == null) {
      try {
        root = (await _client.getProject(projectId)).rootPath;
      } catch (_) {
        // A relative path can still be resolved by the session's Bridge endpoint.
      }
    }
    if (!mounted ||
        sessionId != _session.id ||
        projectId != _session.projectId) {
      return;
    }
    await _showFilePreview(
      _sessionFilePath(path, root),
      followLink: false,
      initialFragment: '',
    );
  }

  Future<void> _forkOccupiedSession() async {
    if (_forkingSession) return;
    final source = _session.id;
    setState(() => _forkingSession = true);
    try {
      if (_controller.text.isNotEmpty || _controller.attachments.isNotEmpty) {
        await _saveComposerDraft(force: true);
      }
      if (!mounted || _session.id != source) return;
      final session = await _client.forkCodexSession(source);
      if (mounted && _session.id == source) _openRecentSession(session);
    } catch (error) {
      if (mounted && _session.id == source) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.sessionForkFailed('$error'))),
        );
      }
    } finally {
      if (mounted && _session.id == source) {
        setState(() => _forkingSession = false);
      }
    }
  }

  DomainTurn? _activeTurnForExecutionStatus(DomainSessionState? domain) {
    final activeTurnId = domain?.session.activeTurnId;
    if (activeTurnId == null || _pendingApproval != null) return null;
    final turn =
        domain?.turns.where((turn) => turn.id == activeTurnId).firstOrNull;
    if (turn == null ||
        (turn.status != DomainTurnStatus.accepted &&
            turn.status != DomainTurnStatus.running) ||
        turn.execution?.phase == ExecutionPhase.awaitingApproval) {
      return null;
    }
    final hasPendingQuestion = turn.segments.any(
      (segment) => segment.activities.any(
        (activity) =>
            activity.kind == DomainActivityKind.question &&
            activity.state == DomainEntityState.pending &&
            activity.payload['answer_pending'] == null,
      ),
    );
    return hasPendingQuestion ? null : turn;
  }

  Widget _buildLiveExecutionStatus({
    required double maxWidth,
    required double availableHeight,
  }) =>
      ValueListenableBuilder<int>(
        valueListenable: _conversationRevision,
        builder: (context, _, child) {
          final controller = _domainController;
          final domain = controller?.state;
          final turn = _activeTurnForExecutionStatus(domain);
          if (controller == null || turn == null)
            return const SizedBox.shrink();
          final health = ExecutionHealth.forTurn(turn);
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.block),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: maxWidth,
                  maxHeight:
                      math.max(0, availableHeight - kMinInteractiveDimension),
                ),
                child: SingleChildScrollView(
                  primary: false,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: SizedBox(
                      width: 358,
                      child: SessionExecutionStatusCard(
                        key: ValueKey((controller, turn.id)),
                        health: health,
                        showOnDemand: _requestedExecutionDetails ==
                            (
                              turnId: turn.id,
                              progressAt: health.lastProgressAt
                            ),
                        onDismiss: () {
                          if (_requestedExecutionDetails != null) {
                            setState(() => _requestedExecutionDetails = null);
                          }
                        },
                        onCheck: () => controller.checkExecution(turn.id),
                        onStopAndContinue: domain
                                    ?.supportsDurableCancellation ==
                                true
                            ? null
                            : () async {
                                if (_cancellingReply) return;
                                final content =
                                    context.l10n.executionContinueMessage;
                                setState(() => _cancellingReply = true);
                                try {
                                  await controller.stopAndContinue(
                                      turn.id, content);
                                } finally {
                                  if (mounted) {
                                    setState(() => _cancellingReply = false);
                                  }
                                }
                              },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );

  Widget _buildLiveTopBanners() => ValueListenableBuilder<int>(
        valueListenable: _conversationRevision,
        builder: (context, _, child) {
          if (_session.status == SessionStatus.failed &&
              !_messages.any((message) => message.failedTurnId != null)) {
            return _buildErrorBanner(
              _resolveSessionErrorText(context.l10n),
              dismissable: false,
            );
          }
          return _shouldShowErrorBanner
              ? _buildErrorBanner(_speechError!.trim())
              : const SizedBox.shrink();
        },
      );

  Widget _buildConversationPane() => ValueListenableBuilder<int>(
      valueListenable: _conversationRevision,
      builder: (context, _, child) {
        if (_sessionCreationError case final error?) {
          return Center(
            child: Padding(
              padding: AppSpacing.blockPadding,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(context.l10n.createSessionFailed(error),
                      textAlign: TextAlign.center),
                  TextButton(
                    onPressed: () {
                      if (_sessionCreationError != null) {
                        unawaited(_createSessionAndHydrate());
                      }
                    },
                    child: Text(context.l10n.retry),
                  ),
                ],
              ),
            ),
          );
        }
        final turns = _turns;
        _pruneViewportAnchorKeys(turns);
        return _SessionConversationPane(
          creatingSession: _creatingSession,
          loadingMessages: _loadingMessages,
          turns: turns,
          showHistoryLoader: _expandingHistory,
          showScrollToBottomAction: _showScrollToBottomAction,
          scrollController: _scrollController,
          desktopSidebarBreakpoint: AppResponsiveLayout.desktopBreakpoint,
          desktopContentMaxWidth: _desktopContentMaxWidth,
          onScrollNotification: _handleScrollNotification,
          onScrollToBottom: _handleScrollToBottomPressed,
          historyLoaderBuilder: _buildHistoryLoader,
          turnBuilder: _buildTurn,
          turnKeyBuilder: _turnKeyFor,
        );
      });

  GlobalKey _turnKeyFor(_ConversationTurn turn) {
    return _turnKeys.putIfAbsent(
      turn.id,
      () => GlobalKey(debugLabel: 'session-turn-${turn.id}'),
    );
  }

  GlobalKey _messageAnchorKeyFor(String turnId, ChatMessage message) {
    // Imported history may reuse provider message IDs in different turns.
    // A shared GlobalKey would move the render subtree out of the other turn,
    // leaving its cached sliver layout blank until the next scroll.
    return _messageAnchorKeys.putIfAbsent(
      (turnId, message.id),
      () => GlobalKey(debugLabel: 'session-message-$turnId-${message.id}'),
    );
  }

  void _pruneViewportAnchorKeys(List<_ConversationTurn> turns) {
    final visibleTurnIds = turns.map((turn) => turn.id).toSet();
    _turnKeys.removeWhere((id, _) => !visibleTurnIds.contains(id));
    final visibleMessageIds = <(String, String)>{
      for (final turn in turns) ...[
        if (turn.userMessage != null) (turn.id, turn.userMessage!.id),
        for (final entry in turn.entries)
          if (entry.assistantMessage case final message?) (turn.id, message.id),
      ],
    };
    _messageAnchorKeys.removeWhere(
      (id, _) => !visibleMessageIds.contains(id),
    );
  }

  Widget _buildMessageComposer({
    required bool canCancelReply,
    required bool hasActiveTurn,
    required bool isSessionBusy,
    required bool isWaitingForBridgeReply,
    required bool showVoiceInputUnavailableTooltip,
    required String? systemSpeechUnavailableMessage,
  }) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final deepSurface = AppColors.panelDeepFor(brightness);
    final outlineStrong = AppColors.outlineStrongFor(brightness);
    final bottomPadding =
        _isMobilePlatform ? AppSpacing.compact : AppSpacing.block;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        AppSpacing.block,
        AppSpacing.stack,
        AppSpacing.block,
        bottomPadding,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: _isMobilePlatform
                ? _desktopContentMaxWidth
                : _desktopComposerMaxWidth,
          ),
          child: _buildIdleComposer(
            isSessionBusy: isSessionBusy,
            isWaitingForBridgeReply: isWaitingForBridgeReply,
            showVoiceInputUnavailableTooltip: showVoiceInputUnavailableTooltip,
            systemSpeechUnavailableMessage: systemSpeechUnavailableMessage,
            deepSurface: deepSurface,
            outlineStrong: outlineStrong,
            canCancelReply: canCancelReply,
            hasActiveTurn: hasActiveTurn,
          ),
        ),
      ),
    );
  }

  Widget _buildComposerApprovalCard(double approvalCardMaxHeight) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.block,
        AppSpacing.stack,
        AppSpacing.block,
        0,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: _isMobilePlatform
                ? _desktopContentMaxWidth
                : _desktopComposerMaxWidth,
          ),
          child: _buildPendingApprovalCard(
            approvalCardMaxHeight,
            margin: EdgeInsets.zero,
          ),
        ),
      ),
    );
  }

  Widget _buildTerminalComposerHeader() {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final border = AppColors.warningBorderFor(brightness);
    final accent = AppColors.warningTextFor(brightness);
    final l10n = context.l10n;
    final status = Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: border.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
          ),
          child: Icon(Icons.terminal_rounded, size: 18, color: accent),
        ),
        const SizedBox(width: AppSpacing.fieldGap),
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.sessionTerminalBusy,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.textStack),
                Text(
                  l10n.sessionTerminalBusyDetail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textSoftFor(brightness),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
    final fork = _domainController?.state?.supportsCodexFork == true
        ? OutlinedButton.icon(
            key: const Key('session-terminal-fork'),
            onPressed: _forkingSession ? null : _forkOccupiedSession,
            style: OutlinedButton.styleFrom(
              foregroundColor: accent,
              side: BorderSide(color: border),
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.tileX),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
              ),
            ),
            icon: _forkingSession
                ? SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: accent,
                    ),
                  )
                : const Icon(Icons.call_split_rounded, size: 16),
            label: Text(l10n.sessionFork),
          )
        : null;

    return Container(
      key: const Key('session-terminal-composer-header'),
      padding: AppSpacing.tilePadding,
      decoration: BoxDecoration(
        color: AppColors.warningSurfaceFor(brightness),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppSpacing.radiusPanel - AppSpacing.hairline),
        ),
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: fork == null
          ? status
          : LayoutBuilder(builder: (context, constraints) {
              final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
              if (constraints.maxWidth < 280 || largeText) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    status,
                    const SizedBox(height: AppSpacing.micro),
                    Align(
                        alignment: AlignmentDirectional.centerEnd, child: fork),
                  ],
                );
              }
              return Row(children: [
                Expanded(child: status),
                const SizedBox(width: AppSpacing.stack),
                fork,
              ]);
            }),
    );
  }

  Widget _buildIdleComposer({
    required bool isSessionBusy,
    required bool isWaitingForBridgeReply,
    required bool showVoiceInputUnavailableTooltip,
    required String? systemSpeechUnavailableMessage,
    required Color deepSurface,
    required Color outlineStrong,
    required bool canCancelReply,
    required bool hasActiveTurn,
  }) {
    final brightness = Theme.of(context).brightness;
    final isDesktopPlatform = !_isMobilePlatform;
    final voiceButtonDisabled = isSessionBusy ||
        _voiceInputStarting ||
        (_shouldUseSystemSpeechForInput() &&
            _systemAsrUnavailable &&
            !_isListening);
    final voiceLabel =
        _isListening ? context.l10n.stopVoice : context.l10n.voiceInput;
    final inputBorderColor =
        _isListening ? AppColors.primaryFor(brightness) : outlineStrong;
    final activeVoiceIconColor = brightness == Brightness.dark
        ? AppColors.onPrimaryFor(brightness)
        : AppColors.textFor(brightness);
    final holdToTalkDisabled =
        isSessionBusy || (_voiceInputStarting && !_voiceHoldActive);
    const collapsedComposerHeight = 48.0;
    final hasSendableDraft = _controller.text.trim().isNotEmpty ||
        _controller.attachments.isNotEmpty;
    final domain = _domainController?.state;
    final activeTurnId = domain?.session.activeTurnId;
    final canAddToCurrentTurn = _client.sessionOutbox != null &&
        domain?.supportsDurableSteering == true &&
        domain?.agUiCursor != null &&
        _pendingApproval == null &&
        activeTurnId != null &&
        domain!.turns.any((turn) =>
            turn.id == activeTurnId && turn.status == DomainTurnStatus.running);
    final showVoiceButton = !hasSendableDraft || _composerDraftFromVoice;
    final showExpandedComposer = _terminalBusy ||
        (!_voiceComposerMode &&
            (isDesktopPlatform ||
                _composerHasInteractiveFocus ||
                hasSendableDraft ||
                _controller.attachments.isNotEmpty ||
                _voiceInputStarting ||
                _isListening ||
                _voiceHoldActive));
    final holdStatusLabel = _voiceInputStarting && !_speechReady
        ? context.l10n.callModePreparingListening
        : _voiceHoldActive
            ? _voiceHoldLifted
                ? context.l10n.voiceHoldReleaseHint
                : context.l10n.voiceInputInProgress
            : null;
    final imagePickerNextFocusNode = hasActiveTurn
        ? _stopReplyFocusNode
        : hasSendableDraft
            ? _sendButtonFocusNode
            : _voiceInputButtonFocusNode;
    final voiceButton = _withUnavailableTooltip(
      message: showVoiceInputUnavailableTooltip
          ? systemSpeechUnavailableMessage
          : null,
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.tab): () {
            _messageInputFocusNode.requestFocus();
          },
        },
        child: KeyedSubtree(
          key: _holdToTalkButtonKey,
          child: _ComposerVoiceButton(
            key: const Key('session-voice-input-button'),
            focusNode: _voiceInputButtonFocusNode,
            label: voiceLabel,
            disabled: voiceButtonDisabled,
            isListening: _isListening,
            isStarting: _voiceInputStarting,
            animation: _callModeOrbAnimation,
            activeBackgroundColor: AppColors.primaryFor(brightness).withValues(
              alpha: brightness == Brightness.dark ? 1 : 0.82,
            ),
            activeIconColor: activeVoiceIconColor,
            idleIconColor: AppColors.textSoftFor(brightness),
            disabledIconColor: AppColors.mutedFor(brightness),
            focusColor: AppColors.primaryFor(brightness).withValues(
              alpha: brightness == Brightness.dark ? 0.16 : 0.22,
            ),
            onPressed: _toggleListening,
            onLongPressStart: (details) =>
                _startHoldToTalk(details.globalPosition),
            onLongPressMoveUpdate: (details) =>
                _updateHoldToTalk(details.globalPosition),
            onLongPressEnd: (details) =>
                _finishHoldToTalk(details.globalPosition),
            onLongPressCancel: () => _finishHoldToTalk(null, cancelled: true),
          ),
        ),
      ),
    );
    final voiceModeButton = _withUnavailableTooltip(
      message: showVoiceInputUnavailableTooltip
          ? systemSpeechUnavailableMessage
          : null,
      child: IconButton(
        key: const Key('session-voice-mode-toggle'),
        tooltip: _voiceComposerMode ? context.l10n.keyboardInput : voiceLabel,
        onPressed: isSessionBusy ? null : _toggleVoiceComposerMode,
        style: IconButton.styleFrom(
          backgroundColor: deepSurface,
          foregroundColor: AppColors.textSoftFor(brightness),
          disabledForegroundColor: AppColors.mutedFor(brightness),
          side: BorderSide(color: outlineStrong),
          minimumSize: const Size(44, collapsedComposerHeight),
          fixedSize: const Size(44, collapsedComposerHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
          ),
        ),
        icon: Icon(
          _voiceComposerMode ? Icons.keyboard_alt_outlined : Icons.graphic_eq,
          size: 20,
        ),
      ),
    );
    final actionButtons = <Widget>[
      if (hasActiveTurn && !_terminalBusy) ...[
        FocusTraversalOrder(
          order: const NumericFocusOrder(1),
          child: _buildComposerActionIconButton(
            focusNode: _stopReplyFocusNode,
            buttonKey: const Key('session-stop-reply-button'),
            tooltip: context.l10n.stopReply,
            onPressed: canCancelReply ? _cancelReply : null,
            style: TextButton.styleFrom(
              backgroundColor: AppColors.warningTextFor(brightness).withValues(
                alpha: brightness == Brightness.dark ? 0.2 : 0.12,
              ),
              foregroundColor: AppColors.warningTextFor(brightness),
              disabledForegroundColor: AppColors.mutedFor(brightness),
              minimumSize: const Size.square(32),
              fixedSize: const Size.square(32),
              padding: EdgeInsets.zero,
              shape: const CircleBorder(),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: _cancellingReply || _nativeStopPending
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.stop_rounded, size: 20),
            nextFocusNode: _imagePickerFocusNode,
          ),
        ),
        const SizedBox(width: AppSpacing.micro),
      ],
      FocusTraversalOrder(
        order: NumericFocusOrder(hasActiveTurn ? 2 : 1),
        child: _buildComposerActionIconButton(
          focusNode: _imagePickerFocusNode,
          buttonKey: const Key('session-image-picker-button'),
          tooltip: context.l10n.imageAttachment,
          onPressed:
              isSessionBusy || _pickingAttachments ? null : _pickAttachments,
          style: MessageComposer.actionStyle(context),
          icon: _pickingAttachments
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.attach_file_rounded, size: 20),
          nextFocusNode: imagePickerNextFocusNode,
        ),
      ),
      if (showVoiceButton) ...[
        const SizedBox(width: AppSpacing.micro),
        if (!_callModeEnabled) voiceButton,
      ],
      if (hasSendableDraft && canAddToCurrentTurn)
        IconButton(
          key: const ValueKey('session-steer-button'),
          tooltip: context.l10n.sendToCurrentTurn,
          style: MessageComposer.actionStyle(context),
          icon: const Icon(Icons.subdirectory_arrow_right_rounded, size: 20),
          onPressed: isSessionBusy
              ? null
              : () => unawaited(_sendTextMessage(steerTurnId: activeTurnId)),
        ),
      if (hasSendableDraft)
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 2),
          child: FocusTraversalOrder(
            order: NumericFocusOrder(hasActiveTurn ? 4 : 3),
            child: _buildComposerActionIconButton(
              focusNode: _sendButtonFocusNode,
              buttonKey: const Key('session-send-button'),
              tooltip: context.l10n.send,
              onPressed:
                  isSessionBusy || _creatingSession ? null : _sendTextMessage,
              style: MessageComposer.actionStyle(context, primary: true),
              icon: const Icon(
                Icons.send_rounded,
                size: 20,
              ),
              nextFocusNode: _messageInputFocusNode,
            ),
          ),
        ),
    ];
    final showSessionSettings = !_voiceComposerMode &&
        (isDesktopPlatform || _composerHasInteractiveFocus);
    final sessionSettingButtons = showSessionSettings
        ? <Widget>[
            _buildComposerSettingsButton(),
            ApprovalModeSelector(
              key: const Key('session-approval-mode-button'),
              value: _session.approvalMode,
              keyPrefix: 'session-approval-mode',
              enabled: !_creatingSession,
              saving: _savingApprovalMode,
              onChanged: (mode) => unawaited(_applyApprovalMode(mode)),
            ),
          ]
        : const <Widget>[];
    final textComposerSurface = OverlayPortal(
      controller: _composerSuggestionsOverlayController,
      overlayChildBuilder: (context) => _buildComposerSuggestionsOverlay(
        deepSurface,
        outlineStrong,
      ),
      child: MessageComposer(
        key: const Key('session-text-composer-surface'),
        inputKey: const Key('session-message-input'),
        controller: _controller,
        focusNode: _messageInputFocusNode,
        enabled: !isSessionBusy,
        expanded: showExpandedComposer,
        header: _terminalBusy ? _buildTerminalComposerHeader() : null,
        keyboardType: _isMobilePlatform ? TextInputType.multiline : null,
        textInputAction: _isMobilePlatform ? TextInputAction.newline : null,
        hintText: _terminalBusy
            ? ''
            : _isListening
                ? context.l10n.voiceInputInProgress
                : context.l10n.messageInputHint,
        surfaceColor: deepSurface,
        borderColor: _terminalBusy
            ? AppColors.warningBorderFor(brightness)
            : inputBorderColor,
        settings: sessionSettingButtons,
        actions: actionButtons,
        onPaste: _terminalBusy ? null : () => unawaited(_handlePasteShortcut()),
        inputWrapper: (input) => KeyedSubtree(
          key: _composerTextFieldKey,
          child: Focus(onKeyEvent: _handleMessageInputKeyEvent, child: input),
        ),
      ),
    );
    final composerContent = _voiceComposerMode && !_terminalBusy
        ? _buildHoldToTalkControl(
            disabled: holdToTalkDisabled,
            deepSurface: deepSurface,
            outlineStrong: outlineStrong,
          )
        : textComposerSurface;

    return Column(
      key: const Key('session-message-composer'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_controller.attachments.isNotEmpty) _buildDraftAttachmentPreviews(),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (showExpandedComposer)
              const SizedBox.shrink()
            else if (!_callModeEnabled)
              voiceModeButton,
            SizedBox(width: showExpandedComposer ? 0 : AppSpacing.compact),
            Expanded(child: composerContent),
          ],
        ),
        if (!_voiceComposerMode && _voiceHoldActive && _voiceHoldLifted) ...[
          const SizedBox(height: AppSpacing.compact),
          Row(
            children: [
              Expanded(
                child: _VoiceReleaseTarget(
                  key: const Key('session-voice-release-insert'),
                  label: context.l10n.voiceHoldReleaseToText,
                  icon: Icons.edit_note_rounded,
                  selected:
                      _voiceHoldReleaseAction() == _VoiceHoldAction.insert,
                  selectedColor: AppColors.primaryFor(brightness),
                  backgroundColor: deepSurface,
                  borderColor: outlineStrong,
                ),
              ),
              const SizedBox(width: AppSpacing.compact),
              Expanded(
                child: _VoiceReleaseTarget(
                  key: const Key('session-voice-release-cancel'),
                  label: context.l10n.voiceHoldReleaseCancel,
                  icon: Icons.close_rounded,
                  selected:
                      _voiceHoldReleaseAction() == _VoiceHoldAction.cancel,
                  selectedColor: AppColors.errorTextFor(brightness),
                  backgroundColor: deepSurface,
                  borderColor: outlineStrong,
                ),
              ),
            ],
          ),
        ],
        if (!_voiceComposerMode && _voiceHoldActive && !_voiceHoldLifted) ...[
          const SizedBox(height: AppSpacing.micro),
          Text(
            holdStatusLabel ?? context.l10n.voiceHoldSlideUpHint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.mutedSoftFor(brightness),
                ),
          ),
          const SizedBox(height: AppSpacing.micro),
          Text(
            context.l10n.voiceHoldSlideUpHint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.mutedSoftFor(brightness),
                ),
          ),
        ] else if (!_voiceComposerMode &&
            _voiceHoldActive &&
            _voiceHoldLifted) ...[
          const SizedBox(height: AppSpacing.micro),
          Text(
            holdStatusLabel ?? context.l10n.voiceHoldReleaseHint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.mutedSoftFor(brightness),
                ),
          ),
        ],
      ],
    );
  }

  Widget _buildComposerSettingsButton() {
    ComposerSettingsSection<_ComposerSettingsPanelSection> section(
            _ComposerSettingsPanelSection value, String label, String key) =>
        ComposerSettingsSection(
            value: value,
            label: label,
            key: Key(key),
            contentBuilder: (_) => _buildComposerSettingsSectionContent(value));
    return ComposerSettingsDropdown<_ComposerSettingsPanelSection>(
        key: const Key('session-composer-settings-button'),
        enabled: !_creatingSession && !_savingApprovalMode,
        controller: _composerSettingsOverlayController,
        label: _composerSettingsSummaryLabel(),
        selectedSection: _composerSettingsPanelSection,
        onSectionChanged: (value) =>
            setState(() => _composerSettingsPanelSection = value),
        sections: [
          section(
              _ComposerSettingsPanelSection.agent,
              agentText(context, 'Agent', 'Agent'),
              'session-agent-settings-button'),
          if (_session.agentId == 'codex' && _unmergedProfiles.isNotEmpty)
            section(_ComposerSettingsPanelSection.profile, 'Profile',
                'session-profile-settings-button'),
          if (_providers.isNotEmpty)
            section(
                _ComposerSettingsPanelSection.provider,
                context.l10n.providerSessionLabel,
                'session-provider-settings-button'),
          section(_ComposerSettingsPanelSection.model,
              context.l10n.modelSessionLabel, 'session-model-button'),
          section(
              _ComposerSettingsPanelSection.reasoning,
              context.l10n.reasoningEffortSessionLabel,
              'session-reasoning-effort-button'),
        ]);
  }

  Widget _buildComposerSettingsSectionContent(
      _ComposerSettingsPanelSection section) {
    final l10n = context.l10n;
    final children = switch (section) {
      _ComposerSettingsPanelSection.agent => <Widget>[
          SessionAgentOptions(
            key: const Key('session-agent-options'),
            client: _client,
            currentAgentId: _session.agentId,
            onAgentSelected: _startSessionWithAgent,
          ),
        ],
      _ComposerSettingsPanelSection.profile => <Widget>[
          ..._unmergedProfiles.map(
            (profile) => _buildComposerOptionTile(
              key: Key('session-profile-option-${profile.id}'),
              label: profile.name,
              selected: _session.profileId == profile.id ||
                  (_session.profileId == null && profile.id == 'default'),
              onTap: () => _applyProfile(profile),
            ),
          ),
        ],
      _ComposerSettingsPanelSection.provider => <Widget>[
          ..._providers.map(
            (provider) => _buildComposerOptionTile(
              key: Key('session-provider-option-${provider.id}'),
              label: provider.name,
              selected: _effectiveProvider?.id == provider.id,
              onTap: () => _applyProviderOverride(provider.id),
            ),
          ),
        ],
      _ComposerSettingsPanelSection.reasoning => <Widget>[
          _buildComposerOptionTile(
            key: const Key('session-reasoning-option-default'),
            label: l10n.reasoningEffortDefault,
            selected: _overrideReasoningEffort == null,
            onTap: () =>
                _applyReasoningOverride(_defaultReasoningEffortMenuValue),
          ),
          ...selectableReasoningEfforts.map(
            (effort) => _buildComposerOptionTile(
              key: Key('session-reasoning-option-${effort.name}'),
              label: _reasoningEffortLabel(effort),
              selected: _overrideReasoningEffort == effort,
              onTap: () => _applyReasoningOverride(effort),
            ),
          ),
        ],
      _ComposerSettingsPanelSection.model => const <Widget>[],
    };
    return section == _ComposerSettingsPanelSection.model
        ? ModelSelectionPanel(
            client: _client,
            provider: _effectiveProvider,
            models: _modelOptionsForCurrentProvider,
            selectedModel: _effectiveModel,
            customController: _modelCustomController,
            customHint: l10n.customModel,
            defaultLabel: l10n.modelDefault,
            keyPrefix: 'session-model',
            onSelected: (model) =>
                _applyModelOverride(model ?? _defaultModelMenuValue))
        : _buildComposerOptionsPanel(children: children);
  }

  Future<void> _pickAttachments() async {
    setState(() {
      _speechError = null;
      _pickingAttachments = true;
    });
    try {
      final attachments = widget.pickImages != null
          ? (await widget.pickImages!()).map(ComposerAttachment.local).toList()
          : await pickComposerAttachments(context.l10n.files);
      if (!mounted || attachments.isEmpty) {
        return;
      }
      _addPendingAttachments(attachments);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _speechError = context.l10n.sendFailed('$error');
      });
    } finally {
      if (mounted) {
        setState(() {
          _pickingAttachments = false;
        });
      }
    }
  }

  void _addPendingAttachments(List<ComposerAttachment> attachments) {
    if (_terminalBusy) return;
    for (final attachment in attachments) {
      _controller.addAttachment(attachment);
    }
  }

  Widget _buildDraftAttachmentPreviews() {
    final brightness = Theme.of(context).brightness;
    final draftAttachments = _controller.attachments;
    return SizedBox(
      height: 100,
      child: ListView.separated(
        key: const ValueKey('session-pending-image-strip'),
        padding: const EdgeInsets.only(bottom: AppSpacing.compact),
        scrollDirection: Axis.horizontal,
        itemCount: draftAttachments.length,
        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.compact),
        itemBuilder: (context, index) {
          final attachment = draftAttachments[index];
          final local = attachment.local;
          final image = local?.isImage == true
              ? (local?.persistedBytes != null
                  ? MemoryImage(local!.persistedBytes!)
                  : kIsWeb
                      ? NetworkImage(local!.path) as ImageProvider
                      : FileImage(File(local!.path)))
              : null;
          final uploaded = attachment.uploaded;
          final remoteImage = local == null && uploaded?.kind == 'image'
              ? MessageImageReference.tryParse(uploaded!.url)
              : null;
          return Material(
            key: ValueKey('session-pending-image-$index'),
            color: AppColors.panelFor(brightness),
            borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => unawaited(_openDraftAttachment(attachment)),
              child: SizedBox(
                width: 136,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (image != null)
                      Image(
                        image: image,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Center(
                            child: Icon(Icons.broken_image_outlined)),
                      )
                    else if (remoteImage != null)
                      _buildUserImageCard(
                        remoteImage,
                        messageId: 'draft-${attachment.id}',
                        imageReferences: [remoteImage],
                        imageIndex: 0,
                        textColor: AppColors.textFor(brightness),
                        uploadClaim: attachment.uploadClaim,
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 6, 10, 22),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(attachment.fileName,
                              maxLines: 2, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    PositionedDirectional(
                      start: 6,
                      bottom: 6,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.surfaceFor(brightness),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          child: Text(attachment.label),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openDraftAttachment(DraftAttachment attachment) async {
    final local = attachment.local;
    if (local == null) {
      if (attachment.uploaded case final uploaded?) {
        await _openUploadedAttachment(uploaded, claim: attachment.uploadClaim);
      }
      return;
    }
    if (local.isImage) {
      final bytes = await local.file.readAsBytes();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          child: InteractiveViewer(child: Image.memory(bytes)),
        ),
      );
    } else if (!kIsWeb) {
      var path = local.path;
      if (local.persistedBytes case final bytes?) {
        final directory = await (await getTemporaryDirectory())
            .createTemp('omni-draft-preview-');
        final name = ComposerAttachment.fileNameForPath(local.fileName);
        final file = File(
            '${directory.path}/${name.isEmpty || name == '.' || name == '..' ? 'attachment' : name}');
        await file.writeAsBytes(bytes, flush: true);
        path = file.path;
      }
      await launchUrl(Uri.file(path), mode: LaunchMode.externalApplication);
    } else {
      await launchUrl(Uri.parse(local.path));
    }
  }

  Future<void> _showDraftAttachmentMenu(
      BuildContext anchor, DraftAttachment attachment) async {
    final remove = await _showAttachmentReferenceMenu(anchor,
        previewLabel: attachment.local?.isImage == true ||
                attachment.uploaded?.kind == 'image'
            ? context.l10n.previewImage
            : attachment.fileName);
    if (!mounted || _uploadingAttachments) return;
    if (remove == true) {
      _controller.removeAttachment(attachment);
    } else if (remove == false) {
      await _openDraftAttachment(attachment);
    }
  }

  Future<bool?> _showAttachmentReferenceMenu(BuildContext anchor,
      {String? previewLabel}) async {
    final button = anchor.findRenderObject();
    final overlay = Overlay.of(context).context.findRenderObject();
    if (button is! RenderBox || overlay is! RenderBox) return null;
    final topLeft = button.localToGlobal(Offset.zero, ancestor: overlay);
    return showMenu<bool>(
      context: context,
      position: RelativeRect.fromSize(topLeft & button.size, overlay.size),
      items: [
        if (previewLabel != null)
          PopupMenuItem(value: false, child: Text(previewLabel)),
        PopupMenuItem(
          value: true,
          child: Text(context.l10n.sessionRemoveAttachment),
        ),
      ],
    );
  }

  void _toggleVoiceComposerMode() {
    if (_voiceHoldActive) {
      unawaited(_finishHoldToTalk(null, cancelled: true));
    }
    final enablingVoiceMode = !_voiceComposerMode;
    setState(() {
      _voiceComposerMode = enablingVoiceMode;
      _voiceHoldActive = false;
      _voiceHoldLifted = false;
      _voiceHoldGlobalPosition = null;
    });
    _syncComposerSuggestionsOverlayAfterFrame();
    if (enablingVoiceMode && widget.enableSpeechServices && !_speechReady) {
      unawaited(_ensureSpeechInitialized());
    }
    unawaited(_persistVoiceComposerMode(enablingVoiceMode));
  }

  Future<void> _persistVoiceComposerMode(bool enabled) async {
    try {
      await appSettingsController.save(
        appSettingsController.settings.copyWith(voiceComposerMode: enabled),
      );
    } catch (error) {
      debugPrint('[session] failed to persist voice composer mode: $error');
    }
  }

  Widget _buildHoldToTalkControl({
    required bool disabled,
    required Color deepSurface,
    required Color outlineStrong,
  }) {
    final brightness = Theme.of(context).brightness;
    final action = _voiceHoldReleaseAction();
    final isInsertTarget = _voiceHoldActive &&
        _voiceHoldLifted &&
        action == _VoiceHoldAction.insert;
    final isCancelTarget = _voiceHoldActive &&
        _voiceHoldLifted &&
        action == _VoiceHoldAction.cancel;
    final surfaceColor = _voiceHoldActive
        ? AppColors.primaryFor(brightness).withValues(
            alpha: brightness == Brightness.dark ? 0.22 : 0.14,
          )
        : deepSurface;
    final borderColor =
        _voiceHoldActive ? AppColors.primaryFor(brightness) : outlineStrong;
    final showHoldWarmup =
        _voiceHoldActive && _voiceInputStarting && !_speechReady;
    final label = showHoldWarmup
        ? context.l10n.callModePreparingListening
        : _voiceHoldActive
            ? _voiceHoldLifted
                ? context.l10n.voiceHoldReleaseHint
                : context.l10n.voiceHoldRecording
            : context.l10n.voiceHoldToTalk;

    return Column(
      key: const Key('session-voice-hold-composer'),
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_voiceHoldActive && _voiceHoldLifted) ...[
          Row(
            children: [
              Expanded(
                child: _VoiceReleaseTarget(
                  key: const Key('session-voice-release-insert'),
                  label: context.l10n.voiceHoldReleaseToText,
                  icon: Icons.edit_note_rounded,
                  selected: isInsertTarget,
                  selectedColor: AppColors.primaryFor(brightness),
                  backgroundColor: deepSurface,
                  borderColor: outlineStrong,
                ),
              ),
              const SizedBox(width: AppSpacing.compact),
              Expanded(
                child: _VoiceReleaseTarget(
                  key: const Key('session-voice-release-cancel'),
                  label: context.l10n.voiceHoldReleaseCancel,
                  icon: Icons.close_rounded,
                  selected: isCancelTarget,
                  selectedColor: AppColors.errorTextFor(brightness),
                  backgroundColor: deepSurface,
                  borderColor: outlineStrong,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.compact),
        ],
        if (_voiceHoldActive && !_voiceHoldLifted) ...[
          Text(
            context.l10n.voiceHoldSlideUpHint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.mutedSoftFor(brightness),
                ),
          ),
          const SizedBox(height: AppSpacing.micro),
        ],
        GestureDetector(
          key: _holdToTalkButtonKey,
          behavior: HitTestBehavior.opaque,
          onLongPressStart: disabled
              ? null
              : (details) => _startHoldToTalk(details.globalPosition),
          onLongPressMoveUpdate: disabled
              ? null
              : (details) => _updateHoldToTalk(details.globalPosition),
          onLongPressEnd: disabled
              ? null
              : (details) => _finishHoldToTalk(details.globalPosition),
          onLongPressCancel: disabled
              ? null
              : () => unawaited(_finishHoldToTalk(null, cancelled: true)),
          child: AnimatedContainer(
            key: const Key('session-hold-to-talk-button'),
            duration: const Duration(milliseconds: 120),
            height: 48,
            width: double.infinity,
            decoration: BoxDecoration(
              color:
                  disabled ? deepSurface.withValues(alpha: 0.62) : surfaceColor,
              borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (showHoldWarmup)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Icon(
                    _voiceHoldActive
                        ? Icons.graphic_eq_rounded
                        : Icons.mic_none_rounded,
                    size: 20,
                    color: disabled
                        ? AppColors.mutedFor(brightness)
                        : AppColors.textFor(brightness),
                  ),
                const SizedBox(width: AppSpacing.compact),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: disabled
                              ? AppColors.mutedFor(brightness)
                              : AppColors.textFor(brightness),
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCallBar(double maxWidth) {
    final l10n = context.l10n;
    final transcript = _recognizedSpeech.trim();
    final subtitle = transcript.isNotEmpty
        ? _callModeRejectedTranscriptLabel(l10n, transcript)
        : _callModeSpokenReplyText ?? '';
    final direct = _directVoiceCall;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.card),
          child: direct != null && direct.active
              ? ManagedConversationCallBar(
                  call: direct,
                  onEnd: () => unawaited(_endCallAndFocus()),
                )
              : SessionCallModeView(
                  statusText: _callModeMuted
                      ? l10n.callMuted
                      : _callModeStatusLine(l10n),
                  subtitle: subtitle,
                  subtitleMuted: _recognizedSpeechPendingSpeakerVerification ||
                      _recognizedSpeechRejectedSpeaker ||
                      _recognizedSpeechRejectedOther,
                  subtitlesVisible: _callModeSubtitlesVisible,
                  muted: _callModeMuted,
                  statusIsError: _speechError?.isNotEmpty == true,
                  muteTooltip: _callModeMuted ? l10n.callUnmute : l10n.callMute,
                  subtitleToggleTooltip: _callModeSubtitlesVisible
                      ? l10n.hideCallModeSubtitles
                      : l10n.showCallModeSubtitles,
                  closeTooltip: l10n.stopCallMode,
                  isStarting: _showVoiceInputStartingAsPrimary,
                  onMutePressed: () => unawaited(_toggleCallMute()),
                  onSubtitleTogglePressed: _toggleCallModeSubtitles,
                  onClosePressed: () => unawaited(_endCallAndFocus()),
                ),
        ),
      ),
    );
  }

  Future<void> _endCallAndFocus() async {
    await _disableCallMode();
    if (mounted) _messageInputFocusNode.requestFocus();
  }

  Future<void> _toggleCallMute() async {
    final mute = !_callModeMuted;
    if (mute) _callInputGeneration++;
    final call = _callGeneration;
    setState(() => _callModeMuted = mute);
    if (mute) {
      if (_usesBridgeRealtimeSpeechForCallMode()) {
        await _stopBridgeRealtimeAsr();
      } else {
        await _speechInputService.cancel();
        if (mounted && _callGeneration == call && _callModeMuted) {
          setState(() {
            _voiceInputStarting = false;
            _isListening = false;
            _clearRecognizedSpeechState();
          });
        }
      }
      return;
    }
    await _maybeResumeCallModeListening();
  }

  String _callModeStatusLine(AppLocalizations l10n) {
    if (_session.status == SessionStatus.failed) {
      final errorText = _resolveSessionErrorText(l10n);
      if (errorText != l10n.sessionFailedGeneric) {
        return errorText;
      }
    }
    if (_speechError != null && _speechError!.trim().isNotEmpty) {
      return _speechError!;
    }
    if (_showVoiceInputStartingAsPrimary) {
      return l10n.callModePreparingListeningLabel;
    }
    if (_session.status == SessionStatus.awaitingApproval) {
      return l10n.waitingApprovalProcessing;
    }
    if (_callModeSubmittingVoiceUtterance) {
      return l10n.callModeWorking;
    }
    if (_session.status == SessionStatus.running ||
        _session.status == SessionStatus.waiting) {
      return l10n.callModeWorking;
    }
    if (_callModeAwaitingPlaybackCompletion || _isSpeaking) {
      return l10n.callModeSpeaking;
    }
    if (_isListening || _streamingAsrActive) {
      return switch (_callModeSpeechHintState) {
        _CallModeSpeechHintState.speaking => l10n.callModeSpeechDetectedLabel,
        _CallModeSpeechHintState.waitingForPause =>
          l10n.callModeWaitingForPauseLabel,
        null => l10n.callModeListeningReadyLabel,
      };
    }
    return l10n.startCallMode;
  }

  String _callModeRejectedTranscriptLabel(
    AppLocalizations l10n,
    String transcript,
  ) {
    if (_recognizedSpeechRejectedSpeaker) {
      return l10n.callModeRejectedSpeakerTranscript(transcript);
    }
    if (_recognizedSpeechRejectedWakeWord) {
      return l10n.callModeRejectedWakeWordTranscript(transcript);
    }
    return transcript;
  }

  bool get _showVoiceInputStartingAsPrimary {
    if (!_voiceInputStarting) {
      return false;
    }
    return _session.status != SessionStatus.running &&
        !_callModeAwaitingPlaybackCompletion &&
        !_isSpeaking;
  }

  void _toggleCallModeSubtitles() {
    if (!mounted) {
      return;
    }
    setState(() {
      _callModeSubtitlesVisible = !_callModeSubtitlesVisible;
    });
  }

  Widget _withUnavailableTooltip({
    required String? message,
    required Widget child,
  }) {
    if (message == null || message.isEmpty) {
      return child;
    }

    return Tooltip(
      message: message,
      triggerMode: TooltipTriggerMode.tap,
      waitDuration: Duration.zero,
      showDuration: const Duration(seconds: 2),
      exitDuration: const Duration(milliseconds: 100),
      child: child,
    );
  }

  List<String> get _modelOptionsForCurrentProvider {
    final models = <String>{};
    final provider = _effectiveProvider;
    if (provider != null) {
      if (provider.model != null && provider.model!.isNotEmpty) {
        models.add(provider.model!);
      }
    } else {
      for (final p in _providers) {
        if (p.model != null && p.model!.isNotEmpty) {
          models.add(p.model!);
        }
      }
    }
    final model = _effectiveModel;
    if (model != null && model.isNotEmpty) models.add(model);
    return models.toList()..sort();
  }

  CodexProfileSummary? _profileById(String? id) =>
      _profiles.where((profile) => profile.id == id).firstOrNull;

  CodexProfileSummary? get _activeProfile =>
      _profileById(_session.profileId) ?? _profileById('default');

  static String _normalizeBaseUrl(String value) {
    var normalized = value.trim().toLowerCase();
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    if (normalized.endsWith('/v1')) {
      normalized = normalized.substring(0, normalized.length - 3);
    }
    return normalized;
  }

  ModelProviderConfig? _providerForBaseUrl(String? baseUrl) {
    if (baseUrl == null || baseUrl.trim().isEmpty) return null;
    final normalized = _normalizeBaseUrl(baseUrl);
    return _providers
        .where((provider) =>
            _normalizeBaseUrl(provider.baseUrl) == normalized)
        .firstOrNull;
  }

  bool _profileMergesIntoProvider(CodexProfileSummary profile) =>
      _providerForBaseUrl(profile.baseUrl) != null;

  List<CodexProfileSummary> get _unmergedProfiles => _profiles
      .where((profile) => !_profileMergesIntoProvider(profile))
      .toList(growable: false);

  ModelProviderConfig? get _effectiveProvider {
    final override = _overrideProviderId;
    if (override != null && !isAutoProviderId(override)) {
      final provider = _providers.where((p) => p.id == override).firstOrNull;
      if (provider != null) return provider;
    }
    final sessionProvider = _session.providerId;
    if (sessionProvider != null && !isAutoProviderId(sessionProvider)) {
      final provider =
          _providers.where((p) => p.id == sessionProvider).firstOrNull;
      if (provider != null) return provider;
    }
    return _providerForBaseUrl(_activeProfile?.baseUrl);
  }

  String? get _effectiveModel {
    final override = _overrideModel;
    if (override != null && override.trim().isNotEmpty) return override;
    final sessionModel = _session.model;
    if (sessionModel != null && sessionModel.trim().isNotEmpty) {
      return sessionModel;
    }
    final hasProviderOverride =
        _overrideProviderId != null && !isAutoProviderId(_overrideProviderId);
    if (hasProviderOverride) return _effectiveProvider?.model;
    return _activeProfile?.model;
  }

  String _composerSettingsSummaryLabel() {
    final labels = <String>[_client.agentLabelFor(_session.agentId)];
    final profile = _activeProfile;
    final explicitProfile = _session.profileId != null ? profile : null;
    if (_session.agentId == 'codex' &&
        explicitProfile != null &&
        !_profileMergesIntoProvider(explicitProfile)) {
      labels.add(explicitProfile.name);
    }
    final provider = _effectiveProvider;
    if (provider != null) {
      labels.add(provider.name);
    } else if (profile != null &&
        profile.baseUrl == null &&
        profile.id != 'default') {
      labels.add(profile.name);
    }
    final model = _effectiveModel;
    if (model != null && model.trim().isNotEmpty) {
      labels.add(model);
    }
    if (_overrideReasoningEffort != null) {
      labels.add(_reasoningEffortLabel(_overrideReasoningEffort!));
    }
    if (labels.isEmpty) {
      return 'Settings';
    }
    return labels.join(' • ');
  }

  Widget _buildComposerOptionsPanel({required List<Widget> children}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _buildComposerOptionTile(
          {required Key key,
          required String label,
          required bool selected,
          required VoidCallback onTap}) =>
      ComposerSettingsOption(
          key: key, label: label, selected: selected, onTap: onTap);

  Future<void> _applyApprovalMode(ApprovalMode mode) async {
    if (_savingApprovalMode) return;
    final generation = ++_approvalModeUpdateGeneration;
    final sessionId = _session.id;
    final client = _client;
    bool isCurrent() =>
        mounted &&
        generation == _approvalModeUpdateGeneration &&
        _session.id == sessionId &&
        identical(client, _client);
    setState(() {
      _savingApprovalMode = true;
      _composerSettingsPanelSection = null;
      _composerSettingsOverlayController.hide();
    });
    final update = () async {
      try {
        final saved = await client.updateSessionApprovalMode(sessionId, mode);
        if (!mounted || !isCurrent()) return;
        setState(() =>
            _session = _session.copyWith(approvalMode: saved.approvalMode));
        _syncSessionSummaryCache();
      } catch (_) {
        if (mounted && isCurrent()) {
          ScaffoldMessenger.of(context).showSnackBar(AppSnackBar(
              isError: true,
              content: Text(context.l10n.approvalModeSaveFailed)));
        }
      } finally {
        if (isCurrent()) setState(() => _savingApprovalMode = false);
      }
    }();
    _pendingApprovalModeUpdate = update;
    await update;
  }

  void _applyProviderOverride(String value) {
    final previous = _overrideProviderId;
    final nextValue = value == _defaultProviderMenuValue ? null : value;
    final projectId = _session.projectId;
    setState(() {
      _overrideProviderId = nextValue;
      _session = _session.copyWith(
        providerId: nextValue,
        clearProviderId: nextValue == null,
      );
      _composerSettingsPanelSection = null;
      _composerSettingsOverlayController.hide();
    });
    _syncSessionSummaryCache();
    unawaited(
      _client.updateSessionProvider(_session.id, nextValue).then((_) {
        unawaited(appSettingsController
            .rememberSessionSelection(
              projectId,
              providerId: nextValue,
              model: _effectiveModel,
            )
            .catchError((Object _) {}));
      }).catchError((e) {
        debugPrint('[provider] updateSessionProvider failed: $e');
        if (!mounted) return;
        setState(() {
          _overrideProviderId = previous;
          _session = _session.copyWith(
            providerId: previous,
            clearProviderId: previous == null,
          );
        });
        _syncSessionSummaryCache();
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(
            isError: true,
            content: Text(context.l10n.providerOverrideFailed),
            duration: const Duration(seconds: 3),
          ),
        );
      }),
    );
  }

  void _applyReasoningOverride(Object value) {
    final previous = _overrideReasoningEffort;
    final nextValue = value == _defaultReasoningEffortMenuValue
        ? null
        : value as ReasoningEffort;
    setState(() {
      _overrideReasoningEffort = nextValue;
      _session = _session.copyWith(
        reasoningEffort: nextValue,
        clearReasoningEffort: nextValue == null,
      );
      _composerSettingsPanelSection = null;
      _composerSettingsOverlayController.hide();
    });
    _syncSessionSummaryCache();
    unawaited(
      _client
          .updateSessionDefaults(
        _session.id,
        reasoningEffort: nextValue,
        clearReasoningEffort: nextValue == null,
      )
          .catchError((e) {
        debugPrint('[session] updateSessionDefaults failed: $e');
        if (!mounted) return;
        setState(() {
          _overrideReasoningEffort = previous;
          _session = _session.copyWith(
            reasoningEffort: previous,
            clearReasoningEffort: previous == null,
          );
        });
        _syncSessionSummaryCache();
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(
            isError: true,
            content: Text(context.l10n.reasoningEffortOverrideFailed),
            duration: const Duration(seconds: 3),
          ),
        );
      }),
    );
  }

  void _applyModelOverride(Object value) {
    final previous = _overrideModel;
    final nextValue = value == _defaultModelMenuValue ? null : value as String?;
    final generation = ++_modelUpdateGeneration;
    final projectId = _session.projectId;
    setState(() {
      _overrideModel = nextValue;
      _session = _session.copyWith(
        model: nextValue,
        clearModel: nextValue == null,
      );
      _composerSettingsPanelSection = null;
      _composerSettingsOverlayController.hide();
    });
    _syncSessionSummaryCache();
    final update = _client
        .updateSessionDefaults(
      _session.id,
      model: nextValue,
      clearModel: nextValue == null,
    )
        .then((_) {
      unawaited(appSettingsController
          .rememberSessionSelection(
            projectId,
            providerId: _effectiveProvider?.id,
            model: nextValue,
          )
          .catchError((Object _) {}));
    })
        .catchError((e) {
      debugPrint('[session] updateSessionDefaults failed: $e');
      if (!mounted || generation != _modelUpdateGeneration) return;
      setState(() {
        _overrideModel = previous;
        _session = _session.copyWith(
          model: previous,
          clearModel: previous == null,
        );
      });
      _syncSessionSummaryCache();
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(
          isError: true,
          content: Text(context.l10n.modelOverrideFailed),
          duration: const Duration(seconds: 3),
        ),
      );
    });
    _pendingModelUpdate = update;
    unawaited(update);
  }

  String _reasoningEffortLabel(ReasoningEffort effort) {
    return switch (effort) {
      ReasoningEffort.low => context.l10n.reasoningEffortLow,
      ReasoningEffort.medium => context.l10n.reasoningEffortMedium,
      ReasoningEffort.high => context.l10n.reasoningEffortHigh,
      ReasoningEffort.xhigh => context.l10n.reasoningEffortXhigh,
      ReasoningEffort.max => context.l10n.reasoningEffortMax,
    };
  }

  Widget _buildCallModeActionButton({required String? unavailableMessage}) {
    return _withUnavailableTooltip(
      message: unavailableMessage,
      child: VoiceCallEntry(
        buttonKey: const Key('session-call-mode-button'),
        tooltip: context.l10n.startCallMode,
        onPressed: unavailableMessage == null
            ? () => unawaited(_enableCallMode())
            : null,
      ),
    );
  }

  ButtonStyle _headerIconButtonStyle({
    bool active = false,
    Color? activeColor,
  }) {
    final brightness = Theme.of(context).brightness;
    final foreground = activeColor ?? AppColors.textFor(brightness);
    return IconButton.styleFrom(
      backgroundColor: Colors.transparent,
      foregroundColor: active ? foreground : AppColors.textFor(brightness),
      disabledForegroundColor: AppColors.mutedFor(brightness),
      side: BorderSide.none,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: AppColors.textFor(brightness).withValues(alpha: 0.06),
      focusColor: AppColors.textFor(brightness).withValues(alpha: 0.08),
    );
  }

  String _agentLabel(String agentId) {
    return _client.agentLabelFor(agentId);
  }

  Widget _buildPendingApprovalCard(
    double maxHeight, {
    EdgeInsetsGeometry margin = const EdgeInsets.fromLTRB(
      AppSpacing.block,
      AppSpacing.block,
      AppSpacing.block,
      0,
    ),
  }) {
    final approval = _pendingApproval!;
    final summary = approval.reason ?? approval.command ?? approval.kind;
    final isSubmitting = _submittingApproval;
    final isAwaitingResolution = _isAwaitingSubmittedApprovalResolution;
    final theme = Theme.of(context);
    final brightness = theme.brightness;

    return Container(
      width: double.infinity,
      margin: margin,
      padding: AppSpacing.tilePadding,
      decoration: BoxDecoration(
        color: AppColors.warningSurfaceFor(brightness),
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        border: Border.all(color: AppColors.warningBorderFor(brightness)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final actions = isAwaitingResolution
                ? null
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        FilledButton(
                          key: const Key('session-approval-accept-button'),
                          focusNode: _approvalPrimaryFocusNode,
                          onPressed: approval.resolvable && !isSubmitting
                              ? () => _submitApproval('accept')
                              : null,
                          child: _buildApprovalButtonChild(
                            'accept',
                            context.l10n.approve,
                          ),
                        ),
                        if (approval.allowAcceptForSession) ...[
                          const SizedBox(width: AppSpacing.compact),
                          OutlinedButton(
                            onPressed: approval.resolvable && !isSubmitting
                                ? () => _submitApproval('accept_for_session')
                                : null,
                            child: _buildApprovalButtonChild(
                              'accept_for_session',
                              context.l10n.approveForSession,
                            ),
                          ),
                        ],
                        if (approval.command?.trim().isNotEmpty == true) ...[
                          const SizedBox(width: AppSpacing.compact),
                          OutlinedButton.icon(
                            key: const Key(
                              'session-approval-always-allow-button',
                            ),
                            onPressed: approval.resolvable && !isSubmitting
                                ? () => _submitApproval('always_allow')
                                : null,
                            icon: const Icon(Icons.verified_user_outlined),
                            label: _buildApprovalButtonChild(
                              'always_allow',
                              context.l10n.alwaysAllow,
                            ),
                          ),
                        ],
                        const SizedBox(width: AppSpacing.compact),
                        OutlinedButton(
                          onPressed: approval.resolvable && !isSubmitting
                              ? () => _submitApproval('decline')
                              : null,
                          child: _buildApprovalButtonChild(
                            'decline',
                            context.l10n.reject,
                          ),
                        ),
                        if (approval.allowCancel) ...[
                          const SizedBox(width: AppSpacing.compact),
                          OutlinedButton(
                            onPressed: approval.resolvable && !isSubmitting
                                ? () => _submitApproval('cancel')
                                : null,
                            child: _buildApprovalButtonChild(
                              'cancel',
                              context.l10n.cancel,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.agentAwaitingPermission(
                      _agentLabel(_session.agentId),
                    ),
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: AppColors.warningTextFor(brightness),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.compact),
                  Text(
                    summary,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      height: 1.4,
                    ),
                  ),
                  if (approval.autoApprovalReason?.trim().isNotEmpty ==
                      true) ...[
                    const SizedBox(height: AppSpacing.compact),
                    Text(
                      _autoApprovalReasonTitle(approval),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.warningTextFor(brightness),
                        fontWeight: FontWeight.w700,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.micro),
                    Text(
                      _autoApprovalReasonBody(approval),
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
                    ),
                  ],
                  if (_approvalServerError case final reason?) ...[
                    const SizedBox(height: AppSpacing.compact),
                    Text(context.l10n.approvalSubmitFailed(reason),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.errorTextFor(brightness),
                        )),
                  ],
                  if (isAwaitingResolution) ...[
                    const SizedBox(height: AppSpacing.compact),
                    Text(
                      context.l10n.waitingApprovalProcessing,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.warningTextFor(brightness),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  if (approval.command != null) ...[
                    const SizedBox(height: AppSpacing.compact),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.tileY),
                      decoration: BoxDecoration(
                        color: AppColors.panelDeepFor(brightness),
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusControl,
                        ),
                        border: Border.all(
                          color: AppColors.warningBorderFor(brightness),
                        ),
                      ),
                      child: SelectableText(
                        approval.command!,
                        style: TextStyle(
                          color: AppColors.warningTextFor(brightness),
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                  if (!approval.resolvable) ...[
                    const SizedBox(height: AppSpacing.compact),
                    Text(
                      context.l10n.desktopOnlyApproval,
                      style: TextStyle(
                        color: AppColors.warningTextFor(brightness),
                      ),
                    ),
                  ],
                  if (actions != null) ...[
                    const SizedBox(height: AppSpacing.stack),
                    actions,
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// Resolves the error text to display when a session has failed.
  /// Prefers [SessionSummary.errorMessage], falls back to
  /// [SessionSummary.lastMessagePreview] (which the server sets to the error
  /// message on failure), and finally to the generic localized string.
  String _resolveSessionErrorText(AppLocalizations l10n) {
    final errorMessage = _session.errorMessage;
    if (errorMessage != null && errorMessage.trim().isNotEmpty) {
      return errorMessage.trim();
    }
    final preview = _session.lastMessagePreview;
    if (preview != null && preview.trim().isNotEmpty) {
      return preview.trim();
    }
    return l10n.sessionFailedGeneric;
  }

  Widget _buildErrorBanner(String message, {bool dismissable = true}) {
    final brightness = Theme.of(context).brightness;
    return Container(
      key: ValueKey(
        dismissable ? 'session-error-banner' : 'session-failed-banner',
      ),
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.block,
        AppSpacing.block,
        AppSpacing.block,
        0,
      ),
      padding: AppSpacing.tilePadding,
      decoration: BoxDecoration(
        color: AppColors.errorBgFor(brightness),
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        border: Border.all(color: AppColors.errorBorderFor(brightness)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SelectableText(
              message,
              style: TextStyle(
                color: AppColors.errorTextFor(brightness),
                height: 1.4,
              ),
            ),
          ),
          if (dismissable) ...[
            const SizedBox(width: AppSpacing.compact),
            IconButton(
              tooltip: context.l10n.close,
              onPressed: _dismissErrorBanner,
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: AppColors.mutedSoftFor(brightness),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildApprovalButtonChild(String choice, String label) {
    final isSubmittingThisChoice =
        _submittingApproval && _submittingApprovalChoice == choice;
    if (!isSubmittingThisChoice) {
      return Text(label);
    }
    final brightness = Theme.of(context).brightness;
    final spinnerColor =
        choice == 'accept' ? AppColors.onPrimaryFor(brightness) : null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2, color: spinnerColor),
        ),
        const SizedBox(width: AppSpacing.compact),
        Text(context.l10n.processing),
      ],
    );
  }

  Widget _buildTurn(BuildContext context, _ConversationTurn turn) {
    final turnId = turn.id;
    final unreadCount = _unreadToolCounts[turnId] ?? 0;
    final hasHighlight = unreadCount > 0 && turnId == _activeTurnId;
    final hasLoadingToolEntry = _session.status == SessionStatus.running &&
        turnId == _activeTurnId &&
        turn.entries.lastOrNull?.toolMessages.isNotEmpty == true;

    final controller = _domainController;
    final domain = controller?.state;
    final domainTurn = domain?.turns
        .where((current) =>
            (current.replyToMessageId ?? current.userMessage.id) == turnId)
        .lastOrNull;
    final activeTurn =
        domainTurn?.id == domain?.session.activeTurnId ? domainTurn : null;
    final stopError = activeTurn == null
        ? null
        : activeTurn.execution?.cancelError ?? _stopRequestError;
    final stopPending = activeTurn?.execution?.cancelPending == true;
    final questions = activeTurn?.segments
        .expand((segment) => segment.activities)
        .where((activity) =>
            activity.kind == DomainActivityKind.question &&
            activity.state == DomainEntityState.pending);
    final answerPending = questions
            ?.any((question) => question.payload['answer_pending'] != null) ==
        true;
    final answerError = questions
        ?.map((question) => question.payload['submission_error'])
        .whereType<String>()
        .firstOrNull;
    final replyRecordLabel = domainTurn?.outputIncomplete == true
        ? context.l10n.sessionReplyRecordIncomplete
        : domain?.hasDurableSessionEvents == true &&
                domainTurn?.status == DomainTurnStatus.completed &&
                domainTurn?.finalAssistantMessageId == null
            ? context.l10n.sessionCompletedWithoutFinalReply
            : null;
    final showRecovery = controller != null &&
        controller.showReplyRecovery &&
        domain?.turns.any((current) =>
                current.id == domain.session.activeTurnId &&
                (current.replyToMessageId ?? current.userMessage.id) ==
                    turnId) ==
            true;

    return LayoutBuilder(
      builder: (context, constraints) {
        final messageBubbleMaxWidth = _messageBubbleMaxWidthFor(
          constraints.maxWidth,
        );
        return Container(
          margin: const EdgeInsets.only(bottom: AppSpacing.screenBottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (turn.userMessage != null)
                _buildUserMessage(
                  turn.userMessage!,
                  turnId: turn.id,
                  maxWidth: messageBubbleMaxWidth,
                ),
              for (var index = 0; index < turn.entries.length; index += 1) ...[
                if (turn.entries[index].failure case final failure?)
                  _buildReplyFailure(failure)
                else if (turn.entries[index].assistantMessage != null &&
                    !(hasLoadingToolEntry &&
                        turn.entries[index].assistantMessage!.content
                            .trim()
                            .isEmpty)) ...[
                  if (index > 0 &&
                      turn.entries[index - 1].assistantMessage != null)
                    _buildAssistantMessageDivider(messageBubbleMaxWidth),
                  _buildAssistantMessage(
                    turn.entries[index].assistantMessage!,
                    turnId: turn.id,
                    maxWidth: messageBubbleMaxWidth,
                    compactTopSpacing: index > 0,
                    compactBottomSpacing: index < turn.entries.length - 1,
                  ),
                ] else if (turn.entries[index].toolMessages.isNotEmpty)
                  _buildToolEntry(
                    preview: _toolGroupPreview(
                      turn.entries[index].toolMessages,
                    ),
                    maxWidth: messageBubbleMaxWidth,
                    highlighted:
                        hasHighlight && index == turn.entries.length - 1,
                    loading:
                        hasLoadingToolEntry && index == turn.entries.length - 1,
                    onTap: () => _showAllSystemMessages(
                      turnId: turn.id,
                      systemMessages: turn.entries[index].toolMessages,
                    ),
                  ),
              ],
              if (stopPending || stopError != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Container(
                    key: const ValueKey('session-stop-result'),
                    padding: AppSpacing.cardPadding,
                    decoration: BoxDecoration(
                      color: AppColors.errorBgFor(Theme.of(context).brightness),
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusPanel),
                    ),
                    child: Text(stopPending
                        ? context.l10n.sessionStopPending
                        : '${context.l10n.sessionStopRejected}\n$stopError'),
                  ),
                ),
              if (replyRecordLabel != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.compact),
                    child: Text(replyRecordLabel,
                        key: const ValueKey('session-reply-record-status'),
                        style: Theme.of(context).textTheme.bodySmall),
                  ),
                ),
              if (answerPending || answerError != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: AppSpacing.cardPadding,
                    child: Text(
                      answerPending
                          ? context.l10n.sessionAnswerPending
                          : '${context.l10n.sessionAnswerRejected}\n$answerError',
                      key: const ValueKey('session-answer-status'),
                    ),
                  ),
                ),
              if (showRecovery)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.card,
                        vertical: AppSpacing.compact),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 390),
                      child: ReplyRecoveryCard(
                        nextAttempt: controller.nextRecoveryAt,
                        onRetry: () => unawaited(controller.recover()),
                      ),
                    ),
                  ),
                ),
              _buildTurnDiffs(turn, maxWidth: messageBubbleMaxWidth),
            ],
          ),
        );
      },
    );
  }

  Widget _buildReplyFailure(ChatMessage failure) {
    final failedTurnId = failure.failedTurnId!;
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final canRetry = !_knownRetriedTurnIds.contains(failedTurnId) &&
        !_retryingReplyIds.contains(failedTurnId);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        key: ValueKey('session-reply-failure-$failedTurnId'),
        padding: AppSpacing.cardPadding,
        margin: const EdgeInsets.symmetric(horizontal: AppSpacing.card),
        decoration: BoxDecoration(
          color: AppColors.errorBgFor(brightness),
          borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.l10n.sessionReplyFailed,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: AppColors.errorTextFor(brightness),
                )),
            if (failure.content.trim().isNotEmpty)
              SelectableText(failure.content),
            if (_retryReplyRequestErrors[failedTurnId] case final error?)
              Text(error, style: theme.textTheme.bodySmall),
            if (canRetry)
              TextButton(
                onPressed: _terminalBusy
                    ? null
                    : () => unawaited(_retryFailedReply(failedTurnId)),
                child: Text(context.l10n.sessionRetryReply),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _retryFailedReply(String failedTurnId) async {
    if (_terminalBusy) return;
    if (!_retryingReplyIds.add(failedTurnId)) return;
    setState(() => _retryReplyRequestErrors.remove(failedTurnId));
    final targetSession = _session.id;
    final commandId = _retryReplyCommandIds.putIfAbsent(
        failedTurnId, () => const Uuid().v4());
    try {
      await _client
          .retryDomainReply(targetSession, commandId, failedTurnId)
          .timeout(const Duration(seconds: 35));
      if (mounted && _session.id == targetSession) {
        setState(() => _knownRetriedTurnIds.add(failedTurnId));
      }
    } catch (error) {
      if (mounted && _session.id == targetSession) {
        setState(
            () => _retryReplyRequestErrors[failedTurnId] = error.toString());
      }
    } finally {
      _retryingReplyIds.remove(failedTurnId);
      if (mounted && _session.id == targetSession) {
        setState(() {});
        unawaited(_domainController?.recover());
      }
    }
  }

  Widget _buildHistoryLoader() {
    final brightness = Theme.of(context).brightness;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.stack),
      child: Center(
        child: Container(
          key: const ValueKey('session-history-loader'),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.tileX,
            vertical: AppSpacing.compact,
          ),
          decoration: BoxDecoration(
            color: AppColors.panelDeepFor(brightness),
            borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
            border: Border.all(color: AppColors.outlineFor(brightness)),
          ),
          child: const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
    );
  }

  double _messageBubbleMaxWidthFor(double availableWidth) {
    final isDesktop = MediaQuery.sizeOf(context).width >=
        AppResponsiveLayout.desktopBreakpoint;
    final factor = isDesktop ? _assistantMessageBubbleWidthFactor : 1.0;
    final preferredWidth = availableWidth * factor;
    return math.min(
      availableWidth,
      math.max(_messageBubbleMaxWidth, preferredWidth),
    );
  }

  Widget _buildAssistantMessageDivider(double maxWidth) {
    final brightness = Theme.of(context).brightness;
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.card),
          child: DecoratedBox(
            key: const ValueKey('assistant-message-divider'),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  width: 0.6,
                  color: AppColors.outlineFor(brightness),
                ),
              ),
            ),
            child: const SizedBox(
              width: double.infinity,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUserMessage(
    ChatMessage message, {
    required String turnId,
    required double maxWidth,
  }) {
    if (_projectedOutboxIds.contains(message.id)) {
      final item = _outboxMessage(message.id);
      if (item != null) {
        return _buildOutboxMessage(item, turnId: turnId, maxWidth: maxWidth);
      }
    }
    final localState = _localMessageStates[message.id];
    final serverQueue =
        _domainQueuedMessages[message.id] ?? localState?.serverQueue;
    final inputState = _domainInputStates[message.id];
    final canRetry = localState?.state == _LocalMessageState.failed ||
        inputState == DomainEntityState.failed;
    final deliveryPending = localState?.state == _LocalMessageState.pending ||
        localState?.state == _LocalMessageState.unconfirmed ||
        (inputState == DomainEntityState.pending && serverQueue == null);
    final supportsQueue = _domainController?.state?.queued != null;
    final stateLabel = switch (inputState) {
      DomainEntityState.pending => serverQueue == null &&
              _domainController?.state?.supportsDurableSteering == true
          ? context.l10n.steeringAwaitingConfirmation
          : context.l10n.draftQueued,
      DomainEntityState.failed => context.l10n.steeringNotAccepted,
      _ when deliveryPending && supportsQueue => null,
      _ => localState?.label(context),
    };
    final canRestoreQueued = localState?.state == _LocalMessageState.queued;
    final canDismiss = canRetry || canRestoreQueued;
    final isQueued = !canRetry && _isQueuedInput(message.id);
    final brightness = Theme.of(context).brightness;
    final delivered =
        serverQueue != null || (stateLabel == null && !deliveryPending);
    final bubbleTextColor = delivered
        ? AppColors.userMessageOnSurfaceFor(brightness)
        : AppColors.textFor(brightness);
    final structured = _domainAttachmentMessages[message.id];
    final imageReferences = structured == null
        ? _imageReferencesFor(message)
        : const <MessageImageReference>[];
    final files = structured?.attachments ?? const <DomainAttachment>[];
    final byId = {for (final file in files) file.attachmentId ?? file.id: file};
    final bubble = UserMessageBubble(
      anchorKey: _messageAnchorKeyFor(turnId, message),
      messageId: message.id,
      maxWidth: maxWidth,
      shrinkToContent: structured != null || imageReferences.isNotEmpty,
      bottomSpacing: structured == null ? null : AppSpacing.micro,
      stateLabel: stateLabel,
      deliveryPending: deliveryPending,
      deliveredQueued: serverQueue != null,
      stateDescription: serverQueue != null || canRestoreQueued
          ? context.l10n.draftQueuedDescription
          : null,
      isQueued: isQueued,
      isFailed: canRetry,
      onTapBubble: canRestoreQueued || canRetry
          ? () => _retryLocalMessage(message.id)
          : null,
      onWithdraw: serverQueue != null
          ? (_withdrawingQueueIds.contains(serverQueue.queueId) ||
                  _client.sessionOutbox
                          ?.queueWithdrawal(_session.id, serverQueue.queueId) !=
                      null
              ? null
              : () => unawaited(_withdrawServerQueueItem(serverQueue)))
          : canRestoreQueued
              ? () => _withdrawQueuedMessage(message.id)
              : null,
      onEdit: canRestoreQueued ? () => _editQueuedMessage(message.id) : null,
      onRetry: canRetry && !_terminalBusy
          ? () => _retryLocalMessage(message.id)
          : null,
      retryLabel: inputState == DomainEntityState.failed
          ? context.l10n.steeringQueueInstead
          : null,
      onDismiss: canDismiss ? () => _dismissUnsentMessage(message.id) : null,
      body: switch (structured?.parts) {
        final parts? => Text.rich(TextSpan(
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: bubbleTextColor),
            children: [
              for (final part in parts)
                switch (part) {
                  MessageTextPart(:final text) => TextSpan(text: text),
                  MessageAttachmentPart(:final attachmentId) => switch (
                        byId[attachmentId]) {
                      final file? => WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: _attachmentReference(
                              file.label ?? file.fileName,
                              isImage: file.kind == 'image' ||
                                  file.contentType.startsWith('image/'),
                              onOpen: () =>
                                  unawaited(_openUploadedAttachment(file))),
                        ),
                      null => const TextSpan(),
                    },
                },
            ],
          )),
        null => _buildMarkdownMessageBody(
            message.content,
            textColor: bubbleTextColor,
            shrinkToContent: imageReferences.isNotEmpty,
            imageReferences: imageReferences,
            imageAlignment: Alignment.centerRight,
            imageWrapAlignment: WrapAlignment.end,
            imageCardBuilder: (reference, index) => _buildUserImageCard(
              reference,
              messageId: message.id,
              imageReferences: imageReferences,
              imageIndex: index,
              textColor: bubbleTextColor,
            ),
          ),
      },
    );
    if (structured == null) return bubble;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        bubble,
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.card),
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: AppSpacing.compact,
            runSpacing: AppSpacing.compact,
            children: [
              for (final file in files)
                OutboxAttachmentPreview(
                  key: ValueKey('sent-attachment-${message.id}-${file.id}'),
                  label: file.label ?? file.fileName,
                  fileName: file.fileName,
                  sizeBytes: file.sizeBytes,
                  uploading: false,
                  readImage: file.kind == 'image' ||
                          file.contentType.startsWith('image/')
                      ? () => _readDeliveredImage(file)
                      : null,
                  openUploaded: () => unawaited(_openUploadedAttachment(file)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOutboxMessage(
    OutboxMessage message, {
    required String turnId,
    required double maxWidth,
  }) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final outbox = _client.sessionOutbox!;
    final pending =
        message.phase != OutboxPhase.accepted || message.commandType == 'steer';
    final admittedToQueue = !pending && message.commandType == 'enqueue';
    final needsReconciliation =
        message.phase == OutboxPhase.needsReconciliation;
    final showStatus = needsReconciliation || message.isFailed;
    final textColor = pending
        ? AppColors.textFor(brightness)
        : AppColors.userMessageOnSurfaceFor(brightness);
    final byId = {for (final file in message.attachments) file.id: file};
    final queueInstead = message.commandType == 'steer' &&
        message.phase == OutboxPhase.rejected &&
        message.attachments.every((file) => file.error == null);
    final retryLabel =
        queueInstead ? context.l10n.steeringQueueInstead : context.l10n.retry;
    final retry = !_terminalBusy && message.isFailed && message.canDiscard
        ? () => unawaited(_outboxAction(() => queueInstead
            ? outbox.queueSteering(message.id)
            : outbox.retry(message.id)))
        : null;
    final discard = message.isFailed && message.canDiscard
        ? () => unawaited(_outboxAction(() => outbox.discard(message.id)))
        : null;
    final withdraw = message.canWithdraw
        ? () => unawaited(_withdrawLocalOutboxMessage(message))
        : null;

    final bubble = UserMessageBubble(
      messageId: message.id,
      maxWidth: maxWidth,
      shrinkToContent: true,
      deliveryPending: pending,
      deliveredQueued: admittedToQueue,
      isQueued: admittedToQueue,
      stateLabel: admittedToQueue
          ? context.l10n.draftQueued
          : message.phase == OutboxPhase.accepted &&
                  message.commandType == 'steer'
              ? context.l10n.steeringAwaitingConfirmation
              : null,
      bottomSpacing:
          message.attachments.isEmpty && !showStatus ? null : AppSpacing.micro,
      onRetry: retry,
      retryLabel: retryLabel,
      onDismiss: discard,
      onWithdraw: withdraw,
      body: Text.rich(
        TextSpan(
          style: theme.textTheme.bodyMedium?.copyWith(color: textColor),
          children: [
            for (final part in message.textParts)
              switch (part) {
                MessageTextPart(:final text) => TextSpan(text: text),
                MessageAttachmentPart(:final attachmentId) => switch (
                      byId[attachmentId]) {
                    final file? => WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: _outboxReference(message, file),
                      ),
                    null => const TextSpan(),
                  },
              },
          ],
        ),
      ),
    );
    return KeyedSubtree(
      key: ValueKey('outbox-turn-$turnId'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          bubble,
          if (message.attachments.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(
                  bottom: showStatus ? AppSpacing.micro : AppSpacing.card),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.compact,
                runSpacing: AppSpacing.compact,
                children: [
                  for (final file in message.attachments)
                    OutboxAttachmentPreview(
                      key: ValueKey('outbox-attachment-${file.id}'),
                      label: file.label,
                      fileName: file.fileName,
                      sizeBytes: file.uploaded?.sizeBytes,
                      uploading: outbox.isUploading(message.id, file.id),
                      error: file.error,
                      readImage: file.isImage
                          ? () => _readOutboxImage(message.id, file)
                          : null,
                      openUploaded: file.uploaded == null
                          ? null
                          : () => unawaited(
                              _openOutboxAttachment(message.id, file)),
                    ),
                ],
              ),
            ),
          if (showStatus)
            Container(
              key: ValueKey('user-message-status-${message.id}'),
              constraints: BoxConstraints(maxWidth: maxWidth),
              margin: const EdgeInsets.only(bottom: AppSpacing.card),
              padding:
                  const EdgeInsets.symmetric(horizontal: AppSpacing.compact),
              decoration: BoxDecoration(
                color: needsReconciliation
                    ? AppColors.surfaceFor(brightness)
                    : AppColors.errorBgFor(brightness),
                borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
              ),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.micro,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.compact),
                    child: Text(
                      needsReconciliation
                          ? context.l10n.sessionOutboxDeliveryUnconfirmed
                          : switch (message.error) {
                              final reason? => context.l10n.sendFailed(reason),
                              null =>
                                context.l10n.sessionOutboxAttachmentFailures(
                                  message.attachments
                                      .where((file) => file.error != null)
                                      .length,
                                ),
                            },
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: needsReconciliation
                            ? AppColors.textSoftFor(brightness)
                            : AppColors.errorTextFor(brightness),
                      ),
                    ),
                  ),
                  if (retry != null)
                    TextButton(onPressed: retry, child: Text(retryLabel)),
                  if (discard != null)
                    TextButton(
                        onPressed: discard,
                        child: Text(context.l10n.removeMessage)),
                ],
              ),
            ),
          if (withdraw != null)
            TextButton.icon(
              key: ValueKey('outbox-withdraw-${message.id}'),
              onPressed: withdraw,
              icon: const Icon(Icons.undo_rounded, size: 16),
              label: Text(context.l10n.withdrawMessage),
            ),
        ],
      ),
    );
  }

  Widget _outboxReference(OutboxMessage message, OutboxAttachment file) {
    final canOpen = file.uploaded != null || file.isImage;
    return _attachmentReference(file.label,
        isImage: file.isImage,
        onOpen: canOpen
            ? () => unawaited(_openOutboxAttachment(message.id, file))
            : null,
        onMenu: message.canEditAttachments
            ? (anchor) =>
                unawaited(_showOutboxAttachmentMenu(anchor, message.id, file))
            : null);
  }

  Widget _attachmentReference(String label,
      {required bool isImage,
      VoidCallback? onOpen,
      void Function(BuildContext)? onMenu}) {
    return Builder(builder: (anchor) {
      final menu = onMenu == null ? null : () => onMenu(anchor);
      return InkWell(
        onTap: onOpen,
        onLongPress: menu,
        onSecondaryTap: menu,
        borderRadius: BorderRadius.circular(6),
        child: AttachmentReferenceChip(label: label, isImage: isImage),
      );
    });
  }

  Future<Uint8List> _readOutboxImage(
      String messageId, OutboxAttachment file) async {
    try {
      return await _client.sessionOutbox!.readAttachment(messageId, file.id);
    } catch (_) {
      final uploaded = file.uploaded;
      if (uploaded == null) rethrow;
      return (await _client.readUpload(uploaded.id, claim: file.uploadClaim))
          .bytes;
    }
  }

  Future<Uint8List> _readDeliveredImage(DomainAttachment file) async {
    if (BridgeClient.isScopedUpload(file.id)) {
      return (await _client.readUpload(file.id)).bytes;
    }
    final reference = MessageImageReference.tryParse(file.url);
    final future = reference == null ? null : _readImageFile(reference);
    if (future != null) return (await future).bytes;
    return (await _client.readUpload(file.id)).bytes;
  }

  Future<void> _openUploadedAttachment(DomainAttachment file,
      {String? claim}) async {
    if (!BridgeClient.isScopedUpload(file.id)) {
      _handleAssistantMarkdownLinkTap(file.url);
      return;
    }
    final reference = MessageImageReference.tryParse('/uploads/${file.id}');
    if (reference != null && !reference.isVideo) {
      await _showImagePreview(reference, uploadClaim: claim);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) => SessionAttachmentPreview(
        fileName: file.fileName,
        load: () => _client.readUpload(file.id, claim: claim),
      ),
    );
  }

  Future<void> _openOutboxAttachment(
      String messageId, OutboxAttachment file) async {
    if (file.uploaded case final uploaded?) {
      await _openUploadedAttachment(uploaded, claim: file.uploadClaim);
    } else if (file.isImage) {
      await _outboxAction(() async {
        final bytes = await _readOutboxImage(messageId, file);
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (_) => Dialog(
            child: InteractiveViewer(child: Image.memory(bytes)),
          ),
        );
      });
    }
  }

  Future<void> _showOutboxAttachmentMenu(
      BuildContext anchor, String messageId, OutboxAttachment file) async {
    final remove = await _showAttachmentReferenceMenu(anchor,
        previewLabel: file.isImage
            ? context.l10n.previewImage
            : file.uploaded == null
                ? null
                : file.fileName);
    if (!mounted) return;
    if (remove == true) {
      await _outboxAction(
          () => _client.sessionOutbox!.removeAttachment(messageId, file.id));
    } else if (remove == false) {
      await _openOutboxAttachment(messageId, file);
    }
  }

  Future<void> _outboxAction(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      if (mounted) {
        setState(() => _speechError = context.l10n.sendFailed('$error'));
      }
    }
  }

  Widget _buildDiffEntry(_SessionDiffEntry diff, {required double maxWidth}) {
    return _buildDiffEntryWithTrailing(diff, maxWidth: maxWidth);
  }

  Widget _buildTurnDiffs(_ConversationTurn turn, {required double maxWidth}) {
    final diffs = _sessionDiffs
        .where(
          (diff) =>
              diff.turnId == turn.id ||
              (diff.turnId.isEmpty && turn.id == _activeTurnId),
        )
        .toList(growable: false);
    if (diffs.isEmpty) return const SizedBox.shrink();
    if (diffs.length == 1) {
      return _buildDiffEntry(diffs.single, maxWidth: maxWidth);
    }
    final expanded = _expandedDiffTurnIds.contains(turn.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildDiffEntryWithTrailing(
          diffs.first,
          maxWidth: maxWidth,
          trailing: IconButton(
            key: ValueKey('turn-diffs-toggle-${turn.id}'),
            tooltip: expanded ? 'Collapse file changes' : 'Expand file changes',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            padding: EdgeInsets.zero,
            onPressed: () {
              setState(() {
                if (expanded) {
                  _expandedDiffTurnIds.remove(turn.id);
                } else {
                  _expandedDiffTurnIds.add(turn.id);
                }
              });
            },
            icon: AnimatedRotation(
              turns: expanded ? 0.5 : 0,
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              child: const Icon(Icons.keyboard_arrow_down_rounded, size: 19),
            ),
          ),
        ),
        ClipRect(
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: expanded
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final diff in diffs.skip(1))
                        _buildDiffEntry(diff, maxWidth: maxWidth),
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
        ),
      ],
    );
  }

  Widget _buildDiffEntryWithTrailing(
    _SessionDiffEntry diff, {
    required double maxWidth,
    Widget? trailing,
  }) {
    final brightness = Theme.of(context).brightness;
    final fileLabel = diff.files.isEmpty ? 'Changes' : diff.files.first;
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: InkWell(
          onTap: () => _showDiffDetail(diff),
          borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
          child: Container(
            margin: const EdgeInsets.only(bottom: AppSpacing.stack),
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.compact, vertical: AppSpacing.micro),
            child: Row(
              children: [
                Icon(Icons.difference_rounded,
                    size: 15, color: AppColors.signalFor(brightness)),
                const SizedBox(width: AppSpacing.compact),
                Expanded(
                  child: Text(fileLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textFor(brightness),
                        fontFamily: 'monospace',
                        fontSize: 12,
                      )),
                ),
                if (diff.added != null)
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: Text('+${diff.added}',
                        key: ValueKey(diff.added),
                        style: const TextStyle(color: Color(0xff3ca86b))),
                  ),
                if (diff.removed != null) ...[
                  const SizedBox(width: AppSpacing.compact),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: Text('-${diff.removed}',
                        key: ValueKey(diff.removed),
                        style: const TextStyle(color: Color(0xffd05f5f))),
                  ),
                ],
                if (trailing != null) ...[
                  const SizedBox(width: AppSpacing.micro),
                  trailing,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showDiffDetail(_SessionDiffEntry diff) async {
    final brightness = Theme.of(context).brightness;
    final title = diff.files.isEmpty ? 'View diff' : diff.files.first;
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: AppColors.panelFor(brightness),
        child: SafeArea(
          child: Padding(
            padding: AppSpacing.tilePadding,
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(Icons.difference_rounded, size: 18),
                    const SizedBox(width: AppSpacing.compact),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      tooltip: context.l10n.close,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.compact),
                Expanded(
                  child: _DiffViewer(
                    patch: diff.patch.isEmpty
                        ? (diff.summary ?? 'No diff details')
                        : diff.patch,
                    theme: Theme.of(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildToolEntry({
    required String preview,
    required double maxWidth,
    required bool highlighted,
    required bool loading,
    required VoidCallback onTap,
  }) {
    final brightness = Theme.of(context).brightness;
    final waitingForResult = loading &&
        (_domainController?.state?.turns.lastOrNull?.execution
                ?.needsAttention(DateTime.now()) ??
            false);
    final textColor = highlighted
        ? AppColors.textFor(brightness)
        : AppColors.mutedFor(brightness);

    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.compact / 2),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: _ToolEntryChip(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.compact,
                vertical: AppSpacing.micro,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (loading) ...[
                    if (waitingForResult)
                      Tooltip(
                          message: context.l10n.executionLongWait,
                          child: Icon(
                            Icons.hourglass_empty_rounded,
                            key: const ValueKey('tool-entry-waiting-indicator'),
                            size: 14,
                            color: AppColors.warningTextFor(brightness),
                          ))
                    else
                      SizedBox(
                        key: const ValueKey('tool-entry-loading-indicator'),
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.8,
                          color: AppColors.signalFor(brightness),
                        ),
                      ),
                    const SizedBox(width: AppSpacing.compact),
                  ],
                  Flexible(
                    child: Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAssistantMessage(
    ChatMessage message, {
    required String turnId,
    required double maxWidth,
    bool compactTopSpacing = false,
    bool compactBottomSpacing = false,
  }) {
    final isLoadingReply = message.content.trim().isEmpty &&
        _session.status == SessionStatus.running;
    final brightness = Theme.of(context).brightness;
    return AssistantMessageBubble(
      anchorKey: _messageAnchorKeyFor(turnId, message),
      messageId: message.id,
      maxWidth: maxWidth,
      compactTopSpacing: compactTopSpacing,
      compactBottomSpacing: compactBottomSpacing,
      markdown: message.content,
      loading: isLoadingReply,
      body: isLoadingReply
          ? const SizedBox.shrink()
          : _buildAssistantMessageBody(
              message,
              displayContent: _displayContentForMessage(message),
              textColor: AppColors.textFor(brightness),
            ),
      footer: !isLoadingReply && _isSpeaking && _speakingMessageId == message.id
          ? Padding(
              padding: const EdgeInsets.only(top: AppSpacing.tileY),
              child: OutlinedButton(
                onPressed: _stopSpeaking,
                style: OutlinedButton.styleFrom(
                  side:
                      BorderSide(color: AppColors.outlineStrongFor(brightness)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.tileX,
                    vertical: AppSpacing.tileY,
                  ),
                ),
                child: Text(context.l10n.stopPlayback),
              ),
            )
          : null,
    );
  }

  Widget _buildAssistantMessageBody(
    ChatMessage message, {
    required String displayContent,
    required Color textColor,
  }) {
    final imageReferences = _imageReferencesFor(message);
    return _buildMarkdownMessageBody(
      displayContent,
      textColor: textColor,
      streaming: displayContent.contains(':codex-') &&
          _isStreamingAssistantMessage(message.id),
      imageReferences: imageReferences,
      imageAlignment: Alignment.centerLeft,
      imageWrapAlignment: WrapAlignment.start,
      imageCardBuilder: (reference, index) => _buildAssistantImageCard(
        reference,
        messageId: message.id,
        imageReferences: imageReferences,
        imageIndex: index,
      ),
    );
  }

  bool _isStreamingAssistantMessage(String id) {
    final domain = _domainController?.state;
    if (domain == null) {
      return _session.status == SessionStatus.running &&
          _streamingAssistantMessageIds.contains(id);
    }
    final turn = domain.turns.reversed
        .where((turn) => turn.id == domain.session.activeTurnId)
        .firstOrNull;
    return turn?.segments.any((segment) =>
            segment.message?.id == id &&
            segment.message?.state == DomainEntityState.running) ??
        false;
  }

  List<MessageImageReference> _imageReferencesFor(ChatMessage message) {
    final cached = _imageReferencesCache[message.id];
    if (cached != null && cached.content == message.content) {
      return cached.references;
    }
    final references = extractMessageImageReferences(message.content);
    _imageReferencesCache.remove(message.id);
    if (_imageReferencesCache.length >= 64) {
      _imageReferencesCache.remove(_imageReferencesCache.keys.first);
    }
    _imageReferencesCache[message.id] = _MessageImageReferencesCacheEntry(
      content: message.content,
      references: references,
    );
    return references;
  }

  Widget _buildMarkdownMessageBody(
    String content, {
    required Color textColor,
    bool shrinkToContent = false,
    bool streaming = false,
    required List<MessageImageReference> imageReferences,
    required Alignment imageAlignment,
    required WrapAlignment imageWrapAlignment,
    required Widget Function(MessageImageReference reference, int index)
        imageCardBuilder,
  }) {
    return MessageBody(
      data: content,
      textColor: textColor,
      onTapLink: _handleAssistantMarkdownLinkTap,
      onSecondaryTapLink: _showMarkdownLinkMenu,
      showInlineImages: false,
      streaming: streaming,
      imageAlignment: imageAlignment,
      imageWrapAlignment: imageWrapAlignment,
      shrinkToContent: shrinkToContent,
      imageCards: [
        for (final (index, reference) in imageReferences.indexed)
          imageCardBuilder(reference, index),
      ],
    );
  }

  void _showMarkdownLinkMenu(String href, Offset position) {
    if (CodexFileCitationSyntax.pathFromLink(href) case final path?) {
      _showSessionFileLinkMenu(path, position, absoluteCitation: true);
      return;
    }
    final uri = Uri.tryParse(href);
    if (uri == null) return;
    if (_markdownFilePath(href) case final path?) {
      _showSessionFileLinkMenu(path, position, fragment: uri.fragment);
      return;
    }
    final target =
        !uri.hasScheme && uri.hasAuthority ? uri.replace(scheme: 'https') : uri;
    if (!target.hasScheme || target.scheme == 'codex-file-citation') return;
    unawaited(showLinkContextMenu(
      context,
      position,
      address: target.toString(),
      openWindow:
          const {'http', 'https', 'mailto', 'tel'}.contains(target.scheme)
              ? () async {
                  final opened = await launchUrl(
                    target,
                    mode: LaunchMode.externalApplication,
                    webOnlyWindowName: '_blank',
                  );
                  if (!opened) throw StateError('Could not open link');
                }
              : null,
    ));
  }

  void _showSessionFileLinkMenu(
    String path,
    Offset position, {
    String fragment = '',
    bool absoluteCitation = false,
  }) {
    if (!mounted) return;
    final access = _sessionFileAccess(path, absoluteCitation: absoluteCitation);
    final paths = access.pathsFromProject(access.rootPath);
    const timeout = Duration(seconds: 15);
    Future<String?> loadProjectRoot() async {
      try {
        final project =
            await access.client.getProject(access.projectId!).timeout(timeout);
        return project.rootPath;
      } catch (_) {
        return null;
      }
    }

    unawaited(showLinkContextMenu(
      context,
      position,
      copyRelativePath: paths.relative != null
          ? () => paths.relative
          : access.rootPath == null
              ? () async =>
                  access.pathsFromProject(await loadProjectRoot()).relative
              : null,
      copyAbsolutePath: paths.absolute != null
          ? () => paths.absolute
          : () async {
              final absolute =
                  access.pathsFromProject(await loadProjectRoot()).absolute;
              if (absolute != null) return absolute;
              final info = await access.info().timeout(timeout);
              final resolved = info['path'];
              return resolved is String &&
                      BridgeClient.isAbsoluteFilePath(resolved)
                  ? resolved
                  : null;
            },
      openWindow: supportsDesktopWindows
          ? () {
              final location =
                  SessionPreviewDestination.forFile(access, fragment: fragment)
                      .toUri();
              return widget.openPreviewWindow?.call(location) ??
                  openDesktopWindow(location: location);
            }
          : null,
    ));
  }

  void _handleAssistantMarkdownLinkTap(String? href, {Uri? sourceDocument}) {
    final citedPath = CodexFileCitationSyntax.pathFromLink(href);
    if (citedPath != null) {
      final image = MessageImageReference.tryParse(citedPath);
      if (image != null) {
        unawaited(_showImagePreview(image));
      } else {
        unawaited(
          _showFilePreview(
            citedPath,
            followLink: sourceDocument != null,
            initialFragment: '',
            absoluteCitation: true,
          ),
        );
      }
      return;
    }
    if (sourceDocument != null && href != null) {
      final target = Uri.tryParse(href);
      if (target == null) return;
      // Resolve against the document, including nested directories and ../.
      // Conversation links without a source document still use the project root.
      href = sourceDocument.resolveUri(target).toString();
    }
    final linkUri = href == null ? null : Uri.tryParse(href);
    final path = href == null ? null : _markdownFilePath(href);
    final file = path == null
        ? null
        : _sessionFilePath(
            path,
            _client.peekProject(_session.projectId)?.rootPath,
          );
    final imageTarget = linkUri?.scheme == 'file' ? file : href;
    final reference = imageTarget == null
        ? null
        : MessageImageReference.tryParse(imageTarget);
    if (reference != null) {
      unawaited(_showImagePreview(reference));
      return;
    }

    if (file != null) {
      unawaited(
        _showFilePreview(
          file,
          followLink: sourceDocument != null,
          initialFragment: linkUri?.fragment ?? '',
        ),
      );
      return;
    }

    if (linkUri != null) unawaited(launchUrl(linkUri));
  }

  String? _markdownFilePath(String href) {
    final uri = Uri.tryParse(href);
    if (uri == null) return null;
    try {
      final String path;
      if (uri.scheme == 'file') {
        final host = uri.host == 'localhost' ? '' : uri.host;
        path = Uri(scheme: 'file', host: host, path: uri.path).toFilePath(
          windows:
              host.isNotEmpty || RegExp(r'^/[A-Za-z]:/').hasMatch(uri.path),
        );
      } else if (RegExp(r'^[A-Za-z]:[\\/]').hasMatch(href)) {
        path = '${href[0]}:${Uri.decodeComponent(uri.path)}';
      } else if (!uri.hasScheme && !uri.hasAuthority) {
        path = Uri.decodeComponent(uri.path).trim();
      } else {
        return null;
      }
      return path.isEmpty || path.contains('\u0000') ? null : path;
    } on FormatException {
      return null;
    } on UnsupportedError {
      return null;
    }
  }

  String _sessionFilePath(String path, String? root) =>
      root == null || root.isEmpty || BridgeClient.isAbsoluteFilePath(path)
          ? path
          : '${root.endsWith('/') ? root : '$root/'}$path';

  SessionFileAccess _sessionFileAccess(String path,
          {bool absoluteCitation = false}) =>
      SessionFileAccess.fromPath(
        path: path,
        client: _client,
        sessionId: _session.id,
        projectId: _session.projectId,
        rootPath: _client.peekProject(_session.projectId)?.rootPath,
        absoluteCitation: absoluteCitation,
      );

  Future<void> _showFilePreview(
    String path, {
    required bool followLink,
    required String initialFragment,
    bool absoluteCitation = false,
  }) async {
    final access = _sessionFileAccess(path, absoluteCitation: absoluteCitation);
    void openLink(String href) => _handleAssistantMarkdownLinkTap(
          href,
          sourceDocument: access.documentUri,
        );
    if (_filePreviewHost.currentState?.open(
          access: access,
          onOpenLink: openLink,
          followLink: followLink,
          initialFragment: initialFragment,
        ) ==
        true) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => SessionFilePreview(
        access: access,
        onOpenLink: openLink,
        initialFragment: initialFragment,
      ),
    );
    _restoreFilePreviewFocus();
  }

  void _restoreFilePreviewFocus() {
    if (mounted &&
        !_isMobilePlatform &&
        _pendingApproval == null &&
        ModalRoute.of(context)?.isCurrent == true) {
      _messageInputFocusNode.requestFocus();
    }
  }

  Widget _buildAssistantImageCard(
    MessageImageReference reference, {
    required String messageId,
    required List<MessageImageReference> imageReferences,
    required int imageIndex,
  }) {
    final brightness = Theme.of(context).brightness;
    return _buildImageCard(
      reference,
      messageId: messageId,
      imageReferences: imageReferences,
      imageIndex: imageIndex,
      keyPrefix: 'assistant',
      backgroundColor: AppColors.surfaceFor(brightness),
      borderColor: AppColors.outlineStrongFor(brightness),
      thumbnailBackgroundColor: AppColors.tintSurfaceFor(
        brightness,
        AppColors.signalFor(brightness),
        base: AppColors.panelFor(brightness),
        darkAlpha: 0.18,
        lightAlpha: 0.12,
      ),
    );
  }

  Widget _buildImageCard(
    MessageImageReference reference, {
    required String messageId,
    required List<MessageImageReference> imageReferences,
    required int imageIndex,
    required String keyPrefix,
    required Color backgroundColor,
    required Color borderColor,
    required Color thumbnailBackgroundColor,
    String? uploadClaim,
  }) {
    final cacheKey = _imageFileCacheKey(messageId, reference);

    return MessageMediaCard(
      key: ValueKey('$keyPrefix-media-thumbnail-$cacheKey'),
      cardKey: ValueKey('$keyPrefix-image-card-$cacheKey'),
      backgroundColor: backgroundColor,
      borderColor: borderColor,
      thumbnailBackgroundColor: thumbnailBackgroundColor,
      load: () => _readImageFile(reference, uploadClaim: uploadClaim),
      onOpen: (_) => unawaited(
        _showImagePreview(
          reference,
          messageId: messageId,
          initialIndex: imageIndex,
          imageReferences: imageReferences,
          cacheKey: cacheKey,
          uploadClaim: uploadClaim,
        ),
      ),
      buildThumbnail: (file, fileFuture) => _buildMediaThumbnail(
        reference,
        file,
        cacheKey: cacheKey,
        fileFuture: fileFuture,
      ),
    );
  }

  Widget _buildUserImageCard(
    MessageImageReference reference, {
    required String messageId,
    required List<MessageImageReference> imageReferences,
    required int imageIndex,
    required Color textColor,
    String? uploadClaim,
  }) {
    return _buildImageCard(
      reference,
      messageId: messageId,
      imageReferences: imageReferences,
      imageIndex: imageIndex,
      keyPrefix: 'user',
      backgroundColor: textColor.withValues(alpha: 0.10),
      borderColor: textColor.withValues(alpha: 0.26),
      thumbnailBackgroundColor: textColor.withValues(alpha: 0.12),
      uploadClaim: uploadClaim,
    );
  }

  void _pruneVideoFileFutures() {
    if (_videoFileFutures.isEmpty) return;
    final activeKeys = <String>{};
    for (final message in _messages) {
      for (final ref in extractMessageImageReferences(message.content)) {
        if (!ref.isRemoteUrl && !ref.isDataUri) {
          activeKeys.add(_imageFileCacheKey(message.id, ref));
        }
      }
    }
    _videoFileFutures.removeWhere((key, _) => !activeKeys.contains(key));
  }

  Future<BridgeFileResponse>? _readImageFile(MessageImageReference reference,
      {String? uploadClaim}) {
    if (BridgeClient.scopedUploadId(reference.path) case final id?) {
      return _client.readUpload(id, claim: uploadClaim);
    }
    if (reference.isRemoteUrl || reference.isDataUri) {
      return null;
    }

    return _client.readFile(
      reference.path,
      sessionId: reference.isAbsoluteLocalPath ? null : _session.id,
    );
  }

  String _imageFileCacheKey(String messageId, MessageImageReference reference) {
    return '$messageId-${reference.cardKey}';
  }

  Widget _buildMediaThumbnail(
    MessageImageReference reference,
    BridgeFileResponse? file, {
    required String cacheKey,
    Future<BridgeFileResponse>? fileFuture,
  }) {
    if (reference.isVideo) {
      return _buildVideoThumbnail(
        reference,
        cacheKey: cacheKey,
        fileFuture: fileFuture,
      );
    }

    if (reference.isDataUri) {
      final bytes = reference.dataBytes;
      if (bytes == null) {
        return const SizedBox.shrink();
      }
      if (reference.isSvg) {
        return SvgPicture.string(
          utf8.decode(bytes, allowMalformed: true),
          fit: BoxFit.cover,
        );
      }
      return Image.memory(
        bytes,
        fit: BoxFit.cover,
        errorBuilder: (context, _, __) => const SizedBox.shrink(),
      );
    }

    if (reference.isRemoteUrl) {
      _evictRemoteImageCache(reference);
      return reference.isSvg
          ? SvgPicture.network(
              reference.path,
              key: ValueKey('remote-svg-thumbnail-$cacheKey'),
              fit: BoxFit.cover,
            )
          : Image.network(
              reference.path,
              key: ValueKey('remote-image-thumbnail-$cacheKey'),
              fit: BoxFit.cover,
              errorBuilder: (context, _, __) => const SizedBox.shrink(),
            );
    }

    if (file == null) {
      return const SizedBox.shrink();
    }

    return reference.isSvg
        ? SvgPicture.string(String.fromCharCodes(file.bytes), fit: BoxFit.cover)
        : Image.memory(
            file.bytes,
            fit: BoxFit.cover,
            errorBuilder: (context, _, __) => const SizedBox.shrink(),
          );
  }

  Widget _buildVideoThumbnail(
    MessageImageReference reference, {
    required String cacheKey,
    Future<BridgeFileResponse>? fileFuture,
  }) {
    if (_supportsInlineVideoThumbnails) {
      return _VideoThumbnail(
        key: ValueKey('video-thumbnail-$cacheKey'),
        reference: reference,
        cacheKey: cacheKey,
        resolveLocalVideoFile: _resolveLocalVideoFile,
        fileFuture: reference.isRemoteUrl ? null : fileFuture,
        fallback: _buildVideoThumbnailFallback(cacheKey: cacheKey),
      );
    }

    return _buildVideoThumbnailFallback(cacheKey: cacheKey);
  }

  bool get _supportsInlineVideoThumbnails {
    if (kIsWeb) {
      return false;
    }
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  Widget _buildVideoThumbnailFallback({
    required String cacheKey,
  }) {
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                const Color(0xFF161A22),
                const Color(0xFF2A3140),
              ],
            ),
          ),
          child: const SizedBox.expand(),
        ),
        const Positioned(
          left: 6,
          top: 6,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Color(0xA6000000),
              borderRadius: BorderRadius.all(Radius.circular(999)),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                'MP4',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ),
        ),
        Align(
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.42),
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.22),
              ),
            ),
            child: Icon(
              Icons.play_arrow_rounded,
              key: ValueKey('video-thumbnail-icon-$cacheKey'),
              size: 20,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  void _evictRemoteImageCache(MessageImageReference reference) {
    if (!reference.isRemoteUrl || reference.isSvg) {
      return;
    }
    NetworkImage(reference.path).evict();
  }

  Future<void> _showImagePreview(
    MessageImageReference reference, {
    String? messageId,
    int initialIndex = 0,
    List<MessageImageReference>? imageReferences,
    String? cacheKey,
    String? uploadClaim,
  }) async {
    if (!mounted) {
      return;
    }

    if (reference.isVideo && !kIsWeb) {
      final isDesktopExternal = defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows;
      if (isDesktopExternal) {
        await _openVideoExternally(
          reference,
          messageId: messageId,
          cacheKey: cacheKey,
        );
        return;
      }
    }

    final galleryReferences =
        imageReferences ?? <MessageImageReference>[reference];
    var currentIndex =
        initialIndex.clamp(0, galleryReferences.length - 1).toInt();
    var backdropMode = _ImagePreviewBackdropMode.dark;
    final previewSessionToken =
        DateTime.now().microsecondsSinceEpoch.toString();

    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final currentReference = galleryReferences[currentIndex];
          final currentCacheKey = messageId == null
              ? cacheKey ?? currentReference.cardKey
              : _imageFileCacheKey(messageId, currentReference);
          final bridgeFileFuture =
              _readImageFile(currentReference, uploadClaim: uploadClaim);

          Widget? buildDataUriImage() {
            final bytes = currentReference.dataBytes;
            if (!currentReference.isDataUri || bytes == null) {
              return null;
            }

            if (currentReference.isSvg) {
              return SvgPicture.string(
                utf8.decode(bytes, allowMalformed: true),
                fit: BoxFit.contain,
              );
            }

            return Image.memory(
              currentReference.isAnimatedImage
                  ? Uint8List.fromList(bytes)
                  : bytes,
              key: currentReference.isAnimatedImage
                  ? ValueKey(
                      'animated-data-preview-$currentCacheKey-$previewSessionToken',
                    )
                  : null,
              fit: BoxFit.contain,
              errorBuilder: (context, _, __) {
                return _buildImagePreviewError(
                  context.l10n.imagePreviewLoadFailed,
                );
              },
            );
          }

          Widget buildFullscreenImage() {
            if (currentReference.isVideo) {
              return _SessionVideoPreview(
                key: ValueKey('video-preview-$currentCacheKey'),
                reference: currentReference,
                messageId: messageId,
                cacheKey: currentCacheKey,
                sessionId: _session.id,
                bridgeFileFuture: bridgeFileFuture,
                resolveLocalVideoFile: _resolveLocalVideoFile,
                initialMuted: appSettingsController.settings.videoPreviewMuted,
                onMutedChanged: (muted) {
                  unawaited(
                    appSettingsController.save(
                      appSettingsController.settings.copyWith(
                        videoPreviewMuted: muted,
                      ),
                    ),
                  );
                },
              );
            }

            final isSvg = currentReference.isSvg;
            final dataUriChild = buildDataUriImage();
            if (dataUriChild != null) {
              return InteractiveViewer(
                maxScale: 40,
                child: SizedBox.expand(child: dataUriChild),
              );
            }
            if (currentReference.isRemoteUrl) {
              _evictRemoteImageCache(currentReference);
              return InteractiveViewer(
                maxScale: 40,
                child: SizedBox.expand(
                  child: isSvg
                      ? SvgPicture.network(
                          currentReference.path,
                          key: ValueKey('remote-svg-preview-$currentCacheKey'),
                          fit: BoxFit.contain,
                          placeholderBuilder: (context) => const Center(
                            child: SizedBox(
                              width: 28,
                              height: 28,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        )
                      : Image.network(
                          currentReference.isAnimatedImage
                              ? _previewAnimatedRemoteUrl(
                                  currentReference.path,
                                  previewSessionToken,
                                )
                              : currentReference.path,
                          key: ValueKey(
                            'remote-image-preview-$currentCacheKey',
                          ),
                          fit: BoxFit.contain,
                          errorBuilder: (context, _, __) {
                            return _buildImagePreviewError(
                              context.l10n.imagePreviewLoadFailed,
                            );
                          },
                        ),
                ),
              );
            }

            return FutureBuilder<BridgeFileResponse>(
              future: bridgeFileFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  );
                }
                if (snapshot.hasError || !snapshot.hasData) {
                  return _buildImagePreviewError(
                    context.l10n.imagePreviewLoadFailed,
                  );
                }
                return InteractiveViewer(
                  maxScale: 40,
                  child: SizedBox.expand(
                    child: isSvg
                        ? SvgPicture.string(
                            String.fromCharCodes(snapshot.data!.bytes),
                            fit: BoxFit.contain,
                          )
                        : Image.memory(
                            currentReference.isAnimatedImage
                                ? Uint8List.fromList(snapshot.data!.bytes)
                                : snapshot.data!.bytes,
                            key: currentReference.isAnimatedImage
                                ? ValueKey(
                                    'animated-local-preview-$currentCacheKey-$previewSessionToken',
                                  )
                                : null,
                            fit: BoxFit.contain,
                            errorBuilder: (context, _, __) {
                              return _buildImagePreviewError(
                                context.l10n.imagePreviewLoadFailed,
                              );
                            },
                          ),
                  ),
                );
              },
            );
          }

          Widget buildGalleryButton({
            required bool enabled,
            required IconData icon,
            required String key,
            required VoidCallback onPressed,
          }) {
            if (galleryReferences.length <= 1) {
              return const SizedBox.shrink();
            }
            return Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
              child: IconButton(
                key: ValueKey(key),
                onPressed: enabled ? onPressed : null,
                style: ButtonStyle(
                  fixedSize: const WidgetStatePropertyAll(Size(34, 54)),
                  minimumSize: const WidgetStatePropertyAll(Size(34, 54)),
                  padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusPill),
                    ),
                  ),
                  backgroundColor: WidgetStateProperty.resolveWith((states) {
                    if (!enabled || states.contains(WidgetState.disabled)) {
                      return Colors.transparent;
                    }
                    if (states.contains(WidgetState.pressed)) {
                      return Colors.white.withValues(alpha: 0.18);
                    }
                    if (states.contains(WidgetState.hovered) ||
                        states.contains(WidgetState.focused)) {
                      return Colors.white.withValues(alpha: 0.12);
                    }
                    return Colors.transparent;
                  }),
                  foregroundColor: WidgetStatePropertyAll(
                    Colors.white.withValues(alpha: enabled ? 0.82 : 0.24),
                  ),
                  overlayColor: WidgetStatePropertyAll(
                    Colors.white.withValues(alpha: enabled ? 0.08 : 0),
                  ),
                  side: WidgetStatePropertyAll(
                    BorderSide(
                      color: Colors.white.withValues(alpha: enabled ? 0.18 : 0),
                    ),
                  ),
                ),
                icon: Icon(
                  icon,
                  size: 30,
                ),
                tooltip:
                    key.endsWith('previous') ? 'Previous image' : 'Next image',
              ),
            );
          }

          Color fullscreenBackdropColor() {
            switch (backdropMode) {
              case _ImagePreviewBackdropMode.dark:
                return const Color(0xF20F1115);
              case _ImagePreviewBackdropMode.light:
                return const Color(0xF3EEF2F6);
              case _ImagePreviewBackdropMode.checker:
                return const Color(0xF2181B21);
            }
          }

          Color stageSurfaceColor() {
            switch (backdropMode) {
              case _ImagePreviewBackdropMode.dark:
                return const Color(0xFF171B22);
              case _ImagePreviewBackdropMode.light:
                return const Color(0xFFF8FBFF);
              case _ImagePreviewBackdropMode.checker:
                return Colors.transparent;
            }
          }

          Color stageBorderColor() {
            switch (backdropMode) {
              case _ImagePreviewBackdropMode.dark:
                return Colors.white.withValues(alpha: 0.20);
              case _ImagePreviewBackdropMode.light:
                return Colors.black.withValues(alpha: 0.16);
              case _ImagePreviewBackdropMode.checker:
                return Colors.white.withValues(alpha: 0.24);
            }
          }

          List<BoxShadow> stageShadow() {
            return [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.22),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ];
          }

          Widget buildCheckerboardBackground() {
            return LayoutBuilder(
              builder: (context, constraints) {
                const cell = 24.0;
                final cols = math.max(1, (constraints.maxWidth / cell).ceil());
                final rows = math.max(1, (constraints.maxHeight / cell).ceil());
                return Column(
                  children: List.generate(rows, (row) {
                    return Expanded(
                      child: Row(
                        children: List.generate(cols, (col) {
                          final isLight = (row + col).isEven;
                          return Expanded(
                            child: ColoredBox(
                              color: isLight
                                  ? const Color(0xFFE7EBF1)
                                  : const Color(0xFFC7D0DA),
                            ),
                          );
                        }),
                      ),
                    );
                  }),
                );
              },
            );
          }

          Widget buildBackdropChip(
            _ImagePreviewBackdropMode mode,
            String label,
          ) {
            final selected = backdropMode == mode;
            return InkWell(
              key: ValueKey('image-preview-bg-$mode'),
              onTap: () => setDialogState(() {
                backdropMode = mode;
              }),
              borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.tileX,
                  vertical: AppSpacing.compact,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.14)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                  border: Border.all(
                    color: selected
                        ? Colors.white.withValues(alpha: 0.40)
                        : Colors.white.withValues(alpha: 0.18),
                  ),
                ),
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            );
          }

          return GestureDetector(
            key: const ValueKey('image-preview-fullscreen'),
            onTap: () => Navigator.of(context).pop(),
            child: ColoredBox(
              color: fullscreenBackdropColor(),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.block),
                  child: Stack(
                    children: [
                      Positioned(
                        top: 0,
                        right: 0,
                        child: Material(
                          color: Colors.transparent,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              buildBackdropChip(
                                _ImagePreviewBackdropMode.dark,
                                context.l10n.imagePreviewBgDark,
                              ),
                              const SizedBox(width: AppSpacing.compact),
                              buildBackdropChip(
                                _ImagePreviewBackdropMode.light,
                                context.l10n.imagePreviewBgLight,
                              ),
                              const SizedBox(width: AppSpacing.compact),
                              buildBackdropChip(
                                _ImagePreviewBackdropMode.checker,
                                context.l10n.imagePreviewBgChecker,
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned.fill(
                        top: 52,
                        child: Stack(
                          children: [
                            MouseRegion(
                              cursor: SystemMouseCursors.zoomOut,
                              child: Container(
                                key: const ValueKey('image-preview-surface'),
                                padding: const EdgeInsets.all(AppSpacing.block),
                                decoration: BoxDecoration(
                                  color: stageSurfaceColor(),
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusHero,
                                  ),
                                  border: Border.all(color: stageBorderColor()),
                                  boxShadow: stageShadow(),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    if (backdropMode ==
                                        _ImagePreviewBackdropMode.checker)
                                      buildCheckerboardBackground(),
                                    buildFullscreenImage(),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: Padding(
                                        padding:
                                            const EdgeInsets.only(left: 10),
                                        child: buildGalleryButton(
                                          key: 'image-preview-previous',
                                          enabled: currentIndex > 0,
                                          icon: Icons.chevron_left_rounded,
                                          onPressed: () => setDialogState(() {
                                            currentIndex -= 1;
                                          }),
                                        ),
                                      ),
                                    ),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: Padding(
                                        padding:
                                            const EdgeInsets.only(right: 10),
                                        child: buildGalleryButton(
                                          key: 'image-preview-next',
                                          enabled: currentIndex <
                                              galleryReferences.length - 1,
                                          icon: Icons.chevron_right_rounded,
                                          onPressed: () => setDialogState(() {
                                            currentIndex += 1;
                                          }),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Positioned(
                              top: 8,
                              right: 8,
                              child: Material(
                                color: Colors.black54,
                                shape: const CircleBorder(),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: () => Navigator.of(context).pop(),
                                  child: const Padding(
                                    padding: EdgeInsets.all(6),
                                    child: Icon(
                                      Icons.close,
                                      size: 18,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildImagePreviewError(String message) {
    final brightness = Theme.of(context).brightness;
    return Center(
      child: Container(
        width: double.infinity,
        padding: AppSpacing.tilePadding,
        decoration: BoxDecoration(
          color: AppColors.errorBgFor(brightness),
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          border: Border.all(color: AppColors.errorBorderFor(brightness)),
        ),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.errorTextFor(brightness),
            height: 1.4,
          ),
        ),
      ),
    );
  }

  Future<File> _resolveLocalVideoFile(
    MessageImageReference reference, {
    required String cacheKey,
    Future<BridgeFileResponse>? bridgeFileFuture,
  }) {
    if (reference.isAbsoluteLocalPath) {
      return Future<File>.value(File(reference.path));
    }

    return _videoFileFutures.putIfAbsent(cacheKey, () async {
      final fileResponse = bridgeFileFuture ?? _readImageFile(reference);
      if (fileResponse == null) {
        throw StateError('Missing local video file bytes.');
      }
      final bytes = (await fileResponse).bytes;
      final tempDir = await getTemporaryDirectory();
      final extension = reference.path.split('.').last.toLowerCase();
      final safeKey = _safePreviewFileKey(cacheKey);
      final file =
          File('${tempDir.path}/omni_code_preview_$safeKey.$extension');
      await file.writeAsBytes(bytes, flush: true);
      return file;
    });
  }

  String _safePreviewFileKey(String value) {
    return value.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
  }

  String _previewAnimatedRemoteUrl(String path, String token) {
    final uri = Uri.parse(path);
    return uri
        .replace(
          fragment: 'preview-restart-$token',
        )
        .toString();
  }

  Future<void> _openVideoExternally(
    MessageImageReference reference, {
    String? messageId,
    String? cacheKey,
  }) async {
    final uri = reference.isRemoteUrl
        ? Uri.parse(reference.path)
        : Uri.file(
            (await _resolveLocalVideoFile(
              reference,
              cacheKey: messageId == null
                  ? cacheKey ?? reference.cardKey
                  : _imageFileCacheKey(messageId, reference),
              bridgeFileFuture:
                  messageId == null ? null : _readImageFile(reference),
            ))
                .path,
          );
    await launchUrl(uri);
  }

  final _domainActivityStates = <String, DomainEntityState>{};

  String _toolMessagePreview(ChatMessage message) {
    final state = _domainActivityStates[message.id];
    // Runtime status titles are snapshots, not the current lifecycle state.
    // Keep the original event in details, but close its summary when the
    // domain marks it terminal, including after history recovery.
    if ((message.content.startsWith('[status]') ||
            message.content.startsWith('[thread]')) &&
        (state == DomainEntityState.completed ||
            state == DomainEntityState.cancelled ||
            state == DomainEntityState.failed)) {
      final kind = _parseToolMessage(message.content)?.kindLabel;
      final label = switch (state!) {
        DomainEntityState.completed => context.l10n.phaseCompleted,
        DomainEntityState.cancelled => context.l10n.sessionStatusInterrupted,
        _ => context.l10n.sessionStatusFailed,
      };
      return [if (kind != null) kind, label].join(' · ');
    }
    final payload = message.activityPayload;
    final payloadTool = payload?['tool_name'] as String?;
    if (payload != null && payloadTool != null && payloadTool.isNotEmpty) {
      final parsed = _parseToolMessage(message.content);
      final phase = parsed?.phaseLabel;
      final args = payload['args'];
      final argumentSummary = args == null
          ? ''
          : _compactToolText(
              _formatPiToolArguments(payloadTool, args, _formatToolValue),
            );
      return [
        _piToolLabel(payloadTool),
        if (phase != null && phase.isNotEmpty) phase,
        if (argumentSummary.isNotEmpty) argumentSummary,
      ].join(' · ');
    }
    final parsed = _parseToolMessage(message.content);
    if (parsed == null) {
      return _compactToolText(message.content);
    }

    final parts = <String>[parsed.kindLabel];
    if (parsed.phaseLabel != null && parsed.phaseLabel!.isNotEmpty) {
      parts.add(parsed.phaseLabel!);
    }

    final primary = parsed.primary?.trim();
    if (primary != null && primary.isNotEmpty) {
      parts.add(_compactToolText(primary));
    } else if (parsed.secondaryItems.isNotEmpty) {
      parts.add(_compactToolText(parsed.secondaryItems.first));
    }

    if (parsed.trailingNote != null && parsed.trailingNote!.isNotEmpty) {
      parts.add(parsed.trailingNote!);
    }

    return parts.join(' · ');
  }

  String _formatToolValue(Object? value) {
    if (value == null) return '';
    if (value is String) return value;
    return const JsonEncoder.withIndent('  ').convert(value);
  }

  String _toolGroupPreview(List<ChatMessage> messages) {
    final visibleMessages = messages
        .where((message) => !_isDebugToolMessage(message))
        .toList(growable: false);
    final candidates = visibleMessages.isEmpty ? messages : visibleMessages;

    for (final message in candidates.reversed) {
      if (!_isReasoningPlaceholder(message)) {
        return _toolMessagePreview(message);
      }
    }
    return _toolMessagePreview(candidates.last);
  }

  bool _isDebugToolMessage(ChatMessage message) {
    return message.content.trimLeft().startsWith('[debug:');
  }

  bool _isReasoningPlaceholder(ChatMessage message) {
    final content = message.content.trim();
    if (!content.startsWith('[reasoning]')) {
      return false;
    }
    final detail = content.substring('[reasoning]'.length).trim().toLowerCase();
    return detail == 'thinking' ||
        detail == 'complete' ||
        detail == 'summary updated';
  }

  String _compactToolText(String text) {
    final compacted = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (compacted.length <= 96) {
      return compacted;
    }
    return '${compacted.substring(0, 96)}…';
  }

  Future<void> _createSessionAndHydrate() async {
    final initializer = widget.sessionInitializer;
    if (initializer == null || !_creatingSession) return;
    if (_sessionCreationError != null) {
      setState(() => _sessionCreationError = null);
    }

    try {
      final session = await initializer();
      if (!mounted) {
        return;
      }
      setState(() {
        _session = session;
        _pendingApproval = session.pendingApproval;
        _reconcileSubmittedApprovalState();
        _creatingSession = false;
        _loadingMessages = true;
        _returnFocusToComposerAfterReply = !_isMobilePlatform;
      });
      _sessionActivity.bind(_client, session.id);
      _startDomainController();
      _handleOutboxChanged();
      _subscribeToPiExtensionEvents();
      unawaited(_loadAgentCommands());
      unawaited(_loadSessionDetail());
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _sessionCreationError = error);
    }
  }

  Future<void> _loadMessages() async {
    if (_creatingSession) {
      return;
    }
    final requestToken = ++_messageLoadRequestToken;
    final sessionId = _session.id;
    final hadExistingMessages = _messages.isNotEmpty;
    final previousHasMoreOlderMessages = _hasMoreOlderMessages;
    final previousOlderMessagesCursor = _olderMessagesCursor;
    try {
      final page = await _loadInitialMessagePage(sessionId);
      final filteredMessages = _mergeMessagesWithCachedSessionMessages(
        sessionId,
        page.messages,
      ).toList(growable: false);
      if (!mounted ||
          requestToken != _messageLoadRequestToken ||
          sessionId != _session.id) {
        return;
      }
      setState(() {
        _sessionRestoreError = null;
        _replaceMessagesFromServer(filteredMessages);
        _applyOlderPaginationState(
          page: page,
          hadExistingMessages: hadExistingMessages,
          previousHasMoreOlderMessages: previousHasMoreOlderMessages,
          previousOlderMessagesCursor: previousOlderMessagesCursor,
        );
        _loadingMessages = false;
      });
      _jumpToBottom();
      _scheduleAutoBackfillHistoryIfNeeded();
      unawaited(_markVisibleBridgeReplyRead());
    } catch (error) {
      if (!mounted ||
          requestToken != _messageLoadRequestToken ||
          sessionId != _session.id) {
        return;
      }
      setState(() {
        _loadingMessages = false;
        _speechError = context.l10n.loadMessagesFailed('$error');
      });
    }
  }

  Future<void> _markVisibleBridgeReplyRead() async {
    if (!mounted ||
        !_appInForeground ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    unawaited(
        notificationService.cancelSessionActivityNotifications(_session.id));
    if (_session.unreadCount == 0 || _messages.isEmpty) {
      return;
    }
    final latestAssistant = _lastMatchingMessage(
      (message) =>
          message.role == MessageRole.assistant &&
          message.content.trim().isNotEmpty,
    );
    if (latestAssistant == null) {
      return;
    }
    final sessionId = _session.id;
    final previousUnreadCount = _session.unreadCount;
    final generation = ++_readStateUpdateGeneration;
    setState(() {
      _session = _session.copyWith(unreadCount: 0);
    });
    _syncSessionSummaryCache();
    try {
      await _client.markDomainSessionRead(sessionId);
    } catch (_) {
      if (mounted &&
          generation == _readStateUpdateGeneration &&
          sessionId == _session.id &&
          _session.unreadCount == 0) {
        setState(() {
          _session = _session.copyWith(unreadCount: previousUnreadCount);
        });
        _syncSessionSummaryCache();
      }
    }
  }

  Future<MessageListPage> _loadInitialMessagePage(String sessionId) async {
    var page = await _client.listMessagesPage(
      sessionId,
      limit: _messagePageLimit,
    );
    final messages = _messagesForSession(
      sessionId,
      page.messages,
    ).toList(growable: true);
    var hasMore = page.hasMore;
    var cursor = page.nextCursor;
    var fetchedPages = 1;
    var olderHistoryAvailable = hasMore;
    String? olderCursor = cursor;

    if (_hasRenderableMessages(messages) &&
        hasMore &&
        cursor != null &&
        fetchedPages < 3) {
      final probeCursor = cursor;
      final probePage = await _client.listMessagesPage(
        sessionId,
        limit: _messagePageLimit,
        afterId: probeCursor,
      );
      final probeMessages = _messagesForSession(sessionId, probePage.messages)
          .toList(growable: false);
      fetchedPages += 1;
      if (_containsNewerMessages(messages, probeMessages)) {
        olderHistoryAvailable = true;
        olderCursor = messages.isEmpty ? null : messages.first.id;
        page = probePage;
        messages
          ..clear()
          ..addAll(probeMessages);
        hasMore = probePage.hasMore;
        cursor = probePage.nextCursor;

        while (hasMore && cursor != null && fetchedPages < 3) {
          final previousCursor = cursor;
          page = await _client.listMessagesPage(
            sessionId,
            limit: _messagePageLimit,
            afterId: cursor,
          );
          final nextMessages = _messagesForSession(sessionId, page.messages)
              .toList(growable: false);
          fetchedPages += 1;
          if (page.messages.isEmpty && page.nextCursor == previousCursor) {
            break;
          }
          olderHistoryAvailable = true;
          olderCursor = messages.isEmpty ? olderCursor : messages.first.id;
          messages
            ..clear()
            ..addAll(nextMessages);
          hasMore = page.hasMore;
          cursor = page.nextCursor;
        }
      }
    }

    while (!_hasRenderableMessages(messages) &&
        olderHistoryAvailable &&
        olderCursor != null &&
        fetchedPages < 3) {
      final previousCursor = olderCursor;
      page = await _client.listMessagesPage(
        sessionId,
        limit: _messagePageLimit,
        beforeId: olderCursor,
      );
      final olderMessages =
          _messagesForSession(sessionId, page.messages).toList(growable: false);
      fetchedPages += 1;
      messages.insertAll(0, olderMessages);
      olderHistoryAvailable = page.hasMore;
      olderCursor = page.nextCursor;
      if (page.messages.isEmpty && olderCursor == previousCursor) {
        break;
      }
    }

    if (_hasRenderableMessages(messages) &&
        olderHistoryAvailable &&
        messages.length > _initialVisibleMessageLimit) {
      final trimCount = messages.length - _initialVisibleMessageLimit;
      olderCursor = messages[trimCount].id;
      messages.removeRange(0, trimCount);
    }

    return MessageListPage(
      messages: messages,
      hasMore: olderHistoryAvailable,
      nextCursor: olderCursor,
    );
  }

  bool _containsNewerMessages(
    List<ChatMessage> currentPage,
    List<ChatMessage> nextPage,
  ) {
    if (currentPage.isEmpty || nextPage.isEmpty) {
      return false;
    }
    final currentNewest = currentPage
        .map((message) => message.createdAt)
        .reduce((left, right) => left.isAfter(right) ? left : right);
    final nextNewest = nextPage
        .map((message) => message.createdAt)
        .reduce((left, right) => left.isAfter(right) ? left : right);
    return nextNewest.isAfter(currentNewest);
  }

  bool _hasRenderableMessages(Iterable<ChatMessage> messages) {
    return messages.any((message) => message.role != MessageRole.system);
  }

  Iterable<ChatMessage> _messagesForSession(
    String sessionId,
    Iterable<ChatMessage> messages,
  ) {
    return messages.where((message) => message.sessionId == sessionId);
  }

  Iterable<ChatMessage> _mergeMessagesWithCachedSessionMessages(
    String sessionId,
    Iterable<ChatMessage> serverMessages,
  ) {
    final merged = <String, ChatMessage>{
      for (final message in _client.peekSessionMessages(sessionId) ?? const [])
        message.id: message,
    };
    for (final message in _messagesForSession(sessionId, serverMessages)) {
      final cached = merged[message.id];
      merged[message.id] = cached == null
          ? message
          : _preserveStreamingAssistantContent(
              existing: cached,
              incoming: message,
            );
    }
    return _mergeMessages(merged.values);
  }

  void _cacheCurrentSessionMessages() {
    _client.cacheSessionMessages(_session.id, _messages);
  }

  void _scheduleStreamingMessageCache() {
    _streamingMessageCacheDebounce?.cancel();
    _streamingMessageCacheDebounce = Timer(
      const Duration(milliseconds: 200),
      () {
        _streamingMessageCacheDebounce = null;
        if (mounted) {
          _cacheCurrentSessionMessages();
        }
      },
    );
  }

  void _flushStreamingMessageCache() {
    final hadPendingWrite = _streamingMessageCacheDebounce != null;
    _streamingMessageCacheDebounce?.cancel();
    _streamingMessageCacheDebounce = null;
    if (hadPendingWrite && _messages.isNotEmpty) {
      _cacheCurrentSessionMessages();
    }
  }

  void _replaceMessagesFromServer(Iterable<ChatMessage> serverMessages) {
    final incomingServerMessages = _session.status == SessionStatus.running
        ? _withoutActiveStreamingTurnServerMessages(serverMessages)
        : serverMessages;
    final serverList = incomingServerMessages.map((serverMessage) {
      final existingIndex = _messages.indexWhere(
        (message) => message.id == serverMessage.id,
      );
      if (existingIndex < 0) {
        return serverMessage;
      }
      return _preserveStreamingAssistantContent(
        existing: _messages[existingIndex],
        incoming: serverMessage,
      );
    }).toList(growable: true);
    final resolvedTransientMessageIds =
        _resolvedTransientLiveMessageIds(serverList);
    final preservedLocalMessages = <ChatMessage>[];
    for (final message in _messages) {
      if (resolvedTransientMessageIds.contains(message.id)) {
        continue;
      }
      if (_localMessageStates.containsKey(message.id)) {
        final serverIndex = _matchingServerUserForPendingLocalMessageIndex(
          serverList,
          message,
        );
        if (serverIndex >= 0) {
          final serverMessage = serverList[serverIndex];
          serverList[serverIndex] = serverMessage.copyWith(
            createdAt: message.createdAt.isBefore(serverMessage.createdAt)
                ? message.createdAt
                : serverMessage.createdAt,
          );
          _localMessageStates.remove(message.id);
          continue;
        }
        preservedLocalMessages.add(message);
        continue;
      }
      if (serverList.any((serverMessage) => serverMessage.id == message.id)) {
        continue;
      }
      final equivalentIndex = serverList.indexWhere(
        (serverMessage) => _messagesAreEquivalentForMerge(
          serverMessage,
          message,
          existingContext: serverList,
          incomingContext: _messages,
        ),
      );
      if (equivalentIndex >= 0) {
        serverList[equivalentIndex] = _preferredEquivalentLiveMessage(
          serverList[equivalentIndex],
          message,
        );
        continue;
      }
      preservedLocalMessages.add(message);
    }
    _messages
      ..clear()
      ..addAll(_mergeMessages([...serverList, ...preservedLocalMessages]));
    _reindexMessages();
    for (final messageId in resolvedTransientMessageIds) {
      _streamingAssistantMessageIds.remove(messageId);
      _transientLiveMessageTurnUserIds.remove(messageId);
    }
    _pruneVideoFileFutures();
    _cacheCurrentSessionMessages();
  }

  Iterable<ChatMessage> _withoutActiveStreamingTurnServerMessages(
    Iterable<ChatMessage> serverMessages,
  ) {
    final activeTurnUserIds = _transientLiveMessageTurnUserIds.entries
        .where((entry) => _streamingAssistantMessageIds.contains(entry.key))
        .map((entry) => entry.value)
        .toSet();
    if (activeTurnUserIds.isEmpty) {
      return serverMessages;
    }

    final filtered = <ChatMessage>[];
    String? currentTurnUserId;
    for (final message in serverMessages) {
      if (message.role == MessageRole.user) {
        currentTurnUserId = message.id;
        filtered.add(message);
        continue;
      }
      if (currentTurnUserId != null &&
          activeTurnUserIds.contains(currentTurnUserId) &&
          (message.role == MessageRole.assistant ||
              message.role == MessageRole.system)) {
        continue;
      }
      filtered.add(message);
    }
    return filtered;
  }

  Set<String> _resolvedTransientLiveMessageIds(
    List<ChatMessage> serverMessages,
  ) {
    return resolveTransientLiveMessageIdsForServerRefresh(
      isSessionRunning: _session.status == SessionStatus.running,
      transientMessageTurnUserIds: _transientLiveMessageTurnUserIds,
      liveMessages: _messages,
      serverMessages: serverMessages,
      contentsAreEquivalent: (existing, incoming) =>
          existing.trim() == incoming.trim() && existing.trim().isNotEmpty,
    );
  }

  void _markTransientLiveMessage(String messageId) {
    for (final message in _messages.reversed) {
      if (message.role == MessageRole.user) {
        _transientLiveMessageTurnUserIds[messageId] = message.id;
        return;
      }
    }
  }

  int _matchingServerUserForPendingLocalMessageIndex(
    List<ChatMessage> serverMessages,
    ChatMessage localMessage,
  ) {
    if (localMessage.role != MessageRole.user ||
        localMessage.content.trim().isEmpty) {
      return -1;
    }
    return serverMessages.indexWhere(
      (serverMessage) =>
          serverMessage.role == MessageRole.user &&
          serverMessage.sessionId == localMessage.sessionId &&
          serverMessage.content == localMessage.content,
    );
  }

  void _applyOlderPaginationState({
    required MessageListPage page,
    required bool hadExistingMessages,
    required bool previousHasMoreOlderMessages,
    required String? previousOlderMessagesCursor,
  }) {
    if (hadExistingMessages) {
      _hasMoreOlderMessages = previousHasMoreOlderMessages;
      _olderMessagesCursor = previousOlderMessagesCursor;
      return;
    }
    _hasMoreOlderMessages = page.hasMore;
    _olderMessagesCursor = page.nextCursor;
  }

  void _appendOrUpdateMessage(ChatMessage message) {
    final currentMessages = List<ChatMessage>.of(_messages);
    _messages
      ..clear()
      ..addAll(_mergeMessages([...currentMessages, message]));
    _reindexMessages();
    _pruneVideoFileFutures();
    _cacheCurrentSessionMessages();
  }

  List<ChatMessage> _mergeMessages(Iterable<ChatMessage> messages) {
    final dedupedById = <String, ChatMessage>{};
    for (final message in messages) {
      final existing = dedupedById[message.id];
      if (existing == null || _preferIncomingMessage(existing, message)) {
        dedupedById[message.id] = message;
      }
    }
    final merged = dedupedById.values.toList(growable: false);
    merged.sort(_compareMessages);
    return merged;
  }

  bool _messagesAreEquivalentForMerge(
    ChatMessage existing,
    ChatMessage incoming, {
    required List<ChatMessage> existingContext,
    required List<ChatMessage> incomingContext,
  }) {
    if (existing.id == incoming.id ||
        existing.role == MessageRole.system ||
        existing.role != incoming.role ||
        existing.sessionId != incoming.sessionId ||
        !_messageContentsAreEquivalent(
          incoming.role,
          existing.content,
          incoming.content,
        )) {
      return false;
    }
    if (existing.role == MessageRole.assistant &&
        !_messagesShareTurnAnchor(
          existing,
          incoming,
          existingContext: existingContext,
          incomingContext: incomingContext,
        )) {
      return false;
    }
    if (existing.id.startsWith('local-') || incoming.id.startsWith('local-')) {
      return true;
    }
    final secondsApart =
        existing.createdAt.difference(incoming.createdAt).inSeconds.abs();
    return secondsApart <= 600;
  }

  bool _messagesShareTurnAnchor(
    ChatMessage existing,
    ChatMessage incoming, {
    required List<ChatMessage> existingContext,
    required List<ChatMessage> incomingContext,
  }) {
    final existingUser = _nearestUserBeforeMessage(existingContext, existing);
    final incomingUser = _nearestUserBeforeMessage(incomingContext, incoming);
    if (existingUser == null || incomingUser == null) {
      return false;
    }
    return existingUser.sessionId == incomingUser.sessionId &&
        _messageContentsAreEquivalent(
          MessageRole.user,
          existingUser.content,
          incomingUser.content,
        );
  }

  ChatMessage? _nearestUserBeforeMessage(
    List<ChatMessage> messages,
    ChatMessage target,
  ) {
    ChatMessage? latestUser;
    for (final message in messages) {
      if (message.id == target.id) {
        return latestUser;
      }
      if (message.role == MessageRole.user) {
        latestUser = message;
      }
    }
    return null;
  }

  bool _preferIncomingMessage(ChatMessage existing, ChatMessage incoming) {
    if (existing.role == MessageRole.assistant &&
        incoming.role == MessageRole.assistant &&
        existing.content.trim().length != incoming.content.trim().length &&
        _messageContentsAreEquivalent(
          MessageRole.assistant,
          existing.content,
          incoming.content,
        )) {
      return incoming.content.trim().length > existing.content.trim().length;
    }
    final createdAtComparison =
        incoming.createdAt.compareTo(existing.createdAt);
    if (createdAtComparison != 0) {
      return createdAtComparison > 0;
    }
    if (incoming.content.length != existing.content.length) {
      return incoming.content.length > existing.content.length;
    }
    return incoming.id.compareTo(existing.id) >= 0;
  }

  int _compareMessages(ChatMessage a, ChatMessage b) {
    final createdAtComparison = a.createdAt.compareTo(b.createdAt);
    if (createdAtComparison != 0) {
      return createdAtComparison;
    }
    return a.id.compareTo(b.id);
  }

  DateTime _createdAtForLiveAssistantEvent({DateTime? existingCreatedAt}) {
    var createdAt = DateTime.now();
    if (existingCreatedAt != null && existingCreatedAt.isAfter(createdAt)) {
      createdAt = existingCreatedAt;
    }
    for (final message in _messages) {
      final nextCreatedAt = message.createdAt.add(
        const Duration(microseconds: 1),
      );
      if (nextCreatedAt.isAfter(createdAt)) {
        createdAt = nextCreatedAt;
      }
    }
    return createdAt;
  }

  ChatMessage? _firstMatchingMessage(bool Function(ChatMessage message) test) {
    for (final message in _messages) {
      if (test(message)) {
        return message;
      }
    }
    return null;
  }

  ChatMessage? _lastMatchingMessage(bool Function(ChatMessage message) test) {
    for (var index = _messages.length - 1; index >= 0; index -= 1) {
      final message = _messages[index];
      if (test(message)) {
        return message;
      }
    }
    return null;
  }

  Future<void> _restoreSessionAfterResume() async {
    if (_creatingSession) {
      return;
    }
    if (_restoringSession) {
      return;
    }
    _restoringSession = true;
    final restoringSessionId = _session.id;
    try {
      final shouldAutoScroll = _isNearBottom();
      await _domainController?.recover();
      if (!mounted || restoringSessionId != _session.id) {
        return;
      }
      setState(() {
        _sessionRestoreError = null;
        _loadingMessages = false;
        _reconcileSubmittedApprovalState();
      });
      unawaited(_refreshSessionSummaryAfterRestore(restoringSessionId));
      if (shouldAutoScroll) {
        _jumpToBottom();
      }
      if (_callModeEnabled) {
        unawaited(_maybeResumeCallModeListening());
      }
      unawaited(_loadSessionDetail());
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _sessionRestoreError = '$error';
      });
    } finally {
      _restoringSession = false;
      if (mounted && _session.id == restoringSessionId) {
        _replayBridgeEventsReceivedDuringRestore();
      } else {
        _pendingBridgeEventsDuringRestore.clear();
      }
    }
  }

  Future<void> _refreshSessionSummaryAfterRestore(String sessionId) async {
    try {
      final sessions = await _client.listProjectSessions(
        _session.projectId,
        forceRefresh: true,
      );
      if (!mounted || sessionId != _session.id) {
        return;
      }
      final refreshedSession = sessions
          .where((session) => session.id == sessionId)
          .cast<SessionSummary?>()
          .firstWhere((_) => true, orElse: () => null);
      if (refreshedSession == null) {
        return;
      }
      setState(() {
        _pendingApproval = refreshedSession.pendingApproval;
        _session = refreshedSession;
        _reconcileSubmittedApprovalState();
      });
    } catch (_) {
      // Message recovery remains usable when refreshing its summary fails.
    }
  }

  void _replayBridgeEventsReceivedDuringRestore() {
    if (_pendingBridgeEventsDuringRestore.isEmpty) {
      return;
    }
    final pendingEvents = List<Map<String, dynamic>>.of(
      _pendingBridgeEventsDuringRestore,
    );
    _pendingBridgeEventsDuringRestore.clear();
    for (final event in pendingEvents) {
      _handleBridgeEvent(event);
    }
  }

  void _handleBridgeEvent(Map<String, dynamic> event) {
    final data = event['data'] as Map<String, dynamic>;
    final type = data['type'] as String?;
    final payload = data['payload'] as Map<String, dynamic>?;

    if (!mounted || type == null || payload == null) {
      return;
    }

    switch (type) {
      case 'session_diff':
        final turnId = _activeTurnId;
        if (turnId == null) {
          return;
        }
        final diff = _SessionDiffEntry.fromJson(payload, turnId: turnId);
        setState(() {
          _diffRevision += 1;
          final existingIndex = _sessionDiffs.indexWhere(
            (item) =>
                item.turnId == diff.turnId && _diffKey(item) == _diffKey(diff),
          );
          if (existingIndex >= 0) {
            _sessionDiffs[existingIndex] = diff;
          } else {
            _sessionDiffs.add(diff);
          }
        });
        _maybeAutoScrollToBottom();
        break;
      case 'sync_required':
        unawaited(_domainController?.recover());
        break;
      case 'session_snapshot':
        setState(() {
          _session = SessionSummary.fromJson(payload);
          _pendingApproval = _session.pendingApproval;
          _reconcileSubmittedApprovalState();
        });
        _client.syncSessionSummary(_session, authoritative: true);
        unawaited(_markVisibleBridgeReplyRead());
        _maybeAutoScrollToBottom();
        break;
      case 'session_status':
        final status = parseSessionStatus(payload['status'] as String);
        final statusError = status == SessionStatus.failed
            ? (payload['error_message'] as String? ??
                payload['error'] as String?)
            : null;
        setState(() {
          _session = _session.copyWith(
            status: status,
            updatedAt: DateTime.now(),
            errorMessage: statusError,
          );
          if (status != SessionStatus.awaitingApproval) {
            _pendingApproval = null;
          }
          _reconcileSubmittedApprovalState();
        });
        _syncComposerFocusForSessionStatus(status);
        _syncSessionSummaryCache();
        final latestAssistantMessage = _lastMatchingMessage(
          (item) => item.role == MessageRole.assistant,
        );
        var startedPlayback = false;
        if (latestAssistantMessage != null) {
          startedPlayback = _maybeAutoSpeakAssistantMessage(
            latestAssistantMessage.id,
          );
          _maybeNotifyAssistantMessage(latestAssistantMessage.id);
        }
        if (_callModeEnabled &&
            !startedPlayback &&
            status != SessionStatus.running) {
          unawaited(_maybeResumeCallModeListening());
        }
        break;
      case 'message_created':
        final shouldAutoScroll = _isNearBottom();
        var message = ChatMessage.fromJson(payload);
        if (message.sessionId != _session.id) {
          return;
        }
        if (_session.status == SessionStatus.running &&
            (message.role == MessageRole.assistant ||
                message.role == MessageRole.system)) {
          _markTransientLiveMessage(message.id);
          if (message.role == MessageRole.assistant) {
            _streamingAssistantMessageIds.add(message.id);
          }
        }
        setState(() {
          _localMessageStates.remove(message.id);
          if (message.role == MessageRole.system) {
            final turnId = _activeTurnId;
            if (turnId != null) {
              _unreadToolCounts.update(
                turnId,
                (value) => value + 1,
                ifAbsent: () => 1,
              );
            }
          }
          final index = _messageIndex(message.id);
          if (index >= 0) {
            message = _preserveStreamingAssistantContent(
              existing: _messages[index],
              incoming: message,
            );
            _appendOrUpdateMessage(message);
          } else if (message.role == MessageRole.user) {
            final localIndex = _matchingPendingLocalMessageIndex(message);
            if (localIndex >= 0) {
              final localMessageId = _messages[localIndex].id;
              _localMessageStates.remove(localMessageId);
              _replaceMessageAt(localIndex, message);
            } else {
              final duplicateIndex = _matchingEquivalentLiveMessageIndex(
                message,
              );
              if (duplicateIndex >= 0) {
                _replaceMessageAt(
                  duplicateIndex,
                  _preferredEquivalentLiveMessage(
                    _messages[duplicateIndex],
                    message,
                  ),
                );
              } else {
                _appendOrUpdateMessage(message);
              }
            }
          } else {
            final activeReplyIndex =
                _matchingActiveAssistantReplyIndex(message);
            final duplicateIndex = activeReplyIndex >= 0
                ? activeReplyIndex
                : _matchingEquivalentLiveMessageIndex(message);
            if (duplicateIndex >= 0) {
              message = _preserveStreamingAssistantContent(
                existing: _messages[duplicateIndex],
                incoming: message,
              );
              _replaceMessageAt(
                duplicateIndex,
                _preferredEquivalentLiveMessage(
                  _messages[duplicateIndex],
                  message,
                ),
              );
            } else {
              _appendOrUpdateMessage(message);
            }
          }
          if (message.role != MessageRole.system) {
            _session = _session.copyWith(
              updatedAt: message.createdAt,
              lastMessagePreview: message.content,
            );
          }
        });
        if (message.role != MessageRole.system) {
          _syncSessionSummaryCache();
        }
        if (message.role == MessageRole.assistant) {
          _maybeAutoSpeakAssistantMessage(message.id);
          _maybeNotifyAssistantMessage(message.id);
          _scheduleRefreshSessionSummary();
          unawaited(_markVisibleBridgeReplyRead());
        }
        if (shouldAutoScroll) {
          _animateToBottom();
        }
        break;
      case 'message_snapshot':
        final shouldAutoScroll = _isNearBottom();
        final messageId = payload['message_id'] as String;
        final content = payload['content'] as String;
        _markTransientLiveMessage(messageId);
        setState(() {
          _streamingAssistantMessageIds.add(messageId);
          final index = _messageIndex(messageId);
          if (index >= 0) {
            _replaceMessageAt(
                index, _messages[index].copyWith(content: content));
          } else {
            _appendOrUpdateMessage(
              ChatMessage(
                id: messageId,
                sessionId: _session.id,
                role: MessageRole.assistant,
                content: content,
                createdAt: _createdAtForLiveAssistantEvent(),
              ),
            );
          }
        });
        _scheduleStreamingMessageCache();
        _maybeAutoSpeakAssistantMessage(messageId);
        _maybeNotifyAssistantMessage(messageId);
        if (shouldAutoScroll) {
          _jumpToBottom();
        }
        break;
      case 'message_delta':
        final shouldAutoScroll = _isNearBottom();
        final messageId = payload['message_id'] as String;
        final delta = payload['delta'] as String;
        _markTransientLiveMessage(messageId);
        setState(() {
          _streamingAssistantMessageIds.add(messageId);
          final index = _messageIndex(messageId);
          if (index >= 0) {
            final nextContent = _mergeAssistantStreamContent(
              existing: _messages[index].content,
              incoming: delta,
            );
            _replaceMessageAt(
              index,
              _messages[index].copyWith(content: nextContent),
            );
          } else {
            _appendOrUpdateMessage(
              ChatMessage(
                id: messageId,
                sessionId: _session.id,
                role: MessageRole.assistant,
                content: delta,
                createdAt: _createdAtForLiveAssistantEvent(),
              ),
            );
          }
        });
        _scheduleStreamingMessageCache();
        _maybeAutoSpeakAssistantMessage(messageId);
        _maybeNotifyAssistantMessage(messageId);
        if (shouldAutoScroll) {
          _jumpToBottom();
        }
        break;
      case 'agent_error':
        final errorMessage = payload['message'] as String;
        setState(() {
          _speechError = errorMessage;
          _session = _session.copyWith(
            errorMessage: errorMessage,
            updatedAt: DateTime.now(),
          );
        });
        _syncSessionSummaryCache();
        break;
      case 'approval_requested':
        final requestPayload = payload['request'] is Map<String, dynamic>
            ? payload['request'] as Map<String, dynamic>
            : payload;
        final approval = ApprovalRequest.fromJson(
          requestPayload,
        );
        setState(() {
          _pendingApproval = approval;
          _session = _session.copyWith(
            status: SessionStatus.awaitingApproval,
            updatedAt: DateTime.now(),
            pendingApproval: approval,
          );
          _reconcileSubmittedApprovalState();
        });
        _syncSessionSummaryCache();
        _announcePendingApproval(approval);
        break;
      case 'approval_resolved':
        final resolvedRequestId = payload['request_id'] as String?;
        if (resolvedRequestId != null &&
            _pendingApproval != null &&
            _pendingApproval!.requestId != resolvedRequestId) {
          break;
        }
        setState(() {
          _pendingApproval = null;
          _session = _session.copyWith(
            status: SessionStatus.running,
            updatedAt: DateTime.now(),
            clearPendingApproval: true,
          );
          _submittedApprovalRequestId = null;
          _submittingApproval = false;
          _submittingApprovalChoice = null;
        });
        _syncSessionSummaryCache();
        _requestComposerFocusWhileActiveTurnAfterFrame();
        break;
      case 'pi_extension_ui_requested':
      case 'pi_ui_requested':
        final requestPayload = payload['request'] is Map<String, dynamic>
            ? payload['request'] as Map<String, dynamic>
            : payload;
        final request = PiExtensionUiRequest.fromJson(requestPayload);
        if (!_settledOrSubmittedQuestions.contains(request.requestId) &&
            _handledPiUiRequestIds.add(request.requestId)) {
          unawaited(_showPiExtensionUi(request));
        }
        break;
      case 'pi_extension_ui_resolved':
      case 'pi_ui_resolved':
        final requestId = '${payload['request_id']}';
        _handledPiUiRequestIds.remove(requestId);
        final route = _piUiDialogRoutes.remove(requestId);
        if (route != null && route.isActive) {
          route.navigator?.removeRoute(route);
        }
        break;
      case 'pi_extension_commands_updated':
      case 'pi_commands_updated':
        final rawCommands = payload['commands'];
        if (rawCommands is! List) break;
        final pluginCommands = rawCommands
            .whereType<Map<String, dynamic>>()
            .map((item) => AgentCommand.fromJson({...item, 'agent_id': 'pi'}))
            .where((item) => item.name.isNotEmpty)
            .toList(growable: false);
        _setPiExtensionCommands(pluginCommands);
        break;
    }
  }

  Future<void> _showPiExtensionUi(PiExtensionUiRequest request) async {
    final sessionId = _session.id;
    Object? value;
    var cancelled = false;
    try {
      final type = request.payload['type'];
      final method =
          type == 'codex_request_user_input' || type == 'agent_question'
              ? 'question'
              : request.method
                  .replaceAllMapped(
                    RegExp(r'[A-Z]'),
                    (match) => '_${match.group(0)!.toLowerCase()}',
                  )
                  .toLowerCase();
      switch (method) {
        case 'notify':
        case 'notification':
        case 'set_status':
        case 'set_title':
        case 'set_widget':
        case 'spinner':
        case 'show_spinner':
        case 'progress':
          if (!mounted) return;
          final message =
              '${request.payload['message'] ?? request.payload['text'] ?? request.payload['label'] ?? request.payload['title'] ?? ''}'
                  .trim();
          if (message.isNotEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              AppSnackBar(
                  isError: ['error', 'warning'].contains(
                      request.payload['level'] ??
                          request.payload['severity'] ??
                          request.payload['type']),
                  content: Text(message)),
            );
          }
          value = true;
          break;
        case 'dismiss':
          value = true;
          break;
        case 'set_editor_text':
          final nextText =
              '${request.payload['text'] ?? request.payload['value'] ?? ''}';
          _controller
            ..text = nextText
            ..selection = TextSelection.collapsed(offset: nextText.length);
          value = true;
          break;
        case 'get_editor_text':
          value = _controller.displayText;
          break;
        case 'get_theme':
          value = Theme.of(context).brightness.name;
          break;
        case 'get_all_themes':
          value = const ['light', 'dark'];
          break;
        case 'set_theme':
          value = const {
            'success': false,
            'error': 'Theme switching is not supported'
          };
          break;
        case 'confirm':
          value = await _showPiConfirm(request);
          cancelled = value == null;
          break;
        case 'select':
          value = await _showPiSelect(request);
          cancelled = value == null;
          break;
        case 'input':
        case 'editor':
          value = await _showPiTextInput(request);
          cancelled = value == null;
          break;
        case 'question':
          value = await _showPiUiDialog<Object?>(
            request: request,
            barrierDismissible: false,
            builder: (_) => AgentQuestionDialog(payload: request.payload),
          );
          cancelled = value == null;
          break;
        case 'mcp_elicitation':
          value = await _showPiUiDialog<Object?>(
            request: request,
            barrierDismissible: false,
            builder: (_) => McpElicitationDialog(
              params: request.payload,
              source: request.extensionId == 'acp' ? 'ACP' : 'MCP',
            ),
          );
          cancelled = value == null;
          break;
        case 'custom':
          value = await _showPiConfirm(request);
          cancelled = value == null;
          break;
        default:
          cancelled = true;
          break;
      }
      if (!mounted ||
          _session.id != sessionId ||
          !_handledPiUiRequestIds.contains(request.requestId)) {
        return;
      }
      final domain = _domainController?.state;
      final activeId = domain?.session.activeTurnId;
      final cursor = domain?.agUiCursor;
      final representedInTurn = domain?.turns.any((turn) =>
              turn.id == activeId &&
              turn.segments.any((segment) => segment.activities.any(
                  (activity) =>
                      activity.kind == DomainActivityKind.question &&
                      activity.payload['request_id'] == request.requestId))) ==
          true;
      final codexQuestion = request.extensionId == 'codex-app-server' ||
          request.extensionId == 'codex-mcp';
      final questions = request.payload['questions'];
      final hasSecret = questions is List &&
          questions
              .whereType<Map>()
              .any((question) => question['isSecret'] == true);
      if (domain?.supportsDurableAnswer == true &&
          !hasSecret &&
          request.payload['isBlocking'] != false &&
          activeId != null &&
          cursor != null &&
          (representedInTurn || codexQuestion)) {
        final key =
            (activeId, request.requestId, jsonEncode([value, cancelled]));
        final id = _answerCommandIds.putIfAbsent(key, const Uuid().v4);
        final receipt = await _client
            .submitDomainAnswer(
              sessionId,
              activeId,
              request.requestId,
              id,
              AgUiCursor.parse(cursor).epoch,
              value: value,
              cancelled: cancelled,
            )
            .timeout(const Duration(seconds: 15));
        if (mounted &&
            _session.id == sessionId &&
            (receipt['status'] == 'rejected' ||
                receipt['status'] == 'expired')) {
          _answerCommandIds.remove(key);
          setState(() => _speechError = receipt['reason']?.toString() ??
              context.l10n.sessionAnswerRejected);
        }
        unawaited(_domainController?.recover());
      } else {
        await _client.submitPiExtensionUiResponse(sessionId, request.requestId,
            value: value, cancelled: cancelled);
      }
    } catch (_) {
      if (mounted && _session.id == sessionId) {
        unawaited(_domainController?.recover());
      }
    } finally {
      _handledPiUiRequestIds.remove(request.requestId);
    }
  }

  Future<T?> _showPiUiDialog<T>({
    required PiExtensionUiRequest request,
    required WidgetBuilder builder,
    bool barrierDismissible = true,
  }) async {
    if (!mounted || !_handledPiUiRequestIds.contains(request.requestId)) {
      return null;
    }
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<Object?>(
      context: context,
      builder: builder,
      barrierDismissible: barrierDismissible,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
    );
    _piUiDialogRoutes[request.requestId] = route;
    try {
      return (await navigator.push(route)) as T?;
    } finally {
      if (identical(_piUiDialogRoutes[request.requestId], route)) {
        _piUiDialogRoutes.remove(request.requestId);
      }
    }
  }

  Future<Object?> _showPiConfirm(PiExtensionUiRequest request) async {
    if (!mounted) return null;
    final payload = request.payload;
    final title = '${payload['title'] ?? request.extensionId ?? 'Pi plugin'}';
    final message = '${payload['message'] ?? payload['description'] ?? ''}';
    final isCapability = payload.containsKey('capability') ||
        payload.containsKey('permission') ||
        payload['persist'] != null;
    return _showPiUiDialog<Object?>(
      request: request,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: message.trim().isEmpty ? null : SelectableText(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(dialogContext.l10n.reject),
          ),
          if (isCapability)
            TextButton(
              onPressed: () => Navigator.pop(
                dialogContext,
                const {'allow': true, 'persist': true},
              ),
              child: Text(dialogContext.l10n.alwaysAllow),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              isCapability ? const {'allow': true, 'persist': false} : true,
            ),
            child: Text(dialogContext.l10n.approve),
          ),
        ],
      ),
    );
  }

  Future<Object?> _showPiSelect(PiExtensionUiRequest request) async {
    if (!mounted) return null;
    final rawOptions = request.payload['options'];
    final options = rawOptions is List ? rawOptions : const [];
    return _showPiUiDialog<Object?>(
      request: request,
      builder: (dialogContext) => SimpleDialog(
        title: Text(
            '${request.payload['title'] ?? request.extensionId ?? 'Pi plugin'}'),
        children: [
          for (final option in options)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(
                dialogContext,
                option is Map ? option['value'] ?? option['label'] : option,
              ),
              child: Text(
                option is Map
                    ? '${option['label'] ?? option['value'] ?? ''}'
                    : '$option',
              ),
            ),
        ],
      ),
    );
  }

  Future<String?> _showPiTextInput(PiExtensionUiRequest request) async {
    if (!mounted) return null;
    final controller = TextEditingController(
      text:
          '${request.payload['value'] ?? request.payload['default'] ?? request.payload['defaultValue'] ?? ''}',
    );
    try {
      return await _showPiUiDialog<String>(
        request: request,
        builder: (dialogContext) => AlertDialog(
          title: Text(
              '${request.payload['title'] ?? request.extensionId ?? 'Pi plugin'}'),
          content: TextField(
            controller: controller,
            autofocus: true,
            minLines: request.method == 'editor' ? 6 : 1,
            maxLines: request.method == 'editor' ? 16 : 1,
            decoration: InputDecoration(
              hintText: request.payload['placeholder'] as String?,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(dialogContext.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, controller.text),
              child: Text(dialogContext.l10n.confirm),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  String _diffKey(_SessionDiffEntry diff) {
    return '${diff.turnId}:${diff.files.isEmpty ? '' : diff.files.first}';
  }

  ChatMessage _preserveStreamingAssistantContent({
    required ChatMessage existing,
    required ChatMessage incoming,
  }) {
    if (existing.role != MessageRole.assistant ||
        incoming.role != MessageRole.assistant ||
        existing.id != incoming.id) {
      return incoming;
    }
    final content = incoming.content.isEmpty && existing.content.isNotEmpty
        ? existing.content
        : !incoming.content.startsWith(existing.content) &&
                !existing.content.startsWith(incoming.content)
            ? incoming.content
            : _mergeAssistantStreamContent(
                existing: existing.content,
                incoming: incoming.content,
              );
    if (content == existing.content &&
        incoming.sessionId == existing.sessionId &&
        incoming.createdAt == existing.createdAt &&
        incoming.replyToMessageId == existing.replyToMessageId &&
        incoming.failedTurnId == existing.failedTurnId &&
        mapEquals(incoming.activityPayload, existing.activityPayload)) {
      return existing;
    }
    return incoming.copyWith(content: content);
  }

  String _mergeAssistantStreamContent({
    required String existing,
    required String incoming,
  }) {
    if (incoming.isEmpty) {
      return existing;
    }
    if (existing.isEmpty || incoming == existing) {
      return incoming;
    }
    if (incoming.startsWith(existing)) {
      return incoming;
    }
    if (existing.startsWith(incoming)) {
      return existing;
    }
    return '$existing$incoming';
  }

  String _autoApprovalReasonTitle(ApprovalRequest approval) {
    return switch (approval.autoApprovalReasonKind) {
      'risk_threshold' => context.l10n.autoApprovalRiskThresholdTitle,
      'hard_block' => context.l10n.autoApprovalHardBlockTitle,
      'review_failed' => context.l10n.autoApprovalReviewFailedTitle,
      _ => context.l10n.autoApprovalAiReviewTitle,
    };
  }

  String _autoApprovalReasonBody(ApprovalRequest approval) {
    return switch (approval.autoApprovalReasonKind) {
      'hard_block' => context.l10n.autoApprovalHardBlockReason,
      'review_failed' => context.l10n.autoApprovalReviewFailedReason,
      _ => approval.autoApprovalReason!.trim(),
    };
  }

  void _announcePendingApproval(ApprovalRequest approval) {
    _requestApprovalFocusAfterFrame();
    if (!_appInForeground && !pushService.remoteNotificationsRegistered) {
      for (final timer in _pendingAssistantNotificationTimers.values) {
        timer.cancel();
      }
      _pendingAssistantNotificationTimers.clear();
      final notificationTitle = context.l10n.waitingApprovalTitle;
      final notificationBody = approval.reason?.trim().isNotEmpty == true
          ? approval.reason!.trim()
          : approval.command?.trim().isNotEmpty == true
              ? approval.command!.trim()
              : context.l10n.waitingApprovalBody;
      unawaited(
        _replaceReplyNotificationWithApproval(
          title: notificationTitle,
          body: notificationBody,
        ),
      );
    }
  }

  Future<void> _submitApproval(String choice) async {
    final approval = _pendingApproval;
    final sessionId = _session.id;
    if (approval == null ||
        _submittingApproval ||
        _isAwaitingSubmittedApprovalResolution) {
      return;
    }

    setState(() {
      _submittingApproval = true;
      _submittingApprovalChoice = choice;
    });

    try {
      final domain = _domainController?.state;
      final turnId = domain?.session.activeTurnId;
      final cursor = domain?.agUiCursor;
      if (domain?.supportsDurableApproval == true &&
          turnId != null &&
          cursor != null) {
        final fallbackReason = context.l10n.waitingApprovalProcessing;
        final key = (turnId, approval.requestId, choice);
        final commandId = _approvalCommandIds.putIfAbsent(key, const Uuid().v4);
        final result = await _client
            .submitDomainApproval(
              sessionId,
              turnId,
              approval.requestId,
              commandId,
              AgUiCursor.parse(cursor).epoch,
              choice,
            )
            .timeout(const Duration(seconds: 15));
        if (result['status'] == 'rejected' || result['status'] == 'expired') {
          _approvalCommandIds.remove(key);
          throw StateError(result['reason']?.toString() ?? fallbackReason);
        }
      } else {
        await _client.submitApproval(sessionId, approval.requestId, choice);
      }
      await notificationService.cancelApprovalRequestNotification(sessionId,
          requestId: approval.requestId);
      if (!mounted || _pendingApproval?.requestId != approval.requestId) {
        return;
      }
      setState(() {
        // Resolution or a new request may arrive before this HTTP response.
        _submittingApproval = false;
        _submittingApprovalChoice = null;
        if (_pendingApproval?.requestId == approval.requestId) {
          _submittedApprovalRequestId = approval.requestId;
        }
      });
      _syncSessionSummaryCache();
    } catch (error) {
      if (!mounted || _pendingApproval?.requestId != approval.requestId) {
        return;
      }
      setState(() {
        _submittingApproval = false;
        _submittingApprovalChoice = null;
        _submittedApprovalRequestId = null;
        _speechError = context.l10n.approvalSubmitFailed('$error');
      });
      unawaited(_domainController?.recover());
    }
  }

  Future<void> _initializeSpeech() async {
    final existingInitialization = _speechInitializationFuture;
    if (existingInitialization != null) {
      return existingInitialization;
    }

    final initialization = _initializeSpeechInternal();
    _speechInitializationFuture = initialization;
    try {
      await initialization;
    } finally {
      if (identical(_speechInitializationFuture, initialization)) {
        _speechInitializationFuture = null;
      }
    }
  }

  Future<void> _ensureSpeechInitialized() async {
    if (_speechReady) {
      return;
    }
    await _initializeSpeech();
  }

  Future<void> _initializeSpeechInternal() async {
    try {
      final useSystemSpeech = _shouldUseSystemSpeechForInput();
      if (useSystemSpeech) {
        _systemAsrUnavailable = false;
        try {
          final ready = await _speechInputService.initialize(
            onStatus: (status) {
              if (!mounted) {
                return;
              }
              if (status == 'done' || status == 'notListening') {
                setState(() {
                  _isListening = false;
                  _voiceInputStarting = false;
                });
              }
            },
            onError: (error, permanent) {
              if (!mounted) {
                return;
              }
              setState(() {
                _isListening = false;
                _voiceInputStarting = false;
                _speechError = context.l10n.voiceTranscriptionFailed(error);
              });
              if (permanent || kIsWeb) {
                _systemAsrUnavailable = true;
              }
            },
          ).timeout(const Duration(seconds: 6));
          if (ready) {
            _systemAsrLocaleId = await _resolveSystemAsrLocaleId();
            if (!mounted) {
              return;
            }
            setState(() {
              _speechReady = true;
              if (_speechStatus == _systemSpeechUnavailableLabel()) {
                _setSpeechStatus(null);
              }
            });
            return;
          }
          _systemAsrUnavailable = true;
        } catch (_) {
          _systemAsrUnavailable = true;
        }
        if (!mounted) {
          return;
        }
        setState(() {
          _systemAsrLocaleId = null;
          _speechReady = false;
          _setSpeechStatus(_systemSpeechUnavailableLabel());
        });
        return;
      }
      _systemAsrLocaleId = null;
      final ready = await _audioRecordingService.hasPermission().timeout(
            const Duration(seconds: 6),
          );

      if (!mounted) {
        return;
      }

      setState(() {
        _speechReady = ready;
        _setSpeechStatus(
          ready ? null : context.l10n.microphonePermissionMissing,
        );
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _speechReady = false;
        _speechError = context.l10n.voiceInputInitFailed('$error');
      });
    }
  }

  Future<void> _initializeTts() async {
    try {
      await _ttsService.initialize(
        onStart: () {
          if (!mounted) {
            return;
          }
          setState(() {
            _isSpeaking = true;
            _clearTransientTtsStatus();
          });
        },
        onComplete: () {
          final resumeCallMode = _callModeAwaitingPlaybackCompletion;
          if (!mounted) {
            return;
          }
          setState(() {
            _isSpeaking = false;
            _speakingMessageId = null;
            _callModeAwaitingPlaybackCompletion = false;
            _callModeSpokenReplyText = null;
            _callModeCurrentTtsText = null;
            _clearTransientTtsStatus();
          });
          _completeCallModeCommandAcceptedSpeech();
          if (resumeCallMode) {
            unawaited(_maybeResumeCallModeListening());
          }
        },
        onCancel: () {
          final resumeCallMode = _callModeAwaitingPlaybackCompletion;
          if (!mounted) {
            return;
          }
          setState(() {
            _isSpeaking = false;
            _speakingMessageId = null;
            _callModeAwaitingPlaybackCompletion = false;
            _callModeSpokenReplyText = null;
            _callModeCurrentTtsText = null;
            _clearTransientTtsStatus();
          });
          _completeCallModeCommandAcceptedSpeech();
          if (resumeCallMode) {
            unawaited(_maybeResumeCallModeListening());
          }
        },
        onError: (message) {
          if (!mounted) {
            return;
          }
          setState(() {
            _isSpeaking = false;
            _speakingMessageId = null;
            _callModeAwaitingPlaybackCompletion = false;
            _callModeSpokenReplyText = null;
            _callModeCurrentTtsText = null;
            _clearCallModeRecentTtsEcho();
            _speechError = context.l10n.ttsFailed(message);
          });
          _completeCallModeCommandAcceptedSpeech();
        },
      ).timeout(const Duration(seconds: 6));

      if (!mounted) {
        return;
      }
      final useSystemTts = _shouldUseSystemTts();
      setState(() {
        _ttsReady = useSystemTts ? _ttsService.isSystemTtsAvailable : true;
        if (!_ttsReady && useSystemTts) {
          _setSpeechStatus(_systemSpeechUnavailableLabel());
        }
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _ttsReady = false;
        _speechError = context.l10n.ttsInitFailed('$error');
      });
    }
  }

  Future<void> _toggleListening() async {
    final useSystemSpeech = _useSystemSpeech();
    final useBridgeStreaming = _usesBridgeRealtimeSpeechForCallMode();
    if (_isListening) {
      if (useSystemSpeech) {
        await _stopSystemListening();
      } else if (useBridgeStreaming) {
        await _finishBridgeVoiceInput();
      } else {
        await _stopRecordingAndTranscribe();
      }
      return;
    }

    await _startListening(insertFinalSystemTranscript: true);
  }

  Future<bool> _startListening(
      {required bool insertFinalSystemTranscript}) async {
    final useSystemSpeech = _useSystemSpeech();
    final useBridgeStreaming = _usesBridgeRealtimeSpeechForCallMode();
    final call = _callGeneration;
    final input = _callInputGeneration;
    final startedForCall = _callModeEnabled;
    bool isCurrent() =>
        mounted &&
        (!startedForCall ||
            (_callModeEnabled &&
                !_callModeMuted &&
                call == _callGeneration &&
                input == _callInputGeneration));
    if (!_speechReady) {
      setState(() {
        _voiceInputStarting = true;
        _setSpeechStatus(context.l10n.reinitializingVoiceInput);
      });
      await _ensureSpeechInitialized();
      if (!_speechReady) {
        if (mounted) {
          setState(() {
            _voiceInputStarting = false;
          });
        }
        return false;
      }
    }

    if (!isCurrent() || _isListening) {
      return false;
    }

    if (useBridgeStreaming) {
      await _startBridgeRealtimeAsr(
        insertFinalTranscript: insertFinalSystemTranscript,
      );
      return _streamingAsrActive || _isListening;
    }

    setState(() {
      _setSpeechStatus(context.l10n.callModePreparingListening);
      _voiceInputStarting = true;
      _clearRecognizedSpeechState();
    });

    try {
      if (useSystemSpeech) {
        await _speechInputService.startListening(
          localeId: _systemAsrLocaleId,
          onResult: (words, isFinal) {
            if (!isCurrent()) {
              return;
            }
            setState(() {
              _recognizedSpeech = words;
              if (!_callModeEnabled && isFinal && insertFinalSystemTranscript) {
                _insertVoiceTranscriptAtSelection(words);
              }
              if (isFinal) {
                _setSpeechStatus(context.l10n.voiceTranscriptionComplete);
              }
            });
            if (isFinal && _callModeEnabled) {
              unawaited(
                _handleCallModeTranscript(words, stopListeningFirst: true),
              );
            }
          },
        );
      } else {
        _recordingPath = await _audioRecordingService.start();
      }
      if (!isCurrent()) {
        if (useSystemSpeech) await _speechInputService.cancel();
        return false;
      }
      setState(() {
        _voiceInputStarting = false;
        _setSpeechStatus(context.l10n.voiceInputInProgress);
        _isListening = true;
      });
      return true;
    } catch (error) {
      if (!mounted) {
        return false;
      }
      setState(() {
        _voiceInputStarting = false;
        _isListening = false;
        _speechError = context.l10n.startVoiceInputFailed('$error');
      });
      return false;
    }
  }

  void _startHoldToTalk(Offset globalPosition) {
    if (_voiceHoldActive || _isListening || _voiceInputStarting) {
      return;
    }
    setState(() {
      _voiceHoldActive = true;
      _voiceHoldLifted = false;
      _voiceHoldGlobalPosition = globalPosition;
    });
    _voiceHoldStartFuture = _startListening(insertFinalSystemTranscript: false);
  }

  void _updateHoldToTalk(Offset globalPosition) {
    if (!_voiceHoldActive) {
      return;
    }
    final lifted = _voiceHoldIsLifted(globalPosition);
    setState(() {
      _voiceHoldGlobalPosition = globalPosition;
      _voiceHoldLifted = lifted;
    });
  }

  Future<void> _finishHoldToTalk(
    Offset? globalPosition, {
    bool cancelled = false,
  }) async {
    if (!_voiceHoldActive) {
      return;
    }
    if (globalPosition != null) {
      _updateHoldToTalk(globalPosition);
    }
    final action =
        cancelled ? _VoiceHoldAction.cancel : _voiceHoldReleaseAction();
    setState(() {
      _voiceHoldActive = false;
      _voiceHoldLifted = false;
      _voiceHoldGlobalPosition = null;
    });

    await _voiceHoldStartFuture;
    _voiceHoldStartFuture = null;

    if (action == _VoiceHoldAction.cancel) {
      await _cancelHoldToTalkRecording();
      return;
    }

    String? transcript;
    if (_useSystemSpeech()) {
      transcript = await _stopSystemListeningForTranscript();
    } else if (_usesBridgeRealtimeSpeechForCallMode()) {
      transcript = await _finishBridgeVoiceInput();
    } else {
      transcript = await _stopRecordingAndTranscribe(insertTranscript: false);
    }

    final text = transcript?.trim();
    if (text == null || text.isEmpty) {
      if (mounted) {
        setState(() {
          _speechError = context.l10n.voiceTranscriptionNoResult;
        });
      }
      return;
    }

    if (action == _VoiceHoldAction.insert) {
      if (!mounted) {
        return;
      }
      setState(() {
        _insertVoiceTranscriptAtSelection(text);
        _setSpeechStatus(context.l10n.voiceTranscriptionComplete);
      });
      return;
    }

    await _submitLocalMessage(text, inputMode: 'voice');
  }

  bool _voiceHoldIsLifted(Offset globalPosition) {
    final buttonTop = _holdToTalkButtonTop();
    if (buttonTop == null) {
      return false;
    }
    return globalPosition.dy < buttonTop - 24;
  }

  double? _holdToTalkButtonTop() {
    final context = _holdToTalkButtonKey.currentContext;
    final renderObject = context?.findRenderObject();
    if (renderObject is! RenderBox) {
      return null;
    }
    return renderObject.localToGlobal(Offset.zero).dy;
  }

  _VoiceHoldAction _voiceHoldReleaseAction() {
    final position = _voiceHoldGlobalPosition;
    if (!_voiceHoldLifted || position == null) {
      return _VoiceHoldAction.send;
    }
    final context = _holdToTalkButtonKey.currentContext;
    final renderObject = context?.findRenderObject();
    if (renderObject is! RenderBox) {
      return _VoiceHoldAction.insert;
    }
    final centerX = renderObject.localToGlobal(Offset.zero).dx +
        renderObject.size.width / 2;
    return position.dx < centerX
        ? _VoiceHoldAction.insert
        : _VoiceHoldAction.cancel;
  }

  Future<void> _cancelHoldToTalkRecording() async {
    try {
      if (_useSystemSpeech()) {
        await _speechInputService.cancel();
      } else if (_usesBridgeRealtimeSpeechForCallMode()) {
        await _stopBridgeRealtimeAsr();
      } else {
        await _audioRecordingService.cancel();
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _speechError = context.l10n.stopVoiceInputFailed('$error');
      });
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _isListening = false;
      _voiceInputStarting = false;
      _recordingPath = null;
      _clearRecognizedSpeechState();
      _setSpeechStatus(null);
    });
  }

  Future<void> _stopSystemListening() async {
    _clearCallModeSpeechHint();
    try {
      await _speechInputService.stopListening();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isListening = false;
        _voiceInputStarting = false;
        _speechError = context.l10n.stopVoiceInputFailed('$error');
      });
      return;
    }
    await _finalizeSystemTranscript(
      _recognizedSpeech,
      autoSend: _callModeEnabled,
    );
  }

  Future<String?> _stopSystemListeningForTranscript() async {
    _clearCallModeSpeechHint();
    try {
      await _speechInputService.stopListening();
    } catch (error) {
      if (!mounted) {
        return null;
      }
      setState(() {
        _isListening = false;
        _voiceInputStarting = false;
        _speechError = context.l10n.stopVoiceInputFailed('$error');
      });
      return null;
    }
    final transcript = _recognizedSpeech.trim();
    _clearRecognizedSpeechState();
    if (!mounted) {
      return null;
    }
    setState(() {
      _isListening = false;
      _voiceInputStarting = false;
      _setSpeechStatus(context.l10n.voiceTranscriptionComplete);
    });
    return transcript;
  }

  Future<String?> _resolveSystemAsrLocaleId() async {
    final locale = preferredLocaleFromSetting(
      appSettingsController.settings.appLanguage,
    );
    final targetLocaleId = _localeIdFor(locale);
    final availableLocales = await _speechInputService.availableLocales();
    if (availableLocales.isEmpty) {
      return targetLocaleId;
    }

    String? exactMatch;
    String? languageMatch;
    for (final available in availableLocales) {
      final normalized = _normalizeLocaleId(available.localeId);
      if (normalized == _normalizeLocaleId(targetLocaleId)) {
        exactMatch = available.localeId;
        break;
      }
      if (languageMatch == null &&
          normalized.startsWith(locale.languageCode.toLowerCase())) {
        languageMatch = available.localeId;
      }
    }
    return exactMatch ?? languageMatch ?? availableLocales.first.localeId;
  }

  String? _localeIdFor(Locale locale) {
    final countryCode = locale.countryCode;
    if (countryCode == null || countryCode.trim().isEmpty) {
      return locale.languageCode;
    }
    return '${locale.languageCode}_${countryCode.trim().toUpperCase()}';
  }

  String _normalizeLocaleId(String? localeId) {
    return (localeId ?? '').trim().replaceAll('-', '_').toLowerCase();
  }

  bool _useSystemSpeech() {
    return _shouldUseSystemSpeechForInput() && !_systemAsrUnavailable;
  }

  bool _shouldUseSystemSpeechForInput() {
    return appSettingsController.settings.asrProvider == AsrProvider.system &&
        !_hasSelectedAsrPluginForInput();
  }

  bool _shouldUseSystemTts() {
    return appSettingsController.settings.ttsProvider == TtsProvider.system &&
        speechPluginRegistry.selectedPluginForCapability(
              SpeechPluginCapability.tts,
            ) ==
            null;
  }

  bool _hasSelectedAsrPluginForInput() {
    return speechPluginRegistry.selectedPluginForCapability(
              SpeechPluginCapability.batchAsr,
            ) !=
            null ||
        _selectedRealtimeAsrPluginSupportsStreaming();
  }

  bool _supportsCallModeAsrProvider() {
    return _shouldUseSystemSpeechForInput() ||
        appSettingsController.settings.asrProvider == AsrProvider.bridgeLocal ||
        _selectedRealtimeAsrPluginSupportsStreaming();
  }

  bool _usesSystemSpeechForCallMode() => _useSystemSpeech();

  bool _usesBridgeRealtimeSpeechForCallMode() {
    return appSettingsController.settings.asrProvider ==
            AsrProvider.bridgeLocal ||
        _selectedRealtimeAsrPluginSupportsStreaming();
  }

  bool _usesWakeWordForBridgeCallMode() {
    return false;
  }

  Future<String?> _stopRecordingAndTranscribe({
    bool insertTranscript = true,
  }) async {
    String? path;
    try {
      path = await _audioRecordingService.stop();
    } catch (error) {
      if (!mounted) {
        return null;
      }
      setState(() {
        _isListening = false;
        _voiceInputStarting = false;
        _speechError = context.l10n.stopVoiceInputFailed('$error');
      });
      return null;
    }

    final filePath = path ?? _recordingPath;
    _recordingPath = null;

    if (!mounted) {
      return null;
    }
    setState(() {
      _isListening = false;
      _voiceInputStarting = false;
      _setSpeechStatus(context.l10n.uploadingAudio);
    });

    if (filePath == null) {
      setState(() {
        _speechError = context.l10n.recordingFileMissing;
      });
      return null;
    }

    try {
      final text = await cloudSpeechService.transcribeAudio(File(filePath));
      await _cleanupRecordingFile(filePath);
      if (!mounted) {
        return null;
      }
      setState(() {
        if (insertTranscript) {
          _insertVoiceTranscriptAtSelection(text);
        }
        _setSpeechStatus(context.l10n.voiceTranscriptionComplete);
      });
      return text.trim();
    } catch (error) {
      await _cleanupRecordingFile(filePath);
      if (!mounted) {
        return null;
      }
      setState(() {
        _speechError = context.l10n.voiceTranscriptionFailed('$error');
      });
      return null;
    }
  }

  Future<void> _cleanupRecordingFile(String filePath) async {
    try {
      await File(filePath).delete();
    } catch (_) {
      // Best-effort cleanup for temporary recordings.
    }
  }

  Future<void> _speakMessageInternal(
    String content, {
    String? messageId,
    required bool resumeCallModeOnComplete,
  }) async {
    final call = _callGeneration;
    final spokenContent = resumeCallModeOnComplete && messageId != null
        ? callSpokenReply(content, fallback: context.l10n.callDetailsInChat)
        : CodexFileCitationSyntax.plainText(content);
    if (!_ttsReady) {
      setState(() {
        _setSpeechStatus(context.l10n.reinitializingTts);
      });
      await _initializeTts();
      if (!_ttsReady) {
        return;
      }
    }

    if (!mounted ||
        (resumeCallModeOnComplete &&
            (!_callModeEnabled || call != _callGeneration))) {
      return;
    }
    setState(() {
      _speakingMessageId = messageId;
      final trimmedSpokenContent = spokenContent.trim();
      _callModeCurrentTtsText = trimmedSpokenContent;
      _callModeRecentTtsText = trimmedSpokenContent;
      _callModeRecentTtsExpiresAt = DateTime.now().add(
        _callModeTtsEchoGracePeriod,
      );
      _callModeSpokenReplyText = resumeCallModeOnComplete
          ? trimmedSpokenContent
          : _callModeSpokenReplyText;
      _callModeAwaitingPlaybackCompletion = resumeCallModeOnComplete;
      _clearTransientTtsStatus();
    });
    if (resumeCallModeOnComplete && _callModeAllowInterruptions) {
      unawaited(_maybeResumeCallModeListening());
    }
    try {
      await _ttsService.speak(spokenContent);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _callModeAwaitingPlaybackCompletion = false;
        _callModeSpokenReplyText = null;
        _callModeCurrentTtsText = null;
        _speakingMessageId = null;
        _clearCallModeRecentTtsEcho();
        if (resumeCallModeOnComplete) {
          _callModeEnabled = false;
        }
        _speechError = context.l10n.ttsPlaybackFailed('$error');
      });
    }
  }

  bool _maybeAutoSpeakAssistantMessage(String messageId) {
    final shouldAutoSpeak =
        _callModeEnabled || appSettingsController.settings.autoSpeakReplies;
    if (!shouldAutoSpeak ||
        _isSpeaking ||
        _callModeAwaitingPlaybackCompletion) {
      return false;
    }
    if (!_callModeEnabled && !_ttsReady) {
      return false;
    }
    final message = _firstMatchingMessage(
      (item) => item.id == messageId && item.role == MessageRole.assistant,
    );
    if (message == null) {
      return false;
    }
    final content = message.content.trim();
    if (content.isEmpty || _autoSpokenAssistantMessageIds.contains(messageId)) {
      return false;
    }
    final resultsOnly =
        _callModeEnabled && appSettingsController.settings.callModeResultsOnly;
    if (resultsOnly && _domainController?.state != null) {
      final state = _domainController!.state!;
      final domainMessage = state.turns
          .expand((turn) => turn.segments)
          .map((segment) => segment.message)
          .where((entry) => entry?.id == messageId)
          .firstOrNull;
      if (domainMessage != null &&
          (domainMessage.purpose != DomainMessagePurpose.finalReply ||
              domainMessage.state != DomainEntityState.completed)) {
        return false;
      }
    }
    if (_session.status == SessionStatus.running &&
        (!_callModeEnabled || resultsOnly)) {
      return false;
    }
    _autoSpokenAssistantMessageIds.add(messageId);
    if (_directVoiceCall case final direct? when direct.active) {
      unawaited(direct.announce(
        callSpokenReply(content, fallback: context.l10n.callDetailsInChat),
      ));
      return true;
    }
    unawaited(
      _speakMessageInternal(
        content,
        messageId: messageId,
        resumeCallModeOnComplete: _callModeEnabled,
      ),
    );
    return true;
  }

  void _maybeNotifyAssistantMessage(String messageId) {
    if (_appInForeground || pushService.remoteNotificationsRegistered) {
      return;
    }
    final message = _firstMatchingMessage(
      (item) => item.id == messageId && item.role == MessageRole.assistant,
    );
    if (message == null) {
      return;
    }
    final content = message.content.trim();
    if (content.isEmpty ||
        _notifiedAssistantMessageIds.contains(messageId) ||
        _pendingAssistantNotificationTimers.containsKey(messageId)) {
      return;
    }
    if (_session.status == SessionStatus.running || _pendingApproval != null) {
      return;
    }
    _pendingAssistantNotificationTimers[messageId] = Timer(
      const Duration(milliseconds: 300),
      () {
        _pendingAssistantNotificationTimers.remove(messageId);
        if (!mounted ||
            _appInForeground ||
            _pendingApproval != null ||
            _session.status == SessionStatus.awaitingApproval) {
          return;
        }
        _notifiedAssistantMessageIds.add(messageId);
        unawaited(
          notificationService.showAssistantReplyNotification(
            _session.copyWith(
              updatedAt: message.createdAt,
              lastMessagePreview: content,
            ),
            content,
          ),
        );
      },
    );
  }

  Future<void> _replaceReplyNotificationWithApproval({
    required String title,
    required String body,
  }) async {
    try {
      await notificationService.cancelAssistantReplyNotification(_session.id);
    } catch (_) {
      // A failed cancellation must not hide the actionable approval request.
    }
    await notificationService.showApprovalRequestNotification(
      _session,
      title: title,
      body: body,
    );
  }

  Future<void> _stopSpeaking() async {
    await _ttsService.stop();
    if (!mounted) {
      return;
    }
    setState(() {
      _isSpeaking = false;
      _speakingMessageId = null;
      _callModeSpokenReplyText = null;
      _callModeCurrentTtsText = null;
    });
  }

  void _clearCallModeRecentTtsEcho() {
    _callModeRecentTtsText = null;
    _callModeRecentTtsExpiresAt = null;
  }

  void _completeCallModeCommandAcceptedSpeech() {
    final completer = _callModeCommandAcceptedSpeechCompleter;
    if (completer == null || completer.isCompleted) {
      return;
    }
    completer.complete();
  }

  Future<void> _speakCallModeCommandAcceptedBeforeListening() async {
    final completer = Completer<void>();
    _callModeCommandAcceptedSpeechCompleter = completer;
    try {
      await _speakMessageInternal(
        appSettingsController.settings.callModeResultsOnly
            ? context.l10n.callReceived
            : context.l10n.callModeCommandAccepted,
        messageId: null,
        resumeCallModeOnComplete: false,
      );
      await completer.future.timeout(
        _callModeCommandAcceptedSpeechTimeout,
        onTimeout: () {},
      );
    } finally {
      if (identical(_callModeCommandAcceptedSpeechCompleter, completer)) {
        _callModeCommandAcceptedSpeechCompleter = null;
      }
    }
  }

  KeyEventResult _handleMessageInputKeyEvent(FocusNode _, KeyEvent event) {
    if (_terminalBusy) return KeyEventResult.ignored;
    if (_isMobilePlatform) {
      return KeyEventResult.ignored;
    }
    final commandSuggestions = _matchingCommandSuggestions;
    final isTabKey = event.logicalKey == LogicalKeyboardKey.tab;
    if (event is KeyDownEvent && isTabKey) {
      if (HardwareKeyboard.instance.isShiftPressed) {
        return KeyEventResult.ignored;
      }
      if (_commandQuery.startsWith(r'$') &&
          _showCommandSuggestions &&
          commandSuggestions.isNotEmpty) {
        _applyCommandSuggestion(
          commandSuggestions[_selectedCommandSuggestionIndex],
        );
        return KeyEventResult.handled;
      }
      final hasActiveTurn = _session.status == SessionStatus.running ||
          _session.status == SessionStatus.waiting ||
          _session.status == SessionStatus.awaitingApproval ||
          _pendingApproval != null;
      final nextComposerNode =
          hasActiveTurn ? _stopReplyFocusNode : _imagePickerFocusNode;
      nextComposerNode.requestFocus();
      return KeyEventResult.handled;
    }
    final isArrowDown = event.logicalKey == LogicalKeyboardKey.arrowDown;
    final isArrowUp = event.logicalKey == LogicalKeyboardKey.arrowUp;
    final isEscape = event.logicalKey == LogicalKeyboardKey.escape;
    if (event is KeyDownEvent &&
        isEscape &&
        _callModeEnabled &&
        !_showCommandSuggestions &&
        !_showFileSuggestions) {
      unawaited(_endCallAndFocus());
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent &&
        (_showCommandSuggestions || _showFileSuggestions)) {
      if (isArrowDown) {
        if (_showCommandSuggestions) {
          _moveSelectedCommandSuggestion(1);
        } else {
          _moveSelectedFileCompletion(1);
        }
        return KeyEventResult.handled;
      }
      if (isArrowUp) {
        if (_showCommandSuggestions) {
          _moveSelectedCommandSuggestion(-1);
        } else {
          _moveSelectedFileCompletion(-1);
        }
        return KeyEventResult.handled;
      }
      if (isEscape) {
        if (_showCommandSuggestions) {
          _dismissCommandSuggestions();
        } else {
          _dismissFileSuggestions();
        }
        return KeyEventResult.handled;
      }
    }
    final isEnterKey = event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (!isEnterKey || HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    if (_isMessageInputComposing) {
      return KeyEventResult.ignored;
    }
    if (event is KeyRepeatEvent) {
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    if (_showCommandSuggestions) {
      if (commandSuggestions.isNotEmpty) {
        _applyCommandSuggestion(
          commandSuggestions[_selectedCommandSuggestionIndex],
        );
        return KeyEventResult.handled;
      }
      if (_loadingAgentCommands || _commandQuery == r'$') {
        return KeyEventResult.handled;
      }
    }
    final fileSuggestions = _matchingFileCompletions;
    if (_showFileSuggestions && fileSuggestions.isNotEmpty) {
      _applyFileCompletion(fileSuggestions[_selectedFileCompletionIndex]);
      return KeyEventResult.handled;
    }
    unawaited(_sendTextMessage());
    return KeyEventResult.handled;
  }

  bool get _isMobilePlatform {
    return switch (defaultTargetPlatform) {
      TargetPlatform.android || TargetPlatform.iOS => true,
      TargetPlatform.fuchsia ||
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows =>
        false,
    };
  }

  Future<void> _handlePasteShortcut() async {
    if (_terminalBusy) return;
    final attachments = widget.readClipboardAttachments != null
        ? (await widget.readClipboardAttachments!())
            .map(ComposerAttachment.local)
            .toList()
        : widget.readClipboardText == null
            ? await readComposerClipboardAttachments()
            : const <ComposerAttachment>[];
    if (!mounted) return;
    if (attachments.isNotEmpty) {
      _addPendingAttachments(attachments);
      return;
    }

    final text = widget.readClipboardText != null
        ? await widget.readClipboardText!()
        : (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (!mounted ||
        _terminalBusy ||
        !insertComposerClipboardText(
            _controller, text?.replaceAll(RegExp(r'[\uE000-\uF8FF]'), ''))) {
      return;
    }
    _composerDraftFromVoice = false;
    _markNextComposerChangeAsVoice = false;
  }

  Future<void> _sendTextMessage({String? steerTurnId}) async {
    if (_terminalBusy) return;
    if (_creatingSession) {
      setState(() {
        _speechError = context.l10n.sessionStillCreating;
      });
      return;
    }
    if (_uploadingAttachments) {
      return;
    }

    final domain = _domainController?.state;
    if (_client.sessionOutbox != null &&
        (domain == null ||
            domain.hasDurableSessionEvents ||
            _savedComposerDraft != null)) {
      await _saveOutboxMessage(steerTurnId: steerTurnId);
      return;
    }

    final ({
      String content,
      List<DomainAttachment> attachments,
      List<MessageBodyPart>? bodyParts
    }) outgoing;
    try {
      outgoing = await _buildOutgoingMessageContent();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _speechError = context.l10n.sendFailed('$error');
      });
      return;
    }
    if (!mounted) {
      return;
    }
    if (outgoing.content.isEmpty && outgoing.attachments.isEmpty) {
      setState(() {
        _speechError = context.l10n.messageInputRequired;
      });
      return;
    }

    final inputMode = _speechStatus == context.l10n.voiceTranscriptionComplete
        ? 'voice'
        : 'text';
    await _enqueueOrSubmitLocalMessage(
      outgoing.content,
      inputMode: inputMode,
      attachments: outgoing.attachments,
      bodyParts: outgoing.bodyParts,
    );
  }

  Future<void> _saveOutboxMessage({String? steerTurnId}) async {
    if (_terminalBusy) return;
    if (_savingOutboxMessage || _applyingComposerDraft != null) return;
    final outbox = _client.sessionOutbox!;
    final draftGeneration = _composerDraftGeneration;
    await _composerDraftWrites;
    if (!mounted ||
        _terminalBusy ||
        _savingOutboxMessage ||
        _applyingComposerDraft != null ||
        draftGeneration != _composerDraftGeneration) {
      return;
    }
    final savedDraft = _savedComposerDraft;
    final references = _controller.attachments;
    final parts = _controller.bodyParts;
    if (references.isEmpty && _controller.displayText.trim().isEmpty) {
      setState(() => _speechError = context.l10n.messageInputRequired);
      return;
    }
    final inputMode = _speechStatus == context.l10n.voiceTranscriptionComplete
        ? 'voice'
        : 'text';
    final sessionId = _session.id;
    final revision = _client.connectionRevision;
    final logCursor = _domainController?.state?.agUiCursor;
    final logEpoch = logCursor == null
        ? savedDraft?.logEpoch ??
            _outboxMessages.map((item) => item.logEpoch).nonNulls.lastOrNull
        : AgUiCursor.parse(logCursor).epoch;
    final draftText = _controller.text;
    final active = _domainController?.connectionState !=
            SessionConnectionState.connected ||
        _domainController?.state?.session.activeTurnId != null ||
        const {
          SessionStatus.running,
          SessionStatus.waiting,
          SessionStatus.awaitingApproval
        }.contains(_session.status) ||
        _domainQueuedMessages.isNotEmpty ||
        _hasPendingLocalMessage ||
        _outboxMessages.isNotEmpty;
    final providerId = _overrideProviderId;
    final model = _overrideModel;
    final reasoningEffort = _overrideReasoningEffort;
    setState(() => _savingOutboxMessage = true);
    try {
      final prompt = await _messageSystemPrompt(inputMode, verifyAdb: false);
      final blobs = <String, Uint8List>{};
      for (final reference in references) {
        if (reference.local case final local?) {
          blobs[reference.id] = await local.file.readAsBytes();
        }
      }
      if (revision != _client.connectionRevision) {
        throw StateError('Bridge connection changed');
      }
      if (_terminalBusy) return;
      final id = savedDraft?.id ?? const Uuid().v4();
      await outbox.add(
          OutboxMessage(
            id: id,
            commandId: id,
            sessionId: sessionId,
            createdAt: DateTime.now(),
            commandType: steerTurnId != null
                ? 'steer'
                : active
                    ? 'enqueue'
                    : 'start',
            logEpoch: logEpoch,
            options: {
              if (steerTurnId != null) 'turn_id': steerTurnId,
              'input_mode': inputMode,
              if (prompt != null) 'system_prompt': prompt,
              if (providerId != null) 'provider_id': providerId,
              if (model != null) 'model': model,
              if (reasoningEffort != null)
                'reasoning_effort': reasoningEffort.apiValue,
            },
            textParts: parts,
            attachments: [
              for (final reference in references)
                _outboxAttachmentFor(reference),
            ],
          ),
          blobs,
          replacingDraftRevision: savedDraft?.revision);
      if (!mounted || sessionId != _session.id) return;
      setState(() {
        _speechError = null;
        if (_savedComposerDraft?.id == savedDraft?.id) {
          _savedComposerDraft = null;
          _savedComposerText = '';
        }
        if (_controller.text == draftText) {
          _controller.clear();
          _composerDraftFromVoice = false;
          _markNextComposerChangeAsVoice = false;
        }
      });
      _jumpToBottom();
      _requestComposerFocusAfterFrame(consumeReturnRequest: false);
    } catch (error) {
      if (mounted && sessionId == _session.id) {
        setState(() => _speechError = context.l10n.sendFailed('$error'));
      }
    } finally {
      if (mounted) setState(() => _savingOutboxMessage = false);
    }
  }

  OutboxAttachment _outboxAttachmentFor(DraftAttachment reference) {
    final old = reference.uploaded;
    return OutboxAttachment(
      id: reference.id,
      label: reference.label,
      fileName: reference.fileName,
      isImage: reference.isImage,
      uploadClaim: reference.uploadClaim,
      uploaded: old == null
          ? null
          : DomainAttachment(
              id: old.id,
              kind: old.kind,
              fileName: old.fileName,
              contentType: old.contentType,
              sizeBytes: old.sizeBytes,
              url: old.url,
              attachmentId: reference.id,
              label: reference.label,
            ),
    );
  }

  Future<void> _retryLocalMessage(String messageId) async {
    final draft = _localMessageStates[messageId];
    final message = _firstMatchingMessage((item) => item.id == messageId);
    if (draft == null &&
        _domainInputStates[messageId] == DomainEntityState.failed) {
      final input = _domainController?.state?.turns
          .expand((turn) => turn.segments)
          .map((segment) => segment.message)
          .whereType<DomainMessage>()
          .where((message) => message.id == messageId)
          .firstOrNull;
      if (input != null) {
        _dismissUnsentMessage(messageId);
        await _enqueueOrSubmitLocalMessage(
          input.content,
          inputMode: 'text',
          attachments: input.attachments,
          bodyParts: input.bodyParts,
        );
      }
      return;
    }
    if (draft == null || message == null) {
      return;
    }
    if (draft.state == _LocalMessageState.queued) {
      _editQueuedMessage(messageId);
      return;
    }
    if (draft.state != _LocalMessageState.failed) return;
    if (draft.requiresServerQueue) {
      await _sendQueuedDraft(messageId);
      return;
    }
    if (_session.status == SessionStatus.running ||
        _session.status == SessionStatus.awaitingApproval ||
        _hasPendingLocalMessage) {
      setState(
        () => _localMessageStates[messageId] = draft.withState(
          _LocalMessageState.queued,
        ),
      );
      unawaited(_dispatchQueuedLocalMessageIfPossible());
      return;
    }
    await _submitLocalMessage(
      draft.content,
      inputMode: draft.inputMode,
      localMessageId: messageId,
      attachments: draft.attachments,
      bodyParts: draft.bodyParts,
    );
  }

  Future<void> _enqueueOrSubmitLocalMessage(
    String content, {
    required String inputMode,
    List<DomainAttachment> attachments = const [],
    List<MessageBodyPart>? bodyParts,
  }) async {
    if (_terminalBusy) return;
    final status = _session.status;
    final shouldQueue = status == SessionStatus.running ||
        status == SessionStatus.awaitingApproval ||
        _pendingApproval != null ||
        _hasPendingLocalMessage ||
        _domainQueuedMessages.isNotEmpty;
    if (shouldQueue) {
      final durable = _domainController?.state?.queued != null;
      final messageId = _queueLocalMessage(
        content,
        inputMode: inputMode,
        attachments: attachments,
        bodyParts: bodyParts,
        requiresServerQueue: durable,
      );
      if (durable) {
        await _sendQueuedDraft(messageId);
      } else {
        unawaited(_dispatchQueuedLocalMessageIfPossible());
      }
      return;
    }
    await _submitLocalMessage(
      content,
      inputMode: inputMode,
      attachments: attachments,
      bodyParts: bodyParts,
    );
  }

  String _queueLocalMessage(
    String content, {
    required String inputMode,
    List<DomainAttachment> attachments = const [],
    List<MessageBodyPart>? bodyParts,
    bool requiresServerQueue = false,
  }) {
    final createdAt = DateTime.now();
    final messageId = 'local-${const Uuid().v4()}';
    final localMessage = ChatMessage(
      id: messageId,
      sessionId: _session.id,
      role: MessageRole.user,
      content: _contentWithDomainAttachments(content, attachments,
          bodyParts: bodyParts),
      createdAt: createdAt,
    );
    setState(() {
      _speechError = null;
      _controller.clear();
      _composerDraftFromVoice = false;
      _markNextComposerChangeAsVoice = false;
      _messages.add(localMessage);
      _messageIndexById.putIfAbsent(
        messageId,
        () => _messages.length - 1,
      );
      _messageById[messageId] = localMessage;
      _localMessageStates[messageId] = _LocalMessageDraft(
        state: requiresServerQueue
            ? _LocalMessageState.pending
            : _LocalMessageState.queued,
        requiresServerQueue: requiresServerQueue,
        inputMode: inputMode,
        createdAt: createdAt,
        clientMessageId: messageId,
        content: content,
        attachments: attachments,
        bodyParts: bodyParts,
      );
    });
    _jumpToBottom();
    _requestComposerFocusAfterFrame(consumeReturnRequest: false);
    return messageId;
  }

  Future<void> _sendQueuedDraft(String messageId) async {
    if (_terminalBusy) return;
    final draft = _localMessageStates[messageId];
    if (draft == null) return;
    final targetSession = _session.id;
    setState(() {
      _localMessageStates[messageId] =
          draft.withState(_LocalMessageState.pending);
    });
    try {
      final queued = await _reconcileQueueCommand(
        messageId,
        targetSession,
        _client.enqueueDomainTurn(
          targetSession,
          commandId: messageId,
          messageId: messageId,
          content: draft.content,
          bodyParts: draft.bodyParts,
          inputMode: draft.inputMode,
          attachments: draft.attachments,
          systemPrompt: await _messageSystemPrompt(draft.inputMode),
          providerId: _overrideProviderId,
          reasoningEffort: _overrideReasoningEffort,
          model: _overrideModel,
        ),
      );
      if (!mounted || targetSession != _session.id) return;
      setState(() {
        final current = _localMessageStates[messageId];
        if (current != null) {
          _localMessageStates[messageId] = current
              .withState(_LocalMessageState.serverQueued, serverQueue: queued);
        }
      });
      unawaited(_domainController?.recover());
    } catch (error) {
      if (!mounted || targetSession != _session.id) return;
      setState(() {
        final current = _localMessageStates[messageId];
        if (current != null) {
          _localMessageStates[messageId] = current.withState(
            error is SessionDeliveryUnconfirmed
                ? _LocalMessageState.unconfirmed
                : _LocalMessageState.failed,
          );
        }
      });
    }
  }

  Future<DomainQueuedTurn> _reconcileQueueCommand(String commandId,
      String targetSession, Future<DomainQueuedTurn> request) async {
    try {
      return await request.timeout(const Duration(seconds: 35));
    } catch (error) {
      if (error is SessionCommandHttpException && !error.outcomeUnknown)
        rethrow;
      try {
        final receipt = await _client
            .getSessionCommandResult(targetSession, commandId)
            .timeout(const Duration(seconds: 5));
        if (receipt?['status'] == 'claimed') {
          throw const SessionCommandHttpException(
              409, 'The task was already taken from the queue');
        }
        final queued = receipt?['queued_turn'];
        if (queued is Map<String, dynamic>) {
          return DomainQueuedTurn.fromJson(queued);
        }
      } on SessionCommandHttpException catch (receiptError) {
        if (receiptError.statusCode == 409) rethrow;
      } catch (_) {
        // Recovery still reads the authoritative queue when the connection returns.
      }
      throw SessionDeliveryUnconfirmed(error);
    }
  }

  Future<void> _withdrawServerQueueItem(DomainQueuedTurn item) async {
    if (!_withdrawingQueueIds.add(item.queueId)) return;
    setState(() {});
    final targetSession = _session.id;
    final outbox = _client.sessionOutbox;
    if (outbox != null) {
      try {
        final revision = _client.connectionRevision;
        final cursor = _domainController?.state?.agUiCursor;
        await _saveComposerDraft(force: true);
        if (!mounted ||
            _session.id != targetSession ||
            revision != _client.connectionRevision) {
          return;
        }
        await outbox.withdrawQueued(targetSession, item.queueId,
            logEpoch: cursor == null ? null : AgUiCursor.parse(cursor).epoch);
      } catch (error) {
        if (mounted && _session.id == targetSession) {
          setState(() => _speechError = context.l10n.sendFailed('$error'));
        }
      } finally {
        _withdrawingQueueIds.remove(item.queueId);
        if (mounted && _session.id == targetSession) setState(() {});
      }
      return;
    }
    final commandId = _withdrawalCommandIds.putIfAbsent(
        item.queueId, () => const Uuid().v4());
    try {
      final withdrawn = await _reconcileQueueCommand(
          commandId,
          targetSession,
          _client.withdrawDomainQueuedTurn(
              targetSession, commandId, item.queueId));
      if (!mounted || targetSession != _session.id) return;
      setState(() {
        _localMessageStates.remove(withdrawn.messageId);
        _domainQueuedMessages.remove(withdrawn.messageId);
        _messages.removeWhere((message) => message.id == withdrawn.messageId);
        _reindexMessages();
        _controller.appendMessage(
            withdrawn.content, withdrawn.attachments, withdrawn.bodyParts);
      });
      _requestComposerFocusAfterFrame(consumeReturnRequest: false);
    } catch (error) {
      if (mounted && targetSession == _session.id) {
        setState(() => _speechError = context.l10n.sendFailed('$error'));
      }
    } finally {
      _withdrawingQueueIds.remove(item.queueId);
      if (mounted && targetSession == _session.id) {
        setState(() {});
        unawaited(_domainController?.recover());
      }
    }
  }

  Future<void> _withdrawLocalOutboxMessage(OutboxMessage message) async {
    final outbox = _client.sessionOutbox;
    if (outbox == null) return;
    await _outboxAction(() async {
      final revision = _client.connectionRevision;
      await _saveComposerDraft(force: true);
      if (!mounted ||
          _session.id != message.sessionId ||
          revision != _client.connectionRevision) {
        return;
      }
      if (!await outbox.withdrawLocal(message.id)) {
        unawaited(_domainController?.recover());
      }
    });
  }

  Future<void> _dispatchQueuedLocalMessageIfPossible() async {
    if (!mounted ||
        _dispatchingQueuedLocalMessage ||
        _hasPendingLocalMessage ||
        _session.status == SessionStatus.awaitingApproval ||
        _pendingApproval != null) {
      return;
    }
    final busy = _session.status == SessionStatus.running ||
        _session.status == SessionStatus.waiting;
    final turnId = _domainController?.state?.session.activeTurnId;
    final canSteer = busy &&
        _session.agentId == 'codex' &&
        !_steeringUnavailable &&
        turnId != null;
    if (busy && !canSteer) return;
    final entry = _localMessageStates.entries
        .where((entry) => entry.value.state == _LocalMessageState.queued)
        .cast<MapEntry<String, _LocalMessageDraft>?>()
        .firstWhere((_) => true, orElse: () => null);
    if (entry == null) {
      return;
    }
    final message = _firstMatchingMessage((item) => item.id == entry.key);
    if (message == null) {
      setState(() {
        _localMessageStates.remove(entry.key);
      });
      return;
    }
    _dispatchingQueuedLocalMessage = true;
    var accepted = false;
    try {
      if (canSteer) {
        setState(
          () => _localMessageStates[entry.key] = entry.value.withState(
            _LocalMessageState.steering,
          ),
        );
        final prompt = await _client.liveAdbPrompt(_session.id);
        final parts = entry.value.bodyParts;
        final result = await _domainController!.steer(
          turnId,
          [if (prompt != null) prompt, entry.value.content].join('\n\n'),
          commandId: entry.key,
          userMessageId: entry.key,
          attachments: entry.value.attachments,
          bodyParts: parts == null || prompt == null
              ? parts
              : [MessageTextPart('$prompt\n\n'), ...parts],
        );
        if (!mounted) return;
        accepted = result == SessionSteeringResult.accepted;
        if (result == SessionSteeringResult.unavailable) {
          _steeringUnavailable = true;
        }
        if (!accepted && _localMessageStates.containsKey(entry.key)) {
          setState(
            () => _localMessageStates[entry.key] = entry.value.withState(
              _LocalMessageState.queued,
            ),
          );
        }
      } else {
        accepted = await _submitLocalMessage(
          entry.value.content,
          inputMode: entry.value.inputMode,
          localMessageId: entry.key,
          attachments: entry.value.attachments,
          bodyParts: entry.value.bodyParts,
        );
      }
    } catch (error) {
      if (mounted && _localMessageStates.containsKey(entry.key)) {
        setState(() {
          _localMessageStates[entry.key] = entry.value.withState(
            _LocalMessageState.failed,
          );
          _speechError = context.l10n.sendFailed('$error');
        });
      }
    } finally {
      _dispatchingQueuedLocalMessage = false;
      final idle = _session.status == SessionStatus.idle ||
          _session.status == SessionStatus.interrupted;
      if ((accepted || idle) && mounted) {
        unawaited(_dispatchQueuedLocalMessageIfPossible());
      }
    }
  }

  void _editQueuedMessage(String messageId) {
    final draft = _localMessageStates[messageId];
    if (draft == null || draft.state != _LocalMessageState.queued) {
      return;
    }
    final index = _messageIndex(messageId);
    if (index < 0) {
      return;
    }
    setState(() {
      _messages.removeAt(index);
      _reindexMessages();
      _localMessageStates.remove(messageId);
      _controller.appendMessage(
          draft.content, draft.attachments, draft.bodyParts);
      _composerDraftFromVoice = draft.inputMode == 'voice';
      _markNextComposerChangeAsVoice = false;
      _speechError = null;
    });
    _requestComposerFocusAfterFrame(consumeReturnRequest: false);
  }

  void _withdrawQueuedMessage(String messageId) {
    _editQueuedMessage(messageId);
    _jumpToBottom();
  }

  void _dismissUnsentMessage(String messageId) {
    final localState = _localMessageStates[messageId]?.state;
    final failedInput =
        _domainInputStates[messageId] == DomainEntityState.failed;
    if (!failedInput &&
        localState != _LocalMessageState.failed &&
        localState != _LocalMessageState.queued) {
      return;
    }
    setState(() {
      if (failedInput) _dismissedFailedInputIds.add(messageId);
      _messages.removeWhere((message) => message.id == messageId);
      _reindexMessages();
      _localMessageStates.remove(messageId);
      _speechError = null;
    });
    _cacheCurrentSessionMessages();
    _requestComposerFocusAfterFrame(consumeReturnRequest: false);
  }

  Future<bool> _submitLocalMessage(
    String content, {
    required String inputMode,
    bool preserveComposer = false,
    String? localMessageId,
    List<DomainAttachment> attachments = const [],
    List<MessageBodyPart>? bodyParts,
  }) async {
    if (_terminalBusy) return false;
    final previousStatus = _session.status;
    final createdAt = localMessageId == null
        ? DateTime.now()
        : _localMessageStates[localMessageId]?.createdAt ?? DateTime.now();
    final messageId =
        localMessageId ?? 'local-${createdAt.microsecondsSinceEpoch}';
    final localMessage = ChatMessage(
      id: messageId,
      sessionId: _session.id,
      role: MessageRole.user,
      content: _contentWithDomainAttachments(content, attachments,
          bodyParts: bodyParts),
      createdAt: createdAt,
    );
    setState(() {
      _speechError = null;
      if (localMessageId == null) {
        if (!preserveComposer) {
          _controller.clear();
          _composerDraftFromVoice = false;
          _markNextComposerChangeAsVoice = false;
        }
        _messages.add(localMessage);
        _messageIndexById.putIfAbsent(
          messageId,
          () => _messages.length - 1,
        );
        _messageById[messageId] = localMessage;
      } else {
        final index = _messageIndex(localMessageId);
        if (index >= 0) {
          _replaceMessageAt(index, localMessage);
        }
      }
      _localMessageStates[messageId] = _LocalMessageDraft(
        state: _LocalMessageState.pending,
        inputMode: inputMode,
        createdAt: createdAt,
        clientMessageId: messageId,
        content: content,
        attachments: attachments,
        bodyParts: bodyParts,
      );
      _session = _session.copyWith(
        status: SessionStatus.waiting,
        updatedAt: localMessage.createdAt,
        lastMessagePreview: localMessage.content,
        clearPendingApproval: true,
      );
    });
    _jumpToBottom();
    _requestComposerFocusWhileActiveTurnAfterFrame();
    _requestComposerFocusAfterFrame(consumeReturnRequest: false);

    try {
      await _pendingModelUpdate?.timeout(const Duration(seconds: 15));
      await _pendingApprovalModeUpdate?.timeout(const Duration(seconds: 15));
      final domainController = _domainController;
      if (domainController == null) {
        throw StateError('Session controller is not ready');
      }
      await domainController.send(
        content,
        inputMode: inputMode,
        systemPrompt: await _messageSystemPrompt(inputMode),
        providerId: _overrideProviderId,
        reasoningEffort: _overrideReasoningEffort,
        model: _overrideModel,
        commandId: messageId,
        userMessageId: messageId,
        attachments: attachments,
        bodyParts: bodyParts,
      );
      if (!mounted) {
        return false;
      }
      if (_cancellingPendingLocalMessageId == messageId) {
        setState(() {
          _cancellingPendingLocalMessageId = null;
        });
        return false;
      }
      setState(() {
        final draft = _localMessageStates[messageId];
        final localIndex = _messageIndex(messageId);
        if (localIndex >= 0) {
          _replaceMessageAt(localIndex, localMessage);
        }
        if (draft != null) {
          _localMessageStates[messageId] = _LocalMessageDraft(
            state: _LocalMessageState.submitted,
            inputMode: draft.inputMode,
            createdAt: draft.createdAt,
            clientMessageId: draft.clientMessageId,
            content: draft.content,
            attachments: draft.attachments,
            bodyParts: draft.bodyParts,
          );
          _session = _session.copyWith(
            status: SessionStatus.running,
            clearPendingApproval: true,
          );
        }
        _callModeInterruptedCurrentReply = false;
      });
      _returnFocusToComposerAfterReply = true;
      _syncSessionSummaryCache();
      _requestComposerFocusWhileActiveTurnAfterFrame();
      _requestComposerFocusAfterFrame(consumeReturnRequest: false);
      _scheduleRefreshSessionSummary();
      unawaited(_dispatchQueuedLocalMessageIfPossible());
      return true;
    } catch (error) {
      if (!mounted) {
        return false;
      }
      setState(() {
        if (_cancellingPendingLocalMessageId == messageId) {
          _cancellingPendingLocalMessageId = null;
          _localMessageStates.remove(messageId);
          return;
        }
        if (error is SessionDeliveryUnconfirmed) {
          final pending = _localMessageStates[messageId];
          if (pending != null) {
            _localMessageStates[messageId] =
                pending.withState(_LocalMessageState.unconfirmed);
          }
          return;
        }
        _localMessageStates[messageId] = _LocalMessageDraft(
          state: _LocalMessageState.failed,
          inputMode: inputMode,
          createdAt: localMessage.createdAt,
          clientMessageId: messageId,
          content: content,
          attachments: attachments,
          bodyParts: bodyParts,
        );
        _speechError = context.l10n.sendFailed('$error');
        if (_session.status == SessionStatus.waiting &&
            !_hasPendingLocalMessage) {
          _session = _session.copyWith(
            status: switch (_domainController?.state?.session.status) {
              DomainSessionStatus.running => SessionStatus.running,
              DomainSessionStatus.awaitingApproval =>
                SessionStatus.awaitingApproval,
              DomainSessionStatus.failed => SessionStatus.failed,
              DomainSessionStatus.interrupted => SessionStatus.interrupted,
              DomainSessionStatus.idle => SessionStatus.idle,
              null => previousStatus == SessionStatus.waiting
                  ? SessionStatus.idle
                  : previousStatus,
            },
          );
        }
      });
      _syncSessionSummaryCache();
      _syncComposerFocusForSessionStatus(_session.status);
      return false;
    }
  }

  Future<String?> _messageSystemPrompt(String inputMode,
      {bool verifyAdb = true}) async {
    final adbPrompt = verifyAdb
        ? await _client.liveAdbPrompt(_session.id)
        : _client.adbPrompt(_session.id);
    final prompts = <String>[if (adbPrompt != null) adbPrompt];
    if (_session.briefReplyMode &&
        appSettingsController.settings.compressAssistantReplies) {
      final maxChars =
          appSettingsController.settings.compressAssistantReplyMaxChars;
      prompts.add(
        'Keep the assistant reply brief. Summarize what you did concisely, '
        'ideally within $maxChars characters unless the user explicitly asks for '
        'detail.',
      );
    }

    final speechPrompt = _speechPlaybackSystemPrompt(inputMode);
    if (speechPrompt != null) {
      prompts.add(speechPrompt);
    }

    return prompts.isEmpty ? null : prompts.join('\n\n');
  }

  Future<
      ({
        String content,
        List<DomainAttachment> attachments,
        List<MessageBodyPart>? bodyParts
      })> _buildOutgoingMessageContent() async {
    final references = _controller.attachments;
    final content = _controller.displayText.trim();
    if (references.isEmpty) {
      return (
        content: content,
        attachments: const <DomainAttachment>[],
        bodyParts: null
      );
    }
    final parts = _controller.bodyParts;
    final draftValue = _controller.text;
    setState(() => _uploadingAttachments = true);
    try {
      final attachments = await Future.wait(references.map((reference) async {
        final previous = reference.uploaded;
        if (previous != null) {
          return DomainAttachment(
            id: previous.id,
            kind: previous.kind,
            fileName: previous.fileName,
            contentType: previous.contentType,
            sizeBytes: previous.sizeBytes,
            url: previous.url,
            attachmentId: reference.id,
            label: reference.label,
          );
        }
        final local = reference.local!;
        final uploaded = await local.upload(_client);
        return reference.uploaded = DomainAttachment(
          id: uploaded.id,
          kind: local.isImage || uploaded.contentType.startsWith('image/')
              ? 'image'
              : 'file',
          fileName:
              uploaded.fileName.isEmpty ? local.fileName : uploaded.fileName,
          contentType: uploaded.contentType,
          sizeBytes: uploaded.sizeBytes,
          url: _attachmentMarkdownUrl(uploaded),
          attachmentId: reference.id,
          label: reference.label,
        );
      }));
      if (mounted && _controller.text != draftValue) {
        throw StateError('The draft changed during upload');
      }
      return (content: content, attachments: attachments, bodyParts: parts);
    } finally {
      if (mounted) setState(() => _uploadingAttachments = false);
    }
  }

  String _attachmentMarkdownUrl(BridgeUploadResponse uploaded) {
    if (uploaded.localPath.isNotEmpty) {
      return uploaded.localPath;
    }
    if (uploaded.absoluteUrl.isNotEmpty) {
      return uploaded.absoluteUrl;
    }
    return uploaded.url;
  }

  String _contentWithDomainAttachments(
    String content,
    List<DomainAttachment> attachments, {
    List<MessageBodyPart>? bodyParts,
  }) {
    if (bodyParts != null) {
      final byId = {
        for (final attachment in attachments)
          attachment.attachmentId: attachment
      };
      content = bodyParts
          .map((part) => switch (part) {
                MessageTextPart(:final text) => text,
                MessageAttachmentPart(:final attachmentId) => switch (
                      byId[attachmentId]) {
                    final attachment? =>
                      '[\\[${attachment.label}\\]](${attachment.url})',
                    null => '',
                  },
              })
          .join();
    }
    final markdown = attachments.map((attachment) {
      final label = ComposerAttachment.escapeMarkdownLabel(
        attachment.fileName.isEmpty ? 'attachment' : attachment.fileName,
      );
      return attachment.kind == 'image' ||
              attachment.contentType.startsWith('image/')
          ? '![$label](${attachment.url})'
          : '[$label](${attachment.url})';
    }).join('\n\n');
    if (content.trim().isEmpty) return markdown;
    if (markdown.isEmpty) return content;
    return '$content\n\n$markdown';
  }

  String? _speechPlaybackSystemPrompt(String inputMode) {
    if (_callModeEnabled) {
      return 'A voice call is active. Start your final reply with one or two short, '
          'natural sentences in the user’s language covering the outcome, plan, '
          'or the question that blocks progress. Keep paths, file names, code and '
          'command output in a separate paragraph for the written conversation.';
    }
    if (!appSettingsController.settings.speechPlaybackPromptEnabled) {
      return null;
    }
    final shouldPlayReplyBySpeech =
        inputMode == 'voice' || appSettingsController.settings.autoSpeakReplies;
    if (!shouldPlayReplyBySpeech) {
      return null;
    }
    return 'The assistant reply will be played aloud with text-to-speech. '
        'Prefer concise, speech-friendly prose. Avoid long raw URLs, large code '
        'blocks, tables, and other content that is difficult to listen to unless '
        'the user explicitly asks for that content.';
  }

  int _matchingPendingLocalMessageIndex(ChatMessage serverMessage) {
    if (serverMessage.role != MessageRole.user) {
      return -1;
    }

    final matchingEntries = <MapEntry<int, _LocalMessageDraft>>[];
    for (var index = 0; index < _messages.length; index += 1) {
      final item = _messages[index];
      final draft = _localMessageStates[item.id];
      if (draft == null ||
          (draft.state != _LocalMessageState.pending &&
              draft.state != _LocalMessageState.submitted) ||
          item.role != MessageRole.user ||
          item.sessionId != serverMessage.sessionId ||
          item.content != serverMessage.content) {
        continue;
      }
      matchingEntries.add(MapEntry(index, draft));
    }
    if (matchingEntries.isEmpty) {
      return -1;
    }
    matchingEntries.sort((a, b) {
      final createdAtComparison =
          a.value.createdAt.compareTo(b.value.createdAt);
      if (createdAtComparison != 0) {
        return createdAtComparison;
      }
      return a.key.compareTo(b.key);
    });
    return matchingEntries.first.key;
  }

  int _matchingEquivalentLiveMessageIndex(ChatMessage incoming) {
    if (incoming.role == MessageRole.system ||
        incoming.content.trim().isEmpty) {
      return -1;
    }

    for (var index = _messages.length - 1; index >= 0; index -= 1) {
      final existing = _messages[index];
      if (existing.id == incoming.id ||
          existing.role != incoming.role ||
          existing.sessionId != incoming.sessionId ||
          !_messageContentsAreEquivalent(
            incoming.role,
            existing.content,
            incoming.content,
          )) {
        continue;
      }
      if (_localMessageStates.containsKey(existing.id)) {
        continue;
      }
      if (incoming.role == MessageRole.assistant &&
          !_messagesShareTurnAnchor(
            existing,
            incoming,
            existingContext: _messages,
            incomingContext: [..._messages, incoming],
          )) {
        continue;
      }
      if (existing.id.startsWith('local-')) {
        return index;
      }
      final secondsApart =
          existing.createdAt.difference(incoming.createdAt).inSeconds.abs();
      if (secondsApart <= 600) {
        return index;
      }
    }
    return -1;
  }

  int _matchingActiveAssistantReplyIndex(ChatMessage incoming) {
    if (incoming.role != MessageRole.assistant ||
        incoming.content.trim().isEmpty ||
        _session.status != SessionStatus.running) {
      return -1;
    }
    for (var index = _messages.length - 1; index >= 0; index -= 1) {
      final existing = _messages[index];
      if (existing.role != MessageRole.assistant ||
          existing.sessionId != incoming.sessionId ||
          (!_streamingAssistantMessageIds.contains(existing.id) &&
              existing.content.trim().isNotEmpty) ||
          !_messagesShareTurnAnchor(
            existing,
            incoming,
            existingContext: _messages,
            incomingContext: [..._messages, incoming],
          )) {
        continue;
      }
      return index;
    }
    return -1;
  }

  bool _messageContentsAreEquivalent(
    MessageRole role,
    String existing,
    String incoming,
  ) {
    final existingContent = existing.trim();
    final incomingContent = incoming.trim();
    if (existingContent.isEmpty || incomingContent.isEmpty) {
      return false;
    }
    if (existingContent == incomingContent) {
      return true;
    }
    if (role != MessageRole.assistant) {
      return false;
    }
    final shorter = existingContent.length <= incomingContent.length
        ? existingContent
        : incomingContent;
    final longer = existingContent.length <= incomingContent.length
        ? incomingContent
        : existingContent;
    return shorter.length >= 16 &&
        longer.startsWith(shorter) &&
        shorter.length * 100 >= longer.length * 35;
  }

  ChatMessage _preferredEquivalentLiveMessage(
    ChatMessage existing,
    ChatMessage incoming,
  ) {
    if (existing.role == MessageRole.user &&
        incoming.role == MessageRole.user &&
        existing.content.trim() == incoming.content.trim()) {
      final preferred = incoming.id.startsWith('local-') ? existing : incoming;
      final earlierCreatedAt = existing.createdAt.isBefore(incoming.createdAt)
          ? existing.createdAt
          : incoming.createdAt;
      return preferred.copyWith(createdAt: earlierCreatedAt);
    }
    if (existing.role == MessageRole.assistant &&
        incoming.role == MessageRole.assistant) {
      final preferred =
          incoming.content.trim().length > existing.content.trim().length
              ? incoming
              : existing;
      final laterCreatedAt = existing.createdAt.isAfter(incoming.createdAt)
          ? existing.createdAt
          : incoming.createdAt;
      return preferred.copyWith(createdAt: laterCreatedAt);
    }
    if (incoming.content.trim().length != existing.content.trim().length) {
      return incoming.content.trim().length > existing.content.trim().length
          ? incoming
          : existing;
    }
    return incoming.createdAt.isAfter(existing.createdAt) ? incoming : existing;
  }

  Future<void> _cancelReply() async {
    if (_creatingSession || _cancellingReply || _nativeStopPending) {
      return;
    }
    final pendingEntry = _localMessageStates.entries
        .where((entry) => entry.value.state == _LocalMessageState.pending)
        .cast<MapEntry<String, _LocalMessageDraft>?>()
        .firstWhere((_) => true, orElse: () => null);
    if (_session.status == SessionStatus.waiting && pendingEntry != null) {
      final index = _messageIndex(pendingEntry.key);
      final pendingMessage = index >= 0 ? _messages[index] : null;
      setState(() {
        _cancellingPendingLocalMessageId = pendingEntry.key;
        _localMessageStates.remove(pendingEntry.key);
        if (index >= 0) {
          _messages.removeAt(index);
          _reindexMessages();
        }
        _pendingApproval = null;
        _submittingApproval = false;
        _submittingApprovalChoice = null;
        _session = _session.copyWith(
          status: SessionStatus.idle,
          updatedAt: DateTime.now(),
          clearPendingApproval: true,
        );
        if (pendingMessage != null) {
          _controller.text = pendingMessage.content;
          _controller.selection = TextSelection.collapsed(
            offset: _controller.text.length,
          );
        }
      });
      _syncSessionSummaryCache();
      _requestComposerFocusAfterFrame(consumeReturnRequest: false);
      return;
    }
    final domain = _domainController?.state;
    final turnId = domain?.session.activeTurnId;
    final cursor = domain?.agUiCursor;
    if (domain?.supportsDurableCancellation == true &&
        turnId != null &&
        cursor != null) {
      await _requestDurableStop(turnId, AgUiCursor.parse(cursor).epoch);
      return;
    }
    setState(() {
      _cancellingReply = true;
    });
    try {
      final cancelled = await _client.cancelReply(_session.id);
      if (!mounted) {
        return;
      }
      if (!cancelled) {
        setState(() {
          _cancellingReply = false;
        });
        unawaited(_domainController?.recover());
        return;
      }
      setState(() {
        _cancellingReply = false;
        _pendingApproval = null;
        _submittingApproval = false;
        _submittingApprovalChoice = null;
        _setSpeechStatus(context.l10n.replyStopped);
        _session = _session.copyWith(
          status: SessionStatus.idle,
          updatedAt: DateTime.now(),
          clearPendingApproval: true,
        );
      });
      _syncSessionSummaryCache();
      if (_callModeEnabled) {
        unawaited(_maybeResumeCallModeListening());
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _cancellingReply = false;
      });
      unawaited(_domainController?.recover());
    }
  }

  Future<void> _requestDurableStop(String turnId, String epoch) async {
    final sessionId = _session.id;
    if (_stopCommandTurnId != turnId) {
      _stopCommandTurnId = turnId;
      _stopCommandId = null;
    }
    final commandId = _stopCommandId ??= const Uuid().v4();
    setState(() {
      _cancellingReply = true;
      _stopRequestError = null;
    });
    try {
      final receipt = await _client
          .requestDomainCancel(sessionId, turnId, commandId, epoch)
          .timeout(const Duration(seconds: 15));
      if (!mounted || _session.id != sessionId) return;
      if (receipt['status'] == 'rejected') {
        setState(() {
          _stopCommandId = null;
          _stopRequestError =
              receipt['reason'] as String? ?? context.l10n.sessionStopRejected;
        });
      }
    } on SessionCommandHttpException catch (error) {
      if (mounted && _session.id == sessionId && !error.outcomeUnknown) {
        setState(() => _stopRequestError = error.message);
      }
    } catch (_) {
      // Reconcile the original turn. A timeout does not prove that it stopped.
    } finally {
      if (mounted && _session.id == sessionId) {
        setState(() => _cancellingReply = false);
        unawaited(_domainController?.recover());
      }
    }
  }

  Future<void> _enableCallMode() async {
    if (_callModeUnavailableMessage != null) {
      return;
    }
    if (_callModeEnabled || _isListening || _voiceInputStarting) return;
    _callGeneration++;
    setState(() {
      _speechError = null;
      _callModeEnabled = true;
      _callModeMuted = false;
      _voiceInputStarting = false;
      _callModeAwaitingPlaybackCompletion = false;
      _callModeSpokenReplyText = null;
      _callModeCurrentTtsText = null;
      _clearCallModeRecentTtsEcho();
      _callModeInterruptedCurrentReply = false;
      _callModeSubmittingVoiceUtterance = false;
      _completeCallModeCommandAcceptedSpeech();
      _callModeSpeechHintState = null;
    });
    if (!kIsWeb && appSettingsController.settings.realtimeVoice.enabled) {
      final call = _directVoiceCall ??= ConversationVoiceCall(
        client: _client,
        onTranscript: (text) async {
          final activeCall = _callGeneration;
          final submitted = await _submitLocalMessage(
            text,
            inputMode: 'voice',
            preserveComposer: true,
          );
          if (mounted &&
              submitted &&
              _callModeEnabled &&
              activeCall == _callGeneration) {
            await _directVoiceCall?.announce(context.l10n.callReceived);
          }
        },
      )..addListener(_onDirectVoiceChanged);
      await call.start(
          localeId: Localizations.localeOf(context).toLanguageTag());
    } else {
      await _maybeResumeCallModeListening();
    }
  }

  void _onDirectVoiceChanged() {
    if (!mounted) return;
    final direct = _directVoiceCall;
    if (direct == null) return;
    setState(() {
      _callModeEnabled = direct.active;
      if (direct.failed) _speechError = context.l10n.callConnectionFailed;
    });
  }

  Future<void> _disableCallMode() async {
    _callGeneration++;
    final direct = _directVoiceCall;
    if (direct?.active == true) {
      await direct!.stop();
      return;
    }
    final shouldCancelListening =
        (_isListening || _voiceInputStarting) && _useSystemSpeech();
    final shouldCancelBridgeStreaming =
        _streamingAsrActive && _usesBridgeRealtimeSpeechForCallMode();
    final shouldCancelBridgeStarting =
        _voiceInputStarting && _usesBridgeRealtimeSpeechForCallMode();
    _cancelCallModeSpeechHintTimer();
    setState(() {
      _callModeEnabled = false;
      _isListening = false;
      _voiceInputStarting = false;
      _streamingAsrActive = false;
      _clearRecognizedSpeechState();
      _resetBridgeRealtimeUtteranceGateState();
      _callModeAwaitingPlaybackCompletion = false;
      _callModeSpokenReplyText = null;
      _callModeCurrentTtsText = null;
      _clearCallModeRecentTtsEcho();
      _callModeInterruptedCurrentReply = false;
      _callModeSpeechHintState = null;
    });
    _completeCallModeCommandAcceptedSpeech();
    unawaited(_stopSpeaking());
    if (shouldCancelBridgeStreaming || shouldCancelBridgeStarting) {
      await _stopBridgeRealtimeAsr();
    }
    if (shouldCancelListening) {
      try {
        await _speechInputService.cancel();
      } catch (_) {
        // Best effort; disabling call mode should not surface a second error.
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _isListening = false;
        _voiceInputStarting = false;
        _clearRecognizedSpeechState();
        _resetBridgeRealtimeUtteranceGateState();
        _callModeSpeechHintState = null;
      });
    }
  }

  Future<void> _maybeResumeCallModeListening() async {
    final listeningForInterruptions = _shouldListenForCallModeInterruptions;
    if (!_callModeEnabled ||
        _callModeMuted ||
        _directVoiceCall?.active == true ||
        _creatingSession ||
        !_appInForeground ||
        _session.status == SessionStatus.awaitingApproval ||
        _pendingApproval != null ||
        _voiceInputStarting ||
        _isListening ||
        _systemTranscriptCompleting ||
        _streamingAsrActive ||
        _callModeSubmittingVoiceUtterance ||
        (_session.status == SessionStatus.running &&
            !_callModeSendingVoiceUtterance &&
            !listeningForInterruptions) ||
        ((_callModeAwaitingPlaybackCompletion || _isSpeaking) &&
            !listeningForInterruptions) ||
        (_controller.text.trim().isNotEmpty && !listeningForInterruptions) ||
        _callModeUnavailableMessage != null) {
      return;
    }

    if (_usesSystemSpeechForCallMode()) {
      await _toggleListening();
    } else if (_usesBridgeRealtimeSpeechForCallMode()) {
      await _startBridgeRealtimeAsr();
    }
    if (!mounted) {
      return;
    }
    if (_callModeEnabled &&
        !_isListening &&
        _session.status == SessionStatus.idle) {
      setState(() {
        _callModeEnabled = false;
        _callModeAwaitingPlaybackCompletion = false;
        _callModeCurrentTtsText = null;
        _clearCallModeRecentTtsEcho();
      });
    }
  }

  Future<void> _handleCallModeTranscript(
    String transcript, {
    required bool stopListeningFirst,
  }) async {
    if (_systemTranscriptCompleting || !_callModeEnabled || _callModeMuted)
      return;
    final call = _callGeneration;
    _systemTranscriptCompleting = true;
    try {
      if (stopListeningFirst) {
        try {
          await _speechInputService.stopListening();
        } catch (error) {
          if (!mounted) {
            return;
          }
          setState(() {
            _isListening = false;
            _voiceInputStarting = false;
            _callModeEnabled = false;
            _callModeAwaitingPlaybackCompletion = false;
            _callModeCurrentTtsText = null;
            _clearCallModeRecentTtsEcho();
            _speechError = context.l10n.stopVoiceInputFailed('$error');
          });
          return;
        }
      }
      if (!mounted ||
          !_callModeEnabled ||
          _callModeMuted ||
          call != _callGeneration) return;
      final submitted = await _finalizeSystemTranscript(
        transcript,
        autoSend: true,
      );
      if (!mounted || submitted) {
        return;
      }
      setState(() {
        _callModeEnabled = false;
        _callModeAwaitingPlaybackCompletion = false;
        _callModeCurrentTtsText = null;
        _clearCallModeRecentTtsEcho();
      });
    } finally {
      _systemTranscriptCompleting = false;
    }
  }

  BridgeRealtimeAsrConfig _bridgeRealtimeAsrConfig() {
    return BridgeRealtimeAsrConfig(
      sampleRateHz: 16000,
      channels: 1,
      enableVad: false,
    );
  }

  bool get _callModeAllowInterruptions =>
      appSettingsController.settings.callModeAllowInterruptions;

  bool get _shouldListenForCallModeInterruptions {
    if (!_callModeEnabled || !_callModeAllowInterruptions) {
      return false;
    }
    final canStream = _usesBridgeRealtimeSpeechForCallMode();
    if (!canStream) {
      return false;
    }
    return _session.status == SessionStatus.running ||
        _callModeAwaitingPlaybackCompletion ||
        _isSpeaking;
  }

  void _cancelCallModeSpeechHintTimer() {
    _callModeSpeechHintTimer?.cancel();
    _callModeSpeechHintTimer = null;
  }

  bool _selectedRealtimeAsrPluginSupportsStreaming() {
    final plugin = speechPluginRegistry.selectedPluginForCapability(
      SpeechPluginCapability.realtimeAsr,
    );
    if (plugin == null) {
      return false;
    }
    final config = plugin.manifest.configFor(
      SpeechPluginCapability.realtimeAsr,
    );
    return switch (config?.resolvedTransport) {
      SpeechPluginTransport.bridgeOpenAiCompatible ||
      SpeechPluginTransport.realtimeWebsocket =>
        true,
      _ => false,
    };
  }

  String _currentSpeechRouteSignature() {
    final settings = appSettingsController.settings;
    return [
      settings.asrProvider.name,
      settings.ttsProvider.name,
      settings.trimAsrSilence.toString(),
      speechPluginRegistry.selectedPluginIdForCapability(
            SpeechPluginCapability.realtimeAsr,
          ) ??
          '',
      speechPluginRegistry.selectedPluginIdForCapability(
            SpeechPluginCapability.batchAsr,
          ) ??
          '',
      speechPluginRegistry.selectedPluginIdForCapability(
            SpeechPluginCapability.tts,
          ) ??
          '',
    ].join('|');
  }

  void _handleSpeechSettingsChanged() {
    final autoTaskAnalysisEnabled =
        appSettingsController.settings.autoTaskAnalysisEnabled;
    if (mounted && autoTaskAnalysisEnabled != _autoTaskAnalysisEnabled) {
      setState(() => _autoTaskAnalysisEnabled = autoTaskAnalysisEnabled);
    }
    final nextSignature = _currentSpeechRouteSignature();
    if (nextSignature == _speechRouteSignature) {
      return;
    }
    _speechRouteSignature = nextSignature;
    if (!widget.enableSpeechServices) {
      return;
    }
    unawaited(_reinitializeSpeechForRouteChange());
  }

  Future<void> _reinitializeSpeechForRouteChange() async {
    await Future.wait<void>([
      _audioRecordingService.cancel(),
      _speechInputService.cancel(),
      _bridgeRealtimeAsrService.cancel(),
    ]);
    if (!mounted) {
      return;
    }
    setState(() {
      _systemAsrUnavailable = false;
      _systemAsrLocaleId = null;
      _speechReady = false;
      _isListening = false;
      _streamingAsrActive = false;
      _voiceInputStarting = false;
      _callModeEnabled = false;
      _setSpeechStatus(null);
    });
    await _initializeSpeech();
    await _initializeTts();
  }

  void _setCallModeSpeechHintState(_CallModeSpeechHintState? state) {
    if (!mounted || _callModeSpeechHintState == state) {
      return;
    }
    setState(() {
      _callModeSpeechHintState = state;
    });
  }

  void _clearCallModeSpeechHint() {
    _cancelCallModeSpeechHintTimer();
    _setCallModeSpeechHintState(null);
  }

  void _handleCallModeSpeechActivity() {
    if (!_callModeEnabled) {
      return;
    }
    _cancelCallModeSpeechHintTimer();
    _setCallModeSpeechHintState(_CallModeSpeechHintState.speaking);

    final pauseMillis =
        appSettingsController.settings.callModeSpeechPauseMillis;
    final delayMillis = math.max(
      240,
      (pauseMillis * _callModeSpeechHintDelayRatio).round(),
    );
    _callModeSpeechHintTimer = Timer(Duration(milliseconds: delayMillis), () {
      if (!mounted ||
          !_callModeEnabled ||
          !_streamingAsrActive ||
          _recognizedSpeech.trim().isEmpty) {
        return;
      }
      _setCallModeSpeechHintState(_CallModeSpeechHintState.waitingForPause);
    });
  }

  bool _isCallModeTtsEcho(String transcript) {
    if (!_callModeEnabled) {
      return false;
    }
    final now = DateTime.now();
    final recentTtsText = (_callModeRecentTtsExpiresAt != null &&
            now.isBefore(_callModeRecentTtsExpiresAt!))
        ? _callModeRecentTtsText
        : null;
    if (recentTtsText == null && _callModeRecentTtsExpiresAt != null) {
      _clearCallModeRecentTtsEcho();
    }
    final candidates = <String>[
      if (_callModeCurrentTtsText?.trim().isNotEmpty == true)
        _callModeCurrentTtsText!,
      if (recentTtsText?.trim().isNotEmpty == true) recentTtsText!,
      if (_callModeSpokenReplyText?.trim().isNotEmpty == true)
        _callModeSpokenReplyText!,
      if ((_isSpeaking || _callModeAwaitingPlaybackCompletion) &&
          (_lastAssistantReplyText()?.trim().isNotEmpty == true))
        _lastAssistantReplyText()!,
    ];
    if (candidates.isEmpty) {
      return false;
    }
    final normalizedTranscript = _normalizeSpeechEchoText(transcript);
    if (normalizedTranscript.length < 4) {
      return false;
    }
    for (final candidate in candidates) {
      final normalizedReply = _normalizeSpeechEchoText(candidate);
      if (normalizedReply.length < 4) {
        continue;
      }
      if (normalizedReply.contains(normalizedTranscript) ||
          normalizedTranscript.contains(normalizedReply)) {
        return true;
      }

      final transcriptTokens = _speechEchoTokens(normalizedTranscript);
      final replyTokens = _speechEchoTokens(normalizedReply).toSet();
      if (transcriptTokens.length < 3 || replyTokens.length < 3) {
        continue;
      }
      final overlap =
          transcriptTokens.where((token) => replyTokens.contains(token)).length;
      if (overlap / transcriptTokens.length >= 0.72) {
        return true;
      }
    }
    return false;
  }

  String _normalizeSpeechEchoText(String value) {
    final buffer = StringBuffer();
    for (final rune in value.runes) {
      final ch = String.fromCharCode(rune).toLowerCase();
      if (RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(ch)) {
        buffer.write(ch);
      }
    }
    return buffer.toString();
  }

  List<String> _speechEchoTokens(String value) {
    final tokens = <String>[];
    for (var index = 0; index < value.length; index += 1) {
      final end = math.min(value.length, index + 2);
      tokens.add(value.substring(index, end));
    }
    return tokens;
  }

  String? _lastAssistantReplyText() {
    for (final message in _messages.reversed) {
      if (message.role == MessageRole.assistant &&
          message.content.trim().isNotEmpty) {
        return message.content;
      }
    }
    return null;
  }

  Future<void> _handleCallModeSpeechStarted() async {
    if (!_callModeEnabled ||
        !_callModeAllowInterruptions ||
        _callModeInterruptedCurrentReply ||
        _callModeInterrupting) {
      return;
    }
    final shouldStopSpeaking =
        _isSpeaking || _callModeAwaitingPlaybackCompletion;
    final shouldCancelReply =
        _session.status == SessionStatus.running && !_cancellingReply;
    if (!shouldStopSpeaking && !shouldCancelReply) {
      return;
    }

    _callModeInterrupting = true;
    _callModeInterruptedCurrentReply = true;
    try {
      if (shouldStopSpeaking) {
        await _stopSpeaking();
      }
      if (shouldCancelReply) {
        await _cancelReply();
      } else if (_callModeEnabled) {
        unawaited(_maybeResumeCallModeListening());
      }
    } finally {
      _callModeInterrupting = false;
    }
  }

  Future<bool> _finalizeSystemTranscript(
    String transcript, {
    required bool autoSend,
  }) async {
    final trimmedTranscript = transcript.trim();
    _clearRecognizedSpeechState();
    if (!mounted) {
      return false;
    }
    if (trimmedTranscript.isEmpty) {
      setState(() {
        _isListening = false;
        _voiceInputStarting = false;
        _speechError = context.l10n.voiceTranscriptionNoResult;
      });
      if (autoSend) {
        unawaited(_maybeResumeCallModeListening());
      }
      return false;
    }

    setState(() {
      _isListening = false;
      _voiceInputStarting = false;
      if (!autoSend) {
        _insertVoiceTranscriptAtSelection(trimmedTranscript);
      }
      _setSpeechStatus(context.l10n.voiceTranscriptionComplete);
    });

    if (!autoSend) {
      return true;
    }
    final call = _callGeneration;
    if (appSettingsController.settings.callModeResultsOnly) {
      await _speakCallModeCommandAcceptedBeforeListening();
      if (!mounted ||
          !_callModeEnabled ||
          _callModeMuted ||
          call != _callGeneration) return false;
    }
    final submitted = await _submitLocalMessage(
      trimmedTranscript,
      inputMode: 'voice',
      preserveComposer: true,
    );
    if (submitted && _callModeEnabled && _callModeAllowInterruptions) {
      unawaited(_maybeResumeCallModeListening());
    }
    return submitted;
  }

  Future<void> _startBridgeRealtimeAsr(
      {bool insertFinalTranscript = true}) async {
    if (_streamingAsrActive) {
      return;
    }
    if (_voiceInputStarting) {
      return;
    }
    if (!_speechReady) {
      setState(() {
        _voiceInputStarting = true;
        _setSpeechStatus(context.l10n.reinitializingVoiceInput);
      });
      await _initializeSpeech();
      if (!_speechReady) {
        if (mounted) {
          setState(() {
            _voiceInputStarting = false;
          });
        }
        return;
      }
    }

    setState(() {
      _setSpeechStatus(context.l10n.callModePreparingListening);
      _voiceInputStarting = true;
      _clearRecognizedSpeechState();
      _resetBridgeRealtimeUtteranceGateState();
      _callModeSpeechHintState = null;
    });

    final startedForCallMode = _callModeEnabled;
    final trimSilence = appSettingsController.settings.trimAsrSilence;
    var completedInput = '';
    final call = _callGeneration;
    final input = _callInputGeneration;
    bool isCurrent() =>
        mounted &&
        (!startedForCallMode ||
            (_callModeEnabled &&
                !_callModeMuted &&
                call == _callGeneration &&
                input == _callInputGeneration));
    try {
      debugPrint('[call-mode] starting bridge realtime ASR');
      final audioStream =
          (await _audioRecordingService.startStream()).asBroadcastStream();
      if (!isCurrent()) {
        await _audioRecordingService.cancel();
        return;
      }
      final localVadStart =
          trimSilence ? null : _startLocalVadForCallMode(audioStream);
      await _bridgeRealtimeAsrService.start(
        audioStream: audioStream,
        config: _bridgeRealtimeAsrConfig(),
        onUtterance: (utterance) {
          debugPrint(
            '[call-mode] bridge utterance final=${utterance.isFinal} ',
          );
          if (!isCurrent()) {
            return;
          }
          if (_callModeSubmittingVoiceUtterance &&
              !_callModeSendingVoiceUtterance) {
            return;
          }
          final rawTranscript = utterance.text;
          final transcriptText = rawTranscript;
          final isMeaningfulTranscript = _isMeaningfulVoiceTranscript(
            transcriptText,
          );
          final isSubstantialTranscript = _isSubstantialVoiceTranscript(
            transcriptText,
          );
          final accepted = utterance.speakerAccepted;
          final ttsEcho = accepted && _isCallModeTtsEcho(transcriptText);
          final pendingVerification = utterance.pendingVerification;
          final rejected = utterance.rejected || ttsEcho;
          final rejectedSpeaker = utterance.speakerFilterActive &&
              utterance.speakerVerified &&
              utterance.speakerMatched == false;
          final rejectedOther = rejected && !rejectedSpeaker;
          if (utterance.isFinal) {
            _localVadFinalizingUtterance = false;
            debugPrint(
              '[call-mode] bridge final gate accepted=$accepted ttsEcho=$ttsEcho '
              'speakerAccepted=${utterance.speakerAccepted}',
            );
          }
          final canInterruptCurrentSpeech =
              !_isSpeaking || utterance.speakerFilterActive;
          if (_callModeEnabled &&
              isSubstantialTranscript &&
              accepted &&
              !ttsEcho &&
              canInterruptCurrentSpeech) {
            _handleCallModeSpeechActivity();
            _callModeInterruptFuture = _handleCallModeSpeechStarted();
          }
          if (!isMeaningfulTranscript) {
            if (utterance.isFinal && _callModeEnabled) {
              unawaited(_handleBridgeRealtimeFinalUtterance(transcriptText));
            }
            return;
          }
          setState(() {
            if (startedForCallMode || insertFinalTranscript) {
              _recognizedSpeech = transcriptText;
            } else {
              _recognizedSpeech = '$completedInput $transcriptText'.trim();
              if (utterance.isFinal) completedInput = _recognizedSpeech;
            }
            _recognizedSpeechPendingSpeakerVerification = pendingVerification;
            _recognizedSpeechRejectedSpeaker = rejectedSpeaker;
            _recognizedSpeechRejectedWakeWord = false;
            _recognizedSpeechRejectedOther = rejectedOther;
            if (!_callModeEnabled &&
                utterance.isFinal &&
                insertFinalTranscript) {
              _insertVoiceTranscriptAtSelection(transcriptText);
            }
            if (utterance.isFinal) {
              _setSpeechStatus(context.l10n.voiceTranscriptionComplete);
            }
          });
          if (utterance.isFinal && _callModeEnabled && accepted && !ttsEcho) {
            _setSpeechStatus(context.l10n.voiceTranscriptionComplete);
            debugPrint(
              '[call-mode] bridge command accepted for agent submit',
            );
            final shouldWaitForInterrupt = _callModeInterruptFuture != null;
            _callModeSubmittingVoiceUtterance = true;
            unawaited(
              _handleBridgeRealtimeFinalUtterance(
                transcriptText,
                waitForInterrupt: shouldWaitForInterrupt,
              ),
            );
          }
        },
        onError: (error) {
          debugPrint('[call-mode] bridge ASR error: $error');
          if (!mounted) {
            return;
          }
          if (startedForCallMode && !isCurrent()) {
            return;
          }
          setState(() {
            _isListening = false;
            _voiceInputStarting = false;
            _streamingAsrActive = false;
            _callModeEnabled = false;
            _callModeAwaitingPlaybackCompletion = false;
            _callModeCurrentTtsText = null;
            _clearCallModeRecentTtsEcho();
            _callModeSubmittingVoiceUtterance = false;
            _speechError = context.l10n.voiceTranscriptionFailed(error);
          });
        },
        onSpeechStarted: () {
          debugPrint('[call-mode] bridge VAD speech_started');
          if (trimSilence && startedForCallMode && isCurrent()) {
            _handleCallModeSpeechActivity();
            _callModeInterruptFuture = _handleCallModeSpeechStarted();
          }
        },
      );
      await localVadStart;
      if (!mounted) {
        return;
      }
      if (startedForCallMode && !isCurrent()) {
        await _stopBridgeRealtimeAsr();
        return;
      }
      setState(() {
        _voiceInputStarting = false;
        _setSpeechStatus(context.l10n.voiceInputInProgress);
        _isListening = true;
        _streamingAsrActive = true;
      });
      debugPrint(
        '[call-mode] bridge realtime listening; wakeWord=${_usesWakeWordForBridgeCallMode()} '
        'state=${_usesWakeWordForBridgeCallMode() ? 'waiting_for_kws' : 'listening_for_command'}',
      );
    } catch (error) {
      debugPrint('[call-mode] failed to start bridge ASR: $error');
      await _cancelBridgeRealtimeAsrServices();
      if (!mounted) {
        return;
      }
      if (startedForCallMode && !isCurrent()) {
        setState(() {
          _voiceInputStarting = false;
          _isListening = false;
          _streamingAsrActive = false;
        });
        return;
      }
      setState(() {
        _voiceInputStarting = false;
        _isListening = false;
        _streamingAsrActive = false;
        _speechError = context.l10n.startVoiceInputFailed('$error');
      });
    }
  }

  Future<void> _startLocalVadForCallMode(Stream<Uint8List> audioStream) async {
    if (!_callModeEnabled || _localVadActive) {
      return;
    }
    await _localVadService.start(
      audioStream: audioStream,
      onSpeechStarted: () {
        debugPrint('[call-mode] local VAD speech_started');
        if (!mounted || !_callModeEnabled) {
          return;
        }
        _handleCallModeSpeechActivity();
        _callModeInterruptFuture = _handleCallModeSpeechStarted();
      },
      minSilenceDuration: math.max(
        0.2,
        math.min(
          5.0,
          appSettingsController.settings.callModeSpeechPauseMillis / 1000,
        ),
      ),
      onSpeechEnded: (_) {
        debugPrint('[call-mode] local VAD speech_ended');
        _finishRealtimeUtteranceForLocalVad();
      },
      onError: (error) {
        debugPrint('[call-mode] local VAD error: $error');
      },
    );
    _localVadActive = _localVadService.isListening;
  }

  void _finishRealtimeUtteranceForLocalVad() {
    if (!_callModeEnabled ||
        !_streamingAsrActive ||
        appSettingsController.settings.trimAsrSilence ||
        _localVadFinalizingUtterance) {
      return;
    }
    _localVadFinalizingUtterance = true;
    unawaited(
      _bridgeRealtimeAsrService.finish().catchError((error) {
        _localVadFinalizingUtterance = false;
        debugPrint('[call-mode] failed to finish local VAD segment: $error');
      }),
    );
  }

  Future<void> _cancelBridgeRealtimeAsrServices() async {
    try {
      await _localVadService.cancel();
      _localVadActive = false;
    } catch (error) {
      debugPrint('[call-mode] failed to cancel local VAD: $error');
    }
    try {
      await _bridgeRealtimeAsrService.cancel();
    } catch (error) {
      debugPrint('[call-mode] failed to cancel bridge realtime ASR: $error');
    }
    try {
      await _audioRecordingService.cancel();
    } catch (error) {
      debugPrint('[call-mode] failed to cancel audio recording: $error');
    }
  }

  Future<String> _finishBridgeVoiceInput() async {
    try {
      if (appSettingsController.settings.trimAsrSilence) {
        await _audioRecordingService.stop();
        await _bridgeRealtimeAsrService
            .finish()
            .timeout(const Duration(seconds: 24));
      }
      return _recognizedSpeech.trim();
    } catch (error) {
      if (mounted) {
        setState(() {
          _speechError = context.l10n.voiceTranscriptionFailed('$error');
        });
      }
      return _recognizedSpeech.trim();
    } finally {
      await _stopBridgeRealtimeAsr();
    }
  }

  Future<void> _stopBridgeRealtimeAsr({
    bool clearSubmittingVoiceUtterance = true,
  }) async {
    _clearCallModeSpeechHint();
    await _cancelBridgeRealtimeAsrServices();
    if (!mounted) {
      return;
    }
    setState(() {
      _isListening = false;
      _voiceInputStarting = false;
      _streamingAsrActive = false;
      _localVadFinalizingUtterance = false;
      _clearRecognizedSpeechState();
      _resetBridgeRealtimeUtteranceGateState();
      if (clearSubmittingVoiceUtterance) {
        _callModeSubmittingVoiceUtterance = false;
        _completeCallModeCommandAcceptedSpeech();
      }
      if (!_callModeEnabled) {
        _setSpeechStatus(null);
      }
    });
  }

  Future<void> _handleBridgeRealtimeFinalUtterance(
    String transcript, {
    bool waitForInterrupt = true,
  }) async {
    final call = _callGeneration;
    _clearCallModeSpeechHint();
    final trimmedTranscript = transcript.trim();
    if (!mounted ||
        !_callModeEnabled ||
        _callModeMuted ||
        call != _callGeneration) {
      return;
    }
    if (!_isMeaningfulVoiceTranscript(trimmedTranscript)) {
      setState(() {
        _clearRecognizedSpeechState();
        _resetBridgeRealtimeUtteranceGateState();
        _setSpeechStatus(context.l10n.voiceInputInProgress);
      });
      return;
    }
    setState(() {
      _recognizedSpeech = trimmedTranscript;
      _recognizedSpeechPendingSpeakerVerification = false;
      _recognizedSpeechRejectedSpeaker = false;
      _recognizedSpeechRejectedWakeWord = false;
      _recognizedSpeechRejectedOther = false;
      _callModeSubmittingVoiceUtterance = true;
      _callModeSendingVoiceUtterance = false;
      if (!_callModeEnabled) {
        _insertVoiceTranscriptAtSelection(trimmedTranscript);
      }
      _setSpeechStatus(context.l10n.voiceTranscriptionComplete);
    });
    final pauseBridgeListeningForAck =
        _streamingAsrActive && _usesBridgeRealtimeSpeechForCallMode();
    if (pauseBridgeListeningForAck) {
      await _stopBridgeRealtimeAsr(clearSubmittingVoiceUtterance: false);
      if (!mounted) {
        return;
      }
    }
    await _speakCallModeCommandAcceptedBeforeListening();
    if (!mounted) {
      return;
    }
    if (_callModeAllowInterruptions) {
      setState(() {
        _callModeSubmittingVoiceUtterance = false;
        _callModeSendingVoiceUtterance = true;
      });
      unawaited(_maybeResumeCallModeListening());
    }
    if (!_callModeAllowInterruptions) {
      await _stopBridgeRealtimeAsr();
      if (!mounted) {
        return;
      }
    } else {
      final interruptFuture = _callModeInterruptFuture;
      if (waitForInterrupt && interruptFuture != null) {
        await interruptFuture;
        if (!mounted) {
          return;
        }
      } else if (_session.status == SessionStatus.running &&
          !_cancellingReply) {
        await _cancelReply();
        if (!mounted) {
          return;
        }
      }
    }
    if (!mounted ||
        !_callModeEnabled ||
        _callModeMuted ||
        call != _callGeneration) return;
    var submitted = false;
    try {
      submitted = await _submitLocalMessage(
        trimmedTranscript,
        inputMode: 'voice',
        preserveComposer: true,
      );
      debugPrint(
        '[call-mode] bridge final submit completed submitted=$submitted',
      );
    } finally {
      if (mounted) {
        setState(() {
          _callModeSendingVoiceUtterance = false;
        });
      }
    }
    if (mounted && !_callModeSendingVoiceUtterance) {
      setState(() {
        _callModeSubmittingVoiceUtterance = false;
        if (submitted) {
          _clearRecognizedSpeechState();
          _resetBridgeRealtimeUtteranceGateState();
        }
      });
    }
    if (submitted && _callModeEnabled && _callModeAllowInterruptions) {
      unawaited(_maybeResumeCallModeListening());
    }
    if (!mounted || submitted) {
      return;
    }
    setState(() {
      _callModeEnabled = false;
      _callModeAwaitingPlaybackCompletion = false;
      _callModeCurrentTtsText = null;
      _clearCallModeRecentTtsEcho();
    });
  }

  bool _isQueuedInput(String messageId) {
    final localState = _localMessageStates[messageId]?.state;
    final domainState = _domainInputStates[messageId];
    if (_projectedOutboxIds.contains(messageId)) return true;
    return localState == _LocalMessageState.queued ||
        localState == _LocalMessageState.serverQueued ||
        localState == _LocalMessageState.steering ||
        localState == _LocalMessageState.failed ||
        domainState == DomainEntityState.pending ||
        domainState == DomainEntityState.failed;
  }

  List<_ConversationTurn> _buildConversationTurns(
    Iterable<ChatMessage> messages,
  ) {
    final turns = <_ConversationTurn>[];
    final byUserId = <String, _ConversationTurn>{};
    _ConversationTurn? currentTurn;
    _ConversationTurn? activeReplyTurn;
    for (final message in messages) {
      if (message.role == MessageRole.user) {
        currentTurn = _ConversationTurn(id: message.id, userMessage: message);
        turns.add(currentTurn);
        byUserId[message.id] = currentTurn;
        if (!_isQueuedInput(message.id)) {
          activeReplyTurn = currentTurn;
        }
        continue;
      }

      currentTurn =
          byUserId[message.replyToMessageId] ?? activeReplyTurn ?? currentTurn;
      if (currentTurn == null) {
        currentTurn = _ConversationTurn(id: 'orphan-${message.id}');
        turns.add(currentTurn);
      }

      if (message.failedTurnId != null) {
        currentTurn.entries.add(_TurnEntry.failed(message));
      } else if (message.role == MessageRole.system) {
        currentTurn.addToolMessage(message);
      } else {
        currentTurn.addAssistantMessage(message);
      }
    }
    return turns;
  }

  int _conversationTurnsFingerprint() {
    // ChatMessage has no value equality, and every projection rebuilds the
    // list with fresh instances. Hashing identities therefore invalidated the
    // turn cache on every streaming frame even when nothing visible changed.
    var fingerprint = Object.hashAll(_messages.map(_messageFingerprint));
    for (final entry in _localMessageStates.entries) {
      if (_isQueuedInput(entry.key)) {
        fingerprint = Object.hash(fingerprint, entry.key);
      }
    }
    return fingerprint;
  }

  static int _messageFingerprint(ChatMessage message) {
    return Object.hash(
      message.id,
      message.role.index,
      message.content,
      message.createdAt.microsecondsSinceEpoch,
      message.replyToMessageId,
      message.failedTurnId,
      _stablePayloadFingerprint(message.activityPayload),
    );
  }

  /// JSON-shaped values are decoded into fresh maps and lists on every frame,
  /// so tool payloads need a structural fingerprint to keep `_turns` cached.
  static int _stablePayloadFingerprint(Object? value) {
    if (value == null) return 0;
    if (value is List) {
      var hash = 0x1f;
      for (final item in value) {
        hash = Object.hash(hash, _stablePayloadFingerprint(item));
      }
      return hash;
    }
    if (value is Map) {
      final entries = value.entries.toList()
        ..sort((left, right) =>
            left.key.toString().compareTo(right.key.toString()));
      var hash = 0x3d;
      for (final entry in entries) {
        hash = Object.hash(
          hash,
          entry.key.toString(),
          _stablePayloadFingerprint(entry.value),
        );
      }
      return hash;
    }
    return value.hashCode;
  }

  List<_ConversationTurn> get _turns {
    final fingerprint = _conversationTurnsFingerprint();
    if (_cachedTurnsFingerprint == fingerprint && _cachedTurns != null) {
      return _cachedTurns!;
    }
    final turns = List<_ConversationTurn>.unmodifiable(
      _buildConversationTurns(_messages).reversed,
    );
    _cachedTurnsFingerprint = fingerprint;
    _cachedTurns = turns;
    return turns;
  }

  bool get _canLoadOlderMessages =>
      _hasMoreOlderMessages && _olderMessagesCursor != null;

  Future<void> _loadOlderMessages() async {
    final domainController = _domainController;
    if (_expandingHistory ||
        !_hasMoreOlderMessages ||
        domainController == null) {
      return;
    }
    setState(() {
      _expandingHistory = true;
    });
    try {
      await domainController.loadOlderTurns();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _speechError = context.l10n.loadMessagesFailed('$error');
      });
    } finally {
      if (mounted) setState(() => _expandingHistory = false);
    }
  }

  void _expandVisibleHistory() {
    unawaited(_loadOlderMessages());
  }

  void _scheduleAutoBackfillHistoryIfNeeded({int remainingPasses = 6}) {
    if (_autoBackfillHistoryScheduled || remainingPasses <= 0) {
      return;
    }
    _autoBackfillHistoryScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoBackfillHistoryScheduled = false;
      if (!mounted ||
          _loadingMessages ||
          _creatingSession ||
          _expandingHistory ||
          !_canLoadOlderMessages) {
        return;
      }
      if (!_scrollController.hasClients) {
        _scheduleAutoBackfillHistoryIfNeeded(
          remainingPasses: remainingPasses - 1,
        );
        return;
      }

      final position = _scrollController.position;
      if (position.maxScrollExtent > _topHistoryExpandThreshold) {
        return;
      }

      unawaited(
        _loadOlderMessages().then((_) {
          if (!mounted) {
            return;
          }
          _scheduleAutoBackfillHistoryIfNeeded(
            remainingPasses: remainingPasses - 1,
          );
        }),
      );
    });
  }

  String? get _activeTurnId {
    for (var index = _messages.length - 1; index >= 0; index -= 1) {
      final message = _messages[index];
      if (message.role == MessageRole.user) {
        if (!_isQueuedInput(message.id)) {
          return message.id;
        }
      }
    }
    return null;
  }

  Future<void> _showAllSystemMessages({
    required String turnId,
    required List<ChatMessage> systemMessages,
  }) async {
    if (systemMessages.isEmpty) {
      return;
    }
    final brightness = Theme.of(context).brightness;
    final displayMessages = _compactToolMessages(
      systemMessages
          .where((message) => !_isPiLifecycleMessage(message))
          .toList(),
    );

    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.panelFor(brightness),
        title: Text(context.l10n.allToolActivity),
        content: SizedBox(
          width: 360,
          height: 420,
          child: ListView.separated(
            itemCount: displayMessages.length,
            itemBuilder: (context, index) => InkWell(
              onTap: () => _showToolMessageDetail(displayMessages[index]),
              borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: AppSpacing.micro,
                  horizontal: AppSpacing.textStack,
                ),
                child: Text(
                  _toolMessagePreview(displayMessages[index]),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(height: 1.4),
                ),
              ),
            ),
            separatorBuilder: (_, __) =>
                Divider(height: 16, color: AppColors.outlineFor(brightness)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() {
                _unreadToolCounts.remove(turnId);
              });
              Navigator.of(context).pop();
            },
            child: Text(context.l10n.close),
          ),
        ],
      ),
    );
  }

  bool _isPiLifecycleMessage(ChatMessage message) {
    final content = message.content.trimLeft();
    return content.startsWith('[pi]') || content.startsWith('[pi:turn');
  }

  List<ChatMessage> _compactToolMessages(List<ChatMessage> messages) {
    final compacted = <ChatMessage>[];
    for (final message in messages) {
      final current = _parseToolMessage(message.content);
      final previous =
          compacted.isEmpty ? null : _parseToolMessage(compacted.last.content);
      final currentCompleted =
          current?.phaseLabel == context.l10n.phaseCompleted;
      final previousInProgress =
          previous?.phaseLabel == context.l10n.phaseStarted ||
              previous?.phaseLabel == context.l10n.phaseRunning;
      final sameActivity = current != null &&
          previous != null &&
          current.kindLabel == previous.kindLabel &&
          current.primary == previous.primary;
      if (currentCompleted && previousInProgress && sameActivity) {
        compacted[compacted.length - 1] = message;
      } else {
        compacted.add(message);
      }
    }
    return compacted;
  }

  Future<void> _showToolMessageDetail(ChatMessage message) async {
    final parsed = _parseToolMessage(message.content);
    final brightness = Theme.of(context).brightness;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.panelFor(brightness),
        title: Text(context.l10n.toolActivityDetail),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: message.activityPayload != null &&
                    message.activityPayload!.isNotEmpty
                ? _buildActivityPayloadDetail(
                    message.activityPayload!, message.content)
                : parsed == null
                    ? SelectableText(
                        message.content,
                        style: const TextStyle(height: 1.5),
                      )
                    : _buildStructuredToolDetail(parsed, message.content),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.close),
          ),
        ],
      ),
    );
  }

  Future<void> _readMcpResource(String server, String uri) async {
    try {
      final result = await _client
          .mcpRequest('rpc', method: 'POST', sessionId: _session.id, body: {
        'method': 'mcpServer/resource/read',
        'params': {'server': server, 'uri': uri},
      });
      if (!mounted) return;
      await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
                title: Text(uri),
                content: SizedBox(
                    width: 640,
                    child: SingleChildScrollView(
                        child: McpContentView(
                            value: result,
                            onReadResource: (uri) =>
                                _readMcpResource(server, uri)))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: Text(context.l10n.close)),
                ],
              ));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(AppSnackBar(isError: true, content: Text('$error')));
    }
  }

  Widget _buildActivityPayloadDetail(
    Map<String, dynamic> payload,
    String rawContent,
  ) {
    if (payload['source'] == 'codex_mcp') {
      return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${payload['server']} / ${payload['tool_name']}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            if (payload['duration_ms'] != null)
              Text('${payload['duration_ms']} ms'),
            if (payload['args'] != null)
              _detailBlock(context.l10n.detailContent,
                  const JsonEncoder.withIndent('  ').convert(payload['args'])),
            if (payload['result'] != null)
              McpContentView(
                value: payload['result'],
                onReadResource: (uri) =>
                    _readMcpResource('${payload['server']}', uri),
              ),
            if (payload['error'] != null)
              SelectableText(
                  const JsonEncoder.withIndent('  ').convert(payload['error'])),
          ]);
    }
    final brightness = Theme.of(context).brightness;
    final toolName = payload['tool_name'] as String?;
    final args = payload['args'];
    final partial = payload['partial_result'];
    final result = payload['result'];
    final isError = payload['is_error'] == true;

    String formatValue(Object? value) {
      if (value == null) return '';
      if (value is String) return value;
      return const JsonEncoder.withIndent('  ').convert(value);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (toolName != null && toolName.isNotEmpty)
          _detailRow(context.l10n.detailType, toolName),
        if (args != null)
          _detailBlock(
            context.l10n.detailContent,
            _formatPiToolArguments(toolName, args, formatValue),
          ),
        if (partial != null) ...[
          const SizedBox(height: AppSpacing.fieldGap),
          _detailBlock(context.l10n.detailExtra, formatValue(partial)),
        ],
        if (result != null) ...[
          const SizedBox(height: AppSpacing.fieldGap),
          _detailBlock(
            isError
                ? context.l10n.detailExtra
                : context.l10n.toolSecondaryResult,
            formatValue(result),
          ),
        ],
        if (payload['error'] != null) ...[
          const SizedBox(height: AppSpacing.fieldGap),
          _detailBlock(context.l10n.detailExtra, formatValue(payload['error'])),
        ],
        const SizedBox(height: AppSpacing.block),
        Text(
          context.l10n.detailRawContent,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.mutedSoftFor(brightness),
          ),
        ),
        const SizedBox(height: AppSpacing.compact),
        SelectableText(rawContent, style: const TextStyle(height: 1.5)),
      ],
    );
  }

  String _formatPiToolArguments(
    String? toolName,
    Object? args,
    String Function(Object?) formatValue,
  ) {
    if (args is! Map) return formatValue(args);
    String value(String key) => '${args[key] ?? ''}'.trim();
    switch (toolName) {
      case 'grep':
        final pattern = value('pattern');
        final path = value('path');
        final glob = value('glob');
        final limit = value('limit');
        return [
          if (pattern.isNotEmpty) 'pattern: $pattern',
          if (path.isNotEmpty) 'path: $path',
          if (glob.isNotEmpty) 'glob: $glob',
          if (limit.isNotEmpty) 'limit: $limit',
        ].join('\n');
      case 'find':
        final pattern = value('pattern');
        final path = value('path');
        return [
          if (pattern.isNotEmpty) 'pattern: $pattern',
          if (path.isNotEmpty) 'path: $path',
        ].join('\n');
      case 'ls':
      case 'read':
        final path = value('path');
        final offset = value('offset');
        final limit = value('limit');
        return [
          if (path.isNotEmpty) 'path: $path',
          if (offset.isNotEmpty) 'offset: $offset',
          if (limit.isNotEmpty) 'limit: $limit',
        ].join('\n');
      case 'bash':
        final command = value('command');
        return command.isEmpty ? formatValue(args) : command;
      case 'todo':
        final items = args['items'];
        return items == null ? formatValue(args) : formatValue(items);
      case 'hashline_edit':
        final edits = args['edits'];
        return edits is List ? '${edits.length} edits' : formatValue(args);
      default:
        return formatValue(args);
    }
  }

  Widget _buildStructuredToolDetail(
    _ParsedToolMessage parsed,
    String rawContent,
  ) {
    final brightness = Theme.of(context).brightness;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _detailRow(context.l10n.detailType, parsed.kindLabel),
        if (parsed.phaseLabel != null)
          _detailRow(context.l10n.detailPhase, parsed.phaseLabel!),
        if (parsed.primary != null && parsed.primary!.isNotEmpty)
          parsed.primaryIsList
              ? _detailList(
                  parsed.primaryLabel ?? context.l10n.detailContent,
                  <String>[parsed.primary!, ...parsed.secondaryItems],
                )
              : _detailBlock(
                  parsed.primaryLabel ?? context.l10n.detailContent,
                  parsed.primary!,
                ),
        if (!parsed.primaryIsList && parsed.secondaryItems.isNotEmpty)
          _detailList(
            parsed.secondaryLabel ?? context.l10n.detailItems,
            parsed.secondaryItems,
          ),
        if (parsed.trailingNote != null && parsed.trailingNote!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.fieldGap),
          _detailRow(context.l10n.detailExtra, parsed.trailingNote!),
        ],
        const SizedBox(height: AppSpacing.block),
        Text(
          context.l10n.detailRawContent,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.mutedSoftFor(brightness),
          ),
        ),
        const SizedBox(height: AppSpacing.compact),
        SelectableText(rawContent, style: const TextStyle(height: 1.5)),
      ],
    );
  }

  Widget _detailRow(String label, String value) {
    final brightness = Theme.of(context).brightness;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.fieldGap),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 52,
            child: Text(
              label,
              style: TextStyle(
                color: AppColors.mutedSoftFor(brightness),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(child: Text(value, style: const TextStyle(height: 1.5))),
        ],
      ),
    );
  }

  Widget _detailBlock(String label, String value) {
    final brightness = Theme.of(context).brightness;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: AppColors.mutedSoftFor(brightness),
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.stackTight),
        SelectableText(value, style: const TextStyle(height: 1.5)),
      ],
    );
  }

  Widget _detailList(String label, List<String> items) {
    final brightness = Theme.of(context).brightness;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: AppColors.mutedSoftFor(brightness),
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.stackTight),
        ...items.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.stackTight),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.stackTight),
                  child: Icon(
                    Icons.circle,
                    size: AppSpacing.stackTight,
                    color: AppColors.mutedSoftFor(brightness),
                  ),
                ),
                const SizedBox(width: AppSpacing.compact),
                Expanded(
                  child: SelectableText(
                    item,
                    style: const TextStyle(height: 1.5),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  _ParsedToolMessage? _parseToolMessage(String content) {
    final text = content.trim();
    if (!text.startsWith('[')) {
      return null;
    }
    final end = text.indexOf(']');
    if (end <= 1) {
      return null;
    }

    final tag = text.substring(1, end);
    final remainder = text.substring(end + 1).trim();

    if (tag.startsWith('pi:')) {
      final parts = tag.split(':');
      final tool = parts.length > 1 ? parts[1] : 'pi';
      final phase = parts.length > 2 ? parts.sublist(2).join(':') : null;
      return _ParsedToolMessage(
        kindLabel: _piToolLabel(tool),
        phaseLabel: phase == null ? null : _phaseLabel(phase),
        primaryLabel: context.l10n.detailContent,
        primary: remainder,
      );
    }

    if (tag.startsWith('command:')) {
      final phase = tag.split(':').skip(1).join(':');
      final exitMatch = RegExp(
        r'^(.*)\s+\(exit\s+(-?\d+)\)$',
      ).firstMatch(remainder);
      return _ParsedToolMessage(
        kindLabel: context.l10n.toolKindCommand,
        phaseLabel: _phaseLabel(phase),
        primaryLabel: context.l10n.toolPrimaryCommand,
        primary: exitMatch?.group(1)?.trim() ?? remainder,
        secondaryLabel: context.l10n.toolSecondaryResult,
        secondaryItems: exitMatch == null
            ? const []
            : [context.l10n.toolExitCode(exitMatch.group(2)!)],
      );
    }

    if (tag.startsWith('file:')) {
      final phase = tag.split(':').skip(1).join(':');
      final moreMatch = RegExp(r'\+(\d+)\s+more$').firstMatch(remainder);
      final cleanedRemainder = moreMatch == null
          ? remainder
          : remainder.substring(0, moreMatch.start).trim();
      final files = cleanedRemainder
          .split(',')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList(growable: false);
      return _ParsedToolMessage(
        kindLabel: context.l10n.toolKindFile,
        phaseLabel: _phaseLabel(phase),
        primaryLabel: context.l10n.toolPrimaryFile,
        primary: files.isEmpty ? remainder : files.first,
        secondaryLabel: context.l10n.toolSecondaryOtherFiles,
        secondaryItems: files.length <= 1
            ? const []
            : files.skip(1).toList(growable: false),
        trailingNote: moreMatch == null
            ? null
            : context.l10n.toolMoreFiles(moreMatch.group(1)!),
      );
    }

    if (tag.startsWith('todo')) {
      final phase = tag.contains(':') ? tag.split(':').skip(1).join(':') : null;
      final countMatch = RegExp(
        r'^(.*)\((\d+)\s+items\)$',
      ).firstMatch(remainder);
      final body = countMatch?.group(1)?.trim() ?? remainder;
      final items = body
          .split('|')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList(growable: false);
      return _ParsedToolMessage(
        kindLabel: context.l10n.toolKindTodo,
        phaseLabel: phase == null ? null : _phaseLabel(phase),
        primaryLabel: context.l10n.toolPrimaryTodoItems,
        primary: items.isEmpty ? remainder : items.first,
        secondaryLabel: context.l10n.toolSecondaryOtherItems,
        secondaryItems: items.length <= 1
            ? const []
            : items.skip(1).toList(growable: false),
        primaryIsList: true,
      );
    }

    if (tag == 'plan') {
      final countMatch = RegExp(
        r'^(.*)\((\d+)\s+steps\)$',
      ).firstMatch(remainder);
      final body = countMatch?.group(1)?.trim() ?? remainder;
      final steps = body
          .split('|')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList(growable: false);
      return _ParsedToolMessage(
        kindLabel: context.l10n.toolKindPlan,
        primaryLabel: context.l10n.toolPrimarySteps,
        primary: steps.isEmpty ? remainder : steps.first,
        secondaryLabel: context.l10n.toolSecondaryOtherSteps,
        secondaryItems: steps.length <= 1
            ? const []
            : steps.skip(1).toList(growable: false),
        primaryIsList: true,
      );
    }

    if (tag.startsWith('debug:')) {
      return _ParsedToolMessage(
        kindLabel: context.l10n.toolKindDebug,
        primaryLabel: context.l10n.toolPrimaryIdentifier,
        primary: tag,
        secondaryLabel: context.l10n.toolSecondaryDetail,
        secondaryItems: remainder.isEmpty ? const [] : [remainder],
      );
    }

    final firstColon = tag.indexOf(':');
    if (firstColon > 0) {
      final kind = tag.substring(0, firstColon);
      final phase = tag.substring(firstColon + 1);
      return _ParsedToolMessage(
        kindLabel: _kindLabel(kind),
        phaseLabel: _phaseLabel(phase),
        primaryLabel: context.l10n.detailContent,
        primary: remainder,
      );
    }

    return _ParsedToolMessage(
      kindLabel: _kindLabel(tag),
      primaryLabel: context.l10n.detailContent,
      primary: remainder,
    );
  }

  String _kindLabel(String kind) {
    switch (kind) {
      case 'command':
        return context.l10n.toolKindCommand;
      case 'file':
        return context.l10n.toolKindFile;
      case 'todo':
        return context.l10n.toolKindTodo;
      case 'plan':
        return context.l10n.toolKindPlan;
      case 'web':
      case 'search':
        return context.l10n.toolKindSearch;
      case 'fetch':
        return context.l10n.toolKindFetch;
      case 'reasoning':
        return context.l10n.toolKindReasoning;
      case 'thread':
        return context.l10n.toolKindThread;
      case 'turn':
        return context.l10n.toolKindTurn;
      case 'approval':
        return context.l10n.toolKindApproval;
      case 'mcp':
        return 'MCP';
      default:
        return kind;
    }
  }

  String _piToolLabel(String tool) {
    final isChinese = Localizations.localeOf(context).languageCode == 'zh';
    switch (tool) {
      case 'grep':
        return isChinese ? '搜索 · grep' : 'Grep';
      case 'find':
        return isChinese ? '查找 · find' : 'Find';
      case 'ls':
        return isChinese ? '目录 · ls' : 'List';
      case 'read':
        return isChinese ? '读取 · read' : 'Read';
      case 'bash':
        return isChinese ? '命令 · bash' : 'Bash';
      case 'hashline_edit':
        return isChinese ? '编辑 · hashline' : 'Edit';
      case 'todo':
        return context.l10n.toolKindTodo;
      case 'thinking':
        return context.l10n.toolKindReasoning;
      default:
        return tool;
    }
  }

  String _phaseLabel(String phase) {
    switch (phase) {
      case 'running':
        return context.l10n.phaseRunning;
      case 'completed':
      case 'complete':
      case 'done':
        return context.l10n.phaseCompleted;
      case 'started':
        return context.l10n.phaseStarted;
      default:
        return phase;
    }
  }

  String _displayContentForMessage(ChatMessage message) {
    return message.content;
  }

  void _scheduleScrollToBottomActionVisibility(bool visible) {
    if (_pendingShowScrollToBottomAction == visible) {
      return;
    }
    _pendingShowScrollToBottomAction = visible;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pendingVisible = _pendingShowScrollToBottomAction;
      if (!mounted || pendingVisible == null) {
        return;
      }
      _pendingShowScrollToBottomAction = null;
      if (pendingVisible == _showScrollToBottomAction) {
        return;
      }
      setState(() {
        _showScrollToBottomAction = pendingVisible;
      });
    });
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    final showScrollToBottom =
        notification.metrics.pixels > _bottomAutoScrollThreshold;
    if (showScrollToBottom != _showScrollToBottomAction) {
      _scheduleScrollToBottomActionVisibility(showScrollToBottom);
    }
    if (_canLoadOlderMessages &&
        !_expandingHistory &&
        notification.metrics.pixels >=
            notification.metrics.maxScrollExtent - _topHistoryExpandThreshold) {
      _expandVisibleHistory();
    }
    return false;
  }

  void _handleMessageScrollChanged() {
    if (!_scrollController.hasClients ||
        !_canLoadOlderMessages ||
        _expandingHistory) {
      return;
    }
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent -
            _topHistoryExpandThreshold) {
      _expandVisibleHistory();
    }
  }

  void _handleScrollToBottomPressed() {
    if (_showScrollToBottomAction) {
      setState(() {
        _showScrollToBottomAction = false;
      });
    }
    _jumpToBottom();
  }

  bool _isNearBottom() {
    if (!_scrollController.hasClients) {
      return true;
    }
    final position = _scrollController.position;
    return position.pixels <= _bottomAutoScrollThreshold;
  }

  void _maybeAutoScrollToBottom() {
    if (_isNearBottom()) {
      _jumpToBottom();
    }
  }

  void _jumpToBottom() {
    _scrollToBottom();
  }

  void _animateToBottom() {
    _scrollToBottom(animated: true);
  }

  void _scrollToBottom({
    bool animated = false,
    int remainingPasses = 4,
    double? lastMaxScrollExtent,
  }) {
    if (_showScrollToBottomAction && mounted) {
      setState(() {
        _showScrollToBottomAction = false;
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) {
        return;
      }

      final position = _scrollController.position;
      final target = 0.0;
      final isOutOfRange = position.pixels < position.minScrollExtent - 0.5 ||
          position.pixels > position.maxScrollExtent + 0.5;
      final shouldMove = (target - position.pixels).abs() > 0.5;

      if (shouldMove) {
        if (animated && !isOutOfRange) {
          unawaited(
            _scrollController.animateTo(
              target,
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
            ),
          );
        } else {
          _scrollController.jumpTo(target);
        }
      }

      if (remainingPasses <= 1) {
        return;
      }

      final positionNow = _scrollController.position;
      final shouldContinue = lastMaxScrollExtent == null ||
          (positionNow.maxScrollExtent - lastMaxScrollExtent).abs() > 0.5 ||
          !_isNearBottom();
      if (shouldContinue) {
        WidgetsBinding.instance.scheduleFrame();
        _scrollToBottom(
          remainingPasses: remainingPasses - 1,
          lastMaxScrollExtent: positionNow.maxScrollExtent,
        );
      }
    });
  }
}

class _MessageImageReferencesCacheEntry {
  const _MessageImageReferencesCacheEntry({
    required this.content,
    required this.references,
  });

  final String content;
  final List<MessageImageReference> references;
}

enum _ImagePreviewBackdropMode { dark, light, checker }

enum _CallModeSpeechHintState { speaking, waitingForPause }

class _SessionMessagesSkeleton extends StatelessWidget {
  const _SessionMessagesSkeleton({
    super.key,
    required this.desktopSidebarBreakpoint,
    required this.desktopContentMaxWidth,
  });

  final double desktopSidebarBreakpoint;
  final double desktopContentMaxWidth;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ListView(
        padding: AppSpacing.blockPadding,
        children: [
          _buildFrame(
            context,
            alignment: Alignment.centerLeft,
            child: const _MessageBubbleSkeleton(
              alignment: Alignment.centerLeft,
              width: 236,
              lineWidths: [188, 144],
            ),
          ),
          const SizedBox(height: AppSpacing.stack),
          _buildFrame(
            context,
            alignment: Alignment.centerRight,
            child: const _MessageBubbleSkeleton(
              alignment: Alignment.centerRight,
              width: 204,
              lineWidths: [132, 164],
              emphasized: true,
            ),
          ),
          const SizedBox(height: AppSpacing.stack),
          _buildFrame(
            context,
            alignment: Alignment.centerLeft,
            child: const _MessageBubbleSkeleton(
              alignment: Alignment.centerLeft,
              width: 262,
              lineWidths: [214, 190, 124],
            ),
          ),
          const SizedBox(height: AppSpacing.stack),
          _buildFrame(
            context,
            alignment: Alignment.centerRight,
            child: const _MessageBubbleSkeleton(
              alignment: Alignment.centerRight,
              width: 176,
              lineWidths: [124, 96],
              emphasized: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFrame(
    BuildContext context, {
    required Alignment alignment,
    required Widget child,
  }) {
    if (MediaQuery.sizeOf(context).width < desktopSidebarBreakpoint) {
      return child;
    }
    return Center(
      child: ConstrainedBox(
        key: const Key('session-chat-skeleton-frame'),
        constraints: BoxConstraints(maxWidth: desktopContentMaxWidth),
        child: Align(
          alignment: alignment,
          child: child,
        ),
      ),
    );
  }
}

class _MessageBubbleSkeleton extends StatelessWidget {
  const _MessageBubbleSkeleton({
    required this.alignment,
    required this.width,
    required this.lineWidths,
    this.emphasized = false,
  });

  final Alignment alignment;
  final double width;
  final List<double> lineWidths;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final bubbleColor = emphasized
        ? AppColors.tintSurfaceFor(
            brightness,
            AppColors.accentBlueFor(brightness),
            darkAlpha: 0.18,
            lightAlpha: 0.10,
          )
        : AppColors.surfaceFor(brightness);
    final borderColor = emphasized
        ? AppColors.tintBorderFor(
            brightness,
            AppColors.accentBlueFor(brightness),
          )
        : AppColors.outlineFor(brightness);

    return Align(
      alignment: alignment,
      child: Container(
        width: width,
        padding: AppSpacing.tilePadding,
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.circular(AppSpacing.radiusTile),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var index = 0; index < lineWidths.length; index++) ...[
              AppSkeletonBlock(width: lineWidths[index], height: 10),
              if (index < lineWidths.length - 1)
                const SizedBox(height: AppSpacing.textStack),
            ],
          ],
        ),
      ),
    );
  }
}

enum _VoiceHoldAction { send, insert, cancel }

class _VoiceReleaseTarget extends StatelessWidget {
  const _VoiceReleaseTarget({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.selectedColor,
    required this.backgroundColor,
    required this.borderColor,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color selectedColor;
  final Color backgroundColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final effectiveSelectedColor = brightness == Brightness.light && selected
        ? Color.alphaBlend(
            selectedColor.withValues(alpha: 0.62),
            AppColors.textFor(brightness),
          )
        : selectedColor;
    final color =
        selected ? effectiveSelectedColor : AppColors.textFor(brightness);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.compact),
      decoration: BoxDecoration(
        color: selected
            ? AppColors.tintSurfaceFor(
                brightness,
                selectedColor,
                base: backgroundColor,
                darkAlpha: 0.24,
                lightAlpha: 0.34,
              )
            : backgroundColor,
        borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
        border: Border.all(
          color: selected ? effectiveSelectedColor : borderColor,
          width: selected ? 1.4 : 1,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: AppSpacing.micro),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ComposerVoiceButton extends StatefulWidget {
  const _ComposerVoiceButton({
    super.key,
    required this.focusNode,
    required this.label,
    required this.disabled,
    required this.isListening,
    required this.isStarting,
    required this.animation,
    required this.activeBackgroundColor,
    required this.activeIconColor,
    required this.idleIconColor,
    required this.disabledIconColor,
    required this.focusColor,
    required this.onPressed,
    required this.onLongPressStart,
    required this.onLongPressMoveUpdate,
    required this.onLongPressEnd,
    required this.onLongPressCancel,
  });

  final FocusNode focusNode;
  final String label;
  final bool disabled;
  final bool isListening;
  final bool isStarting;
  final Animation<double> animation;
  final Color activeBackgroundColor;
  final Color activeIconColor;
  final Color idleIconColor;
  final Color disabledIconColor;
  final Color focusColor;
  final VoidCallback onPressed;
  final ValueChanged<LongPressStartDetails> onLongPressStart;
  final ValueChanged<LongPressMoveUpdateDetails> onLongPressMoveUpdate;
  final ValueChanged<LongPressEndDetails> onLongPressEnd;
  final VoidCallback onLongPressCancel;

  @override
  State<_ComposerVoiceButton> createState() => _ComposerVoiceButtonState();
}

class _ComposerVoiceButtonState extends State<_ComposerVoiceButton> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final showFocusState = !widget.disabled && (_focused || _hovered);
    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (intent) {
              if (!widget.disabled) {
                widget.onPressed();
              }
              return null;
            },
          ),
        },
        child: FocusableActionDetector(
          focusNode: widget.focusNode,
          enabled: !widget.disabled,
          mouseCursor: widget.disabled
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          onShowFocusHighlight: (focused) {
            setState(() {
              _focused = focused;
            });
          },
          onShowHoverHighlight: (hovered) {
            setState(() {
              _hovered = hovered;
            });
          },
          child: Semantics(
            button: true,
            enabled: !widget.disabled,
            label: widget.label,
            onTap: widget.disabled ? null : widget.onPressed,
            child: SizedBox.square(
              dimension: 36,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.disabled ? null : widget.onPressed,
                onLongPressStart:
                    widget.disabled ? null : widget.onLongPressStart,
                onLongPressMoveUpdate:
                    widget.disabled ? null : widget.onLongPressMoveUpdate,
                onLongPressEnd: widget.disabled ? null : widget.onLongPressEnd,
                onLongPressCancel:
                    widget.disabled ? null : widget.onLongPressCancel,
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: widget.isListening
                          ? widget.activeBackgroundColor
                          : showFocusState
                              ? widget.focusColor
                              : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(
                      dimension: 30,
                      child: Center(
                        child: widget.isStarting
                            ? const SizedBox(
                                width: 17,
                                height: 17,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : widget.isListening
                                ? _ListeningWaveIcon(
                                    animation: widget.animation,
                                    color: widget.activeIconColor,
                                  )
                                : Icon(
                                    Icons.mic_none_rounded,
                                    size: 21,
                                    color: widget.disabled
                                        ? widget.disabledIconColor
                                        : widget.idleIconColor,
                                  ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ListeningWaveIcon extends StatelessWidget {
  const _ListeningWaveIcon({
    required this.animation,
    required this.color,
  });

  final Animation<double> animation;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final phase = animation.value * math.pi * 2;
        return SizedBox(
          width: 18,
          height: 18,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (var index = 0; index < 3; index++) ...[
                _ListeningWaveBar(
                  color: color,
                  height: 6 + 10 * ((math.sin(phase + index * 1.35) + 1) / 2),
                ),
                if (index < 2) const SizedBox(width: 2),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ListeningWaveBar extends StatelessWidget {
  const _ListeningWaveBar({
    required this.color,
    required this.height,
  });

  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 3,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      ),
    );
  }
}

class _SessionConversationPane extends StatelessWidget {
  const _SessionConversationPane({
    required this.creatingSession,
    required this.loadingMessages,
    required this.turns,
    required this.showHistoryLoader,
    required this.showScrollToBottomAction,
    required this.scrollController,
    required this.desktopSidebarBreakpoint,
    required this.desktopContentMaxWidth,
    required this.onScrollNotification,
    required this.onScrollToBottom,
    required this.historyLoaderBuilder,
    required this.turnBuilder,
    required this.turnKeyBuilder,
  });

  final bool creatingSession;
  final bool loadingMessages;
  final List<_ConversationTurn> turns;
  final bool showHistoryLoader;
  final bool showScrollToBottomAction;
  final ScrollController scrollController;
  final double desktopSidebarBreakpoint;
  final double desktopContentMaxWidth;
  final bool Function(ScrollNotification) onScrollNotification;
  final VoidCallback onScrollToBottom;
  final Widget Function() historyLoaderBuilder;
  final Widget Function(BuildContext, _ConversationTurn) turnBuilder;
  final Key Function(_ConversationTurn) turnKeyBuilder;

  @override
  Widget build(BuildContext context) {
    if (creatingSession || loadingMessages) {
      return _SessionMessagesSkeleton(
        key: const Key('session-chat-skeleton'),
        desktopSidebarBreakpoint: desktopSidebarBreakpoint,
        desktopContentMaxWidth: desktopContentMaxWidth,
      );
    }
    final brightness = Theme.of(context).brightness;
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: onScrollNotification,
          child: ListView.builder(
            controller: scrollController,
            padding: AppSpacing.blockPadding,
            reverse: true,
            itemCount: turns.length,
            itemBuilder: (context, index) {
              final turn = turns[index];
              return _SessionConversationFrame(
                key: turnKeyBuilder(turn),
                desktopSidebarBreakpoint: desktopSidebarBreakpoint,
                desktopContentMaxWidth: desktopContentMaxWidth,
                child: turnBuilder(context, turn),
              );
            },
          ),
        ),
        if (showHistoryLoader)
          Positioned(
            top: AppSpacing.block,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: _SessionConversationFrame(
                desktopSidebarBreakpoint: desktopSidebarBreakpoint,
                desktopContentMaxWidth: desktopContentMaxWidth,
                child: historyLoaderBuilder(),
              ),
            ),
          ),
        Positioned(
          right: AppSpacing.block,
          bottom: AppSpacing.block,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            scale: showScrollToBottomAction ? 1 : 0.86,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 140),
              opacity: showScrollToBottomAction ? 1 : 0,
              child: IgnorePointer(
                ignoring: !showScrollToBottomAction,
                child: Material(
                  color: AppColors.surfaceFor(brightness),
                  shape: const CircleBorder(),
                  elevation: 0,
                  child: IconButton(
                    key: const Key('session-scroll-to-bottom-button'),
                    tooltip: context.l10n.scrollToLatest,
                    onPressed: onScrollToBottom,
                    style: IconButton.styleFrom(
                      fixedSize: const Size(44, 44),
                      minimumSize: const Size(44, 44),
                      foregroundColor: AppColors.textFor(brightness),
                      side: BorderSide(
                        color: AppColors.outlineStrongFor(brightness),
                      ),
                    ),
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SessionConversationFrame extends StatelessWidget {
  const _SessionConversationFrame({
    super.key,
    required this.desktopSidebarBreakpoint,
    required this.desktopContentMaxWidth,
    required this.child,
  });

  final double desktopSidebarBreakpoint;
  final double desktopContentMaxWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < desktopSidebarBreakpoint) {
      return child;
    }
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: desktopContentMaxWidth),
        child: child,
      ),
    );
  }
}

class _SessionInformationIcon extends StatelessWidget {
  const _SessionInformationIcon({this.close = false});

  final bool close;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(close ? 17 : 20),
        painter: _SessionInformationIconPainter(
          IconTheme.of(context).color!,
          close,
        ),
      );
}

class _SessionInformationIconPainter extends CustomPainter {
  const _SessionInformationIconPainter(this.color, this.close);

  final Color color;
  final bool close;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(3, 3, 21, 21),
        const Radius.circular(2),
      ),
      stroke,
    );
    canvas.drawLine(const Offset(15, 3), const Offset(15, 21), stroke);
    if (close) {
      canvas.drawPath(
        Path()
          ..moveTo(8, 9)
          ..lineTo(11, 12)
          ..lineTo(8, 15),
        stroke,
      );
    }
  }

  @override
  bool shouldRepaint(_SessionInformationIconPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.close != close;
}

class _DiffViewer extends StatelessWidget {
  const _DiffViewer({required this.patch, required this.theme});

  static const int _virtualizedLineThreshold = 1000;

  final String patch;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final brightness = theme.brightness;
    final highlighter = MessageCodeSyntaxHighlighter(theme);
    final lines = _parseDiffLines(patch);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.panelDeepFor(brightness),
        border: Border.all(color: AppColors.outlineFor(brightness)),
        borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.compact),
        child: lines.length > _virtualizedLineThreshold
            ? _buildVirtualizedView(lines, highlighter, brightness)
            : _buildSelectableView(lines, highlighter, brightness),
      ),
    );
  }

  Widget _buildSelectableView(
    List<_DiffDisplayLine> lines,
    MessageCodeSyntaxHighlighter highlighter,
    Brightness brightness,
  ) =>
      Scrollbar(
        child: SingleChildScrollView(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 680),
              child: SelectableText.rich(
                TextSpan(
                  children: [
                    for (var index = 0; index < lines.length; index += 1)
                      _buildLineSpan(
                        lines[index],
                        highlighter,
                        brightness,
                        index < lines.length - 1,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  Widget _buildVirtualizedView(
    List<_DiffDisplayLine> lines,
    MessageCodeSyntaxHighlighter highlighter,
    Brightness brightness,
  ) =>
      LayoutBuilder(
        builder: (context, constraints) => Scrollbar(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: math.max(680, constraints.maxWidth),
              height: constraints.maxHeight,
              child: ListView.builder(
                itemCount: lines.length,
                itemExtent: 20,
                itemBuilder: (context, index) => RichText(
                  text: _buildLineSpan(
                    lines[index],
                    highlighter,
                    brightness,
                    false,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  TextSpan _buildLineSpan(
    _DiffDisplayLine diffLine,
    MessageCodeSyntaxHighlighter highlighter,
    Brightness brightness,
    bool addNewline,
  ) {
    final line = diffLine.text;
    final kind = _diffLineKind(line);
    final baseStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: 12,
      height: 1.45,
      color: AppColors.textFor(brightness),
    );
    final prefixStyle = baseStyle.copyWith(color: kind.foreground(brightness));
    final code = kind.isCode ? line.substring(1) : line;
    final codeSpan = kind.isCode
        ? highlighter.format(code)
        : TextSpan(text: code, style: prefixStyle);
    final lineStyle = baseStyle.copyWith(
      backgroundColor: kind.background(brightness),
    );
    return TextSpan(
      style: lineStyle,
      children: [
        if (diffLine.hasLineNumbers)
          TextSpan(
            text:
                '${diffLine.oldLine?.toString().padLeft(4) ?? '    '} ${diffLine.newLine?.toString().padLeft(4) ?? '    '}  ',
            style:
                baseStyle.copyWith(color: AppColors.mutedSoftFor(brightness)),
          ),
        if (kind.isCode)
          TextSpan(text: line.substring(0, 1), style: prefixStyle),
        codeSpan,
        if (addNewline) TextSpan(text: '\n', style: lineStyle),
      ],
    );
  }
}

enum _DiffLineKind { header, hunk, added, removed, context }

class _DiffDisplayLine {
  const _DiffDisplayLine({this.oldLine, this.newLine, required this.text});

  final int? oldLine;
  final int? newLine;
  final String text;

  bool get hasLineNumbers => oldLine != null || newLine != null;
}

List<_DiffDisplayLine> _parseDiffLines(String patch) {
  final lines = <_DiffDisplayLine>[];
  final hunkPattern = RegExp(r'^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@');
  int? oldLine;
  int? newLine;
  for (final text in patch.split('\n')) {
    final hunk = hunkPattern.firstMatch(text);
    if (hunk != null) {
      oldLine = int.tryParse(hunk.group(1)!);
      newLine = int.tryParse(hunk.group(2)!);
      lines.add(_DiffDisplayLine(text: text));
      continue;
    }
    if (text.startsWith('+++') ||
        text.startsWith('---') ||
        text.startsWith('diff --git')) {
      lines.add(_DiffDisplayLine(text: text));
      continue;
    }
    if (text.startsWith('+')) {
      lines.add(_DiffDisplayLine(newLine: newLine, text: text));
      newLine = newLine == null ? null : newLine + 1;
      continue;
    }
    if (text.startsWith('-')) {
      lines.add(_DiffDisplayLine(oldLine: oldLine, text: text));
      oldLine = oldLine == null ? null : oldLine + 1;
      continue;
    }
    if (oldLine != null || newLine != null) {
      lines.add(
          _DiffDisplayLine(oldLine: oldLine, newLine: newLine, text: text));
      oldLine = oldLine == null ? null : oldLine + 1;
      newLine = newLine == null ? null : newLine + 1;
    } else {
      lines.add(_DiffDisplayLine(text: text));
    }
  }
  return lines;
}

_DiffLineKind _diffLineKind(String line) {
  if (line.startsWith('diff --git') ||
      line.startsWith('+++') ||
      line.startsWith('---')) {
    return _DiffLineKind.header;
  }
  if (line.startsWith('@@')) return _DiffLineKind.hunk;
  if (line.startsWith('+')) return _DiffLineKind.added;
  if (line.startsWith('-')) return _DiffLineKind.removed;
  return _DiffLineKind.context;
}

extension on _DiffLineKind {
  bool get isCode =>
      this == _DiffLineKind.added || this == _DiffLineKind.removed;

  Color? background(Brightness brightness) => switch (this) {
        _DiffLineKind.added => const Color(0xff3ca86b)
            .withValues(alpha: brightness == Brightness.dark ? 0.18 : 0.12),
        _DiffLineKind.removed => const Color(0xffd05f5f)
            .withValues(alpha: brightness == Brightness.dark ? 0.18 : 0.10),
        _ => null,
      };

  Color foreground(Brightness brightness) => switch (this) {
        _DiffLineKind.added => const Color(0xff3ca86b),
        _DiffLineKind.removed => const Color(0xffd05f5f),
        _DiffLineKind.header => AppColors.signalFor(brightness),
        _DiffLineKind.hunk => AppColors.mutedFor(brightness),
        _DiffLineKind.context => AppColors.textFor(brightness),
      };
}

enum _LocalMessageState {
  queued,
  serverQueued,
  steering,
  pending,
  unconfirmed,
  submitted,
  failed
}

class _LocalMessageDraft {
  const _LocalMessageDraft({
    required this.state,
    required this.inputMode,
    required this.createdAt,
    required this.clientMessageId,
    required this.content,
    required this.attachments,
    this.bodyParts,
    this.requiresServerQueue = false,
    this.serverQueue,
  });

  final _LocalMessageState state;
  final String inputMode;
  final DateTime createdAt;
  final String clientMessageId;
  final String content;
  final List<DomainAttachment> attachments;
  final List<MessageBodyPart>? bodyParts;
  final bool requiresServerQueue;
  final DomainQueuedTurn? serverQueue;

  _LocalMessageDraft withState(_LocalMessageState value,
          {DomainQueuedTurn? serverQueue}) =>
      _LocalMessageDraft(
        state: value,
        inputMode: inputMode,
        createdAt: createdAt,
        clientMessageId: clientMessageId,
        content: content,
        attachments: attachments,
        bodyParts: bodyParts,
        requiresServerQueue: requiresServerQueue,
        serverQueue: serverQueue ?? this.serverQueue,
      );

  String? label(BuildContext context) {
    return switch (state) {
      _LocalMessageState.queued ||
      _LocalMessageState.serverQueued ||
      _LocalMessageState.steering =>
        context.l10n.draftQueued,
      _LocalMessageState.pending ||
      _LocalMessageState.unconfirmed =>
        context.l10n.draftPending,
      _LocalMessageState.submitted => null,
      _LocalMessageState.failed => context.l10n.draftFailed,
    };
  }
}

class _ToolEntryChip extends StatefulWidget {
  const _ToolEntryChip({
    required this.child,
    required this.onTap,
  });

  final Widget child;
  final VoidCallback onTap;

  @override
  State<_ToolEntryChip> createState() => _ToolEntryChipState();
}

class _ToolEntryChipState extends State<_ToolEntryChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final radius = BorderRadius.circular(AppSpacing.radiusCapsule);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedSlide(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        offset: _hovered ? const Offset(0, -0.04) : Offset.zero,
        child: Material(
          color: AppColors.panelDeepFor(brightness).withValues(
            alpha: brightness == Brightness.dark ? 0.72 : 0.58,
          ),
          borderRadius: radius,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: radius,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _ConversationTurn {
  _ConversationTurn({required this.id, this.userMessage});

  final String id;
  final ChatMessage? userMessage;
  final List<_TurnEntry> entries = <_TurnEntry>[];

  void addAssistantMessage(ChatMessage message) {
    entries.add(_TurnEntry.assistant(message));
  }

  void addToolMessage(ChatMessage message) {
    final lastEntry = entries.lastOrNull;
    if (lastEntry != null &&
        lastEntry.assistantMessage == null &&
        lastEntry.failure == null) {
      lastEntry.toolMessages.add(message);
      return;
    }
    entries.add(_TurnEntry.tools(message));
  }
}

class _SessionDiffEntry {
  const _SessionDiffEntry({
    required this.turnId,
    required this.files,
    required this.patch,
    this.added,
    this.removed,
    this.summary,
  });

  factory _SessionDiffEntry.fromJson(
    Map<String, dynamic> json, {
    required String turnId,
  }) =>
      _SessionDiffEntry(
        turnId: turnId,
        files: (json['files'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<String>()
            .toList(growable: false),
        added: (json['added'] as num?)?.toInt(),
        removed: (json['removed'] as num?)?.toInt(),
        patch: json['patch'] as String? ?? '',
        summary: json['summary'] as String?,
      );

  final String turnId;
  final List<String> files;
  final int? added;
  final int? removed;
  final String patch;
  final String? summary;
}

List<_SessionDiffEntry> _splitSessionDiffByFile(_SessionDiffEntry diff) {
  final headers = RegExp(r'^diff --git a/(.+?) b/(.+)$', multiLine: true)
      .allMatches(diff.patch)
      .toList(growable: false);
  if (headers.isEmpty) return [diff];

  return List.generate(headers.length, (index) {
    final match = headers[index];
    final patchEnd = index + 1 < headers.length
        ? headers[index + 1].start
        : diff.patch.length;
    final patch = diff.patch.substring(match.start, patchEnd).trimRight();
    var added = 0;
    var removed = 0;
    for (final line in patch.split('\n')) {
      if (line.startsWith('+') && !line.startsWith('+++')) added += 1;
      if (line.startsWith('-') && !line.startsWith('---')) removed += 1;
    }
    return _SessionDiffEntry(
      turnId: diff.turnId,
      files: [match.group(2)!],
      added: added,
      removed: removed,
      patch: patch,
      summary: diff.summary,
    );
  });
}

class _TurnEntry {
  _TurnEntry.assistant(this.assistantMessage)
      : failure = null,
        toolMessages = <ChatMessage>[];

  _TurnEntry.tools(ChatMessage message)
      : failure = null,
        assistantMessage = null,
        toolMessages = <ChatMessage>[message];

  _TurnEntry.failed(this.failure)
      : assistantMessage = null,
        toolMessages = [];

  final ChatMessage? failure;
  final ChatMessage? assistantMessage;
  final List<ChatMessage> toolMessages;
}

class _ParsedToolMessage {
  const _ParsedToolMessage({
    required this.kindLabel,
    this.phaseLabel,
    this.primaryLabel,
    this.primary,
    this.secondaryLabel,
    this.secondaryItems = const <String>[],
    this.primaryIsList = false,
    this.trailingNote,
  });

  final String kindLabel;
  final String? phaseLabel;
  final String? primaryLabel;
  final String? primary;
  final String? secondaryLabel;
  final List<String> secondaryItems;
  final bool primaryIsList;
  final String? trailingNote;
}

class _SessionVideoPreview extends StatefulWidget {
  const _SessionVideoPreview({
    super.key,
    required this.reference,
    required this.sessionId,
    required this.cacheKey,
    required this.resolveLocalVideoFile,
    required this.initialMuted,
    required this.onMutedChanged,
    this.messageId,
    this.bridgeFileFuture,
  });

  final MessageImageReference reference;
  final String sessionId;
  final String cacheKey;
  final bool initialMuted;
  final String? messageId;
  final Future<BridgeFileResponse>? bridgeFileFuture;
  final ValueChanged<bool> onMutedChanged;
  final Future<File> Function(
    MessageImageReference reference, {
    required String cacheKey,
    Future<BridgeFileResponse>? bridgeFileFuture,
  }) resolveLocalVideoFile;

  @override
  State<_SessionVideoPreview> createState() => _SessionVideoPreviewState();
}

class _SessionVideoPreviewState extends State<_SessionVideoPreview> {
  VideoPlayerController? _controller;
  Future<void>? _initializeFuture;
  String? _errorMessage;
  late bool _muted;

  @override
  void initState() {
    super.initState();
    _muted = widget.initialMuted;
    _initializePlayer();
  }

  Future<void> _initializePlayer() async {
    try {
      final controller = widget.reference.isRemoteUrl
          ? VideoPlayerController.networkUrl(Uri.parse(widget.reference.path))
          : VideoPlayerController.file(
              await widget.resolveLocalVideoFile(
                widget.reference,
                cacheKey: widget.cacheKey,
                bridgeFileFuture: widget.bridgeFileFuture,
              ),
            );
      _controller = controller;
      _initializeFuture = controller.initialize().then((_) async {
        await controller.setVolume(_muted ? 0 : 1);
        await controller.setLooping(true);
        await controller.play();
      });
      if (mounted) {
        setState(() {});
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage =
              AppLocalizations.of(context)?.imagePreviewLoadFailed ??
                  'Failed to load image preview';
        });
      }
    }
  }

  @override
  void dispose() {
    unawaited(_controller?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final errorMessage = _errorMessage;
    if (errorMessage != null) {
      return _buildPreviewError(errorMessage);
    }

    final initializeFuture = _initializeFuture;
    final controller = _controller;
    if (initializeFuture == null || controller == null) {
      return const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    return FutureBuilder<void>(
      future: initializeFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        if (snapshot.hasError || !controller.value.isInitialized) {
          return _buildPreviewError(context.l10n.imagePreviewLoadFailed);
        }
        return Center(
          child: InteractiveViewer(
            child: AspectRatio(
              aspectRatio: controller.value.aspectRatio == 0
                  ? 16 / 9
                  : controller.value.aspectRatio,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  VideoPlayer(controller),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.48),
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusPill,
                        ),
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            key: const ValueKey('video-preview-toggle-play'),
                            onPressed: () async {
                              if (controller.value.isPlaying) {
                                await controller.pause();
                              } else {
                                await controller.play();
                              }
                              if (mounted) {
                                setState(() {});
                              }
                            },
                            icon: Icon(
                              controller.value.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.white,
                            ),
                          ),
                          IconButton(
                            key: const ValueKey('video-preview-toggle-mute'),
                            onPressed: () async {
                              final nextMuted = !_muted;
                              await controller.setVolume(nextMuted ? 0 : 1);
                              widget.onMutedChanged(nextMuted);
                              if (!mounted) {
                                return;
                              }
                              setState(() {
                                _muted = nextMuted;
                              });
                            },
                            icon: Icon(
                              _muted
                                  ? Icons.volume_off_rounded
                                  : Icons.volume_up_rounded,
                              color: Colors.white,
                            ),
                          ),
                          Expanded(
                            child: VideoProgressIndicator(
                              controller,
                              allowScrubbing: true,
                              colors: VideoProgressColors(
                                playedColor: Colors.white,
                                bufferedColor: Colors.white.withValues(
                                  alpha: 0.35,
                                ),
                                backgroundColor: Colors.white.withValues(
                                  alpha: 0.18,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPreviewError(String message) {
    final brightness = Theme.of(context).brightness;
    return Center(
      child: Container(
        width: double.infinity,
        padding: AppSpacing.tilePadding,
        decoration: BoxDecoration(
          color: AppColors.surfaceFor(brightness),
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          border: Border.all(color: AppColors.outlineStrongFor(brightness)),
        ),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.textFor(brightness),
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _VideoThumbnail extends StatefulWidget {
  const _VideoThumbnail({
    super.key,
    required this.reference,
    required this.cacheKey,
    required this.resolveLocalVideoFile,
    required this.fallback,
    this.fileFuture,
  });

  final MessageImageReference reference;
  final String cacheKey;
  final Future<BridgeFileResponse>? fileFuture;
  final Future<File> Function(
    MessageImageReference reference, {
    required String cacheKey,
    Future<BridgeFileResponse>? bridgeFileFuture,
  }) resolveLocalVideoFile;
  final Widget fallback;

  @override
  State<_VideoThumbnail> createState() => _VideoThumbnailState();
}

class _VideoThumbnailState extends State<_VideoThumbnail> {
  VideoPlayerController? _controller;
  Future<void>? _initializeFuture;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final controller = widget.reference.isRemoteUrl
          ? VideoPlayerController.networkUrl(Uri.parse(widget.reference.path))
          : VideoPlayerController.file(
              await widget.resolveLocalVideoFile(
                widget.reference,
                cacheKey: widget.cacheKey,
                bridgeFileFuture: widget.fileFuture,
              ),
            );
      _controller = controller;
      _initializeFuture = controller.initialize();
      if (mounted) {
        setState(() {});
      }
    } catch (_) {
      // Fallback is rendered below.
    }
  }

  @override
  void dispose() {
    unawaited(_controller?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final initializeFuture = _initializeFuture;
    if (controller == null || initializeFuture == null) {
      return widget.fallback;
    }

    return FutureBuilder<void>(
      future: initializeFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done ||
            snapshot.hasError ||
            !controller.value.isInitialized) {
          return widget.fallback;
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: controller.value.size.width,
                height: controller.value.size.height,
                child: VideoPlayer(controller),
              ),
            ),
            Align(
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.36),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.play_arrow_rounded,
                  key: ValueKey('video-thumbnail-icon-${widget.cacheKey}'),
                  size: 18,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
