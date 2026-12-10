import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suvamove/core/services/tts_service.dart';

/// SharedPreferences key for the "Voice guidance" switch (default `false`).
const String kVoiceGuidanceEnabledStorageKey = 'suvamove_voice_guidance_enabled';

/// SharedPreferences key for the "Countdown voice" switch (default `true`
/// when voice guidance is active).
const String kVoiceCountdownEnabledStorageKey =
    'suvamove_voice_countdown_enabled';

/// Holds the "Voice guidance" preference (default `false`).
class VoiceGuidanceEnabledNotifier extends Notifier<bool> {
  bool _loaded = false;

  @override
  bool build() {
    if (!_loaded) {
      _loaded = true;
      _load();
    }
    return false;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted) return;
      final stored = prefs.getBool(kVoiceGuidanceEnabledStorageKey);
      if (stored != null) {
        state = stored;
      }
    } catch (_) {
      // Keep default off when preferences are unavailable.
    }
  }

  /// Saves and applies the preference immediately.
  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kVoiceGuidanceEnabledStorageKey, enabled);
    } catch (_) {
      // Ignore persistence failures; in-memory value still applies.
    }
  }
}

/// Provides [VoiceGuidanceEnabledNotifier].
final voiceGuidanceEnabledProvider =
    NotifierProvider<VoiceGuidanceEnabledNotifier, bool>(
  VoiceGuidanceEnabledNotifier.new,
);

/// Holds the optional "3-2-1 countdown" voice cue preference (default `true`).
class VoiceCountdownEnabledNotifier extends Notifier<bool> {
  bool _loaded = false;

  @override
  bool build() {
    if (!_loaded) {
      _loaded = true;
      _load();
    }
    return true;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted) return;
      final stored = prefs.getBool(kVoiceCountdownEnabledStorageKey);
      if (stored != null) {
        state = stored;
      }
    } catch (_) {
      // Keep default when preferences are unavailable.
    }
  }

  /// Saves and applies the countdown voice preference immediately.
  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kVoiceCountdownEnabledStorageKey, enabled);
    } catch (_) {
      // Ignore persistence failures.
    }
  }
}

/// Provides [VoiceCountdownEnabledNotifier].
final voiceCountdownEnabledProvider =
    NotifierProvider<VoiceCountdownEnabledNotifier, bool>(
  VoiceCountdownEnabledNotifier.new,
);

/// Provides the app's [TtsService] instance.
final ttsServiceProvider = Provider<TtsService>((ref) {
  final service = FlutterTtsService();
  ref.onDispose(() {
    service.dispose();
  });
  return service;
});
