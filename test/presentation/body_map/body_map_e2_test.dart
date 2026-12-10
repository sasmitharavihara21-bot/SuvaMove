import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/widgets/suva_body_map/body_map_paths.dart';
import 'package:suvamove/core/widgets/suva_body_map/suva_body_map.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/repositories/pain_repository.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/data/sync/sync_service.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/services/body_map_summary_service.dart';
import 'package:suvamove/presentation/body_map/body_map_screen.dart';
import 'package:suvamove/presentation/body_map/widgets/zone_details_card.dart';
import 'package:suvamove/providers/body_map_providers.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/routine_library_providers.dart';
import 'package:suvamove/providers/sync_providers.dart';

import '../../helpers/pump_helpers.dart';

class _MockPainRepository extends Mock implements PainRepository {}

class _MockSyncService extends Mock implements SyncService {}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  final now = DateTime.utc(2026, 5, 10, 14, 0);

  PainEntry makeEntry({
    required String id,
    required String bodyArea,
    required int painLevel,
    required DateTime loggedAt,
    String side = 'both',
    String painType = 'stiff',
  }) {
    return PainEntry(
      id: id,
      userId: 'u1',
      createdAt: loggedAt,
      updatedAt: loggedAt,
      isDeleted: false,
      syncStatus: 'synced',
      syncAttempts: 0,
      lastError: null,
      bodyArea: bodyArea,
      side: side,
      painLevel: painLevel,
      painType: painType,
      note: null,
      loggedAt: loggedAt,
    );
  }

  UserProfile makeProfile({String painAreasJson = '["neck","lowerBack","wrists","legs"]'}) {
    return UserProfile(
      uid: 'u1',
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: 'synced',
      syncAttempts: 0,
      lastError: null,
      displayName: 'Alex',
      workType: 'desk',
      painAreasJson: painAreasJson,
      darkModePref: 'system',
      remindersEnabled: true,
      disclaimerAcceptedAt: now,
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('BodyMapSummaryService pure domain tests', () {
    const service = BodyMapSummaryService();

    test('summarizeToday handles empty and multi-area averages', () {
      final empty = service.summarizeToday(const [], now: now);
      expect(empty.hasEntriesToday, isFalse);

      final summary = service.summarizeToday(
        [
          PainEntrySnapshot(
            id: '1',
            bodyArea: 'neck',
            side: 'both',
            painLevel: 4,
            painType: 'stiff',
            loggedAt: now.subtract(const Duration(hours: 1)),
          ),
          PainEntrySnapshot(
            id: '2',
            bodyArea: 'wrists',
            side: 'right',
            painLevel: 6,
            painType: 'ache',
            loggedAt: now.subtract(const Duration(minutes: 20)),
          ),
          PainEntrySnapshot(
            id: 'old',
            bodyArea: 'legs',
            side: 'both',
            painLevel: 9,
            painType: 'sharp',
            loggedAt: now.subtract(const Duration(days: 2)),
          ),
        ],
        now: now,
      );

      expect(summary.hasEntriesToday, isTrue);
      expect(summary.areasLoggedCount, 2);
      expect(summary.averagePain, 5);
      expect(summary.headline, 'Today: 2 areas logged · average 5');
    });

    test('resolveUsualAreas caps at 3 and formatUpdatedAgo formats days', () {
      final areas = service.resolveUsualAreas(
        '["neck", "lowerBack", "wrists", "legs"]',
      );
      expect(
        areas,
        [BodyArea.neck, BodyArea.lowerBack, BodyArea.wrists],
      );
      expect(service.resolveUsualAreas('[]'), [BodyArea.neck]);

      expect(
        service.formatUpdatedAgo(now.subtract(const Duration(days: 2)), now: now),
        'Updated 2 days ago',
      );
      expect(
        service.formatUpdatedAgo(now.subtract(const Duration(days: 1)), now: now),
        'Updated 1 day ago',
      );
      expect(
        service.formatUpdatedAgo(now.subtract(const Duration(minutes: 10)), now: now),
        'Updated today',
      );
    });
  });

  testWidgets(
      'Today card variants and "Nothing hurts today" saves level-0 entries once (idempotent for the day)',
      (tester) async {
    final painRepo = _MockPainRepository();
    var idSeq = 0;
    final savedEntries = <PainEntry>[];

    when(
      () => painRepo.create(
        bodyArea: any(named: 'bodyArea'),
        side: any(named: 'side'),
        painLevel: any(named: 'painLevel'),
        painType: any(named: 'painType'),
        note: any(named: 'note'),
        loggedAt: any(named: 'loggedAt'),
      ),
    ).thenAnswer((inv) async {
      final id = 'zero_${++idSeq}';
      savedEntries.add(
        makeEntry(
          id: id,
          bodyArea: inv.namedArguments[#bodyArea] as String,
          painLevel: inv.namedArguments[#painLevel] as int,
          loggedAt: (inv.namedArguments[#loggedAt] as DateTime?) ?? now,
        ),
      );
      return Success(id);
    });

    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(() => now),
        painRepositoryProvider.overrideWithValue(painRepo),
        profileProvider.overrideWith((_) => Stream.value(makeProfile())),
        painEntriesProvider.overrideWith((_) => Stream.value(const [])),
        latestPainPerAreaProvider.overrideWith((_) => Stream.value(const {})),
        routineLibraryProvider.overrideWith((_) => Stream.value(const [])),
        routineDetailProvider.overrideWith((_, _) => Stream.value(null)),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const Scaffold(body: BodyMapScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Variant 1: nothing logged today
    expect(find.text('How does your body feel?'), findsOneWidget);
    expect(find.text('Log pain'), findsOneWidget);
    expect(find.text('Nothing hurts today'), findsOneWidget);

    // Tap "Log pain" focuses the map without throwing
    await tester.tap(find.text('Log pain'));
    await tester.pumpAndSettle();

    // Scroll back up to "Nothing hurts today" and confirm sheet
    await tester.drag(find.byType(ListView), const Offset(0, 400));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Nothing hurts today'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nothing hurts today'));
    await tester.pumpAndSettle();

    // Confirm sheet lists max 3 usual areas (Neck, Lower back, Wrists; NOT Legs)
    expect(find.text('Nothing hurts today?'), findsOneWidget);
    expect(find.text('Neck · 0/10'), findsOneWidget);
    expect(find.text('Lower back · 0/10'), findsOneWidget);
    expect(find.text('Wrists · 0/10'), findsOneWidget);
    expect(find.text('Legs · 0/10'), findsNothing);

    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(savedEntries.length, 3);
    expect(savedEntries.every((e) => e.painLevel == 0), isTrue);
    expect(
      savedEntries.map((e) => e.bodyArea).toList(),
      ['neck', 'lowerBack', 'wrists'],
    );

    // Calling logNothingHurtsToday a second time on the same day is idempotent
    final secondRes = await container
        .read(bodyMapCommandProvider.notifier)
        .logNothingHurtsToday();
    expect(secondRes.getOrNull(), 0);
    expect(savedEntries.length, 3);

    // Variant 2: when entries exist today -> "Today: 2 areas logged · average 5"
    final todayEntries = [
      makeEntry(
        id: 't1',
        bodyArea: 'neck',
        painLevel: 4,
        loggedAt: now.subtract(const Duration(hours: 2)),
      ),
      makeEntry(
        id: 't2',
        bodyArea: 'wrists',
        painLevel: 6,
        loggedAt: now.subtract(const Duration(hours: 1)),
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('today-logged-scope'),
        overrides: [
          clockProvider.overrideWithValue(() => now),
          profileProvider.overrideWith((_) => Stream.value(makeProfile())),
          painEntriesProvider.overrideWith((_) => Stream.value(todayEntries)),
          latestPainPerAreaProvider.overrideWith(
            (_) => Stream.value({
              'neck': todayEntries[0],
              'wrists': todayEntries[1],
            }),
          ),
          routineLibraryProvider.overrideWith((_) => Stream.value(const [])),
          routineDetailProvider.overrideWith((_, _) => Stream.value(null)),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const Scaffold(body: BodyMapScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Today: 2 areas logged · average 5'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets(
      'SuvaBodyMap zoom reset (button & double-tap), hit-testing at 2x scale, Show labels, and reduced motion',
      (tester) async {
    final zoomCtrl = TransformationController();
    addTearDown(zoomCtrl.dispose);
    BodyMapZone? tappedZone;

    await tester.pumpWidget(
      MaterialApp(
        theme: SuvaTheme.light(),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              child: SuvaBodyMap(
                view: BodyView.front,
                painByZone: const {BodyMapZone.shoulders: 4},
                transformationController: zoomCtrl,
                onZoneTap: (z) => tappedZone = z,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Reset zoom button hidden at 1.0x
    expect(find.text('Reset zoom'), findsNothing);

    // Toggle Show labels ON -> zone labels appear, OFF -> disappear
    expect(find.text('Chest'), findsNothing);
    await tester.tap(find.text('Show labels'));
    await tester.pumpAndSettle();
    expect(find.text('Chest'), findsOneWidget);
    await tester.tap(find.text('Show labels'));
    await tester.pumpAndSettle();
    expect(find.text('Chest'), findsNothing);

    // Zoom to 2.0x
    zoomCtrl.value = Matrix4.diagonal3Values(2.0, 2.0, 1.0);
    await tester.pumpAndSettle();
    expect(find.text('Reset zoom'), findsOneWidget);

    final aspectFinder = find.descendant(
      of: find.byType(SuvaBodyMap),
      matching: find.byType(AspectRatio),
    );
    final topLeft = tester.getTopLeft(aspectFinder);
    final size = tester.getSize(aspectFinder);

    // At 2.0x scale from origin (0,0), Left shoulder (66, 82 in 220x342)
    // is rendered at 2 * (66/220 * w, 82/342 * h) = (132/220 * w, 164/342 * h).
    // Tapping the unzoomed coordinate (66/220 * w, 82/342 * h) maps to (33, 41) -> miss!
    tappedZone = null;
    await tester.tapAt(
      topLeft + Offset(66 / 220 * size.width, 82 / 342 * size.height),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(tappedZone, isNull);

    // Tapping the 2.0x transformed screen coordinate hits Left shoulder accurately!
    await tester.tapAt(
      topLeft +
          Offset(2.0 * 66 / 220 * size.width, 2.0 * 82 / 342 * size.height),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(tappedZone, BodyMapZone.shoulders);

    // Visible "Reset zoom" button resets scale back to 1.0x
    await tester.tap(find.text('Reset zoom'));
    await tester.pumpAndSettle();
    expect(zoomCtrl.value.getMaxScaleOnAxis(), closeTo(1.0, 0.01));
    expect(find.text('Reset zoom'), findsNothing);

    // Zoom to 2.0x again and double-tap to reset
    zoomCtrl.value = Matrix4.diagonal3Values(2.0, 2.0, 1.0);
    await tester.pumpAndSettle();
    final centerPt = topLeft + Offset(size.width * 0.5, size.height * 0.5);
    await tester.tapAt(centerPt);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(centerPt);
    await tester.pumpAndSettle();
    expect(zoomCtrl.value.getMaxScaleOnAxis(), closeTo(1.0, 0.01));

    // Reduced-motion path: Front -> Back flip and zoom reset settle in 1 frame
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 220,
                child: SuvaBodyMap(
                  view: BodyView.back,
                  painByZone: const {BodyMapZone.lowerBack: 7},
                  transformationController: zoomCtrl,
                  onZoneTap: (z) => tappedZone = z,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    zoomCtrl.value = Matrix4.diagonal3Values(2.0, 2.0, 1.0);
    await tester.pump();
    await tester.tap(find.text('Reset zoom'));
    await tester.pump();
    expect(zoomCtrl.value.getMaxScaleOnAxis(), closeTo(1.0, 0.01));
  });

  testWidgets(
      'Needs attention & Recent chips, Zone card filter navigation, long-press quick log + Undo, pull-to-refresh sync, and 360x640 2.0x text scale',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final painRepo = _MockPainRepository();
    final syncService = _MockSyncService();
    String? currentRoute;

    when(
      () => painRepo.create(
        bodyArea: any(named: 'bodyArea'),
        side: any(named: 'side'),
        painLevel: any(named: 'painLevel'),
        painType: any(named: 'painType'),
        note: any(named: 'note'),
        loggedAt: any(named: 'loggedAt'),
      ),
    ).thenAnswer((_) async => const Success('quick_1'));

    when(() => painRepo.softDelete(any()))
        .thenAnswer((_) async => const Success(null));

    when(() => syncService.syncNow(manual: any(named: 'manual'))).thenAnswer(
      (_) async => const Success(
        SyncSummary(
          pushed: 1,
          pulled: 0,
          conflictsResolved: 0,
          failed: 0,
          duration: Duration.zero,
        ),
      ),
    );

    final eBack = makeEntry(
      id: 'e1',
      bodyArea: 'lowerBack',
      painLevel: 7,
      painType: 'ache',
      side: 'both',
      loggedAt: now.subtract(const Duration(days: 2)),
    );
    final eNeck = makeEntry(
      id: 'e2',
      bodyArea: 'neck',
      painLevel: 5,
      painType: 'ache',
      side: 'left',
      loggedAt: now.subtract(const Duration(days: 1)),
    );
    final eWrists = makeEntry(
      id: 'e3',
      bodyArea: 'wrists',
      painLevel: 3,
      loggedAt: now.subtract(const Duration(days: 3)),
    );

    final router = GoRouter(
      initialLocation: '/body',
      routes: [
        GoRoute(
          path: '/body',
          builder: (_, _) => const Scaffold(body: BodyMapScreen()),
        ),
        GoRoute(
          path: '/pain-history',
          builder: (_, state) {
            currentRoute = state.uri.toString();
            return Scaffold(
              appBar: AppBar(title: const Text('History Stub')),
              body: const Text('History Stub'),
            );
          },
        ),
        GoRoute(
          path: '/routines',
          builder: (_, state) {
            currentRoute = state.uri.toString();
            return const Scaffold(body: Text('Routines Stub'));
          },
        ),
      ],
    );

    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(() => now),
        painRepositoryProvider.overrideWithValue(painRepo),
        syncServiceProvider.overrideWithValue(syncService),
        profileProvider.overrideWith((_) => Stream.value(makeProfile())),
        painEntriesProvider
            .overrideWith((_) => Stream.value([eNeck, eBack, eWrists])),
        latestPainPerAreaProvider.overrideWith(
          (_) => Stream.value({
            'lowerBack': eBack,
            'neck': eNeck,
            'wrists': eWrists,
          }),
        ),
        routineLibraryProvider.overrideWith((_) => Stream.value(const [])),
        routineDetailProvider.overrideWith((_, _) => Stream.value(null)),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: SuvaTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final scrollable = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );

    // Pull-to-refresh triggers syncService.syncNow
    await tester.fling(scrollable, const Offset(0, 320), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    verify(() => syncService.syncNow(manual: true)).called(1);

    // Tap "Needs attention: Lower back (7/10)" -> flips to Back & opens ZoneDetailsCard
    final needsAttentionFinder =
        find.text('Needs attention: Lower back (7/10)');
    await tester.scrollUntilVisible(
      needsAttentionFinder,
      150,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(needsAttentionFinder);
    await tester.pumpAndSettle();
    await tester.tap(needsAttentionFinder);
    await tester.pumpAndSettle();

    expect(container.read(bodyMapViewModelProvider).view, BodyView.back);
    expect(
      container.read(bodyMapViewModelProvider).selectedZone,
      BodyMapZone.lowerBack,
    );

    // Recent areas shows last 3 logged zones (Neck, Lower back, Wrists) and selects Wrists on tap
    expect(find.text('Recent areas'), findsOneWidget);
    final wristsChip = find.widgetWithText(ChoiceChip, 'Wrists');
    await tester.ensureVisible(wristsChip);
    await tester.pumpAndSettle();
    await tester.tap(wristsChip);
    await tester.pumpAndSettle();
    expect(
      container.read(bodyMapViewModelProvider).selectedZone,
      BodyMapZone.wrists,
    );

    // Re-select Lower back via Needs attention chip to verify "Updated 2 days ago"
    await tester.ensureVisible(needsAttentionFinder);
    await tester.pumpAndSettle();
    await tester.tap(needsAttentionFinder);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byType(ZoneDetailsCard),
      180,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(find.byType(ZoneDetailsCard));
    await tester.pumpAndSettle();
    expect(find.text('Updated 2 days ago'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Long-press Neck on the Back map -> quick-logs Neck using last level (5) & type (ache), with Undo
    final aspectFinder = find.descendant(
      of: find.byType(SuvaBodyMap),
      matching: find.byType(AspectRatio),
    );
    await tester.scrollUntilVisible(
      aspectFinder,
      -150,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(aspectFinder);
    await tester.pumpAndSettle();
    final mapTopLeft = tester.getTopLeft(aspectFinder);
    final mapSize = tester.getSize(aspectFinder);
    await tester.longPressAt(
      mapTopLeft + Offset(110 / 220 * mapSize.width, 56 / 342 * mapSize.height),
    );
    await tester.pumpAndSettle();

    verify(
      () => painRepo.create(
        bodyArea: 'neck',
        side: 'left',
        painLevel: 5,
        painType: 'ache',
        loggedAt: now,
      ),
    ).called(1);
    expect(find.text('Logged Neck (5/10)'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    verify(() => painRepo.softDelete('quick_1')).called(1);

    // Zone card "History" button navigates to /pain-history filtered to neck
    final historyBtn = find.descendant(
      of: find.byType(ZoneDetailsCard),
      matching: find.text('History'),
    );
    await tester.scrollUntilVisible(
      historyBtn,
      150,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(historyBtn);
    await tester.pumpAndSettle();
    await tester.tap(historyBtn);
    await tester.pumpAndSettle();

    expect(currentRoute, '/pain-history');
    expect(container.read(painHistoryFilterProvider).bodyArea, 'neck');

    // Return to /body and test Zone card "Routines" button filters routines to neck
    router.go('/body');
    await tester.pumpAndSettle();

    final routinesBtn = find.descendant(
      of: find.byType(ZoneDetailsCard),
      matching: find.text('Routines'),
    );
    await tester.scrollUntilVisible(
      routinesBtn,
      150,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(routinesBtn);
    await tester.pumpAndSettle();
    await tester.tap(routinesBtn);
    await tester.pumpAndSettle();

    expect(currentRoute, '/routines');
    expect(container.read(routineLibraryFilterProvider).targetArea, 'neck');
    expect(tester.takeException(), isNull);

    await disposeApp(tester);
    await tester.pump(const Duration(seconds: 7));
  });
}
