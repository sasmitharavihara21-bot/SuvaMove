import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:suvamove/core/theme/suva_theme.dart';

/// Displays an exercise SVG illustration from `assets/exercises/<key>.svg`,
/// falling back to a labelled sand-coloured placeholder when unavailable.
class ExerciseIllustration extends StatelessWidget {
  /// Creates an [ExerciseIllustration].
  const ExerciseIllustration({
    required this.illustrationKey,
    this.exerciseName,
    this.size = 120,
    super.key,
  });

  /// Asset key matching `assets/exercises/<illustrationKey>.svg`.
  final String illustrationKey;

  /// Optional human-readable name shown in the fallback placeholder.
  final String? exerciseName;

  /// Width and height of the illustration box.
  final double size;

  String get _displayLabel {
    final name = exerciseName?.trim();
    if (name != null && name.isNotEmpty) {
      return name;
    }
    return illustrationKey.replaceAll('_', ' ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = isDark ? theme.colorScheme.surfaceContainerHighest : SuvaTheme.sand;
    final fgColor = theme.colorScheme.onSurface;
    final assetPath = 'assets/exercises/$illustrationKey.svg';

    return Semantics(
      label: 'Exercise illustration for $_displayLabel',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: SvgPicture.asset(
            assetPath,
            width: size,
            height: size,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) {
              return Container(
                width: size,
                height: size,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.self_improvement,
                      size: size * 0.36,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 6),
                    Flexible(
                      child: Text(
                        _displayLabel,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: fgColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
