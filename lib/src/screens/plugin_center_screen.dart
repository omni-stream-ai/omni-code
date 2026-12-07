import 'package:flutter/material.dart';

import '../agent_plugin_models.dart';
import '../app_routes.dart';
import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../models.dart';
import '../omni_plugin_models.dart';
import '../plugins/speech_plugin_models.dart';
import '../plugins/speech_plugin_registry.dart';
import '../responsive/app_responsive_layout.dart';
import '../shortcuts/desktop_shortcut_scope.dart';
import '../settings/app_settings.dart';
import '../theme/app_spacing.dart';
import '../widgets/agent_plugins_section.dart';
import '../widgets/agent_runtime_plugins_section.dart';
import '../widgets/app_page_header.dart';
import '../widgets/omni_plugin_settings_dialog.dart';
import '../widgets/plugin_list.dart';
import '../widgets/workspace_agent_panel.dart' show agentText;
import '../widgets/workspace_page_navigation.dart';
import 'pi_plugins_screen.dart';
import 'speech_settings_screen.dart';

class PluginCenterScreen extends StatefulWidget {
  const PluginCenterScreen({
    super.key,
    required this.client,
    this.registry,
  }) : _directoryCatalog = null;

  const PluginCenterScreen._directory({
    required this.client,
    required this.registry,
    required Future<List<SpeechPluginRepositoryIndex>> catalog,
  }) : _directoryCatalog = catalog;

  final BridgeClient client;
  final SpeechPluginRegistry? registry;
  final Future<List<SpeechPluginRepositoryIndex>>? _directoryCatalog;

  @override
  State<PluginCenterScreen> createState() => _PluginCenterScreenState();
}

enum _PluginTab {
  pi('Pi'),
  codex('Codex', PluginAgent.codex),
  claude('Claude Code', PluginAgent.claude);

  const _PluginTab(this.label, [this.agent]);
  final String label;
  final PluginAgent? agent;
}

enum _PluginCategory { all, voice, agent, design }

typedef _SpeechItem = ({
  String id,
  String title,
  String detail,
  bool installed,
  SpeechPluginRepositoryEntry? entry,
});
typedef _PluginMatch = ({String name, Widget row});

class _PluginCenterScreenState extends State<PluginCenterScreen> {
  static const _previewLimit = 5;
  static const _omniCode = 'Omni Code';

  SpeechPluginRegistry get _registry => widget.registry ?? speechPluginRegistry;
  bool get _directory => widget._directoryCatalog != null;
  bool get _searching => _search.text.trim().isNotEmpty;

  final _search = TextEditingController();
  final _scroll = ScrollController();
  late Future<List<SpeechPluginRepositoryIndex>> _speechCatalog;
  Future<List<PiPlugin>>? _piPlugins;
  Future<List<OmniPlugin>>? _omniPlugins;
  Future<BridgeComputerInfo>? _computer;
  Future<List<PiPlugin>> get _piCatalog =>
      _piPlugins ??= widget.client.getPiPlugins();
  late int _connectionRevision;
  Map<PluginAgent, AgentPluginManager> _managers = {};
  _PluginTab _tab = _PluginTab.pi;
  _PluginCategory _category = _PluginCategory.all;
  bool _openingInstaller = false;

  @override
  void initState() {
    super.initState();
    _speechCatalog =
        widget._directoryCatalog ?? _registry.fetchRepositoryIndexes();
    if (!_directory) {
      _loadBridge();
      widget.client.sessionCacheRevision.addListener(_connectionChanged);
      widget.client.omniPluginsRevision.addListener(_refreshOmniPlugins);
    }
  }

