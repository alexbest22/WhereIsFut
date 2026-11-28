import '../../groups/domain/weekly_match.dart';

enum MatchStatus { aberta, emAndamento, finalizada }

enum AttendanceStatus { confirmado, espera, cancelado }

enum SpotCategory { linha, goleiro }

final class FootballMatch {
  const FootballMatch({
    required this.id,
    required this.groupId,
    required this.startsAt,
    required this.maxPlayers,
    required this.maxGoalkeepers,
    required this.status,
    this.confirmedPlayers = 0,
    this.confirmedGoalkeepers = 0,
    this.rosterVersion = 0,
  });
  final String id;
  final String groupId;
  final DateTime startsAt;
  final int maxPlayers;
  final int maxGoalkeepers;
  final MatchStatus status;
  final int confirmedPlayers;
  final int confirmedGoalkeepers;
  final int rosterVersion;
  int get lineCapacity => maxPlayers - maxGoalkeepers;
}

final class MatchDraft {
  const MatchDraft({
    required this.startsAt,
    required this.maxPlayers,
    required this.maxGoalkeepers,
  });
  final DateTime startsAt;
  final int maxPlayers;
  final int maxGoalkeepers;
}

final class AttendanceEntry {
  const AttendanceEntry({
    required this.uid,
    required this.status,
    required this.category,
    required this.order,
  });
  final String uid;
  final AttendanceStatus status;
  final SpotCategory category;
  final int order;
}

final class AttendanceResult {
  const AttendanceResult({required this.status, required this.promotedCount});
  final AttendanceStatus status;
  final int promotedCount;
}

abstract interface class MatchRepository {
  Future<List<FootballMatch>> listMatches(String groupId);
  Stream<List<FootballMatch>> watchMatches(String groupId);
  Stream<FootballMatch> watchMatch(String groupId, String matchId);
  Stream<List<AttendanceEntry>> watchAttendance(String groupId, String matchId);
  Future<String> createMatch(
    String groupId,
    MatchDraft draft, {
    required String operationId,
  });

  /// Cria a partida semanal de [occurrence] (ID `semanal_AAAAMMDD`) e marca
  /// a semana como tratada no grupo, numa única transação: dois responsáveis
  /// abrindo o grupo juntos não duplicam a partida, e a partida cancelada não
  /// volta. Se já houver partida no mesmo dia, só marca a semana. Devolve o
  /// ID criado ou `null`.
  Future<String?> ensureWeeklyMatch(
    String groupId,
    WeeklyOccurrence occurrence,
  );

  /// Altera data e vagas da partida aberta. As vagas não podem ficar abaixo
  /// dos confirmados; a fila de espera ocupa as vagas novas, na ordem.
  Future<void> updateMatch(String groupId, String matchId, MatchDraft draft);

  /// Cancela a partida antes do início, apagando-a para todo o grupo.
  Future<void> deleteMatch(String groupId, String matchId);
  Future<AttendanceResult> confirm(
    String groupId,
    String matchId, {
    required String operationId,
  });
  Future<AttendanceResult> cancel(
    String groupId,
    String matchId, {
    required String operationId,
  });
  Future<int> promote(
    String groupId,
    String matchId,
    SpotCategory category, {
    required String operationId,
  });
}
