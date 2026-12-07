import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../bridge_client.dart';
import '../services/workspace_assistant_settings.dart';
import '../settings/app_settings.dart';
import '../settings/app_settings_store.dart';
import 'workspace_assistant_style.dart';

class WorkspaceAssistantSettingsCard extends StatefulWidget {
  const WorkspaceAssistantSettingsCard({
    super.key,
    required this.client,
    required this.messageId,
    required this.proposal,
    required this.onRefresh,
    this.onViewSettings,
    this.projectId,
    this.enabled = true,
    this.resultStore,
  });
  final BridgeClient client;
  final String messageId;
  final String? projectId;
  final Map<String, dynamic> proposal;
  final Future<void> Function() onRefresh;
  final Future<void> Function()? onViewSettings;
  final bool enabled;
  final AppSettingsStore? resultStore;

  @override
  State<WorkspaceAssistantSettingsCard> createState() =>
      _WorkspaceAssistantSettingsCardState();
}

class _WorkspaceAssistantSettingsCardState
    extends State<WorkspaceAssistantSettingsCard> {
  late Map<String, dynamic> _proposal = widget.proposal;
  bool _busy = false;
  Object? _error;
  final _secretInputs = <String, TextEditingController>{};
  late final AppSettingsStore _resultStore = widget.resultStore ??
      createAppSettingsStore(
          name:
              'omni-assistant-confirmation-${sha256.convert(utf8.encode('${widget.client.baseUrl}/${widget.messageId}'))}');
  String? _executionId;
  final _results = <String, String>{};

  @override
  void dispose() {
    for (final controller in _secretInputs.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String _text(String zh, String en) =>
      Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

  @override
  void didUpdateWidget(WorkspaceAssistantSettingsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_busy) _proposal = widget.proposal;
  }

  List<Map<String, dynamic>> get _changes => (_proposal['changes'] as List)
      .map((item) => Map<String, dynamic>.from(item as Map))
      .toList();

  Future<void> _decide(bool confirm) async {
    if (_busy || !widget.enabled) return;
    final local = _changes.any((change) =>
        '${change['key']}'.startsWith('app/') ||
        '${change['key']}'.startsWith('external/'));
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (local && confirm && _executionId == null) {
        final saved = await _resultStore.read();
        if (saved != null) {
          final data = jsonDecode(saved) as Map;
          _executionId = data['execution_id'] as String?;
          _results
              .addAll(Map<String, String>.from(data['results'] as Map? ?? {}));
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error;
        });
      }
      return;
    }
    final secretValues = {
      for (final entry in _secretInputs.entries) entry.key: entry.value.text
    };
    if (confirm &&
        _changes.any((change) =>
            change['sensitive'] == true &&
            change['clear_secret'] != true &&
            change['status'] != 'applied' &&
            _results[change['key']] != 'applied' &&
            (secretValues[change['key']] ?? '').isEmpty)) {
      setState(() {
        _busy = false;
        _error = _text(
            '请在遮蔽输入框中填写新密钥。', 'Enter the new credential in the masked field.');
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final revision = widget.client.connectionRevision;
    final conversation = widget.client.workspaceConversationId;
    try {
      if (local && confirm) {
        _executionId ??= const Uuid().v4();
        await _resultStore.write(
            jsonEncode({'execution_id': _executionId, 'results': _results}));
        final prepared = Map<String, dynamic>.from(await widget.client
            .workspaceAgentRequest(
                action:
                    '/chat/${Uri.encodeComponent(widget.messageId)}/settings',
                method: 'POST',
                projectId: widget.projectId,
                body: {
              'confirm': true,
              'prepare': true,
              'execution_id': _executionId,
              'client_settings': await WorkspaceAssistantSettings.context(
                  widget.client,
                  includeRemote: true)
            }) as Map);
        if (!mounted ||
            revision != widget.client.connectionRevision ||
            conversation != widget.client.workspaceConversationId) {
          return;
        }
        setState(() => _proposal = prepared);
        if (prepared['cancelled'] == true ||
            prepared['execution_id'] != _executionId) {
          await _resultStore.write('{}');
          _executionId = null;
          await widget.onRefresh();
          return;
        }
      }
      final results = confirm
          // Confirmation has been persisted before any device write.
          ? await WorkspaceAssistantSettings.applyLocal(_changes,
              secretValues: secretValues,
              client: widget.client,
              priorResults: _results,
              onResult: local
                  ? (key, value) async {
                      _results[key] = value;
                      await _resultStore.write(jsonEncode(
                          {'execution_id': _executionId, 'results': _results}));
                    }
                  : null)
          : <String, String>{};
      if (!mounted ||
          revision != widget.client.connectionRevision ||
          conversation != widget.client.workspaceConversationId) {
        if (mounted) {
          setState(() {
            for (final change
                in (_proposal['changes'] as List).whereType<Map>()) {
              if (_results[change['key']] != null) {
                change['status'] = _results[change['key']];
              }
            }
            _error = _text('连接已变更。已保存逐项结果，返回原连接后可同步。',
                'Connection changed. Results are saved and can be synchronized on the original connection.');
          });
        }
        return;
      }
      final currentSettings = await WorkspaceAssistantSettings.context(
          widget.client,
          includeRemote: _changes
              .any((change) => '${change['key']}'.startsWith('external/')));
      if (!mounted ||
          revision != widget.client.connectionRevision ||
          conversation != widget.client.workspaceConversationId) {
        return;
      }
      final result = await widget.client.workspaceAgentRequest(
        action: '/chat/${Uri.encodeComponent(widget.messageId)}/settings',
        method: 'POST',
        projectId: widget.projectId,
        body: {
          'confirm': confirm,
          if (_executionId != null) 'execution_id': _executionId,
          'local_results': results,
          'client_settings': currentSettings,
          'secret_values': {
            for (final entry in secretValues.entries)
              if (!entry.key.startsWith('app/') &&
                  !entry.key.startsWith('external/'))
                entry.key: entry.value
          }
        },
      );
      if (!mounted ||
          revision != widget.client.connectionRevision ||
          conversation != widget.client.workspaceConversationId) {
        return;
      }
      setState(() => _proposal = Map<String, dynamic>.from(result as Map));
      if (local) {
        await _resultStore.write('{}');
        _executionId = null;
        _results.clear();
      }
      for (final change in _changes) {
        if (change['status'] == 'applied' || change['status'] == 'cancelled') {
          _secretInputs[change['key']]?.clear();
        }
      }
      await widget.onRefresh();
    } catch (error) {
      if (mounted && revision == widget.client.connectionRevision) {
        setState(() {
          for (final change
              in (_proposal['changes'] as List).whereType<Map>()) {
            if (_results[change['key']] != null) {
              change['status'] = _results[change['key']];
            }
          }
          _error = _results.isEmpty
              ? error
              : _text('以下为实际写入结果；同步失败，可重试同步，不会重复修改。',
                  'Actual write results are shown below. Synchronization failed; retry to report them without repeating writes.');
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _value(dynamic value) => switch (value) {
        true => _text('开启', 'On'),
        false => _text('关闭', 'Off'),
        String text => text,
        _ => jsonEncode(value),
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final changes = _changes;
    final complete = _proposal['cancelled'] == true ||
        (changes.every((change) => change['status'] == 'applied') &&
            _proposal['execution_id'] == null);
    final local = changes.any((change) =>
        '${change['key']}'.startsWith('app/') ||
        '${change['key']}'.startsWith('external/'));
    final sameDevice = !local ||
        _proposal['client_id'] == appSettingsController.settings.clientId;
    final appliedCount =
        changes.where((change) => change['status'] == 'applied').length;
    final hasResults = changes.any((change) => change['status'] != 'pending');
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: WorkspaceAssistantStyle.card(theme.brightness),
          borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
            _proposal['cancelled'] == true
                ? _text('已取消修改', 'Changes cancelled')
                : complete
                    ? _text('✓ 已更新设置', '✓ Settings updated')
                    : hasResults
                        ? _text('设置变更结果', 'Settings change results')
                        : _text('确认设置变更', 'Confirm settings changes'),
            style: theme.textTheme.titleMedium
                ?.copyWith(fontSize: 17, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Text(_proposal['cancelled'] == true
            ? _text('已取消未完成的修改。', 'Pending changes were cancelled.')
            : hasResults
                ? _text('已更新 $appliedCount 项，以下为逐项结果。',
                    '$appliedCount settings updated. Review each result below.')
                : _text('确认前，当前设置保持不变。',
                    'Settings stay unchanged until you confirm.')),
        const SizedBox(height: 12),
        if (changes.any((change) =>
            change['key'] == 'app/bridge_url' ||
            change['key'] == 'app/relay/origin'))
          Text(_text('更换连接地址会清除旧地址的授权，需要重新连接或登录。',
              'Changing the connection address clears the old authorization and requires reconnection or sign-in.')),
        LayoutBuilder(
            builder: (context, constraints) => Column(children: [
                  if (constraints.maxWidth >= 480)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(children: [
                          for (final title in [
                            _text('设置项', 'Setting'),
                            appliedCount > 0
                                ? _text('修改前／当前值', 'Previous / current value')
                                : _text('当前值', 'Current value'),
                            appliedCount > 0
                                ? _text('修改后／拟修改为', 'Updated / proposed value')
                                : _text('拟修改为', 'Proposed value')
                          ])
                            Expanded(
                                child: Text(title,
                                    style: theme.textTheme.labelMedium)),
                        ])),
                  for (final change in changes)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Builder(builder: (context) {
                          final applied = change['status'] == 'applied';
                          final status = switch (change['status']) {
                            'applied' => _text('✓ 已更新', '✓ Updated'),
                            'failed' => _text('! 未更新', '! Not updated'),
                            'conflict' => _text('! 当前值已变化，请重新确认',
                                '! Current value changed; confirm again'),
                            'cancelled' => _text('已取消', 'Cancelled'),
                            _ => _text('待确认', 'Awaiting confirmation'),
                          };
                          final cells = [
                            Text(
                                '${change['label']}\n${change['scope']}\n$status'),
                            Text(_value(change['before']),
                                style: TextStyle(
                                    decoration: applied
                                        ? TextDecoration.lineThrough
                                        : null)),
                            Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                    color: WorkspaceAssistantStyle.tint(
                                        theme.brightness),
                                    borderRadius: BorderRadius.circular(8)),
                                child: change['sensitive'] == true &&
                                        change['clear_secret'] != true &&
                                        !applied &&
                                        change['status'] != 'cancelled'
                                    ? TextField(
                                        key: ValueKey(
                                            'assistant-setting-secret-${change['key']}'),
                                        controller: _secretInputs.putIfAbsent(
                                            change['key'] as String,
                                            TextEditingController.new),
                                        obscureText: true,
                                        enableSuggestions: false,
                                        autocorrect: false,
                                        enabled: !_busy && sameDevice,
                                        decoration: InputDecoration(
                                            labelText: _text(
                                                '输入新密钥', 'New credential')),
                                      )
                                    : SelectableText(change['sensitive'] ==
                                                true &&
                                            applied
                                        ? _text('配置已更新', 'Credential updated')
                                        : _value(change['value']))),
                          ];
                          return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (constraints.maxWidth >= 480)
                                  Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        for (final cell in cells)
                                          Expanded(
                                              child: Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          right: 8),
                                                  child: cell)),
                                      ])
                                else ...[
                                  cells[0],
                                  const SizedBox(height: 6),
                                  Text(applied
                                      ? _text('修改前', 'Previous value')
                                      : _text('当前值', 'Current value')),
                                  cells[1],
                                  Text(applied
                                      ? _text('→ 修改后', '→ Updated value')
                                      : _text('→ 拟修改为', '→ Proposed value')),
                                  cells[2],
                                ],
                                if (change['error'] != null)
                                  Text('${change['error']}',
                                      style: TextStyle(
                                          color: theme.colorScheme.error)),
                                const Divider(),
                              ]);
                        })),
                ])),
        if (!sameDevice)
          Text(_text('请在原设备确认本机设置。',
              'Confirm these device settings on the original device.')),
        if (_error != null)
          Text('$_error', style: TextStyle(color: theme.colorScheme.error)),
        if (hasResults && widget.onViewSettings != null)
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed:
                  widget.enabled && !_busy ? widget.onViewSettings : null,
              child: Text(_text('查看当前设置', 'View current settings')),
            ),
          ),
        if (!complete)
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor:
                        WorkspaceAssistantStyle.accent(theme.brightness),
                    foregroundColor: theme.colorScheme.onPrimary),
                onPressed: widget.enabled && !_busy && sameDevice
                    ? () => _decide(true)
                    : null,
                child: Text(_busy
                    ? _text('正在写入…', 'Saving…')
                    : _text('确认修改', 'Confirm changes'))),
            TextButton(
                onPressed:
                    !_busy && sameDevice && _proposal['execution_id'] == null
                        ? () => _decide(false)
                        : null,
                child: Text(_text('取消', 'Cancel'))),
          ]),
      ]),
    );
  }
}
