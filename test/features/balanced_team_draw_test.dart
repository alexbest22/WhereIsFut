import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/features/matches/domain/balanced_team_draw.dart';
import 'package:where_is_fut/features/matches/domain/live_match_models.dart';

TeamPlayer player(int id, int strength, {bool keeper = false}) => TeamPlayer(
  uid: 'p$id',
  name: 'Jogador $id',
  position: keeper ? 'goleiro' : ['ala', 'fixo', 'pivo'][id % 3],
  strengthOverride: strength,
);
int objective(List<TeamPlayer> p) {
  final a = p.where((x) => x.team == 'A').toList(),
      b = p.where((x) => x.team == 'B').toList();
  return (a.fold<int>(0, (s, p) => s + p.strength) -
          b.fold<int>(0, (s, p) => s + p.strength))
      .abs();
}

void main() {
  test(
    'encontrar ótimo global de força com goleiros e tamanhos equilibrados',
    () {
      final random = Random(42);
      for (var n = 2; n <= 12; n++) {
        for (var round = 0; round < 8; round++) {
          final p = List.generate(
            n,
            (i) => player(i, 50 + random.nextInt(50), keeper: i < round % n),
          );
          final result = BalancedTeamDraw.split(p, seed: round), size = n ~/ 2;
          var optimum = 1 << 30;
          for (var mask = 0; mask < (1 << n); mask++) {
            final a = [
              for (var i = 0; i < n; i++)
                if (mask & (1 << i) != 0) p[i],
            ];
            if (a.length != size ||
                (2 * a.where((x) => x.keeper).length -
                            p.where((x) => x.keeper).length)
                        .abs() >
                    1 ||
                (2 * a.where((x) => !x.keeper).length -
                            p.where((x) => !x.keeper).length)
                        .abs() >
                    1) {
              continue;
            }
            final assigned = [
              for (var i = 0; i < n; i++)
                p[i].assigned(mask & (1 << i) != 0 ? 'A' : 'B'),
            ];
            optimum = min(optimum, objective(assigned));
          }
          expect(objective(result), optimum, reason: 'n=$n round=$round');
          expect(result.map((p) => p.uid).toSet().length, n);
        }
      }
    },
  );
  test(
    'equilibrar cem atletas e produzir variação somente entre soluções ótimas',
    () {
      final input = List.generate(
        100,
        (i) => player(i, 50 + i % 50, keeper: i < 10),
      );
      final result = BalancedTeamDraw.split(input, seed: 1);
      expect(result.where((p) => p.team == 'A').length, 50);
      expect(result.where((p) => p.team == 'A' && p.keeper).length, 5);
      expect(objective(result), 0);
      final tied = List.generate(12, (i) => player(i, 60, keeper: i < 2));
      final variants = [
        for (var seed = 0; seed < 5; seed++)
          BalancedTeamDraw.split(
            tied,
            seed: seed,
          ).where((p) => p.team == 'A').map((p) => p.uid).toList()..sort(),
      ];
      expect(variants.map((v) => v.join(',')).toSet().length, greaterThan(1));
    },
  );
  test('reconhecer diferença inevitável e rejeitar UID duplicado', () {
    final result = BalancedTeamDraw.split([
      player(0, 99),
      player(1, 50),
    ], seed: 1);
    expect(objective(result), 49);
    expect(
      () => BalancedTeamDraw.split([player(0, 60), player(0, 70)], seed: 1),
      throwsArgumentError,
    );
  });
  test(
    'compensar jogador extra pela força total em vez de igualar só médias',
    () {
      final result = BalancedTeamDraw.split([
        player(0, 99),
        player(1, 50),
        player(2, 50),
      ], seed: 9);
      expect(objective(result), 1);
      final teams = [
        for (final id in ['A', 'B'])
          result
              .where((p) => p.team == id)
              .fold<int>(0, (sum, p) => sum + p.strength),
      ]..sort();
      expect(teams, [99, 100]);
    },
  );
  test(
    'dividir em 3 e 4 equipes equilibradas e calcular equipes por jogadores por time',
    () {
      final twelve = List.generate(
        12,
        (i) => player(i, 60 + (i % 4) * 5, keeper: i < 3),
      );
      final byCount = BalancedTeamDraw.split(twelve, seed: 3, teamCount: 3);
      for (final id in ['A', 'B', 'C']) {
        final team = byCount.where((p) => p.team == id).toList();
        expect(team.length, 4);
        expect(team.where((p) => p.keeper).length, 1);
      }

      final fifteen = List.generate(
        15,
        (i) => player(i, 65 + (i % 5) * 4, keeper: i < 3),
      );
      final bySize = BalancedTeamDraw.split(
        fifteen,
        seed: 5,
        playersPerTeam: 5,
      );
      expect(
        bySize.map((p) => p.team).toSet(),
        {'A', 'B', 'C'},
      );
      for (final id in ['A', 'B', 'C']) {
        expect(bySize.where((p) => p.team == id).length, 5);
      }

      final fourteen = List.generate(
        14,
        (i) => player(i, 60 + (i % 7) * 3, keeper: i < 2),
      );
      final uneven = BalancedTeamDraw.split(
        fourteen,
        seed: 11,
        playersPerTeam: 5,
      );
      final sizes = [
        for (final id in ['A', 'B', 'C'])
          uneven.where((p) => p.team == id).length,
      ]..sort();
      expect(sizes, [4, 5, 5]);
    },
  );
}
