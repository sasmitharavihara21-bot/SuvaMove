import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/repositories/auth_repository.dart';
import 'package:suvamove/providers/database_provider.dart';

/// Provides the [AuthDataSource] implementation.
final authDataSourceProvider = Provider<AuthDataSource>((ref) {
  return FirebaseAuthDataSource();
});

/// Provides the [AuthRepository].
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    authDataSource: ref.watch(authDataSourceProvider),
    profileDao: ref.watch(appDatabaseProvider).profileDao,
  );
});

/// Streams the currently authenticated [AuthUser], or `null` when signed out.
final authStateProvider = StreamProvider<AuthUser?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});

/// Synchronously exposes the latest [AuthUser] when available.
final currentUserProvider = Provider<AuthUser?>((ref) {
  final authState = ref.watch(authStateProvider);
  return authState.asData?.value ?? ref.watch(authRepositoryProvider).currentUser;
});

/// Streams the local [UserProfile] row for the currently signed-in user.
final userProfileProvider = StreamProvider<UserProfile?>((ref) {
  final authState = ref.watch(authStateProvider);
  final user = authState.asData?.value;
  if (user == null) {
    return Stream<UserProfile?>.value(null);
  }
  return ref.watch(appDatabaseProvider).profileDao.watchProfile(user.uid);
});

/// ViewModel managing login, registration, logout, password reset, and disclaimer state.
class AuthViewModel extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Signs in with [email] and [password].
  Future<Result<AuthUser>> login({
    required String email,
    required String password,
  }) async {
    state = const AsyncLoading();
    final result = await ref.read(authRepositoryProvider).signIn(
          email: email,
          password: password,
        );
    result.fold(
      onSuccess: (_) => state = const AsyncData(null),
      onFailure: (failure) => state = AsyncError(failure, StackTrace.current),
    );
    return result;
  }

  /// Registers a new user and creates their local profile.
  Future<Result<AuthUser>> register({
    required String name,
    required String email,
    required String password,
    required String workType,
    required bool disclaimerAccepted,
  }) async {
    state = const AsyncLoading();
    final result = await ref.read(authRepositoryProvider).register(
          name: name,
          email: email,
          password: password,
          workType: workType,
          disclaimerAccepted: disclaimerAccepted,
        );
    result.fold(
      onSuccess: (_) => state = const AsyncData(null),
      onFailure: (failure) => state = AsyncError(failure, StackTrace.current),
    );
    return result;
  }

  /// Signs out the current user.
  Future<Result<void>> logout() async {
    state = const AsyncLoading();
    final result = await ref.read(authRepositoryProvider).signOut();
    result.fold(
      onSuccess: (_) => state = const AsyncData(null),
      onFailure: (failure) => state = AsyncError(failure, StackTrace.current),
    );
    return result;
  }

  /// Sends a password reset email to [email].
  Future<Result<void>> resetPassword(String email) async {
    state = const AsyncLoading();
    final result =
        await ref.read(authRepositoryProvider).sendPasswordReset(email);
    result.fold(
      onSuccess: (_) => state = const AsyncData(null),
      onFailure: (failure) => state = AsyncError(failure, StackTrace.current),
    );
    return result;
  }

  /// Saves medical disclaimer acceptance for the signed-in user.
  Future<Result<void>> acceptDisclaimer() async {
    final user = ref.read(currentUserProvider);
    if (user == null) {
      const failure = UnauthorizedFailure();
      state = AsyncError(failure, StackTrace.current);
      return const Failure(failure);
    }
    state = const AsyncLoading();
    final result =
        await ref.read(authRepositoryProvider).acceptDisclaimer(user.uid);
    result.fold(
      onSuccess: (_) => state = const AsyncData(null),
      onFailure: (failure) => state = AsyncError(failure, StackTrace.current),
    );
    return result;
  }

  /// Clears any displayed auth error state.
  void clearError() {
    if (state.hasError) {
      state = const AsyncData(null);
    }
  }
}

/// Provides [AuthViewModel].
final authViewModelProvider = AsyncNotifierProvider<AuthViewModel, void>(
  AuthViewModel.new,
);
