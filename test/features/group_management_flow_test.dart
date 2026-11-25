import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/cards/domain/player_attributes.dart';
import 'package:where_is_fut/features/groups/domain/group_ranking.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';

import '../support/fake_repositories.dart';

Future<void> tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      180,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> mount(
  WidgetTester tester,
  FakeAuth auth,
  FakeProfiles profiles,
  FakeGroups groups,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        profileRepositoryProvider.overrideWithValue(profiles),
        groupRepositoryProvider.overrideWithValue(groups),
      ],
      child: const WhereIsFutApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'proprietário promover administrador, rebaixar a jogador, remover integrante e preservar proprietário',
    (tester) async {
      final auth = FakeAuth();
      addTearDown(auth.close);
      final profiles = FakeProfiles();
      final groups = FakeGroups(auth);
      profiles.records['conta-principal'] = const UserProfile(
        uid: 'conta-principal',
        name: 'Dono Pelada',
        nickname: 'Dono',
        position: 'ala',
      );
      await auth.signIn(
        email: 'dono@whereisfut.test',
        password: 'SomenteDemo#2026',
      );
      final created = await groups.createGroup(
        const GroupDraft(
          name: 'Pelada Gestão',
          location: 'Quadra Central',
          weekday: 6,
          startTime: '19:00',
        ),
        operationId: 'grupo-gestao',
      );
      groups.membersByGroup[created.id] = const [
        GroupMember(
          uid: 'conta-principal',
          name: 'Dono Pelada',
          position: 'ala',
          role: GroupRole.proprietario,
        ),
        GroupMember(
          uid: 'jogador-1',
          name: 'Carlos Ala',
          position: 'ala',
          role: GroupRole.jogador,
        ),
        GroupMember(
          uid: 'jogador-2',
          name: 'Beto Fixo',
          position: 'fixo',
          role: GroupRole.jogador,
        ),
      ];

      await mount(tester, auth, profiles, groups);
      await tapKey(tester, 'group-${created.id}');

      // Proprietário não possui menu de remoção/alteração sobre si mesmo
      expect(
        find.byKey(const Key('member-actions-conta-principal')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('member-actions-jogador-1')),
        findsOneWidget,
      );

      // Promover jogador-1 para administrador
      await tapKey(tester, 'member-actions-jogador-1');
      await tapKey(tester, 'member-promote-jogador-1');
      expect(groups.roleUpdates, 1);
      expect(find.text('Ala • Administrador'), findsOneWidget);

      // Rebaixar jogador-1 novamente para jogador
      await tapKey(tester, 'member-actions-jogador-1');
      await tapKey(tester, 'member-demote-jogador-1');
      expect(groups.roleUpdates, 2);
      expect(find.text('Ala • Administrador'), findsNothing);

      // Cancelar remoção preserva integrante
      await tapKey(tester, 'member-actions-jogador-2');
      await tapKey(tester, 'member-remove-jogador-2');
      expect(find.text('Remover integrante?'), findsOneWidget);
      await tapKey(tester, 'member-remove-cancel');
      expect(groups.removals, 0);
      expect(find.text('Beto Fixo'), findsOneWidget);

      // Confirmar remoção retira integrante
      await tapKey(tester, 'member-actions-jogador-2');
      await tapKey(tester, 'member-remove-jogador-2');
      await tapKey(tester, 'member-remove-confirm');
      expect(groups.removals, 1);
      expect(find.text('Beto Fixo'), findsNothing);
    },
  );

  testWidgets(
    'exibir pódio de cartas e abas de artilheiro, garçom e paredão inclusive com texto ampliado',
    (tester) async {
      final auth = FakeAuth();
      addTearDown(auth.close);
      final profiles = FakeProfiles();
      final groups = FakeGroups(auth);
      profiles.records['conta-principal'] = const UserProfile(
        uid: 'conta-principal',
        name: 'Dono Pelada',
        nickname: 'Dono',
        position: 'ala',
      );
      await auth.signIn(
        email: 'dono@whereisfut.test',
        password: 'SomenteDemo#2026',
      );
      final created = await groups.createGroup(
        const GroupDraft(
          name: 'Pelada Ranking',
          location: 'Quadra A',
          weekday: 4,
          startTime: '20:00',
        ),
        operationId: 'grupo-ranking',
      );
      groups.membersByGroup[created.id] = const [
        GroupMember(
          uid: 'conta-principal',
          name: 'Dono Pelada',
          position: 'ala',
          role: GroupRole.proprietario,
        ),
        GroupMember(
          uid: 'pivo-top',
          name: 'Artilheiro Nato',
          position: 'pivo',
          role: GroupRole.jogador,
        ),
        GroupMember(
          uid: 'goleiro-top',
          name: 'Goleiro Paredão',
          position: 'goleiro',
          role: GroupRole.jogador,
        ),
      ];
      groups.attributesByUid['pivo-top'] = const PlayerAttributes(
        rit: 88,
        fin: 92,
        pas: 78,
        dri: 85,
        def: 60,
        fis: 75,
      );
      groups.attributesByUid['conta-principal'] = const PlayerAttributes(
        rit: 76,
        fin: 70,
        pas: 82,
        dri: 78,
        def: 65,
        fis: 72,
      );
      groups.attributesByUid['goleiro-top'] = const PlayerAttributes(
        rit: 70,
        fin: 60,
        pas: 72,
        dri: 62,
        def: 84,
        fis: 76,
      );
      groups.matchesByGroup[created.id] = const [
        GroupMatchRecord(
          matchId: 'm1',
          scoreA: 3,
          scoreB: 0,
          players: [
            GroupMatchPlayerRecord(
              uid: 'pivo-top',
              position: 'pivo',
              team: 'A',
              goals: 3,
              assists: 0,
              saves: 0,
            ),
            GroupMatchPlayerRecord(
              uid: 'conta-principal',
              position: 'ala',
              team: 'A',
              goals: 0,
              assists: 2,
              saves: 1,
            ),
            GroupMatchPlayerRecord(
              uid: 'goleiro-top',
              position: 'goleiro',
              team: 'A',
              goals: 0,
              assists: 0,
              saves: 6,
            ),
          ],
        ),
      ];

      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await mount(tester, auth, profiles, groups);
      await tapKey(tester, 'group-${created.id}');
      await tapKey(tester, 'group-ranking');

      expect(find.byKey(const Key('ranking-group-name')), findsOneWidget);
      expect(
        find.text('1 partida finalizada nesta temporada.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('ranking-overall-1')), findsOneWidget);
      expect(find.textContaining('1º lugar • Artilheiro Nato'), findsOneWidget);

      await tapKey(tester, 'ranking-tab-scorers');
      expect(find.byKey(const Key('ranking-scorers-1')), findsOneWidget);
      expect(
        find.text('3 gols • 1 partida (1 vitória)'),
        findsOneWidget,
      );

      await tapKey(tester, 'ranking-tab-assists');
      expect(find.byKey(const Key('ranking-assists-1')), findsOneWidget);
      expect(
        find.text('2 assistências • 1 partida (1 vitória)'),
        findsOneWidget,
      );

      await tapKey(tester, 'ranking-tab-keepers');
      expect(find.byKey(const Key('ranking-keepers-1')), findsOneWidget);
      expect(
        find.text('6 defesas • 1 jogo sem sofrer gol'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'respeitar permissões de administrador/jogador e tratar estado vazio e erro no ranking',
    (tester) async {
      final auth = FakeAuth();
      addTearDown(auth.close);
      final profiles = FakeProfiles();
      final groups = FakeGroups(auth);
      profiles.records['conta-principal'] = const UserProfile(
        uid: 'conta-principal',
        name: 'Admin Pelada',
        nickname: 'Admin',
        position: 'fixo',
      );
      await auth.signIn(
        email: 'admin@whereisfut.test',
        password: 'SomenteDemo#2026',
      );
      groups.owners['grupo-admin'] = 'conta-principal';
      groups.records['grupo-admin'] = const PeladaGroup(
        id: 'grupo-admin',
        name: 'Pelada Permissão',
        location: 'Quadra B',
        role: GroupRole.administrador,
      );
      groups.membersByGroup['grupo-admin'] = const [
        GroupMember(
          uid: 'dono-original',
          name: 'Dono Original',
          position: 'pivo',
          role: GroupRole.proprietario,
        ),
        GroupMember(
          uid: 'conta-principal',
          name: 'Admin Pelada',
          position: 'fixo',
          role: GroupRole.administrador,
        ),
        GroupMember(
          uid: 'outro-admin',
          name: 'Outro Admin',
          position: 'ala',
          role: GroupRole.administrador,
        ),
        GroupMember(
          uid: 'jogador-comum',
          name: 'Jogador Comum',
          position: 'ala',
          role: GroupRole.jogador,
        ),
      ];
      groups.rankingError = StateError('Falha temporária ao carregar ranking.');

      await mount(tester, auth, profiles, groups);
      await tapKey(tester, 'group-grupo-admin');

      // Administrador não pode gerir proprietário, a si mesmo nem outro admin
      expect(
        find.byKey(const Key('member-actions-dono-original')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('member-actions-conta-principal')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('member-actions-outro-admin')),
        findsNothing,
      );
      // Administrador pode remover jogador comum, mas não alterar seu papel
      expect(
        find.byKey(const Key('member-actions-jogador-comum')),
        findsOneWidget,
      );
      await tapKey(tester, 'member-actions-jogador-comum');
      expect(
        find.byKey(const Key('member-promote-jogador-comum')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('member-remove-jogador-comum')),
        findsOneWidget,
      );
      // Fechar menu popup tocando fora
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // Abrir ranking com erro inicial e recuperar via Tentar novamente
      await tapKey(tester, 'group-ranking');
      expect(
        find.text('Falha temporária ao carregar ranking.'),
        findsOneWidget,
      );
      groups.rankingError = null;
      await tapKey(tester, 'ranking-retry');
      expect(
        find.text('Nenhuma partida finalizada nesta temporada.'),
        findsOneWidget,
      );

      await tapKey(tester, 'ranking-tab-scorers');
      expect(find.byKey(const Key('ranking-empty-scorers')), findsOneWidget);
      await tapKey(tester, 'ranking-tab-assists');
      expect(find.byKey(const Key('ranking-empty-assists')), findsOneWidget);
      await tapKey(tester, 'ranking-tab-keepers');
      expect(find.byKey(const Key('ranking-empty-keepers')), findsOneWidget);
    },
  );
}
