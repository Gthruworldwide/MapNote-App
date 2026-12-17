import 'package:flutter/material.dart';

import 'app_motion.dart';
import 'solar_theme_engine.dart';

/// The MapNote colour tokens for the automatic Circadian & Solar-Adaptive
/// palettes.
///
/// Every colour used across the app resolves back to one of these tokens via
/// the [ThemeData] built by [AppTheme] and selected by [SolarThemeEngine]:
///
/// * **Daylight Alabaster** — high-luminance canvas and cobalt/emerald accents
///   for direct-sunlight legibility.
/// * **Night BMW Amber** — pure-black OLED canvas with amber accents and warm
///   low-blue text so rhodopsin night vision is preserved.
class AppColors {
  const AppColors._();

  // --- Shared brand / semantic tokens -------------------------------------
  /// WhatsApp brand green, used only to mark share affordances.
  static const Color whatsapp = Color(0xFF25D366);

  /// Clears the AA/AAA bar for normal body text on a light/white surface.
  static const double minTextContrast = 4.5;

  static const Color error = Color(0xFFE5484D);

  /// Pure white used as the on-accent foreground in daylight mode.
  static const Color onLightAccent = Color(0xFFFFFFFF);

  /// Near-black used as the on-accent foreground in night mode.
  static const Color onNightAccent = Color(0xFF0B0908);

  // --- Daylight Alabaster palette -----------------------------------------
  static const Color daylightBackground = Color(0xFFF4F6F8);
  static const Color daylightSurface = Color(0xFFFFFFFF);
  static const Color daylightBorder = Color(0xFFDCE2E8);
  static const Color daylightBorderStrong = Color(0xFFB8C4D0);
  static const Color daylightTextPrimary = Color(0xFF111418);
  static const Color daylightTextSecondary = Color(0xFF4A5568);

  /// Cobalt primary accent for active controls and key values.
  static const Color daylightAccent = Color(0xFF005FB8);

  /// Emerald secondary accent.
  static const Color daylightSecondaryAccent = Color(0xFF00796B);
  static const Color daylightSnackBarBackground = Color(0xFF111418);
  static const Color daylightSnackBarAction = Color(0xFF9CCBFF);

  // --- Night BMW Amber palette --------------------------------------------
  /// Pure black so OLED pixels are off and night vision is preserved.
  static const Color nightBackground = Color(0xFF000000);
  static const Color nightSurface = Color(0xFF0B0908);
  static const Color nightBorder = Color(0xFF2A180C);
  static const Color nightBorderStrong = Color(0xFF4A2C14);
  static const Color nightTextPrimary = Color(0xFFF5EBE0);
  static const Color nightTextSecondary = Color(0xFFB89F8D);

  /// BMW Amber primary accent for active controls and key values.
  static const Color nightAccent = Color(0xFFFF6A00);
  static const Color nightSnackBarBackground = Color(0xFF1C130C);

  // --- Motion palette (history timeline & route map) ----------------------
  /// Drive accent — the blue used by the drive card's rail and the vehicle
  /// polyline, so a trip reads as one colour in both surfaces.
  static const Color motionDrive = Color(0xFF1E6BFF);

  /// Walking accent — green, distinct from [motionDrive] in both brightnesses.
  /// Colour is never the only cue: every surface also carries the icon and the
  /// localized label.
  static const Color motionWalk = Color(0xFF128C46);

  /// Running accent — violet. Sits between [motionWalk] and [motionStop] in
  /// hue so a run reads as "faster walking" without ever being confused with a
  /// drive; icon and label still carry the meaning on their own.
  static const Color motionRun = Color(0xFF8E24AA);

  /// Stopover accent — amber. Deliberately not [error]: a stop is not a fault.
  static const Color motionStop = Color(0xFFB26A00);

  // --- Status / badge accents ---------------------------------------------
  /// Warning amber for "permission granted but inactive" states.
  static const Color statusWarning = Color(0xFFFB8C00);
  static const Color statusWarningSurface = Color(0xFFFEF3E0);

  /// AutoMotion badge gradient/ring colors.
  static const Color badgeActiveA = Color(0xFF00E5FF);
  static const Color badgeActiveB = Color(0xFF38FFB0);
  static const Color badgeActiveATransparent = Color(0x0000E5FF);
  static const Color badgeActiveAGlow = Color(0x2200E5FF);
  static const Color badgePausedA = Color(0xFF5C6BC0);
  static const Color badgePausedB = Color(0xFF9FA8DA);
  static const Color badgeUnavailableA = Color(0xFFFF6B6B);
  static const Color badgeUnavailableB = Color(0xFFFF9E9E);
  static const Color badgeQualityUnknown = Color(0xFFBDC3C7);
}

/// Corner radii used throughout the design system.
class AppRadii {
  const AppRadii._();

  static const double pill = 999;
  static const double sheet = 28;
  static const double card = 20;
  static const double input = 16;
  static const double row = 14;
}

/// Centralised "MapNote" Material 3 theme: colours, Manrope typography and the
/// component shapes (pill buttons, 20px cards, 16px inputs).
///
/// The active palette is automatic: [SolarThemeEngine] chooses
/// [SolarThemeMode.daylight] or [SolarThemeMode.nightAmber], and
/// [forMode] resolves the matching [ThemeData].
class AppTheme {
  const AppTheme._();

