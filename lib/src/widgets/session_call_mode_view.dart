import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import '../services/conversation_voice_call.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'workspace_assistant_style.dart';

AppLocalizations voiceCallLocalizations(BuildContext context) =>
    AppLocalizations.of(context) ??
    lookupAppLocalizations(Locale(
        Localizations.localeOf(context).languageCode == 'zh' ? 'zh' : 'en'));

class VoiceCallEntry extends StatelessWidget {
  const VoiceCallEntry(
      {super.key,
      this.buttonKey,
      required this.tooltip,
      required this.onPressed});

  final Key? buttonKey;

  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return IconButton(
      key: buttonKey,
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        foregroundColor: WorkspaceAssistantStyle.accent(brightness),
        minimumSize: const Size.square(48),
        backgroundColor: Colors.transparent,
        side: BorderSide.none,
      ),
      icon: const VoiceHeadsetIcon(),
    );
  }
}

class VoiceHeadsetIcon extends StatelessWidget {
  const VoiceHeadsetIcon({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size.square(22),
      painter: _HeadsetPainter(IconTheme.of(context).color!),
    );
  }
}

class _HeadsetPainter extends CustomPainter {
  const _HeadsetPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(3, 14)
        ..lineTo(3, 12)
        ..cubicTo(3, 7, 7, 3, 12, 3)
        ..cubicTo(17, 3, 21, 7, 21, 12)
        ..lineTo(21, 17)
        ..quadraticBezierTo(21, 21, 17, 21)
        ..lineTo(13, 21),
      pen,
    );
    for (final x in [3.0, 16.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(x, 12, 5, 6), const Radius.circular(1.5)),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(_HeadsetPainter oldDelegate) => color != oldDelegate.color;
}

class SessionCallModeView extends StatelessWidget {
  const SessionCallModeView({
    super.key,
    required this.statusText,
    required this.subtitle,
    required this.subtitlesVisible,
    required this.muted,
    required this.muteTooltip,
    required this.subtitleToggleTooltip,
    required this.closeTooltip,
    required this.onMutePressed,
    required this.onSubtitleTogglePressed,
    required this.onClosePressed,
    this.isStarting = false,
    this.statusIsError = false,
    this.subtitleMuted = false,
  });

  final String statusText,
      subtitle,
      muteTooltip,
      subtitleToggleTooltip,
      closeTooltip;
  final bool subtitlesVisible, muted, isStarting, statusIsError, subtitleMuted;
  final VoidCallback onMutePressed, onSubtitleTogglePressed, onClosePressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final accent = WorkspaceAssistantStyle.accent(brightness);
    final tint = WorkspaceAssistantStyle.tint(brightness);
    final error = AppColors.errorTextFor(brightness);
    final foreground = statusIsError ? error : accent;
    return Material(
      key: const Key('call-mode-screen'),
      color: AppColors.surfaceFor(brightness),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusTile),
        side: BorderSide(color: WorkspaceAssistantStyle.line(brightness)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (isStarting)
                  SizedBox.square(
                    key: const Key('call-mode-realtime-starting-spinner'),
                    dimension: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: foreground),
                  )
                else
                  Icon(Icons.graphic_eq_rounded, color: foreground, size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      statusText,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium
                          ?.copyWith(color: foreground),
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('call-mode-primary-button'),
                  tooltip: muteTooltip,
                  isSelected: muted,
                  style: IconButton.styleFrom(
                    foregroundColor: accent,
                    backgroundColor: muted ? tint : tint.withValues(alpha: .55),
                    side: BorderSide.none,
                  ),
                  onPressed: onMutePressed,
                  icon: const Icon(Icons.mic_none_rounded, size: 20),
                  selectedIcon: const Icon(Icons.mic_off_outlined, size: 20),
                ),
                IconButton(
                  key: const Key('call-mode-subtitle-toggle-button'),
                  tooltip: subtitleToggleTooltip,
                  isSelected: subtitlesVisible,
                  style: IconButton.styleFrom(
                    foregroundColor: accent,
                    backgroundColor:
                        subtitlesVisible ? tint : tint.withValues(alpha: .55),
                    side: BorderSide.none,
                  ),
                  onPressed: onSubtitleTogglePressed,
                  icon: const Icon(Icons.closed_caption_off_outlined, size: 20),
                  selectedIcon:
                      const Icon(Icons.closed_caption_outlined, size: 20),
                ),
                IconButton(
                  key: const Key('call-mode-close-button'),
                  tooltip: closeTooltip,
                  style: IconButton.styleFrom(
                    foregroundColor: error,
                    backgroundColor: error.withValues(alpha: .10),
                  ),
                  onPressed: onClosePressed,
                  icon: const Icon(Icons.call_end_rounded, size: 20),
                ),
              ],
            ),
            if (subtitlesVisible && subtitle.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                child: Text(
                  subtitle,
                  key: const Key('call-mode-body-text'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: subtitleMuted ? FontWeight.w600 : null,
                    color: subtitleMuted
                        ? AppColors.mutedSoftFor(brightness)
                            .withValues(alpha: .8)
                        : null,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class ManagedConversationCallBar extends StatelessWidget {
  const ManagedConversationCallBar({super.key, required this.call, this.onEnd});

  final ConversationVoiceCall call;
  final VoidCallback? onEnd;

  @override
  Widget build(BuildContext context) {
    final l10n = voiceCallLocalizations(context);
    return SessionCallModeView(
      statusText: call.muted
          ? l10n.callMuted
          : switch (call.phase) {
              ConversationCallPhase.connecting =>
                l10n.callModePreparingListeningLabel,
              ConversationCallPhase.listening =>
                l10n.callModeListeningReadyLabel,
              ConversationCallPhase.working => l10n.callModeWorking,
              ConversationCallPhase.speaking => l10n.callModeSpeaking,
            },
      subtitle: call.subtitle,
      subtitlesVisible: call.captions,
      muted: call.muted,
      muteTooltip: call.muted ? l10n.callUnmute : l10n.callMute,
      subtitleToggleTooltip: call.captions
          ? l10n.hideCallModeSubtitles
          : l10n.showCallModeSubtitles,
      closeTooltip: l10n.stopCallMode,
      isStarting: call.phase == ConversationCallPhase.connecting,
      onMutePressed: () => unawaited(call.toggleMute()),
      onSubtitleTogglePressed: call.toggleCaptions,
      onClosePressed: onEnd ?? () => unawaited(call.stop()),
    );
  }
}
