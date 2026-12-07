import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../../l10n/generated/app_localizations.dart';
import '../bridge_client.dart';
import '../models.dart';
import '../services/composer_attachments.dart';
import '../theme/app_colors.dart';
import 'app_snack_bar.dart';
import 'message_composer.dart';
import 'composer_attachment_strip.dart';
import 'model_selection_panel.dart';
import 'composer_settings_dropdown.dart';
import 'approval_mode_selector.dart';
import 'workspace_dispatch_panel.dart';
import 'workspace_composer_autocomplete.dart';
import 'workspace_composer_reference.dart';
import 'workspace_conversation_actions.dart';
import '../services/speech_input_service.dart';

String _text(BuildContext context, String zh, String en) =>
    Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

enum WorkspaceAssistantMode {
  discuss('discuss'),
  autoDispatch('auto_dispatch');

  const WorkspaceAssistantMode(this.value);
  final String value;
}

class WorkspaceAgentDraft {
  WorkspaceAgentDraft._({
    required String conversationId,
    required TextEditingValue value,
    required List<ComposerAttachment> attachments,
    required Map<String, DomainAttachment> uploaded,
    required List<WorkspaceComposerReference> references,
    required String? referenceProjectId,
    required String? requestId,
    required String? requestPayload,
  })  : _conversationId = conversationId,
        _value = value,
        _attachments = attachments,
        _uploaded = uploaded,
        _references = references,
        _referenceProjectId = referenceProjectId,
        _requestId = requestId,
        _requestPayload = requestPayload;

  final String _conversationId;
  final TextEditingValue _value;
  final List<ComposerAttachment> _attachments;
  final Map<String, DomainAttachment> _uploaded;
  final List<WorkspaceComposerReference> _references;
  final String? _referenceProjectId;
  String? _requestId, _requestPayload;

  bool get _hasContent =>
      _value.text.trim().isNotEmpty || _attachments.isNotEmpty;

  String requestIdFor(String payload) {
    if (_requestPayload != payload) {
      _requestPayload = payload;
      _requestId = const Uuid().v4();
    }
    return _requestId!;
  }
}

/// A draft shared by the home composer and its expanded conversation.
class WorkspaceAgentComposerController extends ChangeNotifier {
  WorkspaceAgentComposerController(this.client) {
    _connectionRevision = client.connectionRevision;
    _conversationId = client.workspaceConversationId;
    client.sessionCacheRevision.addListener(_connectionChanged);
    client.workspaceConversationRevision.addListener(_connectionChanged);
    text.addListener(notifyListeners);
    ready = _loadModels();
  }

  final BridgeClient client;
  final text = TextEditingController();
  final List<ComposerAttachment> _attachments = [];
  final Map<String, DomainAttachment> _uploaded = {};
  final List<WorkspaceComposerReference> _references = [];
  String? referenceProjectId;
  final _drafts = <String, WorkspaceAgentDraft>{};
  final _sendingDrafts = <String, WorkspaceAgentDraft>{};
  String? _requestId, _requestPayload;

  bool get isSending => _sendingDrafts.containsKey(_conversationId);

  WorkspaceAgentDraft _captureDraft() => WorkspaceAgentDraft._(
        conversationId: _conversationId,
        value: text.value,
        attachments: List.of(_attachments),
        uploaded: Map.of(_uploaded),
        references: List.of(_references),
        referenceProjectId: referenceProjectId,
        requestId: _requestId,
        requestPayload: _requestPayload,
      );

  void _restoreDraft(WorkspaceAgentDraft draft) {
    _attachments.addAll(draft._attachments);
    _uploaded.addAll(draft._uploaded);
    _references.addAll(draft._references);
    referenceProjectId = draft._referenceProjectId;
    _requestId = draft._requestId;
    _requestPayload = draft._requestPayload;
    text.value = draft._value;
  }

  WorkspaceAgentDraft? takeDraft() {
    if (!hasContent || isSending) return null;
    final draft = _captureDraft();
    _sendingDrafts[_conversationId] = draft;
    clear();
    return draft;
  }

