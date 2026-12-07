import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../agent_plugin_models.dart';
import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'app_snack_bar.dart';
import 'plugin_list.dart';

class AgentPluginManager extends ChangeNotifier {
  AgentPluginManager({required this.client, required this.agent, this.runtimePluginId})
      : _revision = client.connectionRevision;

  final BridgeClient client;
  final PluginAgent agent;
  final String? runtimePluginId;
  final int _revision;

  AsyncSnapshot<AgentPluginCatalog?> _snapshot = const AsyncSnapshot.nothing();
  bool _changing = false;
  bool _disposed = false;
  int _loadId = 0;

  AsyncSnapshot<AgentPluginCatalog?> get snapshot => _snapshot;
  bool get changing => _changing;
  bool get loading => snapshot.connectionState != ConnectionState.done;
  bool get _current => !_disposed && client.connectionRevision == _revision;

  void load() {
    if (snapshot.connectionState == ConnectionState.none) refresh();
  }

  Future<void> refresh() async {
    if (!_current) return;
    final loadId = ++_loadId;
    _snapshot = snapshot.inState(ConnectionState.waiting);
    notifyListeners();
    try {
      final catalog = await client.getAgentPlugins(agent, runtimePluginId: runtimePluginId);
      if (!_current || loadId != _loadId) return;
      _snapshot = AsyncSnapshot.withData(ConnectionState.done, catalog);
    } catch (error, stack) {
      if (!_current || loadId != _loadId) return;
      _snapshot = AsyncSnapshot.withError(ConnectionState.done, error, stack);
    }
    notifyListeners();
  }

  Future<void> browse(BuildContext context) async {
    if (!_current || changing) return;
    final catalog = client.getAgentPlugins(agent, available: true, runtimePluginId: runtimePluginId);
    final plugin = await showDialog<AgentPlugin>(
      context: context,
      builder: (_) => _MarketplaceDialog(
        agent: agent,
        catalog: catalog,
      ),
    );
    if (context.mounted && plugin != null) {
      await apply(context, plugin, AgentPluginAction.install);
    }
  }

  Future<void> apply(BuildContext context, AgentPlugin plugin,
      AgentPluginAction action) async {
    if (!_current || changing) return;
    final l10n = context.l10n;
    if (action == AgentPluginAction.install ||
        action == AgentPluginAction.uninstall ||
        action == AgentPluginAction.update) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(_actionLabel(context, action)),
          content: Text(l10n.agentPluginConfirm(plugin.id, agent.label)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l10n.cancel)),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(_actionLabel(context, action)),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    if (!context.mounted || !_current || changing) return;
    _changing = true;
    notifyListeners();
    try {
      final needsAuth =
          await client.changeAgentPlugin(agent, plugin.id, action, runtimePluginId: runtimePluginId);
      if (needsAuth && context.mounted && _current) {
        ScaffoldMessenger.of(context).showSnackBar(AppSnackBar(
          content: Text(l10n.agentPluginNeedsAuth(agent.label)),
        ));
      }
    } catch (error) {
      if (context.mounted && _current) {
        ScaffoldMessenger.of(context).showSnackBar(AppSnackBar(
          isError: true,
          content: Text(l10n.agentPluginRequestFailed('$error')),
        ));
      }
    } finally {
      if (_current) {
        _changing = false;
        await refresh();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class AgentPluginsSection extends StatelessWidget {
  const AgentPluginsSection({super.key, required this.manager, this.host});

  final AgentPluginManager manager;
  final WidgetBuilder? host;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: manager,
      builder: (context, _) {
        final l10n = context.l10n;
        final snapshot = manager.snapshot;
        final catalog = snapshot.data;
        final locked = manager.changing || manager.loading;
        final empty = !manager.loading &&
            catalog != null &&
            !catalog.partial &&
            catalog.plugins.isEmpty;
        final browse = FilledButton.icon(
          style: pluginPrimaryButtonStyle(context),
          onPressed:
              !locked && catalog != null ? () => manager.browse(context) : null,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(l10n.agentPluginsBrowse),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.compact,
                runSpacing: AppSpacing.compact,
                children: [
                  if (catalog != null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!empty)
                          Text(
                              l10n.pluginCenterInstalledCount(
                                  catalog.plugins.length),
                              style: Theme.of(context).textTheme.titleSmall),
                        if (host case final builder?) builder(context),
                      ],
                    ),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton.outlined(
                      tooltip: l10n.refresh,
                      style: pluginIconButtonStyle(context, outlined: true),
                      onPressed: locked ? null : manager.refresh,
                      icon: const Icon(Icons.refresh_rounded, size: 19),
                    ),
                    if (!empty) ...[
                      const SizedBox(width: AppSpacing.compact),
                      browse,
                    ],
                  ]),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.stack),
            if (locked) const LinearProgressIndicator(),
            if (snapshot.hasError)
              Text(l10n.agentPluginRequestFailed('${snapshot.error}'))
            else if (!manager.loading && catalog == null)
              Text(l10n.agentPluginsUnsupported)
            else if (catalog != null) ...[
              if (catalog.partial) ...[
                Text(l10n.agentPluginsPartial),
                const SizedBox(height: AppSpacing.compact),
              ],
              if (empty)
                PluginEmptyState(
                  icon: Icons.extension_outlined,
                  title: l10n.agentPluginsEmpty,
                  description: l10n.agentPluginsEmptyBody,
                  action: browse,
                )
              else if (catalog.plugins.isNotEmpty)
                PluginList(rows: [
                  for (final item in catalog.plugins)
                    AgentPluginRow(manager: manager, plugin: item),
                ]),
            ],
          ],
        );
      },
    );
  }
}

