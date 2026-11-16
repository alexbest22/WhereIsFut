import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/match_repository.dart';

final class FirebaseMatchRepository implements MatchRepository {
  FirebaseMatchRepository(this._firestore);

  final FirebaseFirestore _firestore;

  @override
  Future<List<FootballMatch>> listMatches(String groupId) async {
    final snapshot = await _firestore
        .collection('groups')
        .doc(groupId)
        .collection('matches')
        .orderBy('dataHora')
        .get(const GetOptions(source: Source.server));
    return snapshot.docs
        .map((document) {
          final data = document.data();
          final date = data['dataHora'];
          final maxPlayers = data['limiteJogadores'];
          final maxGoalkeepers = data['limiteGoleiros'];
          if (date is! Timestamp ||
              maxPlayers is! int ||
              maxGoalkeepers is! int) {
            throw const FormatException('Dados de partida inválidos.');
          }
          final status = switch (data['status']) {
            'aberta' => MatchStatus.aberta,
            'em_andamento' => MatchStatus.emAndamento,
            'finalizada' => MatchStatus.finalizada,
            _ => throw const FormatException('Estado de partida inválido.'),
          };
          return FootballMatch(
            id: document.id,
            groupId: groupId,
            startsAt: date.toDate(),
            maxPlayers: maxPlayers,
            maxGoalkeepers: maxGoalkeepers,
            status: status,
          );
        })
        .toList(growable: false);
  }
}
