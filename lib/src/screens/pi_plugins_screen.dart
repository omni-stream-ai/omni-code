import '../widgets/app_page_header.dart';
import '../widgets/workspace_page_navigation.dart';
import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../widgets/app_snack_bar.dart';
import '../app_routes.dart';
import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../models.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';

class PiPluginsScreen extends StatefulWidget {
  const PiPluginsScreen({super.key, this.client, this.pluginId});
  static const routeName = '/settings/pi-plugins';
  final BridgeClient? client;
  final String? pluginId;

  @override
  State<PiPluginsScreen> createState() => _PiPluginsScreenState();
}

class _PiPluginsScreenState extends State<PiPluginsScreen> {
  List<PiPlugin> _plugins = const [];
  List<ProjectSummary> _projects = const [];
  Object? _error;
  bool _loading = true;
  final Set<String> _busy = {};
  late int _connectionRevision;
  int _loadRequest = 0;
  BridgeClient get _client => widget.client ?? bridgeClient;

  @override
  void initState() {
    super.initState();
    _bindClient();
  }

  @override
  void didUpdateWidget(covariant PiPluginsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldClient = oldWidget.client ?? bridgeClient;
    if (oldClient == _client) return;
    oldClient.sessionCacheRevision.removeListener(_connectionChanged);
    _bindClient();
  }

  @override
  void dispose() {
    _client.sessionCacheRevision.removeListener(_connectionChanged);
    super.dispose();
  }

  void _bindClient() {
    _connectionRevision = _client.connectionRevision;
    _plugins = const [];
    _projects = const [];
    _busy.clear();
    _client.sessionCacheRevision.addListener(_connectionChanged);
    unawaited(_load());
  }

  void _connectionChanged() {
    if (_connectionRevision == _client.connectionRevision) return;
    _connectionRevision = _client.connectionRevision;
    _plugins = const [];
    _projects = const [];
    _busy.clear();
    unawaited(_load());
  }

