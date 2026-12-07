import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../l10n/current_l10n.dart';
import '../plugins/speech_plugin_models.dart';
import '../plugins/speech_plugin_registry.dart';
import '../settings/app_settings.dart';
import '../relay/relay_settings.dart';
import 'local_vad_types.dart';
import 'realtime_socket.dart';
import 'speech_upload_filter.dart';
import 'volcengine_sauc_protocol.dart';
import 'realtime_socket_io.dart'
    if (dart.library.html) 'realtime_socket_web.dart' as transport;
export 'realtime_socket.dart';

class BridgeRealtimeAsrUtterance {
  const BridgeRealtimeAsrUtterance({
    required this.text,
    required this.isFinal,
    this.speakerFilterActive = false,
    this.speakerVerified = false,
    this.speakerMatched,
    this.wakeWordActive = false,
    this.wakeWordVerified = false,
    this.wakeWordMatched,
  });

  final String text;
  final bool isFinal;
  final bool speakerFilterActive;
  final bool speakerVerified;
  final bool? speakerMatched;
  final bool wakeWordActive;
  final bool wakeWordVerified;
  final bool? wakeWordMatched;

  bool get speakerAccepted => !speakerFilterActive || speakerMatched == true;
  bool get wakeWordAccepted => !wakeWordActive || wakeWordMatched == true;
  bool get accepted => speakerAccepted && wakeWordAccepted;
  bool get pendingVerification =>
      (speakerFilterActive && !speakerVerified) ||
      (wakeWordActive && !wakeWordVerified);
  bool get rejected =>
      (speakerFilterActive && speakerVerified && speakerMatched == false) ||
      (wakeWordActive && wakeWordVerified && wakeWordMatched == false);
}

class BridgeRealtimeAsrConfig {
  const BridgeRealtimeAsrConfig({
    this.asrModel,
    this.vadModel,
    this.sampleRateHz = 16000,
    this.channels = 1,
    this.enableVad = true,
    this.enableWakeWord = false,
    this.wakeWordDetector,
    this.wakeWords = const <String>[],
    this.stripWakeWord = true,
    this.endpointTrailingSilenceMs,
    this.vadMinSilenceMs,
  });

  final String? asrModel;
  final String? vadModel;
  final int sampleRateHz;
  final int channels;
  final bool enableVad;
  final bool enableWakeWord;
  final String? wakeWordDetector;
  final List<String> wakeWords;
  final bool stripWakeWord;
  final int? endpointTrailingSilenceMs;
  final int? vadMinSilenceMs;

  Map<String, dynamic> toSessionUpdateJson() {
    return <String, dynamic>{
      'type': 'session.update',
      'session': <String, dynamic>{
        if (asrModel != null) 'asr_model': asrModel,
        if (vadModel != null) 'vad_model': vadModel,
        'sample_rate_hz': sampleRateHz,
        'channels': channels,
        'enable_vad': enableVad,
        if (endpointTrailingSilenceMs != null)
          'endpoint_trailing_silence_ms': endpointTrailingSilenceMs,
        if (vadMinSilenceMs != null) 'vad_min_silence_ms': vadMinSilenceMs,
      },
    };
  }
}

class BridgeRealtimeAsrService {
  BridgeRealtimeAsrService({
    BridgeClient? client,
    BridgeRealtimeWebSocketConnector? connector,
    Future<LocalVadBackend?> Function()? vadBackendFactory,
  })  : _client = client ?? bridgeClient,
        _connector = connector ?? _defaultConnector,
        _vadBackendFactory = vadBackendFactory;

  final BridgeClient _client;
  final BridgeRealtimeWebSocketConnector _connector;
  final Future<LocalVadBackend?> Function()? _vadBackendFactory;

  BridgeRealtimeSocket? _socket;
  StreamSubscription<dynamic>? _socketSubscription;
  StreamSubscription<Uint8List>? _audioSubscription;
  StreamSubscription<void>? _filteredCapture;
  Completer<void>? _filteredCaptureDone;
  Completer<void>? _filteredTurnDone;
  bool _filteredTurnFinishing = false;
  Completer<void>? _startCompleter;
  bool _awaitingConfiguredSession = false;
  bool _running = false;
  bool _connected = false;
  int _connectionGeneration = 0;
  SpeechPluginManifest? _activeRealtimePluginManifest;
  SpeechPluginCapabilityConfig? _activeRealtimePluginConfig;
  String? _dashScopeTaskId;
  bool _dashScopeFinishing = false;
  int _dashScopeLastFinalSentence = 0;

  /// Cached websocket path from a previous successful descriptor fetch.
  /// Allows skipping the HTTP readiness check on subsequent starts.
  static String? _cachedWebsocketPath;

  static const _defaultWebsocketPath = '/speech/realtime/ws';
  static const _defaultDescriptorPath = '/speech/realtime';

  /// Clears the cached websocket path, e.g. when the bridge server address
  /// changes. The next [start] will perform a full readiness check.
  static void clearCache() {
    _cachedWebsocketPath = null;
  }

  bool get isRunning => _running;

