import 'package:flutter/material.dart';

import '../agent_plugin_models.dart';
import '../agent_runtime_plugin_models.dart';
import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../plugins/speech_plugin_models.dart';
import '../plugins/speech_plugin_registry.dart';
import '../theme/app_spacing.dart';
import 'agent_plugins_section.dart';
import 'plugin_list.dart';
import 'agent_runtime_auth_dialog.dart';
import 'workspace_agent_panel.dart' show agentText;

typedef AgentRuntimePluginMatch = ({String name, Widget row});

class AgentRuntimePluginsSection extends StatefulWidget {
  const AgentRuntimePluginsSection({
    super.key,
    required this.client,
    required this.registry,
    required this.indexes,
    this.query = '',
    this.searchResults,
  });

  final BridgeClient client;
  final SpeechPluginRegistry registry;
  final List<SpeechPluginRepositoryIndex> indexes;
  final String query;
  final Widget Function(List<AgentRuntimePluginMatch>)? searchResults;

  @override
  State<AgentRuntimePluginsSection> createState() =>
      _AgentRuntimePluginsSectionState();
}

class _AgentRuntimePluginsSectionState
    extends State<AgentRuntimePluginsSection> {
  late Future<List<AgentRuntimePlugin>> _plugins =
      widget.client.getAgentRuntimePlugins();

  void _refresh() {
    if (mounted) {
      setState(() {
        _plugins = widget.client.getAgentRuntimePlugins();
      });
    }
  }

  Future<void> _open(
    String title,
    AgentRuntimePlugin? plugin,
    SpeechPluginRepositoryEntry? entry,
  ) async {
    final revision = widget.client.connectionRevision;
    await showDialog<void>(
      context: context,
      builder: (_) => _RuntimePluginDialog(
        client: widget.client,
        registry: widget.registry,
        revision: revision,
        title: title,
        plugin: plugin,
        entry: entry,
      ),
    );
    _refresh();
  }

  Future<void> _addAcp() async {
    final revision = widget.client.connectionRevision;
    await showDialog<void>(
      context: context,
      builder: (_) => _AddAcpDialog(client: widget.client, revision: revision),
    );
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<AgentRuntimePlugin>>(
      future: _plugins,
      builder: (context, snapshot) {
        final installed = {
          for (final plugin in snapshot.data ?? <AgentRuntimePlugin>[])
            plugin.id: plugin,
        };
        final entries = <String, SpeechPluginRepositoryEntry>{};
        for (final index in widget.indexes) {
          for (final entry in index.plugins) {
            if (entry.hasCapability('agent_runtime') ||
                entry.type == 'agent_runtime') {
              entries.putIfAbsent(entry.id, () => entry);
            }
          }
        }
        final query = widget.query.trim().toLowerCase();
        final locale = Localizations.localeOf(context).toLanguageTag();
        final rows = <AgentRuntimePluginMatch>[];
        for (final id in {...installed.keys, ...entries.keys}) {
          final plugin = installed[id];
          final entry = entries[id];
          final title = entry?.localizedName(locale) ?? plugin!.name;
          final description =
              entry?.localizedDescription(locale) ?? plugin!.description;
          if (query.isNotEmpty &&
              !query.split(RegExp(r'\s+')).every(
                    (term) =>
                        '$id $title $description'.toLowerCase().contains(term),
                  )) {
            continue;
          }
          rows.add((
            name: title,
            row: PluginRow(
              key: ValueKey('agent-runtime-$id'),
              icon: Icons.smart_toy_outlined,
              title: title,
              detail: description,
              source: entry?.sourceName,
              active: plugin?.ready == true,
              status: _status(context, plugin),
              onTap: () => _open(title, plugin, entry),
            )
          ));
        }
        if (widget.searchResults case final buildResults?) {
          return buildResults(rows);
        }
        if (rows.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: AppSpacing.section),
            Row(
              children: [
                Expanded(
                  child: Text(
                    agentText(context, 'Agent', 'Agent'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (query.isEmpty && installed.containsKey('acp'))
                  TextButton.icon(
                    onPressed: _addAcp,
                    icon: const Icon(Icons.add),
                    label: Text(agentText(context, '添加 ACP', 'Add ACP')),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.compact),
            PluginList(rows: [for (final item in rows) item.row]),
          ],
        );
      },
    );
  }
}

String _status(BuildContext context, AgentRuntimePlugin? plugin) {
  if (plugin?.installed != true) {
    return agentText(context, '未安装', 'Not installed');
  }
  if (plugin?.enabled != true) return agentText(context, '已停用', 'Disabled');
  if (plugin?.ready == true) return agentText(context, '已就绪', 'Ready');
  return agentText(context, '需要配置', 'Setup required');
}

class _RuntimePluginDialog extends StatefulWidget {
  const _RuntimePluginDialog({
    required this.client,
    required this.registry,
    required this.revision,
    required this.title,
    required this.plugin,
    required this.entry,
  });

  final BridgeClient client;
  final SpeechPluginRegistry registry;
  final int revision;
  final String title;
  final AgentRuntimePlugin? plugin;
  final SpeechPluginRepositoryEntry? entry;

  @override
  State<_RuntimePluginDialog> createState() => _RuntimePluginDialogState();
}

class _RuntimePluginDialogState extends State<_RuntimePluginDialog> {
  late AgentRuntimePlugin? _plugin = widget.plugin;
  String? _result;
  bool _running = false;

  String get _id => widget.plugin?.id ?? widget.entry!.id;

  void _ensureCurrent() {
    if (widget.client.connectionRevision != widget.revision) {
      throw StateError('Bridge connection changed');
    }
  }

  Future<void> _run(Future<String?> Function() action) async {
    setState(() {
      _running = true;
      _result = null;
    });
    try {
      _ensureCurrent();
      final result = await action();
      _ensureCurrent();
      final plugins = await widget.client.getAgentRuntimePlugins();
      if (!mounted) return;
      setState(() {
        _plugin = plugins.where((plugin) => plugin.id == _id).firstOrNull;
        _result = result;
      });
    } catch (error) {
      if (mounted) setState(() => _result = '$error');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<String?> _install() async {
    final entry = widget.entry;
    final manifest = entry == null
        ? null
        : await widget.registry.readManifest(entry.resolvedManifestUrl);
    if (manifest != null && manifest['id'] != _id) {
      throw const FormatException(
          'Plugin manifest ID does not match the catalog');
    }
    _ensureCurrent();
    await widget.client.installAgentRuntimePlugin(_id, manifest: manifest);
    return null;
  }

  Future<void> _configure(AgentRuntimePlugin plugin) async {
    var token = '';
    var model = plugin.defaultModel ?? '';
    var endpoint = plugin.acpEndpoint ?? '';
    var command = plugin.acpCommand ?? '';
    var args = plugin.acpArgs.join('\n');
    var http = plugin.acpProfile == 'generic_http';
    var clearToken = false;
    final flexibleTransport = plugin.isAcp;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(agentText(context, '配置运行时', 'Configure runtime')),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (flexibleTransport)
                DropdownButtonFormField<bool>(
                  initialValue: http,
                  items: [
                    DropdownMenuItem(
                      value: false,
                      child: Text(agentText(context, 'ACP stdio', 'ACP stdio')),
                    ),
                    DropdownMenuItem(
                      value: true,
                      child: Text(agentText(context, 'ACP HTTP', 'ACP HTTP')),
                    ),
                  ],
                  onChanged: (value) =>
                      setDialogState(() => http = value == true),
                  decoration: InputDecoration(
                    labelText: agentText(context, '连接方式', 'Transport'),
                  ),
                ),
              if (flexibleTransport && http)
                TextFormField(
                  initialValue: endpoint,
                  onChanged: (value) => endpoint = value,
                  decoration: InputDecoration(
                    labelText: agentText(context, '服务地址', 'Endpoint URL'),
                  ),
                ),
              if (flexibleTransport && !http) ...[
                TextFormField(
                  initialValue: command,
                  onChanged: (value) => command = value,
                  decoration: InputDecoration(
                    labelText: agentText(
                        context, 'Bridge 主机上的命令', 'Command on Bridge host'),
                  ),
                ),
                TextFormField(
                  initialValue: args,
                  maxLines: 3,
                  onChanged: (value) => args = value,
                  decoration: InputDecoration(
                    labelText: agentText(
                        context, '参数（每行一个）', 'Arguments (one per line)'),
                  ),
                ),
              ],
              if (!flexibleTransport && plugin.isAdapter)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(agentText(context, '适配器契约', 'Adapter contract')),
                  subtitle: Text(
                    [
                      plugin.contract,
                      if (plugin.manifestEndpoint != null)
                        plugin.manifestEndpoint!
                      else if (plugin.manifestCommand != null)
                        [
                          plugin.manifestCommand!,
                          ...plugin.manifestArgs,
                        ].join(' '),
                    ].join(' · '),
                  ),
                ),
              TextFormField(
                initialValue: model,
                onChanged: (value) => model = value,
                decoration: InputDecoration(
                  labelText: agentText(context, '默认模型', 'Default model'),
                ),
              ),
              TextFormField(
                obscureText: true,
                enabled: !clearToken,
                onChanged: (value) => token = value,
                decoration: InputDecoration(
                  labelText: agentText(context, '访问令牌', 'Access token'),
                  hintText: plugin.hasToken
                      ? agentText(context, '已保存', 'Saved')
                      : null,
                ),
              ),
              if (plugin.hasToken)
                CheckboxListTile(
                  value: clearToken,
                  title:
                      Text(agentText(context, '清除已保存的令牌', 'Clear saved token')),
                  onChanged: (value) =>
                      setDialogState(() => clearToken = value == true),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(context.l10n.save),
            ),
          ],
        ),
      ),
    );
    if (!mounted || saved != true) return;
    await _run(() async {
      await widget.client.configureAcpAgentRuntime(
        _id,
        authToken: clearToken
            ? ''
            : token.isEmpty
                ? null
                : token,
        defaultModel: model,
        profile: flexibleTransport ? (http ? 'generic_http' : 'stdio') : null,
        endpoint: flexibleTransport && http ? endpoint : null,
        command: flexibleTransport && !http ? command : null,
        args: flexibleTransport && !http
            ? args
                .split(String.fromCharCode(10))
                .where((arg) => arg.trim().isNotEmpty)
                .toList()
            : null,
      );
      return null;
    });
  }

  Future<void> _configurePolicy(AgentRuntimePlugin plugin) async {
    var lifecycle = plugin.lifecycle;
    var idle = plugin.idleTimeoutSeconds.toString();
    var grace = plugin.shutdownGraceSeconds.toString();
    var maxProcesses = plugin.maxProcessesPerPlugin.toString();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(agentText(context, '生命周期', 'Lifecycle')),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: lifecycle,
                items: [
                  DropdownMenuItem(
                    value: 'turn',
                    child: Text(agentText(context, '每回合', 'Per turn')),
                  ),
                  DropdownMenuItem(
                    value: 'session',
                    child: Text(agentText(context, '按会话复用', 'Per session')),
                  ),
                ],
                onChanged: (value) =>
                    setDialogState(() => lifecycle = value ?? 'session'),
                decoration: InputDecoration(
                  labelText: agentText(context, '运行方式', 'Lifecycle'),
                ),
              ),
              TextFormField(
                initialValue: idle,
                keyboardType: TextInputType.number,
                onChanged: (value) => idle = value,
                decoration: InputDecoration(
                  labelText: agentText(
                      context, '会话空闲关闭时间（秒）', 'Session idle timeout (seconds)'),
                ),
              ),
              TextFormField(
                initialValue: grace,
                keyboardType: TextInputType.number,
                onChanged: (value) => grace = value,
                decoration: InputDecoration(
                  labelText: agentText(
                      context, '关闭等待时间（秒）', 'Shutdown grace (seconds)'),
                ),
              ),
              TextFormField(
                initialValue: maxProcesses,
                keyboardType: TextInputType.number,
                onChanged: (value) => maxProcesses = value,
                decoration: InputDecoration(
                  labelText: agentText(context, '最大进程数', 'Maximum processes'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(context.l10n.save),
            ),
          ],
        ),
      ),
    );
    if (!mounted || saved != true) return;
    final idleSeconds = int.tryParse(idle);
    final graceSeconds = int.tryParse(grace);
    final processLimit = int.tryParse(maxProcesses);
    if (idleSeconds == null || graceSeconds == null || processLimit == null) {
      setState(() =>
          _result = agentText(context, '请输入有效数字。', 'Enter valid numbers.'));
      return;
    }
    await _run(() async {
      await widget.client.configureAgentRuntimePolicy(
        _id,
        lifecycle: lifecycle,
        idleTimeoutSeconds: idleSeconds,
        shutdownGraceSeconds: graceSeconds,
        maxProcessesPerPlugin: processLimit,
      );
      return null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final plugin = _plugin;
    final entry = widget.entry;
    final installed = plugin?.installed == true;
    final update = installed &&
        entry?.version.isNotEmpty == true &&
        entry?.version != plugin?.version;
    // An installed record can still be unusable when its adapter binary is
    // missing or an older install points at a command that no longer exists.
    // Offer a reinstall so the plugin can repair itself from the registry.
    final needsRepair = installed && plugin?.ready != true;
    final locale = Localizations.localeOf(context).toLanguageTag();
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: SizedBox(
        width: 460,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(entry?.localizedDescription(locale) ??
                plugin?.description ??
                ''),
            if (entry?.sourceName.isNotEmpty == true) Text(entry!.sourceName),
            Text(_status(context, plugin)),
            if (plugin?.message case final message?) Text(message),
            if (installed)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(agentText(context, '启用插件', 'Enable plugin')),
                value: plugin!.enabled,
                onChanged: _running
                    ? null
                    : (enabled) => _run(() async {
                          await widget.client
                              .enableAgentRuntimePlugin(_id, enabled);
                          return null;
                        }),
              ),
            if (installed && plugin!.supportsProbe)
              OutlinedButton(
                onPressed: _running
                    ? null
                    : () => _run(() async {
                          final result =
                              await widget.client.probeAgentRuntimePlugin(_id);
                          if (!context.mounted) return null;
                          return result['message'] as String? ??
                              (result['success'] == true
                                  ? agentText(context, '连接测试通过',
                                      'Connection test passed')
                                  : agentText(context, '连接测试失败',
                                      'Connection test failed'));
                        }),
                child: Text(agentText(context, '测试连接', 'Test connection')),
              ),
            if (installed && plugin!.supportsAuth)
              OutlinedButton(
                key: const Key('agent-runtime-auth'),
                onPressed: _running
                    ? null
                    : () => showDialog<void>(
                          context: context,
                          builder: (_) => AgentRuntimeAuthDialog(
                            client: widget.client,
                            plugin: plugin,
                          ),
                        ),
                child: Text(agentText(context, '登录', 'Sign in')),
              ),
            if (plugin?.providerId != null)
              OutlinedButton(
                onPressed: _running ? null : () => _configure(plugin!),
                child: Text(agentText(context, '配置', 'Configure')),
              ),
            if (installed)
              OutlinedButton(
                onPressed: _running ? null : () => _configurePolicy(plugin!),
                child: Text(agentText(context, '生命周期', 'Lifecycle')),
              ),
            if (plugin?.isAcp == true)
              OutlinedButton.icon(
                onPressed: _running
                    ? null
                    : () async {
                        await showDialog<void>(
                          context: context,
                          builder: (_) => _AddAcpDialog(
                            client: widget.client,
                            revision: widget.client.connectionRevision,
                          ),
                        );
                        if (mounted) {
                          setState(() {
                            _result = agentText(
                              context,
                              '新的 ACP 配置已添加。关闭后可在列表中管理它。',
                              'The new ACP configuration was added. Close this dialog to manage it in the list.',
                            );
                          });
                        }
                      },
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(
                    agentText(context, '添加 ACP 配置', 'Add ACP configuration')),
              ),
            if (plugin?.enabled == true && plugin!.supportsNativeExtensions)
              OutlinedButton(
                onPressed: _running
                    ? null
                    : () => showDialog<void>(
                          context: context,
                          builder: (_) => _NativeExtensionsDialog(
                            client: widget.client,
                            plugin: plugin,
                          ),
                        ),
                child: Text(
                    agentText(context, '管理原生扩展', 'Manage native extensions')),
              ),
            if (_running) const LinearProgressIndicator(),
            if (_result case final message?)
              Semantics(liveRegion: true, child: Text(message)),
          ],
        ),
      ),
      actions: [
        if (installed)
          TextButton(
            onPressed: _running
                ? null
                : () => _run(() async {
                      await widget.client.uninstallAgentRuntimePlugin(_id);
                      if (mounted &&
                          widget.entry == null &&
                          plugin?.providerId != null) {
                        Navigator.of(this.context).pop();
                      }
                      return null;
                    }),
            child: Text(agentText(context, '卸载', 'Uninstall')),
          ),
        TextButton(
          onPressed: _running ? null : () => Navigator.of(context).pop(),
          child: Text(context.l10n.close),
        ),
        if (!installed || update || needsRepair)
          FilledButton(
            onPressed: _running ? null : () => _run(_install),
            child: Text(update
                ? agentText(context, '更新', 'Update')
                : installed
                    ? agentText(context, '重新安装', 'Reinstall')
                    : agentText(context, '安装', 'Install')),
          ),
      ],
    );
  }
}

