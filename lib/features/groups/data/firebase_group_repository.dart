import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/firebase/spark_documents.dart';
import '../../../core/utils/operation_id.dart';
import '../../cards/domain/player_attributes.dart';
import '../../cards/domain/player_career.dart';
import '../domain/group_ranking.dart';
import '../domain/season.dart';
import '../../matches/domain/match_repository.dart';
import '../../matches/domain/team_rotation.dart';
import '../domain/group_repository.dart';
import '../domain/invite_code.dart';

final class FirebaseGroupRepository implements GroupRepository {
  FirebaseGroupRepository(this._firestore, this._auth, {this._matches});
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  /// Usado para sair das listas abertas ao deixar o grupo.
  final MatchRepository? _matches;

  static const _server = GetOptions(source: Source.server);

  /// Cada vínculo desativado faz as regras lerem o grupo e o vínculo de quem
  /// age; o Firestore aceita até 20 leituras por lote.
  static const _membersPerBatch = 10;
  PeladaGroup _group(
    String id,
    Map<String, dynamic> d,
    Map<String, dynamic> member,
  ) => PeladaGroup(
    id: id,
    name: d['nomeGrupo'] as String,
    location: d['local'] as String,
    weekday: d['diaSemana'] as int,
    startTime: d['horarioPadrao'] as String,
    timeZone: d['fusoHorario'] as String,
    role: GroupRole.values.byName(member['papel'] as String),
    weeklyMatch: switch (d['recorrencia']) {
      final Map r => WeeklyMatchSettings(
        enabled: r['ativa'] == true,
        maxPlayers: r['limiteJogadores'] as int,
        maxGoalkeepers: r['limiteGoleiros'] as int,
        lastCreated: r['ultimaCriada'] as String?,
      ),
      _ => null,
    },
  );

  /// Campo `recorrencia` do grupo. A última semana tratada só avança junto
  /// com a criação da partida semanal, no repositório de partidas.
  static Map<String, dynamic> _weekly(
    WeeklyMatchSettings settings, {
    String? lastCreated,
  }) => {
    'ativa': settings.enabled,
    'limiteJogadores': settings.maxPlayers,
    'limiteGoleiros': settings.maxGoalkeepers,
    'ultimaCriada': lastCreated,
  };
  @override
  Future<PeladaGroup> getGroup(String groupId) async {
    final uid = requireUid(_auth);
    // Grupo e vínculo em paralelo: uma viagem ao servidor em vez de duas. A
    // falha original (por exemplo, `permission-denied`) chega como antes.
    final [data, member] = await Future.wait([
      _firestore
          .doc('groups/$groupId')
          .get(const GetOptions(source: Source.server)),
      _firestore
          .doc('groups/$groupId/members/$uid')
          .get(const GetOptions(source: Source.server)),
    ]);
    if (!data.exists || member.data()?['ativo'] != true) {
      throw StateError('Você não participa deste grupo.');
    }
    return _group(groupId, data.data()!, member.data()!);
  }

