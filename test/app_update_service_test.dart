import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:omni_code/src/services/app_update_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('can hand the same downloaded APK to the installer after permission',
      () async {
    const channel = MethodChannel('omni_code/app_update');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final paths = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'installApk');
      paths.add(call.arguments['path'] as String);
      if (paths.length == 1) {
        throw PlatformException(code: 'INSTALL_PERMISSION_REQUIRED');
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final service = AppUpdateService();
    final file = File('/tmp/downloaded-omni-update.apk');
    await expectLater(
      service.installApk(file),
      throwsA(isA<AppUpdateException>()
          .having((error) => error.code, 'code', 'INSTALL_PERMISSION_REQUIRED')),
    );
    await service.installApk(file);
    expect(paths, [file.path, file.path]);
  });

  test('rejects an APK redirect to HTTP', () async {
    var requests = 0;
    final service = AppUpdateService(httpClient: MockClient((request) async {
      requests++;
      expect(request.followRedirects, isFalse);
      return http.Response('', 302, headers: {
        'location': 'http://example.test/update.apk',
      });
    }));
    await expectLater(
      service.downloadApk('https://example.test/latest.apk'),
      throwsA(isA<AppUpdateException>()),
    );
    expect(requests, 1);
  });

  test('rejects truncated APK downloads and deletes the partial file',
      () async {
    final directory = await Directory.systemTemp.createTemp('update-test-');
    final previous = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TemporaryPath(directory.path);
    addTearDown(() async {
      PathProviderPlatform.instance = previous;
      await directory.delete(recursive: true);
    });
    final service = AppUpdateService(
      httpClient: MockClient.streaming((_, __) async {
        return http.StreamedResponse(
          Stream.value([1, 2]),
          200,
          contentLength: 4,
        );
      }),
    );
    await expectLater(
      service.downloadApk('https://example.test/update.apk'),
      throwsA(isA<AppUpdateException>()),
    );
    expect(await directory.list().toList(), isEmpty);
  });

  test('rejects an insecure APK URL before making the request', () async {
    final service = AppUpdateService(httpClient: MockClient((_) async {
      fail('An insecure APK URL must not be requested');
    }));
    await expectLater(
      service.downloadApk('http://example.test/update.apk'),
      throwsA(isA<AppUpdateException>()),
    );
  });

  group('AppUpdateService.resolveManifestUrl', () {
    test('keeps latest manifest when target version is empty', () {
      expect(
        AppUpdateService.resolveManifestUrl(
          manifestUrl:
              'https://github.com/omni-stream-ai/omni-code/releases/latest/download/update.json',
          targetVersion: '',
        ),
        'https://github.com/omni-stream-ai/omni-code/releases/latest/download/update.json',
      );
    });

    test('rewrites official latest GitHub manifest to a tagged release', () {
      expect(
        AppUpdateService.resolveManifestUrl(
          manifestUrl:
              'https://github.com/omni-stream-ai/omni-code/releases/latest/download/update.json',
          targetVersion: '0.2.1',
        ),
        'https://github.com/omni-stream-ai/omni-code/releases/download/v0.2.1/update.json',
      );
    });

    test('rewrites official tagged GitHub manifest to another tagged release',
        () {
      expect(
        AppUpdateService.resolveManifestUrl(
          manifestUrl:
              'https://github.com/omni-stream-ai/omni-code/releases/download/v0.3.0/update.json',
          targetVersion: 'v0.2.1',
        ),
        'https://github.com/omni-stream-ai/omni-code/releases/download/v0.2.1/update.json',
      );
    });

    test('keeps custom manifest URLs unchanged', () {
      expect(
        AppUpdateService.resolveManifestUrl(
          manifestUrl: 'https://bridge.example.com/app-update/manifest',
          targetVersion: '0.2.1',
        ),
        'https://bridge.example.com/app-update/manifest',
      );
    });
  });

  group('AppUpdateService.normalizeTargetVersion', () {
    test('trims and removes leading v prefix', () {
      expect(
        AppUpdateService.normalizeTargetVersion('  v0.2.1  '),
        '0.2.1',
      );
    });

    test('returns empty string for blank input', () {
      expect(AppUpdateService.normalizeTargetVersion('  '), isEmpty);
    });
  });

  group('AppUpdateService.isNewerVersionAvailable', () {
    test('prefers a higher version code', () {
      expect(
        AppUpdateService.isNewerVersionAvailableForTest(
          currentVersionName: '0.5.0',
          currentVersionCode: 8,
          candidate: const AppUpdateInfo(
            versionName: '0.5.0',
            versionCode: 9,
            apkUrl: 'https://example.com/app.apk',
            apkUrls: {},
            releaseNotes: '',
            force: false,
          ),
        ),
        isTrue,
      );
    });

    test('falls back to version name when version codes are equal', () {
      expect(
        AppUpdateService.isNewerVersionAvailableForTest(
          currentVersionName: '0.5.0',
          currentVersionCode: 8,
          candidate: const AppUpdateInfo(
            versionName: '0.5.1',
            versionCode: 8,
            apkUrl: 'https://example.com/app.apk',
            apkUrls: {},
            releaseNotes: '',
            force: false,
          ),
        ),
        isTrue,
      );
    });

    test('does not report update when candidate version is older', () {
      expect(
        AppUpdateService.isNewerVersionAvailableForTest(
          currentVersionName: '0.5.0',
          currentVersionCode: 8,
          candidate: const AppUpdateInfo(
            versionName: '0.4.9',
            versionCode: 8,
            apkUrl: 'https://example.com/app.apk',
            apkUrls: {},
            releaseNotes: '',
            force: false,
          ),
        ),
        isFalse,
      );
    });
  });
}

class _TemporaryPath extends PathProviderPlatform {
  _TemporaryPath(this.path);
  final String path;

  @override
  Future<String?> getTemporaryPath() async => path;
}
