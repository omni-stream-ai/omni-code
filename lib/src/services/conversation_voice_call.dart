import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../bridge_client.dart';
import '../plugins/speech_plugin_models.dart';
import '../plugins/speech_plugin_registry.dart';
import '../settings/app_settings.dart';
import 'audio_recording_service.dart';
import 'bridge_realtime_asr_service.dart';
import 'realtime_voice_service.dart';
import 'speech_input_service.dart';
import 'speech_upload_filter.dart';
import 'tts_service.dart';

enum ConversationCallPhase { connecting, listening, working, speaking }

class ConversationVoiceCall extends ChangeNotifier {
  ConversationVoiceCall({
    required BridgeClient client,
    required this.onTranscript,
    SpeechInputService? speech,
    TtsService? tts,
  })  : _speech = speech ?? SpeechInputService(),
        _tts = tts ?? TtsService(),
        _bridge = BridgeRealtimeAsrService(client: client);

  final Future<void> Function(String) onTranscript;
  final SpeechInputService _speech;
  final TtsService _tts;
  final BridgeRealtimeAsrService _bridge;
  AudioRecordingService? _recorder;
  final _model = RealtimeVoiceService();
  StreamSubscription<Uint8List>? _capture;
  Completer<void>? _playing;
  Future<void> _captureOperations = Future.value();
  Future<void> _stopping = Future.value();
  Future<void> _announcements = Future.value();
  int _epoch = 0;
  bool _disposed = false;
  bool _processing = false;
  bool _captureActive = false;
  bool _ready = false;
  bool _muted = false;
  bool _direct = false;
  bool _trimSilence = false;
  bool _bridgeInput = false;
  bool _suppressSystemStatus = false;
  int _systemRun = 0;
  Timer? _systemRestart;
  String? _localeId;
  bool active = false;
  bool failed = false;
  bool captions = true;
  String subtitle = '';
  ConversationCallPhase phase = ConversationCallPhase.connecting;

  bool get muted => _muted;

  Future<void> start({required String localeId}) async {
    await _stopping;
    if (active || _disposed) return;
    final settings = appSettingsController.settings;
    final epoch = ++_epoch;
    _localeId = localeId;
    _muted = false;
    failed = false;
    captions = true;
    _direct = !kIsWeb && settings.realtimeVoice.enabled;
    _trimSilence = settings.trimAsrSilence;
    final plugin = speechPluginRegistry.selectedPluginForCapability(
      SpeechPluginCapability.realtimeAsr,
    );
    final transport = plugin?.manifest
        .configFor(SpeechPluginCapability.realtimeAsr)
        ?.transport;
    _bridgeInput = transport == SpeechPluginTransport.bridgeOpenAiCompatible ||
        transport == SpeechPluginTransport.realtimeWebsocket ||
        plugin == null && settings.asrProvider == AsrProvider.bridgeLocal;
    active = true;
    subtitle = '';
    _setPhase(ConversationCallPhase.connecting);
    try {
      if (_speech.isListening) await _speech.cancel();
      if (!_current(epoch)) return;
      if (_direct) {
        await _model.connect(
          settings.realtimeVoice,
          silenceMs: _trimSilence
              ? min(settings.callModeSpeechPauseMillis,
                  SpeechUploadFilter.pauseMillis - 64)
              : settings.callModeSpeechPauseMillis,
          onTranscript: (text, finalText) => _receive(epoch, text, finalText),
          onFailure: () => _fail(epoch),
        );
      } else {
        await _tts.initialize(
          onComplete: _completePlayback,
          onCancel: _completePlayback,
          onError: (_) => _completePlayback(),
        );
        if (!_current(epoch)) return;
        if (!_bridgeInput) {
          final ready = await _speech.initialize(
            onStatus: (status) {
              if (status == 'notListening' || status == 'done') {
                _systemRestart?.cancel();
                _systemRestart = Timer(const Duration(milliseconds: 400), () {
                  if (_current(epoch) &&
                      !_processing &&
                      !_muted &&
                      !_suppressSystemStatus) {
                    unawaited(_startCapture(epoch, forceSystem: true));
                  }
                });
              }
            },
            onError: (_, permanent) {
              if (permanent) _fail(epoch);
            },
          );
          if (!ready) {
            throw StateError('Continuous speech recognition is unavailable');
          }
        }
      }
      if (_current(epoch)) {
        _ready = true;
        await _startCapture(epoch);
      }
    } catch (_) {
      _fail(epoch);
    }
  }

  bool _current(int epoch) => !_disposed && active && _epoch == epoch;

  void _setPhase(ConversationCallPhase next) {
    phase = next;
    if (!_disposed) notifyListeners();
  }

  Future<void> _serializeCapture(Future<void> Function() operation) {
    final next = _captureOperations.then((_) => operation());
    _captureOperations = next.catchError((Object _) {});
    return next;
  }

