import '../widgets/app_page_header.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../widgets/app_snack_bar.dart';
import '../app_routes.dart';
import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../models.dart';
import '../responsive/app_responsive_layout.dart';
import '../settings/app_settings.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';
import '../widgets/app_navigation_scaffold.dart';
import '../widgets/app_card.dart';
import '../widgets/new_session_flow.dart';
import '../../l10n/generated/app_localizations.dart';

Future<ModelProviderConfig?> showModelProviderEditor(
  BuildContext context, {
  BridgeClient? client,
  ModelProviderConfig? provider,
  String? title,
  String? saveLabel,
}) =>
    showDialog<ModelProviderConfig>(
      context: context,
      builder: (_) => _ProviderEditDialog(
        client: client ?? bridgeClient,
        provider: provider,
        title: title,
        saveLabel: saveLabel,
      ),
    );

class ModelProviderScreen extends StatefulWidget {
  const ModelProviderScreen({super.key, this.client});

  static const routeName = '/settings/model-providers';
  final BridgeClient? client;

  @override
  State<ModelProviderScreen> createState() => _ModelProviderScreenState();
}

class _ModelProviderScreenState extends State<ModelProviderScreen> {
  List<ModelProviderConfig> _providers = [];
  bool _loading = true;
  bool _saving = false;
  int? _loadedRevision;
  String? _error;
  BridgeClient get _client => widget.client ?? bridgeClient;
  bool get _canEdit =>
      mounted &&
      !_loading &&
      !_saving &&
      _error == null &&
      _client.compatibility.value?.isIncompatible != true &&
      _loadedRevision == _client.connectionRevision;

