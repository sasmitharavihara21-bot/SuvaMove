import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/repositories/auth_repository.dart';
import 'package:suvamove/presentation/auth/login_screen.dart';
import 'package:suvamove/presentation/auth/register_screen.dart';
import 'package:suvamove/providers/auth_provider.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('LoginScreen', () {
    testWidgets('shows inline validation on empty submit', (tester) async {
      final mockRepo = _MockAuthRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authRepositoryProvider.overrideWithValue(mockRepo)],
          child: MaterialApp(
            theme: SuvaTheme.light(),
            home: const LoginScreen(),
          ),
        ),
      );

      final loginFinder = find.widgetWithText(FilledButton, 'Log in');
      await tester.ensureVisible(loginFinder);
      await tester.tap(loginFinder);
      await tester.pump();

      expect(find.text('Email is required.'), findsOneWidget);
      expect(find.text('Password is required.'), findsOneWidget);
      verifyNever(
        () => mockRepo.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      );
    });

    testWidgets('disables button while loading and shows inline error banner on failure',
        (tester) async {
      final mockRepo = _MockAuthRepository();
      final completer = Completer<Result<AuthUser>>();
      when(
        () => mockRepo.signIn(
          email: 'alex@suvamove.app',
          password: 'MoveSafe1',
        ),
      ).thenAnswer((_) => completer.future);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [authRepositoryProvider.overrideWithValue(mockRepo)],
          child: MaterialApp(
            theme: SuvaTheme.light(),
            home: const LoginScreen(),
          ),
        ),
      );

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'alex@suvamove.app',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'MoveSafe1',
      );
      final loginFinder = find.widgetWithText(FilledButton, 'Log in');
      await tester.ensureVisible(loginFinder);
      await tester.tap(loginFinder);
      await tester.pump();

      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      completer.complete(
        const Failure(
          UnauthorizedFailure(message: 'Incorrect password. Please try again.'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Incorrect password. Please try again.'),
        findsOneWidget,
      );
    });
  });

  group('RegisterScreen', () {
    testWidgets('requires name, email, password, and disclaimer checkbox',
        (tester) async {
      final mockRepo = _MockAuthRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authRepositoryProvider.overrideWithValue(mockRepo)],
          child: MaterialApp(
            theme: SuvaTheme.light(),
            home: const RegisterScreen(),
          ),
        ),
      );

      final createFinder = find.widgetWithText(FilledButton, 'Create account');
      await tester.ensureVisible(createFinder);
      await tester.tap(createFinder);
      await tester.pump();

      expect(find.text('Name is required.'), findsOneWidget);
      expect(find.text('Email is required.'), findsOneWidget);
      expect(find.text('Password is required.'), findsOneWidget);
      expect(
        find.text('Please confirm you understand this app is not medical advice.'),
        findsOneWidget,
      );
    });
  });
}
