import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bridge_client.dart';
import '../models.dart';
import '../responsive/app_responsive_layout.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/anchored_overlay_panel.dart';
import '../widgets/app_page_header.dart';
import '../widgets/workspace_agent_panel.dart';
import '../widgets/workspace_page_navigation.dart';
import 'mcp_servers_screen.dart';
import 'plugin_center_screen.dart';

const _agents = {
  'codex': 'Codex',
  'claude_code': 'Claude Code',
  'open_code': 'OpenCode',
  'pi': 'Pi',
  'acp': 'ACP',
};

String _title(BuildContext context) =>
    agentText(context, 'Skill 与 MCP', 'Skills and MCP');

String _source(BuildContext context, String kind, [String? name]) =>
    switch (kind) {
      'global' => agentText(context, '全局', 'Global'),
      'project' => name == null || name.isEmpty
          ? agentText(context, '项目', 'Project')
          : name,
      'profile' => name == null ? 'Profile' : 'Profile · $name',
      'plugin' => name == null || name.isEmpty
          ? agentText(context, '插件', 'Plugin')
          : '${agentText(context, '插件', 'Plugin')} · $name',
      'runtime' => agentText(context, 'Agent 提供', 'Provided by agent'),
      _ => kind,
    };

List<Map<String, dynamic>> _rows(Object? json) =>
    (json as List? ?? const []).whereType<Map<String, dynamic>>().toList();

const _splitViewWidth = 940.0;
const _policySplitWidth = 760.0;

RoundedRectangleBorder _resourceBorder(ColorScheme colors) =>
    RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSpacing.radiusTile),
      side: BorderSide(color: AppColors.outlineFor(colors.brightness)),
    );

class AgentResourcesScreen extends StatefulWidget {
  const AgentResourcesScreen({super.key, required this.client});

  final BridgeClient client;

  @override
  State<AgentResourcesScreen> createState() => _AgentResourcesScreenState();
}

class _AgentResourcesScreenState extends State<AgentResourcesScreen> {
  // The workspace wraps the content in a drawer scope at narrow widths.
  final _contentKey = GlobalKey();
  late Future<Map<String, dynamic>> _load;
  String _search = '';
  String _sourceFilter = '';
  String? _project;
  String? _agent;
  String? _type;
  int? _selected;

  @override
  void initState() {
    super.initState();
    _load = widget.client.agentResourcesRequest();
  }

  void _refresh() =>
      setState(() => _load = widget.client.agentResourcesRequest());

