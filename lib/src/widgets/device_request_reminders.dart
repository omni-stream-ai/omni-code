import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_locale.dart';
import '../screens/device_access_screen.dart';
import '../services/local_bridge_setup.dart';
import '../services/notification_service.dart';

class DeviceRequestReminders extends StatefulWidget {
  const DeviceRequestReminders(
      {super.key,
      required this.navigatorKey,
      required this.access,
      this.notifications,
      required this.child});
  final GlobalKey<NavigatorState> navigatorKey;
  final LocalDeviceAccess? access;
  final NotificationService? notifications;
  final Widget child;

  @override
  State<DeviceRequestReminders> createState() => _DeviceRequestRemindersState();
}

class _DeviceRequestRemindersState extends State<DeviceRequestReminders>
    with WidgetsBindingObserver {
  final _directShown = <String>{};
  final _relayShown = <String>{};
  final _backgroundDirectShown = <String>{};
  final _backgroundRelayShown = <String>{};
  Timer? _timer;
  final _reading = <bool>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.access != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _check();
      });
      _timer = Timer.periodic(const Duration(seconds: 15), (_) => _check());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  void _check() {
    final access = widget.access;
    final state = WidgetsBinding.instance.lifecycleState;
    if (access == null ||
        !{
          AppLifecycleState.resumed,
          AppLifecycleState.hidden,
          AppLifecycleState.paused
        }.contains(state)) {
      return;
    }
    unawaited(_checkSource(access, relay: false));
    if (access is LocalRelayAccess) {
      unawaited(_checkSource(access, relay: true));
    }
  }

  Future<void> _checkSource(LocalDeviceAccess access,
      {required bool relay}) async {
    if (!_reading.add(relay)) return;
    try {
      final rows = await (relay
              ? relayAccessRows(access as LocalRelayAccess)
              : access.listDevices())
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      final state = WidgetsBinding.instance.lifecycleState;
      final background = state == AppLifecycleState.hidden ||
          state == AppLifecycleState.paused;
      if (!background && state != AppLifecycleState.resumed) return;
      final shown = background
          ? (relay ? _backgroundRelayShown : _backgroundDirectShown)
          : (relay ? _relayShown : _directShown);
      final navigator = widget.navigatorKey.currentState;
      final view = navigator?.overlay?.context;
      if (navigator == null || view == null || !view.mounted) return;
      final pending = {
        for (final row in rows)
          if (row['status'] == 'pending' && row['request_id'] is String)
            (relay
                ? row['request_id'] as String
                : directRequestReference(row['request_id'] as String)): row
      };
      shown.retainAll(pending.keys);
      final reference =
          pending.keys.where((key) => !shown.contains(key)).firstOrNull;
      if (reference == null) return;
      final labels = view.l10n;
      if (background) {
        await (widget.notifications ?? notificationService)
            .showDeviceRequestNotification(
                relay ? null : pending[reference]!['request_id'] as String,
                title: labels.deviceAccessTitle,
                body: relay
                    ? labels.deviceAccessBackgroundRelayRequest
                    : labels.deviceAccessBackgroundRequest)
            .timeout(const Duration(seconds: 12));
        shown.add(reference);
        return;
      }
      final device = pending[reference]!['device_name'] as String? ??
          labels.deviceAccessUnknownDevice;
      ScaffoldMessenger.of(view).showSnackBar(SnackBar(
          content: Text(relay
              ? labels.deviceAccessNewRelayRequest(
                  device, pending[reference]!['service_name'] as String)
              : labels.deviceAccessNewRequest(device)),
          action: SnackBarAction(
              label: labels.review,
              onPressed: () {
                if (navigator.mounted) {
                  navigator.push(MaterialPageRoute<void>(
                      builder: (_) => DeviceAccessScreen(
                          access: access,
                          initialDirectReference: relay ? null : reference)));
                }
              })));
      shown.add(reference);
    } on Exception {
      return;
    } on StateError {
      return;
    } finally {
      _reading.remove(relay);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
