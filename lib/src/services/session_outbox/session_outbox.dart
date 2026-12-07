import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../models.dart';
import 'outbox_store.dart';

enum OutboxPhase {
  pending,
  submitting,
  rejected,
  accepted,
  needsReconciliation,
  withdrawing,
  withdrawn,
  draft,
}

typedef DraftContent = ({
  List<MessageBodyPart> parts,
  List<OutboxAttachment> attachments,
  Map<String, Uint8List> blobs,
  int images,
  int files,
});

class OutboxCommandUnresolved implements Exception {
  const OutboxCommandUnresolved(this.reason);
  final String reason;
}

class OutboxRejected implements Exception {
  const OutboxRejected(this.reason,
      {this.authorization = false, this.attachmentIds = const []});
  final String reason;
  final bool authorization;
  final List<String> attachmentIds;

  @override
  String toString() => reason;
}

class OutboxAttachment {
  const OutboxAttachment({
    required this.id,
    required this.label,
    required this.fileName,
    required this.isImage,
    this.uploaded,
    this.uploadClaim,
    this.error,
  });

  factory OutboxAttachment.fromJson(Map<String, dynamic> json) {
    final uploaded = json['uploaded'] as Map<String, dynamic>?;
    return OutboxAttachment(
      id: json['id'] as String,
      label: json['label'] as String,
      fileName: json['file_name'] as String,
      isImage: json['is_image'] == true,
      error: json['error'] as String?,
      uploaded: uploaded == null ? null : DomainAttachment.fromJson(uploaded),
      uploadClaim: json['upload_claim'] as String?,
    );
  }

  final String id, label, fileName;
  final bool isImage;
  final DomainAttachment? uploaded;
  final String? uploadClaim;
  final String? error;

  OutboxAttachment withResult(
          {DomainAttachment? uploaded, String? claim, String? error}) =>
      OutboxAttachment(
        id: id,
        label: label,
        fileName: fileName,
        isImage: isImage,
        uploaded: uploaded,
        uploadClaim: claim,
        error: error,
      );

  OutboxAttachment withIdentity(String id, String label) => OutboxAttachment(
        id: id,
        label: label,
        fileName: fileName,
        isImage: isImage,
        uploadClaim: uploadClaim,
        uploaded: uploaded == null
            ? null
            : DomainAttachment.fromJson({
                ...uploaded!.toJson(),
                'attachment_id': id,
                'label': label,
              }),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'file_name': fileName,
        'is_image': isImage,
        if (uploaded != null) 'uploaded': uploaded!.toJson(),
        if (uploadClaim != null) 'upload_claim': uploadClaim,
        if (error != null) 'error': error,
      };
}

class OutboxMessage {
  const OutboxMessage({
    required this.id,
    required this.commandId,
    required this.sessionId,
    required this.createdAt,
    required this.commandType,
    required this.options,
    required this.textParts,
    required this.attachments,
    this.revision = 0,
    this.phase = OutboxPhase.pending,
    this.frozenCommand,
    this.error,
    this.logEpoch,
  });

