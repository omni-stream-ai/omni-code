import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import 'app_card.dart';

const _actionSize = 44.0;

ButtonStyle pluginIconButtonStyle(BuildContext context,
    {bool outlined = false}) {
  final scheme = Theme.of(context).colorScheme;
  return IconButton.styleFrom(
    foregroundColor: scheme.onSurfaceVariant,
    backgroundColor:
        outlined ? scheme.surfaceContainerLowest : Colors.transparent,
    side: outlined ? BorderSide(color: scheme.outlineVariant) : BorderSide.none,
    minimumSize: const Size.square(_actionSize),
    padding: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
    ),
    visualDensity: VisualDensity.standard,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );
}

ButtonStyle pluginPrimaryButtonStyle(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return FilledButton.styleFrom(
    backgroundColor: scheme.primaryContainer,
    foregroundColor: scheme.onPrimaryContainer,
    minimumSize: const Size(0, _actionSize),
    textStyle: Theme.of(context)
        .textTheme
        .labelLarge
        ?.copyWith(fontWeight: FontWeight.w600),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
    ),
    visualDensity: VisualDensity.standard,
  );
}

InputDecoration pluginSearchDecoration(
  BuildContext context, {
  required String hint,
  Widget? clearButton,
}) {
  final scheme = Theme.of(context).colorScheme;
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
    borderSide: BorderSide(color: scheme.outlineVariant),
  );
  return InputDecoration(
    hintText: hint,
    hintStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: scheme.onSurfaceVariant),
    prefixIcon:
        Icon(Icons.search_rounded, size: 17, color: scheme.onSurfaceVariant),
    suffixIcon: clearButton,
    prefixIconConstraints:
        const BoxConstraints(minWidth: 37, minHeight: _actionSize),
    suffixIconConstraints:
        const BoxConstraints(minWidth: _actionSize, minHeight: _actionSize),
    isDense: true,
    filled: true,
    fillColor: scheme.surfaceContainerLowest,
    enabledBorder: border,
    focusedBorder: border.copyWith(
      borderSide: BorderSide(color: scheme.primary),
    ),
    contentPadding: const EdgeInsets.symmetric(vertical: AppSpacing.stack),
  );
}

class PluginList extends StatelessWidget {
  const PluginList({super.key, required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      flat: true,
      padding: EdgeInsets.zero,
      color: scheme.surfaceContainerLowest,
      borderSide: BorderSide(color: scheme.outlineVariant),
      child: Column(children: [
        for (final (index, row) in rows.indexed) ...[
          if (index > 0)
            const Divider(
                height: 1,
                indent: AppSpacing.tileX,
                endIndent: AppSpacing.tileX),
          row,
        ],
      ]),
    );
  }
}

class PluginEmptyState extends StatelessWidget {
  const PluginEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? description;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final divider = scheme.outlineVariant;
    return AppCard(
      flat: true,
      color: scheme.surfaceContainerLowest,
      borderSide: BorderSide(color: divider),
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.block, vertical: AppSpacing.section),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                ),
                child: Icon(icon, size: 24, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.stack),
              Text(title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface)),
              if (description case final text?) ...[
                const SizedBox(height: AppSpacing.micro),
                Text(text,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13,
                        height: 1.35,
                        color: scheme.onSurfaceVariant)),
              ],
              if (action case final button?) ...[
                const SizedBox(height: AppSpacing.stack),
                button,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class PluginRow extends StatelessWidget {
  const PluginRow({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    required this.active,
    required this.status,
    this.source,
    this.action,
    this.onTap,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool active;
  final String status;
  final String? source;
  final Widget? action;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final statusColor = active ? scheme.primary : muted;
    final panel = scheme.surface;
    final small = theme.textTheme.bodySmall
        ?.copyWith(fontSize: 12, fontWeight: FontWeight.w400, color: muted);
    final detailText = Text(detail,
        maxLines: compact ? 1 : 2,
        overflow: TextOverflow.ellipsis,
        style: small);
    return ListTile(
      minTileHeight: compact ? 56 : 72,
      minVerticalPadding: 0,
      horizontalTitleGap: AppSpacing.compact,
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.tileX),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard)),
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(icon, size: 18, color: muted),
      ),
      title: Text(title,
          maxLines: compact ? 1 : 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface)),
      subtitle: source == null
          ? detailText
          : Wrap(
              spacing: AppSpacing.stackTight,
              runSpacing: AppSpacing.micro,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    child: Text(source!,
                        style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 11,
                            color: muted,
                            fontWeight: FontWeight.w500)),
                  ),
                ),
                if (detail.isNotEmpty) detailText,
              ],
            ),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: AppSpacing.stackTight),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 84),
          child: Text(status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: small?.copyWith(
                  fontWeight: FontWeight.w500, color: statusColor)),
        ),
        const SizedBox(width: AppSpacing.compact),
        SizedBox(
          width: _actionSize,
          child: action ??
              (onTap == null
                  ? null
                  : Icon(Icons.chevron_right_rounded, size: 18, color: muted)),
        ),
      ]),
      onTap: onTap,
    );
  }
}
