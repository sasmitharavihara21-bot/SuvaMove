import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:suvamove/app/suva_move_app.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/presentation/auth/login_screen.dart';
import 'package:suvamove/presentation/auth/register_screen.dart';
import 'package:suvamove/presentation/body_map/body_map_screen.dart';
import 'package:suvamove/presentation/onboarding/onboarding_screen.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/database_provider.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('redirects unauthenticated user to /login and allows /register',
      (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authStateProvider.overrideWith((ref) => Stream.value(null)),
          userProfileProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: const SuvaMoveApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);

    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
  });

  testWidgets('redirects authenticated user without disclaimer to /onboarding',
      (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final now = DateTime.utc(2026, 1, 1);
    const user = AuthUser(uid: 'u1', email: 'a@b.com', displayName: 'Alex');
    final profile = UserProfile(
      uid: 'u1',
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: SyncStatus.pending.value,
      syncAttempts: 0,
      lastError: null,
      displayName: 'Alex',
      workType: 'desk',
      painAreasJson: '[]',
      darkModePref: 'system',
      remindersEnabled: true,
      disclaimerAcceptedAt: null,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authStateProvider.overrideWith((ref) => Stream.value(user)),
          userProfileProvider.overrideWith((ref) => Stream.value(profile)),
        ],
        child: const SuvaMoveApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingScreen), findsOneWidget);
  });

  testWidgets('redirects authenticated user with accepted disclaimer to /body',
      (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final now = DateTime.utc(2026, 1, 1);
    const user = AuthUser(uid: 'u1', email: 'a@b.com', displayName: 'Alex');
    final profile = UserProfile(
      uid: 'u1',
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: SyncStatus.pending.value,
      syncAttempts: 0,
      lastError: null,
      displayName: 'Alex',
      workType: 'desk',
      painAreasJson: '[]',
      darkModePref: 'system',
      remindersEnabled: true,
      disclaimerAcceptedAt: now,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authStateProvider.overrideWith((ref) => Stream.value(user)),
          userProfileProvider.overrideWith((ref) => Stream.value(profile)),
        ],
        child: const SuvaMoveApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(BodyMapScreen), findsOneWidget);
  });

  testWidgets('shows loading splash while auth stream is resolving',
      (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final controller = StreamController<AuthUser?>();
    addTearDown(controller.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authStateProvider.overrideWith((ref) => controller.stream),
          userProfileProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: const SuvaMoveApp(),
      ),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('Loading SuvaMove'), findsOneWidget);
  });
}
