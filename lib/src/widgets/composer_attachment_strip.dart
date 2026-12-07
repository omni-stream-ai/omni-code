import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/composer_attachments.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

class ComposerAttachmentStrip extends StatelessWidget {
  const ComposerAttachmentStrip({
    super.key,
    required this.attachments,
    required this.keyPrefix,
    required this.removeLabel,
    this.onRemove,
    this.height = 100,
    this.backgroundColor,
    this.borderColor,
  });

  final List<ComposerAttachment> attachments;
  final String keyPrefix, removeLabel;
  final ValueChanged<int>? onRemove;
  final double height;
  final Color? backgroundColor, borderColor;

  Widget _imagePreview(ComposerAttachment attachment, Brightness brightness) {
    Widget errorBuilder(
            BuildContext context, Object error, StackTrace? stack) =>
        Container(
          color: AppColors.panelFor(brightness),
          alignment: Alignment.center,
          child: Icon(
            Icons.broken_image_outlined,
            color: AppColors.mutedFor(brightness),
            size: 20,
          ),
        );

    return kIsWeb
        ? Image.network(attachment.path,
            fit: BoxFit.cover, errorBuilder: errorBuilder)
        : Image.file(File(attachment.path),
            fit: BoxFit.cover, errorBuilder: errorBuilder);
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return SizedBox(
      height: height,
      child: ListView.separated(
        key: ValueKey('$keyPrefix-pending-image-strip'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(top: 6, right: 6),
        itemCount: attachments.length,
        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.compact),
        itemBuilder: (context, index) {
          final attachment = attachments[index];
          return Container(
            key: ValueKey('$keyPrefix-pending-image-$index'),
            width: 136,
            decoration: BoxDecoration(
              color: backgroundColor ?? AppColors.panelDeepFor(brightness),
              borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
              border: Border.all(
                  color: borderColor ?? AppColors.outlineStrongFor(brightness)),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
                    child: attachment.isImage
                        ? _imagePreview(attachment, brightness)
                        : Container(
                            color: AppColors.panelFor(brightness),
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.compact,
                              vertical: AppSpacing.compact,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              attachment.fileName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(
                                    color: AppColors.textFor(brightness),
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                  ),
                ),
                Positioned(
                  top: -6,
                  right: -6,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.surfaceFor(brightness).withValues(
                        alpha: 0.92,
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.outlineStrongFor(brightness),
                      ),
                    ),
                    child: IconButton(
                      key: ValueKey('$keyPrefix-remove-pending-image-$index'),
                      tooltip: removeLabel,
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints.tightFor(
                        width: 28,
                        height: 28,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed:
                          onRemove == null ? null : () => onRemove!(index),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: AppColors.textFor(brightness),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
