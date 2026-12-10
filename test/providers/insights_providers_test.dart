import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/insights_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

void main() {
  test(
      'insightsSummaryProvider updates reactively on new pain/session and lists only logged areas',
      () async {
    final now = DateTime.utc(2026, 5, 15, 12, 0);
    final painCtrl = StreamController<List<PainEntry>>();
    final sessionCtrl = StreamController<List<SessionLog>>();
    addTearDown(painCtrl.close);
    addTearDown(sessionCtrl.close);

    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(() => now),
        insightsPainEntriesProvider.overrideWith((_) => painCtrl.stream),
        sessionsProvider.overrideWith((_) => sessionCtrl.stream),
        breaksProvider.overrideWith((_) => Stream.value(const [])),
        routineLibraryProvider.overrideWith((_) => Stream.value(const [])),
      ],
    );
    addTearDown(container.dispose);

    final sub = container.listen(insightsSummaryProvider, (_, _) {});
    addTearDown(sub.close);

    painCtrl.add(const []);
    sessionCtrl.add(const []);
    await container.read(insightsPainEntriesProvider.future);
    await container.read(sessionsProvider.future);
    await Future<void>.delayed(Duration.zero);

    final emptySummary = container.read(insightsSummaryProvider).asData!.value;
    expect(emptySummary.isCompletelyEmpty, isTrue);
    expect(emptySummary.loggedAreas, isEmpty);

    // Emit a new pain entry for neck + a completed session
    painCtrl.add([
      PainEntry(
        id: 'p1',
        userId: 'u1',
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        lastError: null,
        bodyArea: 'neck',
        side: 'both',
        painLevel: 6,
        painType: 'stiff',
        note: null,
        loggedAt: now.subtract(const Duration(hours: 2)),
      ),
    ]);
    sessionCtrl.add([
      SessionLog(
        id: 's1',
        userId: 'u1',
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        lastError: null,
        routineId: null,
        bodyArea: 'neck',
        startedAt: now.subtract(const Duration(minutes: 6)),
        completedAt: now.subtract(const Duration(minutes: 1)),
        painBefore: 6,
        painAfter: 3,
        exercisesCompleted: 3,
        exercisesTotal: 3,
        skippedJson: null,
      ),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 10));

    final updated = container.read(insightsSummaryProvider).asData!.value;
    expect(updated.isCompletelyEmpty, isFalse);
    expect(updated.loggedAreas, ['neck']);
    expect(updated.sessionInsight.sessionsThisMonth, 1);
    expect(updated.sessionInsight.lastSession?.difference, 3);
  });
}
