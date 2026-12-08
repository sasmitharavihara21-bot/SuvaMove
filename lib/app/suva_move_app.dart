import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/app/router.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/utils/app_logger.dart';
import 'package:suvamove/data/local/seed_service.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/seed_provider.dart';
import 'package:suvamove/providers/sync_providers.dart';
import 'package:suvamove/providers/theme_provider.dart';

/// Root [MaterialApp] widget configuring SuvaMove's theme and routing.
class SuvaMoveApp extends ConsumerWidget {
  /// Creates a [SuvaMoveApp].
  const SuvaMoveApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<AsyncValue<Result<SeedSummary>>>(seedProvider, (_, next) {
      next.whenOrNull(
        error: (error, stackTrace) {
          AppLogger.error('Startup seed provider error', error, stackTrace);
        },
      );
    });

    ref.listen<AsyncValue<AuthUser?>>(authStateProvider, (prev, next) {
      final prevUid = prev?.asData?.value?.uid;
      final nextUser = next.asData?.value;
      if (next.isLoading) return;

      final syncService = ref.read(syncServiceProvider);
      if (nextUser != null && nextUser.uid != prevUid) {
        syncService.start(nextUser.uid);
      } else if (nextUser == null && prevUid != null) {
        syncService.stop();
      }
    });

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
