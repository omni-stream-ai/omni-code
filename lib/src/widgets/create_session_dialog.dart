import 'dart:async';

import 'package:flutter/material.dart';

import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../models.dart';
import '../settings/app_settings.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

typedef CreateSessionDialogResult = (
  String?,
  String,
  String?,
  String?,
  ReasoningEffort?
);

const _defaultProviderValue = '__default_provider__';
const _autoProviderValue = '__auto_provider__';

class CreateSessionDialog extends StatefulWidget {
  const CreateSessionDialog({
    super.key,
    this.client,
    this.initialProviderId,
    this.initialModel,
    this.initialReasoningEffort,
    this.initialAgent,
    this.initialTitle,
    this.draftSettings = false,
    this.selectionTitle,
    this.selectionAction,
    this.selectionHint,
    this.onConfirmSelection,
  });

  final BridgeClient? client;
  final String? initialProviderId;
  final String? initialModel;
  final ReasoningEffort? initialReasoningEffort;
  final String? initialAgent, initialTitle;
  final bool draftSettings;
  final String? selectionTitle, selectionAction, selectionHint;
  final Future<String?> Function(CreateSessionDialogResult)? onConfirmSelection;

  @override
  State<CreateSessionDialog> createState() => _CreateSessionDialogState();
}

class _CreateSessionDialogState extends State<CreateSessionDialog> {
  late final _titleController =
      TextEditingController(text: widget.initialTitle);
  late String _agent =
      widget.initialAgent ?? appSettingsController.settings.lastSelectedAgent;
  late String? _providerId = widget.initialProviderId;
  late String? _model = widget.initialModel;
  late ReasoningEffort? _effort = widget.initialReasoningEffort;
  String get _engine => _selectedAgentSummary?.descriptor.engineId ?? _agent;
  bool get _fixedAcpProvider =>
      _engine == 'acp' &&
      _selectedAgentSummary?.descriptor.runtimePluginId != null;
  bool get _supportsEffort => _engine == 'codex' || _engine == 'claude_code';
  List<ModelProviderConfig> _allProviders = const [];
  List<ModelProviderConfig> _acpProviders = const [];
  List<String> _providerModels = const [];
  List<AgentSummary> _agentOptions = const [];
  bool _loadingProviders = true;
  bool _loadingAcpProviders = true;
  bool _loadingModels = false;
  bool _loadingAgents = true;
  bool _installingAgent = false;
  bool _submittingSelection = false;
  String? _selectionError;
  String? _agentError;

  BridgeClient get _client => widget.client ?? bridgeClient;

  void _persistCachedAgents(List<AgentSummary> agents) {
    unawaited(
      appSettingsController.save(
        appSettingsController.settings.copyWith(cachedAgents: agents),
      ),
    );
  }

  List<ModelProviderConfig> get _providers {
    if (_fixedAcpProvider) {
      return _acpProviders.where((provider) => provider.id == _agent).toList();
    }
    final compatible = _selectedAgentSummary?.compatibleFormats ??
        _client.agentDescriptorFor(_agent).compatibleFormats;
    if (compatible.isEmpty) {
      return _allProviders;
    }
    return [
      if (_engine == 'acp') ..._acpProviders,
      ..._allProviders.where((p) => compatible.contains(p.format)),
    ];
  }

  String get _selectedProviderValue {
    if (isAutoProviderId(_providerId)) {
      return _autoProviderValue;
    }
    if (_providerId == null || _providerId!.isEmpty) {
      return _defaultProviderValue;
    }
    return _providerId!;
  }

  void _normalizeProviderSelection() {
    // An empty list during loading is not evidence that a saved provider vanished.
    if (_loadingProviders || (_engine == 'acp' && _loadingAcpProviders)) {
      return;
    }
    if (_fixedAcpProvider) {
      _providerId = _agent;
      return;
    }
    if (isAutoProviderId(_providerId)) {
      if (_providers.isEmpty) {
        _providerId = null;
      }
      return;
    }
    if (_providerId == null || _providerId!.isEmpty) {
      return;
    }
    final stillValid = _providers.any((p) => p.id == _providerId);
    if (!stillValid) {
      _providerId = null;
    }
  }

  AgentSummary? get _selectedAgentSummary {
    for (final agent in _agentOptions) {
      if (agent.id == _agent) {
        return agent;
      }
    }
    return null;
  }

  bool get _selectedAgentInstalled => _selectedAgentSummary?.installed ?? true;
  bool get _shouldShowAgentStatusCard =>
      !_selectedAgentInstalled ||
      _agentError?.trim().isNotEmpty == true ||
      _installingAgent;

