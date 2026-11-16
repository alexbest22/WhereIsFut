import 'package:firebase_auth/firebase_auth.dart';

import '../domain/auth_repository.dart';

final class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository(this._auth);

  final FirebaseAuth _auth;

  SessionUser _session(User user) => SessionUser(
    uid: user.uid,
    email: user.email,
    displayName: user.displayName,
  );

  @override
  Stream<SessionUser?> authStateChanges() => _auth.authStateChanges().map(
    (user) => user == null ? null : _session(user),
  );

  @override
  Future<SessionUser> signIn({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    final user = credential.user;
    if (user == null) {
      throw StateError('A autenticação não retornou um usuário.');
    }
    return _session(user);
  }

  @override
  Future<SessionUser> register({
    required String email,
    required String password,
  }) async {
    final result = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    if (result.user == null) {
      throw StateError('Não foi possível criar a conta.');
    }
    return _session(result.user!);
  }

  @override
  Future<void> signOut() => _auth.signOut();
}
