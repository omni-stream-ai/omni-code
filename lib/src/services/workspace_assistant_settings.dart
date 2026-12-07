import 'dart:convert';
import 'package:crypto/crypto.dart';

import '../settings/app_settings.dart';
import '../bridge_client.dart';
import '../screens/direct_connection_scanner.dart';
import 'local_desktop_access.dart';
import 'workspace_assistant_remote_settings.dart';

class WorkspaceAssistantSettings {
  static bool isConnectionSetting(String key) =>
      key == 'app/bridge_url' ||
      key.startsWith('app/relay/') ||
      key == 'app/bridge_token';
  static Future<List<Map<String, dynamic>>> context(BridgeClient client,
          {bool includeRemote = false}) async =>
      [
        ...catalog(),
        if (includeRemote)
          ...await WorkspaceAssistantRemoteSettings.catalog(client),
      ];
  static const _labels = {
    'app_language': '界面语言',
    'theme_mode': '主题',
    'auto_task_analysis_enabled': '自动任务分析',
    'notification_sound_mode': '通知音效',
    'error_reporting_enabled': '错误报告',
    'auto_speak_replies': '自动朗读回复',
    'compress_assistant_replies': '压缩助手回复',
    'compress_assistant_reply_max_chars': '压缩回复字数',
    'desktop_shortcuts': '桌面快捷键',
    'call_mode_results_only': '仅播报收到和结果',
    'realtime_voice': '实时语音模型',
    'call_mode_wake_words': '唤醒词',
    'tts_provider': '语音合成服务',
    'asr_provider': '语音识别服务',
  };

  static bool _secret(String key) => [
        'api_key',
        'secret',
        'token',
        'password',
        'authorization',
        'client_key',
        'private_key',
        'apikey'
      ].any(key.toLowerCase().contains);

  static bool _metadata(String key) =>
      key.startsWith('ai_approval_') ||
      [
        'client_id',
        'cached_agents',
        'pending_client_auth_request_id',
        'last_selected_agent',
        'last_selected_provider_by_project',
        'last_selected_model_by_project'
      ].contains(key);

  static bool _readOnly(String key) =>
      _metadata(key) ||
      key == 'installed_plugins' ||
      key == 'bridge_token' ||
      key == 'realtime_voice';

  static const _options = <String, List<String>>{
    'app_language': ['system', 'zh', 'en'],
    'theme_mode': ['system', 'light', 'dark'],
    'tts_provider': ['system', 'bridgeLocal'],
    'asr_provider': ['system', 'bridgeLocal'],
    'notification_sound_mode': ['all', 'importantOnly', 'muted'],
    'ai_approval_max_risk': ['low', 'medium', 'high'],
  };

  static dynamic _redact(dynamic value) {
    if (value is Map) {
      return value.map((key, item) => MapEntry(
          key,
          _secret('$key')
              ? (item == null || '$item'.isEmpty ? '未配置' : '已配置')
              : _redact(item)));
    }
    if (value is List) return value.map(_redact).toList();
    return value;
  }

  static List<Map<String, dynamic>> catalog([AppSettings? settings]) {
    final values = _values(settings ?? appSettingsController.settings);
    final defaults = _values(AppSettings.defaults());
    final result = <Map<String, dynamic>>[];
    void visit(
        String path, dynamic value, dynamic defaultValue, bool readOnly) {
      final secret = _secret(path);
      if (value is Map && value.isNotEmpty) {
        for (final entry in value.entries) {
          final escaped =
              '${entry.key}'.replaceAll('~', '~0').replaceAll('/', '~1');
          visit('$path/$escaped', entry.value,
              defaultValue is Map ? defaultValue[entry.key] : null, readOnly);
        }
        return;
      }
      if (value is List && value.isNotEmpty) {
        for (var index = 0; index < value.length; index++) {
          visit(
              '$path/$index',
              value[index],
              defaultValue is List && index < defaultValue.length
                  ? defaultValue[index]
                  : null,
              readOnly);
        }
        return;
      }
      final root = path.split('/').first;
      result.add(<String, dynamic>{
        'key': 'app/$path',
        'label':
            '${_labels[root] ?? root}${path.contains('/') ? ' / ${path.substring(root.length + 1)}' : ''}',
        'scope': root == 'auto_task_analysis_enabled' ? '当前 Bridge' : '本机',
        'value': secret
            ? (value == null || '$value'.isEmpty ? '未配置' : '已配置')
            : _redact(value),
        'default_value': secret || readOnly || path.endsWith('/id')
            ? null
            : _redact(defaultValue),
        'editable': !readOnly &&
            !path.endsWith('/id') &&
            ![
              'relay/token',
              'relay/client_key',
              'relay/client_id',
              'relay/expires_at'
            ].contains(path) &&
            (!secret || value is String),
        if (_options.containsKey(path)) 'allowed_values': _options[path],
        'sensitive': secret,
        if (secret) 'revision': _revision('app/$path', value),
      });
    }

    for (final entry in values.entries) {
      if (_metadata(entry.key)) continue;
      visit(entry.key, entry.value, defaults[entry.key], _readOnly(entry.key));
    }
    return result;
  }

