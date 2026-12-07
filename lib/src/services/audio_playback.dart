import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

Future<void>? _initialization;
Future<AudioSource>? _notificationSound;

Future<void> ensureAudioPlaybackInitialized() {
  if (SoLoud.instance.isInitialized) return Future.value();
  return _initialization ??= SoLoud.instance.init().whenComplete(() {
    _initialization = null;
  });
}

Future<void> playLinuxNotificationSound() async {
  const path = 'assets/sounds/notification.wav';
  final data = await rootBundle.load(path);
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  // Use the desktop's selected output when a sound server is available.
  if (await _playWithLinuxTool(
          'pw-play', ['--media-role=Notification', '-'], bytes) ||
      await _playWithLinuxTool(
          'paplay', ['--property=media.role=event'], bytes)) {
    return;
  }

  await ensureAudioPlaybackInitialized();
  final player = SoLoud.instance;
  try {
    final sound = await (_notificationSound ??= player.loadMem(path, bytes));
    player.play(sound);
  } catch (_) {
    _notificationSound = null;
    rethrow;
  }
}

Future<bool> _playWithLinuxTool(
    String executable, List<String> arguments, Uint8List bytes) async {
  Process? process;
  try {
    process = await Process.start(executable, arguments);
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    process.stdin.add(bytes);
    await process.stdin.close().timeout(const Duration(seconds: 3));
    return await process.exitCode.timeout(const Duration(seconds: 3)) == 0;
  } on ProcessException {
    return false;
  } on IOException {
    process?.kill();
    return false;
  } on TimeoutException {
    process?.kill();
    return false;
  }
}