  factory OutboxMessage.fromJson(Map<String, dynamic> json) => OutboxMessage(
        id: json['id'] as String,
        commandId: json['command_id'] as String,
        sessionId: json['session_id'] as String,
        commandType: json['command_type'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
        options: json['options'] as Map<String, dynamic>,
        textParts: (json['text_parts'] as List)
            .map((item) =>
                MessageBodyPart.fromJson(item as Map<String, dynamic>))
            .toList(growable: false),
        attachments: (json['attachments'] as List)
            .map((item) =>
                OutboxAttachment.fromJson(item as Map<String, dynamic>))
            .toList(growable: false),
        revision: json['revision'] as int,
        phase: OutboxPhase.values.byName(json['phase'] as String),
        frozenCommand: json['frozen_command'] as Map<String, dynamic>?,
        error: json['error'] as String?,
        logEpoch: json['log_epoch'] as String?,
      );

  final String id, sessionId, commandId, commandType;
  final DateTime createdAt;
  final Map<String, dynamic> options;
  final List<MessageBodyPart> textParts;
  final List<OutboxAttachment> attachments;
  final int revision;
  final OutboxPhase phase;
  final Map<String, dynamic>? frozenCommand;
  final String? error;
  final String? logEpoch;

  bool get isWithdrawal => commandType == 'withdraw';
  bool get canWithdraw => phase == OutboxPhase.pending && !isFailed;

  bool get isFailed =>
      phase == OutboxPhase.rejected ||
      attachments.any((part) => part.error != null);

  bool get canDiscard =>
      phase == OutboxPhase.pending || phase == OutboxPhase.rejected;

  bool get canEditAttachments =>
      phase == OutboxPhase.pending ||
      (phase == OutboxPhase.rejected &&
          attachments.any((file) => file.error != null));

  bool get hasContent =>
      attachments.isNotEmpty ||
      textParts
          .whereType<MessageTextPart>()
          .any((part) => part.text.trim().isNotEmpty);

  String get content {
    final labels = {for (final file in attachments) file.id: file.label};
    return textParts
        .map((part) => switch (part) {
              MessageTextPart(:final text) => text,
              MessageAttachmentPart(:final attachmentId) => switch (
                    labels[attachmentId]) {
                  final label? => '[$label]',
                  null => '',
                },
            })
        .join()
        .trim();
  }

  Map<String, dynamic> prepareCommand() {
    final claims = {
      for (final file in attachments)
        if (file.uploadClaim case final claim?) file.uploaded!.id: claim,
    };
    return {
      'command_id': commandId,
      'type': commandType,
      if (logEpoch != null) 'log_epoch': logEpoch,
      if (claims.isNotEmpty) 'upload_claims': claims,
      'payload': {
        ...options,
        'message_id': id,
        'content': content,
        if (attachments.isNotEmpty)
          'body_parts': textParts.map((part) => part.toJson()).toList(),
        'attachments': attachments
            .map((attachment) => attachment.uploaded!.toJson())
            .toList(),
      },
    };
  }

  OutboxMessage next({
    List<OutboxAttachment>? attachments,
    List<MessageBodyPart>? textParts,
    OutboxPhase? phase,
    Map<String, dynamic>? frozenCommand,
    String? error,
    String? commandId,
    String? commandType,
    String? logEpoch,
    Map<String, dynamic>? options,
    int? revision,
  }) =>
      OutboxMessage(
        id: id,
        commandId: commandId ?? this.commandId,
        sessionId: sessionId,
        commandType: commandType ?? this.commandType,
        createdAt: createdAt,
        options: options ?? this.options,
        textParts: textParts ?? this.textParts,
        attachments: attachments ?? this.attachments,
        revision: revision ?? this.revision + 1,
        phase: phase ?? this.phase,
        frozenCommand: frozenCommand,
        error: error,
        logEpoch: logEpoch ?? this.logEpoch,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'command_id': commandId,
        'session_id': sessionId,
        'command_type': commandType,
        'created_at': createdAt.toIso8601String(),
        'options': options,
        'text_parts': textParts.map((part) => part.toJson()).toList(),
        'attachments':
            attachments.map((attachment) => attachment.toJson()).toList(),
        'revision': revision,
        'phase': phase.name,
        if (logEpoch != null) 'log_epoch': logEpoch,
        if (frozenCommand != null) 'frozen_command': frozenCommand,
        if (error != null) 'error': error,
      };
}

typedef OutboxUpload = ({DomainAttachment attachment, String? claim});

abstract interface class OutboxTransport {
  Future<String> discoverLogEpoch(String scope, String sessionId);

  Future<OutboxUpload> upload(String scope, String sessionId,
      OutboxAttachment attachment, Uint8List bytes);

  Future<void> submit(
      String scope, String sessionId, Map<String, dynamic> command);

  Future<bool> hasReceipt(String scope, String sessionId, String commandId);

  Future<DomainQueuedTurn?> withdraw(
    String scope,
    String sessionId,
    Map<String, dynamic> command, {
    required bool lookupOnly,
  });
}

/// One app-wide sender serializes manifest changes. Network callbacks mutate
/// the current manifest by identity, so a removed file cannot reappear.
class SessionOutbox extends ChangeNotifier {
  SessionOutbox({
    required OutboxStore store,
    required OutboxTransport transport,
    Duration retryDelay = const Duration(seconds: 1),
  })  : _store = store,
        _transport = transport,
        _retryDelay = retryDelay;

  final OutboxStore _store;
  final OutboxTransport _transport;
  final Duration _retryDelay;
  final _messages = <String, OutboxMessage>{};
  final _active = <String, Object>{};
  final _uploading = <(String, String)>{};
  final _retryTimers = <String, Timer>{};
  final _retryCounts = <String, int>{};
  Future<void> _writes = Future.value();
  String? _scope;
  int _generation = 0;
  bool _disposed = false;
  Object? _storageError;

  Object? get storageError => _storageError;

