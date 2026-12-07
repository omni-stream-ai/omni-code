import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_locale.dart';
import '../models.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

class SessionExecutionStatusCard extends StatefulWidget {
  const SessionExecutionStatusCard(
      {super.key,
      required this.health,
      required this.onCheck,
      required this.onStopAndContinue,
      this.showOnDemand = false,
      this.onDismiss,
      this.now});

  final ExecutionHealth health;
  final Future<bool> Function() onCheck;
  final Future<void> Function()? onStopAndContinue;
  final bool showOnDemand;
  final VoidCallback? onDismiss;
  final DateTime Function()? now;

  @override
  State<SessionExecutionStatusCard> createState() =>
      _SessionExecutionStatusCardState();
}

class _SessionExecutionStatusCardState
    extends State<SessionExecutionStatusCard> {
  Timer? _timer;
  bool _checking = false;
  bool _recovering = false;
  bool _showReminder = false;
  DateTime? _quietUntil;
  String? _actionError;

  DateTime get _now => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _updateReminder();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      setState(_updateReminder);
    });
  }

  @override
  void didUpdateWidget(covariant SessionExecutionStatusCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.health.lastProgressAt.isAfter(oldWidget.health.lastProgressAt)) {
      _quietUntil = null;
      _actionError = null;
      _showReminder = false;
    } else {
      _updateReminder();
    }
  }

  void _updateReminder() {
    final now = _now;
    final until = _quietUntil;
    if (until != null && now.isBefore(until)) return;
    _quietUntil = null;
    // Status checks can change the phase without advancing the turn.
    _showReminder = _showReminder || widget.health.needsAttention(now);
  }

  void _dismiss() {
    final now = _now;
    setState(() {
      if (_showReminder || widget.health.needsAttention(now)) {
        _quietUntil = now.add(const Duration(minutes: 5));
      }
      _showReminder = false;
      _actionError = null;
    });
    widget.onDismiss?.call();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    if (_checking || _recovering) return;
    final progressAt = widget.health.lastProgressAt;
    setState(() {
      _checking = true;
      _actionError = null;
    });
    try {
      final requested = await widget.onCheck();
      if (mounted &&
          !requested &&
          !widget.health.lastProgressAt.isAfter(progressAt)) {
        setState(() => _actionError = context.l10n.executionCheckUnavailable);
      }
    } catch (_) {
      if (mounted && !widget.health.lastProgressAt.isAfter(progressAt)) {
        setState(() => _actionError = context.l10n.executionCheckFailed);
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _stopAndContinue() async {
    if (_checking || _recovering) return;
    final stopAndContinue = widget.onStopAndContinue;
    if (stopAndContinue == null) return;
    final progressAt = widget.health.lastProgressAt;
    setState(() {
      _recovering = true;
      _actionError = null;
    });
    try {
      await stopAndContinue();
    } catch (_) {
      if (mounted && !widget.health.lastProgressAt.isAfter(progressAt)) {
        setState(() => _actionError = context.l10n.executionRecoveryFailed);
      }
    } finally {
      if (mounted) setState(() => _recovering = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final health = widget.health;
    if (health.phase == ExecutionPhase.awaitingApproval ||
        (!_showReminder && !widget.showOnDemand)) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final now = _now;
    final elapsed = now.difference(health.lastProgressAt);
    final progress = elapsed.inMinutes > 0
        ? l10n.executionNoProgressMinutes(elapsed.inMinutes)
        : elapsed.inSeconds >= 15
            ? l10n.executionNoProgressSeconds(elapsed.inSeconds)
            : l10n.executionRecentProgress;
    final phase = switch (health.phase) {
      ExecutionPhase.starting => l10n.executionStarting,
      ExecutionPhase.thinking => l10n.executionThinking,
      ExecutionPhase.runningCommand => l10n.executionRunningCommand,
      ExecutionPhase.awaitingApproval => l10n.executionAwaitingApproval,
      ExecutionPhase.retrying => l10n.executionRetrying,
      ExecutionPhase.waitingForTool => l10n.executionWaitingForTool,
      ExecutionPhase.background => l10n.executionBackground,
      ExecutionPhase.unconfirmed => l10n.executionUnconfirmed,
    };
    final checkPending = health.checkStartedAt != null &&
        now.difference(health.checkStartedAt!).inSeconds < 30;
    final checking = _checking || checkPending;
    final providerReason = switch (health.checkError) {
      'provider_waiting_on_approval' => l10n.executionProviderApproval,
      'provider_waiting_on_user_input' => l10n.executionProviderInput,
      'provider_idle_without_turn_completion' => l10n.executionProviderIdle,
      'provider_system_error' ||
      'provider_thread_not_loaded' =>
        l10n.executionProviderError,
      _ => null,
    };
    final checkError = providerReason ??
        (health.checkError == 'timeout' ||
                (health.checkStartedAt != null && !checkPending)
            ? l10n.executionCheckTimeout
            : health.checkError != null
                ? l10n.executionCheckFailed
                : null);
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final muted = AppColors.mutedSoftFor(brightness);
    final surface = AppColors.panelFor(brightness);
    final accent = AppColors.assistantActionFor(brightness);
    final busy = checking || _recovering;
    final detailStyle = theme.textTheme.bodySmall?.copyWith(color: muted);
    return Material(
      key: const Key('session-execution-status'),
      color: surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        side: BorderSide(color: AppColors.outlineFor(brightness)),
      ),
      child: Padding(
        padding: AppSpacing.tilePadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: _showReminder
                        ? AppColors.warningSurfaceFor(brightness)
                        : AppColors.surfaceAltFor(brightness),
                    borderRadius:
                        BorderRadius.circular(AppSpacing.radiusControl),
                  ),
                  child: Icon(
                    Icons.schedule_outlined,
                    size: 16,
                    color: _showReminder
                        ? AppColors.warningTextFor(brightness)
                        : muted,
                  ),
                ),
                const SizedBox(width: AppSpacing.fieldGap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.executionStatusTitle,
                          style: theme.textTheme.labelLarge),
                      const SizedBox(height: AppSpacing.textStack),
                      Text('$phase · $progress', style: detailStyle),
                    ],
                  ),
                ),
                IconButton(
                  key: const Key('session-execution-dismiss'),
                  tooltip: l10n.close,
                  onPressed: _recovering ? null : _dismiss,
                  color: muted,
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(
                start: 32 + AppSpacing.fieldGap,
                top: AppSpacing.compact,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_actionError ?? checkError case final String message)
                    Padding(
                      padding:
                          const EdgeInsets.only(bottom: AppSpacing.compact),
                      child: Text(message, style: detailStyle),
                    ),
                  Wrap(
                    spacing: AppSpacing.compact,
                    runSpacing: AppSpacing.micro,
                    children: [
                      TextButton.icon(
                        key: const Key('session-execution-check'),
                        onPressed: busy ? null : _check,
                        style: TextButton.styleFrom(
                          foregroundColor: accent,
                          backgroundColor: AppColors.tintSurfaceFor(
                            brightness,
                            accent,
                          ),
                          minimumSize: const Size(0, kMinInteractiveDimension),
                        ),
                        icon: checking
                            ? const SizedBox.square(
                                dimension: 14,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.refresh_rounded, size: 16),
                        label: Text(checking
                            ? l10n.executionChecking
                            : l10n.executionCheck),
                      ),
                      if (_showReminder)
                        TextButton(
                          key: const Key('session-execution-wait'),
                          onPressed: _recovering ? null : _dismiss,
                          style: TextButton.styleFrom(foregroundColor: muted),
                          child: Text(l10n.executionKeepWaiting),
                        ),
                      if (_showReminder && widget.onStopAndContinue != null)
                        OutlinedButton(
                          key: const Key('session-execution-stop-continue'),
                          onPressed: busy ? null : _stopAndContinue,
                          child: Text(_recovering
                              ? l10n.executionRecovering
                              : l10n.executionStopContinue),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
