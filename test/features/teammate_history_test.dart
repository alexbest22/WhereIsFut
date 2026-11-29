import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/features/matches/domain/balanced_team_draw.dart';
import 'package:where_is_fut/features/matches/domain/live_match_models.dart';
import 'package:where_is_fut/features/matches/domain/teammate_history.dart';

TeamPlayer player(int id, int strength, {bool keeper = false}) => TeamPlayer(
  uid: 'p$id',
  name: 'Jogador $id',
  position: keeper ? 'goleiro' : ['ala', 'fixo', 'pivo'][id % 3],
  strengthOverride: strength,
);

int strengthOf(List<TeamPlayer> players, String team) => players
    .where((p) => p.team == team)
    .fold<int>(0, (sum, p) => sum + p.strength);

int spread(List<TeamPlayer> players) {
  final teams = players.map((p) => p.team).toSet();
  final strengths = [for (final t in teams) strengthOf(players, t)];
  return strengths.reduce(max) - strengths.reduce(min);
}

int repeats(TeammateHistory history, List<TeamPlayer> players) =>
    history.repeatsIn(players.map((p) => (uid: p.uid, team: p.team)));

Map<String, ({int size, int keepers})> shape(List<TeamPlayer> players) => {
  for (final t in players.map((p) => p.team).toSet())
    t: (
      size: players.where((p) => p.team == t).length,
      keepers: players.where((p) => p.team == t && p.keeper).length,
    ),
};

/// Histórico em que cada dupla da lista jogou junta [times] vezes.
TeammateHistory pairs(List<(int, int)> list, {int times = 5}) =>
    TeammateHistory.fromLineups([
      for (var i = 0; i < times; i++)
        {
          for (var k = 0; k < list.length; k++) ...{
            'p${list[k].$1}': 'T$k',
            'p${list[k].$2}': 'T$k',
          },
        },
    ]);

void main() {
  test('contar duplas do mesmo time em cada partida anterior', () {
    final history = TeammateHistory.fromLineups([
      {'a': 'A', 'b': 'A', 'c': 'B', 'd': 'B'},
      {'a': 'A', 'b': 'A', 'c': 'A', 'd': 'B'},
      {'a': 'B', 'e': ''},
    ]);
    expect(history.matches, 3);
    expect(history.together('a', 'b'), 2);
    expect(history.together('b', 'a'), 2);
    expect(history.together('a', 'c'), 1);
    expect(history.together('c', 'd'), 1);
    expect(history.together('a', 'd'), 0);
    expect(history.together('a', 'e'), 0, reason: 'sem time não conta');
    expect(history.together('a', 'a'), 0);
    expect(
      history.repeatsIn([
        (uid: 'a', team: 'A'),
        (uid: 'b', team: 'A'),
        (uid: 'c', team: 'A'),
        (uid: 'd', team: 'B'),
      ]),
      2 + 1 + 1,
    );
    expect(TeammateHistory.empty.isEmpty, isTrue);
    expect(TeammateHistory.fromMap(history.toMap()).together('a', 'b'), 2);
  });

  test('sem histórico o sorteio continua igual ao de antes', () {
    final random = Random(7);
    for (var round = 0; round < 10; round++) {
      final input = List.generate(
        10 + round % 3,
        (i) => player(i, 50 + random.nextInt(50), keeper: i < 2),
      );
      expect(
        BalancedTeamDraw.split(
          input,
          seed: round,
          history: TeammateHistory.empty,
        ).map((p) => '${p.uid}:${p.team}').toList(),
        BalancedTeamDraw.split(
          input,
          seed: round,
        ).map((p) => '${p.uid}:${p.team}').toList(),
      );
    }
  });

  test('separar duplas frequentes quando as forças empatam', () {
    final input = List.generate(10, (i) => player(i, 70, keeper: i < 2));
    final history = pairs([(2, 3), (4, 5), (6, 7), (8, 9)]);
    for (var seed = 0; seed < 12; seed++) {
      final result = BalancedTeamDraw.split(
        input,
        seed: seed,
        history: history,
      );
      expect(repeats(history, result), 0, reason: 'seed=$seed');
      expect(spread(result), 0);
      expect(shape(result).values.map((s) => s.keepers), everyElement(1));
    }
  });

  test('respeitar a folga de força e não piorar as repetições', () {
    final random = Random(11);
    for (var round = 0; round < 40; round++) {
      final n = 8 + random.nextInt(9);
      final input = List.generate(
        n,
        (i) => player(i, 50 + random.nextInt(50), keeper: i < round % 3),
      );
      final history = TeammateHistory.fromLineups([
        for (var m = 0; m < 5; m++)
          {for (var i = 0; i < n; i++) 'p$i': random.nextBool() ? 'A' : 'B'},
      ]);
      final plain = BalancedTeamDraw.split(input, seed: round);
      final separated = BalancedTeamDraw.split(
        input,
        seed: round,
        history: history,
      );
      final tolerance = BalancedTeamDraw.separationTolerance(n, 2);
      expect(
        spread(separated),
        lessThanOrEqualTo(max(spread(plain), tolerance)),
        reason: 'round=$round',
      );
      expect(
        repeats(history, separated),
        lessThanOrEqualTo(repeats(history, plain)),
      );
      expect(
        shape(separated).values.map((s) => s.size).toList()..sort(),
        shape(plain).values.map((s) => s.size).toList()..sort(),
      );
      expect(
        shape(separated).values.map((s) => s.keepers).toList()..sort(),
        shape(plain).values.map((s) => s.keepers).toList()..sort(),
      );
    }
  });

  test('separar duplas também no rodízio com 3 ou mais equipes', () {
    final random = Random(5);
    for (var round = 0; round < 20; round++) {
      final teams = 3 + round % 2;
      final n = teams * 4 + random.nextInt(3);
      final input = List.generate(
        n,
        (i) => player(i, 60 + random.nextInt(20), keeper: i < teams),
      );
      final history = pairs([
        for (var i = teams; i + 1 < n; i += 2) (i, i + 1),
      ], times: 3);
      final plain = BalancedTeamDraw.split(
        input,
        seed: round,
        teamCount: teams,
      );
      final separated = BalancedTeamDraw.split(
        input,
        seed: round,
        teamCount: teams,
        history: history,
      );
      expect(
        spread(separated),
        lessThanOrEqualTo(
          max(spread(plain), BalancedTeamDraw.separationTolerance(n, teams)),
        ),
        reason: 'round=$round',
      );
      expect(
        repeats(history, separated),
        lessThanOrEqualTo(repeats(history, plain)),
      );
      expect(shape(separated).values.map((s) => s.keepers), everyElement(1));
    }
  });

  test('a dupla mais repetida fica separada mesmo com forças diferentes', () {
    // p2 e p3 jogaram juntos nas últimas 5 partidas; trocar um deles custa
    // pouca força e cabe na folga.
    final input = [
      player(0, 80, keeper: true),
      player(1, 78, keeper: true),
      player(2, 90),
      player(3, 88),
      player(4, 70),
      player(5, 69),
      player(6, 60),
      player(7, 61),
    ];
    final history = pairs([(2, 3)]);
    for (var seed = 0; seed < 8; seed++) {
      final result = BalancedTeamDraw.split(
        input,
        seed: seed,
        history: history,
      );
      final team = {for (final p in result) p.uid: p.team};
      expect(team['p2'], isNot(team['p3']), reason: 'seed=$seed');
      expect(
        spread(result),
        lessThanOrEqualTo(BalancedTeamDraw.separationTolerance(8, 2)),
      );
    }
  });
}
