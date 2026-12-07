import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/generated/app_localizations.dart';
import '../l10n/app_locale.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'link_context_menu.dart';
import 'message_markdown.dart';

class AssistantMessageBubble extends StatefulWidget {
  const AssistantMessageBubble({
    super.key,
    required this.messageId,
    required this.maxWidth,
    required this.markdown,
    required this.body,
    this.anchorKey,
    this.header,
    this.footer,
    this.loading = false,
    this.compactTopSpacing = false,
    this.compactBottomSpacing = false,
    this.padding,
    this.reserveCopySpace = true,
  });

  final String messageId, markdown;
  final double maxWidth;
  final Key? anchorKey;
  final Widget body;
  final Widget? header, footer;
  final bool loading, compactTopSpacing, compactBottomSpacing;
  final EdgeInsetsGeometry? padding;
  final bool reserveCopySpace;

  @override
  State<AssistantMessageBubble> createState() => _AssistantMessageBubbleState();
}

class _AssistantMessageBubbleState extends State<AssistantMessageBubble> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final showCopy = widget.markdown.trim().isNotEmpty;
    final brightness = Theme.of(context).brightness;
    return Align(
      alignment: Alignment.centerLeft,
      child: KeyedSubtree(
        key: widget.anchorKey,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovering = true),
          onExit: (_) => setState(() => _hovering = false),
          child: Container(
            key: ValueKey('assistant-message-bubble-${widget.messageId}'),
            margin: EdgeInsets.only(
              bottom: widget.compactBottomSpacing ? 0 : AppSpacing.stack,
            ),
            padding: widget.padding ??
                EdgeInsets.fromLTRB(
                  AppSpacing.card,
                  widget.compactTopSpacing ? AppSpacing.micro : AppSpacing.card,
                  AppSpacing.card,
                  widget.compactBottomSpacing
                      ? AppSpacing.micro
                      : AppSpacing.card,
                ),
            constraints: BoxConstraints(maxWidth: widget.maxWidth),
            decoration: BoxDecoration(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
            ),
            child: Stack(
              children: [
                Padding(
                  padding: EdgeInsets.only(
                      right: showCopy && widget.reserveCopySpace ? 32 : 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.header case final header?) header,
                      if (widget.loading)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: AppSpacing.tileY),
                            Text(
                              AppLocalizations.of(context)?.working ??
                                  'Working',
                              style: TextStyle(
                                height: 1.45,
                                color: AppColors.mutedSoftFor(brightness),
                              ),
                            ),
                          ],
                        )
                      else
                        widget.body,
                      if (widget.footer case final footer?) footer,
                    ],
                  ),
                ),
                if (showCopy)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Visibility(
                      visible: _hovering,
                      child: IconButton(
                        key: ValueKey(
                          'assistant-message-copy-markdown-${widget.messageId}',
                        ),
                        tooltip: AppLocalizations.of(context)?.copy ?? 'Copy',
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints.tightFor(
                          width: 32,
                          height: 32,
                        ),
                        padding: EdgeInsets.zero,
                        onPressed: () => Clipboard.setData(
                          ClipboardData(text: widget.markdown),
                        ),
                        icon: const Icon(Icons.content_copy_outlined, size: 16),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class MessageBody extends StatelessWidget {
  const MessageBody({
    super.key,
    required this.data,
    required this.textColor,
    required this.onTapLink,
    this.onSecondaryTapLink,
    this.markdownKey,
    this.showInlineImages = true,
    this.streaming = false,
    this.adaptiveTables = false,
    this.shrinkToContent = false,
    this.imageAlignment = Alignment.centerLeft,
    this.imageWrapAlignment = WrapAlignment.start,
    this.imageCards = const [],
    this.files = const [],
  });

  final String data;
  final Color textColor;
  final ValueChanged<String?> onTapLink;
  final LinkSecondaryTapCallback? onSecondaryTapLink;
  final Key? markdownKey;
  final bool showInlineImages, streaming, adaptiveTables, shrinkToContent;
  final Alignment imageAlignment;
  final WrapAlignment imageWrapAlignment;
  final List<Widget> imageCards, files;

  @override
  Widget build(BuildContext context) {
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (data.isNotEmpty)
          MessageMarkdown(
            key: markdownKey,
            data: data,
            theme: Theme.of(context),
            textColor: textColor,
            onTapLink: onTapLink,
            onSecondaryTapLink: onSecondaryTapLink,
            showImages: showInlineImages,
            streaming: streaming,
            adaptiveTables: adaptiveTables,
          ),
        if (imageCards.isNotEmpty) ...[
          if (data.isNotEmpty) const SizedBox(height: AppSpacing.compact),
          Align(
            alignment: imageAlignment,
            child: Wrap(
              spacing: AppSpacing.compact,
              runSpacing: AppSpacing.compact,
              alignment: imageWrapAlignment,
              children: imageCards,
            ),
          ),
        ],
        ...files,
      ],
    );
    return shrinkToContent && imageCards.isNotEmpty
        ? IntrinsicWidth(child: column)
        : column;
  }
}

