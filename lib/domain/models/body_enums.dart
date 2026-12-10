import 'dart:convert';

/// Primary body areas supported by the exercise library and pain tracker.
enum BodyArea {
  neck('Neck'),
  shoulders('Shoulders'),
  upperBack('Upper back'),
  lowerBack('Lower back'),
  wrists('Wrists'),
  legs('Legs');

  const BodyArea(this.label);

  /// User-facing display label.
  final String label;

  /// Parses a stored string into a [BodyArea], defaulting to [neck].
  static BodyArea fromString(String raw) {
    for (final value in BodyArea.values) {
      if (value.name == raw) return value;
    }
    return BodyArea.neck;
  }
}

/// Interactive body-map zones, including finer regions that map to a
/// primary [BodyArea] in the exercise library.
enum BodyMapZone {
  neck('Neck', BodyArea.neck),
  shoulders('Shoulders', BodyArea.shoulders),
  chest('Chest', BodyArea.shoulders),
  upperBack('Upper back', BodyArea.upperBack),
  lowerBack('Lower back', BodyArea.lowerBack),
  hips('Hips', BodyArea.lowerBack),
  wrists('Wrists', BodyArea.wrists),
  knees('Knees', BodyArea.legs),
  ankles('Ankles', BodyArea.legs),
  legs('Legs', BodyArea.legs);

  const BodyMapZone(this.label, this.libraryArea);

  /// User-facing display label.
  final String label;

  /// Corresponding primary [BodyArea] in the exercise library.
  final BodyArea libraryArea;
}

/// Affected side of the body for a pain entry.
enum BodySide {
  left('Left'),
  right('Right'),
  both('Both'),
  none('Center / General');

  const BodySide(this.label);

  /// User-facing display label.
  final String label;

  /// Parses a stored string into a [BodySide], defaulting to [both].
  static BodySide fromString(String raw) {
    for (final value in BodySide.values) {
      if (value.name == raw) return value;
    }
    return BodySide.both;
  }
}

/// Sensation type recorded in a pain check-in.
enum PainType {
  stiff('Stiff'),
  sharp('Sharp'),
  ache('Ache'),
  tingling('Tingling'),
  burning('Burning');

  const PainType(this.label);

  /// User-facing display label.
  final String label;

  /// Parses a stored string into a [PainType], defaulting to [stiff].
  static PainType fromString(String raw) {
    for (final value in PainType.values) {
      if (value.name == raw) return value;
    }
    return PainType.stiff;
  }
}

/// Difficulty level for exercises and routines.
enum Difficulty {
  beginner('Beginner'),
  gentle('Gentle'),
  moderate('Moderate');

  const Difficulty(this.label);

  /// User-facing display label.
  final String label;

  /// Parses a stored string into a [Difficulty], defaulting to [beginner].
  static Difficulty fromString(String raw) {
    for (final value in Difficulty.values) {
      if (value.name == raw) return value;
    }
    return Difficulty.beginner;
  }
}

/// User's primary daily work or activity style.
enum WorkType {
  desk('Desk worker'),
  student('Student'),
  driver('Driver'),
  other('Other');

  const WorkType(this.label);

  /// User-facing display label.
  final String label;

  /// Parses a stored string into a [WorkType], defaulting to [desk].
  static WorkType fromString(String raw) {
    for (final value in WorkType.values) {
      if (value.name == raw) return value;
    }
    return WorkType.desk;
  }
}

/// Optional trigger tags attached to a pain check-in (max 3 per entry).
enum PainTrigger {
  longSitting('long_sitting', 'Long sitting'),
  longDrive('long_drive', 'Long drive'),
  workout('workout', 'Workout'),
  poorSleep('poor_sleep', 'Poor sleep'),
  carryingLoad('carrying_load', 'Carrying a load'),
  stress('stress', 'Stress'),
  screenTime('screen_time', 'Screen time'),
  coldOrAc('cold_or_ac', 'Cold or AC');

  const PainTrigger(this.key, this.label);

  /// Maximum number of trigger tags allowed on a single pain entry.
  static const int maxPerEntry = 3;

  /// Canonical storage key persisted in Drift and Firestore.
  final String key;

  /// User-facing chip label.
  final String label;

  /// Parses [raw] by [key] or enum [name], returning `null` if unknown.
  static PainTrigger? tryParse(String raw) {
    final trimmed = raw.trim();
    for (final value in PainTrigger.values) {
      if (value.key == trimmed || value.name == trimmed) return value;
    }
    return null;
  }

  /// Decodes a stored JSON array string into known, deduplicated [PainTrigger]
  /// keys (capped at [maxPerEntry]).
  static List<String> decodeJsonList(String? rawJson) {
    if (rawJson == null || rawJson.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! List) return const [];
      final keys = <String>[];
      for (final item in decoded) {
        if (item is! String) continue;
        final trigger = tryParse(item);
        if (trigger != null && !keys.contains(trigger.key)) {
          keys.add(trigger.key);
          if (keys.length >= maxPerEntry) break;
        }
      }
      return keys;
    } catch (_) {
      return const [];
    }
  }

  /// Encodes [keys] as a JSON array string, or `null` when empty.
  static String? encodeJsonList(List<String> keys) {
    if (keys.isEmpty) return null;
    return jsonEncode(keys);
  }
}
