import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Notifier that manages the active [ThemeMode] for the application.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;

  /// Updates the current [ThemeMode].
  void setThemeMode(ThemeMode mode) {
    state = mode;
  }
}

/// Provides the active [ThemeMode] (defaults to [ThemeMode.system]).
final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);
