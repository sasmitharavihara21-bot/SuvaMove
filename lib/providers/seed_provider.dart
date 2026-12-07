import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/utils/app_logger.dart';
import 'package:suvamove/data/local/seed_service.dart';
import 'package:suvamove/providers/database_provider.dart';

/// Runs [SeedService] once at startup to populate exercises and preset routines.
final seedProvider = FutureProvider<Result<SeedSummary>>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  final result = await SeedService(db).seed();
  result.fold(
    onSuccess: (summary) => AppLogger.info('Database seeded: $summary'),
    onFailure: (failure) => AppLogger.error('Database seed failed: $failure'),
  );
  return result;
});