  Future<void> _startCapture(int epoch, {bool forceSystem = false}) async {
    try {
      await _serializeCapture(() async {
        if (!_current(epoch) ||
            !_ready ||
            _muted ||
            _processing ||
            phase == ConversationCallPhase.speaking) {
          return;
        }
        if (_captureActive &&
            (!forceSystem || _direct || _bridgeInput || _speech.isListening)) {
          return;
        }
        _captureActive = true;
        if (_direct || _bridgeInput) {
          final recorder = _recorder ??= AudioRecordingService();
          if (!await recorder.hasPermission()) {
            throw StateError('Microphone access denied');
          }
          if (!_current(epoch) || _muted || _processing) return;
          if (_direct) {
            final stream = await recorder
                .startRealtimeModelStream(RealtimeVoiceService.sampleRate);
            if (!_current(epoch) || _muted || _processing) return;
            _model.setMicrophoneEnabled(true);
            final audio = _trimSilence
                ? SpeechUploadFilter.stream(
                    stream,
                    sampleRate: RealtimeVoiceService.sampleRate,
                  )
                    .where((chunk) => chunk.bytes.isNotEmpty)
                    .map((chunk) => chunk.bytes)
                : stream;
            _capture = audio.listen(_model.addAudio,
                onError: (Object _) => _fail(epoch));
          } else {
            final stream = await recorder.startStream();
            if (!_current(epoch) || _muted || _processing) return;
            await _bridge.start(
              audioStream: stream,
              config: BridgeRealtimeAsrConfig(
                endpointTrailingSilenceMs:
                    appSettingsController.settings.callModeSpeechPauseMillis,
              ),
              onUtterance: (event) {
                if (event.accepted) _receive(epoch, event.text, event.isFinal);
              },
              onError: (_) => _fail(epoch),
            );
          }
        } else {
          _suppressSystemStatus = false;
          final run = ++_systemRun;
          await _speech.startListening(
            localeId: _localeId,
            onResult: (text, finalText) {
              if (run == _systemRun) _receive(epoch, text, finalText);
            },
          );
        }
        if (_current(epoch) && !_muted && !_processing) {
          _setPhase(ConversationCallPhase.listening);
        }
      });
    } catch (_) {
      _fail(epoch);
    }
  }

  Future<void> _pauseCapture() async {
    _model.setMicrophoneEnabled(false);
    _systemRun++;
    _suppressSystemStatus = true;
    _systemRestart?.cancel();
    await _serializeCapture(() async {
      if (!_captureActive) return;
      _captureActive = false;
      if (_direct || _bridgeInput) {
        await _capture?.cancel();
        _capture = null;
        if (_bridgeInput && !_direct) await _bridge.cancel();
        await _recorder?.cancel();
      } else {
        await _speech.cancel();
      }
    });
  }

  void _receive(int epoch, String text, bool isFinal) {
    if (!_current(epoch) ||
        _muted ||
        _processing ||
        phase == ConversationCallPhase.speaking) {
      return;
    }
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    subtitle = trimmed;
    if (!isFinal) {
      notifyListeners();
      return;
    }
    _processing = true;
    _setPhase(ConversationCallPhase.working);
    unawaited(_submit(epoch, trimmed));
  }

  Future<void> _submit(int epoch, String text) async {
    try {
      await _pauseCapture();
      if (_current(epoch)) await onTranscript(text);
    } catch (_) {
      _fail(epoch);
    } finally {
      if (_current(epoch)) {
        _processing = false;
        await _startCapture(epoch);
      }
    }
  }

  void toggleCaptions() {
    captions = !captions;
    notifyListeners();
  }

  Future<void> toggleMute() async {
    if (!active) return;
    final epoch = _epoch;
    _muted = !_muted;
    notifyListeners();
    if (_muted) {
      await _pauseCapture().catchError((Object _) => _fail(epoch));
    } else {
      await _startCapture(epoch);
    }
  }

  Future<void> announce(String text) {
    final epoch = _epoch;
    final next = _announcements.then((_) => _announce(epoch, text));
    _announcements = next;
    return next;
  }

  Future<void> _announce(int epoch, String text) async {
    if (!_current(epoch) || text.trim().isEmpty) return;
    _setPhase(ConversationCallPhase.speaking);
    try {
      await _pauseCapture();
      if (!_current(epoch)) return;
      final playing = _playing = Completer<void>();
      subtitle = text;
      notifyListeners();
      if (_direct) {
        final pcm = await _model.speak(text);
        if (!_current(epoch)) return;
        await _tts.playPcm(pcm, RealtimeVoiceService.sampleRate,
            onComplete: _completePlayback);
      } else {
        await _tts.speak(text);
      }
      await playing.future.timeout(const Duration(seconds: 35));
    } catch (_) {
      _fail(epoch);
    } finally {
      if (_current(epoch)) {
        _playing = null;
        _setPhase(_processing
            ? ConversationCallPhase.working
            : ConversationCallPhase.listening);
        await _startCapture(epoch);
      }
    }
  }

  void _completePlayback() {
    final playing = _playing;
    if (playing != null && !playing.isCompleted) playing.complete();
  }

  void _fail(int epoch) {
    if (!_current(epoch)) return;
    failed = true;
    unawaited(stop());
  }

  Future<void> stop() async {
    if (!active) return _stopping;
    active = false;
    _ready = false;
    _epoch++;
    _processing = false;
    _completePlayback();
    _playing = null;
    if (!_disposed) notifyListeners();
    _announcements = Future.value();
    final cleanup = Future.wait([
      _pauseCapture().catchError((Object _) {}),
      _model.close().catchError((Object _) {}),
      _tts.stop(notifyCancel: false).catchError((Object _) {}),
    ]);
    _stopping = cleanup.then((_) {});
    await _stopping;
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(stop()
        .whenComplete(() => _recorder?.dispose().catchError((Object _) {})));
    super.dispose();
  }
}
