import 'dart:async';

import 'package:flutter/material.dart';

import '../bridge_client.dart';
import '../app_routes.dart';
import '../models.dart';
import '../relay/relay_http_client.dart';
import '../services/speech_input_service.dart';
import '../settings/app_settings.dart';
import 'new_session_flow.dart';
import 'create_session_dialog.dart';
import 'default_session_options.dart';
import 'project_avatar.dart';
import 'workspace_composer_autocomplete.dart';

class FirstWorkComposer extends StatefulWidget {
  const FirstWorkComposer(
      {super.key,
      required this.client,
      required this.projects,
      this.speech,
      required this.onAccepted,
      required this.onProjectAdded});
  final BridgeClient client;
  final SpeechInputService? speech;
  final List<ProjectSummary> projects;
  final ValueChanged<SessionSummary> onAccepted;
  final ValueChanged<ProjectSummary> onProjectAdded;

  @override
  State<FirstWorkComposer> createState() => _FirstWorkComposerState();
}

class _FirstWorkComposerState extends State<FirstWorkComposer> {
  final _text = TextEditingController();
  final _inputFocus = FocusNode();
  final _autocomplete = GlobalKey<WorkspaceComposerAutocompleteState>();
  late final _speech = widget.speech ?? SpeechInputService();
  bool _dictating = false;
  int _dictation = 0;
  ProjectSummary? _picked;
  bool _busy = false;
  bool _needsSetup = false;
  String? _error;
  String? _requestId;
  String? _requestConnectionScope;
  int? _optionsConnectionRevision;
  bool _awaitingConfirmation = false;
  String? _requestAgent;
  String? _requestProvider;
  String? _requestModel;
  bool? _requestBriefReplies;
  CreateSessionDialogResult? _options;
  (BridgeClient, int)? _skillAgentRequest;
  bool _skillAgentLoadFailed = false;
  late int _skillAgentConnectionRevision;

  ProjectSummary? get _project =>
      _picked ?? (widget.projects.length == 1 ? widget.projects.single : null);

  String? _skillAgentFor(ProjectSummary project) {
    if (_optionsConnectionRevision == widget.client.connectionRevision &&
        _options != null) {
      return _options!.$2;
    }
    final settings = appSettingsController.settings;
    final saved = settings.defaultSessionOptions;
    if (saved != null) return saved.agent;
    final hasProjectChoice =
        settings.lastSelectedProviderByProject[project.id] != null ||
            settings.lastSelectedModelByProject[project.id] != null;
    if (hasProjectChoice && settings.lastSelectedAgent.isNotEmpty) {
      return settings.lastSelectedAgent;
    }
    final available = widget.client
        .peekAgents()
        ?.where((agent) => agent.selectable && agent.installed);
    return (available?.where((agent) => agent.defaultSelected).firstOrNull ??
            available?.firstOrNull)
        ?.id;
  }

  @override
  void initState() {
    super.initState();
    _skillAgentConnectionRevision = widget.client.connectionRevision;
    widget.client.sessionCacheRevision
        .addListener(_handleSkillAgentConnectionChange);
    unawaited(_loadSkillAgentIfNeeded());
  }

