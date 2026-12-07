import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../acceptance_models.dart';
import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import 'acceptance_build_form.dart';

class ProjectRuntimeAgentDialog extends StatefulWidget {
  const ProjectRuntimeAgentDialog({
    super.key,
    required this.client,
    required this.projectId,
    required this.targets,
    required this.autoIdentify,
  });

  final BridgeClient client;
  final String projectId;
  final List<AcceptanceBuildTarget> targets;
  final bool autoIdentify;

  @override
  State<ProjectRuntimeAgentDialog> createState() =>
      _ProjectRuntimeAgentDialogState();
}

class _ProjectRuntimeAgentDialogState extends State<ProjectRuntimeAgentDialog> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _turns = <({String request, String reply})>[];
  late final int _connection;
  late final _original = {
    for (final target in widget.targets) target.directory: target,
  };
  AcceptanceBuildDetection? _proposal;
  Object? _error;
  bool _waiting = false;
  bool _saving = false;

  static const _commandFields = [
    'install_command',
    'build_command',
    'start_command',
  ];

  @override
  void initState() {
    super.initState();
    _connection = widget.client.connectionRevision;
    if (widget.autoIdentify) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_request(''));
      });
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _checkConnection() {
    if (_connection != widget.client.connectionRevision) {
      throw StateError(context.l10n.projectRuntimeAgentReconnect);
    }
  }

  Future<void> _request(String request) async {
    if (_waiting || _saving) return;
    setState(() {
      _waiting = true;
      _error = null;
    });
    try {
      _checkConnection();
      final history = _turns.reversed.take(3).toList().reversed;
      String excerpt(String value) =>
          String.fromCharCodes(value.runes.take(700));
      final requirements = request.isEmpty || history.isEmpty
          ? request
          : jsonEncode({
              'previous_turns': [
                for (final turn in history)
                  {
                    'user': excerpt(turn.request),
                    'assistant': excerpt(turn.reply)
                  },
              ],
              'latest_request': request,
            });
      final result = await widget.client.detectAcceptanceBuild(
        widget.projectId,
        generalPurpose: true,
        agent: true,
        allTargets: true,
        runtimeReview: true,
        requirements: requirements,
        currentTargets: _proposal?.targets ?? widget.targets,
      );
      if (!mounted) return;
      _checkConnection();
      _input.clear();
      setState(() {
        _proposal = result;
        _turns.add((request: request, reply: result.reasoning));
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _waiting = false);
    }
  }

  Future<void> _apply() async {
    final proposal = _proposal;
    if (proposal == null || _waiting || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      _checkConnection();
      final settings = await widget.client.getAcceptanceEnvironment(
        widget.projectId,
        generalPurpose: true,
      );
      if (!mounted) return;
      _checkConnection();
      await widget.client.saveAcceptanceEnvironment(
        widget.projectId,
        AcceptanceEnvironmentConfig(
          mode: settings.config.mode,
          dockerfile: settings.config.dockerfile,
          image: settings.config.image,
          build: proposal.targets.first.configuration,
          buildTargets: proposal.targets,
          buildReasoning: proposal.reasoning,
        ),
        generalPurpose: true,
        expectedRuntimeTargets: widget.targets,
      );
      if (!mounted) return;
      _checkConnection();
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final labels = acceptanceBuildLabels(context);
    final changed = <String, Map<String, String>>{};
    for (final target
        in _proposal?.targets ?? const <AcceptanceBuildTarget>[]) {
      final previous = _original[target.directory]?.configuration.values;
      for (final field in _commandFields) {
        final value = target.configuration.values[field] ?? '';
        if (value != (previous?[field] ?? '')) {
          (changed[target.directory] ??= {})[field] = value;
        }
      }
    }
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: Text(l.projectRuntimeAgentTitle),
        content: SizedBox(
          width: 620,
          height: (MediaQuery.sizeOf(context).height * .64).clamp(260.0, 520.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  controller: _scroll,
                  children: [
                    if (_turns.isEmpty) Text(l.projectRuntimeAgentGuide),
                    for (final turn in _turns) ...[
                      if (turn.request.isNotEmpty)
                        Container(
                          margin: const EdgeInsetsDirectional.only(
                              start: 32, bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: scheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: SelectableText(turn.request),
                        ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: SelectableText(turn.reply.isEmpty
                            ? l.projectRuntimeAgentNoChanges
                            : turn.reply),
                      ),
                    ],
                    for (final target in changed.entries)
                      Card(
                        elevation: 0,
                        color: scheme.surfaceContainerLow,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(target.key,
                                  style: theme.textTheme.titleSmall),
                              for (final command in target.value.entries) ...[
                                const SizedBox(height: 8),
                                Text(labels[command.key]!,
                                    style: theme.textTheme.labelMedium),
                                SelectableText(command.value,
                                    style: const TextStyle(
                                        fontFamily: 'monospace')),
                              ],
                            ],
                          ),
                        ),
                      ),
                    if (_waiting) const LinearProgressIndicator(),
                    if (_error != null)
                      SelectableText('$_error',
                          style: TextStyle(color: scheme.error)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('runtime-agent-message'),
                controller: _input,
                readOnly: _waiting || _saving,
                minLines: 1,
                maxLines: 3,
                maxLength: 2000,
                decoration: InputDecoration(
                  hintText: l.projectRuntimeAgentPrompt,
                  counterText: '',
                  suffixIcon: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _input,
                    builder: (context, value, _) => IconButton(
                      key: const Key('runtime-agent-send'),
                      tooltip: l.projectRuntimeAgentSend,
                      onPressed:
                          _waiting || _saving || value.text.trim().isEmpty
                              ? null
                              : () => _request(value.text.trim()),
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: Text(l.close),
          ),
          if (_error != null && _turns.isEmpty && widget.autoIdentify)
            TextButton(
              onPressed: _waiting || _saving ? null : () => _request(''),
              child: Text(l.projectRuntimeAgentDetect),
            ),
          FilledButton(
            key: const Key('runtime-agent-apply'),
            onPressed: _waiting || _saving || changed.isEmpty ? null : _apply,
            child: Text(l.projectRuntimeAgentApply),
          ),
        ],
      ),
    );
  }
}
