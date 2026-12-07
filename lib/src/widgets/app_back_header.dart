import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

class AppBackHeader extends StatelessWidget {
  const AppBackHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onTap,
    this.titleStyle,
    this.subtitleStyle,
    this.subtitleIcon,
    this.leadingIcon = Icons.arrow_back_rounded,
    this.tooltip,
    this.maxTitleLines = 1,
    this.titleOverflow = TextOverflow.ellipsis,
    this.showLeadingIcon = true,
    this.toolbar = false,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final TextStyle? titleStyle;
  final TextStyle? subtitleStyle;
  final IconData? subtitleIcon;
  final IconData leadingIcon;
  final String? tooltip;
  final int maxTitleLines;
  final TextOverflow titleOverflow;
  final bool showLeadingIcon;
  final bool toolbar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final backOverlayColor = WidgetStateProperty.resolveWith<Color?>((states) {
      if (states.contains(WidgetState.pressed)) {
        return AppColors.textSoftFor(brightness).withValues(alpha: 0.14);
      }
      if (states.contains(WidgetState.hovered) ||
          states.contains(WidgetState.focused)) {
        return AppColors.textSoftFor(brightness).withValues(alpha: 0.08);
      }
      return null;
    });

    return Tooltip(
      message: tooltip ?? MaterialLocalizations.of(context).backButtonTooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap ?? () => Navigator.of(context).maybePop(),
          borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
          overlayColor: backOverlayColor,
          child: Padding(
            padding: toolbar
                ? const EdgeInsetsDirectional.only(start: AppSpacing.micro)
                : const EdgeInsets.symmetric(
                    horizontal: AppSpacing.micro,
                    vertical: AppSpacing.textTight,
                  ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final hasBoundedWidth = constraints.hasBoundedWidth;
                final titleWidget = Text(
                  title,
                  style: titleStyle,
                  maxLines: maxTitleLines,
                  overflow: titleOverflow,
                  softWrap: false,
                );
                final subtitleText = subtitle?.trim();
                final resolvedSubtitleStyle = subtitleStyle ??
                    theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.mutedFor(brightness),
                      fontWeight: FontWeight.w600,
                    );
                Widget buildSubtitle(String text) => Text(
                      text,
                      style: resolvedSubtitleStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                    );
                final contentWidget =
                    subtitleText == null || subtitleText.isEmpty
                        ? titleWidget
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              titleWidget,
                              const SizedBox(height: 2),
                              if (subtitleIcon case final icon?)
                                Row(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(icon,
                                      size: 13,
                                      color: resolvedSubtitleStyle?.color),
                                  const SizedBox(width: 5),
                                  if (hasBoundedWidth)
                                    Flexible(child: buildSubtitle(subtitleText))
                                  else
                                    buildSubtitle(subtitleText),
                                ])
                              else
                                buildSubtitle(subtitleText),
                            ],
                          );

                return Row(
                  mainAxisSize:
                      hasBoundedWidth ? MainAxisSize.max : MainAxisSize.min,
                  children: [
                    if (showLeadingIcon) ...[
                      SizedBox(
                        width: toolbar ? 48 : 34,
                        height: toolbar ? 48 : 34,
                        child: Icon(
                          leadingIcon,
                          size: toolbar ? 22 : 20,
                          color: theme.iconTheme.color,
                        ),
                      ),
                      SizedBox(
                          width:
                              toolbar ? AppSpacing.micro : AppSpacing.compact),
                    ],
                    if (hasBoundedWidth)
                      Flexible(child: contentWidget)
                    else
                      contentWidget,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