  Future<void> _openMcp([Map<String, dynamic>? entry]) async {
    await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => McpServersScreen(
            client: widget.client,
            profileId: entry?['profile_id'] as String? ?? 'default',
            initialServer: entry?['name'] as String?)));
    if (mounted) _refresh();
  }

  Widget _addResource(BuildContext context, bool wide) => _ToolbarMenu(
        tooltip: agentText(context, '添加资源', 'Add resource'),
        onSelected: (kind) async {
          if (kind == 'mcp') {
            await _openMcp();
          } else {
            await Navigator.of(context).push<void>(MaterialPageRoute(
                builder: (_) => PluginCenterScreen(client: widget.client)));
            if (mounted) _refresh();
          }
        },
        itemBuilder: (context) => [
          const PopupMenuItem(value: 'mcp', child: Text('MCP · Codex')),
          PopupMenuItem(
              value: 'plugin',
              child: Text(agentText(
                  context, '从插件中心查找 Skill', 'Find skills in Plugin Center'))),
        ],
        filled: true,
        icon: Icons.add_rounded,
        label: wide ? agentText(context, '添加资源', 'Add resource') : null,
        dropdown: wide,
      );

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: WorkspacePageNavigation(
          client: widget.client,
          child: LayoutBuilder(
              key: _contentKey,
              builder: (context, constraints) {
                final windowWidth = MediaQuery.sizeOf(context).width;
                final desktop = AppResponsiveLayout.isDesktopWidth(windowWidth);
                final split = constraints.maxWidth >= _splitViewWidth;
                final inset =
                    AppResponsiveLayout.isWideDesktopWidth(windowWidth)
                        ? AppSpacing.shell
                        : desktop
                            ? AppSpacing.section
                            : AppSpacing.screenX;
                return Column(children: [
                  if (!desktop) _mobileHeader(context),
                  Expanded(
                      child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1156),
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: inset),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (desktop)
                              _desktopHeader(context)
                            else
                              const SizedBox(height: AppSpacing.stackTight),
                            _tabs(context),
                            Expanded(
                              child: FutureBuilder<Map<String, dynamic>>(
                                future: _load,
                                builder: (context, snapshot) {
                                  if (snapshot.hasError) {
                                    return _ResourceError(
                                        snapshot.error!, _refresh);
                                  }
                                  final data = snapshot.data;
                                  if (data == null) {
                                    return const Center(
                                        child: CircularProgressIndicator());
                                  }
                                  final projects = _rows(data['projects']);
                                  return TabBarView(children: [
                                    _inventory(_rows(data['entries']), projects,
                                        split),
                                    _ResourceDefaults(
                                        client: widget.client,
                                        projects: projects),
                                  ]);
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )),
                ]);
              }),
        ),
      );

  Widget _mobileHeader(BuildContext context) {
    final header = appPageHeader(
      context,
      title: Text(_title(context)),
      primary: false,
      actions: [_inventoryActions(context, desktop: false)],
    );
    return SizedBox(height: header.preferredSize.height, child: header);
  }

  Widget _desktopHeader(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final canGoBack = ModalRoute.of(context)?.impliesAppBarDismissal == true;
    return Padding(
      padding: const EdgeInsets.only(
          top: AppSpacing.block, bottom: AppSpacing.stack),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (canGoBack) ...[
          TextButton.icon(
            onPressed: () => Navigator.of(context).maybePop(),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 34),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsetsDirectional.only(end: 8),
              foregroundColor: AppColors.onSurfaceVariantFor(colors.brightness),
            ),
            icon: const Icon(Icons.chevron_left, size: 16),
            label: Text(agentText(context, 'Agent 与工具', 'Agents and tools')),
          ),
          const SizedBox(height: AppSpacing.compact),
        ],
        Row(children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                _title(context),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          _inventoryActions(context, desktop: true),
        ]),
      ]),
    );
  }

  Widget _inventoryActions(BuildContext context, {required bool desktop}) {
    final colors = Theme.of(context).colorScheme;
    final rescan = agentText(context, '重新扫描', 'Rescan');
    final tabs = DefaultTabController.of(context);
    return ListenableBuilder(
      listenable: tabs,
      builder: (context, child) => Visibility(
        visible: tabs.index == 0,
        maintainSize: true,
        maintainState: true,
        maintainAnimation: true,
        child: child!,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(width: 8),
        if (desktop)
          OutlinedButton.icon(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded, size: 17),
            label: Text(rescan),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 40),
              backgroundColor: colors.surface,
              foregroundColor: colors.onSurface,
              side: BorderSide(color: AppColors.outlineFor(colors.brightness)),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
          )
        else
          IconButton(
            onPressed: _refresh,
            style: pageHeaderButtonStyle(),
            icon: const Icon(Icons.refresh_rounded, size: 20),
            tooltip: rescan,
          ),
        const SizedBox(width: 8),
        _addResource(context, desktop),
      ]),
    );
  }

  Widget _tabs(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return TabBar(
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      indicatorSize: TabBarIndicatorSize.label,
      indicatorColor: colors.primary,
      labelColor: colors.brightness == Brightness.dark
          ? colors.primary
          : colors.onSurface,
      unselectedLabelColor: AppColors.onSurfaceVariantFor(colors.brightness),
      dividerColor: AppColors.outlineFor(colors.brightness),
      labelPadding:
          const EdgeInsetsDirectional.only(start: 22, end: AppSpacing.shell),
      tabs: [
        Tab(text: agentText(context, '资源清单', 'Inventory')),
        Tab(text: agentText(context, '默认配置', 'Defaults')),
      ],
    );
  }

  Widget _inventory(List<Map<String, dynamic>> all,
      List<Map<String, dynamic>> projects, bool desktop) {
    final entries = all.where((entry) {
      if (_sourceFilter.isNotEmpty && entry['source'] != _sourceFilter) {
        return false;
      }
      if (_sourceFilter == 'project' &&
          _project != null &&
          !_rows(entry['projects'])
              .any((project) => project['id'] == _project)) {
        return false;
      }
      if (_agent != null && !(entry['agents'] as List).contains(_agent)) {
        return false;
      }
      if (_type != null && entry['kind'] != _type) return false;
      final projectNames =
          _rows(entry['projects']).map((item) => item['name']).join(' ');
      return '${entry['name']} ${entry['description']} ${entry['source_name']} $projectNames'
          .toLowerCase()
          .contains(_search.trim().toLowerCase());
    }).toList();
    return Builder(builder: (context) {
      final colors = Theme.of(context).colorScheme;
      final detail =
          entries.where((entry) => entry['id'] == _selected).firstOrNull ??
              entries.firstOrNull;
      final filters = _filters(projects);
      return Padding(
        padding:
            const EdgeInsets.only(top: 16, bottom: AppSpacing.screenBottom),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (desktop)
            Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(width: 300, child: _searchField(context)),
                  ...filters,
                ])
          else ...[
            _searchField(context),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: filters),
          ],
          const SizedBox(height: 16),
          if (entries.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  agentText(context, '没有匹配的资源', 'No matching resources'),
                  style: TextStyle(
                      color: AppColors.onSurfaceVariantFor(colors.brightness)),
                ),
              ),
            )
          else
            Expanded(
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Material(
                    color: colors.surface,
                    shape: _resourceBorder(colors),
                    clipBehavior: Clip.antiAlias,
                    child: Padding(
                      padding: const EdgeInsets.all(1),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        if (desktop) _tableHeader(context),
                        Flexible(
                          child: ListView.separated(
                            key: const PageStorageKey(
                                'agent-resources-inventory'),
                            primary: false,
                            shrinkWrap: true,
                            padding: EdgeInsets.zero,
                            itemCount: entries.length,
                            itemBuilder: (context, index) {
                              final item = entries[index];
                              return _InventoryRow(
                                key: ValueKey(item['id']),
                                entry: item,
                                desktop: desktop,
                                selected: desktop && item == detail,
                                activeProject: _sourceFilter == 'project'
                                    ? _project
                                    : null,
                                onTap: () {
                                  if (desktop) {
                                    setState(
                                        () => _selected = item['id'] as int);
                                  } else {
                                    _openDetail(context, item);
                                  }
                                },
                              );
                            },
                            separatorBuilder: (_, index) =>
                                const Divider(height: 1),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
                if (desktop && detail != null) ...[
                  const SizedBox(width: AppSpacing.section),
                  SizedBox(
                    width: 316,
                    child: SingleChildScrollView(
                      key: ValueKey(detail['id']),
                      child: _ResourceDetails(
                        client: widget.client,
                        entry: detail,
                        activeProject: _project,
                        onMcp: () => _openMcp(detail),
                      ),
                    ),
                  ),
                ],
              ]),
            ),
        ]),
      );
    });
  }

  void _openDetail(BuildContext context, Map<String, dynamic> entry) {
    Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (context) => Scaffold(
        appBar: appPageHeader(
          context,
          title: Text(agentText(context, '资源详情', 'Resource details')),
        ),
        body: SafeArea(
          child: ListView(
            padding: AppSpacing.screenPadding,
            children: [
              _ResourceDetails(
                client: widget.client,
                entry: entry,
                activeProject: _project,
                onMcp: () => _openMcp(entry),
              ),
            ],
          ),
        ),
      ),
    ));
  }

  Widget _searchField(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
      borderSide: BorderSide(color: AppColors.outlineFor(colors.brightness)),
    );
    return TextField(
      key: const Key('agent-resources-search'),
      onChanged: (value) => setState(() => _search = value),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: colors.surface,
        border: border,
        enabledBorder: border,
        focusedBorder:
            border.copyWith(borderSide: BorderSide(color: colors.primary)),
        prefixIcon: Icon(Icons.search_rounded,
            size: 18, color: AppColors.onSurfaceVariantFor(colors.brightness)),
        prefixIconConstraints:
            const BoxConstraints(minWidth: 38, minHeight: 40),
        contentPadding:
            const EdgeInsetsDirectional.only(top: 10, bottom: 10, end: 12),
        hintStyle: theme.textTheme.bodyMedium
            ?.copyWith(color: AppColors.onSurfaceVariantFor(colors.brightness)),
        hintText: agentText(context, '搜索 Skill 或 MCP', 'Search skills or MCP'),
      ),
    );
  }

  List<Widget> _filters(List<Map<String, dynamic>> projects) => [
        _filter(
            value: _sourceFilter,
            values: {
              '': agentText(context, '全部来源', 'All sources'),
              for (final kind in ['global', 'project', 'profile', 'plugin'])
                kind: _source(context, kind),
            },
            onChanged: (value) => setState(() {
                  _sourceFilter = value;
                  _project = null;
                })),
        if (_sourceFilter == 'project')
          _filter(
              value: _project ?? '',
              values: {
                '': agentText(context, '所有项目', 'All projects'),
                for (final project in projects)
                  project['id'] as String: project['name'] as String,
              },
              onChanged: (value) =>
                  setState(() => _project = value.isEmpty ? null : value)),
        _filter(
            value: _agent ?? '',
            values: {
              '': agentText(context, '所有 Agent', 'All agents'),
              ..._agents
            },
            onChanged: (value) =>
                setState(() => _agent = value.isEmpty ? null : value)),
        _filter(
            value: _type ?? '',
            values: {
              '': agentText(context, '所有类型', 'All types'),
              'skill': 'Skill',
              'mcp': 'MCP'
            },
            onChanged: (value) =>
                setState(() => _type = value.isEmpty ? null : value)),
      ];

  Widget _tableHeader(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: AppColors.panelDeepFor(theme.brightness),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: DefaultTextStyle.merge(
          style: theme.textTheme.labelMedium?.copyWith(
            color: AppColors.onSurfaceVariantFor(theme.brightness),
            fontWeight: FontWeight.w600,
          ),
          child: _InventoryColumns(
            name: Text(agentText(context, '名称 / Agent', 'Name / Agent')),
            kind: Text(agentText(context, '类型', 'Type')),
            source: Text(agentText(context, '来源', 'Source')),
            status: Text(agentText(context, '状态', 'Status')),
          ),
        ),
      ),
    );
  }
}

