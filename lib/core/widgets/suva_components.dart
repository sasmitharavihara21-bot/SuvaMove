import 'package:flutter/material.dart';

/// Rounded 24px card container matching SuvaMove's surface styling.
class SuvaCard extends StatelessWidget {
  /// Creates a [SuvaCard].
  const SuvaCard({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color,
    super.key,
  });

  /// Card content.
  final Widget child;

  /// Inner padding.
  final EdgeInsetsGeometry padding;

  /// Optional background color override.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: color,
      child: Padding(
        padding: padding,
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
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: items.map((item) {
        final isSelected = selected.contains(item);
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: FilterChip(
            showCheckmark: multiSelect,
            selected: isSelected,
            label: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(labelBuilder(item)),
            ),
            onSelected: (_) => onToggle(item),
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
    return FilledButton(
      onPressed:
          widget.isLoading || widget.onPressed == null ? null : _handleTap,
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
                    const SizedBox(width: 8),
                    Flexible(child: Text(widget.label)),
                  ],
                )
              : Text(widget.label),
    );
  }
}

/// Secondary outlined button with 52dp minimum height and loading state.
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
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 52),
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
                    const SizedBox(width: 8),
                    Flexible(child: Text(label)),
                  ],
                )
              : Text(label),
    );
  }
}