  void finishDraft(WorkspaceAgentDraft draft,
      {required bool sent, bool stopped = false}) {
    final conversationId = draft._conversationId;
    if (_disposed || !identical(_sendingDrafts[conversationId], draft)) return;
    _sendingDrafts.remove(conversationId);
    if (!sent) {
      if (stopped) {
        draft._requestId = null;
        draft._requestPayload = null;
      }
      if (conversationId == _conversationId) {
        if (!hasContent) _restoreDraft(draft);
      } else if (_drafts[conversationId]?._hasContent != true) {
        _drafts[conversationId] = draft;
      }
    }
    notifyListeners();
  }

  List<String> get paths =>
      _attachments.map((item) => item.path).toList(growable: false);
  List<WorkspaceComposerReference> get references => _references
      .where((reference) =>
          reference.isUsedIn(text.text) &&
          (reference.agentId == null || reference.agentId == taskAgent))
      .toList(growable: false);

  void selectReferenceProject(ProjectSummary project) {
    referenceProjectId = project.id;
    notifyListeners();
  }

  void addReference(WorkspaceComposerReference reference) {
    _references.removeWhere((item) =>
        item.kind == reference.kind &&
        item.projectId == reference.projectId &&
        item.value == reference.value);
    _references.add(reference);
    notifyListeners();
  }

  void removeReference(WorkspaceComposerReference reference) {
    _references.remove(reference);
    text.text = text.text.replaceAll(reference.token, '');
    text.selection = TextSelection.collapsed(offset: text.text.length);
    notifyListeners();
  }

  List<ModelProviderConfig> providers = [];
  Map<String, dynamic>? selection;
  String taskAgent = 'pi';
  WorkspaceAssistantMode assistantMode = WorkspaceAssistantMode.discuss;
  bool savingAssistantMode = false;
  ApprovalMode approvalMode = ApprovalMode.smart;
  bool savingApprovalMode = false;
  Object? modelError;
  bool loadingModels = true;
  bool savingModel = false;
  late Future<void> ready;
  late int _connectionRevision;
  late String _conversationId;
  int _configurationRevision = 0;
  bool _disposed = false;
  bool _initialized = false;
  bool get isInitializing => loadingModels && !_initialized;
  bool get hasContent => text.text.trim().isNotEmpty || _attachments.isNotEmpty;
  String? get model => selection?['model'] as String?;

  void _connectionChanged() {
    if (_connectionRevision == client.connectionRevision &&
        _conversationId == client.workspaceConversationId) {
      return;
    }
    if (_connectionRevision == client.connectionRevision) {
      _drafts[_conversationId] = _captureDraft();
    } else {
      _drafts.clear();
      _sendingDrafts.clear();
    }
    _connectionRevision = client.connectionRevision;
    _conversationId = client.workspaceConversationId;
    _configurationRevision++;
    _initialized = false;
    clear();
    referenceProjectId = null;
    final draft = _drafts.remove(_conversationId);
    if (draft != null) _restoreDraft(draft);
    providers = [];
    selection = null;
    taskAgent = 'pi';
    assistantMode = WorkspaceAssistantMode.discuss;
    savingAssistantMode = false;
    approvalMode = ApprovalMode.smart;
    savingApprovalMode = false;
    savingModel = false;
    ready = _loadModels();
  }

  Future<void> _loadModels() async {
    final revision = _configurationRevision;
    loadingModels = true;
    modelError = null;
    notifyListeners();
    try {
      final values = await Future.wait([
        client.getModelProviders(),
        client.workspaceAgentRequest(action: '/model'),
        client.workspaceAgentRequest(action: '/dispatch/settings'),
      ]);
      if (_disposed || revision != _configurationRevision) return;
      providers = (values[0] as List<ModelProviderConfig>)
          .where((p) => p.enabled)
          .toList()
        ..sort((a, b) => a.priority.compareTo(b.priority));
      selection = (values[1] as Map<String, dynamic>)['selection']
          as Map<String, dynamic>?;
      final dispatchSettings = values[2] as Map<String, dynamic>;
      taskAgent = dispatchSettings['agent'] as String? ?? 'pi';
      assistantMode = WorkspaceAssistantMode.values.firstWhere(
        (mode) => mode.value == dispatchSettings['assistant_mode'],
        orElse: () => WorkspaceAssistantMode.discuss,
      );
      approvalMode = ApprovalMode.fromJson(dispatchSettings['approval_mode']);
    } catch (error) {
      if (_disposed || revision != _configurationRevision) return;
      modelError = error;
    } finally {
      if (!_disposed && revision == _configurationRevision) {
        loadingModels = false;
        _initialized = true;
        notifyListeners();
      }
    }
  }

