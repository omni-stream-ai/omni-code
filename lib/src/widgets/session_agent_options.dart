import 'dart:async';

import 'package:flutter/material.dart';

import '../bridge_client.dart';
import '../models.dart';
import '../theme/app_spacing.dart';
import 'composer_settings_dropdown.dart';

String _sessionAgentText(BuildContext context, String zh, String en) =>
    Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

/// Agent choices for a session. Selecting another agent starts a new session
/// because the agent runtime belongs to the current session.
class SessionAgentOptions extends StatefulWidget {
  const SessionAgentOptions({
    super.key,
    required this.client,
    required this.currentAgentId,
    required this.onAgentSelected,
  });

  final BridgeClient client;
  final String currentAgentId;
  final ValueChanged<String> onAgentSelected;

  @override
  State<SessionAgentOptions> createState() => _SessionAgentOptionsState();
}

class _SessionAgentOptionsState extends State<SessionAgentOptions> {
  List<AgentSummary> _agents = const [];
  Object? _error;
  bool _loading = true;
  late int _connectionRevision;

  @override
  void initState() {
    super.initState();
    _connectionRevision = widget.client.connectionRevision;
    widget.client.sessionCacheRevision.addListener(_connectionChanged);
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant SessionAgentOptions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client == widget.client) return;
    oldWidget.client.sessionCacheRevision.removeListener(_connectionChanged);
    widget.client.sessionCacheRevision.addListener(_connectionChanged);
    _connectionRevision = widget.client.connectionRevision;
    unawaited(_load());
  }

  void _connectionChanged() {
    if (_connectionRevision == widget.client.connectionRevision) return;
    _connectionRevision = widget.client.connectionRevision;
    unawaited(_load());
  }

  Future<void> _load() async {
    final revision = widget.client.connectionRevision;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final agents = await widget.client.listAgents(forceRefresh: true);
      if (!mounted ||
          revision != widget.client.connectionRevision ||
          revision != _connectionRevision) {
        return;
      }
      setState(() {
        _agents = agents
            .where((agent) => agent.selectable && agent.installed)
            .toList(growable: false);
        _loading = false;
      });
    } catch (error) {
      if (!mounted ||
          revision != widget.client.connectionRevision ||
          revision != _connectionRevision) {
        return;
      }
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    widget.client.sessionCacheRevision.removeListener(_connectionChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.compact),
        child: LinearProgressIndicator(minHeight: 2),
      );
    }
    if (_error != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_sessionAgentText(
            context,
            '暂时无法加载可用 Agent。',
            'Available agents could not be loaded.',
          )),
          TextButton(
            key: const Key('session-agent-retry'),
            onPressed: () => unawaited(_load()),
            child: Text(_sessionAgentText(context, '重试', 'Retry')),
          ),
        ],
      );
    }
    if (_agents.isEmpty) {
      return Text(_sessionAgentText(
        context,
        '没有可用的 Agent。',
        'No agents are available.',
      ));
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(
            start: AppSpacing.compact,
            end: AppSpacing.compact,
            bottom: AppSpacing.micro,
          ),
          child: Text(
            _sessionAgentText(
              context,
              '选择后会打开当前项目的新会话。',
              'Selecting an agent opens a new session in this project.',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        for (final agent in _agents)
          ComposerSettingsOption(
            key: ValueKey('session-agent-option-${agent.id}'),
            label: agent.label,
            selected: agent.id == widget.currentAgentId,
            onTap: () => widget.onAgentSelected(agent.id),
          ),
      ],
    );
  }
}
