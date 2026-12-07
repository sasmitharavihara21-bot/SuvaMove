import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:suvamove/app/suva_move_app.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/presentation/auth/login_screen.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/database_provider.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('SuvaMoveApp boots to LoginScreen when unauthenticated',
      (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authStateProvider.overrideWith((ref) => Stream.value(null)),
          userProfileProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: const SuvaMoveApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('SuvaMove'), findsOneWidget);
    expect(find.text('Move without pain.'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
  });
}
