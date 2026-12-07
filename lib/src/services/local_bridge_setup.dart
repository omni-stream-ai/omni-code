import 'local_bridge_setup_stub.dart'
    if (dart.library.io) 'local_bridge_setup_io.dart' as platform;

enum LocalBridgeSetupStage {
  checking,
  downloading,
  installing,
  configuringStartup,
  starting,
  authorizing,
}

class LocalBridgeSetupProgress {
  const LocalBridgeSetupProgress(this.stage, {this.fraction});

  final LocalBridgeSetupStage stage;
  final double? fraction;
}

class LocalBridgeSetupResult {
  const LocalBridgeSetupResult({required this.url, required this.token});

  final String url;
  final String token;
}

const localBridgeMinimumVersion = '0.8.0-beta.4';

enum LocalBridgeSetupFailure {
  unsupportedPlatform,
  existingBridge,
  noCompatibleRelease,
  versionCheckFailed,
  versionTooOld,
  workspaceAgentUnavailable,
  downloadFailed,
  verificationFailed,
  installFailed,
  startupFailed,
  authorizationFailed,
  busy,
}

class LocalBridgeSetupException implements Exception {
  const LocalBridgeSetupException(this.failure, {this.diagnostic});

  final LocalBridgeSetupFailure failure;
  final String? diagnostic;

  @override
  String toString() => 'Local Bridge setup: ${failure.name}';
}

abstract class LocalBridgeSetupService {
  bool get isSupported;

  Future<LocalBridgeSetupResult> installAndStart({
    required String clientId,
    required void Function(LocalBridgeSetupProgress) onProgress,
  });
}

LocalBridgeSetupService createLocalBridgeSetupService() =>
    platform.createLocalBridgeSetupService();

abstract interface class LocalDeviceAccess {
  Future<List<String>> localNetworkAddresses();
  Future<void> changeGrant(String requestId, DirectGrantAction action);
  Future<List<Map<String, dynamic>>> listDevices();
  Future<void> decide(String requestId, {required bool allow});
}

enum DirectGrantAction { enable, disable, remove }

abstract interface class LocalRelayAccess {
  Future<Map<String, dynamic>> relayHostStatus();
  Future<Map<String, dynamic>> relayDevices(String service);
  Future<void> manageRelayDevice(String service, String action, String target);
}

Future<List<Map<String, dynamic>>> relayAccessRows(
    LocalRelayAccess access) async {
  final host = await access.relayHostStatus();
  final service = host['service_id'] as String?;
  if (service == null) return [];
  final response = await access.relayDevices(service);
  final rows = <Map<String, dynamic>>[];
  for (final entry in response['clients'] as List) {
    final id = entry['id'] as String;
    if (entry['grant_state'] == null) continue;
    final state = entry['grant_state'] == 'revoked'
        ? 'revoked'
        : entry['service_banned'] == 1 || entry['banned'] == 1
            ? 'disabled'
            : entry['grant_state'];
    if (!const {'pending', 'allowed', 'approved', 'disabled', 'revoked'}
        .contains(state)) continue;
    rows.add({
      'service_id': service,
      'service_name': host['name'] ?? service,
      'client_id': id,
      'globally_banned': entry['banned'] == 1,
      'service_banned': entry['service_banned'] == 1,
      'has_grant': const {'allowed', 'approved'}.contains(entry['grant_state']),
      'request_id': 'relay:$service:$id',
      'device_name': entry['name'],
      'device_kind': entry['device_kind'],
      'status': state == 'allowed' ? 'approved' : state
    });
  }
  return rows;
}

LocalRelayAccess? localRelayAccess() {
  final service = createLocalBridgeSetupService();
  return service.isSupported && service is LocalRelayAccess
      ? service as LocalRelayAccess
      : null;
}

LocalDeviceAccess? localDeviceAccess() {
  final service = createLocalBridgeSetupService();
  return service.isSupported && service is LocalDeviceAccess
      ? service as LocalDeviceAccess
      : null;
}
