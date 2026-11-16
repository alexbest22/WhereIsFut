import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/profile_repository.dart';

final class FirebaseProfileRepository implements ProfileRepository {
  FirebaseProfileRepository(this._firestore);
  final FirebaseFirestore _firestore;
  @override
  Future<UserProfile?> getProfile(String uid) async {
    final data =
        (await _firestore
                .doc('users/$uid')
                .get(const GetOptions(source: Source.server)))
            .data();
    if (data == null) return null;
    return UserProfile(
      uid: uid,
      name: data['nome'] as String,
      nickname: data['apelido'] as String,
      position: data['posicaoPreferida'] as String,
    );
  }

  @override
  Future<void> saveProfile(UserProfile profile) async {
    final ref = _firestore.doc('users/${profile.uid}');
    await _firestore.runTransaction((tx) async {
      final old = (await tx.get(ref)).data();
      final ids = List<String>.from(old?['groupIds'] as List? ?? []);
      final members = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final id in ids) {
        members.add(
          await tx.get(_firestore.doc('groups/$id/members/${profile.uid}')),
        );
      }
      final now = FieldValue.serverTimestamp();
      tx.set(ref, {
        'nome': profile.name.trim(),
        'apelido': profile.nickname.trim(),
        'fotoUrl': '',
        'posicaoPreferida': profile.position,
        'criadoEm': old?['criadoEm'] ?? now,
        'atualizadoEm': now,
        'groupIds': ids,
        'ultimoGrupo': old?['ultimoGrupo'] ?? '',
      });
      for (final member in members) {
        if (member.exists) {
          tx.update(member.reference, {
            'nomeExibicao': profile.nickname.trim().isEmpty
                ? profile.name.trim()
                : profile.nickname.trim(),
            'fotoUrl': '',
          });
        }
      }
    });
  }
}