  Future<void> _cacheDesktopProviders(
      List<ModelProviderConfig> providers) async {
    if (kIsWeb ||
        !const [
          TargetPlatform.linux,
          TargetPlatform.macOS,
          TargetPlatform.windows
        ].contains(defaultTargetPlatform)) {
      return;
    }
    await appSettingsController.save(
      appSettingsController.settings.copyWith(localModelProviders: providers),
    );
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadProviders());
  }

  Future<void> _loadProviders() async {
    if (_saving) return;
    final revision = _client.connectionRevision;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final providers = await _client.getModelProviders();
      if (!mounted) return;
      if (revision != _client.connectionRevision) {
        unawaited(_loadProviders());
        return;
      }
      try {
        await _cacheDesktopProviders(providers);
      } catch (_) {
        // The connected Bridge remains usable if its offline cache cannot save.
      }
      if (!mounted) return;
      setState(() {
        _providers = providers;
        _loadedRevision = revision;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _saveProviders(List<ModelProviderConfig> next) async {
    if (!_canEdit) throw StateError('Provider settings are unavailable');
    final revision = _client.connectionRevision;
    setState(() => _saving = true);
    try {
      final remote = await _client.getModelProviders();
      if (!mounted || revision != _client.connectionRevision) {
        throw StateError("Provider connection changed");
      }
      if (!_sameProviders(remote, next)) {
        if (!_sameProviders(remote, _providers)) {
          throw StateError("Provider settings changed");
        }
        await _client.updateBridgeSettings(
          appSettingsController.settings,
          modelProviders: next,
        );
      }
      if (!mounted || revision != _client.connectionRevision) {
        throw StateError("Provider connection changed");
      }
      setState(() => _providers = next);
      try {
        await _cacheDesktopProviders(next);
      } catch (_) {
        // The Bridge has confirmed the write independently of this cache.
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool _sameProviders(
      List<ModelProviderConfig> first, List<ModelProviderConfig> second) {
    if (first.length != second.length) return false;
    final byId = {
      for (final provider in second) provider.id: provider.toJson()
    };
    return first.every(
      (provider) => mapEquals(provider.toJson(), byId[provider.id]),
    );
  }

  Future<void> _openEditor([int? index]) async {
    if (!_canEdit) return;
    final revision = _client.connectionRevision;
    final mobile = MediaQuery.sizeOf(context).width < 600;
    final editor = _ProviderEditDialog(
      client: _client,
      fullPage: mobile,
      provider: index == null ? null : _providers[index],
      onSave: (provider) async {
        if (revision != _client.connectionRevision) {
          throw StateError("Provider connection changed");
        }
        await _saveProviders([
          for (var i = 0; i < _providers.length; i++)
            i == index ? provider : _providers[i],
          if (index == null) provider,
        ]);
      },
    );
    if (mobile) {
      await Navigator.of(context).push<ModelProviderConfig>(
        MaterialPageRoute(builder: (_) => editor),
      );
    } else {
      await showDialog<ModelProviderConfig>(
        context: context,
        builder: (_) => editor,
      );
    }
  }

  Future<void> _deleteProvider(int index) async {
    if (!_canEdit) return;
    final revision = _client.connectionRevision;
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.deleteProvider),
        content: Text(_providers[index].name),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (!mounted ||
        confirmed != true ||
        revision != _client.connectionRevision) {
      return;
    }
    await _saveFromList([
      for (var i = 0; i < _providers.length; i++)
        if (i != index) _providers[i],
    ]);
  }

  void _toggleEnabled(int index, bool value) {
    unawaited(_saveFromList([
      for (var i = 0; i < _providers.length; i++)
        i == index ? _providers[i].copyWith(enabled: value) : _providers[i],
    ]));
  }

  void _onReorderItem(int oldIndex, int newIndex) {
    final reordered = [..._providers];
    reordered.insert(newIndex, reordered.removeAt(oldIndex));
    unawaited(_saveFromList([
      for (var i = 0; i < reordered.length; i++)
        reordered[i].copyWith(priority: i),
    ]));
  }

  Future<void> _saveFromList(List<ModelProviderConfig> next) async {
    try {
      await _saveProviders(next);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(
          isError: true,
          content: Text(context.l10n.settingsDiagnosticSaveError),
        ),
      );
    }
  }

  Future<void> _startNewSession() async {
    await startNewSessionFlow(context, client: _client);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final desktopSidebarCollapsed =
        appSettingsController.settings.desktopNavigationCollapsed;
    return AppNavigationScaffold(
      client: _client,
      activeRoute: AppRouteKind.settings,
      desktopBreakpoint: AppResponsiveLayout.desktopBreakpoint,
      desktopSidebarWidth: AppResponsiveLayout.desktopSidebarWidth,
      desktopSidebarCollapsedWidth:
          AppResponsiveLayout.desktopSidebarCollapsedWidth,
      desktopSidebarCollapsed: desktopSidebarCollapsed,
      onToggleDesktopSidebar: _toggleDesktopSidebarCollapsed,
      onNavigateHome: () => Navigator.of(context).popUntil(
        (route) => route.settings.name == AppRoutes.home || route.isFirst,
      ),
      onNavigateProjects: () =>
          Navigator.of(context).pushNamed(AppRoutes.projects),
      onNavigateSettings: () => Navigator.of(context).pop(),
      onOpenProject: (project) {
        Navigator.of(context).pushNamed(
          AppRoutes.project(project.id),
          arguments: project,
        );
      },
      onOpenSession: (session) {
        Navigator.of(context).pushNamed(
          AppRoutes.session(session.projectId, session.id),
          arguments: session,
        );
      },
      onNewSession: _startNewSession,
      onNewSessionForProject: (project) => startNewSessionFlow(
        context,
        client: _client,
        projectId: project.id,
      ),
      onNewSessionForSession: (session) => startNewSessionFlow(
        context,
        client: _client,
        projectId: session.projectId,
      ),
      agentLabelFor: bridgeClient.agentLabelFor,
      bodyBuilder: (context, useDesktop, _) {
        final header = appPageHeader(
          context,
          title: Text(l10n.modelProvidersSection),
          primary: false,
          desktopContentWidth: AppSpacing.settingsDetailMaxWidth,
          actions: [
            IconButton(
              tooltip: l10n.refresh,
              onPressed: _loading ? null : _loadProviders,
              icon: const Icon(Icons.refresh_rounded),
            ),
            if (!useDesktop)
              OpenNavigationButton(onPressed: Scaffold.of(context).openDrawer),
          ],
        );
        return Column(
          children: [
            SizedBox(height: header.preferredSize.height, child: header),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: AppSpacing.settingsDetailMaxWidth +
                        2 *
                            (useDesktop
                                ? AppSpacing.workspaceToolbarInset
                                : 20),
                  ),
                  child: ListView(
                    padding: EdgeInsets.symmetric(
                      horizontal:
                          useDesktop ? AppSpacing.workspaceToolbarInset : 20,
                      vertical: 20,
                    ),
                    children: [
                      Text(l10n.modelProvidersHelp,
                          style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: AppSpacing.block),
                      _buildProviderBody(context, l10n),
                      if (_providers.firstOrNull
                          case final defaultProvider?) ...[
                        const SizedBox(height: AppSpacing.section),
                        ListTile(
                          minTileHeight: 52,
                          contentPadding: EdgeInsets.zero,
                          title: Text(l10n.defaultLabel),
                          subtitle: Text([
                            defaultProvider.name,
                            if (defaultProvider.model case final model?
                                when model.isNotEmpty)
                              model,
                          ].join(' · ')),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.block),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: FilledButton.icon(
                          onPressed: _canEdit ? _openEditor : null,
                          icon: const Icon(Icons.add_rounded),
                          label: Text(l10n.addProvider),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.assistantActionFor(
                                Theme.of(context).brightness),
                            foregroundColor: AppColors.assistantActionOnFor(
                                Theme.of(context).brightness),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildProviderBody(BuildContext context, AppLocalizations l10n) {
    if (_loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.block),
          child: CircularProgressIndicator(),
        ),
      );
    }
    if (_error != null) {
      return _buildErrorState(context, l10n);
    }
    if (_providers.isEmpty) {
      return _buildEmptyState(context, l10n);
    }
    return _buildProviderList(context, l10n);
  }

  Widget _buildErrorState(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    return AppCard(
      padding: AppSpacing.cardPadding,
      child: Column(
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 32,
            color: AppColors.errorIconFor(theme.brightness),
          ),
          const SizedBox(height: AppSpacing.stack),
          Text(
            _error!,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.errorTextFor(theme.brightness),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.stack),
          TextButton(
            onPressed: _loadProviders,
            child: Text(l10n.retry),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleDesktopSidebarCollapsed() {
    return toggleDesktopNavigationCollapsed().then((_) {
      if (!mounted) {
        return;
      }
      setState(() {});
    });
  }

  Widget _buildEmptyState(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    return AppCard(
      padding: AppSpacing.cardPadding,
      child: Column(
        children: [
          Icon(
            Icons.dns_outlined,
            size: 32,
            color: theme.iconTheme.color?.withValues(alpha: 0.5),
          ),
          const SizedBox(height: AppSpacing.stack),
          Text(
            l10n.noProvidersYet,
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.micro),
          Text(
            l10n.noProvidersHelp,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.7),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildProviderList(BuildContext context, AppLocalizations l10n) {
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      itemCount: _providers.length,
      onReorderItem: _onReorderItem,
      itemBuilder: (context, index) {
        final provider = _providers[index];
        return _ProviderCard(
          key: ValueKey(provider.id),
          provider: provider,
          index: index,
          editable: _canEdit,
          onEdit: () => _openEditor(index),
          onDelete: () => _deleteProvider(index),
          onToggle: (value) => _toggleEnabled(index, value),
        );
      },
    );
  }
}

class _ProviderCard extends StatelessWidget {
  const _ProviderCard({
    super.key,
    required this.provider,
    required this.index,
    required this.editable,
    required this.onEdit,
    required this.onDelete,
    required this.onToggle,
  });

  final ModelProviderConfig provider;
  final int index;
  final bool editable;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      flat: true,
      margin: const EdgeInsets.only(bottom: AppSpacing.stackTight),
      padding: EdgeInsets.zero,
      child: ListTile(
        minTileHeight: 62,
        contentPadding: EdgeInsets.zero,
        leading: ReorderableDragStartListener(
          index: index,
          enabled: editable,
          child: Icon(
            Icons.drag_handle_rounded,
            color: theme.iconTheme.color?.withValues(alpha: 0.5),
          ),
        ),
        title: Text(
          provider.name,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: AppSpacing.micro),
            _FormatBadge(format: provider.format),
            const SizedBox(height: AppSpacing.micro),
            Text(
              provider.baseUrl,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.7),
              ),
              overflow: TextOverflow.ellipsis,
            ),
            if (provider.model != null && provider.model!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Model: ${provider.model}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.textTheme.bodySmall?.color
                        ?.withValues(alpha: 0.5),
                  ),
                ),
              ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Switch(
              value: provider.enabled,
              onChanged: editable ? onToggle : null,
            ),
            PopupMenuButton<String>(
              enabled: editable,
              onSelected: (value) {
                if (value == 'edit') onEdit();
                if (value == 'delete') onDelete();
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'edit',
                  child: Text(context.l10n.editProvider),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Text(
                    context.l10n.deleteProvider,
                    style: TextStyle(
                      color: AppColors.errorTextFor(theme.brightness),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        onTap: editable ? onEdit : null,
      ),
    );
  }
}

class _FormatBadge extends StatelessWidget {
  const _FormatBadge({required this.format});

  final ApiFormat format;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (format) {
      ApiFormat.anthropicMessages => AppColors.accentBlueFor(theme.brightness),
      ApiFormat.codex || ApiFormat.acp => AppColors.accentBlueFor(theme.brightness),
      ApiFormat.openaiCompatible =>
        theme.colorScheme.onSurface.withValues(alpha: 0.6),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        format.label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ProviderEditDialog extends StatefulWidget {
  const _ProviderEditDialog({
    required this.client,
    this.provider,
    this.title,
    this.saveLabel,
    this.onSave,
    this.fullPage = false,
  });

  final BridgeClient client;
  final ModelProviderConfig? provider;
  final String? title, saveLabel;
  final Future<void> Function(ModelProviderConfig)? onSave;
  final bool fullPage;

  @override
  State<_ProviderEditDialog> createState() => _ProviderEditDialogState();
}

class _ProviderEditDialogState extends State<_ProviderEditDialog> {
  final _formKey = GlobalKey<FormState>();
  final _urlFieldKey = GlobalKey<FormFieldState<String>>();
  late final TextEditingController _nameController;
  late final TextEditingController _baseUrlController;
  late final TextEditingController _apiKeyController;
  late final TextEditingController _modelController;
  late ApiFormat _format;
  late bool _enabled;
  late final String _providerId = widget.provider?.id ??
      'provider_${DateTime.now().microsecondsSinceEpoch}';
  bool _saving = false;
  bool _saveFailed = false;

  bool get _isEditing => widget.provider != null;

  @override
  void initState() {
    super.initState();
    final p = widget.provider;
    _nameController = TextEditingController(text: p?.name ?? '');
    _baseUrlController = TextEditingController(text: p?.baseUrl ?? '');
    _apiKeyController = TextEditingController(text: p?.apiKey ?? '');
    _modelController = TextEditingController(text: p?.model ?? '');
    _format = p?.format ?? ApiFormat.openaiCompatible;
    _enabled = p?.enabled ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _baseUrlController.dispose();
    _apiKeyController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  ModelProviderConfig _draft() => ModelProviderConfig(
        id: _providerId,
        name: _nameController.text.trim(),
        baseUrl: _baseUrlController.text.trim(),
        apiKey: _apiKeyController.text.trim(),
        model: _modelController.text.trim(),
        format: _format,
        enabled: _enabled,
        priority: widget.provider?.priority ?? 0,
      );

  Future<void> _pickModel() async {
    if (!_urlFieldKey.currentState!.validate()) return;
    final provider = _draft();
    final selected = await showDialog<String>(
      context: context,
      builder: (_) => _ProviderModelPicker(
        loadModels: () => widget.client
            .getProviderModels(provider)
            .timeout(const Duration(seconds: 12)),
      ),
    );
    if (mounted && selected != null) _modelController.text = selected;
  }

  Future<void> _submit() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final provider = _draft();
    if (widget.onSave case final save?) {
      setState(() {
        _saving = true;
        _saveFailed = false;
      });
      try {
        await save(provider);
      } catch (_) {
        if (mounted) {
          setState(() {
            _saving = false;
            _saveFailed = true;
          });
        }
        return;
      }
    }
    if (mounted) Navigator.of(context).pop(provider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final formValueTextStyle = theme.textTheme.bodyLarge?.copyWith(
      color: theme.colorScheme.onSurface,
      fontWeight: FontWeight.w400,
    );
    final screenWidth = MediaQuery.sizeOf(context).width;
    final dialogWidth = (screenWidth * 0.85).clamp(320.0, 400.0);
    final title = Text(
        widget.title ?? (_isEditing ? l10n.editProvider : l10n.addProvider));
    final fields = Form(
      key: _formKey,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_saveFailed && !widget.fullPage) ...[
              Text(l10n.settingsDiagnosticSaveError),
              const SizedBox(height: AppSpacing.stack),
            ],
            TextFormField(
              key: const Key('provider-editor-name'),
              controller: _nameController,
              readOnly: _saving,
              style: formValueTextStyle,
              decoration: InputDecoration(
                labelText: l10n.providerName,
                hintText: l10n.providerNameHint,
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return l10n.fieldRequired;
                }
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.stack),
            KeyedSubtree(
              key: const Key('provider-editor-url'),
              child: TextFormField(
                key: _urlFieldKey,
                controller: _baseUrlController,
                readOnly: _saving,
                style: formValueTextStyle,
                decoration: InputDecoration(
                  labelText: l10n.providerBaseUrl,
                  hintText: l10n.providerBaseUrlHint,
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return l10n.fieldRequired;
                  }
                  final uri = Uri.tryParse(value.trim());
                  if (uri == null ||
                      !['https', 'http'].contains(uri.scheme) ||
                      uri.host.isEmpty ||
                      uri.userInfo.isNotEmpty ||
                      uri.hasQuery ||
                      uri.hasFragment) {
                    return l10n.bridgeAgentInvalidUrl;
                  }
                  return null;
                },
              ),
            ),
            const SizedBox(height: AppSpacing.stack),
            TextFormField(
              key: const Key('provider-editor-key'),
              controller: _apiKeyController,
              readOnly: _saving,
              obscureText: true,
              style: formValueTextStyle,
              decoration: InputDecoration(
                labelText: l10n.providerApiKey,
              ),
            ),
            const SizedBox(height: AppSpacing.stack),
            DropdownButtonFormField<ApiFormat>(
              isExpanded: true,
              initialValue: _format,
              style: formValueTextStyle,
              decoration: InputDecoration(
                labelText: l10n.providerFormat,
              ),
              items: ApiFormat.values
                  .where((format) => format != ApiFormat.acp || format == _format)
                  .map(
                    (f) => DropdownMenuItem(
                      value: f,
                      child: Text(f.label),
                    ),
                  )
                  .toList(),
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() {
                          _format = value;
                        });
                      }
                    },
            ),
            const SizedBox(height: AppSpacing.stack),
            TextFormField(
              key: const Key('provider-editor-model'),
              controller: _modelController,
              readOnly: _saving,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? l10n.fieldRequired
                  : null,
              style: formValueTextStyle,
              decoration: InputDecoration(
                labelText: l10n.providerModel,
                hintText: l10n.providerModelHint,
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _saving ? null : _pickModel,
                icon: const Icon(Icons.list_rounded),
                label: Text(l10n.providerSelectModel),
              ),
            ),
            const SizedBox(height: AppSpacing.stack),
            SwitchListTile(
              value: _enabled,
              onChanged: _saving
                  ? null
                  : (value) {
                      setState(() {
                        _enabled = value;
                      });
                    },
              title: Text(l10n.providerEnabled),
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: EdgeInsets.zero,
            ),
          ],
        ),
      ),
    );
    final actions = <Widget>[
      TextButton(
        onPressed: _saving ? null : () => Navigator.of(context).pop(),
        child: Text(l10n.cancel),
      ),
      FilledButton(
        onPressed: _saving ? null : _submit,
        child: Text(_saving ? l10n.saving : widget.saveLabel ?? l10n.save),
      ),
    ];
    return Theme(
      data: AppTheme.settings(Theme.of(context)),
      child: PopScope(
        canPop: !_saving,
        child: widget.fullPage
            ? Scaffold(
                appBar: appPageHeader(context, title: title),
                body: SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: fields),
                            if (_saveFailed)
                              Semantics(
                                liveRegion: true,
                                child: Text(l10n.settingsDiagnosticSaveError),
                              ),
                            OverflowBar(
                              alignment: MainAxisAlignment.end,
                              spacing: 8,
                              children: actions,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              )
            : AlertDialog(
                title: title,
                content: SizedBox(width: dialogWidth, child: fields),
                actions: actions,
              ),
      ),
    );
  }
}

class _ProviderModelPicker extends StatefulWidget {
  const _ProviderModelPicker({required this.loadModels});

  final Future<List<String>> Function() loadModels;

  @override
  State<_ProviderModelPicker> createState() => _ProviderModelPickerState();
}

class _ProviderModelPickerState extends State<_ProviderModelPicker> {
  late final _models = Future.sync(widget.loadModels);
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.providerSelectModel),
      content: SizedBox(
        width: 360,
        child: FutureBuilder<List<String>>(
          future: _models,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return LinearProgressIndicator(
                semanticsLabel: l10n.loadingApprovalModels,
              );
            }
            if (snapshot.hasError) return Text(l10n.providerModelsLoadFailed);
            final models = snapshot.data!;
            if (models.isEmpty) return Text(l10n.providerModelsEmpty);
            final matches = models
                .where((model) => model.toLowerCase().contains(_query))
                .toList();
            return SizedBox(
              height: 280,
              child: Column(
                children: [
                  TextField(
                    decoration: InputDecoration(
                      labelText: l10n.providerSearchModels,
                      prefixIcon: const Icon(Icons.search),
                    ),
                    onChanged: (value) =>
                        setState(() => _query = value.trim().toLowerCase()),
                  ),
                  Expanded(
                    child: matches.isEmpty
                        ? Center(child: Text(l10n.providerModelsNoMatches))
                        : ListView.builder(
                            itemCount: matches.length,
                            itemBuilder: (context, index) {
                              final model = matches[index];
                              return ListTile(
                                title: Text(model),
                                onTap: () => Navigator.of(context).pop(model),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
      ],
    );
  }
}
