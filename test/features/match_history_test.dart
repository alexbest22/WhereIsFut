import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/features/cards/domain/player_attributes.dart';
import 'package:where_is_fut/features/cards/domain/player_career.dart';
import 'package:where_is_fut/features/matches/domain/match_evolution_engine.dart';
import 'package:where_is_fut/features/statistics/domain/match_history.dart';

MatchHistoryEntry parse(PlayerCareer before, PlayerCareer after) =>
    MatchHistoryEntry.fromMap('resultado', {
      'uid': 'u',
      'groupId': 'g',
      'matchId': 'm',
      'antes': before.toMap(),
      'depois': after.toMap(),
    }, recordedAt: DateTime.utc(2026, 11, 17));

PlayerCareer play(PlayerCareer before, {int durationMs = 600000}) =>
    MatchEvolutionEngine.apply(
      before,
      position: 'ala',
      goals: 2,
      assists: 1,
      saves: 0,
      won: true,
      conceded: 1,
      durationMs: durationMs,
    );

void main() {
  test(
    'separar desempenho da partida dos totais anteriores e XP entre níveis',
    () {
      const before = PlayerCareer(
        games: 15,
        wins: 9,
        goals: 100,
        assists: 20,
        saves: 5,
        progress: {'fin': 3},
        version: 15,
      );
      final entry = parse(before, play(before));
      expect(entry.goals, 2);
      expect(entry.assists, 1);
      expect(entry.saves, 0);
      expect(entry.won, isTrue);
      expect(entry.after.attributes.fin, 61);
      expect(entry.earnedXp, {
        'rit': 1,
        'fin': 4,
        'pas': 2,
        'dri': 2,
        'def': 0,
        'fis': 2,
      });
    },
  );

  test('preservar partidas curtas sem atribuir XP inexistente', () {
    const before = PlayerCareer();
    final entry = parse(before, play(before, durationMs: 599999));
    expect(entry.goals, 2);
    expect(entry.won, isTrue);
    expect(entry.earnedXp.values, everyElement(0));
  });

  test('mostrar apenas XP efetivamente creditado no limite do atributo', () {
    const before = PlayerCareer(
      attributes: PlayerAttributes(fin: 98),
      progress: {'fin': 31},
    );
    final entry = parse(before, play(before));
    expect(entry.after.attributes.fin, 99);
    expect(entry.earnedXp['fin'], 1);
  });

  test('rejeitar recibos sem transição completa de uma partida', () {
    expect(
      () => parse(const PlayerCareer(), const PlayerCareer()),
      throwsFormatException,
    );
    expect(
      () => parse(
        const PlayerCareer(goals: 4),
        const PlayerCareer(games: 1, version: 1, goals: 3),
      ),
      throwsFormatException,
    );
    expect(
      () => parse(
        const PlayerCareer(),
        const PlayerCareer(games: 1, version: 1, wins: 2),
      ),
      throwsFormatException,
    );
  });

  test('rejeitar origem inválida antes de montar navegação da súmula', () {
    expect(
      () => MatchHistoryEntry.fromMap('r', {
        'uid': 'u',
        'groupId': 'grupo/indevido',
        'matchId': 'm',
        'antes': const PlayerCareer().toMap(),
        'depois': play(const PlayerCareer()).toMap(),
      }, recordedAt: DateTime.utc(2026)),
      throwsFormatException,
    );
  });
}
