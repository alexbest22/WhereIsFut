final class SessionUser {
  const SessionUser({
    required this.uid,
    required this.emailVerified,
    this.email,
    this.displayName,
  });

  final String uid;
  final String? email;
  final String? displayName;
  final bool emailVerified;
}

abstract interface class AuthRepository {
  Stream<SessionUser?> authStateChanges();
  Future<SessionUser> signIn({required String email, required String password});
  Future<SessionUser> register({
    required String email,
    required String password,
  });
  Future<void> signOut();
  Future<void> sendEmailVerification(String uid);
  Future<SessionUser> reloadVerification(String uid);
  Future<void> sendPasswordResetEmail(String email);
}
