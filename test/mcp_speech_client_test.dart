import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/src/services/mcp_speech_client.dart';

void main() {
  const endpoint =
      'https://dashscope.aliyuncs.com/api/v1/mcps/SpeechGenerateText/mcp';

  test('discovers an ASR tool and extracts transcript text', () async {
    final methods = <String>[];
    final client = _mcpClient(
      endpoint: endpoint,
      methods: methods,
      tools: [
        {
          'name': 'speech_to_text',
          'description': 'Transcribe speech audio into text',
          'inputSchema': {
            'type': 'object',
            'properties': {
              'audio': {'type': 'string'},
              'format': {'type': 'string'},
              'language': {'type': 'string'},
            },
            'required': ['audio', 'format'],
          },
        },
      ],
      onCall: (arguments) {
        expect(arguments['audio'], startsWith('data:audio/wav;base64,'));
        expect(arguments['format'], 'wav');
        expect(arguments['language'], 'zh');
      },
      callResult: {
        'content': [
          {
            'type': 'text',
            'text': '{"output":{"text":"你好，世界"}}',
          },
        ],
      },
    );

    final speech = McpSpeechClient(httpClient: client);
    final text = await speech.transcribe(
      endpoint: Uri.parse(endpoint),
      apiKey: 'sk-test',
      audio: Uint8List.fromList([1, 2, 3, 4]),
      format: 'wav',
      language: 'zh',
    );

    expect(text, '你好，世界');
    expect(methods, [
      'initialize',
      'notifications/initialized',
      'tools/list',
      'tools/call',
    ]);
  });

  test('selects a TTS tool and reads an SSE audio URL result', () async {
    const ttsEndpoint =
        'https://dashscope.aliyuncs.com/api/v1/mcps/TextGenerateSpeech/mcp';
    final client = _mcpClient(
      endpoint: ttsEndpoint,
      sse: true,
      tools: [
        {
          'name': 'speech_to_text',
          'description': 'Transcribe speech audio into text',
          'inputSchema': {'type': 'object', 'properties': <String, dynamic>{}},
        },
        {
          'name': 'text_to_speech',
          'description': 'Synthesize text into speech audio',
          'inputSchema': {
            'type': 'object',
            'properties': {
              'text': {'type': 'string'},
              'voice': {'type': 'string'},
              'format': {'type': 'string'},
            },
            'required': ['text'],
          },
        },
      ],
      onCall: (arguments) {
        expect(arguments['text'], '你好。');
        expect(arguments['voice'], 'custom-voice');
        expect(arguments['format'], 'wav');
      },
      callResult: {
        'content': [
          {
            'type': 'text',
            'text': '{"output":{"audio":{"url":"https://example.com/a.wav"}}}',
          },
        ],
      },
    );

    final speech = McpSpeechClient(httpClient: client);
    final audio = await speech.synthesize(
      endpoint: Uri.parse(ttsEndpoint),
      apiKey: 'sk-test',
      text: '你好。',
      voice: 'custom-voice',
      toolName: 'text_to_speech',
    );

    expect(audio.url, 'https://example.com/a.wav');
    expect(audio.bytes, isNull);
  });

  test('returns inline audio bytes from a TTS tool result', () async {
    const ttsEndpoint =
        'https://dashscope.aliyuncs.com/api/v1/mcps/TextGenerateSpeech/mcp';
    final client = _mcpClient(
      endpoint: ttsEndpoint,
      tools: [
        {
          'name': 'text_to_speech',
          'inputSchema': {
            'type': 'object',
            'properties': {
              'text': {'type': 'string'},
            },
            'required': ['text'],
          },
        },
      ],
      callResult: {
        'content': [
          {
            'type': 'audio',
            'data': base64Encode([9, 8, 7]),
            'mimeType': 'audio/wav',
          },
        ],
      },
    );

    final speech = McpSpeechClient(httpClient: client);
    final audio = await speech.synthesize(
      endpoint: Uri.parse(ttsEndpoint),
      apiKey: 'sk-test',
      text: 'Hello',
    );

    expect(audio.bytes, [9, 8, 7]);
    expect(audio.contentType, 'audio/wav');
  });
}

MockClient _mcpClient({
  required String endpoint,
  required List<Map<String, dynamic>> tools,
  required Map<String, dynamic> callResult,
  List<String>? methods,
  void Function(Map<String, dynamic> arguments)? onCall,
  bool sse = false,
}) {
  return MockClient((request) async {
    expect(request.url.toString(), endpoint);
    expect(request.headers['Authorization'], 'Bearer sk-test');
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    final method = body['method']?.toString() ?? '';
    methods?.add(method);
    switch (method) {
      case 'initialize':
        expect(body['params']['protocolVersion'], isNotEmpty);
        return http.Response(
          jsonEncode({
            'jsonrpc': '2.0',
            'id': body['id'],
            'result': {
              'protocolVersion': '2025-06-18',
              'capabilities': <String, dynamic>{},
              'serverInfo': {'name': 'test'},
            },
          }),
          200,
          headers: {
            'content-type': 'application/json',
            'mcp-session-id': 'session-1',
          },
        );
      case 'notifications/initialized':
        expect(request.headers['Mcp-Session-Id'], 'session-1');
        return http.Response('', 202);
      case 'tools/list':
        expect(request.headers['Mcp-Session-Id'], 'session-1');
        return http.Response(
          jsonEncode({
            'jsonrpc': '2.0',
            'id': body['id'],
            'result': {'tools': tools},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      case 'tools/call':
        expect(request.headers['Mcp-Session-Id'], 'session-1');
        expect(request.headers['MCP-Protocol-Version'], '2025-06-18');
        final params = body['params'] as Map<String, dynamic>;
        onCall?.call(params['arguments'] as Map<String, dynamic>);
        final response = {
          'jsonrpc': '2.0',
          'id': body['id'],
          'result': callResult,
        };
        if (!sse) {
          return http.Response(
            jsonEncode(response),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          'event: message\n'
          'data: ${jsonEncode(response)}\n\n',
          200,
          headers: {'content-type': 'text/event-stream'},
        );
    }
    fail('unexpected method: $method');
  });
}
