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
      createdAt: user.metadata.creationTime?.toUtc(),
    );
  }

  /// Erros que indicam que a conta guardada no aparelho deixou de existir ou
  /// de valer, por exemplo após a limpeza de cadastros não confirmados.
  static const _revokedSessionCodes = {
    'user-not-found',
    'user-disabled',
    'user-token-expired',
    'invalid-user-token',
  };

  /// O SDK Android pode entregar a recusa do token como `unknown`, com o
  /// motivo do servidor apenas na mensagem (ex.: `INVALID_REFRESH_TOKEN`).
  static final _revokedSessionReasons = RegExp(
    'INVALID_REFRESH_TOKEN|USER_NOT_FOUND|USER_DISABLED|TOKEN_EXPIRED',
  );

  static bool _isRevokedSession(FirebaseAuthException error) =>
      _revokedSessionCodes.contains(error.code) ||
      (error.code == 'unknown' &&
          _revokedSessionReasons.hasMatch(error.message ?? ''));

  @override
  Stream<SessionUser?> authStateChanges() =>
      _auth.userChanges().asyncMap((user) async {
        if (user == null) return null;
        try {
          final session = await _session(user);
          return _auth.currentUser?.uid == user.uid ? session : null;
        } on FirebaseAuthException catch (error) {
          if (!_isRevokedSession(error)) rethrow;
          if (_auth.currentUser?.uid == user.uid) await _auth.signOut();
          return null;
        }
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
  Future<bool> deleteUnverifiedAccount(String uid) async {
    await _current(uid).reload();
    final user = _current(uid);
    final session = await _session(user);
    if (!session.canDeleteUnverified) {
      throw StateError(
        'Este cadastro não pode ser excluído por aqui. Saia e entre novamente.',
      );
    }
    try {
      await user.delete();
      return true;
    } on FirebaseAuthException catch (error) {
      if (error.code != 'requires-recent-login') rethrow;
      return false;
    }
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
