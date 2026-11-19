/// Contas criadas antes desta data podem ter perfil e dados de grupo
/// anteriores à exigência de confirmação de e-mail. O aplicativo não as
/// exclui; a limpeza administrativa confere os dados antes de removê-las.
final DateTime unverifiedDeletionCutoff = DateTime.utc(2026, 11, 18);

final class SessionUser {
  const SessionUser({
    required this.uid,
    required this.emailVerified,
    this.email,
    this.displayName,
    this.createdAt,
  });

  final String uid;
  final String? email;
  final String? displayName;
  final bool emailVerified;
  final DateTime? createdAt;

  /// Cadastro ainda não confirmado, criado depois da exigência de
  /// confirmação e, portanto, sem dados no Firestore.
  bool get canDeleteUnverified =>
      !emailVerified &&
      createdAt != null &&
      !createdAt!.isBefore(unverifiedDeletionCutoff);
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

  /// Exclui o cadastro não confirmado da sessão atual. Retorna `false`, sem
  /// excluir, quando o Authentication exige um login recente; a conta fica
  /// então para a limpeza automática.
  Future<bool> deleteUnverifiedAccount(String uid);
  Future<void> sendPasswordResetEmail(String email);
}
