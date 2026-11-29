import '../../cards/domain/player_attributes.dart';
import '../../matches/domain/mvp_vote.dart';
import 'achievements.dart';
import 'group_ranking.dart';

/// Período de uma temporada: encerrada (no Hall da Fama) ou em andamento
/// (sem fim, até agora).
final class SeasonWindow {
  const SeasonWindow({
    required this.number,
    required this.name,
    this.start,
    this.end,
  });
  final int number;
  final String name;

  /// `null` na primeira temporada: desde a criação do grupo.
  final DateTime? start;

  /// `null` na temporada em andamento.
  final DateTime? end;

  bool get current => end == null;

  bool contains(DateTime? finishedAt) {
    if (finishedAt == null) return start == null;
    if (start != null && finishedAt.isBefore(start!)) return false;
    return end == null || finishedAt.isBefore(end!);
  }
}

/// Parceiro de time com quem a pessoa mais venceu na temporada.
final class RetrospectivePartner {
  const RetrospectivePartner({
    required this.uid,
    required this.name,
    required this.games,
    required this.wins,
  });
  final String uid, name;
  final int games, wins;
}

/// Melhor partida da temporada: mais participações em gol (gols e
/// assistências); empates ficam com a mais recente.
final class RetrospectiveBestMatch {
  const RetrospectiveBestMatch({
    required this.matchId,
    required this.goals,
    required this.assists,
    this.finishedAt,
  });
  final String matchId;
  final int goals, assists;
  final DateTime? finishedAt;
}

/// A temporada de um integrante, no estilo "retrospectiva do ano".
///
/// Tudo vem das súmulas encerradas (as mesmas do ranking) e das apurações
/// públicas do craque; nada é gravado.
final class SeasonRetrospective {
  const SeasonRetrospective({
    required this.window,
    required this.seasonMatches,
    required this.games,
    required this.wins,
    required this.goals,
    required this.assists,
    required this.saves,
    required this.cleanSheets,
    required this.mvps,
    required this.position,
    this.scorerRank,
    this.scorerShared = false,
    this.bestMatch,
    this.partner,
    this.overallStart,
    this.overallEnd,
    this.achievements = const [],
  });

  final SeasonWindow window;

  /// Partidas encerradas do grupo na temporada.
  final int seasonMatches;
  final int games, wins, goals, assists, saves, cleanSheets, mvps;

  /// Posição usada no grupo na última partida da temporada.
  final String position;

  /// Colocação entre os artilheiros da temporada (1 = artilheiro), quando
  /// a pessoa marcou.
  final int? scorerRank;

  /// Outra pessoa terminou com os mesmos gols na mesma colocação.
  final bool scorerShared;
  final RetrospectiveBestMatch? bestMatch;
  final RetrospectivePartner? partner;

  /// Overall da carta na primeira partida da temporada e no fim dela.
  final int? overallStart, overallEnd;

  /// Conquistas desbloqueadas dentro da temporada.
  final List<AchievementKind> achievements;

  bool get played => games > 0;
  int get winRate => games == 0 ? 0 : (wins * 100 / games).round();
  int? get overallGain => overallStart == null || overallEnd == null
      ? null
      : overallEnd! - overallStart!;

