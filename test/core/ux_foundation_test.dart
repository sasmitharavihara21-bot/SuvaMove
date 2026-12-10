import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suvamove/core/notifications/notification_gateway.dart';
import 'package:suvamove/core/services/haptics.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';
import 'package:suvamove/core/widgets/empty_state_illustration.dart';
import 'package:suvamove/core/widgets/state_widgets.dart';
import 'package:suvamove/core/widgets/success_check.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/core/widgets/suva_pain_slider.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/repositories/profile_repository.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/data/sync/sync_service.dart';
import 'package:suvamove/presentation/profile/profile_screen.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/break_planner_providers.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/haptics_provider.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/session_providers.dart';
import 'package:suvamove/providers/sync_providers.dart';

import '../helpers/fake_notification_gateway.dart';
import '../helpers/pump_helpers.dart';

class _FakeHapticDriver implements HapticDriver {
  final List<String> events = [];

  @override
  Future<void> selectionClick() async => events.add('selection');

  @override
  Future<void> lightImpact() async => events.add('light');

  @override
  Future<void> mediumImpact() async => events.add('medium');

  @override
  Future<void> heavyImpact() async => events.add('heavy');
}

class _MockProfileRepository extends Mock implements ProfileRepository {}

class _MockSyncService extends Mock implements SyncService {}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  late _FakeHapticDriver fakeDriver;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fakeDriver = _FakeHapticDriver();
    AppHaptics.enabled = true;
    AppHaptics.driver = fakeDriver;
  });

  tearDown(() {
    AppHaptics.enabled = true;
    AppHaptics.driver = const PlatformHapticDriver();
  });

  test('SuvaTokens are registered on both light and dark SuvaThemes', () {
    for (final theme in [SuvaTheme.light(), SuvaTheme.dark()]) {
      final tokens = theme.extension<SuvaTokens>();
      expect(tokens, isNotNull);
      expect(tokens!.spaceXs, 4);
      expect(tokens.spaceSm, 8);
      expect(tokens.spaceMd, 12);
      expect(tokens.spaceLg, 16);
      expect(tokens.spaceXl, 24);
      expect(tokens.spaceXxl, 32);
      expect(tokens.durationFast, const Duration(milliseconds: 120));
      expect(tokens.durationBase, const Duration(milliseconds: 200));
      expect(tokens.durationSlow, const Duration(milliseconds: 300));
    }
  });

  test('AppHaptics & FlutterHapticsService map kinds and respect enabled flag',
      () async {
    await AppHaptics.selection();
    await AppHaptics.success();
    await AppHaptics.warning();
    await AppHaptics.heavy();
    expect(fakeDriver.events, ['selection', 'light', 'medium', 'heavy']);

    fakeDriver.events.clear();
    const sessionHaptics = FlutterHapticsService();
    await sessionHaptics.exerciseChanged();
    await sessionHaptics.sessionCompleted();
    expect(fakeDriver.events, ['light', 'heavy']);

    fakeDriver.events.clear();
    AppHaptics.enabled = false;
    await AppHaptics.selection();
    await AppHaptics.success();
    await sessionHaptics.sessionCompleted();
    expect(fakeDriver.events, isEmpty);
  });

  testWidgets(
      'Reduced motion stops SkeletonLoader pulse, settles SuccessCheck & motion helper',
      (tester) async {
    Duration? computedDuration;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: Builder(
            builder: (context) {
              computedDuration = SuvaTokens.motion(
                context,
                SuvaTokens.of(context).durationSlow,
              );
              return const Scaffold(
                body: Column(
                  children: [
                    SkeletonLoader(height: 64),
                    SizedBox(height: 16),
                    SuccessCheck(size: 32),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );

    // If SkeletonLoader kept repeating, pumpAndSettle would time out.
    await tester.pumpAndSettle();
    expect(computedDuration, Duration.zero);
    expect(find.byType(SkeletonLoader), findsOneWidget);
    expect(find.byType(SuccessCheck), findsOneWidget);
  });

  testWidgets('SuvaPainSlider fires selection haptic via fake driver',
      (tester) async {
    var pain = 4;
    await tester.pumpWidget(
      MaterialApp(
        theme: SuvaTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => SuvaPainSlider(
              value: pain,
              onChanged: (v) => setState(() => pain = v),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.bySemanticsLabel('Increase pain level'));
    await tester.pump();
    expect(pain, 5);
    expect(fakeDriver.events, contains('selection'));
  });

  testWidgets('PrimaryButton and SecondaryButton fire callbacks under reduced motion',
      (tester) async {
    var primaryTaps = 0;
    var secondaryTaps = 0;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          theme: SuvaTheme.dark(),
          home: Scaffold(
            body: Column(
              children: [
                PrimaryButton(
                  label: 'Primary',
                  onPressed: () => primaryTaps++,
                ),
                SecondaryButton(
                  label: 'Secondary',
                  onPressed: () => secondaryTaps++,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Primary'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Secondary'));
    await tester.pumpAndSettle();

    expect(primaryTaps, 1);
    expect(secondaryTaps, 1);
  });

  testWidgets(
      'All 5 EmptyState illustration variants render with actions and no overflow at 360x640 2.0x text scale',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    for (final kind in EmptyIllustrationKind.values) {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: SuvaTheme.light(),
          home: Scaffold(
            body: EmptyState(
              icon: Icons.info_outline,
              illustration: kind,
              title: 'Empty ${kind.name}',
              message: 'Friendly short message for ${kind.name}.',
              actionLabel: 'Take action',
              onAction: () => tapped = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(EmptyStateIllustration), findsOneWidget);
      expect(find.text('Empty ${kind.name}'), findsOneWidget);

      final actionFinder = find.text('Take action');
      await tester.ensureVisible(actionFinder);
      await tester.tap(actionFinder);
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    }
  });

  testWidgets(
      'ProfileScreen Haptic feedback switch toggles AppHaptics, persists to SharedPreferences, and fits 360x640 2.0x text scale',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final now = DateTime.utc(2026, 5, 10, 9, 0);
    final profileRepo = _MockProfileRepository();
    final syncService = _MockSyncService();
    final gateway = FakeNotificationGateway()
      ..permissionStatus = NotificationPermissionStatus.granted;
    final profile = UserProfile(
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
      painAreasJson: '["neck"]',
      darkModePref: 'system',
      remindersEnabled: true,
      disclaimerAcceptedAt: now,
    );

    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(
          const AuthUser(uid: 'u1', email: 'alex@suva.app', displayName: 'Alex'),
        ),
        profileProvider.overrideWith((_) => Stream.value(profile)),
        userProfileProvider.overrideWith((_) => Stream.value(profile)),
        profileRepositoryProvider.overrideWithValue(profileRepo),
        syncServiceProvider.overrideWithValue(syncService),
        syncStatusProvider
            .overrideWith((_) => Stream.value(const SyncStatus.synced(null))),
        lastSyncedAtProvider.overrideWith((_) => Stream.value(now)),
        pendingCountProvider.overrideWith((_) => Stream.value(0)),
        failedCountProvider.overrideWith((_) => Stream.value(0)),
        notificationGatewayProvider.overrideWithValue(gateway),
        breakReminderServiceProvider
            .overrideWithValue(NoOpBreakReminderService()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const ProfileScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollable = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    await tester.scrollUntilVisible(
      find.text('Haptic feedback'),
      150,
      scrollable: scrollable,
      continuous: true,
    );
    final hapticsSwitch = find.byType(Switch).first;
    await tester.ensureVisible(hapticsSwitch);
    await tester.pumpAndSettle();

    // Initially enabled -> tap to disable.
    expect(container.read(hapticsEnabledProvider), isTrue);
    await tester.tap(hapticsSwitch);
    await tester.pumpAndSettle();

    expect(container.read(hapticsEnabledProvider), isFalse);
    expect(AppHaptics.enabled, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(kHapticsEnabledStorageKey), isFalse);

    // Tap again to re-enable and trigger selection haptic.
    fakeDriver.events.clear();
    await tester.tap(hapticsSwitch);
    await tester.pumpAndSettle();
    expect(container.read(hapticsEnabledProvider), isTrue);
    expect(AppHaptics.enabled, isTrue);
    expect(prefs.getBool(kHapticsEnabledStorageKey), isTrue);
    expect(fakeDriver.events, contains('selection'));
    expect(tester.takeException(), isNull);

    await disposeApp(tester);
  });
}