Widget _filter({
  required String value,
  required Map<String, String> values,
  required ValueChanged<String> onChanged,
  IconData? icon,
}) =>
    _ToolbarMenu(
      initialValue: value,
      onSelected: onChanged,
      itemBuilder: (context) => [
        for (final item in values.entries)
          CheckedPopupMenuItem(
            value: item.key,
            checked: item.key == value,
            child: Text(item.value),
          ),
      ],
      label: values[value] ?? values.values.first,
      icon: icon,
      dropdown: true,
    );

class _ToolbarMenu extends StatelessWidget {
  const _ToolbarMenu({
    required this.itemBuilder,
    required this.onSelected,
    required this.dropdown,
    this.initialValue,
    this.tooltip,
    this.label,
    this.icon,
    this.filled = false,
  });

  final PopupMenuItemBuilder<String> itemBuilder;
  final ValueChanged<String> onSelected;
  final String? initialValue;
  final String? tooltip;
  final String? label;
  final IconData? icon;
  final bool dropdown;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = filled ? colors.onPrimary : colors.onSurface;
    final radius = BorderRadius.circular(AppSpacing.radiusControl);
    return Material(
      color: filled ? colors.primary : colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
            color: filled
                ? colors.primary
                : AppColors.outlineFor(colors.brightness)),
      ),
      clipBehavior: Clip.antiAlias,
      child: PopupMenuButton<String>(
        initialValue: initialValue,
        tooltip: tooltip,
        onSelected: onSelected,
        itemBuilder: itemBuilder,
        position: PopupMenuPosition.under,
        borderRadius: radius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40, minWidth: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) Icon(icon, size: 17, color: foreground),
              if (icon != null && label != null) const SizedBox(width: 6),
              if (label case final label?)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 156),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        theme.textTheme.labelLarge?.copyWith(color: foreground),
                  ),
                ),
              if (dropdown) ...[
                const SizedBox(width: 6),
                Icon(Icons.expand_more_rounded, size: 16, color: foreground),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class _InventoryColumns extends StatelessWidget {
  const _InventoryColumns({
    required this.name,
    required this.kind,
    required this.source,
    required this.status,
    this.trailing,
  });

  final Widget name;
  final Widget kind;
  final Widget source;
  final Widget status;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(flex: 6, child: name),
        const SizedBox(width: 12),
        SizedBox(width: 56, child: kind),
        const SizedBox(width: 10),
        Expanded(flex: 4, child: source),
        const SizedBox(width: 12),
        Expanded(flex: 3, child: status),
        const SizedBox(width: 6),
        SizedBox(width: 16, child: trailing),
      ]);
}

class _InventoryRow extends StatelessWidget {
  const _InventoryRow(
      {super.key,
      required this.entry,
      required this.desktop,
      required this.selected,
      required this.activeProject,
      required this.onTap});

