import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/utils/operation_id.dart';
import '../../matches/domain/match_repository.dart';
import '../domain/account_repository.dart';

final class FirebaseAccountRepository implements AccountRepository {
  FirebaseAccountRepository(this._firestore, this._auth, this._matches);

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final MatchRepository _matches;

  static const _server = GetOptions(source: Source.server);

  /// Cada vínculo faz as regras lerem o grupo; o Firestore aceita até 20
  /// leituras por lote, então os vínculos vão em lotes menores.
  static const _membershipsPerBatch = 10;

  User _current(String uid) {
    final user = _auth.currentUser;
    if (user == null || user.uid != uid) {
      throw StateError('A sessão mudou. Entre novamente para continuar.');
    }
    return user;
  }

  @override
  Future<void> deleteAccount(String uid, {required String password}) async {
    final user = _current(uid);
    final email = user.email;
    if (email == null) {
      throw StateError('Esta conta não tem e-mail para confirmar a exclusão.');
    }
    if (password.isEmpty) {
      throw StateError('Informe sua senha para confirmar.');
    }
    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: email, password: password),
      );
    } on FirebaseAuthException catch (error) {
      if (const {
        'wrong-password',
        'invalid-credential',
        'invalid-login-credentials',
      }.contains(error.code)) {
        throw StateError('Senha incorreta. Confira e tente novamente.');
      }
      rethrow;
    }
    _current(uid);

    final profileRef = _firestore.doc('users/$uid');
    final profile = (await profileRef.get(_server)).data();
    final groupIds = List<String>.from(
      profile?['groupIds'] as List? ?? const [],
    );
    final memberships = await Future.wait(
      groupIds.map(
        (id) => _firestore.doc('groups/$id/members/$uid').get(_server),
      ),
    );
    final active = [
      for (var i = 0; i < groupIds.length; i++)
        if (memberships[i].data()?['ativo'] == true)
          (groupIds[i], memberships[i].data()!),
    ];

    final owned = [
      for (final (id, data) in active)
        if (data['papel'] == 'proprietario') id,
    ];
    if (owned.isNotEmpty) {
      final names = await Future.wait(
        owned.map((id) async {
          final group = await _firestore.doc('groups/$id').get(_server);
          return '"${group.data()?['nomeGrupo'] ?? id}"';
        }),
      );
      throw StateError(
        'Antes de excluir a conta, transfira a propriedade de '
        '${names.join(', ')} a outro integrante ou exclua '
        '${owned.length == 1 ? 'o grupo' : 'os grupos'} em "Meu grupo".',
      );
    }

    // Sai das listas abertas enquanto o vínculo ainda está ativo, para que a
    // fila de espera seja promovida como num cancelamento comum.
    for (final (groupId, _) in active) {
      final open = await _firestore
          .collection('groups/$groupId/matches')
          .where('status', isEqualTo: 'aberta')
          .get(_server);
      for (final match in open.docs) {
        final entries = match.data()['inscricoes'] as Map? ?? const {};
        if (!entries.containsKey(uid)) continue;
        await _matches.cancel(
          groupId,
          match.id,
          operationId: createOperationId(),
        );
      }
    }

    // Vínculos ativos e os já inativos (de quem tinha sido removido) ficam
    // sem o nome da pessoa.
    final pending = [
      for (final membership in memberships)
        if (membership.exists &&
            (membership.data()?['ativo'] != false ||
                membership.data()?['nomeExibicao'] != deletedAccountName))
          membership.reference,
    ];
    for (var start = 0; start < pending.length; start += _membershipsPerBatch) {
      _current(uid);
      final batch = _firestore.batch();
      for (final ref in pending.skip(start).take(_membershipsPerBatch)) {
        batch.update(ref, {'ativo': false, 'nomeExibicao': deletedAccountName});
        // A cópia da foto no grupo sai junto; com o vínculo inativo ela já
        // não seria lida, mas é dado pessoal.
        batch.delete(ref.parent.parent!.collection('fotos').doc(uid));
      }
      await batch.commit();
    }

    // Perfil e foto por último: até aqui, uma nova tentativa retoma pelos
    // groupIds do perfil.
    _current(uid);
    await (_firestore.batch()
          ..delete(profileRef.collection('media').doc('avatar'))
          ..delete(profileRef))
        .commit();
    await _current(uid).delete();
  }
}