  Future<void> start({
    required Stream<Uint8List> audioStream,
    required void Function(BridgeRealtimeAsrUtterance utterance) onUtterance,
    void Function()? onSpeechStarted,
    void Function(String keyword)? onWakeWordDetected,
    void Function(String error)? onError,
    BridgeRealtimeAsrConfig? config,
  }) async {
    if (_running) {
      throw StateError('Bridge realtime ASR is already running.');
    }

    final generation = ++_connectionGeneration;
    _running = true;
    _connected = false;
    _awaitingConfiguredSession = config != null;
    _startCompleter = Completer<void>();
    _activeRealtimePluginManifest = null;
    _activeRealtimePluginConfig = null;
    _dashScopeTaskId = null;
    _dashScopeFinishing = false;
    _dashScopeLastFinalSentence = 0;

    try {
      final selectedRealtimePlugin =
          speechPluginRegistry.selectedPluginForCapability(
        SpeechPluginCapability.realtimeAsr,
      );
      _activeRealtimePluginManifest = selectedRealtimePlugin?.manifest;
      _activeRealtimePluginConfig = selectedRealtimePlugin == null
          ? null
          : _resolvedRealtimePluginConfig(selectedRealtimePlugin.manifest);
      if (_activeRealtimePluginConfig?.eventMap['protocol'] ==
          dashScopeRealtimeAsrProtocol) {
        if (kIsWeb) {
          throw UnsupportedError(
              'Qwen live transcription requires the native app.');
        }
        _dashScopeTaskId = _uuidV4();
      }

      final sampleRate = config?.sampleRateHz ?? 16000;
      final trimSilence = appSettingsController.settings.trimAsrSilence &&
          (config?.channels ?? 1) == 1 &&
          (sampleRate == 16000 || sampleRate == 24000);
      // Fast path: if we have a cached websocket path from a previous
      // successful start, try connecting directly without the HTTP
      // readiness check. On failure, fall through to the full flow.
      if (!trimSilence &&
          _cachedWebsocketPath != null &&
          selectedRealtimePlugin == null) {
        debugPrint(
          '[bridge-realtime-asr] fast path: connecting with cached path '
          '$_cachedWebsocketPath',
        );
        try {
          await _connectWebSocket(
            _cachedWebsocketPath!,
            generation: generation,
            audioStream: audioStream,
            onUtterance: onUtterance,
            onSpeechStarted: onSpeechStarted,
            onWakeWordDetected: onWakeWordDetected,
            onError: onError,
            config: config,
          );
          return;
        } catch (error) {
          if (generation != _connectionGeneration) rethrow;
          debugPrint(
            '[bridge-realtime-asr] fast path failed ($error), '
            'falling back to full check',
          );
          _cachedWebsocketPath = null;
          // Reset state for the fallback attempt.
          await _cleanupSocket();
          if (generation != _connectionGeneration) rethrow;
          _startCompleter = Completer<void>();
          _connected = false;
          _awaitingConfiguredSession = config != null;
        }
      }

      // Full flow: HTTP readiness check + WebSocket connect.
      final descriptor = await _getRealtimeDescriptor();
      if (generation != _connectionGeneration) {
        throw StateError('Realtime ASR was cancelled.');
      }
      final sessionDefaults =
          descriptor['session_defaults'] as Map<String, dynamic>? ??
              const <String, dynamic>{};
      final ready = sessionDefaults['ready'] as bool? ?? false;
      if (!ready) {
        final missing =
            (sessionDefaults['missing_requirements'] as List<dynamic>? ??
                    const <dynamic>[])
                .map((item) => item.toString())
                .where((item) => item.trim().isNotEmpty)
                .join(', ');
        throw Exception(
          missing.isEmpty
              ? 'Bridge realtime speech is not ready.'
              : 'Bridge realtime speech is not ready: $missing',
        );
      }

      final websocketPath =
          descriptor['websocket_path'] as String? ?? _defaultWebsocketPath;
      if (selectedRealtimePlugin == null) _cachedWebsocketPath = websocketPath;

      if (trimSilence) {
        _listenForSpeech(
          websocketPath,
          generation: generation,
          audioStream: audioStream,
          onUtterance: onUtterance,
          onSpeechStarted: onSpeechStarted,
          onWakeWordDetected: onWakeWordDetected,
          onError: onError,
          config: config,
        );
        return;
      }
      await _connectWebSocket(
        websocketPath,
        generation: generation,
        audioStream: audioStream,
        onUtterance: onUtterance,
        onSpeechStarted: onSpeechStarted,
        onWakeWordDetected: onWakeWordDetected,
        onError: onError,
        config: config,
      );
    } catch (_) {
      if (generation == _connectionGeneration) {
        _running = false;
        _connected = false;
        _awaitingConfiguredSession = false;
        await _cleanupSocket();
      }
      rethrow;
    }
  }

