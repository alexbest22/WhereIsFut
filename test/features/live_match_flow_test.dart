import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/core/theme/app_theme.dart';
import 'package:where_is_fut/features/matches/domain/live_match_models.dart';
import 'package:where_is_fut/features/matches/domain/team_rotation.dart';
import 'package:where_is_fut/features/matches/presentation/teams_screen.dart';
import 'package:where_is_fut/features/matches/presentation/live_match_screen.dart';
import 'package:where_is_fut/features/matches/presentation/live_match_controller.dart';
import 'package:where_is_fut/features/matches/presentation/live_match_effects.dart';
import 'package:where_is_fut/features/matches/presentation/live_providers.dart';
import 'package:where_is_fut/features/matches/presentation/mvp_providers.dart';

import '../support/fake_live_match_repository.dart';
import '../support/fake_mvp_repository.dart';

class Effects implements LiveMatchEffects {
  @override
  Future<void> awake(bool enabled) async {}
  int unlocks = 0;
  @override
  void unlock() => unlocks++;
  @override
  Future<void> alarm() async {}
  @override
  Future<void> close() async {}
}

Future<void> tap(WidgetTester t, String key) async {
  final f = find.byKey(Key(key));
  if (f.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      f,
      200,
      scrollable: find.byType(Scrollable).last,
    );
  } else {
    await t.ensureVisible(f);
  }
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('fechar diálogo privado quando a sessão sair', (t) async {
    final repo = FakeLiveMatches(() => DateTime.utc(2026, 11, 16));
    final signedIn = ValueNotifier(true);
    final effects = Effects();
    addTearDown(repo.close);
    addTearDown(signedIn.dispose);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          liveRepositoryProvider('owner').overrideWithValue(repo),
          liveStoreProvider(('owner', 'g', 'm'))
              .overrideWithValue(MemoryLiveStore()),
          liveEffectsProvider.overrideWithValue(effects),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: ValueListenableBuilder<bool>(
            valueListenable: signedIn,
            builder: (_, active, _) => active
                ? Navigator(
                    onGenerateRoute: (_) => MaterialPageRoute<void>(
                      builder: (_) => const LiveMatchScreen(
                        uid: 'owner',
                        groupId: 'g',
                        matchId: 'm',
                      ),
                    ),
                  )
                : const Text('Sessão encerrada'),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(effects.unlocks, 0);
    await tap(t, 'live-finish');
    expect(find.text('Encerrar Fut?'), findsOneWidget);
    // O toque na súmula libera o apito do navegador.
    expect(effects.unlocks, greaterThan(0));
    signedIn.value = false;
    await t.pumpAndSettle();
    expect(find.text('Sessão encerrada'), findsOneWidget);
    expect(find.text('Encerrar Fut?'), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'iniciar pela tela de times registrar gol e encerrar com resumo',
    (t) async {
      final now = DateTime.utc(2026, 11, 16), repo = FakeLiveMatches(() => now);
      repo.state = const LiveMatchState(
        status: 'aberta',
        drawId: 'draw',
        rosterVersion: 4,
      );
      addTearDown(repo.close);
      final controller = LiveMatchController(
        repository: repo,
        store: MemoryLiveStore(),
        uid: 'owner',
        groupId: 'g',
        matchId: 'm',
        now: () => now,
        monotonicMs: () => 0,
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      final mvp = FakeMvp(uid: 'owner', finishedAt: null);
      addTearDown(mvp.close);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            liveRepositoryProvider('owner').overrideWithValue(repo),
            liveControllerProvider(('owner', 'g', 'm'))
                .overrideWithValue(controller),
            liveStoreProvider(('owner', 'g', 'm'))
                .overrideWithValue(MemoryLiveStore()),
            liveEffectsProvider.overrideWithValue(Effects()),
            mvpRepositoryProvider('owner').overrideWithValue(mvp),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const TeamsScreen(
              uid: 'owner',
              groupId: 'g',
              matchId: 'm',
              canManage: true,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const Key('teams-difference')), findsOneWidget);
      await tap(t, 'teams-start');
      await tap(t, 'live-start-confirm');
      await t.pumpAndSettle();
      expect(find.text('Partida ao vivo'), findsOneWidget);
      await tap(t, 'live-goal-owner');
      await t.pumpAndSettle();
      expect(t.widget<Text>(find.byKey(const Key('live-score-a'))).data, '1');
      await tap(t, 'live-finish');
      await tap(t, 'live-finish-confirm');
      await t.pumpAndSettle();
      expect(find.text('Súmula e evolução'), findsOneWidget);
      expect(find.byKey(const Key('mvp-section')), findsOneWidget);
      mvp
        ..finishedAt = DateTime.now()
        ..emit();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('mvp-candidate-b1')), findsOneWidget);
      await t.scrollUntilVisible(
        find.byKey(const Key('live-evolution-count')),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('4 de 4 cartas atualizadas'), findsOneWidget);
      for (final player in repo.roster) {
        final career = repo.careers[player.uid]!;
        expect(career.games, 1);
        expect(career.goals, player.uid == 'owner' ? 1 : 0);
        expect(career.wins, player.team == 'A' ? 1 : 0);
        expect(
          career.toMap()['xp'],
          repo.results[player.uid]!.before.toMap()['xp'],
        );
      }
      await repo.applyResult('g', 'm', 'owner');
      expect(repo.careers['owner']!.games, 1);
      expect(repo.careers['owner']!.goals, 1);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'permitir acompanhar sem habilitar controles para outro integrante',
    (t) async {
      final repo = FakeLiveMatches(() => DateTime.utc(2026, 11, 16));
      addTearDown(repo.close);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            liveRepositoryProvider('viewer').overrideWithValue(repo),
            liveStoreProvider(('viewer', 'g', 'm'))
                .overrideWithValue(MemoryLiveStore()),
            liveEffectsProvider.overrideWithValue(Effects()),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const LiveMatchScreen(
              uid: 'viewer',
              groupId: 'g',
              matchId: 'm',
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const Key('live-pause')), findsNothing);
      await t.ensureVisible(find.byKey(const Key('live-goal-owner')));
      expect(
        t
            .widget<TextButton>(find.byKey(const Key('live-goal-owner')))
            .onPressed,
        isNull,
      );
      expect(find.byKey(const Key('live-finish')), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'selecionar quantidade de equipes e jogadores por time no sorteio e exibir na súmula',
    (t) async {
      final now = DateTime.utc(2026, 11, 16), repo = FakeLiveMatches(() => now);
      repo.roster
        ..clear()
        ..addAll(const [
          TeamPlayer(uid: 'owner', name: 'Dono', position: 'ala', team: 'A'),
          TeamPlayer(uid: 'p2', name: 'Atleta 2', position: 'fixo', team: 'A'),
          TeamPlayer(uid: 'p3', name: 'Atleta 3', position: 'pivo', team: 'B'),
          TeamPlayer(uid: 'p4', name: 'Atleta 4', position: 'ala', team: 'B'),
          TeamPlayer(uid: 'p5', name: 'Atleta 5', position: 'fixo', team: 'A'),
          TeamPlayer(
            uid: 'p6',
            name: 'Goleiro 6',
            position: 'goleiro',
            team: 'B',
          ),
        ]);
      repo.state = const LiveMatchState(
        status: 'aberta',
        drawId: 'draw',
        rosterVersion: 6,
      );
      addTearDown(repo.close);
      final controller = LiveMatchController(
        repository: repo,
        store: MemoryLiveStore(),
        uid: 'owner',
        groupId: 'g',
        matchId: 'm',
        now: () => now,
        monotonicMs: () => 0,
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            liveRepositoryProvider('owner').overrideWithValue(repo),
            liveControllerProvider(('owner', 'g', 'm'))
                .overrideWithValue(controller),
            liveStoreProvider(('owner', 'g', 'm'))
                .overrideWithValue(MemoryLiveStore()),
            liveEffectsProvider.overrideWithValue(Effects()),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const TeamsScreen(
              uid: 'owner',
              groupId: 'g',
              matchId: 'm',
              canManage: true,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await tap(t, 'teams-size-2');
      await tap(t, 'teams-draw');
      expect(repo.lastTeamCount, 3);
      expect(repo.lastPlayersPerTeam, 2);
      expect(
        find.text('Formato: 3 equipes · até 2 jogadores por time'),
        findsOneWidget,
      );
      expect(find.text('TIME C'), findsOneWidget);
      await tap(t, 'teams-start');
      expect(find.text('Rodízio "quem ganha fica"'), findsOneWidget);
      await tap(t, 'tie-rule-penaltis');
      await tap(t, 'live-start-confirm');
      await t.pumpAndSettle();
      expect(repo.rotation?.tieRule, TieRule.penaltis);
      expect(find.text('Próximos: Time C'), findsOneWidget);
      await t.scrollUntilVisible(
        find.byKey(const Key('live-team-title-C')),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('TIME C · 1º na fila'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