  final Map<String, dynamic> entry;
  final bool desktop;
  final bool selected;
  final String? activeProject;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isSkill = entry['kind'] == 'skill';
    final agents =
        (entry['agents'] as List).map((id) => _agents[id] ?? '$id').join(' · ');
    final source = _EntrySource(entry: entry, activeProject: activeProject);
    final status = _ResourceStatus(entry: entry);
    final icon = _ResourceIcon(isSkill: isSkill, highlighted: selected);
    final subtitleStyle = theme.textTheme.bodySmall
        ?.copyWith(color: AppColors.onSurfaceVariantFor(colors.brightness));
    final text =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
        entry['name'] as String,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style:
            theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 2),
      Text(
        desktop ? agents : '${isSkill ? 'Skill' : 'MCP'} · $agents',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: subtitleStyle,
      ),
      if (!desktop) ...[
        const SizedBox(height: 4),
        source,
      ],
    ]);
    final chevron = Icon(
      Icons.chevron_right_rounded,
      color: AppColors.onSurfaceVariantFor(colors.brightness),
      size: 16,
    );
    return Material(
      color: selected
          ? Color.alphaBlend(
              colors.primary.withValues(alpha: .10), colors.surface)
          : Colors.transparent,
      child: Semantics(
        selected: desktop ? selected : null,
        child: InkWell(
          onTap: onTap,
          hoverColor: colors.primary.withValues(alpha: .06),
          focusColor: colors.primary.withValues(alpha: .11),
          child: Padding(
            padding: EdgeInsets.symmetric(
                horizontal: desktop ? 14 : 10, vertical: 10),
            child: desktop
                ? _InventoryColumns(
                    name: Row(children: [
                      icon,
                      const SizedBox(width: 10),
                      Expanded(child: text),
                    ]),
                    kind: Text(isSkill ? 'Skill' : 'MCP', style: subtitleStyle),
                    source: source,
                    status: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: status),
                    trailing: chevron,
                  )
                : Row(children: [
                    icon,
                    const SizedBox(width: 8),
                    Expanded(child: text),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 94),
                      child: status,
                    ),
                    const SizedBox(width: 4),
                    chevron,
                  ]),
          ),
        ),
      ),
    );
  }
}

class _ResourceIcon extends StatelessWidget {
  const _ResourceIcon({required this.isSkill, this.highlighted = false});

  final bool isSkill;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: highlighted
            ? colors.primary.withValues(alpha: .10)
            : AppColors.panelDeepFor(colors.brightness),
        borderRadius: BorderRadius.circular(AppSpacing.radiusCapsule),
      ),
      child: Icon(
        isSkill ? Icons.description_outlined : Icons.hub_outlined,
        color: highlighted
            ? colors.onSurface
            : AppColors.onSurfaceVariantFor(colors.brightness),
        size: 17,
      ),
    );
  }
}

class _ResourceStatus extends StatelessWidget {
  const _ResourceStatus({required this.entry});
  final Map<String, dynamic> entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final enabled = entry['enabled'] == true;
    final overridden = _rows(entry['overridden_projects']).isNotEmpty;
    final active = enabled && !overridden;
    final label = !enabled
        ? agentText(context, '已停用', 'Disabled')
        : overridden
            ? agentText(context, '有项目覆盖', 'Project overrides')
            : entry['kind'] == 'skill'
                ? agentText(context, '可用', 'Available')
                : agentText(context, '已配置', 'Configured');
    return Tooltip(
      message: label,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: active
              ? AppColors.successSurfaceFor(colors.brightness)
              : AppColors.panelDeepFor(colors.brightness),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            style: theme.textTheme.labelSmall?.copyWith(
              color: active
                  ? AppColors.successTextFor(colors.brightness)
                  : AppColors.onSurfaceVariantFor(colors.brightness),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _EntrySource extends StatelessWidget {
  const _EntrySource({required this.entry, this.activeProject});
  final Map<String, dynamic> entry;
  final String? activeProject;

  @override
  Widget build(BuildContext context) {
    final projects = _rows(entry['projects']);
    final index =
        projects.indexWhere((project) => project['id'] == activeProject);
    if (index > 0) projects.insert(0, projects.removeAt(index));
    if (projects.isEmpty) {
      final theme = Theme.of(context);
      return Text(
          _source(
              context,
              entry['source'] as String,
              (entry['source_name'] as String?)?.isNotEmpty == true
                  ? entry['source_name'] as String
                  : null),
          style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.onSurfaceVariantFor(theme.brightness)),
          maxLines: 1,
          overflow: TextOverflow.ellipsis);
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Flexible(child: _ProjectTag(name: projects.first['name'] as String)),
      if (projects.length > 1) ...[
        const SizedBox(width: AppSpacing.iconTight),
        _MoreProjects(
            projects: projects
                .skip(1)
                .map((item) => item['name'] as String)
                .toList()),
      ],
    ]);
  }
}

class _ProjectTag extends StatelessWidget {
  const _ProjectTag({required this.name});
  final String name;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
        message: name,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 150),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
              color: AppColors.panelDeepFor(colors.brightness),
              border:
                  Border.all(color: AppColors.outlineFor(colors.brightness)),
              borderRadius: BorderRadius.circular(6)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.folder_outlined,
                size: 13,
                color: AppColors.onSurfaceVariantFor(colors.brightness)),
            const SizedBox(width: 4),
            Flexible(
                child: Text(name,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color:
                              AppColors.onSurfaceVariantFor(colors.brightness),
                        ))),
          ]),
        ));
  }
}

class _MoreProjects extends StatefulWidget {
  const _MoreProjects({required this.projects});
  final List<String> projects;
  @override
  State<_MoreProjects> createState() => _MoreProjectsState();
}

class _MoreProjectsState extends State<_MoreProjects> {
  final _portal = OverlayPortalController();
  final _anchor = GlobalKey();
  Timer? _hideTimer;
  bool _pinned = false;

  void _show() {
    _hideTimer?.cancel();
    _portal.show();
  }

  void _hide() {
    _hideTimer?.cancel();
    _pinned = false;
    _portal.hide();
  }