  void _listenForSpeech(
    String websocketPath, {
    required int generation,
    required Stream<Uint8List> audioStream,
    required void Function(BridgeRealtimeAsrUtterance utterance) onUtterance,
    void Function()? onSpeechStarted,
    void Function(String keyword)? onWakeWordDetected,
    void Function(String error)? onError,
    BridgeRealtimeAsrConfig? config,
  }) {
    // Snapshot the route while settings tests still have their temporary
    // plugin and credentials selected. The socket opens when speech starts.
    final uri = _webSocketUri(websocketPath);
    final headers = _headers();
    final isVolcengine = _usesVolcengineSaucProtocol;
    final volcengineRequest =
        isVolcengine ? _buildVolcengineSaucFullClientRequest(config) : null;
    final isDashScope = _dashScopeTaskId != null;
    StreamController<Uint8List>? turn;

    bool isCurrent() => generation == _connectionGeneration && _running;

    void fail(Object error) {
      if (!isCurrent()) return;
      unawaited(cancel());
      onError?.call(error.toString());
    }

    Future<void> endTurn() async {
      final audio = turn;
      final done = _filteredTurnDone;
      if (audio == null || done == null) return;
      turn = null;
      // Closing this stream sends the protocol's finish or commit message.
      await audio.close();
      await done.future.timeout(const Duration(seconds: 5), onTimeout: () {});
      if (!isCurrent()) return;
      _filteredTurnDone = null;
      _filteredTurnFinishing = false;
      _connected = false;
      await _cleanupSocket();
    }

    _filteredCaptureDone = Completer<void>();
    _filteredCapture = SpeechUploadFilter.stream(
      audioStream,
      sampleRate: config?.sampleRateHz ?? 16000,
      backendFactory: _vadBackendFactory,
    ).asyncMap<void>((chunk) async {
      if (!isCurrent()) return;
      if (chunk.bytes.isNotEmpty) {
        if (turn == null) {
          onSpeechStarted?.call();
          if (!isCurrent()) return;
          final audio = turn = StreamController<Uint8List>();
          _filteredTurnDone = Completer<void>();
          _startCompleter = Completer<void>();
          _awaitingConfiguredSession = config != null;
          _dashScopeTaskId = isDashScope ? _uuidV4() : null;
          _dashScopeFinishing = false;
          _dashScopeLastFinalSentence = 0;
          final turnHeaders = {...headers};
          if (isVolcengine) {
            final requestId = _uuidV4();
            turnHeaders['X-Api-Request-Id'] = requestId;
            turnHeaders['X-Api-Connect-Id'] = requestId;
          }
          await _connectWebSocket(
            websocketPath,
            generation: generation,
            audioStream: audio.stream,
            onUtterance: (utterance) {
              if (!isDashScope &&
                  !isVolcengine &&
                  utterance.isFinal &&
                  _filteredTurnFinishing) {
                _completeFilteredTurn();
              }
              onUtterance(utterance);
            },
            onWakeWordDetected: onWakeWordDetected,
            onError: fail,
            config: config,
            uri: uri,
            headers: turnHeaders,
            volcengineRequest: volcengineRequest,
          );
        }
        if (!isCurrent()) return;
        turn!.add(chunk.bytes);
      }
      if (chunk.endsUtterance) await endTurn();
    }).listen(null, onError: fail, onDone: () async {
      await endTurn();
      if (isCurrent()) await cancel();
    });
  }

  void _completeFilteredTurn() {
    final done = _filteredTurnDone;
    if (done != null && !done.isCompleted) done.complete();
  }

