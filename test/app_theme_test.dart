import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:routenote/src/core/theme/app_motion.dart';
import 'package:routenote/src/core/theme/app_theme.dart';
import 'package:routenote/src/core/theme/solar_theme_engine.dart';

/// WCAG 2.1 relative luminance for a single sRGB channel.
double _linear(double channel) {
  final double c = channel;
  return c <= 0.03928
      ? c / 12.92
      : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
}

/// WCAG contrast ratio between two opaque colours (1:1 … 21:1).
double _contrast(Color a, Color b) {
  final double la =
      0.2126 * _linear(a.r) + 0.7152 * _linear(a.g) + 0.0722 * _linear(a.b);
  final double lb =
      0.2126 * _linear(b.r) + 0.7152 * _linear(b.g) + 0.0722 * _linear(b.b);
  final double hi = math.max(la, lb);
  final double lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  // The bundled-font test below reads from rootBundle.
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MapNote design system — Daylight Alabaster', () {
    final ThemeData theme = AppTheme.daylight();

    test('uses the alabaster canvas and white surface', () {
      expect(theme.scaffoldBackgroundColor, const Color(0xFFF4F6F8));
      expect(theme.cardColor, const Color(0xFFFFFFFF));
      expect(theme.colorScheme.surface, const Color(0xFFFFFFFF));
      expect(theme.brightness, Brightness.light);
    });

    test('exposes cobalt/emerald accents and high-contrast text', () {
      expect(theme.colorScheme.primary, const Color(0xFF005FB8));
      expect(theme.colorScheme.secondary, const Color(0xFF00796B));
      expect(theme.colorScheme.tertiary, const Color(0xFF00796B));
      expect(theme.colorScheme.onSurface, const Color(0xFF111418));
      expect(theme.colorScheme.onSurfaceVariant, const Color(0xFF4A5568));
    });

    test('cards are 20px, flat, with the daylight border', () {
      final RoundedRectangleBorder shape =
          theme.cardTheme.shape! as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.circular(AppRadii.card));
      expect(theme.cardTheme.elevation, 0);
      expect(shape.side.color, const Color(0xFFDCE2E8));
      expect(shape.side.color, AppColors.daylightBorder);
      expect(shape.side.width, 1);
    });

    test('inputs are 16px with a cobalt focus ring', () {
      final OutlineInputBorder focused =
          theme.inputDecorationTheme.focusedBorder! as OutlineInputBorder;
      expect(focused.borderRadius, BorderRadius.circular(AppRadii.input));
      expect(focused.borderSide.color, const Color(0xFF005FB8));
      expect(focused.borderSide.width, 1.6);
    });

    test('primary buttons are pills', () {
      final OutlinedBorder shape = theme.filledButtonTheme.style!.shape!
          .resolve(<WidgetState>{})!;
      expect(shape, isA<StadiumBorder>());
    });
  });

  group('MapNote design system — Night BMW Amber', () {
    final ThemeData theme = AppTheme.nightAmber();

    test('draws on pure black with the warm near-black surface', () {
      expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
      expect(theme.cardColor, const Color(0xFF0B0908));
      expect(theme.colorScheme.surface, const Color(0xFF0B0908));
      expect(theme.brightness, Brightness.dark);
    });

    test('uses warm text tokens and BMW Amber accents', () {
      expect(theme.colorScheme.primary, const Color(0xFFFF6A00));
      expect(theme.colorScheme.secondary, const Color(0xFFFF6A00));
      expect(theme.colorScheme.tertiary, const Color(0xFFFF6A00));
      expect(theme.colorScheme.onSurface, const Color(0xFFF5EBE0));
      expect(theme.colorScheme.onSurfaceVariant, const Color(0xFFB89F8D));
    });

    test('cards carry the amber-tinted border', () {
      final RoundedRectangleBorder shape =
          theme.cardTheme.shape! as RoundedRectangleBorder;
      expect(shape.side.color, const Color(0xFF2A180C));
      expect(shape.side.color, AppColors.nightBorder);
    });
  });

  group('MapNote design system — typography & motion', () {
    test('applies Manrope across heading and body styles', () {
      for (final ThemeData theme in <ThemeData>[
        AppTheme.daylight(),
        AppTheme.nightAmber(),
      ]) {
        expect(theme.textTheme.headlineMedium?.fontFamily, 'Manrope');
        expect(theme.textTheme.bodyLarge?.fontFamily, 'Manrope');
        expect(theme.textTheme.labelLarge?.fontFamily, 'Manrope');
        // No secondary/fallback family: Manrope is the only face, resolved
        // from the local asset bundle.
        expect(theme.textTheme.bodyLarge?.fontFamilyFallback, isNull);
      }
    });

    test(
      'bundles every Manrope weight locally (no runtime fetching)',
      () async {
        const List<String> weights = <String>[
          'ExtraLight',
          'Light',
          'Regular',
          'Medium',
          'SemiBold',
          'Bold',
          'ExtraBold',
        ];
        for (final String weight in weights) {
          final ByteData bytes = await rootBundle.load(
            'assets/fonts/Manrope-$weight.ttf',
          );
          expect(
            bytes.lengthInBytes,
            greaterThan(1000),
            reason: 'assets/fonts/Manrope-$weight.ttf should be bundled',
          );
        }
      },
    );

    test('headlines are bold with tight tracking', () {
      final TextStyle headline = AppTheme.daylight().textTheme.headlineMedium!;
      expect(headline.fontWeight, FontWeight.w700);
      expect(headline.letterSpacing, -0.5);
    });

    test('routes every platform through the ease-out transition', () {
      final PageTransitionsTheme transitions =
          AppTheme.daylight().pageTransitionsTheme;
      for (final TargetPlatform platform in TargetPlatform.values) {
        expect(
          transitions.builders[platform],
          isA<MapNotePageTransitionsBuilder>(),
        );
      }
    });
  });

  group('MapNote design system — WCAG contrast & accent policy', () {
    test('daylight text meets WCAG AA/AAA on every surface', () {
      final ThemeData theme = AppTheme.daylight();
      final Color surface = theme.cardColor;
      final Color background = theme.scaffoldBackgroundColor;

      for (final Color host in <Color>[surface, background]) {
        expect(
          _contrast(theme.colorScheme.onSurface, host),
          greaterThanOrEqualTo(AppColors.minTextContrast),
        );
        expect(
          _contrast(theme.colorScheme.onSurfaceVariant, host),
          greaterThanOrEqualTo(AppColors.minTextContrast),
        );
        expect(
          _contrast(theme.colorScheme.primary, host),
          greaterThanOrEqualTo(AppColors.minTextContrast),
        );
        expect(
          _contrast(theme.colorScheme.secondary, host),
          greaterThanOrEqualTo(AppColors.minTextContrast),
        );
      }
      expect(
        _contrast(theme.colorScheme.onPrimary, theme.colorScheme.primary),
        greaterThanOrEqualTo(AppColors.minTextContrast),
      );
    });

    test('night text meets WCAG AA/AAA on black and warm surface', () {
      final ThemeData theme = AppTheme.nightAmber();
      for (final Color host in <Color>[
        theme.scaffoldBackgroundColor,
        theme.cardColor,
      ]) {
        expect(
          _contrast(theme.colorScheme.onSurface, host),
          greaterThanOrEqualTo(AppColors.minTextContrast),
        );
        expect(
          _contrast(theme.colorScheme.onSurfaceVariant, host),
          greaterThanOrEqualTo(AppColors.minTextContrast),
        );
        expect(
          _contrast(theme.colorScheme.primary, host),
          greaterThanOrEqualTo(AppColors.minTextContrast),
        );
      }
      expect(
        _contrast(theme.colorScheme.onPrimary, theme.colorScheme.primary),
        greaterThanOrEqualTo(AppColors.minTextContrast),
      );
    });

    test('solar modes resolve to their automatic palettes', () {
      expect(
        AppTheme.forMode(SolarThemeMode.daylight).scaffoldBackgroundColor,
        AppColors.daylightBackground,
      );
      expect(
        AppTheme.forMode(SolarThemeMode.nightAmber).colorScheme.primary,
        AppColors.nightAccent,
      );
    });

    test('card borders follow the active palette tokens', () {
      RoundedRectangleBorder shapeOf(ThemeData theme) =>
          theme.cardTheme.shape! as RoundedRectangleBorder;

      expect(
        shapeOf(AppTheme.daylight()).side.color,
        AppColors.daylightBorder,
      );
      expect(
        shapeOf(AppTheme.nightAmber()).side.color,
        AppColors.nightBorder,
      );

      final OutlineInputBorder enabled =
          AppTheme.daylight().inputDecorationTheme.enabledBorder!
              as OutlineInputBorder;
      expect(enabled.borderSide.color, AppColors.daylightBorder);
    });
  });
}
