import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:super_clipboard/super_clipboard.dart';

import '../bridge_client.dart';

class ComposerAttachment {
  const ComposerAttachment(this.file) : persistedBytes = null;

  ComposerAttachment.persisted(String name, Uint8List bytes)
      : file = XFile.fromData(bytes, name: name),
        persistedBytes = bytes;

  factory ComposerAttachment.local(String path) =>
      ComposerAttachment(XFile(path));

  final XFile file;
  final Uint8List? persistedBytes;

  String get path => file.path;
  String get fileName =>
      kIsWeb || persistedBytes != null ? file.name : fileNameForPath(path);
  bool get isImage =>
      file.mimeType?.startsWith('image/') == true ||
      (BridgeClient.isSupportedImagePath(fileName) &&
          !fileName.toLowerCase().endsWith('.mp4'));

  Future<int> length() => file.length();

  Future<BridgeUploadResponse> upload(BridgeClient client) async =>
      kIsWeb || persistedBytes != null
          ? client.uploadFileBytes(fileName, await file.readAsBytes())
          : client.uploadFile(path);

  static String escapeMarkdownLabel(String label) =>
      label.replaceAll('[', r'\[').replaceAll(']', r'\]');

  static String fileNameForPath(String path) {
    final normalized = path.replaceAll('\\', '/');
    final slashIndex = normalized.lastIndexOf('/');
    if (slashIndex < 0 || slashIndex == normalized.length - 1) {
      return normalized;
    }
    return normalized.substring(slashIndex + 1);
  }
}

Future<List<ComposerAttachment>> pickComposerAttachments(String label) async {
  final files = await openFiles(acceptedTypeGroups: [XTypeGroup(label: label)]);
  return files.map(ComposerAttachment.new).toList();
}

bool insertComposerClipboardText(
  TextEditingController controller,
  String? text,
) {
  if (text == null || text.isEmpty) return false;
  final value = controller.value;
  final length = value.text.length;
  final selection = value.selection;
  final start = selection.isValid ? selection.start.clamp(0, length) : length;
  final end = selection.isValid ? selection.end.clamp(start, length) : length;
  controller.value = TextEditingValue(
    text: value.text.replaceRange(start, end, text),
    selection: TextSelection.collapsed(offset: start + text.length),
  );
  return true;
}

Future<List<ComposerAttachment>> readComposerClipboardAttachments() async {
  final ClipboardReader? reader;
  try {
    reader = await SystemClipboard.instance?.read();
  } on Exception {
    // Fall back to the text clipboard if the platform denies rich access.
    return const [];
  }
  if (reader == null) return const [];
  final attachments = <ComposerAttachment>[];

  for (final item in reader.items) {
    final fileUri = await item.readValue(Formats.fileUri);
    if (!kIsWeb && fileUri != null && fileUri.isScheme('file')) {
      attachments.add(ComposerAttachment.local(fileUri.toFilePath()));
      continue;
    }

    for (final candidate in _clipboardFileFormats) {
      if (!item.canProvide(candidate.format)) {
        continue;
      }
      final attachment = await _readClipboardFile(
        item,
        candidate.format,
        extension: candidate.extension,
        fallbackName: candidate.fallbackName,
      );
      if (attachment != null) {
        attachments.add(attachment);
        break;
      }
    }
  }

  return attachments;
}

Future<ComposerAttachment?> _readClipboardFile(
  ClipboardDataReader reader,
  FileFormat format, {
  required String extension,
  required String fallbackName,
}) async {
  final completer = Completer<ComposerAttachment?>();
  final progress = reader.getFile(
    format,
    (dataFile) async {
      try {
        final suggestedName = await reader.getSuggestedName();
        final fileName = _clipboardFileName(
          dataFile.fileName ?? suggestedName,
          fallbackName: fallbackName,
          extension: extension,
        );
        final bytes = await dataFile.readAll();
        final ComposerAttachment attachment;
        if (kIsWeb) {
          attachment = ComposerAttachment(XFile.fromData(
            bytes,
            name: fileName,
            mimeType: switch (extension) {
              'jpg' => 'image/jpeg',
              'svg' => 'image/svg+xml',
              'png' || 'gif' || 'webp' || 'bmp' => 'image/$extension',
              _ => null,
            },
          ));
        } else {
          final directory = await getTemporaryDirectory();
          final file = File(
            '${directory.path}/omni-code-paste-${DateTime.now().microsecondsSinceEpoch}-$fileName',
          );
          await file.writeAsBytes(bytes, flush: true);
          attachment = ComposerAttachment.local(file.path);
        }
        if (!completer.isCompleted) completer.complete(attachment);
      } catch (error, stack) {
        if (!completer.isCompleted) completer.completeError(error, stack);
      }
    },
    onError: (error) {
      if (!completer.isCompleted) {
        completer.completeError(error);
      }
    },
  );
  if (progress == null && !completer.isCompleted) {
    completer.complete(null);
  }
  return completer.future;
}

String _clipboardFileName(
  String? rawName, {
  required String fallbackName,
  required String extension,
}) {
  final trimmed = rawName?.trim();
  final baseName = trimmed == null || trimmed.isEmpty
      ? fallbackName
      : ComposerAttachment.fileNameForPath(trimmed);
  if (baseName.toLowerCase().endsWith('.$extension')) {
    return baseName;
  }
  return '$baseName.$extension';
}

class _ClipboardFileFormatCandidate {
  const _ClipboardFileFormatCandidate({
    required this.format,
    required this.extension,
    required this.fallbackName,
  });

  final FileFormat format;
  final String extension;
  final String fallbackName;
}

const _clipboardFileFormats = <_ClipboardFileFormatCandidate>[
  _ClipboardFileFormatCandidate(
    format: Formats.png,
    extension: 'png',
    fallbackName: 'pasted-image',
  ),
  _ClipboardFileFormatCandidate(
    format: Formats.jpeg,
    extension: 'jpg',
    fallbackName: 'pasted-image',
  ),
  _ClipboardFileFormatCandidate(
    format: Formats.gif,
    extension: 'gif',
    fallbackName: 'pasted-image',
  ),
  _ClipboardFileFormatCandidate(
    format: Formats.webp,
    extension: 'webp',
    fallbackName: 'pasted-image',
  ),
  _ClipboardFileFormatCandidate(
    format: Formats.svg,
    extension: 'svg',
    fallbackName: 'pasted-image',
  ),
  _ClipboardFileFormatCandidate(
    format: Formats.bmp,
    extension: 'bmp',
    fallbackName: 'pasted-image',
  ),
  _ClipboardFileFormatCandidate(
    format: Formats.pdf,
    extension: 'pdf',
    fallbackName: 'pasted-file',
  ),
  _ClipboardFileFormatCandidate(
    format: Formats.doc,
    extension: 'doc',
    fallbackName: 'pasted-file',
  ),
  _ClipboardFileFormatCandidate(
    format: Formats.docx,
    extension: 'docx',
    fallbackName: 'pasted-file',
  ),
  _ClipboardFileFormatCandidate(
    format: Formats.zip,
    extension: 'zip',
    fallbackName: 'pasted-file',
  ),
];