  Future<void> refreshModels() => ready = _loadModels();

  void setTaskAgent(String value) {
    taskAgent = value;
    notifyListeners();
  }

  Future<void> saveAssistantMode(WorkspaceAssistantMode value) async {
    if (savingAssistantMode || value == assistantMode) return;
    final revision = _configurationRevision;
    savingAssistantMode = true;
    notifyListeners();
    try {
      final result = await client.workspaceAgentRequest(
        action: '/mode',
        method: 'PUT',
        body: {'assistant_mode': value.value},
      );
      if (_disposed || revision != _configurationRevision) return;
      if (result['assistant_mode'] != value.value) {
        throw StateError('Bridge did not save the selected assistant mode');
      }
      assistantMode = value;
    } catch (_) {
      if (_disposed || revision != _configurationRevision) return;
      await refreshModels();
      if (_disposed ||
          revision != _configurationRevision ||
          assistantMode == value) {
        return;
      }
      rethrow;
    } finally {
      if (!_disposed && revision == _configurationRevision) {
        savingAssistantMode = false;
        notifyListeners();
      }
    }
  }

  Future<void> saveApprovalMode(ApprovalMode value) async {
    if (savingApprovalMode) return;
    final revision = _configurationRevision;
    savingApprovalMode = true;
    notifyListeners();
    try {
      final result = await client.workspaceAgentRequest(
          action: '/approval-mode',
          method: 'PUT',
          body: {'approval_mode': value.name});
      if (_disposed || revision != _configurationRevision) return;
      if (result['approval_mode'] != value.name) {
        throw StateError('Bridge did not save the selected approval mode');
      }
      approvalMode = value;
    } catch (_) {
      if (_disposed || revision != _configurationRevision) return;
      rethrow;
    } finally {
      if (!_disposed && revision == _configurationRevision) {
        savingApprovalMode = false;
        notifyListeners();
      }
    }
  }

  Future<void> saveModel(Map<String, dynamic>? value) async {
    final revision = _configurationRevision;
    savingModel = true;
    notifyListeners();
    try {
      await client.workspaceAgentRequest(
          action: '/model', method: 'PUT', body: {'selection': value});
      if (_disposed || revision != _configurationRevision) return;
      selection = value;
      modelError = null;
    } finally {
      if (!_disposed && revision == _configurationRevision) {
        savingModel = false;
        notifyListeners();
      }
    }
  }

  void addFiles(Iterable<String> paths) =>
      addAttachments(paths.map(ComposerAttachment.local));

  void addAttachments(Iterable<ComposerAttachment> attachments) {
    for (final attachment in attachments) {
      if (!_attachments.any((item) => item.path == attachment.path)) {
        _attachments.add(attachment);
      }
    }
    notifyListeners();
  }

  void removeAttachment(int index) {
    _uploaded.remove(_attachments.removeAt(index).path);
    notifyListeners();
  }

  Future<List<DomainAttachment>> uploadAttachments(
      WorkspaceAgentDraft draft) async {
    final revision = _configurationRevision;
    final files = draft._attachments;
    if (files.length > 8) throw StateError('Attach at most 8 files.');
    var total = 0;
    for (final item in files) {
      total += await item.length();
    }
    if (total > 10 * 1024 * 1024) {
      throw StateError('Attachments must total at most 10 MB.');
    }
    if (_disposed || revision != _configurationRevision) {
      throw StateError('Connection changed while uploading attachments');
    }
    final attachments = <DomainAttachment>[];
    for (final item in files) {
      if (!identical(_sendingDrafts[draft._conversationId], draft)) return [];
      var attachment = draft._uploaded[item.path];
      if (attachment == null) {
        final uploaded =
            await item.upload(client).timeout(const Duration(seconds: 75));
        if (_disposed || revision != _configurationRevision) {
          throw StateError('Connection changed while uploading attachments');
        }
        attachment = DomainAttachment(
            id: uploaded.id,
            kind: uploaded.contentType.startsWith('image/') || item.isImage
                ? 'image'
                : 'file',
            fileName: uploaded.fileName,
            contentType: uploaded.contentType,
            sizeBytes: uploaded.sizeBytes,
            url: uploaded.url);
        draft._uploaded[item.path] = attachment;
      }
      attachments.add(attachment);
    }
    return attachments;
  }

