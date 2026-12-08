import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/repositories/sync_requester.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/database_provider.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

void main() {
  late AppDatabase db;
  late DateTime now;

  setUp(() {
    db = AppDatabase.inMemory();
    now = DateTime.utc(2026, 4, 15, 14, 0);
  });

  tearDown(() async {
    await db.close();
  });

  test('PainCommandNotifier surfaces AppFailure on invalid input and updates derived providers on valid entry',
      () async {
    const user = AuthUser(uid: 'u1', email: 'a@b.com', displayName: 'Alex');
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserProvider.overrideWithValue(user),
        clockProvider.overrideWithValue(() => now),
        syncRequesterProvider.overrideWithValue(const NoOpSyncRequester()),
      ],
    );
    addTearDown(container.dispose);

    // Invalid pain level -> AsyncError(ValidationFailure) without throwing.
    final bad = await container.read(painCommandProvider.notifier).create(
          bodyArea: 'neck',
          side: 'both',
          painLevel: 99,
          painType: 'stiff',
        );
    expect(bad, isA<Failure<String>>());
    expect(container.read(painCommandProvider).hasError, isTrue);
    expect(container.read(painCommandProvider).error, isA<ValidationFailure>());

    // Valid severe pain entry -> homeSuggestionProvider & safetyAdvisoryProvider react.
    final ok = await container.read(painCommandProvider.notifier).create(
          bodyArea: 'wrists',
          side: 'right',
          painLevel: 8,
          painType: 'sharp',
        );
    expect(ok, isA<Success<String>>());
    expect(container.read(painCommandProvider).hasError, isFalse);

    // Keep StreamProviders listened in Riverpod 3 so they do not auto-dispose.
    container.listen(painEntriesProvider, (_, _) {});
    container.listen(latestPainPerAreaProvider, (_, _) {});
    await container.read(painEntriesProvider.future);
    await container.read(latestPainPerAreaProvider.future);

    final suggestion = container.read(homeSuggestionProvider);
    expect(suggestion.routineId, 'preset_wrist_care');

    final advisory = container.read(safetyAdvisoryProvider);
    expect(advisory, isNotNull);
    expect(advisory!.isSevere, isTrue);
  });
}