  /// Establishes a WebSocket connection, sets up listeners, sends config,
  /// and waits for the session to become ready.
  Future<void> _connectWebSocket(
    String websocketPath, {
    required int generation,
    required Stream<Uint8List> audioStream,
    required void Function(BridgeRealtimeAsrUtterance utterance) onUtterance,
    void Function()? onSpeechStarted,
    void Function(String keyword)? onWakeWordDetected,
    void Function(String error)? onError,
    BridgeRealtimeAsrConfig? config,
    Uri? uri,
    Map<String, dynamic>? headers,
    Uint8List? volcengineRequest,
  }) async {
    final dashScopeTaskId = _dashScopeTaskId;
    final connection = _connector(
      uri ?? _webSocketUri(websocketPath),
      headers: headers ?? _headers(),
    );
    final socket =
        await connection.timeout(const Duration(seconds: 12), onTimeout: () {
      unawaited(connection
          .then((lateSocket) => lateSocket.close())
          .catchError((Object _) {}));
      throw TimeoutException('Realtime ASR WebSocket connection timed out.');
    });
    if (generation != _connectionGeneration) {
      await socket.close();
      throw StateError('Realtime ASR was cancelled.');
    }

    _socket = socket;
    final ready = _startCompleter!.future;
    _socketSubscription = socket.messages.listen(
      (message) {
        if (generation != _connectionGeneration || !_running) return;
        if (dashScopeTaskId != null) {
          if (message is String) {
            _handleDashScopeMessage(
              message,
              dashScopeTaskId,
              onUtterance: onUtterance,
              onSpeechStarted: onSpeechStarted,
              onError: onError,
            );
          }
          return;
        }
        if (_usesVolcengineSaucProtocol) {
          _handleVolcengineSaucMessage(
            message,
            onUtterance: onUtterance,
            onError: onError,
          );
          return;
        }
        if (message is! String) {
          return;
        }
        _handleSocketMessage(
          message,
          onUtterance: onUtterance,
          onSpeechStarted: onSpeechStarted,
          onWakeWordDetected: onWakeWordDetected,
          onError: onError,
        );
      },
      onError: (Object error, StackTrace stackTrace) {
        if (generation != _connectionGeneration || !_running) return;
        if (dashScopeTaskId != null) {
          _failDashScopeTask(error.toString(), onError);
          return;
        }
        debugPrint('[bridge-realtime-asr] websocket error: $error');
        if (!_startCompleterCompleted) {
          _startCompleter?.completeError(error, stackTrace);
        }
        onError?.call('$error');
      },
      onDone: () {
        if (generation != _connectionGeneration || !_running) return;
        if (_filteredTurnFinishing) {
          _completeFilteredTurn();
          return;
        }
        if (_filteredTurnDone != null && dashScopeTaskId == null) {
          onError?.call('Realtime ASR disconnected while transcribing.');
          return;
        }
        if (dashScopeTaskId != null) {
          _failDashScopeTask('Qwen transcription connection closed.', onError);
          return;
        }
        debugPrint('[bridge-realtime-asr] websocket closed');
        _running = false;
        _connected = false;
      },
      cancelOnError: true,
    );

    _audioSubscription = audioStream.listen(
      (bytes) {
        if (generation != _connectionGeneration ||
            !_running ||
            !_connected ||
            _dashScopeFinishing) {
          return;
        }
        if (_usesVolcengineSaucProtocol) {
          _socket?.add(encodeSaucAudio(bytes));
        } else {
          _socket?.add(bytes);
        }
      },
      onError: (Object error, StackTrace stackTrace) async {
        if (generation != _connectionGeneration || !_running) return;
        if (dashScopeTaskId != null) {
          _failDashScopeTask(error.toString(), onError);
          return;
        }
        debugPrint('[bridge-realtime-asr] audio stream error: $error');
        onError?.call('$error');
        await cancel();
      },
      onDone: () async {
        if (generation == _connectionGeneration) await _finishSocketTurn();
      },
      cancelOnError: true,
    );

    if (dashScopeTaskId != null) {
      _audioSubscription!.pause();
      _startDashScopeTask(dashScopeTaskId, config);
    } else if (_usesVolcengineSaucProtocol) {
      _socket?.add(
          volcengineRequest ?? _buildVolcengineSaucFullClientRequest(config));
      _connected = true;
      if (!_startCompleterCompleted) {
        _startCompleter?.complete();
      }
    } else if (config != null &&
        _activeRealtimePluginConfig?.resolvedTransport !=
            SpeechPluginTransport.realtimeWebsocket) {
      final update = jsonEncode(config.toSessionUpdateJson());
      debugPrint('[bridge-realtime-asr] sending session.update $update');
      _socket?.add(update);
    }
    if (_activeRealtimePluginConfig?.resolvedTransport ==
            SpeechPluginTransport.realtimeWebsocket &&
        !_usesVolcengineSaucProtocol &&
        dashScopeTaskId == null) {
      _connected = true;
      if (!_startCompleterCompleted) {
        _startCompleter?.complete();
      }
    }
    await ready.timeout(const Duration(seconds: 6));
    if (generation != _connectionGeneration) {
      throw StateError('Realtime ASR was cancelled.');
    }
  }

  /// Tears down the current socket and audio subscriptions without
  /// modifying the running/connected flags.
  Future<void> _cleanupSocket() async {
    final audioSubscription = _audioSubscription;
    final socketSubscription = _socketSubscription;
    final socket = _socket;
    _audioSubscription = null;
    _socketSubscription = null;
    _socket = null;
    await audioSubscription?.cancel();
    await socketSubscription?.cancel();
    await socket?.close();
  }

  // In filtered mode the recorder must stop first. Its stream closing drains
  // the last buffered speech and waits for the provider to finish the turn.
  Future<void> finish() => _filteredCaptureDone?.future ?? _finishSocketTurn();

  Future<void> _finishSocketTurn() async {
    if (!_running || !_connected) {
      return;
    }
    if (_filteredTurnDone != null) _filteredTurnFinishing = true;
    if (_dashScopeTaskId case final taskId?) {
      if (_dashScopeFinishing) return;
      _dashScopeFinishing = true;
      _sendDashScopeCommand('finish-task', taskId, {'input': {}});
      return;
    }
    if (_usesVolcengineSaucProtocol) {
      _socket?.add(encodeSaucAudio(
        Uint8List(0),
        isLast: true,
      ));
      return;
    }
    _socket?.add(jsonEncode(<String, dynamic>{
      'type': 'input_audio_buffer.commit',
    }));
  }

  Future<void> cancel() async {
    final capture = _filteredCapture;
    _filteredCapture = null;
    final captureDone = _filteredCaptureDone;
    _filteredCaptureDone = null;
    captureDone?.complete();
    _completeFilteredTurn();
    _filteredTurnDone = null;
    _filteredTurnFinishing = false;
    _connectionGeneration++;
    _running = false;
    _connected = false;
    _awaitingConfiguredSession = false;
    _activeRealtimePluginManifest = null;
    _activeRealtimePluginConfig = null;
    _dashScopeTaskId = null;
    if (_socket != null && !_startCompleterCompleted) {
      _startCompleter!.complete();
    }
    await _cleanupSocket();
    await capture?.cancel();
  }

  void _startDashScopeTask(String taskId, BridgeRealtimeAsrConfig? config) {
    final silenceMs = config?.endpointTrailingSilenceMs;
    _sendDashScopeCommand('run-task', taskId, {
      'task_group': 'audio',
      'task': 'asr',
      'function': 'recognition',
      'model': _activeRealtimePluginConfig!.model,
      'parameters': {
        'format': 'pcm',
        'sample_rate': config?.sampleRateHz ?? 16000,
        'vad_model': 'near_meeting_16k',
        if (silenceMs != null)
          'max_sentence_silence': silenceMs.clamp(200, 6000),
      },
      'input': {},
    });
  }

