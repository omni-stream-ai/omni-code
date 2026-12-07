import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'outbox_store.dart';

OutboxStore createPlatformOutboxStore() => BrowserOutboxStore();

class BrowserOutboxStore implements OutboxStore {
  BrowserOutboxStore({this.databaseName = 'omni-code-session-outbox'});

  final String databaseName;
  late final Future<web.IDBDatabase> _database = _open();

  Future<web.IDBDatabase> _open() async {
    final request = web.window.indexedDB.open(databaseName, 1);
    request.onupgradeneeded = ((web.Event _) {
      final database = request.result as web.IDBDatabase;
      database.createObjectStore('messages');
      database.createObjectStore('blobs');
    }).toJS;
    return await _result(request) as web.IDBDatabase;
  }

  String _key(String scope, String id) => '$scope/$id';

  String _error(web.DOMException? exception) =>
      exception?.message ?? 'IndexedDB operation failed';

  Future<JSAny?> _result(web.IDBRequest request) {
    final completion = Completer<JSAny?>();
    request.onsuccess = ((web.Event _) {
      completion.complete(request.result);
    }).toJS;
    request.onerror = ((web.Event _) {
      completion.completeError(StateError(_error(request.error)));
    }).toJS;
    return completion.future;
  }

  Future<T> _transaction<T>(
    List<String> stores,
    String mode,
    Future<T> Function(web.IDBTransaction) action,
  ) async {
    final transaction = (await _database).transaction(
      stores.map((store) => store.toJS).toList().toJS,
      mode,
    );
    final completion = Completer<void>();
    transaction.oncomplete = ((web.Event _) => completion.complete()).toJS;
    transaction.onabort = ((web.Event _) =>
        completion.completeError(StateError(_error(transaction.error)))).toJS;
    late T value;
    try {
      await Future.wait<void>([
        completion.future,
        action(transaction).then<void>((result) => value = result),
      ], eagerError: true);
      return value;
    } catch (_) {
      try {
        transaction.abort();
      } catch (_) {
        // The browser may already have ended the transaction.
      }
      rethrow;
    }
  }

  @override
  Future<List<Map<String, dynamic>>> load(String scope) =>
      _transaction(['messages'], 'readonly', (transaction) async {
        final range =
            web.IDBKeyRange.bound('$scope/'.toJS, '$scope/\uffff'.toJS);
        final result =
            await _result(transaction.objectStore('messages').getAll(range))
                as JSArray;
        return [
          for (final item in result.toDart)
            jsonDecode((item as JSString).toDart) as Map<String, dynamic>,
        ];
      });

  @override
  Future<void> create(String scope, String id, Map<String, dynamic> record,
          Map<String, Uint8List> blobs) =>
      _transaction(['messages', 'blobs'], 'readwrite', (transaction) async {
        final key = _key(scope, id);
        final messages = transaction.objectStore('messages');
        if (record['phase'] == 'draft') {
          final range =
              web.IDBKeyRange.bound('$scope/'.toJS, '$scope/\uffff'.toJS);
          final existing = await _result(messages.getAll(range)) as JSArray;
          for (final raw in existing.toDart) {
            final draft =
                jsonDecode((raw as JSString).toDart) as Map<String, dynamic>;
            if (draft['phase'] == 'draft' &&
                draft['session_id'] == record['session_id']) {
              throw StateError('A saved draft already exists in this session');
            }
          }
        }
        final files = transaction.objectStore('blobs');
        await Future.wait([
          _result(messages.add(jsonEncode(record).toJS, key.toJS)),
          for (final blob in blobs.entries)
            _result(files.add(blob.value.toJS, '$key/${blob.key}'.toJS)),
        ]);
      });

  @override
  Future<bool> replace(
          String scope, String id, int revision, Map<String, dynamic> record,
          {Map<String, Uint8List> blobs = const {}}) =>
      _transaction(['messages', if (blobs.isNotEmpty) 'blobs'], 'readwrite',
          (transaction) async {
        final key = _key(scope, id);
        final store = transaction.objectStore('messages');
        final current = await _result(store.get(key.toJS)) as JSString?;
        if (current == null ||
            jsonDecode(current.toDart)['revision'] != revision) {
          return false;
        }
        await Future.wait([
          _result(store.put(jsonEncode(record).toJS, key.toJS)),
          for (final blob in blobs.entries)
            _result(transaction
                .objectStore('blobs')
                .put(blob.value.toJS, '$key/${blob.key}'.toJS)),
        ]);
        return true;
      });

  @override
  Future<bool> remove(String scope, String id, int revision) =>
      _transaction(['messages', 'blobs'], 'readwrite', (transaction) async {
        final key = _key(scope, id);
        final store = transaction.objectStore('messages');
        final current = await _result(store.get(key.toJS)) as JSString?;
        if (current == null ||
            jsonDecode(current.toDart)['revision'] != revision) {
          return false;
        }
        await Future.wait([
          _result(store.delete(key.toJS)),
          _result(transaction
              .objectStore('blobs')
              .delete(web.IDBKeyRange.bound('$key/'.toJS, '$key/\uffff'.toJS))),
        ]);
        return true;
      });

  @override
  Future<Uint8List> readBlob(String scope, String id, String blobId) =>
      _transaction(['blobs'], 'readonly', (transaction) async {
        final result = await _result(transaction
            .objectStore('blobs')
            .get('${_key(scope, id)}/$blobId'.toJS)) as JSUint8Array?;
        if (result == null) {
          throw StateError('Outbox attachment no longer exists');
        }
        return result.toDart;
      });
}
