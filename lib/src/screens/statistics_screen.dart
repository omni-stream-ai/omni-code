import 'package:flutter/material.dart';

import '../app_routes.dart';
import '../bridge_client.dart';
import '../responsive/app_responsive_layout.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../usage_models.dart';
import '../widgets/app_page_header.dart';
import '../widgets/workspace_page_navigation.dart';

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({super.key, required this.client});

  final BridgeClient client;

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

enum _UsageRange { week, month, all }

class _StatisticsScreenState extends State<StatisticsScreen> {
  late int _connectionRevision;
  late Future<UsageSummary?> _usage;
  _UsageRange _range = _UsageRange.week;

  DateTime? get _since => switch (_range) {
        _UsageRange.week => DateTime.now().subtract(const Duration(days: 7)),
        _UsageRange.month => DateTime.now().subtract(const Duration(days: 30)),
        _UsageRange.all => null,
      };

  @override
  void initState() {
    super.initState();
    _bind();
  }

  @override
  void didUpdateWidget(covariant StatisticsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client) {
      oldWidget.client.sessionCacheRevision.removeListener(_connectionChanged);
      _bind();
    }
  }

  @override
  void dispose() {
    widget.client.sessionCacheRevision.removeListener(_connectionChanged);
    super.dispose();
  }

  void _bind() {
    _connectionRevision = widget.client.connectionRevision;
    _usage = _load();
    widget.client.sessionCacheRevision.addListener(_connectionChanged);
  }

  void _connectionChanged() {
    final revision = widget.client.connectionRevision;
    if (revision == _connectionRevision) return;
    _connectionRevision = revision;
    _refresh();
  }

  Future<UsageSummary?> _load() =>
      widget.client.loadUsageSummary(since: _since);

  void _refresh() {
    setState(() {
      _usage = _load();
    });
  }

  void _selectRange(_UsageRange range) {
    if (range == _range) return;
    setState(() {
      _range = range;
      _usage = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final title = zh ? '使用统计' : 'Usage';
    final desktop = AppResponsiveLayout.isDesktopWidth(
      MediaQuery.sizeOf(context).width,
    );
    final theme = Theme.of(context);
    final refresh = IconButton(
      tooltip: zh ? '刷新' : 'Refresh',
      onPressed: _refresh,
      style: pageHeaderButtonStyle(),
      icon: const Icon(Icons.refresh_rounded),
    );
    return WorkspacePageNavigation(
      client: widget.client,
      activeRoute: AppRouteKind.statistics,
      child: Scaffold(
        appBar: desktop
            ? null
            : appPageHeader(
                context,
                title: Text(title),
                actions: [refresh],
                showDrawer: true,
              ),
        body: Padding(
          padding: EdgeInsets.symmetric(horizontal: desktop ? 32 : 20),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSpacing.workspaceContentMaxWidth,
              ),
              child: FutureBuilder<UsageSummary?>(
                key: ValueKey((widget.client, _connectionRevision, _range)),
                future: _usage,
                builder: (context, snapshot) {
                  final summary = snapshot.data;
                  return RefreshIndicator(
                    onRefresh: () async {
                      final future = _load();
                      setState(() => _usage = future);
                      await future;
                    },
                    child: ListView(
                      padding:
                          EdgeInsets.only(top: desktop ? 32 : 20, bottom: 28),
                      children: [
                        if (desktop) ...[
                          Row(
                            children: [
                              Expanded(
                                child: Text(title,
                                    style: theme.textTheme.headlineMedium),
                              ),
                              refresh,
                            ],
                          ),
                          const SizedBox(height: AppSpacing.block),
                        ],
                        _RangeSelector(
                          range: _range,
                          zh: zh,
                          onChanged: _selectRange,
                        ),
                        const SizedBox(height: AppSpacing.block),
                        if (snapshot.connectionState != ConnectionState.done)
                          const Padding(
                            padding: EdgeInsets.only(top: 48),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        else if (snapshot.hasError)
                          _ErrorState(
                            zh: zh,
                            onRetry: _refresh,
                          )
                        else if (summary == null)
                          _NoticeState(
                            icon: Icons.system_update_alt_rounded,
                            text: zh
                                ? '更新 Bridge 后即可查看使用统计。'
                                : 'Update Bridge to see usage statistics.',
                          )
                        else if (summary.isEmpty)
                          _NoticeState(
                            icon: Icons.insights_outlined,
                            text: zh
                                ? '这个时间范围内还没有可统计的使用记录。'
                                : 'No usage recorded in this range yet.',
                          )
                        else
                          ..._buildContent(context, summary, zh),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildContent(
    BuildContext context,
    UsageSummary summary,
    bool zh,
  ) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final totals = summary.totals;
    final metrics = <_Metric>[
      _Metric(
        label: zh ? '总用量' : 'Total tokens',
        value: _formatTokens(totals.tokens.totalTokens),
        caption: zh
            ? '输入 ${_formatTokens(totals.tokens.inputTokens)} · 输出 ${_formatTokens(totals.tokens.outputTokens)}'
            : 'In ${_formatTokens(totals.tokens.inputTokens)} · Out ${_formatTokens(totals.tokens.outputTokens)}',
        icon: Icons.data_usage_rounded,
        accent: AppColors.signalFor(brightness),
      ),
      _Metric(
        label: zh ? '费用' : 'Cost',
        value: _formatCost(totals.costUsd),
        caption: summary.costEstimated
            ? (zh ? '部分为估算值' : 'Partly estimated')
            : (zh ? '来自 Agent 上报' : 'Reported by agents'),
        icon: Icons.payments_outlined,
        accent: AppColors.successFor(brightness),
      ),
      _Metric(
        label: zh ? '会话' : 'Sessions',
        value: '${totals.sessions}',
        caption: zh ? '${totals.turns} 轮对话' : '${totals.turns} turns',
        icon: Icons.forum_outlined,
        accent: AppColors.accentPurpleFor(brightness),
      ),
      _Metric(
        label: zh ? '工具调用' : 'Tool calls',
        value: _formatTokens(totals.toolCalls),
        caption: zh ? '${totals.steps} 步推理' : '${totals.steps} steps',
        icon: Icons.build_outlined,
        accent: AppColors.warningFor(brightness),
      ),
    ];

    final maxModelTokens =
        summary.models.isEmpty ? 0 : summary.models.first.tokens.totalTokens;
    final maxProjectTokens = summary.projects.isEmpty
        ? 0
        : summary.projects.first.tokens.totalTokens;
    final maxOperationCalls = summary.operations.fold<int>(
      0,
      (max, op) => op.calls > max ? op.calls : max,
    );

    return [
      _MetricGrid(metrics: metrics, zh: zh),
      const SizedBox(height: AppSpacing.section),
      if (summary.models.isNotEmpty) ...[
        _SectionHeader(
          title: zh ? '按模型' : 'By model',
          trailing: summary.costEstimated
              ? Text(
                  zh ? '费用为估算值' : 'Costs estimated',
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: AppColors.mutedFor(brightness)),
                )
              : null,
        ),
        const SizedBox(height: AppSpacing.compact),
        for (final (index, model) in summary.models.indexed) ...[
          if (index > 0) const Divider(height: 1),
          _UsageBarRow(
            icon: Icons.memory_rounded,
            label: model.model,
            caption: _modelCaption(model, zh),
            valueLabel: _formatTokens(model.tokens.totalTokens),
            trailingLabel: _formatCost(model.costUsd),
            fraction: maxModelTokens == 0
                ? 0
                : model.tokens.totalTokens / maxModelTokens,
            accent: _palette(brightness)[index % _palette(brightness).length],
          ),
        ],
        const SizedBox(height: AppSpacing.section),
      ],
      if (summary.operations.isNotEmpty) ...[
        _SectionHeader(title: zh ? '按操作' : 'By operation'),
        const SizedBox(height: AppSpacing.compact),
        for (final operation in summary.operations)
          _UsageBarRow(
            icon: _operationIcon(operation.kind),
            label: _operationLabel(operation.kind, zh),
            caption: _operationCaption(operation, zh),
            valueLabel: zh
                ? '${_formatTokens(operation.calls)} 次'
                : '${_formatTokens(operation.calls)} calls',
            trailingLabel: operation.estimatedCostUsd > 0
                ? _formatCost(operation.estimatedCostUsd)
                : null,
            fraction: maxOperationCalls == 0
                ? 0
                : operation.calls / maxOperationCalls,
            accent: _operationColor(operation.kind, brightness),
          ),
        const SizedBox(height: AppSpacing.section),
      ],
      if (summary.projects.isNotEmpty) ...[
        _SectionHeader(title: zh ? '按项目' : 'By project'),
        const SizedBox(height: AppSpacing.compact),
        for (final (index, project) in summary.projects.indexed) ...[
          if (index > 0) const Divider(height: 1),
          _UsageBarRow(
            icon: Icons.folder_outlined,
            label: project.name.isEmpty ? project.projectId : project.name,
            caption: zh
                ? '${project.sessions} 个会话 · ${project.turns} 轮'
                : '${project.sessions} sessions · ${project.turns} turns',
            valueLabel: _formatTokens(project.tokens.totalTokens),
            trailingLabel: _formatCost(project.costUsd),
            fraction: maxProjectTokens == 0
                ? 0
                : project.tokens.totalTokens / maxProjectTokens,
            accent: _palette(brightness)[index % _palette(brightness).length],
          ),
        ],
        const SizedBox(height: AppSpacing.section),
      ],
      if (summary.sessions.isNotEmpty) ...[
        _SectionHeader(title: zh ? '会话' : 'Sessions'),
        const SizedBox(height: AppSpacing.compact),
        for (final session in summary.sessions.take(30))
          _SessionUsageTile(session: session, zh: zh),
      ],
    ];
  }

  String _modelCaption(ModelUsageBucket model, bool zh) {
    final agent = switch (model.agent) {
      'codex' => 'Codex',
      'claude_code' => 'Claude',
      'opencode' => 'OpenCode',
      _ => model.agent,
    };
    return zh
        ? '$agent · ${model.sessions} 个会话'
        : '$agent · ${model.sessions} sessions';
  }

  String _operationCaption(OperationUsageBucket operation, bool zh) {
    final tokens = _formatTokens(operation.estimatedTokens.totalTokens);
    return zh ? '约 $tokens tokens' : '~$tokens tokens';
  }
}

class _Metric {
  const _Metric({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
    this.caption,
  });

  final String label;
  final String value;
  final String? caption;
  final IconData icon;
  final Color accent;
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.metrics, required this.zh});

  final List<_Metric> metrics;
  final bool zh;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 620 ? 4 : 2;
        const gap = AppSpacing.stack;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final metric in metrics)
              SizedBox(
                width: width,
                child: _MetricCard(metric: metric),
              ),
          ],
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.metric});

  final _Metric metric;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.card),
      decoration: BoxDecoration(
        color: AppColors.panelFor(brightness),
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        border: Border.all(color: AppColors.outlineFor(brightness)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(metric.icon, size: 18, color: metric.accent),
              const SizedBox(width: AppSpacing.compact),
              Expanded(
                child: Text(
                  metric.label,
                  style: theme.textTheme.labelMedium
                      ?.copyWith(color: AppColors.mutedFor(brightness)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.stack),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              metric.value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textFor(brightness),
              ),
            ),
          ),
          if (metric.caption case final caption?) ...[
            const SizedBox(height: AppSpacing.micro),
            Text(
              caption,
              style: theme.textTheme.labelSmall
                  ?.copyWith(color: AppColors.mutedFor(brightness)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(title, style: theme.textTheme.titleMedium),
        ),
        if (trailing case final trailing?) trailing,
      ],
    );
  }
}

class _UsageBarRow extends StatelessWidget {
  const _UsageBarRow({
    required this.icon,
    required this.label,
    required this.caption,
    required this.valueLabel,
    required this.fraction,
    required this.accent,
    this.trailingLabel,
  });

  final IconData icon;
  final String label;
  final String caption;
  final String valueLabel;
  final String? trailingLabel;
  final double fraction;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final clamped = fraction.isFinite ? fraction.clamp(0.0, 1.0) : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.tileY),
      child: Row(
        children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(width: AppSpacing.stack),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.compact),
                    Text(
                      valueLabel,
                      style: theme.textTheme.labelMedium
                          ?.copyWith(color: AppColors.textSoftFor(brightness)),
                    ),
                    if (trailingLabel case final trailing?) ...[
                      const SizedBox(width: AppSpacing.stack),
                      SizedBox(
                        width: 72,
                        child: Text(
                          trailing,
                          textAlign: TextAlign.end,
                          style: theme.textTheme.labelMedium
                              ?.copyWith(color: AppColors.mutedFor(brightness)),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpacing.stackTight),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                  child: LinearProgressIndicator(
                    value: clamped,
                    minHeight: 5,
                    backgroundColor: AppColors.panelAltFor(brightness),
                    valueColor: AlwaysStoppedAnimation<Color>(accent),
                  ),
                ),
                const SizedBox(height: AppSpacing.micro),
                Text(
                  caption,
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: AppColors.mutedFor(brightness)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionUsageTile extends StatelessWidget {
  const _SessionUsageTile({required this.session, required this.zh});

  final SessionUsageBucket session;
  final bool zh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final title = session.title.trim().isEmpty
        ? (zh ? '未命名会话' : 'Untitled session')
        : session.title;
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusTile),
      onTap: () => Navigator.of(context).pushNamed(
        AppRoutes.session(session.projectId, session.sessionId),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.compact,
          vertical: AppSpacing.tileY,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: AppSpacing.textStack),
                  Text(
                    '${session.projectName} · ${session.model} · ${_formatDateTime(session.updatedAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall
                        ?.copyWith(color: AppColors.mutedFor(brightness)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.stack),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _formatTokens(session.tokens.totalTokens),
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: AppSpacing.textStack),
                Text(
                  _formatCost(session.costUsd),
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: AppColors.mutedFor(brightness)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RangeSelector extends StatelessWidget {
  const _RangeSelector({
    required this.range,
    required this.zh,
    required this.onChanged,
  });

  final _UsageRange range;
  final bool zh;
  final ValueChanged<_UsageRange> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final options = <(_UsageRange, String)>[
      (_UsageRange.week, zh ? '近 7 天' : '7 days'),
      (_UsageRange.month, zh ? '近 30 天' : '30 days'),
      (_UsageRange.all, zh ? '全部' : 'All'),
    ];
    return Wrap(
      spacing: AppSpacing.compact,
      runSpacing: AppSpacing.compact,
      children: [
        for (final (value, label) in options)
          ChoiceChip(
            label: Text(label),
            selected: range == value,
            onSelected: (_) => onChanged(value),
            showCheckmark: false,
            labelStyle: theme.textTheme.labelMedium?.copyWith(
              color: range == value
                  ? AppColors.onPrimaryFor(brightness)
                  : AppColors.textSoftFor(brightness),
            ),
            selectedColor: AppColors.primaryFor(brightness),
            backgroundColor: AppColors.panelFor(brightness),
            side: BorderSide(color: AppColors.outlineFor(brightness)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
            ),
          ),
      ],
    );
  }
}

class _NoticeState extends StatelessWidget {
  const _NoticeState({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    return Padding(
      padding: const EdgeInsets.only(top: 64),
      child: Column(
        children: [
          Icon(icon, size: 40, color: AppColors.mutedFor(brightness)),
          const SizedBox(height: AppSpacing.block),
          Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: AppColors.mutedFor(brightness)),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.zh, required this.onRetry});

  final bool zh;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    return Padding(
      padding: const EdgeInsets.only(top: 64),
      child: Column(
        children: [
          Icon(Icons.error_outline_rounded,
              size: 40, color: AppColors.dangerFor(brightness)),
          const SizedBox(height: AppSpacing.block),
          Text(
            zh ? '暂时无法读取使用统计。' : 'Could not load usage statistics.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: AppColors.mutedFor(brightness)),
          ),
          const SizedBox(height: AppSpacing.block),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(zh ? '重试' : 'Retry'),
          ),
        ],
      ),
    );
  }
}

List<Color> _palette(Brightness brightness) => [
      AppColors.signalFor(brightness),
      AppColors.accentPurpleFor(brightness),
      AppColors.successFor(brightness),
      AppColors.warningFor(brightness),
      AppColors.accentBlueFor(brightness),
    ];

IconData _operationIcon(String kind) => switch (kind) {
      'read' => Icons.menu_book_outlined,
      'search' => Icons.search_rounded,
      'write' => Icons.edit_outlined,
      'command' => Icons.terminal_rounded,
      'web' => Icons.public_rounded,
      'mcp' => Icons.extension_outlined,
      'subagent' => Icons.account_tree_outlined,
      _ => Icons.more_horiz_rounded,
    };

String _operationLabel(String kind, bool zh) => switch (kind) {
      'read' => zh ? '看代码 / 读文件' : 'Read files',
      'search' => zh ? '搜索' : 'Search',
      'write' => zh ? '写代码 / 改文件' : 'Write files',
      'command' => zh ? '运行命令' : 'Run commands',
      'web' => zh ? '联网' : 'Web',
      'mcp' => zh ? 'MCP 工具' : 'MCP tools',
      'subagent' => zh ? '子代理' : 'Subagents',
      _ => zh ? '其他' : 'Other',
    };

Color _operationColor(String kind, Brightness brightness) => switch (kind) {
      'read' => AppColors.signalFor(brightness),
      'search' => AppColors.accentPurpleFor(brightness),
      'write' => AppColors.successFor(brightness),
      'command' => AppColors.warningFor(brightness),
      'web' => AppColors.accentBlueFor(brightness),
      'mcp' => AppColors.projectsAccentFor(brightness),
      'subagent' => AppColors.dangerFor(brightness),
      _ => AppColors.mutedFor(brightness),
    };

String _formatTokens(int value) {
  if (value <= 0) return '0';
  if (value >= 1000000000) {
    return '${_trimZero(value / 1000000000)}B';
  }
  if (value >= 1000000) {
    return '${_trimZero(value / 1000000)}M';
  }
  if (value >= 1000) {
    return '${_trimZero(value / 1000)}K';
  }
  return '$value';
}

String _trimZero(double value) {
  final text =
      value >= 100 ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}

String _formatCost(double value) {
  if (value <= 0) return r'$0.00';
  if (value < 0.01) return r'<$0.01';
  final text =
      value >= 100 ? value.toStringAsFixed(0) : value.toStringAsFixed(2);
  final parts = text.split('.');
  final grouped = _groupThousands(parts.first);
  return parts.length > 1 ? '\$$grouped.${parts[1]}' : '\$$grouped';
}

String _groupThousands(String digits) {
  final buffer = StringBuffer();
  for (var index = 0; index < digits.length; index++) {
    if (index > 0 && (digits.length - index) % 3 == 0) {
      buffer.write(',');
    }
    buffer.write(digits[index]);
  }
  return buffer.toString();
}

String _formatDateTime(DateTime value) {
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(value.month)}-${two(value.day)} ${two(value.hour)}:${two(value.minute)}';
}