  void _sendDashScopeCommand(
    String action,
    String taskId,
    Map<String, Object?> payload,
  ) {
    _socket?.add(jsonEncode({
      'header': {'action': action, 'task_id': taskId, 'streaming': 'duplex'},
      'payload': payload,
    }));
  }

  void _handleDashScopeMessage(
    String message,
    String taskId, {
    required void Function(BridgeRealtimeAsrUtterance) onUtterance,
    void Function()? onSpeechStarted,
    void Function(String error)? onError,
  }) {
    final Object? decoded;
    try {
      decoded = jsonDecode(message);
    } on FormatException {
      _failDashScopeTask(
          'Qwen returned an invalid transcription event.', onError);
      return;
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['header'] is! Map<String, dynamic>) {
      return;
    }
    final header = decoded['header'] as Map<String, dynamic>;
    if (header['task_id'] != taskId) return;

    switch (header['event']) {
      case 'task-started':
        if (_connected) return;
        _connected = true;
        _audioSubscription?.resume();
        if (!_startCompleterCompleted) _startCompleter!.complete();
      case 'result-generated':
        if (!_connected) return;
        final payload = decoded['payload'];
        final output =
            payload is Map<String, dynamic> ? payload['output'] : null;
        final sentence =
            output is Map<String, dynamic> ? output['sentence'] : null;
        if (sentence is! Map<String, dynamic> ||
            sentence['heartbeat'] == true) {
          return;
        }
        final id = sentence['sentence_id'];
        if (id is! int || id <= _dashScopeLastFinalSentence) return;
        if (sentence['sentence_begin'] == true) onSpeechStarted?.call();
        final value = sentence['text'];
        final text = value is String ? value.trim() : '';
        final isFinal = sentence['sentence_end'] == true;
        if (isFinal) _dashScopeLastFinalSentence = id;
        if (text.isNotEmpty) {
          onUtterance(BridgeRealtimeAsrUtterance(text: text, isFinal: isFinal));
        }
      case 'task-finished':
        if (!_connected) {
          _failDashScopeTask(
              'Qwen transcription finished before starting.', onError);
          return;
        }
        _closeDashScopeTask();
      case 'task-failed':
        _failDashScopeTask(
          header['error_message']?.toString() ?? 'Qwen transcription failed.',
          onError,
        );
    }
  }

  void _failDashScopeTask(
      String message, void Function(String error)? onError) {
    if (!_startCompleterCompleted) {
      _startCompleter!.completeError(StateError(message));
    }
    _closeDashScopeTask();
    onError?.call(message);
  }

  void _closeDashScopeTask() {
    if (_filteredTurnDone != null) {
      _completeFilteredTurn();
      return;
    }
    _running = false;
    _connected = false;
    unawaited(_cleanupSocket().catchError((Object _) {}));
  }

  bool get _usesVolcengineSaucProtocol {
    final config = _activeRealtimePluginConfig;
    if (config == null) {
      return false;
    }
    return config.usesVolcengineSauc;
  }

  Uint8List _buildVolcengineSaucFullClientRequest(
    BridgeRealtimeAsrConfig? config,
  ) {
    final settings = appSettingsController.settings;
    final request = <String, dynamic>{
      'user': <String, dynamic>{
        'uid': settings.clientId,
        'platform': 'omni-code',
      },
      'audio': <String, dynamic>{
        'format': 'pcm',
        'codec': 'raw',
        'rate': config?.sampleRateHz ?? 16000,
        'bits': 16,
        'channel': config?.channels ?? 1,
      },
      'request': <String, dynamic>{
        'model_name': _volcengineSaucModelName(),
        'enable_itn': true,
        'enable_punc': true,
        'show_utterances': true,
        'result_type': 'full',
      },
    };
    return encodeSaucRequest(request);
  }

  void _handleVolcengineSaucMessage(
    dynamic message, {
    required void Function(BridgeRealtimeAsrUtterance utterance) onUtterance,
    void Function(String error)? onError,
  }) {
    final ({Map<String, dynamic> payload, bool isLast})? response;
    try {
      response = decodeSaucResponse(message);
    } on FormatException catch (error) {
      if (!_startCompleterCompleted) _startCompleter?.completeError(error);
      onError?.call(error.message);
      return;
    }
    if (response == null) return;
    _handleVolcengineSaucResponse(
      response.payload,
      isLastFrame: response.isLast,
      onUtterance: onUtterance,
    );
    if (response.isLast) _completeFilteredTurn();
  }

  void _handleVolcengineSaucResponse(
    Map<String, dynamic> decoded, {
    required bool isLastFrame,
    required void Function(BridgeRealtimeAsrUtterance utterance) onUtterance,
  }) {
    final result = decoded['result'];
    if (result is! Map<String, dynamic>) {
      return;
    }
    final utterances = result['utterances'];
    if (utterances is List && utterances.isNotEmpty) {
      for (final item in utterances) {
        if (item is! Map<String, dynamic>) {
          continue;
        }
        final text = item['text']?.toString().trim() ?? '';
        if (text.isEmpty) {
          continue;
        }
        onUtterance(
          BridgeRealtimeAsrUtterance(
            text: text,
            isFinal: item['definite'] as bool? ?? isLastFrame,
          ),
        );
      }
      return;
    }
    final text = result['text']?.toString().trim() ?? '';
    if (text.isEmpty) {
      return;
    }
    onUtterance(
      BridgeRealtimeAsrUtterance(
        text: text,
        isFinal: isLastFrame,
      ),
    );
  }

