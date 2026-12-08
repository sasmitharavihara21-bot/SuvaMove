import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/widgets/suva_step_card.dart';

void main() {
  testWidgets('SuvaStepCard formats countdown, steps, and dark variant',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: SuvaTheme.light(),
        home: const Scaffold(
          body: SuvaStepCard(
            exerciseName: 'Chin Tuck',
            instructions: 'Glide chin back.',
            illustrationKey: 'neck_chin_tuck',
            remainingSeconds: 24,
            totalSeconds: 30,
            stepIndex: 1,
            stepCount: 4,
            darkVariant: true,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('00:24'), findsOneWidget);
    expect(find.text('Chin Tuck'), findsAtLeastNWidgets(1));
    expect(find.bySemanticsLabel('Step 2 of 4'), findsOneWidget);

    final card = tester.widget<Card>(find.byType(Card));
    expect(card.color, SuvaTheme.navy);
  });
}
