import '../bridge_client.dart';
import '../bridge_speech_models.dart';
import 'dart:convert';
import 'package:crypto/crypto.dart';

class WorkspaceAssistantRemoteSettings {
  static bool owns(String key) =>
      key.startsWith('external/speech/') || key.startsWith('external/mcp/');

  static String _revision(dynamic value) =>
      sha256.convert(utf8.encode(jsonEncode(value))).toString();

  static List<Map<String, dynamic>> _mcpFields(
      String profile, String name, Map config) {
    final result = <Map<String, dynamic>>[];
    void visit(String path, dynamic value) {
      if (value is Map) {
        for (final entry in value.entries) {
          visit(
              '$path/${'${entry.key}'.replaceAll('~', '~0').replaceAll('/', '~1')}',
              entry.value);
        }
      } else {
        final secret =
            RegExp(r'env/|headers/|token|secret|password|api.?key|authorization',
                        caseSensitive: false)
                    .hasMatch(path) ||
                path == '/args';
        final key =
            'external/mcp/${Uri.encodeComponent(profile)}/${Uri.encodeComponent(name)}/${secret ? 'secret_' : ''}${Uri.encodeComponent(path)}';
        result.add({
          ..._setting(
              key,
              'MCP · $name · ${path.substring(1)}',
              secret
                  ? (value == null || '$value'.isEmpty ? '未配置' : '已配置')
                  : value,
              defaultValue: path == '/enabled' ? true : null),
          'scope': '当前 Bridge · MCP 配置 $profile',
          'sensitive': secret,
          if (secret) 'revision': _revision(value),
          if (secret && value is List) 'secret_json': true,
        });
      }
    }

    visit('', {'enabled': true, ...config});
    return result;
  }

  static Future<List<Map<String, dynamic>>> _mcpCatalog(
      BridgeClient client) async {
    try {
      final profiles =
          await client.listCodexProfiles().timeout(const Duration(seconds: 2));
      final ids = {'default', ...profiles.map((profile) => profile.id)};
      final groups = await Future.wait(ids.map((id) async {
        try {
          final config = await client
              .mcpRequest('config', profileId: id)
              .timeout(const Duration(seconds: 2));
          return <Map<String, dynamic>>[
            for (final entry in (config['servers'] as Map).entries)
              ..._mcpFields(id, '${entry.key}', entry.value as Map),
          ];
        } catch (_) {
          return [
            _setting('external/mcp/${Uri.encodeComponent(id)}/status',
                'MCP · $id', '当前不可用',
                editable: false)
          ];
        }
      }));
      return groups.expand((items) => items).toList();
    } catch (_) {
      return [
        _setting('external/mcp/status', 'MCP 服务配置', '当前不可用', editable: false)
      ];
    }
  }

  static Map<String, dynamic> _setting(String key, String label, dynamic value,
          {dynamic defaultValue,
          bool editable = true,
          List<dynamic>? options}) =>
      {
        'key': key,
        'label': label,
        'value': value,
        'scope': '当前 Bridge',
        'editable': editable,
        'default_value': defaultValue,
        if (key.endsWith('/threshold')) 'value_type': 'number_or_null',
        if (key.endsWith('/speaker_id')) 'value_type': 'string_or_null',
        if (options != null) 'allowed_values': options,
      };

  static Future<List<Map<String, dynamic>>> catalog(BridgeClient client) async {
    final results = await Future.wait([
      _mcpCatalog(client),
      () async {
        try {
          final filter = await client
              .getSpeakerFilter()
              .timeout(const Duration(seconds: 2));
          return [
            _setting('external/speech/filter/enabled', '声纹过滤', filter.enabled,
                defaultValue: false),
            _setting(
                'external/speech/filter/speaker_id', '目标说话人', filter.speakerId),
            _setting(
                'external/speech/filter/threshold', '声纹匹配阈值', filter.threshold),
          ];
        } catch (_) {
          return [
            _setting('external/speech/filter/status', '声纹过滤', '当前不可用',
                editable: false)
          ];
        }
      }(),
      () async {
        try {
          final status = await client
              .getSpeechStatus()
              .timeout(const Duration(seconds: 2));
          return [
            _setting(
                'external/speech/models',
                '语音模型',
                [
                  for (final model in status.models)
                    {
                      'id': model.id,
                      'name': model.displayName,
                      'installed': model.installed
                    }
                ],
                editable: false),
            for (final model in status.models.where((model) =>
                model.installed && model.kind == SpeechModelKind.tts))
              _setting(
                  'external/speech/voice/${model.id}',
                  '${model.displayName} · 音色',
                  status.voices.voiceForModel(model.id) ?? model.defaultVoice,
                  defaultValue: model.defaultVoice,
                  options: model.voices.isEmpty ? null : model.voices),
          ];
        } catch (_) {
          return [
            _setting('external/speech/status', 'Bridge 语音服务', '当前不可用',
                editable: false)
          ];
        }
      }(),
    ]);
    return results.expand((items) => items).toList();
  }

