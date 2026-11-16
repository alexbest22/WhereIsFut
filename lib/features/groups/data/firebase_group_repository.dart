import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/firebase/spark_documents.dart';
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
}
