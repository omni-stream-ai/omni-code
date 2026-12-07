import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../services/session_file_access.dart';
import '../theme/app_spacing.dart';

class SessionAttachmentPreview extends StatefulWidget {
  const SessionAttachmentPreview({
    super.key,
    required this.fileName,
    required this.load,
  });

  final String fileName;
  final Future<BridgeFileResponse> Function() load;

  @override
  State<SessionAttachmentPreview> createState() =>
      _SessionAttachmentPreviewState();
}

class _SessionAttachmentPreviewState extends State<SessionAttachmentPreview> {
  late Future<BridgeFileResponse> _file = widget.load();
  bool _saving = false;
  String? _saveError;

  Future<void> _download(BridgeFileResponse file) async {
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await saveSessionFile(widget.fileName, file.contentType,
          read: () async => file.bytes,
          write: (path) async {
            await File(path).writeAsBytes(file.bytes, flush: true);
          });
    } catch (error) {
      if (mounted) setState(() => _saveError = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _content(BuildContext context, BridgeFileResponse file) {
    final isText = isPreviewTextFile(widget.fileName) ||
        file.contentType.startsWith('text/');
    if (isText &&
        file.bytes.length <= 2 * 1024 * 1024 &&
        !file.bytes.contains(0)) {
      return SelectableText(utf8.decode(file.bytes, allowMalformed: true),
          key: const ValueKey('session-attachment-source'));
    }
    if (file.contentType.startsWith('image/')) {
      return InteractiveViewer(
        child: Image.memory(file.bytes,
            errorBuilder: (_, __, ___) =>
                Text(context.l10n.imagePreviewLoadFailed)),
      );
    }
    return Text(Localizations.localeOf(context).languageCode == 'zh'
        ? '此文件可下载到设备后打开。'
        : 'Download this file to open it on your device.');
  }

  @override
  Widget build(BuildContext context) {
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    return FutureBuilder(
      future: _file,
      builder: (context, snapshot) => AlertDialog(
        key: const ValueKey('session-attachment-preview'),
        title: Text(widget.fileName),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (snapshot.data case final file?)
                  _content(context, file)
                else if (snapshot.hasError)
                  Text('${snapshot.error}')
                else
                  const Center(child: CircularProgressIndicator()),
                if (_saveError case final error?) ...[
                  const SizedBox(height: AppSpacing.compact),
                  Text(error),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(context.l10n.close)),
          if (snapshot.hasError)
            TextButton(
                onPressed: () => setState(() => _file = widget.load()),
                child: Text(context.l10n.retry)),
          if (snapshot.data case final file?)
            FilledButton.tonal(
                onPressed: _saving ? null : () => _download(file),
                child: Text(chinese ? '下载' : 'Download')),
        ],
      ),
    );
  }
}
