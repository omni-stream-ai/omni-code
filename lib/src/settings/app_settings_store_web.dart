// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;

import 'app_settings_store.dart';

class WebAppSettingsStore implements AppSettingsStore {
  WebAppSettingsStore([this._storageKey = 'omni-code-settings']);
  final String _storageKey;

  @override
  Future<String?> read() async {
    return html.window.localStorage[_storageKey];
  }

  @override
  Future<void> write(String value) async {
    html.window.localStorage[_storageKey] = value;
  }
}

AppSettingsStore createPlatformAppSettingsStore(String name) => WebAppSettingsStore(name);