class UserMessageBubble extends StatelessWidget {
  const UserMessageBubble({
    super.key,
    this.anchorKey,
    required this.messageId,
    required this.maxWidth,
    required this.body,
    required this.shrinkToContent,
    this.stateLabel,
    this.stateDescription,
    this.isQueued = false,
    this.isFailed = false,
    this.deliveryPending = false,
    this.deliveredQueued = false,
    this.onTapBubble,
    this.onWithdraw,
    this.onEdit,
    this.onRetry,
    this.retryLabel,
    this.onDismiss,
    this.backgroundColor,
    this.padding,
    this.bottomSpacing,
    this.radius,
  });

  final Key? anchorKey;
  final String messageId;
  final double maxWidth;
  final Widget body;
  final bool shrinkToContent;
  final String? stateLabel;
  final String? stateDescription;
  final bool isQueued;
  final bool isFailed;
  final bool deliveryPending, deliveredQueued;
  final VoidCallback? onTapBubble;
  final VoidCallback? onWithdraw;
  final VoidCallback? onEdit;
  final VoidCallback? onRetry;
  final String? retryLabel;
  final VoidCallback? onDismiss;
  final Color? backgroundColor;
  final EdgeInsetsGeometry? padding;
  final double? bottomSpacing, radius;

  bool get _showActions =>
      onWithdraw != null ||
      onEdit != null ||
      onRetry != null ||
      onDismiss != null;

