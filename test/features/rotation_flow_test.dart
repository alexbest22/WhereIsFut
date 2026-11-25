import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/core/theme/app_theme.dart';
import 'package:where_is_fut/features/matches/domain/live_match_models.dart';
import 'package:where_is_fut/features/matches/domain/team_rotation.dart';
import 'package:where_is_fut/features/matches/presentation/live_match_controller.dart';
import 'package:where_is_fut/features/matches/presentation/live_match_effects.dart';
import 'package:where_is_fut/features/matches/presentation/live_match_screen.dart';
import 'package:where_is_fut/features/matches/presentation/live_providers.dart';

import '../support/fake_live_match_repository.dart';

Future<void> drain() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class Effects implements LiveMatchEffects {
  @override
  Future<void> awake(bool enabled) async {}
  @override
  Future<void> alarm() async {}
  @override
  Future<void> close() async {}
  @override
  void unlock() {}
}

final now = DateTime.utc(2026, 11, 24, 20);
var tick = 0;

Future<FakeLiveMatches> rotatingRepo(TieRule rule) async {
  final repo = FakeLiveMatches(() => now);
  repo.roster
    ..clear()
    ..addAll(const [
      TeamPlayer(uid: 'owner', name: 'Dono', position: 'ala', team: 'A'),
      TeamPlayer(uid: 'a2', name: 'Goleiro A', position: 'goleiro', team: 'A'),
      TeamPlayer(uid: 'b1', name: 'Rival', position: 'pivo', team: 'B'),
      TeamPlayer(uid: 'b2', name: 'Goleiro B', position: 'goleiro', team: 'B'),
      TeamPlayer(uid: 'c1', name: 'Desafiante', position: 'fixo', team: 'C'),
      TeamPlayer(uid: 'c2', name: 'Goleiro C', position: 'goleiro', team: 'C'),
    ]);
  await repo.start('g', 'm', operationId: 'inicio', tieRule: rule);
  return repo;
}

Future<LiveMatchController> controllerFor(
  FakeLiveMatches repo,
  MemoryLiveStore store,
) async {
  final c = LiveMatchController(
    repository: repo,
    store: store,
    uid: 'owner',
    groupId: 'g',
    matchId: 'm',
    now: () => now,
    monotonicMs: () => tick,
    automatic: false,
  );
  await c.initialize();
  await drain();
  return c;
}

TeamPlayer player(LiveMatchController c, String uid) =>
    c.players.singleWhere((p) => p.uid == uid);

