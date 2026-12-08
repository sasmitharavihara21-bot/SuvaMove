import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/data/repositories/break_repository.dart';
import 'package:suvamove/data/repositories/exercise_repository.dart';
import 'package:suvamove/data/repositories/favourite_repository.dart';
import 'package:suvamove/data/repositories/pain_repository.dart';
import 'package:suvamove/data/repositories/profile_repository.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/data/repositories/session_repository.dart';
import 'package:suvamove/data/repositories/sync_requester.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/database_provider.dart';
import 'package:suvamove/providers/sync_providers.dart';
import 'package:uuid/uuid.dart';

/// Provides a [Uuid] generator.
final uuidProvider = Provider<Uuid>((_) => const Uuid());

/// Provides a UTC clock function.
final clockProvider = Provider<DateTime Function()>((_) => () => DateTime.now().toUtc());

/// Provides [SyncRequester] backed by [SyncService] with a 2 s debounce.
final syncRequesterProvider = Provider<SyncRequester>((ref) {
  final requester = DebouncedSyncRequester(ref.watch(syncServiceProvider));
  ref.onDispose(requester.dispose);
  return requester;
});

/// Provides [PainRepository].
final painRepositoryProvider = Provider<PainRepository>((ref) {
  return PainRepository(
    painDao: ref.watch(appDatabaseProvider).painDao,
    getCurrentUserId: () => ref.watch(currentUserProvider)?.uid,
    uuid: ref.watch(uuidProvider),
    clock: ref.watch(clockProvider),
    syncRequester: ref.watch(syncRequesterProvider),
  );
});

/// Provides [ExerciseRepository].
final exerciseRepositoryProvider = Provider<ExerciseRepository>((ref) {
  return ExerciseRepository(
    exerciseDao: ref.watch(appDatabaseProvider).exerciseDao,
  );
});

/// Provides [RoutineRepository].
final routineRepositoryProvider = Provider<RoutineRepository>((ref) {
  return RoutineRepository(
    db: ref.watch(appDatabaseProvider),
    getCurrentUserId: () => ref.watch(currentUserProvider)?.uid,
    uuid: ref.watch(uuidProvider),
    clock: ref.watch(clockProvider),
    syncRequester: ref.watch(syncRequesterProvider),
  );
});

/// Provides [BreakRepository].
final breakRepositoryProvider = Provider<BreakRepository>((ref) {
  return BreakRepository(
    breakDao: ref.watch(appDatabaseProvider).breakDao,
    getCurrentUserId: () => ref.watch(currentUserProvider)?.uid,
    uuid: ref.watch(uuidProvider),
    clock: ref.watch(clockProvider),
    syncRequester: ref.watch(syncRequesterProvider),
  );
});

/// Provides [SessionRepository].
final sessionRepositoryProvider = Provider<SessionRepository>((ref) {
  return SessionRepository(
    sessionDao: ref.watch(appDatabaseProvider).sessionDao,
    getCurrentUserId: () => ref.watch(currentUserProvider)?.uid,
    uuid: ref.watch(uuidProvider),
    clock: ref.watch(clockProvider),
    syncRequester: ref.watch(syncRequesterProvider),
  );
});

/// Provides [FavouriteRepository].
final favouriteRepositoryProvider = Provider<FavouriteRepository>((ref) {
  return FavouriteRepository(
    favouriteDao: ref.watch(appDatabaseProvider).favouriteDao,
    getCurrentUserId: () => ref.watch(currentUserProvider)?.uid,
    uuid: ref.watch(uuidProvider),
    clock: ref.watch(clockProvider),
    syncRequester: ref.watch(syncRequesterProvider),
  );
});

/// Provides [ProfileRepository].
final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository(
    profileDao: ref.watch(appDatabaseProvider).profileDao,
    authRepository: ref.watch(authRepositoryProvider),
    getCurrentUserId: () => ref.watch(currentUserProvider)?.uid,
    syncRequester: ref.watch(syncRequesterProvider),
  );
});
