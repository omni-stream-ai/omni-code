import 'package:flutter/material.dart';

class AppColors {
  // Material 3 roles generated from the main.op moss seed (#586B43).
  static Color assistantActionFor(Brightness brightness) =>
      brightness == Brightness.light
          ? const Color(0xFF4A662D)
          : const Color(0xFFB0D18B);
  static Color assistantActionOnFor(Brightness brightness) =>
      brightness == Brightness.light ? Colors.white : const Color(0xFF1E3702);
  static Color sessionSurfaceFor(Brightness brightness) =>
      brightness == Brightness.light
          ? const Color(0xFFEDEFE4)
          : const Color(0xFF282B24);
  static const Color darkBoard = Color(0xFF0C0F09);
  static const Color darkBoardAlt = Color(0xFF1C1F18);
  static const Color darkScreen = Color(0xFF12140E);
  static const Color darkPanel = Color(0xFF1C1F18);
  static const Color darkPanelAlt = Color(0xFF262922);
  static const Color darkPanelDeep = Color(0xFF0C0F09);
  static const Color darkStroke = Color(0xFF44483D);
  static const Color darkStrokeStrong = Color(0xFF8E9285);
  static const Color darkText = Color(0xFFE2E3D8);
  static const Color darkTextSoft = Color(0xFFE2E3D8);
  static const Color darkMuted = Color(0xFF8E9285);
  static const Color darkMutedSoft = Color(0xFFC4C8BA);
  static const Color darkSignal = Color(0xFFA0CFCC);
  static const Color darkAccentPurple = Color(0xFFA78BFA);
  static const Color darkProjectsAccent = darkAccentPurple;
  static const Color darkPrimary = Color(0xFFB0D18B);
  static const Color darkPrimaryOn = Color(0xFF1E3702);
  static const Color darkSuccessBg = Color(0xFF005233);
  static const Color darkSuccessStroke = Color(0xFF8FD6AC);
  static const Color darkSuccessText = Color(0xFFAAF2C7);
  static const Color darkWarningBg = Color(0xFF653E00);
  static const Color darkWarningStroke = Color(0xFFFFB960);
  static const Color darkWarningText = Color(0xFFFFDDB8);
  static const Color darkWarningMuted = Color(0xFFFFB960);
  static const Color darkDanger = Color(0xFFFFB4AB);
  static const Color darkIdle = Color(0xFF8E9285);
  static const Color darkPrimaryContainer = Color(0xFF334E17);
  static const Color darkOnPrimaryContainer = Color(0xFFCBEDA5);
  static const Color darkSecondaryContainer = Color(0xFF404A34);
  static const Color darkOnSecondaryContainer = Color(0xFFDBE7C8);
  static const Color darkTertiaryContainer = Color(0xFF1F4E4C);
  static const Color darkOnTertiaryContainer = Color(0xFFBBECE8);
  static const Color darkErrorContainer = Color(0xFF93000A);
  static const Color darkOnErrorContainer = Color(0xFFFFDAD6);

