import '../../cards/domain/player_attributes.dart';
import '../../matches/domain/match_outcome.dart';
import '../../matches/domain/team_rotation.dart';
import 'group_repository.dart';

final class GroupMatchPlayerRecord {
  const GroupMatchPlayerRecord({
    required this.uid,
    required this.position,
    required this.team,
    required this.goals,
    required this.assists,
    required this.saves,
    this.attributes,
  });

  factory GroupMatchPlayerRecord.fromMap(Map<String, dynamic> map) {
    final uid = map['uid'];
    final position = map['posicao'];
    final team = map['time'];
    final goals = map['gols'];
    final assists = map['assistencias'];
    final saves = map['defesas'];
    if (uid is! String ||
        uid.isEmpty ||
        position is! String ||
        !['goleiro', 'fixo', 'ala', 'pivo'].contains(position) ||
        team is! String ||
        !['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J'].contains(team) ||
        goals is! int ||
        assists is! int ||
        saves is! int ||
        goals < 0 ||
        assists < 0 ||
        saves < 0) {
      throw const FormatException('Desempenho de jogador inválido na partida.');
    }
    final attributes = map['atributos'];
    return GroupMatchPlayerRecord(
      uid: uid,
      position: position,
      team: team,
      goals: goals,
      assists: assists,
      saves: saves,
      attributes: attributes is Map
          ? PlayerAttributes.fromMap(Map<String, dynamic>.from(attributes))
          : null,
    );
  }

  final String uid;
  final String position;
  final String team;
  final int goals;
  final int assists;
  final int saves;

  /// Carta usada no sorteio desta partida; mostra a evolução na
  /// retrospectiva da temporada.
  final PlayerAttributes? attributes;
}

final class GroupMatchRecord {
  const GroupMatchRecord({
    required this.matchId,
    required this.scoreA,
    required this.scoreB,
    required this.players,
    this.rotation,
    this.finishedAt,
  });

  final String matchId;
  final int scoreA;
  final int scoreB;
  final List<GroupMatchPlayerRecord> players;

  /// Encerramento no servidor; ordena as partidas nas conquistas.
  final DateTime? finishedAt;

  /// Da partida encerrada há mais tempo para a mais recente. Partidas sem
  /// horário (dados antigos) vêm primeiro; o identificador desempata.
  static List<GroupMatchRecord> byFinish(Iterable<GroupMatchRecord> records) =>
      records.toList()..sort((a, b) {
        final at = a.finishedAt, bt = b.finishedAt;
        final byTime = at == null
            ? (bt == null ? 0 : -1)
            : (bt == null ? 1 : at.compareTo(bt));
        return byTime != 0 ? byTime : a.matchId.compareTo(b.matchId);
      });

  /// Rodízio "quem ganha fica": vence o campeão do dia.
  final TeamRotation? rotation;

  MatchOutcome get outcome =>
      MatchOutcome(scoreA: scoreA, scoreB: scoreB, rotation: rotation);
}

final class GroupMemberPerformance {
  const GroupMemberPerformance({
    required this.uid,
    required this.name,
    required this.position,
    required this.role,
    required this.attributes,
    required this.overall,
    required this.matches,
    required this.wins,
    required this.goals,
    required this.assists,
    required this.saves,
    required this.cleanSheets,
  });

  final String uid;
  final String name;
  final String position;
  final GroupRole role;
  final PlayerAttributes attributes;
  final int overall;
  final int matches;
  final int wins;
  final int goals;
  final int assists;
  final int saves;
  final int cleanSheets;
}

final class GroupRanking {
  const GroupRanking({
    required this.completedMatches,
    required this.topOverall,
    required this.topScorers,
    required this.topAssists,
    required this.topGoalkeepers,
    this.topWinners = const [],
    this.seasonNumber = 1,
    this.seasonStart,
  });

  static const int podiumLimit = 3;

