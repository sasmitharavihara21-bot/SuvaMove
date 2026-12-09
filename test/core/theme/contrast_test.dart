import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/theme/suva_theme.dart';

/// Computes WCAG 2.1 relative luminance for [color].
double relativeLuminance(Color color) {
  double linearize(double c) {
    return c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  final r = linearize(color.r);
  final g = linearize(color.g);
  final b = linearize(color.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

/// Computes WCAG 2.1 contrast ratio (`1.0` to `21.0`) between [foreground]
/// and [background] (compositing alpha over [background] when translucent).
double contrastRatio(Color foreground, Color background) {
  final effectiveFg = foreground.a < 1.0
      ? Color.alphaBlend(foreground, background)
      : foreground;
  final l1 = relativeLuminance(effectiveFg);
  final l2 = relativeLuminance(background);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  void verifyThemeContrast(String name, ThemeData theme) {
    final cs = theme.colorScheme;
    final cardBg = theme.cardTheme.color ?? cs.surface;
    final painColors = theme.extension<PainScaleColors>()!;

    // Text pairs >= 4.5:1
    expect(
      contrastRatio(cs.onSurface, cs.surface),
      greaterThanOrEqualTo(4.5),
      reason: '$name onSurface on surface',
    );
    expect(
      contrastRatio(cs.onSurface, cardBg),
      greaterThanOrEqualTo(4.5),
      reason: '$name onSurface on card',
    );
    expect(
      contrastRatio(cs.onSurfaceVariant, cs.surface),
      greaterThanOrEqualTo(4.5),
      reason: '$name onSurfaceVariant on surface',
    );
    expect(
      contrastRatio(cs.onSurfaceVariant, cardBg),
      greaterThanOrEqualTo(4.5),
      reason: '$name onSurfaceVariant on card',
    );
    expect(
      contrastRatio(cs.onPrimary, cs.primary),
      greaterThanOrEqualTo(4.5),
      reason: '$name onPrimary on primary',
    );
    expect(
      contrastRatio(cs.primary, cs.surface),
      greaterThanOrEqualTo(4.5),
      reason: '$name primary on surface',
    );
    expect(
      contrastRatio(cs.primary, cardBg),
      greaterThanOrEqualTo(4.5),
      reason: '$name primary on card',
    );
    expect(
      contrastRatio(cs.onPrimaryContainer, cs.primaryContainer),
      greaterThanOrEqualTo(4.5),
      reason: '$name onPrimaryContainer on primaryContainer',
    );
    expect(
      contrastRatio(cs.onSecondary, cs.secondary),
      greaterThanOrEqualTo(4.5),
      reason: '$name onSecondary on secondary',
    );
    expect(
      contrastRatio(cs.onSecondaryContainer, cs.secondaryContainer),
      greaterThanOrEqualTo(4.5),
      reason: '$name onSecondaryContainer on secondaryContainer',
    );
    expect(
      contrastRatio(cs.error, cs.surface),
      greaterThanOrEqualTo(4.5),
      reason: '$name error on surface',
    );
    expect(
      contrastRatio(cs.onError, cs.error),
      greaterThanOrEqualTo(4.5),
      reason: '$name onError on error',
    );

    // Pain-scale badge text (onSurface over 16% tinted background) >= 4.5:1
    for (final tint in [painColors.mild, painColors.moderate, painColors.strong]) {
      final badgeBg = Color.alphaBlend(tint.withValues(alpha: 0.16), cardBg);
      expect(
        contrastRatio(cs.onSurface, badgeBg),
        greaterThanOrEqualTo(4.5),
        reason: '$name onSurface on tinted pain badge',
      );
    }

    // Dark navy session / hero surface with white text >= 4.5:1
    expect(
      contrastRatio(Colors.white, SuvaTheme.navy),
      greaterThanOrEqualTo(4.5),
      reason: 'white text on SuvaTheme.navy',
    );
  }

  test('SuvaTheme.light() meets WCAG 2.1 contrast requirements', () {
    verifyThemeContrast('light', SuvaTheme.light());
  });

  test('SuvaTheme.dark() meets WCAG 2.1 contrast requirements', () {
    verifyThemeContrast('dark', SuvaTheme.dark());
  });
}

