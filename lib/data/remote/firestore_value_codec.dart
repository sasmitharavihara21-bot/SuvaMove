/// Converts Dart maps and values to and from Firestore REST API typed JSON.
abstract final class FirestoreValueCodec {
  /// Encodes a Dart [data] map into a Firestore document `{"fields": ...}` payload.
  static Map<String, dynamic> encodeFields(Map<String, dynamic> data) {
    return {
      'fields': {
        for (final entry in data.entries) entry.key: encodeValue(entry.value),
      },
    };
  }

  /// Decodes a Firestore document JSON object (containing `"fields"`) into a Dart map.
  static Map<String, dynamic> decodeFields(Map<String, dynamic> document) {
    final rawFields = document['fields'];
    if (rawFields is! Map<String, dynamic>) {
      return <String, dynamic>{};
    }
    return {
      for (final entry in rawFields.entries)
        entry.key: decodeValue(entry.value as Map<String, dynamic>),
    };
  }

  /// Extracts the trailing document ID from a Firestore resource `"name"` path.
  static String extractDocumentId(String name) {
    if (name.isEmpty) return '';
    return name.split('/').last;
  }

  /// Encodes a single Dart [value] into a Firestore typed value map.
  static Map<String, dynamic> encodeValue(dynamic value) {
    if (value == null) {
      return <String, dynamic>{'nullValue': null};
    }
    if (value is bool) {
      return <String, dynamic>{'booleanValue': value};
    }
    if (value is int) {
      return <String, dynamic>{'integerValue': value.toString()};
    }
    if (value is double) {
      return <String, dynamic>{'doubleValue': value};
    }
    if (value is DateTime) {
      return <String, dynamic>{
        'timestampValue': value.toUtc().toIso8601String(),
      };
    }
    if (value is String) {
      return <String, dynamic>{'stringValue': value};
    }
    if (value is List) {
      return <String, dynamic>{
        'arrayValue': {
          'values': value.map(encodeValue).toList(),
        },
      };
    }
    if (value is Map<String, dynamic>) {
      return <String, dynamic>{
        'mapValue': {
          'fields': {
            for (final entry in value.entries)
              entry.key: encodeValue(entry.value),
          },
        },
      };
    }
    throw FormatException('Unsupported Firestore value type: ${value.runtimeType}');
  }

  /// Decodes a Firestore typed value map into its corresponding Dart value.
  static dynamic decodeValue(Map<String, dynamic> typedValue) {
    if (typedValue.containsKey('nullValue')) {
      return null;
    }
    if (typedValue.containsKey('booleanValue')) {
      return typedValue['booleanValue'] as bool;
    }
    if (typedValue.containsKey('integerValue')) {
      return int.parse(typedValue['integerValue'].toString());
    }
    if (typedValue.containsKey('doubleValue')) {
      return (typedValue['doubleValue'] as num).toDouble();
    }
    if (typedValue.containsKey('timestampValue')) {
      return DateTime.parse(typedValue['timestampValue'] as String).toUtc();
    }
    if (typedValue.containsKey('stringValue')) {
      return typedValue['stringValue'] as String;
    }
    if (typedValue.containsKey('arrayValue')) {
      final arrayMap = typedValue['arrayValue'] as Map<String, dynamic>;
      final values = arrayMap['values'] as List<dynamic>?;
      if (values == null) return <dynamic>[];
      return values
          .map((item) => decodeValue(item as Map<String, dynamic>))
          .toList();
    }
    if (typedValue.containsKey('mapValue')) {
      final mapObj = typedValue['mapValue'] as Map<String, dynamic>;
      final fields = mapObj['fields'] as Map<String, dynamic>?;
      if (fields == null) return <String, dynamic>{};
      return {
        for (final entry in fields.entries)
          entry.key: decodeValue(entry.value as Map<String, dynamic>),
      };
    }
    throw FormatException('Unknown Firestore typed value: ${typedValue.keys}');
  }
}
