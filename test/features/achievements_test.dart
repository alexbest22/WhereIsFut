import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/core/theme/app_theme.dart';
import 'package:where_is_fut/features/groups/domain/achievements.dart';
import 'package:where_is_fut/features/groups/domain/group_ranking.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';
import 'package:where_is_fut/features/groups/presentation/group_ranking_screen.dart';
import 'package:where_is_fut/features/matches/domain/team_rotation.dart';

import '../support/fake_repositories.dart';

GroupMatchPlayerRecord p(
  String uid,
  String team, {
  String position = 'ala',
  int goals = 0,
  int assists = 0,
  int saves = 0,
}) => GroupMatchPlayerRecord(
  uid: uid,
  position: position,
  team: team,
  goals: goals,
  assists: assists,
  saves: saves,
);

/// Partida `n` de dezembro, encerrada às 21h daquele dia.
GroupMatchRecord match(
  int n,
  List<GroupMatchPlayerRecord> players, {
  int scoreA = 0,
  int scoreB = 0,
  TeamRotation? rotation,
}) => GroupMatchRecord(
  matchId: 'm$n',
  scoreA: scoreA,
  scoreB: scoreB,
  players: players,
  rotation: rotation,
  finishedAt: DateTime.utc(2026, 12, n, 21),
);