  static const Color lightBoard = Colors.white;
  static const Color lightBoardAlt = Color(0xFFF3F5E9);
  static const Color lightScreen = Color(0xFFFEFEFC);
  static const Color lightPanel = Color(0xFFF3F5E9);
  static const Color lightPanelAlt = Color(0xFFEDEFE4);
  static const Color lightPanelDeep = Color(0xFFE2E3D8);
  static const Color lightStroke = Color(0xFFC4C8BA);
  static const Color lightStrokeStrong = Color(0xFF75796C);
  static const Color lightText = Color(0xFF1A1C16);
  static const Color lightTextSoft = Color(0xFF1A1C16);
  static const Color lightMuted = Color(0xFF75796C);
  static const Color lightMutedSoft = Color(0xFF44483D);
  static const Color lightSignal = Color(0xFF386664);
  static const Color lightAccentBlue = Color(0xFF4A662D);
  static const Color lightLink = Color(0xFF4A662D);
  static const Color lightAccentPurple = Color(0xFF8B5CF6);
  static const Color lightProjectsAccent = lightAccentPurple;
  static const Color lightPrimary = Color(0xFF4A662D);
  static const Color lightPrimaryOn = Colors.white;
  static const Color lightSuccessBg = Color(0xFFAAF2C7);
  static const Color lightSuccessStroke = Color(0xFF236B49);
  static const Color lightSuccessText = Color(0xFF002112);
  static const Color lightWarningBg = Color(0xFFFFDDB8);
  static const Color lightWarningStroke = Color(0xFF855300);
  static const Color lightWarningText = Color(0xFF2A1700);
  static const Color lightWarningMuted = Color(0xFF855300);
  static const Color lightDanger = Color(0xFFBA1A1A);
  static const Color lightIdle = Color(0xFF75796C);
  static const Color lightPrimaryContainer = Color(0xFFCBEDA5);
  static const Color lightOnPrimaryContainer = Color(0xFF334E17);
  static const Color lightSecondaryContainer = Color(0xFFDBE7C8);
  static const Color lightOnSecondaryContainer = Color(0xFF404A34);
  static const Color lightTertiaryContainer = Color(0xFFBBECE8);
  static const Color lightOnTertiaryContainer = Color(0xFF1F4E4C);
  static const Color lightErrorContainer = Color(0xFFFFDAD6);
  static const Color lightOnErrorContainer = Color(0xFF93000A);

  static const Color primary = darkPrimary;
  static const Color onPrimary = darkPrimaryOn;
  static const Color background = darkScreen;
  static const Color surface = darkPanel;
  static const Color surfaceAlt = darkPanelAlt;
  static const Color surfaceDeep = darkPanelDeep;
  static const Color outline = darkStroke;
  static const Color outlineStrong = darkStrokeStrong;
  static const Color onBackground = darkText;
  static const Color onSurface = darkText;
  static const Color onSurfaceSoft = darkTextSoft;
  static const Color onSurfaceVariant = darkMutedSoft;
  static const Color muted = darkMuted;
  static const Color mutedSoft = darkMutedSoft;
  static const Color signal = darkSignal;
  static const Color success = darkSuccessText;
  static const Color warning = darkWarningText;
  static const Color error = darkDanger;
  static const Color idle = darkIdle;

