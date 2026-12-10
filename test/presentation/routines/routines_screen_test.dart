import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/widgets/state_widgets.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/repositories/favourite_repository.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/presentation/routines/routines_screen.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/routine_library_providers.dart';

class _MockFavouriteRepository extends Mock implements FavouriteRepository {}

void main() {
  final now = DateTime.utc(2026, 5, 1);

  final presetNeck = RoutineSummary(
    routine: Routine(
      id: 'preset_neck',
      userId: 'preset',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: 'synced',
      syncAttempts: 0,
      lastError: null,
      name: 'Neck release',
      targetArea: 'neck',
      level: 'gentle',
      isPreset: true,
      description: 'Screen break',
    ),
    exerciseCount: 5,
    totalDurationSeconds: 300,
    firstIllustrationKey: 'neck_chin_tuck',
  );

  testWidgets('RoutinesScreen renders presets, debounces search, toggles heart, and opens detail',
      (tester) async {
    final mockFav = _MockFavouriteRepository();
    when(() => mockFav.toggle(targetId: 'preset_neck', targetType: 'routine'))
        .thenAnswer((_) async => const Success(true));

    String? navigatedRoute;
    final router = GoRouter(
      initialLocation: '/routines',
      routes: [
        GoRoute(
          path: '/routines',
          builder: (_, _) => const Scaffold(body: RoutinesScreen()),
        ),
        GoRoute(
          path: '/routine/:id',
          builder: (_, state) {
            navigatedRoute = state.uri.toString();
            return const Scaffold(body: Text('Detail'));
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          routineSummariesProvider.overrideWith((ref) => Stream.value([presetNeck])),
          favouritesProvider.overrideWith((ref, t) => Stream.value(const [])),
          favouriteRepositoryProvider.overrideWithValue(mockFav),
          sessionsProvider.overrideWith((ref) => Stream.value(const [])),
          painEntriesProvider.overrideWith((ref) => Stream.value(const [])),
          profileProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: MaterialApp.router(
          theme: SuvaTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Neck release'), findsWidgets);
    expect(find.text('Neck · 5 min · Gentle'), findsOneWidget);

    // Optimistic heart toggle
    await tester.tap(find.bySemanticsLabel('Add to favourites'));
    await tester.pump();
    verify(() => mockFav.toggle(targetId: 'preset_neck', targetType: 'routine'))
        .called(1);
    expect(find.bySemanticsLabel('Remove from favourites'), findsOneWidget);

    // Search debounce (250ms) -> no results -> Clear filters
    await tester.enterText(find.byType(TextField), 'zzznomatch');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('No matching routines'), findsOneWidget);

    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Neck release'), findsWidgets);

    // Tap card -> opens /routine/:id
    await tester.tap(find.text('Neck release').last);
    await tester.pumpAndSettle();
    expect(navigatedRoute, '/routine/preset_neck');
  });

  testWidgets('RoutinesScreen handles My routines empty state, error state, and 360x640 at 2.0x text scale',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          routineSummariesProvider.overrideWith((ref) => Stream.value([presetNeck])),
          favouritesProvider.overrideWith((ref, t) => Stream.value(const [])),
          sessionsProvider.overrideWith((ref) => Stream.value(const [])),
          painEntriesProvider.overrideWith((ref) => Stream.value(const [])),
          profileProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const Scaffold(body: RoutinesScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('My routines'));
    await tester.pumpAndSettle();
    expect(find.text('Build your first routine'), findsOneWidget);

    // Error state
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('err-routines'),
        overrides: [
          routineSummariesProvider.overrideWith(
            (ref) => Stream.error(const NetworkFailure()),
          ),
          favouritesProvider.overrideWith((ref, t) => Stream.value(const [])),
          sessionsProvider.overrideWith((ref) => Stream.value(const [])),
          painEntriesProvider.overrideWith((ref) => Stream.value(const [])),
          profileProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const Scaffold(body: RoutinesScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ErrorView), findsOneWidget);
  });
}