  List<OutboxMessage> forSession(String sessionId) => _messages.values
      .where((message) =>
          message.sessionId == sessionId &&
          !message.isWithdrawal &&
          message.phase != OutboxPhase.withdrawn &&
          message.phase != OutboxPhase.draft)
      .toList(growable: false)
    ..sort((left, right) => left.createdAt.compareTo(right.createdAt));

  OutboxMessage? draftForSession(String sessionId) => _messages.values
      .where((item) =>
          item.sessionId == sessionId && item.phase == OutboxPhase.draft)
      .firstOrNull;

  OutboxMessage? queueWithdrawal(String sessionId, String queueId) =>
      _messages.values
          .where((item) =>
              item.sessionId == sessionId &&
              item.isWithdrawal &&
              item.options['queue_id'] == queueId &&
              item.phase != OutboxPhase.rejected)
          .firstOrNull;

  Iterable<OutboxMessage> withdrawalFailures(String sessionId) =>
      _messages.values.where((item) =>
          item.sessionId == sessionId &&
          item.isWithdrawal &&
          item.error != null);

  bool isUploading(String messageId, String attachmentId) =>
      _uploading.contains((messageId, attachmentId));

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<T> _write<T>(Future<T> Function() operation) {
    final result = _writes.then((_) => operation());
    _writes = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  bool _isCurrent(int generation) => !_disposed && _generation == generation;

  Future<void> bind(String scope, {bool connectionChanged = false}) async {
    if (_disposed || (_scope == scope && !connectionChanged)) return;
    final generation = ++_generation;
    _scope = scope;
    _messages.clear();
    _active.clear();
    _uploading.clear();
    _storageError = null;
    for (final timer in _retryTimers.values) {
      timer.cancel();
    }
    _retryTimers.clear();
    _retryCounts.clear();
    _changed();
    try {
      await _write(() => _load(scope, generation));
    } catch (error) {
      if (_isCurrent(generation)) {
        _storageError = error;
        _changed();
      }
    }
  }

  Future<void> _load(String scope, int generation) async {
    final rows = await _store.load(scope);
    if (!_isCurrent(generation)) return;
    _messages.removeWhere((_, value) => value.phase != OutboxPhase.accepted);
    for (final row in rows) {
      final message = OutboxMessage.fromJson(row);
      if (message.phase == OutboxPhase.accepted) {
        try {
          await _store.remove(scope, message.id, message.revision);
        } catch (error) {
          _storageError = error;
        }
      } else if (_isCurrent(generation)) {
        _messages[message.id] = message;
      }
    }
    if (!_isCurrent(generation)) return;
    _changed();
    for (final message in _messages.values.toList()) {
      _kick(message.id);
    }
  }

  Future<void> add(OutboxMessage message, Map<String, Uint8List> blobs,
      {int? replacingDraftRevision}) async {
    final scope = _scope;
    final generation = _generation;
    if (scope == null || _disposed) throw StateError('Outbox is not bound');
    if (!message.hasContent) throw ArgumentError('Message is empty');
    final files = message.attachments.map((file) => file.id).toSet();
    final references = message.textParts
        .whereType<MessageAttachmentPart>()
        .map((part) => part.attachmentId)
        .toList();
    if (files.length != message.attachments.length ||
        files.length != references.length ||
        !setEquals(files, references.toSet())) {
      throw ArgumentError('Each attachment must have exactly one reference');
    }
    if (!files.containsAll(blobs.keys) ||
        message.attachments.any(
            (file) => file.uploaded == null && !blobs.containsKey(file.id))) {
      throw ArgumentError('Each pending attachment needs a local file');
    }
    await _write(() async {
      if (!_isCurrent(generation)) throw StateError('Connection changed');
      var pending = message;
      if (replacingDraftRevision == null) {
        await _store.create(scope, message.id, message.toJson(), blobs);
      } else {
        final draft = _messages[message.id];
        if (draft?.revision != replacingDraftRevision ||
            draft?.phase != OutboxPhase.draft ||
            draft?.sessionId != message.sessionId) {
          throw StateError('The draft changed before sending');
        }
        // A failed cleanup can leave a withdrawal journal referencing this draft.
        // Remove it before this record can become a send and eventually disappear.
        for (final id in _appliedWithdrawals(draft!)) {
          final source = _messages[id];
          if (source != null) {
            await _finishWithdrawal(scope, source, generation);
          }
        }
        pending = message.next(revision: draft.revision + 1);
        if (!await _store.replace(
            scope, draft.id, draft.revision, pending.toJson(),
            blobs: blobs)) {
          await _load(scope, generation);
          throw StateError('The draft changed before sending');
        }
      }
      if (!_isCurrent(generation)) return;
      _storageError = null;
      _messages[message.id] = pending;
      _changed();
      _kick(message.id);
    });
  }

  List<String> _appliedWithdrawals(OutboxMessage draft) =>
      (draft.options['applied_withdrawals'] as List?)?.cast<String>() ??
      const [];

  Future<OutboxMessage> saveDraft(String sessionId, DraftContent content,
      {OutboxMessage? previous, String? logEpoch}) async {
    final scope = _scope;
    final generation = _generation;
    if (scope == null || _disposed) throw StateError('Outbox is not bound');
    return _write(() async {
      if (!_isCurrent(generation)) throw StateError('Connection changed');
      final current = draftForSession(sessionId);
      if (current?.id != previous?.id ||
          current?.revision != previous?.revision) {
        throw StateError('The saved draft changed');
      }
      final id = current?.id ?? const Uuid().v4();
      final draft = OutboxMessage(
        id: id,
        commandId: id,
        sessionId: sessionId,
        commandType: 'draft',
        createdAt: current?.createdAt ?? DateTime.now(),
        revision: current == null ? 0 : current.revision + 1,
        phase: OutboxPhase.draft,
        logEpoch: logEpoch ?? current?.logEpoch,
        textParts: content.parts,
        attachments: content.attachments,
        options: {
          if (current != null) ...current.options,
          'images': content.images,
          'files': content.files,
        },
      );
      if (current == null) {
        try {
          await _store.create(scope, id, draft.toJson(), content.blobs);
        } catch (_) {
          await _load(scope, generation);
          rethrow;
        }
      } else if (!await _store.replace(
          scope, id, current.revision, draft.toJson(),
          blobs: content.blobs)) {
        await _load(scope, generation);
        throw StateError('The saved draft changed');
      }
      if (!_isCurrent(generation)) throw StateError('Connection changed');
      _messages[id] = draft;
      // The initiating editor already displays this content.
      return draft;
    });
  }

  Future<bool> withdrawLocal(String id) async {
    final generation = _generation;
    final withdrawn = await _update(
        id,
        generation,
        (message) => message.canWithdraw
            ? message.next(phase: OutboxPhase.withdrawn)
            : null);
    if (withdrawn == null) return false;
    if (_isCurrent(generation)) {
      _retryTimers.remove(id)?.cancel();
      _kick(id);
    }
    return true;
  }

  Future<void> withdrawQueued(String sessionId, String queueId,
      {String? logEpoch}) async {
    final scope = _scope;
    final generation = _generation;
    if (scope == null || _disposed) throw StateError('Outbox is not bound');
    await _write(() async {
      if (!_isCurrent(generation)) throw StateError('Connection changed');
      if (queueWithdrawal(sessionId, queueId) != null) return;
      final id = const Uuid().v4();
      final journal = OutboxMessage(
        id: id,
        commandId: id,
        sessionId: sessionId,
        createdAt: DateTime.now(),
        commandType: 'withdraw',
        options: {'queue_id': queueId},
        textParts: const [],
        attachments: const [],
        phase: OutboxPhase.withdrawing,
        logEpoch: logEpoch,
        frozenCommand: {
          'command_id': id,
          'type': 'withdraw',
          if (logEpoch != null) 'log_epoch': logEpoch,
          'payload': {'queue_id': queueId},
        },
      );
      await _store.create(scope, id, journal.toJson(), {});
      if (!_isCurrent(generation)) return;
      _messages[id] = journal;
      _changed();
      _kick(id);
    });
  }

  Future<void> acknowledgeWithdrawalFailure(String id) => _remove(
      id,
      _generation,
      (item) => item.isWithdrawal && item.phase == OutboxPhase.rejected);

  Future<Uint8List> readAttachment(String messageId, String attachmentId) {
    final scope = _scope;
    if (scope == null || !_messages.containsKey(messageId)) {
      return Future.error(StateError('Outbox message is unavailable'));
    }
    return _store.readBlob(scope, messageId, attachmentId);
  }

  Future<OutboxMessage?> _update(
    String id,
    int generation,
    OutboxMessage? Function(OutboxMessage) change, {
    bool removeWhenEmpty = false,
  }) =>
      _write(() async {
        if (!_isCurrent(generation)) return null;
        final original = _messages[id];
        if (original == null) return null;
        final next = change(original);
        if (next == null) return null;
        final scope = _scope!;
        final removing = removeWhenEmpty && !next.hasContent;
        final written = removing
            ? await _store.remove(scope, id, original.revision)
            : await _store.replace(scope, id, original.revision, next.toJson());
        if (!written) {
          await _load(scope, generation);
          return null;
        }
        if (!_isCurrent(generation)) return null;
        if (removing) {
          _forget(id);
        } else {
          _messages[id] = next;
        }
        _changed();
        return next;
      });

  Future<void> discard(String id) =>
      _remove(id, _generation, (message) => message.canDiscard);

  Future<void> confirmVisible(String id) async {
    final generation = _generation;
    bool awaitingReceipt(OutboxPhase? phase) =>
        phase == OutboxPhase.submitting ||
        phase == OutboxPhase.needsReconciliation;
    if (awaitingReceipt(_messages[id]?.phase)) {
      await _update(id, generation, (message) {
        return awaitingReceipt(message.phase)
            ? message.next(phase: OutboxPhase.accepted)
            : null;
      });
    }
    await _remove(
        id, generation, (message) => message.phase == OutboxPhase.accepted);
  }

  Future<void> _remove(
    String id,
    int generation,
    bool Function(OutboxMessage) allowed,
  ) =>
      _write(() async {
        if (!_isCurrent(generation)) return;
        final message = _messages[id];
        if (message == null || !allowed(message)) return;
        final scope = _scope!;
        if (!await _store.remove(scope, id, message.revision) &&
            message.phase != OutboxPhase.accepted) {
          await _load(scope, generation);
          return;
        }
        if (!_isCurrent(generation)) return;
        _forget(id);
        _changed();
      });

  void _forget(String id) {
    _messages.remove(id);
    _retryCounts.remove(id);
    _retryTimers.remove(id)?.cancel();
  }

  Future<void> _restoreWithdrawal(
          String scope, OutboxMessage source, int generation) =>
      _write(() async {
        if (!_isCurrent(generation) ||
            !identical(_messages[source.id], source)) {
          return;
        }
        final draft = draftForSession(source.sessionId);
        final applied =
            draft == null ? const <String>[] : _appliedWithdrawals(draft);
        if (!applied.contains(source.id)) {
          final merged = await _mergeWithdrawal(scope, source, draft, applied);
          if (!_isCurrent(generation)) return;
          if (draft == null) {
            try {
              await _store.create(scope, merged.record.id,
                  merged.record.toJson(), merged.blobs);
            } catch (_) {
              await _load(scope, generation);
              rethrow;
            }
          } else if (!await _store.replace(
              scope, draft.id, draft.revision, merged.record.toJson(),
              blobs: merged.blobs)) {
            await _load(scope, generation);
            throw StateError('The saved draft changed');
          }
          if (!_isCurrent(generation)) return;
          _messages[merged.record.id] = merged.record;
          _changed();
        }
        await _finishWithdrawal(scope, source, generation);
      });

  Future<void> _finishWithdrawal(
      String scope, OutboxMessage source, int generation) async {
    if (!_isCurrent(generation)) return;
    if (!await _store.remove(scope, source.id, source.revision)) {
      await _load(scope, generation);
      if (_messages.containsKey(source.id)) {
        throw StateError('Withdrawal record could not be cleared');
      }
    }
    if (_isCurrent(generation)) {
      _forget(source.id);
      _changed();
    }
  }

  Future<({OutboxMessage record, Map<String, Uint8List> blobs})>
      _mergeWithdrawal(String scope, OutboxMessage source, OutboxMessage? draft,
          List<String> applied) async {
    final ids = <String, String>{};
    final blobs = <String, Uint8List>{};
    final attachments = [...?draft?.attachments];
    final labels = attachments.map((item) => item.label).toSet();
    final reservedIds = attachments.map((item) => item.id).toSet();
    var images = draft?.options['images'] as int? ?? 0;
    var files = draft?.options['files'] as int? ?? 0;
    for (final file in source.attachments) {
      final prefix = file.isImage ? 'Image' : 'File';
      final highest = file.isImage ? images : files;
      final old = file.label.startsWith(prefix)
          ? int.tryParse(file.label.substring(prefix.length))
          : null;
      var number = old != null && old > 0 && !labels.contains('$prefix$old')
          ? old
          : highest + 1;
      while (!labels.add('$prefix$number')) {
        number++;
      }
      if (file.isImage && number > images) images = number;
      if (!file.isImage && number > files) files = number;
      final id = reservedIds.add(file.id) ? file.id : const Uuid().v4();
      reservedIds.add(id);
      ids[file.id] = id;
      attachments.add(file.withIdentity(id, '$prefix$number'));
      if (!source.isWithdrawal) {
        try {
          blobs[id] = await _store.readBlob(scope, source.id, file.id);
        } catch (_) {
          if (file.uploaded == null) rethrow;
        }
      }
    }
    final parts = [
      ...?draft?.textParts,
      if (draft?.hasContent == true) const MessageTextPart('\n\n'),
      for (final part in source.textParts)
        switch (part) {
          MessageTextPart() => part,
          MessageAttachmentPart(:final attachmentId) =>
            MessageAttachmentPart(ids[attachmentId]!),
        },
    ];
    final id = draft?.id ?? const Uuid().v4();
    return (
      record: OutboxMessage(
        id: id,
        commandId: id,
        sessionId: source.sessionId,
        commandType: 'draft',
        createdAt: draft?.createdAt ?? DateTime.now(),
        revision: draft == null ? 0 : draft.revision + 1,
        phase: OutboxPhase.draft,
        logEpoch: draft?.logEpoch ?? source.logEpoch,
        textParts: parts,
        attachments: attachments,
        options: {
          'applied_withdrawals': [...applied, source.id],
          'images': images,
          'files': files,
        },
      ),
      blobs: blobs
    );
  }

  Future<void> _reconcileWithdrawal(
      OutboxMessage source, String scope, int generation) async {
    final command = source.frozenCommand!;
    DomainQueuedTurn? receipt;
    try {
      receipt = await _transport.withdraw(scope, source.sessionId, command,
          lookupOnly: true);
      if (!_isCurrent(generation)) return;
      receipt ??= await _transport.withdraw(scope, source.sessionId, command,
          lookupOnly: false);
      if (receipt?.queueId != source.options['queue_id']) {
        throw StateError(
            'Withdrawal receipt did not match the original queue item');
      }
    } on OutboxCommandUnresolved catch (error) {
      await _update(
          source.id,
          generation,
          (current) => identical(current, source)
              ? current.next(
                  phase: OutboxPhase.needsReconciliation,
                  frozenCommand: command,
                  error: error.reason)
              : null);
      return;
    } on OutboxRejected catch (error) {
      await _update(
          source.id,
          generation,
          (current) => identical(current, source)
              ? current.next(
                  phase: error.authorization
                      ? OutboxPhase.withdrawing
                      : OutboxPhase.rejected,
                  frozenCommand: command,
                  error: error.reason)
              : null);
      return;
    } catch (_) {
      if (_isCurrent(generation)) _schedule(source.id);
      return;
    }
    final withdrawn = receipt!;
    final attachments = [
      for (final file in withdrawn.attachments)
        OutboxAttachment(
          id: file.attachmentId ?? file.id,
          label: file.label ?? '',
          fileName: file.fileName,
          isImage:
              file.kind == 'image' || file.contentType.startsWith('image/'),
          uploaded: file,
        ),
    ];
    final parts = withdrawn.bodyParts ??
        [
          MessageTextPart(withdrawn.content),
          for (final file in attachments) ...[
            const MessageTextPart(' '),
            MessageAttachmentPart(file.id)
          ],
        ];
    await _update(
        source.id,
        generation,
        (current) => identical(current, source)
            ? current.next(
                phase: OutboxPhase.withdrawn,
                attachments: attachments,
                textParts: parts)
            : null);
  }

  Future<void> retry(String id) async {
    final generation = _generation;
    final updated = await _update(id, generation, (message) {
      if (!message.isFailed || !message.canDiscard) return null;
      return message.next(
        phase: OutboxPhase.pending,
        commandId: message.phase == OutboxPhase.rejected
            ? const Uuid().v4()
            : message.commandId,
        attachments: [
          for (final file in message.attachments)
            if (file.error != null) file.withResult() else file,
        ],
      );
    });
    if (updated != null && _isCurrent(generation)) {
      _retryTimers.remove(id)?.cancel();
      _kick(id);
    }
  }

  Future<void> queueSteering(String id) async {
    final generation = _generation;
    final updated = await _update(id, generation, (message) {
      if (message.commandType != 'steer' ||
          message.phase != OutboxPhase.rejected) {
        return null;
      }
      return message.next(
        phase: OutboxPhase.pending,
        commandType: 'enqueue',
        commandId: const Uuid().v4(),
        options: {...message.options}..remove('turn_id'),
        attachments: [
          for (final file in message.attachments)
            if (file.error != null) file.withResult() else file,
        ],
      );
    });
    if (updated != null && _isCurrent(generation)) {
      _retryTimers.remove(id)?.cancel();
      _kick(id);
    }
  }

  Future<void> removeAttachment(String id, String attachmentId) async {
    final generation = _generation;
    final updated = await _update(id, generation, (message) {
      if (!message.canEditAttachments ||
          !message.attachments.any((file) => file.id == attachmentId)) {
        return null;
      }
      return message.next(
        phase: OutboxPhase.pending,
        commandId: message.phase == OutboxPhase.rejected
            ? const Uuid().v4()
            : message.commandId,
        attachments: message.attachments
            .where((item) => item.id != attachmentId)
            .toList(),
        textParts: message.textParts
            .where((part) =>
                part is! MessageAttachmentPart ||
                part.attachmentId != attachmentId)
            .toList(),
      );
    }, removeWhenEmpty: true);
    if (updated == null || !updated.hasContent || !_isCurrent(generation)) {
      return;
    }
    _retryTimers.remove(id)?.cancel();
    _kick(id);
  }

  void _kick(String id) {
    if (_disposed || _active.containsKey(id) || _retryTimers.containsKey(id)) {
      return;
    }
    final message = _messages[id];
    if (message == null ||
        message.phase == OutboxPhase.rejected ||
        message.phase == OutboxPhase.needsReconciliation ||
        message.phase == OutboxPhase.draft) {
      return;
    }
    final ticket = Object();
    _active[id] = ticket;
    final generation = _generation;
    final scope = _scope!;
    unawaited(_advance(message, scope, generation).catchError((Object error) {
      if (_isCurrent(generation)) {
        _storageError = error;
        _changed();
        _schedule(id);
      }
    }).whenComplete(() {
      if (!identical(_active[id], ticket)) return;
      _active.remove(id);
      final latest = _messages[id];
      if (latest != null &&
          ((latest.phase == OutboxPhase.pending && _needsAdvance(latest)) ||
              (message.phase != OutboxPhase.accepted &&
                  latest.phase == OutboxPhase.accepted) ||
              (message.phase != OutboxPhase.withdrawn &&
                  latest.phase == OutboxPhase.withdrawn))) {
        _kick(id);
      }
    }));
  }

  bool _needsAdvance(OutboxMessage message) =>
      message.hasContent &&
      (message.attachments.every((file) => file.uploaded != null) ||
          message.attachments.any((file) =>
              file.uploaded == null &&
              file.error == null &&
              !isUploading(message.id, file.id)));

  void _schedule(String id) {
    if (_disposed ||
        _retryTimers.containsKey(id) ||
        !_messages.containsKey(id)) {
      return;
    }
    final count = _retryCounts[id] ?? 0;
    _retryCounts[id] = count + 1;
    _retryTimers[id] = Timer(_retryDelay * (1 << count.clamp(0, 5)), () {
      _retryTimers.remove(id);
      _kick(id);
    });
  }

  Future<void> _advance(
      OutboxMessage message, String scope, int generation) async {
    if (message.phase == OutboxPhase.withdrawing) {
      await _reconcileWithdrawal(message, scope, generation);
      return;
    }
    if (message.phase == OutboxPhase.withdrawn) {
      await _restoreWithdrawal(scope, message, generation);
      return;
    }
    if (message.phase == OutboxPhase.accepted) {
      // Keep the optimistic row until the transcript catches up. Only the
      // durable accepted revision may be removed from the store.
      await _write(() async {
        if (_isCurrent(generation) &&
            identical(_messages[message.id], message)) {
          await _store.remove(scope, message.id, message.revision);
        }
      });
      return;
    }
    if (message.phase == OutboxPhase.submitting) {
      await _submit(message, scope, generation, checkReceipt: true);
      return;
    }
    if (message.logEpoch == null) {
      await _negotiate(message, scope, generation);
      return;
    }
    for (final file in message.attachments) {
      if (file.uploaded == null &&
          file.error == null &&
          !isUploading(message.id, file.id)) {
        final key = (message.id, file.id);
        _uploading.add(key);
        _changed();
        unawaited(_upload(message, file, scope, generation)
            .catchError((Object error) {
          if (_isCurrent(generation)) {
            _storageError = error;
            _schedule(message.id);
          }
        }).whenComplete(() {
          if (!_isCurrent(generation)) return;
          _uploading.remove(key);
          _changed();
          _kick(message.id);
        }));
      }
    }
    if (!_isCurrent(generation)) return;
    final frozen = await _update(message.id, generation, (current) {
      if (current.phase != OutboxPhase.pending ||
          !current.hasContent ||
          current.attachments.any((file) => file.uploaded == null)) {
        return null;
      }
      return current.next(
        phase: OutboxPhase.submitting,
        frozenCommand: current.prepareCommand(),
      );
    });
    if (frozen != null && _isCurrent(generation)) {
      await _submit(frozen, scope, generation, checkReceipt: false);
    }
  }

  Future<void> _negotiate(
      OutboxMessage message, String scope, int generation) async {
    try {
      final epoch = await _transport.discoverLogEpoch(scope, message.sessionId);
      await _update(message.id, generation, (current) {
        if (current.phase != OutboxPhase.pending || current.logEpoch != null) {
          return null;
        }
        return current.next(logEpoch: epoch);
      });
    } on OutboxRejected catch (error) {
      await _update(message.id, generation, (current) {
        if (current.phase != OutboxPhase.pending || current.logEpoch != null) {
          return null;
        }
        return current.next(phase: OutboxPhase.rejected, error: error.reason);
      });
    } catch (_) {
      if (_isCurrent(generation)) _schedule(message.id);
    }
  }

  Future<void> _upload(OutboxMessage message, OutboxAttachment attachment,
      String scope, int generation) async {
    OutboxAttachment? result;
    Uint8List? bytes;
    try {
      bytes = await _store.readBlob(scope, message.id, attachment.id);
    } catch (error) {
      result = attachment.withResult(error: '$error');
    }
    if (!_isCurrent(generation) ||
        _messages[message.id]?.attachments.contains(attachment) != true) {
      return;
    }
    if (bytes != null) {
      try {
        final upload = await _transport.upload(
            scope, message.sessionId, attachment, bytes);
        result = attachment.withResult(
          uploaded: upload.attachment,
          claim: upload.claim,
        );
      } on OutboxRejected catch (error) {
        result = attachment.withResult(error: error.reason);
      } catch (_) {
        if (_isCurrent(generation) &&
            _messages[message.id]?.attachments.contains(attachment) == true) {
          _schedule(message.id);
        }
      }
    }
    if (result == null) return;
    await _update(message.id, generation, (current) {
      if (current.phase != OutboxPhase.pending ||
          !current.attachments.contains(attachment)) {
        return null;
      }
      return current.next(attachments: [
        for (final file in current.attachments)
          if (file.id == attachment.id && file.uploaded == null)
            result!
          else
            file,
      ]);
    });
  }

  Future<void> _submit(OutboxMessage message, String scope, int generation,
      {required bool checkReceipt}) async {
    OutboxMessage? sameAttempt(
            OutboxMessage current, OutboxMessage Function() change) =>
        current.phase == OutboxPhase.submitting &&
                message.commandId == current.commandId
            ? change()
            : null;
    try {
      final received = checkReceipt
          ? await _transport.hasReceipt(
              scope, message.sessionId, message.commandId)
          : false;
      if (!_isCurrent(generation)) return;
      if (!received) {
        if (message.logEpoch == null) {
          throw const OutboxCommandUnresolved(
              'The original send has no session log identity. Check the original task before sending again.');
        }
        await _transport.submit(
            scope, message.sessionId, message.frozenCommand!);
      }
    } on OutboxCommandUnresolved catch (error) {
      await _update(
          message.id,
          generation,
          (current) => sameAttempt(
              current,
              () => current.next(
                    phase: OutboxPhase.needsReconciliation,
                    frozenCommand: current.frozenCommand,
                    error: error.reason,
                  )));
      return;
    } on OutboxRejected catch (error) {
      if (checkReceipt && error.authorization) {
        // A previous attempt still might have reached the server.
        await _update(
            message.id,
            generation,
            (current) => sameAttempt(
                current,
                () => current.next(
                      frozenCommand: current.frozenCommand,
                      error: error.reason,
                    )));
      } else {
        await _update(
            message.id,
            generation,
            (current) => sameAttempt(
                current,
                () => current.next(
                      phase: OutboxPhase.rejected,
                      error: error.reason,
                      attachments: [
                        for (final file in current.attachments)
                          if (error.attachmentIds.contains(file.id))
                            file.withResult(error: error.reason)
                          else
                            file,
                      ],
                    )));
      }
      return;
    } catch (_) {
      if (_isCurrent(generation)) _schedule(message.id);
      return;
    }
    await _update(
        message.id,
        generation,
        (current) => sameAttempt(
            current, () => current.next(phase: OutboxPhase.accepted)));
    if (_isCurrent(generation)) _retryCounts.remove(message.id);
  }

  @override
  void dispose() {
    _disposed = true;
    for (final timer in _retryTimers.values) {
      timer.cancel();
    }
    super.dispose();
  }
}
