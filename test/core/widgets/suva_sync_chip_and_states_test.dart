import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/widgets/offline_banner.dart';
import 'package:suvamove/core/widgets/state_widgets.dart';
import 'package:suvamove/core/widgets/suva_sync_chip.dart';
import 'package:suvamove/data/sync/sync_models.dart';

void main() {
  testWidgets('SuvaSyncChip renders icon+text for all statuses and handles tap',
      (tester) async {
    var tapped = 0;

    Future<void> pumpStatus(SyncStatus status) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: SuvaTheme.light(),
          home: Scaffold(
            body: SuvaSyncChip(status: status, onTap: () => tapped++),
          ),
        ),
      );
    }

    await pumpStatus(const SyncStatus.synced(null));
    expect(find.text('Synced'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_done_outlined), findsOneWidget);

    await pumpStatus(const SyncStatus.syncing('Uploading'));
    expect(find.text('Syncing'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await pumpStatus(const SyncStatus.offline());
    expect(find.text('Offline'), findsOneWidget);

    await pumpStatus(const SyncStatus.pending(4));
    expect(find.text('Pending 4'), findsOneWidget);
    await tester.tap(find.text('Pending 4'));
    expect(tapped, 1);

    await pumpStatus(const SyncStatus.error(NetworkFailure()));
    expect(find.text('Retry sync'), findsOneWidget);
    await tester.tap(find.text('Retry sync'));
    expect(tapped, 2);
  });

  testWidgets('OfflineBanner, EmptyState, ErrorView, and showUndoSnackBar work',
      (tester) async {
    var emptyTapped = false;
    var retryTapped = false;
    var undoTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: SuvaTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => SingleChildScrollView(
              child: Column(
                children: [
                  const OfflineBanner(
                    status: SyncStatus.offline(),
                    pendingCount: 2,
                  ),
                  EmptyState(
                    icon: Icons.inbox,
                    title: 'Nothing here',
                    message: 'Add an item.',
                    actionLabel: 'Add now',
                    onAction: () => emptyTapped = true,
                  ),
                  ErrorView(
                    failure: const NetworkFailure(),
                    onRetry: () => retryTapped = true,
                  ),
                  ElevatedButton(
                    onPressed: () => showUndoSnackBar(
                      context,
                      message: 'Deleted entry',
                      onUndo: () => undoTapped = true,
                    ),
                    child: const Text('Trigger Undo'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Offline · 2 changes will sync later'), findsOneWidget);

    await tester.tap(find.text('Add now'));
    expect(emptyTapped, isTrue);

    await tester.tap(find.text('Retry'));
    expect(retryTapped, isTrue);

    await tester.ensureVisible(find.text('Trigger Undo'));
    await tester.tap(find.text('Trigger Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Deleted entry'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    expect(undoTapped, isTrue);
  });
}
