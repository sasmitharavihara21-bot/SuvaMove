import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';
import 'package:suvamove/core/widgets/exercise_illustration.dart';

/// Guided-session exercise card with top progress segments, illustration,
/// step instructions, and an animated countdown ring.
class SuvaStepCard extends StatelessWidget {
  /// Creates a [SuvaStepCard].
  const SuvaStepCard({
    required this.exerciseName,
    required this.instructions,
    required this.illustrationKey,
    required this.remainingSeconds,
    required this.totalSeconds,
    required this.stepIndex,
    required this.stepCount,
    this.darkVariant = false,
    super.key,
  });

  /// Display name of the current exercise.
  final String exerciseName;

  /// Step-by-step instructions.
  final String instructions;

  /// Key for [ExerciseIllustration].
  final String illustrationKey;

  /// Seconds remaining in the current exercise.
  final int remainingSeconds;

  /// Total duration of the current exercise in seconds.
  final int totalSeconds;

  /// Zero-based index of the current step.
  final int stepIndex;

  /// Total number of steps in the session.
  final int stepCount;

  /// Whether to use the navy dark full-screen session styling.
  final bool darkVariant;

  String _formatClock(int seconds) {
    final safe = seconds.clamp(0, 35999);
    final mins = (safe ~/ 60).toString().padLeft(2, '0');
    final secs = (safe % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = SuvaTokens.of(context);
    final cardBg = darkVariant ? SuvaTheme.navy : theme.cardTheme.color;
    final fg = darkVariant ? Colors.white : theme.colorScheme.onSurface;
    final mutedFg = darkVariant
        ? Colors.white70
        : theme.colorScheme.onSurfaceVariant;
    final trackColor = darkVariant
        ? Colors.white24
        : theme.colorScheme.surfaceContainerHighest;

    final progress = totalSeconds > 0
        ? (remainingSeconds / totalSeconds).clamp(0.0, 1.0)
        : 0.0;

    return Card(
      color: cardBg,
      child: Padding(
        padding: EdgeInsets.all(tokens.spaceLg + tokens.spaceXs),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (stepCount > 0)
              Semantics(
                container: true,
                label: 'Step ${stepIndex + 1} of $stepCount',
                child: Row(
                  children: List.generate(stepCount, (index) {
                    final color = index < stepIndex
                        ? SuvaTheme.coral
                        : index == stepIndex
                            ? (darkVariant ? Colors.white : SuvaTheme.navy)
                            : trackColor;
                    return Expanded(
                      child: Container(
                        height: 6,
                        margin: EdgeInsets.only(
                          right: index == stepCount - 1 ? 0 : 6,
                        ),
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(tokens.radiusPill),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            const SizedBox(height: 18),
            Center(
              child: ExerciseIllustration(
                illustrationKey: illustrationKey,
                exerciseName: exerciseName,
                size: 112,
              ),
            ),
            SizedBox(height: tokens.spaceLg),
            Center(
              child: SizedBox(
                width: 112,
                height: 112,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: progress),
                  duration: SuvaTokens.motion(context, tokens.durationSlow),
                  builder: (context, animatedProgress, _) {
                    return CustomPaint(
                      painter: _CountdownRingPainter(
                        progress: animatedProgress,
                        trackColor: trackColor,
                        activeColor: SuvaTheme.coral,
                      ),
                      child: Center(
                        child: Text(
                          _formatClock(remainingSeconds),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: fg,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              exerciseName,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                color: fg,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              instructions,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: mutedFg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CountdownRingPainter extends CustomPainter {
  const _CountdownRingPainter({
    required this.progress,
    required this.trackColor,
    required this.activeColor,
  });

  final double progress;
  final Color trackColor;
  final Color activeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - 10) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8;

    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);
    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CountdownRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.activeColor != activeColor;
  }
}
