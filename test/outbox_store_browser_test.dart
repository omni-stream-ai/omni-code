@TestOn('browser')
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:omni_code/src/services/session_outbox/outbox_store_web.dart';
import 'package:uuid/uuid.dart';

void main() {
  test('IndexedDB keeps manifest and blobs across separate connections',
      () async {
    final databaseName = 'session-outbox-test-${const Uuid().v4()}';
    final first = BrowserOutboxStore(databaseName: databaseName);
    final second = BrowserOutboxStore(databaseName: databaseName);
    final manifest = <String, dynamic>{'id': 'message', 'revision': 0};

    await first.create('scope', 'message', manifest, {
      'photo': Uint8List.fromList([1, 23, 255]),
    });
    expect(await second.load('other-scope'), isEmpty);
    expect(await second.load('scope'), [manifest]);
    expect(await second.readBlob('scope', 'message', 'photo'), [1, 23, 255]);

    final writes = await Future.wait([
      first.replace('scope', 'message', 0, {...manifest, 'revision': 1}),
      second.replace('scope', 'message', 0, {...manifest, 'revision': 1}),
    ]);
    expect(writes.where((written) => written), hasLength(1));

    expect(await first.remove('scope', 'message', 0), isFalse);
    expect(await second.remove('scope', 'message', 1), isTrue);
    expect(await first.load('scope'), isEmpty);
    await expectLater(
        first.readBlob('scope', 'message', 'photo'), throwsStateError);
  });

  test('a duplicate message aborts attachment writes', () async {
    final store = BrowserOutboxStore(
        databaseName: 'session-outbox-test-${const Uuid().v4()}');
    await store.create('scope', 'message', {'revision': 0}, {});
    await expectLater(
      store.create('scope', 'message', {
        'revision': 1
      }, {
        'extra': Uint8List.fromList([9]),
      }),
      throwsStateError,
    );
    expect(await store.load('scope'), [
      {'revision': 0}
    ]);
    await expectLater(
        store.readBlob('scope', 'message', 'extra'), throwsStateError);
  });

  test('compare and swap publishes recovered draft blobs together', () async {
    final name = 'session-outbox-test-${const Uuid().v4()}';
    final writer = BrowserOutboxStore(databaseName: name);
    final reader = BrowserOutboxStore(databaseName: name);
    final manifest = {
      'revision': 0,
      'phase': 'draft',
      'session_id': 'session-1'
    };
    await writer.create('scope', 'draft', manifest, {});
    await expectLater(reader.create('scope', 'competing-draft', manifest, {}),
        throwsStateError);
    expect(
        await writer.replace('scope', 'draft', 0, {
          ...manifest,
          'revision': 1,
          'applied_withdrawals': ['withdrawal'],
        }, blobs: {
          'photo': Uint8List.fromList([6, 21])
        }),
        isTrue);
    expect(
        await reader.replace('scope', 'draft', 0, {
          'revision': 2
        }, blobs: {
          'wrong': Uint8List.fromList([0])
        }),
        isFalse);
    expect((await reader.load('scope')).single['applied_withdrawals'],
        ['withdrawal']);
    expect(await reader.readBlob('scope', 'draft', 'photo'), [6, 21]);
    await expectLater(
        reader.readBlob('scope', 'draft', 'wrong'), throwsStateError);
  });
}
