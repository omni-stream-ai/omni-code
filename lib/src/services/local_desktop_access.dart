import 'dart:io';
import 'package:flutter/foundation.dart';

const localDesktopMarker = 'local-os-user-v1';

bool isLocalDesktopOrigin(String origin) {
  if (kIsWeb || !(Platform.isLinux || Platform.isMacOS || Platform.isWindows)) return false;
  final uri = Uri.tryParse(origin);
  return uri != null && uri.scheme == 'http' && uri.host == '127.0.0.1' && uri.userInfo.isEmpty &&
      !uri.hasQuery && !uri.hasFragment && (uri.path.isEmpty || uri.path == '/');
}

String? localDesktopKey(String origin, {String? directory}) {
  if (!isLocalDesktopOrigin(origin)) return null;
  final home = Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
  final root = directory ?? Platform.environment['OMNI_CODE_HOME'] ?? '$home/.omni-code';
  try {
    final key = File('$root/desktop-access-${Uri.parse(origin).port}.key').readAsStringSync();
    return RegExp(r'^local-v1\.[A-Za-z0-9_-]{43}$').hasMatch(key) ? key : null;
  } on FileSystemException {
    return null;
  }
}
