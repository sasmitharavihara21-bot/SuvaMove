import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/data/remote/firestore_rest_client.dart';
import 'package:suvamove/data/remote/sources/break_schedule_remote_source.dart';
import 'package:suvamove/data/remote/sources/favourite_remote_source.dart';
import 'package:suvamove/data/remote/sources/pain_entry_remote_source.dart';
import 'package:suvamove/data/remote/sources/profile_remote_source.dart';
import 'package:suvamove/data/remote/sources/routine_item_remote_source.dart';
import 'package:suvamove/data/remote/sources/routine_remote_source.dart';
import 'package:suvamove/data/remote/sources/session_log_remote_source.dart';
import 'package:suvamove/firebase_options.dart';
import 'package:suvamove/providers/auth_provider.dart';

/// Provides the configured [Dio] instance with 15 s timeouts.
final dioProvider = Provider<Dio>((ref) {
  final projectId = DefaultFirebaseOptions.currentPlatform.projectId;
  return FirestoreRestClient.createDefaultDio(
    baseUrl: FirestoreRestClient.buildBaseUrl(projectId),
  );
});

/// Provides the [FirestoreRestClient] configured for the current Firebase project.
final firestoreRestClientProvider = Provider<FirestoreRestClient>((ref) {
  final projectId = DefaultFirebaseOptions.currentPlatform.projectId;
  return FirestoreRestClient(
    authDataSource: ref.watch(authDataSourceProvider),
    baseUrl: FirestoreRestClient.buildBaseUrl(projectId),
    dio: ref.watch(dioProvider),
  );
});

String _requireUid(Ref ref) {
  final uid = ref.watch(currentUserProvider)?.uid;
  if (uid == null || uid.isEmpty) {
    throw const UnauthorizedFailure(
      message: 'You must be signed in to access cloud data.',
    );
  }
  return uid;
}

/// Provides [PainEntryRemoteSource] for the signed-in user.
final painEntryRemoteSourceProvider = Provider<PainEntryRemoteSource>((ref) {
  return PainEntryRemoteSource(
    client: ref.watch(firestoreRestClientProvider),
    uid: _requireUid(ref),
  );
});

/// Provides [RoutineRemoteSource] for the signed-in user.
final routineRemoteSourceProvider = Provider<RoutineRemoteSource>((ref) {
  return RoutineRemoteSource(
    client: ref.watch(firestoreRestClientProvider),
    uid: _requireUid(ref),
  );
});

/// Provides [RoutineItemRemoteSource] for the signed-in user.
final routineItemRemoteSourceProvider =
    Provider<RoutineItemRemoteSource>((ref) {
  return RoutineItemRemoteSource(
    client: ref.watch(firestoreRestClientProvider),
    uid: _requireUid(ref),
  );
});

/// Provides [BreakScheduleRemoteSource] for the signed-in user.
final breakScheduleRemoteSourceProvider =
    Provider<BreakScheduleRemoteSource>((ref) {
  return BreakScheduleRemoteSource(
    client: ref.watch(firestoreRestClientProvider),
    uid: _requireUid(ref),
  );
});

/// Provides [SessionLogRemoteSource] for the signed-in user.
final sessionLogRemoteSourceProvider = Provider<SessionLogRemoteSource>((ref) {
  return SessionLogRemoteSource(
    client: ref.watch(firestoreRestClientProvider),
    uid: _requireUid(ref),
  );
});

/// Provides [FavouriteRemoteSource] for the signed-in user.
final favouriteRemoteSourceProvider = Provider<FavouriteRemoteSource>((ref) {
  return FavouriteRemoteSource(
    client: ref.watch(firestoreRestClientProvider),
    uid: _requireUid(ref),
  );
});

/// Provides [ProfileRemoteSource] for the signed-in user.
final profileRemoteSourceProvider = Provider<ProfileRemoteSource>((ref) {
  return ProfileRemoteSource(
    client: ref.watch(firestoreRestClientProvider),
    uid: _requireUid(ref),
  );
});
