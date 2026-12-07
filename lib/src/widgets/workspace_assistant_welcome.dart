import 'package:flutter/material.dart';
import 'workspace_assistant_style.dart';

class WorkspaceAssistantWelcome extends StatelessWidget {
  const WorkspaceAssistantWelcome({super.key, required this.onPrompt});
  final ValueChanged<String> onPrompt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    String t(String cn, String en) => zh ? cn : en;
    final settings = t('查看当前设置', 'Review current settings');
    final discussion = t('我想讨论一个项目需求', 'I want to discuss a project request');
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          MediaQuery.sizeOf(context).width < 600 ? 16 : 0,
          24,
          MediaQuery.sizeOf(context).width < 600 ? 16 : 0,
          16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('工作区助手', 'Workspace assistant'),
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: WorkspaceAssistantStyle.accent(theme.brightness))),
        const SizedBox(height: 12),
        Text(t('可以讨论项目需求、查询设置或管理历史会话。',
            'Discuss project requests, review settings, or manage past conversations.')),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: WorkspaceAssistantStyle.card(theme.brightness),
              borderRadius: BorderRadius.circular(12)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(t('从这里开始', 'Start here'),
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontSize: 17, fontWeight: FontWeight.w600)),
            const SizedBox(height: 16),
            for (final item in [
              (
                t('讨论需求', 'Discuss a request'),
                t('断网后能恢复草稿吗？', 'Can drafts recover after going offline?')
              ),
              (t('查看设置', 'Review settings'), settings),
            ]) ...[
              Material(
                  color: theme.brightness == Brightness.light
                      ? Colors.white
                      : WorkspaceAssistantStyle.screen(theme.brightness),
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => onPrompt(item.$2),
                      child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.$1,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: theme.colorScheme.onSurface)),
                                const SizedBox(height: 4),
                                Text(item.$2, style: theme.textTheme.bodySmall),
                              ])))),
              const SizedBox(height: 6),
            ],
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton(
                  onPressed: () => onPrompt(discussion),
                  child: Text(t('讨论项目需求', 'Discuss a project'))),
              TextButton(
                  style: TextButton.styleFrom(
                      backgroundColor:
                          WorkspaceAssistantStyle.tint(theme.brightness)),
                  onPressed: () => onPrompt(settings),
                  child: Text(t('查看设置', 'Review settings'))),
            ]),
          ]),
        ),
      ]),
    );
  }
}
