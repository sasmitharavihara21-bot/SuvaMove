import 'package:firebase_auth/firebase_auth.dart';

/// Lightweight authenticated user model decoupled from `firebase_auth.User`.
class AuthUser {
  /// Creates an [AuthUser].
  const AuthUser({
    required this.uid,
    this.email,
    this.displayName,
  });

  /// Firebase Auth unique user identifier.
  final String uid;

  /// User's email address, if available.
  final String? email;

  /// User's display name, if set.
  final String? displayName;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is AuthUser &&
            other.uid == uid &&
            other.email == email &&
            other.displayName == displayName);
  }

  @override
  int get hashCode => Object.hash(uid, email, displayName);
}

/// Abstraction over Firebase Authentication for testability.
abstract interface class AuthDataSource {
  /// Currently signed-in user, or `null` if unauthenticated.
  AuthUser? get currentUser;

  /// Stream of authentication state changes.
  Stream<AuthUser?> authStateChanges();

  /// Registers a new account and sets its [displayName].
  Future<AuthUser> register({
    required String email,
    required String password,
    required String displayName,
  });

  /// Signs in an existing account with [email] and [password].
  Future<AuthUser> signIn({
    required String email,
    required String password,
  });

  /// Signs out the current user.
  Future<void> signOut();

  /// Sends a password reset email to [email].
  Future<void> sendPasswordReset(String email);

  /// Permanently deletes the current Firebase Auth account.
  Future<void> deleteAccount();

  /// Re-authenticates the current user with [email] and [password].
  Future<void> reauthenticate({
    required String email,
    required String password,
  });

  /// Returns a Firebase ID token for authenticating Firestore REST requests.
  Future<String?> getIdToken({bool forceRefresh = false});
}

/// [AuthDataSource] implementation backed by [FirebaseAuth].
class FirebaseAuthDataSource implements AuthDataSource {
  /// Creates a [FirebaseAuthDataSource] using [firebaseAuth] or the default instance.
  FirebaseAuthDataSource({this.firebaseAuth});

  /// Optional [FirebaseAuth] instance override.
  final FirebaseAuth? firebaseAuth;

  FirebaseAuth get _auth => firebaseAuth ?? FirebaseAuth.instance;

  @override
  AuthUser? get currentUser => _mapUser(_auth.currentUser);

  @override
  Stream<AuthUser?> authStateChanges() =>
      _auth.authStateChanges().map(_mapUser);

  @override
  Future<AuthUser> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    final user = credential.user;
    if (user == null) {
      throw FirebaseAuthException(
        code: 'unknown',
        message: 'Registration completed without a user record.',
      );
    }
    await user.updateDisplayName(displayName);
    await user.reload();
    return _mapUser(_auth.currentUser ?? user)!;
  }

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    final user = credential.user;
    if (user == null) {
      throw FirebaseAuthException(
        code: 'unknown',
        message: 'Sign-in completed without a user record.',
      );
    }
    return _mapUser(user)!;
  }

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email);

  @override
  Future<void> deleteAccount() async {
    final user = _auth.currentUser;
    if (user != null) {
      await user.delete();
    }
  }

  @override
  Future<void> reauthenticate({
    required String email,
    required String password,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw FirebaseAuthException(
        code: 'user-not-found',
        message: 'No signed-in user to re-authenticate.',
      );
    }
    final credential = EmailAuthProvider.credential(
      email: email,
      password: password,
    );
    await user.reauthenticateWithCredential(credential);
  }

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async {
    return _auth.currentUser?.getIdToken(forceRefresh);
  }

  AuthUser? _mapUser(User? user) {
    if (user == null) return null;
    return AuthUser(
      uid: user.uid,
      email: user.email,
      displayName: user.displayName,
    );
  }
}
