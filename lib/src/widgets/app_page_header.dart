import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/app_locale.dart';
import '../responsive/app_responsive_layout.dart';
import '../shortcuts/desktop_shortcut_scope.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

const _buttonSize = 48.0;

/// An inner page toolbar. The enclosing Scaffold or SafeArea owns system insets.
AppBar appPageHeader(
  BuildContext context, {
  required Widget title,
  VoidCallback? onBack,
  Widget? leading,
  List<Widget> actions = const [],
  bool primary = true,
  bool showDrawer = false,
  double? desktopContentWidth,
}) {
  if (DesktopShortcutScope.zenModeOf(context)) {
    return AppBar(
      primary: false,
      automaticallyImplyLeading: false,
      toolbarHeight: 0,
    );
  }
  final desktop = AppResponsiveLayout.isDesktopWidth(
    MediaQuery.sizeOf(context).width,
  );
  final desktopContent = desktop && desktopContentWidth != null;
  final theme = Theme.of(context);
  final media = MediaQuery.of(context);
  final style = desktopContent
      ? theme.textTheme.headlineMedium
      : theme.textTheme.titleLarge;
  final titleHeight = media.textScaler.scale(
        style?.fontSize ?? 18,
      ) *
      (style?.height ?? 1.25);
  final route = ModalRoute.of(context);
  final canGoBack = onBack != null || route?.impliesAppBarDismissal == true;
  final drawer = showDrawer && !desktop
      ? Builder(builder: (context) {
          final openDrawer = WorkspaceDrawerScope.maybeOf(context);
          return OpenNavigationButton(onPressed: openDrawer);
        })
      : null;
  final start = leading ??
      (canGoBack
          ? route is PageRoute && route.fullscreenDialog && onBack == null
              ? CloseButton(style: pageHeaderButtonStyle())
              : BackButton(style: pageHeaderButtonStyle(), onPressed: onBack)
          : drawer);
  final trailing = [
    for (final action in actions)
      if (action is IconButton)
        IconButtonTheme(
            data: IconButtonThemeData(style: pageHeaderButtonStyle()),
            child: action)
      else
        action,
    if (drawer != null && start != drawer) drawer,
  ];

  return AppBar(
    primary: primary,
    automaticallyImplyLeading: false,
    centerTitle: false,
    toolbarHeight: math.max(_buttonSize, titleHeight + AppSpacing.compact) +
        (desktopContent ? AppSpacing.block : 0),
    leadingWidth: _buttonSize + AppSpacing.micro,
    leading: start == null
        ? null
        : Padding(
            padding: const EdgeInsetsDirectional.only(start: AppSpacing.micro),
            child: Align(
                alignment: AlignmentDirectional.centerStart, child: start),
          ),
    titleSpacing: start == null ? AppSpacing.screenX : AppSpacing.micro,
    titleTextStyle: style,
    shape: desktop
        ? null
        : Border(
            bottom: BorderSide(
                color: AppColors.workspaceDividerFor(theme.brightness)),
          ),
    title: desktopContent
        ? null
        : Builder(builder: (titleContext) {
            return MediaQuery(
              data: MediaQuery.of(titleContext)
                  .copyWith(textScaler: media.textScaler),
              child: title,
            );
          }),
    actions: desktopContent ? null : trailing,
    actionsPadding: const EdgeInsetsDirectional.only(end: AppSpacing.compact),
    flexibleSpace: desktopContent
        ? SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.workspaceToolbarInset),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: desktopContentWidth),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: DefaultTextStyle(
                            style: style ?? const TextStyle(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            child: title,
                          ),
                        ),
                      ),
                      ...trailing,
                    ],
                  ),
                ),
              ),
            ),
          )
        : null,
  );
}

ButtonStyle pageHeaderButtonStyle() => IconButton.styleFrom(
      fixedSize: const Size.square(_buttonSize),
      minimumSize: const Size.square(_buttonSize),
      shape: const CircleBorder(),
      backgroundColor: Colors.transparent,
      side: BorderSide.none,
      padding: EdgeInsets.zero,
    );

class OpenNavigationButton extends StatelessWidget {
  const OpenNavigationButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onPressed,
        tooltip: context.l10n.openNavigation,
        style: pageHeaderButtonStyle(),
        icon: const Icon(Icons.menu_rounded),
      );
}

/// Gives toolbars inside a nested Scaffold access to the workspace drawer.
class WorkspaceDrawerScope extends InheritedWidget {
  const WorkspaceDrawerScope({
    super.key,
    required this.openDrawer,
    required super.child,
  });

  final VoidCallback openDrawer;

  static VoidCallback? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<WorkspaceDrawerScope>()
      ?.openDrawer;

  @override
  bool updateShouldNotify(WorkspaceDrawerScope oldWidget) =>
      openDrawer != oldWidget.openDrawer;
}
