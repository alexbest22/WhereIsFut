import '../../cards/domain/player_attributes.dart';
import '../../cards/domain/player_career.dart';
import 'team_rotation.dart';

const maxMatchMs = 14400000;

enum LiveActionType {
  iniciar,
  relogio,
  gol,
  assistencia,
  defesa,
  anular,
  finalizar,
  queda,
  substituicao,
  saida,
}

/// Tipos exibidos na lista de lances e reaplicados no rascunho local.
const scoreSheetActions = {
  LiveActionType.gol,
  LiveActionType.assistencia,
  LiveActionType.defesa,
  LiveActionType.anular,
  LiveActionType.queda,
  LiveActionType.substituicao,
  LiveActionType.saida,
};

final class TeamPlayer {
  const TeamPlayer({
    required this.uid,
    required this.name,
    required this.position,
    this.attributes = const PlayerAttributes(),
    this.strengthOverride,
    this.careerVersion = 0,
    this.team = '',
    this.goals = 0,
    this.assists = 0,
    this.saves = 0,
    this.left = false,
  });
  final String uid, name, position, team;

  /// Saída antecipada: mantém os números já registrados, sem novos lances.
  final bool left;
  final PlayerAttributes attributes;
  final int? strengthOverride;
  final int careerVersion, goals, assists, saves;
  bool get keeper => position == 'goleiro';
  int get overall => attributes.overall(position);
  int get strength => strengthOverride ?? overall;
  TeamPlayer assigned(String value) => TeamPlayer(
    uid: uid,
    name: name,
    position: position,
    attributes: attributes,
    strengthOverride: strengthOverride,
    careerVersion: careerVersion,
    team: value,
    goals: goals,
    assists: assists,
    saves: saves,
    left: left,
  );
  TeamPlayer leaving() => TeamPlayer(
    uid: uid,
    name: name,
    position: position,
    attributes: attributes,
    strengthOverride: strengthOverride,
    careerVersion: careerVersion,
    team: team,
    goals: goals,
    assists: assists,
    saves: saves,
    left: true,
  );
  TeamPlayer performance({
    int goalDelta = 0,
    int assistDelta = 0,
    int saveDelta = 0,
  }) => TeamPlayer(
    uid: uid,
    name: name,
    position: position,
    attributes: attributes,
    strengthOverride: strengthOverride,
    careerVersion: careerVersion,
    team: team,
    goals: goals + goalDelta,
    assists: assists + assistDelta,
    saves: saves + saveDelta,
    left: left,
  );
  Map<String, dynamic> toMap() => {
    'uid': uid,
    'nome': name,
    'posicao': position,
    'atributos': attributes.toMap(),
    'forcaManual': strengthOverride,
    'forca': strength,
    'versaoCarta': careerVersion,
    'time': team,
    'gols': goals,
    'assistencias': assists,
    'defesas': saves,
    if (left) 'saiu': true,
  };
  factory TeamPlayer.fromMap(Map<String, dynamic> d) => TeamPlayer(
    uid: d['uid'] as String,
    name: d['nome'] as String,
    position: d['posicao'] as String,
    attributes: PlayerAttributes.fromMap(
      Map<String, dynamic>.from(d['atributos'] as Map),
    ),
    strengthOverride: d['forcaManual'] as int?,
    careerVersion: d['versaoCarta'] as int,
    team: d['time'] as String,
    goals: d['gols'] as int,
    assists: d['assistencias'] as int,
    saves: d['defesas'] as int,
    left: d['saiu'] as bool? ?? false,
  );
}

final class TeamDraw {
  const TeamDraw({
    required this.id,
    required this.rosterVersion,
    required this.players,
    required this.published,
    this.teamCount = 2,
    this.playersPerTeam,
  });
  final String id;
  final int rosterVersion;
  final List<TeamPlayer> players;
  final bool published;
  final int teamCount;
  final int? playersPerTeam;
  List<String> get teamIds {
    final ids = players
        .map((p) => p.team)
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return ids.isEmpty ? const ['A', 'B'] : ids;
  }

  List<TeamPlayer> team(String id) =>
      players.where((p) => p.team == id).toList();
  double average(String id) {
    final t = team(id);
    return t.isEmpty
        ? 0
        : t.fold<int>(0, (sum, p) => sum + p.strength) / t.length;
  }

  int totalStrength(String id) =>
      team(id).fold<int>(0, (sum, p) => sum + p.strength);
  double get difference {
    final ids = teamIds;
    if (ids.length <= 2) {
      return (totalStrength('A') - totalStrength('B')).abs().toDouble();
    }
    final strengths = ids.map(totalStrength).toList();
    var minS = strengths.first, maxS = strengths.first;
    for (final s in strengths) {
      if (s < minS) minS = s;
      if (s > maxS) maxS = s;
    }
    return (maxS - minS).toDouble();
  }

