import '../../cards/domain/player_attributes.dart';
import '../../cards/domain/player_career.dart';

/// Todo resultado conta estatísticas; XP exige dez minutos de Fut.
/// `cleanSheet` substitui `conceded == 0` quando informado (rodízio).
///
/// Com rodízio (`roundsPlayed`/`roundsWon` informados), cada queda vencida
/// pelo time conta como vitória para RIT, FIS e o bônus de goleiro, e o teto
/// por atributo cresce 1 a cada 2 quedas jogadas, até 8. Sem rodízio a
/// vitória é a do placar e o teto continua 4.
abstract final class MatchEvolutionEngine {
  static const baseCap = 4, maxCap = 8;

  /// Teto de XP por atributo numa partida.
  static int cap(int? roundsPlayed) => roundsPlayed == null
      ? baseCap
      : (baseCap + roundsPlayed ~/ 2).clamp(baseCap, maxCap);

  static Map<String, int> awards({
    required String position,
    required int goals,
    required int assists,
    required int saves,
    required bool won,
    required int conceded,
    required int durationMs,
    bool? cleanSheet,
    int? roundsPlayed,
    int? roundsWon,
  }) {
    if ([
          goals,
          assists,
          saves,
          conceded,
          roundsPlayed ?? 0,
          roundsWon ?? 0,
        ].any((n) => n < 0 || n > 1000) ||
        durationMs < 0 ||
        durationMs > 14400000) {
      throw ArgumentError('Súmula inválida.');
    }
    final keeper = cardPosition(position) == 'GOL';
    if (durationMs < 600000) return {for (final k in PlayerCareer.keys) k: 0};
    final wins = roundsWon ?? (won ? 1 : 0), limit = cap(roundsPlayed);
    final values = <String, int>{
      'rit': keeper ? saves ~/ 2 : wins,
      'fin': goals * (keeper ? 1 : 2),
      'pas': assists * (keeper ? 1 : 2),
      'dri': keeper ? 0 : goals,
      'def':
          (saves ~/ 2) * (keeper ? 2 : 1) +
          ((cleanSheet ?? conceded == 0) ? (keeper ? 3 : 1) : 0) +
          (keeper ? wins : 0),
      'fis': 1 + wins,
    };
    return values.map((key, value) => MapEntry(key, value.clamp(0, limit)));
  }

  static PlayerCareer apply(
    PlayerCareer before, {
    required String position,
    required int goals,
    required int assists,
    required int saves,
    required bool won,
    required int conceded,
    required int durationMs,
    bool? cleanSheet,
    int? roundsPlayed,
    int? roundsWon,
  }) {
    final xp = awards(
      position: position,
      goals: goals,
      assists: assists,
      saves: saves,
      won: won,
      conceded: conceded,
      durationMs: durationMs,
      cleanSheet: cleanSheet,
      roundsPlayed: roundsPlayed,
      roundsWon: roundsWon,
    );
    final values = before.attributes.toMap(), progress = <String, int>{};
    for (final k in PlayerCareer.keys) {
      final old = values[k]!,
          total = (before.progress[k] ?? 0) + xp[k]!,
          cost = PlayerCareer.cost(old);
      values[k] = old == 99 ? 99 : old + (total >= cost ? 1 : 0);
      progress[k] = values[k] == 99 ? 0 : total - (total >= cost ? cost : 0);
    }
    return PlayerCareer(
      attributes: PlayerAttributes.fromMap(values),
      progress: progress,
      games: before.games + 1,
      goals: before.goals + goals,
      assists: before.assists + assists,
      saves: before.saves + saves,
      wins: before.wins + (won ? 1 : 0),
      rounds: before.rounds + (roundsPlayed ?? 0),
      roundWins: before.roundWins + (roundsWon ?? 0),
      version: before.version + 1,
    );
  }
}
