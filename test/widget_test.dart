import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:suvamove/app/suva_move_app.dart';
import 'package:suvamove/presentation/auth/login_screen.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('SuvaMoveApp boots to the LoginScreen placeholder', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: SuvaMoveApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.text('Sign In — Coming Soon'), findsOneWidget);
  });
}
