import 'package:http/http.dart' as http;
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../bridge_compatibility.dart';
import '../services/local_desktop_access.dart';
import '../settings/app_settings.dart';
import 'relay_settings.dart';

String bridgeConnectionScope() {
  final settings = appSettingsController.settings;
  return '${settings.connectionUrl}\n${settings.relay.enabled ? settings.relay.token : settings.bridgeToken}\n${settings.clientId}';
}

class RelayHttpClient extends http.BaseClient {
  RelayHttpClient(this.client);
  final http.Client client;
  final compatibility = ValueNotifier<BridgeCompatibility?>(null);
  String? _compatibilityScope;

  void updateCompatibility(String scope, BridgeCompatibility? value) {
    if (scope != bridgeConnectionScope()) return;
    _compatibilityScope = scope;
    compatibility.value = value;
  }

  void resetCompatibility() {
    _compatibilityScope = null;
    compatibility.value = null;
  }
  static final _scopes = Expando<String>();
  static void ensureCurrent(http.BaseResponse response) {
    final request = response.request;
    if (request != null &&
        _scopes[request] != null &&
        _scopes[request] != bridgeConnectionScope()) {
      throw const RelayException('connection_changed');
    }
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final scope = bridgeConnectionScope();
    if (request.headers['authorization']?.startsWith('Bearer local-v1.') == true) {
      if (request.url.host != '127.0.0.1' || request.url.scheme != 'http' ||
          request.url.origin != Uri.parse(appSettingsController.settings.connectionUrl).origin ||
          appSettingsController.settings.relay.enabled) {
        throw const RelayException('credential_target_denied');
      }
      request.followRedirects = false;
    }
    _scopes[request] = scope;
    final relay = appSettingsController.settings.relay;
    final target = Uri.tryParse(appSettingsController.settings.connectionUrl);
    final bridgePath = target?.path.replaceFirst(RegExp(r'/$'), '') ?? '';
    final sameBridge = target != null &&
        target.hasScheme &&
        target.hasAuthority &&
        request.url.origin == target.origin &&
        request.url.path.startsWith('$bridgePath/');
    if (sameBridge) {
      request.headers[bridgeClientProtocolHeader] = bridgeClientProtocol.toString();
      final status = compatibility.value;
      const readMethods = {'GET', 'HEAD', 'OPTIONS'};
      if (!readMethods.contains(request.method) &&
          _compatibilityScope == scope &&
          status?.isIncompatible == true) {
        throw BridgeProtocolException(status!);
      }
    }
    var own = false;
    if (relay.enabled) {
      final base = Uri.parse(relay.serviceUrl);
      own = request.url.origin == base.origin &&
          request.url.path.startsWith('${base.path}/');
      if (own) {
        request.followRedirects = false;
      } else if (request.headers['authorization'] == 'Bearer ${relay.token}') {
        throw const RelayException('credential_target_denied');
      }
    }
    var response = await client.send(request);
    // A read can reach the new process with a local key read before restart.
    // Retry once only when this desktop's key has actually rotated.
    final authorization = request.headers['authorization'];
    if (sameBridge &&
        !relay.enabled &&
        request is http.Request &&
        request.method == 'GET' &&
        request.bodyBytes.isEmpty &&
        (response.statusCode == 401 || response.statusCode == 403) &&
        scope == bridgeConnectionScope() &&
        (authorization?.startsWith('Bearer local-v1.') == true ||
            authorization == null &&
                appSettingsController.settings.bridgeToken == localDesktopMarker)) {
      final key = localDesktopKey(request.url.origin);
      if (key != null && 'Bearer $key' != authorization) {
        await response.stream.listen(null).cancel();
        if (scope != bridgeConnectionScope()) {
          throw const RelayException('connection_changed');
        }
        final retry = http.Request('GET', request.url)
          ..followRedirects = false
          ..headers.addAll(request.headers)
          ..headers['authorization'] = 'Bearer $key';
        response = await client.send(retry);
      }
    }
    if (scope != bridgeConnectionScope()) {
      await response.stream.listen(null).cancel();
      throw const RelayException('connection_changed');
    }
    if (sameBridge && response.statusCode == 426) {
      final bytes = await response.stream.toBytes();
      if (scope != bridgeConnectionScope()) {
        throw const RelayException('connection_changed');
      }
      Object? data;
      try {
        data = jsonDecode(utf8.decode(bytes));
      } on FormatException {
        // An unrelated proxy can also return 426.
      }
      if (data is Map<String, dynamic> &&
          data['error'] == 'incompatible_client_protocol') {
        final status = BridgeCompatibility.fromJson(data);
        updateCompatibility(scope, status);
        throw BridgeProtocolException(status);
      }
      return _guard(response, Stream.value(bytes), scope, request);
    }
    if (own && [401, 403, 429].contains(response.statusCode)) {
      final bytes = await response.stream.toBytes();
      if (scope != bridgeConnectionScope()) {
        throw const RelayException('connection_changed');
      }
      dynamic value;
      try {
        value = jsonDecode(utf8.decode(bytes));
      } catch (_) {}
      if (value is Map &&
          value.length == 1 &&
          const [
            'login_required',
            'service_access_denied',
            'daily_budget_exhausted',
            'rate_limited'
          ].contains(value['error'])) {
        if (value['error'] == 'login_required') {
          if (response.statusCode == 401 &&
              response.headers['x-relay-session'] == 'invalid' &&
              request.headers['authorization'] == 'Bearer ${relay.token}') {
            await appSettingsController.forgetRelaySession(relay);
          } else if (relay.renewsOnUse) {
            return _guard(response, Stream.value(bytes), scope, request);
          }
        }
        throw RelayException(value['error'] as String);
      }
      return _guard(response, Stream.value(bytes), scope, request);
    }
    return _guard(response, response.stream, scope, request);
  }

  http.StreamedResponse _guard(http.StreamedResponse response,
      Stream<List<int>> body, String scope, http.BaseRequest request) {
    StreamSubscription<List<int>>? subscription;
    late StreamController<List<int>> controller;
    late void Function() changed;
    var finished = false;
    void cleanup() {
      appSettingsController.removeListener(changed);
    }

    void finish([Object? error]) {
      if (finished) return;
      finished = true;
      cleanup();
      if (error != null) {
        controller.addError(error);
        unawaited(subscription?.cancel());
      }
      unawaited(controller.close());
    }

    changed = () {
      if (scope != bridgeConnectionScope()) {
        finish(const RelayException('connection_changed'));
      }
    };
    controller = StreamController<List<int>>(
        onListen: () {
          if (scope != bridgeConnectionScope()) {
            finish(const RelayException('connection_changed'));
            unawaited(body.listen(null).cancel());
            return;
          }
          appSettingsController.addListener(changed);
          subscription = body.listen((bytes) {
            if (finished) return;
            if (scope == bridgeConnectionScope()) {
              controller.add(bytes);
            } else {
              changed();
            }
          }, onError: (Object error) => finish(error), onDone: finish);
        },
        onPause: () => subscription?.pause(),
        onResume: () => subscription?.resume(),
        onCancel: () {
          if (finished) {
            cleanup();
            return null;
          }
          finished = true;
          cleanup();
          return subscription?.cancel();
        });
    return http.StreamedResponse(controller.stream, response.statusCode,
        contentLength: response.contentLength,
        request: request,
        headers: response.headers,
        isRedirect: response.isRedirect,
        persistentConnection: response.persistentConnection,
        reasonPhrase: response.reasonPhrase);
  }

  @override
  void close() {
    compatibility.dispose();
    client.close();
  }
}
