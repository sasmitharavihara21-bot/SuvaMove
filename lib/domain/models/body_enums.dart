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
