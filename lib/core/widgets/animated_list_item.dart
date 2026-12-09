import 'package:flutter/material.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';

/// Smooth, reduced-motion-aware entrance transition for list rows.
///
/// Uses [TweenAnimationBuilder] keyed by [key] so newly inserted rows fade and
/// gently rise into place without keeping persistent tickers running.
class AnimatedListItem extends StatelessWidget {
  /// Creates an [AnimatedListItem].
  const AnimatedListItem({
    required this.child,
    super.key,
  });

  /// Row content to animate on insertion.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = SuvaTokens.of(context);
    final duration = SuvaTokens.motion(context, tokens.durationBase);
    if (duration == Duration.zero) return child;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: duration,
      curve: tokens.curveStandard,
      builder: (context, value, childWidget) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, (1.0 - value) * 8),
            child: childWidget,
          ),
        );
      },
      child: child,
    );
  }
}
