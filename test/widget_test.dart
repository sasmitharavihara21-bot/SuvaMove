import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:suvamove/app/suva_move_app.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/seed_service.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/presentation/auth/login_screen.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/break_planner_providers.dart';
import 'package:suvamove/providers/database_provider.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/seed_provider.dart';
import 'package:suvamove/providers/sync_providers.dart';

import 'helpers/fake_notification_gateway.dart';
import 'helpers/pump_helpers.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('SuvaMoveApp boots to LoginScreen when unauthenticated',
      (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authStateProvider.overrideWith((ref) => Stream.value(null)),
          userProfileProvider.overrideWith((ref) => Stream.value(null)),
          profileProvider.overrideWith((ref) => Stream.value(null)),
          breaksProvider.overrideWith((ref) => Stream.value(const [])),
          lastSyncedAtProvider
              .overrideWith((ref) => Stream<DateTime?>.value(null)),
          pendingCountProvider.overrideWith((ref) => Stream<int>.value(0)),
          syncStatusProvider
              .overrideWith((ref) => Stream.value(const SyncStatus.offline())),
          notificationGatewayProvider
              .overrideWithValue(FakeNotificationGateway()),
          breakReminderServiceProvider
              .overrideWithValue(NoOpBreakReminderService()),
          seedProvider.overrideWith(
            (ref) async => const Success(
              SeedSummary(
                insertedExercises: 0,
                updatedExercises: 0,
                skippedExercises: 0,
                insertedRoutines: 0,
                updatedRoutines: 0,
                insertedRoutineItems: 0,
                updatedRoutineItems: 0,
              ),
            ),
          ),
        ],
        child: const SuvaMoveApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('SuvaMove'), findsOneWidget);
    expect(find.text('Move without pain.'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);

    await disposeApp(tester);
  });
}
ල්