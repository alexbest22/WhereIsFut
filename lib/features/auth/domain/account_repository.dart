/// Nome que fica no vínculo com o grupo depois que a conta é excluída.
const deletedAccountName = 'Conta excluída';

abstract interface class AccountRepository {
  /// Exclui a conta confirmada da sessão atual.
  ///
  /// Confirma a senha para renovar o login, retira a pessoa das listas de
  /// presença abertas, desativa e anonimiza os vínculos com os grupos, apaga
  /// perfil e foto e, por fim, a identidade. Quem é proprietário precisa
  /// transferir os grupos antes. Pode ser repetida depois de uma falha no
  /// meio do caminho: o perfil é apagado por último e guarda a lista de grupos.
  Future<void> deleteAccount(String uid, {required String password});
}
