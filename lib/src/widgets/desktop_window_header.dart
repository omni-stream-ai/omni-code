import 'package:flutter/material.dart';

import '../l10n/app_locale.dart';
import '../shortcuts/desktop_shortcut.dart';
import '../shortcuts/desktop_shortcut_scope.dart';
import '../shortcuts/shortcut_keycaps.dart';
import '../shortcuts/shortcut_labels.dart';
import '../theme/app_colors.dart';

class DesktopWindowHeaderScope extends InheritedWidget {
  const DesktopWindowHeaderScope({required super.child, super.key});

  static bool isActive(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DesktopWindowHeaderScope>() !=
      null;

  @override
  bool updateShouldNotify(DesktopWindowHeaderScope oldWidget) => false;
}

class DesktopWindowHeader extends StatelessWidget {
  const DesktopWindowHeader({
    required this.maximized,
    required this.onDrag,
    required this.onMinimize,
    required this.onToggleMaximize,
    required this.onClose,
    this.documentTitle,
    super.key,
  });

  final bool maximized;
  final String? documentTitle;
  final VoidCallback onDrag, onMinimize, onToggleMaximize, onClose;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final muted = AppColors.mutedSoftFor(brightness);
    final l10n = context.l10n;
    final shortcuts = DesktopShortcutScope.maybeOf(context);
    return Material(
      key: const Key('desktop-window-header'),
      color: AppColors.boardFor(brightness),
      child: SizedBox(
        height: 40,
        child: LayoutBuilder(builder: (context, constraints) {
          final width = constraints.maxWidth;
          return Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                key: const Key('desktop-window-drag-region'),
                behavior: HitTestBehavior.opaque,
                onPanStart: (_) => onDrag(),
                onDoubleTap: onToggleMaximize,
                child: Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (documentTitle != null)
                        Icon(Icons.description_outlined, size: 18, color: muted)
                      else if (shortcuts == null)
                        Icon(Icons.terminal_rounded, size: 18, color: muted)
                      else
                        const SizedBox(width: 18),
                      if (documentTitle != null ||
                          (width >= 640 && shortcuts == null)) ...[
                        const SizedBox(width: 9),
                        Flexible(
                            child: Padding(
                          padding: const EdgeInsetsDirectional.only(end: 124),
                          child: Text(documentTitle ?? l10n.appTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textSoftFor(brightness),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              )),
                        )),
                      ],
                    ]),
                  ),
                ),
              ),
              if (shortcuts != null)
                Positioned(
                  left: 5,
                  top: 0,
                  bottom: 0,
                  child: _WindowButton(
                    key: const Key('desktop-window-navigation'),
                    label: l10n.shortcutToggleNavigation,
                    icon: Icons.view_sidebar_outlined,
                    onPressed: () => shortcuts
                        .onInvoke(DesktopShortcutAction.toggleNavigation),
                  ),
                ),
              if (width >= 320 && shortcuts != null)
                Center(
                  child: SizedBox(
                    width:
                        (width - (width >= 780 ? 590 : 360)).clamp(36.0, 368.0),
                    height: 24,
                    child: TextButton(
                      key: const Key('desktop-window-search'),
                      onPressed: () =>
                          shortcuts.onInvoke(DesktopShortcutAction.search),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.symmetric(
                            horizontal: width >= 640 ? 10 : 0),
                        foregroundColor: muted,
                        backgroundColor: AppColors.panelDeepFor(brightness),
                        side:
                            BorderSide(color: AppColors.outlineFor(brightness)),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(7)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.search_rounded, size: 15),
                          if (width >= 640) ...[
                            const SizedBox(width: 8),
                            Expanded(
                                child: Text(l10n.shortcutSearchHint,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w400))),
                            const SizedBox(width: 8),
                            ActionShortcutHint(
                                action: DesktopShortcutAction.search,
                                foregroundColor: muted),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              if (shortcuts != null)
                Positioned(
                    left: 48,
                    top: 0,
                    bottom: 0,
                    child: MenuBar(
                        style: const MenuStyle(
                          padding: WidgetStatePropertyAll(EdgeInsets.zero),
                          elevation: WidgetStatePropertyAll(0),
                          backgroundColor:
                              WidgetStatePropertyAll(Colors.transparent),
                        ),
                        children: [
                          _HeaderMenu(
                              fileMenu: true,
                              title: Localizations.localeOf(context)
                                          .languageCode ==
                                      'zh'
                                  ? '文件'
                                  : 'File',
                              actions: const [
                                DesktopShortcutAction.newWindow,
                                DesktopShortcutAction.newSession,
                                DesktopShortcutAction.settings
                              ],
                              scope: shortcuts),
                          if (width >= 780) ...[
                            _HeaderMenu(
                                title: Localizations.localeOf(context)
                                            .languageCode ==
                                        'zh'
                                    ? '编辑'
                                    : 'Edit',
                                actions: const [DesktopShortcutAction.search],
                                scope: shortcuts),
                            _HeaderMenu(
                                title: Localizations.localeOf(context)
                                            .languageCode ==
                                        'zh'
                                    ? '视图'
                                    : 'View',
                                actions: const [
                                  DesktopShortcutAction.toggleNavigation,
                                  DesktopShortcutAction.home,
                                  DesktopShortcutAction.projects,
                                  DesktopShortcutAction.enterZenMode,
                                  DesktopShortcutAction.exitZenMode,
                                ],
                                scope: shortcuts),
                            _HeaderMenu(
                                title: Localizations.localeOf(context)
                                            .languageCode ==
                                        'zh'
                                    ? '窗口'
                                    : 'Window',
                                actions: const [
                                  DesktopShortcutAction.newWindow,
                                  DesktopShortcutAction.previousSession,
                                  DesktopShortcutAction.nextSession
                                ],
                                scope: shortcuts),
                            if (width >= 900)
                              _HeaderMenu(
                                  helpMenu: true,
                                  title: Localizations.localeOf(context)
                                              .languageCode ==
                                          'zh'
                                      ? '帮助'
                                      : 'Help',
                                  actions: DesktopShortcutAction.values,
                                  scope: shortcuts),
                          ],
                        ])),
              Align(
                alignment: Alignment.centerRight,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  _WindowButton(
                    key: const Key('desktop-window-minimize'),
                    label: l10n.minimizeWindow,
                    icon: Icons.remove_rounded,
                    onPressed: onMinimize,
                  ),
                  _WindowButton(
                    key: const Key('desktop-window-maximize'),
                    label: maximized ? l10n.restoreWindow : l10n.maximizeWindow,
                    icon: maximized
                        ? Icons.filter_none_rounded
                        : Icons.crop_square_rounded,
                    onPressed: onToggleMaximize,
                  ),
                  _WindowButton(
                    key: const Key('desktop-window-close'),
                    label: l10n.close,
                    icon: Icons.close_rounded,
                    onPressed: onClose,
                    destructive: true,
                  ),
                ]),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _HeaderMenu extends StatelessWidget {
  const _HeaderMenu({
    required this.title,
    required this.actions,
    required this.scope,
    this.fileMenu = false,
    this.helpMenu = false,
  });
  final bool fileMenu;
  final bool helpMenu;
  final String title;
  final List<DesktopShortcutAction> actions;
  final DesktopShortcutScope scope;

  @override
  Widget build(BuildContext context) => SubmenuButton(
      style: TextButton.styleFrom(
          minimumSize: const Size(0, 28),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      menuStyle: MenuStyle(
          padding: const WidgetStatePropertyAll(EdgeInsets.all(4)),
          elevation: const WidgetStatePropertyAll(3),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(
              side: BorderSide(
                  color: AppColors.outlineFor(Theme.of(context).brightness)),
              borderRadius: BorderRadius.circular(6)))),
      menuChildren: [
        if (fileMenu) ...[
          for (final entry in [
            (
              Localizations.localeOf(context).languageCode == 'zh'
                  ? '打开文件夹…'
                  : 'Open Folder…',
              scope.onOpenFolder
            ),
            (context.l10n.recentProjectsTitle, scope.onRecentProjects),
          ])
            MenuItemButton(
                onPressed: entry.$2,
                style: TextButton.styleFrom(
                    minimumSize: const Size(208, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                child: Text(entry.$1,
                    style: const TextStyle(fontWeight: FontWeight.w400))),
          const Divider(height: 1),
        ],
        if (helpMenu && scope.onOpenShortcutGuide != null) ...[
          MenuItemButton(
            onPressed: scope.onOpenShortcutGuide,
            style: TextButton.styleFrom(
              minimumSize: const Size(208, 38),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(context.l10n.shortcutGuide,
                style: const TextStyle(fontWeight: FontWeight.w400)),
          ),
          const Divider(height: 1),
        ],
        for (final action in actions)
          Builder(
            builder: (context) => MenuItemButton(
              style: TextButton.styleFrom(
                  minimumSize: const Size(208, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(3)),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              onPressed: scope.canInvoke?.call(action) == false
                  ? null
                  : () => scope.onInvoke(action),
              trailingIcon: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 24),
                  child: ActionShortcutHint(action: action, plainText: true)),
              child: Text(action.label(context.l10n),
                  style: const TextStyle(fontWeight: FontWeight.w400)),
            ),
          ),
      ],
      child: Text(title, style: Theme.of(context).textTheme.labelMedium));
}

class _WindowButton extends StatelessWidget {
  const _WindowButton(
      {required this.label,
      required this.icon,
      required this.onPressed,
      this.destructive = false,
      super.key});

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Semantics(
      label: label,
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon, size: 15),
        style: ButtonStyle(
          fixedSize: const WidgetStatePropertyAll(Size.square(40)),
          minimumSize: const WidgetStatePropertyAll(Size.zero),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          side: const WidgetStatePropertyAll(BorderSide.none),
          shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
              destructive && states.contains(WidgetState.hovered)
                  ? AppColors.errorTextFor(brightness)
                  : AppColors.mutedSoftFor(brightness)),
          backgroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.hovered)
                  ? destructive
                      ? AppColors.errorBgFor(brightness)
                      : AppColors.panelAltFor(brightness)
                  : Colors.transparent),
        ),
      ),
    );
  }
}
