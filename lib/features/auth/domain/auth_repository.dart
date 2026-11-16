final class SessionUser {
  const SessionUser({required this.uid, this.email, this.displayName});

  final String uid;
  final String? email;
  final String? displayName;
}

abstract interface class AuthRepository {
  Stream<SessionUser?> authStateChanges();
  Future<SessionUser> signIn({required String email, required String password});
  Future<SessionUser> register({
    required String email,
    required String password,
  });
  Future<void> signOut();
}
