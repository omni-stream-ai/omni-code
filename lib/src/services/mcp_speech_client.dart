import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class McpSpeechAudio {
  const McpSpeechAudio({
    this.bytes,
    this.url,
    this.contentType = 'audio/wav',
  });

  final Uint8List? bytes;
  final String? url;
  final String contentType;
}

class McpJsonRpcException implements Exception {
  const McpJsonRpcException(this.code, this.message);

  final Object? code;
  final String message;

  @override
  String toString() => 'MCP error${code == null ? '' : ' ($code)'}: $message';
}

/// Minimal MCP Streamable HTTP client for the Alibaba Cloud Harness speech
/// servers. The servers are discovered at runtime so the plugin does not
/// depend on undocumented tool names.
class McpSpeechClient {
  McpSpeechClient({
    required http.Client httpClient,
    this.timeout = const Duration(seconds: 60),
  }) : _httpClient = httpClient;

  final http.Client _httpClient;
  final Duration timeout;

  String? _sessionId;
  String? _protocolVersion;
  int _nextId = 1;

  Future<String> transcribe({
    required Uri endpoint,
    required String apiKey,
    required Uint8List audio,
    required String format,
    String model = '',
    String toolName = '',
    String language = '',
  }) async {
    final tool = await _prepareTool(
      endpoint,
      apiKey,
      tts: false,
      toolName: toolName,
    );
    final arguments = _buildArguments(
      tool: tool,
      tts: false,
      text: '',
      audioDataUri: 'data:audio/${_mimeFormat(format)};base64,'
          '${base64Encode(audio)}',
      audioBase64: base64Encode(audio),
      format: format,
      model: model,
      voice: '',
      language: language,
    );
    final result = await _callTool(endpoint, apiKey, tool, arguments);
    final raw = _resultText(result);
    if (raw == null || raw.trim().isEmpty) {
      throw Exception('MCP speech recognition returned no text.');
    }
    return _transcriptFrom(raw);
  }

  Future<McpSpeechAudio> synthesize({
    required Uri endpoint,
    required String apiKey,
    required String text,
    String format = 'wav',
    String model = '',
    String voice = '',
    String toolName = '',
    String language = '',
  }) async {
    final tool = await _prepareTool(
      endpoint,
      apiKey,
      tts: true,
      toolName: toolName,
    );
    final arguments = _buildArguments(
      tool: tool,
      tts: true,
      text: text,
      audioDataUri: '',
      audioBase64: '',
      format: format,
      model: model,
      voice: voice,
      language: language,
    );
    final result = await _callTool(endpoint, apiKey, tool, arguments);
    final embedded = _audioFromResult(result);
    if (embedded != null) {
      return embedded;
    }
    final raw = _resultText(result);
    final structured = result['structuredContent'];
    final url = _urlFromText(raw ?? '') ??
        _urlFromJson(structured) ??
        _urlFromJson(result);
    if (url == null) {
      throw Exception('MCP speech synthesis returned no audio URL.');
    }
    return McpSpeechAudio(url: url);
  }

  Future<Map<String, dynamic>> _prepareTool(
    Uri endpoint,
    String apiKey, {
    required bool tts,
    required String toolName,
  }) async {
    await _initialize(endpoint, apiKey);
    final tools = await _listTools(endpoint, apiKey);
    if (tools.isEmpty) {
      throw Exception('The MCP server returned no speech tools. '
          'Check that the Harness benefit is enabled for this API key.');
    }
    final wanted = toolName.trim().toLowerCase();
    if (wanted.isNotEmpty) {
      for (final tool in tools) {
        final name = (tool['name'] ?? '').toString().toLowerCase();
        final title = (tool['title'] ?? '').toString().toLowerCase();
        if (name == wanted || title == wanted) {
          return tool;
        }
      }
      throw Exception('MCP tool not found: $toolName');
    }
    return _selectTool(tools, tts: tts);
  }

