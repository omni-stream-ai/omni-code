import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

class ReplyRecoveryCard extends StatefulWidget {
  const ReplyRecoveryCard({
    super.key,
    required this.nextAttempt,
    required this.onRetry,
  });

  /// Null while the controller is fetching the current reply.
  final DateTime? nextAttempt;
  final VoidCallback onRetry;

  @override
  State<ReplyRecoveryCard> createState() => _ReplyRecoveryCardState();
}

class _ReplyRecoveryCardState extends State<ReplyRecoveryCard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _restartTicker();
  }

  @override
  void didUpdateWidget(ReplyRecoveryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.nextAttempt != oldWidget.nextAttempt) _restartTicker();
  }

  void _restartTicker() {
    _timer?.cancel();
    if (widget.nextAttempt case final deadline?) {
      _timer = Timer.periodic(const Duration(milliseconds: 250), (timer) {
        if (!DateTime.now().isBefore(deadline)) timer.cancel();
        setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final danger = AppColors.errorTextFor(theme.brightness);
    final deadline = widget.nextAttempt;
    final detail = deadline == null
        ? l10n.sessionFetchingReply
        : l10n.sessionReplyRetryCountdown(
            (deadline.difference(DateTime.now()).inMilliseconds / 1000)
                .ceil()
                .clamp(0, 2147483647),
          );
    return Container(
      decoration: BoxDecoration(
        color: AppColors.errorBgFor(theme.brightness),
        borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
      ),
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.tileX, vertical: AppSpacing.compact),
      child: Row(
        children: [
          Icon(Icons.error_rounded, size: 18, color: danger),
          const SizedBox(width: AppSpacing.compact),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.sessionReplyUnavailable,
                    style: theme.textTheme.labelLarge?.copyWith(color: danger)),
                Text(detail, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          if (deadline != null)
            TextButton(
              onPressed: widget.onRetry,
              child: Text(l10n.sessionRetryFetchNow),
            ),
        ],
      ),
    );
  }
}
