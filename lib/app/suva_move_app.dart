import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/app/router.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/notifications/notification_service.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/utils/app_logger.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/seed_service.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/domain/services/break_notification_planner.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/break_planner_providers.dart';
import 'package:suvamove/providers/daily_checkin_provider.dart';
import 'package:suvamove/providers/haptics_provider.dart';
import 'package:suvamove/providers/seed_provider.dart';
import 'package:suvamove/providers/sync_providers.dart';
import 'package:suvamove/providers/theme_provider.dart';

/// Root [MaterialApp] widget configuring SuvaMove's theme and routing.
class SuvaMoveApp extends ConsumerStatefulWidget {
  /// Creates a [SuvaMoveApp].
  const SuvaMoveApp({super.key});

  @override
  ConsumerState<SuvaMoveApp> createState() => _SuvaMoveAppState();
}

class _SuvaMoveAppState extends ConsumerState<SuvaMoveApp>
    with WidgetsBindingObserver {
  StreamSubscription<NotificationTapTarget>? _tapSub;
  NotificationTapTarget? _pendingLaunchTarget;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initNotifications();
  }

  Future<void> _initNotifications() async {
    final service = ref.read(notificationServiceProvider);
    await service.initialize();
    _tapSub = service.tapTargets.listen(_handleNotificationTarget);

    final launchRes = await service.consumeLaunchTarget();
    launchRes.fold(
      onSuccess: (target) {
        if (target != null) {
          _pendingLaunchTarget = target;
          _tryConsumePendingLaunchRoute();
        }
      },
      onFailure: (_) {},
    );
  }

  void _handleNotificationTarget(NotificationTapTarget target) {
    final user = ref.read(authStateProvider).asData?.value;
    final profile = ref.read(userProfileProvider).asData?.value;
    final route = NotificationService.resolveRouteForTarget(
      target: target,
      isSignedIn: user != null,
      hasAcceptedDisclaimer: profile?.disclaimerAcceptedAt != null,
    );
    if (route != null) {
      if (target.isDailyCheckIn) {
        ref.read(highlightTodayCardProvider.notifier).highlight();
        ref.read(routerProvider).go(route);
      } else {
        ref.read(routerProvider).push(route);
      }
    }
  }

  void _tryConsumePendingLaunchRoute() {
    final pending = _pendingLaunchTarget;
    if (pending == null) return;
    final user = ref.read(authStateProvider).asData?.value;
    final profile = ref.read(userProfileProvider).asData?.value;
    final route = NotificationService.resolveRouteForTarget(
      target: pending,
      isSignedIn: user != null,
      hasAcceptedDisclaimer: profile?.disclaimerAcceptedAt != null,
    );
    if (route != null) {
      _pendingLaunchTarget = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          if (pending.isDailyCheckIn) {
            ref.read(highlightTodayCardProvider.notifier).highlight();
            ref.read(routerProvider).go(route);
          } else {
            ref.read(routerProvider).push(route);
          }
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(notificationPermissionProvider.notifier).refresh();
      if (ref.read(authStateProvider).asData?.value != null) {
        ref.read(breakReminderServiceProvider).reschedule();
        ref.read(dailyCheckInProvider.notifier).syncSchedule();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tapSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
      final reminders = ref.read(breakReminderServiceProvider);
      if (nextUser != null && nextUser.uid != prevUid) {
        syncService.start(nextUser.uid);
        reminders.reschedule();
        ref.read(dailyCheckInProvider.notifier).syncSchedule();
        _tryConsumePendingLaunchRoute();
      } else if (nextUser == null && prevUid != null) {
        _pendingLaunchTarget = null;
        syncService.stop();
        reminders.cancelAll();
      }
    });

    ref.listen<AsyncValue<UserProfile?>>(userProfileProvider, (prev, next) {
      final prevReminders = prev?.asData?.value?.remindersEnabled;
      final nextProfile = next.asData?.value;
      if (nextProfile != null) {
        _tryConsumePendingLaunchRoute();
        if (prevReminders != nextProfile.remindersEnabled) {
          final reminders = ref.read(breakReminderServiceProvider);
          if (nextProfile.remindersEnabled) {
            reminders.reschedule();
          } else {
            reminders.cancelAll();
          }
        }
      }
    });

    ref.listen<AsyncValue<SyncStatus>>(syncStatusProvider, (prev, next) {
      final wasSyncing = prev?.asData?.value is SyncStatusSyncing;
      final isSynced = next.asData?.value is SyncStatusSynced;
      if (wasSyncing &&
          isSynced &&
          ref.read(authStateProvider).asData?.value != null) {
        ref.read(breakReminderServiceProvider).reschedule();
      }
    });

    ref.watch(hapticsEnabledProvider);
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