  String _agentOptionLabel(BuildContext context, AgentSummary summary) {
    if (summary.installed) {
      return summary.label;
    }
    return '${summary.label} (${context.l10n.agentNotInstalledStatus})';
  }

  void _normalizeSelectedAgent() {
    if (_agentOptions.isEmpty) {
      return;
    }
    final selectableAgents = _agentOptions.where((agent) => agent.selectable);
    final installedAgents = selectableAgents.where((agent) => agent.installed);
    final candidates =
        widget.selectionTitle != null && installedAgents.isNotEmpty
            ? installedAgents
            : selectableAgents.isNotEmpty
                ? selectableAgents
                : _agentOptions;
    final exists = candidates.any((agent) => agent.id == _agent);
    if (!exists) {
      _agent = candidates
          .firstWhere(
            (agent) => agent.defaultSelected,
            orElse: () => candidates.first,
          )
          .id;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadProviders();
    final cachedAgents = _client.peekAgents();
    final initialAgents = (cachedAgents != null && cachedAgents.isNotEmpty)
        ? cachedAgents
        : appSettingsController.settings.cachedAgents;
    if (initialAgents.isNotEmpty && widget.selectionTitle == null) {
      _agentOptions = initialAgents;
      _normalizeSelectedAgent();
      _normalizeProviderSelection();
      _loadingAgents = false;
    }
    _loadAgents(forceRefresh: true);
  }

  Future<void> _loadProviders() async {
    try {
      final providers = await _client.getModelProviders();
      if (!mounted) {
        return;
      }
      setState(() {
        _allProviders =
            providers.where((provider) => provider.enabled).toList();
        _loadingProviders = false;
        _normalizeProviderSelection();
      });
      unawaited(_loadModelsForSelectedProvider());
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loadingProviders = false;
      });
    }
  }

  Future<void> _loadModelsForSelectedProvider() async {
    final providerId = _providerId;
    final provider =
        _providers.where((candidate) => candidate.id == providerId).firstOrNull;
    if (provider != null && _acpProviders.contains(provider)) {
      setState(() {
        _providerModels = [if (provider.model case final model?) model];
        if (!_providerModels.contains(_model)) _model = null;
        _loadingModels = false;
      });
      return;
    }
    if (provider == null || isAutoProviderId(providerId)) {
      if (mounted) {
        setState(() {
          _providerModels = const [];
          _model = null;
          _loadingModels = false;
        });
      }
      return;
    }
    setState(() {
      _loadingModels = true;
    });
    try {
      final fetchedModels = await _client.getProviderModels(provider);
      if (!mounted || _providerId != providerId) {
        return;
      }
      setState(() {
        _providerModels = {
          ...fetchedModels,
          if (widget.selectionTitle == null && provider.model != null)
            provider.model!,
        }.toList()
          ..sort();
        if (!_providerModels.contains(_model)) {
          _model = null;
        }
        _loadingModels = false;
      });
    } catch (_) {
      if (!mounted || _providerId != providerId) {
        return;
      }
      setState(() {
        _providerModels =
            widget.selectionTitle != null || provider.model == null
                ? const []
                : [provider.model!];
        if (!_providerModels.contains(_model)) {
          _model = null;
        }
        _loadingModels = false;
      });
    }
  }

  Future<void> _loadAgents({bool forceRefresh = false}) async {
    try {
      final agents = await _client.listAgents(forceRefresh: forceRefresh);
      if (!mounted) {
        return;
      }
      setState(() {
        _agentOptions = agents;
        _normalizeSelectedAgent();
        _normalizeProviderSelection();
        _loadingAgents = false;
      });
      _persistCachedAgents(agents);
      if (agents.any((agent) => agent.descriptor.engineId == 'acp')) {
        await _loadAcpProviders();
      } else {
        setState(() => _loadingAcpProviders = false);
      }
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loadingAgents = false;
      });
    }
  }

  Future<void> _loadAcpProviders() async {
    List<ModelProviderConfig> providers;
    try {
      providers = await _client.getAcpAgentProviders();
    } catch (_) {
      providers = const [];
    }
    if (!mounted) return;
    setState(() {
      _acpProviders = providers;
      _loadingAcpProviders = false;
      _normalizeProviderSelection();
    });
    if (_engine == 'acp') unawaited(_loadModelsForSelectedProvider());
  }

  Future<void> _installSelectedAgent() async {
    final selectedAgentId = _selectedAgentSummary?.id ?? _agent;
    setState(() {
      _installingAgent = true;
      _agentError = null;
    });
    try {
      final result = await _client.installAgent(selectedAgentId);
      if (!mounted) {
        return;
      }
      setState(() {
        _installingAgent = false;
        final updatedAgents = [
          for (final agent in _agentOptions)
            if (agent.id == selectedAgentId)
              AgentSummary(
                descriptor: agent.descriptor,
                installed: result.success,
                installHint: agent.installHint,
                installedPath:
                    result.success ? result.installedPath : agent.installedPath,
              )
            else
              agent,
        ];
        _agentOptions = updatedAgents;
        _agentError = result.success ? null : result.message;
        _normalizeProviderSelection();
        if (result.success) {
          _persistCachedAgents(updatedAgents);
        }
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _installingAgent = false;
        _agentError = '$error';
      });
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_submittingSelection) return;
    final title = _titleController.text.trim();
    final CreateSessionDialogResult result = (
      title.isEmpty ? null : title,
      _agent,
      _providerId ??
          (_engine == 'acp' && _acpProviders.isNotEmpty
              ? autoProviderId
              : null),
      _model,
      _supportsEffort ? _effort : null,
    );
    if (widget.onConfirmSelection case final save?) {
      final failure = context.l10n.settingsDiagnosticSaveError;
      setState(() {
        _submittingSelection = true;
        _selectionError = null;
      });
      String? error;
      try {
        error = await save(result);
      } catch (_) {
        error = failure;
      }
      if (!mounted) return;
      if (error != null) {
        setState(() {
          _submittingSelection = false;
          _selectionError = error;
        });
        return;
      }
    }
    if (mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return PopScope(
      canPop: !_submittingSelection,
      child: AlertDialog(
        backgroundColor: AppColors.panelFor(brightness),
        scrollable: true,
        title: Text(widget.selectionTitle ??
            (widget.draftSettings
                ? '${context.l10n.agentLabel} / ${context.l10n.modelSessionLabel}'
                : context.l10n.newSession)),
        content: ExcludeFocus(
          excluding: _submittingSelection,
          child: IgnorePointer(
            ignoring: _submittingSelection,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.selectionHint case final hint?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.stack),
                    child: Text(hint),
                  ),
                if (widget.selectionTitle == null)
                  TextField(
                    controller: _titleController,
                    decoration: InputDecoration(
                      labelText: context.l10n.sessionTitleOptional,
                    ),
                  ),
                const SizedBox(height: AppSpacing.stack),
                DropdownButtonFormField<String>(
                  initialValue: _agentOptions.any(
                          (agent) => agent.id == _agent && agent.selectable)
                      ? _agent
                      : null,
                  items: _agentOptions
                      .where((agent) => agent.selectable)
                      .map(
                        (agent) => DropdownMenuItem(
                          value: agent.id,
                          child: Text(_agentOptionLabel(context, agent)),
                        ),
                      )
                      .toList(),
                  onChanged: _loadingAgents
                      ? null
                      : (value) {
                          if (value == null) {
                            return;
                          }
                          setState(() {
                            _agent = value;
                            _effort = null;
                            _agentError = null;
                            _normalizeProviderSelection();
                            _model = null;
                          });
                          unawaited(_loadModelsForSelectedProvider());
                        },
                  decoration:
                      InputDecoration(labelText: context.l10n.agentLabel),
                ),
                if (_loadingAgents) ...[
                  const SizedBox(height: AppSpacing.compact),
                  const LinearProgressIndicator(minHeight: 2),
                ] else if (_selectedAgentSummary case final summary?) ...[
                  if (_shouldShowAgentStatusCard) ...[
                    const SizedBox(height: AppSpacing.compact),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.block),
                      decoration: BoxDecoration(
                        color: _selectedAgentInstalled
                            ? Colors.green.withValues(alpha: 0.08)
                            : Colors.orange.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: _selectedAgentInstalled
                              ? Colors.green.withValues(alpha: 0.24)
                              : Colors.orange.withValues(alpha: 0.24),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!_selectedAgentInstalled)
                            Text(
                              context.l10n.agentNotInstalledStatus,
                              key: const Key('agent-install-status-label'),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          if (!_selectedAgentInstalled &&
                              summary.installHint.trim().isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.micro),
                            Text(
                              summary.installHint,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                          if (_agentError?.trim().isNotEmpty == true) ...[
                            const SizedBox(height: AppSpacing.micro),
                            Text(
                              _agentError!,
                              key: const Key('agent-install-error'),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
                if (widget.draftSettings && _supportsEffort) ...[
                  const SizedBox(height: AppSpacing.stack),
                  DropdownButtonFormField<ReasoningEffort?>(
                    key: const Key('first-work-reasoning'),
                    initialValue: _effort,
                    decoration: InputDecoration(
                        labelText: context.l10n.reasoningEffortSessionLabel,
                        helperText: Localizations.localeOf(context)
                                    .languageCode ==
                                'zh'
                            ? '用于本会话，发送后仍可调整。'
                            : 'Applies to this conversation. You can change it later.'),
                    items: [
                      DropdownMenuItem(
                          value: null,
                          child: Text(context.l10n.reasoningEffortDefault)),
                      for (final effort in selectableReasoningEfforts)
                        DropdownMenuItem(
                            value: effort,
                            child: Text(switch (effort) {
                              ReasoningEffort.low =>
                                context.l10n.reasoningEffortLow,
                              ReasoningEffort.medium =>
                                context.l10n.reasoningEffortMedium,
                              ReasoningEffort.high =>
                                context.l10n.reasoningEffortHigh,
                              ReasoningEffort.xhigh =>
                                context.l10n.reasoningEffortXhigh,
                              ReasoningEffort.max =>
                                context.l10n.reasoningEffortMax,
                            })),
                    ],
                    onChanged: (effort) => setState(() => _effort = effort),
                  ),
                ],
                if (!_loadingProviders &&
                    (_engine != 'acp' || !_loadingAcpProviders)) ...[
                  const SizedBox(height: AppSpacing.stack),
                  if (!_fixedAcpProvider)
                    DropdownButtonFormField<String>(
                      key: const Key('new-session-provider-selector'),
                      initialValue: _selectedProviderValue,
                      items: [
                        if (_providers.isNotEmpty)
                          DropdownMenuItem(
                            value: _autoProviderValue,
                            child: Text(context.l10n.providerAuto),
                          ),
                        ..._providers.map(
                          (p) => DropdownMenuItem(
                            value: p.id,
                            child: Text(p.name),
                          ),
                        ),
                        DropdownMenuItem(
                          value: _defaultProviderValue,
                          child: Text(context.l10n.providerDefault),
                        ),
                      ],
                      onChanged: (value) {
                        setState(() {
                          _providerId = switch (value) {
                            _autoProviderValue => autoProviderId,
                            _defaultProviderValue || null => null,
                            _ => value,
                          };
                          _model = null;
                        });
                        unawaited(_loadModelsForSelectedProvider());
                      },
                      decoration: InputDecoration(
                        labelText: context.l10n.providerSessionLabel,
                      ),
                    ),
                  const SizedBox(height: AppSpacing.stack),
                  DropdownButtonFormField<String?>(
                    key: const Key('new-session-model-selector'),
                    initialValue:
                        _providerModels.contains(_model) ? _model : null,
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(context.l10n.modelDefault),
                      ),
                      ..._providerModels.map(
                        (model) => DropdownMenuItem<String?>(
                          value: model,
                          child: Text(model),
                        ),
                      ),
                    ],
                    onChanged: _loadingModels
                        ? null
                        : (value) {
                            setState(() {
                              _model = value;
                            });
                          },
                    decoration: InputDecoration(
                      labelText: context.l10n.modelSessionLabel,
                    ),
                  ),
                  if (_loadingModels) ...[
                    const SizedBox(height: AppSpacing.micro),
                    const LinearProgressIndicator(
                      key: Key('new-session-model-loading'),
                      minHeight: 2,
                    ),
                  ],
                ],
                if (_selectionError case final message?)
                  Semantics(liveRegion: true, child: Text(message)),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed:
                _submittingSelection ? null : () => Navigator.of(context).pop(),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            key: const Key('create-or-install-agent-button'),
            onPressed: _submittingSelection ||
                    _loadingAgents ||
                    (_engine == 'acp' && _loadingAcpProviders) ||
                    _installingAgent ||
                    (widget.selectionTitle != null &&
                        (_selectedAgentSummary?.selectable != true ||
                            _loadingProviders ||
                            _loadingModels ||
                            (_providerId != null &&
                                _engine != 'acp' &&
                                !isAutoProviderId(_providerId) &&
                                _model == null)))
                ? null
                : !_selectedAgentInstalled
                    ? _installSelectedAgent
                    : _confirm,
            child: Text(
              _submittingSelection
                  ? context.l10n.saving
                  : _installingAgent
                      ? context.l10n.installingAgent
                      : (_selectedAgentInstalled
                          ? (widget.selectionAction ??
                              (widget.draftSettings
                                  ? context.l10n.save
                                  : context.l10n.create))
                          : context.l10n.installAgent),
            ),
          ),
        ],
      ),
    );
  }
}
