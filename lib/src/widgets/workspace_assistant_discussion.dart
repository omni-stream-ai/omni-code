import 'package:flutter/material.dart';

import '../bridge_client.dart';
import 'workspace_assistant_style.dart';
import 'workspace_assistant_history_dialog.dart';

class WorkspaceAssistantDiscussion extends StatefulWidget {
  const WorkspaceAssistantDiscussion({
    super.key,
    required this.client,
    required this.messageId,
    required this.discussion,
    required this.onOpenSession,
    this.enabled = true,
    this.onRefresh,
  });

  final BridgeClient client;
  final String messageId;
  final Map<String, dynamic> discussion;
  final Future<void> Function(String projectId, String sessionId) onOpenSession;
  final bool enabled;
  final Future<void> Function()? onRefresh;

  @override
  State<WorkspaceAssistantDiscussion> createState() =>
      _WorkspaceAssistantDiscussionState();
}

class _WorkspaceAssistantDiscussionState
    extends State<WorkspaceAssistantDiscussion> {
  bool _expanded = false;
  bool _creating = false;
  Object? _error;
  bool _managing = false;
  bool _creationError = true;

  String _text(String zh, String en) =>
      Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

  String _sessionTitle(Map match) =>
      widget.client.peekSessionById(match['session_id'] as String)?.title ??
      match['title'] as String? ??
      '';

  Future<void> _create() async {
    if (_creating || !widget.enabled) return;
    final revision = widget.client.connectionRevision;
    final conversation = widget.client.workspaceConversationId;
    setState(() {
      _creating = true;
      _creationError = true;
      _error = null;
    });
    try {
      final session = await widget.client.workspaceAgentRequest(
        action: '/chat/${Uri.encodeComponent(widget.messageId)}/create-session',
        method: 'POST',
        projectId: widget.discussion['project_id'] as String,
      ) as Map;
      if (!mounted ||
          widget.client.connectionRevision != revision ||
          widget.client.workspaceConversationId != conversation) {
        return;
      }
      await widget.onOpenSession(
          session['project_id'] as String, session['id'] as String);
    } catch (error) {
      if (mounted && widget.client.connectionRevision == revision) {
        setState(() => _error = error);
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _manage(Map match, String action) async {
    if (_managing || _creating) return;
    if (action == 'read') {
      await showDialog<void>(
          context: context,
          builder: (context) => WorkspaceAssistantHistoryDialog(
                client: widget.client,
                sessionId: match['session_id'] as String,
                title: _sessionTitle(match),
                onOpen: () => widget.onOpenSession(
                    widget.discussion['project_id'] as String,
                    match['session_id'] as String),
              ));
      return;
    }
    String? title;
    if (action == 'rename') {
      title = await showDialog<String>(
          context: context,
          builder: (context) =>
              _RenameSessionDialog(title: _sessionTitle(match)));
      if (title == null || title.isEmpty || !mounted) return;
    }
    if (!mounted) return;
    setState(() {
      _managing = true;
      _error = null;
      _creationError = false;
    });
    try {
      final proposal = await widget.client.workspaceAgentRequest(
          action: '/session-actions',
          method: 'POST',
          projectId: widget.discussion['project_id'] as String,
          body: {
            'session_id': match['session_id'],
            'action': action,
            if (title != null) 'title': title
          });
      if (action == 'restore') {
        await widget.client.workspaceAgentRequest(
            action:
                '/chat/${Uri.encodeComponent((proposal as Map)['id'] as String)}/session-action',
            projectId: widget.discussion['project_id'] as String,
            method: 'POST',
            body: {'confirm': true});
        await widget.client.listSessions(forceRefresh: true);
      }
      await widget.onRefresh?.call();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _managing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final matches = (widget.discussion['related_sessions'] as List? ?? [])
        .whereType<Map>()
        .toList();
    final muted = WorkspaceAssistantStyle.muted(theme.brightness);
    final accent = WorkspaceAssistantStyle.accent(theme.brightness);
    final visible = _expanded ? matches : matches.take(3);
    final incomplete = widget.discussion['search_incomplete'] == true;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          '${_text('相关会话', 'Related conversations')} / ${widget.discussion['project_name']}',
          style: theme.textTheme.titleSmall?.copyWith(fontSize: 16),
        ),
        const SizedBox(height: 8),
        if (incomplete)
          Text(
              _text('历史未能完整检查，以下仅展示已确认的关联。',
                  'History could not be fully checked. Only verified matches are shown.'),
              style: theme.textTheme.bodySmall?.copyWith(color: muted)),
        if (matches.isEmpty && !incomplete)
          Text(_text('未找到相关会话', 'No related conversations found'),
              style: theme.textTheme.bodySmall?.copyWith(color: muted)),
        for (final match in visible)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: WorkspaceAssistantStyle.card(theme.brightness),
              borderRadius: BorderRadius.circular(12),
              child: ListTile(
                key: ValueKey('assistant-related-${match['session_id']}'),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                minVerticalPadding: 8,
                minTileHeight: 66,
                minLeadingWidth: 20,
                horizontalTitleGap: 13,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                leading: Text(
                    (matches.indexOf(match) + 1).toString().padLeft(2, '0'),
                    style: TextStyle(fontSize: 12, color: accent)),
                title: ValueListenableBuilder<int>(
                    valueListenable: widget.client.sessionCacheRevision,
                    builder: (context, _, child) => Text(_sessionTitle(match),
                        style: theme.textTheme.titleSmall)),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(match['reason'] as String? ?? '',
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: muted)),
                        if (match['archived'] == true) ...[
                          Text(_text('已归档', 'Archived'),
                              style: theme.textTheme.labelSmall),
                          if (widget.onRefresh != null)
                            TextButton(
                                onPressed:
                                    widget.enabled && !_creating && !_managing
                                        ? () => _manage(match, 'restore')
                                        : null,
                                child: Text(_text('恢复到会话列表',
                                    'Restore to conversation list'))),
                        ],
                      ]),
                ),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.arrow_outward_rounded, size: 18, color: accent),
                  if (widget.onRefresh != null)
                    PopupMenuButton<String>(
                      enabled: widget.enabled && !_creating && !_managing,
                      tooltip: _text('管理会话', 'Manage conversation'),
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 32),
                      icon: Icon(Icons.more_horiz_rounded,
                          size: 16, color: muted),
                      onSelected: (action) => _manage(match, action),
                      itemBuilder: (context) => [
                        PopupMenuItem(
                            value: 'read',
                            child: Text(_text('只读查看', 'Read only'))),
                        PopupMenuItem(
                            value: 'rename',
                            child: Text(_text('重命名', 'Rename'))),
                        if (match['archived'] == true)
                          PopupMenuItem(
                              value: 'restore',
                              child: Text(_text(
                                  '恢复到会话列表', 'Restore to conversation list')))
                        else
                          PopupMenuItem(
                              value: 'archive',
                              child: Text(_text('归档', 'Archive'))),
                        PopupMenuItem(
                            value: 'delete',
                            child: Text(_text('删除', 'Delete'))),
                      ],
                    ),
                ]),
                onTap: !widget.enabled || _creating
                    ? null
                    : () => widget.onOpenSession(
                        widget.discussion['project_id'] as String,
                        match['session_id'] as String),
              ),
            ),
          ),
        const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 8, children: [
          if ((widget.discussion['instruction'] as String? ?? '')
              .trim()
              .isNotEmpty)
            FilledButton.icon(
              key: const Key('assistant-create-requirement-session'),
              onPressed: widget.enabled && !_creating ? _create : null,
              icon: _creating
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.add_rounded, size: 18),
              label: Text(_creating
                  ? _text('正在创建…', 'Creating…')
                  : _text(
                      '新建会话处理此需求', 'Start a conversation for this request')),
            ),
          if (matches.length > 3)
            TextButton(
              style: TextButton.styleFrom(
                  backgroundColor:
                      WorkspaceAssistantStyle.tint(theme.brightness)),
              key: const Key('assistant-related-view-more'),
              onPressed: () => setState(() => _expanded = !_expanded),
              child: Text(_expanded
                  ? _text('收起', 'Show less')
                  : _text('查看更多', 'View more')),
            ),
        ]),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${_creationError ? _text('未能创建会话，需求已保留，可重试。', 'Could not create the conversation. Your request is preserved; retry when ready.') : _text('操作未完成，可重试。', 'The operation could not be completed. Try again.')}\n$_error',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.error),
            ),
          ),
      ]),
    );
  }
}

class _RenameSessionDialog extends StatefulWidget {
  const _RenameSessionDialog({required this.title});
  final String title;
  @override
  State<_RenameSessionDialog> createState() => _RenameSessionDialogState();
}

class _RenameSessionDialogState extends State<_RenameSessionDialog> {
  late final _controller = TextEditingController(text: widget.title);
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    return AlertDialog(
      title: Text(chinese ? '新名称' : 'New name'),
      content:
          TextField(controller: _controller, autofocus: true, maxLength: 200),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(chinese ? '取消' : 'Cancel')),
        TextButton(
            onPressed: () => Navigator.pop(context, _controller.text.trim()),
            child: Text(chinese ? '核对修改' : 'Review change')),
      ],
    );
  }
}
