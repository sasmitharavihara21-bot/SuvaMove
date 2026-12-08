import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suvamove/core/widgets/suva_body_map/body_map_paths.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/providers/body_map_providers.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

void main() {
  final now = DateTime.utc(2026, 5, 10, 14, 0);

  PainEntry makeEntry({
    required String id,
    required String bodyArea,
    required int painLevel,
    required DateTime loggedAt,
    String? note,
  }) {
    return PainEntry(
      id: id,
      userId: 'u1',
      createdAt: loggedAt,
      updatedAt: loggedAt,
      isDeleted: false,
      syncStatus: 'pending',
      syncAttempts: 0,
      lastError: null,
      bodyArea: bodyArea,
      side: 'both',
      painLevel: painLevel,
      painType: 'stiff',
      note: note,
      loggedAt: loggedAt,
    );
  }

  test('BodyMapViewModel toggles view and selectedZone', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(bodyMapViewModelProvider).view, BodyView.front);
    container.read(bodyMapViewModelProvider.notifier).setView(BodyView.back);
    container
        .read(bodyMapViewModelProvider.notifier)
        .selectZone(BodyMapZone.lowerBack);

    final state = container.read(bodyMapViewModelProvider);
    expect(state.view, BodyView.back);
    expect(state.selectedZone, BodyMapZone.lowerBack);
  });

  test('PainHistoryFilterNotifier filters by search, area, date, and sorts',
      () async {
    final entries = [
      makeEntry(
        id: '1',
        bodyArea: 'neck',
        painLevel: 4,
        loggedAt: now.subtract(const Duration(hours: 2)),
        note: 'Morning stiffness',
      ),
      makeEntry(
        id: '2',
        bodyArea: 'lowerBack',
        painLevel: 8,
        loggedAt: now.subtract(const Duration(days: 3)),
        note: 'Long drive',
      ),
      makeEntry(
        id: '3',
        bodyArea: 'wrists',
        painLevel: 2,
        loggedAt: now.subtract(const Duration(days: 20)),
        note: 'Typing',
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(() => now),
        painEntriesProvider.overrideWith((ref) => Stream.value(entries)),
      ],
    );
    addTearDown(container.dispose);

    container.listen(painEntriesProvider, (_, _) {});
    await container.read(painEntriesProvider.future);

    // Search by note
    container.read(painHistoryFilterProvider.notifier).setSearchQuery('drive');
    expect(
      container.read(filteredPainHistoryProvider).asData?.value.map((e) => e.id),
      ['2'],
    );

    // Clear and filter by 7 days + sort highestPain
    container.read(painHistoryFilterProvider.notifier).clearFilters();
    container
        .read(painHistoryFilterProvider.notifier)
        .setDateFilter(PainHistoryDateFilter.last7Days);
    container
        .read(painHistoryFilterProvider.notifier)
        .setSort(PainHistorySort.highestPain);

    expect(
      container.read(filteredPainHistoryProvider).asData?.value.map((e) => e.id),
      ['2', '1'],
    );
  });

  test('SafetyDismissalNotifier persists dismissal for today', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [clockProvider.overrideWithValue(() => now)],
    );
    addTearDown(container.dispose);

    expect(await container.read(safetyDismissedProvider.future), isFalse);
    await container.read(safetyDismissedProvider.notifier).dismissForToday();
    expect(container.read(safetyDismissedProvider).asData?.value, isTrue);
  });
}
