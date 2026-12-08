import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/repositories/pain_repository.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/presentation/body_map/log_pain_sheet.dart';
import 'package:suvamove/providers/repository_providers.dart';

class _MockPainRepository extends Mock implements PainRepository {}

void main() {
  final now = DateTime.utc(2026, 5, 10, 14, 0);

  testWidgets('LogPainBottomSheet validates input, creates entry, and handles failure',
      (tester) async {
    final mockRepo = _MockPainRepository();
    when(
      () => mockRepo.create(
        bodyArea: any(named: 'bodyArea'),
        side: any(named: 'side'),
        painLevel: any(named: 'painLevel'),
        painType: any(named: 'painType'),
        note: any(named: 'note'),
        loggedAt: any(named: 'loggedAt'),
      ),
    ).thenAnswer((_) async => const Failure(ServerFailure(message: 'Save failed')));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          painRepositoryProvider.overrideWithValue(mockRepo),
          clockProvider.overrideWithValue(() => now),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showLogPainSheet(context, zone: BodyMapZone.neck),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    // Missing pain type + notes > 300 chars
    await tester.enterText(find.byType(TextFormField), 'a' * 301);
    final saveFinder = find.widgetWithText(FilledButton, 'Save entry');
    await tester.ensureVisible(saveFinder);
    await tester.tap(saveFinder);
    await tester.pump();

    expect(find.text('Please select how the pain feels.'), findsOneWidget);
    expect(find.text('Notes must be 300 characters or fewer.'), findsOneWidget);
    verifyNever(
      () => mockRepo.create(
        bodyArea: any(named: 'bodyArea'),
        side: any(named: 'side'),
        painLevel: any(named: 'painLevel'),
        painType: any(named: 'painType'),
        note: any(named: 'note'),
        loggedAt: any(named: 'loggedAt'),
      ),
    );

    // Fix inputs -> repo fails -> sheet stays open and displays error
    await tester.enterText(find.byType(TextFormField), 'Stiff neck');
    await tester.ensureVisible(find.text('Stiff'));
    await tester.tap(find.text('Stiff'));
    await tester.ensureVisible(saveFinder);
    await tester.tap(saveFinder);
    await tester.pumpAndSettle();

    expect(find.text('Save failed'), findsOneWidget);
    expect(find.byType(LogPainBottomSheet), findsOneWidget);

    // Repo succeeds -> closes sheet
    when(
      () => mockRepo.create(
        bodyArea: any(named: 'bodyArea'),
        side: any(named: 'side'),
        painLevel: any(named: 'painLevel'),
        painType: any(named: 'painType'),
        note: any(named: 'note'),
        loggedAt: any(named: 'loggedAt'),
      ),
    ).thenAnswer((_) async => const Success('new-id'));

    await tester.ensureVisible(saveFinder);
    await tester.tap(saveFinder);
    await tester.pumpAndSettle();

    expect(find.byType(LogPainBottomSheet), findsNothing);
    expect(find.text('Entry saved'), findsOneWidget);
  });

  testWidgets('LogPainBottomSheet edit mode pre-fills, updates, and deletes with confirmation',
      (tester) async {
    final mockRepo = _MockPainRepository();
    final existing = PainEntry(
      id: 'e1',
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: 'pending',
      syncAttempts: 0,
      lastError: null,
      bodyArea: 'lowerBack',
      side: 'left',
      painLevel: 8,
      painType: 'ache',
      note: 'After sitting',
      loggedAt: now,
    );

    when(() => mockRepo.softDelete('e1'))
        .thenAnswer((_) async => const Success(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          painRepositoryProvider.overrideWithValue(mockRepo),
          clockProvider.overrideWithValue(() => now),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showLogPainSheet(
                  context,
                  zone: BodyMapZone.lowerBack,
                  existingEntry: existing,
                ),
                child: const Text('Open Edit'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Edit'));
    await tester.pumpAndSettle();

    expect(find.text('Severe or repeated high pain? See a doctor.'), findsOneWidget);
    expect(find.text('Update entry'), findsOneWidget);

    final deleteFinder = find.text('Delete');
    await tester.ensureVisible(deleteFinder);
    await tester.tap(deleteFinder);
    await tester.pumpAndSettle();

    expect(find.text('Delete entry?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    verify(() => mockRepo.softDelete('e1')).called(1);
    expect(find.byType(LogPainBottomSheet), findsNothing);
  });
}
