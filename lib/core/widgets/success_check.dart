import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:suvamove/core/services/haptics.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';

/// Compact animated check-circle micro-animation shown on successful saves.
///
/// Renders statically at completion when reduced motion is enabled.
class SuccessCheck extends StatefulWidget {
  /// Creates a [SuccessCheck].
  const SuccessCheck({
    this.size = 24,
    this.color,
    this.backgroundColor,
    super.key,
  });

  /// Diameter of the check badge.
  final double size;

  /// Stroke colour of the check mark.
  final Color? color;

  /// Background fill colour of the circle.
  final Color? backgroundColor;

  @override
  State<SuccessCheck> createState() => _SuccessCheckState();
}

class _SuccessCheckState extends State<SuccessCheck>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: SuvaTokens.standard.durationSlow,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1.0;
    } else if (_controller.value == 0.0 && !_controller.isAnimating) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = widget.backgroundColor ?? scheme.tertiary;
    final fg = widget.color ?? scheme.onTertiary;

    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = Curves.easeOutBack.transform(_controller.value.clamp(0, 1));
          return Transform.scale(
            scale: 0.7 + 0.3 * t,
            child: SizedBox(
              width: widget.size,
              height: widget.size,
              child: CustomPaint(
                painter: _SuccessCheckPainter(
                  progress: _controller.value,
                  background: bg,
                  foreground: fg,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SuccessCheckPainter extends CustomPainter {
  const _SuccessCheckPainter({
    required this.progress,
    required this.background,
    required this.foreground,
  });

  final double progress;
  final Color background;
  final Color foreground;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;

    canvas.drawCircle(center, radius, Paint()..color = background);

    final strokeProgress = ((progress - 0.15) / 0.85).clamp(0.0, 1.0);
    if (strokeProgress <= 0) return;

    final p1 = Offset(size.width * 0.27, size.height * 0.52);
    final p2 = Offset(size.width * 0.44, size.height * 0.68);
    final p3 = Offset(size.width * 0.74, size.height * 0.34);

    final path = Path()..moveTo(p1.dx, p1.dy);
    if (strokeProgress <= 0.45) {
      final seg = strokeProgress / 0.45;
      path.lineTo(
        p1.dx + (p2.dx - p1.dx) * seg,
        p1.dy + (p2.dy - p1.dy) * seg,
      );
    } else {
      final seg = (strokeProgress - 0.45) / 0.55;
      path
        ..lineTo(p2.dx, p2.dy)
        ..lineTo(
          p2.dx + (p3.dx - p2.dx) * seg,
          p2.dy + (p3.dy - p2.dy) * seg,
        );
    }

    final checkPaint = Paint()
      ..color = foreground
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2.0, size.width * 0.11)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, checkPaint);
  }

  @override
  bool shouldRepaint(covariant _SuccessCheckPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.background != background ||
        oldDelegate.foreground != foreground;
  }
}

/// Shows a floating confirmation snackbar with a [SuccessCheck] micro-animation
/// and plays a [AppHaptics.success] cue.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason>?
    showSuvaSuccessSnackBar(
  BuildContext context,
  String message,
) {
  AppHaptics.success();
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return null;
  final tokens = SuvaTokens.of(context);
  messenger.hideCurrentSnackBar();
  return messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 3),
      content: Semantics(
        liveRegion: true,
        child: Row(
          children: [
            const SuccessCheck(size: 22),
            SizedBox(width: tokens.spaceMd),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    ),
  );
}

/// Shows a floating error snackbar and plays a [AppHaptics.warning] cue.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason>?
    showSuvaErrorSnackBar(
  BuildContext context,
  String message,
) {
  AppHaptics.warning();
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return null;
  final theme = Theme.of(context);
  final tokens = SuvaTokens.of(context);
  messenger.hideCurrentSnackBar();
  return messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 4),
      backgroundColor: theme.colorScheme.errorContainer,
      content: Semantics(
        liveRegion: true,
        child: Row(
          children: [
            Icon(
              Icons.error_outline,
              size: tokens.iconSm + 4,
              color: theme.colorScheme.onErrorContainer,
            ),
            SizedBox(width: tokens.spaceMd),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: theme.colorScheme.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