void main() {
  test('desbloquear primeiro gol e hat-trick na partida em que saíram', () {
    final all = Achievements.calculate([
      // Fora de ordem de propósito: o cálculo ordena pelo encerramento.
      match(3, [p('ana', 'A', goals: 4), p('bia', 'B')]),
      match(1, [p('ana', 'A'), p('bia', 'B', goals: 1)]),
      match(2, [p('ana', 'A', goals: 2), p('bia', 'B', goals: 3)]),
      match(4, [p('ana', 'A', goals: 3), p('bia', 'B')]),
    ]);
    final ana = all['ana']!, bia = all['bia']!;
    expect(ana[AchievementKind.firstGoal].unlockedInMatch, 'm2');
    expect(ana[AchievementKind.hatTrick].unlockedInMatch, 'm3');
    expect(
      ana[AchievementKind.hatTrick].unlockedAt,
      DateTime.utc(2026, 12, 3, 21),
    );
    expect(ana[AchievementKind.hatTrick].times, 2);
    expect(bia[AchievementKind.firstGoal].unlockedInMatch, 'm1');
    expect(bia[AchievementKind.hatTrick].unlockedInMatch, 'm2');
    expect(bia[AchievementKind.hatTrick].times, 1);
  });

  test('mostrar progresso das conquistas ainda bloqueadas', () {
    final all = Achievements.calculate([
      match(1, [p('caio', 'A', goals: 2)]),
      match(2, [p('caio', 'A')]),
    ]);
    final caio = all['caio']!;
    expect(caio[AchievementKind.hatTrick].unlocked, isFalse);
    expect(caio[AchievementKind.hatTrick].best, 2);
    expect(caio[AchievementKind.hatTrick].fraction, closeTo(2 / 3, 1e-9));
    expect(caio[AchievementKind.tenInARow].best, 2);
    expect(caio.unlockedCount, 1);
    expect(MemberAchievements.none('x').unlockedCount, 0);
  });

  test('contar 10 jogos seguidos e zerar a sequência quando falta', () {
    final matches = [
      for (var n = 1; n <= 9; n++) match(n, [p('ana', 'A'), p('bia', 'B')]),
      // Bia falta à décima; Ana completa a sequência.
      match(10, [p('ana', 'A')]),
      for (var n = 11; n <= 13; n++) match(n, [p('ana', 'A'), p('bia', 'B')]),
    ];
    final all = Achievements.calculate(matches);
    expect(all['ana']![AchievementKind.tenInARow].unlockedInMatch, 'm10');
    expect(all['ana']!.currentStreak, 13);
    expect(all['bia']![AchievementKind.tenInARow].unlocked, isFalse);
    expect(all['bia']![AchievementKind.tenInARow].best, 9);
    expect(all['bia']!.currentStreak, 3);
  });

  test('paredão só para o goleiro cujo time não sofreu gol', () {
    final all = Achievements.calculate([
      match(1, [
        p('gol1', 'A', position: 'goleiro'),
        p('gol2', 'B', position: 'goleiro'),
        p('linha', 'A'),
      ], scoreA: 2),
      match(
        2,
        [
          p('gol1', 'A', position: 'goleiro'),
          p('gol2', 'B', position: 'goleiro'),
        ],
        scoreA: 1,
        scoreB: 1,
      ),
      match(3, [p('gol1', 'B', position: 'goleiro')], scoreA: 0, scoreB: 3),
    ]);
    expect(all['gol1']![AchievementKind.cleanSheet].unlockedInMatch, 'm1');
    expect(all['gol1']![AchievementKind.cleanSheet].times, 2);
    expect(all['gol2']![AchievementKind.cleanSheet].unlocked, isFalse);
    expect(all['linha']![AchievementKind.cleanSheet].unlocked, isFalse);
  });

  test('no rodízio o time que nem entrou em quadra não ganha paredão', () {
    // A e B jogam a única queda (A vence por 1 a 0); C fica na fila.
    final rotation = TeamRotation.initial(
      3,
      TieRule.saemAmbos,
    ).withGoal('A', 1).next(elapsedMs: 1, activeEvents: 1).finished();
    final all = Achievements.calculate([
      match(1, [
        p('gA', 'A', position: 'goleiro'),
        p('gB', 'B', position: 'goleiro'),
        p('gC', 'C', position: 'goleiro'),
      ], rotation: rotation),
    ]);
    expect(rotation.played['C'] ?? 0, 0);
    expect(all['gA']![AchievementKind.cleanSheet].unlocked, isTrue);
    expect(all['gB']![AchievementKind.cleanSheet].unlocked, isFalse);
    expect(all['gC']![AchievementKind.cleanSheet].unlocked, isFalse);
  });

  test('marcas numa mesma partida: faz tudo, poker, garçom e muralha', () {
    final all = Achievements.calculate([
      match(1, [
        p('ana', 'A', goals: 1, assists: 3),
        p('gol', 'B', position: 'goleiro', saves: 9),
      ], scoreA: 1),
      match(2, [
        p('ana', 'A', goals: 4),
        p('gol', 'B', position: 'goleiro', saves: 12),
      ], scoreA: 4),
      match(3, [
        p('ana', 'A', goals: 5, assists: 1),
        p('gol', 'B', position: 'goleiro', saves: 10),
      ], scoreA: 5),
    ]);
    final ana = all['ana']!, gol = all['gol']!;
    expect(ana[AchievementKind.allRounder].unlockedInMatch, 'm1');
    expect(ana[AchievementKind.allRounder].times, 2);
    expect(ana[AchievementKind.playmaker].unlockedInMatch, 'm1');
    expect(ana[AchievementKind.poker].unlockedInMatch, 'm2');
    expect(ana[AchievementKind.poker].times, 2);
    expect(ana[AchievementKind.hatTrick].times, 2);
    expect(gol[AchievementKind.wall].unlockedInMatch, 'm2');
    expect(gol[AchievementKind.wall].times, 2);
    expect(gol[AchievementKind.allRounder].best, 0);
  });

  test('vitórias seguidas não zeram com falta, só com derrota ou empate', () {
    final all = Achievements.calculate([
      for (var n = 1; n <= 3; n++) match(n, [p('ana', 'A')], scoreA: 1),
      // Ana falta à quarta; a sequência de vitórias continua.
      match(4, [p('bia', 'A')], scoreA: 1),
      match(5, [p('ana', 'A')], scoreA: 1),
      match(6, [p('ana', 'A'), p('bia', 'B')], scoreA: 1, scoreB: 1),
      match(7, [p('ana', 'A')], scoreA: 2),
    ]);
    final ana = all['ana']!;
    expect(ana[AchievementKind.firstWin].unlockedInMatch, 'm1');
    expect(ana[AchievementKind.winStreak].unlocked, isFalse);
    expect(ana[AchievementKind.winStreak].best, 4);
    // A falta zera a presença: 5 jogos seguidos não saiu.
    expect(ana[AchievementKind.fiveInARow].best, 3);
    expect(ana.currentStreak, 3);
    final run = Achievements.calculate([
      for (var n = 1; n <= 5; n++) match(n, [p('ana', 'A')], scoreA: 1),
    ])['ana']!;
    expect(run[AchievementKind.winStreak].unlockedInMatch, 'm5');
    expect(run[AchievementKind.fiveInARow].unlockedInMatch, 'm5');
  });

  test('totais no grupo: goleador e veterano', () {
    final all = Achievements.calculate([
      for (var n = 1; n <= 25; n++)
        match(n, [p('ana', 'A', goals: n == 13 ? 13 : 1)]),
    ]);
    final ana = all['ana']!;
    // 12 gols até a partida 12; 25 na 13.
    expect(ana[AchievementKind.goals25].unlockedInMatch, 'm13');
    expect(ana[AchievementKind.games25].unlockedInMatch, 'm25');
    expect(ana[AchievementKind.games25].best, 25);
  });

  test('rei da quadra só no rodízio, para o campeão do dia', () {
    final rotation = TeamRotation.initial(
      3,
      TieRule.saemAmbos,
    ).withGoal('A', 1).next(elapsedMs: 1, activeEvents: 1).finished();
    final all = Achievements.calculate([
      match(1, [
        p('ana', 'A'),
        p('bia', 'B'),
        p('caio', 'C'),
      ], rotation: rotation),
      match(2, [p('bia', 'A')], scoreA: 1),
    ]);
    expect(all['ana']![AchievementKind.rotationChampion].unlocked, isTrue);
    expect(all['bia']![AchievementKind.rotationChampion].unlocked, isFalse);
    expect(all['caio']![AchievementKind.rotationChampion].unlocked, isFalse);
  });

  testWidgets('abrir as conquistas pelo ranking com as da turma', (t) async {
    final groups = FakeGroups(FakeAuth())
      ..membersByGroup['g'] = const [
        GroupMember(
          uid: 'ana',
          name: 'Ana',
          position: 'pivo',
          role: GroupRole.proprietario,
        ),
        GroupMember(
          uid: 'bia',
          name: 'Bia',
          position: 'goleiro',
          role: GroupRole.jogador,
        ),
      ]
      ..archivedMatchesByGroup['g'] = [
        match(1, [
          p('ana', 'A', goals: 3),
          p('bia', 'B', position: 'goleiro'),
        ], scoreA: 3),
      ]
      ..matchesByGroup['g'] = [
        match(2, [
          p('ana', 'A', goals: 1),
          p('bia', 'B', position: 'goleiro'),
        ], scoreA: 1),
      ];
    await t.pumpWidget(
      ProviderScope(
        overrides: [groupRepositoryProvider.overrideWithValue(groups)],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const GroupRankingScreen(
            uid: 'ana',
            groupId: 'g',
            groupName: 'Futsal de Quarta',
            timeZone: 'America/Sao_Paulo',
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('ranking-achievements')));
    await t.pumpAndSettle();
    expect(
      find.text(
        '3 conquistas desbloqueadas de 14 · 2 partidas encerradas no grupo.',
      ),
      findsOneWidget,
    );
    expect(find.text('Você está há 2 partidas sem faltar.'), findsOneWidget);
    expect(
      t.widget<Text>(find.byKey(const Key('achievement-hatTrick-detail'))).data,
      'Desde 01/12/2026',
    );
    expect(
      t
          .widget<Text>(find.byKey(const Key('achievement-tenInARow-detail')))
          .data,
      'Maior sequência: 2 partidas de 10',
    );
    await t.scrollUntilVisible(
      find.byKey(const Key('achievement-team-cleanSheet')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    // Primeiro gol, primeira vitória e hat-trick.
    expect(find.text('Ana (você)'), findsNWidgets(3));
    expect(find.text('Paredão · ninguém ainda'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