  Future<void> _load() async {
    final request = ++_loadRequest;
    final client = _client;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final values =
          await Future.wait([client.getPiPlugins(), client.listProjects()]);
      if (!mounted || request != _loadRequest) return;
      setState(() {
        _plugins = values[0] as List<PiPlugin>;
        _projects = values[1] as List<ProjectSummary>;
        _loading = false;
      });
    } catch (error) {
      if (mounted && request == _loadRequest) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  Future<void> _run(String id, Future<PiPlugin?> Function() operation) async {
    final client = _client;
    final revision = client.connectionRevision;
    bool isCurrent() =>
        _client == client && client.connectionRevision == revision;
    setState(() => _busy.add(id));
    try {
      final replacement = await operation();
      if (mounted && isCurrent()) {
        setState(() => _plugins = [
              for (final plugin in _plugins)
                if (plugin.id != id)
                  plugin
                else if (replacement != null)
                  replacement,
            ]);
      }
    } catch (error) {
      if (mounted && isCurrent()) {
        ScaffoldMessenger.of(context).showSnackBar(AppSnackBar(
            isError: true,
            content: Text(context.l10n.piPluginOperationFailed('$error'))));
      }
    } finally {
      if (mounted && isCurrent()) setState(() => _busy.remove(id));
    }
  }

  Future<void> _install() async {
    final reload = await showPiPluginInstaller(
      context,
      client: _client,
      projects: _projects,
    );
    if (mounted && reload) await _load();
  }

  Future<void> _edit(PiPlugin plugin) async {
    final revision = _client.connectionRevision;
    final saved = await _openPiPluginEditor(
        context,
        (fullPage) => _EditDialog(
              fullPage: fullPage,
              plugin: plugin,
              projects: _projects,
              onSave: (result) async {
                _requireTarget(revision);
                await _client.updatePiPlugin(plugin.id,
                    projectIds: result.projectIds, config: result.config);
              },
            ));
    if (saved == true && mounted) await _load();
  }

  void _requireTarget(int revision) {
    if (!mounted || revision != _client.connectionRevision) {
      throw const _PiPluginTargetChanged();
    }
  }

  bool _confirmTarget(int revision) {
    if (revision == _client.connectionRevision) return true;
    ScaffoldMessenger.of(context).showSnackBar(AppSnackBar(
      isError: true,
      content: Text(context.l10n.piPluginTargetChanged),
    ));
    unawaited(_load());
    return false;
  }

  Future<void> _remove(PiPlugin plugin) async {
    final revision = _client.connectionRevision;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: Text(context.l10n.piPluginRemoveConfirm(plugin.name)),
                content: Text(context.l10n.piPluginPermissionWarning),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(context.l10n.cancel)),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(context.l10n.uninstall))
                ]));
    if (confirmed != true || !mounted || !_confirmTarget(revision)) return;
    await _run(plugin.id, () async {
      await _client.removePiPlugin(plugin.id);
      return null;
    });
  }

  @override
  Widget build(BuildContext context) => WorkspacePageNavigation(
        client: _client,
        activeRoute: widget.pluginId == null ? null : AppRouteKind.plugins,
        child: _buildContent(context),
      );

  Widget _buildContent(BuildContext context) {
    final l10n = context.l10n;
    final pluginId = widget.pluginId;
    final plugins = pluginId == null
        ? _plugins
        : _plugins.where((plugin) => plugin.id == pluginId).toList();
    return Scaffold(
      appBar: appPageHeader(context,
          title: Text(l10n.piPluginsTitle),
          showDrawer: pluginId == null,
          desktopContentWidth: AppSpacing.settingsDetailMaxWidth,
          actions: [
            IconButton(
                onPressed: _loading ? null : _load,
                tooltip: l10n.retry,
                icon: const Icon(Icons.refresh_rounded))
          ]),
      floatingActionButton: pluginId == null
          ? FloatingActionButton.extended(
              onPressed: _loading || _error != null ? null : _install,
              icon: const Icon(Icons.add_rounded),
              label: Text(l10n.piPluginAdd))
          : null,
      body: SafeArea(
          child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: AppSpacing.screenPadding, children: [
                Text(l10n.piPluginsSubtitle,
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: AppSpacing.compact),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.security_rounded, size: 18),
                  const SizedBox(width: 8),
                  Expanded(child: Text(l10n.piPluginPermissionWarning))
                ]),
                const SizedBox(height: AppSpacing.fieldGap),
                if (_loading)
                  const Center(child: CircularProgressIndicator())
                else if (_error != null)
                  Center(
                      child: Column(children: [
                    Text(l10n.piPluginLoadFailed('$_error')),
                    TextButton.icon(
                        onPressed: _load,
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(l10n.retry))
                  ]))
                else if (plugins.isEmpty)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 64),
                      child: Center(
                          child: Text(pluginId == null
                              ? l10n.piPluginEmpty
                              : l10n.pluginUnavailable)))
                else
                  ...plugins.map((plugin) => Padding(
                      padding:
                          const EdgeInsets.only(bottom: AppSpacing.compact),
                      child: _pluginCard(plugin))),
                const SizedBox(height: 88),
              ]))),
    );
  }

  Widget _pluginCard(PiPlugin plugin) {
    final l10n = context.l10n;
    final busy = _busy.contains(plugin.id);
    final scope = plugin.projectIds.isEmpty
        ? l10n.piPluginGlobal
        : plugin.projectIds
            .map((id) =>
                _projects
                    .where((p) => p.id == id)
                    .map((p) => p.name)
                    .firstOrNull ??
                id)
            .join(', ');
    return AppCard(
        flat: true,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.stack),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(plugin.name,
                      style: Theme.of(context).textTheme.titleMedium),
                  Text([
                    plugin.id,
                    if (plugin.version?.isNotEmpty == true)
                      'v${plugin.version}',
                    plugin.source.kind.name
                  ].join(' · '))
                ])),
            Switch(
                value: plugin.enabled,
                onChanged: busy
                    ? null
                    : (value) => _run(
                        plugin.id,
                        () =>
                            _client.updatePiPlugin(plugin.id, enabled: value)))
          ]),
          const SizedBox(height: 8),
          Text('${l10n.piPluginScope}: $scope'),
          if (plugin.permissions.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(
                    spacing: 6,
                    children: plugin.permissions
                        .map((p) => Chip(
                            label: Text(p),
                            visualDensity: VisualDensity.compact))
                        .toList())),
          if (plugin.validationError != null)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                    '${l10n.piPluginValidationFailed}: ${plugin.validationError}',
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error))),
          const SizedBox(height: 8),
          Row(children: [
            TextButton.icon(
                onPressed: busy
                    ? null
                    : () => _run(
                        plugin.id, () => _client.validatePiPlugin(plugin.id)),
                icon: const Icon(Icons.verified_outlined),
                label: Text(l10n.piPluginValidate)),
            IconButton(
                onPressed: busy ? null : () => _edit(plugin),
                tooltip: l10n.piPluginConfig,
                icon: const Icon(Icons.tune_rounded)),
            const Spacer(),
            IconButton(
                onPressed: busy ? null : () => _remove(plugin),
                tooltip: l10n.uninstall,
                icon: const Icon(Icons.delete_outline_rounded))
          ]),
          Text(l10n.piPluginNextTurnHint,
              style: Theme.of(context).textTheme.bodySmall),
        ]));
  }
}

