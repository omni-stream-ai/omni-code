import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:omni_code/src/models.dart';
import 'package:omni_code/src/services/session_outbox/outbox_store_io.dart';
import 'package:omni_code/src/services/session_outbox/session_outbox.dart';

void main() {
  const scope = 'machine-and-account';
  late Directory dir;
  late FileOutboxStore store;
  late _Transport transport;
  late SessionOutbox outbox;

  SessionOutbox open() => SessionOutbox(
        store: FileOutboxStore(directory: dir),
        transport: transport,
        retryDelay: const Duration(days: 1),
      );

  Future<void> reopen() async {
    outbox.dispose();
    outbox = open();
    await outbox.bind(scope);
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('session-outbox-test');
    store = FileOutboxStore(directory: dir);
    transport = _Transport();
    outbox = open();
    await outbox.bind(scope);
  });

  tearDown(() async {
    outbox.dispose();
    await dir.delete(recursive: true);
  });

  test('keeps a successful upload and retries only the failed attachment',
      () async {
    final secondUpload = Completer<DomainAttachment>();
    transport.uploadResponses['second'] = () => secondUpload.future;
    await outbox.add(
        _message(['first', 'second']), _files(['first', 'second']));
    await _until(() =>
        outbox.forSession('session').single.attachments.first.uploaded != null);
    secondUpload
        .completeError(const OutboxRejected('second image was rejected'));
    await _until(() => outbox.forSession('session').single.isFailed);
    expect(transport.commands, isEmpty);
    expect(outbox.forSession('session').single.attachments.last.error,
        'second image was rejected');

    await reopen();
    expect(
        await outbox.readAttachment('message', 'second'), orderedEquals([6]));
    transport.uploadResponses.remove('second');
    await Future.wait([outbox.retry('message'), outbox.retry('message')]);
    await _until(() =>
        outbox.forSession('session').single.phase == OutboxPhase.accepted);

    expect(transport.uploads.take(2), unorderedEquals(['first', 'second']));
    expect(transport.uploads.last, 'second');
    final payload = transport.commands.single['payload'] as Map;
    expect(payload['content'], '检查 [Image1] 再看 [Image2]');
    expect((payload['attachments'] as List).map((item) => item['id']),
        ['upload-first', 'upload-second']);
    await outbox.confirmVisible('message');
    expect(await store.load(scope), isEmpty);
  });

  test('a cold offline send survives restart and negotiates before uploading',
      () async {
    var checked = 0;
    transport.lookupLogEpoch = () async {
      checked++;
      throw const SocketException('offline');
    };
    await outbox.add(_message(['first']), _files(['first']));
    await _until(() => checked == 1);
    expect(outbox.forSession('session').single.canWithdraw, isTrue);
    expect(transport.uploads, isEmpty);
    expect(transport.commands, isEmpty);
    expect((await store.load(scope)).single['phase'], 'pending');

    transport.lookupLogEpoch = () async => 'restored-log-epoch';
    await reopen();
    await _until(() =>
        outbox.forSession('session').single.phase == OutboxPhase.accepted);
    expect(transport.uploads, ['first']);
    expect(transport.commands.single['log_epoch'], 'restored-log-epoch');
    expect(transport.commands.single['command_id'], 'command');
  });

  test('an earlier frozen command without a log epoch is only queried',
      () async {
    final original = _message([]);
    final frozen = original.next(
        phase: OutboxPhase.submitting,
        frozenCommand: original.prepareCommand());
    await store.create(scope, frozen.id, frozen.toJson(), {});
    await reopen();
    await _until(() =>
        outbox.forSession('session').single.phase ==
        OutboxPhase.needsReconciliation);
    expect(transport.lookups, ['command']);
    expect(transport.commands, isEmpty);
  });

  test('removing an in-flight upload sends remaining content without waiting',
      () async {
    final secondUpload = Completer<DomainAttachment>();
    transport.uploadResponses['second'] = () => secondUpload.future;
    await outbox.add(
        _message(['first', 'second']), _files(['first', 'second']));
    await _until(() => transport.uploads.length == 2);
    await outbox.removeAttachment('message', 'second');
    await _until(() =>
        outbox.forSession('session').single.phase == OutboxPhase.accepted);

    secondUpload.complete(_uploaded('second'));
    await _until(() => !outbox.isUploading('message', 'second'));
    final payload = transport.commands.single['payload'] as Map;
    expect((payload['attachments'] as List).single['id'], 'upload-first');
    expect(
        (payload['body_parts'] as List)
            .whereType<Map>()
            .map((p) => p['attachment_id'])
            .whereType<String>(),
        ['first']);
    expect(outbox.forSession('session').single.attachments.single.id, 'first');
  });

  for (final remove in [false, true]) {
    test(
        'expired upload invalidates one attachment and can be removed ($remove)',
        () async {
      transport.uploadClaims.addAll({'first': 'claim-first', 'second': 'old'});
      transport.submitResponse = () async {
        throw const OutboxRejected('Attachment expired',
            attachmentIds: ['second']);
      };
      await outbox.add(
          _message(['first', 'second']), _files(['first', 'second']));
      await _until(() =>
          outbox.forSession('session').single.phase == OutboxPhase.rejected);
      await reopen();
      final failed = outbox.forSession('session').single;
      expect(failed.attachments.first.uploadClaim, 'claim-first');
      expect(failed.attachments.last.uploaded, isNull);
      expect(failed.attachments.last.uploadClaim, isNull);
      expect(failed.attachments.last.error, 'Attachment expired');
      final original = transport.commands.single;
      expect(original['upload_claims'],
          {'upload-first': 'claim-first', 'upload-second': 'old'});
      expect(jsonEncode(original['payload']), isNot(contains('claim-first')));

      transport.submitResponse = null;
      transport.uploadClaims['second'] = 'new';
      if (remove) {
        await outbox.removeAttachment('message', 'second');
      } else {
        await outbox.retry('message');
      }
      await _until(() =>
          outbox.forSession('session').single.phase == OutboxPhase.accepted);
      final retried = transport.commands.last;
      expect(retried['command_id'], isNot(original['command_id']));
      expect((retried['payload'] as Map)['message_id'], 'message');
      expect(retried['upload_claims'],
          {'upload-first': 'claim-first', if (!remove) 'upload-second': 'new'});
      expect(transport.uploads.where((id) => id == 'first'), hasLength(1));
      expect(transport.uploads.where((id) => id == 'second'),
          hasLength(remove ? 1 : 2));
    });
  }

  test('removing the only attachment atomically cancels an empty message',
      () async {
    final upload = Completer<DomainAttachment>();
    transport.uploadResponses['first'] = () => upload.future;
    await outbox.add(_message(['first'], withText: false), _files(['first']));
    await _until(() => transport.uploads.isNotEmpty);
    await outbox.removeAttachment('message', 'first');
    expect(outbox.forSession('session'), isEmpty);
    expect(await store.load(scope), isEmpty);

    upload.complete(_uploaded('first'));
    await _until(() => !outbox.isUploading('message', 'first'));
    expect(transport.commands, isEmpty);
    await reopen();
    expect(outbox.forSession('session'), isEmpty);
  });

  test('a recorded receipt recovers a submitted message without reposting',
      () async {
    final upload = Completer<DomainAttachment>();
    transport.uploadResponses['first'] = () => upload.future;
    transport.submitResponse =
        () async => throw const SocketException('lost response');
    await outbox.add(_message(['first']), _files(['first']));
    await _until(() => transport.uploads.isNotEmpty);
    upload.complete(_uploaded('first'));
    await _until(() => transport.commands.length == 1);
    expect((await store.load(scope)).single['phase'], 'submitting');

    transport.receipt = true;
    await reopen();
    await _until(() =>
        outbox.forSession('session').single.phase == OutboxPhase.accepted);
    expect(transport.commands.length, 1);
    expect(transport.lookups, ['command']);
    expect(transport.uploads, ['first']);
  });

  test('a missing receipt replays the same frozen request', () async {
    transport.submitResponse =
        () async => throw const SocketException('lost response');
    await outbox.add(_message(['first']), _files(['first']));
    await _until(() => transport.commands.length == 1);
    transport.submitResponse = null;
    await reopen();
    await _until(() =>
        outbox.forSession('session').single.phase == OutboxPhase.accepted);

    expect(transport.commands.length, 2);
    expect(jsonEncode(transport.commands.first),
        jsonEncode(transport.commands.last));
    expect(transport.uploads, ['first']);
  });

  test('a blob lost on restart marks the attachment failed without posting',
      () async {
    await store.create(scope, 'message', _message(['first']).toJson(), {});
    await reopen();
    await _until(() => outbox.forSession('session').single.isFailed);
    expect(transport.commands, isEmpty);
    expect(transport.uploads, isEmpty);
    await outbox.removeAttachment('message', 'first');
    await _until(() =>
        outbox.forSession('session').single.phase == OutboxPhase.accepted);
    expect(
        (transport.commands.single['payload'] as Map)['attachments'], isEmpty);
  });

  test('rejects ambiguous attachment identities before persisting', () async {
    final invalid = _message(['first', 'first']);
    await expectLater(
        outbox.add(invalid, _files(['first'])), throwsArgumentError);
    expect(await store.load(scope), isEmpty);
    expect(transport.uploads, isEmpty);
  });

  test('file stores serialize compare-and-swap across windows', () async {
    final other = FileOutboxStore(directory: dir);
    final record = _message(['first']).toJson();
    await store.create(scope, 'message', record, _files(['first']));
    final results = await Future.wait([
      store.replace(
          scope, 'message', 0, {...record, 'revision': 1, 'writer': 'first'}),
      other.replace(
          scope, 'message', 0, {...record, 'revision': 1, 'writer': 'second'}),
    ]);
    expect(results.where((success) => success), hasLength(1));
    expect((await other.load(scope)).single['revision'], 1);
    expect(await other.readBlob(scope, 'message', 'first'), [5]);
  });

  test('only one current draft can be created across windows', () async {
    final other = FileOutboxStore(directory: dir);
    Future<bool> reserve(FileOutboxStore target, String id) async {
      try {
        await target.create(scope, id, {
          'id': id,
          'phase': 'draft',
          'session_id': 'session',
          'revision': 0,
        }, {});
        return true;
      } on StateError {
        return false;
      }
    }

    final result = await Future.wait(
        [reserve(store, 'draft-a'), reserve(other, 'draft-b')]);
    expect(result.where((saved) => saved), hasLength(1));
    expect(await store.load(scope), hasLength(1));
  });

  test('late upload cannot submit into another connection scope', () async {
    final blocked = Completer<DomainAttachment>();
    transport.uploadResponses['first'] = () => blocked.future;
    await outbox.add(_message(['first']), _files(['first']));
    await _until(() => transport.uploads.isNotEmpty);

    await outbox.bind('another-machine');
    blocked.complete(_uploaded('first'));
    await Future<void>.delayed(Duration.zero);
    expect(outbox.forSession('session'), isEmpty);
    expect(transport.commands, isEmpty);
    expect((await store.load(scope)).single['phase'], 'pending');

    transport.uploadResponses.remove('first');
    await outbox.bind(scope);
    await _until(() =>
        outbox.forSession('session').single.phase == OutboxPhase.accepted);
    expect(transport.commands, hasLength(1));
    expect(transport.submitScopes, [scope]);
  });

  test('an accepted send cleans up without waiting for the screen', () async {
    await outbox.add(_message(['first']), _files(['first']));
    await _until(() =>
        outbox.forSession('session').single.phase == OutboxPhase.accepted);
    expect(await store.load(scope), isEmpty);
    expect(outbox.forSession('session').single.id, 'message');

    await reopen();
    expect(outbox.forSession('session'), isEmpty);
    expect(transport.commands, hasLength(1));
    expect(transport.lookups, isEmpty);
  });

  test('the server transcript can confirm a send before its HTTP reply',
      () async {
    final post = Completer<void>();
    transport.submitResponse = () => post.future;
    await outbox.add(_message([]), {});
    await _until(() => transport.commands.length == 1);

    await outbox.confirmVisible('message');
    expect(await store.load(scope), isEmpty);
    post.completeError(const SocketException('lost response'));
    await Future<void>.delayed(Duration.zero);
    await reopen();

    expect(outbox.forSession('session'), isEmpty);
    expect(transport.commands, hasLength(1));
    expect(transport.lookups, isEmpty);
  });

  test('a restore holds an unresolved command without sending it again',
      () async {
    transport.submitResponse = () async =>
        throw const OutboxCommandUnresolved('Check the original task');
    await outbox.add(_message([], logEpoch: 'original-epoch'), {});
    await _until(() =>
        outbox.forSession('session').single.phase ==
        OutboxPhase.needsReconciliation);
    expect(transport.commands.single['log_epoch'], 'original-epoch');

    await reopen();
    final held = outbox.forSession('session').single;
    expect(held.error, 'Check the original task');
    expect(held.isFailed, isFalse);
    expect(held.canDiscard, isFalse);
    expect(held.frozenCommand, transport.commands.single);
    await outbox.retry('message');
    await outbox.discard('message');
    expect(transport.commands, hasLength(1));
    await outbox.confirmVisible('message');
    expect(outbox.forSession('session'), isEmpty);
  });

  test(
      'local withdrawal preserves a draft, renumbers collisions and keeps bytes',
      () async {
    final upload = Completer<DomainAttachment>();
    transport.uploadResponses['first'] = () => upload.future;
    await outbox.saveDraft('session', (
      parts: const [MessageTextPart('先记录 '), MessageAttachmentPart('first')],
      attachments: const [
        OutboxAttachment(
            id: 'first', label: 'Image1', fileName: 'old.png', isImage: true)
      ],
      blobs: {
        'first': Uint8List.fromList([42])
      },
      images: 1,
      files: 0,
    ));
    await outbox.add(_message(['first']), _files(['first']));
    await _until(() => transport.uploads.isNotEmpty);
    expect(await outbox.withdrawLocal('message'), isTrue);
    await _until(
        () => outbox.draftForSession('session')!.attachments.length == 2);
    upload.complete(_uploaded('first'));
    await _until(() => !outbox.isUploading('message', 'first'));
    await reopen();

    final draft = outbox.draftForSession('session')!;
    expect(draft.content, '先记录 [Image1]\n\n检查 [Image2]');
    expect(draft.attachments.map((file) => file.label), ['Image1', 'Image2']);
    expect(draft.attachments[1].id, isNot(draft.attachments[0].id));
    expect(
        await outbox.readAttachment(draft.id, draft.attachments[0].id), [42]);
    expect(await outbox.readAttachment(draft.id, draft.attachments[1].id), [5]);
    expect(outbox.forSession('session'), isEmpty);
    expect(transport.commands, isEmpty);
  });

  test('a frozen submit cannot be withdrawn into the draft', () async {
    final post = Completer<void>();
    transport.submitResponse = () => post.future;
    await outbox.add(_message([]), {});
    await _until(() => transport.commands.isNotEmpty);
    expect(await outbox.withdrawLocal('message'), isFalse);
    expect(outbox.draftForSession('session'), isNull);
    post.complete();
    await _until(() =>
        outbox.forSession('session').single.phase == OutboxPhase.accepted);
  });

  test('queued withdrawal uses the original receipt after a restart', () async {
    transport.withdrawalResponse =
        () async => throw const SocketException('lost reply');
    await outbox.saveDraft('session', (
      parts: const [MessageTextPart('已有草稿')],
      attachments: const [],
      blobs: {},
      images: 0,
      files: 0,
    ));
    await outbox.withdrawQueued('session', 'queue', logEpoch: 'old-epoch');
    await _until(() => transport.withdrawals.isNotEmpty);
    final command = transport.withdrawals.single;
    expect(command['log_epoch'], 'old-epoch');
    expect(outbox.draftForSession('session')!.content, '已有草稿');
    transport.withdrawalReceipt = _queuedReceipt();
    await reopen();
    await _until(() => outbox.queueWithdrawal('session', 'queue') == null);

    final draft = outbox.draftForSession('session')!;
    expect(transport.withdrawals, hasLength(1));
    expect(transport.withdrawalLookups,
        [command['command_id'], command['command_id']]);
    expect(draft.content, '已有草稿\n\n看 [Image1]');
    expect(draft.attachments.single.uploaded?.id, 'upload-photo');
    await outbox.bind('another-device');
    expect(outbox.draftForSession('session'), isNull);
    expect(transport.withdrawals, hasLength(1));
    await reopen();
    expect(outbox.draftForSession('session')!.content, draft.content);
  });

  test('a claimed queue item leaves existing draft text alone', () async {
    transport.withdrawalResponse =
        () async => throw const OutboxRejected('Task already started');
    await outbox.saveDraft('session', (
      parts: const [MessageTextPart('still editing')],
      attachments: const [],
      blobs: {},
      images: 0,
      files: 0,
    ));
    await outbox.withdrawQueued('session', 'queue');
    await _until(() => outbox.withdrawalFailures('session').isNotEmpty);
    final failure = outbox.withdrawalFailures('session').single;
    expect(failure.error, 'Task already started');
    expect(outbox.draftForSession('session')!.content, 'still editing');
    await outbox.acknowledgeWithdrawalFailure(failure.id);
    expect(outbox.withdrawalFailures('session'), isEmpty);
  });

  test(
      'a draft merge survives interruption before journal cleanup and is only sent once',
      () async {
    final draft = await outbox.saveDraft('session', (
      parts: const [MessageTextPart('withdrawn text')],
      attachments: const [],
      blobs: {},
      images: 0,
      files: 0,
    ));
    final source = _message([]).next(phase: OutboxPhase.withdrawn);
    await store.create(scope, source.id, source.toJson(), {});
    expect(
        await store.replace(scope, draft.id, draft.revision, {
          ...draft.toJson(),
          'revision': draft.revision + 1,
          'options': {
            ...draft.options,
            'applied_withdrawals': [source.id]
          },
        }),
        isTrue);
    await reopen();
    final recovered = outbox.draftForSession('session')!;
    expect(recovered.content, 'withdrawn text');
    final pending = OutboxMessage(
      id: recovered.id,
      commandId: 'send-draft',
      sessionId: recovered.sessionId,
      createdAt: recovered.createdAt,
      commandType: 'start',
      options: const {},
      textParts: recovered.textParts,
      attachments: const [],
    );
    await outbox.add(pending, {}, replacingDraftRevision: recovered.revision);
    await _until(() => transport.commands.length == 1);
    expect(outbox.draftForSession('session'), isNull);
    expect(transport.commands.single['payload']['content'], 'withdrawn text');
    await _until(() =>
        outbox.forSession('session').single.phase == OutboxPhase.accepted);
    await outbox.confirmVisible(pending.id);
    await reopen();
    expect(outbox.draftForSession('session'), isNull);
    expect(transport.commands, hasLength(1));
  });
}

