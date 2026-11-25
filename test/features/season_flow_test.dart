import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/core/theme/app_theme.dart';
import 'package:where_is_fut/features/groups/domain/group_ranking.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/domain/season.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';
import 'package:where_is_fut/features/groups/presentation/group_ranking_screen.dart';
import 'package:where_is_fut/features/matches/domain/team_rotation.dart';

import '../support/fake_repositories.dart';

const members = [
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
  GroupMember(
    uid: 'caio',
    name: 'Caio',
    position: 'ala',
    role: GroupRole.jogador,
  ),
];

GroupMatchPlayerRecord p(
  String uid,
  String position,
  String team, {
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

/// Rodízio de 3 times em que C vence a única queda encerrada.
GroupMatchRecord rotationMatch(String id) {
  final r = TeamRotation.initial(3, TieRule.saemAmbos)
      .next(elapsedMs: 0, activeEvents: 0)
      .withGoal('C', 1)
      .next(elapsedMs: 1, activeEvents: 1)
      .finished();
  return GroupMatchRecord(
    matchId: id,
    scoreA: 0,
    scoreB: 0,
    rotation: r,
    players: [
      p('ana', 'pivo', 'C', goals: 1),
      p('bia', 'goleiro', 'B', saves: 3),
      p('caio', 'ala', 'A', assists: 1),
    ],
  );
}

Future<FakeGroups> mount(WidgetTester t, {required bool canManage}) async {
  final groups = FakeGroups(FakeAuth())
    ..membersByGroup['g'] = members
    ..matchesByGroup['g'] = [rotationMatch('m1'), rotationMatch('m2')];
  await t.pumpWidget(
    ProviderScope(
      overrides: [groupRepositoryProvider.overrideWithValue(groups)],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: GroupRankingScreen(
          uid: 'ana',
          groupId: 'g',
          groupName: 'Pelada de Quinta',
          canManage: canManage,
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  return groups;
}

void main() {
  test(
    'ranking contar vitória do campeão do rodízio e destaques da temporada',
    () {
      final ranking = GroupRanking.calculate(
        members: members,
        attributesByUid: const {},
        matches: [rotationMatch('m1'), rotationMatch('m2')],
        seasonNumber: 3,
      );
      expect(ranking.seasonNumber, 3);
      expect(ranking.topWinners.map((e) => (e.uid, e.wins)), [('ana', 2)]);
      // B empatou 0 × 0 na única queda que jogou: zero gols sofridos em cada partida.
      final keeper = ranking.topGoalkeepers.single;
      expect((keeper.uid, keeper.saves, keeper.cleanSheets), ('bia', 6, 2));
      final h = HallOfFameSeason.highlightsFrom(ranking);
      expect(h['artilheiro'], {'uid': 'ana', 'nome': 'Ana', 'valor': 2});
      expect(h['garcom'], {'uid': 'caio', 'nome': 'Caio', 'valor': 2});
      expect(h['paredao'], {'uid': 'bia', 'nome': 'Bia', 'valor': 6});
      expect(h['vitorias'], {'uid': 'ana', 'nome': 'Ana', 'valor': 2});
      final empty = HallOfFameSeason.highlightsFrom(
        GroupRanking.calculate(
          members: members,
          attributesByUid: const {},
          matches: const [],
        ),
      );
      expect(empty.values.every((v) => v == null), isTrue);
    },
  );

  testWidgets(
    'encerrar temporada, salvar no Hall da Fama e reiniciar o ranking',
    (t) async {
      final groups = await mount(t, canManage: true);
      expect(
        find.text('Temporada 1 · desde a criação do grupo'),
        findsOneWidget,
      );
      await t.tap(find.byKey(const Key('ranking-tab-wins')));
      await t.pumpAndSettle();
      expect(find.text('2 vitórias • 2 partidas'), findsOneWidget);
      await t.tap(find.byKey(const Key('ranking-close-season')));
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const Key('season-name-input')),
        'Clausura 2026',
      );
      await t.tap(find.byKey(const Key('season-close-confirm')));
      await t.pumpAndSettle();
      expect(find.text('Hall da Fama'), findsWidgets);
      expect(find.text('Clausura 2026'), findsOneWidget);
      expect(find.text('Ana · 2 gols'), findsOneWidget);
      expect(find.text('Bia · 6 defesas'), findsOneWidget);
      expect(groups.seasonsByGroup['g']!.single.matches, 2);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('Temporada 2 · desde 24/11/2026'), findsOneWidget);
      expect(
        find.text('Nenhuma partida finalizada nesta temporada.'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('jogador ver o Hall da Fama sem poder encerrar temporada', (
    t,
  ) async {
    await mount(t, canManage: false);
    expect(find.byKey(const Key('ranking-close-season')), findsNothing);
    await t.tap(find.byKey(const Key('ranking-hall')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('hall-empty')), findsOneWidget);
    expect(find.text('Nenhuma temporada encerrada ainda.'), findsOneWidget);
  });
}
