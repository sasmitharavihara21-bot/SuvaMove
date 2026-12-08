import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/domain/models/routine_draft.dart';
import 'package:suvamove/domain/services/routine_draft_validator.dart';

void main() {
  DraftItem makeItem(String key, {int seconds = 30}) {
    return DraftItem(
      exerciseId: 'ex_$key',
      name: 'Exercise $key',
      illustrationKey: 'ex_$key',
      durationSeconds: seconds,
      localKey: key,
    );
  }

  group('RoutineDraft', () {
    test('reorder, moveUp/moveDown bounds, add/remove, totalSeconds, and 20-item limit',
        () {
      var draft = const RoutineDraft(
        name: 'Neck',
        targetArea: 'neck',
        level: 'gentle',
        description: '',
        items: [],
      );

      draft = draft.addItem(makeItem('a', seconds: 60));
      draft = draft.addItem(makeItem('b', seconds: 90));
      draft = draft.addItem(makeItem('c', seconds: 30));
      expect(draft.totalSeconds, 180);
      expect(draft.formattedDuration, '3 min');

      // moveUp at 0 is no-op; moveUp at 1 swaps 0 and 1
      expect(draft.moveUp(0).items.map((e) => e.localKey), ['a', 'b', 'c']);
      draft = draft.moveUp(1);
      expect(draft.items.map((e) => e.localKey), ['b', 'a', 'c']);

      // moveDown at last is no-op; moveDown at 0 swaps 0 and 1
      expect(draft.moveDown(2).items.map((e) => e.localKey), ['b', 'a', 'c']);
      draft = draft.moveDown(0);
      expect(draft.items.map((e) => e.localKey), ['a', 'b', 'c']);

      // ReorderDrawer index convention: move 0 to 3 (end)
      draft = draft.reorder(0, 3);
      expect(draft.items.map((e) => e.localKey), ['b', 'c', 'a']);

      // Remove and insert back
      final removed = draft.items[1];
      draft = draft.removeItem(removed.localKey);
      expect(draft.items.map((e) => e.localKey), ['b', 'a']);
      draft = draft.insertItem(1, removed);
      expect(draft.items.map((e) => e.localKey), ['b', 'c', 'a']);

      // 20-exercise limit
      var full = draft;
      for (var i = 0; i < 25; i++) {
        full = full.addItem(makeItem('x$i'));
      }
      expect(full.items, hasLength(RoutineDraft.maxItems));
      expect(full.canAddMore, isFalse);
    });
  });

  group('RoutineDraftValidator', () {
    const validator = RoutineDraftValidator();

    test('validates name boundaries, duplicates, durations, item count, and 60-min cap',
        () {
      final validDraft = RoutineDraft(
        name: 'AB',
        targetArea: 'neck',
        level: 'gentle',
        description: '',
        items: [makeItem('a', seconds: 5)],
      );
      expect(
        validator.validate(validDraft, existingUserRoutineNames: const ['Other']),
        isEmpty,
      );

      // Name boundaries: 1 char, 41 chars, 40 chars, duplicate case-insensitive
      expect(
        validator.validate(
          validDraft.copyWith(name: 'A'),
          existingUserRoutineNames: const [],
        ).containsKey('name'),
        isTrue,
      );
      expect(
        validator.validate(
          validDraft.copyWith(name: 'A' * 41),
          existingUserRoutineNames: const [],
        ).containsKey('name'),
        isTrue,
      );
      expect(
        validator.validate(
          validDraft.copyWith(name: 'A' * 40),
          existingUserRoutineNames: const [],
        ),
        isEmpty,
      );
      expect(
        validator.validate(
          validDraft.copyWith(name: 'my flow'),
          existingUserRoutineNames: const ['My Flow'],
        ).containsKey('name'),
        isTrue,
      );

      // Duration boundaries: 4, 601, 600
      expect(
        validator.validate(
          validDraft.copyWith(items: [makeItem('a', seconds: 4)]),
          existingUserRoutineNames: const [],
        ).containsKey('items'),
        isTrue,
      );
      expect(
        validator.validate(
          validDraft.copyWith(items: [makeItem('a', seconds: 601)]),
          existingUserRoutineNames: const [],
        ).containsKey('items'),
        isTrue,
      );
      expect(
        validator.validate(
          validDraft.copyWith(items: [makeItem('a', seconds: 600)]),
          existingUserRoutineNames: const [],
        ),
        isEmpty,
      );

      // 0 exercises
      expect(
        validator.validate(
          validDraft.copyWith(items: const []),
          existingUserRoutineNames: const [],
        ).containsKey('items'),
        isTrue,
      );

      // > 60 minutes total (7 * 600 = 4200s > 3600s)
      final over60 = List.generate(7, (i) => makeItem('i$i', seconds: 600));
      expect(
        validator.validate(
          validDraft.copyWith(items: over60),
          existingUserRoutineNames: const [],
        )['items'],
        contains('60 minutes'),
      );
    });
  });
}
