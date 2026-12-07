import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../omni_plugin_models.dart';
import '../plugins/omni_plugin_labels.dart';
import '../theme/app_spacing.dart';
import 'app_snack_bar.dart';
import 'workspace_agent_panel.dart' show agentText;

class OmniPluginSettingsDialog extends StatefulWidget {
  const OmniPluginSettingsDialog({
    super.key,
    required this.client,
    required this.plugin,
  });

  final BridgeClient client;
  final OmniPlugin plugin;

  @override
  State<OmniPluginSettingsDialog> createState() =>
      _OmniPluginSettingsDialogState();
}

enum _PluginAction { install, update, save }

class _OmniPluginSettingsDialogState extends State<OmniPluginSettingsDialog> {
  final _form = GlobalKey<FormState>();
  late final int _revision;
  late OmniPlugin _plugin = widget.plugin;
  late final _title =
      TextEditingController(text: widget.plugin.overview?.title);
  late final _order = TextEditingController(
    text: widget.plugin.overview?.order.toString(),
  );
  late bool _enabled = widget.plugin.enabled;
  _PluginAction? _action;
  String? _error;
  bool get _busy => _action != null;

  @override
  void initState() {
    super.initState();
    _revision = widget.client.connectionRevision;
  }

  @override
  void dispose() {
    _title.dispose();
    _order.dispose();
    super.dispose();
  }

  bool _isCurrentConnection() {
    if (_revision == widget.client.connectionRevision) return true;
    setState(() => _error = agentText(context, 'Bridge 连接已切换，请重新打开配置。',
        'The Bridge changed. Reopen these settings.'));
    return false;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate() || !_isCurrentConnection()) return;
    final title = _title.text.trim();
    setState(() {
      _action = _PluginAction.save;
      _error = null;
    });
    try {
      final plugin = await widget.client.updateOmniPlugin(
        _plugin.id,
        enabled: _enabled,
        overview: _plugin.overview == null
            ? null
            : OmniPluginOverview(
                title: title.isEmpty ? null : title,
                order: int.parse(_order.text),
              ),
      );
      if (!mounted) return;
      _plugin = plugin;
      if (ModalRoute.isCurrentOf(context) == true) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (!mounted) return;
      _error =
          agentText(context, '无法保存插件配置。', 'Could not save plugin settings.');
    } finally {
      if (mounted) setState(() => _action = null);
    }
  }

  Future<void> _applyPackage(_PluginAction action) async {
    if (!_isCurrentConnection()) return;
    setState(() {
      _action = action;
      _error = null;
    });
    try {
      final installing = action == _PluginAction.install;
      final plugin = installing
          ? await widget.client.installOmniPlugin(_plugin.id)
          : await widget.client.updateOmniPluginPackage(_plugin.id);
      if (!mounted) return;
      _plugin = plugin;
      if (installing) {
        _enabled = plugin.enabled;
        _title.text = plugin.overview?.title ?? '';
        _order.text = plugin.overview?.order.toString() ?? '';
      }
    } catch (error) {
      if (!mounted) return;
      _error = action == _PluginAction.install
          ? agentText(
              context, '无法安装插件。$error', 'Could not install the plugin. $error')
          : agentText(
              context, '无法更新插件。$error', 'Could not update the plugin. $error');
    } finally {
      if (mounted) setState(() => _action = null);
    }
  }

  Future<void> _copySkillPath(OmniPluginSkill skill) async {
    if (!_isCurrentConnection()) return;
    try {
      await Clipboard.setData(ClipboardData(text: skill.path));
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        AppSnackBar(content: Text(context.l10n.copied)),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _error =
          agentText(context, '无法复制技能文件路径。', 'Could not copy the skill path.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final plugin = _plugin;
    final openPencilIntro = !plugin.installed && plugin.id == 'openpencil';
    return AlertDialog(
      title: openPencilIntro
          ? Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    borderRadius:
                        BorderRadius.circular(AppSpacing.radiusControl),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.compact),
                    child: Icon(
                      Icons.design_services_outlined,
                      color: Theme.of(context).colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.stack),
                Expanded(child: Text(plugin.name)),
              ],
            )
          : Text(plugin.name),
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.section,
        vertical: AppSpacing.section,
      ),
      content: SizedBox(
        width: plugin.installed ? 390 : 440,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (plugin.installed)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(agentText(context, '启用插件', 'Enable plugin')),
                    value: _enabled,
                    onChanged: _busy
                        ? null
                        : (enabled) => setState(() => _enabled = enabled),
                  )
                else if (openPencilIntro)
                  const _OpenPencilIntroduction()
                else ...[
                  if (plugin.description.isNotEmpty) Text(plugin.description),
                  if (plugin.skillsAvailable) ...[
                    if (plugin.description.isNotEmpty)
                      const SizedBox(height: AppSpacing.stack),
                    Text(agentText(
                      context,
                      '随附技能会一起安装到 Bridge 主机，安装后可复制技能文件路径。',
                      'Bundled skills are installed on the Bridge host. Their file paths can be copied after installation.',
                    )),
                  ],
                ],
                if (plugin.installed && plugin.overview != null) ...[
                  const SizedBox(height: AppSpacing.stack),
                  TextFormField(
                    key: const Key('omni-plugin-overview-title'),
                    enabled: !_busy,
                    controller: _title,
                    maxLength: OmniPluginOverview.maxTitleLength,
                    decoration: InputDecoration(
                      labelText: agentText(
                          context, '会话概览标题', 'Session overview title'),
                      hintText: omniPluginOverviewTitle(
                        context,
                        plugin.id,
                        null,
                        plugin.defaultOverviewTitle,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.compact),
                  TextFormField(
                    key: const Key('omni-plugin-overview-order'),
                    enabled: !_busy,
                    controller: _order,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(3),
                    ],
                    validator: (value) {
                      final order = int.tryParse(value ?? '');
                      if (order == null ||
                          order < 0 ||
                          order > OmniPluginOverview.maxOrder) {
                        return agentText(context, '请输入 0–999。',
                            'Enter a number from 0 to 999.');
                      }
                      return null;
                    },
                    decoration: InputDecoration(
                      labelText: agentText(
                          context, '会话概览顺序', 'Session overview order'),
                      helperText: agentText(
                        context,
                        '数字越小越靠前。Markdown 为 100，Git 为 200，工作区助手为 300。',
                        'Lower numbers come first. Markdown is 100, Git is 200, and Workspace agent is 300.',
                      ),
                      helperMaxLines: 3,
                    ),
                  ),
                ],
                if (!openPencilIntro &&
                    plugin.previewExtensions.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.stack),
                  Text(
                    agentText(context, '预览格式', 'Preview formats'),
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: AppSpacing.micro),
                  Text(plugin.previewExtensions
                      .map((ext) => '.$ext')
                      .join(' · ')),
                ],
                if (plugin.skills.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.stack),
                  Text(
                    agentText(context, 'Bridge 上的技能文件',
                        'Skill files on the Bridge host'),
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  for (final skill in plugin.skills)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(skill.name),
                      subtitle: Text(skill.path,
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      trailing: IconButton(
                        key: ValueKey('omni-plugin-copy-skill-${skill.name}'),
                        tooltip: agentText(
                          context,
                          '复制 ${skill.name} 的路径',
                          'Copy ${skill.name} path',
                        ),
                        onPressed: _busy ? null : () => _copySkillPath(skill),
                        icon: const Icon(Icons.copy_outlined),
                      ),
                    ),
                  Text(
                    agentText(
                      context,
                      '更新插件包可能覆盖手动修改的技能文件。',
                      'Updating the plugin package may replace skill files you edit manually.',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                if (plugin.installed && plugin.updateAvailable) ...[
                  const SizedBox(height: AppSpacing.compact),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _applyPackage(_PluginAction.update),
                      icon: const Icon(Icons.system_update_alt_outlined),
                      label: Text(_action == _PluginAction.update
                          ? agentText(context, '正在更新…', 'Updating…')
                          : agentText(context, '更新插件', 'Update plugin')),
                    ),
                  ),
                ],
                if (_error case final error?) ...[
                  const SizedBox(height: AppSpacing.stack),
                  Text(error,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(plugin.installed ? l10n.cancel : l10n.close),
        ),
        if (plugin.installed)
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(l10n.save),
          )
        else
          FilledButton(
            onPressed:
                _busy ? null : () => _applyPackage(_PluginAction.install),
            child: Text(_action == _PluginAction.install
                ? agentText(context, '正在安装…', 'Installing…')
                : l10n.install),
          ),
      ],
    );
  }
}

