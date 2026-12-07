import 'package:flutter/material.dart';

/// Page 07 tokens. The shared conversation composer retains its own theme.
abstract final class WorkspaceAssistantStyle {
  static Color screen(Brightness b) =>
      b == Brightness.light ? const Color(0xFFEDEFE4) : const Color(0xFF282B24);
  static Color text(Brightness b) =>
      b == Brightness.light ? const Color(0xFF1A1C16) : const Color(0xFFE2E3D8);
  static Color muted(Brightness b) =>
      b == Brightness.light ? const Color(0xFF44483D) : const Color(0xFFC4C8BA);
  static Color accent(Brightness b) =>
      b == Brightness.light ? const Color(0xFF4A662D) : const Color(0xFFB0D18B);
  static Color card(Brightness b) =>
      b == Brightness.light ? const Color(0xFFFFFFFF) : const Color(0xFF1C1F18);
  static Color tint(Brightness b) =>
      b == Brightness.light ? const Color(0xFFF3F5E9) : const Color(0xFF262922);
  static Color line(Brightness b) =>
      b == Brightness.light ? const Color(0xFFC4C8BA) : const Color(0xFF44483D);

  static ThemeData theme(ThemeData base) {
    final b = base.brightness;
    return base.copyWith(
      dividerTheme: DividerThemeData(color: line(b), thickness: 1),
      scaffoldBackgroundColor: screen(b),
      colorScheme: base.colorScheme.copyWith(
          primary: accent(b),
          onPrimary:
              b == Brightness.light ? Colors.white : const Color(0xFF1E3702),
          surface: screen(b),
          onSurface: text(b),
          onSurfaceVariant: muted(b),
          outline: line(b)),
      textTheme: base.textTheme
          .apply(bodyColor: text(b), displayColor: text(b))
          .copyWith(
              bodyMedium: base.textTheme.bodyMedium
                  ?.copyWith(fontSize: 14, height: 1.65, color: text(b)),
              bodySmall: base.textTheme.bodySmall
                  ?.copyWith(fontSize: 13, height: 1.5, color: muted(b)),
              titleSmall: base.textTheme.titleSmall?.copyWith(
                  fontSize: 15, fontWeight: FontWeight.w600, color: text(b))),
      iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: accent(b),
              side: BorderSide.none,
              padding: const EdgeInsets.all(6),
              minimumSize: const Size(32, 32))),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              backgroundColor: accent(b),
              foregroundColor: b == Brightness.light
                  ? Colors.white
                  : const Color(0xFF1E3702),
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)))),
      textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
              foregroundColor: accent(b),
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)))),
    );
  }
}
