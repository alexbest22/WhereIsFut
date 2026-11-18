import 'package:firebase_auth/firebase_auth.dart';

import '../domain/auth_repository.dart';

final class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository(this._auth);

  final FirebaseAuth _auth;

  Future<SessionUser> _session(User user) async {
    final token = await user.getIdTokenResult();
    return SessionUser(
      uid: user.uid,
      email: user.email,
      displayName: user.displayName,
      emailVerified:
          user.emailVerified && token.claims?['email_verified'] == true,
    );
  }

  @override
  Stream<SessionUser?> authStateChanges() =>
      _auth.userChanges().asyncMap((user) async {
        if (user == null) return null;
        final session = await _session(user);
        return _auth.currentUser?.uid == user.uid ? session : null;
      });

  User _current(String uid) {
    final user = _auth.currentUser;
    if (user == null || user.uid != uid) {
      throw StateError('A sessão mudou. Entre novamente para continuar.');
    }
    return user;
  }

  @override
  Future<void> sendEmailVerification(String uid) async {
    final user = _current(uid);
    if (user.emailVerified) return;
    await _auth.setLanguageCode('pt-BR');
    _current(uid);
    await user.sendEmailVerification();
  }

  @override
  Future<SessionUser> reloadVerification(String uid) async {
    await _current(uid).reload();
    final user = _current(uid);
    await user.getIdToken(true);
    _current(uid);
    return _session(user);
  }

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
  Future<void> sendPasswordResetEmail(String email) async {
    final address = email.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(address)) {
      throw FirebaseAuthException(code: 'invalid-email');
    }
    await _auth.setLanguageCode('pt-BR');
    await _auth.sendPasswordResetEmail(email: address);
  }

  @override
  Future<void> signOut() => _auth.signOut();
}