  void _leave() {
    _hideTimer?.cancel();
    if (!_pinned) _hideTimer = Timer(const Duration(milliseconds: 180), _hide);
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (context) => AnchoredOverlayPanel(
          targetKey: _anchor,
          gap: 4,
          minWidth: 216,
          maxWidth: 216,
          maxHeight: 220,
          child: TapRegion(
              groupId: this,
              child: MouseRegion(
                onEnter: (_) => _hideTimer?.cancel(),
                onExit: (_) => _leave(),
                child: Material(
                  elevation: 6,
                  color: Theme.of(context).colorScheme.surface,
                  shape: _resourceBorder(Theme.of(context).colorScheme),
                  clipBehavior: Clip.antiAlias,
                  child: SingleChildScrollView(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                agentText(
                                    context,
                                    '其他 ${widget.projects.length} 个项目',
                                    '${widget.projects.length} more projects'),
                                style: Theme.of(context).textTheme.labelMedium),
                            const Divider(),
                            for (final project in widget.projects)
                              Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 5),
                                  child: Row(children: [
                                    const Icon(Icons.folder_outlined, size: 16),
                                    const SizedBox(width: 8),
                                    Expanded(child: Text(project))
                                  ])),
                          ])),
                ),
              )),
        ),
        child: TapRegion(
            groupId: this,
            onTapOutside: (_) => _hide(),
            child: MouseRegion(
              onEnter: (_) => _show(),
              onExit: (_) => _leave(),
              child: Focus(
                  onKeyEvent: (_, event) {
                    if (event is KeyDownEvent &&
                        event.logicalKey == LogicalKeyboardKey.escape &&
                        _portal.isShowing) {
                      _hide();
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: Semantics(
                    label: agentText(
                        context,
                        '查看其他 ${widget.projects.length} 个项目',
                        'Show ${widget.projects.length} more projects'),
                    child: TextButton(
                      key: _anchor,
                      style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          minimumSize: const Size(29, 30),
                          textStyle: Theme.of(context).textTheme.labelSmall,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6)),
                          side: BorderSide(
                              color: AppColors.outlineFor(
                                  Theme.of(context).brightness))),
                      onPressed: () {
                        if (_pinned) {
                          _hide();
                        } else {
                          _pinned = true;
                          _show();
                        }
                      },
                      child: Text('+${widget.projects.length}'),
                    ),
                  )),
            )),
      );
}

class _ResourceDetails extends StatefulWidget {
  const _ResourceDetails(
      {required this.client,
      required this.entry,
      this.activeProject,
      required this.onMcp});
  final BridgeClient client;
  final Map<String, dynamic> entry;
  final String? activeProject;
  final VoidCallback onMcp;

  @override
  State<_ResourceDetails> createState() => _ResourceDetailsState();
}

class _ResourceDetailsState extends State<_ResourceDetails> {
  Map<String, dynamic>? _status;
  Object? _statusError;
  bool _checking = false;

  Future<void> _check(String profile) async {
    final revision = widget.client.connectionRevision;
    final name = widget.entry['name'];
    setState(() {
      _checking = true;
      _statusError = null;
    });
    try {
      final data = await widget.client.mcpRequest('status', profileId: profile);
      if (!mounted || revision != widget.client.connectionRevision) return;
      final server = _rows(data['servers'])
          .where((row) => row['name'] == name)
          .firstOrNull;
      setState(() => _status = server);
    } catch (error) {
      if (mounted && revision == widget.client.connectionRevision) {
        setState(() => _statusError = error);
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  String _connectionLabel(BuildContext context) =>
      switch (_status?['runtimeStatus']) {
        'connected' => agentText(context, '已连接', 'Connected'),
        'authenticationRequired' =>
          agentText(context, '待授权', 'Authentication required'),
        'failed' => agentText(context, '连接失败', 'Connection failed'),
        'disabled' => agentText(context, '已停用', 'Disabled'),
        'starting' => agentText(context, '连接中', 'Connecting'),
        _ => agentText(context, '尚未确认连接', 'Connection unconfirmed'),
      };

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final profile = entry['profile_id'] as String?;
    final description = entry['description'] as String? ?? '';
    final isSkill = entry['kind'] == 'skill';
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final agents =
        (entry['agents'] as List).map((id) => _agents[id] ?? '$id').join(' · ');
    return Material(
      shape: _resourceBorder(colors),
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.block),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              _ResourceIcon(isSkill: isSkill, highlighted: true),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(entry['name'] as String,
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      Text(isSkill ? 'Skill' : 'MCP',
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.onSurfaceVariantFor(
                                  colors.brightness))),
                    ]),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 104),
                child: _ResourceStatus(entry: entry),
              ),
            ]),
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 14),
            _DetailField(
              label: agentText(context, '来源', 'Source'),
              value: _EntrySource(
                  entry: entry, activeProject: widget.activeProject),
            ),
            _DetailField(label: 'Agent', value: Text(agents)),
            if (entry['transport'] != null)
              _DetailField(
                label: agentText(context, '传输', 'Transport'),
                value: Text('${entry['transport']}'.toUpperCase()),
              ),
            if (profile != null) ...[
              _DetailField(
                label: agentText(context, '连接', 'Connection'),
                value: Text(_connectionLabel(context)),
              ),
              if (_status?['tools'] case final Map tools)
                if (_status?['runtimeStatus'] == 'connected')
                  _DetailField(
                    label: agentText(context, '工具', 'Tools'),
                    value: Text('${tools.length}'),
                  ),
            ],
            if (description.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                isSkill
                    ? agentText(context, 'Skill 说明', 'Skill description')
                    : agentText(context, '说明', 'Description'),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.onSurfaceVariantFor(theme.brightness),
                ),
              ),
              const SizedBox(height: 4),
              Text(description, style: theme.textTheme.bodyMedium),
            ],
            if (profile != null) ...[
              if (_statusError != null)
                Text('$_statusError', style: TextStyle(color: colors.error)),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 4, children: [
                OutlinedButton.icon(
                  onPressed: widget.onMcp,
                  icon: const Icon(Icons.settings_outlined, size: 16),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: colors.surface,
                    foregroundColor: colors.onSurface,
                    side: BorderSide(
                        color: AppColors.outlineFor(colors.brightness)),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  label: Text(
                      agentText(context, '配置与工具', 'Configuration and tools')),
                ),
                TextButton(
                  onPressed: _checking ? null : () => _check(profile),
                  child: Text(_checking
                      ? agentText(context, '正在检查', 'Checking')
                      : agentText(context, '测试连接', 'Test connection')),
                ),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailField extends StatelessWidget {
  const _DetailField({required this.label, required this.value});

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        SizedBox(
          width: 82,
          child: Text(label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.onSurfaceVariantFor(theme.brightness),
              )),
        ),
        Expanded(child: value),
      ]),
    );
  }
}

class _ResourceDefaults extends StatefulWidget {
  const _ResourceDefaults({required this.client, required this.projects});
  final BridgeClient client;
  final List<Map<String, dynamic>> projects;