  void _handleSocketMessage(
    String message, {
    required void Function(BridgeRealtimeAsrUtterance utterance) onUtterance,
    void Function()? onSpeechStarted,
    void Function(String keyword)? onWakeWordDetected,
    void Function(String error)? onError,
  }) {
    final decoded = jsonDecode(message);
    if (decoded is! Map<String, dynamic>) {
      return;
    }

    final pluginConfig = _activeRealtimePluginConfig;
    if (pluginConfig != null &&
        pluginConfig.resolvedTransport ==
            SpeechPluginTransport.realtimeWebsocket) {
      _handleCustomRealtimePluginMessage(
        decoded,
        config: pluginConfig,
        onUtterance: onUtterance,
        onSpeechStarted: onSpeechStarted,
        onWakeWordDetected: onWakeWordDetected,
      );
      return;
    }

    final type = decoded['type'] as String? ?? '';
    if (type == 'session.created' || type == 'session.updated') {
      final session = decoded['session'] as Map<String, dynamic>? ??
          const <String, dynamic>{};
      final ready = session['ready'] as bool? ?? false;
      final lastError = session['last_error']?.toString();
      debugPrint(
        '[bridge-realtime-asr] received $type ready=$ready '
        'enableWakeWord=${session['enable_wake_word']} '
        'wakeWordDetector=${session['wake_word_detector']} '
        'wakeWords=${session['wake_words']} lastError=$lastError',
      );
      if (ready) {
        if (_awaitingConfiguredSession && type != 'session.updated') {
          return;
        }
        _awaitingConfiguredSession = false;
        _connected = true;
        if (!_startCompleterCompleted) {
          _startCompleter?.complete();
        }
        return;
      }
      final errorMessage = (lastError?.trim().isNotEmpty == true)
          ? lastError!
          : 'Bridge realtime speech session is not ready.';
      if (!_startCompleterCompleted) {
        _startCompleter?.completeError(Exception(errorMessage));
      }
      onError?.call(errorMessage);
      return;
    }

    if (type == 'error') {
      final payload = decoded['error'] as Map<String, dynamic>? ??
          const <String, dynamic>{};
      final errorMessage =
          payload['message']?.toString() ?? 'Bridge realtime ASR error.';
      if (!_startCompleterCompleted) {
        _startCompleter?.completeError(Exception(errorMessage));
      }
      onError?.call(errorMessage);
      return;
    }

    if (type == 'input_audio_buffer.speech_started') {
      onSpeechStarted?.call();
      return;
    }

    if (type == 'input_audio_buffer.wake_word_detected') {
      final keyword = decoded['keyword']?.toString().trim() ?? '';
      onWakeWordDetected?.call(keyword);
      return;
    }

    if (type == 'response.audio_transcript.delta') {
      final text = decoded['text']?.toString().trim() ?? '';
      if (text.isEmpty) {
        return;
      }
      onUtterance(
        BridgeRealtimeAsrUtterance(
          text: text,
          isFinal: false,
          speakerFilterActive: _speakerFilterActive(decoded),
          speakerVerified: _speakerFilterVerified(decoded),
          speakerMatched: _speakerFilterMatched(decoded),
          wakeWordActive: _wakeWordActive(decoded),
          wakeWordVerified: _wakeWordVerified(decoded),
          wakeWordMatched: _wakeWordMatched(decoded),
        ),
      );
      return;
    }

    if (type == 'response.audio_transcript.completed') {
      final text = decoded['text']?.toString().trim() ?? '';
      if (text.isEmpty) {
        return;
      }
      onUtterance(
        BridgeRealtimeAsrUtterance(
          text: text,
          isFinal: true,
          speakerFilterActive: _speakerFilterActive(decoded),
          speakerVerified: _speakerFilterVerified(decoded),
          speakerMatched: _speakerFilterMatched(decoded),
          wakeWordActive: _wakeWordActive(decoded),
          wakeWordVerified: _wakeWordVerified(decoded),
          wakeWordMatched: _wakeWordMatched(decoded),
        ),
      );
    }
  }

  bool _speakerFilterActive(Map<String, dynamic> event) {
    final status = event['speaker_filter'];
    if (status is! Map<String, dynamic>) {
      return false;
    }
    return status['active'] as bool? ?? false;
  }

  bool _speakerFilterVerified(Map<String, dynamic> event) {
    final status = event['speaker_filter'];
    if (status is! Map<String, dynamic>) {
      return false;
    }
    return status['verified'] as bool? ?? false;
  }

  bool? _speakerFilterMatched(Map<String, dynamic> event) {
    final status = event['speaker_filter'];
    if (status is! Map<String, dynamic>) {
      return null;
    }
    return status['matched'] as bool?;
  }

  bool _wakeWordActive(Map<String, dynamic> event) {
    final status = event['wake_word'];
    if (status is! Map<String, dynamic>) {
      return false;
    }
    return status['active'] as bool? ?? false;
  }

  bool _wakeWordVerified(Map<String, dynamic> event) {
    final status = event['wake_word'];
    if (status is! Map<String, dynamic>) {
      return false;
    }
    return status['verified'] as bool? ?? false;
  }