DomainQueuedTurn _queuedReceipt() => DomainQueuedTurn(
      queueId: 'queue',
      messageId: 'queued-message',
      content: '看 [Image1]',
      inputMode: 'text',
      createdAt: DateTime.utc(2026),
      attachments: [_uploaded('photo')],
      bodyParts: const [MessageTextPart('看 '), MessageAttachmentPart('photo')],
    );

OutboxMessage _message(List<String> ids,
        {bool withText = true, String? logEpoch}) =>
    OutboxMessage(
      id: 'message',
      commandId: 'command',
      sessionId: 'session',
      createdAt: DateTime.utc(2026),
      commandType: 'start',
      logEpoch: logEpoch,
      options: const {},
      textParts: [
        if (withText) const MessageTextPart('检查 '),
        for (final (index, id) in ids.indexed) ...[
          if (index > 0) const MessageTextPart(' 再看 '),
          MessageAttachmentPart(id),
        ],
      ],
      attachments: [
        for (final (index, id) in ids.indexed)
          OutboxAttachment(
            id: id,
            label: 'Image${index + 1}',
            fileName: '$id.png',
            isImage: true,
          ),
      ],
    );

Map<String, Uint8List> _files(List<String> ids) => {
      for (final id in ids) id: Uint8List.fromList([id.length]),
    };

