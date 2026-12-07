import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'app_skeleton.dart';

class SkillSuggestionStatus extends StatelessWidget {
  const SkillSuggestionStatus({
    super.key,
    this.loading = false,
    this.onRetry,
  });

  final bool loading;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final retry = onRetry;
    if (loading) {
      return Semantics(
        key: const Key('skill-suggestions-skeleton'),
        label: zh ? '正在加载技能' : 'Loading skills',
        liveRegion: true,
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (title, description) in [
                (112.0, 180.0),
                (88.0, 148.0)
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.card,
                    vertical: AppSpacing.compact,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppSkeletonBlock(height: 12, width: title),
                      const SizedBox(height: AppSpacing.micro),
                      AppSkeletonBlock(height: 8, width: description),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }
    final label = retry != null
        ? (zh ? '暂时无法加载技能' : 'Could not load skills')
        : (zh ? '没有匹配的技能' : 'No matching skills');
    final color = AppColors.textSoftFor(theme.brightness);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.card),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: [
            Icon(
              retry == null ? Icons.search_rounded : Icons.info_outline_rounded,
              size: 16,
              color: color,
            ),
            const SizedBox(width: AppSpacing.compact),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(color: color),
                ),
              ),
            ),
            if (retry != null)
              TextButton(
                onPressed: retry,
                child: Text(zh ? '重试' : 'Retry'),
              ),
          ],
        ),
      ),
    );
  }
}
