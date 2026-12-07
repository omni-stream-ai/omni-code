import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/bridge_compatibility.dart';
import 'package:omni_code/src/relay/relay_http_client.dart';
import 'package:omni_code/src/settings/app_settings.dart';

void main() {
  test(
      'health range pauses Bridge writes and a compatible recheck restores them',
      () async {
    const target = 'https://bridge.example';
    final previous = appSettingsController.settings;
    appSettingsController.debugReplaceSettings(
        AppSettings.defaults().copyWith(bridgeUrl: target));
    addTearDown(() => appSettingsController.debugReplaceSettings(previous));

    var minProtocol = bridgeClientProtocol + 1;
    var writes = 0;
    final client = BridgeClient(httpClient: MockClient((request) async {
      expect(
          request.headers[bridgeClientProtocolHeader], '$bridgeClientProtocol');
      if (request.url.path == '/health') {
        return http.Response(
            jsonEncode({
              'ok': true,
              'service': 'omni-code-bridge',
              'version': '2.0.0',
              'min_client_protocol': minProtocol,
            }),
            200);
      }
      if (request.method == 'GET') return http.Response('{"data":[]}', 200);
      writes++;
      return http.Response('{}', 200);
    }));
    addTearDown(client.dispose);

    await client.refreshCompatibility();
    expect(client.compatibility.value?.version, '2.0.0');
    expect(client.compatibility.value?.isIncompatible, isTrue);
    expect(await client.listAgents(), isEmpty);
    await expectLater(client.updateBridgeSettings(AppSettings.defaults()),
        throwsA(isA<BridgeProtocolException>()));
    expect(writes, 0);

    minProtocol = bridgeClientProtocol;
    await client.refreshCompatibility();
    expect(client.compatibility.value?.isIncompatible, isFalse);
    await client.updateBridgeSettings(AppSettings.defaults());
    expect(writes, 1);
  });

  test('incompatible response pauses this target without affecting other hosts',
      () async {
    const first = 'https://first.example';
    const second = 'https://second.example';
    final previous = appSettingsController.settings;
    final settings = AppSettings.defaults().copyWith(bridgeUrl: first);
    appSettingsController.debugReplaceSettings(settings);
    addTearDown(() => appSettingsController.debugReplaceSettings(previous));
    var outgoing = 0;
    final transport = RelayHttpClient(MockClient((request) async {
      outgoing++;
      if (request.url.origin == first) {
        return http.Response(
          '{"error":"incompatible_client_protocol","version":"2.0.0","min_client_protocol":${bridgeClientProtocol + 1}}',
          426,
        );
      }
      expect(request.headers[bridgeClientProtocolHeader],
          request.url.origin == second ? '$bridgeClientProtocol' : isNull);
      return http.Response('{}', 200);
    }));
    addTearDown(transport.close);

    await expectLater(transport.post(Uri.parse('$first/settings')),
        throwsA(isA<BridgeProtocolException>()));
    await expectLater(transport.post(Uri.parse('$first/v2/sessions')),
        throwsA(isA<BridgeProtocolException>()));
    expect(outgoing, 1);

    await transport.post(Uri.parse('https://provider.example/v1/request'));
    appSettingsController
        .debugReplaceSettings(settings.copyWith(bridgeUrl: second));
    await transport.post(Uri.parse('$second/settings'));
    expect(outgoing, 3);
  });
}
