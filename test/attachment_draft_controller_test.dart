import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omni_code/src/models.dart';
import 'package:omni_code/src/services/composer_attachments.dart';
import 'package:omni_code/src/widgets/attachment_draft_controller.dart';

void main() {
  testWidgets('arrows and backspace edit an attachment as one unit',
      (tester) async {
    final controller = AttachmentDraftController(text: '对照 检查');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: TextField(controller: controller, autofocus: true)),
    ));
    controller.selection = const TextSelection.collapsed(offset: 3);
    controller.addAttachment(ComposerAttachment.local('/tmp/image.png'));
    await tester.pump();

    expect(find.text('[Image1]'), findsOneWidget);
    expect(controller.displayText, '对照 [Image1]检查');
    expect(controller.selection.extentOffset, 4);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(controller.selection.extentOffset, 3);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(controller.selection.extentOffset, 4);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();

    expect(controller.text, '对照 检查');
    expect(controller.attachments, isEmpty);
    expect(find.text('[Image1]'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  test('literal text and attachment identifiers remain distinct after deletion',
      () {
    final controller = AttachmentDraftController(text: '[Image1] ');
    addTearDown(controller.dispose);
    controller.addAttachment(ComposerAttachment.local('/tmp/first.png'));
    controller.addAttachment(ComposerAttachment.local('/tmp/second.png'));
    final second = controller.attachments.last;
    controller.removeAttachment(controller.attachments.first);
    expect(controller.displayText, '[Image1] [Image2]');
    expect(controller.bodyParts.map((part) => part.toJson()), [
      {'type': 'text', 'text': '[Image1] '},
      {'type': 'attachment', 'attachment_id': second.id},
    ]);
  });

  test('withdrawing merges the draft and restores the reference position', () {
    final controller = AttachmentDraftController(text: 'existing');
    addTearDown(controller.dispose);
    controller.addAttachment(ComposerAttachment.local('/tmp/existing.png'));
    const attachment = DomainAttachment(
      id: 'upload-a',
      attachmentId: 'old-a',
      label: 'Image1',
      kind: 'image',
      fileName: 'second.png',
      contentType: 'image/png',
      sizeBytes: 10,
      url: '/uploads/second.png',
    );
    controller.appendMessage('check [Image1] today', [
      attachment
    ], const [
      MessageTextPart('check '),
      MessageAttachmentPart('old-a'),
      MessageTextPart(' today'),
    ]);
    expect(controller.displayText, 'existing[Image1]\n\ncheck [Image2] today');
    expect(controller.attachments.last.uploaded, same(attachment));
  });
}