String agentPluginScopeLabel(BuildContext context, AgentPlugin plugin) =>
    switch (plugin.scope) {
      'user' => context.l10n.agentPluginUserScope,
      'project' => context.l10n.agentPluginProjectScope,
      'local' => context.l10n.agentPluginLocalScope,
      _ => context.l10n.agentPluginManagedScope,
    };

class AgentPluginRow extends StatelessWidget {
  const AgentPluginRow(
      {super.key,
      required this.manager,
      required this.plugin,
      this.showSource = false});

  final AgentPluginManager manager;
  final AgentPlugin plugin;
  final bool showSource;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final brightness = Theme.of(context).brightness;
    final actions = plugin.actions;
    final scope = agentPluginScopeLabel(context, plugin);
    return PluginRow(
      icon: Icons.extension_outlined,
      title: plugin.name,
      source: showSource ? manager.agent.label : null,
      detail: showSource
          ? scope
          : [
              plugin.source,
              if (plugin.version case final version? when version.isNotEmpty)
                version,
              scope,
            ].join(' · '),
      status: switch (plugin.enabled) {
        true => l10n.enabled,
        false => l10n.pluginDisabled,
        null => l10n.speechInstalled,
      },
      active: plugin.enabled != false,
      action: actions.isEmpty
          ? null
          : PopupMenuButton<AgentPluginAction>(
              key: ValueKey((manager.agent, plugin.id, plugin.scope)),
              enabled: !manager.changing && !manager.loading,
              tooltip: l10n.more,
              icon: const Icon(Icons.more_horiz_rounded),
              iconSize: 18,
              style: pluginIconButtonStyle(context),
              color: AppColors.boardFor(brightness),
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              constraints: const BoxConstraints(minWidth: 168, maxWidth: 256),
              position: PopupMenuPosition.under,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSpacing.radiusTile),
                side: BorderSide(
                    color: AppColors.workspaceDividerFor(brightness)),
              ),
              onSelected: (action) => manager.apply(context, plugin, action),
              itemBuilder: (context) => [
                for (final action in actions)
                  PopupMenuItem(
                    value: action,
                    height: 38,
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.tileX),
                    child: _AgentPluginMenuLabel(action: action),
                  ),
              ],
            ),
    );
  }
}

class _AgentPluginMenuLabel extends StatelessWidget {
  const _AgentPluginMenuLabel({required this.action});

  final AgentPluginAction action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = action == AgentPluginAction.uninstall
        ? theme.colorScheme.error
        : theme.colorScheme.onSurface;
    final icon = switch (action) {
      AgentPluginAction.install => Icons.add_rounded,
      AgentPluginAction.enable => Icons.toggle_on_outlined,
      AgentPluginAction.disable => Icons.toggle_off_outlined,
      AgentPluginAction.update => Icons.arrow_circle_up_outlined,
      AgentPluginAction.uninstall => Icons.delete_outline_rounded,
    };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 16, color: color),
      const SizedBox(width: AppSpacing.fieldGap),
      Flexible(
          child: Text(_actionLabel(context, action),
              style: TextStyle(color: color))),
    ]);
  }
}

String _actionLabel(BuildContext context, AgentPluginAction action) =>
    switch (action) {
      AgentPluginAction.install => context.l10n.install,
      AgentPluginAction.enable => context.l10n.agentPluginEnable,
      AgentPluginAction.disable => context.l10n.agentPluginDisable,
      AgentPluginAction.update => context.l10n.agentPluginUpdate,
      AgentPluginAction.uninstall => context.l10n.uninstall,
    };

class _MarketplaceDialog extends StatefulWidget {
  const _MarketplaceDialog({required this.agent, required this.catalog});

  final PluginAgent agent;
  final Future<AgentPluginCatalog?> catalog;