  static const ColorScheme darkColorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFFB0D18B),
    onPrimary: Color(0xFF1E3702),
    primaryContainer: darkPrimaryContainer,
    onPrimaryContainer: darkOnPrimaryContainer,
    secondary: Color(0xFFBFCBAD),
    onSecondary: Color(0xFF2A331F),
    secondaryContainer: darkSecondaryContainer,
    onSecondaryContainer: darkOnSecondaryContainer,
    tertiary: Color(0xFFA0CFCC),
    onTertiary: Color(0xFF003735),
    tertiaryContainer: darkTertiaryContainer,
    onTertiaryContainer: darkOnTertiaryContainer,
    error: Color(0xFFFFB4AB),
    onError: Color(0xFF690005),
    errorContainer: darkErrorContainer,
    onErrorContainer: darkOnErrorContainer,
    surface: Color(0xFF12140E),
    surfaceBright: Color(0xFF373A33),
    surfaceDim: Color(0xFF12140E),
    surfaceContainerLowest: Color(0xFF0C0F09),
    surfaceContainerLow: Color(0xFF1C1F18),
    surfaceContainer: Color(0xFF262922),
    surfaceContainerHigh: Color(0xFF282B24),
    surfaceContainerHighest: Color(0xFF33362E),
    onSurface: Color(0xFFE2E3D8),
    onSurfaceVariant: Color(0xFFC4C8BA),
    outline: Color(0xFF8E9285),
    outlineVariant: Color(0xFF44483D),
    inverseSurface: Color(0xFFE2E3D8),
    onInverseSurface: Color(0xFF2F312A),
    inversePrimary: Color(0xFF4A662D),
    scrim: Color(0x99000000),
    shadow: Color(0x66000000),
  );

  static const ColorScheme lightColorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xFF4A662D),
    onPrimary: Colors.white,
    primaryContainer: lightPrimaryContainer,
    onPrimaryContainer: lightOnPrimaryContainer,
    secondary: Color(0xFF57624A),
    onSecondary: Colors.white,
    secondaryContainer: lightSecondaryContainer,
    onSecondaryContainer: lightOnSecondaryContainer,
    tertiary: Color(0xFF386664),
    onTertiary: Colors.white,
    tertiaryContainer: lightTertiaryContainer,
    onTertiaryContainer: lightOnTertiaryContainer,
    error: Color(0xFFBA1A1A),
    onError: Colors.white,
    errorContainer: lightErrorContainer,
    onErrorContainer: lightOnErrorContainer,
    surface: Color(0xFFFEFEFC),
    surfaceBright: Color(0xFFFEFEFC),
    surfaceDim: Color(0xFFD9DBD0),
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: Color(0xFFF3F5E9),
    surfaceContainer: Color(0xFFEDEFE4),
    surfaceContainerHigh: Color(0xFFE8E9DE),
    surfaceContainerHighest: Color(0xFFE2E3D8),
    onSurface: Color(0xFF1A1C16),
    onSurfaceVariant: Color(0xFF44483D),
    outline: Color(0xFF75796C),
    outlineVariant: Color(0xFFC4C8BA),
    inverseSurface: Color(0xFF2F312A),
    onInverseSurface: Color(0xFFF0F2E6),
    inversePrimary: Color(0xFFB0D18B),
    scrim: Color(0x80000000),
    shadow: Color(0x33000000),
  );

  static Color boardFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkBoard : lightBoard;

  static Color desktopContentFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF1C1F18)
          : const Color(0xFFF3F5E9);

  static Color workspaceDividerFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF44483D)
          : const Color(0xFFC4C8BA);

  static Color boardAltFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkBoardAlt : lightBoardAlt;

  static Color screenFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkScreen : lightScreen;

  static Color panelFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkPanel : lightPanel;

  static Color surfaceFor(Brightness brightness) => panelFor(brightness);

  static Color panelAltFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkPanelAlt : lightPanelAlt;

  static Color surfaceAltFor(Brightness brightness) => panelAltFor(brightness);

  static Color panelDeepFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkPanelDeep : lightPanelDeep;

  static Color surfaceDeepFor(Brightness brightness) =>
      panelDeepFor(brightness);

  static Color outlineFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkStroke : lightStroke;

  static Color outlineStrongFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkStrokeStrong : lightStrokeStrong;

  static Color textFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkText : lightText;

  static Color onSurfaceFor(Brightness brightness) => textFor(brightness);

  static Color textSoftFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkTextSoft : lightTextSoft;

  static Color onSurfaceSoftFor(Brightness brightness) =>
      textSoftFor(brightness);

  static Color mutedFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkMuted : lightMuted;

  static Color mutedSoftFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkMutedSoft : lightMutedSoft;

  static Color onSurfaceVariantFor(Brightness brightness) =>
      mutedSoftFor(brightness);

  static Color signalFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkSignal : lightSignal;

  static Color accentBlueFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkPrimary : lightAccentBlue;

  static Color linkFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkPrimary : lightLink;

  static Color accentBlueOnFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkPrimaryOn : Colors.white;

  static Color userMessageSurfaceFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF334E17)
          : const Color(0xFFCBEDA5);

  static Color userMessageOnSurfaceFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFFCBEDA5)
          : const Color(0xFF334E17);

  static Color assistantMessageSurfaceFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF1C1F18)
          : const Color(0xFFF3F5E9);

  static Color assistantMessageBorderFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF44483D)
          : const Color(0xFFC4C8BA);

  static Color accentPurpleFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkAccentPurple : lightAccentPurple;

  static Color projectsAccentFor(Brightness brightness) =>
      accentPurpleFor(brightness);

  static Color primaryFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkPrimary : lightPrimary;

  static Color onPrimaryFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkPrimaryOn : lightPrimaryOn;

  static Color successSurfaceFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkSuccessBg : lightSuccessBg;

  static Color successBorderFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkSuccessStroke : lightSuccessStroke;

  static Color successTextFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkSuccessText : lightSuccessText;

  static Color successFor(Brightness brightness) => successTextFor(brightness);

  static Color warningSurfaceFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkWarningBg : lightWarningBg;

  static Color warningBorderFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkWarningStroke : lightWarningStroke;

  static Color warningTextFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkWarningText : lightWarningText;

  static Color warningFor(Brightness brightness) => warningTextFor(brightness);

  static Color warningMutedFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkWarningMuted : lightWarningMuted;

  static Color dangerFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkDanger : lightDanger;

  static Color errorFor(Brightness brightness) => dangerFor(brightness);

  static Color errorBgFor(Brightness brightness) => _blendWithSurface(
        errorFor(brightness),
        surfaceFor(brightness),
        brightness == Brightness.dark ? 0.16 : 0.10,
      );

  static Color errorBorderFor(Brightness brightness) => _blendWithSurface(
        errorFor(brightness),
        surfaceFor(brightness),
        brightness == Brightness.dark ? 0.42 : 0.22,
      );

  static Color errorIconFor(Brightness brightness) => errorFor(brightness);

  static Color errorTextFor(Brightness brightness) => errorFor(brightness);

  static Color idleFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkIdle : lightIdle;

  static Color callModeHeaderSurfaceFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? darkPanelDeep.withValues(alpha: 0.76)
          : Colors.white.withValues(alpha: 0.82);

  static Color callModePanelTopFor(Brightness brightness) =>
      brightness == Brightness.dark ? const Color(0xFF17202A) : Colors.white;

  static Color callModePanelBottomFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF10171E)
          : const Color(0xFFEEF3F7);

  static Color callModeControlTopFor(Brightness brightness) =>
      brightness == Brightness.dark ? const Color(0xFF171F28) : Colors.white;

  static Color callModeControlBottomFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF111820)
          : const Color(0xFFECF2F7);

  static Color callModeLiveSurfaceFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF14241C)
          : const Color(0xFFF0FAE7);

  static Color callModeLiveBorderFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF3B6335)
          : const Color(0xFF9ACF69);

  static Color callModeLiveTextFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkPrimary : const Color(0xFF2B7A12);

  static Color skeletonBaseFor(Brightness brightness) => _blendWithSurface(
        textFor(brightness),
        surfaceFor(brightness),
        brightness == Brightness.dark ? 0.10 : 0.05,
      );

  static Color skeletonHighlightFor(Brightness brightness) => _blendWithSurface(
        textFor(brightness),
        surfaceFor(brightness),
        brightness == Brightness.dark ? 0.18 : 0.10,
      );

  static Color tintSurfaceFor(
    Brightness brightness,
    Color accent, {
    Color? base,
    double darkAlpha = 0.16,
    double lightAlpha = 0.10,
  }) {
    return _blendWithSurface(
      accent,
      base ?? surfaceFor(brightness),
      brightness == Brightness.dark ? darkAlpha : lightAlpha,
    );
  }

  static Color tintBorderFor(
    Brightness brightness,
    Color accent, {
    Color? base,
    double darkAlpha = 0.42,
    double lightAlpha = 0.22,
  }) {
    return _blendWithSurface(
      accent,
      base ?? outlineFor(brightness),
      brightness == Brightness.dark ? darkAlpha : lightAlpha,
    );
  }

  static LinearGradient boardGradientFor(Brightness brightness) {
    if (brightness == Brightness.light) {
      return const LinearGradient(colors: [Colors.white, Colors.white]);
    }
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        boardFor(brightness),
        boardFor(brightness),
        boardAltFor(brightness),
      ],
      stops: const [0, 0.52, 1],
    );
  }

  static Color _blendWithSurface(Color accent, Color surface, double alpha) {
    return Color.alphaBlend(accent.withValues(alpha: alpha), surface);
  }
}
