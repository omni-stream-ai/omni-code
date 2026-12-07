import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omni_code/src/services/request_device_model.dart';

void main() {
  test(
      'request metadata preserves model names and only classifies recognized models',
      () {
    for (final (platform, model, kind) in [
      (TargetPlatform.android, 'SM-S918B', 'phone'),
      (TargetPlatform.android, 'Pixel Tablet', 'tablet'),
      (TargetPlatform.macOS, 'MacBook Air', 'laptop'),
      (TargetPlatform.macOS, 'Mac mini', 'desktop'),
      (TargetPlatform.iOS, 'iPad', 'tablet'),
      (TargetPlatform.android, 'Other model', null),
    ]) {
      expect(requestDeviceModel(platform, model, 'Device'),
          (name: model, kind: kind));
    }
    for (final model in [null, 'unknown', ' ', 'A\nB']) {
      expect(
          requestDeviceModel(TargetPlatform.android, model, 'Android Device'),
          (name: 'Android Device', kind: null));
    }
  });
}
