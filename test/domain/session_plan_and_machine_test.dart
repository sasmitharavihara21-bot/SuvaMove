import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/domain/models/session_plan.dart';
import 'package:suvamove/domain/services/session_machine.dart';
import 'package:suvamove/domain/services/session_plan_builder.dart';

void main() {
  SessionStep makeStep(String id, {int seconds = 30}) {
    return SessionStep(
      exerciseId: id,
      name: id,
      instructions: 'Do $id',
      illustrationKey: id,
      safetyNote: 'Stop if sharp pain.',
      durationSeconds: seconds,
    );
  }

  group('SessionPlanBuilder', () {
    const builder = SessionPlanBuilder();

    test('quickReset picks 6 unique exercises (150-210s) and falls back to related area',
        () {
      final exercises = [
        makeStep('neck_1'),
        makeStep('neck_2'),
        makeStep('upper_back_1'),
        makeStep('upper_back_2'),
        makeStep('shoulders_1'),
        makeStep('shoulders_2'),
        makeStep('legs_1'),
      ];

      final plan = builder.quickReset(area: 'neck', allExercises: exercises);
      expect(plan.title, 'Quick Reset · Neck');
      expect(plan.routineId, isNull);
      expect(plan.steps, hasLength(6));
      expect(plan.totalDurationSeconds, inInclusiveRange(150, 210));
      expect(plan.steps.map((s) => s.exerciseId).toSet(), hasLength(6));
    });

    test('fromRoutine preserves step order', () {
      final steps = [makeStep('a', seconds: 45), makeStep('b', seconds: 60)];
      final plan = builder.fromRoutine(
        routineId: 'r1',
        title: 'Custom',
        bodyArea: 'neck',
        steps: steps,
      );
      expect(plan.steps.map((s) => s.exerciseId).toList(), ['a', 'b']);
      expect(plan.totalDurationSeconds, 105);
    });
  });

  group('SessionMachine', () {
    const machine = SessionMachine();
    final plan = SessionPlan(
      title: 'Test',
      bodyArea: 'neck',
      routineId: 'r1',
      steps: [makeStep('ex1', seconds: 10), makeStep('ex2', seconds: 10)],
    );

    test('transitions preCheck -> running -> resting -> running -> completed',
        () {
      var s = machine.load(plan, defaultPain: 6);
      expect(s.phase, SessionPhase.preCheck);
      expect(s.painBefore, 6);

      s = machine.begin(s, 6);
      expect(s.phase, SessionPhase.running);
      expect(s.remainingSeconds, 10);

      // Pause/resume preserves remaining time
      s = machine.tick(s, const Duration(seconds: 4));
      expect(s.remainingSeconds, 6);
      s = machine.pause(s);
      expect(s.phase, SessionPhase.paused);
      s = machine.tick(s, const Duration(seconds: 5));
      expect(s.remainingSeconds, 6);
      s = machine.resume(s);
      expect(s.phase, SessionPhase.running);

      // Finish step 1 -> 3s resting gap
      s = machine.tick(s, const Duration(seconds: 6));
      expect(s.phase, SessionPhase.resting);
      expect(s.completedSteps, 1);
      expect(s.remainingSeconds, 3);

      // Finish rest -> step 2 running
      s = machine.tick(s, const Duration(seconds: 3));
      expect(s.phase, SessionPhase.running);
      expect(s.currentStepIndex, 1);

      // Finish step 2 -> completed
      s = machine.tick(s, const Duration(seconds: 10));
      expect(s.phase, SessionPhase.completed);
      expect(s.completedSteps, 2);
    });

    test('skipNext, previous bounds, restartStep, finish, and cancel', () {
      var s = machine.begin(machine.load(plan), 5);

      // Cannot go before step 0
      s = machine.previous(s);
      expect(s.currentStepIndex, 0);

      s = machine.skipNext(s);
      expect(s.currentStepIndex, 1);

      s = machine.tick(s, const Duration(seconds: 4));
      s = machine.restartStep(s);
      expect(s.remainingSeconds, 10);

      // Skip from last step -> completed
      final completed = machine.skipNext(s);
      expect(completed.phase, SessionPhase.completed);

      // Cancel preserves completedSteps
      final cancelled = machine.cancel(s.copyWith(completedSteps: 1));
      expect(cancelled.phase, SessionPhase.cancelled);
      expect(cancelled.completedSteps, 1);

      // Finish
      final finished = machine.finish(s);
      expect(finished.phase, SessionPhase.completed);
    });
  });
}
