import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../models.dart';
import '../services/composer_attachments.dart';
import '../theme/app_colors.dart';

class DraftAttachment {
  DraftAttachment.local(ComposerAttachment attachment, this.label)
      : id = const Uuid().v4(),
        local = attachment,
        uploadClaim = null;

  DraftAttachment.restored(DomainAttachment attachment, this.label, this.id)
      : local = null,
        uploaded = attachment,
        uploadClaim = null;

  DraftAttachment.persisted(this.id, this.label, this.local, this.uploaded,
      {this.uploadClaim});

  final String id;
  final String label;
  final ComposerAttachment? local;
  DomainAttachment? uploaded;
  final String? uploadClaim;
  String get fileName => local?.fileName ?? uploaded!.fileName;
  bool get isImage =>
      local?.isImage ??
      (uploaded?.kind == 'image' ||
          uploaded?.contentType.startsWith('image/') == true);
}

class AttachmentReferenceChip extends StatelessWidget {
  const AttachmentReferenceChip({
    super.key,
    required this.label,
    required this.isImage,
    this.style,
  });

  final String label;
  final bool isImage;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final textColor = isImage
        ? AppColors.successTextFor(brightness)
        : AppColors.accentPurpleFor(brightness);
    final surface = isImage
        ? AppColors.successSurfaceFor(brightness)
        : AppColors.tintSurfaceFor(brightness, textColor,
            base: AppColors.panelFor(brightness),
            lightAlpha: 0.12,
            darkAlpha: 0.22);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: Text('[$label]',
            style: (style ?? const TextStyle()).copyWith(color: textColor)),
      ),
    );
  }
}

/// Each reference occupies one UTF-16 code unit in EditableText. The visible
/// label belongs to the span and has no interior selection offsets.
class AttachmentDraftController extends TextEditingController {
  AttachmentDraftController({super.text});

  static const _firstMarker = 0xe000;
  static const _lastMarker = 0xf8ff;
  final Map<int, DraftAttachment> _tokens = {};
  int _imageNumber = 0;
  int _fileNumber = 0;
  int get imageNumber => _imageNumber;
  int get fileNumber => _fileNumber;
  void Function(BuildContext, DraftAttachment)? onOpenAttachment;
  void Function(BuildContext, DraftAttachment)? onAttachmentMenu;

  List<DraftAttachment> get attachments => [
        for (final code in text.codeUnits)
          if (_tokens[code] case final attachment?) attachment,
      ];

  bool addAttachment(ComposerAttachment attachment) {
    if (attachments.any((item) => item.local?.path == attachment.path)) {
      return false;
    }
    final isImage = attachment.isImage;
    final label = isImage ? 'Image${++_imageNumber}' : 'File${++_fileNumber}';
    _replaceSelection(_register(DraftAttachment.local(attachment, label)));
    return true;
  }

  String _register(DraftAttachment attachment) {
    final marker = _firstMarker + _tokens.length;
    if (marker > _lastMarker) throw StateError('Too many draft attachments');
    _tokens[marker] = attachment;
    return String.fromCharCode(marker);
  }

  void _replaceSelection(String insertion) {
    final current = value;
    final selection = current.selection;
    final start = selection.isValid ? selection.start : current.text.length;
    final end = selection.isValid ? selection.end : current.text.length;
    value = TextEditingValue(
      text: current.text.replaceRange(start, end, insertion),
      selection: TextSelection.collapsed(offset: start + insertion.length),
    );
  }

  void removeAttachment(DraftAttachment attachment) {
    final entry = _tokens.entries
        .where((entry) => identical(entry.value, attachment))
        .firstOrNull;
    if (entry == null) return;
    final offset = text.indexOf(String.fromCharCode(entry.key));
    if (offset < 0) return;
    final oldSelection = selection;
    int adjust(int value) => value > offset ? value - 1 : value;
    value = TextEditingValue(
      text: text.replaceRange(offset, offset + 1, ''),
      selection: oldSelection.copyWith(
        baseOffset: adjust(oldSelection.baseOffset),
        extentOffset: adjust(oldSelection.extentOffset),
      ),
    );
  }