  /// Daylight Alabaster theme (sun elevation >= -0.83 deg).
  static ThemeData daylight() => _build(SolarThemeMode.daylight);

  /// Night BMW Amber theme (sun elevation < -0.83 deg or tunnel blackout).
  static ThemeData nightAmber() => _build(SolarThemeMode.nightAmber);

  /// Resolves the active theme for [mode].
  static ThemeData forMode(SolarThemeMode mode) => _build(mode);

  static ThemeData _build(SolarThemeMode mode) {
    final bool isDaylight = mode == SolarThemeMode.daylight;
    final Brightness brightness =
        isDaylight ? Brightness.light : Brightness.dark;

    final Color background = isDaylight
        ? AppColors.daylightBackground
        : AppColors.nightBackground;
    final Color surface = isDaylight
        ? AppColors.daylightSurface
        : AppColors.nightSurface;
    final Color textPrimary = isDaylight
        ? AppColors.daylightTextPrimary
        : AppColors.nightTextPrimary;
    final Color textSecondary = isDaylight
        ? AppColors.daylightTextSecondary
        : AppColors.nightTextSecondary;
    final Color border = isDaylight
        ? AppColors.daylightBorder
        : AppColors.nightBorder;
    final Color borderStrong = isDaylight
        ? AppColors.daylightBorderStrong
        : AppColors.nightBorderStrong;

    final Color accent = isDaylight
        ? AppColors.daylightAccent
        : AppColors.nightAccent;
    final Color secondaryAccent = isDaylight
        ? AppColors.daylightSecondaryAccent
        : AppColors.nightAccent;
    final Color onAccent = isDaylight
        ? AppColors.onLightAccent
        : AppColors.onNightAccent;
    final Color snackBarBackground = isDaylight
        ? AppColors.daylightSnackBarBackground
        : AppColors.nightSnackBarBackground;
    final Color snackBarAction = isDaylight
        ? AppColors.daylightSnackBarAction
        : AppColors.nightAccent;

    final ColorScheme scheme =
        ColorScheme.fromSeed(
          seedColor: accent,
          brightness: brightness,
        ).copyWith(
          primary: accent,
          onPrimary: onAccent,
          primaryContainer: accent.withValues(alpha: 0.12),
          onPrimaryContainer: accent,
          secondary: secondaryAccent,
          onSecondary: onAccent,
          secondaryContainer: secondaryAccent.withValues(alpha: 0.10),
          onSecondaryContainer: secondaryAccent,
          tertiary: secondaryAccent,
          onTertiary: onAccent,
          error: AppColors.error,
          onError: AppColors.onLightAccent,
          surface: surface,
          onSurface: textPrimary,
          onSurfaceVariant: textSecondary,
          outline: borderStrong,
          outlineVariant: border,
          surfaceContainerHighest: surface,
        );

    final TextTheme text = _textTheme(brightness, textPrimary, textSecondary);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      cardColor: surface,
      dividerColor: border,
      textTheme: text,
      primaryTextTheme: text,
      splashColor: accent.withValues(alpha: 0.08),
      highlightColor: accent.withValues(alpha: 0.04),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: accent,
        selectionColor: accent.withValues(alpha: 0.25),
        selectionHandleColor: accent,
      ),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: background,
        foregroundColor: textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: text.titleLarge?.copyWith(
          color: textPrimary,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      iconTheme: IconThemeData(color: textPrimary, size: 22),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        hintStyle: TextStyle(color: textSecondary, fontWeight: FontWeight.w400),
        labelStyle: TextStyle(color: textSecondary),
        floatingLabelStyle: TextStyle(
          color: accent,
          fontWeight: FontWeight.w600,
        ),
        prefixIconColor: textSecondary,
        suffixIconColor: textSecondary,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.input),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.input),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.input),
          borderSide: BorderSide(color: accent, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.input),
          borderSide: const BorderSide(color: AppColors.error, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.input),
          borderSide: const BorderSide(color: AppColors.error, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          elevation: const WidgetStatePropertyAll<double>(0),
          minimumSize: const WidgetStatePropertyAll<Size>(Size(64, 54)),
          padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
            EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          ),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            StadiumBorder(
              side: BorderSide(
                color: accent.withValues(alpha: 0.30),
                width: 1.2,
              ),
            ),
          ),
          textStyle: const WidgetStatePropertyAll<TextStyle>(
            TextStyle(
              fontFamily: 'Manrope',
              fontWeight: FontWeight.w600,
              fontSize: 16,
              letterSpacing: 0.2,
            ),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          elevation: const WidgetStatePropertyAll<double>(0),
          backgroundColor: WidgetStatePropertyAll<Color>(accent),
          foregroundColor: WidgetStatePropertyAll<Color>(onAccent),
          minimumSize: const WidgetStatePropertyAll<Size>(Size(64, 54)),
          padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
            EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          ),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            StadiumBorder(
              side: BorderSide(
                color: accent.withValues(alpha: 0.30),
                width: 1.2,
              ),
            ),
          ),
          textStyle: const WidgetStatePropertyAll<TextStyle>(
            TextStyle(
              fontFamily: 'Manrope',
              fontWeight: FontWeight.w600,
              fontSize: 16,
              letterSpacing: 0.2,
            ),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          elevation: const WidgetStatePropertyAll<double>(0),
          foregroundColor: WidgetStatePropertyAll<Color>(textPrimary),
          minimumSize: const WidgetStatePropertyAll<Size>(Size(64, 52)),
          padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
            EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          ),
          side: WidgetStatePropertyAll<BorderSide>(
            BorderSide(color: borderStrong),
          ),
          shape: const WidgetStatePropertyAll<OutlinedBorder>(StadiumBorder()),
          textStyle: const WidgetStatePropertyAll<TextStyle>(
            TextStyle(
              fontFamily: 'Manrope',
              fontWeight: FontWeight.w600,
              fontSize: 15,
              letterSpacing: 0.1,
            ),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll<Color>(accent),
          padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
            EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          shape: const WidgetStatePropertyAll<OutlinedBorder>(StadiumBorder()),
          textStyle: const WidgetStatePropertyAll<TextStyle>(
            TextStyle(
              fontFamily: 'Manrope',
              fontWeight: FontWeight.w600,
              fontSize: 15,
              letterSpacing: 0.1,
            ),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: accent.withValues(alpha: 0.12),
        disabledColor: surface,
        side: BorderSide(color: border),
        shape: const StadiumBorder(),
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        labelStyle: TextStyle(
          fontFamily: 'Manrope',
          color: textPrimary,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: 'Manrope',
          color: accent,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: border),
        ),
        titleTextStyle: text.titleLarge?.copyWith(
          color: textPrimary,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        contentTextStyle: text.bodyMedium?.copyWith(color: textSecondary),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        showDragHandle: true,
        dragHandleColor: borderStrong,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadii.sheet),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: snackBarBackground,
        contentTextStyle: TextStyle(
          color: isDaylight
              ? AppColors.onLightAccent
              : AppColors.nightTextPrimary,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: snackBarAction,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.row),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: accent,
        textColor: textPrimary,
        titleTextStyle: text.titleMedium?.copyWith(
          color: textPrimary,
          fontWeight: FontWeight.w600,
        ),
        subtitleTextStyle: text.bodySmall?.copyWith(color: textSecondary),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.row),
        ),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) =>
              states.contains(WidgetState.selected) ? accent : null,
        ),
        thumbColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) =>
              states.contains(WidgetState.selected) ? onAccent : null,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: border,
      ),
      dividerTheme: DividerThemeData(space: 1, thickness: 1, color: border),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: MapNotePageTransitionsBuilder(),
          TargetPlatform.iOS: MapNotePageTransitionsBuilder(),
          TargetPlatform.macOS: MapNotePageTransitionsBuilder(),
          TargetPlatform.windows: MapNotePageTransitionsBuilder(),
          TargetPlatform.linux: MapNotePageTransitionsBuilder(),
          TargetPlatform.fuchsia: MapNotePageTransitionsBuilder(),
        },
      ),
    );
  }

  /// Builds the Manrope [TextTheme] with the MapNote tracking and weights.
  static TextTheme _textTheme(
    Brightness brightness,
    Color textPrimary,
    Color textSecondary,
  ) {
    // Use the locally bundled Manrope family (declared in pubspec.yaml) rather
    // than any runtime font loader, so text paints correctly offline.
    final TextTheme raw = brightness == Brightness.light
        ? ThemeData.light().textTheme
        : ThemeData.dark().textTheme;
    final TextTheme base = raw.apply(fontFamily: 'Manrope');

    TextStyle? headline(TextStyle? style) => style?.copyWith(
      color: textPrimary,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.5,
    );

    return base.copyWith(
      displayLarge: headline(base.displayLarge),
      displayMedium: headline(base.displayMedium),
      displaySmall: headline(base.displaySmall),
      headlineLarge: headline(base.headlineLarge),
      headlineMedium: headline(base.headlineMedium),
      headlineSmall: headline(base.headlineSmall),
      titleLarge: base.titleLarge?.copyWith(
        color: textPrimary,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
      titleMedium: base.titleMedium?.copyWith(
        color: textPrimary,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
      titleSmall: base.titleSmall?.copyWith(
        color: textPrimary,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: base.bodyLarge?.copyWith(
        color: textPrimary,
        fontWeight: FontWeight.w400,
      ),
      bodyMedium: base.bodyMedium?.copyWith(
        color: textSecondary,
        fontWeight: FontWeight.w400,
      ),
      bodySmall: base.bodySmall?.copyWith(
        color: textSecondary,
        fontWeight: FontWeight.w400,
      ),
      labelLarge: base.labelLarge?.copyWith(
        color: textPrimary,
        fontWeight: FontWeight.w600,
      ),
      labelMedium: base.labelMedium?.copyWith(
        color: textSecondary,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      ),
      labelSmall: base.labelSmall?.copyWith(
        color: textSecondary,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.4,
      ),
    );
  }
}
