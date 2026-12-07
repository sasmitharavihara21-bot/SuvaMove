import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';

void main() {
  group('Result', () {
    test('Success exposes value, isSuccess, getOrNull, map, flatMap, fold', () {
      const result = Success<int>(10);

      expect(result.isSuccess, isTrue);
      expect(result.isFailure, isFalse);
      expect(result.getOrNull(), 10);

      final mapped = result.map((v) => v * 2);
      expect(mapped, const Success<int>(20));

      final chained = result.flatMap((v) => Success<String>('v=$v'));
      expect(chained, const Success<String>('v=10'));

      final folded = result.fold(
        onSuccess: (v) => 'ok:$v',
        onFailure: (f) => 'err:${f.message}',
      );
      expect(folded, 'ok:10');
    });

    test('Failure preserves AppFailure across map, flatMap, fold', () {
      const failure = NetworkFailure();
      const result = Failure<int>(failure);

      expect(result.isSuccess, isFalse);
      expect(result.isFailure, isTrue);
      expect(result.getOrNull(), isNull);

      final mapped = result.map((v) => v * 2);
      expect(mapped, const Failure<int>(failure));

      final chained = result.flatMap((v) => Success<String>('v=$v'));
      expect(chained, const Failure<String>(failure));

      final folded = result.fold(
        onSuccess: (v) => 'ok:$v',
        onFailure: (f) => 'err:${f.runtimeType}',
      );
      expect(folded, 'err:NetworkFailure');
    });
  });
}