  void appendMessage(String content, List<DomainAttachment> attachments,
      List<MessageBodyPart>? bodyParts) {
    final buffer = StringBuffer(text);
    if (text.isNotEmpty) buffer.write('\n\n');
    final restored = <String, String>{};
    for (final attachment in attachments) {
      final label = _restoredLabel(
          attachment.label,
          attachment.kind == 'image' ||
              attachment.contentType.startsWith('image/'));
      final originalId = attachment.attachmentId ?? attachment.id;
      final id = _tokens.values.any((reference) => reference.id == originalId)
          ? const Uuid().v4()
          : originalId;
      restored[originalId] =
          _register(DraftAttachment.restored(attachment, label, id));
    }
    if (bodyParts == null) {
      buffer.write(content);
      for (final marker in restored.values) {
        buffer.write(' ');
        buffer.write(marker);
      }
    } else {
      for (final part in bodyParts) {
        switch (part) {
          case MessageTextPart(:final text):
            buffer.write(text);
          case MessageAttachmentPart(:final attachmentId):
            buffer.write(restored[attachmentId] ?? '');
        }
      }
    }
    final draft = buffer.toString();
    value = TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
    );
  }

  void applySavedDraft(
      List<MessageBodyPart> parts, List<DraftAttachment> attachments,
      {required int images, required int files, bool append = false}) {
    final buffer = StringBuffer();
    if (append) {
      buffer.write(text);
      if (text.isNotEmpty && parts.isNotEmpty) buffer.write('\n\n');
    } else {
      _tokens.clear();
    }
    _imageNumber = append && images < _imageNumber ? _imageNumber : images;
    _fileNumber = append && files < _fileNumber ? _fileNumber : files;
    final reservedIds = _tokens.values.map((item) => item.id).toSet();
    final tokens = <String, String>{};
    for (final attachment in attachments) {
      final id =
          reservedIds.add(attachment.id) ? attachment.id : const Uuid().v4();
      final uploaded = attachment.uploaded;
      final isImage = attachment.isImage;
      final label =
          append ? _restoredLabel(attachment.label, isImage) : attachment.label;
      tokens[attachment.id] = _register(DraftAttachment.persisted(
          id, label, attachment.local, uploaded,
          uploadClaim: attachment.uploadClaim));
    }
    for (final part in parts) {
      switch (part) {
        case MessageTextPart(:final text):
          buffer.write(text);
        case MessageAttachmentPart(:final attachmentId):
          buffer.write(tokens[attachmentId] ?? '');
      }
    }
    final draft = buffer.toString();
    value = TextEditingValue(
        text: draft, selection: TextSelection.collapsed(offset: draft.length));
  }

  String _restoredLabel(String? oldLabel, bool isImage) {
    final prefix = isImage ? 'Image' : 'File';
    final current = isImage ? _imageNumber : _fileNumber;
    final oldNumber = oldLabel != null && oldLabel.startsWith(prefix)
        ? int.tryParse(oldLabel.substring(prefix.length))
        : null;
    final number = oldNumber != null &&
            oldNumber > 0 &&
            oldLabel == '$prefix$oldNumber' &&
            !_tokens.values.any((reference) => reference.label == oldLabel)
        ? oldNumber
        : current + 1;
    final next = number > current ? number : current;
    if (isImage) {
      _imageNumber = next;
    } else {
      _fileNumber = next;
    }
    return '$prefix$number';
  }

  List<MessageBodyPart> get bodyParts {
    final parts = <MessageBodyPart>[];
    var start = 0;
    for (var index = 0; index < text.length; index++) {
      final attachment = _tokens[text.codeUnitAt(index)];
      if (attachment == null) continue;
      if (index > start) {
        parts.add(MessageTextPart(text.substring(start, index)));
      }
      parts.add(MessageAttachmentPart(attachment.id));
      start = index + 1;
    }
    if (start < text.length) parts.add(MessageTextPart(text.substring(start)));
    return parts;
  }

  @override
  void clear() {
    _tokens.clear();
    _imageNumber = 0;
    _fileNumber = 0;
    super.clear();
  }

  String get displayText => String.fromCharCodes(text.codeUnits)
      .split('')
      .map(
        (character) => switch (_tokens[character.codeUnitAt(0)]) {
          final attachment? => '[${attachment.label}]',
          null => character,
        },
      )
      .join();

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (attachments.isEmpty) {
      return super.buildTextSpan(
          context: context, style: style, withComposing: withComposing);
    }
    final spans = <InlineSpan>[];
    final composing = value.composing;
    final hasComposition = withComposing && value.isComposingRangeValid;
    var start = 0;
    for (var i = 0; i <= text.length; i++) {
      final attachment = i < text.length ? _tokens[text.codeUnitAt(i)] : null;
      final atCompositionBoundary =
          hasComposition && (i == composing.start || i == composing.end);
      if (attachment == null && !atCompositionBoundary && i < text.length) {
        continue;
      }
      if (start < i) {
        spans.add(TextSpan(
          text: text.substring(start, i),
          style: hasComposition &&
                  start >= composing.start &&
                  start < composing.end
              ? const TextStyle(decoration: TextDecoration.underline)
              : null,
        ));
      }
      if (attachment != null) {
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: GestureDetector(
            onTap: () => onOpenAttachment?.call(context, attachment),
            onLongPress: () => onAttachmentMenu?.call(context, attachment),
            onSecondaryTap: () => onAttachmentMenu?.call(context, attachment),
            child: AttachmentReferenceChip(
              label: attachment.label,
              isImage: attachment.isImage,
              style: style,
            ),
          ),
        ));
      }
      start = attachment == null ? i : i + 1;
    }
    return TextSpan(style: style, children: spans);
  }
}
