import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Five painted vector illustrations for [EmptyState].
enum EmptyIllustrationKind {
  /// No pain check-ins logged yet.
  noPain,

  /// No custom routines or matching routines yet.
  noRoutines,

  /// No movement break schedules planned yet.
  noBreaks,

  /// Not enough check-ins or sessions for recovery insights yet.
  noInsights,

  /// Device is offline and waiting to reconnect.
  offline,
}

/// Small, theme-aware vector illustration for empty states.
class EmptyStateIllustration extends StatelessWidget {
  /// Creates an [EmptyStateIllustration].
  const EmptyStateIllustration({
    required this.kind,
    this.size = 96,
    super.key,
  });

  /// Which illustration variant to paint.
  final EmptyIllustrationKind kind;

  /// Width and height of the square illustration box.
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cardSurface = theme.cardTheme.color ?? scheme.surface;
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _EmptyIllustrationPainter(
            kind: kind,
            primary: scheme.primary,
            secondary: scheme.secondary,
            tertiary: scheme.tertiary,
            container: scheme.primaryContainer,
            mutedContainer: scheme.surfaceContainerHighest,
            cardSurface: cardSurface,
            outline: scheme.outline,
          ),
        ),
      ),
    );
  }
}

class _EmptyIllustrationPainter extends CustomPainter {
  const _EmptyIllustrationPainter({
    required this.kind,
    required this.primary,
    required this.secondary,
    required this.tertiary,
    required this.container,
    required this.mutedContainer,
    required this.cardSurface,
    required this.outline,
  });

  final EmptyIllustrationKind kind;
  final Color primary;
  final Color secondary;
  final Color tertiary;
  final Color container;
  final Color mutedContainer;
  final Color cardSurface;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w / 2, h / 2);

    // Soft tinted circular backdrop.
    canvas.drawCircle(
      center,
      w * 0.44,
      Paint()..color = container.withValues(alpha: 0.65),
    );

    final accent = Paint()
      ..color = primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final darkStroke = Paint()
      ..color = secondary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillPrimary = Paint()..color = primary;
    final fillTertiary = Paint()..color = tertiary;
    final fillMuted = Paint()..color = mutedContainer;

    switch (kind) {
      case EmptyIllustrationKind.noPain:
        // Friendly calm silhouette + gentle spark.
        canvas.drawCircle(Offset(w * 0.5, h * 0.30), w * 0.11, darkStroke);
        final torso = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(w * 0.5, h * 0.56),
            width: w * 0.24,
            height: h * 0.26,
          ),
          Radius.circular(w * 0.08),
        );
        canvas.drawRRect(torso, fillMuted);
        canvas.drawRRect(torso, darkStroke);
        // Gentle plus mark.
        canvas.drawLine(
          Offset(w * 0.72, h * 0.28),
          Offset(w * 0.80, h * 0.28),
          accent,
        );
        canvas.drawLine(
          Offset(w * 0.76, h * 0.24),
          Offset(w * 0.76, h * 0.32),
          accent,
        );

      case EmptyIllustrationKind.noRoutines:
        // Stacked cards representing a custom stretch sequence.
        final backCard = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.26, h * 0.24, w * 0.48, h * 0.36),
          Radius.circular(w * 0.07),
        );
        final frontCard = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.22, h * 0.34, w * 0.52, h * 0.38),
          Radius.circular(w * 0.07),
        );
        canvas.drawRRect(backCard, fillMuted);
        canvas.drawRRect(backCard, darkStroke);
        canvas.drawRRect(frontCard, Paint()..color = cardSurface);
        canvas.drawRRect(frontCard, accent);
        // Play triangle inside front card.
        final playPath = Path()
          ..moveTo(w * 0.44, h * 0.46)
          ..lineTo(w * 0.58, h * 0.53)
          ..lineTo(w * 0.44, h * 0.60)
          ..close();
        canvas.drawPath(playPath, fillPrimary);

      case EmptyIllustrationKind.noBreaks:
        // Peaceful clock face with bell ears.
        canvas.drawCircle(center, w * 0.26, Paint()..color = cardSurface);
        canvas.drawCircle(center, w * 0.26, darkStroke);
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: w * 0.26),
          -math.pi / 2,
          math.pi * 0.65,
          false,
          accent,
        );
        canvas.drawLine(center, Offset(w * 0.5, h * 0.34), darkStroke);
        canvas.drawLine(center, Offset(w * 0.61, h * 0.52), accent);
        canvas.drawCircle(center, w * 0.035, fillPrimary);

      case EmptyIllustrationKind.noInsights:
        // Rising recovery curve and soft bars.
        canvas.drawLine(
          Offset(w * 0.22, h * 0.70),
          Offset(w * 0.78, h * 0.70),
          darkStroke,
        );
        canvas.drawLine(
          Offset(w * 0.32, h * 0.70),
          Offset(w * 0.32, h * 0.55),
          Paint()
            ..color = outline.withValues(alpha: 0.45)
            ..strokeWidth = 6
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawLine(
          Offset(w * 0.48, h * 0.70),
          Offset(w * 0.48, h * 0.46),
          Paint()
            ..color = outline.withValues(alpha: 0.45)
            ..strokeWidth = 6
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawLine(
          Offset(w * 0.64, h * 0.70),
          Offset(w * 0.64, h * 0.38),
          Paint()
            ..color = tertiary.withValues(alpha: 0.75)
            ..strokeWidth = 6
            ..strokeCap = StrokeCap.round,
        );
        final line = Path()
          ..moveTo(w * 0.28, h * 0.52)
          ..quadraticBezierTo(w * 0.48, h * 0.52, w * 0.68, h * 0.32);
        canvas.drawPath(line, accent);
        canvas.drawCircle(Offset(w * 0.68, h * 0.32), w * 0.045, fillTertiary);

      case EmptyIllustrationKind.offline:
        // Friendly cloud with diagonal pause slash.
        final cloud = Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(w * 0.24, h * 0.44, w * 0.52, h * 0.22),
              Radius.circular(w * 0.11),
            ),
          )
          ..addOval(
            Rect.fromCircle(center: Offset(w * 0.43, h * 0.42), radius: w * 0.14),
          )
          ..addOval(
            Rect.fromCircle(center: Offset(w * 0.59, h * 0.45), radius: w * 0.10),
          );
        canvas.drawPath(cloud, Paint()..color = cardSurface);
        canvas.drawPath(cloud, darkStroke);
        canvas.drawLine(
          Offset(w * 0.28, h * 0.72),
          Offset(w * 0.72, h * 0.28),
          accent,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _EmptyIllustrationPainter oldDelegate) {
    return oldDelegate.kind != kind ||
        oldDelegate.primary != primary ||
        oldDelegate.secondary != secondary ||
        oldDelegate.tertiary != tertiary ||
        oldDelegate.container != container ||
        oldDelegate.mutedContainer != mutedContainer ||
        oldDelegate.cardSurface != cardSurface ||
        oldDelegate.outline != outline;
  }
}