  @override
  State<_ResourceDefaults> createState() => _ResourceDefaultsState();
}

class _ResourceDefaultsState extends State<_ResourceDefaults>
    with AutomaticKeepAliveClientMixin<_ResourceDefaults> {
  String _agent = 'codex';
  String? _project;
  int _reset = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return LayoutBuilder(builder: (context, constraints) {
      final split = constraints.maxWidth >= _policySplitWidth;
      return Padding(
        padding: EdgeInsets.only(
          top: AppSpacing.screenX,
          bottom: split ? 0 : AppSpacing.screenBottom,
        ),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _scopeControls(context, split),
          SizedBox(height: split ? AppSpacing.screenX : AppSpacing.section),
          Expanded(
            child: AgentResourcePolicyEditor(
              key: ValueKey((_agent, _project, _reset)),
              client: widget.client,
              agentId: _agent,
              projectId: _project,
              onCancel: () => setState(() => _reset++),
            ),
          ),
        ]),
      );
    });
  }

  Widget _scopeControls(BuildContext context, bool split) {
    final theme = Theme.of(context);
    final hint = Text(
      agentText(
          context, '仅影响跟随默认的会话', 'Applies to sessions that follow defaults'),
      style: theme.textTheme.bodyMedium?.copyWith(
        color: AppColors.onSurfaceVariantFor(theme.brightness),
      ),
    );
    final filters = Wrap(spacing: 8, runSpacing: 6, children: [
      _filter(
        value: _project ?? '',
        icon: _project == null ? Icons.public : Icons.folder_open_outlined,
        values: {
          '': agentText(context, '全局', 'Global'),
          for (final project in widget.projects)
            project['id'] as String:
                '${agentText(context, '项目', 'Project')} · ${project['name']}',
        },
        onChanged: (id) => setState(() => _project = id.isEmpty ? null : id),
      ),
      _filter(
        value: _agent,
        values: _agents,
        onChanged: (agent) => setState(() => _agent = agent),
      ),
    ]);
    if (split) {
      return Row(children: [
        Expanded(flex: 2, child: filters),
        const SizedBox(width: AppSpacing.stack),
        Flexible(
            child:
                Align(alignment: AlignmentDirectional.centerEnd, child: hint)),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      filters,
      const SizedBox(height: AppSpacing.compact),
      hint,
    ]);
  }
}

class _Selection {
  const _Selection(this.mode, [this.names = const {}]);
  factory _Selection.fromJson(Object? json) => _Selection(
        json is Map ? json['mode'] as String? ?? 'inherit' : 'inherit',
        json is Map
            ? (json['names'] as List? ?? []).whereType<String>().toSet()
            : const {},
      );
  final String mode;
  final Set<String> names;
  bool allows(String name) =>
      mode == 'inherit' || mode == 'only' && names.contains(name);
  Map<String, dynamic> toJson() =>
      {'mode': mode, if (mode == 'only') 'names': names.toList()};
}

class AgentResourcePolicyEditor extends StatefulWidget {
  const AgentResourcePolicyEditor(
      {super.key,
      required this.client,
      this.agentId,
      this.projectId,
      this.session,
      this.onSaved,
      required this.onCancel});
  final BridgeClient client;
  final String? agentId;
  final String? projectId;
  final SessionSummary? session;
  final VoidCallback? onSaved;
  final VoidCallback onCancel;

  @override
  State<AgentResourcePolicyEditor> createState() =>
      _AgentResourcePolicyEditorState();
}

class _AgentResourcePolicyEditorState extends State<AgentResourcePolicyEditor> {
  late final int _connectionRevision;
  Map<String, dynamic>? _view;
  Object? _error;
  bool _saving = false;
  _Selection _skills = const _Selection('inherit');
  _Selection _mcp = const _Selection('inherit');

  bool get _isDefaults => widget.session == null;

  @override
  void initState() {
    super.initState();
    _connectionRevision = widget.client.connectionRevision;
    unawaited(_load());
  }

  Future<Map<String, dynamic>> _request([Map<String, dynamic>? policy]) async {
    if (widget.client.connectionRevision != _connectionRevision) {
      throw StateError(agentText(context, 'Bridge 已切换，请重新打开此页面。',
          'The Bridge changed. Reopen this page to edit settings.'));
    }
    final view = await widget.client.agentResourcesRequest(
        agentId: widget.agentId,
        projectId: widget.projectId,
        sessionId: widget.session?.id,
        policy: policy);
    if (mounted && widget.client.connectionRevision != _connectionRevision) {
      throw StateError(agentText(context, 'Bridge 已切换，请重新打开此页面。',
          'The Bridge changed. Reopen this page to edit settings.'));
    }
    return view;
  }

