import 'dart:typed_data';

import 'outbox_store_stub.dart'
    if (dart.library.io) 'outbox_store_io.dart'
    if (dart.library.js_interop) 'outbox_store_web.dart' as platform;

abstract interface class OutboxStore {
  Future<List<Map<String, dynamic>>> load(String scope);

  /// Publishes the manifest after its blobs are available. Draft manifests are
  /// unique per session in the scope, including across app windows.
  Future<void> create(String scope, String id, Map<String, dynamic> record,
      Map<String, Uint8List> blobs);

  /// Compare and swap against another window using the same store.
  Future<bool> replace(
      String scope, String id, int revision, Map<String, dynamic> record,
      {Map<String, Uint8List> blobs = const {}});

  Future<bool> remove(String scope, String id, int revision);

  Future<Uint8List> readBlob(String scope, String id, String blobId);
}

OutboxStore createOutboxStore() => platform.createPlatformOutboxStore();
