import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/data/local/app_database.dart';

/// Provides the singleton [AppDatabase] instance and closes it on disposal.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});
