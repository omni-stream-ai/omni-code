import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import 'bridge_speech_models.dart';
import 'agent_plugin_models.dart';
import 'agent_runtime_plugin_models.dart';
import 'bridge_compatibility.dart';
import 'acceptance_models.dart';
import 'project_runtime_models.dart';
import 'models.dart';
import 'omni_plugin_models.dart';
import 'scheduled_tasks.dart';
import 'session_status.dart';
import 'usage_models.dart';
import 'settings/app_settings.dart';
import 'relay/relay_settings.dart';
import 'relay/relay_http_client.dart';
import 'relay/resource_gateway.dart';
import 'services/agent_file_updates.dart';
import 'services/ag_ui_session_events.dart';
import 'services/request_device_model.dart';
import 'services/local_desktop_access.dart';
import 'services/sentry_service.dart';
import 'services/session_outbox/outbox_store.dart';
import 'services/session_outbox/session_outbox.dart';

const _agentCatalogTimeout = Duration(seconds: 8);

Map<String, dynamic> _decodeJsonObject(String source) =>
    jsonDecode(source) as Map<String, dynamic>;

class SessionInputRejected implements Exception {
  const SessionInputRejected(this.message);
  final String message;
  @override
  String toString() => message;
}

typedef BridgeApprovalPolicy = ({
  bool enabled,
  String baseUrl,
  String model,
  String maxRisk,
  String prompt,
});

typedef BridgeComputerInfo = ({bool connected, String? name});

typedef BridgeAgentRuntimePolicy = ({
  String lifecycle,
  int idleTimeoutSeconds,
  int shutdownGraceSeconds,
  int maxProcessesPerPlugin,
});

class WorkspaceAgentUnavailableException implements Exception {
  const WorkspaceAgentUnavailableException();
  @override
  String toString() => 'Bridge is temporarily unavailable. Please try again.';
}

class WorkspaceAgentIncompatibleException implements Exception {
  const WorkspaceAgentIncompatibleException();
  @override
  String toString() =>
      'This Bridge does not support the workspace agent. Update Bridge to a compatible release.';
}

class MessageListPage {
  const MessageListPage({
    required this.messages,
    required this.hasMore,
    this.nextCursor,
  });

  factory MessageListPage.fromJson(Map<String, dynamic> json) {
    final data = json['data'];
    if (data is List<dynamic>) {
      return MessageListPage(
        messages: data
            .map((item) => ChatMessage.fromJson(item as Map<String, dynamic>))
            .toList(),
        hasMore: false,
      );
    }
    if (data is! Map<String, dynamic>) {
      throw Exception('Invalid message list response: $json');
    }

    final items = data['messages'];
    if (items is! List<dynamic>) {
      throw Exception('Invalid message list response: $json');
    }
    return MessageListPage(
      messages: items
          .map((item) => ChatMessage.fromJson(item as Map<String, dynamic>))
          .toList(),
      hasMore: data['has_more'] == true,
      nextCursor: data['next_cursor'] as String?,
    );
  }

  final List<ChatMessage> messages;
  final bool hasMore;
  final String? nextCursor;
}

typedef AdbPhone = ({String id, String address, String model});

class BridgeClient {
  final _hiddenSessionIds = <String>{};
  static String newClientSessionId() => const Uuid().v4();
  static bool isFirstWorkSessionId(String id) => id.startsWith('first-work-');
  static const int _maxCachedMessageSessions = 8;
  static const int _maxCachedMessagesPerSession = 200;
  static const int _maxCachedAgentCommandCatalogs = 48;
  static final RegExp _internalAcceptanceSessionId = RegExp(
    r'^acceptance-[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-5][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
  );
  static bool _isInternalAcceptanceSession(SessionSummary session) =>
      _internalAcceptanceSessionId.hasMatch(session.id);

  List<SessionSummary> _visibleSessions(
    Iterable<SessionSummary> sessions,
  ) =>
      sessions
          .where((session) =>
              !_isInternalAcceptanceSession(session) &&
              !_hiddenSessionIds.contains(session.id))
          .toList();

  Map<String, dynamic> _readSessionDirectory(String body) {
    final payload = jsonDecode(body) as Map<String, dynamic>;
    if (payload['hidden_session_ids'] case final List<dynamic> hidden) {
      _hiddenSessionIds
        ..clear()
        ..addAll(hidden.whereType<String>());
      _purgeInternalAcceptanceSessions();
    }
    return payload;
  }

  void _purgeInternalAcceptanceSessions() {
    var changed = false;
    final sessions = _sessionsCache?.value;
    if (sessions != null) {
      final visible = _visibleSessions(sessions);
      if (visible.length != sessions.length) {
        _sessionsCache = _CacheEntry(visible);
        changed = true;
      }
    }
    for (final entry in _projectSessionsCache.entries.toList()) {
      final current = entry.value.value;
      final visible = _visibleSessions(current);
      if (visible.length != current.length) {
        _projectSessionsCache[entry.key] = _CacheEntry(visible);
        changed = true;
      }
    }
    if (changed) {
      sessionCacheRevision.value++;
    }
  }

  BridgeClient({
    http.Client? httpClient,
    OutboxStore? outboxStore,
  }) : _httpClient = RelayHttpClient(httpClient ?? http.Client()) {
    sessionOutbox = outboxStore == null
        ? null
        : SessionOutbox(
            store: outboxStore, transport: _BridgeOutboxTransport(this));
    _settingsChanged();
    appSettingsController.addListener(_settingsChanged);
  }

  late final SessionOutbox? sessionOutbox;
  String? _connectionScope;
  String? _outboxScope;
  int _connectionRevision = 0;
  int get connectionRevision => _connectionRevision;
  final _agentFileUpdates = StreamController<AgentFileUpdate>.broadcast();
  Stream<AgentFileUpdate> get agentFileUpdates => _agentFileUpdates.stream;

  void reportAgentFileUpdate(Map<String, dynamic> event) {
    if (_agentFileUpdates.isClosed || !_agentFileUpdates.hasListener) return;
    final update = AgentFileUpdate.fromDomainEvent(event);
    if (update != null) _agentFileUpdates.add(update);
  }

  String _workspaceConversationId = const Uuid().v4();
  String get workspaceConversationId => _workspaceConversationId;
  final workspaceConversationRevision = ValueNotifier<int>(0);

  void startWorkspaceConversation() {
    openWorkspaceConversation(const Uuid().v4());
  }

  void openWorkspaceConversation(String id) {
    if (_workspaceConversationId == id) return;
    _workspaceConversationId = id;
    workspaceConversationRevision.value++;
  }

  final LinkedHashMap<String, Future<RelayResourceGateway>> _resourceGateways =
      LinkedHashMap();
  void _closeResourceGateways() {
    for (final value in _resourceGateways.values) {
      unawaited(
          value.then((gateway) => gateway.close()).catchError((Object _) {}));
    }
    _resourceGateways.clear();
  }

  Future<Uri> _relayResource(String path, String prefix) async {
    final gateway = _resourceGateways.putIfAbsent(
        prefix,
        () => RelayResourceGateway.open(
            appSettingsController.settings.relay, prefix));
    if (_resourceGateways.length > 8) {
      final old = _resourceGateways.remove(_resourceGateways.keys.first);
      if (old != null) {
        unawaited(old.then((value) => value.close()).catchError((Object _) {}));
      }
    }
    try {
      return (await gateway).urlFor(path);
    } catch (_) {
      _resourceGateways.remove(prefix);
      rethrow;
    }
  }

  void _settingsChanged() {
    final settings = appSettingsController.settings;
    final relay = settings.relay;
    final credential = relay.enabled ? relay.token : settings.bridgeToken;
    final scope = jsonEncode([
      settings.connectionUrl,
      settings.clientId,
      credential,
      if (relay.enabled) ...[relay.clientId, relay.clientKey, relay.expiresAt],
    ]);
    if (_connectionScope == scope) return;
    _connectionScope = scope;
    final outboxIdentity = jsonEncode([
      settings.connectionUrl,
      settings.clientId,
      if (relay.enabled &&
          relay.clientId.isNotEmpty &&
          relay.clientKey.isNotEmpty)
        [relay.clientId, relay.clientKey]
      else
        credential,
    ]);
    _outboxScope = sha256.convert(utf8.encode(outboxIdentity)).toString();
    _connectionRevision++;
    if (sessionOutbox case final outbox?) {
      unawaited(outbox.bind(_outboxScope!, connectionChanged: true));
    }
    _httpClient.resetCompatibility();
    _hiddenSessionIds.clear();
    _adbPromptSessions.clear();
    setMobileAdbAddress(null);
    _agentsCache = null;
    _agentCommandsCache.clear();
    _agentCommandsRequests.clear();
    startWorkspaceConversation();
    _closeResourceGateways();
    _projectsCache = null;
    _hasProjectDirectory = false;
    _hasSessionDirectory = false;
    _navigationLoad = null;
    _visitedProjectIds.clear();
    _sessionsCache = null;
    _providerModelsCache.clear();
    _projectSessionsCache.clear();
    _sessionMessagesCache.clear();
    _agentDescriptors.clear();
    _recentSessionActivityAt.clear();
    sessionCacheRevision.value++;
  }

  void dispose() {
    sessionOutbox?.dispose();
    _closeResourceGateways();
    unawaited(_agentFileUpdates.close());
    appSettingsController.removeListener(_settingsChanged);
    _httpClient.close();
    _agentCommandsRequests.clear();
    sessionCacheRevision.dispose();
    omniPluginsRevision.dispose();
    agentResourcesRevision.dispose();
    workspaceConversationRevision.dispose();
    mobileAdbAddress.dispose();
  }

  Map<String, String> get transportHeaders => _defaultHeaders;
  bool get hasWorkspaceConnection => _hasProjectDirectory;

