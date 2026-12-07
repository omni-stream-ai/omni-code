import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:omni_code/src/services/speech_upload_filter.dart';

void main() {
  test('a silent stream produces no upload', () {
    final filter = SpeechUploadFilter(16000);
    expect(filter.add(Uint8List(16000 * 2 * 10)).toList(), isEmpty);
    expect(filter.finish().toList(), isEmpty);
  });

  test('keeps speech onset and short gaps, caps the long pause', () {
    const sampleRate = 16000;
    final filter = SpeechUploadFilter(sampleRate);
    final quietOnset = _pcm(sampleRate, 32, level: 80);
    final speech = _pcm(sampleRate, 320, level: 2000);
    final shortPause = _pcm(sampleRate, 160);
    final longPause = _pcm(sampleRate, 3200);

    expect(filter.add(_pcm(sampleRate, 3200)).toList(), isEmpty);
    expect(filter.add(quietOnset).toList(), isEmpty);
    final first = filter.add(speech).toList();
    expect(first.any((chunk) => _firstSample(chunk.bytes) == 80), isTrue);
    expect(
        first
            .where((chunk) => _firstSample(chunk.bytes) == 2000)
            .expand((chunk) => chunk.bytes),
        speech);

    expect(filter.add(shortPause).toList(), isEmpty);
    final continued = filter.add(speech).toList();
    expect(continued.first.bytes, everyElement(0));
    expect(
        continued.expand((chunk) => chunk.bytes), [...shortPause, ...speech]);
    expect(continued.any((chunk) => chunk.endsUtterance), isFalse);

    final trailing = filter.add(longPause).toList();
    expect(trailing.expand((chunk) => chunk.bytes), hasLength(sampleRate * 2));
    expect(trailing.expand((chunk) => chunk.bytes), everyElement(0));
    expect(trailing.where((chunk) => chunk.endsUtterance), [trailing.last]);
    expect(filter.add(speech).any((chunk) => _firstSample(chunk.bytes) == 2000),
        isTrue);
    expect(filter.finish().last.endsUtterance, isTrue);
  });

  test('24 kHz audio survives arbitrary chunk boundaries without resampling',
      () {
    final filter = SpeechUploadFilter(24000);
    final speech = _pcm(24000, 76, level: 2000);
    final output = <SpeechUploadChunk>[
      ...filter.add(Uint8List.sublistView(speech, 0, 101)),
      ...filter.add(Uint8List.sublistView(speech, 101)),
      ...filter.finish(),
    ];
    expect(output.expand((chunk) => chunk.bytes), speech);
    expect(output.last.endsUtterance, isTrue);
  });
}

int _firstSample(Uint8List bytes) =>
    ByteData.sublistView(bytes).getInt16(0, Endian.little);

Uint8List _pcm(int sampleRate, int milliseconds, {int level = 0}) {
  final bytes = Uint8List(sampleRate * milliseconds ~/ 1000 * 2);
  final data = ByteData.sublistView(bytes);
  for (var offset = 0; offset < bytes.length; offset += 2) {
    data.setInt16(offset, level, Endian.little);
  }
  return bytes;
}
