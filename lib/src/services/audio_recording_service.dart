import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../l10n/current_l10n.dart';

class AudioRecordingEnvironmentException implements Exception {
  const AudioRecordingEnvironmentException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AudioRecordingService {
  AudioRecordingService({
    AudioRecorder? recorder,
    Future<bool> Function(String)? debugLinuxToolAvailable,
  })  : _recorder = recorder ?? AudioRecorder(),
        _linuxToolAvailable = debugLinuxToolAvailable ??
            (!kIsWeb && Platform.isLinux ? _probeLinuxTool : null);

  static const speechRecordConfig = RecordConfig(
    encoder: AudioEncoder.wav,
    sampleRate: 16000,
    numChannels: 1,
    autoGain: true,
    echoCancel: true,
    noiseSuppress: true,
    androidConfig: AndroidRecordConfig(
      audioSource: AndroidAudioSource.voiceCommunication,
      audioManagerMode: AudioManagerMode.modeInCommunication,
    ),
  );

  static const speechStreamConfig = RecordConfig(
    encoder: AudioEncoder.pcm16bits,
    sampleRate: 16000,
    numChannels: 1,
    autoGain: true,
    echoCancel: true,
    noiseSuppress: true,
    androidConfig: AndroidRecordConfig(
      audioSource: AndroidAudioSource.voiceCommunication,
      audioManagerMode: AudioManagerMode.modeInCommunication,
    ),
  );

  final AudioRecorder _recorder;
  final Future<bool> Function(String)? _linuxToolAvailable;

  Future<bool> hasPermission() {
    return _recorder.hasPermission();
  }

  Future<String> start() async {
    await _checkLinuxRecordingTools(encodeWav: true);
    final directory = await getTemporaryDirectory();
    final filePath =
        '${directory.path}/omni-code-${DateTime.now().millisecondsSinceEpoch}.wav';

    await _recorder.start(
      speechRecordConfig,
      path: filePath,
    );

    return filePath;
  }

  Future<Stream<Uint8List>> startStream() =>
      startRealtimeModelStream(speechStreamConfig.sampleRate);

  Future<Stream<Uint8List>> startRealtimeModelStream(int sampleRate) async {
    await _checkLinuxRecordingTools(encodeWav: false);
    if (sampleRate == speechStreamConfig.sampleRate) {
      return _recorder.startStream(speechStreamConfig);
    }
    return _recorder.startStream(RecordConfig(
      encoder: speechStreamConfig.encoder,
      sampleRate: sampleRate,
      numChannels: speechStreamConfig.numChannels,
      autoGain: speechStreamConfig.autoGain,
      echoCancel: speechStreamConfig.echoCancel,
      noiseSuppress: speechStreamConfig.noiseSuppress,
      androidConfig: speechStreamConfig.androidConfig,
    ));
  }

  Future<void> _checkLinuxRecordingTools({required bool encodeWav}) async {
    final available = _linuxToolAvailable;
    if (available == null) return;

    // record_linux invokes FFmpeg only when writing an audio file.
    final tools = ['parecord', if (encodeWav) 'ffmpeg'];
    final results = await Future.wait(tools.map(available));
    final missing = [
      for (var i = 0; i < tools.length; i++)
        if (!results[i]) tools[i],
    ];
    if (missing.isEmpty) return;

    final packages =
        missing.map((tool) => tool == 'parecord' ? 'pulseaudio-utils' : tool);
    throw AudioRecordingEnvironmentException(
      currentL10n().linuxRecordingToolsMissing(
        missing.join(', '),
        'sudo apt install ${packages.join(' ')}',
      ),
    );
  }

  static Future<bool> _probeLinuxTool(String executable) async {
    try {
      final versionFlag = executable == 'ffmpeg' ? '-version' : '--version';
      final result = await Process.run(executable, [versionFlag]);
      return result.exitCode == 0;
    } on ProcessException {
      return false;
    }
  }

  Future<String?> stop() {
    return _recorder.stop();
  }

  Future<void> cancel() {
    return _recorder.cancel();
  }

  Future<void> dispose() {
    return _recorder.dispose();
  }
}