  factory GroupRanking.calculate({
    required List<GroupMember> members,
    required Map<String, PlayerAttributes> attributesByUid,
    required List<GroupMatchRecord> matches,
    int seasonNumber = 1,
    DateTime? seasonStart,
  }) {
    final activeByUid = <String, GroupMember>{
      for (final member in members) member.uid: member,
    };
    final matchCounts = <String, int>{};
    final winCounts = <String, int>{};
    final goalCounts = <String, int>{};
    final assistCounts = <String, int>{};
    final saveCounts = <String, int>{};
    final cleanSheetCounts = <String, int>{};

    final seenMatchIds = <String>{};
    var validMatches = 0;

    for (final match in matches) {
      if (match.matchId.isEmpty ||
          !seenMatchIds.add(match.matchId) ||
          match.scoreA < 0 ||
          match.scoreB < 0) {
        throw const FormatException('Partida de ranking inválida.');
      }
      validMatches++;
      final seenPlayers = <String>{};
      for (final player in match.players) {
        if (!seenPlayers.add(player.uid)) {
          throw const FormatException('Jogador duplicado na mesma partida.');
        }
        if (!activeByUid.containsKey(player.uid)) continue;
        final outcome = match.outcome;
        final won = outcome.won(player.team);
        matchCounts[player.uid] = (matchCounts[player.uid] ?? 0) + 1;
        if (won) {
          winCounts[player.uid] = (winCounts[player.uid] ?? 0) + 1;
        }
        goalCounts[player.uid] = (goalCounts[player.uid] ?? 0) + player.goals;
        assistCounts[player.uid] =
            (assistCounts[player.uid] ?? 0) + player.assists;
        saveCounts[player.uid] = (saveCounts[player.uid] ?? 0) + player.saves;
        if (outcome.cleanSheet(player.team)) {
          cleanSheetCounts[player.uid] =
              (cleanSheetCounts[player.uid] ?? 0) + 1;
        }
      }
    }

    final performances = members.map((member) {
      final attributes =
          attributesByUid[member.uid] ?? const PlayerAttributes();
      return GroupMemberPerformance(
        uid: member.uid,
        name: member.name,
        position: member.position,
        role: member.role,
        attributes: attributes,
        overall: attributes.overall(member.position),
        matches: matchCounts[member.uid] ?? 0,
        wins: winCounts[member.uid] ?? 0,
        goals: goalCounts[member.uid] ?? 0,
        assists: assistCounts[member.uid] ?? 0,
        saves: saveCounts[member.uid] ?? 0,
        cleanSheets: cleanSheetCounts[member.uid] ?? 0,
      );
    }).toList(growable: false);

    int tieBreak(GroupMemberPerformance a, GroupMemberPerformance b) {
      final byName = a.name.compareTo(b.name);
      return byName != 0 ? byName : a.uid.compareTo(b.uid);
    }

    final topOverall = [...performances]
      ..sort((a, b) {
        final byOverall = b.overall.compareTo(a.overall);
        if (byOverall != 0) return byOverall;
        final byWins = b.wins.compareTo(a.wins);
        if (byWins != 0) return byWins;
        final byMatches = b.matches.compareTo(a.matches);
        if (byMatches != 0) return byMatches;
        final byGoals = b.goals.compareTo(a.goals);
        if (byGoals != 0) return byGoals;
        return tieBreak(a, b);
      });

    final topScorers = performances.where((p) => p.goals > 0).toList()
      ..sort((a, b) {
        final byGoals = b.goals.compareTo(a.goals);
        if (byGoals != 0) return byGoals;
        final byWins = b.wins.compareTo(a.wins);
        if (byWins != 0) return byWins;
        final byAssists = b.assists.compareTo(a.assists);
        if (byAssists != 0) return byAssists;
        final byMatches = a.matches.compareTo(b.matches);
        if (byMatches != 0) return byMatches;
        return tieBreak(a, b);
      });

    final topAssists = performances.where((p) => p.assists > 0).toList()
      ..sort((a, b) {
        final byAssists = b.assists.compareTo(a.assists);
        if (byAssists != 0) return byAssists;
        final byGoals = b.goals.compareTo(a.goals);
        if (byGoals != 0) return byGoals;
        final byWins = b.wins.compareTo(a.wins);
        if (byWins != 0) return byWins;
        final byMatches = a.matches.compareTo(b.matches);
        if (byMatches != 0) return byMatches;
        return tieBreak(a, b);
      });

    final topGoalkeepers = performances
        .where(
          (p) =>
              p.position == 'goleiro' && (p.saves > 0 || p.cleanSheets > 0),
        )
        .toList()
      ..sort((a, b) {
        final bySaves = b.saves.compareTo(a.saves);
        if (bySaves != 0) return bySaves;
        final byCleanSheets = b.cleanSheets.compareTo(a.cleanSheets);
        if (byCleanSheets != 0) return byCleanSheets;
        final byWins = b.wins.compareTo(a.wins);
        if (byWins != 0) return byWins;
        final byMatches = a.matches.compareTo(b.matches);
        if (byMatches != 0) return byMatches;
        return tieBreak(a, b);
      });

    final topWinners = performances.where((p) => p.wins > 0).toList()
      ..sort((a, b) {
        final byWins = b.wins.compareTo(a.wins);
        if (byWins != 0) return byWins;
        final byMatches = a.matches.compareTo(b.matches);
        if (byMatches != 0) return byMatches;
        final byGoals = b.goals.compareTo(a.goals);
        if (byGoals != 0) return byGoals;
        return tieBreak(a, b);
      });

    return GroupRanking(
      completedMatches: validMatches,
      seasonNumber: seasonNumber,
      seasonStart: seasonStart,
      topWinners: topWinners.take(podiumLimit).toList(growable: false),
      topOverall: topOverall.take(podiumLimit).toList(growable: false),
      topScorers: topScorers.take(podiumLimit).toList(growable: false),
      topAssists: topAssists.take(podiumLimit).toList(growable: false),
      topGoalkeepers: topGoalkeepers.take(podiumLimit).toList(growable: false),
    );
  }

  final int completedMatches;
  final List<GroupMemberPerformance> topOverall;
  final List<GroupMemberPerformance> topScorers;
  final List<GroupMemberPerformance> topAssists;
  final List<GroupMemberPerformance> topGoalkeepers;
  final List<GroupMemberPerformance> topWinners;

  /// Temporada em andamento: somente partidas encerradas desde `seasonStart`.
  final int seasonNumber;
  final DateTime? seasonStart;
}