class _NativeExtensionsDialog extends StatefulWidget {
  const _NativeExtensionsDialog({required this.client, required this.plugin});

  final BridgeClient client;
  final AgentRuntimePlugin plugin;

  @override
  State<_NativeExtensionsDialog> createState() =>
      _NativeExtensionsDialogState();
}

class _NativeExtensionsDialogState extends State<_NativeExtensionsDialog> {
  late final _manager = AgentPluginManager(
    client: widget.client,
    agent: widget.plugin.id == 'codex' ? PluginAgent.codex : PluginAgent.claude,
    runtimePluginId:
        widget.plugin.supportsNativeExtensions ? null : widget.plugin.id,
  )..load();

  @override
  void dispose() {
    _manager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.plugin.name),
        scrollable: true,
        content:
            SizedBox(width: 540, child: AgentPluginsSection(manager: _manager)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.close),
          ),
        ],
      );
}

class _AddAcpDialog extends StatefulWidget {
  const _AddAcpDialog({required this.client, required this.revision});

  final BridgeClient client;
  final int revision;

  @override
  State<_AddAcpDialog> createState() => _AddAcpDialogState();
}

class _AddAcpDialogState extends State<_AddAcpDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _entryPoint = TextEditingController();
  final _args = TextEditingController();
  bool _http = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _entryPoint.dispose();
    _args.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (widget.revision != widget.client.connectionRevision) {
        throw StateError('Bridge connection changed');
      }
      final id = 'acp-${BridgeClient.newClientSessionId()}';
      final capability = <String, dynamic>{
        'contract': 'acp/1',
        if (_http) 'endpoint': _entryPoint.text.trim(),
        if (!_http) 'command': _entryPoint.text.trim(),
        if (!_http)
          'args':
              _args.text.split('\n').where((arg) => arg.isNotEmpty).toList(),
      };
      await widget.client.installAgentRuntimePlugin(id, manifest: {
        'schema_version': 1,
        'id': id,
        'name': _name.text.trim(),
        'version': '1.0.0',
        'tags': ['agent', 'acp'],
        'capabilities': ['agent_runtime'],
        'capability_configs': {'agent_runtime': capability},
      });
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    String? requiredValue(String? value) => value?.trim().isNotEmpty == true
        ? null
        : agentText(context, '请填写此项', 'Required');

    return AlertDialog(
      title: Text(agentText(context, '添加 ACP Agent', 'Add ACP agent')),
      scrollable: true,
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                enabled: !_saving,
                decoration: InputDecoration(
                    labelText: agentText(context, '名称', 'Name')),
                validator: requiredValue,
              ),
              DropdownButtonFormField<bool>(
                initialValue: _http,
                items: const [
                  DropdownMenuItem(value: false, child: Text('ACP stdio')),
                  DropdownMenuItem(value: true, child: Text('ACP HTTP')),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                          _http = value ?? false;
                          _entryPoint.clear();
                        }),
              ),
              TextFormField(
                controller: _entryPoint,
                enabled: !_saving,
                decoration: InputDecoration(
                  labelText: _http
                      ? agentText(context, '服务地址', 'Endpoint URL')
                      : agentText(context, 'Bridge 主机上的可执行命令',
                          'Executable on the Bridge host'),
                ),
                validator: requiredValue,
              ),
              if (!_http)
                TextFormField(
                  controller: _args,
                  enabled: !_saving,
                  maxLines: 3,
                  decoration: InputDecoration(
                      labelText: agentText(
                          context, '参数（每行一个）', 'Arguments (one per line)')),
                ),
              if (_saving) const LinearProgressIndicator(),
              if (_error case final error?) Text(error),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(agentText(context, '添加', 'Add')),
        ),
      ],
    );
  }
}
