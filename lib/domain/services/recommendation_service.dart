import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/models/domain_records.dart';

/// Recommended routine ID with a short user-facing explanation.
class RoutineSuggestion {
  /// Creates a [RoutineSuggestion].
  const RoutineSuggestion({
    required this.routineId,
    required this.reason,
  });

  /// Suggested routine ID.
  final String routineId;

  /// Short human-readable reason explaining the suggestion.
  final String reason;
}

/// Pure-Dart service selecting the best routine based on:
/// 1. Highest recent pain entry within the last 48 hours.
/// 2. User's work type (`desk`, `student`, `driver`, `other`).
/// 3. Time of day (morning / afternoon / evening).
/// 4. Fallback to `preset_desk_reset`.
class RecommendationService {
  /// Creates a [RecommendationService].
  const RecommendationService();

  /// Recent pain lookback window (48 hours).
  static const Duration recentPainWindow = Duration(hours: 48);

  /// Default fallback routine ID.
  static const String fallbackRoutineId = 'preset_desk_reset';

  static const Map<String, String> _areaToPreset = {
    'neck': 'preset_neck_release',
    'shoulders': 'preset_shoulder_unwind',
    'upperBack': 'preset_desk_reset',
    'lowerBack': 'preset_lower_back_relief',
    'wrists': 'preset_wrist_care',
    'legs': 'preset_leg_reset',
  };

  /// Builds a [RoutineSuggestion] for an explicitly chosen [area].
  RoutineSuggestion suggestForArea(
    String area, {
    Set<String>? availableRoutineIds,
  }) {
    final candidate = _areaToPreset[area] ?? fallbackRoutineId;
    final routineId = (availableRoutineIds == null ||
            availableRoutineIds.contains(candidate))
        ? candidate
        : fallbackRoutineId;
    final areaLabel = BodyArea.fromString(area).label.toLowerCase();
    return RoutineSuggestion(
      routineId: routineId,
      reason: 'Chosen by you for $areaLabel.',
    );
  }

  /// Suggests a routine from [recentPain], [workType], and [now].
  RoutineSuggestion suggest({
    required List<PainRecord> recentPain,
    required String? workType,
    required DateTime now,
    Set<String>? availableRoutineIds,
  }) {
    final nowUtc = now.toUtc();
    final cutoff = nowUtc.subtract(recentPainWindow);

    final within48h = recentPain.where((e) {
      final t = e.loggedAt.toUtc();
      return !t.isBefore(cutoff) && !t.isAfter(nowUtc);
    }).toList();

    if (within48h.isNotEmpty) {
      within48h.sort((a, b) {
        final cmp = b.painLevel.compareTo(a.painLevel);
        if (cmp != 0) return cmp;
        return b.loggedAt.compareTo(a.loggedAt);
      });
      final top = within48h.first;
      final candidate = _areaToPreset[top.bodyArea] ?? fallbackRoutineId;
      if (availableRoutineIds == null ||
          availableRoutineIds.contains(candidate)) {
        final areaLabel = BodyArea.fromString(top.bodyArea).label.toLowerCase();
        final isYesterday = top.loggedAt.toUtc().day != nowUtc.day;
        final when = isYesterday ? 'yesterday' : 'recently';
        return RoutineSuggestion(
          routineId: candidate,
          reason: 'Because your $areaLabel felt ${top.painLevel}/10 $when.',
        );
      }
    }

    if (workType != null && workType.isNotEmpty) {
      final workSuggestion = switch (workType) {
        'desk' => const RoutineSuggestion(
            routineId: 'preset_desk_reset',
            reason: 'Tailored for desk posture and screen breaks.',
          ),
        'student' => const RoutineSuggestion(
            routineId: 'preset_study_break',
            reason: 'A quick posture reset for study sessions.',
          ),
        'driver' => const RoutineSuggestion(
            routineId: 'preset_drivers_stretch',
            reason: 'Designed to ease stiffness after driving.',
          ),
        'other' => const RoutineSuggestion(
            routineId: 'preset_shoulder_unwind',
            reason: 'Gentle upper-body mobility for your day.',
          ),
        _ => null,
      };
      if (workSuggestion != null &&
          (availableRoutineIds == null ||
              availableRoutineIds.contains(workSuggestion.routineId))) {
        return workSuggestion;
      }
    }

    final hour = now.hour;
    final timeSuggestion = hour < 12
        ? const RoutineSuggestion(
            routineId: 'preset_neck_release',
            reason: 'A gentle morning reset for neck and shoulders.',
          )
        : hour < 18
            ? const RoutineSuggestion(
                routineId: 'preset_desk_reset',
                reason: 'A midday movement break to refresh posture.',
              )
            : const RoutineSuggestion(
                routineId: 'preset_lower_back_relief',
                reason: 'A calm evening wind-down for your lower back.',
              );

    if (availableRoutineIds == null ||
        availableRoutineIds.contains(timeSuggestion.routineId)) {
      return timeSuggestion;
    }

    return const RoutineSuggestion(
      routineId: fallbackRoutineId,
      reason: 'A balanced everyday mobility reset.',
    );
  }
}
