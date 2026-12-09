import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suvamove/core/services/haptics.dart';

/// SharedPreferences key for the "Haptic feedback" switch.
const String kHapticsEnabledStorageKey = 'suvamove_haptics_enabled';

/// Holds the "Haptic feedback" preference and mirrors it onto
/// [AppHaptics.enabled]. Defaults to enabled.
class HapticsEnabledNotifier extends Notifier<bool> {
  bool _loaded = false;

  @override
  bool build() {
    if (!_loaded) {
      _loaded = true;
      _load();
    }
    return AppHaptics.enabled;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted) return;
      final stored = prefs.getBool(kHapticsEnabledStorageKey);
      if (stored != null) {
        AppHaptics.enabled = stored;
        state = stored;
      }
    } catch (_) {
      // Keep the default when preferences are unavailable.
    }
  }

  /// Saves and applies the preference immediately.
  Future<void> setEnabled(bool enabled) async {
    AppHaptics.enabled = enabled;
    state = enabled;
    if (enabled) {
      await AppHaptics.selection();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kHapticsEnabledStorageKey, enabled);
    } catch (_) {
      // Ignore persistence failures; the in-memory value still applies.
    }
  }
}

/// Provides [HapticsEnabledNotifier].
final hapticsEnabledProvider =
    NotifierProvider<HapticsEnabledNotifier, bool>(HapticsEnabledNotifier.new);
