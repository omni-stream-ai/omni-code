import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_snack_bar.dart';

typedef LinkSecondaryTapCallback = void Function(String link, Offset position);

enum _LinkAction { open, copyAddress, copyRelativePath, copyAbsolutePath }

Future<void> showLinkContextMenu(
  BuildContext context,
  Offset position, {
  String? address,
  FutureOr<String?> Function()? copyRelativePath,
  FutureOr<String?> Function()? copyAbsolutePath,
  Future<void> Function()? openWindow,
}) async {
  final overlay = Navigator.of(context).overlay!.context.findRenderObject();
  if (overlay is! RenderBox) return;
  final point = overlay.globalToLocal(position);
  final chinese = Localizations.localeOf(context).languageCode == 'zh';
  final copies = <_LinkAction, (String, FutureOr<String?> Function())>{
    if (address != null)
      _LinkAction.copyAddress:
          (chinese ? '复制链接地址' : 'Copy link address', () => address),
    if (copyRelativePath != null)
      _LinkAction.copyRelativePath:
          (chinese ? '复制相对路径' : 'Copy relative path', copyRelativePath),
    if (copyAbsolutePath != null)
      _LinkAction.copyAbsolutePath:
          (chinese ? '复制绝对路径' : 'Copy absolute path', copyAbsolutePath),
  };
  // A link's menu takes precedence over the default selection toolbar.
  ContextMenuController.removeAny();
  final action = await showMenu<_LinkAction>(
    context: context,
    position: RelativeRect.fromSize(point & Size.zero, overlay.size),
    items: [
      if (openWindow != null)
        PopupMenuItem(
          value: _LinkAction.open,
          child: Text(chinese ? '在新窗口打开' : 'Open in new window'),
        ),
      for (final copy in copies.entries)
        PopupMenuItem(value: copy.key, child: Text(copy.value.$1)),
    ],
  );
  if (!context.mounted || action == null) return;
  final copiesAddress = action == _LinkAction.copyAddress;
  try {
    if (action == _LinkAction.open) {
      await openWindow!();
    } else {
      final text = await copies[action]!.$2();
      if (text == null) throw StateError('File path unavailable');
      await Clipboard.setData(ClipboardData(text: text));
      if (context.mounted) {
        final message = copiesAddress
            ? (chinese ? '已复制链接地址' : 'Link address copied')
            : (chinese ? '已复制文件路径' : 'File path copied');
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          AppSnackBar(content: Text(message)),
        );
      }
    }
  } catch (_) {
    if (context.mounted) {
      final message = switch (action) {
        _LinkAction.open =>
          chinese ? '无法在新窗口打开链接' : 'Could not open the link in a new window',
        _LinkAction.copyAddress =>
          chinese ? '无法复制链接地址' : 'Could not copy the link address',
        _ => chinese ? '无法复制文件路径' : 'Could not copy the file path',
      };
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        AppSnackBar(isError: true, content: Text(message)),
      );
    }
  }
}
