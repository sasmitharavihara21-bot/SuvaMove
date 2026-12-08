import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/widgets/suva_pain_slider.dart';

void main() {
  testWidgets('SuvaPainSlider updates via buttons/drag and shows labels',
      (tester) async {
    var current = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: SuvaTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return SuvaPainSlider(
                value: current,
                onChanged: (v) => setState(() => current = v),
              );
            },
          ),
        ),
      ),
    );

    expect(find.text('0 / 10 · No pain'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Increase pain level'));
    await tester.pump();
    expect(current, 1);

    // Tap increase twice more to reach 3 (Mild).
    await tester.tap(find.bySemanticsLabel('Increase pain level'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Increase pain level'));
    await tester.pump();
    expect(find.text('3 / 10 · Mild'), findsOneWidget);

    // Tap increase to reach 4 (Moderate).
    await tester.tap(find.bySemanticsLabel('Increase pain level'));
    await tester.pump();
    expect(find.text('4 / 10 · Moderate'), findsOneWidget);

    // Drag slider to right end -> 10 (Strong).
    await tester.drag(find.byType(Slider), const Offset(300, 0));
    await tester.pump();
    expect(current, 10);
    expect(find.text('10 / 10 · Strong'), findsOneWidget);

    // Decrease to 7 (Strong), then 6 (Moderate).
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.bySemanticsLabel('Decrease pain level'));
      await tester.pump();
    }
    expect(find.text('7 / 10 · Strong'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Decrease pain level'));
    await tester.pump();
    expect(find.text('6 / 10 · Moderate'), findsOneWidget);
  });
}
