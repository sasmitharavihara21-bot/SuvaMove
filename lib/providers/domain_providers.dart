import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/domain/services/break_scheduler.dart';
import 'package:suvamove/domain/services/insights_summary_service.dart';
import 'package:suvamove/domain/services/pain_trend_service.dart';
import 'package:suvamove/domain/services/recommendation_service.dart';
import 'package:suvamove/domain/services/routine_duration_calculator.dart';
import 'package:suvamove/domain/services/safety_service.dart';
import 'package:suvamove/domain/services/session_impact_service.dart';

/// Provides [PainTrendService].
final painTrendServiceProvider = Provider<PainTrendService>(
  (_) => const PainTrendService(),
);

/// Provides [SessionImpactService].
final sessionImpactServiceProvider = Provider<SessionImpactService>(
  (_) => const SessionImpactService(),
);

/// Provides [RecommendationService].
final recommendationServiceProvider = Provider<RecommendationService>(
  (_) => const RecommendationService(),
);

/// Provides [SafetyService].
final safetyServiceProvider = Provider<SafetyService>(
  (_) => const SafetyService(),
);

/// Provides [RoutineDurationCalculator].
final routineDurationCalculatorProvider = Provider<RoutineDurationCalculator>(
  (_) => const RoutineDurationCalculator(),
);

/// Provides [BreakScheduler].
final breakSchedulerProvider = Provider<BreakScheduler>(
  (_) => const BreakScheduler(),
);

/// Provides [InsightsSummaryService].
final insightsSummaryServiceProvider = Provider<InsightsSummaryService>(
  (ref) => InsightsSummaryService(
    painTrendService: ref.watch(painTrendServiceProvider),
    sessionImpactService: ref.watch(sessionImpactServiceProvider),
    breakScheduler: ref.watch(breakSchedulerProvider),
  ),
);