DomainAttachment _uploaded(String id) => DomainAttachment(
      id: 'upload-$id',
      attachmentId: id,
      fileName: '$id.png',
      kind: 'image',
      contentType: 'image/png',
      sizeBytes: 1,
      url: '/uploads/$id.png',
    );

class _Transport implements OutboxTransport {
  final uploads = <String>[];
  final commands = <Map<String, dynamic>>[];
  final submitScopes = <String>[];
  final lookups = <String>[];
  final uploadResponses = <String, Future<DomainAttachment> Function()>{};
  final uploadClaims = <String, String>{};
  Future<void> Function()? submitResponse;
  bool receipt = false;
  DomainQueuedTurn? withdrawalReceipt;
  Future<DomainQueuedTurn> Function()? withdrawalResponse;
  final withdrawals = <Map<String, dynamic>>[];
  final withdrawalLookups = <String>[];
  Future<String> Function()? lookupLogEpoch;

  @override
  Future<String> discoverLogEpoch(String scope, String sessionId) async =>
      await lookupLogEpoch?.call() ?? 'fixture-log';

  @override
  Future<OutboxUpload> upload(String scope, String sessionId,
      OutboxAttachment attachment, Uint8List bytes) async {
    uploads.add(attachment.id);
    return (
      attachment: await uploadResponses[attachment.id]?.call() ??
          _uploaded(attachment.id),
      claim: uploadClaims[attachment.id],
    );
  }

  @override
  Future<void> submit(
      String scope, String sessionId, Map<String, dynamic> command) async {
    submitScopes.add(scope);
    commands.add(command);
    await submitResponse?.call();
  }

  @override
  Future<bool> hasReceipt(
      String scope, String sessionId, String commandId) async {
    lookups.add(commandId);
    return receipt;
  }

  @override
  Future<DomainQueuedTurn?> withdraw(
      String scope, String sessionId, Map<String, dynamic> command,
      {required bool lookupOnly}) async {
    if (lookupOnly) {
      withdrawalLookups.add(command['command_id'] as String);
      return withdrawalReceipt;
    }
    withdrawals.add(command);
    return withdrawalResponse?.call() ?? withdrawalReceipt;
  }
}

Future<void> _until(bool Function() condition) async {
  final timeout = Stopwatch()..start();
  while (!condition()) {
    if (timeout.elapsed > const Duration(seconds: 3)) {
      fail('Timed out waiting for the outbox');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
