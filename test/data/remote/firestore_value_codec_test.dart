import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/data/remote/firestore_value_codec.dart';

void main() {
  group('FirestoreValueCodec', () {
    test('round trips all supported types including nested maps/arrays and large ints',
        () {
      final now = DateTime.utc(2026, 6, 15, 14, 30, 5, 123);
      final input = <String, dynamic>{
        'str': 'neck_chin_tuck',
        'intVal': 42,
        'largeInt': 9007199254740993,
        'doubleVal': 3.14159,
        'boolVal': true,
        'nullVal': null,
        'timestamp': now,
        'list': ['a', 1, false, null, {'inner': 'x'}],
        'emptyList': <dynamic>[],
        'map': {
          'nestedStr': 'ok',
          'nestedTime': now,
          'emptyMap': <String, dynamic>{},
        },
      };

      final encoded = FirestoreValueCodec.encodeFields(input);
      final fields = encoded['fields'] as Map<String, dynamic>;

      expect(fields['intVal'], {'integerValue': '42'});
      expect(fields['largeInt'], {'integerValue': '9007199254740993'});
      expect(fields['nullVal'], {'nullValue': null});
      expect(fields['timestamp'], {'timestampValue': now.toIso8601String()});

      final decoded = FirestoreValueCodec.decodeFields(encoded);
      expect(decoded['str'], 'neck_chin_tuck');
      expect(decoded['intVal'], 42);
      expect(decoded['largeInt'], 9007199254740993);
      expect(decoded['doubleVal'], 3.14159);
      expect(decoded['boolVal'], true);
      expect(decoded['nullVal'], isNull);
      expect(decoded['timestamp'], now);
      expect(decoded['list'], ['a', 1, false, null, {'inner': 'x'}]);
      expect(decoded['emptyList'], isEmpty);
      expect((decoded['map'] as Map)['nestedStr'], 'ok');
      expect((decoded['map'] as Map)['nestedTime'], now);
      expect((decoded['map'] as Map)['emptyMap'], isEmpty);
    });

    test('extractDocumentId returns trailing segment of resource name', () {
      expect(
        FirestoreValueCodec.extractDocumentId(
          'projects/suvamove/databases/(default)/documents/users/u1/pain_entries/p1',
        ),
        'p1',
      );
      expect(FirestoreValueCodec.extractDocumentId(''), '');
    });
  });
}
