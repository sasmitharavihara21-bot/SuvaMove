import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/providers/auth_provider.dart';

/// SharedPreferences key storing the last chosen theme preference
/// (`'system'`, `'light'`, or `'dark'`) so startup applies it immediately.
const String kDarkModePrefStorageKey = 'suvamove_dark_mode_pref';

/// Converts a stored preference string into a Flutter [ThemeMode].
ThemeMode parseThemeModePref(String? raw) {
  return switch (raw) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
}

/// Converts a Flutter [ThemeMode] into its stored preference string.
String themeModeToPrefString(ThemeMode mode) {
  return switch (mode) {
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
    ThemeMode.system => 'system',
  };
}

/// Notifier managing the active [ThemeMode], backed by `shared_preferences`
/// for instant startup application and synchronized with [userProfileProvider].
class ThemeModeNotifier extends Notifier<ThemeMode> {
  bool _loadedFromPrefs = false;

  @override
  ThemeMode build() {
    ref.listen<AsyncValue<UserProfile?>>(userProfileProvider, (_, next) {
      final pref = next.asData?.value?.darkModePref;
      if (pref != null && pref.isNotEmpty) {
        final mode = parseThemeModePref(pref);
        if (state != mode) {
          state = mode;
        }
        _persistToPrefs(pref);
      }
    });

    if (!_loadedFromPrefs) {
      _loadedFromPrefs = true;
      _loadFromPrefs();
    }

    final currentProfilePref =
        ref.read(userProfileProvider).asData?.value?.darkModePref;
    if (currentProfilePref != null && currentProfilePref.isNotEmpty) {
      return parseThemeModePref(currentProfilePref);
    }
    return ThemeMode.system;
  }

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(kDarkModePrefStorageKey);
      if (stored != null && stored.isNotEmpty) {
        final profilePref =
            ref.read(userProfileProvider).asData?.value?.darkModePref;
        if (profilePref == null) {
          state = parseThemeModePref(stored);
        }
      }
    } catch (_) {
      // Ignore SharedPreferences errors and fall back to system theme.
    }
  }

  Future<void> _persistToPrefs(String pref) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kDarkModePrefStorageKey, pref);
    } catch (_) {
      // Ignore persistence failures.
    }
  }

  /// Updates the current [ThemeMode] and persists it to `shared_preferences`.
  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    await _persistToPrefs(themeModeToPrefString(mode));
  }

  /// Updates [ThemeMode] from a profile string (`'system'`, `'light'`, `'dark'`).
  Future<void> setThemeModePref(String pref) =>
      setThemeMode(parseThemeModePref(pref));
}

/// Provides the active [ThemeMode] (defaults to [ThemeMode.system]).
final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);
