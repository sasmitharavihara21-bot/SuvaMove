import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/widgets/state_widgets.dart';
import 'package:suvamove/core/widgets/suva_body_map/suva_body_map.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/presentation/body_map/body_map_screen.dart';
import 'package:suvamove/presentation/body_map/log_pain_sheet.dart';
import 'package:suvamove/presentation/body_map/widgets/zone_details_card.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  final now = DateTime.utc(2026, 5, 10, 14, 0);

  testWidgets(
    'BodyMapScreen renders map, switches Front/Back, opens sheet, and dismisses safety banner',
    (tester) async {
      final severeEntry = PainEntry(
        id: 'p1',
        userId: 'u1',
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        lastError: null,
        bodyArea: 'lowerBack',
        side: 'both',
        painLevel: 8,
        painType: 'sharp',
        note: null,
        loggedAt: now.subtract(const Duration(hours: 1)),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => now),
            painEntriesProvider.overrideWith(
              (ref) => Stream.value([severeEntry]),
            ),
            latestPainPerAreaProvider.overrideWith(
              (ref) => Stream.value({'lowerBack': severeEntry}),
            ),
            routineLibraryProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            routineDetailProvider.overrideWith((ref, id) => Stream.value(null)),
          ],
          child: MaterialApp(
            theme: SuvaTheme.light(),
            home: const Scaffold(body: BodyMapScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Where does it hurt?'), findsOneWidget);
      expect(find.byType(SuvaBodyMap), findsOneWidget);
      expect(find.text('Dismiss for today'), findsOneWidget);

      await tester.tap(find.text('Dismiss for today'));
      await tester.pumpAndSettle();
      expect(find.text('Dismiss for today'), findsNothing);

      // Switch to Back view
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Lower back, pain 8 of 10'), findsOneWidget);

      // Tap inside back lowerBack (110, 158) -> selects zone & shows ZoneDetailsCard,
      // then tapping "Log" opens LogPainBottomSheet.
      final aspectFinder = find.descendant(
        of: find.byType(SuvaBodyMap),
        matching: find.byType(AspectRatio),
      );
      await tester.ensureVisible(aspectFinder);
      await tester.pumpAndSettle();
      final topLeft = tester.getTopLeft(aspectFinder);
      final size = tester.getSize(aspectFinder);
      await tester.tapAt(
        topLeft + Offset(110 / 220 * size.width, 158 / 342 * size.height),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ZoneDetailsCard), findsOneWidget);

      final logBtn = find.descendant(
        of: find.byType(ZoneDetailsCard),
        matching: find.text('Log'),
      );
      await tester.ensureVisible(logBtn);
      await tester.pumpAndSettle();
      await tester.tap(logBtn);
      await tester.pumpAndSettle();
      expect(find.byType(LogPainBottomSheet), findsOneWidget);
    },
  );

  testWidgets(
    'BodyMapScreen shows loading, error, empty hint, and fits 360x640 at 2.0x text scale',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final loadingCtrl = StreamController<Map<String, PainEntry>>();
      addTearDown(loadingCtrl.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => now),
            painEntriesProvider.overrideWith((ref) => Stream.value(const [])),
            latestPainPerAreaProvider.overrideWith((ref) => loadingCtrl.stream),
            routineLibraryProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            routineDetailProvider.overrideWith((ref, id) => Stream.value(null)),
          ],
          child: MaterialApp(
            theme: SuvaTheme.light(),
            home: const Scaffold(body: BodyMapScreen()),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(SkeletonLoader), findsWidgets);

      // Emit empty data -> shows empty hint without overflow at 2.0x text scale.
      loadingCtrl.add(const {});
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Tap the body to log your first check-in'),
        150,
        scrollable: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
        continuous: true,
      );
      expect(
        find.text('Tap the body to log your first check-in'),
        findsOneWidget,
      );

      // Error state (use a distinct Key so ProviderScope applies new overrides).
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('error-scope'),
          overrides: [
            clockProvider.overrideWithValue(() => now),
            painEntriesProvider.overrideWith((ref) => Stream.value(const [])),
            latestPainPerAreaProvider.overrideWith(
              (ref) =>
                  Stream<Map<String, PainEntry>>.error(const NetworkFailure()),
            ),
            routineLibraryProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            routineDetailProvider.overrideWith((ref, id) => Stream.value(null)),
          ],
          child: MaterialApp(
            theme: SuvaTheme.light(),
            home: const Scaffold(body: BodyMapScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ErrorView), findsOneWidget);
    },
  );
}
