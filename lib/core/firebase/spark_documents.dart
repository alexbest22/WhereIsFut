import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

String stableId(String value) =>
    sha256.convert(utf8.encode(value)).toString().substring(0, 32);
String inviteHash(String value) =>
    sha256.convert(utf8.encode(value)).toString();
String requireUid(FirebaseAuth auth) {
  final uid = auth.currentUser?.uid;
  if (uid == null) throw StateError('Entre na sua conta para continuar.');
  return uid;
}

Map<String, dynamic> memberData(
  Map<String, dynamic> profile,
  String role, {
  String? hash,
}) => {
  'papel': role,
  'ativo': true,
  'nomeExibicao': profile['apelido'] == ''
      ? profile['nome']
      : profile['apelido'],
  'fotoUrl': '',
  'posicaoNoGrupo': profile['posicaoPreferida'],
  'notaHabilidade': 3,
  'tipo': 'avulso',
  'entrouEm': FieldValue.serverTimestamp(),
  'inviteHash': hash,
};
Map<String, dynamic> groupEntry(Map<String, dynamic> profile, String groupId) {
  final ids = List<String>.from(profile['groupIds'] as List);
  if (ids.length >= 50) throw StateError('Você atingiu o limite de 50 grupos.');
  return {
    'groupIds': [...ids, groupId],
    'ultimoGrupo': groupId,
    'atualizadoEm': FieldValue.serverTimestamp(),
  };
}
