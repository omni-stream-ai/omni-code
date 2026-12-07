import 'package:flutter/foundation.dart';

({String name, String? kind}) requestDeviceModel(
    TargetPlatform platform, String? model, String fallback) {
  final name = model?.trim() ?? '';
  if (name.isEmpty ||
      name.length > 100 ||
      RegExp(r'[\x00-\x1f\x7f]').hasMatch(name) ||
      name.toLowerCase() == 'unknown') {
    return (name: fallback, kind: null);
  }
  final lower = name.toLowerCase();
  final kind = switch (platform) {
    TargetPlatform.iOS when lower.startsWith('ipad') => 'tablet',
    TargetPlatform.iOS when lower.startsWith('iphone') => 'phone',
    TargetPlatform.macOS when lower.startsWith('macbook') => 'laptop',
    TargetPlatform.macOS
        when ['imac', 'mac mini', 'mac studio', 'mac pro']
            .any(lower.startsWith) =>
      'desktop',
    TargetPlatform.android
        when lower.contains('tablet') || lower.startsWith('sm-x') =>
      'tablet',
    TargetPlatform.android
        when RegExp(r'^(pixel [0-9]|sm-[sagf][0-9])').hasMatch(lower) =>
      'phone',
    _ => null,
  };
  return (name: name, kind: kind);
}
