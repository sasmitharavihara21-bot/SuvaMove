import 'package:flutter/material.dart';

/// Design tokens (spacing, radii, elevation, motion, icon sizes) exposed as a
/// [ThemeExtension] so presentation code never hard-codes layout numbers.
///
/// Read them with [SuvaTokens.of]; it falls back to [SuvaTokens.standard] when
/// the active theme does not register the extension (for example in a bare
/// `MaterialApp` used by a test).
@immutable
class SuvaTokens extends ThemeExtension<SuvaTokens> {
  /// Creates a [SuvaTokens] set.
  const SuvaTokens({
    required this.spaceXs,
    required this.spaceSm,
    required this.spaceMd,
    required this.spaceLg,
    required this.spaceXl,
    required this.spaceXxl,
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusLg,
    required this.radiusPill,
    required this.elevationNone,
    required this.elevationLow,
    required this.elevationMid,
    required this.durationFast,
    required this.durationBase,
    required this.durationSlow,
    required this.curveStandard,
    required this.curveEmphasized,
    required this.iconSm,
    required this.iconMd,
    required this.iconLg,
    required this.iconXl,
    required this.minTouchTarget,
  });

  /// Spacing 4.
  final double spaceXs;

  /// Spacing 8.
  final double spaceSm;

  /// Spacing 12.
  final double spaceMd;

  /// Spacing 16.
  final double spaceLg;

  /// Spacing 24.
  final double spaceXl;

  /// Spacing 32.
  final double spaceXxl;

  /// Small corner radius (chips, inputs).
  final double radiusSm;

  /// Medium corner radius (buttons, snackbars).
  final double radiusMd;

  /// Large corner radius (cards).
  final double radiusLg;

  /// Fully rounded pill radius.
  final double radiusPill;

  /// Flat surface elevation.
  final double elevationNone;

  /// Subtle raised surface elevation.
  final double elevationLow;

  /// Floating surface elevation (dialogs, sheets).
  final double elevationMid;

  /// Fast animation (120 ms): press feedback, taps.
  final Duration durationFast;

  /// Base animation (200 ms): list entrances, indicators.
  final Duration durationBase;

  /// Slow animation (300 ms): page and tab transitions.
  final Duration durationSlow;

  /// Default easing curve.
  final Curve curveStandard;

  /// Emphasised easing used for pop-in effects.
  final Curve curveEmphasized;

  /// Small icon size.
  final double iconSm;

  /// Medium icon size.
  final double iconMd;

  /// Large icon size.
  final double iconLg;

  /// Extra-large icon size (empty-state glyphs).
  final double iconXl;

  /// Minimum accessible touch target (48 dp).
  final double minTouchTarget;

  /// Standard SuvaMove token set.
  static const SuvaTokens standard = SuvaTokens(
    spaceXs: 4,
    spaceSm: 8,
    spaceMd: 12,
    spaceLg: 16,
    spaceXl: 24,
    spaceXxl: 32,
    radiusSm: 14,
    radiusMd: 16,
    radiusLg: 24,
    radiusPill: 999,
    elevationNone: 0,
    elevationLow: 1,
    elevationMid: 3,
    durationFast: Duration(milliseconds: 120),
    durationBase: Duration(milliseconds: 200),
    durationSlow: Duration(milliseconds: 300),
    curveStandard: Curves.easeOutCubic,
    curveEmphasized: Curves.easeOutBack,
    iconSm: 16,
    iconMd: 24,
    iconLg: 32,
    iconXl: 48,
    minTouchTarget: 48,
  );

  /// Returns the tokens registered on the active theme, or [standard].
  static SuvaTokens of(BuildContext context) =>
      Theme.of(context).extension<SuvaTokens>() ?? standard;

  /// Returns [d] unless the platform requests reduced motion, in which case
  /// [Duration.zero].
  static Duration motion(BuildContext context, Duration d) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : d;

  @override
  SuvaTokens copyWith({
    double? spaceLg,
    Duration? durationBase,
  }) {
    return SuvaTokens(
      spaceXs: spaceXs,
      spaceSm: spaceSm,
      spaceMd: spaceMd,
      spaceLg: spaceLg ?? this.spaceLg,
      spaceXl: spaceXl,
      spaceXxl: spaceXxl,
      radiusSm: radiusSm,
      radiusMd: radiusMd,
      radiusLg: radiusLg,
      radiusPill: radiusPill,
      elevationNone: elevationNone,
      elevationLow: elevationLow,
      elevationMid: elevationMid,
      durationFast: durationFast,
      durationBase: durationBase ?? this.durationBase,
      durationSlow: durationSlow,
      curveStandard: curveStandard,
      curveEmphasized: curveEmphasized,
      iconSm: iconSm,
      iconMd: iconMd,
      iconLg: iconLg,
      iconXl: iconXl,
      minTouchTarget: minTouchTarget,
    );
  }

  @override
  SuvaTokens lerp(ThemeExtension<SuvaTokens>? other, double t) {
    // Tokens are constants shared by light and dark themes.
    return this;
  }
}

/// Tabular-figure helper so changing numbers (pain level, timers, stats) do
/// not jitter horizontally.
extension SuvaTextStyleX on TextStyle {
  /// Returns this style with tabular (fixed-width) digits.
  TextStyle get tabular => copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}

/// Named typography hierarchy mapped onto the Material [TextTheme].
extension SuvaTextThemeX on TextTheme {
  /// Screen title (largest, one per screen).
  TextStyle get screenTitle => headlineSmall ?? const TextStyle();

  /// Section title inside a screen or card.
  TextStyle get sectionTitle => titleMedium ?? const TextStyle();

  /// Default reading text.
  TextStyle get body => bodyMedium ?? const TextStyle();

  /// Secondary, small supporting text.
  TextStyle get caption => bodySmall ?? const TextStyle();

  /// Large figure with tabular digits (stats, timers, pain levels).
  TextStyle get figure =>
      (titleLarge ?? const TextStyle()).copyWith(
        fontWeight: FontWeight.w800,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}
