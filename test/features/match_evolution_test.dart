import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/features/cards/domain/player_attributes.dart';
import 'package:where_is_fut/features/cards/domain/player_career.dart';
import 'package:where_is_fut/features/matches/domain/match_evolution_engine.dart';
import 'package:where_is_fut/features/matches/domain/match_clock.dart';

void main() {
  test('aplicar a tabela de XP de linha e goleiro sem divergências', () {
    Map<String, int> xp(String p) => MatchEvolutionEngine.awards(
      position: p,
      goals: 2,
      assists: 1,
      saves: 4,
      won: true,
      conceded: 0,
      durationMs: 1200000,
    );
    expect(xp('ala'), {
      'rit': 1,
      'fin': 4,
      'pas': 2,
      'dri': 2,
      'def': 3,
      'fis': 2,
    });
    expect(xp('goleiro'), {
      'rit': 2,
      'fin': 2,
      'pas': 1,
      'dri': 0,
      'def': 4,
      'fis': 2,
    });
  });
  test('limitar XP e contar estatísticas de partidas curtas sem evolução', () {
    final xp = MatchEvolutionEngine.awards(
      position: 'ala',
      goals: 1000,
      assists: 1000,
      saves: 1000,
      won: true,
      conceded: 0,
      durationMs: 600000,
    );
    expect(xp.values.every((v) => v <= 4), isTrue);
    final before = const PlayerCareer(),
        after = MatchEvolutionEngine.apply(
          before,
          position: 'goleiro',
          goals: 5,
          assists: 1,
          saves: 20,
          won: true,
          conceded: 0,
          durationMs: 599999,
        );
    expect(after.attributes.toMap(), before.attributes.toMap());
    expect(after.progress.values, everyElement(0));
    expect(after.games, 1);
    expect(after.goals, 5);
    expect(after.assists, 1);
    expect(after.saves, 20);
    expect(after.wins, 1);
    expect(after.version, 1);
  });
  test(
    'acumular totais em qualquer duração sem vitória para empate ou derrota',
    () {
      for (final duration in [0, 1, 599999, 600000]) {
        const before = PlayerCareer(
          games: 5,
          goals: 8,
          assists: 4,
          saves: 12,
          wins: 3,
          version: 5,
        );
        final after = MatchEvolutionEngine.apply(
          before,
          position: 'ala',
          goals: 2,
          assists: 1,
          saves: 3,
          won: false,
          conceded: 2,
          durationMs: duration,
        );
        expect(after.games, 6);
        expect(after.goals, 10);
        expect(after.assists, 5);
        expect(after.saves, 15);
        expect(after.wins, 3);
        expect(after.version, 6);
        if (duration < 600000) {
          expect(after.toMap()['xp'], before.toMap()['xp']);
        } else {
          expect((after.toMap()['xp'] as Map)['fin'], 44);
        }
      }
    },
  );
  test(
    'encarecer pontos nos tiers e converter XP sem perda em todas as faixas',
    () {
      expect([64, 65, 79, 80, 89, 90].map(PlayerCareer.cost), [
        4,
        8,
        8,
        16,
        16,
        32,
      ]);
      for (var value = 50; value <= 99; value++) {
        for (
          var bank = 0;
          bank < (value == 99 ? 1 : PlayerCareer.cost(value));
          bank++
        ) {
          final attrs = PlayerAttributes(
                rit: value,
                fin: value,
                pas: value,
                dri: value,
                def: value,
                fis: value,
              ),
              c = PlayerCareer(
                attributes: attrs,
                progress: {for (final key in PlayerCareer.keys) key: bank},
              );
          final restored = PlayerCareer.fromMap(c.toMap());
          expect(restored.attributes.fin, value);
          expect(restored.progress['fin'], bank);
        }
      }
    },
  );
  test(
    'transportar XP excedente na virada de tier e respeitar o máximo 99',
    () {
      const attrs = PlayerAttributes(fin: 64);
      final before = PlayerCareer(
        attributes: attrs,
        progress: const {'fin': 3},
      );
      final after = MatchEvolutionEngine.apply(
        before,
        position: 'pivo',
        goals: 2,
        assists: 0,
        saves: 0,
        won: false,
        conceded: 1,
        durationMs: 600000,
      );
      expect(after.attributes.fin, 65);
      expect(after.progress['fin'], 3);
      final capped = MatchEvolutionEngine.apply(
        PlayerCareer(
          attributes: const PlayerAttributes(fin: 98),
          progress: const {'fin': 31},
        ),
        position: 'pivo',
        goals: 10,
        assists: 0,
        saves: 0,
        won: false,
        conceded: 1,
        durationMs: 600000,
      );
      expect(capped.attributes.fin, 99);
      expect(capped.progress['fin'], 0);
      expect((capped.toMap()['xp'] as Map)['fin'], 628);
    },
  );
  test('rejeitar estatísticas e XP inválidos', () {
    for (final bad in [-1, 629, '40', 40.0]) {
      final d = const PlayerCareer().toMap();
      d['xp'] = {...(d['xp'] as Map), 'fin': bad};
      expect(() => PlayerCareer.fromMap(d), throwsFormatException);
    }
    expect(
      () => MatchEvolutionEngine.awards(
        position: 'ala',
        goals: -1,
        assists: 0,
        saves: 0,
        won: false,
        conceded: 0,
        durationMs: 1000,
      ),
      throwsArgumentError,
    );
  });
  test(
    'cronômetro resistir a alteração da hora e recuperar tempo após reiniciar',
    () {
      var wall = DateTime.utc(2026, 11, 16), tick = 0;
      final clock = MatchClock(wallNow: () => wall, monotonicMs: () => tick);
      clock.restore(1000, wall, true);
      tick = 6000;
      expect(clock.elapsedMs, 7000);
      wall = wall.add(const Duration(hours: 5));
      expect(clock.elapsedMs, 7000);
      clock.setRunning(false);
      tick += 10000;
      expect(clock.elapsedMs, 7000);
      clock.setRunning(true);
      tick += 3000;
      expect(clock.elapsedMs, 10000);
      final saved = clock.toMap();
      wall = wall.add(const Duration(seconds: 20));
      final recovered = MatchClock(wallNow: () => wall, monotonicMs: () => 0);
      recovered.restore(
        saved['tempoMs'] as int,
        DateTime.fromMillisecondsSinceEpoch(saved['ancora'] as int),
        true,
      );
      expect(recovered.elapsedMs, 30000);
    },
  );
}
