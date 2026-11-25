import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/features/cards/domain/player_career.dart';
import 'package:where_is_fut/features/matches/domain/match_evolution_engine.dart';
import 'package:where_is_fut/features/matches/domain/match_outcome.dart';
import 'package:where_is_fut/features/matches/domain/team_rotation.dart';

TeamRotation goals(TeamRotation r, String team, [int n = 1]) {
  for (var i = 0; i < n; i++) {
    r = r.withGoal(team, 1);
  }
  return r;
}

void main() {
  test('iniciar com A e B em quadra e os demais na fila do sorteio', () {
    final r = TeamRotation.initial(4, TieRule.saemAmbos);
    expect(r.court, ['A', 'B']);
    expect(r.queue, ['C', 'D']);
    expect(r.round, 1);
    expect(
      () => TeamRotation.initial(2, TieRule.saemAmbos),
      throwsArgumentError,
    );
    expect(
      () => TeamRotation.initial(11, TieRule.saemAmbos),
      throwsArgumentError,
    );
  });

  test('vencedor fica, perdedor vai ao fim da fila e entra o próximo', () {
    var r = goals(TeamRotation.initial(4, TieRule.saemAmbos), 'B', 2);
    expect(r.stayingTeam(), 'B');
    r = r.next(elapsedMs: 420000, activeEvents: 2);
    expect(r.court, ['B', 'C']);
    expect(r.queue, ['D', 'A']);
    expect(r.since, [1, 2]);
    expect(r.wins, {'B': 1});
    expect(r.played, {'A': 1, 'B': 1});
    expect(r.conceded, {'A': 2, 'B': 0});
    expect(r.score, [0, 0]);
    expect(r.roundStartMs, 420000);
    expect(r.base, 2);
    expect(() => r.withGoal('A', 1), throwsStateError);
  });

  test('empate com saem ambos coloca os dois no fim da fila', () {
    final r = TeamRotation.initial(
      3,
      TieRule.saemAmbos,
    ).next(elapsedMs: 0, activeEvents: 0);
    expect(r.court, ['C', 'A']);
    expect(r.queue, ['B']);
    expect(r.since, [2, 2]);
    expect(r.wins, isEmpty);
  });

  test('menos tempo mantém quem entrou depois sem somar vitória', () {
    var r = TeamRotation.initial(3, TieRule.menosTempo);
    // Primeira queda: os dois entraram juntos, então saem os dois.
    expect(r.stayingTeam(), isNull);
    r = goals(r.next(elapsedMs: 0, activeEvents: 0), 'C');
    r = r.next(elapsedMs: 1, activeEvents: 1);
    expect(r.court, ['C', 'B']);
    expect(r.stayingTeam(), 'B');
    r = r.next(elapsedMs: 2, activeEvents: 1);
    expect(r.court, ['B', 'A']);
    expect(r.queue, ['C']);
    expect(r.wins, {'C': 1});
  });

  test('pênaltis exigem vencedor e contam como vitória da queda', () {
    final r = TeamRotation.initial(3, TieRule.penaltis);
    expect(r.needsPenaltyWinner, isTrue);
    expect(() => r.next(elapsedMs: 0, activeEvents: 0), throwsStateError);
    expect(
      () => r.next(penaltyWinner: 'C', elapsedMs: 0, activeEvents: 0),
      throwsStateError,
    );
    final next = r.next(penaltyWinner: 'B', elapsedMs: 0, activeEvents: 0);
    expect(next.court, ['B', 'C']);
    expect(next.wins, {'B': 1});
  });

  test('campeão do dia é o único com mais quedas vencidas', () {
    var r = goals(TeamRotation.initial(3, TieRule.saemAmbos), 'A');
    r = r.next(elapsedMs: 0, activeEvents: 1);
    expect(r.finished().champion, 'A');
    r = goals(r, 'C').next(elapsedMs: 1, activeEvents: 2);
    expect(r.wins, {'A': 1, 'C': 1});
    expect(r.leader, isNull);
    expect(r.finished().champion, isNull);
    expect(TeamRotation.initial(3, TieRule.saemAmbos).leader, isNull);
  });

  test('zero gols sofridos exige queda encerrada e conta a queda atual', () {
    var r = TeamRotation.initial(3, TieRule.saemAmbos);
    expect(r.cleanSheet('A'), isFalse);
    r = r.next(elapsedMs: 0, activeEvents: 0);
    expect(r.cleanSheet('A'), isTrue);
    r = goals(r, 'C');
    expect(r.concededBy('A'), 1);
    expect(r.cleanSheet('A'), isFalse);
    expect(r.cleanSheet('C'), isFalse);
  });

  test('serializar no formato das regras', () {
    final r = goals(
      TeamRotation.initial(5, TieRule.menosTempo),
      'A',
    ).next(elapsedMs: 9, activeEvents: 1);
    final map = r.toMap();
    expect(map['criterio'], 'menos_tempo');
    expect(map.keys, {
      'criterio',
      'quadra',
      'desde',
      'fila',
      'queda',
      'placar',
      'inicioMs',
      'base',
      'vitorias',
      'jogos',
      'sofridos',
      'campeao',
    });
    expect(TeamRotation.fromMap(map).toMap(), map);
    expect(TeamRotation.initial(3, TieRule.saemAmbos).toMap()['fila'], ['C']);
  });

  test('resultado usa campeão do rodízio e mantém a regra antiga A × B', () {
    const legacy = MatchOutcome(scoreA: 2, scoreB: 1);
    expect(legacy.won('A'), isTrue);
    expect(legacy.won('C'), isFalse);
    expect(legacy.cleanSheet('C'), isTrue);
    final rotation = goals(
      TeamRotation.initial(3, TieRule.saemAmbos),
      'B',
    ).next(elapsedMs: 0, activeEvents: 1).finished();
    final outcome = MatchOutcome.fromGame({
      'placarA': 0,
      'placarB': 1,
      'rodizio': rotation.toMap(),
    });
    expect(outcome.won('B'), isTrue);
    expect(outcome.won('A'), isFalse);
    expect(outcome.cleanSheet('B'), isTrue);
    expect(outcome.cleanSheet('C'), isFalse);
  });

  test('cleanSheet explícito substitui gols sofridos no XP', () {
    int def(bool clean) => MatchEvolutionEngine.awards(
      position: 'goleiro',
      goals: 0,
      assists: 0,
      saves: 0,
      won: false,
      conceded: 0,
      cleanSheet: clean,
      durationMs: 600000,
    )['def']!;
    expect(def(true), 3);
    expect(def(false), 0);
    final after = MatchEvolutionEngine.apply(
      const PlayerCareer(),
      position: 'goleiro',
      goals: 0,
      assists: 0,
      saves: 0,
      won: true,
      conceded: 0,
      cleanSheet: false,
      durationMs: 600000,
    );
    expect(after.wins, 1);
  });
}