  void clear() {
    _requestId = null;
    _requestPayload = null;
    _attachments.clear();
    _uploaded.clear();
    _references.clear();
    text.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    client.sessionCacheRevision.removeListener(_connectionChanged);
    client.workspaceConversationRevision.removeListener(_connectionChanged);
    text.removeListener(notifyListeners);
    text.dispose();
    super.dispose();
  }
}

class WorkspaceAgentComposer extends StatefulWidget {
  const WorkspaceAgentComposer(
      {super.key,
      required this.controller,
      required this.onSend,
      this.onStopReply,
      this.stoppingReply = false,
      this.callActive = false,
      this.enabled = true,
      this.autofocus = false,
      this.home = false,
      this.mobileHome = false,
      this.prominent = false,
      this.maxLines,
      this.projects = const [],
      this.projectId,
      this.onConversationOpened,
      this.pickAttachments,
      this.speech,
      this.hintText,
      this.readClipboardAttachments});
  final SpeechInputService? speech;
  final String? hintText;
  final WorkspaceAgentComposerController controller;
  final VoidCallback onSend;
  final VoidCallback? onStopReply;
  final bool stoppingReply;
  final bool callActive;
  final bool enabled, autofocus, home, prominent;
  final bool mobileHome;
  final int? maxLines;
  final List<ProjectSummary> projects;
  final String? projectId;
  final VoidCallback? onConversationOpened;
  final Future<List<String>> Function()? pickAttachments;
  final Future<List<ComposerAttachment>> Function()? readClipboardAttachments;

  @override
  State<WorkspaceAgentComposer> createState() => _WorkspaceAgentComposerState();
}

enum _AgentSettingsSection { agent, provider, model }

class _WorkspaceAgentComposerState extends State<WorkspaceAgentComposer> {
  bool _picking = false;
  bool _dictating = false;
  int _dictationGeneration = 0;
  late final _speech = widget.speech ?? SpeechInputService();
  bool get _enabled => widget.enabled && !widget.controller.isSending;
  final _homeFocus = FocusNode();
  final _autocomplete = GlobalKey<WorkspaceComposerAutocompleteState>();
  final _settingsMenuController = OverlayPortalController();
  final _customModel = TextEditingController();
  _AgentSettingsSection? _settingsSection;
  String? _pendingProviderId;

  @override
  void initState() {
    super.initState();
    _homeFocus.addListener(_focusChanged);
    _homeFocus.onKeyEvent = (node, event) =>
        _autocomplete.currentState?.handleKeyEvent(node, event) ??
        KeyEventResult.ignored;
  }

