abstract class BridgeRealtimeSocket {
  Stream<dynamic> get messages;
  void add(dynamic data);
  Future<void> close();
}

typedef BridgeRealtimeWebSocketConnector = Future<BridgeRealtimeSocket>
    Function(
  Uri uri, {
  Map<String, dynamic>? headers,
});
