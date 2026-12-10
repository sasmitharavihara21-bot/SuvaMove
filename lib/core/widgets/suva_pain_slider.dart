import 'package:flutter/material.dart';
import 'package:suvamove/core/services/haptics.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';

/// Accessible 0–10 pain intensity slider with gradient track, step buttons,
/// haptic feedback, and numeric + text label readout.
class SuvaPainSlider extends StatelessWidget {
  /// Creates a [SuvaPainSlider].
  const SuvaPainSlider({
    required this.value,
    required this.onChanged,
    this.enabled = true,
    super.key,
  });

  /// Current pain level (clamped to 0..10).
  final int value;

  /// Callback invoked when the integer pain level changes.
  final ValueChanged<int> onChanged;

  /// Whether the slider and step buttons are interactive.
  final bool enabled;

  void _updateValue(int next) {
    final clamped = next.clamp(0, 10);
    if (clamped != value) {
      AppHaptics.selection();
      onChanged(clamped);
    }
  }

  IconData _iconFor(int level) {
    if (level <= 3) return Icons.sentiment_satisfied_alt_outlined;
    if (level <= 6) return Icons.sentiment_neutral_outlined;
    return Icons.sentiment_dissatisfied_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final painColors =
        theme.extension<PainScaleColors>() ?? PainScaleColors.light;
    final clamped = value.clamp(0, 10);
    final activeColor = painColors.colorFor(clamped);
    final label = painColors.labelFor(clamped);

    return Semantics(
      slider: true,
      enabled: enabled,
      label: 'Pain level',
      value: '$clamped of 10, $label',
      increasedValue: clamped < 10 ? '${clamped + 1} of 10' : null,
      decreasedValue: clamped > 0 ? '${clamped - 1} of 10' : null,
      onIncrease: enabled && clamped < 10 ? () => _updateValue(clamped + 1) : null,
      onDecrease: enabled && clamped > 0 ? () => _updateValue(clamped - 1) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(_iconFor(clamped), color: activeColor, size: 22),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '$clamped / 10 · $label',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface,
                  ).tabular,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Semantics(
                label: 'Decrease pain level',
                button: true,
                child: IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed:
                      enabled && clamped > 0 ? () => _updateValue(clamped - 1) : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 10,
                    trackShape: _GradientTrackShape(painColors: painColors),
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 16,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 24,
                    ),
                    thumbColor: activeColor,
                  ),
                  child: Slider(
                    value: clamped.toDouble(),
                    min: 0,
                    max: 10,
                    divisions: 10,
                    onChanged: enabled
                        ? (v) => _updateValue(v.round())
                        : null,
                  ),
                ),
              ),
              Semantics(
                label: 'Increase pain level',
                button: true,
                child: IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed:
                      enabled && clamped < 10 ? () => _updateValue(clamped + 1) : null,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text('0 None', style: theme.textTheme.labelSmall?.tabular),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '10 Worst',
                    textAlign: TextAlign.end,
                    style: theme.textTheme.labelSmall?.tabular,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GradientTrackShape extends RoundedRectSliderTrackShape {
  const _GradientTrackShape({required this.painColors});

  final PainScaleColors painColors;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 0,
  }) {
    final trackRect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );

    final rrect = RRect.fromRectAndRadius(
      trackRect,
      Radius.circular(trackRect.height / 2),
    );
    final paint = Paint()
      ..shader = LinearGradient(
        colors: [
          painColors.mild,
          painColors.moderate,
          painColors.strong,
        ],
      ).createShader(trackRect);

    context.canvas.drawRRect(rrect, paint);
  }
}
