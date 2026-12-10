import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:suvamove/core/theme/suva_page_transitions.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';

/// Theme extension providing pain-scale colour tokens and helper methods
/// for mild (0-3), moderate (4-6), and strong (7-10) pain levels.
@immutable
class PainScaleColors extends ThemeExtension<PainScaleColors> {
  /// Creates a [PainScaleColors] token set.
  const PainScaleColors({
    required this.mild,
    required this.moderate,
    required this.strong,
  });

  /// Colour for mild pain levels (0-3).
  final Color mild;

  /// Colour for moderate pain levels (4-6).
  final Color moderate;

  /// Colour for strong pain levels (7-10).
  final Color strong;

  /// Default light-theme pain-scale palette.
  static const PainScaleColors light = PainScaleColors(
    mild: Color(0xFF2E7D5B),
    moderate: Color(0xFFF2B544),
    strong: Color(0xFFC94330),
  );

  /// High-contrast dark-theme pain-scale palette.
  static const PainScaleColors dark = PainScaleColors(
    mild: Color(0xFF52B788),
    moderate: Color(0xFFF5C469),
    strong: Color(0xFFE86A58),
  );

  /// Returns the colour associated with [level] on the 0-10 pain scale.
  Color colorFor(int level) {
    final clamped = level.clamp(0, 10);
    if (clamped <= 3) return mild;
    if (clamped <= 6) return moderate;
    return strong;
  }

  /// Returns a clear text label for [level] so pain never relies on colour alone.
  String labelFor(int level) {
    final clamped = level.clamp(0, 10);
    if (clamped == 0) return 'No pain';
    if (clamped <= 3) return 'Mild';
    if (clamped <= 6) return 'Moderate';
    return 'Strong';
  }

  @override
  PainScaleColors copyWith({Color? mild, Color? moderate, Color? strong}) {
    return PainScaleColors(
      mild: mild ?? this.mild,
      moderate: moderate ?? this.moderate,
      strong: strong ?? this.strong,
    );
  }

  @override
  PainScaleColors lerp(ThemeExtension<PainScaleColors>? other, double t) {
    if (other is! PainScaleColors) return this;
    return PainScaleColors(
      mild: Color.lerp(mild, other.mild, t) ?? mild,
      moderate: Color.lerp(moderate, other.moderate, t) ?? moderate,
      strong: Color.lerp(strong, other.strong, t) ?? strong,
    );
  }
}

/// Material 3 light and dark theme definitions for SuvaMove.
abstract final class SuvaTheme {
  /// Primary text and header navy colour.
  static const Color navy = Color(0xFF1F2A44);

  /// Primary action coral colour (>= 4.5:1 contrast on both sand and white).
  static const Color coral = Color(0xFFC23D2A);

  /// Warm sand background colour.
  static const Color sand = Color(0xFFF7F3EE);

  /// Error colour.
  static const Color error = Color(0xFFB3261E);

  /// Dark theme background colour.
  static const Color darkBackground = Color(0xFF121826);

  /// Dark theme elevated surface colour.
  static const Color darkSurface = Color(0xFF1B2438);

  /// Dark theme high-contrast text colour.
  static const Color darkOnSurface = Color(0xFFF4F1EC);

  /// Dark theme primary coral tuned for >= 4.5:1 contrast.
  static const Color darkCoral = Color(0xFFE86A58);