  static SeasonRetrospective calculate({
    required String uid,
    required SeasonWindow window,
    required List<GroupMatchRecord> allMatches,
    required Map<String, String> names,
    Map<String, MvpTally> tallies = const {},
    PlayerAttributes? currentAttributes,
    required DateTime now,
  }) {
    final ordered = GroupMatchRecord.byFinish(allMatches);
    final season = [
      for (final m in ordered)
        if (window.contains(m.finishedAt)) m,
    ];
    var games = 0, wins = 0, goals = 0, assists = 0, saves = 0;
    var cleanSheets = 0, mvps = 0;
    String? position;
    PlayerAttributes? firstCard;
    RetrospectiveBestMatch? best;
    final together = <String, int>{}, wonTogether = <String, int>{};
    final goalsBy = <String, int>{};

    for (final match in season) {
      for (final p in match.players) {
        goalsBy[p.uid] = (goalsBy[p.uid] ?? 0) + p.goals;
      }
      final me = match.players.where((p) => p.uid == uid).firstOrNull;
      if (me == null) continue;
      final outcome = match.outcome;
      final won = outcome.won(me.team);
      games++;
      if (won) wins++;
      goals += me.goals;
      assists += me.assists;
      saves += me.saves;
      if (me.position == 'goleiro' && outcome.cleanSheet(me.team)) {
        cleanSheets++;
      }
      position = me.position;
      firstCard ??= me.attributes;
      final involvement = me.goals + me.assists;
      if (involvement > 0 &&
          (best == null || involvement >= best.goals + best.assists)) {
        best = RetrospectiveBestMatch(
          matchId: match.matchId,
          goals: me.goals,
          assists: me.assists,
          finishedAt: match.finishedAt,
        );
      }
      for (final mate in match.players) {
        if (mate.uid == uid || mate.team != me.team) continue;
        together[mate.uid] = (together[mate.uid] ?? 0) + 1;
        if (won) wonTogether[mate.uid] = (wonTogether[mate.uid] ?? 0) + 1;
      }
      final tally = tallies[match.matchId];
      final closed =
          match.finishedAt != null &&
          !now.isBefore(match.finishedAt!.add(mvpVotingWindow));
      if (tally != null &&
          closed &&
          tally.hasWinner &&
          tally.leaders.contains(uid)) {
        mvps++;
      }
    }

    RetrospectivePartner? partner;
    for (final mate in together.keys) {
      final name = names[mate];
      if (name == null) continue;
      final candidate = RetrospectivePartner(
        uid: mate,
        name: name,
        games: together[mate]!,
        wins: wonTogether[mate] ?? 0,
      );
      if (partner == null ||
          candidate.wins > partner.wins ||
          (candidate.wins == partner.wins &&
              (candidate.games > partner.games ||
                  (candidate.games == partner.games &&
                      candidate.name.compareTo(partner.name) < 0)))) {
        partner = candidate;
      }
    }

    int? scorerRank;
    var scorerShared = false;
    if (goals > 0) {
      scorerRank = 1 + goalsBy.values.where((g) => g > goals).length;
      scorerShared = goalsBy.values.where((g) => g == goals).length > 1;
    }

    // Fim da temporada: a carta do primeiro sorteio depois dela ou, se não
    // houve, a carta atual.
    PlayerAttributes? endCard;
    if (games > 0) {
      if (window.end != null) {
        for (final m in ordered) {
          final at = m.finishedAt;
          if (at == null || at.isBefore(window.end!)) continue;
          final me = m.players.where((p) => p.uid == uid).firstOrNull;
          if (me?.attributes != null) {
            endCard = me!.attributes;
            break;
          }
        }
      }
      endCard ??= currentAttributes;
    }

    final unlocked = <AchievementKind>[];
    final mine = Achievements.calculate(ordered)[uid];
    if (mine != null) {
      for (final kind in AchievementKind.values) {
        final a = mine[kind];
        if (a.unlocked && window.contains(a.unlockedAt)) unlocked.add(kind);
      }
    }

    final pos = position ?? 'ala';
    return SeasonRetrospective(
      window: window,
      seasonMatches: season.length,
      games: games,
      wins: wins,
      goals: goals,
      assists: assists,
      saves: saves,
      cleanSheets: cleanSheets,
      mvps: mvps,
      position: pos,
      scorerRank: scorerRank,
      scorerShared: scorerShared,
      bestMatch: best,
      partner: partner,
      overallStart: firstCard?.overall(pos),
      overallEnd: endCard?.overall(pos),
      achievements: unlocked,
    );
  }
}
