import 'package:flutter/foundation.dart';

import 'desktop_window_service_stub.dart'
    if (dart.library.io) 'desktop_window_service_io.dart'
    if (dart.library.html) 'desktop_window_service_web.dart' as platform;

bool get supportsDesktopWindows =>
    kIsWeb ||
    const {TargetPlatform.linux, TargetPlatform.macOS, TargetPlatform.windows}
        .contains(defaultTargetPlatform);

Future<void> openDesktopWindow({Uri? location}) =>
    platform.openDesktopWindow(location: location);
