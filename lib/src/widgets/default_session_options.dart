import 'dart:async';

import 'package:flutter/material.dart';

import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../models.dart';
import '../settings/app_settings.dart';
import 'create_session_dialog.dart';

Future<DefaultSessionOptions?> pickDefaultSessionOptions(
  BuildContext context, {
  required BridgeClient client,
  DefaultSessionOptions? initial,
  required bool saveDefault,
  String? hint,
  Future<String?> Function(DefaultSessionOptions)? onSave,
}) async {
  final l10n = context.l10n;
  DefaultSessionOptions selectionFrom(CreateSessionDialogResult result) =>
      (agent: result.$2, provider: result.$3, model: result.$4);
  final result = await showDialog<CreateSessionDialogResult>(
    context: context,
    barrierDismissible: onSave == null,
    builder: (_) => CreateSessionDialog(
      client: client,
      draftSettings: true,
      initialAgent: initial?.agent,
      initialProviderId: initial?.provider,
      initialModel: initial?.model,
      selectionTitle: l10n.settingsDefaultSessionOptions,
      selectionAction: saveDefault ? l10n.save : l10n.settingsUseSessionOptions,
      selectionHint: hint,
      onConfirmSelection:
          onSave == null ? null : (result) => onSave(selectionFrom(result)),
    ),
  );
  if (result == null || result.$2.trim().isEmpty) return null;
  return selectionFrom(result);
}

Future<DefaultSessionOptions?> resolveNewSessionOptions(
  BuildContext context, {
  required BridgeClient client,
  required String projectId,
  CreateSessionDialogResult? explicitOptions,
  bool refreshAgents = false,
  bool useSuggestedAgent = false,
}) async {
  final settings = appSettingsController.settings;
  final revision = client.connectionRevision;
  final agents = (await client.listAgents(
    forceRefresh: refreshAgents || settings.defaultSessionOptions != null,
  ))
      .where((agent) => agent.selectable && agent.installed)
      .toList();
  if (!context.mounted || client.connectionRevision != revision) return null;

  final explicit = explicitOptions;
  final saved = settings.defaultSessionOptions;
  final projectProvider = settings.lastSelectedProviderByProject[projectId];
  final projectModel = settings.lastSelectedModelByProject[projectId];
  final suggestedAgent = (useSuggestedAgent
          ? agents
              .where((agent) => agent.id == settings.lastSelectedAgent)
              .firstOrNull
          : null) ??
      agents.where((agent) => agent.defaultSelected).firstOrNull ??
      agents.firstOrNull;
  final projectAgent = saved?.agent ??
      (settings.lastSelectedAgent.isNotEmpty
          ? settings.lastSelectedAgent
          : suggestedAgent?.id ?? '');
  final DefaultSessionOptions? preferred;
  if (explicit != null) {
    preferred = (agent: explicit.$2, provider: explicit.$3, model: explicit.$4);
  } else if ((projectProvider != null || projectModel != null) &&
      projectAgent.isNotEmpty) {
    preferred =
        (agent: projectAgent, provider: projectProvider, model: projectModel);
  } else {
    preferred = saved;
  }

  // A selection the user made for this project (or passed explicitly) is
  // trusted as-is; only the shared default has to pass model discovery again.
  final trusted = explicitOptions != null ||
      projectProvider != null ||
      projectModel != null;
  if (preferred != null && (trusted || await _isAvailable(client, agents, preferred))) {
    if (!context.mounted || client.connectionRevision != revision) return null;
    unawaited(appSettingsController
        .rememberSessionSelection(
          projectId,
          providerId: preferred.provider,
          model: preferred.model,
        )
        .catchError((Object _) {}));
    return preferred;
  }
  if (!context.mounted || client.connectionRevision != revision) return null;

  // Never block a new session on a picker. Fall back to the first compatible
  // provider for the chosen agent (already sorted by priority by the bridge)
  // and let the user adjust it from the session composer.
  final fallbackAgent =
      projectAgent.isNotEmpty ? projectAgent : suggestedAgent?.id ?? '';
  if (fallbackAgent.isEmpty) {
    return null;
  }
  final fallback = await _fallbackSessionChoice(
        client,
        agents: agents,
        agentId: fallbackAgent,
      ) ??
      (agent: fallbackAgent, provider: null, model: null);
  if (client.connectionRevision != revision) return null;
  unawaited(appSettingsController
      .rememberSessionSelection(
        projectId,
        providerId: fallback.provider,
        model: fallback.model,
      )
      .catchError((Object _) {}));
  return fallback;
}

Future<DefaultSessionOptions?> _fallbackSessionChoice(
  BridgeClient client, {
  required List<AgentSummary> agents,
  required String agentId,
}) async {
  final agent = agents.where((candidate) => candidate.id == agentId).firstOrNull;
  if (agent == null) return null;
  if (agent.descriptor.engineId == 'acp') {
    return (agent: agentId, provider: null, model: null);
  }
  List<ModelProviderConfig> providers;
  try {
    providers = (await client.getModelProviders())
        .where((provider) =>
            provider.enabled &&
            (agent.compatibleFormats.isEmpty ||
                agent.compatibleFormats.contains(provider.format)))
        .toList()
      ..sort((left, right) => left.priority.compareTo(right.priority));
  } catch (_) {
    providers = const [];
  }
  final provider = providers.firstOrNull;
  if (provider == null) {
    return (agent: agentId, provider: null, model: null);
  }
  return (agent: agentId, provider: provider.id, model: provider.model);
}

Future<bool> _isAvailable(
  BridgeClient client,
  List<AgentSummary> agents,
  DefaultSessionOptions choice,
) async {
  final agent = agents.where((agent) => agent.id == choice.agent).firstOrNull;
  if (agent == null) return false;

  final providerId = choice.provider;
  if (providerId == null ||
      providerId.isEmpty ||
      isAutoProviderId(providerId)) {
    return choice.model == null || choice.model!.isEmpty;
  }
  final isAcp = agent.descriptor.engineId == 'acp';
  final provider = (isAcp
          ? await client.getAcpAgentProviders()
          : await client.getModelProviders())
      .where((provider) =>
          provider.id == providerId &&
          provider.enabled &&
          (agent.compatibleFormats.isEmpty ||
              agent.compatibleFormats.contains(provider.format)))
      .firstOrNull;
  if (provider == null) return false;

  final model = choice.model;
  if (model == null || model.isEmpty) return true;
  if (isAcp) return provider.model == model;
  try {
    final models = client.peekProviderModels(provider) ??
        await client
            .getProviderModels(provider)
            .timeout(const Duration(milliseconds: 350));
    return models.contains(model);
  } on TimeoutException {
    return true;
  } catch (_) {
    return false;
  }
}