  Future<void> _initialize(Uri endpoint, String apiKey) async {
    const versions = ['2025-06-18', '2025-03-26', '2024-11-05'];
    Object? lastError;
    for (final version in versions) {
      try {
        final response = await _postJsonRpc(
          endpoint,
          {
            'jsonrpc': '2.0',
            'id': _nextId++,
            'method': 'initialize',
            'params': {
              'protocolVersion': version,
              'capabilities': <String, dynamic>{},
              'clientInfo': const {'name': 'omni-code', 'version': '1.0'},
            },
          },
          apiKey: apiKey,
        );
        _throwIfError(response);
        final result = response['result'];
        _protocolVersion = result is Map && result['protocolVersion'] is String
            ? result['protocolVersion'] as String
            : version;
        await _postJsonRpc(
          endpoint,
          {'jsonrpc': '2.0', 'method': 'notifications/initialized'},
          apiKey: apiKey,
          expectResponse: false,
        );
        return;
      } catch (error) {
        lastError = error;
        _sessionId = null;
        _protocolVersion = null;
        if (!_isUnsupportedVersion(error)) {
          rethrow;
        }
      }
    }
    throw Exception('MCP initialize failed: $lastError');
  }

  Future<List<Map<String, dynamic>>> _listTools(
    Uri endpoint,
    String apiKey,
  ) async {
    final response = await _postJsonRpc(
      endpoint,
      {
        'jsonrpc': '2.0',
        'id': _nextId++,
        'method': 'tools/list',
        'params': const <String, dynamic>{},
      },
      apiKey: apiKey,
    );
    _throwIfError(response);
    final result = response['result'];
    final rawTools = result is Map ? result['tools'] : null;
    if (rawTools is! List) {
      return const [];
    }
    return rawTools
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> _callTool(
    Uri endpoint,
    String apiKey,
    Map<String, dynamic> tool,
    Map<String, dynamic> arguments,
  ) async {
    final name = (tool['name'] ?? '').toString().trim();
    if (name.isEmpty) {
      throw Exception('MCP tool is missing a name.');
    }
    final response = await _postJsonRpc(
      endpoint,
      {
        'jsonrpc': '2.0',
        'id': _nextId++,
        'method': 'tools/call',
        'params': {'name': name, 'arguments': arguments},
      },
      apiKey: apiKey,
    );
    _throwIfError(response);
    final result = response['result'];
    if (result is! Map) {
      throw Exception('MCP tool returned an invalid result.');
    }
    final map = Map<String, dynamic>.from(result);
    if (map['isError'] == true) {
      throw Exception(_resultText(map) ?? 'MCP tool reported an error.');
    }
    return map;
  }

  Future<Map<String, dynamic>> _postJsonRpc(
    Uri endpoint,
    Map<String, dynamic> payload, {
    required String apiKey,
    bool expectResponse = true,
  }) async {
    final request = http.Request('POST', endpoint)
      ..headers['Content-Type'] = 'application/json'
      ..headers['Accept'] = 'application/json, text/event-stream'
      ..body = jsonEncode(payload);
    final key = apiKey.trim();
    if (key.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $key';
    }
    final sessionId = _sessionId;
    if (sessionId != null && sessionId.isNotEmpty) {
      request.headers['Mcp-Session-Id'] = sessionId;
    }
    final protocolVersion = _protocolVersion;
    if (protocolVersion != null && protocolVersion.isNotEmpty) {
      request.headers['MCP-Protocol-Version'] = protocolVersion;
    }

    final response = await _httpClient.send(request).timeout(timeout);
    final nextSession = response.headers['mcp-session-id'];
    if (nextSession != null && nextSession.isNotEmpty) {
      _sessionId = nextSession;
    }

    if (!expectResponse) {
      await response.stream.drain<void>();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          'MCP notification failed (HTTP ${response.statusCode}).',
        );
      }
      return const {};
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = await response.stream.bytesToString();
      throw Exception(
        'MCP request failed (HTTP ${response.statusCode}): ${_shorten(body)}',
      );
    }

