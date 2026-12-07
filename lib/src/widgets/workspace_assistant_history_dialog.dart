import 'dart:io';

import 'package:flutter/material.dart';

import '../bridge_client.dart';
import '../message_file_citation.dart';
import '../models.dart';
import '../services/session_file_access.dart';
import '../theme/app_colors.dart';
import 'message_bubble.dart';
import 'session_file_preview.dart';

class WorkspaceAssistantHistoryDialog extends StatefulWidget {
  const WorkspaceAssistantHistoryDialog(
      {super.key,
      required this.client,
      required this.sessionId,
      required this.title,
      this.onOpen});
  final BridgeClient client;
  final String sessionId, title;
  final Future<void> Function()? onOpen;

  @override
  State<WorkspaceAssistantHistoryDialog> createState() =>
      _WorkspaceAssistantHistoryDialogState();
}

class _WorkspaceAssistantHistoryDialogState
    extends State<WorkspaceAssistantHistoryDialog> {
  final _messages = <ChatMessage>[];
  bool _busy = true;
  bool _hasMore = false;
  String? _cursor;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _text(String zh, String en) =>
      Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

  void _openFileCitation(String? href) {
    final path = CodexFileCitationSyntax.pathFromLink(href);
    if (path == null) return;
    showDialog<void>(
      context: context,
      builder: (_) => SessionFilePreview(
        access: SessionFileAccess(
          file: File(path),
          client: widget.client,
          sessionId: widget.sessionId,
          absoluteCitation: true,
        ),
        onOpenLink: _openFileCitation,
      ),
    );
  }

  Future<void> _load() async {
    final revision = widget.client.connectionRevision;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final page = await widget.client
          .listMessagesPage(widget.sessionId, beforeId: _cursor);
      if (!mounted || revision != widget.client.connectionRevision) return;
      setState(() {
        _messages.insertAll(0, page.messages);
        _hasMore = page.hasMore && page.nextCursor != null;
        _cursor = page.nextCursor;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 800),
        child: Column(children: [
          ListTile(
              title: ValueListenableBuilder<int>(
                  valueListenable: widget.client.sessionCacheRevision,
                  builder: (context, _, child) => Text(widget.client
                          .peekSessionById(widget.sessionId)?.title ??
                      widget.title)),
              subtitle: Text(_text('只读查看 · 不发送消息、不启动任务',
                  'Read only · Does not send messages or start work')),
              trailing: IconButton(
                  tooltip: _text('关闭', 'Close'),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context))),
          const Divider(height: 1),
          if (widget.onOpen != null)
            TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  widget.onOpen!();
                },
                child: Text(_text('打开原会话', 'Open conversation'))),
          if (_busy) const LinearProgressIndicator(),
          Expanded(
              child: ListView(padding: const EdgeInsets.all(16), children: [
            if (_hasMore)
              TextButton(
                  onPressed: _busy ? null : _load,
                  child: Text(_text('加载更早的消息', 'Load earlier messages'))),
            if (_error != null) ...[
              Text('$_error', style: TextStyle(color: theme.colorScheme.error)),
              TextButton(
                  onPressed: _busy ? null : _load,
                  child: Text(_text('重试', 'Retry'))),
            ],
            if (_messages.isEmpty && !_busy && _error == null)
              Text(
                  _text('此会话还没有历史消息', 'This conversation has no messages yet')),
            for (final message in _messages)
              Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          message.role == MessageRole.user
                              ? _text('用户', 'User')
                              : message.role == MessageRole.assistant
                                  ? _text('助手', 'Assistant')
                                  : _text('系统', 'System'),
                          style: theme.textTheme.labelMedium),
                      const SizedBox(height: 6),
                      MessageBody(
                          data: message.content,
                          textColor: AppColors.textFor(theme.brightness),
                          adaptiveTables: true,
                          onTapLink: _openFileCitation),
                    ],
                  )),
          ])),
        ]),
      ),
    );
  }
}
