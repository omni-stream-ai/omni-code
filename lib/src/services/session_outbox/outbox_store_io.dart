import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'outbox_store.dart';

OutboxStore createPlatformOutboxStore() => FileOutboxStore();

class FileOutboxStore implements OutboxStore {
  FileOutboxStore({Directory? directory}) : _directory = directory;
  final Directory? _directory;

  static final _safeComponent = RegExp(r'^[0-9A-Za-z_-]+$');
  static final _locks = <String, Future<void>>{};

  String _component(String value) {
    if (!_safeComponent.hasMatch(value)) {
      throw ArgumentError('Invalid outbox storage identifier');
    }
    return value;
  }

  Future<Directory> _scopeDirectory(String scope) async {
    final root = _directory ??
        Directory(
            '${(await getApplicationSupportDirectory()).path}/session-outbox');
    return Directory('${root.path}/${_component(scope)}');
  }

  Future<T> _withLock<T>(
      Directory directory, Future<T> Function() operation) async {
    // Native file locks cover other processes. Serialize within this process as
    // well, since POSIX locks are process scoped.
    await directory.create(recursive: true);
    final predecessor = _locks[directory.path] ?? Future<void>.value();
    final result = predecessor.then((_) async {
      final file =
          await File('${directory.path}/.lock').open(mode: FileMode.append);
      try {
        await file.lock(FileLock.blockingExclusive);
        return await operation();
      } finally {
        await file.close();
      }
    });
    final tail =
        result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    _locks[directory.path] = tail;
    try {
      return await result;
    } finally {
      if (identical(_locks[directory.path], tail)) {
        _locks.remove(directory.path);
      }
    }
  }

  File _manifest(Directory parent, String id) =>
      File('${parent.path}/${_component(id)}/message.json');

  Future<Map<String, dynamic>> _read(File file) async =>
      jsonDecode(await file.readAsString()) as Map<String, dynamic>;

  Future<void> _publish(File file, Map<String, dynamic> record) async {
    final temporary = File('${file.path}.${const Uuid().v4()}.tmp');
    try {
      await temporary.writeAsString(jsonEncode(record), flush: true);
      await temporary.rename(file.path);
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
  }

  Future<void> _writeBlobs(File manifest, Map<String, Uint8List> blobs) async {
    for (final blob in blobs.entries) {
      final path = '${manifest.parent.path}/${_component(blob.key)}.blob';
      if (await File(path).exists()) continue;
      final temporary = File('$path.tmp');
      try {
        await temporary.writeAsBytes(blob.value, flush: true);
        await temporary.rename(path);
      } finally {
        if (await temporary.exists()) await temporary.delete();
      }
    }
  }

  @override
  Future<List<Map<String, dynamic>>> load(String scope) async {
    final directory = await _scopeDirectory(scope);
    return _withLock(directory, () async {
      final records = <Map<String, dynamic>>[];
      await for (final item in directory.list(followLinks: false)) {
        if (item is! Directory) continue;
        final manifest = File('${item.path}/message.json');
        if (await manifest.exists()) {
          records.add(await _read(manifest));
        } else {
          // A process stopped before publishing or after removing its manifest.
          await item.delete(recursive: true);
        }
      }
      return records;
    });
  }

  @override
  Future<void> create(String scope, String id, Map<String, dynamic> record,
      Map<String, Uint8List> blobs) async {
    final directory = await _scopeDirectory(scope);
    await _withLock(directory, () async {
      final file = _manifest(directory, id);
      if (await file.exists()) {
        throw StateError('Outbox message already exists');
      }
      if (record['phase'] == 'draft') {
        await for (final item in directory.list(followLinks: false)) {
          if (item is! Directory) continue;
          final manifest = File('${item.path}/message.json');
          if (!await manifest.exists()) continue;
          final existing = await _read(manifest);
          if (existing['phase'] == 'draft' &&
              existing['session_id'] == record['session_id']) {
            throw StateError('A saved draft already exists in this session');
          }
        }
      }
      await file.parent.create(recursive: true);
      await _writeBlobs(file, blobs);
      await _publish(file, record);
    });
  }

  @override
  Future<bool> replace(
      String scope, String id, int revision, Map<String, dynamic> record,
      {Map<String, Uint8List> blobs = const {}}) async {
    final directory = await _scopeDirectory(scope);
    return _withLock(directory, () async {
      final file = _manifest(directory, id);
      if (!await file.exists() || (await _read(file))['revision'] != revision) {
        return false;
      }
      await _writeBlobs(file, blobs);
      await _publish(file, record);
      return true;
    });
  }

  @override
  Future<bool> remove(String scope, String id, int revision) async {
    final directory = await _scopeDirectory(scope);
    return _withLock(directory, () async {
      final file = _manifest(directory, id);
      if (!await file.exists() || (await _read(file))['revision'] != revision) {
        return false;
      }
      await file.delete();
      await file.parent.delete(recursive: true);
      return true;
    });
  }

  @override
  Future<Uint8List> readBlob(String scope, String id, String blobId) async {
    final file = _manifest(await _scopeDirectory(scope), id);
    return File('${file.parent.path}/${_component(blobId)}.blob').readAsBytes();
  }
}
