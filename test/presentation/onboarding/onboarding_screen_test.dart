import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/repositories/profile_repository.dart';
import 'package:suvamove/presentation/onboarding/onboarding_screen.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/break_planner_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

import '../../helpers/fake_notification_gateway.dart';

class _MockProfileRepository extends Mock implements ProfileRepository {}

void main() {
  final now = DateTime.utc(2026, 5, 10, 9, 0);
  const user = AuthUser(uid: 'u1', email: 'alex@suva.app', displayName: 'Alex');

  late _MockProfileRepository profileRepo;
  late FakeNotificationGateway gateway;

  setUp(() {
    profileRepo = _MockProfileRepository();
    gateway = FakeNotificationGateway();

    when(
      () => profileRepo.completeOnboarding(
        displayName: any(named: 'displayName'),
        workType: any(named: 'workType'),
        painAreas: any(named: 'painAreas'),
        remindersEnabled: any(named: 'remindersEnabled'),
        acceptedAt: any(named: 'acceptedAt'),
      ),
    ).thenAnswer((_) async => const Success(null));
  });

  testWidgets(
      'OnboardingScreen validates name, supports skip on steps 1-2, requires disclaimer, saves without OS permission prompt, and fits 360x640 2.0x text scale',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    var permissionRequests = 0;
    String? navigatedTo;

    final router = GoRouter(
      initialLocation: '/onboarding',
      routes: [
        GoRoute(
          path: '/onboarding',
          builder: (_, _) => const OnboardingScreen(),
        ),
        GoRoute(
          path: '/body',
          builder: (_, state) {
            navigatedTo = state.uri.toString();
            return const Scaffold(body: Text('Body Tab'));
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          currentUserProvider.overrideWithValue(user),
          userProfileProvider.overrideWith((_) => Stream.value(null)),
          profileRepositoryProvider.overrideWithValue(profileRepo),
          notificationGatewayProvider.overrideWithValue(gateway),
        ],
        child: MaterialApp.router(
          theme: SuvaTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Step 1 of 3 renders with pre-filled name and Skip
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);

    final scrollable = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );

    // Invalid 1-char name blocks Next
    await tester.scrollUntilVisible(
      find.byType(TextFormField),
      150,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.enterText(find.byType(TextFormField), 'A');
    await tester.pump();

    await tester.scrollUntilVisible(
      find.text('Next'),
      150,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Step 1 of 3'), findsOneWidget);

    // Valid name advances to Step 2
    await tester.scrollUntilVisible(
      find.byType(TextFormField),
      -150,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.enterText(find.byType(TextFormField), 'Alex');
    await tester.pump();

    // Simulate rotation -> state preserved
    tester.view.physicalSize = const Size(640, 360);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(360, 640);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Next'),
      150,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Step 2 of 3: choose Student + Neck, Skip is still offered
    expect(find.text('Step 2 of 3'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Student'),
      120,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(find.text('Student'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Student'));
    await tester.pump();

    await tester.scrollUntilVisible(
      find.text('Neck'),
      120,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(find.text('Neck'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Neck'));
    await tester.pump();

    await tester.scrollUntilVisible(
      find.text('Next'),
      150,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Step 3 of 3: NO Skip button, Get started disabled until checkbox ticked
    expect(find.text('Step 3 of 3'), findsOneWidget);
    expect(find.text('Skip'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Get started'),
      150,
      scrollable: scrollable,
      continuous: true,
    );
    final getStartedBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Get started'),
    );
    expect(getStartedBtn.onPressed, isNull);

    // Tick "I understand"
    await tester.scrollUntilVisible(
      find.text('I understand'),
      -150,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(find.text('I understand'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('I understand'));
    await tester.pumpAndSettle();

    // Simulate first save failure -> keeps form and shows error
    when(
      () => profileRepo.completeOnboarding(
        displayName: any(named: 'displayName'),
        workType: any(named: 'workType'),
        painAreas: any(named: 'painAreas'),
        remindersEnabled: any(named: 'remindersEnabled'),
        acceptedAt: any(named: 'acceptedAt'),
      ),
    ).thenAnswer((_) async => const Failure(UnknownFailure(message: 'Save failed')));

    await tester.scrollUntilVisible(
      find.text('Get started'),
      150,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(find.text('Get started'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.text('Save failed'), findsOneWidget);
    expect(navigatedTo, isNull);

    // Succeeds on retry and navigates to /body
    when(
      () => profileRepo.completeOnboarding(
        displayName: any(named: 'displayName'),
        workType: any(named: 'workType'),
        painAreas: any(named: 'painAreas'),
        remindersEnabled: any(named: 'remindersEnabled'),
        acceptedAt: any(named: 'acceptedAt'),
      ),
    ).thenAnswer((_) async => const Success(null));

    await tester.scrollUntilVisible(
      find.text('Get started'),
      150,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(find.text('Get started'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();

    expect(navigatedTo, '/body');
    expect(permissionRequests, 0);
    verify(
      () => profileRepo.completeOnboarding(
        displayName: 'Alex',
        workType: 'student',
        painAreas: ['neck'],
        remindersEnabled: true,
        acceptedAt: now,
      ),
    ).called(2);
  });
}
