const bridgeClientProtocol = 1;
const bridgeClientProtocolHeader = 'x-omni-client-protocol';

class BridgeCompatibility {
  const BridgeCompatibility({
    required this.version,
    this.minimumProtocol,
    this.maximumProtocol,
  });

  final String version;
  final int? minimumProtocol;
  final int? maximumProtocol;

  bool get isIncompatible =>
      (minimumProtocol != null && bridgeClientProtocol < minimumProtocol!) ||
      (maximumProtocol != null && bridgeClientProtocol > maximumProtocol!);

  factory BridgeCompatibility.fromJson(Map<String, dynamic> json) {
    return BridgeCompatibility(
      version: (json['version'] as String?)?.trim() ?? '',
      minimumProtocol: json['min_client_protocol'] as int?,
      maximumProtocol: json['max_client_protocol'] as int?,
    );
  }
}

class BridgeProtocolException implements Exception {
  const BridgeProtocolException(this.compatibility);

  final BridgeCompatibility compatibility;

  @override
  String toString() =>
      'Bridge ${compatibility.version} and this client use incompatible protocols. Update to continue.';
}
