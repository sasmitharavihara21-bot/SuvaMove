import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suvamove/providers/break_planner_providers.dart';

/// SharedPreferences key for the daily check-in switch.
const String kDailyCheckInEnabledKey = 'suvamove_daily_checkin_enabled';

/// SharedPreferences key for the daily check-in hour (0–23, default 20).
const String kDailyCheckInHourKey = 'suvamove_daily_checkin_hour';

/// SharedPreferences key for the daily check-in minute (0–59, default 0).
const String kDailyCheckInMinuteKey = 'suvamove_daily_checkin_minute';

/// Device-local settings for the daily body check-in reminder (not synced).
class DailyCheckInSettings {
  /// Creates a [DailyCheckInSettings].
  const DailyCheckInSettings({
    this.enabled = false,
    this.hour = 20,
    this.minute = 0,
  });

  /// Whether the daily check-in reminder is turned on for this device.
  final bool enabled;

  /// Local hour (0–23), defaulting to 20 (8:00 PM).
  final int hour;

  /// Local minute (0–59), defaulting to 0.
  final int minute;

  /// Returns [hour]:[minute] as a [TimeOfDay].
  TimeOfDay get timeOfDay => TimeOfDay(hour: hour, minute: minute);

  /// Returns a copy with updated fields.
  DailyCheckInSettings copyWith({
    bool? enabled,
    int? hour,
    int? minute,
  }) {
    return DailyCheckInSettings(
      enabled: enabled ?? this.enabled,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
    );
  }
}

/// Manages device-level daily check-in reminder settings in `shared_preferences`
/// and keeps the OS notification schedule synchronized.
class DailyCheckInNotifier extends Notifier<DailyCheckInSettings> {
  bool _loaded = false;

  @override
  DailyCheckInSettings build() {
    if (!_loaded) {
      _loaded = true;
      _load();
    }
    return const DailyCheckInSettings();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted) return;
      final enabled = prefs.getBool(kDailyCheckInEnabledKey) ?? false;
      final hour = (prefs.getInt(kDailyCheckInHourKey) ?? 20).clamp(0, 23);
      final minute = (prefs.getInt(kDailyCheckInMinuteKey) ?? 0).clamp(0, 59);
      state = DailyCheckInSettings(
        enabled: enabled,
        hour: hour,
        minute: minute,
      );
      if (enabled) {
        await ref.read(breakReminderServiceProvider).rescheduleDailyCheckIn(
              enabled: true,
              hour: hour,
              minute: minute,
            );
      }
    } catch (_) {
      // Keep default off when preferences are unavailable.
    }
  }

  /// Toggles the daily check-in reminder and schedules/cancels the notification.
  Future<void> setEnabled(bool enabled) async {
    final next = state.copyWith(enabled: enabled);
    state = next;
    await _persist(next);
    await ref.read(breakReminderServiceProvider).rescheduleDailyCheckIn(
          enabled: next.enabled,
          hour: next.hour,
          minute: next.minute,
        );
  }

  /// Updates the daily check-in time and reschedules if enabled.
  Future<void> setTime(TimeOfDay time) async {
    final next = state.copyWith(hour: time.hour, minute: time.minute);
    state = next;
    await _persist(next);
    if (next.enabled) {
      await ref.read(breakReminderServiceProvider).rescheduleDailyCheckIn(
            enabled: true,
            hour: next.hour,
            minute: next.minute,
          );
    }
  }

  /// Re-schedules the daily check-in notification using the current settings
  /// (used on app start, resume, and timezone change).
  Future<void> syncSchedule() async {
    await ref.read(breakReminderServiceProvider).rescheduleDailyCheckIn(
          enabled: state.enabled,
          hour: state.hour,
          minute: state.minute,
        );
  }

  Future<void> _persist(DailyCheckInSettings settings) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kDailyCheckInEnabledKey, settings.enabled);
      await prefs.setInt(kDailyCheckInHourKey, settings.hour);
      await prefs.setInt(kDailyCheckInMinuteKey, settings.minute);
    } catch (_) {
      // Ignore persistence failures; in-memory state still applies.
    }
  }
}

/// Provides [DailyCheckInNotifier].
final dailyCheckInProvider =
    NotifierProvider<DailyCheckInNotifier, DailyCheckInSettings>(
  DailyCheckInNotifier.new,
);

/// Highlight flag set when the user opens the app from a daily check-in
/// notification, drawing focus to the Body Map's Today card.
class HighlightTodayCardNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  /// Marks the Today card as highlighted.
  void highlight() => state = true;

  /// Clears the highlight once acknowledged.
  void clear() => state = false;
}

/// Provides [HighlightTodayCardNotifier].
final highlightTodayCardProvider =
    NotifierProvider<HighlightTodayCardNotifier, bool>(
  HighlightTodayCardNotifier.new,
);
