import 'package:flutter/widgets.dart';

import '../services/session_file_access.dart';
import 'openpencil_preview_native.dart'
    if (dart.library.js_interop) 'openpencil_preview_web.dart';

class PluginFilePreview {
  const PluginFilePreview({
    required this.pluginId,
    required this.extensions,
    required this.build,
  });

  final String pluginId;
  final Set<String> extensions;
  final Widget Function(SessionFileAccess access, int revision) build;

  static const registered = [
    PluginFilePreview(
      pluginId: 'openpencil',
      extensions: {'op'},
      build: _openPencil,
    ),
  ];

  static Widget _openPencil(SessionFileAccess access, int revision) =>
      PlatformOpenPencilPreview(
        key: const ValueKey('plugin-file-preview-openpencil'),
        access: access,
        revision: revision,
      );

  static Iterable<PluginFilePreview> forPath(String path) {
    final extension = sessionFileExtension(path);
    return registered
        .where((preview) => preview.extensions.contains(extension));
  }
}