  void _apply(Map<String, dynamic> view) {
    _view = view;
    final policy = view['policy'] as Map? ?? {};
    _skills = _Selection.fromJson(policy['skills']);
    _mcp = _Selection.fromJson(policy['mcp']);
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final view = await _request();
      if (mounted) setState(() => _apply(view));
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  bool get _invalid =>
      (_skills.mode == 'only' && _skills.names.isEmpty) ||
      (_mcp.mode == 'only' && _mcp.names.isEmpty);

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final view =
          await _request({'skills': _skills.toJson(), 'mcp': _mcp.toJson()});
      if (!mounted) return;
      setState(() => _apply(view));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              agentText(context, '已保存，从下一轮生效', 'Saved for the next turn'))));
      widget.onSaved?.call();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final view = _view;
    if (view == null) {
      return _error != null
          ? _ResourceError(_error!, _load)
          : const Center(child: CircularProgressIndicator());
    }
    final skills = _section('Skill', 'skills', _skills,
        onChanged: (value) => setState(() => _skills = value),
        notice: view['skill_scope'] == 'bridge'
            ? agentText(
                context,
                '此范围适用于 Omni Code 的 Skill 补全和引用。Agent 原生 Skill 由 Agent 管理。',
                'This scope applies to skill suggestions and references in Omni Code. The Agent manages its native skills.')
            : null);
    final editableMcp = view['mcp_editable'] == true;
    final mcp = _section('MCP', 'mcp', _mcp,
        onChanged: editableMcp ? (value) => setState(() => _mcp = value) : null,
        notice: editableMcp
            ? null
            : agentText(context, 'MCP 由此 Agent 管理。',
                'This Agent manages its MCP servers.'));
    return LayoutBuilder(builder: (context, constraints) {
      final split = constraints.maxWidth >= _policySplitWidth;
      final inlineFooter = _isDefaults && split;
      return Column(children: [
        Flexible(
          fit: inlineFooter ? FlexFit.loose : FlexFit.tight,
          child: ListView(
            primary: false,
            shrinkWrap: inlineFooter,
            padding: _isDefaults
                ? const EdgeInsets.only(bottom: AppSpacing.section)
                : AppSpacing.screenPadding,
            children: [
              if (widget.session case final session?) ...[
                Text(session.title,
                    style: Theme.of(context).textTheme.titleMedium),
                Text(_agents[session.agentId] ?? session.agentId),
                const SizedBox(height: 20),
                if (session.agentId == 'codex') ...[
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      icon: const Icon(Icons.hub_outlined),
                      label: Text(agentText(
                          context, '查看 MCP 连接状态', 'View MCP connections')),
                      onPressed: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                            builder: (_) => McpServersScreen(
                                  client: widget.client,
                                  sessionId: session.id,
                                  profileId: session.profileId ?? 'default',
                                )),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
              if (split)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                      child: _isDefaults
                          ? _defaultsCard(context, skills)
                          : skills),
                  const SizedBox(width: AppSpacing.section),
                  Expanded(
                      child: _isDefaults ? _defaultsCard(context, mcp) : mcp),
                ])
              else ...[skills, const Divider(height: 36), mcp],
            ],
          ),
        ),
        if (_error != null)
          Padding(
            padding: AppSpacing.tilePadding,
            child: Text('$_error',
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        const Divider(height: 1),
        _footer(context, split),
      ]);
    });
  }

  Widget _defaultsCard(BuildContext context, Widget section) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.brightness == Brightness.light
          ? AppColors.boardFor(colors.brightness)
          : colors.surface,
      shape: _resourceBorder(colors),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 318),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenX,
            AppSpacing.section,
            AppSpacing.screenX,
            AppSpacing.block,
          ),
          child: section,
        ),
      ),
    );
  }

  Widget _footer(BuildContext context, bool split) {
    final hint = !_isDefaults
        ? agentText(context, '从下一轮生效', 'Applies from the next turn')
        : split
            ? agentText(context, '会话选择优先于项目默认，项目默认优先于全局默认',
                'Session settings take priority over project defaults, then global defaults.')
            : widget.projectId == null
                ? agentText(context, '会话选择优先', 'Session settings take priority')
                : agentText(
                    context, '项目默认优先于全局', 'Project defaults take priority');
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.symmetric(
            horizontal: _isDefaults ? 0 : AppSpacing.screenX, vertical: 12),
        child: Row(children: [
          Expanded(
              child: Text(hint, style: Theme.of(context).textTheme.bodySmall)),
          const SizedBox(width: AppSpacing.compact),
          TextButton(
            onPressed: _saving ? null : widget.onCancel,
            child: Text(agentText(context, '取消', 'Cancel')),
          ),
          FilledButton(
            onPressed: _saving || _invalid ? null : _save,
            style: _isDefaults
                ? FilledButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    visualDensity: VisualDensity.standard,
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.stack),
                  )
                : null,
            child: Text(_saving
                ? agentText(context, '正在保存', 'Saving')
                : _isDefaults
                    ? agentText(context, '保存默认配置', 'Save defaults')
                    : agentText(context, '保存设置', 'Save settings')),
          ),
        ]),
      ),
    );
  }

  Widget _section(String label, String key, _Selection selection,
      {required ValueChanged<_Selection>? onChanged, String? notice}) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = AppColors.onSurfaceVariantFor(theme.brightness);
    final light = theme.brightness == Brightness.light;
    final outline = AppColors.outlineFor(theme.brightness);
    final selectedSegment =
        light ? AppColors.boardFor(theme.brightness) : outline;
    final choices = _rows((_view!['choices'] as Map)[key]);
    final inherited = _Selection.fromJson((_view!['inherited'] as Map)[key]);
    final followsProject =
        (_view!['inherited_from_project'] as Map?)?[key] == true;
    final configured =
        choices.map((choice) => choice['name'] as String).toSet();
    final current = selection.mode == 'inherit' ? inherited : selection;
    final visible = selection.mode == 'only'
        ? choices
        : choices
            .where((choice) => current.allows(choice['name'] as String))
            .toList();
    final inheritLabel = !_isDefaults
        ? agentText(context, '跟随默认', 'Defaults')
        : widget.projectId == null
            ? agentText(context, 'Agent 默认', 'Agent default')
            : agentText(context, '继承全局', 'Inherit global');
    final summary = switch (selection.mode) {
      'only' => agentText(context, '已选 ${selection.names.length} 项',
          '${selection.names.length} selected'),
      'inherit' when _isDefaults => agentText(
          context,
          '$inheritLabel · ${visible.length} 项',
          '$inheritLabel · ${visible.length}'),
      'inherit' => followsProject
          ? agentText(context, '继承项目默认', 'Project defaults')
          : inherited.mode != 'inherit'
              ? agentText(context, '继承全局默认', 'Global defaults')
              : agentText(context, 'Agent 默认', 'Agent default'),
      _ => null,
    };
    void changeMode(String mode) {
      final names = mode == 'only'
          ? configured.where(current.allows).toSet()
          : <String>{};
      onChanged?.call(_Selection(mode, names));
    }

    final modePicker = SegmentedButton<String>(
      key: ValueKey('resource-$key-mode'),
      showSelectedIcon: false,
      expandedInsets: _isDefaults ? EdgeInsets.zero : null,
      style: _isDefaults
          ? SegmentedButton.styleFrom(
              textStyle: theme.textTheme.labelMedium,
              foregroundColor: muted,
              selectedForegroundColor: colors.onSurface,
              selectedBackgroundColor: Colors.transparent,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              minimumSize: const Size(0, 38),
              visualDensity: VisualDensity.standard,
              side: BorderSide.none,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSpacing.radiusCapsule),
              ),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            )
          : null,
      selected: {selection.mode},
      onSelectionChanged: _saving || onChanged == null
          ? null
          : (modes) => changeMode(modes.single),
      segments: [
        ButtonSegment(value: 'inherit', label: Text(inheritLabel)),
        ButtonSegment(
          value: 'only',
          enabled: choices.isNotEmpty || selection.mode == 'only',
          label: Text(agentText(context, '仅选指定', 'Select only')),
        ),
        ButtonSegment(
          value: 'off',
          label: Text(agentText(context, '全部关闭', 'Turn off')),
        ),
      ],
    );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(key == 'skills' ? Icons.description_outlined : Icons.hub_outlined,
            size: 19),
        const SizedBox(width: 8),
        Text(label, style: theme.textTheme.titleMedium),
        if (summary != null) ...[
          const SizedBox(width: AppSpacing.compact),
          Expanded(
              child: Text(
            summary,
            textAlign: TextAlign.end,
            style: _isDefaults
                ? theme.textTheme.bodySmall?.copyWith(color: muted)
                : null,
          )),
        ],
      ]),
      SizedBox(height: _isDefaults ? AppSpacing.stack : AppSpacing.compact),
      if (notice != null)
        Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(notice, style: Theme.of(context).textTheme.bodySmall)),
      if (onChanged != null)
        if (_isDefaults)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 354),
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
              decoration: BoxDecoration(
                color: light
                    ? Color.alphaBlend(colors.onSurface.withValues(alpha: .06),
                        selectedSegment)
                    : AppColors.panelDeepFor(theme.brightness),
                border: Border.all(color: outline),
                borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
              ),
              child: Stack(children: [
                Positioned.fill(
                  child: Align(
                    alignment: switch (selection.mode) {
                      'inherit' => AlignmentDirectional.centerStart,
                      'only' => Alignment.center,
                      _ => AlignmentDirectional.centerEnd,
                    },
                    child: FractionallySizedBox(
                      widthFactor: 1 / 3,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: selectedSegment,
                          border: light
                              ? Border.all(color: outline.withValues(alpha: .6))
                              : null,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusCapsule),
                        ),
                      ),
                    ),
                  ),
                ),
                modePicker,
              ]),
            ),
          )
        else
          modePicker,
      if (_isDefaults && visible.isNotEmpty)
        const SizedBox(height: AppSpacing.compact),
      if (visible.isEmpty)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(current.mode == 'off'
                ? agentText(context, '全部关闭', 'Turned off')
                : agentText(context, '暂无可用条目', 'No available resources'))),
      for (final (index, choice) in visible.indexed) ...[
        _choice(key, choice, selection, onChanged),
        if (!_isDefaults || index < visible.length - 1)
          const Divider(height: 1),
      ],
      if (selection.mode == 'only')
        for (final name in selection.names.difference(configured))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(name),
            subtitle:
                Text(agentText(context, '此条目当前不可用', 'Currently unavailable')),
            trailing: IconButton(
                icon: const Icon(Icons.close),
                tooltip: agentText(context, '移除', 'Remove'),
                onPressed: _saving
                    ? null
                    : () => onChanged?.call(_Selection(
                        'only', {...selection.names}..remove(name)))),
          ),
    ]);
  }

  Widget _choice(String key, Map<String, dynamic> choice, _Selection selection,
      ValueChanged<_Selection>? onChanged) {
    final theme = Theme.of(context);
    final name = choice['name'] as String;
    final kind = choice['source'] as String;
    final sourceName = choice['source_name'] as String;
    final source = _isDefaults && kind == 'project' && sourceName.isNotEmpty
        ? '${_source(context, kind)} · $sourceName'
        : _source(context, kind, sourceName);
    final title = Text(name,
        style: _isDefaults
            ? theme.textTheme.bodyLarge
                ?.copyWith(fontWeight: FontWeight.w600, height: 1.35)
            : null);
    final subtitle =
        Text(source, style: _isDefaults ? theme.textTheme.bodySmall : null);
    if (selection.mode != 'only') {
      return ListTile(
        leading: _isDefaults ? _ResourceIcon(isSkill: key == 'skills') : null,
        contentPadding: EdgeInsets.zero,
        dense: true,
        minTileHeight: _isDefaults ? 52 : null,
        minLeadingWidth: _isDefaults ? 32 : null,
        horizontalTitleGap: _isDefaults ? AppSpacing.fieldGap : null,
        minVerticalPadding: _isDefaults ? 9 : null,
        title: title,
        subtitle: subtitle,
      );
    }
    final checked = selection.names.contains(name);
    final ValueChanged<bool?>? onChecked = _saving || onChanged == null
        ? null
        : (checked) {
            final next = {...selection.names};
            if (checked == true) {
              next.add(name);
            } else {
              next.remove(name);
            }
            onChanged(_Selection('only', next));
          };
    final tileKey = ValueKey((key, name));
    if (_isDefaults) {
      return MergeSemantics(
          child: ListTile(
        key: tileKey,
        leading: ExcludeFocus(
            child: SizedBox(
          width: 18,
          child: Checkbox(
            value: checked,
            onChanged: onChecked,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSpacing.micro)),
          ),
        )),
        enabled: onChecked != null,
        onTap: onChecked == null ? null : () => onChecked(!checked),
        contentPadding: EdgeInsets.zero,
        dense: true,
        minTileHeight: 52,
        minLeadingWidth: 18,
        horizontalTitleGap: AppSpacing.fieldGap,
        minVerticalPadding: 9,
        title: title,
        subtitle: subtitle,
      ));
    }
    return CheckboxListTile(
      key: tileKey,
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      title: title,
      subtitle: subtitle,
      value: checked,
      onChanged: onChecked,
    );
  }
}

class _ResourceError extends StatelessWidget {
  const _ResourceError(this.error, this.retry);
  final Object error;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Center(
          child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('$error', textAlign: TextAlign.center),
          TextButton(
              onPressed: retry, child: Text(agentText(context, '重试', 'Retry'))),
        ]),
      ));
}