  @override
  Future<PeladaGroup> getSummary(String groupId) => getGroup(groupId);
  @override
  Future<List<PeladaGroup>> listMyGroups() async {
    final uid = requireUid(_auth);
    final user = await _firestore
        .doc('users/$uid')
        .get(const GetOptions(source: Source.server));
    final ids = List<String>.from(user.data()?['groupIds'] as List? ?? []);
    // Três rodadas, qualquer que seja o número de grupos: o usuário, todos os
    // vínculos em paralelo e, depois, os grupos ativos em paralelo. O grupo só
    // é lido após o vínculo porque a regra nega a leitura a quem saiu dele, e
    // quem foi removido continua com o ID em `groupIds`.
    final members = await Future.wait(
      ids.map(
        (id) => _firestore
            .doc('groups/$id/members/$uid')
            .get(const GetOptions(source: Source.server)),
      ),
    );
    final active = [
      for (var i = 0; i < ids.length; i++)
        if (members[i].data()?['ativo'] == true) (ids[i], members[i].data()!),
    ];
    final groups = await Future.wait(
      active.map((entry) async {
        final (id, member) = entry;
        final data = await _firestore
            .doc('groups/$id')
            .get(const GetOptions(source: Source.server));
        // Grupo excluído com o vínculo ainda ativo (exclusão interrompida ou
        // entrada durante a exclusão): some da lista em vez de derrubá-la.
        if (!data.exists) return null;
        return _group(id, data.data()!, member);
      }),
    );
    return groups.nonNulls.toList()..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Future<PeladaGroup> createGroup(
    GroupDraft draft, {
    required String operationId,
  }) async {
    final uid = requireUid(_auth);
    final id = stableId('$uid:$operationId');
    final group = _firestore.doc('groups/$id'),
        user = _firestore.doc('users/$uid');
    final receipt = _firestore.doc(
      'users/$uid/operations/criarGrupo_$operationId',
    );
    final input = {
      'nomeGrupo': draft.name.trim(),
      'local': draft.location.trim(),
      'diaSemana': draft.weekday,
      'horarioPadrao': draft.startTime,
      'fusoHorario': draft.timeZone,
    };
    await _firestore.runTransaction((tx) async {
      final previous = await tx.get(receipt);
      if (previous.exists) {
        final existing = await tx.get(group);
        if (input.entries.any((e) => existing.data()?[e.key] != e.value)) {
          throw StateError('Esta tentativa já foi usada com outros dados.');
        }
        return;
      }
      final profile = (await tx.get(user)).data();
      if (profile == null) {
        throw StateError('Complete seu perfil antes de continuar.');
      }
      tx.set(group, {
        ...input,
        'schemaVersion': 2,
        'ownerUid': uid,
        'creationOperationId': operationId,
        'criadoEm': FieldValue.serverTimestamp(),
        if (draft.weeklyMatch case final weekly?)
          'recorrencia': _weekly(weekly),
      });
      tx.set(
        group.collection('members').doc(uid),
        memberData(profile, 'proprietario'),
      );
      tx.update(user, groupEntry(profile, id));
      tx.set(receipt, {
        'tipo': 'criarGrupo',
        'groupId': id,
        'criadoEm': FieldValue.serverTimestamp(),
      });
    });
    return getGroup(id);
  }

  /// Executa a transação devolvendo a recusa em vez de lançá-la: no Android,
  /// um erro lançado dentro da transação pode chegar como falha genérica do
  /// canal nativo, e a pessoa perderia o motivo.
  Future<void> _guarded(
    Future<StateError?> Function(Transaction tx) handler,
  ) async {
    final refusal = await _firestore.runTransaction<StateError?>(handler);
    if (refusal != null) throw refusal;
  }

  @override
  Future<PeladaGroup> updateGroup(String groupId, GroupDraft draft) async {
    final uid = requireUid(_auth);
    final groupRef = _firestore.doc('groups/$groupId');
    final actorRef = _firestore.doc('groups/$groupId/members/$uid');
    await _guarded((tx) async {
      final group = (await tx.get(groupRef)).data();
      final actor = (await tx.get(actorRef)).data();
      if (group == null || actor?['ativo'] != true) {
        return StateError('Você não participa deste grupo.');
      }
      if (actor!['papel'] == 'jogador') {
        return StateError('Apenas responsáveis podem editar o grupo.');
      }
      tx.update(groupRef, {
        'nomeGrupo': draft.name.trim(),
        'local': draft.location.trim(),
        'diaSemana': draft.weekday,
        'horarioPadrao': draft.startTime,
        'fusoHorario': draft.timeZone,
        if (draft.weeklyMatch case final weekly?)
          'recorrencia': _weekly(
            weekly,
            lastCreated:
                (group['recorrencia'] as Map?)?['ultimaCriada'] as String?,
          ),
        'atualizadoEm': FieldValue.serverTimestamp(),
      });
      return null;
    });
    return getGroup(groupId);
  }

  @override
  Future<void> transferOwnership(String groupId, String memberUid) async {
    final uid = requireUid(_auth);
    if (memberUid == uid) {
      throw StateError('Escolha outro integrante para receber o grupo.');
    }
    final groupRef = _firestore.doc('groups/$groupId');
    final actorRef = _firestore.doc('groups/$groupId/members/$uid');
    final targetRef = _firestore.doc('groups/$groupId/members/$memberUid');
    await _guarded((tx) async {
      final group = (await tx.get(groupRef)).data();
      final actor = (await tx.get(actorRef)).data();
      final target = (await tx.get(targetRef)).data();
      if (group == null ||
          actor?['ativo'] != true ||
          actor?['papel'] != 'proprietario' ||
          group['ownerUid'] != uid) {
        return StateError('Apenas o proprietário pode transferir o grupo.');
      }
      if (target == null || target['ativo'] != true) {
        return StateError('Integrante não encontrado ou inativo.');
      }
      // As regras exigem as três escritas no mesmo lote.
      tx.update(groupRef, {'ownerUid': memberUid});
      tx.update(targetRef, {'papel': 'proprietario'});
      tx.update(actorRef, {'papel': 'administrador'});
      return null;
    });
  }

  GroupMember _member(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final role = switch (data['papel']) {
      'proprietario' => GroupRole.proprietario,
      'administrador' => GroupRole.administrador,
      'jogador' => GroupRole.jogador,
      _ => throw const FormatException('Papel inválido.'),
    };
    return GroupMember(
      uid: doc.id,
      name: data['nomeExibicao'] as String,
      position: data['posicaoNoGrupo'] as String,
      role: role,
    );
  }

  @override
  Future<List<GroupMember>> listMembers(String groupId) async {
    final query = await _firestore
        .collection('groups')
        .doc(groupId)
        .collection('members')
        .where('ativo', isEqualTo: true)
        .get(const GetOptions(source: Source.server));
    return query.docs.map(_member).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Stream<List<GroupMember>> watchMembers(String groupId) => _firestore
      .collection('groups')
      .doc(groupId)
      .collection('members')
      .where('ativo', isEqualTo: true)
      .snapshots(includeMetadataChanges: true)
      .where((snapshot) => !snapshot.metadata.isFromCache)
      .map(
        (snapshot) =>
            snapshot.docs.map(_member).toList()
              ..sort((a, b) => a.name.compareTo(b.name)),
      );

  /// Cada tipo tem um documento privado com o código em texto, legível pelos
  /// responsáveis para compartilhar de novo; o ID público é o hash.
  DocumentReference<Map<String, dynamic>> _codeState(
    String groupId,
    JoinCodeKind kind,
  ) => _firestore.doc(
    'groups/$groupId/private/'
    '${kind == JoinCodeKind.group ? 'codeState' : 'singleState'}',
  );

  /// Converte o registro do código, descartando os revogados.
  GroupJoinCode? _joinCode(
    String code,
    JoinCodeKind kind,
    Map<String, dynamic>? data,
  ) {
    if (data == null || data['tipo'] != 'codigo' || data['revogado'] == true) {
      return null;
    }
    return GroupJoinCode(code: code, kind: kind, uses: data['usos'] as int);
  }

  @override
  Future<GroupJoinCode?> getJoinCode(String groupId, JoinCodeKind kind) async {
    requireUid(_auth);
    final state = (await _codeState(
      groupId,
      kind,
    ).get(const GetOptions(source: Source.server))).data();
    if (state == null) return null;
    final invite = await _firestore
        .doc('invites/${state['tokenHash'] as String}')
        .get(const GetOptions(source: Source.server));
    return _joinCode(state['codigo'] as String, kind, invite.data());
  }

  @override
  Future<GroupJoinCode> createJoinCode(
    String groupId,
    JoinCodeKind kind,
  ) async {
    final uid = requireUid(_auth), code = generateInviteCode();
    final hash = inviteHash(code), invite = _firestore.doc('invites/$hash');
    final state = _codeState(groupId, kind);
    await _firestore.runTransaction((tx) async {
      final old = (await tx.get(state)).data();
      final oldRef = old == null
          ? null
          : _firestore.doc('invites/${old['tokenHash'] as String}');
      final previous = oldRef == null ? null : await tx.get(oldRef);
      if ((await tx.get(invite)).exists) {
        throw StateError('Não foi possível gerar o código. Tente novamente.');
      }
      if (previous?.exists == true && previous!.data()?['revogado'] != true) {
        tx.update(oldRef!, {'revogado': true});
      }
      tx.set(invite, {
        'tipo': 'codigo',
        'groupId': groupId,
        'criadoPorUid': uid,
        'criadoEm': FieldValue.serverTimestamp(),
        // Sem validade: o código vale até ser substituído ou revogado.
        'limiteUsos': kind == JoinCodeKind.individual ? 1 : null,
        'usos': 0,
        'revogado': false,
      });
      tx.set(state, {'tokenHash': hash, 'codigo': code});
    });
    return GroupJoinCode(code: code, kind: kind, uses: 0);
  }

  @override
  Future<void> revokeJoinCode(String groupId, JoinCodeKind kind) async {
    requireUid(_auth);
    final state = _codeState(groupId, kind);
    await _firestore.runTransaction((tx) async {
      final current = (await tx.get(state)).data();
      if (current == null) return;
      final ref = _firestore.doc('invites/${current['tokenHash'] as String}');
      final record = (await tx.get(ref)).data();
      if (record == null || record['groupId'] != groupId) return;
      if (record['revogado'] != true) tx.update(ref, {'revogado': true});
    });
  }

  @override
  Future<PeladaGroup> joinByInvite(String code) async {
    final input = InviteInput.parse(code);
    if (input == null) throw StateError('Convite inválido.');
    final isCode = !input.legacy;
    final uid = requireUid(_auth), hash = inviteHash(input.value);
    final invite = _firestore.doc('invites/$hash');
    // Entradas simultâneas pelo mesmo código disputam o contador `usos`; a
    // regra nega a escrita que partiu de um valor antigo. Repete enquanto o
    // contador tiver mudado, como na lista de presença.
    for (var attempt = 0; ; attempt++) {
      int? readUses;
      final String groupId;
      try {
        groupId = await _joinTransaction(
          invite,
          uid,
          hash,
          isCode,
          (uses) => readUses = uses,
        );
      } on FirebaseException catch (error) {
        if (!isCode ||
            error.code != 'permission-denied' ||
            attempt == 4 ||
            readUses == null) {
          rethrow;
        }
        final latest = (await invite.get(
          const GetOptions(source: Source.server),
        )).data();
        if (latest?['usos'] == readUses) rethrow;
        continue;
      }
      return getGroup(groupId);
    }
  }

  Future<String> _joinTransaction(
    DocumentReference<Map<String, dynamic>> invite,
    String uid,
    String hash,
    bool isCode,
    void Function(int uses) onUsesRead,
  ) async {
    // O handler devolve a recusa em vez de lançá-la: no Android, um erro
    // lançado dentro da transação pode ser substituído por uma falha genérica
    // do canal nativo, e a pessoa perderia o motivo (revogado, expirado...).
    // Toda recusa ocorre antes de qualquer escrita ser enfileirada.
    final outcome = await _firestore.runTransaction<Object>((tx) async {
      try {
        final invitation = (await tx.get(invite)).data();
        if (invitation == null || (invitation['tipo'] == 'codigo') != isCode) {
          throw StateError(
            isCode
                ? 'Código não encontrado. Confira as letras e os números.'
                : 'Convite inválido.',
          );
        }
        final id = invitation['groupId'] as String;
        final ref = _firestore.doc('groups/$id/members/$uid');
        final member = await tx.get(ref);
        final user = _firestore.doc('users/$uid'),
            profile = (await tx.get(_firestore.doc('users/$uid'))).data();
        if (member.exists) {
          if (member.data()?['ativo'] == true) return id;
          // Quem saiu ou foi removido volta só com convite individual: o
          // código do grupo é divulgado à turma e desfaria a remoção.
          if (!isCode || invitation['limiteUsos'] != 1) {
            throw StateError(
              'Você saiu ou foi removido deste grupo. Para voltar, peça um '
              'convite individual a quem administra o grupo.',
            );
          }
          _checkJoinCode(invitation);
          onUsesRead(invitation['usos'] as int);
          if (profile == null) throw StateError('Complete seu perfil.');
          final fresh = memberData(profile, 'jogador', hash: hash);
          tx.update(ref, {
            for (final key in const [
              'ativo',
              'papel',
              'nomeExibicao',
              'posicaoNoGrupo',
              'entrouEm',
              'inviteHash',
            ])
              key: fresh[key],
          });
          if (!List<String>.from(profile['groupIds'] as List).contains(id)) {
            tx.update(user, groupEntry(profile, id));
          }
          tx.update(invite, {'usos': (invitation['usos'] as int) + 1});
          return id;
        }
        if (isCode) {
          _checkJoinCode(invitation);
          onUsesRead(invitation['usos'] as int);
        }
        if (profile == null) throw StateError('Complete seu perfil.');
        final entry = groupEntry(profile, id);
        tx.set(ref, memberData(profile, 'jogador', hash: hash));
        tx.update(user, entry);
        tx.update(
          invite,
          isCode
              ? {'usos': (invitation['usos'] as int) + 1}
              : {'usadoPorUid': uid, 'usadoEm': FieldValue.serverTimestamp()},
        );
        return id;
      } on StateError catch (refusal) {
        return refusal;
      }
    });
    if (outcome is StateError) throw outcome;
    return outcome as String;
  }

  /// Mensagens claras antes da escrita; as regras repetem as mesmas travas.
  void _checkJoinCode(Map<String, dynamic> invitation) {
    const ask = 'Peça o código atual a quem administra o grupo.';
    if (invitation['revogado'] == true) {
      throw StateError(
        'Este código não vale mais: foi substituído por um novo ou revogado. '
        '$ask',
      );
    }
    final limit = invitation['limiteUsos'];
    if (limit is int && (invitation['usos'] as int) >= limit) {
      throw StateError('Este convite individual já foi usado. $ask');
    }
  }

  @override
  Future<void> updateMemberRole(
    String groupId,
    String memberUid,
    GroupRole role,
  ) async {
    if (role == GroupRole.proprietario) {
      throw StateError('O proprietário do grupo não pode ser alterado.');
    }
    final uid = requireUid(_auth);
    if (memberUid == uid) {
      throw StateError('Você não pode alterar o próprio papel.');
    }
    final groupRef = _firestore.doc('groups/$groupId');
    final actorRef = _firestore.doc('groups/$groupId/members/$uid');
    final targetRef = _firestore.doc('groups/$groupId/members/$memberUid');
    await _firestore.runTransaction((tx) async {
      final group = (await tx.get(groupRef)).data();
      final actor = (await tx.get(actorRef)).data();
      final target = (await tx.get(targetRef)).data();
      if (group == null ||
          actor?['ativo'] != true ||
          actor?['papel'] != 'proprietario' ||
          group['ownerUid'] != uid) {
        throw StateError('Apenas o proprietário pode alterar papéis.');
      }
      if (target == null || target['ativo'] != true) {
        throw StateError('Integrante não encontrado ou inativo.');
      }
      if (target['papel'] == 'proprietario' || group['ownerUid'] == memberUid) {
        throw StateError('O proprietário do grupo não pode ser alterado.');
      }
      if (target['papel'] == role.name) return;
      tx.update(targetRef, {'papel': role.name});
    });
  }

  @override
  Future<void> removeMember(String groupId, String memberUid) async {
    final uid = requireUid(_auth);
    if (memberUid == uid) {
      throw StateError('Você não pode remover a própria conta.');
    }
    final groupRef = _firestore.doc('groups/$groupId');
    final actorRef = _firestore.doc('groups/$groupId/members/$uid');
    final targetRef = _firestore.doc('groups/$groupId/members/$memberUid');
    await _firestore.runTransaction((tx) async {
      final group = (await tx.get(groupRef)).data();
      final actor = (await tx.get(actorRef)).data();
      final target = (await tx.get(targetRef)).data();
      if (group == null || actor?['ativo'] != true) {
        throw StateError('Você não participa deste grupo.');
      }
      if (target == null || target['ativo'] != true) return;
      if (target['papel'] == 'proprietario' || group['ownerUid'] == memberUid) {
        throw StateError('O proprietário não pode ser removido do grupo.');
      }
      final isOwner =
          actor!['papel'] == 'proprietario' && group['ownerUid'] == uid;
      final isAdmin = actor['papel'] == 'administrador';
      if (!isOwner && !(isAdmin && target['papel'] == 'jogador')) {
        throw StateError(
          'Você não tem permissão para remover este integrante.',
        );
      }
      tx.update(targetRef, {'ativo': false});
    });
    await _cleanOpenMatchesForRemovedMember(groupId, memberUid);
  }

  void _checkSession(String uid) {
    if (requireUid(_auth) != uid) {
      throw StateError('A sessão mudou. Entre novamente.');
    }
  }

  @override
  Future<void> leaveGroup(String groupId) async {
    final uid = requireUid(_auth);
    final selfRef = _firestore.doc('groups/$groupId/members/$uid');
    final initial = await selfRef.get(_server);
    _checkSession(uid);
    if (initial.metadata.isFromCache || initial.metadata.hasPendingWrites) {
      throw StateError(
        'Ainda não foi possível confirmar o vínculo. Verifique a conexão '
        'e tente novamente.',
      );
    }
    final member = initial.data();
    if (member == null || member['ativo'] != true) return;
    if (member['papel'] == 'proprietario') {
      throw StateError(
        'O proprietário não sai do grupo. Transfira o grupo a outro '
        'integrante ou exclua o grupo.',
      );
    }
    // Sai das listas abertas enquanto o vínculo ainda está ativo, para que a
    // fila de espera seja promovida como num cancelamento comum.
    final matches = _matches;
    if (matches == null) throw StateError('Saída indisponível.');
    final open = await _firestore
        .collection('groups/$groupId/matches')
        .where('status', isEqualTo: 'aberta')
        .get(_server);
    for (final match in open.docs) {
      final entries = match.data()['inscricoes'] as Map? ?? const {};
      if (!entries.containsKey(uid)) continue;
      _checkSession(uid);
      await matches.cancel(groupId, match.id, operationId: createOperationId());
    }
    _checkSession(uid);
    // A cópia da foto sai antes do vínculo, enquanto a pessoa ainda é
    // integrante. Com o vínculo inativo ela já não seria lida; uma falha
    // aqui não impede a saída.
    try {
      await _firestore.doc('groups/$groupId/fotos/$uid').delete();
    } on FirebaseException {
      _checkSession(uid);
    }
    try {
      await selfRef.update({'ativo': false});
    } on FirebaseException catch (error, stack) {
      // A escrita pode ter sido aceita antes de a confirmação se perder na
      // reconexão. Não repete a saída nem os cancelamentos: confere o vínculo
      // original no servidor antes de mostrar a falha como resultado final.
      _checkSession(uid);
      try {
        final confirmed = await selfRef.get(_server);
        _checkSession(uid);
        if (confirmed.data()?['ativo'] == false &&
            !confirmed.metadata.isFromCache &&
            !confirmed.metadata.hasPendingWrites) {
          return;
        }
      } on FirebaseException {
        _checkSession(uid);
      }
      // Sem confirmação do servidor, preserva a falha original. Um valor
      // inativo só no cache ou com escrita pendente não comprova a saída.
      Error.throwWithStackTrace(error, stack);
    }
    _checkSession(uid);
  }

  @override
  Future<void> deleteGroup(String groupId) async {
    final uid = requireUid(_auth);
    final groupRef = _firestore.doc('groups/$groupId');
    final selfRef = groupRef.collection('members').doc(uid);
    // O vínculo primeiro: sem ele ativo, as regras negam a leitura do grupo.
    final self = (await selfRef.get(_server)).data();
    if (self == null || self['ativo'] != true) {
      throw StateError('Você não participa deste grupo.');
    }
    final group = (await groupRef.get(_server)).data();
    if (group == null ||
        group['ownerUid'] != uid ||
        self['papel'] != 'proprietario') {
      throw StateError('Apenas o proprietário pode excluir o grupo.');
    }

    // 1. Códigos revogados antes de listar os integrantes: ninguém entra
    // durante a exclusão.
    for (final kind in JoinCodeKind.values) {
      await revokeJoinCode(groupId, kind);
    }
    final legacy =
        (await groupRef.collection('private').doc('inviteState').get(_server))
            .data();
    if (legacy?['tokenHash'] case final String hash) {
      final ref = _firestore.doc('invites/$hash');
      final record = (await ref.get(_server)).data();
      if (record != null &&
          record['groupId'] == groupId &&
          record['revogado'] != true) {
        await ref.update({'revogado': true});
      }
    }

    // 2. Demais integrantes desvinculados em lotes. Uma nova tentativa retoma
    // daqui, porque o proprietário continua ativo até o fim.
    final others = [
      for (final member in await listMembers(groupId))
        if (member.uid != uid) groupRef.collection('members').doc(member.uid),
    ];
    for (var start = 0; start < others.length; start += _membersPerBatch) {
      _checkSession(uid);
      final batch = _firestore.batch();
      for (final ref in others.skip(start).take(_membersPerBatch)) {
        batch.update(ref, {'ativo': false});
      }
      await batch.commit();
    }

    // 3. O grupo é apagado junto com o vínculo do proprietário, como as regras
    // exigem. Partidas, temporadas e recibos ficam sem acesso: no plano Spark
    // não há como apagar subcoleções pelo servidor.
    _checkSession(uid);
    await (_firestore.batch()
          ..update(selfRef, {'ativo': false})
          ..delete(groupRef))
        .commit();
  }

  Future<void> _cleanOpenMatchesForRemovedMember(
    String groupId,
    String removedUid,
  ) async {
    final openMatches = await _firestore
        .collection('groups/$groupId/matches')
        .where('status', isEqualTo: 'aberta')
        .get(const GetOptions(source: Source.server));
    for (final doc in openMatches.docs) {
      final entries = Map<String, dynamic>.from(
        doc.data()['inscricoes'] as Map? ?? {},
      );
      if (!entries.containsKey(removedUid)) continue;
      await _applyMatchMaintenance(
        groupId,
        doc.id,
        'limparInativo',
        target: removedUid,
      );
      for (final category in ['linha', 'goleiro']) {
        for (var i = 0; i < 100; i++) {
          final current = (await doc.reference.get(
            const GetOptions(source: Source.server),
          )).data();
          if (current == null || current['status'] != 'aberta') break;
          final queue =
              current[category == 'linha' ? 'esperaLinha' : 'esperaGoleiros']
                  as List;
          final count =
              (current[category == 'linha' ? 'linha' : 'goleiros'] as List)
                  .length;
          final capacity = category == 'linha'
              ? (current['limiteJogadores'] as int) -
                    (current['limiteGoleiros'] as int)
              : current['limiteGoleiros'] as int;
          if (queue.isEmpty || count >= capacity) break;
          await _applyMatchMaintenance(
            groupId,
            doc.id,
            'avancarFila',
            category: category,
          );
        }
      }
    }
  }

  Future<void> _applyMatchMaintenance(
    String groupId,
    String matchId,
    String type, {
    String? category,
    String? target,
  }) async {
    final uid = requireUid(_auth);
    final ref = _firestore.doc('groups/$groupId/matches/$matchId');
    final operationId = createOperationId();
    final receipt = ref.collection('operations').doc('${uid}_$operationId');
    await _firestore.runTransaction((tx) async {
      final d = (await tx.get(ref)).data();
      if (d == null || d['status'] != 'aberta') return;
      final entries = Map<String, dynamic>.from(d['inscricoes'] as Map);
      final lists = {
        for (final k in ['linha', 'goleiros', 'esperaLinha', 'esperaGoleiros'])
          k: List<String>.from(d[k] as List),
      };
      final c = category ?? 'linha';
      String? promoted;
      if (type == 'limparInativo') {
        if (target == null || !entries.containsKey(target)) return;
        for (final list in lists.values) {
          list.remove(target);
        }
        entries.remove(target);
      } else if (type == 'avancarFila') {
        final confirmed = lists[c == 'linha' ? 'linha' : 'goleiros']!;
        final waiting = lists[c == 'linha' ? 'esperaLinha' : 'esperaGoleiros']!;
        final capacity = c == 'linha'
            ? (d['limiteJogadores'] as int) - (d['limiteGoleiros'] as int)
            : d['limiteGoleiros'] as int;
        if (waiting.isEmpty || confirmed.length >= capacity) return;
        promoted = waiting.removeAt(0);
        confirmed.add(promoted);
      }
      final op = {
        'id': operationId,
        'autorUid': uid,
        'tipo': type,
        'categoria': c,
        'alvoUid': type == 'limparInativo' ? target : promoted,
      };
      final version = (d['versaoElenco'] as int) + 1;
      final status = entries.containsKey(uid)
          ? (lists['linha']!.contains(uid) || lists['goleiros']!.contains(uid)
                ? 'confirmado'
                : 'espera')
          : 'cancelado';
      tx.update(ref, {
        ...lists,
        'inscricoes': entries,
        'proximaOrdem': d['proximaOrdem'] as int,
        'versaoElenco': version,
        'confirmadosLinha': lists['linha']!.length,
        'confirmadosGoleiros': lists['goleiros']!.length,
        'ultimaOperacao': op,
        'atualizadoEm': FieldValue.serverTimestamp(),
      });
      tx.set(receipt, {
        ...op,
        'versaoElenco': version,
        'status': status,
        'criadoEm': FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  Future<GroupRanking> getGroupRanking(String groupId) async {
    final uid = requireUid(_auth);
    void checkSession() {
      if (requireUid(_auth) != uid) {
        throw StateError('A sessão mudou. Entre novamente.');
      }
    }

    // Duas rodadas ao servidor. Na primeira, o vínculo, os integrantes, a
    // temporada e as partidas encerradas, que não dependem uns dos outros; na
    // segunda, o que depende deles. Todas as leituras exigem vínculo ativo.
    // `Future.wait` repassa a primeira falha original e descarta as demais.
    final first = await Future.wait<Object?>([
      getGroup(groupId),
      listMembers(groupId),
      _firestore
          .doc('groups/$groupId/seasonState/current')
          .get(const GetOptions(source: Source.server)),
      _firestore
          .collection('groups/$groupId/matches')
          .where('status', isEqualTo: 'finalizada')
          .get(const GetOptions(source: Source.server)),
    ]);
    checkSession();
    final members = first[1] as List<GroupMember>;
    final season = (first[2] as DocumentSnapshot<Map<String, dynamic>>).data();
    final finishedSnapshot = first[3] as QuerySnapshot<Map<String, dynamic>>;
    final seasonNumber = season?['numero'] as int? ?? 1;
    final seasonStart = (season?['inicio'] as Timestamp?)?.toDate();

    // A temporada atual considera somente partidas encerradas desde o seu início.
    final seasonMatches = finishedSnapshot.docs.where((doc) {
      if (seasonStart == null) return true;
      final finished = (doc.data()['jogo'] as Map?)?['finalizadaEm'];
      return finished is Timestamp && !finished.toDate().isBefore(seasonStart);
    });

    final attributesLoad = Future.wait(
      members.map((member) async {
        final doc = await _firestore
            .doc('playerStats/${member.uid}')
            .get(const GetOptions(source: Source.server));
        final career = PlayerCareer.fromMap(doc.data());
        return MapEntry<String, PlayerAttributes>(
          member.uid,
          career.attributes,
        );
      }),
    );
    final matchesLoad = Future.wait(seasonMatches.map(_matchRecord));
    final second = await Future.wait<Object>([attributesLoad, matchesLoad]);
    checkSession();
    final attributesEntries =
        second[0] as List<MapEntry<String, PlayerAttributes>>;
    final matchRecords = second[1] as List<GroupMatchRecord>;

    return GroupRanking.calculate(
      members: members,
      attributesByUid: Map<String, PlayerAttributes>.fromEntries(
        attributesEntries,
      ),
      matches: matchRecords,
      seasonNumber: seasonNumber,
      seasonStart: seasonStart,
    );
  }

  /// Placar, rodízio e desempenho de cada jogador de uma partida encerrada,
  /// lidos do sorteio que valeu para a súmula.
  Future<GroupMatchRecord> _matchRecord(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) async {
    final data = doc.data();
    final drawId = data['sorteioAtual'] as String?;
    final game = Map<String, dynamic>.from(data['jogo'] as Map? ?? {});
    final scoreA = game['placarA'];
    final scoreB = game['placarB'];
    if (drawId == null || drawId.isEmpty || scoreA is! int || scoreB is! int) {
      throw const FormatException('Partida finalizada inválida no grupo.');
    }
    final playersSnapshot = await doc.reference
        .collection('lineups')
        .doc(drawId)
        .collection('players')
        .get(const GetOptions(source: Source.server));
    final players = playersSnapshot.docs
        .map((p) => GroupMatchPlayerRecord.fromMap(p.data()))
        .toList(growable: false);
    final finished = game['finalizadaEm'];
    return GroupMatchRecord(
      matchId: doc.id,
      scoreA: scoreA,
      scoreB: scoreB,
      players: players,
      rotation: game['rodizio'] is Map
          ? TeamRotation.fromMap(
              Map<String, dynamic>.from(game['rodizio'] as Map),
            )
          : null,
      finishedAt: finished is Timestamp ? finished.toDate() : null,
    );
  }

  @override
  Future<List<GroupMatchRecord>> listMatchRecords(String groupId) async {
    final uid = requireUid(_auth);
    final finished = await _firestore
        .collection('groups/$groupId/matches')
        .where('status', isEqualTo: 'finalizada')
        .get(const GetOptions(source: Source.server));
    final records = await Future.wait(finished.docs.map(_matchRecord));
    if (requireUid(_auth) != uid) {
      throw StateError('A sessão mudou. Entre novamente.');
    }
    return GroupMatchRecord.byFinish(records);
  }

  HallOfFameSeason _season(Map<String, dynamic> d) => HallOfFameSeason.fromMap(
    d,
    startedAt: (d['inicio'] as Timestamp).toDate(),
    endedAt: (d['fim'] as Timestamp).toDate(),
  );

  @override
  Future<List<HallOfFameSeason>> listSeasons(String groupId) async {
    requireUid(_auth);
    final snapshot = await _firestore
        .collection('groups/$groupId/seasons')
        .orderBy('numero', descending: true)
        .limit(50)
        .get(const GetOptions(source: Source.server));
    return snapshot.docs.map((d) => _season(d.data())).toList();
  }

  @override
  Future<HallOfFameSeason> closeSeason(
    String groupId, {
    required String name,
  }) async {
    final uid = requireUid(_auth);
    final title = name.trim();
    if (title.isEmpty || title.length > 40) {
      throw ArgumentError('Use um nome de 1 a 40 caracteres.');
    }
    final ranking = await getGroupRanking(groupId);
    if (requireUid(_auth) != uid) {
      throw StateError('A sessão mudou. Entre novamente.');
    }
    final number = ranking.seasonNumber;
    final stateRef = _firestore.doc('groups/$groupId/seasonState/current');
    final seasonRef = _firestore.doc('groups/$groupId/seasons/$number');
    await _firestore.runTransaction((tx) async {
      final state = (await tx.get(stateRef)).data();
      if ((state?['numero'] as int? ?? 1) != number) {
        throw StateError(
          'Esta temporada já foi encerrada em outro aparelho. Atualize o ranking.',
        );
      }
      final start =
          state?['inicio'] as Timestamp? ??
          (await tx.get(_firestore.doc('groups/$groupId'))).data()!['criadoEm']
              as Timestamp;
      tx.set(seasonRef, {
        'numero': number,
        'nome': title,
        'inicio': start,
        'fim': FieldValue.serverTimestamp(),
        'encerradaPorUid': uid,
        'partidas': ranking.completedMatches,
        'destaques': HallOfFameSeason.highlightsFrom(ranking),
      });
      tx.set(stateRef, {
        'numero': number + 1,
        'inicio': FieldValue.serverTimestamp(),
        'encerradaPorUid': uid,
      });
    });
    final saved = await seasonRef.get(const GetOptions(source: Source.server));
    return _season(saved.data()!);
  }
}