  @override
  void didUpdateWidget(covariant PluginCenterScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_directory && oldWidget.client != widget.client) {
      oldWidget.client.sessionCacheRevision.removeListener(_connectionChanged);
      oldWidget.client.omniPluginsRevision.removeListener(_refreshOmniPlugins);
      _loadBridge();
      widget.client.sessionCacheRevision.addListener(_connectionChanged);
      widget.client.omniPluginsRevision.addListener(_refreshOmniPlugins);
    }
    if (oldWidget.registry != widget.registry) {
      _speechCatalog = _registry.fetchRepositoryIndexes();
    }
  }

  @override
  void dispose() {
    if (!_directory) {
      widget.client.sessionCacheRevision.removeListener(_connectionChanged);
      widget.client.omniPluginsRevision.removeListener(_refreshOmniPlugins);
    }
    for (final manager in _managers.values) {
      manager.dispose();
    }
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _loadBridge() {
    _connectionRevision = widget.client.connectionRevision;
    _piPlugins = null;
    _omniPlugins = widget.client.getOmniPlugins();
    _computer = null;
    _openingInstaller = false;
    for (final manager in _managers.values) {
      manager.dispose();
    }
    _managers = {
      for (final agent in PluginAgent.values)
        agent: AgentPluginManager(client: widget.client, agent: agent),
    };
    if (_searching) {
      _loadSearchAgents();
    } else {
      _managers[_tab.agent]?.load();
    }
  }

  void _connectionChanged() {
    if (_connectionRevision != widget.client.connectionRevision) {
      setState(_loadBridge);
    }
  }

  void _loadSearchAgents() {
    for (final manager in _managers.values) {
      manager.load();
    }
  }

  void _searchChanged(String _) {
    if (!_directory && _searching) _loadSearchAgents();
    if (_scroll.hasClients && _scroll.offset != 0) _scroll.jumpTo(0);
    setState(() {});
  }

  void _clearSearch() {
    _search.clear();
    _searchChanged('');
  }

  void _refreshSpeech() {
    final catalog = _registry.fetchRepositoryIndexes();
    setState(() {
      _speechCatalog = catalog;
    });
  }

  void _refreshPi() {
    final plugins = widget.client.getPiPlugins();
    setState(() {
      _piPlugins = plugins;
    });
  }

  void _refreshOmniPlugins() {
    final catalog = widget.client.getOmniPlugins();
    setState(() {
      _omniPlugins = catalog;
    });
  }

  Future<void> _openOmniPlugin(OmniPlugin plugin) async {
    final client = widget.client;
    await showDialog<void>(
      context: context,
      builder: (_) => OmniPluginSettingsDialog(client: client, plugin: plugin),
    );
  }

  Widget _omniRow(BuildContext context, OmniPlugin plugin,
      {bool result = false}) {
    final detail = plugin.id == 'openpencil'
        ? agentText(context, '设计稿预览和设计技能', 'Design preview and design skills')
        : plugin.description;
    return PluginRow(
      icon: Icons.extension_outlined,
      title: plugin.name,
      detail: detail,
      source: result ? _omniCode : null,
      active: plugin.installed && plugin.enabled,
      status: !plugin.installed
          ? context.l10n.speechNotInstalled
          : plugin.enabled
              ? context.l10n.speechInstalled
              : context.l10n.pluginDisabled,
      onTap: () => _openOmniPlugin(plugin),
    );
  }

  Widget _omniSection(
      BuildContext context, AsyncSnapshot<List<OmniPlugin>> snapshot) {
    if (snapshot.hasError) {
      return _retryNotice(
        context,
        agentText(
            context, '无法读取 Omni Code 插件。', 'Could not load Omni Code plugins.'),
        _refreshOmniPlugins,
      );
    }
    final plugins = snapshot.data ?? const <OmniPlugin>[];
    if (plugins.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            agentText(context, '设计', 'Design'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.compact),
          PluginList(rows: [
            for (final plugin in plugins) _omniRow(context, plugin),
          ]),
        ],
      ),
    );
  }

  Future<void> _installPi() async {
    final client = widget.client;
    final revision = client.connectionRevision;
    bool isCurrent() =>
        widget.client == client && client.connectionRevision == revision;
    setState(() => _openingInstaller = true);
    try {
      final projects = await client.listProjects();
      if (!mounted || !isCurrent()) return;
      final reload = await showPiPluginInstaller(context,
          client: client, projects: projects);
      if (mounted && isCurrent() && reload) _refreshPi();
    } catch (error) {
      if (mounted && isCurrent()) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(context.l10n.piPluginOperationFailed('$error')),
        ));
      }
    } finally {
      if (mounted && isCurrent()) setState(() => _openingInstaller = false);
    }
  }

  Future<void> _openPi(PiPlugin plugin) async {
    final client = widget.client;
    final revision = client.connectionRevision;
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => PiPluginsScreen(client: client, pluginId: plugin.id),
    ));
    if (mounted &&
        client == widget.client &&
        client.connectionRevision == revision) {
      _refreshPi();
    }
  }

  void _openSpeech(_SpeechItem item) {
    Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => SpeechSettingsScreen(
        client: widget.client,
        speechPluginRegistry: _registry,
        pluginId: item.id,
        pluginEntry: item.entry,
      ),
    ));
  }

  void _openDirectory() {
    Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => PluginCenterScreen._directory(
        client: widget.client,
        registry: _registry,
        catalog: _speechCatalog,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final desktop =
        AppResponsiveLayout.isDesktopWidth(MediaQuery.sizeOf(context).width);
    final zenMode = DesktopShortcutScope.zenModeOf(context);
    final l10n = context.l10n;
    final title =
        _directory ? l10n.pluginCenterDirectory : l10n.pluginCenterTitle;
    return WorkspacePageNavigation(
      client: widget.client,
      activeRoute: AppRouteKind.plugins,
      child: Scaffold(
        appBar: desktop
            ? null
            : appPageHeader(
                context,
                title: Text(title),
                leading: _directory
                    ? null
                    : Builder(
                        builder: (context) => OpenNavigationButton(
                              onPressed: WorkspaceDrawerScope.maybeOf(context),
                            )),
              ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth:
                    AppSpacing.settingsDetailMaxWidth + 2 * AppSpacing.shell,
              ),
              child: FutureBuilder<List<SpeechPluginRepositoryIndex>>(
                future: _speechCatalog,
                builder: (context, snapshot) => ListenableBuilder(
                  listenable: appSettingsController,
                  builder: (context, _) {
                    final speech =
                        _speechItems(context, snapshot.data ?? const []);
                    return FutureBuilder<List<OmniPlugin>>(
                      key: _directory
                          ? null
                          : ValueKey((widget.client, _connectionRevision)),
                      future: _omniPlugins,
                      builder: (context, omniSnapshot) => ListView(
                        controller: _scroll,
                        padding: EdgeInsets.fromLTRB(
                          desktop ? AppSpacing.shell : AppSpacing.screenX,
                          desktop ? AppSpacing.shell : AppSpacing.stack,
                          desktop ? AppSpacing.shell : AppSpacing.screenX,
                          AppSpacing.section,
                        ),
                        children: [
                          if (desktop && !zenMode) ...[
                            if (_directory)
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: TextButton.icon(
                                  onPressed: () =>
                                      Navigator.of(context).maybePop(),
                                  icon: const Icon(Icons.chevron_left_rounded,
                                      size: 18),
                                  label: Text(l10n.pluginCenterBack),
                                ),
                              ),
                            Text(title,
                                style:
                                    Theme.of(context).textTheme.headlineMedium),
                            const SizedBox(height: AppSpacing.section),
                          ],
                          _searchField(context),
                          SizedBox(
                              height: _searching
                                  ? AppSpacing.section
                                  : AppSpacing.stack),
                          if (_searching) ...[
                            _agentRuntimeSection(
                              snapshot.data ?? const [],
                              searchResults: (runtimes) => _directory
                                  ? _directoryResults(
                                      context, speech, snapshot, runtimes)
                                  : _searchResults(
                                      speech, snapshot, omniSnapshot, runtimes),
                            ),
                          ] else ...[
                            _speechSection(context, speech, snapshot),
                            if (_category == _PluginCategory.all ||
                                _category == _PluginCategory.agent)
                              _agentRuntimeSection(snapshot.data ?? const []),
                            if (!_directory &&
                                (_category == _PluginCategory.all ||
                                    _category == _PluginCategory.design))
                              _omniSection(context, omniSnapshot),
                            if (!_directory &&
                                (_category == _PluginCategory.all ||
                                    _category == _PluginCategory.agent)) ...[
                              const SizedBox(height: AppSpacing.section),
                              _agentTabs(context, desktop),
                              const SizedBox(height: AppSpacing.block),
                              if (_tab.agent case final agent?)
                                AgentPluginsSection(
                                    manager: _managers[agent]!,
                                    host: _bridgeHost)
                              else
                                _piSection(context),
                            ],
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _agentRuntimeSection(
    List<SpeechPluginRepositoryIndex> indexes, {
    Widget Function(List<AgentRuntimePluginMatch>)? searchResults,
  }) {
    return AgentRuntimePluginsSection(
      key: ValueKey(
          ('agent-runtimes', widget.client, widget.client.connectionRevision)),
      client: widget.client,
      registry: _registry,
      indexes: indexes,
      query: _search.text,
      searchResults: searchResults,
    );
  }

  Widget _searchField(BuildContext context) {
    return TextField(
      key: const Key('plugin-center-search'),
      controller: _search,
      onChanged: _searchChanged,
      textInputAction: TextInputAction.search,
      decoration: pluginSearchDecoration(
        context,
        hint: context.l10n.agentPluginsSearch,
        clearButton: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: context.l10n.clearSearch,
                style: pluginIconButtonStyle(context),
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: _clearSearch,
              ),
      ),
    );
  }

  List<_SpeechItem> _speechItems(
      BuildContext context, List<SpeechPluginRepositoryIndex> indexes) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final installed = {
      for (final item in _registry.listInstalledSync()) item.manifest.id: item
    };
    final entries = <String, SpeechPluginRepositoryEntry>{};
    for (final entry in [
      ...builtInSpeechPluginRepositoryEntries,
      for (final index in indexes)
        ...index.plugins.where(
          (entry) => entry.capabilities.isNotEmpty || entry.type == 'speech',
        ),
    ]) {
      if (entry.id.isNotEmpty) entries.putIfAbsent(entry.id, () => entry);
    }
    final items = <_SpeechItem>[];
    for (final id in {...installed.keys, ...entries.keys}) {
      final entry = entries[id];
      final manifest = installed[id]?.manifest ?? entry?.builtInManifest;
      final capabilities = manifest?.capabilities ?? entry!.capabilities;
      if (capabilities.isEmpty) continue;
      items.add((
        id: id,
        title: manifest?.localizedName(locale) ?? entry!.localizedName(locale),
        detail: capabilities
            .map((capability) => switch (capability) {
                  SpeechPluginCapability.realtimeAsr =>
                    l10n.speechProfileRealtimeAsrTitle,
                  SpeechPluginCapability.batchAsr =>
                    l10n.speechProfileBatchAsrTitle,
                  SpeechPluginCapability.tts => l10n.speechProfileTtsTitle,
                })
            .join(' · '),
        entry: entry,
        installed: manifest != null,
      ));
    }
    return items;
  }

  Widget _speechRow(BuildContext context, _SpeechItem item,
      {bool result = false, bool compact = false}) {
    return PluginRow(
      icon: Icons.graphic_eq_rounded,
      title: item.title,
      detail: result ? item.detail : '$_omniCode · ${item.detail}',
      source: result ? _omniCode : null,
      active: item.installed,
      status: item.installed
          ? context.l10n.speechInstalled
          : context.l10n.speechNotInstalled,
      onTap: () => _openSpeech(item),
      compact: compact,
    );
  }

  Widget _speechSection(BuildContext context, List<_SpeechItem> items,
      AsyncSnapshot<List<SpeechPluginRepositoryIndex>> snapshot) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;
    final showAll = _directory || _category == _PluginCategory.voice;
    final showSpeech = _category == _PluginCategory.all ||
        _category == _PluginCategory.voice ||
        _directory;
    final limited = showSpeech && !showAll && items.length > _previewLimit;
    final visible = limited ? items.take(_previewLimit) : items;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.compact,
          children: [
            Wrap(
              spacing: AppSpacing.compact,
              children: [
                for (final (category, label) in [
                  (_PluginCategory.all, l10n.pluginCenterAll),
                  (_PluginCategory.voice, l10n.pluginCenterVoice),
                  (_PluginCategory.agent, agentText(context, 'Agent', 'Agent')),
                  (_PluginCategory.design, agentText(context, '设计', 'Design')),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _category == category,
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: StadiumBorder(
                      side: BorderSide(
                        color: _category == category
                            ? scheme.tertiary
                            : scheme.outlineVariant,
                      ),
                    ),
                    side: _category == category
                        ? BorderSide(color: scheme.tertiary)
                        : BorderSide(color: scheme.outlineVariant),
                    backgroundColor: scheme.surfaceContainer,
                    selectedColor: scheme.tertiaryContainer,
                    labelStyle: TextStyle(
                      fontSize: 13,
                      fontWeight: _category == category
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: _category == category
                          ? scheme.onTertiaryContainer
                          : scheme.onSurface,
                    ),
                    onSelected: (_) => setState(() => _category = category),
                  ),
              ],
            ),
            if (limited)
              TextButton(
                onPressed: _openDirectory,
                style: TextButton.styleFrom(
                  foregroundColor: accent,
                  textStyle: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(l10n.pluginCenterViewAll(items.length)),
                  const SizedBox(width: AppSpacing.micro),
                  const Icon(Icons.chevron_right_rounded, size: 16),
                ]),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.compact),
        if (showSpeech)
          PluginList(rows: [
            for (final item in visible)
              _speechRow(context, item,
                  compact: !showAll && visible.length == _previewLimit),
          ]),
        if (snapshot.connectionState != ConnectionState.done)
          const LinearProgressIndicator(),
        if (snapshot.hasError)
          _retryNotice(context, l10n.speechPluginCatalogFailed, _refreshSpeech),
      ],
    );
  }

  Widget _agentTabs(BuildContext context, bool desktop) {
    final scheme = Theme.of(context).colorScheme;
    final scrollable =
        desktop || MediaQuery.textScalerOf(context).scale(14) > 19;
    final accent = scheme.primary;
    return DefaultTabController(
      length: _PluginTab.values.length,
      initialIndex: _tab.index,
      child: TabBar(
        key: const Key('plugin-center-agent-tabs'),
        isScrollable: scrollable,
        tabAlignment: scrollable ? TabAlignment.start : TabAlignment.fill,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: scheme.outlineVariant,
        indicatorColor: accent,
        indicatorWeight: 3,
        labelColor: accent,
        unselectedLabelColor: scheme.onSurfaceVariant,
        labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        unselectedLabelStyle:
            const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        tabs: [
          for (final tab in _PluginTab.values)
            Tab(
                child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 36),
              child: Text(tab.label, textAlign: TextAlign.center),
            )),
        ],
        onTap: (index) {
          final target = _PluginTab.values[index];
          if (_tab == target) return;
          _managers[target.agent]?.load();
          setState(() => _tab = target);
        },
      ),
    );
  }

  Widget _piRow(BuildContext context, PiPlugin plugin, {bool result = false}) {
    final l10n = context.l10n;
    return PluginRow(
      icon: Icons.extension_outlined,
      title: plugin.name,
      source: result ? 'Pi' : null,
      detail: plugin.projectIds.isEmpty
          ? l10n.piPluginGlobal
          : l10n.piPluginSelectedProjects,
      active: plugin.enabled,
      status: plugin.enabled ? l10n.enabled : l10n.pluginDisabled,
      onTap: () => _openPi(plugin),
    );
  }

  Widget _bridgeHost(BuildContext context) {
    return FutureBuilder<BridgeComputerInfo>(
      key: ValueKey((widget.client, _connectionRevision)),
      future: _computer ??= widget.client.inspectComputer(),
      builder: (context, snapshot) {
        final theme = Theme.of(context);
        final name = snapshot.data?.name?.trim();
        return Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.desktop_windows_outlined,
              size: 14, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: AppSpacing.micro),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Text(
                name?.isNotEmpty == true
                    ? name!
                    : context.l10n.accountCurrentComputer,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall),
          ),
        ]);
      },
    );
  }

  Widget _piSection(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return FutureBuilder<List<PiPlugin>>(
      key: ValueKey((widget.client, _connectionRevision)),
      future: _piCatalog,
      builder: (context, snapshot) {
        final loading = snapshot.connectionState != ConnectionState.done;
        final plugins = snapshot.data;
        final empty = !loading && plugins?.isEmpty == true;
        final install = FilledButton.icon(
          key: const Key('plugin-center-install-pi'),
          style: pluginPrimaryButtonStyle(context),
          onPressed: loading || snapshot.hasError || _openingInstaller
              ? null
              : _installPi,
          icon: const Icon(Icons.add_rounded, size: 16),
          label: Text(l10n.piPluginAdd),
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
                  if (plugins != null)
                    Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!empty)
                            Text(
                                l10n.pluginCenterInstalledCount(plugins.length),
                                style: theme.textTheme.titleSmall?.copyWith(
                                    fontSize: 16, fontWeight: FontWeight.w600)),
                          _bridgeHost(context),
                        ]),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton.outlined(
                      tooltip: l10n.refresh,
                      style: pluginIconButtonStyle(context, outlined: true),
                      onPressed: loading ? null : _refreshPi,
                      icon: const Icon(Icons.refresh_rounded, size: 19),
                    ),
                    if (!empty) ...[
                      const SizedBox(width: AppSpacing.compact),
                      install,
                    ],
                  ]),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.stack),
            if (loading) const LinearProgressIndicator(),
            if (snapshot.hasError)
              Text(l10n.piPluginLoadFailed('${snapshot.error}'))
            else if (plugins != null)
              if (empty)
                PluginEmptyState(
                  icon: Icons.extension_outlined,
                  title: l10n.piPluginEmpty,
                  description: l10n.piPluginEmptyBody,
                  action: install,
                )
              else if (plugins.isNotEmpty) ...[
                PluginList(rows: [
                  for (final plugin in plugins) _piRow(context, plugin)
                ]),
                const SizedBox(height: AppSpacing.stack),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.info_outline,
                      size: 16, color: scheme.onSurfaceVariant),
                  const SizedBox(width: AppSpacing.compact),
                  Expanded(
                      child: Text(l10n.piPluginNextTurnHint,
                          style: theme.textTheme.bodySmall)),
                ]),
              ],
          ],
        );
      },
    );
  }

  bool Function(List<String?>) _matcher() {
    final words = _search.text.trim().toLowerCase().split(RegExp(r'\s+'));
    return (fields) {
      final terms = fields.whereType<String>().join(' ').toLowerCase();
      return words.every(terms.contains);
    };
  }

  Iterable<_PluginMatch> _speechMatches(BuildContext context,
      List<_SpeechItem> items, bool Function(List<String?>) matches) sync* {
    for (final item in items) {
      if (matches([
        item.title,
        item.detail,
        item.id,
        _omniCode,
        item.entry?.name,
        item.entry?.sourceName
      ])) {
        yield (name: item.title, row: _speechRow(context, item, result: true));
      }
    }
  }

  Widget _directoryResults(
      BuildContext context,
      List<_SpeechItem> items,
      AsyncSnapshot<List<SpeechPluginRepositoryIndex>> snapshot,
      List<AgentRuntimePluginMatch> runtimes) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _resultList(context,
            [..._speechMatches(context, items, _matcher()), ...runtimes],
            loading: snapshot.connectionState != ConnectionState.done,
            incomplete: snapshot.hasError),
        if (snapshot.hasError)
          _retryNotice(
              context, context.l10n.speechPluginCatalogFailed, _refreshSpeech),
      ],
    );
  }

  Widget _searchResults(
      List<_SpeechItem> speech,
      AsyncSnapshot<List<SpeechPluginRepositoryIndex>> speechSnapshot,
      AsyncSnapshot<List<OmniPlugin>> omniSnapshot,
      List<AgentRuntimePluginMatch> runtimes) {
    return FutureBuilder<List<PiPlugin>>(
      key: ValueKey((widget.client, _connectionRevision)),
      future: _piCatalog,
      builder: (context, piSnapshot) => ListenableBuilder(
        listenable: Listenable.merge(_managers.values),
        builder: (context, _) {
          final l10n = context.l10n;
          final matches = _matcher();
          final items = [
            ..._speechMatches(context, speech, matches),
            ...runtimes,
            for (final plugin in omniSnapshot.data ?? const <OmniPlugin>[])
              if (matches([
                plugin.name,
                plugin.id,
                plugin.description,
                _omniCode,
                for (final ext in plugin.previewExtensions) '.$ext',
              ]))
                (
                  name: plugin.name,
                  row: _omniRow(context, plugin, result: true)
                ),
            for (final plugin in piSnapshot.data ?? const <PiPlugin>[])
              if (matches([
                plugin.name,
                plugin.id,
                'Pi',
                plugin.version,
                plugin.source.value
              ]))
                (name: plugin.name, row: _piRow(context, plugin, result: true)),
            for (final manager in _managers.values)
              for (final plugin
                  in manager.snapshot.data?.plugins ?? const <AgentPlugin>[])
                if (matches([
                  plugin.name,
                  plugin.id,
                  manager.agent.label,
                  plugin.source,
                  plugin.version,
                  agentPluginScopeLabel(context, plugin)
                ]))
                  (
                    name: plugin.name,
                    row: AgentPluginRow(
                        manager: manager, plugin: plugin, showSource: true)
                  ),
          ];
          final loading =
              speechSnapshot.connectionState != ConnectionState.done ||
                  omniSnapshot.connectionState != ConnectionState.done ||
                  piSnapshot.connectionState != ConnectionState.done ||
                  _managers.values
                      .any((manager) => manager.loading || manager.changing);
          final unavailable = [
            if (speechSnapshot.hasError || omniSnapshot.hasError) _omniCode,
            if (piSnapshot.hasError) 'Pi',
            for (final manager in _managers.values)
              if (manager.snapshot.hasError ||
                  manager.snapshot.data?.partial == true ||
                  (!manager.loading && manager.snapshot.data == null))
                manager.agent.label,
          ];
          final retryable = speechSnapshot.hasError ||
              omniSnapshot.hasError ||
              piSnapshot.hasError ||
              _managers.values.any((manager) =>
                  manager.snapshot.hasError ||
                  manager.snapshot.data?.partial == true);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _resultList(context, items,
                  loading: loading, incomplete: unavailable.isNotEmpty),
              if (unavailable.isNotEmpty)
                _retryNotice(
                    context,
                    l10n.pluginCenterSearchIncomplete(unavailable.join(' · ')),
                    retryable
                        ? () {
                            if (speechSnapshot.hasError) _refreshSpeech();
                            if (omniSnapshot.hasError) _refreshOmniPlugins();
                            if (piSnapshot.hasError) _refreshPi();
                            for (final manager in _managers.values) {
                              if (manager.snapshot.hasError ||
                                  manager.snapshot.data?.partial == true) {
                                manager.refresh();
                              }
                            }
                          }
                        : null),
            ],
          );
        },
      ),
    );
  }

  Widget _resultList(BuildContext context, List<_PluginMatch> items,
      {required bool loading, required bool incomplete}) {
    items.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (loading) const LinearProgressIndicator(),
        if (items.isNotEmpty) ...[
          Text(l10n.pluginCenterResultCount(items.length),
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: AppSpacing.stack),
          PluginList(rows: [for (final item in items) item.row]),
        ] else if (!loading && !incomplete)
          PluginEmptyState(
            icon: Icons.search_rounded,
            title: l10n.noSearchResultsTitle,
            description: l10n.pluginCenterSearchEmptyBody,
            action: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: scheme.primary,
                backgroundColor: Colors.transparent,
                side: BorderSide(color: scheme.outlineVariant),
              ),
              onPressed: _clearSearch,
              child: Text(l10n.clearSearch),
            ),
          ),
      ],
    );
  }

  Widget _retryNotice(
      BuildContext context, String message, VoidCallback? retry) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.compact),
      child: Row(children: [
        Expanded(child: Text(message)),
        if (retry != null)
          TextButton(onPressed: retry, child: Text(context.l10n.retry)),
      ]),
    );
  }
}
