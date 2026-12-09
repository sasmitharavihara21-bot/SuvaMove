import 'package:flutter/material.dart';
import 'package:suvamove/core/services/haptics.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';

/// Rounded card container matching SuvaMove's surface styling.
class SuvaCard extends StatelessWidget {
  /// Creates a [SuvaCard].
  const SuvaCard({
    required this.child,
    this.padding,
    this.color,
    super.key,
  });

  /// Card content.
  final Widget child;

  /// Inner padding (defaults to `SuvaTokens.spaceLg + SuvaTokens.spaceXs`).
  final EdgeInsetsGeometry? padding;

  /// Optional background color override.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tokens = SuvaTokens.of(context);
    return Card(
      color: color,
      child: Padding(
        padding: padding ?? EdgeInsets.all(tokens.spaceLg + tokens.spaceXs),
        child: child,
      ),
    );
  }
}

/// Single- or multi-select pill chip group with >= 44dp chip height.
class SuvaChipGroup<T> extends StatelessWidget {
  /// Creates a [SuvaChipGroup].
  const SuvaChipGroup({
    required this.items,
    required this.selected,
    required this.labelBuilder,
    required this.onToggle,
    this.multiSelect = false,
    super.key,
  });

  /// Available items to render as pill chips.
  final List<T> items;

  /// Currently selected items.
  final Set<T> selected;

  /// Formats an item into its visible chip label.
  final String Function(T item) labelBuilder;

  /// Called when an item is tapped.
  final ValueChanged<T> onToggle;

  /// Whether multiple chips can be selected at once.
  final bool multiSelect;

  @override
  Widget build(BuildContext context) {
    final tokens = SuvaTokens.of(context);
    return Wrap(
      spacing: tokens.spaceSm,
      runSpacing: tokens.spaceSm,
      children: items.map((item) {
        final isSelected = selected.contains(item);
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: FilterChip(
            showCheckmark: multiSelect,
            selected: isSelected,
            label: Padding(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceXs),
              child: Text(labelBuilder(item)),
            ),
            onSelected: (_) {
              AppHaptics.selection();
              onToggle(item);
            },
          ),
        );
      }).toList(),
    );
  }
}

/// Form field wrapper with a visible label above and inline error text.
class SuvaTextField extends StatelessWidget {
  /// Creates a [SuvaTextField].
  const SuvaTextField({
    required this.label,
    this.controller,
    this.focusNode,
    this.hintText,
    this.errorText,
    this.obscureText = false,
    this.enabled = true,
    this.maxLines = 1,
    this.keyboardType,
    this.textInputAction,
    this.suffixIcon,
    this.onChanged,
    super.key,
  });

  /// Visible field label rendered above the input.
  final String label;

  /// Text controller.
  final TextEditingController? controller;

  /// Focus node.
  final FocusNode? focusNode;

  /// Optional hint text.
  final String? hintText;

  /// Inline validation error message.
  final String? errorText;

  /// Whether to obscure text (for passwords).
  final bool obscureText;

  /// Whether the input is editable.
  final bool enabled;

  /// Maximum lines.
  final int maxLines;

  /// Keyboard type.
  final TextInputType? keyboardType;

  /// Keyboard action button.
  final TextInputAction? textInputAction;

  /// Optional trailing icon button.
  final Widget? suffixIcon;

  /// Called on text change.
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          focusNode: focusNode,
          enabled: enabled,
          obscureText: obscureText,
          maxLines: maxLines,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          onChanged: onChanged,
          decoration: InputDecoration(
            hintText: hintText,
            errorText: errorText,
            suffixIcon: suffixIcon,
          ),
        ),
      ],
    );
  }
}

/// Primary coral filled button with 52dp minimum height, loading state,
/// and same-frame rapid double-tap guard.
class PrimaryButton extends StatefulWidget {
  /// Creates a [PrimaryButton].
  const PrimaryButton({
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
    super.key,
  });

  /// Button label.
  final String label;

  /// Tap callback (disabled when `null` or [isLoading] is `true`).
  final VoidCallback? onPressed;

  /// Whether to show a loading spinner and disable taps.
  final bool isLoading;

  /// Optional leading icon.
  final IconData? icon;

  @override
  State<PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<PrimaryButton> {
  bool _tapLocked = false;

  @override
  void didUpdateWidget(covariant PrimaryButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.label != widget.label ||
        oldWidget.isLoading != widget.isLoading) {
      _tapLocked = false;
    }
  }

  void _handleTap() {
    if (_tapLocked || widget.isLoading || widget.onPressed == null) return;
    _tapLocked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _tapLocked = false;
    });
    widget.onPressed!();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = SuvaTokens.of(context);
    final isEnabled = !widget.isLoading && widget.onPressed != null;
    return _PressScale(
      enabled: isEnabled,
      child: FilledButton(
        onPressed: isEnabled ? _handleTap : null,
        child: widget.isLoading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            : widget.icon != null
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(widget.icon, size: 20),
                      SizedBox(width: tokens.spaceSm),
                      Flexible(child: Text(widget.label)),
                    ],
                  )
                : Text(widget.label),
      ),
    );
  }
}

/// Secondary outlined button with 52dp minimum height, loading state,
/// and subtle press feedback.
class SecondaryButton extends StatelessWidget {
  /// Creates a [SecondaryButton].
  const SecondaryButton({
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
    super.key,
  });

  /// Button label.
  final String label;

  /// Tap callback (disabled when `null` or [isLoading] is `true`).
  final VoidCallback? onPressed;

  /// Whether to show a loading spinner and disable taps.
  final bool isLoading;

  /// Optional leading icon.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tokens = SuvaTokens.of(context);
    final isEnabled = !isLoading && onPressed != null;
    return _PressScale(
      enabled: isEnabled,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: Size(tokens.minTouchTarget, 52),
        ),
        onPressed: isLoading ? null : onPressed,
        child: isLoading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            : icon != null
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 20),
                      SizedBox(width: tokens.spaceSm),
                      Flexible(child: Text(label)),
                    ],
                  )
                : Text(label),
      ),
    );
  }
}

class _PressScale extends StatefulWidget {
  const _PressScale({required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!widget.enabled && value) return;
    if (_pressed != value) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = SuvaTokens.of(context);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final targetScale =
        (!reducedMotion && widget.enabled && _pressed) ? 0.97 : 1.0;

    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: targetScale,
        duration: SuvaTokens.motion(context, tokens.durationFast),
        curve: tokens.curveStandard,
        child: widget.child,
      ),
    );
  }
}
