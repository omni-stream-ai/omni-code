import 'dart:async';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show ChangeNotifier, setEquals;

import '../bridge_client.dart';
import '../settings/app_settings.dart';
import 'notification_service.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp();
  }
}

class PushService extends ChangeNotifier {
  final DeviceInfoPlugin _deviceInfo = DeviceInfoPlugin();
  bool _backgroundHandlerRegistered = false;
  bool _remoteNotificationsRegistered = false;
  int? _registeredRevision;
  int? _observedRevision;
  Future<bool> _registrationTail = Future.value(false);
  FirebaseMessaging? _messaging;
  Set<SettingsNotification> _registeredDisabledNotifications = const {};
  NotificationSoundMode? _registeredSoundMode;
  NotificationSoundMode? _observedSoundMode;

  bool get remoteNotificationsRegistered =>
      _remoteNotificationsRegistered &&
      _registeredRevision == bridgeClient.connectionRevision;

  Set<SettingsNotification> get _pushPreferences => {
        for (final kind in appSettingsController.settings.disabledNotifications)
          if (kind == SettingsNotification.approval ||
              kind == SettingsNotification.reply ||
              kind == SettingsNotification.input ||
              kind == SettingsNotification.failure)
            kind,
      };

  bool get notificationSettingsPending =>
      _messaging != null &&
      (!remoteNotificationsRegistered ||
          !setEquals(_registeredDisabledNotifications, _pushPreferences) ||
          _registeredSoundMode !=
              appSettingsController.settings.notificationSoundMode);

  Future<bool> syncNotificationSettings() {
    final messaging = _messaging;
    if (messaging == null) return Future.value(true);
    final revision = bridgeClient.connectionRevision;
    return _registrationTail = _registrationTail.then<bool>((_) {
      if (revision != bridgeClient.connectionRevision) return false;
      return _registerCurrentDevice(messaging, revision);
    }).whenComplete(() {
      notifyListeners();
    });
  }

  Future<void> initialize() async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return;
    }
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      if (!_backgroundHandlerRegistered) {
        FirebaseMessaging.onBackgroundMessage(
            firebaseMessagingBackgroundHandler);
        _backgroundHandlerRegistered = true;
      }

      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      _messaging = messaging;
      _observedRevision = bridgeClient.connectionRevision;
      _observedSoundMode = appSettingsController.settings.notificationSoundMode;
      await syncNotificationSettings();
      appSettingsController.addListener(_onSettingsChanged);
      messaging.onTokenRefresh.listen((_) {
        unawaited(syncNotificationSettings());
      });

      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
      FirebaseMessaging.onMessageOpenedApp.listen(_handleRemoteMessage);
      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        _handleRemoteMessage(initialMessage);
      }
    } catch (_) {
      return;
    }
  }

  void _onSettingsChanged() {
    final revision = bridgeClient.connectionRevision;
    final mode = appSettingsController.settings.notificationSoundMode;
    if (_observedRevision == revision && _observedSoundMode == mode) return;
    _observedRevision = revision;
    _observedSoundMode = mode;
    notifyListeners();
    unawaited(syncNotificationSettings());
  }

  Future<bool> _registerCurrentDevice(
      FirebaseMessaging messaging, int revision) async {
    try {
      final token = await messaging.getToken();
      if (token == null || token.trim().isEmpty) return false;
      String? manufacturer;
      String? model;
      if (Platform.isAndroid) {
        final info = await _deviceInfo.androidInfo;
        manufacturer = info.manufacturer;
        model = info.model;
      }
      if (revision != bridgeClient.connectionRevision) return false;
      final disabled = _pushPreferences;
      final mode = appSettingsController.settings.notificationSoundMode;
      await bridgeClient.registerPushDevice(
        platform: Platform.operatingSystem,
        manufacturer: manufacturer,
        model: model,
        appVersion: null,
        fcmToken: token,
        miPushRegId: null,
        disabledNotifications: disabled,
        notificationSoundMode: mode,
        bridgeTarget: notificationService.currentBridgeTarget,
      );
      if (revision != bridgeClient.connectionRevision) return false;
      _registeredRevision = revision;
      _registeredDisabledNotifications = disabled;
      _registeredSoundMode = mode;
      _remoteNotificationsRegistered = true;
      return true;
    } catch (_) {
      return false;
    }
  }

  void _handleRemoteMessage(RemoteMessage message) {
    final payload = message.data['payload_json'] as String?;
    if (payload == null || payload.trim().isEmpty) {
      return;
    }
    notificationService.handleNotificationPayload(payload);
  }

  void _handleForegroundMessage(RemoteMessage message) {
    final payload = message.data['payload_json'] as String?;
    final notificationType = message.data['notification_type'] as String?;
    final title = message.notification?.title;
    final body = message.notification?.body;
    if (notificationType == 'input' || notificationType == 'failure') {
      unawaited(notificationService.showRemoteSessionAlert(
        payload: payload,
        kind: notificationType!,
        title: title,
      ));
      return;
    }
    unawaited(
      notificationType == 'approval_request'
          ? notificationService.showRemoteApprovalRequestNotification(
              payload: payload,
              title: title,
              body: body,
            )
          : notificationService.showRemoteAssistantReplyNotification(
              payload: payload,
              body: body,
            ),
    );
  }
}

final pushService = PushService();
