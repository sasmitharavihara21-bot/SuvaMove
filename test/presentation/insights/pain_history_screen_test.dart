import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/repositories/pain_repository.dart';
import 'package:suvamove/presentation/insights/pain_history_screen.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

class _MockPainRepository extends Mock implements PainRepository {}

void main() {
  final now = DateTime.utc(2026, 5, 10, 14, 0);

  PainEntry makeEntry(String id, String area, int level, DateTime loggedAt) {
    return PainEntry(
      id: id,
      userId: 'u1',
      createdAt: loggedAt,
      updatedAt: loggedAt,
      isDeleted: false,
      syncStatus: 'synced',
      syncAttempts: 0,
      lastError: null,
      bodyArea: area,
      side: 'both',
      painLevel: level,
      painType: 'stiff',
      note: 'Note for $id',
      loggedAt: loggedAt,
    );
  }

  testWidgets('PainHistoryScreen groups by day, filters, and supports swipe-delete + undo',
      (tester) async {
    final mockRepo = _MockPainRepository();
    when(() => mockRepo.softDelete('p1'))
        .thenAnswer((_) async => const Success(null));
    when(() => mockRepo.restore('p1'))
        .thenAnswer((_) async => const Success(null));

    final entries = [
      makeEntry('p1', 'neck', 6, now.subtract(const Duration(hours: 1))),
      makeEntry('p2', 'lowerBack', 4, now.subtract(const Duration(days: 1))),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          painRepositoryProvider.overrideWithValue(mockRepo),
          clockProvider.overrideWithValue(() => now),
          painEntriesProvider.overrideWith((ref) => Stream.value(entries)),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const PainHistoryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Today'), findsNWidgets(2));
    expect(find.text('Yesterday'), findsOneWidget);

    // Search filter -> no results state -> Clear filters
    await tester.enterText(find.byType(TextField), 'nonexistent');
    await tester.pumpAndSettle();
    expect(find.text('No matching entries'), findsOneWidget);

    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsNWidgets(2));

    // Swipe p1 to delete -> Undo restores
    await tester.drag(find.byKey(const ValueKey('p1')), const Offset(-400, 0));
    await tester.pumpAndSettle();
    verify(() => mockRepo.softDelete('p1')).called(1);

    await tester.tap(find.text('Undo'));
    await tester.pump();
    verify(() => mockRepo.restore('p1')).called(1);
  });

  testWidgets('PainHistoryScreen shows empty state when no entries exist',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          painEntriesProvider.overrideWith((ref) => Stream.value(const [])),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const PainHistoryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No pain entries yet'), findsOneWidget);
    expect(find.text('Log pain'), findsOneWidget);
  });
}
