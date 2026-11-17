import '../../cards/domain/player_career.dart';

import 'dart:typed_data';

import '../domain/avatar.dart';
import '../../cards/domain/player_attributes.dart';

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
    final career = PlayerCareer.fromMap(
      (await _firestore
              .doc('playerStats/$uid')
              .get(const GetOptions(source: Source.server)))
          .data(),
    );
    return UserProfile(
      uid: uid,
      name: data['nome'] as String,
      nickname: data['apelido'] as String,
      position: data['posicaoPreferida'] as String,
      attributes: career.attributes,
    );
  }

  @override
  Stream<PlayerCareer> watchCareer(String uid) => _firestore
      .doc('playerStats/$uid')
      .snapshots(includeMetadataChanges: true)
      .where((s) => !s.metadata.isFromCache && !s.metadata.hasPendingWrites)
      .map((s) => PlayerCareer.fromMap(s.data()));
  @override
  Stream<Uint8List?> watchAvatar(String uid) => _firestore
      .doc('users/$uid/media/avatar')
      .snapshots(includeMetadataChanges: true)
      .where((s) => !s.metadata.isFromCache && !s.metadata.hasPendingWrites)
      .map((snapshot) {
        final data = snapshot.data();
        if (data == null) return null;
        final blob = data['jpeg'];
        if (blob is! Blob) {
          throw const FormatException('Foto de perfil inválida.');
        }
        final bytes = blob.bytes;
        AvatarLimits.validate(bytes);
        return bytes;
      });
  @override
  Future<void> saveProfile(
    UserProfile profile, {
    Uint8List? avatarBytes,
    bool removeAvatar = false,
  }) async {
    if (avatarBytes != null) {
      AvatarLimits.validate(avatarBytes);
    }
    if (avatarBytes != null && removeAvatar) {
      throw ArgumentError('Escolha substituir ou remover a foto.');
    }
    final ref = _firestore.doc('users/${profile.uid}');
    await _firestore.runTransaction((tx) async {
      final old = (await tx.get(ref)).data();
      final statsRef = _firestore.doc('playerStats/${profile.uid}');
      final career = await tx.get(statsRef);
      final ids = List<String>.from(old?['groupIds'] as List? ?? []);
      final members = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final id in ids) {
        members.add(
          await tx.get(_firestore.doc('groups/$id/members/${profile.uid}')),
        );
      }
      final now = FieldValue.serverTimestamp();
      tx.set(ref, {
        'atributos': old?['atributos'] ?? const PlayerAttributes().toMap(),
        'nome': profile.name.trim(),
        'apelido': profile.nickname.trim(),
        'fotoUrl': '',
        'posicaoPreferida': profile.position,
        'criadoEm': old?['criadoEm'] ?? now,
        'atualizadoEm': now,
        'groupIds': ids,
        'ultimoGrupo': old?['ultimoGrupo'] ?? '',
      });
      if (!career.exists) {
        tx.set(statsRef, {
          ...const PlayerCareer().toMap(),
          'ultimaAplicacao': null,
          'atualizadoEm': now,
        });
      }
      final photo = ref.collection('media').doc('avatar');
      if (removeAvatar) {
        tx.delete(photo);
      } else if (avatarBytes != null) {
        tx.set(photo, {
          'jpeg': Blob(avatarBytes),
          'mime': 'image/jpeg',
          'width': AvatarLimits.edge,
          'height': AvatarLimits.edge,
          'atualizadoEm': now,
        });
      }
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