Future<bool> showPiPluginInstaller(
  BuildContext context, {
  required BridgeClient client,
  required List<ProjectSummary> projects,
}) async {
  final revision = client.connectionRevision;
  final id = 'plugin-${const Uuid().v4().replaceAll('-', '').substring(0, 12)}';
  String? attemptedDraft;
  final saved = await _openPiPluginEditor(
      context,
      (fullPage) => _InstallDialog(
            fullPage: fullPage,
            projects: projects,
            onSave: (result) async {
              if (!context.mounted || revision != client.connectionRevision) {
                throw const _PiPluginTargetChanged();
              }
              final draft = jsonEncode([
                result.source.toJson(),
                result.fileName,
                result.contentBase64,
                result.projectIds,
                result.config,
              ]);
              if (attemptedDraft != null) {
                final plugins = await client.getPiPlugins();
                if (!context.mounted || revision != client.connectionRevision) {
                  throw const _PiPluginTargetChanged();
                }
                if (plugins.any((plugin) => plugin.id == id)) {
                  if (draft == attemptedDraft) return;
                  throw const _PiPluginAlreadyInstalled();
                }
              }
              attemptedDraft = draft;
              await client.installPiPlugin(
                source: result.source,
                id: id,
                contentBase64: result.contentBase64,
                fileName: result.fileName,
                projectIds: result.projectIds,
                config: result.config,
              );
            },
          ));
  return saved == true || attemptedDraft != null;
}

Future<bool?> _openPiPluginEditor(
  BuildContext context,
  Widget Function(bool fullPage) editor,
) {
  if (MediaQuery.sizeOf(context).width < 600) {
    return Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => editor(true)),
    );
  }
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => editor(false),
  );
}

class _InstallPiPlugin {
  const _InstallPiPlugin(this.source, this.contentBase64, this.fileName,
      this.projectIds, this.config);
  final PiPluginSource source;
  final String? contentBase64, fileName;
  final List<String> projectIds;
  final Map<String, dynamic> config;
}

class _PluginEdit {
  const _PluginEdit(this.projectIds, this.config);
  final List<String> projectIds;
  final Map<String, dynamic> config;
}

class _PiPluginTargetChanged implements Exception {
  const _PiPluginTargetChanged();
}

class _PiPluginAlreadyInstalled implements Exception {
  const _PiPluginAlreadyInstalled();
}

PiPluginSourceKind inferPiPluginSourceKind(String value, bool hasUpload) {
  if (hasUpload) return PiPluginSourceKind.upload;
  final source = value.trim().toLowerCase();
  if (source.startsWith('npm:')) return PiPluginSourceKind.npm;
  if (source.startsWith('git:') ||
      source.startsWith('git@') ||
      source.endsWith('.git') ||
      source.contains('github.com/') ||
      source.contains('gitlab.com/') ||
      source.contains('bitbucket.org/')) {
    return PiPluginSourceKind.git;
  }
  if (source.startsWith('http://') || source.startsWith('https://')) {
    return PiPluginSourceKind.url;
  }
  return PiPluginSourceKind.local;
}

