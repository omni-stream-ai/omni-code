import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/app.dart';
import 'src/services/session_preview_destination.dart';
import 'src/widgets/session_preview_window.dart';
import 'src/services/notification_service.dart';
import 'src/services/push_service.dart';
import 'src/services/sentry_service.dart';
import 'src/services/video_playback.dart';
import 'src/settings/app_settings.dart';

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  initializeVideoPlayback();
  usePathUrlStrategy();
  await appSettingsController.load();
  final preview = SessionPreviewDestination.fromBrowserLocation(Uri.base) ??
      arguments
          .map((argument) =>
              SessionPreviewDestination.parse(Uri.tryParse(argument)))
          .nonNulls
          .firstOrNull;
  await runWithSentry(
    () => _bootstrapApplication(preview),
    reportingEnabled: appSettingsController.settings.errorReportingEnabled,
  );
}

void _bootstrapApplication(SessionPreviewDestination? preview) {
  if (preview != null) {
    runApp(SentryWidget(child: SessionPreviewWindow(destination: preview)));
    return;
  }
  runApp(ProviderScope(child: SentryWidget(child: const OmniCodeApp())));
  // Optional platform services must start after this window has rendered.
  // A desktop process opening another window can initialize native plugins
  // while its first frame is still being scheduled.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_initializeServices());
  });
}

Future<void> _initializeServices() async {
  try {
    await notificationService.initialize();
  } catch (error, stackTrace) {
    await captureHandledException(
      error,
      stackTrace,
      service: 'notifications',
    );
  }
  try {
    await pushService.initialize();
  } catch (error, stackTrace) {
    await captureHandledException(error, stackTrace, service: 'push');
  }
}