  double get normalizedDifference {
    final ids = teamIds;
    final perTeam = players.length >= ids.length && ids.isNotEmpty
        ? players.length ~/ ids.length
        : 1;
    return difference / (perTeam > 0 ? perTeam : 1);
  }

  bool get hasUnevenTeams =>
      teamIds.map((id) => team(id).length).toSet().length > 1;
}

final class LiveAction {
  const LiveAction({
    required this.id,
    required this.type,
    required this.elapsedMs,
    this.playerId,
    this.team,
    this.goalId,
    this.targetId,
    this.cancelled = false,
    this.assistId,
  });
  final String id;
  final LiveActionType type;
  final int elapsedMs;
  final String? playerId, team, goalId, targetId, assistId;
  final bool cancelled;
  Map<String, dynamic> toMap() => {
    'id': id,
    'tipo': type.name,
    'tempoMs': elapsedMs,
    'jogadorUid': playerId,
    'time': team,
    'golId': goalId,
    'alvoId': targetId,
    'anulado': cancelled,
    'assistenciaId': assistId,
  };
  factory LiveAction.fromMap(Map<String, dynamic> d) => LiveAction(
    id: d['id'] as String,
    type: LiveActionType.values.byName(d['tipo'] as String),
    elapsedMs: d['tempoMs'] as int,
    playerId: d['jogadorUid'] as String?,
    team: d['time'] as String?,
    goalId: d['golId'] as String?,
    targetId: d['alvoId'] as String?,
    cancelled: d['anulado'] as bool? ?? false,
    assistId: d['assistenciaId'] as String?,
  );
  bool sameIntent(LiveAction other) =>
      type == other.type &&
      playerId == other.playerId &&
      team == other.team &&
      goalId == other.goalId &&
      targetId == other.targetId &&
      elapsedMs == other.elapsedMs;
}

final class LiveMatchState {
  const LiveMatchState({
    required this.status,
    required this.drawId,
    required this.rosterVersion,
    this.controllerUid,
    this.startedAt,
    this.clockAt,
    this.running = false,
    this.elapsedMs = 0,
    this.version = 0,
    this.scoreA = 0,
    this.scoreB = 0,
    this.activeEvents = const [],
    this.eventCount = 0,
    this.applied = const [],
    this.lastOperation,
    this.rotation,
  });
  final String status;
  final String? drawId, controllerUid, lastOperation;
  final DateTime? startedAt, clockAt;
  final bool running;
  final int elapsedMs, version, scoreA, scoreB, rosterVersion, eventCount;
  final List<String> activeEvents, applied;

  /// Rodízio confirmado no servidor; `null` em partidas de dois times.
  final TeamRotation? rotation;
  int elapsedAt(DateTime now) =>
      (elapsedMs +
              (running && clockAt != null
                  ? now.difference(clockAt!).inMilliseconds
                  : 0))
          .clamp(0, maxMatchMs);
}

final class EvolutionReceipt {
  const EvolutionReceipt(this.before, this.after);
  final PlayerCareer before, after;
}

abstract interface class LiveMatchRepository {
  Stream<LiveMatchState> watch(String groupId, String matchId);
  Future<LiveMatchState> read(String groupId, String matchId);
  Future<TeamDraw?> draw(String groupId, String matchId);

  /// Com `separateTeammates`, evita repetir no mesmo time as duplas das
  /// últimas partidas encerradas do grupo.
  Future<TeamDraw> prepareTeams(
    String groupId,
    String matchId, {
    required String operationId,
    int teamCount = 2,
    int? playersPerTeam,
    bool separateTeammates = true,
  });
  Future<void> setStrength(String groupId, String uid, int? strength);
  Stream<List<LiveAction>> watchEvents(String groupId, String matchId);
  Stream<List<TeamPlayer>> watchPlayers(
    String groupId,
    String matchId,
    String drawId,
  );
  /// Com 3 ou mais equipes, `tieRule` ativa o rodízio "quem ganha fica".
  Future<void> start(
    String groupId,
    String matchId, {
    required String operationId,
    TieRule? tieRule,
  });
  Future<void> syncClock(
    String groupId,
    String matchId, {
    required String operationId,
    required int elapsedMs,
    required bool running,
  });
  Future<void> record(String groupId, String matchId, LiveAction action);
  Future<void> finish(
    String groupId,
    String matchId, {
    required String operationId,
    required int elapsedMs,
  });
  Future<EvolutionReceipt> applyResult(
    String groupId,
    String matchId,
    String uid,
  );
  Future<EvolutionReceipt?> receipt(String groupId, String matchId, String uid);
}