class _InstallDialog extends StatefulWidget {
  const _InstallDialog({
    required this.projects,
    required this.onSave,
    required this.fullPage,
  });
  final List<ProjectSummary> projects;
  final bool fullPage;
  final Future<void> Function(_InstallPiPlugin) onSave;
  @override
  State<_InstallDialog> createState() => _InstallDialogState();
}

class _InstallDialogState extends State<_InstallDialog> {
  final source = TextEditingController(),
      config = TextEditingController(text: '{}');
  final selected = <String>{};
  XFile? file;
  String? error;
  bool projectScoped = false;
  bool preparing = false;
  @override
  void dispose() {
    source.dispose();
    config.dispose();
    super.dispose();
  }

  Future<void> chooseFile() async {
    final value = await openFile(acceptedTypeGroups: [
      const XTypeGroup(
          label: 'Pi extension', extensions: ['js', 'mjs', 'cjs', 'json'])
    ]);
    if (mounted && value != null) {
      setState(() => file = value);
    }
  }

  Future<void> submit() async {
    if (preparing) return;
    if (projectScoped && selected.isEmpty) {
      setState(() => error = context.l10n.piPluginSelectProject);
      return;
    }
    final sourceValue = source.text.trim();
    final upload = file;
    if (sourceValue.isEmpty && upload == null) {
      setState(() => error = context.l10n.piPluginMissingSource);
      return;
    }
    final projectIds = projectScoped ? selected.toList() : const <String>[];
    setState(() {
      error = null;
      preparing = true;
    });
    try {
      final parsed = jsonDecode(config.text);
      if (parsed is! Map<String, dynamic>) {
        throw const FormatException('Configuration must be a JSON object');
      }
      final encoded =
          upload == null ? null : base64Encode(await upload.readAsBytes());
      if (!mounted) return;
      await widget.onSave(_InstallPiPlugin(
          PiPluginSource(
              kind: inferPiPluginSourceKind(sourceValue, upload != null),
              value: upload?.name ?? sourceValue),
          encoded,
          upload?.name,
          projectIds,
          parsed));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = switch (e) {
            _PiPluginTargetChanged() => context.l10n.piPluginTargetChanged,
            _PiPluginAlreadyInstalled() =>
              context.l10n.piPluginAlreadyInstalled,
            FormatException() => context.l10n.piPluginInvalidConfig,
            _ => context.l10n.settingsDiagnosticSaveError,
          };
          preparing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => _buildPiPluginEditor(context,
          fullPage: widget.fullPage,
          busy: preparing,
          error: error,
          title: Text(context.l10n.piPluginAdd),
          fields: [
            TextField(
                controller: source,
                enabled: file == null && !preparing,
                decoration: InputDecoration(
                    labelText: context.l10n.piPluginSource,
                    helperText: context.l10n.piPluginSourceLocal,
                    helperMaxLines: 2)),
            ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(file?.name ?? context.l10n.piPluginSourceUpload),
                trailing: IconButton(
                    onPressed: preparing
                        ? null
                        : file == null
                            ? chooseFile
                            : () => setState(() => file = null),
                    tooltip: file == null
                        ? context.l10n.piPluginSourceUpload
                        : context.l10n.cancel,
                    icon: Icon(file == null
                        ? Icons.upload_file_rounded
                        : Icons.close_rounded))),
            _ScopeFields(
                projects: widget.projects,
                selected: selected,
                projectScoped: projectScoped,
                onScopeChanged: (value) =>
                    setState(() => projectScoped = value),
                onChanged: () => setState(() {})),
            TextField(
                controller: config,
                readOnly: preparing,
                minLines: 3,
                maxLines: 7,
                decoration:
                    InputDecoration(labelText: context.l10n.piPluginConfig))
          ],
          actions: [
            TextButton(
                onPressed: preparing ? null : () => Navigator.pop(context),
                child: Text(context.l10n.cancel)),
            FilledButton(
                onPressed: preparing ? null : submit,
                child: Text(context.l10n.install))
          ]);
}

class _EditDialog extends StatefulWidget {
  const _EditDialog({
    required this.plugin,
    required this.projects,
    required this.onSave,
    required this.fullPage,
  });
  final PiPlugin plugin;
  final bool fullPage;
  final List<ProjectSummary> projects;
  final Future<void> Function(_PluginEdit) onSave;
  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final selected = widget.plugin.projectIds.toSet();
  late bool projectScoped = selected.isNotEmpty;
  late final config = TextEditingController(
      text: const JsonEncoder.withIndent('  ').convert(widget.plugin.config));
  String? error;
  bool saving = false;
  @override
  void dispose() {
    config.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _buildPiPluginEditor(context,
          fullPage: widget.fullPage,
          busy: saving,
          error: error,
          title: Text(widget.plugin.name),
          fields: [
            _ScopeFields(
                projects: widget.projects,
                selected: selected,
                projectScoped: projectScoped,
                onScopeChanged: (value) =>
                    setState(() => projectScoped = value),
                onChanged: () => setState(() {})),
            TextField(
                controller: config,
                readOnly: saving,
                minLines: 4,
                maxLines: 10,
                decoration:
                    InputDecoration(labelText: context.l10n.piPluginConfig))
          ],
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(context),
                child: Text(context.l10n.cancel)),
            FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (projectScoped && selected.isEmpty) {
                          setState(
                              () => error = context.l10n.piPluginSelectProject);
                          return;
                        }
                        setState(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          final value = jsonDecode(config.text);
                          if (value is! Map<String, dynamic>) {
                            throw const FormatException(
                                'Configuration must be a JSON object');
                          }
                          await widget.onSave(_PluginEdit(
                              projectScoped ? selected.toList() : const [],
                              value));
                          if (context.mounted) Navigator.pop(context, true);
                        } catch (e) {
                          if (!mounted) return;
                          setState(() {
                            saving = false;
                            error = switch (e) {
                              _PiPluginTargetChanged() =>
                                context.l10n.piPluginTargetChanged,
                              FormatException() =>
                                context.l10n.piPluginInvalidConfig,
                              _ => context.l10n.settingsDiagnosticSaveError,
                            };
                          });
                        }
                      },
                child: Text(context.l10n.save))
          ]);
}

