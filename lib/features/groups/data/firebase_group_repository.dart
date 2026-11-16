import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../domain/group_repository.dart';

final class FirebaseGroupRepository implements GroupRepository {
  FirebaseGroupRepository(this._firestore, this._functions, this._auth);
  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;
  final FirebaseAuth _auth;
  PeladaGroup _group(String id, Map<String, dynamic> data) {
    final name = data['nomeGrupo'];
    final location = data['local'];
    final day = data['diaSemana'];
    final time = data['horarioPadrao'];
    final zone = data['fusoHorario'];
    final role = switch (data['papel']) {
      'proprietario' => GroupRole.proprietario,
      'administrador' => GroupRole.administrador,
      'jogador' => GroupRole.jogador,
      _ => throw const FormatException('Papel de grupo inválido.'),
    };
    if (name is! String ||
        location is! String ||
        day is! int ||
        time is! String ||
        zone is! String) {
      throw const FormatException('Dados de grupo inválidos.');
    }
    return PeladaGroup(
      id: id,
      name: name,
      location: location,
      weekday: day,
      startTime: time,
      timeZone: zone,
      role: role,
    );
  }

  Future<Map<String, dynamic>> _call(
    String name,
    Map<String, dynamic> data,
  ) async {
    final result = await _functions.httpsCallable(name).call(data);
    return Map<String, dynamic>.from(result.data as Map);
  }

  PeladaGroup _result(Map<String, dynamic> data) =>
      _group(data['groupId'] as String, data);
  @override
  Future<PeladaGroup> getGroup(String groupId) async {
    final ref = _firestore.collection('groups').doc(groupId);
    final record = await ref.get(const GetOptions(source: Source.server));
    final data = record.data();
    if (data == null) throw StateError('Grupo não encontrado.');
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
    }
    final member = await ref
        .collection('members')
        .doc(uid)
        .get(const GetOptions(source: Source.server));
    return _group(record.id, {...data, 'papel': member.data()?['papel']});
  }

  @override
  Future<PeladaGroup> getSummary(String groupId) async =>
      _result(await _call('obterResumoGrupo', {'groupId': groupId}));
  @override
  Future<List<PeladaGroup>> listMyGroups() async {
    final result = await _call('listarMeusGrupos', {});
    return (result['groups'] as List)
        .map((item) => _result(Map<String, dynamic>.from(item as Map)))
        .toList(growable: false);
  }

  @override
  Future<PeladaGroup> createGroup(
    GroupDraft draft, {
    required String operationId,
  }) async => _result(
    await _call('criarGrupo', {
      'operationId': operationId,
      'nomeGrupo': draft.name,
      'local': draft.location,
      'diaSemana': draft.weekday,
      'horarioPadrao': draft.startTime,
      'fusoHorario': draft.timeZone,
    }),
  );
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
    final data = await _call('criarConvite', {'groupId': groupId});
    return GroupInvite(
      code: data['codigo'] as String,
      expiresAt: DateTime.parse(data['expiraEm'] as String),
    );
  }

  @override
  Future<void> revokeInvite(String groupId, String code) async {
    await _call('revogarConvite', {'groupId': groupId, 'codigo': code});
  }

  @override
  Future<PeladaGroup> joinByInvite(String code) async =>
      _result(await _call('entrarPorConvite', {'codigo': code}));
}
