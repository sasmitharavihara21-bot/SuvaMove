import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/app/router.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/providers/theme_provider.dart';

/// Root [MaterialApp] widget configuring SuvaMove's theme and routing.
class SuvaMoveApp extends ConsumerWidget {
  /// Creates a [SuvaMoveApp].
  const SuvaMoveApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'SuvaMove',
      debugShowCheckedModeBanner: false,
      theme: SuvaTheme.light(),
      darkTheme: SuvaTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