Widget _buildPiPluginEditor(
  BuildContext context, {
  required Widget title,
  required List<Widget> fields,
  required List<Widget> actions,
  required bool busy,
  required bool fullPage,
  required String? error,
}) {
  final errorNotice = error == null
      ? null
      : Semantics(
          liveRegion: true,
          child: Text(error,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        );
  final form = SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [...fields, if (!fullPage && errorNotice != null) errorNotice],
    ),
  );
  return Theme(
    data: AppTheme.settings(Theme.of(context)),
    child: PopScope(
      canPop: !busy,
      child: fullPage
          ? Scaffold(
              appBar: appPageHeader(context, title: title),
              body: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: form),
                      if (errorNotice != null) errorNotice,
                      OverflowBar(
                        alignment: MainAxisAlignment.end,
                        spacing: 8,
                        children: actions,
                      ),
                    ],
                  ),
                ),
              ),
            )
          : AlertDialog(
              title: title,
              content: SizedBox(width: 520, child: form),
              actions: actions,
            ),
    ),
  );
}

class _ScopeFields extends StatelessWidget {
  const _ScopeFields(
      {required this.projects,
      required this.selected,
      required this.projectScoped,
      required this.onScopeChanged,
      required this.onChanged});
  final List<ProjectSummary> projects;
  final Set<String> selected;
  final bool projectScoped;
  final ValueChanged<bool> onScopeChanged;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context) => ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(context.l10n.piPluginScope),
          subtitle: Text(projectScoped
              ? context.l10n.piPluginSelectedProjects
              : context.l10n.piPluginGlobal),
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: projectScoped,
              title: Text(context.l10n.piPluginSelectedProjects),
              onChanged: onScopeChanged,
            ),
            if (projectScoped)
              for (final p in projects)
                CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: selected.contains(p.id),
                    title: Text(p.name),
                    onChanged: (v) {
                      if (v == true) {
                        selected.add(p.id);
                      } else {
                        selected.remove(p.id);
                      }
                      onChanged();
                    }),
          ]);
}
