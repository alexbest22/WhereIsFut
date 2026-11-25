import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/firebase/spark_documents.dart';
import '../../cards/domain/player_career.dart';
import '../../matches/domain/mvp_vote.dart';
import '../domain/match_history.dart';

final class FirebaseMatchHistoryRepository implements MatchHistoryRepository {
  FirebaseMatchHistoryRepository(this._db, this._auth, this.uid);
  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final String uid;

  void _session() {
    if (requireUid(_auth) != uid) {
      throw StateError('A sessão mudou. Entre novamente.');
    }
  }

  @override
  Future<MatchHistoryPage> loadPage({String? afterResultId}) async {
    _session();
    final results = _db.collection('playerStats/$uid/results');
    var query = results
        .orderBy('criadoEm', descending: true)
        .orderBy(FieldPath.documentId, descending: true)
        .limit(MatchHistoryRepository.pageSize);
    if (afterResultId != null) {
      if (afterResultId.isEmpty || afterResultId.contains('/')) {
        throw ArgumentError('Página de histórico inválida.');
      }
      // O snapshot preserva a precisão do Timestamp, inclusive em empates.
      final cursor = await results
          .doc(afterResultId)
          .get(const GetOptions(source: Source.server));
      _session();
      if (!cursor.exists) {
        throw StateError('Atualize o histórico para continuar.');
      }
      query = query.startAfterDocument(cursor);
    }
    final snapshot = await query.get(const GetOptions(source: Source.server));
    _session();
    final entries = snapshot.docs
        .map((doc) {
          final data = doc.data(), date = data['criadoEm'];
          if (date is! Timestamp || data['uid'] != uid) {
            throw const FormatException('Registro de partida inválido.');
          }
          return MatchHistoryEntry.fromMap(
            doc.id,
            data,
            recordedAt: date.toDate(),
          );
        })
        .toList(growable: false);
    final awards = await _mvpAwards(
      entries.map((e) => e.matchId).toSet().toList(growable: false),
    );
    return MatchHistoryPage(
      entries: entries,
      nextResultId: entries.length == MatchHistoryRepository.pageSize
          ? entries.last.id
          : null,
      mvpAwards: awards,
    );
  }

  /// Prêmios ficam em `premios`, separados dos recibos de partida lidos pelos
  /// APKs anteriores. Uma consulta por página, limitada às partidas exibidas.
  Future<Map<String, MvpHistoryAward>> _mvpAwards(List<String> matchIds) async {
    if (matchIds.isEmpty) return const {};
    try {
      final snapshot = await _db
          .collection('playerStats/$uid/premios')
          .where('matchId', whereIn: matchIds)
          .limit(MatchHistoryRepository.pageSize)
          .get(const GetOptions(source: Source.server));
      _session();
      final awards = <String, MvpHistoryAward>{};
      for (final doc in snapshot.docs) {
        final data = doc.data(), matchId = data['matchId'];
        if (data['tipo'] != 'mvp' || data['uid'] != uid || matchId is! String) {
          continue;
        }
        final before =
                PlayerCareer.fromMap(
                      Map<String, dynamic>.from(data['antes'] as Map),
                    ).toMap()['xp']
                    as Map,
            after =
                PlayerCareer.fromMap(
                      Map<String, dynamic>.from(data['depois'] as Map),
                    ).toMap()['xp']
                    as Map;
        awards[matchId] = MvpHistoryAward(
          votes: data['votos'] as int? ?? 0,
          earnedXp: {
            for (final key in PlayerCareer.keys)
              key: (after[key] as int) - (before[key] as int),
          },
        );
      }
      return awards;
    } on FirebaseException catch (e) {
      // Sem as regras da votação publicadas, o histórico continua sem os selos.
      if (e.code == 'permission-denied') return const {};
      rethrow;
    }
  }
}
