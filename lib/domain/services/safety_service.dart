import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/models/domain_records.dart';

/// Non-diagnostic safety advisory prompting professional medical review.
class SafetyAdvisory {
  /// Creates a [SafetyAdvisory].
  const SafetyAdvisory({
    required this.title,
    required this.message,
    required this.bodyArea,
    required this.isSevere,
  });

  /// Short advisory headline.
  final String title;

  /// Calm, non-diagnostic message suggesting seeing a doctor.
  final String message;

  /// Body area that triggered the advisory.
  final String bodyArea;

  /// `true` when triggered by a single severe entry (`>= 8`).
  final bool isSevere;
}

/// Pure-Dart service checking recent pain entries for severe or repeated high
/// pain and returning a non-diagnostic advisory to consult a doctor.
class SafetyService {
  /// Creates a [SafetyService].
  const SafetyService();

  /// Single-entry pain threshold that triggers an immediate advisory (`>= 8`).
  static const int severePainThreshold = 8;

  /// High-pain threshold for repeated-entry detection (`>= 7`).
  static const int repeatedHighThreshold = 7;

  /// Minimum count of entries `>= 7` in [windowDays] for the same area.
  static const int repeatedCountThreshold = 3;

  /// Lookback window in days for repeated high pain checks.
  static const int windowDays = 7;

  /// Evaluates [entries] within [windowDays] ending at [now].
  /// Returns `null` when no threshold is exceeded.
  SafetyAdvisory? evaluate(
    List<PainRecord> entries, {
    required DateTime now,
  }) {
    final endUtc = now.toUtc();
    final startUtc = endUtc.subtract(const Duration(days: windowDays));

    final recent = entries.where((e) {
      final t = e.loggedAt.toUtc();
      return !t.isBefore(startUtc) && !t.isAfter(endUtc);
    }).toList()
      ..sort((a, b) => b.loggedAt.compareTo(a.loggedAt));

    for (final entry in recent) {
      if (entry.painLevel >= severePainThreshold) {
        final areaLabel = BodyArea.fromString(entry.bodyArea).label.toLowerCase();
        return SafetyAdvisory(
          title: 'Consider checking in with a doctor',
          message:
              'You logged strong $areaLabel discomfort (${entry.painLevel}/10). '
              'Rest, avoid movements that cause sharp pain, and consider seeing a doctor or qualified clinician for advice.',
          bodyArea: entry.bodyArea,
          isSevere: true,
        );
      }
    }

    final highCountsByArea = <String, int>{};
    for (final entry in recent) {
      if (entry.painLevel >= repeatedHighThreshold) {
        highCountsByArea[entry.bodyArea] =
            (highCountsByArea[entry.bodyArea] ?? 0) + 1;
      }
    }

    for (final item in highCountsByArea.entries) {
      if (item.value >= repeatedCountThreshold) {
        final areaLabel = BodyArea.fromString(item.key).label.toLowerCase();
        return SafetyAdvisory(
          title: 'Repeated high discomfort noted',
          message:
              'You have logged $areaLabel discomfort at 7/10 or higher ${item.value} times in the past 7 days. '
              'Please take it easy and consider seeing a doctor or physiotherapist to rule out underlying issues.',
          bodyArea: item.key,
          isSevere: false,
        );
      }
    }

    return null;
  }
}
