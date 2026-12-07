import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../app_routes.dart';
import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../message_file_citation.dart';
import '../models.dart';
import '../screens/device_access_screen.dart';
import 'audio_playback.dart';
import 'local_bridge_setup.dart';
import '../settings/app_settings.dart';
import 'notification_delivery.dart';
import 'notification_delivery_stub.dart';

@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse response) {
  notificationService.handleNotificationPayload(response.payload);
}

String truncateNotificationBody(String body, int maxChars) {
  final trimmed = body.trim();
  if (trimmed.isEmpty || maxChars <= 0 || trimmed.length <= maxChars) {
    return trimmed;
  }
  if (maxChars <= 3) {
    return trimmed.substring(0, maxChars);
  }
  return '${trimmed.substring(0, maxChars - 3)}...';
}

class NotificationService {
  NotificationService(
      {NotificationDelivery? delivery,
      BridgeClient? client,
      Future<void> Function()? playLinuxSound,
      LocalDeviceAccess? Function() resolveDeviceAccess = localDeviceAccess})
      : _delivery = delivery,
        _client = client,
        _playLinuxSound = playLinuxSound,
        _resolveDeviceAccess = resolveDeviceAccess;

  final LocalDeviceAccess? Function() _resolveDeviceAccess;
  final BridgeClient? _client;
  final Future<void> Function()? _playLinuxSound;
  BridgeClient get _notificationClient => _client ?? bridgeClient;

  String get currentBridgeTarget => sha256
      .convert(utf8.encode(appSettingsController.settings.connectionUrl))
      .toString();

  NotificationDelivery? _delivery;
  final NotificationDelivery _fallbackDelivery = MemoryNotificationDelivery();
  final Map<int, int> _notificationEpochs = {};
  String? visibleSessionId;

  Future<void> _deliverOnce(SessionSummary session, String kind, String body,
      Future<void> Function(String target) show) {
    final target = currentBridgeTarget;
    final requestId =
        kind == 'approval' ? session.pendingApproval?.requestId : null;
    final key = sha256
        .convert(utf8.encode(jsonEncode([
          appSettingsController.settings.connectionUrl,
          session.id,
          kind,
          requestId ?? body.trim(),
        ])))
        .toString();
    final id = switch (kind) {
      'approval' => approvalNotificationId(session.id, requestId),
      'input' => _stableNotificationId('input:${session.id}'),
      _ => activityNotificationId(session.id, error: kind == 'error'),
    };
    final epoch = _notificationEpochs[id] ?? 0;
    return (_delivery ?? _fallbackDelivery).deliver(
      key,
      requestId == null ? const Duration(seconds: 10) : const Duration(days: 1),
      () async {
        if ((_notificationEpochs[id] ?? 0) == epoch &&
            target == currentBridgeTarget) {
          await show(target);
        }
      },
    );
  }

  static const _replyChannelId = 'omni_code_replies_v2';
  static const _silentReplyChannelId = 'omni_code_replies_silent_v2';
  static const _replyChannelName = 'Agent Replies';
  static const _replyChannelDescription =
      'Omni Code assistant reply notifications';
  static const _replyThreadId = 'omni_code_replies';
  static const _defaultActionName = 'Open Omni Code';
  static const _windowsAppUserModelId = 'OmniStreamAI.OmniCode.Client';
  static const _windowsGuid = 'b24469ed-9ea8-4dd6-b2b1-f52a92e10983';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  ({SessionSummary session, String? target})? _pendingSession;
  ({String? directReference})? _pendingDeviceTarget;
  int _navigationGeneration = 0;

  static int approvalNotificationId(String sessionId, String? requestId) {
    return _stableNotificationId('$sessionId::approval::$requestId');
  }

  static int activityNotificationId(String sessionId, {bool error = false}) =>
      _stableNotificationId('$sessionId::${error ? 'error' : 'reply'}');

  static int _stableNotificationId(String value) {
    final bytes = sha256.convert(utf8.encode(value)).bytes;
    return ((bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3]) &
        0x7fffffff;
  }