  @override
  void didUpdateWidget(covariant WorkspaceAgentComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.callActive && !oldWidget.callActive && _dictating) {
      _dictationGeneration++;
      _dictating = false;
    }
  }

  void _focusChanged() => setState(() {});

  @override
  void dispose() {
    _dictationGeneration++;
    if (_dictating) unawaited(_speech.cancel().catchError((Object _) {}));
    _homeFocus.dispose();
    _customModel.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() => _picking = true);
    final draft = widget.controller;
    final revision = draft._configurationRevision;
    try {
      final attachments = widget.pickAttachments != null
          ? (await widget.pickAttachments!()).map(ComposerAttachment.local)
          : await pickComposerAttachments(
              _text(context, '图片和文件', 'Images and files'));
      if (mounted &&
          _enabled &&
          revision == draft._configurationRevision &&
          widget.controller == draft) {
        draft.addAttachments(attachments);
      }
    } catch (error) {
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _paste() async {
    if (!_enabled || _picking) return;
    final draft = widget.controller;
    final revision = draft._configurationRevision;
    bool isCurrentDraft() =>
        mounted &&
        _enabled &&
        widget.controller == draft &&
        revision == draft._configurationRevision;
    try {
      final attachments = await (widget.readClipboardAttachments ??
          readComposerClipboardAttachments)();
      if (!isCurrentDraft()) return;
      if (attachments.isNotEmpty) {
        draft.addAttachments(attachments);
        return;
      }
      final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      if (isCurrentDraft()) insertComposerClipboardText(draft.text, text);
    } catch (error) {
      if (isCurrentDraft()) _showError(error);
    }
  }

  void _showError(Object error) {
    ScaffoldMessenger.of(context)
        .showSnackBar(AppSnackBar(isError: true, content: Text('$error')));
  }

  Future<void> _submit() async {
    final draft = widget.controller;
    if (!_enabled ||
        !draft.hasContent ||
        draft.savingModel ||
        draft.savingAssistantMode ||
        draft.savingApprovalMode ||
        _picking ||
        !draft.text.value.composing.isCollapsed) {
      return;
    }
    if (_autocomplete.currentState?.acceptSuggestion() == true) return;
    if (_dictating) {
      _dictationGeneration++;
      await _speech.stopListening();
      if (!mounted) return;
      setState(() => _dictating = false);
    }
    final command = draft.text.text.trim();
    if (!workspaceSlashCommands.contains(command)) {
      _homeFocus.requestFocus();
      widget.onSend();
      return;
    }
    draft.text.clear();
    switch (command) {
      case '/new':
        draft.client.startWorkspaceConversation();
      case '/history':
      case '/memory':
        final selected = await showWorkspaceConversationLibrary(context,
            client: draft.client,
            memories: command == '/memory',
            projectId: widget.projectId,
            projects: widget.projects);
        if (selected != null && mounted) {
          draft.client.openWorkspaceConversation(selected);
          widget.onConversationOpened?.call();
        }
      case '/model':
        if (await _prepareSettingsMenu() && mounted) {
          setState(() => _settingsSection = _AgentSettingsSection.provider);
          _settingsMenuController.show();
        }
      case '/help':
        if (!mounted) return;
        await showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
                    title: Text(_text(context, '助手命令', 'Assistant commands')),
                    content: SingleChildScrollView(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          for (final item in workspaceSlashCommands)
                            Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Text(
                                    '$item  ${workspaceCommandDescription(context, item)}')),
                          Text(_text(
                              context,
                              r'@ 引用项目文件，$ 选择当前执行 Agent 的技能。',
                              r'@ references project files. $ selects a skill for the current execution agent.')),
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(_text(context, '关闭', 'Close')))
                    ]));
    }
  }

  Future<void> _dictate() async {
    if (!_enabled) return;
    if (_dictating) {
      _dictationGeneration++;
      try {
        await _speech.stopListening();
      } catch (error) {
        if (mounted) _showError(error);
      } finally {
        if (mounted) setState(() => _dictating = false);
      }
      return;
    }
    final generation = ++_dictationGeneration;
    final draft = widget.controller;
    final revision = draft._configurationRevision;
    bool current() => mounted && !widget.callActive && generation == _dictationGeneration &&
        revision == draft._configurationRevision;
    final initial = draft.text.value;
    final selection = initial.selection.isValid ? initial.selection :
        TextSelection.collapsed(offset: initial.text.length);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final unavailable = _text(context, '语音输入不可用，可继续打字。',
        'Voice input is unavailable. You can keep typing.');
    setState(() => _dictating = true);
    try {
      final available = await _speech.initialize(onError: (error, _) {
        if (current()) {
          setState(() => _dictating = false);
          _showError(error);
        }
      }, onStatus: (status) {
        if (current() && status == 'done') setState(() => _dictating = false);
      });
      if (!current() || !_dictating) return;
      if (!available) {
        throw StateError(unavailable);
      }
      await _speech.startListening(localeId: locale, onResult: (words, isFinal) {
        if (!current() || !_dictating) return;
        draft.text.value = TextEditingValue(
          text: initial.text.replaceRange(selection.start, selection.end, words),
          selection: TextSelection.collapsed(offset: selection.start + words.length),
        );
        if (isFinal) setState(() => _dictating = false);
      });
    } catch (error) {
      if (current()) {
        setState(() => _dictating = false);
        _showError(error);
      }
    }
  }

  Future<bool> _prepareSettingsMenu() async {
    final controller = widget.controller;
    final revision = controller.client.connectionRevision;
    if (controller.modelError != null) {
      await controller.refreshModels();
      if (!mounted || revision != controller.client.connectionRevision) {
        return false;
      }
      if (controller.modelError != null) {
        _showError(controller.modelError!);
        return false;
      }
    }
    if (!mounted || controller.loadingModels) return false;
    setState(() {
      _pendingProviderId = controller.selection?['provider_id'] as String?;
      _customModel.text = controller.model ?? '';
    });
    return true;
  }

  Future<void> _saveMenuSelection(Map<String, dynamic>? value) async {
    if (widget.controller.savingModel) return;
    _closeSettingsMenu();
    try {
      await widget.controller.saveModel(value);
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  void _closeSettingsMenu() {
    _settingsMenuController.hide();
    setState(() => _settingsSection = null);
  }

  Widget _buildSettingsMenu(WorkspaceAgentComposerController draft) {
    final savedProviderId = draft.selection?['provider_id'] as String?;
    final savedProvider =
        draft.providers.where((p) => p.id == savedProviderId).firstOrNull;
    final provider =
        draft.providers.where((p) => p.id == _pendingProviderId).firstOrNull;
    final label = draft.loadingModels || draft.savingModel
        ? _text(context, '加载模型…', 'Loading model…')
        : draft.model == null
            ? _text(context, '自动选择模型', 'Automatic model')
            : [savedProvider?.name ?? savedProviderId ?? '', draft.model!]
                .where((part) => part.isNotEmpty)
                .join(' • ');
    return ComposerSettingsDropdown<_AgentSettingsSection>(
        key: Key(widget.home ? 'home-assistant-model' : 'agent-chat-model'),
        controller: _settingsMenuController,
        label: label,
        maxButtonWidth: 260,
        enabled: _enabled &&
            !draft.loadingModels &&
            !draft.savingModel &&
            !draft.savingApprovalMode,
        beforeOpen: _prepareSettingsMenu,
        selectedSection: _settingsSection,
        onSectionChanged: (value) => setState(() => _settingsSection = value),
        sections: [
          ComposerSettingsSection(
              value: _AgentSettingsSection.agent,
              key: const Key('agent-dispatch-settings-button'),
              label: _text(context, '执行 Agent', 'Task agent'),
              contentBuilder: (_) => WorkspaceDispatchAgentOptions(
                  client: draft.client,
                  onAgentChanged: draft.setTaskAgent,
                  onSaved: _closeSettingsMenu)),
          ComposerSettingsSection(
              value: _AgentSettingsSection.provider,
              key: const Key('agent-provider-settings-button'),
              label: _text(context, '模型服务', 'Model provider'),
              contentBuilder: (_) => Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ComposerSettingsOption(
                            key: const Key('agent-provider-option-auto'),
                            label: _text(context, '自动选择', 'Automatic'),
                            selected: _pendingProviderId == null,
                            onTap: () => unawaited(_saveMenuSelection(null))),
                        for (final candidate in draft.providers)
                          ComposerSettingsOption(
                              key: ValueKey([
                                'agent-provider-option',
                                candidate.id
                              ].join('-')),
                              label: candidate.name,
                              selected: candidate.id == _pendingProviderId,
                              onTap: () => setState(() {
                                    _pendingProviderId = candidate.id;
                                    _customModel.text =
                                        candidate.id == savedProviderId
                                            ? draft.model ?? ''
                                            : candidate.model ?? '';
                                    _settingsSection =
                                        _AgentSettingsSection.model;
                                  })),
                      ])),
          ComposerSettingsSection(
              value: _AgentSettingsSection.model,
              key: const Key('agent-model-settings-button'),
              label: _text(context, '模型', 'Model'),
              contentBuilder: (_) => provider == null
                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_text(context, '先选择模型服务，再选择模型。',
                          'Choose a model provider first.')),
                      TextButton(
                          onPressed: () => setState(() => _settingsSection =
                              _AgentSettingsSection.provider),
                          child: Text(
                              _text(context, '选择模型服务', 'Choose provider'))),
                    ])
                  : ModelSelectionPanel(
                      client: draft.client,
                      provider: provider,
                      selectedModel:
                          _customModel.text.isEmpty ? null : _customModel.text,
                      models: [
                        if (provider.id == savedProviderId &&
                            draft.model != null)
                          draft.model!
                      ],
                      customController: _customModel,
                      customHint: _text(context, '输入模型名称', 'Custom model'),
                      defaultLabel: provider.model?.trim().isNotEmpty == true
                          ? _text(context, '服务默认模型', 'Provider default')
                          : null,
                      loadErrorText: _text(context, '未能获取模型列表，可手动输入名称。',
                          'Could not load models. Enter a model name manually.'),
                      keyPrefix: 'agent-model',
                      onSelected: (model) => unawaited(_saveMenuSelection({
                            'provider_id': provider.id,
                            'model': model ?? provider.model!,
                          })))),
        ]);
  }

  Widget _buildAssistantModeMenu(WorkspaceAgentComposerController draft) {
    final theme = Theme.of(context);
    final muted = AppColors.mutedFor(theme.brightness);
    final autoDispatch =
        draft.assistantMode == WorkspaceAssistantMode.autoDispatch;
    final foreground =
        autoDispatch ? AppColors.accentBlueFor(theme.brightness) : muted;
    String label(WorkspaceAssistantMode mode) => switch (mode) {
          WorkspaceAssistantMode.discuss => _text(context, '讨论', 'Discuss'),
          WorkspaceAssistantMode.autoDispatch =>
            _text(context, '自动调度', 'Auto-dispatch'),
        };
    final modeLabel = _text(context, '助手模式', 'Assistant mode');
    final selectedLabel = label(draft.assistantMode);
    return PopupMenuButton<WorkspaceAssistantMode>(
      key: const Key('assistant-mode-button'),
      tooltip: '$modeLabel · $selectedLabel',
      initialValue: draft.assistantMode,
      requestFocus: false,
      enabled: _enabled && !draft.loadingModels && !draft.savingAssistantMode,
      constraints: const BoxConstraints(minWidth: 212, maxWidth: 268),
      onSelected: (mode) async {
        try {
          await draft.saveAssistantMode(mode);
        } catch (error) {
          if (mounted) _showError(error);
        }
      },
      itemBuilder: (context) => [
        for (final mode in WorkspaceAssistantMode.values)
          PopupMenuItem(
            key: Key('assistant-mode-option-${mode.value}'),
            value: mode,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(label(mode)),
              trailing: mode == draft.assistantMode
                  ? Icon(Icons.check_rounded, size: 18, color: foreground)
                  : null,
              subtitle: Text(switch (mode) {
                WorkspaceAssistantMode.discuss => _text(context,
                    '讨论需求，由你决定何时新建执行会话。',
                    'Discuss requirements and start execution yourself.'),
                WorkspaceAssistantMode.autoDispatch => _text(context,
                    '明确的执行请求由助手调度，完成后在这里回复。',
                    'The assistant delegates clear work requests and replies here when they finish.'),
              }),
            ),
          ),
      ],
      child: Container(
        margin: const EdgeInsetsDirectional.only(end: 4),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.panelFor(theme.brightness).withValues(alpha: .56),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (draft.savingAssistantMode)
            SizedBox.square(
              dimension: 14,
              child:
                  CircularProgressIndicator(strokeWidth: 2, color: foreground),
            )
          else
            Icon(
              autoDispatch
                  ? Icons.account_tree_outlined
                  : Icons.chat_bubble_outline_rounded,
              size: 15,
              color: foreground,
            ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              selectedLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final draft = widget.controller;
        final theme = Theme.of(context);
        final accent = AppColors.accentBlueFor(theme.brightness);
        final stop = widget.onStopReply;
        final actionPrefix = widget.home ? 'home-assistant' : 'agent-chat';
        final canSend = _enabled &&
            draft.hasContent &&
            !draft.savingModel &&
            !draft.savingAssistantMode &&
            !draft.savingApprovalMode &&
            !_picking;

        return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (draft.references.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final reference in draft.references)
                        InputChip(
                            label: Text(
                                '${reference.projectName} · ${reference.token}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                            onDeleted: _enabled
                                ? () => draft.removeReference(reference)
                                : null),
                    ])),
              if (draft._attachments.isNotEmpty)
                ComposerAttachmentStrip(
                  attachments: draft._attachments,
                  keyPrefix: widget.home ? 'home-assistant' : 'agent-chat',
                  removeLabel: _text(context, '移除附件', 'Remove attachment'),
                  onRemove: _enabled ? draft.removeAttachment : null,
                  height: widget.home ? 88 : 76,
                ),
              MessageComposer(
                toolbarBackgroundColor: Colors.transparent,
                inputKey: Key(
                    widget.home ? 'home-assistant-input' : 'agent-chat-input'),
                controller: draft.text,
                focusNode: _homeFocus,
                autofocus: widget.autofocus,
                inputWrapper: (input) => WorkspaceComposerAutocomplete(
                    key: _autocomplete,
                    client: draft.client,
                    controller: draft.text,
                    focusNode: _homeFocus,
                    projects: widget.projects,
                    allowProjectChange: widget.projectId == null,
                    projectId: widget.projectId ?? draft.referenceProjectId,
                    agent: draft.taskAgent,
                    enabled: _enabled,
                    onReference: draft.addReference,
                    onProjectSelected: draft.selectReferenceProject,
                    onSubmit: widget.mobileHome ? null : () => unawaited(_submit()),
                    child: input),
                prominent: widget.prominent,
                readOnly: !_enabled,
                maxLines: widget.maxLines ?? 4,
                maxLength: 8000,
                surfaceColor: widget.home
                    ? AppColors.panelDeepFor(theme.brightness)
                    : widget.prominent
                        ? Color.alphaBlend(
                            AppColors.panelFor(theme.brightness)
                                .withValues(alpha: .65),
                            AppColors.screenFor(theme.brightness))
                        : null,
                borderColor: widget.prominent
                    ? _homeFocus.hasFocus
                        ? accent.withValues(alpha: .65)
                        : AppColors.outlineFor(theme.brightness)
                            .withValues(alpha: .8)
                    : null,
                keyboardType: widget.mobileHome ? TextInputType.multiline : null,
                textInputAction: widget.mobileHome ? TextInputAction.newline : TextInputAction.send,
                hintText: widget.hintText ?? (widget.home
                    ? _text(context, '给工作区助手发消息…',
                        'Message your workspace assistant…')
                    : _text(context, '和助手聊聊…', 'Message your assistant…')),
                onSubmitted: widget.mobileHome ? null : (_) => unawaited(_submit()),
                onPaste: () => unawaited(_paste()),
                settings: [
                  _buildAssistantModeMenu(draft),
                  _buildSettingsMenu(draft),
                  ApprovalModeSelector(
                    key: const Key('agent-approval-mode-button'),
                    value: draft.approvalMode,
                    keyPrefix: 'agent-approval-mode',
                    enabled:
                        _enabled && !draft.loadingModels && !draft.savingModel,
                    saving: draft.savingApprovalMode,
                    onChanged: (mode) async {
                      try {
                        await draft.saveApprovalMode(mode);
                      } catch (_) {
                        if (mounted) {
                          _showError(approvalModeLocalizations(this.context)
                              .approvalModeSaveFailed);
                        }
                      }
                    },
                  ),
                ],
                actions: [
                  IconButton(
                      key: Key(widget.home
                          ? 'home-assistant-attach'
                          : 'agent-chat-attach'),
                      tooltip: AppLocalizations.of(context)?.imageAttachment ??
                          _text(context, '上传文件或图片', 'Upload file or image'),
                      style: MessageComposer.actionStyle(context),
                      onPressed: _enabled && !_picking ? _pick : null,
                      icon: _picking
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.attach_file_rounded, size: 20)),
                  const SizedBox(width: 4),
                  if (!widget.callActive && stop == null && (!draft.hasContent || _dictating))
                    IconButton(
                      key: Key('$actionPrefix-dictate'),
                      tooltip: _dictating
                          ? _text(context, '结束听写', 'Stop dictation')
                          : _text(context, '语音输入', 'Dictate'),
                      style: MessageComposer.actionStyle(context),
                      onPressed: _enabled ? _dictate : null,
                      icon: Icon(_dictating ? Icons.stop_rounded : Icons.mic_none_rounded, size: 20),
                    ),
                  if (stop != null || (draft.hasContent && !_dictating))
                  TextFieldTapRegion(
                    child: IconButton.filled(
                      key: Key(
                          '$actionPrefix-${stop == null ? 'send' : 'stop-reply'}'),
                      tooltip: stop == null
                          ? _text(context, '发送', 'Send')
                          : AppLocalizations.of(context)?.stopReply ??
                              _text(context, '停止回答', 'Stop reply'),
                      style: MessageComposer.actionStyle(context, primary: true),
                      onPressed: widget.stoppingReply
                          ? null
                          : stop ??
                              (canSend ? () => unawaited(_submit()) : null),
                      icon: widget.stoppingReply
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : Icon(
                              stop != null
                                  ? Icons.stop_rounded
                                  : Icons.send_rounded,
                              size: 20),
                    ),
                  ),
                ],
              ),
            ]);
      });
}