    final contentType = (response.headers['content-type'] ?? '').toLowerCase();
    if (contentType.contains('text/event-stream')) {
      return _readEventStream(response.stream, payload['id']);
    }
    final body = await response.stream.bytesToString();
    if (body.trim().isEmpty) {
      return const {};
    }
    final decoded = jsonDecode(body);
    if (decoded is Map) {
      return Map<String, dynamic>.from(decoded);
    }
    throw Exception('MCP returned an unexpected response.');
  }

  Future<Map<String, dynamic>> _readEventStream(
    Stream<List<int>> stream,
    Object? id,
  ) {
    final completer = Completer<Map<String, dynamic>>();
    final dataLines = <String>[];
    late StreamSubscription<String> subscription;

    void handleEvent() {
      if (dataLines.isEmpty) {
        return;
      }
      final data = dataLines.join('\n');
      dataLines.clear();
      try {
        final decoded = jsonDecode(data);
        if (decoded is Map &&
            (id == null || decoded['id'] == id) &&
            !completer.isCompleted) {
          completer.complete(Map<String, dynamic>.from(decoded));
          subscription.cancel();
        }
      } catch (_) {
        // Progress events can be non-JSON; ignore them.
      }
    }

    subscription =
        stream.transform(utf8.decoder).transform(const LineSplitter()).listen(
      (line) {
        if (line.startsWith('data:')) {
          dataLines.add(line.substring(5).trimLeft());
        } else if (line.trim().isEmpty) {
          handleEvent();
        }
      },
      onDone: () {
        handleEvent();
        if (!completer.isCompleted) {
          completer.completeError(
            Exception('MCP stream ended without a response.'),
          );
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!completer.isCompleted) {
          completer.completeError(error, stackTrace);
        }
      },
      cancelOnError: true,
    );

    return completer.future.timeout(timeout);
  }

  Map<String, dynamic> _selectTool(
    List<Map<String, dynamic>> tools, {
    required bool tts,
  }) {
    int score(Map<String, dynamic> tool) {
      final haystack = [
        tool['name'],
        tool['title'],
        tool['description'],
      ].where((value) => value != null).join(' ').toLowerCase();
      var value = 0;
      if (tts) {
        if (haystack.contains('text') && haystack.contains('speech')) {
          value += 20;
        }
        if (haystack.contains('tts') || haystack.contains('synthes')) {
          value += 15;
        }
        if (haystack.contains('speech')) {
          value += 5;
        }
        if (haystack.contains('audio')) {
          value += 3;
        }
      } else {
        if (haystack.contains('speech') && haystack.contains('text')) {
          value += 20;
        }
        if (haystack.contains('asr') ||
            haystack.contains('recogn') ||
            haystack.contains('transcri')) {
          value += 15;
        }
        if (haystack.contains('speech')) {
          value += 5;
        }
        if (haystack.contains('audio')) {
          value += 3;
        }
      }
      return value;
    }

    final ranked = [...tools]
      ..sort((left, right) => score(right).compareTo(score(left)));
    return ranked.first;
  }

  Map<String, dynamic> _buildArguments({
    required Map<String, dynamic> tool,
    required bool tts,
    required String text,
    required String audioDataUri,
    required String audioBase64,
    required String format,
    required String model,
    required String voice,
    required String language,
  }) {
    final rawSchema = tool['inputSchema'];
    final schema =
        rawSchema is Map ? Map<String, dynamic>.from(rawSchema) : const {};
    final rawProperties = schema['properties'];
    final properties = rawProperties is Map
        ? Map<String, dynamic>.from(rawProperties)
        : const <String, dynamic>{};
    final rawRequired = schema['required'];
    final required = rawRequired is List
        ? rawRequired.map((item) => item.toString()).toSet()
        : <String>{};
    final arguments = <String, dynamic>{};
    final matched = <String>{};

    for (final entry in properties.entries) {
      final name = entry.key;
      final lower = name.toLowerCase();
      final property = entry.value is Map
          ? Map<String, dynamic>.from(entry.value as Map)
          : const <String, dynamic>{};
      final type = (property['type'] ?? '').toString().toLowerCase();
      dynamic value;
      if (tts) {
        if (_isString(type) &&
            (lower.contains('text') ||
                lower == 'content' ||
                lower == 'prompt' ||
                lower == 'message')) {
          value = text;
        } else if (_isString(type) &&
            voice.isNotEmpty &&
            (lower.contains('voice') ||
                lower.contains('speaker') ||
                lower.contains('timbre'))) {
          value = voice;
        } else if (_isString(type) &&
            (lower.contains('format') || lower.contains('codec'))) {
          value = format;
        } else if (_isNumber(type) &&
            (lower.contains('sample_rate') ||
                lower.contains('samplerate') ||
                lower == 'rate')) {
          value = 24000;
        } else if (_isString(type) &&
            model.isNotEmpty &&
            lower.contains('model')) {
          value = model;
        } else if (_isString(type) &&
            language.isNotEmpty &&
            (lower.contains('language') || lower == 'lang')) {
          value = language;
        }
      } else {
        if (_isString(type) &&
            (lower.contains('audio') ||
                lower.contains('file') ||
                lower.contains('base64') ||
                lower == 'data')) {
          value = lower.contains('base64') ? audioBase64 : audioDataUri;
        } else if (_isString(type) &&
            (lower.contains('format') || lower.contains('codec'))) {
          value = format;
        } else if (_isNumber(type) &&
            (lower.contains('sample_rate') || lower.contains('samplerate'))) {
          value = 16000;
        } else if (_isString(type) &&
            model.isNotEmpty &&
            lower.contains('model')) {
          value = model;
        } else if (language.isNotEmpty &&
            (lower.contains('language') || lower == 'lang')) {
          value = (type == 'array' || lower.endsWith('s'))
              ? <String>[language]
              : language;
        }
      }
      if (value != null) {
        arguments[name] = value;
        matched.add(name);
      }
    }

    if (properties.isEmpty) {
      if (tts) {
        arguments['text'] = text;
        if (voice.isNotEmpty) {
          arguments['voice'] = voice;
        }
        arguments['format'] = format;
      } else {
        arguments['audio'] = audioDataUri;
        arguments['format'] = format;
      }
      return arguments;
    }

    for (final name in required.difference(matched)) {
      final lower = name.toLowerCase();
      if (language.isNotEmpty &&
          (lower.contains('language') || lower == 'lang')) {
        arguments[name] = language;
        continue;
      }
      final property = properties[name] is Map
          ? Map<String, dynamic>.from(properties[name] as Map)
          : const <String, dynamic>{};
      final type = (property['type'] ?? '').toString().toLowerCase();
      if (_isString(type)) {
        arguments[name] = tts ? text : audioDataUri;
      }
    }
    return arguments;
  }

  String? _resultText(Map<String, dynamic> result) {
    final content = result['content'];
    if (content is List) {
      final buffer = StringBuffer();
      for (final item in content.whereType<Map>()) {
        final type = item['type']?.toString();
        if (type == 'text') {
          final text = item['text']?.toString();
          if (text != null && text.trim().isNotEmpty) {
            buffer.writeln(text);
          }
        } else if (type == 'resource') {
          final resource = item['resource'];
          if (resource is Map) {
            final text = resource['text']?.toString();
            if (text != null && text.trim().isNotEmpty) {
              buffer.writeln(text);
            }
          }
        }
      }
      if (buffer.isNotEmpty) {
        return buffer.toString().trim();
      }
    }
    final structured = result['structuredContent'];
    if (structured == null) {
      return null;
    }
    return structured is String ? structured.trim() : jsonEncode(structured);
  }

  McpSpeechAudio? _audioFromResult(Map<String, dynamic> result) {
    final content = result['content'];
    if (content is List) {
      for (final item in content.whereType<Map>()) {
        if (item['type']?.toString() == 'audio') {
          final data = item['data']?.toString();
          if (data != null && data.isNotEmpty) {
            return McpSpeechAudio(
              bytes: base64Decode(data),
              contentType: item['mimeType']?.toString() ?? 'audio/wav',
            );
          }
        }
      }
    }
    final structured = result['structuredContent'];
    if (structured is Map) {
      final data = structured['audio_base64'] ??
          structured['audioBase64'] ??
          structured['audio'];
      if (data is String && data.isNotEmpty) {
        try {
          return McpSpeechAudio(bytes: base64Decode(data));
        } on FormatException {
          // Not base64; fall through to URL handling.
        }
      }
    }
    return null;
  }

  String _transcriptFrom(String raw) {
    final trimmed = raw.trim();
    if ((trimmed.startsWith('{') && trimmed.endsWith('}')) ||
        (trimmed.startsWith('[') && trimmed.endsWith(']'))) {
      try {
        final decoded = jsonDecode(trimmed);
        final text = _findTranscript(decoded);
        if (text != null && text.trim().isNotEmpty) {
          return text.trim();
        }
      } catch (_) {
        // Plain text that happens to start with a brace.
      }
    }
    return trimmed;
  }

  String? _findTranscript(Object? value) {
    if (value is Map) {
      for (final key in ['text', 'transcript', 'transcription']) {
        final candidate = value[key];
        if (candidate is String && candidate.trim().isNotEmpty) {
          return candidate;
        }
      }
      for (final key in ['output', 'result', 'data', 'sentence']) {
        final found = _findTranscript(value[key]);
        if (found != null) {
          return found;
        }
      }
    } else if (value is List) {
      for (final item in value) {
        final found = _findTranscript(item);
        if (found != null) {
          return found;
        }
      }
    }
    return null;
  }

  String? _urlFromText(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      try {
        final url = _urlFromJson(jsonDecode(trimmed));
        if (url != null) {
          return url;
        }
      } catch (_) {
        // Fall through to regex extraction.
      }
    }
    final match = RegExp(r'https?://[^\s"\\]+').firstMatch(trimmed);
    return match?.group(0)?.replaceFirst(RegExp(r'[),.;]+$'), '');
  }

  String? _urlFromJson(Object? value) {
    if (value is String) {
      return value.startsWith('http://') || value.startsWith('https://')
          ? value
          : null;
    }
    if (value is Map) {
      for (final key in ['audio_url', 'download_url', 'url']) {
        final candidate = value[key];
        if (candidate is String &&
            (candidate.startsWith('http://') ||
                candidate.startsWith('https://'))) {
          return candidate;
        }
      }
      for (final key in ['output', 'audio', 'data', 'result']) {
        final found = _urlFromJson(value[key]);
        if (found != null) {
          return found;
        }
      }
      for (final candidate in value.values) {
        final found = _urlFromJson(candidate);
        if (found != null) {
          return found;
        }
      }
    } else if (value is List) {
      for (final item in value) {
        final found = _urlFromJson(item);
        if (found != null) {
          return found;
        }
      }
    }
    return null;
  }

  bool _isString(String type) => type.isEmpty || type == 'string';

  bool _isNumber(String type) =>
      type == 'integer' || type == 'number' || type.isEmpty;

  String _mimeFormat(String format) {
    return switch (format.toLowerCase()) {
      'mp3' => 'mpeg',
      'ogg' || 'opus' => 'ogg',
      _ => format.toLowerCase(),
    };
  }

  bool _isUnsupportedVersion(Object error) {
    return error is McpJsonRpcException &&
        (error.code == -32602 ||
            error.message.toLowerCase().contains('protocol'));
  }

  void _throwIfError(Map<String, dynamic> response) {
    final error = response['error'];
    if (error is Map) {
      throw McpJsonRpcException(
          error['code'], error['message']?.toString() ?? '');
    }
  }

  String _shorten(String value) {
    final trimmed = value.trim();
    return trimmed.length <= 300 ? trimmed : '${trimmed.substring(0, 300)}...';
  }
}
