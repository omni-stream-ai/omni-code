import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';

import '../theme/app_theme.dart';
import 'session_call_mode_view.dart';

@Preview(name: 'Voice call bar', group: 'Session', size: Size(390, 150))
Widget sessionCallModeLightPreview() => _buildPreview(Brightness.light);

@Preview(name: 'Voice call bar (dark)', group: 'Session', size: Size(390, 150))
Widget sessionCallModeDarkPreview() => _buildPreview(Brightness.dark);

Widget _buildPreview(Brightness brightness) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.lightTheme,
    darkTheme: AppTheme.darkTheme,
    themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SessionCallModeView(
            statusText: 'Listening',
            subtitle: 'How did the regression tests go?',
            subtitlesVisible: true,
            muted: false,
            muteTooltip: 'Mute microphone',
            subtitleToggleTooltip: 'Hide captions',
            closeTooltip: 'End call',
            onMutePressed: () {},
            onSubtitleTogglePressed: () {},
            onClosePressed: () {},
          ),
        ),
      ),
    ),
  );
}
