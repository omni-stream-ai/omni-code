import 'dart:async';
import 'dart:collection';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'local_vad_service.dart';

typedef SpeechUploadChunk = ({Uint8List bytes, bool endsUtterance});

/// Filters mono PCM16 while keeping the original sample rate for upload.
class SpeechUploadFilter {
  SpeechUploadFilter(this.sampleRate, {LocalVadBackend? backend})
      : _backend = backend,
        _frameBytes = sampleRate * 32 ~/ 1000 * 2;

  static const pauseMillis = 1000;
  static const _lookaheadFrames = 12;

  final int sampleRate;
  final LocalVadBackend? _backend;
  final int _frameBytes;
  final _preRoll = Queue<Uint8List>();
  Uint8List _remainder = Uint8List(0);
  bool _speaking = false;
  int _pauseBytes = 0;

  static Stream<SpeechUploadChunk> stream(
    Stream<Uint8List> audio, {
    required int sampleRate,
    Future<LocalVadBackend?> Function()? backendFactory,
  }) async* {
    LocalVadBackend? backend;
    SpeechUploadFilter? filter;
    try {
      await for (final chunk in audio) {
        if (filter == null) {
          try {
            // Silero runs at 16 kHz, also for 24 kHz provider audio.
            backend = await (backendFactory?.call() ??
                SherpaLocalVadBackend.create(
                  minSpeechDuration: 0.12,
                  minSilenceDuration: 0.12,
                ));
          } catch (error) {
            debugPrint(
                '[speech-upload] Local speech model unavailable: $error');
          }
          filter = SpeechUploadFilter(sampleRate, backend: backend);
        }
        for (final upload in filter.add(chunk)) {
          yield upload;
        }
      }
      if (filter != null) yield* Stream.fromIterable(filter.finish());
    } finally {
      backend?.dispose();
    }
  }

  Iterable<SpeechUploadChunk> add(Uint8List chunk) sync* {
    final bytes = _remainder.isEmpty
        ? chunk
        : (Uint8List(_remainder.length + chunk.length)
          ..setAll(0, _remainder)
          ..setAll(_remainder.length, chunk));
    var offset = 0;
    while (offset + _frameBytes <= bytes.length) {
      yield* _processFrame(
          Uint8List.sublistView(bytes, offset, offset + _frameBytes));
      offset += _frameBytes;
    }
    _remainder = Uint8List.fromList(Uint8List.sublistView(bytes, offset));
  }

  Iterable<SpeechUploadChunk> finish() sync* {
    if (_remainder.length >= 2) {
      yield* _processFrame(Uint8List.sublistView(
        _remainder,
        0,
        _remainder.length & ~1,
      ));
    }
    if (_speaking) {
      for (final frame in _preRoll) {
        final count = min(frame.length, _maxPauseBytes - _pauseBytes);
        if (count <= 0) break;
        yield (
          bytes: Uint8List.sublistView(frame, 0, count),
          endsUtterance: false
        );
        _pauseBytes += count;
      }
      yield (bytes: Uint8List(0), endsUtterance: true);
    }
    _remainder = Uint8List(0);
    _preRoll.clear();
    _speaking = false;
    _pauseBytes = 0;
  }

  Iterable<SpeechUploadChunk> _processFrame(Uint8List frame) sync* {
    if (_containsSpeech(frame)) {
      for (final leading in _preRoll) {
        yield (bytes: leading, endsUtterance: false);
      }
      _preRoll.clear();
      _speaking = true;
      _pauseBytes = 0;
      yield (bytes: frame, endsUtterance: false);
    } else {
      // Hold uncertain audio until the detector can confirm an onset. Only
      // replace older frames, so opening syllables survive short pauses too.
      _preRoll.add(Uint8List.fromList(frame));
      if (_preRoll.length > _lookaheadFrames) {
        final length = _preRoll.removeFirst().length;
        if (_speaking) {
          final count = min(length, _maxPauseBytes - _pauseBytes);
          _pauseBytes += count;
          final ended = _pauseBytes >= _maxPauseBytes;
          if (ended) _speaking = false;
          yield (bytes: Uint8List(count), endsUtterance: ended);
        }
      }
    }
  }

  int get _maxPauseBytes => sampleRate * pauseMillis ~/ 1000 * 2;

  bool _containsSpeech(Uint8List frame) {
    final data = ByteData.sublistView(frame);
    final backend = _backend;
    if (backend == null) {
      // An energy threshold keeps silence trimming available on web and on
      // devices where the native VAD library cannot load.
      var sum = 0;
      for (var i = 0; i < frame.length; i += 2) {
        final sample = data.getInt16(i, Endian.little);
        sum += sample * sample;
      }
      return sum >= frame.length ~/ 2 * 240 * 240;
    }
    final samples = Float32List(512);
    final sourceSamples = frame.length ~/ 2;
    for (var i = 0; i < samples.length; i++) {
      final source = (i * sampleRate) ~/ 16000;
      if (source >= sourceSamples) break;
      samples[i] = data.getInt16(source * 2, Endian.little) / 32768;
    }
    backend.acceptWaveform(samples);
    backend.drainSegments();
    return backend.detected;
  }
}

/// Compacts WAV recordings from the app. Other audio formats retain their
/// original upload path. A null result means that the recording is silent.
Future<Uint8List?> compactSpeechWav(Uint8List input) async {
  if (input.length < 44 ||
      String.fromCharCodes(input.sublist(0, 4)) != 'RIFF' ||
      String.fromCharCodes(input.sublist(8, 12)) != 'WAVE') {
    return input;
  }
  final header = ByteData.sublistView(input);
  int? sampleRate;
  for (var position = 12; position + 8 <= input.length;) {
    final type = String.fromCharCodes(input.sublist(position, position + 4));
    final size = header.getUint32(position + 4, Endian.little);
    final start = position + 8;
    final end = start + size;
    if (end > input.length) return input;
    if (type == 'fmt ' && size >= 16) {
      if (header.getUint16(start, Endian.little) != 1 ||
          header.getUint16(start + 2, Endian.little) != 1 ||
          header.getUint16(start + 14, Endian.little) != 16) {
        return input;
      }
      sampleRate = header.getUint32(start + 4, Endian.little);
    }
    if (type == 'data' && (sampleRate == 16000 || sampleRate == 24000)) {
      final pcm = BytesBuilder(copy: false);
      final chunks = SpeechUploadFilter.stream(
        Stream.value(Uint8List.sublistView(input, start, end)),
        sampleRate: sampleRate!,
      );
      await for (final chunk in chunks) {
        pcm.add(chunk.bytes);
      }
      if (pcm.isEmpty) return null;
      final result = Uint8List(start + pcm.length)
        ..setRange(0, start, input)
        ..setAll(start, pcm.takeBytes());
      ByteData.sublistView(result)
        ..setUint32(4, result.length - 8, Endian.little)
        ..setUint32(position + 4, result.length - start, Endian.little);
      return result;
    }
    position = end + (size.isOdd ? 1 : 0);
  }
  return input;
}
