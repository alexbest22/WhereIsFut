import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/match_reminder.dart';
import '../domain/reminder_service.dart';

/// Partidas que podem gerar lembrete: as próximas e as encerradas há pouco.
/// Uma consulta por grupo (até 20 partidas) e, só para a votação ainda
/// aberta, a leitura do próprio voto.
final class FirebaseReminderSource implements ReminderSource {
  FirebaseReminderSource(this._db);
  final FirebaseFirestore _db;

  static const _server = GetOptions(source: Source.server);

  /// Cobre a súmula de até 4 h encerrada há menos de 2 h.
  static const _lookBack = Duration(hours: 8);

  @override
  Future<List<ReminderMatch>> load(
    String uid,
    List<ReminderGroup> groups,
    DateTime now,
  ) async {
    final perGroup = await Future.wait(
      groups.map((group) async {
        final snapshot = await _db
            .collection('groups/${group.id}/matches')
            .where(
              'dataHora',
              isGreaterThanOrEqualTo: Timestamp.fromDate(
                now.subtract(_lookBack),
              ),
            )
            .orderBy('dataHora')
            .limit(20)
            .get(_server);
        return Future.wait(
          snapshot.docs.map((doc) => _match(uid, group.id, doc, now)),
        );
      }),
    );
    return [for (final matches in perGroup) ...matches.nonNulls];
  }

  Future<ReminderMatch?> _match(
    String uid,
    String groupId,
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    DateTime now,
  ) async {
    final d = doc.data();
    final startsAt = (d['dataHora'] as Timestamp?)?.toDate();
    if (startsAt == null) return null;
    final status = d['status'];
    final confirmed = [
      ...List<String>.from(d['linha'] as List? ?? const []),
      ...List<String>.from(d['goleiros'] as List? ?? const []),
    ];
    final participant = confirmed.contains(uid);
    final finishedAt = status == 'finalizada'
        ? ((d['jogo'] as Map?)?['finalizadaEm'] as Timestamp?)?.toDate()
        : null;
    // O voto só é lido enquanto o lembrete do craque ainda pode valer.
    var voted = false;
    if (finishedAt != null &&
        participant &&
        finishedAt
            .add(mvpReminderWindow)
            .subtract(mvpReminderLead)
            .isAfter(now)) {
      voted =
          (await _db
                  .doc('groups/$groupId/matches/${doc.id}/mvpVotes/$uid')
                  .get(_server))
              .exists;
    }
    return ReminderMatch(
      groupId: groupId,
      matchId: doc.id,
      startsAt: startsAt,
      open: status == 'aberta',
      enrolled: (d['inscricoes'] as Map?)?.containsKey(uid) ?? false,
      finishedAt: finishedAt,
      participant: participant,
      voted: voted,
    );
  }
}
