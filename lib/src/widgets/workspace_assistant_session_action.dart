import 'package:flutter/material.dart';

import '../bridge_client.dart';
import 'workspace_assistant_style.dart';

class WorkspaceAssistantSessionAction extends StatefulWidget {
  const WorkspaceAssistantSessionAction({
    super.key,
    required this.client,
    required this.messageId,
    required this.proposal,
    required this.onRefresh,
    this.enabled = true,
    this.onOpenSession,
  });

  final BridgeClient client;
  final String messageId;
  final Map<String, dynamic> proposal;
  final Future<void> Function() onRefresh;
  final bool enabled;
  final Future<void> Function(String project, String session)? onOpenSession;

  @override
  State<WorkspaceAssistantSessionAction> createState() =>
      _WorkspaceAssistantSessionActionState();
}

class _WorkspaceAssistantSessionActionState
    extends State<WorkspaceAssistantSessionAction> {
  late Map<String, dynamic> _proposal = widget.proposal;
  bool _busy = false;
  Object? _error;

  @override
  void didUpdateWidget(WorkspaceAssistantSessionAction oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_busy) _proposal = widget.proposal;
  }

  String _text(String zh, String en) =>
      Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

  Future<void> _decide(bool confirm) async {
    if (_busy) return;
    final revision = widget.client.connectionRevision;
    final conversation = widget.client.workspaceConversationId;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await widget.client.workspaceAgentRequest(
        action: '/chat/${Uri.encodeComponent(widget.messageId)}/session-action',
        method: 'POST',
        projectId: _proposal['project_id'] as String,
        body: {'confirm': confirm},
      );
      if (!mounted ||
          revision != widget.client.connectionRevision ||
          conversation != widget.client.workspaceConversationId) {
        return;
      }
      setState(() => _proposal = Map<String, dynamic>.from(data as Map));
      if (_proposal['status'] == 'applied') {
        await widget.client.listSessions(forceRefresh: true);
      }
      await widget.onRefresh();
    } catch (error) {
      if (mounted && revision == widget.client.connectionRevision) {
        setState(() => _error = error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final action = _proposal['action'];
    final status = _proposal['status'];
    final deleting = action == 'delete';
    final label = switch (action) {
      'rename' => _text('重命名', 'Rename'),
      'delete' => _text('删除', 'Delete'),
      'archive' => _text('归档', 'Archive'),
      _ => _text('恢复到会话列表', 'Restore to conversation list'),
    };
    final completed = status == 'applied' || status == 'cancelled';
    return Container(
      key: ValueKey('assistant-session-action-${widget.messageId}'),
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: WorkspaceAssistantStyle.card(theme.brightness),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_proposal['project_name'] as String? ?? '',
            style: theme.textTheme.labelMedium),
        const SizedBox(height: 8),
        Text(_proposal['before'] as String? ?? '',
            style: theme.textTheme.titleMedium),
        if (action == 'rename') ...[
          const SizedBox(height: 8),
          Text('${_text('新名称', 'New name')}：${_proposal['title']}'),
        ],
        const SizedBox(height: 8),
        if (_proposal['running'] == true)
          Text(deleting
              ? _text('此会话正在运行。确认删除将停止当前任务并移除会话，已产生的代码改动会保留。',
                  'This conversation is running. Confirming deletion stops its current task and removes the conversation. Existing code changes are preserved.')
              : _text('此会话正在运行；本操作不会停止任务。',
                  'This conversation is running. This operation does not stop its work.')),
        Text(switch (action) {
          'archive' => _text('归档后从默认列表移出，历史消息仍保留，可随时恢复。',
              'Archive hides this conversation from default lists and preserves its history. You can restore it later.'),
          'delete' => _text('确认后将从项目会话列表移除。其他会话不受影响。',
              'This removes the selected conversation from project lists. Other conversations are unaffected.'),
          'restore' => _text('恢复不会新建会话或启动任务。',
              'Restore keeps the same conversation and does not start work.'),
          _ => _text('确认后只修改该会话的名称。',
              'Confirmation changes only this conversation’s name.'),
        }),
        if (_error != null || _proposal['error'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('${_error ?? _proposal['error']}',
                style: TextStyle(color: theme.colorScheme.error)),
          ),
        const SizedBox(height: 12),
        if (completed) ...[
          Text(status == 'cancelled'
              ? _text('已取消，未执行修改', 'Cancelled without changes')
              : '${_text('已完成', 'Completed')} · $label'),
          if (status == 'applied' &&
              action != 'delete' &&
              widget.onOpenSession != null)
            TextButton(
                onPressed: () => widget.onOpenSession!(
                    _proposal['project_id'] as String,
                    _proposal['session_id'] as String),
                child: Text(_text('打开原会话', 'Open conversation'))),
        ] else
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton(
              key: const Key('assistant-confirm-session-action'),
              style: deleting
                  ? FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.error,
                      foregroundColor: theme.colorScheme.onError)
                  : FilledButton.styleFrom(
                      backgroundColor:
                          WorkspaceAssistantStyle.accent(theme.brightness),
                      foregroundColor: theme.colorScheme.onPrimary),
              onPressed: widget.enabled && !_busy ? () => _decide(true) : null,
              child: Text(_busy
                  ? _text('正在处理…', 'Working…')
                  : '${_text('确认', 'Confirm')} $label'),
            ),
            TextButton(
              onPressed: !_busy ? () => _decide(false) : null,
              child: Text(_text('取消', 'Cancel')),
            ),
          ]),
      ]),
    );
  }
}