  @override
  void didUpdateWidget(covariant FirstWorkComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client) {
      oldWidget.client.sessionCacheRevision
          .removeListener(_handleSkillAgentConnectionChange);
      widget.client.sessionCacheRevision
          .addListener(_handleSkillAgentConnectionChange);
      _skillAgentConnectionRevision = widget.client.connectionRevision;
      unawaited(_loadSkillAgentIfNeeded());
    } else if (_picked == null &&
        widget.projects.length == 1 &&
        (oldWidget.projects.length != 1 ||
            oldWidget.projects.single.id != widget.projects.single.id)) {
      unawaited(_loadSkillAgentIfNeeded());
    }
  }

  void _handleSkillAgentConnectionChange() {
    if (_skillAgentConnectionRevision == widget.client.connectionRevision) return;
    _skillAgentConnectionRevision = widget.client.connectionRevision;
    unawaited(_loadSkillAgentIfNeeded());
  }

  Future<void> _loadSkillAgentIfNeeded() async {
    final project = _project;
    final client = widget.client;
    final request = (client, client.connectionRevision);
    if (project == null ||
        _skillAgentFor(project) != null ||
        client.peekAgents() != null ||
        _skillAgentRequest == request) {
      return;
    }
    setState(() {
      _skillAgentRequest = request;
      _skillAgentLoadFailed = false;
    });
    var failed = false;
    try {
      await client.listAgents();
    } catch (_) {
      failed = true;
    } finally {
      if (mounted && _skillAgentRequest == request) {
        setState(() {
          _skillAgentRequest = null;
          _skillAgentLoadFailed = failed &&
              client == widget.client &&
              request.$2 == client.connectionRevision;
        });
      }
    }
  }

  Future<void> _configure(ProjectSummary project) async {
    final revision = widget.client.connectionRevision;
    final options = _options;
    final settings = appSettingsController.settings;
    final saved = settings.defaultSessionOptions;
    final projectProvider = settings.lastSelectedProviderByProject[project.id];
    final projectModel = settings.lastSelectedModelByProject[project.id];
    final hasProjectChoice = projectProvider != null || projectModel != null;
    final result = await showDialog<CreateSessionDialogResult>(
        context: context,
        builder: (_) => CreateSessionDialog(
            client: widget.client,
            draftSettings: true,
            initialTitle: options?.$1,
            initialAgent: options?.$2 ?? saved?.agent,
            initialReasoningEffort: options?.$5,
            initialProviderId: options == null
                ? (hasProjectChoice ? projectProvider : saved?.provider)
                : options.$3,
            initialModel: options == null
                ? (hasProjectChoice ? projectModel : saved?.model)
                : options.$4));
    if (mounted &&
        result != null &&
        revision == widget.client.connectionRevision) {
      unawaited(appSettingsController
          .rememberSessionSelection(
            project.id,
            providerId: result.$3,
            model: result.$4,
          )
          .catchError((Object _) {}));
      setState(() {
        _options = result;
        _optionsConnectionRevision = revision;
        _requestAgent = null;
      });
    }
  }

  String label(String zh, String en) =>
      Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

  @override
  void dispose() {
    _dictation++;
    if (_dictating) unawaited(_speech.cancel().catchError((Object _) {}));
    widget.client.sessionCacheRevision
        .removeListener(_handleSkillAgentConnectionChange);
    _text.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  Future<void> _dictate() async {
    if (_dictating) {
      try {
        await _speech.stopListening();
      } catch (error) {
        if (mounted) setState(() => _error = '$error');
      } finally {
        if (mounted) setState(() => _dictating = false);
      }
      return;
    }
    final generation = ++_dictation;
    final locale = Localizations.localeOf(context).toLanguageTag();
    bool current() => mounted && generation == _dictation;
    final initial = _text.value;
    final selection = initial.selection.isValid
        ? initial.selection
        : TextSelection.collapsed(offset: initial.text.length);
    setState(() {
      _dictating = true;
      _error = null;
    });
    try {
      final available = await _speech.initialize(onError: (error, _) {
        if (current()) {
          setState(() {
            _dictating = false;
            _error = error;
          });
        }
      }, onStatus: (status) {
        if (current() && status == 'done') setState(() => _dictating = false);
      });
      if (!current() || !_dictating) return;
      if (!available) {
        throw StateError(label('语音输入不可用，可继续打字。',
            'Voice input is unavailable. You can keep typing.'));
      }
      await _speech.startListening(
          localeId: locale,
          onResult: (words, finalResult) {
            if (!current() || !_dictating) return;
            _text.value = TextEditingValue(
                text: initial.text
                    .replaceRange(selection.start, selection.end, words),
                selection: TextSelection.collapsed(
                    offset: selection.start + words.length));
            if (finalResult) setState(() => _dictating = false);
          });
    } catch (error) {
      if (current()) {
        setState(() {
          _dictating = false;
          _error = '$error';
        });
      }
    }
  }

  Future<void> _add() async {
    final result = await showDialog<(String, String)>(
        context: context, builder: (_) => const CreateProjectDialog());
    if (result == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final project = await widget.client
          .createProject(name: result.$1, rootPath: result.$2);
      if (!mounted) return;
      setState(() => _picked = project);
      unawaited(_loadSkillAgentIfNeeded());
      widget.onProjectAdded(project);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send(ProjectSummary project) async {
    final content = _text.text.trim();
    if (_busy || content.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final revision = widget.client.connectionRevision;
      final scope = bridgeConnectionScope();
      if (_requestId != null && _requestConnectionScope != scope) {
        setState(() => _error = label(
              '请切回原 Bridge 核对这条请求。',
              'Return to the original Bridge to check this request.',
            ));
        return;
      }
      if (_requestId == null) {
        if (_optionsConnectionRevision != revision) _options = null;
        final options = await resolveNewSessionOptions(
          context,
          client: widget.client,
          projectId: project.id,
          explicitOptions: _options,
          refreshAgents: _needsSetup,
        );
        if (!mounted) return;
        if (options == null) {
          _needsSetup = true;
          return;
        }
        _needsSetup = false;
        _requestAgent = options.agent;
        _requestProvider = options.provider;
        _requestModel = options.model;
        _requestBriefReplies =
            appSettingsController.settings.compressAssistantReplies;
        _requestConnectionScope = scope;
        _requestId = 'first-work-${BridgeClient.newClientSessionId()}';
      }
      final id = _requestId!;
      final session = await widget.client.createSession(
          projectId: project.id,
          title: _options?.$1,
          providerId: _requestProvider,
          model: _requestModel,
          briefReplyMode: _requestBriefReplies,
          reasoningEffort: _options?.$5,
          agent: _requestAgent!,
          publishOnCreate: false,
          clientSessionId: id);
      if (session.projectId != project.id || session.id != id) {
        throw const FormatException('Session acknowledgement mismatch');
      }
      if (widget.client.connectionRevision != revision) {
        throw const FormatException('Bridge changed before starting the turn');
      }
      final response = await widget.client.createDomainTurn(session.id, content,
          reasoningEffort: _options?.$5,
          providerId: _requestProvider,
          model: _requestModel,
          commandId: 'first-command-$id',
          turnId: 'first-turn-$id',
          userMessageId: 'first-message-$id');
      final data = response['data'];
      final turn = data is Map ? data['turn'] : null;
      if (turn is! Map ||
          turn['id'] != 'first-turn-$id' ||
          turn['session_id'] != session.id) {
        throw const FormatException('Turn acknowledgement mismatch');
      }
      if (mounted) widget.onAccepted(session);
    } catch (error) {
      if (mounted) {
        setState(() {
          if (error is SessionInputRejected && !_awaitingConfirmation) {
            _requestId = null;
            _requestConnectionScope = null;
            _requestAgent = null;
          }
          _awaitingConfirmation = _requestId != null;
          _error = _awaitingConfirmation
              ? label('尚未确认受理。请重试原请求，无需重新输入。',
                  'Acceptance not confirmed. Retry the original request without re-entering it.')
              : '$error';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final projects = widget.projects;
    final project = _project;
    final skillAgent = project == null ? null : _skillAgentFor(project);
    final locked = _busy || _requestId != null || _dictating;
    final actionStyle = Theme.of(context).brightness == Brightness.light
        ? FilledButton.styleFrom(
            backgroundColor: const Color(0xff17655f),
            foregroundColor: Colors.white)
        : null;
    final content =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (projects.isEmpty && project == null) ...[
        Text(label('还没有项目', 'No projects yet'),
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(label('添加代码目录后，就能在这里发起会话。',
            'Add a code directory to start a conversation here.')),
        const SizedBox(height: 24),
        FilledButton.icon(
            style: actionStyle,
            onPressed: _busy ? null : _add,
            icon: const Icon(Icons.add),
            label: Text(label('添加第一个项目', 'Add your first project'))),
      ] else if (project == null) ...[
        Text(label('选择要开始的项目', 'Choose a project to start'),
            style: Theme.of(context).textTheme.titleMedium),
        for (final item in projects)
          ListTile(
              leading:
                  ProjectAvatar(name: item.name, iconDataUri: item.iconDataUri),
              title: Text(item.name),
              subtitle: Text(item.rootPath,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: () {
                setState(() => _picked = item);
                unawaited(_loadSkillAgentIfNeeded());
              }),
      ] else ...[
        Row(children: [
          ProjectAvatar(
              name: project.name, iconDataUri: project.iconDataUri, size: 24),
          const SizedBox(width: 8),
          Expanded(
              child: Text(label(
                  '当前项目：${project.name}', 'Current project: ${project.name}'))),
          if (projects.length > 1)
            TextButton(
                onPressed: locked
                    ? null
                    : () => setState(() {
                          _picked = null;
                          _text.clear();
                          _error = null;
                          _requestAgent = null;
                          _options = null;
                          _optionsConnectionRevision = null;
                        }),
                child: Text(label('切换项目', 'Change project')))
        ]),
        const SizedBox(height: 12),
        WorkspaceComposerAutocomplete(
          key: _autocomplete,
          client: widget.client,
          controller: _text,
          focusNode: _inputFocus,
          agent: skillAgent,
          projectId: project.id,
          projects: projects,
          skillsOnly: true,
          allowProjectChange: false,
          enabled: !locked,
          loadingAgent: _skillAgentRequest ==
              (widget.client, widget.client.connectionRevision),
          onRetryAgent:
              _skillAgentLoadFailed ? _loadSkillAgentIfNeeded : null,
          onReference: (_) {},
          onProjectSelected: (_) {},
          onSubmit: null,
          child: Focus(
            canRequestFocus: false,
            onKeyEvent: (node, event) =>
                _autocomplete.currentState?.handleKeyEvent(node, event) ??
                KeyEventResult.ignored,
            child: TextField(
                controller: _text,
                focusNode: _inputFocus,
                readOnly: locked,
                minLines: 2,
                maxLines: 5,
                decoration: InputDecoration(
                    suffixIcon: IconButton(
                        key: const Key('first-work-dictate'),
                        tooltip: _dictating
                            ? label('结束听写', 'Stop dictation')
                            : label('语音输入', 'Dictate'),
                        onPressed: _busy || _requestId != null ? null : _dictate,
                        icon: Icon(_dictating
                            ? Icons.stop_rounded
                            : Icons.mic_none_rounded)),
                    hintText: label('希望我帮你在${project.name}里做什么？',
                        'What should I do in ${project.name}?'))),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ValueListenableBuilder(
                  valueListenable: _text,
                  builder: (context, value, _) => FilledButton(
                      style: actionStyle,
                      onPressed:
                          _busy || _dictating || value.text.trim().isEmpty
                              ? null
                              : () => _send(project),
                      child: Text(_awaitingConfirmation
                          ? label('重试', 'Retry')
                          : label('发送', 'Send')))),
              TextButton.icon(
                  key: const Key('first-work-settings'),
                  onPressed: locked ? null : () => _configure(project),
                  icon: const Icon(Icons.tune, size: 16),
                  label: Text(_options == null
                      ? label('会话设置', 'Session settings')
                      : [_options!.$2, if (_options!.$4 != null) _options!.$4!]
                          .join(' · '))),
            ]),
        const SizedBox(height: 20),
        Text(label('示例指令 · 点选填入草稿', 'Examples · Tap to fill the draft'),
            style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final example in [
            label('梳理项目结构', 'Explain the project structure'),
            label('看看怎么运行这个项目', 'Show me how to run this project')
          ])
            ActionChip(
                label: Text(example),
                onPressed: locked
                    ? null
                    : () => _text.value = TextEditingValue(
                        text: example,
                        selection:
                            TextSelection.collapsed(offset: example.length)))
        ]),
      ],
      if (_error != null)
        Text(_error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error)),
      if (_needsSetup)
        TextButton(
            onPressed: _busy
                ? null
                : () => Navigator.of(context).pushNamed(AppRoutes.settings),
            child: Text(label('打开设置', 'Open settings'))),
    ]);
    return content;
  }
}