  Future<void> _cancel(int id, {String? tag}) async {
    _notificationEpochs[id] = (_notificationEpochs[id] ?? 0) + 1;
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.linux) {
        final linuxPlugin = _plugin.resolvePlatformSpecificImplementation<
            LinuxFlutterLocalNotificationsPlugin>();
        // Linux cancel rewrites its on-disk cache even for missing IDs. Startup
        // reconciles every session, so check the plugin's cached IDs first.
        if (linuxPlugin != null &&
            !(await linuxPlugin.getSystemIdMap()).containsKey(id)) {
          return;
        }
      }
      await _plugin.cancel(id: id, tag: tag);
    } catch (_) {
      // Notification cleanup must not interrupt reading or approval handling.
    }
  }

  Future<void> _cancelAndroidTags(bool Function(String) matches) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      for (final notification in await _plugin.getActiveNotifications()) {
        final tag = notification.tag;
        final id = notification.id;
        if (tag != null && id != null && matches(tag)) {
          await _cancel(id, tag: tag);
        }
      }
    } catch (_) {
      // Some platform implementations cannot enumerate delivered notifications.
    }
  }

  Future<void> cancelSessionActivityNotifications(String sessionId) async {
    await cancelAssistantReplyNotification(sessionId);
    await _cancel(activityNotificationId(sessionId, error: true));
    await _cancel('$sessionId::error'.hashCode);
    await _cancelAndroidTags((tag) => tag == sessionId);
    await _cancelIosPush(sessionId, 'activity');
  }

  Future<void> cancelApprovalRequestNotification(String sessionId,
      {String? requestId}) async {
    await _cancel(approvalNotificationId(sessionId, requestId),
        tag: '$sessionId::approval::${requestId ?? ''}');
    await _cancel('$sessionId::approval'.hashCode);
    final prefix = '$sessionId::approval::';
    await _cancelAndroidTags((tag) => requestId == null
        ? tag.startsWith(prefix)
        : tag == '$prefix$requestId');
    if (requestId == null &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS)) {
      try {
        for (final notification in await _plugin.getActiveNotifications()) {
          final payload = notification.payload;
          if (notification.id == null || payload == null) continue;
          try {
            final decoded = jsonDecode(payload);
            final session = decoded is Map ? decoded['session'] : null;
            if (session is Map &&
                session['id'] == sessionId &&
                session['status'] == 'awaiting_approval') {
              await _cancel(notification.id!);
            }
          } on FormatException {
            // Ignore notifications from other integrations.
          }
        }
      } catch (_) {
        // Enumeration is optional on older platform implementations.
      }
    }
    await _cancelIosPush(sessionId, 'approval', requestId: requestId);
  }

  Future<void> _cancelIosPush(String sessionId, String kind,
      {String? requestId}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      await const MethodChannel('omni_code/notification_cleanup')
          .invokeMethod<void>('clear', {
        'session_id': sessionId,
        'kind': kind,
        'request_id': requestId,
      });
    } catch (_) {
      // Older native clients may not expose cleanup for remote notifications.
    }
  }

  Future<void> initialize() async {
    _delivery ??= createNotificationDelivery();
    const androidSettings = AndroidInitializationSettings('ic_notification');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
      defaultPresentAlert: true,
      defaultPresentBadge: true,
      defaultPresentSound: true,
      defaultPresentBanner: true,
      defaultPresentList: true,
    );
    const linuxSettings = LinuxInitializationSettings(
      defaultActionName: _defaultActionName,
    );
    const windowsSettings = WindowsInitializationSettings(
      appName: 'Omni Code',
      appUserModelId: _windowsAppUserModelId,
      guid: _windowsGuid,
    );
    const initializationSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
      linux: linuxSettings,
      windows: windowsSettings,
    );

    await _plugin.initialize(
      settings: initializationSettings,
      onDidReceiveNotificationResponse: (response) {
        handleNotificationPayload(response.payload);
      },
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        _replyChannelId,
        _replyChannelName,
        description: _replyChannelDescription,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      ),
    );
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        _silentReplyChannelId,
        'Silent Agent Replies',
        description: _replyChannelDescription,
        importance: Importance.high,
        playSound: false,
        enableVibration: false,
      ),
    );
    final iosPlugin = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    await iosPlugin?.requestPermissions(
      alert: true,
      badge: true,
      sound: true,
    );
    final macosPlugin = _plugin.resolvePlatformSpecificImplementation<
        MacOSFlutterLocalNotificationsPlugin>();
    await macosPlugin?.requestPermissions(
      alert: true,
      badge: true,
      sound: true,
    );

    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp ?? false) {
      handleNotificationPayload(
        launchDetails?.notificationResponse?.payload,
      );
    }
  }

  void handleNotificationPayload(String? payload) {
    if (payload == null || payload.trim().isEmpty) {
      return;
    }
    final Object? json;
    try {
      json = jsonDecode(payload);
    } on FormatException {
      return;
    }
    if (json is! Map<String, dynamic>) return;
    if (json['kind'] == 'device_access' ||
        json['kind'] == 'relay_access_queue') {
      final relay = json['kind'] == 'relay_access_queue';
      final reference = json['reference'];
      if (!relay &&
          (reference is! String ||
              reference.length != 64 ||
              !RegExp(r'^[0-9a-f]+$').hasMatch(reference))) {
        return;
      }
      _pendingSession = null;
      _navigationGeneration++;
      _pendingDeviceTarget =
          (directReference: relay ? null : reference as String);
      flushPendingNavigation();
      return;
    }
    if (json['session'] is! Map<String, dynamic>) return;
    final SessionSummary session;
    try {
      session =
          SessionSummary.fromJson(json['session'] as Map<String, dynamic>);
    } catch (_) {
      return;
    }
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(session.id) ||
        session.projectId.isEmpty) {
      return;
    }
    _pendingDeviceTarget = null;
    _navigationGeneration++;
    _pendingSession = (
      session: session,
      target: json['bridge_target'] is String
          ? json['bridge_target'] as String
          : null,
    );
    flushPendingNavigation();
  }

  void flushPendingNavigation() {
    final session = _pendingSession;
    final navigator = navigatorKey.currentState;
    final target = _pendingDeviceTarget;
    if (target != null && navigator != null) {
      _pendingDeviceTarget = null;
      final access = _resolveDeviceAccess();
      if (access != null) {
        navigator.push(MaterialPageRoute<void>(
            builder: (_) => DeviceAccessScreen(
                access: access,
                initialDirectReference: target.directReference)));
      }
      return;
    }
    if (session == null || navigator == null) {
      return;
    }
    _pendingSession = null;
    unawaited(
        _openNotificationSession(navigator, session.session, session.target));
  }

  Future<void> _openNotificationSession(
    NavigatorState navigator,
    SessionSummary session,
    String? target,
  ) async {
    final client = _notificationClient;
    final revision = client.connectionRevision;
    final generation = _navigationGeneration;
    final activeTarget = currentBridgeTarget;
    void showUnavailable() {
      if (!navigator.mounted || generation != _navigationGeneration) return;
      final context = navigator.context;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
            content: Text(context.l10n.settingsNotificationTargetUnavailable)),
      );
    }

    if (target != null && target != activeTarget) {
      showUnavailable();
      return;
    }
    try {
      final detail = await client
          .getSession(session.id)
          .timeout(const Duration(seconds: 8));
      if (!navigator.mounted || generation != _navigationGeneration) return;
      final actual = detail.session;
      if (revision != client.connectionRevision ||
          activeTarget != currentBridgeTarget ||
          actual.id != session.id ||
          actual.projectId != session.projectId) {
        showUnavailable();
        return;
      }
      unawaited(navigator.pushNamed(
        AppRoutes.session(actual.projectId, actual.id),
        arguments: actual,
      ));
    } catch (_) {
      showUnavailable();
    }
  }

  Future<void> showDeviceRequestNotification(String? requestId,
      {required String title, required String body}) async {
    if (!appSettingsController.settings
        .allowsNotification(SettingsNotification.deviceAccess)) {
      return;
    }
    final reference =
        requestId == null ? null : directRequestReference(requestId);
    await _show(
        id: _stableNotificationId('device_access:$reference'),
        title: title,
        body: body,
        playSound: shouldPlayNotificationSound(
            appSettingsController.settings.notificationSoundMode,
            important: true),
        approval: true,
        payload: jsonEncode(reference == null
            ? {'kind': 'relay_access_queue'}
            : {'kind': 'device_access', 'reference': reference}));
  }

  Future<void> showAssistantReplyNotification(
    SessionSummary session,
    String body,
  ) async {
    if (!appSettingsController.settings
            .allowsNotification(SettingsNotification.reply) ||
        visibleSessionId == session.id) {
      return;
    }
    final trimmedBody = truncateNotificationBody(
      CodexFileCitationSyntax.plainText(body),
      appSettingsController.settings.notificationMaxChars,
    );
    if (trimmedBody.isEmpty) {
      return;
    }
    final playSound = shouldPlayNotificationSound(
      appSettingsController.settings.notificationSoundMode,
      important: false,
    );
    await _deliverOnce(
        session,
        'reply',
        body,
        (target) => _show(
              id: activityNotificationId(session.id),
              title: session.title,
              body: trimmedBody,
              playSound: playSound,
              approval: false,
              payload: jsonEncode({
                'bridge_target': target,
                'session': {
                  'id': session.id,
                  'project_id': session.projectId,
                  'title': session.title,
                  'agent': session.agentId,
                  'status': _statusName(session.status),
                  'updated_at': session.updatedAt.toIso8601String(),
                  'unread_count': session.unreadCount,
                  'last_message_preview': session.lastMessagePreview,
                },
              }),
            ));
  }

  Future<void> cancelAssistantReplyNotification(String sessionId) async {
    await _cancel(activityNotificationId(sessionId));
    await _cancel(sessionId.hashCode);
  }

  Future<void> showRemoteAssistantReplyNotification({
    required String? payload,
    required String? body,
  }) async {
    final session = _foregroundPushSession(payload);
    if (session == null) return;
    final trimmedBody = body?.trim();
    final notificationBody = trimmedBody?.isNotEmpty == true
        ? trimmedBody!
        : session.lastMessagePreview;
    if (notificationBody == null || notificationBody.trim().isEmpty) {
      return;
    }
    await showAssistantReplyNotification(session, notificationBody);
  }

  Future<void> showRemoteApprovalRequestNotification({
    required String? payload,
    required String? title,
    required String? body,
  }) async {
    final session = _foregroundPushSession(payload);
    if (session == null) return;
    final notificationBody = body?.trim();
    if (notificationBody == null || notificationBody.isEmpty) {
      return;
    }
    await showApprovalRequestNotification(
      session,
      title: title?.trim().isNotEmpty == true
          ? title!.trim()
          : 'Approval required',
      body: notificationBody,
    );
  }

  Future<void> showApprovalRequestNotification(
    SessionSummary session, {
    required String title,
    required String body,
  }) async {
    if (!appSettingsController.settings
            .allowsNotification(SettingsNotification.approval) ||
        visibleSessionId == session.id) {
      return;
    }
    final trimmedBody = truncateNotificationBody(
      body,
      appSettingsController.settings.notificationMaxChars,
    );
    if (trimmedBody.isEmpty) {
      return;
    }
    final playSound = shouldPlayNotificationSound(
      appSettingsController.settings.notificationSoundMode,
      important: true,
    );
    await _deliverOnce(
        session,
        'approval',
        body,
        (target) => _show(
              id: approvalNotificationId(
                  session.id, session.pendingApproval?.requestId),
              title: title,
              body: trimmedBody,
              playSound: playSound,
              approval: true,
              tag:
                  '${session.id}::approval::${session.pendingApproval?.requestId ?? ''}',
              payload: jsonEncode({
                'bridge_target': target,
                'session': {
                  'id': session.id,
                  'project_id': session.projectId,
                  'title': session.title,
                  'agent': session.agentId,
                  'status': _statusName(session.status),
                  'updated_at': session.updatedAt.toIso8601String(),
                  'unread_count': session.unreadCount,
                  'last_message_preview': session.lastMessagePreview,
                },
              }),
            ));
  }

  Future<void> showSessionErrorNotification(
    SessionSummary session,
    String body, {
    required String title,
  }) async {
    if (!appSettingsController.settings
            .allowsNotification(SettingsNotification.failure) ||
        visibleSessionId == session.id) {
      return;
    }
    final trimmedBody = truncateNotificationBody(
      body,
      appSettingsController.settings.notificationMaxChars,
    );
    if (trimmedBody.isEmpty) return;
    await _deliverOnce(
        session,
        'error',
        body,
        (target) => _show(
              id: activityNotificationId(session.id, error: true),
              title: title,
              body: trimmedBody,
              playSound: shouldPlayNotificationSound(
                appSettingsController.settings.notificationSoundMode,
                important: true,
              ),
              approval: false,
              payload: jsonEncode({
                'bridge_target': target,
                'session': {
                  'id': session.id,
                  'project_id': session.projectId,
                  'title': session.title,
                  'agent': session.agentId,
                  'status': _statusName(session.status),
                  'updated_at': session.updatedAt.toIso8601String(),
                  'unread_count': session.unreadCount,
                  'last_message_preview': session.lastMessagePreview,
                },
              }),
            ));
  }

  Future<void> showSessionInputNotification(
    SessionSummary session, {
    required String title,
    String? requestId,
  }) async {
    if (!appSettingsController.settings
            .allowsNotification(SettingsNotification.input) ||
        visibleSessionId == session.id) {
      return;
    }
    await _deliverOnce(
      session,
      'input',
      requestId ?? title,
      (target) => _show(
        id: _stableNotificationId('input:${session.id}'),
        title: title,
        body: session.title,
        playSound: shouldPlayNotificationSound(
          appSettingsController.settings.notificationSoundMode,
          important: true,
        ),
        approval: false,
        payload: jsonEncode({
          'bridge_target': target,
          'session': {
            'id': session.id,
            'project_id': session.projectId,
            'title': session.title,
            'agent': session.agentId,
            'status': _statusName(session.status),
            'updated_at': session.updatedAt.toIso8601String(),
            'unread_count': session.unreadCount,
          },
        }),
      ),
    );
  }

  Future<void> showRemoteSessionAlert({
    required String? payload,
    required String kind,
    required String? title,
  }) async {
    final session = _foregroundPushSession(payload);
    if (session == null) return;
    if (kind == 'input') {
      await showSessionInputNotification(session,
          title: title ?? session.title);
    } else if (kind == 'failure') {
      await showSessionErrorNotification(session, session.title,
          title: title ?? session.title);
    }
  }

  SessionSummary? _foregroundPushSession(String? payload) {
    if (payload == null) return null;
    try {
      final json = jsonDecode(payload);
      if (json is! Map<String, dynamic> ||
          json['session'] is! Map<String, dynamic>) {
        return null;
      }
      final target = json['bridge_target'];
      if (target != null && target != currentBridgeTarget) return null;
      return SessionSummary.fromJson(
        json['session'] as Map<String, dynamic>,
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Future<void> _show({
    required int id,
    required String title,
    required String body,
    required bool playSound,
    required bool approval,
    required String payload,
    String? tag,
  }) async {
    final epoch = _notificationEpochs[id];
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: _notificationDetails(
        playSound: playSound,
        approval: approval,
        tag: tag,
      ),
      payload: payload,
    );
    if (!playSound || kIsWeb || defaultTargetPlatform != TargetPlatform.linux) {
      return;
    }
    try {
      final linuxPlugin = _plugin.resolvePlatformSpecificImplementation<
          LinuxFlutterLocalNotificationsPlugin>();
      final capabilities = await linuxPlugin?.getCapabilities();
      if (capabilities?.sound == false && _notificationEpochs[id] == epoch) {
        await (_playLinuxSound ?? playLinuxNotificationSound)();
      }
    } catch (error) {
      debugPrint('Unable to play the Linux notification sound: $error');
    }
  }

  NotificationDetails _notificationDetails({
    required bool playSound,
    required bool approval,
    String? tag,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        playSound ? _replyChannelId : _silentReplyChannelId,
        playSound ? _replyChannelName : 'Silent Agent Replies',
        tag: tag,
        channelDescription: _replyChannelDescription,
        importance: playSound ? Importance.max : Importance.high,
        priority: Priority.high,
        playSound: playSound,
        enableVibration: playSound,
        ticker: 'Omni Code',
        category: approval
            ? AndroidNotificationCategory.status
            : AndroidNotificationCategory.message,
        visibility: NotificationVisibility.public,
        autoCancel: true,
        ongoing: false,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: playSound,
        presentBanner: true,
        presentList: true,
        threadIdentifier: _replyThreadId,
      ),
      macOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: playSound,
        presentBanner: true,
        presentList: true,
        threadIdentifier: _replyThreadId,
      ),
      linux: LinuxNotificationDetails(
        defaultActionName: _defaultActionName,
        sound: playSound ? ThemeLinuxSound('message-new-instant') : null,
        suppressSound: !playSound,
      ),
      windows: WindowsNotificationDetails(
        audio: playSound ? null : WindowsNotificationAudio.silent(),
      ),
    );
  }

  String _statusName(SessionStatus status) {
    switch (status) {
      case SessionStatus.idle:
        return 'idle';
      case SessionStatus.running:
        return 'running';
      case SessionStatus.awaitingApproval:
        return 'awaiting_approval';
      case SessionStatus.interrupted:
        return 'interrupted';
      case SessionStatus.waiting:
        return 'waiting';
      case SessionStatus.failed:
        return 'failed';
    }
  }
}

final notificationService = NotificationService();

bool shouldPlayNotificationSound(
  NotificationSoundMode mode, {
  required bool important,
}) {
  return switch (mode) {
    NotificationSoundMode.all => true,
    NotificationSoundMode.importantOnly => important,
    NotificationSoundMode.muted => false,
  };
}
