import 'package:suvamove/domain/services/routine_duration_calculator.dart';

/// A single exercise step in an in-progress [RoutineDraft].
class DraftItem {
  /// Creates a [DraftItem].
  const DraftItem({
    required this.exerciseId,
    required this.name,
    required this.illustrationKey,
    required this.durationSeconds,
    required this.localKey,
  });

  /// Referenced exercise ID.
  final String exerciseId;

  /// Exercise display name.
  final String name;

  /// Illustration key for thumbnail display.
  final String illustrationKey;

  /// Step duration in seconds.
  final int durationSeconds;

  /// Unique local key so repeated exercises keep distinct list identities.
  final String localKey;

  /// Returns a copy with updated fields.
  DraftItem copyWith({
    int? durationSeconds,
  }) {
    return DraftItem(
      exerciseId: exerciseId,
      name: name,
      illustrationKey: illustrationKey,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      localKey: localKey,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is DraftItem &&
            other.exerciseId == exerciseId &&
            other.durationSeconds == durationSeconds &&
            other.localKey == localKey);
  }

  @override
  int get hashCode => Object.hash(exerciseId, durationSeconds, localKey);
}

/// Immutable draft model for creating or editing a custom user routine.
class RoutineDraft {
  /// Creates a [RoutineDraft].
  const RoutineDraft({
    required this.name,
    required this.targetArea,
    required this.level,
    required this.description,
    required this.items,
  });

  /// Maximum number of exercises allowed in a routine.
  static const int maxItems = 20;

  /// Maximum total routine duration in seconds (60 minutes).
  static const int maxTotalSeconds = 3600;

  static const RoutineDurationCalculator _calculator =
      RoutineDurationCalculator();

  /// Routine name.
  final String name;

  /// Target body area key.
  final String targetArea;

  /// Difficulty level key (`beginner`, `gentle`, `moderate`).
  final String level;

  /// Optional description.
  final String description;

  /// Ordered exercise steps.
  final List<DraftItem> items;

  /// Total duration of all steps in seconds.
  int get totalSeconds =>
      _calculator.totalSeconds(items.map((e) => e.durationSeconds));

  /// Formatted total duration (e.g. `"3 min 0 s"`).
  String get formattedDuration => _calculator.formatDuration(totalSeconds);

  /// Whether another exercise can be added under the [maxItems] limit.
  bool get canAddMore => items.length < maxItems;

  /// Returns a copy with updated fields.
  RoutineDraft copyWith({
    String? name,
    String? targetArea,
    String? level,
    String? description,
    List<DraftItem>? items,
  }) {
    return RoutineDraft(
      name: name ?? this.name,
      targetArea: targetArea ?? this.targetArea,
      level: level ?? this.level,
      description: description ?? this.description,
      items: items ?? this.items,
    );
  }

  /// Reorders an item from [oldIndex] to [newIndex] (supporting
  /// `ReorderableListView` index semantics).
  RoutineDraft reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= items.length) return this;
    var target = newIndex;
    if (target > oldIndex) target -= 1;
    if (target < 0 || target >= items.length || target == oldIndex) {
      return this;
    }
    final next = List<DraftItem>.from(items);
    final moved = next.removeAt(oldIndex);
    next.insert(target, moved);
    return copyWith(items: next);
  }

  /// Moves the item at [index] one position earlier, if possible.
  RoutineDraft moveUp(int index) {
    if (index <= 0 || index >= items.length) return this;
    final next = List<DraftItem>.from(items);
    final item = next.removeAt(index);
    next.insert(index - 1, item);
    return copyWith(items: next);
  }

  /// Moves the item at [index] one position later, if possible.
  RoutineDraft moveDown(int index) {
    if (index < 0 || index >= items.length - 1) return this;
    final next = List<DraftItem>.from(items);
    final item = next.removeAt(index);
    next.insert(index + 1, item);
    return copyWith(items: next);
  }

  /// Appends [item] if [canAddMore] is `true`.
  RoutineDraft addItem(DraftItem item) {
    if (!canAddMore) return this;
    return copyWith(items: [...items, item]);
  }

  /// Inserts [item] at [index] (clamped to valid bounds, respecting [maxItems]).
  RoutineDraft insertItem(int index, DraftItem item) {
    if (!canAddMore) return this;
    final next = List<DraftItem>.from(items);
    final clamped = index.clamp(0, next.length);
    next.insert(clamped, item);
    return copyWith(items: next);
  }

  /// Removes the item matching [localKey].
  RoutineDraft removeItem(String localKey) {
    return copyWith(
      items: items.where((e) => e.localKey != localKey).toList(),
    );
  }

  /// Updates the duration of the item matching [localKey].
  RoutineDraft updateDuration(String localKey, int durationSeconds) {
    return copyWith(
      items: items
          .map(
            (e) => e.localKey == localKey
                ? e.copyWith(durationSeconds: durationSeconds)
                : e,
          )
          .toList(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! RoutineDraft) return false;
    if (other.name != name ||
        other.targetArea != targetArea ||
        other.level != level ||
        other.description != description ||
        other.items.length != items.length) {
      return false;
    }
    for (var i = 0; i < items.length; i++) {
      if (other.items[i] != items[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        name,
        targetArea,
        level,
        description,
        Object.hashAll(items),
      );
}
