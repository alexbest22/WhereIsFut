import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/features/cards/domain/player_career.dart';
import 'package:where_is_fut/features/matches/domain/match_evolution_engine.dart';

void main() {
  test('teto de XP subir 1 a cada 2 quedas jogadas, até 8', () {
    expect(MatchEvolutionEngine.cap(null), 4);
    expect(MatchEvolutionEngine.cap(0), 4);
    expect(MatchEvolutionEngine.cap(1), 4);
    expect(MatchEvolutionEngine.cap(3), 5);
    expect(MatchEvolutionEngine.cap(8), 8);
    expect(MatchEvolutionEngine.cap(20), 8);
  });

  // Mesmo cenário do teste das regras (tests/security/rotation.test.mjs):
  // o time venceu 4 de 4 quedas e o ala marcou 4 gols.
  test('cada queda vencida contar como vitória no rodízio', () {
    final xp = MatchEvolutionEngine.awards(
      position: 'ala',
      goals: 4,
      assists: 0,
      saves: 0,
      won: true,
      conceded: 0,
      cleanSheet: true,
      durationMs: 600000,
      roundsPlayed: 4,
      roundsWon: 4,
    );
    expect(xp, {'rit': 4, 'fin': 6, 'pas': 0, 'dri': 4, 'def': 1, 'fis': 5});

    final keeper = MatchEvolutionEngine.awards(
      position: 'goleiro',
      goals: 0,
      assists: 0,
      saves: 0,
      won: true,
      conceded: 0,
      cleanSheet: true,
      durationMs: 600000,
      roundsPlayed: 4,
      roundsWon: 4,
    );
    // 3 pelo zero sofrido + 4 quedas vencidas = 7, limitado ao teto 6.
    expect(keeper['def'], 6);
  });

  test('vencer quedas sem ser campeão ainda render XP de vitória', () {
    final xp = MatchEvolutionEngine.awards(
      position: 'ala',
      goals: 0,
      assists: 0,
      saves: 0,
      won: false,
      conceded: 3,
      cleanSheet: false,
      durationMs: 600000,
      roundsPlayed: 5,
      roundsWon: 2,
    );
    expect(xp['rit'], 2);
    expect(xp['fis'], 3);
  });

  test('sem rodízio manter a regra anterior: vitória do placar e teto 4', () {
    final xp = MatchEvolutionEngine.awards(
      position: 'ala',
      goals: 4,
      assists: 0,
      saves: 0,
      won: true,
      conceded: 0,
      durationMs: 600000,
    );
    expect(xp, {'rit': 1, 'fin': 4, 'pas': 0, 'dri': 4, 'def': 1, 'fis': 2});
  });

  test('Fut com menos de 10 minutos não render XP mesmo com quedas', () {
    final xp = MatchEvolutionEngine.awards(
      position: 'ala',
      goals: 2,
      assists: 1,
      saves: 0,
      won: true,
      conceded: 0,
      durationMs: 599999,
      roundsPlayed: 2,
      roundsWon: 2,
    );
    expect(xp.values.every((v) => v == 0), isTrue);
  });

  test('somar quedas jogadas e vencidas na carreira e ler cartas antigas', () {
    final after = MatchEvolutionEngine.apply(
      const PlayerCareer(rounds: 3, roundWins: 1),
      position: 'ala',
      goals: 0,
      assists: 0,
      saves: 0,
      won: false,
      conceded: 1,
      durationMs: 600000,
      roundsPlayed: 4,
      roundsWon: 2,
    );
    expect([after.rounds, after.roundWins, after.games], [7, 3, 1]);
    expect(after.toMap()['quedas'], 7);
    expect(after.toMap()['quedasVencidas'], 3);

    final legacy = Map<String, dynamic>.from(const PlayerCareer().toMap())
      ..remove('quedas')
      ..remove('quedasVencidas');
    final read = PlayerCareer.fromMap(legacy);
    expect([read.rounds, read.roundWins], [0, 0]);
  });
}