class _OpenPencilIntroduction extends StatelessWidget {
  const _OpenPencilIntroduction();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          agentText(
            context,
            '在 Omni Code 里查看项目设计稿，并用随附技能让 Agent 创建、修改和验收画板。',
            'View your project designs in Omni Code, and use the bundled skills to let an agent create, revise, and check artboards.',
          ),
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.block),
        _IntroductionRow(
          icon: Icons.view_sidebar_outlined,
          title: agentText(
              context, '会话概览里的设计稿', 'Design files in the session overview'),
          description: agentText(
            context,
            '自动列出当前项目的 .op 文件。安装后可在这里调整概览栏目的标题和顺序。',
            'Lists the current project’s .op files. After installation, you can change the section title and order here.',
          ),
        ),
        const SizedBox(height: AppSpacing.stack),
        _IntroductionRow(
          icon: Icons.zoom_in_rounded,
          title:
              agentText(context, '会话内只读预览', 'Read-only preview in the session'),
          description: agentText(
            context,
            '点击会话正文或概览里的设计稿链接即可打开，支持翻页、缩放和适应窗口。',
            'Open designs from links in the conversation or the overview. Switch pages, zoom, or fit the design to the window.',
          ),
        ),
        const SizedBox(height: AppSpacing.block),
        const Divider(height: 1),
        const SizedBox(height: AppSpacing.block),
        Semantics(
          header: true,
          child: Text(
            agentText(context, '随附技能', 'Bundled skills'),
            style: theme.textTheme.titleSmall,
          ),
        ),
        const SizedBox(height: AppSpacing.stack),
        _IntroductionRow(
          icon: Icons.design_services_outlined,
          title: 'openpencil-design',
          description: agentText(
            context,
            'OpenPencil 官方技能，提供画板、组件和导出的操作指引。',
            'The official OpenPencil skill for working with artboards and components and exporting designs.',
          ),
        ),
        const SizedBox(height: AppSpacing.stack),
        _IntroductionRow(
          icon: Icons.fact_check_outlined,
          title: 'design-draft',
          description: agentText(
            context,
            '指导 Agent 按项目约定交付设计稿。附带通用 .op 校验，并会复用项目已有的验收脚本。',
            'Guides the agent through project design conventions. Includes a general .op checker and uses the project’s existing checks.',
          ),
        ),
        const SizedBox(height: AppSpacing.block),
        Text(
          agentText(
            context,
            '技能随插件安装到 Bridge 主机。安装后可在这里复制技能文件路径。',
            'Skills are installed with the plugin on the Bridge host. After installation, you can copy their file paths here.',
          ),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _IntroductionRow extends StatelessWidget {
  const _IntroductionRow({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: AppSpacing.compact),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleSmall),
              const SizedBox(height: AppSpacing.textStack),
              Text(
                description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
