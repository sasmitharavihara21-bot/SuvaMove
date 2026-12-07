import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/utils/validators.dart';

void main() {
  group('Validators', () {
    test('requiredField rejects null/blank and accepts non-empty', () {
      expect(Validators.requiredField(null), isNotNull);
      expect(Validators.requiredField('   '), isNotNull);
      expect(Validators.requiredField('hello'), isNull);
    });

    test('email validates format', () {
      expect(Validators.email(null), isNotNull);
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('not-an-email'), isNotNull);
      expect(Validators.email('user@example.com'), isNull);
      expect(Validators.email('  user.name+1@suvamove.co.uk '), isNull);
    });

    test('password requires >= 8 chars with letter and digit', () {
      expect(Validators.password(null), isNotNull);
      expect(Validators.password('Ab1'), isNotNull);
      expect(Validators.password('abcdefgh'), isNotNull);
      expect(Validators.password('12345678'), isNotNull);
      expect(Validators.password('MoveSafe1'), isNull);
    });

    test('name requires 2-50 trimmed characters', () {
      expect(Validators.name(null), isNotNull);
      expect(Validators.name('A'), isNotNull);
      expect(Validators.name('A' * 51), isNotNull);
      expect(Validators.name('An'), isNull);
      expect(Validators.name('A' * 50), isNull);
    });

    test('painLevel accepts 0-10 and rejects out of range or null', () {
      expect(Validators.painLevel(null), isNotNull);
      expect(Validators.painLevel(-1), isNotNull);
      expect(Validators.painLevel(11), isNotNull);
      expect(Validators.painLevel(0), isNull);
      expect(Validators.painLevel(5), isNull);
      expect(Validators.painLevel(10), isNull);
    });

    test('routineName requires 2-40 trimmed characters', () {
      expect(Validators.routineName(null), isNotNull);
      expect(Validators.routineName('X'), isNotNull);
      expect(Validators.routineName('X' * 41), isNotNull);
      expect(Validators.routineName('Neck Reset'), isNull);
    });

    test('exerciseDuration accepts 5-600 seconds', () {
      expect(Validators.exerciseDuration(null), isNotNull);
      expect(Validators.exerciseDuration(4), isNotNull);
      expect(Validators.exerciseDuration(601), isNotNull);
      expect(Validators.exerciseDuration(5), isNull);
      expect(Validators.exerciseDuration(600), isNull);
    });

    test('notes allows null/empty and up to 300 chars', () {
      expect(Validators.notes(null), isNull);
      expect(Validators.notes(''), isNull);
      expect(Validators.notes('Felt looser after stretching.'), isNull);
      expect(Validators.notes('a' * 300), isNull);
      expect(Validators.notes('a' * 301), isNotNull);
    });

    test('breakInterval accepts 15-240 minutes', () {
      expect(Validators.breakInterval(null), isNotNull);
      expect(Validators.breakInterval(14), isNotNull);
      expect(Validators.breakInterval(241), isNotNull);
      expect(Validators.breakInterval(15), isNull);
      expect(Validators.breakInterval(240), isNull);
    });

    test('endAfterStart enforces valid minute-of-day and end > start', () {
      expect(Validators.endAfterStart(540, 540), isNotNull);
      expect(Validators.endAfterStart(600, 540), isNotNull);
      expect(Validators.endAfterStart(-1, 540), isNotNull);
      expect(Validators.endAfterStart(540, 1440), isNotNull);
      expect(Validators.endAfterStart(540, 1020), isNull);
    });
  });
}