  bool? _wakeWordMatched(Map<String, dynamic> event) {
    final status = event['wake_word'];
    if (status is! Map<String, dynamic>) {
      return null;
    }
    return status['matched'] as bool?;
  }

  bool get _startCompleterCompleted {
    final completer = _startCompleter;
    return completer == null || completer.isCompleted;
  }

  Future<Map<String, dynamic>> _getRealtimeDescriptor() async {
    final plugin = speechPluginRegistry.selectedPluginForCapability(
      SpeechPluginCapability.realtimeAsr,
    );
    if (plugin == null) {
      return _client.getSpeechRealtimeDescriptor();
    }
    final manifest = plugin.manifest;
    final config = _resolvedRealtimePluginConfig(manifest);
    if (config == null) {
      throw UnsupportedError(
        'Selected plugin does not support realtime ASR: ${manifest.id}',
      );
    }
    return switch (config.resolvedTransport) {
      SpeechPluginTransport.bridgeOpenAiCompatible =>
        _buildBridgeCompatibleDescriptor(config),
      SpeechPluginTransport.realtimeWebsocket =>
        _buildCustomRealtimeDescriptor(config, manifest.id),
      SpeechPluginTransport.mcpStreamableHttp => throw UnsupportedError(
          'MCP transport is not supported for realtime ASR: ${manifest.id}',
        ),
      SpeechPluginTransport.metadataOnly => throw UnsupportedError(
          'Realtime ASR plugin is installed but not executable yet: ${manifest.id}',
        ),
      SpeechPluginTransport.openAiCompatible => throw UnsupportedError(
          'OpenAI-compatible transport is not supported for realtime ASR: ${manifest.id}',
        ),
    };
  }

  Future<Map<String, dynamic>> _buildBridgeCompatibleDescriptor(
    SpeechPluginCapabilityConfig config,
  ) async {
    final path = _normalizeRealtimePath(config.path);
    final websocketPath = path.endsWith('/ws') ? path : '$path/ws';
    return <String, dynamic>{
      'websocket_path': websocketPath,
      'session_defaults': const <String, dynamic>{
        'ready': true,
        'missing_requirements': <dynamic>[],
      },
    };
  }

  Future<Map<String, dynamic>> _buildCustomRealtimeDescriptor(
    SpeechPluginCapabilityConfig config,
    String pluginId,
  ) async {
    final websocketUrl = (config.websocketUrl ?? '').trim();
    if (websocketUrl.isEmpty) {
      throw UnsupportedError(
        'Realtime websocket plugin is missing websocket_url / realtime_websocket_url: $pluginId',
      );
    }
    return <String, dynamic>{
      'websocket_path': Uri.parse(websocketUrl).path,
      'session_defaults': const <String, dynamic>{
        'ready': true,
        'missing_requirements': <dynamic>[],
      },
    };
  }