void main() {
  setUp(() => tick = 0);

  test(
    'encerrar queda sem conexão, recuperar o rascunho e sincronizar uma vez',
    () async {
      final repo = await rotatingRepo(TieRule.saemAmbos),
          store = MemoryLiveStore();
      addTearDown(repo.close);
      final c = await controllerFor(repo, store);
      expect(c.rotation!.court, ['A', 'B']);
      repo.offline = true;
      tick = 60000;
      await c.add(LiveActionType.gol, player(c, 'owner'));
      await c.endRound();
      await drain();
      expect(c.rotation!.court, ['A', 'C']);
      expect(c.rotation!.queue, ['B']);
      expect(c.rotation!.wins, {'A': 1});
      expect(c.canRecord(player(c, 'b1')), isFalse);
      await expectLater(
        c.add(LiveActionType.gol, player(c, 'b1')),
        throwsStateError,
      );
      expect(c.canUndo, isFalse);
      c.dispose();

      final recovered = await controllerFor(repo, store);
      addTearDown(recovered.dispose);
      expect(recovered.rotation!.court, ['A', 'C']);
      expect(recovered.pendingCount, greaterThanOrEqualTo(2));
      repo.offline = false;
      await recovered.sync();
      await recovered.sync();
      await drain();
      expect(recovered.pendingCount, 0);
      expect(repo.rotation!.court, ['A', 'C']);
      expect(repo.rotation!.wins, {'A': 1});
      expect(
        repo.journal.where((e) => e.type == LiveActionType.queda).length,
        1,
      );
      expect(recovered.rotation!.toMap(), repo.rotation!.toMap());
    },
  );

  test(
    'desfazer e dar assistência somente para lances da queda atual',
    () async {
      final repo = await rotatingRepo(TieRule.saemAmbos);
      addTearDown(repo.close);
      final c = await controllerFor(repo, MemoryLiveStore());
      addTearDown(c.dispose);
      await c.add(LiveActionType.gol, player(c, 'owner'));
      await c.endRound();
      await drain();
      expect(c.availableGoals(player(c, 'a2')), isEmpty);
      await c.add(LiveActionType.gol, player(c, 'c1'));
      await drain();
      expect(c.rotation!.score, [0, 1]);
      expect(c.availableGoals(player(c, 'c2')).length, 1);
      expect(c.canUndo, isTrue);
      await c.undo();
      await drain();
      expect(c.rotation!.score, [0, 0]);
      expect(c.canUndo, isFalse);
      expect(player(c, 'owner').goals, 1);
    },
  );

  test('substituir jogador e registrar saída sem perder os números', () async {
    final repo = await rotatingRepo(TieRule.saemAmbos);
    addTearDown(repo.close);
    final c = await controllerFor(repo, MemoryLiveStore());
    addTearDown(c.dispose);
    await c.add(LiveActionType.gol, player(c, 'owner'));
    await c.movePlayer(player(c, 'owner'), 'C');
    await c.markLeft(player(c, 'b1'));
    await drain();
    expect(player(c, 'owner').team, 'C');
    expect(player(c, 'owner').goals, 1);
    expect(c.canRecord(player(c, 'owner')), isFalse);
    expect(player(c, 'b1').left, isTrue);
    await expectLater(
      c.add(LiveActionType.defesa, player(c, 'b1')),
      throwsStateError,
    );
    await expectLater(c.markLeft(player(c, 'b1')), throwsStateError);
    await expectLater(c.movePlayer(player(c, 'a2'), 'A'), throwsStateError);
    expect(repo.roster.singleWhere((p) => p.uid == 'owner').team, 'C');
    expect(repo.roster.singleWhere((p) => p.uid == 'b1').left, isTrue);
    // O gol continua na queda e pode ser desfeito mesmo após a troca.
    expect(c.canUndo, isTrue);
    await c.undo();
    await drain();
    expect(c.rotation!.score, [0, 0]);
  });

  test(
    'pênaltis exigem vencedor e somente o campeão do dia soma vitória',
    () async {
      final repo = await rotatingRepo(TieRule.penaltis);
      addTearDown(repo.close);
      final c = await controllerFor(repo, MemoryLiveStore());
      addTearDown(c.dispose);
      await expectLater(c.endRound(), throwsStateError);
      await c.endRound(penaltyWinner: 'B');
      await drain();
      expect(c.rotation!.court, ['B', 'C']);
      await c.finish();
      await drain();
      expect(repo.rotation!.champion, 'B');
      expect(c.results['b1']!.after.wins, 1);
      expect(c.results['b2']!.after.wins, 1);
      expect(c.results['owner']!.after.wins, 0);
      expect(c.results['c1']!.after.games, 1);
    },
  );

  testWidgets('encerrar queda empatada pelos pênaltis na tela da súmula', (
    t,
  ) async {
    final repo = await rotatingRepo(TieRule.penaltis);
    addTearDown(repo.close);
    final c = (await t.runAsync(
      () => controllerFor(repo, MemoryLiveStore()),
    ))!;
    addTearDown(c.dispose);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          liveRepositoryProvider('owner').overrideWithValue(repo),
          liveControllerProvider(('owner', 'g', 'm')).overrideWithValue(c),
          liveStoreProvider(('owner', 'g', 'm'))
              .overrideWithValue(MemoryLiveStore()),
          liveEffectsProvider.overrideWithValue(Effects()),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const LiveMatchScreen(uid: 'owner', groupId: 'g', matchId: 'm'),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('1ª QUEDA · 00:00'), findsOneWidget);
    expect(find.text('Próximos: Time C'), findsOneWidget);
    await t.tap(find.byKey(const Key('live-end-round')));
    await t.pumpAndSettle();
    final confirm = find.byKey(const Key('live-end-round-confirm'));
    expect(t.widget<FilledButton>(confirm).onPressed, isNull);
    await t.tap(find.byKey(const Key('live-penalty-B')));
    await t.pumpAndSettle();
    expect(
      find.textContaining('Time B fica em quadra (vitória nos pênaltis)'),
      findsOneWidget,
    );
    await t.tap(confirm);
    await t.pumpAndSettle();
    expect(find.text('Próximos: Time A'), findsOneWidget);
    expect(find.text('Quedas vencidas: B 1'), findsOneWidget);
    await t.scrollUntilVisible(
      find.byKey(const Key('live-player-menu-owner')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await t.tap(find.byKey(const Key('live-player-menu-owner')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('live-leave-owner')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('live-leave-confirm')));
    await t.pumpAndSettle();
    expect(player(c, 'owner').left, isTrue);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
