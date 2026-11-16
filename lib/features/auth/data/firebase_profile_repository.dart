import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../domain/profile_repository.dart';

final class FirebaseProfileRepository implements ProfileRepository {
  FirebaseProfileRepository(this._firestore, this._functions);
  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;
  @override
  Future<UserProfile?> getProfile(String uid) async {
    final snapshot = await _firestore
        .doc('users/$uid')
        .get(const GetOptions(source: Source.server));
    final data = snapshot.data();
    if (data == null) return null;
    final name = data['nome'];
    final nickname = data['apelido'];
    final position = data['posicaoPreferida'];
    if (name is! String || nickname is! String || position is! String) {
      throw const FormatException('Dados de perfil inválidos.');
    }
    return UserProfile(
      uid: uid,
      name: name,
      nickname: nickname,
      position: position,
    );
  }

  @override
  Future<void> saveProfile(UserProfile profile) async {
    await _functions.httpsCallable('salvarPerfil').call({
      'nome': profile.name,
      'apelido': profile.nickname,
      'posicaoPreferida': profile.position,
    });
  }
}
