import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/widgets/exercise_illustration.dart';

void main() {
  testWidgets('ExerciseIllustration shows labelled fallback when SVG is missing',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ExerciseIllustration(
            illustrationKey: 'missing_exercise_key',
            exerciseName: 'Seated Chin Tuck',
            size: 140,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.self_improvement), findsOneWidget);
    expect(find.text('Seated Chin Tuck'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Exercise illustration for Seated Chin Tuck'),
      findsOneWidget,
    );
  });
}
