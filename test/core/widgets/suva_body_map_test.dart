import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/widgets/suva_body_map/body_map_paths.dart';
import 'package:suvamove/core/widgets/suva_body_map/suva_body_map.dart';
import 'package:suvamove/domain/models/body_enums.dart';

void main() {
  testWidgets('SuvaBodyMap taps, markers, semantics, and reduced motion',
      (tester) async {
    BodyMapZone? tapped;

    Future<void> pumpMap(BodyView view, {bool disableAnimations = false}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: SuvaTheme.light(),
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: disableAnimations),
            child: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 220,
                  child: SuvaBodyMap(
                    view: view,
                    painByZone: const {
                      BodyMapZone.neck: 3,
                      BodyMapZone.lowerBack: 8,
                    },
                    selectedZone: BodyMapZone.neck,
                    onZoneTap: (z) => tapped = z,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    await pumpMap(BodyView.front);

    // Semantics exist for front zones including pain level readout.
    expect(
      find.bySemanticsLabel('Neck, pain 3 of 10'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Chest, no entry'),
      findsOneWidget,
    );

    // Tap inside front chest zone (110, 102) in the 220x342 box.
    final aspectFinder = find.descendant(
      of: find.byType(SuvaBodyMap),
      matching: find.byType(AspectRatio),
    );
    final topLeft = tester.getTopLeft(aspectFinder);
    final size = tester.getSize(aspectFinder);

    await tester.tapAt(
      topLeft + Offset(110 / 220 * size.width, 102 / 342 * size.height),
    );
    expect(tapped, BodyMapZone.chest);

    // Switch to back view with reduced motion enabled and tap lowerBack (110, 158).
    await pumpMap(BodyView.back, disableAnimations: true);
    expect(
      find.bySemanticsLabel('Lower back, pain 8 of 10'),
      findsOneWidget,
    );

    final backTopLeft = tester.getTopLeft(aspectFinder);
    final backSize = tester.getSize(aspectFinder);
    await tester.tapAt(
      backTopLeft + Offset(110 / 220 * backSize.width, 158 / 342 * backSize.height),
    );
    expect(tapped, BodyMapZone.lowerBack);
  });
}