  static Map<String, dynamic> _values(AppSettings settings) {
    final values = settings.toJson();
    final providers = values['local_model_providers'] as List;
    for (var index = 0; index < providers.length; index++) {
      (providers[index] as Map)['api_key'] =
          settings.localModelProviders[index].apiKey;
    }
    return values;
  }

  static List<String> _parts(String name) => name
      .split('/')
      .map((part) => part.replaceAll('~1', '/').replaceAll('~0', '~'))
      .toList();
  static String _revision(String key, dynamic value) => sha256
      .convert(utf8.encode('$key\u0000${value is String ? value : ''}'))
      .toString();

  static dynamic _read(Map<String, dynamic> values, String name) {
    dynamic current = values;
    for (final part in _parts(name)) {
      current =
          current is List ? current[int.parse(part)] : (current as Map)[part];
    }
    return current;
  }

  static void _write(Map<String, dynamic> values, String name, dynamic value) {
    final parts = _parts(name);
    dynamic current = values;
    for (final part in parts.take(parts.length - 1)) {
      current =
          current is List ? current[int.parse(part)] : (current as Map)[part];
    }
    if (current is List) {
      current[int.parse(parts.last)] = value;
    } else {
      (current as Map)[parts.last] = value;
    }
  }

  static Future<Map<String, String>> applyLocal(
      List<Map<String, dynamic>> changes,
      {Map<String, String> secretValues = const {},
      Map<String, String> priorResults = const {},
      Future<void> Function(String key, String status)? onResult,
      BridgeClient? client}) async {
    final results = <String, String>{};
    final revision = client?.connectionRevision;
    if (changes.length > 1 &&
        changes.any((change) => isConnectionSetting(change['key'] as String))) {
      return {for (final change in changes) change['key'] as String: 'failed'};
    }
    for (final change in changes) {
      final key = change['key'] as String;
      if (priorResults[key] == 'applied') {
        results[key] = 'applied';
        continue;
      }
      if (client?.connectionRevision != revision) {
        results[key] = 'failed';
        continue;
      }
      if (WorkspaceAssistantRemoteSettings.owns(key) &&
          change['status'] != 'applied') {
        try {
          results[key] = client == null
              ? 'failed'
              : await WorkspaceAssistantRemoteSettings.apply(client, change,
                  secretValue: secretValues[key]);
        } catch (_) {
          results[key] = 'failed';
        }
        await onResult?.call(key, results[key]!);
        continue;
      }
      if (!key.startsWith('app/') || change['status'] == 'applied') continue;
      final name = key.substring(4);
      final current = _values(appSettingsController.settings);
      final item = catalog().where((item) => item['key'] == key).firstOrNull;
      if (item == null || item['editable'] != true) {
        results[key] = 'failed';
        continue;
      }
      final sensitive = change['sensitive'] == true;
      final value = sensitive
          ? (change['clear_secret'] == true ? '' : secretValues[key])
          : change['value'];
      if (sensitive && value == null) {
        results[key] = 'failed';
        continue;
      }
      if (jsonEncode(_read(current, name)) == jsonEncode(value)) {
        results[key] = 'applied';
        continue;
      }
      if (sensitive
          ? item['revision'] != change['before_revision']
          : jsonEncode(_read(current, name)) != jsonEncode(change['before'])) {
        results[key] = 'conflict';
        continue;
      }
      if (name == 'auto_task_analysis_enabled') {
        try {
          results[key] = client != null &&
                  await client.setAutomaticTaskAnalysis(value as bool)
              ? 'applied'
              : 'failed';
        } catch (_) {
          results[key] = 'failed';
        }
        await onResult?.call(key, results[key]!);
        continue;
      }
      try {
        if (name == 'bridge_url') {
          final origin = directAddressFromCode(value as String?);
          if (origin == null || origin != value || client == null) {
            throw StateError('Invalid connection address');
          }
          await client.verifyDirectBridge(origin);
          if (isLocalDesktopOrigin(origin)) {
            await client.verifyLocalDesktopAccess(origin);
          }
        }
        final saved = await appSettingsController.updateIf((settings) {
          final current = _values(settings);
          return jsonEncode(_read(current, name)) == jsonEncode(value) ||
              (sensitive
                  ? _revision(key, _read(current, name)) ==
                      change['before_revision']
                  : jsonEncode(_read(current, name)) ==
                      jsonEncode(change['before']));
        }, (settings) {
          final updated = Map<String, dynamic>.from(
              jsonDecode(jsonEncode(_values(settings))) as Map);
          if (jsonEncode(_read(updated, name)) == jsonEncode(value)) {
            return settings;
          }
          _write(updated, name, value);
          var next = AppSettings.fromJson(updated);
          if (name == 'bridge_url') {
            next =
                next.copyWith(bridgeToken: '', pendingClientAuthRequestId: '');
          }
          if (name == 'relay/origin') {
            next = next.copyWith(
                relay: next.relay
                    .signedOut()
                    .copyWith(clientKey: '', clientId: ''));
          }
          if (jsonEncode(_read(_values(next), name)) != jsonEncode(value)) {
            throw StateError('Invalid setting value');
          }
          return next;
        });
        results[key] = saved ? 'applied' : 'conflict';
      } catch (_) {
        results[key] = 'failed';
      }
      await onResult?.call(key, results[key]!);
    }
    return results;
  }
}
