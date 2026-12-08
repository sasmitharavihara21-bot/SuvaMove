/// Lightweight pure-Dart pain entry projection for domain services.
class PainRecord {
  /// Creates a [PainRecord].
  const PainRecord({
    required this.id,
    required this.bodyArea,
    required this.painLevel,
    required this.loggedAt,
  });

  /// Unique record identifier.
  final String id;

  /// Target body area key.
  final String bodyArea;

  /// Pain intensity on a 0-10 scale.
  final int painLevel;

  /// Timestamp when the entry was logged.
  final DateTime loggedAt;
}

/// Lightweight pure-Dart session log projection for domain services.
class SessionRecord {
  /// Creates a [SessionRecord].
  const SessionRecord({
    required this.id,
    required this.routineId,
    required this.bodyArea,
    required this.startedAt,
    required this.completedAt,
    required this.painBefore,
    required this.painAfter,
    required this.exercisesCompleted,
    required this.exercisesTotal,
  });

  /// Unique session identifier.
  final String id;

  /// Optional routine ID.
  final String? routineId;

  /// Target body area key.
  final String bodyArea;

  /// Session start timestamp.
  final DateTime startedAt;

  /// Session completion timestamp, or `null` if cancelled/incomplete.
  final DateTime? completedAt;

  /// Pain level before the session (0-10).
  final int painBefore;

  /// Pain level after the session (0-10), if recorded.
  final int? painAfter;

  /// Number of completed exercises.
  final int exercisesCompleted;

  /// Total exercises in the session.
  final int exercisesTotal;
}