  static Future<String> apply(BridgeClient client, Map<String, dynamic> change,
      {String? secretValue}) async {
    final revision = client.connectionRevision;
    final key = change['key'] as String;
    if (key.startsWith('external/mcp/')) {
      final parts = key.split('/');
      if (parts.length != 5) return 'failed';
      final profile = Uri.decodeComponent(parts[2]);
      final name = Uri.decodeComponent(parts[3]);
      final current = await client.mcpRequest('config', profileId: profile);
      if (revision != client.connectionRevision) return 'failed';
      final config = (current['servers'] as Map)[name];
      if (config is! Map) return 'failed';
      final item = _mcpFields(profile, name, config)
          .where((item) => item['key'] == key)
          .firstOrNull;
      if (item == null) return 'failed';
      final secret = item['sensitive'] == true;
      final path =
          Uri.decodeComponent(parts[4].replaceFirst(RegExp(r'^secret_'), ''))
              .substring(1)
              .split('/')
              .map((part) => part.replaceAll('~1', '/').replaceAll('~0', '~'))
              .toList();
      final updated = Map<String, dynamic>.from(
          jsonDecode(jsonEncode({'enabled': true, ...config})) as Map);
      dynamic target = updated;
      for (final part in path.take(path.length - 1)) {
        target = (target as Map)[part];
      }
      dynamic value = change['value'];
      if (secret) {
        if (item['revision'] != change['before_revision']) return 'conflict';
        if (secretValue == null && change['clear_secret'] != true) {
          return 'failed';
        }
        value = item['secret_json'] == true
            ? (change['clear_secret'] == true
                ? <dynamic>[]
                : jsonDecode(secretValue!))
            : (change['clear_secret'] == true ? '' : secretValue);
      } else {
        if (jsonEncode(item['value']) == jsonEncode(value)) return 'applied';
        if (jsonEncode(item['value']) != jsonEncode(change['before'])) {
          return 'conflict';
        }
      }
      (target as Map)[path.last] = value;
      await client.mcpRequest('servers/${Uri.encodeComponent(name)}',
          profileId: profile,
          method: 'PUT',
          body: {'config': updated, 'expected_revision': current['revision']});
      return 'applied';
    }
    final current = await catalog(client);
    if (revision != client.connectionRevision) return 'failed';
    final item = current.where((item) => item['key'] == key).firstOrNull;
    if (item == null || item['editable'] != true) return 'failed';
    if (item['value'] == change['value']) return 'applied';
    if (item['value'] != change['before']) return 'conflict';
    if (key.startsWith('external/speech/filter/')) {
      final field = key.substring('external/speech/filter/'.length);
      if (!['enabled', 'speaker_id', 'threshold'].contains(field)) {
        return 'failed';
      }
      final filter = await client.getSpeakerFilter();
      if (revision != client.connectionRevision) return 'failed';
      final values = filter.toJson();
      if (values[field] != change['before']) return 'conflict';
      final requested = {...values, field: change['value']};
      final updated = await client
          .updateSpeakerFilter(SpeakerFilterSettings.fromJson(requested));
      return updated.toJson()[field] == change['value'] ? 'applied' : 'failed';
    }
    if (key.startsWith('external/speech/voice/')) {
      final model = key.substring('external/speech/voice/'.length);
      final result = await client.updateSpeechModelVoice(model,
          voice: change['value'] as String?);
      return result.voiceForModel(model) == change['value']
          ? 'applied'
          : 'failed';
    }
    return 'failed';
  }
}
