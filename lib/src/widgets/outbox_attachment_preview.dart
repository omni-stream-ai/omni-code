import 'dart:typed_data';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

class OutboxAttachmentPreview extends StatefulWidget {
  const OutboxAttachmentPreview({
    super.key,
    required this.fileName,
    required this.label,
    required this.uploading,
    this.readImage,
    this.openUploaded,
    this.error,
    this.sizeBytes,
  });

  final String fileName, label;
  final String? error;
  final int? sizeBytes;
  final bool uploading;
  final Future<Uint8List> Function()? readImage;
  final VoidCallback? openUploaded;

  @override
  State<OutboxAttachmentPreview> createState() =>
      _OutboxAttachmentPreviewState();
}

class _OutboxAttachmentPreviewState extends State<OutboxAttachmentPreview> {
  late final Future<Uint8List>? _image = widget.readImage?.call();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final panel = AppColors.panelFor(brightness);
    final danger = AppColors.errorTextFor(brightness);
    return Semantics(
      label: widget.error == null
          ? widget.fileName
          : '${widget.fileName}. ${widget.error}',
      child: Container(
        width: _image == null ? 136 : 112,
        height: 74,
        decoration: BoxDecoration(
          color: panel,
          border: widget.error == null ? null : Border.all(color: danger),
          borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_image case final image?)
              FutureBuilder<Uint8List>(
                future: image,
                builder: (context, snapshot) => snapshot.hasData
                    ? InkWell(
                        onTap: widget.openUploaded ??
                            () => showDialog<void>(
                                  context: context,
                                  builder: (context) => Dialog(
                                    child: InteractiveViewer(
                                        child: _buildImage(snapshot.data!)),
                                  ),
                                ),
                        child: _buildImage(snapshot.data!, fit: BoxFit.cover),
                      )
                    : _buildFile(context),
              )
            else
              _buildFile(context),
            PositionedDirectional(
              bottom: 5,
              start: 5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.surfaceFor(brightness),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Text(
                      _image == null && widget.sizeBytes != null
                          ? '${widget.label} · ${_fileSize(widget.sizeBytes!)}'
                          : widget.label,
                      style: theme.textTheme.labelSmall),
                ),
              ),
            ),
            if (widget.uploading)
              const IgnorePointer(
                child: ColoredBox(
                  color: Colors.black38,
                  child: Center(
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    ),
                  ),
                ),
              ),
            if (widget.error != null)
              PositionedDirectional(
                top: 4,
                end: 4,
                child: Tooltip(
                  message: widget.error!,
                  child: Icon(Icons.error, size: 17, color: danger),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildImage(Uint8List bytes, {BoxFit fit = BoxFit.contain}) {
    if (widget.fileName.toLowerCase().endsWith('.svg')) {
      return SvgPicture.string(utf8.decode(bytes, allowMalformed: true),
          fit: fit);
    }
    return Image.memory(bytes,
        fit: fit,
        errorBuilder: (_, __, ___) =>
            const Center(child: Icon(Icons.broken_image_outlined, size: 20)));
  }

  String _fileSize(int bytes) => switch (bytes) {
        < 1024 => '$bytes B',
        < 1048576 => '${(bytes / 1024).toStringAsFixed(0)} KB',
        _ => '${(bytes / 1048576).toStringAsFixed(1)} MB',
      };

  Widget _buildFile(BuildContext context) => InkWell(
        onTap: widget.openUploaded,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(7, 6, 7, 20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.insert_drive_file_outlined, size: 17),
              Text(widget.fileName,
                  overflow: TextOverflow.ellipsis, maxLines: 1),
            ],
          ),
        ),
      );
}
