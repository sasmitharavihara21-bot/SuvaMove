import 'package:flutter/services.dart';

/// The four haptic intensities used across SuvaMove.
///
/// One consistent mapping (see [AppHaptics]):
/// - [selection]: slider ticks, chip and switch changes.
/// - [success]: save success, session step changes.
/// - [warning]: errors and failed validation.
/// - [heavy]: session completion.
enum HapticKind {
  /// Light selection tick.
  selection,

  /// Gentle confirmation.
  success,

  /// Firmer attention cue.
  warning,

  /// Strong completion cue.
  heavy,
}

/// Low-level vibration driver, replaceable in tests.
abstract interface class HapticDriver {
  /// Plays a selection tick.
  Future<void> selectionClick();

  /// Plays a light impact.
  Future<void> lightImpact();

  /// Plays a medium impact.
  Future<void> mediumImpact();

  /// Plays a heavy impact.
  Future<void> heavyImpact();
}

/// Production [HapticDriver] backed by [HapticFeedback].
class PlatformHapticDriver implements HapticDriver {
  /// Creates a [PlatformHapticDriver].
  const PlatformHapticDriver();

  @override
  Future<void> selectionClick() => HapticFeedback.selectionClick();

  @override
  Future<void> lightImpact() => HapticFeedback.lightImpact();

  @override
  Future<void> mediumImpact() => HapticFeedback.mediumImpact();

  @override
  Future<void> heavyImpact() => HapticFeedback.heavyImpact();
}

/// Single entry point for haptic feedback with a user-controlled on/off switch.
///
/// It is static so that leaf widgets (for example the pain slider) can use it
/// without a `ProviderScope`; [enabled] is kept in sync with the saved
/// preference by `hapticsEnabledProvider`.
abstract final class AppHaptics {
  /// Whether haptics are currently allowed (Profile > Appearance switch).
  static bool enabled = true;

  /// Driver actually used; swap with a fake in tests.
  static HapticDriver driver = const PlatformHapticDriver();

  /// Plays [kind] when [enabled].
  static Future<void> play(HapticKind kind) async {
    if (!enabled) return;
    try {
      switch (kind) {
        case HapticKind.selection:
          await driver.selectionClick();
        case HapticKind.success:
          await driver.lightImpact();
        case HapticKind.warning:
          await driver.mediumImpact();
        case HapticKind.heavy:
          await driver.heavyImpact();
      }
    } catch (_) {
      // Haptics are best-effort and must never break a flow.
    }
  }

  /// Selection tick.
  static Future<void> selection() => play(HapticKind.selection);

  /// Success confirmation.
  static Future<void> success() => play(HapticKind.success);

  /// Warning / error cue.
  static Future<void> warning() => play(HapticKind.warning);

  /// Heavy completion cue.
  static Future<void> heavy() => play(HapticKind.heavy);
}