  /// Builds the Material 3 light theme for SuvaMove.
  static ThemeData light() {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: coral,
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFFBE0DC),
      onPrimaryContainer: Color(0xFF410E08),
      secondary: navy,
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFDCE2F0),
      onSecondaryContainer: navy,
      tertiary: Color(0xFF2E7D5B),
      onTertiary: Colors.white,
      error: error,
      onError: Colors.white,
      surface: sand,
      onSurface: navy,
      surfaceContainerHighest: Color(0xFFEBE4DC),
      onSurfaceVariant: Color(0xFF444B5C),
      outline: Color(0xFF757B8A),
    );

    return _buildTheme(
      colorScheme: colorScheme,
      scaffoldBackground: sand,
      cardColor: Colors.white,
      inputFillColor: Colors.white,
      painScaleColors: PainScaleColors.light,
    );
  }

  /// Builds the Material 3 dark theme for SuvaMove with >= 4.5:1 contrast.
  static ThemeData dark() {
    const colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: darkCoral,
      onPrimary: darkBackground,
      primaryContainer: Color(0xFF6B2319),
      onPrimaryContainer: Color(0xFFFFDAD4),
      secondary: Color(0xFFB8C4DF),
      onSecondary: darkBackground,
      secondaryContainer: Color(0xFF2A3654),
      onSecondaryContainer: darkOnSurface,
      tertiary: Color(0xFF52B788),
      onTertiary: darkBackground,
      error: Color(0xFFF2B8B5),
      onError: Color(0xFF601410),
      surface: darkBackground,
      onSurface: darkOnSurface,
      surfaceContainerHighest: Color(0xFF25304A),
      onSurfaceVariant: Color(0xFFC8CEDB),
      outline: Color(0xFF8E96AA),
    );

    return _buildTheme(
      colorScheme: colorScheme,
      scaffoldBackground: darkBackground,
      cardColor: darkSurface,
      inputFillColor: darkSurface,
      painScaleColors: PainScaleColors.dark,
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme colorScheme,
    required Color scaffoldBackground,
    required Color cardColor,
    required Color inputFillColor,
    required PainScaleColors painScaleColors,
  }) {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBackground,
    );

    const tokens = SuvaTokens.standard;
    final textTheme = _nunitoTextTheme()
        .merge(base.textTheme)
        .apply(
          bodyColor: colorScheme.onSurface,
          displayColor: colorScheme.onSurface,
        );

    return base.copyWith(
      textTheme: textTheme,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: SuvaSlidePageTransitionsBuilder(),
          TargetPlatform.iOS: SuvaSlidePageTransitionsBuilder(),
          TargetPlatform.windows: SuvaSlidePageTransitionsBuilder(),
          TargetPlatform.linux: SuvaSlidePageTransitionsBuilder(),
          TargetPlatform.macOS: SuvaSlidePageTransitionsBuilder(),
          TargetPlatform.fuchsia: SuvaSlidePageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBackground,
        foregroundColor: colorScheme.onSurface,
        elevation: tokens.elevationNone,
        scrolledUnderElevation: tokens.elevationNone,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: colorScheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: tokens.elevationNone,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusLg),
        ),
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusLg),
        ),
        elevation: tokens.elevationMid,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: colorScheme.onSurface,
          fontWeight: FontWeight.w800,
        ),
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: Size(tokens.minTouchTarget, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusMd),
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: Size(tokens.minTouchTarget, tokens.minTouchTarget),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusMd),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: Size(tokens.minTouchTarget, tokens.minTouchTarget),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: const StadiumBorder(),
        labelStyle: textTheme.labelMedium?.copyWith(
          color: colorScheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: inputFillColor,
        errorMaxLines: 2,
        errorStyle: TextStyle(
          color: colorScheme.error,
          fontWeight: FontWeight.w600,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusSm),
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusSm),
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusSm),
          borderSide: BorderSide(color: colorScheme.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusSm),
          borderSide: BorderSide(color: colorScheme.error, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusSm),
          borderSide: BorderSide(color: colorScheme.error, width: 2),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: tokens.elevationMid,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusSm),
        ),
      ),
      extensions: [painScaleColors, tokens],
    );
  }

  static TextTheme _nunitoTextTheme() {
    final gf = GoogleFonts.nunitoTextTheme();
    return TextTheme(
      displayLarge: gf.displayLarge?.copyWith(
        fontWeight: FontWeight.w800,
        height: 1.15,
      ),
      displayMedium: gf.displayMedium?.copyWith(
        fontWeight: FontWeight.w800,
        height: 1.2,
      ),
      displaySmall: gf.displaySmall?.copyWith(
        fontWeight: FontWeight.w800,
        height: 1.2,
      ),
      headlineLarge: gf.headlineLarge?.copyWith(
        fontWeight: FontWeight.w800,
        height: 1.2,
      ),
      headlineMedium: gf.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        height: 1.25,
      ),
      headlineSmall: gf.headlineSmall?.copyWith(
        fontWeight: FontWeight.w800,
        height: 1.25,
      ),
      titleLarge: gf.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        height: 1.25,
      ),
      titleMedium: gf.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        height: 1.3,
      ),
      titleSmall: gf.titleSmall?.copyWith(
        fontWeight: FontWeight.w600,
        height: 1.35,
      ),
      bodyLarge: gf.bodyLarge?.copyWith(
        fontWeight: FontWeight.w400,
        height: 1.45,
      ),
      bodyMedium: gf.bodyMedium?.copyWith(
        fontWeight: FontWeight.w400,
        height: 1.45,
      ),
      bodySmall: gf.bodySmall?.copyWith(
        fontWeight: FontWeight.w400,
        height: 1.4,
      ),
      labelLarge: gf.labelLarge?.copyWith(
        fontWeight: FontWeight.w800,
        height: 1.25,
      ),
      labelMedium: gf.labelMedium?.copyWith(
        fontWeight: FontWeight.w600,
        height: 1.3,
      ),
      labelSmall: gf.labelSmall?.copyWith(
        fontWeight: FontWeight.w600,
        height: 1.3,
      ),
    );
  }
}
