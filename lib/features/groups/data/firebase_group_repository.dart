import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../domain/group_repository.dart';

final class FirebaseGroupRepository implements GroupRepository {
  FirebaseGroupRepository(this._firestore, this._functions);

  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;

  PeladaGroup _group(String id, Map<String, dynamic> data) {
    final name = data['nomeGrupo'];
    final location = data['local'];
    if (name is! String || location is! String) {
      throw const FormatException('Dados de grupo inválidos.');
    }
    return PeladaGroup(id: id, name: name, location: location);
  }

  @override
  Future<PeladaGroup> getGroup(String groupId) async {
    final document = await _firestore
        .collection('groups')
        .doc(groupId)
        .get(const GetOptions(source: Source.server));
    final data = document.data();
    if (data == null) throw StateError('Grupo não encontrado.');
    return _group(document.id, data);
  }

  @override
  Future<PeladaGroup> getSummary(String groupId) async {
    final response = await _functions.httpsCallable('obterResumoGrupo').call({
      'groupId': groupId,
    });
    final data = Map<String, dynamic>.from(response.data as Map);
    return _group(data['groupId'] as String, data);
  }
}
