import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/relay/relay_settings_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/src/relay/relay_api.dart';
import 'package:omni_code/src/relay/relay_http_client.dart';
import 'package:omni_code/src/relay/relay_settings.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/settings/app_settings.dart';
import 'package:omni_code/src/settings/app_settings_store.dart';
import 'package:omni_code/src/services/authenticated_resource_client.dart';
import 'package:omni_code/src/widgets/account_connection.dart';

String secret() =>
    base64UrlEncode(List.generate(32, (_) => Random.secure().nextInt(256)))
        .replaceAll('=', '');
RelaySettings session() => RelaySettings(
    origin: 'https://relay.example',
    token: secret(),
    clientKey: secret(),
    clientId: 'device',
    expiresAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
    serviceId: 'service',
    enabled: true);
void main() {
  setUp(() {
    appSettingsController.debugReplaceStore(_MemoryRelaySettingsStore());
    appSettingsController.pushEphemeralSettings(AppSettings.defaults());
  });
  tearDown(() => appSettingsController.popEphemeralSettings());
  test('a renewable Relay login survives its original deadline and reload',
      () async {
    final legacy = session();
    final api = RelayApi(client: MockClient((request) async {
      expect(request.headers['authorization'], 'Bearer ${legacy.token}');
      return http.Response('{"services":[],"renews_on_use":true}', 200);
    }));
    addTearDown(api.close);
    final directory = await api.directory(legacy);
    final renewable = directory.updateMetadata(legacy).copyWith(expiresAt: 1);
    await appSettingsController
        .save(appSettingsController.settings.copyWith(relay: renewable));
    await appSettingsController.load();
    final restored = appSettingsController.settings.relay;
    expect(restored.signedIn, isTrue);
    expect(restored.headers, renewable.headers);
    expect(legacy.copyWith(expiresAt: 1).signedIn, isFalse);
  });

  test('only an invalid Relay session clears the current login', () async {
    final relay = session().copyWith(renewsOnUse: true, expiresAt: 1);
    await appSettingsController
        .save(appSettingsController.settings.copyWith(relay: relay));
    var fromRelay = false;
    final client = RelayHttpClient(MockClient((request) async => http.Response(
          '{"error":"login_required"}',
          401,
          headers: {if (fromRelay) 'x-relay-session': 'invalid'},
        )));
    addTearDown(client.close);
    final uri = Uri.parse('${relay.serviceUrl}/projects');
    final upstream = await client.get(uri, headers: relay.headers);
    expect(upstream.statusCode, 401);
    expect(appSettingsController.settings.relay.signedIn, isTrue);

    fromRelay = true;
    await expectLater(client.get(uri, headers: relay.headers),
        throwsA(isA<RelayException>()));
    await appSettingsController.load();
    final restored = appSettingsController.settings.relay;
    expect(restored.signedIn, isFalse);
    expect(restored.clientKey, relay.clientKey);
  });

  test('a delayed directory rejection cannot clear a newer login', () async {
    final old = session().copyWith(renewsOnUse: true);
    final current = session().copyWith(renewsOnUse: true);
    await appSettingsController
        .save(appSettingsController.settings.copyWith(relay: old));
    final response = Completer<http.Response>();
    final api = RelayApi(client: MockClient((_) => response.future));
    addTearDown(api.close);
    final request =
        expectLater(api.directory(old), throwsA(isA<RelayException>()));
    await appSettingsController
        .save(appSettingsController.settings.copyWith(relay: current));
    response.complete(http.Response('{"error":"login_required"}', 401));
    await request;
    expect(
        appSettingsController.settings.relay.matchesSession(current), isTrue);
  });

  testWidgets(
      'one Relay login connects remotely and can enable the local Bridge',
      (tester) async {
    var loginStarts = 0;
    final issued = secret();
    final api = RelayApi(client: MockClient((request) async {
      if (request.url.path == '/v1/device-login/start') {
        loginStarts++;
        return http.Response(
            jsonEncode({
              'device_code': secret(),
              'user_code': 'ABCDEF23',
              'verification_uri': 'https://relay.omnistreamai.com/',
              'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 300,
              'interval': 5,
            }),
            200);
      }
      if (request.url.path == '/v1/device-login/poll') {
        return http.Response(
            jsonEncode({
              'token': issued,
              'client_id': 'desktop',
              'account_email': 'user@example.test',
              'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 600,
              'renews_on_use': true,
            }),
            200);
      }
      expect(request.url.path, '/v1/services');
      return http.Response(
          jsonEncode({
            'services': [
              {
                'id': 'remote',
                'kind': 'omni-code',
                'name': 'Studio',
                'online': true,
                'access': 'allowed'
              },
            ],
          }),
          200);
    }));
    addTearDown(api.close);
    final client = _HostRelayClient();
    addTearDown(client.dispose);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ListView(children: [
          RelaySettingsCard(
              api: api, client: client, onConnectionChanged: () {}),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to Relay'), findsOneWidget);
    expect(find.text('Enable remote access to this computer'), findsNothing);
    await tester.tap(find.text('Sign in to Relay'));
    await tester.pumpAndSettle();
    expect(find.text('ABCDEF23'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Studio'), findsOneWidget);
    expect(find.text('Sign in to Relay'), findsNothing);
    expect(client.enableSession, isNull);
    await tester.tap(find.text('Enable remote access to this computer'));
    await tester.pumpAndSettle();
    expect(client.enableSession?.token == issued, isTrue);
    expect(loginStarts, 1);
    expect(appSettingsController.settings.relay.enabled, isFalse);
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(appSettingsController.settings.relay.serviceId, 'remote');
    expect(appSettingsController.settings.relay.serviceName, 'Studio');
    expect(
        appSettingsController.settings.relay.accountEmail, 'user@example.test');
    expect(appSettingsController.settings.relay.enabled, isTrue);
    expect(find.text('Let other devices access this computer'), findsOneWidget);
  });

  testWidgets('account dialog starts pairing, switches computers and signs out',
      (tester) async {
    var loginStarts = 0;
    var logouts = 0;
    var directoryReads = 0;
    String? copiedCode;
    final firstDirectory = Completer<void>();
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copiedCode = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final api = RelayApi(client: MockClient((request) async {
      if (request.url.path == '/v1/services' && ++directoryReads == 1) {
        await firstDirectory.future;
      }
      final value = switch (request.url.path) {
        '/v1/device-login/start' => {
            'device_code': secret(),
            'user_code': 'ABCDEF23',
            'verification_uri': 'https://relay.omnistreamai.com/',
            'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 300,
            'interval': 5,
            'start': ++loginStarts,
          },
        '/v1/device-login/poll' => {
            'token': secret(),
            'client_id': 'device',
            'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 300,
            'account_email': 'user@example.test',
          },
        '/v1/services' => {
            'account_email': 'user@example.test',
            'account_name': 'Lin',
            'account_avatar_url': 'https://example.test/avatar.png',
            'services': [
              for (final (id, name) in [
                ('studio', 'Studio'),
                ('office', 'Office')
              ])
                {
                  'id': id,
                  'name': name,
                  'kind': 'omni-code',
                  'online': true,
                  'access': 'allowed',
                },
            ],
          },
        '/v1/logout' => null,
        _ => throw StateError('Unexpected Relay request'),
      };
      if (value == null) {
        logouts++;
        return http.Response('', 204);
      }
      return http.Response(jsonEncode(value), 200);
    }));
    addTearDown(api.close);
    final client = _RemoteRelayClient();
    addTearDown(client.dispose);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => AccountConnectionDialog(api: api, client: client),
            ),
            child: const Text('Open account'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open account'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-sign-in')));
    await tester.pumpAndSettle();
    expect(loginStarts, 1);
    expect(find.text('ABCDEF23'), findsOneWidget);
    expect(find.byKey(const Key('account-sign-in')), findsNothing);
    await tester.tap(find.byKey(const Key('relay-copy-device-code')));
    await tester.pump();
    expect(copiedCode, 'ABCDEF23');
    expect(find.byTooltip('Copied'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.text('ABCDEF23'), findsNothing);
    expect(find.text('Signed in'), findsOneWidget);
    expect(find.text('Loading computers…'), findsOneWidget);
    expect(find.text('user@example.test'), findsOneWidget);
    firstDirectory.complete();
    await tester.pumpAndSettle();
    expect(find.text('Lin'), findsOneWidget);
    expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Image &&
              widget.image is NetworkImage &&
              (widget.image as NetworkImage).url ==
                  'https://example.test/avatar.png',
        ),
        findsOneWidget);
    await tester.tap(find.descendant(
      of: find.widgetWithText(ListTile, 'Studio'),
      matching: find.text('Connect'),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(appSettingsController.settings.relay.serviceName, 'Studio');

    await tester.tap(find.text('Open account'));
    await tester.pumpAndSettle();
    expect(find.text('user@example.test'), findsOneWidget);
    await tester.tap(find.text('Switch computer'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.widgetWithText(ListTile, 'Office'),
      matching: find.text('Connect'),
    ));
    await tester.pumpAndSettle();
    expect(appSettingsController.settings.relay.serviceName, 'Office');

    await tester.tap(find.text('Open account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    final settings = appSettingsController.settings.relay;
    expect(logouts, 1);
    expect(settings.enabled, isFalse);
    expect(settings.signedIn, isFalse);
    expect(settings.accountEmail, isEmpty);
    expect(settings.accountName, isEmpty);
    expect(settings.accountAvatarUrl, isEmpty);
    expect(settings.serviceName, isEmpty);
    expect(find.byType(Dialog), findsNothing);
  });
  testWidgets(
      'reopening Relay reads pending access and observes approval without resubmitting',
      (tester) async {
    appSettingsController.pushEphemeralSettings(
        AppSettings.defaults().copyWith(relay: session()));
    addTearDown(appSettingsController.popEphemeralSettings);
    var reads = 0;
    final api = RelayApi(client: MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/v1/services');
      reads++;
      return http.Response(
          jsonEncode({
            'services': [
              {
                'id': 'service',
                'kind': 'omni-code',
                'name': 'Studio',
                'online': true,
                'access': reads == 1 ? 'pending' : 'allowed'
              }
            ]
          }),
          200);
    }));
    addTearDown(api.close);
    final client = _RemoteRelayClient();
    addTearDown(client.dispose);
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
            body: ListView(children: [
          RelaySettingsCard(
              api: api, client: client, onConnectionChanged: () {})
        ]))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Waiting for approval'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Connect'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    expect(reads, 2);
  });
  test('Relay state round-trips independently from direct Bridge credentials',
      () {
    final relay = session();
    final settings = AppSettings.defaults().copyWith(
        bridgeUrl: 'http://127.0.0.1:8787',
        bridgeToken: secret(),
        relay: relay);
    final restored = AppSettings.fromJson(settings.toJson());
    expect(restored.connectionUrl, 'https://relay.example/s/service');
    expect(restored.relay.token == relay.token, isTrue);
    expect(
        restored.copyWith(relay: relay.copyWith(enabled: false)).connectionUrl,
        'http://127.0.0.1:8787');
    expect(() => normalizeRelayOrigin('https://relay.example/path'),
        throwsFormatException);
    expect(() => normalizeRelayOrigin('http://remote.example'),
        throwsFormatException);
    expect(() => relay.copyWith(expiresAt: 0).headers,
        throwsA(isA<RelayException>()));
  });
  test(
      'pairing capabilities stay in the body and identity is reused on re-login',
      () async {
    final previous = session(), deviceCode = secret(), issued = secret();
    final requests = <http.Request>[];
    final api = RelayApi(client: MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/start')) {
        return http.Response(
            jsonEncode({
              'device_code': deviceCode,
              'user_code': 'ABCDEF23',
              'verification_uri': 'https://relay.example/',
              'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 300,
              'interval': 5
            }),
            200);
      }
      return http.Response(
          jsonEncode({
            'token': issued,
            'client_id': 'next-device',
            'expires_at': previous.expiresAt
          }),
          200);
    }));
    final flow =
        await api.beginLogin(previous.origin, 'phone', previous: previous);
    expect(flow.clientKey == previous.clientKey, isTrue);
    expect(flow.verificationUri.contains(deviceCode), isFalse);
    final value = await api.pollLogin(flow);
    expect(value!.token == issued, isTrue);
    expect(jsonDecode(requests.last.body)['device_code'] == deviceCode, isTrue);
    expect(
        requests.every((request) =>
            !request.url.toString().contains(deviceCode) &&
            !request.followRedirects),
        isTrue);
    api.close();
  });
  test(
      'Bridge routes JSON and SSE with the Relay token and drops stale direct caches',
      () async {
    final relay = session(), direct = secret();
    appSettingsController.pushEphemeralSettings(AppSettings.defaults().copyWith(
      bridgeUrl: 'http://10.0.0.8:8787',
      bridgeToken: direct,
    ));
    final requests = <http.Request>[];
    final client = BridgeClient(httpClient: MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/events')) {
        return http.Response('data: {"type":"fixture"}\n\n', 200,
            headers: {'content-type': 'text/event-stream'});
      }
      return http.Response('{"data":[]}', 200,
          headers: {'content-type': 'application/json'});
    }));
    await client.listProjects();
    appSettingsController.pushEphemeralSettings(
        appSettingsController.settings.copyWith(relay: relay));
    await client.listProjects();
    expect(requests.length, 2);
    expect(requests.last.url.path, '/s/service/projects');
    expect(requests.last.headers['authorization'] == 'Bearer ${relay.token}',
        isTrue);
    expect(requests.last.headers.containsKey('x-omni-code-client-id'), isFalse);
    expect(requests.last.followRedirects, isFalse);
    expect((await client.subscribeToAllDomainSessionEvents().first)['type'],
        'fixture');
    await expectLater(client.registerClient(), throwsA(isA<RelayException>()));
    appSettingsController.pushEphemeralSettings(appSettingsController.settings
        .copyWith(relay: relay.copyWith(enabled: false)));
    await client.listProjects();
    expect(requests.last.headers['authorization'] == 'Bearer $direct', isTrue);
    client.dispose();
  });
  test(
      'Relay services and WS tickets are scoped, and authorization is requested explicitly',
      () async {
    final relay = session();
    final requests = <http.Request>[];
    final api = RelayApi(client: MockClient((request) async {
      requests.add(request);
      if (request.url.path == '/v1/services') {
        return http.Response(
            jsonEncode({
              'services': [
                {
                  'id': 'service',
                  'name': 'Code',
                  'kind': 'omni-code',
                  'access': 'allowed',
                  'online': true
                },
                {
                  'id': 'core',
                  'name': 'Core',
                  'kind': 'omnistream',
                  'access': 'allowed',
                  'online': true
                }
              ]
            }),
            200);
      }
      if (request.url.path == '/v1/ws-tickets') {
        return http.Response(jsonEncode({'ticket': secret()}), 200);
      }
      return http.Response('{"access":"pending"}', 200);
    }));
    expect((await api.services(relay)).map((value) => value.id), ['service']);
    await api.requestAccess(relay, 'service');
    await api.websocketTicket(
        relay, Uri.parse('wss://relay.example/s/service/speech/ws'));
    expect(jsonDecode(requests.last.body)['path'], '/s/service/speech/ws');
    expect(
        requests.every((request) =>
            request.headers['authorization'] == 'Bearer ${relay.token}'),
        isTrue);
    await expectLater(
        api.websocketTicket(relay, Uri.parse('wss://other.example/ws')),
        throwsA(isA<RelayException>()));
    api.close();
  });
  test(
      'authenticated media cannot redirect or leak credentials to a second resource',
      () async {
    final uri = Uri.parse('https://relay.example/s/service/audio'),
        token = secret();
    final client =
        AuthenticatedResourceClient(uri, {'Authorization': 'Bearer $token'},
            client: MockClient((request) async {
      expect(request.followRedirects, isFalse);
      expect(request.headers['authorization'] == 'Bearer $token', isTrue);
      return http.Response('', 200);
    }));
    expect((await client.get(uri)).statusCode, 200);
    await expectLater(
        client.get(Uri.parse('https://other.example/audio')), throwsStateError);
    client.close();
  });
}

class _HostRelayClient extends BridgeClient {
  RelaySettings? enableSession;

  @override
  String get relayHostOrigin => 'http://127.0.0.1:8787';

  @override
  Future<Map<String, dynamic>> relayHostRequest(
    String path, {
    Map<String, dynamic>? body,
    RelaySettings? session,
  }) async {
    if (path == '/relay/enable/from-session') {
      expect(body, {'name': 'Omni Code Bridge'});
      enableSession = session;
    } else {
      expect(path, '/relay/status');
    }
    return {
      'name': 'Omni Code Bridge',
      'relay': 'https://relay.omnistreamai.com',
      'enabled': enableSession != null,
      if (enableSession != null) 'service_id': 'local',
    };
  }
}

class _RemoteRelayClient extends BridgeClient {
  @override
  String? get relayHostOrigin => null;

  @override
  Future<BridgeComputerInfo> inspectComputer() async => (
        connected: appSettingsController.settings.relay.enabled,
        name: null,
      );
}

class _MemoryRelaySettingsStore implements AppSettingsStore {
  String? _value;

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String value) async => _value = value;
}
