import 'package:flutter/material.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/services/haptics.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';
import 'package:suvamove/core/widgets/empty_state_illustration.dart';

/// Shimmer-free pulsing loading placeholder that stops animating completely when
/// reduced motion is enabled.
class SkeletonLoader extends StatefulWidget {
  /// Creates a [SkeletonLoader].
  const SkeletonLoader({
    this.width = double.infinity,
    this.height = 72,
    this.borderRadius,
    super.key,
  });

  /// Placeholder width.
  final double width;

  /// Placeholder height.
  final double height;

  /// Optional corner radius override (defaults to `SuvaTokens.radiusLg`).
  final double? borderRadius;

  @override
  State<SkeletonLoader> createState() => _SkeletonLoaderState();
}

class _SkeletonLoaderState extends State<SkeletonLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (reducedMotion) {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      _controller.value = 0.5;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final tokens = SuvaTokens.of(context);
    final baseColor = Theme.of(context).colorScheme.surfaceContainerHighest;
    final radius = widget.borderRadius ?? tokens.radiusLg;

    return Semantics(
      label: 'Loading content',
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final alpha =
              reducedMotion ? 0.55 : (0.35 + 0.35 * _controller.value);
          return Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              color: baseColor.withValues(alpha: alpha),
              borderRadius: BorderRadius.circular(radius),
            ),
          );
        },
      ),
    );
  }
}

/// Friendly empty-state card with an optional painted [illustration], fallback
/// [icon], title, message, and one clear primary action.
class EmptyState extends StatelessWidget {
  /// Creates an [EmptyState].
  const EmptyState({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.illustration,
    super.key,
  });

  /// Fallback icon when [illustration] is not provided.
  final IconData icon;

  /// Optional vector illustration variant.
  final EmptyIllustrationKind? illustration;

  /// Short headline.
  final String title;

  /// Helpful explanation.
  final String message;

  /// Label for the primary action button.
  final String actionLabel;

  /// Callback invoked when the action button is pressed.
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = SuvaTokens.of(context);

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(tokens.spaceXl),
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(tokens.spaceXl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (illustration != null)
                  EmptyStateIllustration(kind: illustration!)
                else
                  Icon(
                    icon,
                    size: tokens.iconXl,
                    color: theme.colorScheme.primary,
                  ),
                SizedBox(height: tokens.spaceLg),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
                SizedBox(height: tokens.spaceSm),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                SizedBox(height: tokens.spaceLg + tokens.spaceXs),
                FilledButton(
                  onPressed: onAction,
                  child: Text(actionLabel),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Friendly error view displaying an [AppFailure] message and a Retry action.
class ErrorView extends StatelessWidget {
  /// Creates an [ErrorView].
  const ErrorView({
    required this.failure,
    required this.onRetry,
    super.key,
  });

  /// Typed failure to display.
  final AppFailure failure;

  /// Callback invoked when the user taps Retry.
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = SuvaTokens.of(context);

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(tokens.spaceXl),
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(tokens.spaceXl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline,
                  size: tokens.iconXl,
                  color: theme.colorScheme.error,
                ),
                SizedBox(height: tokens.spaceLg),
                Text(
                  'Something went wrong',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
                SizedBox(height: tokens.spaceSm),
                Text(
                  failure.message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                SizedBox(height: tokens.spaceLg + tokens.spaceXs),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows a floating 6-second undo snackbar with an Undo action.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showUndoSnackBar(
  BuildContext context, {
  required String message,
  required VoidCallback onUndo,
}) {
  AppHaptics.selection();
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  return messenger.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 6),
      behavior: SnackBarBehavior.floating,
      content: Semantics(
        liveRegion: true,
        child: Text(message),
      ),
      action: SnackBarAction(
        label: 'Undo',
        onPressed: onUndo,
      ),
    ),
  );
}