  @override
  State<_MarketplaceDialog> createState() => _MarketplaceDialogState();
}

class _MarketplaceDialogState extends State<_MarketplaceDialog> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _search.clear();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final brightness = Theme.of(context).brightness;
    final maxHeight = math.min(440.0, MediaQuery.sizeOf(context).height * 0.56);
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      backgroundColor: AppColors.boardFor(brightness),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
        side: BorderSide(color: AppColors.workspaceDividerFor(brightness)),
      ),
      titlePadding: const EdgeInsetsDirectional.fromSTEB(18, 10, 10, 0),
      titleTextStyle: Theme.of(context).textTheme.titleLarge,
      title: Row(children: [
        Expanded(child: Text(l10n.agentPluginsTitle(widget.agent.label))),
        IconButton(
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          style: pluginIconButtonStyle(context),
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close_rounded, size: 18),
        ),
      ]),
      contentPadding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
      content: SizedBox(
        width: 444,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: pluginSearchDecoration(
                context,
                hint: l10n.agentPluginsMarketSearch,
                clearButton: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: l10n.clearSearch,
                        style: pluginIconButtonStyle(context),
                        onPressed: _clearSearch,
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
              ),
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
            ),
            const SizedBox(height: AppSpacing.stack),
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeight),
                child: FutureBuilder<AgentPluginCatalog?>(
                  future: widget.catalog,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: AppSpacing.blockPadding,
                        child: Center(
                            heightFactor: 1,
                            child: CircularProgressIndicator()),
                      );
                    }
                    if (snapshot.hasError) {
                      return SingleChildScrollView(
                          child: Text(l10n
                              .agentPluginRequestFailed('${snapshot.error}')));
                    }
                    final catalog = snapshot.data;
                    if (catalog == null) {
                      return SingleChildScrollView(
                          child: Text(l10n.agentPluginsUnsupported));
                    }
                    return _results(context, catalog);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _results(BuildContext context, AgentPluginCatalog catalog) {
    final l10n = context.l10n;
    final brightness = Theme.of(context).brightness;
    final plugins = catalog.plugins
        .where((plugin) =>
            !plugin.installed &&
            '${plugin.name} ${plugin.id} ${plugin.source}'
                .toLowerCase()
                .contains(_query))
        .toList(growable: false);
    final warning = catalog.partial ? Text(l10n.agentPluginsPartial) : null;
    if (plugins.isEmpty) {
      return SingleChildScrollView(
        child: warning ??
            PluginEmptyState(
              icon: _query.isEmpty
                  ? Icons.inventory_2_outlined
                  : Icons.search_rounded,
              title: _query.isEmpty
                  ? l10n.agentPluginsMarketEmpty
                  : l10n.agentPluginsNoAvailable,
              action: _query.isEmpty
                  ? null
                  : TextButton(
                      style: TextButton.styleFrom(
                          foregroundColor:
                              AppColors.assistantActionFor(brightness)),
                      onPressed: _clearSearch,
                      child: Text(l10n.clearSearch),
                    ),
            ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (warning != null) warning,
        Flexible(
          child: ListView.separated(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            itemCount: plugins.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) =>
                _marketplaceRow(context, plugins[index]),
          ),
        ),
      ],
    );
  }

  Widget _marketplaceRow(BuildContext context, AgentPlugin plugin) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final muted = AppColors.mutedSoftFor(brightness);
    final source = plugin.source.isEmpty ? plugin.id : plugin.source;
    return ListTile(
      minTileHeight: 64,
      contentPadding: EdgeInsets.zero,
      horizontalTitleGap: AppSpacing.fieldGap,
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: AppColors.panelFor(brightness),
          borderRadius: BorderRadius.circular(AppSpacing.radiusCapsule),
        ),
        child: Icon(Icons.extension_outlined, color: muted, size: 17),
      ),
      title: Text(plugin.name, style: theme.textTheme.titleSmall),
      subtitle: Text(
        plugin.canInstall
            ? source
            : '$source · ${l10n.agentPluginNativeManagement(widget.agent.label)}',
        style: theme.textTheme.bodySmall?.copyWith(color: muted),
      ),
      onTap: plugin.canInstall ? () => Navigator.pop(context, plugin) : null,
      trailing: plugin.canInstall
          ? OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.assistantActionFor(brightness),
                backgroundColor: Colors.transparent,
                padding:
                    const EdgeInsets.symmetric(horizontal: AppSpacing.tileX),
                side: BorderSide(
                    color: AppColors.workspaceDividerFor(brightness)),
              ),
              onPressed: () => Navigator.pop(context, plugin),
              child: Text(l10n.install),
            )
          : null,
    );
  }
}
