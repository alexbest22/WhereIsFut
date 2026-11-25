import '../../cards/domain/player_attributes.dart';
import '../../cards/domain/player_career.dart';

/// Todo resultado conta estatísticas; XP exige dez minutos jogados.
/// `cleanSheet` substitui `conceded == 0` quando informado (rodízio).
abstract final class MatchEvolutionEngine {
  static Map<String, int> awards({
    required String position,
    required int goals,
    required int assists,
    required int saves,
    required bool won,
    required int conceded,
    required int durationMs,
    bool? cleanSheet,
  }) {
    if ([goals, assists, saves, conceded].any((n) => n < 0 || n > 1000) ||
        durationMs < 0 ||
        durationMs > 14400000) {
      throw ArgumentError('Súmula inválida.');
    }
    final keeper = cardPosition(position) == 'GOL';
    if (durationMs < 600000) return {for (final k in PlayerCareer.keys) k: 0};
    final values = <String, int>{
      'rit': keeper ? saves ~/ 2 : (won ? 1 : 0),
      'fin': goals * (keeper ? 1 : 2),
      'pas': assists * (keeper ? 1 : 2),
      'dri': keeper ? 0 : goals,
      'def':
          (saves ~/ 2) * (keeper ? 2 : 1) +
          ((cleanSheet ?? conceded == 0) ? (keeper ? 3 : 1) : 0) +
          (keeper && won ? 1 : 0),
      'fis': 1 + (won ? 1 : 0),
    };
    return values.map((key, value) => MapEntry(key, value.clamp(0, 4)));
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
      version: before.version + 1,
    );
  }
}
