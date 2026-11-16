import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../domain/match_repository.dart';

final class FirebaseMatchRepository implements MatchRepository {
  FirebaseMatchRepository(this._firestore, this._functions);
  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;
  CollectionReference<Map<String, dynamic>> _matches(String groupId) =>
      _firestore.collection('groups').doc(groupId).collection('matches');
  FootballMatch _match(
    String groupId,
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    if (data == null) throw StateError('Partida não encontrada.');
    final date = data['dataHora'];
    final total = data['limiteJogadores'];
    final keepers = data['limiteGoleiros'];
    final lineCount = data['confirmadosLinha'];
    final keeperCount = data['confirmadosGoleiros'];
    final version = data['versaoElenco'];
    if (date is! Timestamp ||
        total is! int ||
        keepers is! int ||
        lineCount is! int ||
        keeperCount is! int ||
        version is! int ||
        total < 1 ||
        keepers < 0 ||
        keepers > total) {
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
      maxPlayers: total,
      maxGoalkeepers: keepers,
      status: status,
      confirmedPlayers: lineCount,
      confirmedGoalkeepers: keeperCount,
      rosterVersion: version,
    );
  }

  AttendanceStatus _status(dynamic value) => switch (value) {
    'confirmado' => AttendanceStatus.confirmado,
    'espera' => AttendanceStatus.espera,
    'cancelado' => AttendanceStatus.cancelado,
    _ => throw const FormatException('Presença inválida.'),
  };
  @override
  Future<List<FootballMatch>> listMatches(String groupId) async {
    final snapshot = await _matches(groupId)
        .orderBy('dataHora', descending: true)
        .get(const GetOptions(source: Source.server));
    return snapshot.docs
        .map((document) => _match(groupId, document))
        .toList(growable: false);
  }

  @override
  Stream<List<FootballMatch>> watchMatches(String groupId) =>
      _matches(groupId)
          .orderBy('dataHora', descending: true)
          .snapshots(includeMetadataChanges: true)
          .where((snapshot) => !snapshot.metadata.isFromCache)
          .map(
            (snapshot) => snapshot.docs
                .map((document) => _match(groupId, document))
                .toList(growable: false),
          );
  @override
  Stream<FootballMatch> watchMatch(String groupId, String matchId) =>
      _matches(groupId)
          .doc(matchId)
          .snapshots(includeMetadataChanges: true)
          .where((snapshot) => !snapshot.metadata.isFromCache)
          .map((document) => _match(groupId, document));
  @override
  Stream<List<AttendanceEntry>> watchAttendance(
    String groupId,
    String matchId,
  ) =>
      _matches(groupId)
          .doc(matchId)
          .collection('attendance')
          .where('status', whereIn: ['confirmado', 'espera'])
          .snapshots(includeMetadataChanges: true)
          .where((snapshot) => !snapshot.metadata.isFromCache)
          .map((snapshot) {
            final entries = snapshot.docs.map((document) {
              final data = document.data();
              final order = data['ordemEntrada'];
              if (order is! int || order < 1) {
                throw const FormatException('Ordem de inscrição inválida.');
              }
              final category = switch (data['categoriaVaga']) {
                'linha' => SpotCategory.linha,
                'goleiro' => SpotCategory.goleiro,
                _ => throw const FormatException('Categoria inválida.'),
              };
              return AttendanceEntry(
                uid: document.id,
                status: _status(data['status']),
                category: category,
                order: order,
              );
            }).toList()..sort((a, b) => a.order.compareTo(b.order));
            return entries;
          });
  Future<Map<String, dynamic>> _call(
    String name,
    Map<String, dynamic> data,
  ) async {
    final response = await _functions.httpsCallable(name).call(data);
    return Map<String, dynamic>.from(response.data as Map);
  }

  @override
  Future<String> createMatch(
    String groupId,
    MatchDraft draft, {
    required String operationId,
  }) async {
    final data = await _call('criarPartida', {
      'groupId': groupId,
      'operationId': operationId,
      'dataHoraMillis': draft.startsAt.toUtc().millisecondsSinceEpoch,
      'limiteJogadores': draft.maxPlayers,
      'limiteGoleiros': draft.maxGoalkeepers,
    });
    return data['matchId'] as String;
  }

  Future<AttendanceResult> _change(
    String name,
    String groupId,
    String matchId,
    String operationId,
  ) async {
    final data = await _call(name, {
      'groupId': groupId,
      'matchId': matchId,
      'operationId': operationId,
    });
    return AttendanceResult(
      status: _status(data['status']),
      promotedCount: (data['promovidos'] as List).length,
    );
  }

  @override
  Future<AttendanceResult> confirm(
    String groupId,
    String matchId, {
    required String operationId,
  }) => _change('confirmarPresenca', groupId, matchId, operationId);
  @override
  Future<AttendanceResult> cancel(
    String groupId,
    String matchId, {
    required String operationId,
  }) => _change('cancelarPresenca', groupId, matchId, operationId);
  @override
  Future<int> promote(
    String groupId,
    String matchId,
    SpotCategory category, {
    required String operationId,
  }) async {
    final data = await _call('promoverEspera', {
      'groupId': groupId,
      'matchId': matchId,
      'operationId': operationId,
      'categoria': category.name,
    });
    return (data['promovidos'] as List).length;
  }
}