  String _normalizeRealtimePath(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) {
      return _defaultDescriptorPath;
    }
    return trimmed.startsWith('/') ? trimmed : '/$trimmed';
  }

  Uri _webSocketUri(String websocketPath) {
    final manifest = _activeRealtimePluginManifest;
    final resolvedConfig =
        manifest == null ? null : _resolvedRealtimePluginConfig(manifest);
    if (resolvedConfig?.resolvedTransport ==
        SpeechPluginTransport.realtimeWebsocket) {
      final websocketUrl = (resolvedConfig?.websocketUrl ?? '').trim();
      if (websocketUrl.isNotEmpty) {
        return Uri.parse(websocketUrl);
      }
    }
    final baseUrl = switch (resolvedConfig?.resolvedTransport) {
      SpeechPluginTransport.bridgeOpenAiCompatible =>
        _effectiveBridgeBaseUrl(resolvedConfig?.baseUrl),
      _ => _client.baseUrl,
    };
    final baseUri = Uri.parse(baseUrl);
    return baseUri.replace(
      scheme: baseUri.scheme == 'https' ? 'wss' : 'ws',
      path: baseUri.path.replaceFirst(RegExp(r'/$'), '') +
          (websocketPath.startsWith('/') ? websocketPath : '/$websocketPath'),
    );
  }

  Map<String, dynamic> _headers() {
    final manifest = _activeRealtimePluginManifest;
    final realtimeConfig =
        manifest == null ? null : _resolvedRealtimePluginConfig(manifest);
    if (realtimeConfig?.resolvedTransport ==
        SpeechPluginTransport.realtimeWebsocket) {
      final headers = <String, dynamic>{};
      if (_usesVolcengineSaucProtocol && manifest != null) {
        final apiKey = speechPluginRegistry.effectiveApiKeyForManifest(
          manifest,
        );
        if (apiKey.isNotEmpty) {
          headers['X-Api-Key'] = apiKey;
        }
        final resourceId = _volcengineSaucResourceId(manifest, realtimeConfig);
        if (resourceId.isNotEmpty) {
          headers['X-Api-Resource-Id'] = resourceId;
        }
        final requestId = _uuidV4();
        headers['X-Api-Connect-Id'] = requestId;
        headers['X-Api-Request-Id'] = requestId;
        headers['X-Api-Sequence'] = '-1';
        return headers;
      }
      final headerName = (realtimeConfig?.authHeader ?? '').trim();
      final apiKey = manifest == null
          ? ''
          : speechPluginRegistry.effectiveApiKeyForManifest(manifest);
      if (headerName.isNotEmpty && apiKey.isNotEmpty) {
        final scheme = (realtimeConfig?.authScheme ?? '').trim();
        headers[headerName] = scheme.isEmpty ? apiKey : '$scheme $apiKey';
      }
      return headers;
    }
    final target = Uri.parse(_effectiveBridgeBaseUrl(realtimeConfig?.baseUrl));
    if (target.origin != Uri.parse(_client.baseUrl).origin) return {};
    return _client.transportHeaders;
  }

  String _effectiveBridgeBaseUrl(String? configured) {
    final value = configured?.trim() ?? '';
    final settings = appSettingsController.settings;
    if (settings.relay.enabled) {
      if (value.isEmpty ||
          value == settings.bridgeUrl ||
          value == _client.baseUrl) {
        return _client.baseUrl;
      }
      throw const RelayException('bridge_override_requires_direct_connection');
    }
    return value.isEmpty ? _client.baseUrl : value;
  }

  String _volcengineSaucResourceId(
    SpeechPluginManifest manifest,
    SpeechPluginCapabilityConfig? config,
  ) {
    final overrides =
        speechPluginRegistry.configuredSettingsForPluginId(manifest.id);
    return (overrides[SpeechPluginSettingFieldKey.resourceId.id] ??
            config?.eventMap[SpeechPluginSettingFieldKey.resourceId.id] ??
            '')
        .trim();
  }

  String _volcengineSaucModelName() {
    final manifest = _activeRealtimePluginManifest;
    if (manifest == null) {
      return 'bigmodel';
    }
    final overrides =
        speechPluginRegistry.configuredSettingsForPluginId(manifest.id);
    final configured = overrides[SpeechPluginSettingFieldKey.model.id]?.trim();
    return configured?.isNotEmpty == true ? configured! : 'bigmodel';
  }

  void _handleCustomRealtimePluginMessage(
    Map<String, dynamic> decoded, {
    required SpeechPluginCapabilityConfig config,
    required void Function(BridgeRealtimeAsrUtterance utterance) onUtterance,
    void Function()? onSpeechStarted,
    void Function(String keyword)? onWakeWordDetected,
  }) {
    final eventField = config.eventMap['field'] ?? 'type';
    final type = decoded[eventField]?.toString().trim() ?? '';
    if (type.isEmpty) {
      return;
    }

    final speechStartedType =
        config.eventMap['speech_started'] ?? 'speech_started';
    final partialType = config.eventMap['partial'] ?? 'partial';
    final finalType = config.eventMap['final'] ?? 'final';
    final wakeWordType = config.eventMap['wake_word'] ?? 'wake_word_detected';
    final textField = config.textFieldMap['text'] ?? 'text';
    final keywordField = config.textFieldMap['keyword'] ?? 'keyword';

    if (type == speechStartedType) {
      onSpeechStarted?.call();
      return;
    }
    if (type == wakeWordType) {
      final keyword = decoded[keywordField]?.toString().trim() ?? '';
      if (keyword.isNotEmpty) {
        onWakeWordDetected?.call(keyword);
      }
      return;
    }
    if (type == partialType || type == finalType) {
      final text = decoded[textField]?.toString().trim() ?? '';
      if (text.isEmpty) {
        return;
      }
      onUtterance(
        BridgeRealtimeAsrUtterance(
          text: text,
          isFinal: type == finalType,
        ),
      );
    }
  }

  SpeechPluginCapabilityConfig? _resolvedRealtimePluginConfig(
    SpeechPluginManifest manifest,
  ) {
    final base = manifest.configFor(SpeechPluginCapability.realtimeAsr);
    if (base == null) {
      return null;
    }
    final overrides =
        speechPluginRegistry.configuredSettingsForPluginId(manifest.id);
    const capability = SpeechPluginCapability.realtimeAsr;
    final resolved = base.withSettingOverrides(capability, overrides);
    if (manifest.id == qwenSpeechManifest.id &&
        speechSettingsUseTokenPlan(overrides)) {
      throw Exception(currentL10n().voiceTokenPlanStreamingUnsupported);
    }
    if (manifest.id == qwenSpeechManifest.id &&
        speechSettingsUseHarnessMcp(overrides)) {
      throw Exception(currentL10n().voiceHarnessMcpStreamingUnsupported);
    }
    for (final field in manifest.settingFieldsForCapability(capability)) {
      if (speechSettingFieldIsRequired(field, overrides) &&
          resolved.settingValue(field.key, overrides).isEmpty) {
        throw Exception(
          'Plugin setting required: ${field.localizedLabel(_pluginLocaleTag())}',
        );
      }
    }

    return resolved;
  }

  static Future<BridgeRealtimeSocket> _defaultConnector(
    Uri uri, {
    Map<String, dynamic>? headers,
  }) {
    return transport.connectRealtimeSocket(uri, headers: headers);
  }

  String _pluginLocaleTag() {
    return preferredLocaleTagFromSetting(
      appSettingsController.settings.appLanguage,
    );
  }

  String _uuidV4() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0'));
    final value = hex.join();
    return '${value.substring(0, 8)}-'
        '${value.substring(8, 12)}-'
        '${value.substring(12, 16)}-'
        '${value.substring(16, 20)}-'
        '${value.substring(20)}';
  }
}
