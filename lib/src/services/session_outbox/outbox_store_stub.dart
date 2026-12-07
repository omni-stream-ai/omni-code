import 'outbox_store.dart';

OutboxStore createPlatformOutboxStore() => throw UnsupportedError(
    'The session outbox is unavailable on this platform');