  Future<BridgeComputerInfo> inspectComputer() async {
    final revision = connectionRevision;
    try {
      final headers = _defaultHeaders;
      if (!headers.containsKey('Authorization')) {
        return (connected: hasWorkspaceConnection, name: null);
      }
      final origin = baseUrl.replaceFirst(RegExp(r'/$'), '');
      final request = http.Request('GET', Uri.parse('$origin/v2/connection'))
        ..followRedirects = false
        ..headers.addAll(headers);
      final response = await _httpClient
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 5));
      if (revision != connectionRevision) {
        return (connected: false, name: null);
      }
      if (response.statusCode == 404 || response.statusCode == 405) {
        return (connected: hasWorkspaceConnection, name: null);
      }
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map && data.containsKey('computer_name')) {
          return (connected: true, name: data['computer_name'] as String?);
        }
        return (connected: hasWorkspaceConnection, name: null);
      }
    } catch (_) {
      // The connection entry can still open when its current computer is unavailable.
    }
    return (connected: false, name: null);
  }

  String? get relayHostOrigin {
    final configured = appSettingsController.settings.bridgeUrl.trim();
    final origin = isLocalDesktopOrigin(configured)
        ? Uri.parse(configured).origin
        : 'http://127.0.0.1:8787';
    return localDesktopKey(origin) == null ? null : origin;
  }

  Future<Map<String, dynamic>> relayHostRequest(String path,
      {Map<String, dynamic>? body, RelaySettings? session}) async {
    const enablePath = '/relay/enable/from-session';
    if (!const {'/relay/status', enablePath, '/relay/disable'}.contains(path) ||
        (path == enablePath) != (session != null)) {
      throw const RelayException('host_management_denied');
    }
    final origin = relayHostOrigin;
    final desktopKey = origin == null ? null : localDesktopKey(origin);
    if (origin == null || desktopKey == null) {
      throw const RelayException('host_management_denied');
    }
    final uri = Uri.parse(origin);
    final home =
        Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
    final directory =
        Platform.environment['OMNI_CODE_HOME'] ?? '$home/.omni-code';
    final key =
        await File('$directory/relay-owner-${uri.port}.key').readAsString();
    if (!RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(key) ||
        relayHostOrigin != origin) {
      throw const RelayException('host_management_denied');
    }
    if (session != null &&
        !identical(appSettingsController.settings.relay, session)) {
      throw const RelayException('connection_changed');
    }
    session?.headers;
    final request = http.Request(
        path == '/relay/status' ? 'GET' : 'POST', uri.replace(path: path))
      ..followRedirects = false
      ..headers.addAll({
        'Authorization': 'Bearer $desktopKey',
        'x-omni-code-client-id': appSettingsController.settings.clientId,
        'x-omni-relay-owner': key,
        bridgeClientProtocolHeader: bridgeClientProtocol.toString(),
      });
    if (path != '/relay/status') {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode({
        ...?body,
        if (session != null) ...{
          'relay': normalizeRelayOrigin(session.origin),
          'token': session.token,
        },
      });
    }
    // Host controls stay on the local Bridge while browsing a remote service.
    final response =
        await http.Response.fromStream(await _httpClient.client.send(request))
            .timeout(const Duration(seconds: 35));
    if (relayHostOrigin != origin) {
      throw const RelayException('connection_changed');
    }
    _assertJsonResponse(response);
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  final RelayHttpClient _httpClient;
  ValueListenable<BridgeCompatibility?> get compatibility =>
      _httpClient.compatibility;
  final ValueNotifier<int> sessionCacheRevision = ValueNotifier<int>(0);
  final ValueNotifier<int> omniPluginsRevision = ValueNotifier<int>(0);
  final ValueNotifier<int> agentResourcesRevision = ValueNotifier<int>(0);
  _CacheEntry<List<ProjectSummary>>? _projectsCache;
  _CacheEntry<List<SessionSummary>>? _sessionsCacheValue;
  final Map<String, DateTime> _recentSessionActivityAt = {};

  _CacheEntry<List<SessionSummary>>? get _sessionsCache => _sessionsCacheValue;

  set _sessionsCache(_CacheEntry<List<SessionSummary>>? cache) {
    final sessions = cache?.value ?? const <SessionSummary>[];
    final ids = sessions.map((session) => session.id).toSet();
    _recentSessionActivityAt.removeWhere((id, _) => !ids.contains(id));
    for (final session in sessions) {
      final busy = session.status == SessionStatus.running ||
          session.status == SessionStatus.waiting ||
          session.status == SessionStatus.awaitingApproval;
      if (!busy || !_recentSessionActivityAt.containsKey(session.id)) {
        _recentSessionActivityAt[session.id] = session.updatedAt;
      }
    }
    _sessionsCacheValue = cache;
  }

  _CacheEntry<List<AgentSummary>>? _agentsCache;
  final _agentCommandsCache =
      LinkedHashMap<(Uri, String?), List<AgentCommand>>();
  final _agentCommandsRequests =
      <(Uri, String?), ((int, int), Future<List<AgentCommand>>)>{};
  final _providerModelsCache =
      <(String, String, ApiFormat, String), _CacheEntry<List<String>>>{};
  final Map<String, _CacheEntry<List<SessionSummary>>> _projectSessionsCache =
      {};
  final LinkedHashMap<String, List<ChatMessage>> _sessionMessagesCache =
      LinkedHashMap<String, List<ChatMessage>>();
  Map<String, AgentDescriptor> _agentDescriptors = {};

  void _assertJsonResponse(http.Response response) {
    RelayHttpClient.ensureCurrent(response);
    final contentType = response.headers['content-type'] ?? '';
    if (!contentType.contains('application/json') &&
        response.statusCode >= 400) {
      throw Exception(_extractErrorMessage(response));
    }
    if (response.statusCode >= 400) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  /// Extracts the error message from a JSON error response body.
  /// Falls back to the raw body if parsing fails.
  static String _extractErrorMessage(http.Response response) {
    return _extractErrorMessageFromBody(response.body);
  }

  /// Extracts the error message from a raw JSON body string.
  static String _extractErrorMessageFromBody(String rawBody) {
    try {
      final body = jsonDecode(rawBody) as Map<String, dynamic>;
      final error = body['error'];
      if (error is String) return error;
      if (error is Map<String, dynamic>) {
        return (error['message'] as String?) ?? rawBody;
      }
      return (body['message'] as String?) ?? rawBody;
    } catch (_) {
      return rawBody;
    }
  }

  @visibleForTesting
  static List<ProjectSummary> sortProjectsForDisplay(
    Iterable<ProjectSummary> projects,
  ) {
    final sorted = projects.toList()
      ..sort((left, right) => right.updatedAt.compareTo(left.updatedAt));
    return sorted;
  }

  @visibleForTesting
  static List<SessionSummary> sortSessionsForDisplay(
    Iterable<SessionSummary> sessions,
  ) {
    final sorted = sessions.toList()
      ..sort((left, right) => right.updatedAt.compareTo(left.updatedAt));
    return sorted;
  }

  String get baseUrl {
    if (appSettingsController.settings.relay.enabled) {
      return appSettingsController.settings.relay.serviceUrl;
    }
    final configured = appSettingsController.settings.bridgeUrl.trim();
    if (configured.isNotEmpty) {
      return configured;
    }
    if (kIsWeb) {
      return 'http://127.0.0.1:8787';
    }
    return defaultTargetPlatform == TargetPlatform.android
        ? 'http://127.0.0.1:8787'
        : 'http://127.0.0.1:8787';
  }

  final mobileAdbAddress = ValueNotifier<String?>(null);
  final _adbPromptSessions = <String, AdbPhone>{};

  void setMobileAdbAddress(String? address) {
    if (mobileAdbAddress.value == address) return;
    _adbPromptSessions.removeWhere((_, phone) => phone.id == 'local');
    mobileAdbAddress.value = address;
  }

  void toggleAdbPrompt(String sessionId, bool enabled) {
    final address = mobileAdbAddress.value;
    selectAdbPhone(
        sessionId,
        enabled && address != null
            ? (id: 'local', address: address, model: '')
            : null);
  }

  AdbPhone? selectedAdbPhone(String sessionId) => _adbPromptSessions[sessionId];

  void selectAdbPhone(String sessionId, AdbPhone? phone) {
    if (phone == null) {
      _adbPromptSessions.remove(sessionId);
    } else {
      _adbPromptSessions[sessionId] = phone;
    }
  }

  Future<List<AdbPhone>> listAdbPhones() async {
    final revision = connectionRevision;
    final response = await _httpClient
        .get(Uri.parse('$baseUrl/v2/mobile-adb/devices'),
            headers: _defaultHeaders)
        .timeout(const Duration(seconds: 8));
    final phones = <AdbPhone>[];
    if (response.statusCode != 404) {
      _assertJsonResponse(response);
      for (final row in jsonDecode(response.body) as List) {
        final address = row['address'] as String;
        if (!RegExp(r'^127\.0\.0\.1:[0-9]{1,5}$').hasMatch(address)) continue;
        phones.add((
          id: row['id'] as String,
          address: address,
          model: row['model'] as String
        ));
      }
    }
    if (revision != connectionRevision)
      throw StateError('Bridge connection changed');
    final local = mobileAdbAddress.value;
    if (local != null) {
      final model =
          phones.where((p) => p.address == local).firstOrNull?.model ?? '';
      phones.removeWhere((p) => p.address == local);
      phones.insert(0, (id: 'local', address: local, model: model));
    }
    _adbPromptSessions.removeWhere((_, selected) =>
        !phones.contains(selected) &&
        !phones
            .any((p) => p.id == selected.id && p.address == selected.address));
    return phones;
  }

  Future<String?> liveAdbPrompt(String sessionId) async {
    final phone = selectedAdbPhone(sessionId);
    if (phone == null) return null;
    if (phone.id != 'local') {
      await listAdbPhones();
      if (selectedAdbPhone(sessionId) != phone) {
        throw StateError('ADB device disconnected or selection changed');
      }
    }
    return adbPrompt(sessionId);
  }

  String? adbPrompt(String sessionId) {
    final phone = selectedAdbPhone(sessionId);
    if (phone == null) return null;
    return 'The user selected an Android phone connected to this Bridge. '
        'For ADB operations on this phone, select the transport with adb -s ${phone.address}.';
  }

  Uri? get mobileAdbHttpOrigin {
    final endpoint = Uri.parse(baseUrl);
    if (endpoint.scheme == 'http' &&
        !['127.0.0.1', 'localhost', '::1'].contains(endpoint.host)) {
      return Uri.parse(endpoint.origin);
    }
    return null;
  }

  Future<WebSocket> openMobileAdb({Uri? approvedHttpOrigin}) {
    final endpoint = Uri.parse('$baseUrl/v2/mobile-adb');
    if (!['https', 'http'].contains(endpoint.scheme) ||
        (mobileAdbHttpOrigin != null &&
            mobileAdbHttpOrigin != approvedHttpOrigin)) {
      throw StateError('Unapproved Bridge address');
    }
    return WebSocket.connect(
      endpoint
          .replace(scheme: endpoint.scheme == 'https' ? 'wss' : 'ws')
          .toString(),
      headers: _defaultHeaders,
      compression: CompressionOptions.compressionOff,
    );
  }

  Map<String, String> get _defaultHeaders {
    final settings = appSettingsController.settings;
    if (settings.relay.enabled) {
      return {
        ...settings.relay.headers,
        'Accept-Language': _preferredLanguage(settings.appLanguage)
      };
    }
    final headers = <String, String>{
      'X-Omni-Code-Client-Id': settings.clientId,
      'Accept-Language': _preferredLanguage(settings.appLanguage),
    };
    final local = localDesktopKey(baseUrl);
    final token = local ??
        (settings.bridgeToken == localDesktopMarker
            ? ''
            : settings.bridgeToken.trim());
    if (token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  Future<dynamic> _acceptanceRequest(String path,
      {Map<String, dynamic>? body}) async {
    final uri = Uri.parse('$baseUrl$path');
    final response = await (body == null
            ? _httpClient.get(uri, headers: _defaultHeaders)
            : _httpClient.post(uri,
                headers: {
                  ..._defaultHeaders,
                  'Content-Type': 'application/json'
                },
                body: jsonEncode(body)))
        .timeout(const Duration(minutes: 10));
    _assertJsonResponse(response);
    return (jsonDecode(response.body) as Map<String, dynamic>)['data'];
  }

  Future<AcceptanceInstallation> getAcceptanceInstallation() async {
    final data =
        await _acceptanceRequest('/v2/runtime-plugins/x11box-acceptance');
    return AcceptanceInstallation.fromJson(
        data['installation'] as Map<String, dynamic>);
  }

  Future<AcceptanceInstallation> installAcceptancePlugin() async =>
      AcceptanceInstallation.fromJson(await _acceptanceRequest(
          '/v2/runtime-plugins/x11box-acceptance',
          body: {}) as Map<String, dynamic>);

  Future<void> uninstallAcceptancePlugin() async {
    final response = await _httpClient
        .delete(Uri.parse('$baseUrl/v2/runtime-plugins/x11box-acceptance'),
            headers: _defaultHeaders)
        .timeout(const Duration(minutes: 5));
    if (response.statusCode != 204) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<Uri> acceptanceEvidenceUrl(String id, String name,
      {bool download = false}) async {
    if (appSettingsController.settings.relay.enabled) {
      final path =
          '/v2/acceptance/${Uri.encodeComponent(id)}/evidence/${Uri.encodeComponent(name)}';
      return _relayResource('$path?download=$download', path);
    }
    final data = await _acceptanceRequest(
        '/v2/acceptance/${Uri.encodeComponent(id)}/evidence-ticket/${Uri.encodeComponent(name)}',
        body: {});
    final path = data['url'] as String;
    if (!path.startsWith('/v2/acceptance/') || path.startsWith('//')) {
      throw const FormatException('Invalid evidence URL');
    }
    final uri = Uri.parse('$baseUrl$path');
    return uri.replace(queryParameters: {
      ...uri.queryParameters,
      if (download) 'download': 'true'
    });
  }

  Future<List<AcceptanceRun>> listAcceptanceRuns() async =>
      (await _acceptanceRequest('/v2/acceptance') as List<dynamic>)
          .map((item) => AcceptanceRun.fromJson(item as Map<String, dynamic>))
          .toList();

  Future<AcceptanceEnvironmentSettings> getAcceptanceEnvironment(
          String projectId,
          {bool generalPurpose = false}) async =>
      AcceptanceEnvironmentSettings.fromJson(await _acceptanceRequest(
              '/v2/projects/${Uri.encodeComponent(projectId)}/${generalPurpose ? 'environment' : 'acceptance-environment'}')
          as Map<String, dynamic>);

  Future<ProjectRuntimeOverview> getProjectRuntime(String projectId) async =>
      ProjectRuntimeOverview.fromJson(await _acceptanceRequest(
              '/v2/projects/${Uri.encodeComponent(projectId)}/runtime')
          as Map<String, dynamic>);

  Future<List<ProjectRuntimeStatusGroup>?> listProjectRuntimeStatus({
    String? projectId,
  }) async {
    final revision = _connectionRevision;
    final uri = Uri.parse('$baseUrl/v2/project-runtimes').replace(
      queryParameters: projectId == null ? null : {'project_id': projectId},
    );
    final response = await _httpClient
        .get(uri, headers: _defaultHeaders)
        .timeout(const Duration(seconds: 20));
    if (revision != _connectionRevision) {
      throw StateError('Connection changed while loading project runtimes');
    }
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    if (response.statusCode == 404 || response.statusCode == 405) return null;
    _assertJsonResponse(response);
    final data = _decodeJsonObject(response.body)['data'] as List;
    return data
        .map((item) =>
            ProjectRuntimeStatusGroup.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<void> saveProjectRuntimeTarget(
      String projectId, AcceptanceBuildTarget target, String name,
      {bool create = false}) async {
    await _acceptanceRequest(
        '/v2/projects/${Uri.encodeComponent(projectId)}/runtime/targets',
        body: {'target': target.toJson(), 'name': name, 'create': create});
  }

  Future<void> renameProjectRuntimeTarget(
      String projectId, String directory, String name) async {
    await _acceptanceRequest(
        '/v2/projects/${Uri.encodeComponent(projectId)}/runtime/targets/rename',
        body: {'directory': directory, 'name': name});
  }

  Future<void> deleteProjectRuntimeTarget(
      String projectId, String directory) async {
    await _acceptanceRequest(
        '/v2/projects/${Uri.encodeComponent(projectId)}/runtime/targets/delete',
        body: {'directory': directory});
  }

  Future<void> saveProjectRuntimeLocation(
      String projectId, String directory, String location) async {
    await _acceptanceRequest(
        '/v2/projects/${Uri.encodeComponent(projectId)}/runtime',
        body: {'directory': directory, 'location': location});
  }

  Future<void> startProjectRuntime(String projectId, String directory) async {
    await _acceptanceRequest(
        '/v2/projects/${Uri.encodeComponent(projectId)}/runtime/start',
        body: {'directory': directory});
  }

  Future<void> stopProjectRuntime(String projectId, String directory) async {
    await _acceptanceRequest(
        '/v2/projects/${Uri.encodeComponent(projectId)}/runtime/stop',
        body: {'directory': directory});
  }

  Future<String> getProjectRuntimeLogs(
          String projectId, String directory) async =>
      (await _acceptanceRequest(
              '/v2/projects/${Uri.encodeComponent(projectId)}/runtime/logs',
              body: {'directory': directory}) as Map<String, dynamic>)['log']
          as String;

  Future<AcceptanceBuildDetection> detectAcceptanceBuild(String projectId,
          {bool agent = false,
          bool generalPurpose = false,
          bool allTargets = false,
          bool runtimeReview = false,
          String? targetDirectory,
          String? sessionId,
          String requirements = '',
          List<AcceptanceBuildTarget> currentTargets = const [],
          AcceptanceBuildConfiguration current =
              const AcceptanceBuildConfiguration()}) async =>
      AcceptanceBuildDetection.fromJson(await _acceptanceRequest(
          '/v2/projects/${Uri.encodeComponent(projectId)}/${generalPurpose ? 'environment' : 'acceptance-environment'}/detect',
          body: {
            'agent': agent,
            if (allTargets) 'all_targets': true,
            if (runtimeReview) 'runtime_review': true,
            'current': current.toJson(),
            if (targetDirectory != null) 'target_directory': targetDirectory,
            if (sessionId != null) 'session_id': sessionId,
            if (requirements.isNotEmpty) 'requirements': requirements,
            if (currentTargets.isNotEmpty)
              'current_targets':
                  currentTargets.map((target) => target.toJson()).toList(),
          }) as Map<String, dynamic>);

  Future<AcceptanceEnvironmentSettings> saveAcceptanceEnvironment(
          String projectId, AcceptanceEnvironmentConfig config,
          {bool rebuild = false,
          bool generalPurpose = false,
          List<AcceptanceBuildTarget>? expectedRuntimeTargets}) async =>
      AcceptanceEnvironmentSettings.fromJson(await _acceptanceRequest(
          '/v2/projects/${Uri.encodeComponent(projectId)}/${generalPurpose ? 'environment' : 'acceptance-environment'}',
          body: {
            ...config.toJson(),
            'rebuild': rebuild,
            if (expectedRuntimeTargets != null)
              'expected_runtime_targets': expectedRuntimeTargets
                  .map((target) => target.toJson())
                  .toList(),
          }) as Map<String, dynamic>);

  Future<AcceptanceRun> saveAcceptanceEvidence(String id) async =>
      AcceptanceRun.fromJson(await _acceptanceRequest(
          '/v2/acceptance/${Uri.encodeComponent(id)}/evidence',
          body: {}) as Map<String, dynamic>);

  ({Uri uri, Map<String, String> headers}) acceptanceVideoSource(
          String id, String name) =>
      (
        uri: Uri.parse(
            '$baseUrl/v2/acceptance/${Uri.encodeComponent(id)}/artifacts/${Uri.encodeComponent(name)}'),
        headers: Map<String, String>.unmodifiable(_defaultHeaders)
      );

  Future<Stream<List<int>>> acceptanceVideoStream(
      String id, String name) async {
    final source = acceptanceVideoSource(id, name);
    final request = http.Request('GET', source.uri)
      ..headers.addAll(source.headers);
    final response =
        await _httpClient.send(request).timeout(const Duration(seconds: 45));
    if (response.statusCode != 200) {
      await response.stream.drain<void>();
      throw Exception('Could not load recording (${response.statusCode})');
    }
    return response.stream.timeout(const Duration(seconds: 45));
  }

  Future<AcceptanceRun> createAcceptanceRun(
          {required String id,
          required String projectId,
          required String command,
          String size = 'pc',
          String? sessionId,
          bool automatic = true,
          String? requirements}) async =>
      AcceptanceRun.fromJson(await _acceptanceRequest('/v2/acceptance', body: {
        'id': id,
        'project_id': projectId,
        'command': command,
        'size': size,
        'automatic': automatic,
        if (requirements != null) 'requirements': requirements,
        if (sessionId != null) 'session_id': sessionId,
      }) as Map<String, dynamic>);

  Future<AcceptanceRun> getAcceptanceRun(
          String id) async =>
      AcceptanceRun.fromJson(
          await _acceptanceRequest('/v2/acceptance/${Uri.encodeComponent(id)}')
              as Map<String, dynamic>);

  Future<AcceptanceRun> setAcceptanceControl(String id,
          {required bool acquire}) async =>
      AcceptanceRun.fromJson(await _acceptanceRequest(
          '/v2/acceptance/${Uri.encodeComponent(id)}/control',
          body: {'acquire': acquire}) as Map<String, dynamic>);

  Future<Uri> acceptanceDesktopUrl(String id) async {
    if (appSettingsController.settings.relay.enabled) {
      final prefix = '/v2/acceptance/${Uri.encodeComponent(id)}/desktop/';
      return _relayResource('${prefix}viewer.html', prefix);
    }
    final data = await _acceptanceRequest(
        '/v2/acceptance/${Uri.encodeComponent(id)}/desktop-ticket',
        body: {});
    final path = data['url'] as String;
    if (!path.startsWith('/v2/acceptance/') || path.startsWith('//')) {
      throw const FormatException('Invalid desktop URL');
    }
    return Uri.parse('$baseUrl$path');
  }

  Future<AcceptanceRun> editAcceptanceTestPlan(
      String id, int version, List<AcceptanceTestCase> cases) async {
    final key = Uri.encodeComponent(id);
    return AcceptanceRun.fromJson(
        await _acceptanceRequest('/v2/acceptance/$key/test-plan', body: {
      'version': version,
      'cases': cases.map((c) => c.toJson()).toList()
    }) as Map<String, dynamic>);
  }

  Future<AcceptanceRun> reviseAcceptanceTestPlan(
      String id, int version, String message) async {
    final key = Uri.encodeComponent(id);
    return AcceptanceRun.fromJson(await _acceptanceRequest(
            '/v2/acceptance/$key/test-plan/messages',
            body: {'version': version, 'message': message})
        as Map<String, dynamic>);
  }

  Future<AcceptanceRun> confirmAcceptanceTestPlan(
      String id, int version) async {
    final key = Uri.encodeComponent(id);
    return AcceptanceRun.fromJson(await _acceptanceRequest(
        '/v2/acceptance/$key/test-plan/confirm',
        body: {'version': version}) as Map<String, dynamic>);
  }

  Future<AcceptanceArtifact> captureAcceptanceScreenshot(String id) async =>
      AcceptanceArtifact.fromJson(await _acceptanceRequest(
          '/v2/acceptance/${Uri.encodeComponent(id)}/screenshots',
          body: {}) as Map<String, dynamic>);

  Future<AcceptanceRun> retryAcceptanceTestPlan(String id) async {
    final key = Uri.encodeComponent(id);
    return AcceptanceRun.fromJson(await _acceptanceRequest(
        '/v2/acceptance/$key/test-plan/retry',
        body: {}) as Map<String, dynamic>);
  }

  Future<AcceptanceRun> retryAcceptanceRun(String id,
          {Map<String, dynamic>? startup,
          bool useCurrentEnvironment = false}) async =>
      AcceptanceRun.fromJson(await _acceptanceRequest(
          '/v2/acceptance/${Uri.encodeComponent(id)}/retry',
          body: {
            if (startup != null) 'startup': startup,
            if (useCurrentEnvironment) 'use_current_environment': true,
          }) as Map<String, dynamic>);

  Future<AcceptanceRun> stopAcceptanceRun(String id,
          {bool? passed, String notes = ''}) async =>
      AcceptanceRun.fromJson(await _acceptanceRequest(
          '/v2/acceptance/${Uri.encodeComponent(id)}/stop',
          body: {
            if (passed != null) 'passed': passed,
            'notes': notes,
          }) as Map<String, dynamic>);

  Future<SessionSummary> analyzeAcceptanceRun(String id,
      {required bool newSession,
      required String requestId,
      required String projectId}) async {
    final settings = appSettingsController.settings;
    final session = SessionSummary.fromJson(await _acceptanceRequest(
        '/v2/acceptance/${Uri.encodeComponent(id)}/analyze',
        body: {
          'request_id': requestId,
          'new_session': newSession,
          if (newSession) ...{
            'agent': settings.lastSelectedAgent,
            'provider_id': settings.lastSelectedProviderByProject[projectId],
            'model': settings.lastSelectedModelByProject[projectId],
          }
        }) as Map<String, dynamic>);
    _upsertSession(session);
    return session;
  }

  Future<Uint8List> acceptancePreview(String id) async {
    final response = await _httpClient
        .get(
            Uri.parse(
                '$baseUrl/v2/acceptance/${Uri.encodeComponent(id)}/preview'),
            headers: _defaultHeaders)
        .timeout(const Duration(seconds: 45));
    if (response.statusCode != 200) {
      throw Exception(_extractErrorMessage(response));
    }
    return response.bodyBytes;
  }

  Future<Uint8List> acceptanceArtifact(String id, String name) async {
    final response = await _httpClient
        .get(
            Uri.parse(
                '$baseUrl/v2/acceptance/${Uri.encodeComponent(id)}/artifacts/${Uri.encodeComponent(name)}'),
            headers: _defaultHeaders)
        .timeout(const Duration(seconds: 120));
    if (response.statusCode != 200) {
      throw Exception(_extractErrorMessage(response));
    }
    return response.bodyBytes;
  }

  Future<List<PiPlugin>> getPiPlugins({String? projectId}) async {
    final uri = Uri.parse('$baseUrl/v2/pi/plugins').replace(queryParameters: {
      if (projectId?.isNotEmpty == true) 'project_id': projectId,
    });
    final response = await _httpClient.get(uri, headers: _defaultHeaders);
    _assertJsonResponse(response);
    return _decodeApiListData(response.body)
        .whereType<Map<String, dynamic>>()
        .map(PiPlugin.fromJson)
        .toList();
  }

  Future<List<OmniPlugin>> getOmniPlugins() async {
    final revision = connectionRevision;
    final response = await _httpClient
        .get(Uri.parse('$baseUrl/plugins/built-in'), headers: _defaultHeaders)
        .timeout(const Duration(seconds: 12));
    if (revision != connectionRevision) {
      throw StateError('Bridge connection changed');
    }
    RelayHttpClient.ensureCurrent(response);
    if (response.statusCode == 404 || response.statusCode == 405) return [];
    _assertJsonResponse(response);
    return _decodeApiListData(response.body)
        .whereType<Map<String, dynamic>>()
        .map(OmniPlugin.fromJson)
        .toList(growable: false);
  }

  Future<List<AgentRuntimePlugin>> getAgentRuntimePlugins() async {
    final response = await _agentRuntimePluginRequest('GET', '');
    if (response.statusCode == 404 || response.statusCode == 405) return [];
    _assertJsonResponse(response);
    return _decodeApiListData(response.body)
        .whereType<Map<String, dynamic>>()
        .map(AgentRuntimePlugin.fromJson)
        .toList(growable: false);
  }

  Future<void> installAgentRuntimePlugin(
    String id, {
    Map<String, dynamic>? manifest,
  }) =>
      _mutateAgentRuntimePlugin(
        'POST',
        manifest == null ? '/${Uri.encodeComponent(id)}/install' : '',
        body: manifest,
      );

  Future<void> enableAgentRuntimePlugin(String id, bool enabled) =>
      _mutateAgentRuntimePlugin(
        'PATCH',
        '/${Uri.encodeComponent(id)}',
        body: {'enabled': enabled},
      );

  Future<void> uninstallAgentRuntimePlugin(String id) =>
      _mutateAgentRuntimePlugin('DELETE', '/${Uri.encodeComponent(id)}');

  Future<void> configureAcpAgentRuntime(
    String id, {
    String? authToken,
    required String defaultModel,
    String? profile,
    String? endpoint,
    String? command,
    List<String>? args,
  }) =>
      _mutateAgentRuntimePlugin(
        'PATCH',
        '/${Uri.encodeComponent(id)}/config',
        body: {
          if (profile != null) 'profile': profile,
          if (endpoint != null) 'endpoint': endpoint,
          if (command != null) 'command': command,
          if (args != null) 'args': args,
          if (authToken != null) 'auth_token': authToken,
          'default_model': defaultModel,
        },
      );

  Future<void> configureAgentRuntimePolicy(
    String id, {
    required String lifecycle,
    required int idleTimeoutSeconds,
    required int shutdownGraceSeconds,
    required int maxProcessesPerPlugin,
  }) =>
      _mutateAgentRuntimePlugin(
        'PATCH',
        '/${Uri.encodeComponent(id)}/policy',
        body: {
          'lifecycle': lifecycle,
          'idle_timeout_seconds': idleTimeoutSeconds,
          'shutdown_grace_seconds': shutdownGraceSeconds,
          'max_processes_per_plugin': maxProcessesPerPlugin,
        },
      );

  Future<void> updateAgentRuntimeDefaults({
    required String lifecycle,
    required int idleTimeoutSeconds,
    required int shutdownGraceSeconds,
    required int maxProcessesPerPlugin,
    Map<String, Map<String, dynamic>>? overrides,
  }) async {
    final response = await _httpClient.put(
      Uri.parse('$baseUrl/settings'),
      headers: {..._defaultHeaders, 'Content-Type': 'application/json'},
      body: jsonEncode({
        'agent_runtime_policy': {
          'lifecycle': lifecycle,
          'idle_timeout_seconds': idleTimeoutSeconds,
          'shutdown_grace_seconds': shutdownGraceSeconds,
          'max_processes_per_plugin': maxProcessesPerPlugin,
        },
        if (overrides != null) 'agent_runtime_policy_overrides': overrides,
      }),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<Map<String, dynamic>> probeAgentRuntimePlugin(String id) async {
    final response = await _agentRuntimePluginRequest(
      'POST',
      '/${Uri.encodeComponent(id)}/probe',
    );
    _assertJsonResponse(response);
    return _decodeApiData(response.body);
  }

  Future<AgentRuntimeAuthStatus> getAgentRuntimeAuth(String id) async {
    final response = await _agentRuntimePluginRequest(
      'GET',
      '/${Uri.encodeComponent(id)}/auth',
    );
    _assertJsonResponse(response);
    return AgentRuntimeAuthStatus.fromJson(_decodeApiData(response.body));
  }

  Future<AgentRuntimeLogin> startAgentRuntimeAuth(String id) async {
    final response = await _agentRuntimePluginRequest(
      'POST',
      '/${Uri.encodeComponent(id)}/auth/start',
    );
    _assertJsonResponse(response);
    return AgentRuntimeLogin.fromJson(_decodeApiData(response.body));
  }

  Future<void> cancelAgentRuntimeAuth(String id, String loginId) =>
      _mutateAgentRuntimePlugin(
        'POST',
        '/${Uri.encodeComponent(id)}/auth/cancel',
        body: {'login_id': loginId},
      );

  Future<void> logoutAgentRuntimeAuth(String id) => _mutateAgentRuntimePlugin(
      'POST', '/${Uri.encodeComponent(id)}/auth/logout');

  Future<void> _mutateAgentRuntimePlugin(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final response = await _agentRuntimePluginRequest(method, path, body: body);
    _assertJsonResponse(response);
    _agentsCache = null;
  }

  Future<http.Response> _agentRuntimePluginRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final revision = connectionRevision;
    final request = http.Request(
      method,
      Uri.parse('$baseUrl/v2/agent-runtime-plugins$path'),
    );
    request.headers.addAll(_defaultHeaders);
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final response = await _httpClient
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 120));
    if (revision != connectionRevision) {
      throw StateError('Bridge connection changed');
    }
    RelayHttpClient.ensureCurrent(response);
    return response;
  }

  Future<OmniPlugin> updateOmniPlugin(
    String id, {
    required bool enabled,
    required OmniPluginOverview? overview,
  }) async {
    final revision = connectionRevision;
    final response = await _httpClient
        .put(
          Uri.parse('$baseUrl/plugins/built-in/${Uri.encodeComponent(id)}'),
          headers: {..._defaultHeaders, 'Content-Type': 'application/json'},
          body: jsonEncode({
            'enabled': enabled,
            if (overview != null) 'overview': overview.toJson(),
          }),
        )
        .timeout(const Duration(seconds: 12));
    if (revision != connectionRevision) {
      throw StateError('Bridge connection changed');
    }
    _assertJsonResponse(response);
    final plugin = OmniPlugin.fromJson(_decodeApiData(response.body));
    omniPluginsRevision.value++;
    return plugin;
  }

  Future<OmniPlugin> installOmniPlugin(String id) =>
      _applyOmniPluginPackage(id, 'install');

  Future<OmniPlugin> updateOmniPluginPackage(String id) =>
      _applyOmniPluginPackage(id, 'update');

  Future<OmniPlugin> _applyOmniPluginPackage(
      String id, String operation) async {
    final revision = connectionRevision;
    final response = await _httpClient
        .post(
          Uri.parse(
              '$baseUrl/plugins/built-in/${Uri.encodeComponent(id)}/$operation'),
          headers: _defaultHeaders,
        )
        .timeout(const Duration(seconds: 12));
    if (revision != connectionRevision) {
      throw StateError('Bridge connection changed');
    }
    RelayHttpClient.ensureCurrent(response);
    _assertJsonResponse(response);
    final plugin = OmniPlugin.fromJson(_decodeApiData(response.body));
    omniPluginsRevision.value++;
    return plugin;
  }

  Future<AgentPluginCatalog?> getAgentPlugins(PluginAgent agent,
      {bool available = false, String? runtimePluginId}) async {
    final revision = connectionRevision;
    final uri = Uri.parse('$baseUrl/v2/agent-plugins/${agent.name}').replace(
      queryParameters: {
        if (available) 'available': 'true',
        if (runtimePluginId != null) 'runtime_plugin_id': runtimePluginId,
      },
    );
    final response = await _httpClient
        .get(uri, headers: _defaultHeaders)
        .timeout(const Duration(seconds: 95));
    if (revision != connectionRevision)
      throw StateError('Bridge connection changed');
    RelayHttpClient.ensureCurrent(response);
    if (response.statusCode == 404 || response.statusCode == 405) return null;
    _assertJsonResponse(response);
    return AgentPluginCatalog.fromJson(_decodeApiData(response.body));
  }

  Future<bool> changeAgentPlugin(
      PluginAgent agent, String id, AgentPluginAction operation,
      {String? runtimePluginId}) async {
    final revision = connectionRevision;
    final response = await _httpClient
        .post(
          Uri.parse('$baseUrl/v2/agent-plugins/${agent.name}').replace(
            queryParameters: {
              if (runtimePluginId != null) 'runtime_plugin_id': runtimePluginId,
            },
          ),
          headers: {..._defaultHeaders, 'Content-Type': 'application/json'},
          body: jsonEncode({'id': id, 'operation': operation.name}),
        )
        .timeout(const Duration(seconds: 95));
    if (revision != connectionRevision)
      throw StateError('Bridge connection changed');
    _assertJsonResponse(response);
    return _decodeApiData(response.body)['needs_auth'] == true;
  }

  Future<PiPlugin> installPiPlugin(
      {required PiPluginSource source,
      String? id,
      String? sha256,
      String? contentBase64,
      String? fileName,
      bool enabled = true,
      List<String> projectIds = const [],
      Map<String, dynamic> config = const {}}) async {
    final response = await _httpClient.post(Uri.parse('$baseUrl/v2/pi/plugins'),
        headers: {..._defaultHeaders, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'source': source.toJson(),
          if (id?.trim().isNotEmpty == true) 'id': id!.trim(),
          if (sha256?.trim().isNotEmpty == true) 'sha256': sha256!.trim(),
          if (contentBase64 != null) 'content_base64': contentBase64,
          if (fileName != null) 'file_name': fileName,
          'enabled': enabled,
          'project_ids': projectIds,
          'config': config,
        }));
    _assertJsonResponse(response);
    return PiPlugin.fromJson(_decodeApiData(response.body));
  }

  Future<PiPlugin> updatePiPlugin(String id,
      {bool? enabled,
      List<String>? projectIds,
      Map<String, dynamic>? config}) async {
    final response = await _httpClient.patch(
        Uri.parse('$baseUrl/v2/pi/plugins/${Uri.encodeComponent(id)}'),
        headers: {..._defaultHeaders, 'Content-Type': 'application/json'},
        body: jsonEncode({
          if (enabled != null) 'enabled': enabled,
          if (projectIds != null) 'project_ids': projectIds,
          if (config != null) 'config': config,
        }));
    _assertJsonResponse(response);
    return PiPlugin.fromJson(_decodeApiData(response.body));
  }

  Future<PiPlugin> validatePiPlugin(String id) async {
    final response = await _httpClient.post(
        Uri.parse('$baseUrl/v2/pi/plugins/${Uri.encodeComponent(id)}/validate'),
        headers: _defaultHeaders);
    _assertJsonResponse(response);
    return PiPlugin.fromJson(_decodeApiData(response.body));
  }

  Future<void> removePiPlugin(String id) async {
    final response = await _httpClient.delete(
        Uri.parse('$baseUrl/v2/pi/plugins/${Uri.encodeComponent(id)}'),
        headers: _defaultHeaders);
    if (response.statusCode != 204) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  String _preferredLanguage(String configured) {
    switch (configured) {
      case 'zh':
        return 'zh-CN';
      case 'en':
        return 'en';
      default:
        final locale = PlatformDispatcher.instance.locale;
        return locale.countryCode?.isNotEmpty == true
            ? '${locale.languageCode}-${locale.countryCode}'
            : locale.languageCode;
    }
  }

  bool _isUnauthorized(http.Response response) {
    RelayHttpClient.ensureCurrent(response);
    if (appSettingsController.settings.relay.enabled) return false;
    return response.statusCode == 401 || response.statusCode == 403;
  }

  Map<String, dynamic> _decodeApiData(String body) {
    final payload = jsonDecode(body) as Map<String, dynamic>;
    final data = payload['data'];
    if (data is! Map<String, dynamic>) {
      throw Exception('Invalid bridge response: $body');
    }
    return data;
  }

  List<dynamic> _decodeApiListData(String body) {
    final payload = jsonDecode(body) as Map<String, dynamic>;
    final data = payload['data'];
    if (data is! List<dynamic>) {
      throw Exception('Invalid bridge response: $body');
    }
    return data;
  }

  Future<ClientAuthRequest> registerClient() async {
    return registerDirectClientAt(baseUrl);
  }

  Future<void> verifyDirectBridge(String origin) async {
    final request = http.Request('GET', Uri.parse('$origin/health'))
      ..followRedirects = false;
    final response =
        await http.Response.fromStream(await _httpClient.send(request));
    final body = response.statusCode == 200 ? jsonDecode(response.body) : null;
    if (body is! Map ||
        body['ok'] != true ||
        body['service'] != 'omni-code-bridge') {
      throw const FormatException('Not an available Omni Code Bridge');
    }
    final status =
        BridgeCompatibility.fromJson(Map<String, dynamic>.from(body));
    if (status.isIncompatible) throw BridgeProtocolException(status);
  }

  Future<void> refreshCompatibility() async {
    final scope = bridgeConnectionScope();
    try {
      final url = baseUrl.replaceFirst(RegExp(r'/$'), '');
      final request = http.Request('GET', Uri.parse('$url/health'))
        ..followRedirects = false;
      if (appSettingsController.settings.relay.enabled) {
        request.headers.addAll(_defaultHeaders);
      }
      final response =
          await http.Response.fromStream(await _httpClient.send(request))
              .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200 || scope != bridgeConnectionScope())
        return;
      final data = jsonDecode(response.body);
      if (data is Map<String, dynamic> &&
          data['ok'] == true &&
          data['service'] == 'omni-code-bridge') {
        final status = BridgeCompatibility.fromJson(data);
        if (compatibility.value?.isIncompatible == true &&
            status.minimumProtocol == null &&
            status.maximumProtocol == null) {
          return;
        }
        _httpClient.updateCompatibility(scope, status);
      }
    } catch (_) {
      // Keep the last verified range when this connection is unreachable.
    }
  }

  Future<void> verifyLocalDesktopAccess(String origin) async {
    final key = localDesktopKey(origin);
    if (key == null) throw StateError('Update or restart the local Bridge.');
    final probe = http.Request('GET', Uri.parse('$origin/workspace-agent'))
      ..followRedirects = false
      ..headers.addAll({
        'Authorization': 'Bearer $key',
        'X-Omni-Code-Client-Id': appSettingsController.settings.clientId
      });
    final client = http.Client();
    try {
      final response = await http.Response.fromStream(await client.send(probe))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200 || jsonDecode(response.body) is! Map)
        throw StateError('Local access was not confirmed.');
    } finally {
      client.close();
    }
  }

  Future<ClientAuthRequest> registerDirectClientAt(String origin) async {
    if (isLocalDesktopOrigin(origin))
      throw StateError('Local desktop access does not use device pairing.');
    if (appSettingsController.settings.relay.enabled) {
      throw const RelayException('login_required');
    }
    final settings = appSettingsController.settings;
    final request =
        http.Request('POST', Uri.parse('$origin/client-auth/requests'))
          ..followRedirects = false
          ..headers[bridgeClientProtocolHeader] =
              bridgeClientProtocol.toString()
          ..headers['Content-Type'] = 'application/json'
          ..body = jsonEncode({
            'client_id': settings.clientId,
            ...await _requestDeviceMetadata(),
          });
    final response =
        await http.Response.fromStream(await _httpClient.send(request));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
    try {
      final payload = jsonDecode(response.body) as Map<String, dynamic>;
      final data = payload['data'] as Map<String, dynamic>? ?? payload;
      if (data['status'] is! String ||
          data['request_id'] is! String ||
          (data['request_id'] as String).trim().isEmpty) {
        throw const FormatException('Invalid client authorization response');
      }
      return ClientAuthRequest.fromJson(data);
    } catch (e) {
      throw Exception('Invalid response from server: ${response.body}');
    }
  }

  Future<ClientAuthRequest> checkClientAuthStatus(String requestId) async {
    return _directAuthRequest(requestId, withdraw: false);
  }

  Future<ClientAuthRequest> withdrawClientAuthRequest(String requestId) async {
    return _directAuthRequest(requestId, withdraw: true);
  }

  Future<ClientAuthRequest> _directAuthRequest(String requestId,
      {required bool withdraw}) async {
    if (appSettingsController.settings.relay.enabled) {
      throw const RelayException('login_required');
    }
    final uri = Uri.parse(
        '$baseUrl/client-auth/requests/${Uri.encodeComponent(requestId)}');
    final request = http.Request(withdraw ? 'DELETE' : 'GET', uri)
      ..followRedirects = false;
    final response = await _httpClient
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
          'Direct authorization status not confirmed (${response.statusCode})');
    }
    try {
      final payload = jsonDecode(response.body) as Map<String, dynamic>;
      final data = payload['data'] as Map<String, dynamic>? ?? payload;
      if (data['request_id'] != requestId ||
          !const {
            'pending',
            'approved',
            'withdrawn',
            'expired',
            'rejected',
            'disabled'
          }.contains(data['status'])) {
        throw const FormatException();
      }
      return ClientAuthRequest.fromJson(data);
    } catch (_) {
      throw const FormatException('Invalid direct authorization status');
    }
  }

  Future<Map<String, String?>> _requestDeviceMetadata() async {
    String? model;
    try {
      final info = DeviceInfoPlugin();
      if (!kIsWeb)
        model = await (switch (defaultTargetPlatform) {
          TargetPlatform.iOS => info.iosInfo.then((value) => value.model),
          TargetPlatform.macOS =>
            info.macOsInfo.then((value) => value.modelName),
          TargetPlatform.android =>
            info.androidInfo.then((value) => value.model),
          _ => Future<String?>.value(),
        })
            .timeout(const Duration(seconds: 1));
    } catch (_) {
      model = null;
    }
    final device =
        requestDeviceModel(defaultTargetPlatform, model, _deviceName());
    return {'device_name': device.name, 'device_kind': device.kind};
  }

  String _deviceName() {
    if (kIsWeb) return 'Web Browser';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'Android Device';
      case TargetPlatform.iOS:
        return 'iOS Device';
      case TargetPlatform.macOS:
        return 'macOS';
      case TargetPlatform.windows:
        return 'Windows';
      case TargetPlatform.linux:
        return 'Linux';
      default:
        return 'Unknown Device';
    }
  }

  Future<List<SessionSummary>> listSessions({bool forceRefresh = false}) async {
    _purgeInternalAcceptanceSessions();
    if (!forceRefresh) {
      final cache = _sessionsCache;
      if (cache != null && cache.isFresh) {
        return cache.value;
      }
    }
    final revision = _connectionRevision;
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/v2/sessions'),
      headers: _defaultHeaders,
    );
    if (revision != _connectionRevision) {
      throw StateError('Connection changed while loading sessions');
    }
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    final payload = _readSessionDirectory(response.body);
    final items = payload['data'] as List<dynamic>;
    final sessions = _reconcileSessionList(_visibleSessions(
      items
          .map((item) => SessionSummary.fromJson(item as Map<String, dynamic>)),
    ));
    _hasSessionDirectory = true;
    _sessionsCache = _CacheEntry(sessions);
    sessionCacheRevision.value++;
    for (final session in sessions) {
      _upsertProjectSessionCache(session);
    }
    return sessions;
  }

  Future<SessionStatusOverview?> loadSessionStatus() async {
    final revision = _connectionRevision;
    final response = await _httpClient
        .get(Uri.parse('$baseUrl/v2/session-status'), headers: _defaultHeaders)
        .timeout(const Duration(seconds: 10));
    if (revision != _connectionRevision) {
      throw StateError('Connection changed while loading session status');
    }
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    if (response.statusCode == 404 || response.statusCode == 405) return null;
    _assertJsonResponse(response);
    final data =
        _decodeJsonObject(response.body)['data'] as Map<String, dynamic>;
    return SessionStatusOverview.fromJson(data);
  }

  Future<AgentScheduledTasks?> loadScheduledTasks() async {
    final revision = _connectionRevision;
    final response = await _httpClient
        .get(Uri.parse('$baseUrl/v2/scheduled-tasks'), headers: _defaultHeaders)
        .timeout(const Duration(seconds: 10));
    if (revision != _connectionRevision) {
      throw StateError('Connection changed while loading scheduled tasks');
    }
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    if (response.statusCode == 404 || response.statusCode == 405) return null;
    _assertJsonResponse(response);
    final data =
        _decodeJsonObject(response.body)['data'] as Map<String, dynamic>;
    return AgentScheduledTasks.fromJson(data);
  }

  Future<UsageSummary?> loadUsageSummary({
    DateTime? since,
    DateTime? until,
    String? projectId,
    String? sessionId,
  }) async {
    final revision = _connectionRevision;
    final query = <String, String>{
      if (since != null) 'since': since.toUtc().toIso8601String(),
      if (until != null) 'until': until.toUtc().toIso8601String(),
      if (projectId != null && projectId.isNotEmpty) 'project_id': projectId,
      if (sessionId != null && sessionId.isNotEmpty) 'session_id': sessionId,
    };
    final uri = Uri.parse('$baseUrl/v2/usage')
        .replace(queryParameters: query.isEmpty ? null : query);
    final response = await _httpClient
        .get(uri, headers: _defaultHeaders)
        .timeout(const Duration(seconds: 60));
    if (revision != _connectionRevision) {
      throw StateError('Connection changed while loading usage');
    }
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    if (response.statusCode == 404 || response.statusCode == 405) return null;
    _assertJsonResponse(response);
    final data =
        _decodeJsonObject(response.body)['data'] as Map<String, dynamic>;
    return UsageSummary.fromJson(data);
  }

  Future<SessionActivity?> loadSessionActivity(
    String sessionId, {
    String? outputFor,
  }) async {
    final revision = _connectionRevision;
    final uri = Uri.parse(
      '$baseUrl/v2/sessions/${Uri.encodeComponent(sessionId)}/activity-status',
    ).replace(
        queryParameters: outputFor == null ? null : {'output_for': outputFor});
    final response = await _httpClient
        .get(uri, headers: _defaultHeaders)
        .timeout(const Duration(seconds: 10));
    if (revision != _connectionRevision) {
      throw StateError('Connection changed while loading session activity');
    }
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    if (response.statusCode == 404 || response.statusCode == 405) return null;
    _assertJsonResponse(response);
    final data =
        _decodeJsonObject(response.body)['data'] as Map<String, dynamic>;
    return SessionActivity.fromJson(data);
  }

  Future<void> updateSessionGoal(
      String sessionId, SessionGoal expected, String action,
      {String? objective}) {
    return _postSessionActivityAction(sessionId, 'goal', {
      'action': action,
      'expected_objective': expected.objective,
      'expected_status': expected.status,
      if (objective != null) 'objective': objective,
    });
  }

  Future<void> stopSessionBackgroundTask(String sessionId, String taskId) {
    return _postSessionActivityAction(
        sessionId, 'background-tasks/stop', {'task_id': taskId});
  }

  Future<void> _postSessionActivityAction(
      String sessionId, String path, Map<String, Object> body) async {
    final revision = _connectionRevision;
    final response = await _httpClient
        .post(
          Uri.parse(
              '$baseUrl/v2/sessions/${Uri.encodeComponent(sessionId)}/$path'),
          headers: {..._defaultHeaders, 'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    if (revision != _connectionRevision) {
      throw StateError('Connection changed while applying a session action');
    }
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SessionCommandHttpException(
          response.statusCode, _extractErrorMessage(response));
    }
  }

  Future<List<SessionSummary>> listDomainSessions({
    String? projectId,
    String? profileId,
    bool forceRefresh = false,
  }) async {
    _purgeInternalAcceptanceSessions();
    if (!forceRefresh) {
      final cache = profileId != null
          ? null
          : (projectId == null
              ? _sessionsCache
              : _projectSessionsCache[projectId]);
      if (cache != null && cache.isFresh) {
        return cache.value;
      }
    }
    final revision = _connectionRevision;
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/v2/sessions').replace(
        queryParameters: {
          if (projectId != null) 'project_id': projectId,
          if (profileId != null) 'profile_id': profileId,
        }.isEmpty
            ? null
            : {
                if (projectId != null) 'project_id': projectId,
                if (profileId != null) 'profile_id': profileId,
              },
      ),
      headers: _defaultHeaders,
    );
    if (revision != _connectionRevision) {
      throw StateError('Connection changed while loading domain sessions');
    }
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    final payload = _readSessionDirectory(response.body);
    final sessions = _reconcileSessionList(_visibleSessions(
      (payload['data'] as List<dynamic>)
          .map((item) => SessionSummary.fromJson(item as Map<String, dynamic>)),
    ));
    if (profileId != null) {
      // Profile filtered results are intentionally kept out of the global
      // cache so switching filters cannot mix sessions from different sources.
      _projectSessionsCache[projectId ?? '__profile_$profileId'] =
          _CacheEntry(sessions);
    } else if (projectId == null) {
      _sessionsCache = _CacheEntry(sessions);
    } else {
      _projectSessionsCache[projectId] = _CacheEntry(sessions);
      _sessionsCache = _CacheEntry(
        _mergeSessions(
          cached: _sessionsCache?.value ?? const <SessionSummary>[],
          incoming: sessions,
        ),
      );
    }
    sessionCacheRevision.value++;
    for (final session in sessions) {
      _upsertProjectSessionCache(session);
    }
    return sessions;
  }

  Future<List<CodexProfileSummary>> listCodexProfiles({
    bool forceRefresh = false,
  }) async {
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/v2/codex/profiles'),
      headers: _defaultHeaders,
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    return (payload['data'] as List<dynamic>)
        .map((item) =>
            CodexProfileSummary.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  List<ProjectSummary>? peekProjects() => _projectsCache?.value;

  bool _hasProjectDirectory = false;
  bool _hasSessionDirectory = false;
  Future<void>? _navigationLoad;

  Future<void> loadNavigationDirectory() {
    if (!appSettingsController.settings.relay.enabled &&
        !_defaultHeaders.containsKey('Authorization')) return Future.value();
    final revision = _connectionRevision;
    return _navigationLoad ??= Future.wait([
      if (!_hasProjectDirectory) listProjects(forceRefresh: true),
      if (!_hasSessionDirectory) listSessions(forceRefresh: true),
    ]).then<void>((_) {}).whenComplete(() {
      if (revision == _connectionRevision) _navigationLoad = null;
    });
  }

  final _visitedProjectIds = <String>[];

  void recordProjectVisit(String projectId) {
    if (_visitedProjectIds.firstOrNull == projectId) return;
    _visitedProjectIds.remove(projectId);
    _visitedProjectIds.insert(0, projectId);
    if (_visitedProjectIds.length > 5) _visitedProjectIds.removeLast();
  }

  List<ProjectSummary> peekRecentProjects() => [
        for (final id in _visitedProjectIds)
          if (peekProject(id) case final project?) project,
        for (final project in peekProjects() ?? const <ProjectSummary>[])
          if (!_visitedProjectIds.contains(project.id)) project,
      ].take(5).toList();

  List<SessionSummary>? peekSessions() {
    _purgeInternalAcceptanceSessions();
    return _sessionsCache?.value;
  }

  SessionSummary? peekSessionById(String sessionId) =>
      peekSessions()?.where((session) => session.id == sessionId).firstOrNull;

  /// Sidebar activity advances when a reply finishes, not for each streamed token.
  List<SessionSummary>? peekRecentSessions() {
    // This method is called while building the navigation sidebar. Keep it
    // read-only so a cache cleanup cannot synchronously notify the widgets
    // that are currently reading the cache.
    final sessions = _sessionsCache?.value;
    if (sessions == null) return null;
    return _visibleSessions(sessions)
      ..sort((left, right) {
        final order = (_recentSessionActivityAt[right.id] ?? right.updatedAt)
            .compareTo(_recentSessionActivityAt[left.id] ?? left.updatedAt);
        return order != 0 ? order : left.id.compareTo(right.id);
      });
  }

  List<SessionSummary> _reconcileSessionList(
      Iterable<SessionSummary> incoming) {
    final sessions = incoming.toList();
    final ids = sessions.map((session) => session.id).toSet();
    return _mergeSessions(
      cached: (_sessionsCache?.value ?? const <SessionSummary>[])
          .where((session) => ids.contains(session.id)),
      incoming: sessions,
    );
  }

  List<AgentSummary>? peekAgents() => _agentsCache?.value;

  ProjectSummary? peekProject(String projectId) {
    return _projectsCache?.value
        .where((project) => project.id == projectId)
        .firstOrNull;
  }

  List<SessionSummary>? peekProjectSessions(String projectId) {
    _purgeInternalAcceptanceSessions();
    return _projectSessionsCache[projectId]?.value;
  }

  SessionSummary? peekSession(String projectId, String sessionId) {
    _purgeInternalAcceptanceSessions();
    return _projectSessionsCache[projectId]
        ?.value
        .where((session) => session.id == sessionId)
        .firstOrNull;
  }

  /// Keeps event-streamed messages available while navigating between sessions.
  /// The bridge's history endpoint can briefly lag the event stream.
  List<ChatMessage>? peekSessionMessages(String sessionId) {
    final messages = _sessionMessagesCache.remove(sessionId);
    if (messages != null) {
      _sessionMessagesCache[sessionId] = messages;
    }
    return messages == null ? null : List<ChatMessage>.unmodifiable(messages);
  }

  void cacheSessionMessages(String sessionId, Iterable<ChatMessage> messages) {
    final List<ChatMessage> retained;
    if (messages is List<ChatMessage>) {
      final start = max(0, messages.length - _maxCachedMessagesPerSession);
      retained =
          List<ChatMessage>.of(messages.getRange(start, messages.length));
    } else {
      final queue = ListQueue<ChatMessage>();
      for (final message in messages) {
        if (queue.length == _maxCachedMessagesPerSession) {
          queue.removeFirst();
        }
        queue.addLast(message);
      }
      retained = List<ChatMessage>.of(queue);
    }
    _sessionMessagesCache.remove(sessionId);
    _sessionMessagesCache[sessionId] = retained;
    while (_sessionMessagesCache.length > _maxCachedMessageSessions) {
      _sessionMessagesCache.remove(_sessionMessagesCache.keys.first);
    }
  }

  AgentDescriptor agentDescriptorFor(String agentId) {
    final direct = _agentDescriptors[agentId];
    if (direct != null) {
      return direct;
    }
    for (final descriptor in _agentDescriptors.values) {
      if (descriptor.matches(agentId)) {
        return descriptor;
      }
    }
    return fallbackAgentDescriptor(agentId);
  }

  String agentLabelFor(String agentId) => agentDescriptorFor(agentId).label;

  void _storeAgentDescriptors(Iterable<AgentSummary> agents) {
    _agentDescriptors = {
      for (final agent in agents) agent.id: agent.descriptor,
    };
  }

  int _automaticAnalysisEdit = 0;

  Future<bool> setAutomaticTaskAnalysis(bool enabled,
      {bool initializeOnly = false}) async {
    final revision = connectionRevision;
    final edit =
        initializeOnly ? _automaticAnalysisEdit : ++_automaticAnalysisEdit;
    final response = await _httpClient
        .put(
          Uri.parse('$baseUrl/workspace-agent/automatic-analysis'),
          headers: {..._defaultHeaders, 'Content-Type': 'application/json'},
          body: jsonEncode(
              {'enabled': enabled, 'initialize_only': initializeOnly}),
        )
        .timeout(const Duration(seconds: 8));
    bool current() =>
        revision == connectionRevision && edit == _automaticAnalysisEdit;
    if (!current()) return false;
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    if (response.statusCode == 404 || response.statusCode == 405) {
      if (initializeOnly) return false;
      throw const WorkspaceAgentIncompatibleException();
    }
    if ([502, 503, 504].contains(response.statusCode)) {
      throw const WorkspaceAgentUnavailableException();
    }
    _assertJsonResponse(response);
    final saved = (jsonDecode(response.body)['data'] as Map)['enabled'] as bool;
    await appSettingsController.updateIf(
      (settings) => current() && settings.autoTaskAnalysisEnabled != saved,
      (settings) => settings.copyWith(autoTaskAnalysisEnabled: saved),
    );
    return current();
  }

  Future<dynamic> workspaceAgentRequest({
    String action = '',
    String method = 'GET',
    String? projectId,
    String? sessionId,
    bool force = false,
    String? requestId,
    Map<String, dynamic>? body,
  }) async {
    final revision = _connectionRevision;
    final conversationId = workspaceConversationId;
    final uri = Uri.parse('$baseUrl/workspace-agent$action').replace(
      queryParameters: {
        if (projectId != null) 'project_id': projectId,
        if (sessionId != null) 'session_id': sessionId,
        if (force) 'force': 'true',
        if (requestId != null) 'request_id': requestId,
      },
    );
    final headers = {
      ..._defaultHeaders,
      'Content-Type': 'application/json',
      'X-Omni-Code-Workspace-Scope': 'conversation',
      'X-Omni-Code-Conversation-Id': conversationId,
    };
    final response = await (switch (method) {
      'POST' =>
        _httpClient.post(uri, headers: headers, body: jsonEncode(body ?? {})),
      'PUT' =>
        _httpClient.put(uri, headers: headers, body: jsonEncode(body ?? {})),
      'DELETE' => _httpClient.delete(uri, headers: headers),
      _ => _httpClient.get(uri, headers: headers),
    })
        .timeout(Duration(seconds: action == '/dispatch' ? 10 : 100));
    if (revision != _connectionRevision) {
      throw StateError(
          'Connection changed while the workspace agent was responding');
    }
    if (conversationId != workspaceConversationId) {
      throw StateError(
          'Main conversation changed while the request was running');
    }
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    if ([502, 503, 504].contains(response.statusCode)) {
      throw const WorkspaceAgentUnavailableException();
    }
    if ((action.isEmpty || action == '/analyze') &&
        ((response.statusCode == 404 && response.body.trim().isEmpty) ||
            response.statusCode == 405)) {
      throw const WorkspaceAgentIncompatibleException();
    }
    if (response.statusCode >= 400) {
      var message = response.body;
      try {
        final error = jsonDecode(response.body);
        if (error is Map<String, dynamic>) {
          message = error['error']?.toString() ?? message;
        }
      } on FormatException {/* The bridge can return a plain HTTP error. */}
      throw Exception(
          'Workspace agent: ${message.trim().isEmpty ? 'HTTP ${response.statusCode}' : message}');
    }
    _assertJsonResponse(response);
    return (jsonDecode(response.body) as Map<String, dynamic>)['data'];
  }

  static bool isWorkspaceAgentConnectionError(Object error) =>
      error is http.ClientException ||
      error is SocketException ||
      error is TimeoutException ||
      error is WorkspaceAgentUnavailableException;

  Future<List<ProjectSummary>> listProjects({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final cache = _projectsCache;
      if (cache != null && cache.isFresh) {
        return cache.value;
      }
    }
    final revision = _connectionRevision;
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/projects'),
      headers: _defaultHeaders,
    );
    if (revision != _connectionRevision)
      throw StateError('Connection changed while loading projects');
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    final items = payload['data'] as List<dynamic>;
    final projects = sortProjectsForDisplay(
      items.map(
        (item) => ProjectSummary.fromJson(item as Map<String, dynamic>),
      ),
    );
    final merged = _mergeProjects(
      cached: _projectsCache?.value ?? const <ProjectSummary>[],
      incoming: projects,
    );
    _projectsCache = _CacheEntry(merged);
    if (!_hasProjectDirectory) {
      _hasProjectDirectory = true;
      sessionCacheRevision.value++;
    }
    return merged;
  }

  /// Fetches the full session detail (including optional git_status)
  /// from `GET /v2/sessions/{id}`.
  Future<SessionDetail> getSession(String sessionId) async {
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/v2/sessions/$sessionId'),
      headers: _defaultHeaders,
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    final detail = SessionDetail.fromJson(payload);
    final cached = _sessionsCache?.value
        .where((session) => session.id == detail.session.id)
        .firstOrNull;
    if (cached == null ||
        (cached.profileId == null && cached.profileName == null)) {
      return detail;
    }
    return SessionDetail(
      session: detail.session.copyWith(
        profileId: cached.profileId,
        profileName: cached.profileName,
      ),
      gitStatus: detail.gitStatus,
      diffs: detail.diffs,
    );
  }

  Future<SessionInformation?> getSessionInformation(String sessionId) async {
    final response = await _httpClient
        .get(
          Uri.parse(
            '$baseUrl/v2/sessions/${Uri.encodeComponent(sessionId)}/information',
          ),
          headers: _defaultHeaders,
        )
        .timeout(const Duration(seconds: 12));
    if (_isUnauthorized(response))
      throw ClientUnauthorizedException(response.body);
    if (response.statusCode == 404) return null;
    _assertJsonResponse(response);
    return SessionInformation.fromJson(_decodeApiData(response.body));
  }

  Future<ProjectSummary> getProject(
    String projectId, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final cached = peekProject(projectId);
      if (cached != null) {
        return cached;
      }
    }
    final projects = await listProjects(forceRefresh: forceRefresh);
    final project = projects.where((item) => item.id == projectId).firstOrNull;
    if (project == null) {
      throw StateError('Project not found: $projectId');
    }
    return project;
  }

  static const int defaultMessagePageLimit = 50;

  Future<MessageListPage> listMessagesPage(
    String sessionId, {
    int limit = defaultMessagePageLimit,
    String? beforeId,
    String? afterId,
  }) async {
    if (beforeId != null && afterId != null) {
      throw ArgumentError('beforeId and afterId cannot both be set.');
    }
    final queryParameters = <String, String>{
      'limit': '$limit',
      if (beforeId != null) 'before_id': beforeId,
      if (afterId != null) 'after_id': afterId,
    };
    return traceSentryOperation(
      'bridge.list_messages_page',
      'http.client',
      () async {
        final response = await _httpClient.get(
          Uri.parse('$baseUrl/v2/sessions/$sessionId/messages').replace(
            queryParameters: queryParameters,
          ),
          headers: _defaultHeaders,
        );
        if (_isUnauthorized(response)) {
          throw ClientUnauthorizedException(response.body);
        }
        _assertJsonResponse(response);
        final payload = jsonDecode(response.body) as Map<String, dynamic>;
        return MessageListPage.fromJson(payload);
      },
      measurements: {'message.page_limit': limit},
    );
  }

  Future<List<ChatMessage>> listMessages(String sessionId) async {
    const limit = 100;
    var page = await listMessagesPage(sessionId, limit: limit);
    final all = page.messages.toList(growable: true);
    while (page.hasMore && page.nextCursor != null) {
      page = await listMessagesPage(
        sessionId,
        limit: limit,
        beforeId: page.nextCursor,
      );
      all.insertAll(0, page.messages);
    }
    return all;
  }

  Future<Map<String, dynamic>> fileInfo(String path,
      {String? sessionId, String? projectId}) async {
    final response = await _httpClient.get(
        Uri.parse('$baseUrl/files/info').replace(queryParameters: {
          'path': path,
          if (sessionId != null) 'session_id': sessionId,
          if (projectId != null) 'project_id': projectId,
        }),
        headers: _defaultHeaders);
    if (response.statusCode != 200) {
      throw Exception(_extractErrorMessage(response));
    }
    return _decodeApiData(response.body);
  }

  Future<http.StreamedResponse> openFileStream(String path,
      {String? sessionId, String? projectId}) async {
    final request = http.Request(
        'GET',
        Uri.parse('$baseUrl/files').replace(queryParameters: {
          'path': path,
          if (sessionId != null) 'session_id': sessionId,
          if (projectId != null) 'project_id': projectId,
        }))
      ..headers.addAll(_defaultHeaders);
    final response = await _httpClient.send(request);
    if (response.statusCode != 200) {
      throw Exception(
          _extractErrorMessageFromBody(await response.stream.bytesToString()));
    }
    return response;
  }

  Future<void> writeFile(
    String path,
    Uint8List bytes, {
    String? sessionId,
    String? projectId,
  }) async {
    if (projectId != null && sessionId != null) {
      throw ArgumentError(
        'projectId and sessionId cannot be set at the same time.',
      );
    }
    final request = http.Request(
      'PUT',
      Uri.parse('$baseUrl/files').replace(queryParameters: {
        'path': path,
        if (sessionId != null) 'session_id': sessionId,
        if (projectId != null) 'project_id': projectId,
      }),
    )
      ..headers.addAll({
        ..._defaultHeaders,
        'Content-Type': 'text/plain; charset=utf-8',
      })
      ..bodyBytes = bytes;
    final response = await _httpClient.send(request);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        _extractErrorMessageFromBody(await response.stream.bytesToString()),
      );
    }
  }

  Future<BridgeFileResponse> readFile(
    String path, {
    String? projectId,
    String? sessionId,
  }) async {
    if (projectId != null && sessionId != null) {
      throw ArgumentError(
        'projectId and sessionId cannot be set at the same time.',
      );
    }

    final trimmedPath = path.trim();
    if (trimmedPath.isEmpty) {
      throw ArgumentError('path cannot be empty.');
    }

    final queryParameters = <String, String>{
      'path': trimmedPath,
    };
    if (!isAbsoluteFilePath(trimmedPath)) {
      final trimmedSessionId = sessionId?.trim();
      final trimmedProjectId = projectId?.trim();
      if (trimmedSessionId != null && trimmedSessionId.isNotEmpty) {
        queryParameters['session_id'] = trimmedSessionId;
      } else if (trimmedProjectId != null && trimmedProjectId.isNotEmpty) {
        queryParameters['project_id'] = trimmedProjectId;
      }
    }

    final request = http.Request(
      'GET',
      Uri.parse('$baseUrl/files').replace(queryParameters: queryParameters),
    )..headers.addAll(_defaultHeaders);
    final response = await _httpClient.send(request);
    final bytes = await response.stream.toBytes();

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        _extractErrorMessageFromBody(utf8.decode(bytes, allowMalformed: true)),
      );
    }

    return BridgeFileResponse(
      bytes: bytes,
      contentType:
          response.headers['content-type'] ?? _guessContentType(trimmedPath),
    );
  }

  Future<BridgeUploadResponse> uploadFile(String path) async {
    final trimmedPath = path.trim();
    if (trimmedPath.isEmpty) {
      throw ArgumentError('path cannot be empty.');
    }

    return _uploadAttachment(
        await http.MultipartFile.fromPath('file', trimmedPath));
  }

  Future<BridgeUploadResponse> uploadFileBytes(
      String fileName, Uint8List bytes) {
    return _uploadAttachment(
        http.MultipartFile.fromBytes('file', bytes, filename: fileName));
  }

  Future<BridgeUploadResponse> _uploadAttachment(
    http.MultipartFile file, {
    String? sessionId,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/uploads'),
    )
      ..headers.addAll(_defaultHeaders)
      ..files.add(file);

    if (sessionId != null) request.fields['session_id'] = sessionId;
    final streamedResponse = await _httpClient.send(request);
    final response = await http.Response.fromStream(streamedResponse);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = _extractErrorMessage(response);
      if (sessionId != null) {
        throw SessionCommandHttpException(response.statusCode, message);
      }
      throw Exception(message);
    }

    final data = _decodeApiData(response.body);
    if (appSettingsController.settings.relay.enabled && data['url'] is String) {
      data['absolute_url'] = _resolveUrl(data['url'] as String);
    }
    return BridgeUploadResponse.fromJson(data);
  }

  static bool isScopedUpload(String id) => id.startsWith('session-upload-');

  static String? scopedUploadId(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
    final segments = uri.pathSegments;
    return segments.length == 2 &&
            segments.first == 'uploads' &&
            isScopedUpload(segments.last)
        ? segments.last
        : null;
  }

  Future<BridgeFileResponse> readUpload(String id, {String? claim}) async {
    final url = Uri.parse('$baseUrl/uploads/${Uri.encodeComponent(id)}');
    final response = await _httpClient.get(url, headers: {
      ..._defaultHeaders,
      if (claim != null) 'x-omni-upload-claim': claim,
    });
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
    return BridgeFileResponse(
      bytes: response.bodyBytes,
      contentType: response.headers['content-type'] ?? _guessContentType(id),
    );
  }

  Future<List<SessionSummary>> listProjectSessions(
    String projectId, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final cache = _projectSessionsCache[projectId];
      if (cache != null && cache.isFresh) {
        return cache.value;
      }
    }
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/v2/sessions').replace(
        queryParameters: {'project_id': projectId},
      ),
      headers: _defaultHeaders,
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    final payload = _readSessionDirectory(response.body);
    final items = payload['data'] as List<dynamic>;
    final sessions = _visibleSessions(items
        .map((item) => SessionSummary.fromJson(item as Map<String, dynamic>)))
      ..sort((left, right) => right.updatedAt.compareTo(left.updatedAt));
    _projectSessionsCache[projectId] = _CacheEntry(sessions);
    _sessionsCache = _CacheEntry(
      _mergeSessions(
        cached: _sessionsCache?.value ?? const <SessionSummary>[],
        incoming: sessions,
      ),
    );
    return sessions;
  }

  Future<SessionSummary> getProjectSession(
    String projectId,
    String sessionId, {
    bool forceRefresh = false,
  }) async {
    final sessions = await listProjectSessions(
      projectId,
      forceRefresh: true,
    );
    final session = sessions.where((item) => item.id == sessionId).firstOrNull;
    if (session == null) {
      throw StateError('Session not found: $sessionId');
    }
    return session;
  }

  Future<void> updateSessionProvider(
    String sessionId,
    String? providerId,
  ) async {
    await updateSessionDefaults(
      sessionId,
      providerId: providerId,
      clearProviderId: providerId == null,
    );
  }

  Future<SessionSummary> updateSessionApprovalMode(
    String sessionId,
    ApprovalMode mode,
  ) async {
    final revision = _connectionRevision;
    final response = await _httpClient.patch(
      Uri.parse('$baseUrl/v2/sessions/$sessionId'),
      headers: {..._defaultHeaders, 'Content-Type': 'application/json'},
      body: jsonEncode({'approval_mode': mode.name}),
    );
    _assertJsonResponse(response);
    if (revision != _connectionRevision) {
      throw StateError('Connection changed while saving approval mode');
    }
    final session = SessionSummary.fromJson(_decodeApiData(response.body));
    if (session.approvalMode != mode) {
      throw StateError('Bridge did not save the selected approval mode');
    }
    _upsertSession(session);
    return session;
  }

  Future<void> updateSessionDefaults(
    String sessionId, {
    String? providerId,
    bool clearProviderId = false,
    ReasoningEffort? reasoningEffort,
    bool clearReasoningEffort = false,
    String? model,
    bool clearModel = false,
    String? profileId,
  }) async {
    final body = <String, dynamic>{
      if (profileId != null) 'profile_id': profileId,
    };
    if (clearProviderId) {
      body['provider_id'] = null;
    } else if (providerId != null) {
      body['provider_id'] = providerId;
    }
    if (clearReasoningEffort) {
      body['reasoning_effort'] = null;
    } else if (reasoningEffort != null) {
      body['reasoning_effort'] = reasoningEffort.apiValue;
    }
    if (clearModel) {
      body['model'] = null;
    } else if (model != null) {
      body['model'] = model;
    }
    final response = await _httpClient.patch(
      Uri.parse('$baseUrl/v2/sessions/$sessionId'),
      headers: {
        ..._defaultHeaders,
        'Content-Type': 'application/json',
      },
      body: jsonEncode(body),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
    if (profileId != null) {
      _agentCommandsRequests.removeWhere(
        (key, _) => key.$1.queryParameters['session_id'] == sessionId,
      );
    }
  }

  Future<bool> cancelReply(String sessionId, {String? expectedTurnId}) async {
    final response = await _httpClient.post(
      Uri.parse(expectedTurnId == null
          ? '$baseUrl/v2/sessions/$sessionId/cancel'
          : '$baseUrl/v2/sessions/$sessionId/turns/$expectedTurnId/cancel'),
      headers: _defaultHeaders,
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
    if (response.body.trim().isEmpty) {
      return true;
    }
    final data = _decodeApiData(response.body);
    return data['cancelled'] as bool? ?? true;
  }

  Future<Map<String, dynamic>> requestDomainCancel(
    String sessionId,
    String turnId,
    String commandId,
    String epoch,
  ) =>
      _postSessionEnvelope(sessionId, {
        'command_id': commandId,
        'type': 'cancel',
        'log_epoch': epoch,
        'payload': {'turn_id': turnId},
      });

  Future<void> submitApproval(
    String sessionId,
    String requestId,
    String choice,
  ) async {
    final response = await _httpClient.post(
      Uri.parse('$baseUrl/v2/sessions/$sessionId/approvals/$requestId'),
      headers: {
        ..._defaultHeaders,
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'choice': choice}),
    );

    if (response.statusCode != 204) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<Map<String, dynamic>> submitDomainApproval(
    String sessionId,
    String turnId,
    String requestId,
    String commandId,
    String epoch,
    String choice,
  ) =>
      _postSessionEnvelope(sessionId, {
        'command_id': commandId,
        'type': 'decide',
        'log_epoch': epoch,
        'payload': {
          'turn_id': turnId,
          'request_id': requestId,
          'choice': choice
        },
      });

  Future<void> submitPiExtensionUiResponse(
    String sessionId,
    String requestId, {
    Object? value,
    bool cancelled = false,
  }) async {
    final response = await _httpClient.post(
      Uri.parse('$baseUrl/v2/sessions/$sessionId/pi-ui/$requestId'),
      headers: {
        ..._defaultHeaders,
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        if (value != null) 'value': value,
        'cancelled': cancelled,
      }),
    );
    if (response.statusCode != 204) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<Map<String, dynamic>> submitDomainAnswer(
    String sessionId,
    String turnId,
    String requestId,
    String commandId,
    String epoch, {
    Object? value,
    required bool cancelled,
  }) =>
      _postSessionEnvelope(sessionId, {
        'command_id': commandId,
        'type': 'answer',
        'log_epoch': epoch,
        'payload': {
          'turn_id': turnId,
          'request_id': requestId,
          'response': {
            if (value != null) 'value': value,
            'cancelled': cancelled
          },
        },
      });

  Future<List<PiExtensionUiRequest>> listPendingPiExtensionUi(
    String sessionId,
  ) async {
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/v2/sessions/$sessionId/pi-ui'),
      headers: _defaultHeaders,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
    return _decodeApiListData(response.body)
        .whereType<Map<String, dynamic>>()
        .map(PiExtensionUiRequest.fromJson)
        .toList(growable: false);
  }

  Future<List<AgentCommand>> listPiExtensionCommands(String sessionId) async {
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/v2/sessions/$sessionId/pi-commands'),
      headers: _defaultHeaders,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
    return _decodeApiListData(response.body)
        .whereType<Map<String, dynamic>>()
        .map((item) => AgentCommand.fromJson({...item, 'agent_id': 'pi'}))
        .toList(growable: false);
  }

  Future<void> updateBridgeSettings(
    AppSettings settings, {
    List<ModelProviderConfig>? modelProviders,
    bool includeAiApproval = false,
    ModelProviderConfig? aiApprovalProvider,
    String? aiApprovalPrompt,
  }) async {
    final body = <String, dynamic>{};
    if (includeAiApproval) {
      body['ai_approval'] = {
        'enabled': settings.aiApprovalEnabled,
        'base_url': aiApprovalProvider?.baseUrl.trim() ?? '',
        'api_key': aiApprovalProvider?.apiKey.trim() ?? '',
        'model': settings.aiApprovalModel.trim(),
        'max_risk': settings.aiApprovalMaxRisk.trim(),
        'prompt': aiApprovalPrompt?.trim() ?? '',
      };
    }
    if (modelProviders != null) {
      body['model_providers'] = modelProviders.map((p) => p.toJson()).toList();
    }
    final response = await _httpClient.put(
      Uri.parse('$baseUrl/settings'),
      headers: {
        ..._defaultHeaders,
        'Content-Type': 'application/json',
      },
      body: jsonEncode(body),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<String> getAiApprovalPrompt() async {
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/settings/ai-approval-prompt'),
      headers: _defaultHeaders,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
    final data = _decodeApiData(response.body);
    return data['prompt'] as String? ?? '';
  }

  Future<String> updateAiApprovalPrompt(String prompt) async {
    final response = await _httpClient.put(
      Uri.parse('$baseUrl/settings/ai-approval-prompt'),
      headers: {..._defaultHeaders, 'Content-Type': 'application/json'},
      body: jsonEncode({'prompt': prompt.trim()}),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
    return _decodeApiData(response.body)['prompt'] as String? ?? '';
  }

  Future<ProjectAiApprovalSettings> getProjectAiApprovalSettings(
    String projectId,
  ) async {
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/projects/$projectId/ai-approval'),
      headers: _defaultHeaders,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
    return ProjectAiApprovalSettings.fromJson(_decodeApiData(response.body));
  }

  Future<ProjectAiApprovalSettings> updateProjectAiApprovalSettings(
    String projectId,
    ProjectAiApprovalSettings settings,
  ) async {
    final response = await _httpClient.put(
      Uri.parse('$baseUrl/projects/$projectId/ai-approval'),
      headers: {..._defaultHeaders, 'Content-Type': 'application/json'},
      body: jsonEncode(settings.toJson()),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
    return ProjectAiApprovalSettings.fromJson(_decodeApiData(response.body));
  }

  Future<Map<String, dynamic>> agentResourcesRequest({
    String? agentId,
    String? projectId,
    String? sessionId,
    Map<String, dynamic>? policy,
  }) async {
    final revision = connectionRevision;
    final path = sessionId != null
        ? 'sessions/${Uri.encodeComponent(sessionId)}/agent-resources'
        : agentId != null
            ? 'agent-resources/defaults'
            : 'agent-resources';
    final uri = Uri.parse('$baseUrl/v2/$path').replace(queryParameters: {
      if (agentId != null) 'agent': agentDescriptorFor(agentId).engineId,
      if (projectId != null) 'project_id': projectId,
    });
    final response = policy == null
        ? await _httpClient.get(uri, headers: _defaultHeaders)
        : await _httpClient.put(uri,
            headers: {..._defaultHeaders, 'Content-Type': 'application/json'},
            body: jsonEncode(policy));
    if (revision != connectionRevision) {
      throw StateError('Bridge connection changed');
    }
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(response.statusCode == 404
          ? 'Skill and MCP settings are unavailable on this Bridge.'
          : _extractErrorMessage(response));
    }
    _assertJsonResponse(response);
    final resources = _decodeApiData(response.body);
    if (policy != null) agentResourcesRevision.value++;
    return resources;
  }

  Future<Map<String, dynamic>> mcpRequest(String path,
      {String method = 'GET',
      Map<String, dynamic>? body,
      String profileId = 'default',
      String? sessionId}) async {
    final uri = Uri.parse('$baseUrl/v2/mcp/$path').replace(queryParameters: {
      'profile_id': profileId,
      if (sessionId != null) 'session_id': sessionId,
    });
    final request = http.Request(method, uri)
      ..headers
          .addAll({..._defaultHeaders, 'Content-Type': 'application/json'});
    if (body != null) request.body = jsonEncode(body);
    final response =
        await http.Response.fromStream(await _httpClient.send(request));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = _extractErrorMessage(response).trim();
      final hint = response.statusCode == 404
          ? 'MCP API unavailable. Update and restart the connected Bridge, and verify its server address.'
          : 'MCP request failed.';
      throw Exception(
          '$hint HTTP ${response.statusCode} ${request.method} ${uri.path}'
          '${detail.isEmpty ? "" : ": $detail"}');
    }
    return (jsonDecode(response.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>;
  }

  Future<List<ModelProviderConfig>> getModelProviders() async {
    final data = await _readBridgeSettings();
    final providers = data['model_providers'] as List<dynamic>? ?? [];
    return providers
        .map((p) => ModelProviderConfig.fromJson(p as Map<String, dynamic>))
        .toList();
  }

  Future<List<ModelProviderConfig>> getAcpAgentProviders() async {
    final data = await _readBridgeSettings();
    return (data['acp_agent_providers'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(ModelProviderConfig.fromJson)
        .toList(growable: false);
  }

  Future<BridgeAgentRuntimePolicy> getAgentRuntimePolicy() async {
    final data = await _readBridgeSettings();
    final policy = data['agent_runtime_policy'];
    if (policy is! Map<String, dynamic>) {
      throw const FormatException(
          'The Bridge did not return an agent runtime policy.');
    }
    return (
      lifecycle: policy['lifecycle'] as String? ?? 'session',
      idleTimeoutSeconds:
          (policy['idle_timeout_seconds'] as num?)?.toInt() ?? 600,
      shutdownGraceSeconds:
          (policy['shutdown_grace_seconds'] as num?)?.toInt() ?? 5,
      maxProcessesPerPlugin:
          (policy['max_processes_per_plugin'] as num?)?.toInt() ?? 2,
    );
  }

  Future<BridgeApprovalPolicy> getAiApprovalPolicy() async {
    final data = await _readBridgeSettings();
    final policy = data['ai_approval'];
    if (policy is! Map<String, dynamic>) {
      throw const FormatException(
          'The Bridge did not return an approval policy.');
    }
    return (
      enabled: policy['enabled'] == true,
      baseUrl: (policy['base_url'] as String? ?? '').trim(),
      model: (policy['model'] as String? ?? '').trim(),
      maxRisk: (policy['max_risk'] as String? ?? '').trim(),
      prompt: (policy['prompt'] as String? ?? '').trim(),
    );
  }

  Future<Map<String, dynamic>> _readBridgeSettings() async {
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/settings'),
      headers: _defaultHeaders,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    return payload['data'] as Map<String, dynamic>? ?? payload;
  }

  List<String>? peekProviderModels(ModelProviderConfig provider) {
    final entry = _providerModelsCache[(
      provider.id,
      provider.baseUrl,
      provider.format,
      provider.apiKey
    )];
    return entry?.isFresh == true ? entry!.value : null;
  }

  Future<List<String>> getProviderModels(ModelProviderConfig provider) async {
    final revision = connectionRevision;
    if (provider.apiKey.trim().isNotEmpty) {
      return _getProviderModelsDirect(provider, revision);
    }
    final response = await _httpClient
        .post(
          Uri.parse('$baseUrl/settings/provider-models'),
          headers: {
            ..._defaultHeaders,
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'id': provider.id,
            'base_url': provider.baseUrl.trim(),
            'format': provider.format.id,
          }),
        )
        .timeout(const Duration(seconds: 12));
    if (revision != connectionRevision) {
      throw StateError('Bridge connection changed');
    }
    if (response.statusCode == 404 || response.statusCode == 405) {
      return _getProviderModelsDirect(provider, revision);
    }
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    final models = _decodeApiListData(response.body)
        .whereType<String>()
        .map((model) => model.trim())
        .where((model) => model.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    if (revision == connectionRevision) {
      _providerModelsCache[(
        provider.id,
        provider.baseUrl,
        provider.format,
        provider.apiKey
      )] = _CacheEntry(List.unmodifiable(models));
    }
    return models;
  }

  Future<List<String>> _getProviderModelsDirect(
    ModelProviderConfig provider,
    int revision,
  ) async {
    final anthropic = provider.format == ApiFormat.anthropicMessages;
    final base = Uri.parse(provider.baseUrl.trim());
    final path = base.path.replaceFirst(RegExp(r'/+$'), '');
    final prefix = anthropic && base.host == 'api.anthropic.com' && path.isEmpty
        ? '/v1'
        : path;
    final request = http.Request('GET', base.replace(path: '$prefix/models'))
      ..followRedirects = false
      ..headers.addAll({
        'Accept': 'application/json',
        if (anthropic) 'anthropic-version': '2023-06-01',
        if (provider.apiKey.isNotEmpty)
          if (anthropic)
            'x-api-key': provider.apiKey
          else
            'Authorization': 'Bearer ${provider.apiKey}',
      });
    final response =
        await http.Response.fromStream(await _httpClient.send(request));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    final data = payload['data'] as List<dynamic>? ?? const [];
    final models = data
        .whereType<Map<String, dynamic>>()
        .map((item) => item['id'])
        .whereType<String>()
        .map((model) => model.trim())
        .where((model) => model.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    if (revision == connectionRevision) {
      _providerModelsCache[(
        provider.id,
        provider.baseUrl,
        provider.format,
        provider.apiKey
      )] = _CacheEntry(List.unmodifiable(models));
    }
    return models;
  }

  Future<List<AgentSummary>> listAgents({bool forceRefresh = false}) async {
    final cache = _agentsCache;
    if (!forceRefresh && cache != null) {
      return cache.value;
    }
    final revision = connectionRevision;
    final response = await _httpClient
        .get(Uri.parse('$baseUrl/agents'), headers: _defaultHeaders)
        .timeout(_agentCatalogTimeout);
    if (revision != connectionRevision) {
      throw StateError('Bridge connection changed');
    }
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    final agents = _decodeApiListData(response.body)
        .whereType<Map<String, dynamic>>()
        .map(AgentSummary.fromJson)
        .toList(growable: false);
    _agentsCache = _CacheEntry(agents);
    _storeAgentDescriptors(agents);
    return agents;
  }

  Uri _agentCommandsUri({
    String? sessionId,
    String? projectId,
    String? agent,
  }) {
    final descriptor = agent == null ? null : agentDescriptorFor(agent.trim());
    return Uri.parse('$baseUrl/agents/commands').replace(
      queryParameters: {
        if (sessionId?.trim().isNotEmpty == true)
          'session_id': sessionId!.trim(),
        if (projectId?.trim().isNotEmpty == true)
          'project_id': projectId!.trim(),
        if (agent?.trim().isNotEmpty == true) 'agent': descriptor!.engineId,
        if (sessionId == null && descriptor?.engineId != 'acp')
          if (descriptor?.runtimePluginId case final id?)
            'runtime_plugin_id': id,
      },
    );
  }

  /// Returns the last successful catalog while a refresh is in progress.
  List<AgentCommand>? peekAgentCommands({
    String? sessionId,
    String? projectId,
    String? agent,
    String? profileId,
  }) {
    final uri = _agentCommandsUri(
      sessionId: sessionId,
      projectId: projectId,
      agent: agent,
    );
    return _agentCommandsCache[(uri, profileId)];
  }

  Future<List<AgentCommand>> listAgentCommands({
    String? sessionId,
    String? projectId,
    String? agent,
    String? profileId,
  }) {
    final uri = _agentCommandsUri(
      sessionId: sessionId,
      projectId: projectId,
      agent: agent,
    );
    final key = (uri, profileId);
    (int, int) revisions() =>
        (omniPluginsRevision.value, agentResourcesRevision.value);
    final revision = revisions();
    final pending = _agentCommandsRequests[key];
    if (pending != null && pending.$1 == revision) {
      return pending.$2;
    }

    late final Future<List<AgentCommand>> request;
    bool current() => identical(_agentCommandsRequests[key]?.$2, request);
    request = _fetchAgentCommands(uri).then((commands) {
      if (current() && revision == revisions()) {
        _agentCommandsCache.remove(key);
        _agentCommandsCache[key] = commands;
        if (_agentCommandsCache.length > _maxCachedAgentCommandCatalogs) {
          _agentCommandsCache.remove(_agentCommandsCache.keys.first);
        }
      }
      return commands;
    }).whenComplete(() {
      if (current()) _agentCommandsRequests.remove(key);
    });
    _agentCommandsRequests[key] = (revision, request);
    return request;
  }

  Future<List<AgentCommand>> _fetchAgentCommands(Uri uri) async {
    final response = await _httpClient
        .get(uri, headers: _defaultHeaders)
        .timeout(_agentCatalogTimeout);
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    final groups =
        _decodeApiListData(response.body).whereType<Map<String, dynamic>>();
    final commands = <AgentCommand>[];
    for (final group in groups) {
      final agentId =
          group['kind'] as String? ?? group['agent_id'] as String? ?? '';
      final items = group['commands'];
      if (items is! List) {
        continue;
      }
      for (final item in items.whereType<Map<String, dynamic>>()) {
        commands.add(
          AgentCommand.fromJson({
            ...item,
            if (agentId.isNotEmpty) 'agent_id': agentId,
          }),
        );
      }
    }
    return List.unmodifiable(commands);
  }

  Future<List<FileCompletionItem>> listFileCompletions({
    required String prefix,
    String? projectId,
    String? sessionId,
    int? limit,
  }) async {
    final trimmedPrefix = prefix.trim();
    if ((projectId == null || projectId.trim().isEmpty) &&
        (sessionId == null || sessionId.trim().isEmpty)) {
      throw ArgumentError('projectId or sessionId is required.');
    }
    final queryParameters = <String, String>{
      'prefix': trimmedPrefix,
    };
    final trimmedProjectId = projectId?.trim();
    final trimmedSessionId = sessionId?.trim();
    if (trimmedProjectId != null && trimmedProjectId.isNotEmpty) {
      queryParameters['project_id'] = trimmedProjectId;
    }
    if (trimmedSessionId != null && trimmedSessionId.isNotEmpty) {
      queryParameters['session_id'] = trimmedSessionId;
    }
    if (limit != null && limit > 0) {
      queryParameters['limit'] = '$limit';
    }
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/files/completions')
          .replace(queryParameters: queryParameters),
      headers: _defaultHeaders,
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    return _decodeApiListData(response.body)
        .whereType<Map<String, dynamic>>()
        .map(FileCompletionItem.fromJson)
        .toList(growable: false);
  }

  Future<AgentInstallResult> installAgent(String agentId) async {
    final response = await _httpClient.post(
      Uri.parse('$baseUrl/agents/install'),
      headers: {
        ..._defaultHeaders,
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'agent': agentId}),
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    return AgentInstallResult.fromJson(_decodeApiData(response.body));
  }

  Future<SessionSummary> createSession({
    required String projectId,
    String? title,
    required String agent,
    String? clientSessionId,
    bool publishOnCreate = true,
    bool? briefReplyMode,
    ApprovalMode? approvalMode,
    String? providerId,
    ReasoningEffort? reasoningEffort,
    String? model,
  }) async {
    var descriptor = agentDescriptorFor(agent);
    if (agent.startsWith('plugin:') && descriptor.runtimePluginId == null) {
      await listAgents(forceRefresh: true);
      descriptor = agentDescriptorFor(agent);
      if (descriptor.runtimePluginId == null) {
        throw const SessionInputRejected(
            'Agent runtime plugin is unavailable.');
      }
    }
    final runtimePluginId = descriptor.runtimePluginId;
    final body = <String, dynamic>{
      'project_id': projectId,
      'title': title,
      'agent': descriptor.engineId,
      if (runtimePluginId != null && descriptor.engineId != 'acp')
        'runtime_plugin_id': runtimePluginId,
      'client_session_id': clientSessionId ?? newClientSessionId(),
      if (approvalMode != null) 'approval_mode': approvalMode.name,
      'brief_reply_mode': briefReplyMode ??
          appSettingsController.settings.compressAssistantReplies,
    };
    if (runtimePluginId != null && descriptor.engineId == 'acp') {
      body['provider_id'] = agent;
    } else if (providerId != null && providerId.isNotEmpty) {
      body['provider_id'] = providerId;
    }
    if (reasoningEffort != null) {
      body['reasoning_effort'] = reasoningEffort.apiValue;
    }
    if (model != null && model.trim().isNotEmpty) {
      body['model'] = model.trim();
    }
    final response = await _httpClient.post(
      Uri.parse('$baseUrl/v2/sessions'),
      headers: {
        ..._defaultHeaders,
        'Content-Type': 'application/json',
      },
      body: jsonEncode(body),
    );
    if (response.statusCode == 400 || response.statusCode == 422) {
      throw SessionInputRejected(_extractErrorMessage(response));
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    final session =
        SessionSummary.fromJson(payload['data'] as Map<String, dynamic>);
    if (publishOnCreate) _upsertSession(session);
    return session;
  }

  Future<SessionSummary> forkCodexSession(String sessionId) async {
    final revision = connectionRevision;
    final response = await _httpClient.post(
      Uri.parse('$baseUrl/v2/sessions/$sessionId/fork'),
      headers: _defaultHeaders,
    );
    if (revision != connectionRevision) {
      throw StateError('Bridge connection changed');
    }
    if (response.statusCode != 201) {
      throw SessionInputRejected(_extractErrorMessage(response));
    }
    final session = SessionSummary.fromJson(_decodeApiData(response.body));
    _upsertSession(session);
    return session;
  }

  Future<DomainSessionState> getDomainSessionState(
    String sessionId, {
    int limit = 50,
    int? beforeSequence,
  }) =>
      _getSessionState(sessionId, limit: limit, beforeSequence: beforeSequence);

  Future<DomainSessionState> getAgUiSessionState(String sessionId,
          {int limit = 50, int? beforeSequence}) =>
      _getSessionState(sessionId,
          limit: limit, beforeSequence: beforeSequence, format: 'ag-ui-v1');

  Future<DomainSessionState> _getSessionState(
    String sessionId, {
    required int limit,
    int? beforeSequence,
    String? format,
  }) async {
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/v2/sessions/$sessionId/state').replace(
        queryParameters: {
          'limit': '$limit',
          if (format != null) 'format': format,
          if (beforeSequence != null) 'before_sequence': '$beforeSequence',
        },
      ),
      headers: _defaultHeaders,
    );
    if ([401, 403].contains(response.statusCode)) {
      throw SessionAccessException(
          response.statusCode, _extractErrorMessage(response));
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    return DomainSessionState.fromJson(payload['data'] as Map<String, dynamic>);
  }

  Future<void> recoverSessionExecution(
      String sessionId, String turnId, String content) async {
    final uuid = const Uuid();
    final response = await _httpClient.post(
      Uri.parse('$baseUrl/v2/sessions/$sessionId/turns/$turnId/recover'),
      headers: {..._defaultHeaders, 'Content-Type': 'application/json'},
      body: jsonEncode({
        'command_id': uuid.v4(),
        'turn_id': uuid.v4(),
        'user_message_id': uuid.v4(),
        'content': content,
        'input_mode': 'text',
      }),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<bool> checkSessionExecution(String sessionId, String turnId) async {
    final response = await _httpClient.post(
      Uri.parse('$baseUrl/v2/sessions/$sessionId/turns/$turnId/check'),
      headers: _defaultHeaders,
    );
    if (response.statusCode == 404 || response.statusCode == 405) return false;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
    return _decodeApiData(response.body)['requested'] == true;
  }

  Future<void> markDomainSessionRead(String sessionId) async {
    final response = await _httpClient.put(
      Uri.parse('$baseUrl/v2/sessions/$sessionId/read-state'),
      headers: _defaultHeaders,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<SessionSteeringResult> steerDomainTurn(
    String sessionId,
    String turnId,
    String content, {
    required String commandId,
    required String userMessageId,
    List<DomainAttachment> attachments = const [],
    List<MessageBodyPart>? bodyParts,
  }) async {
    final response = await _httpClient.post(
      Uri.parse('$baseUrl/v2/sessions/$sessionId/turns/$turnId/steer'),
      headers: {..._defaultHeaders, 'Content-Type': 'application/json'},
      body: jsonEncode({
        'command_id': commandId,
        'user_message_id': userMessageId,
        'content': content,
        'attachments': attachments.map((item) => item.toJson()).toList(),
        if (bodyParts != null)
          'body_parts': bodyParts.map((part) => part.toJson()).toList(),
      }),
    );
    if ([404, 405, 501].contains(response.statusCode)) {
      return SessionSteeringResult.unavailable;
    }
    if (response.statusCode == 409) return SessionSteeringResult.stale;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
    return SessionSteeringResult.accepted;
  }

  Future<DomainQueuedTurn> enqueueDomainTurn(
    String sessionId, {
    required String commandId,
    required String messageId,
    required String content,
    required String inputMode,
    List<DomainAttachment> attachments = const [],
    List<MessageBodyPart>? bodyParts,
    String? systemPrompt,
    String? providerId,
    ReasoningEffort? reasoningEffort,
    String? model,
  }) async {
    final receipt = await _postSessionCommand(sessionId, commandId, 'enqueue', {
      'message_id': messageId,
      'content': content,
      'input_mode': inputMode,
      'attachments': attachments.map((item) => item.toJson()).toList(),
      if (bodyParts != null)
        'body_parts': bodyParts.map((part) => part.toJson()).toList(),
      if (systemPrompt != null) 'system_prompt': systemPrompt,
      if (providerId != null) 'provider_id': providerId,
      if (reasoningEffort != null) 'reasoning_effort': reasoningEffort.apiValue,
      if (model != null) 'model': model,
    });
    return DomainQueuedTurn.fromJson(
        receipt['queued_turn'] as Map<String, dynamic>);
  }

  Future<void> retryDomainReply(
      String sessionId, String commandId, String failedTurnId) async {
    await _postSessionCommand(
      sessionId,
      commandId,
      'retry_reply',
      {'failed_turn_id': failedTurnId},
    );
  }

  Future<DomainQueuedTurn> withdrawDomainQueuedTurn(
      String sessionId, String commandId, String queueId) async {
    final receipt = await _postSessionCommand(
        sessionId, commandId, 'withdraw', {'queue_id': queueId});
    return DomainQueuedTurn.fromJson(
        receipt['queued_turn'] as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> _postSessionCommand(
    String sessionId,
    String commandId,
    String type,
    Map<String, dynamic> payload,
  ) =>
      _postSessionEnvelope(sessionId, {
        'command_id': commandId,
        'type': type,
        'payload': payload,
      });

  Future<Map<String, dynamic>> _postSessionEnvelope(
      String sessionId, Map<String, dynamic> command) async {
    final response = await _httpClient.post(
      Uri.parse('$baseUrl/v2/sessions/$sessionId/commands'),
      headers: {..._defaultHeaders, 'Content-Type': 'application/json'},
      body: jsonEncode(command),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SessionCommandHttpException(
        response.statusCode,
        _extractErrorMessage(response),
        attachmentIds: _rejectedAttachmentIds(response),
      );
    }
    return _decodeApiData(response.body);
  }

  List<String> _rejectedAttachmentIds(http.Response response) {
    if (response.statusCode != 422) return const [];
    try {
      final payload = jsonDecode(response.body);
      if (payload is Map &&
          payload['code'] == 'attachments_unavailable' &&
          payload['attachment_ids'] is List) {
        return (payload['attachment_ids'] as List).whereType<String>().toList();
      }
    } on FormatException {
      return const [];
    }
    return const [];
  }

  Future<Map<String, dynamic>?> getSessionCommandResult(
    String sessionId,
    String commandId,
  ) async {
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/v2/sessions/$sessionId/commands/$commandId'),
      headers: _defaultHeaders,
    );
    if (response.statusCode == 404 || response.statusCode == 405) return null;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SessionCommandHttpException(
        response.statusCode,
        _extractErrorMessage(response),
      );
    }
    return _decodeApiData(response.body);
  }

  Future<Map<String, dynamic>> createDomainTurn(
    String sessionId,
    String content, {
    required String commandId,
    required String turnId,
    required String userMessageId,
    List<DomainAttachment> attachments = const [],
    List<MessageBodyPart>? bodyParts,
    String inputMode = 'text',
    String? systemPrompt,
    String? providerId,
    ReasoningEffort? reasoningEffort,
    String? model,
  }) async {
    final body = <String, dynamic>{
      'command_id': commandId,
      'turn_id': turnId,
      'user_message_id': userMessageId,
      'content': content,
      'attachments': attachments.map((item) => item.toJson()).toList(),
      if (bodyParts != null)
        'body_parts': bodyParts.map((part) => part.toJson()).toList(),
      'input_mode': inputMode,
    };
    if (systemPrompt != null && systemPrompt.trim().isNotEmpty) {
      body['system_prompt'] = systemPrompt.trim();
    }
    if (providerId != null && providerId.isNotEmpty) {
      body['provider_id'] = providerId;
    }
    if (reasoningEffort != null) {
      body['reasoning_effort'] = reasoningEffort.apiValue;
    }
    if (model != null && model.trim().isNotEmpty) {
      body['model'] = model.trim();
    }
    return traceSentryOperation(
      'bridge.create_turn',
      'http.client',
      () async {
        final response = await _httpClient.post(
          Uri.parse('$baseUrl/v2/sessions/$sessionId/turns'),
          headers: {..._defaultHeaders, 'Content-Type': 'application/json'},
          body: jsonEncode(body),
        );
        if (response.statusCode == 400 || response.statusCode == 422) {
          throw SessionInputRejected(_extractErrorMessage(response));
        }
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw SessionCommandHttpException(
            response.statusCode,
            _extractErrorMessage(response),
          );
        }
        return jsonDecode(response.body) as Map<String, dynamic>;
      },
      measurements: {'attachment.count': attachments.length},
    );
  }

  Stream<Map<String, dynamic>> subscribeToDomainSessionEvents(
    String sessionId, {
    required int after,
  }) async* {
    final request = http.Request(
      'GET',
      Uri.parse('$baseUrl/v2/sessions/$sessionId/events')
          .replace(queryParameters: {'after': '$after'}),
    )..headers.addAll({..._defaultHeaders, 'Accept': 'text/event-stream'});
    final response = await _httpClient.send(request);
    if ([401, 403].contains(response.statusCode)) {
      throw SessionAccessException(response.statusCode,
          _extractErrorMessageFromBody(await response.stream.bytesToString()));
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
          _extractErrorMessageFromBody(await response.stream.bytesToString()));
    }
    yield* _decodeSseResponse(response, flushAtEof: false);
  }

  Stream<Map<String, dynamic>> subscribeToAgUiSessionEvents(
    String sessionId, {
    required String after,
    required VoidCallback onConnected,
  }) async* {
    final request = http.Request(
      'GET',
      Uri.parse('$baseUrl/v2/sessions/$sessionId/events')
          .replace(queryParameters: {'format': 'ag-ui-v1', 'after': after}),
    )..headers.addAll({..._defaultHeaders, 'Accept': 'text/event-stream'});
    final response = await _httpClient.send(request);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = await response.stream.bytesToString();
      final message = _extractErrorMessageFromBody(body);
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw SessionAccessException(response.statusCode, message);
      }
      if (response.statusCode == 409 || response.statusCode == 410) {
        throw SessionCursorExpired(message);
      }
      throw SessionCommandHttpException(response.statusCode, message);
    }
    onConnected();
    yield* _decodeSseResponse(response,
        flushAtEof: false, inactivityTimeout: const Duration(seconds: 45));
  }

  Stream<Map<String, dynamic>> subscribeToSessionEvents(
      String sessionId) async* {
    final request = http.Request(
      'GET',
      Uri.parse('$baseUrl/sessions/$sessionId/events'),
    )..headers.addAll({..._defaultHeaders, 'Accept': 'text/event-stream'});
    final response = await _httpClient.send(request);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
          _extractErrorMessageFromBody(await response.stream.bytesToString()));
    }
    yield* _decodeSseResponse(response);
  }

  Stream<Map<String, dynamic>> _decodeSseResponse(
    http.StreamedResponse response, {
    bool flushAtEof = true,
    Duration? inactivityTimeout,
  }) {
    final bytes = inactivityTimeout == null
        ? response.stream
        : response.stream.timeout(inactivityTimeout);
    final lines = bytes.transform(utf8.decoder).transform(const LineSplitter());
    String? eventId;
    String? eventName;
    final data = <String>[];
    void flush(EventSink<Map<String, dynamic>> sink) {
      if (data.isEmpty) {
        if (!flushAtEof) {
          eventId = null;
          eventName = null;
        }
        return;
      }
      final encoded = data.join('\n');
      data.clear();
      final rawEventId = eventId;
      final rawEventName = eventName;
      eventId = null;
      eventName = null;
      try {
        final value = _decodeJsonObject(encoded);
        sink.add({
          ...value,
          'data': value,
          'event_id': int.tryParse(rawEventId ?? ''),
          if (rawEventId != null) 'id': rawEventId,
          if (rawEventName != null) 'event': rawEventName,
        });
      } catch (error, stack) {
        sink.addError(error, stack);
      }
    }

    return lines.transform(StreamTransformer.fromHandlers(
      handleData: (line, sink) {
        if (line.isEmpty) {
          flush(sink);
        } else if (line.startsWith('id:')) {
          eventId = _readSseFieldValue(line.substring(3));
        } else if (line.startsWith('event:')) {
          eventName = _readSseFieldValue(line.substring(6));
        } else if (line.startsWith('data:')) {
          data.add(_readSseFieldValue(line.substring(5)));
        }
      },
      handleDone: (sink) {
        if (flushAtEof) flush(sink);
        sink.close();
      },
    ));
  }

  Future<ProjectSummary> createProject({
    required String name,
    required String rootPath,
  }) async {
    final response = await _httpClient.post(
      Uri.parse('$baseUrl/projects'),
      headers: {
        ..._defaultHeaders,
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'name': name, 'root_path': rootPath}),
    );
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    final project =
        ProjectSummary.fromJson(payload['data'] as Map<String, dynamic>);
    _upsertProject(project);
    return project;
  }

  Future<void> registerPushDevice({
    required String platform,
    String? manufacturer,
    String? model,
    String? appVersion,
    String? fcmToken,
    String? miPushRegId,
    Set<SettingsNotification> disabledNotifications = const {},
    NotificationSoundMode? notificationSoundMode,
    String? bridgeTarget,
  }) async {
    final response = await _httpClient.post(
      Uri.parse('$baseUrl/devices/register'),
      headers: {
        ..._defaultHeaders,
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'platform': platform,
        'manufacturer': manufacturer,
        'model': model,
        'app_version': appVersion,
        'fcm_token': fcmToken,
        'mi_push_reg_id': miPushRegId,
        'disabled_notifications':
            disabledNotifications.map((kind) => kind.name).toList(),
        if (notificationSoundMode != null)
          'notification_sound_mode': notificationSoundMode.name,
        if (bridgeTarget != null) 'bridge_target': bridgeTarget,
      }),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<SpeechStatus> getSpeechStatus() async {
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/speech'),
      headers: _defaultHeaders,
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    return SpeechStatus.fromJson(_decodeApiData(response.body));
  }

  Future<List<SpeechModelSummary>> listSpeechModels() async {
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/speech/models'),
      headers: _defaultHeaders,
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    return _decodeApiListData(response.body)
        .whereType<Map<String, dynamic>>()
        .map(SpeechModelSummary.fromJson)
        .toList(growable: false);
  }

  Future<SpeechDownloadTask> createSpeechDownload(String modelId) async {
    final response = await _httpClient.post(
      Uri.parse('$baseUrl/speech/models/downloads'),
      headers: {
        ..._defaultHeaders,
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'model_id': modelId}),
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    return SpeechDownloadTask.fromJson(_decodeApiData(response.body));
  }

  Future<SpeechDownloadTask> getSpeechDownload(String taskId) async {
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/speech/models/downloads/$taskId'),
      headers: _defaultHeaders,
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    return SpeechDownloadTask.fromJson(_decodeApiData(response.body));
  }

  Future<void> deleteSpeechModel(String modelId) async {
    final response = await _httpClient.delete(
      Uri.parse('$baseUrl/speech/models/$modelId'),
      headers: _defaultHeaders,
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<SpeechModelVoiceBinding> getSpeechModelVoice(String modelId) async {
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/speech/models/$modelId/voice'),
      headers: _defaultHeaders,
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    return SpeechModelVoiceBinding.fromJson(_decodeApiData(response.body));
  }

  Future<SpeechVoiceSelection> updateSpeechModelVoice(
    String modelId, {
    String? voice,
  }) async {
    final response = await _httpClient.put(
      Uri.parse('$baseUrl/speech/models/$modelId/voice'),
      headers: {
        ..._defaultHeaders,
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'voice': voice}),
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    return SpeechVoiceSelection.fromJson(_decodeApiData(response.body));
  }

  Future<List<SpeakerRecord>> listSpeakers() async {
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/speech/speakers'),
      headers: _defaultHeaders,
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    return _decodeApiListData(response.body)
        .whereType<Map<String, dynamic>>()
        .map(SpeakerRecord.fromJson)
        .toList(growable: false);
  }

  Future<SpeakerEnrollmentResult> enrollSpeaker(
    File audioFile, {
    required String name,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/speech/speakers'),
    );
    request.headers.addAll(_defaultHeaders);
    request.fields['name'] = name;
    request.files
        .add(await http.MultipartFile.fromPath('file', audioFile.path));
    final response = await _httpClient.send(request);
    final body = await response.stream.bytesToString();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessageFromBody(body));
    }
    return SpeakerEnrollmentResult.fromJson(_decodeApiData(body));
  }

  Future<void> deleteSpeaker(String speakerId) async {
    final response = await _httpClient.delete(
      Uri.parse('$baseUrl/speech/speakers/$speakerId'),
      headers: _defaultHeaders,
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<SpeakerFilterSettings> getSpeakerFilter() async {
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/speech/speaker-filter'),
      headers: _defaultHeaders,
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    return SpeakerFilterSettings.fromJson(_decodeApiData(response.body));
  }

  Future<SpeakerFilterSettings> updateSpeakerFilter(
    SpeakerFilterSettings settings,
  ) async {
    final response = await _httpClient.put(
      Uri.parse('$baseUrl/speech/speaker-filter'),
      headers: {
        ..._defaultHeaders,
        'Content-Type': 'application/json',
      },
      body: jsonEncode(settings.toJson()),
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    return SpeakerFilterSettings.fromJson(_decodeApiData(response.body));
  }

  Future<Map<String, dynamic>> getSpeechRealtimeDescriptor() async {
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/speech/realtime'),
      headers: _defaultHeaders,
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    return _decodeApiData(response.body);
  }

  Future<List<String>> listOpenAiSpeechModels() async {
    final response = await _httpClient.get(
      Uri.parse('$baseUrl/v1/models'),
      headers: _defaultHeaders,
    );
    if (_isUnauthorized(response)) {
      throw ClientUnauthorizedException(response.body);
    }
    _assertJsonResponse(response);
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    final items = payload['data'] as List<dynamic>? ?? const <dynamic>[];
    return items
        .whereType<Map<String, dynamic>>()
        .map((item) => item['id']?.toString() ?? '')
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
  }

  Future<String> transcribeAudio(
    File audioFile, {
    String? model,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/v1/audio/transcriptions'),
    );
    request.headers.addAll(_defaultHeaders);
    request.fields['response_format'] = 'json';
    if (model?.trim().isNotEmpty == true) {
      request.fields['model'] = model!.trim();
    }
    request.files
        .add(await http.MultipartFile.fromPath('file', audioFile.path));

    final response = await _httpClient.send(request);
    final body = await response.stream.bytesToString();

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessageFromBody(body));
    }

    final payload = jsonDecode(body) as Map<String, dynamic>;
    final text = payload['text'] as String?;
    if (text == null || text.trim().isEmpty) {
      throw Exception('ASR response missing text.');
    }
    return text;
  }

  Future<SynthesizedSpeech> synthesizeSpeech(
    String text, {
    String? model,
    String? voice,
    double speed = 1.0,
    String responseFormat = 'wav',
    bool stream = false,
  }) async {
    final input = _sanitizeSpeechInput(text);
    if (input.isEmpty) {
      throw Exception('TTS request missing speakable text.');
    }
    final response = await _httpClient.post(
      Uri.parse('$baseUrl/v1/audio/speech'),
      headers: {
        ..._defaultHeaders,
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        if (model?.trim().isNotEmpty == true) 'model': model!.trim(),
        'input': input,
        if (voice?.trim().isNotEmpty == true) 'voice': voice!.trim(),
        'speed': speed,
        'response_format': responseFormat,
        if (stream) 'stream': true,
      }),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }

    final contentType = response.headers['content-type'] ?? 'audio/wav';
    if (contentType.contains('application/json')) {
      final payload = jsonDecode(response.body) as Map<String, dynamic>;
      final data = payload['data'] as Map<String, dynamic>? ?? payload;
      final streamUrl = (data['stream_url'] as String?)?.trim();
      if (streamUrl?.isNotEmpty == true) {
        return SynthesizedSpeech(
          bytes: Uint8List(0),
          contentType: data['content_type'] as String? ?? 'audio/wav',
          streamUrl: _resolveUrl(streamUrl!),
          headers: _resourceHeaders(_resolveUrl(streamUrl)),
        );
      }
    }

    return SynthesizedSpeech(
      bytes: response.bodyBytes,
      contentType: contentType,
    );
  }

  String _resolveUrl(String value) {
    final uri = Uri.parse(value);
    final relay = appSettingsController.settings.relay;
    if (relay.enabled) {
      if (uri.userInfo.isNotEmpty ||
          uri.hasFragment ||
          (uri.hasAuthority && !uri.hasScheme)) {
        throw const RelayException('invalid_resource_url');
      }
      if (uri.hasScheme) {
        final own = Uri.parse(baseUrl);
        if (uri.origin == own.origin && uri.path.startsWith('${own.path}/')) {
          return uri.toString();
        }
        if (!['localhost', '127.0.0.1', '::1'].contains(uri.host)) {
          return uri.toString();
        }
      }
      final path = uri.path.startsWith('/') ? uri.path : '/${uri.path}';
      final target =
          Uri.parse(baseUrl + path + (uri.hasQuery ? '?${uri.query}' : ''));
      if (!target.path.startsWith('${Uri.parse(baseUrl).path}/')) {
        throw const RelayException('invalid_resource_url');
      }
      return target.toString();
    }
    if (uri.hasScheme) {
      return uri.toString();
    }
    return Uri.parse(baseUrl).resolveUri(uri).toString();
  }

  Map<String, String> _resourceHeaders(String value) {
    final target = Uri.parse(value), base = Uri.parse(baseUrl);
    return target.origin == base.origin &&
            target.path
                .startsWith('${base.path.replaceFirst(RegExp(r'/$'), '')}/')
        ? _defaultHeaders
        : const {};
  }

  Stream<Map<String, dynamic>> subscribeToAllDomainSessionEvents() async* {
    final request = http.Request(
      'GET',
      Uri.parse('$baseUrl/v2/sessions/events'),
    )..headers.addAll({..._defaultHeaders, 'Accept': 'text/event-stream'});
    final response = await _httpClient.send(request);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        _extractErrorMessageFromBody(await response.stream.bytesToString()),
      );
    }
    yield* _decodeSseResponse(response);
  }

  static String _readSseFieldValue(String value) {
    return value.trimLeft();
  }

  void _upsertProject(ProjectSummary project) {
    final current = _projectsCache?.value ?? const <ProjectSummary>[];
    final next = _mergeProjects(cached: current, incoming: [project]);
    _projectsCache = _CacheEntry(next);
  }

  void _upsertSession(
    SessionSummary session, {
    bool authoritative = false,
    bool publishFirstWork = false,
  }) {
    if (_isInternalAcceptanceSession(session) ||
        _hiddenSessionIds.contains(session.id)) {
      _purgeInternalAcceptanceSessions();
      return;
    }
    // First-work sessions become visible when their first request is accepted.
    if (isFirstWorkSessionId(session.id) &&
        !publishFirstWork &&
        peekSessionById(session.id) == null) {
      return;
    }
    final current = _visibleSessions(
      _sessionsCache?.value ?? const <SessionSummary>[],
    );
    final next = authoritative
        ? sortSessionsForDisplay([
            ...current.where((item) => item.id != session.id),
            session,
          ])
        : _mergeSessions(cached: current, incoming: [session]);
    _sessionsCache = _CacheEntry(next);
    sessionCacheRevision.value++;
    _upsertProjectSessionCache(session, authoritative: authoritative);

    ProjectSummary? project;
    for (final item in _projectsCache?.value ?? const <ProjectSummary>[]) {
      if (item.id == session.projectId) {
        project = item;
        break;
      }
    }
    if (project == null) {
      return;
    }
    _upsertProject(
      project.copyWith(
        updatedAt: session.updatedAt,
        sessionCount: next.length,
        lastSessionPreview:
            session.lastMessagePreview?.trim().isNotEmpty == true
                ? session.lastMessagePreview
                : project.lastSessionPreview,
      ),
    );
  }

  void _upsertProjectSessionCache(
    SessionSummary session, {
    bool authoritative = false,
  }) {
    if (_isInternalAcceptanceSession(session) ||
        _hiddenSessionIds.contains(session.id)) {
      _purgeInternalAcceptanceSessions();
      return;
    }
    final current = _visibleSessions(
      _projectSessionsCache[session.projectId]?.value ??
          const <SessionSummary>[],
    );
    final next = authoritative
        ? sortSessionsForDisplay([
            ...current.where((item) => item.id != session.id),
            session,
          ])
        : _mergeSessions(cached: current, incoming: [session]);
    _projectSessionsCache[session.projectId] = _CacheEntry(next);
  }

  void syncSessionSummary(
    SessionSummary session, {
    bool authoritative = false,
    bool publishFirstWork = false,
  }) {
    _upsertSession(session,
        authoritative: authoritative, publishFirstWork: publishFirstWork);
  }

  @visibleForTesting
  void debugSeedProjects(Iterable<ProjectSummary> projects) {
    _projectsCache = _CacheEntry(sortProjectsForDisplay(projects));
  }

  @visibleForTesting
  void debugSeedSessions(Iterable<SessionSummary> sessions) {
    final sorted = sortSessionsForDisplay(_visibleSessions(sessions));
    _sessionsCache = _CacheEntry(sorted);
    sessionCacheRevision.value++;
    for (final session in sorted) {
      _upsertProjectSessionCache(session);
    }
  }

  static String? _preferNonEmptyPreview(String? primary, String? fallback) {
    if (primary?.trim().isNotEmpty == true) {
      return primary;
    }
    if (fallback?.trim().isNotEmpty == true) {
      return fallback;
    }
    return null;
  }

  static List<SessionSummary> _mergeSessions({
    required Iterable<SessionSummary> cached,
    required Iterable<SessionSummary> incoming,
  }) {
    final merged = <String, SessionSummary>{};

    for (final session in cached) {
      merged[session.id] = session;
    }

    for (final session in incoming) {
      final existing = merged[session.id];
      if (existing == null || session.updatedAt.isAfter(existing.updatedAt)) {
        merged[session.id] = session.copyWith(
          appCreated: session.appCreated ?? existing?.appCreated,
          profileId: session.profileId ?? existing?.profileId,
          profileName: session.profileName ?? existing?.profileName,
        );
        continue;
      }

      if (session.updatedAt.isAtSameMomentAs(existing.updatedAt)) {
        merged[session.id] = session.copyWith(
          appCreated: session.appCreated ?? existing.appCreated,
          unreadCount: max(session.unreadCount, existing.unreadCount),
          lastMessagePreview: _preferNonEmptyPreview(
            session.lastMessagePreview,
            existing.lastMessagePreview,
          ),
          pendingApproval: session.pendingApproval ??
              (session.status == SessionStatus.awaitingApproval
                  ? existing.pendingApproval
                  : null),
          profileId: session.profileId ?? existing.profileId,
          profileName: session.profileName ?? existing.profileName,
        );
      } else if (session.appCreated != null) {
        merged[session.id] = existing.copyWith(appCreated: session.appCreated);
      }
    }

    final sorted = merged.values.toList()
      ..sort((left, right) => right.updatedAt.compareTo(left.updatedAt));
    return sorted;
  }

  static List<ProjectSummary> _mergeProjects({
    required Iterable<ProjectSummary> cached,
    required Iterable<ProjectSummary> incoming,
  }) {
    final merged = <String, ProjectSummary>{};

    for (final project in cached) {
      merged[project.id] = project;
    }

    for (final project in incoming) {
      final existing = merged[project.id];
      if (existing == null || project.updatedAt.isAfter(existing.updatedAt)) {
        merged[project.id] = project;
        continue;
      }

      if (project.updatedAt.isAtSameMomentAs(existing.updatedAt)) {
        merged[project.id] = project.copyWith(
          sessionCount: max(project.sessionCount, existing.sessionCount),
          lastSessionPreview: _preferNonEmptyPreview(
            project.lastSessionPreview,
            existing.lastSessionPreview,
          ),
          gitBranch: project.gitBranch ?? existing.gitBranch,
          gitStatus: project.gitStatus ?? existing.gitStatus,
        );
      }
    }

    return sortProjectsForDisplay(merged.values);
  }

  static bool isAbsoluteFilePath(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return false;
    }

    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.scheme.eq('file')) {
      return true;
    }

    return trimmed.startsWith('/') ||
        trimmed.startsWith(r'\\') ||
        RegExp(r'^[A-Za-z]:[\\/]').hasMatch(trimmed);
  }

  static bool isSupportedImagePath(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return false;
    }

    final uri = Uri.tryParse(trimmed);
    if (uri != null &&
        uri.hasScheme &&
        !uri.scheme.eq('http') &&
        !uri.scheme.eq('https') &&
        !uri.scheme.eq('file')) {
      return false;
    }

    final normalizedPath =
        uri != null && uri.hasScheme ? uri.path : trimmed.split('?').first;
    return RegExp(
      r'\.(png|jpe?g|gif|webp|bmp|svg|mp4)$',
      caseSensitive: false,
    ).hasMatch(normalizedPath);
  }

  static String _guessContentType(String path) {
    final normalized = path.toLowerCase();
    if (normalized.endsWith('.png')) {
      return 'image/png';
    }
    if (normalized.endsWith('.jpg') || normalized.endsWith('.jpeg')) {
      return 'image/jpeg';
    }
    if (normalized.endsWith('.gif')) {
      return 'image/gif';
    }
    if (normalized.endsWith('.webp')) {
      return 'image/webp';
    }
    if (normalized.endsWith('.bmp')) {
      return 'image/bmp';
    }
    if (normalized.endsWith('.svg')) {
      return 'image/svg+xml';
    }
    if (normalized.endsWith('.mp4')) {
      return 'video/mp4';
    }
    return 'application/octet-stream';
  }

  static String _sanitizeSpeechInput(String value) {
    final buffer = StringBuffer();
    var previousWasWhitespace = false;

    for (final rune in value.runes) {
      if (_isEmojiLikeRune(rune)) {
        continue;
      }
      final character = _normalizeSpeechRune(rune);
      if (character.trim().isEmpty) {
        if (!previousWasWhitespace && buffer.isNotEmpty) {
          buffer.write(' ');
          previousWasWhitespace = true;
        }
        continue;
      }
      buffer.write(character);
      previousWasWhitespace = false;
    }

    return buffer.toString().trim();
  }

  static String _normalizeSpeechRune(int rune) {
    return switch (rune) {
      0x2018 || 0x2019 || 0x201A || 0x201B => "'",
      0x201C || 0x201D || 0x201E || 0x201F => '"',
      0x300C || 0x300D || 0x300E || 0x300F => '"',
      0x301D || 0x301E || 0x301F => '"',
      _ => String.fromCharCode(rune),
    };
  }

  static bool _isEmojiLikeRune(int rune) {
    return rune == 0x00A9 ||
        rune == 0x00AE ||
        rune == 0x200D ||
        rune == 0x203C ||
        rune == 0x2049 ||
        rune == 0x2122 ||
        rune == 0x2139 ||
        (rune >= 0x2194 && rune <= 0x21AA) ||
        (rune >= 0x231A && rune <= 0x231B) ||
        rune == 0x2328 ||
        rune == 0x23CF ||
        (rune >= 0x23E9 && rune <= 0x23F3) ||
        (rune >= 0x23F8 && rune <= 0x23FA) ||
        rune == 0x24C2 ||
        (rune >= 0x25AA && rune <= 0x25AB) ||
        rune == 0x25B6 ||
        rune == 0x25C0 ||
        (rune >= 0x25FB && rune <= 0x25FE) ||
        (rune >= 0x2600 && rune <= 0x27BF) ||
        (rune >= 0x2934 && rune <= 0x2935) ||
        (rune >= 0x2B05 && rune <= 0x2B55) ||
        rune == 0x3030 ||
        rune == 0x303D ||
        rune == 0x3297 ||
        rune == 0x3299 ||
        (rune >= 0xFE00 && rune <= 0xFE0F) ||
        (rune >= 0x1F000 && rune <= 0x1FAFF);
  }
}

class _CacheEntry<T> {
  _CacheEntry(this.value) : _createdAt = DateTime.now();

  final T value;
  final DateTime _createdAt;

  static const _ttl = Duration(seconds: 15);

  bool get isFresh => DateTime.now().difference(_createdAt) < _ttl;
}

final bridgeClient = BridgeClient(outboxStore: createOutboxStore());

class _BridgeOutboxTransport implements OutboxTransport {
  const _BridgeOutboxTransport(this.client);

  final BridgeClient client;

  @override
  Future<String> discoverLogEpoch(String scope, String sessionId) async {
    try {
      return await _request(scope, () async {
        final state = await client.getAgUiSessionState(sessionId, limit: 1);
        if (!state.hasDurableSessionEvents || state.agUiCursor == null) {
          throw const OutboxRejected(
              'This project device does not support sending from the outbox.');
        }
        return AgUiCursor.parse(state.agUiCursor).epoch;
      });
    } on SessionAccessException catch (error) {
      throw OutboxRejected(error.message, authorization: true);
    }
  }

  void _checkScope(String scope) {
    if (scope != client._outboxScope) {
      throw StateError('Bridge connection changed');
    }
  }

  Future<T> _request<T>(
    String scope,
    Future<T> Function() operation, {
    bool attachment = false,
  }) async {
    _checkScope(scope);
    final revision = client.connectionRevision;
    try {
      final result = await operation().timeout(const Duration(seconds: 35));
      _checkScope(scope);
      if (revision != client.connectionRevision) {
        throw StateError('Bridge connection changed');
      }
      return result;
    } on SessionCommandHttpException catch (error) {
      if (!attachment && error.statusCode == 412) {
        throw OutboxCommandUnresolved(error.message);
      }
      if (!error.outcomeUnknown || (attachment && error.statusCode == 500)) {
        throw OutboxRejected(error.message,
            authorization: error.statusCode == 401 || error.statusCode == 403,
            attachmentIds: error.attachmentIds);
      }
      rethrow;
    }
  }

  @override
  Future<OutboxUpload> upload(
    String scope,
    String sessionId,
    OutboxAttachment attachment,
    Uint8List bytes,
  ) async {
    final result = await _request(
        scope,
        () => client._uploadAttachment(
            http.MultipartFile.fromBytes('file', bytes,
                filename: attachment.fileName),
            sessionId: sessionId),
        attachment: true);
    return (
      claim: result.uploadClaim,
      attachment: DomainAttachment(
        id: result.id,
        kind: attachment.isImage ? 'image' : 'file',
        fileName:
            result.fileName.isEmpty ? attachment.fileName : result.fileName,
        contentType: result.contentType,
        sizeBytes: result.sizeBytes,
        url: BridgeClient.isScopedUpload(result.id)
            ? result.url
            : result.localPath.isNotEmpty
                ? result.localPath
                : result.absoluteUrl.isNotEmpty
                    ? result.absoluteUrl
                    : result.url,
        attachmentId: attachment.id,
        label: attachment.label,
      )
    );
  }

  @override
  Future<void> submit(
    String scope,
    String sessionId,
    Map<String, dynamic> command,
  ) async {
    await _request(
        scope, () => client._postSessionEnvelope(sessionId, command));
  }

  @override
  Future<bool> hasReceipt(
      String scope, String sessionId, String commandId) async {
    final result = await _request(
        scope, () => client.getSessionCommandResult(sessionId, commandId));
    return result != null;
  }

  @override
  Future<DomainQueuedTurn?> withdraw(
      String scope, String sessionId, Map<String, dynamic> command,
      {required bool lookupOnly}) async {
    final result = await _request(
        scope,
        () => lookupOnly
            ? client.getSessionCommandResult(
                sessionId, command['command_id'] as String)
            : client._postSessionEnvelope(sessionId, command));
    if (result == null) return null;
    if (result['status'] == 'claimed') {
      throw const OutboxRejected('The task was already taken from the queue');
    }
    final item = result['queued_turn'];
    if (result['status'] != 'withdrawn' || item is! Map<String, dynamic>) {
      throw const FormatException('Invalid queue withdrawal receipt');
    }
    return DomainQueuedTurn.fromJson(item);
  }
}

class SynthesizedSpeech {
  const SynthesizedSpeech({
    required this.bytes,
    required this.contentType,
    this.streamUrl,
    this.headers = const {},
  });

  final Uint8List bytes;
  final String contentType;
  final String? streamUrl;
  final Map<String, String> headers;

  bool get isStreaming => streamUrl?.isNotEmpty == true;
}

class BridgeFileResponse {
  const BridgeFileResponse({
    required this.bytes,
    required this.contentType,
  });

  final Uint8List bytes;
  final String contentType;
}

class BridgeUploadResponse {
  const BridgeUploadResponse({
    required this.id,
    required this.fileName,
    required this.contentType,
    required this.sizeBytes,
    required this.url,
    required this.absoluteUrl,
    this.localPath = '',
    this.uploadClaim,
  });

  factory BridgeUploadResponse.fromJson(Map<String, dynamic> json) {
    return BridgeUploadResponse(
      id: json['id'] as String? ?? '',
      fileName: json['file_name'] as String? ?? '',
      contentType: json['content_type'] as String? ?? '',
      sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
      url: json['url'] as String? ?? '',
      absoluteUrl: json['absolute_url'] as String? ?? '',
      localPath: json['local_path'] as String? ?? '',
      uploadClaim: json['upload_claim'] as String?,
    );
  }

  final String id;
  final String fileName;
  final String contentType;
  final int sizeBytes;
  final String url;
  final String absoluteUrl;
  final String localPath;
  final String? uploadClaim;
}

class SessionCommandHttpException implements Exception {
  const SessionCommandHttpException(this.statusCode, this.message,
      {this.attachmentIds = const []});
  final int statusCode;
  final String message;
  final List<String> attachmentIds;

  bool get outcomeUnknown =>
      (statusCode >= 500 && statusCode != 501) ||
      statusCode == 408 ||
      statusCode == 429;

  @override
  String toString() => message;
}

class SessionAccessException implements Exception {
  const SessionAccessException(this.statusCode, this.message);
  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

class SessionCursorExpired implements Exception {
  const SessionCursorExpired(this.message);
  final String message;

  @override
  String toString() => message;
}

class ClientUnauthorizedException implements Exception {
  factory ClientUnauthorizedException(String rawBody) {
    return ClientUnauthorizedException._(
      BridgeClient._extractErrorMessageFromBody(rawBody),
    );
  }
  const ClientUnauthorizedException._(this.message);
  final String message;

  @override
  String toString() => message;
}

extension on String {
  bool eq(String other) => toLowerCase() == other;
}
