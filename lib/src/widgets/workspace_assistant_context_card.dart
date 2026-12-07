import 'package:flutter/material.dart';
import '../bridge_client.dart';
import 'workspace_assistant_style.dart';
import 'workspace_assistant_history_dialog.dart';

/// Read-only query and target selection results supplied by the Bridge.
class WorkspaceAssistantContextCard extends StatelessWidget {
  const WorkspaceAssistantContextCard(
      {super.key,
      required this.client,
      required this.data,
      required this.onChoose,
      required this.onOpen,
      this.enabled = true});
  final BridgeClient client;
  final Map<String, dynamic> data;
  final Future<void> Function(String text, String? projectId, String? sessionId)
      onChoose;
  final Future<void> Function(String project, String session) onOpen;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    String t(String cn, String en) => zh ? cn : en;
    final settings = (data['settings'] as List? ?? []).whereType<Map>();
    final projects = (data['projects'] as List? ?? []).whereType<Map>();
    final sessions = (data['sessions'] as List? ?? []).whereType<Map>();
    final read = data['read_session'] as Map?;
    if (settings.isEmpty &&
        projects.isEmpty &&
        sessions.isEmpty &&
        read == null) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: WorkspaceAssistantStyle.card(Theme.of(context).brightness),
          borderRadius: BorderRadius.circular(12)),
      child: Material(
          color: Colors.transparent,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (projects.isNotEmpty)
              Text(t('选择项目', 'Choose a project'),
                  style: Theme.of(context).textTheme.titleSmall),
            for (final project in projects)
              ListTile(
                  title: Text('${project['name']}'),
                  subtitle: Text('${project['root_path'] ?? ''}'),
                  onTap: enabled
                      ? () => onChoose(
                          t('选择项目「${project['name']}」，路径 ${project['root_path']}，请继续刚才的请求。',
                              'Choose project ${project['name']} at ${project['root_path']}. Continue my previous request.'),
                          project['id'] as String,
                          null)
                      : null),
            if (sessions.isNotEmpty)
              Text(
                  t('请选择目标会话，选择后仍需确认修改',
                      'Choose the target. Changes still require confirmation.'),
                  style: Theme.of(context).textTheme.titleSmall),
            for (final session in sessions)
              ListTile(
                  title: Text('${session['title']}'),
                  subtitle: Text(
                      '${session['project_name'] ?? session['project_id']} · ${session['updated_at']}'),
                  onTap: enabled
                      ? () => onChoose(
                          t('选择会话「${session['title']}」，项目 ${session['project_name'] ?? session['project_id']}，更新时间 ${session['updated_at']}。请继续刚才的请求，先展示确认。',
                              'Choose conversation ${session['title']} in project ${session['project_name'] ?? session['project_id']}, updated ${session['updated_at']}. Continue my previous request and show confirmation first.'),
                          session['project_id'] as String,
                          session['session_id'] as String)
                      : null),
            if (settings.isNotEmpty)
              Text(t('当前设置 · 未进行修改', 'Current settings · No changes made'),
                  style: Theme.of(context).textTheme.titleSmall),
            for (final setting in settings)
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${setting['label']} · ${setting['scope']}'),
                        SelectableText('${setting['value']}'),
                        if (setting['editable'] != true)
                          Text(t('只读，不支持修改', 'Read only'))
                        else
                          TextButton(
                              onPressed: enabled
                                  ? () => onChoose(
                                      t('请修改「${setting['label']}」（${setting['scope']}），先询问我希望的新值，再展示差异让我确认。',
                                          'Help me change ${setting['label']} (${setting['scope']}). Ask for the new value, then show the diff for confirmation.'),
                                      null,
                                      null)
                                  : null,
                              child: Text(t('修改此项', 'Change this setting'))),
                      ])),
            if (read != null) ...[
              Text(t('只读查看 · 不启动任务', 'Read only · Does not start work'),
                  style: Theme.of(context).textTheme.titleSmall),
              Text('${read['title']}'),
              Wrap(spacing: 8, children: [
                TextButton(
                    onPressed: enabled
                        ? () => showDialog<void>(
                            context: context,
                            builder: (_) => WorkspaceAssistantHistoryDialog(
                                client: client,
                                sessionId: read['session_id'] as String,
                                title: '${read['title']}',
                                onOpen: () => onOpen(
                                    read['project_id'] as String,
                                    read['session_id'] as String)))
                        : null,
                    child: Text(t('只读查看历史', 'Read history'))),
                TextButton(
                    onPressed: enabled
                        ? () => onOpen(read['project_id'] as String,
                            read['session_id'] as String)
                        : null,
                    child: Text(t('打开原会话', 'Open conversation'))),
              ]),
            ],
          ])),
    );
  }
}