  Future<void> _showActionsSheet(BuildContext context) async {
    final l10n = context.l10n;
    final brightness = Theme.of(context).brightness;
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onWithdraw != null)
              ListTile(
                leading: const Icon(Icons.undo_rounded),
                title: Text(l10n.withdrawMessage),
                onTap: () {
                  Navigator.of(context).pop();
                  onWithdraw?.call();
                },
              ),
            if (onEdit != null)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: Text(l10n.editMessage),
                onTap: () {
                  Navigator.of(context).pop();
                  onEdit?.call();
                },
              ),
            if (onRetry != null)
              ListTile(
                leading: Icon(
                  Icons.refresh_rounded,
                  color: AppColors.errorTextFor(brightness),
                ),
                title: Text(retryLabel ?? l10n.retry),
                onTap: () {
                  Navigator.of(context).pop();
                  onRetry?.call();
                },
              ),
            if (onDismiss != null)
              ListTile(
                leading: const Icon(Icons.close_rounded),
                title: Text(l10n.removeMessage),
                onTap: () {
                  Navigator.of(context).pop();
                  onDismiss?.call();
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final hasState = stateLabel != null;
    final usePendingSurface = deliveryPending || (hasState && !deliveredQueued);
    final statusColor = deliveredQueued
        ? AppColors.userMessageOnSurfaceFor(brightness)
        : isFailed
        ? AppColors.errorTextFor(brightness)
        : isQueued
            ? AppColors.warningTextFor(brightness)
            : AppColors.mutedSoftFor(brightness);
    return Align(
      alignment: Alignment.centerRight,
      child: KeyedSubtree(
        key: anchorKey,
        child: MouseRegion(
          key: ValueKey('user-message-hover-$messageId'),
          child: GestureDetector(
            onTap: onTapBubble,
            onLongPress: _showActions ? () => _showActionsSheet(context) : null,
            child: Container(
              key: ValueKey('user-message-bubble-$messageId'),
              // Preserve transcript spacing for messages already received.
              margin: EdgeInsets.only(
                  bottom: bottomSpacing ?? (hasState ? AppSpacing.stack : 34)),
              padding: padding ?? AppSpacing.cardPadding,
              constraints: BoxConstraints(maxWidth: maxWidth),
              decoration: BoxDecoration(
                color: isFailed
                    ? AppColors.errorBgFor(brightness)
                    : usePendingSurface
                        ? AppColors.tintSurfaceFor(
                            brightness,
                            AppColors.accentBlueFor(brightness),
                            darkAlpha: 0.06,
                            lightAlpha: 0.035,
                          )
                        : backgroundColor ??
                            AppColors.userMessageSurfaceFor(brightness),
                borderRadius:
                    BorderRadius.circular(radius ?? AppSpacing.radiusPanel),
                border: usePendingSurface
                    ? Border.all(
                        color: isFailed
                            ? AppColors.errorBorderFor(brightness)
                            : AppColors.outlineFor(brightness),
                      )
                    : null,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  body,
                  if (hasState) ...[
                    const SizedBox(height: AppSpacing.compact),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 34),
                      child: Row(
                        key: ValueKey('user-message-status-$messageId'),
                        mainAxisSize: shrinkToContent
                            ? MainAxisSize.min
                            : MainAxisSize.max,
                        children: [
                          Flexible(
                            fit:
                                shrinkToContent ? FlexFit.loose : FlexFit.tight,
                            child: Tooltip(
                              message: stateDescription ?? stateLabel!,
                              child: Semantics(
                                liveRegion: true,
                                label: stateDescription ?? stateLabel,
                                excludeSemantics: true,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      key: ValueKey(
                                        'user-message-status-dot-$messageId',
                                      ),
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: statusColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.compact),
                                    Flexible(
                                      child: Text(
                                        stateLabel!,
                                        style:
                                            theme.textTheme.bodySmall?.copyWith(
                                          color: statusColor,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (_showActions)
                            const SizedBox(width: AppSpacing.compact),
                          if (onWithdraw != null)
                            KeyedSubtree(
                              key: ValueKey(
                                'user-message-withdraw-action-$messageId',
                              ),
                              child: _buildMessageActionButton(
                                key: const Key('user-message-withdraw-action'),
                                tooltip: context.l10n.withdrawMessage,
                                icon: Icons.undo_rounded,
                                color: statusColor,
                                onPressed: onWithdraw!,
                              ),
                            ),
                          if (onEdit != null)
                            _buildMessageActionButton(
                              key: const Key('user-message-edit-action'),
                              tooltip: context.l10n.editMessage,
                              icon: Icons.edit_outlined,
                              color: AppColors.mutedSoftFor(brightness),
                              onPressed: onEdit!,
                            ),
                          if (onRetry != null)
                            _buildMessageActionButton(
                              key: const Key('user-message-retry-action'),
                              tooltip: retryLabel ?? context.l10n.retry,
                              icon: Icons.refresh_rounded,
                              color: AppColors.errorTextFor(brightness),
                              onPressed: onRetry!,
                            ),
                          if (onDismiss != null)
                            _buildMessageActionButton(
                              key: ValueKey(
                                'user-message-dismiss-action-$messageId',
                              ),
                              tooltip: context.l10n.removeMessage,
                              icon: Icons.close_rounded,
                              color: AppColors.mutedSoftFor(brightness),
                              onPressed: onDismiss!,
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMessageActionButton({
    required Key key,
    required String tooltip,
    required IconData icon,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      key: key,
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        backgroundColor: Colors.transparent,
        foregroundColor: color,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
        ),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 16),
    );
  }
}
