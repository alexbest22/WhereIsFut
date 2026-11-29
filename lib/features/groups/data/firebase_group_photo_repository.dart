import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../../core/firebase/spark_documents.dart';
import '../../auth/domain/avatar.dart';
import '../domain/group_photos.dart';

final class FirebaseGroupPhotoRepository implements GroupPhotoRepository {
  FirebaseGroupPhotoRepository(this._firestore, this._auth);
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  static const _server = GetOptions(source: Source.server);

  DocumentReference<Map<String, dynamic>> _copy(String g, String uid) =>
      _firestore.doc('groups/$g/fotos/$uid');

  static Uint8List? _jpeg(Map<String, dynamic>? data) {
    final blob = data?['jpeg'];
    if (blob is! Blob) return null;
    try {
      AvatarLimits.validate(blob.bytes);
      return blob.bytes;
    } on FormatException {
      return null;
    }
  }

  @override
  Future<Map<String, Uint8List>> load(String groupId, List<String> uids) async {
    requireUid(_auth);
    final photos = await Future.wait(
      uids.toSet().map((uid) async {
        try {
          return MapEntry(uid, _jpeg((await _copy(groupId, uid).get()).data()));
        } on FirebaseException {
          // Sem foto visível: quem saiu do grupo ou nunca publicou.
          return MapEntry<String, Uint8List?>(uid, null);
        }
      }),
    );
    return {for (final MapEntry(:key, :value) in photos) key: ?value};
  }

  @override
  Future<void> syncMine(String groupId) async {
    final uid = requireUid(_auth);
    final copy = _copy(groupId, uid);
    final results = await Future.wait([
      _firestore.doc('users/$uid/media/avatar').get(_server),
      copy.get(_server),
    ]);
    if (requireUid(_auth) != uid) return;
    final avatar = _jpeg(results[0].data()), current = _jpeg(results[1].data());
    if (avatar == null) {
      if (results[1].exists) await copy.delete();
      return;
    }
    if (current != null && listEquals(current, avatar)) return;
    await copy.set({
      'jpeg': Blob(avatar),
      'mime': 'image/jpeg',
      'width': AvatarLimits.edge,
      'height': AvatarLimits.edge,
      'atualizadoEm': FieldValue.serverTimestamp(),
    });
  }
}
