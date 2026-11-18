import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/firebase/spark_documents.dart';
import '../../../core/utils/operation_id.dart';
import '../../cards/domain/player_attributes.dart';
import '../../cards/domain/player_career.dart';
import '../domain/group_ranking.dart';
import '../domain/group_repository.dart';

final class FirebaseGroupRepository implements GroupRepository {
  FirebaseGroupRepository(this._firestore, this._auth);
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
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
  );
  @override
  Future<PeladaGroup> getGroup(String groupId) async {
    final uid = requireUid(_auth);
    final data = await _firestore
        .doc('groups/$groupId')
        .get(const GetOptions(source: Source.server));
    final member = await _firestore
        .doc('groups/$groupId/members/$uid')
        .get(const GetOptions(source: Source.server));
    if (!data.exists || member.data()?['ativo'] != true) {
      throw StateError('Você não participa deste grupo.');
    }
    return _group(groupId, data.data()!, member.data()!);
  }

  @override
  Future<PeladaGroup> getSummary(String groupId) => getGroup(groupId);
  @override
  Future<List<PeladaGroup>> listMyGroups() async {
    final user = await _firestore
        .doc('users/${requireUid(_auth)}')
        .get(const GetOptions(source: Source.server));
    final ids = List<String>.from(user.data()?['groupIds'] as List? ?? []);
    final groups = <PeladaGroup>[];
    for (final id in ids) {
      final member = await _firestore
          .doc('groups/$id/members/${requireUid(_auth)}')
          .get(const GetOptions(source: Source.server));
      if (member.data()?['ativo'] == true) {
        groups.add(await getGroup(id));
      }
    }
    return groups..sort((a, b) => a.name.compareTo(b.name));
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

  @override
  Future<GroupInvite> createInvite(String groupId) async {
    final uid = requireUid(_auth), random = Random.secure();
    final code = base64UrlEncode(List.generate(32, (_) => random.nextInt(256)))
        .replaceAll('=', '');
    final hash = inviteHash(code),
        invite = _firestore.doc('invites/${inviteHash(code)}');
    final state = _firestore.doc('groups/$groupId/private/inviteState');
    await _firestore.runTransaction((tx) async {
      final old = (await tx.get(state)).data();
      final oldRef = old == null
          ? null
          : _firestore.doc('invites/${old['tokenHash'] as String}');
      final previous = oldRef == null ? null : await tx.get(oldRef);
      if (previous?.exists == true) tx.update(oldRef!, {'revogado': true});
      tx.set(invite, {
        'groupId': groupId,
        'criadoPorUid': uid,
        'criadoEm': FieldValue.serverTimestamp(),
        'revogado': false,
        'usadoPorUid': null,
        'usadoEm': null,
      });
      tx.set(state, {'tokenHash': hash});
    });
    final created = (await invite.get(const GetOptions(source: Source.server)))
        .data()!;
    return GroupInvite(
      code: code,
      expiresAt: (created['criadoEm'] as Timestamp).toDate().add(
        const Duration(hours: 24),
      ),
    );
  }

  @override
  Future<void> revokeInvite(String groupId, String code) async {
    final ref = _firestore.doc('invites/${inviteHash(code)}');
    await _firestore.runTransaction((tx) async {
      final record = (await tx.get(ref)).data();
      if (record == null || record['groupId'] != groupId) {
        throw StateError('Convite inválido.');
      }
      if (record['revogado'] != true) tx.update(ref, {'revogado': true});
    });
  }

  @override
  Future<PeladaGroup> joinByInvite(String code) async {
    if (!RegExp(r'^[a-zA-Z0-9_-]{43}$').hasMatch(code.trim())) {
      throw StateError('Convite inválido.');
    }
    final uid = requireUid(_auth), hash = inviteHash(code.trim());
    final invite = _firestore.doc('invites/$hash');
    final groupId = await _firestore.runTransaction<String>((tx) async {
      final invitation = (await tx.get(invite)).data();
      if (invitation == null) throw StateError('Convite inválido.');
      final id = invitation['groupId'] as String;
      final ref = _firestore.doc('groups/$id/members/$uid');
      final member = await tx.get(ref);
      final user = _firestore.doc('users/$uid'),
          profile = (await tx.get(_firestore.doc('users/$uid'))).data();
      if (member.exists) {
        if (member.data()?['ativo'] != true) {
          throw StateError('Seu vínculo está inativo.');
        }
        return id;
      }
      if (profile == null) throw StateError('Complete seu perfil.');
      tx.set(ref, memberData(profile, 'jogador', hash: hash));
      tx.update(user, groupEntry(profile, id));
      tx.update(invite, {
        'usadoPorUid': uid,
        'usadoEm': FieldValue.serverTimestamp(),
      });
      return id;
    });
    return getGroup(groupId);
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
      await _applyMatchMaintenance(groupId, doc.id, 'limparInativo', target: removedUid);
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

    await getGroup(groupId);
    checkSession();
    final members = await listMembers(groupId);
    checkSession();

    final attributesEntries = await Future.wait(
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
    checkSession();

    final finishedSnapshot = await _firestore
        .collection('groups/$groupId/matches')
        .where('status', isEqualTo: 'finalizada')
        .get(const GetOptions(source: Source.server));
    checkSession();

    final matchRecords = await Future.wait(
      finishedSnapshot.docs.map((doc) async {
        final data = doc.data();
        final drawId = data['sorteioAtual'] as String?;
        final game = Map<String, dynamic>.from(data['jogo'] as Map? ?? {});
        final scoreA = game['placarA'];
        final scoreB = game['placarB'];
        if (drawId == null ||
            drawId.isEmpty ||
            scoreA is! int ||
            scoreB is! int) {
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
        return GroupMatchRecord(
          matchId: doc.id,
          scoreA: scoreA,
          scoreB: scoreB,
          players: players,
        );
      }),
    );
    checkSession();

    return GroupRanking.calculate(
      members: members,
      attributesByUid: Map<String, PlayerAttributes>.fromEntries(
        attributesEntries,
      ),
      matches: matchRecords,
    );
  }
}
