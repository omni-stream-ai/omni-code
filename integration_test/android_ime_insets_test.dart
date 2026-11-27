import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

class _InsetRecorder with WidgetsBindingObserver {
  final heights = <double>[];

  @override
  void didChangeMetrics() {
    heights.add(WidgetsBinding
        .instance.platformDispatcher.implicitView!.viewInsets.bottom);
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Android 12L keyboard sends settled insets on gauguinpro',
      (tester) async {
    if (!Platform.isAndroid) {
      markTestSkipped('Requires an Android device');
      return;
    }
    final info = await DeviceInfoPlugin().androidInfo;
    if (info.device != 'gauguinpro' || info.version.sdkInt != 32) {
      markTestSkipped('Requires gauguinpro on Android API 32');
      return;
    }

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
          body: Align(alignment: Alignment.bottomCenter, child: TextField())),
    ));
    final recorder = _InsetRecorder();
    WidgetsBinding.instance.addObserver(recorder);
    addTearDown(() => WidgetsBinding.instance.removeObserver(recorder));

    for (final show in [true, false, true, false]) {
      final start = tester.view.viewInsets.bottom;
      recorder.heights.clear();
      if (show) {
        await tester.tap(find.byType(TextField));
      } else {
        await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      }
      // Keep observing after the first change to cover the entire IME animation.
      final timer = Stopwatch()..start();
      while (timer.elapsed < const Duration(seconds: 2)) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      final end = tester.view.viewInsets.bottom;
      expect(start > 0, !show);
      expect(end > 0, show, reason: 'The real keyboard must change visibility');
      final intermediate = recorder.heights.toSet()..removeAll([start, end]);
      expect(intermediate, isEmpty,
          reason: 'The Android workaround must not relay animated IME heights');
    }
  });
}
