import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/core/theme/app_theme.dart';
import 'package:where_is_fut/features/cards/domain/player_attributes.dart';
import 'package:where_is_fut/features/matches/domain/live_match_models.dart';
import 'package:where_is_fut/features/cards/domain/player_career.dart';
import 'package:where_is_fut/features/matches/presentation/card_evolution_screen.dart';
import 'package:where_is_fut/features/matches/presentation/live_match_controller.dart';
import 'package:where_is_fut/features/matches/presentation/live_match_effects.dart';
import 'package:where_is_fut/features/matches/presentation/live_match_screen.dart';
import 'package:where_is_fut/features/matches/presentation/live_providers.dart';
import 'package:where_is_fut/features/matches/presentation/mvp_providers.dart';

import '../support/fake_live_match_repository.dart';
import '../support/fake_mvp_repository.dart';

class _Effects implements LiveMatchEffects {
  @override
  Future<void> awake(bool enabled) async {}
  @override
  void unlock() {}
  @override
  Future<void> alarm() async {}
  @override
  Future<void> close() async {}
}

Future<LiveMatchController> _mount(WidgetTester t) async {
  final now = DateTime.utc(2026, 11, 16);
  final repo = FakeLiveMatches(() => now);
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
        liveEffectsProvider.overrideWithValue(_Effects()),
        mvpRepositoryProvider('owner').overrideWithValue(mvp),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: const LiveMatchScreen(uid: 'owner', groupId: 'g', matchId: 'm'),
      ),
    ),
  );
  await t.pumpAndSettle();
  return controller;
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

String _scoreA(WidgetTester t) =>
    t.widget<Text>(find.byKey(const Key('live-score-a'))).data!;

final _snackUndo = find.descendant(
  of: find.byKey(const Key('live-recorded')),
  matching: find.text('Desfazer'),
);

void main() {
  test('nomear lances com acentuação', () {
    expect(liveActionLabel(LiveActionType.gol), 'Gol');
    expect(liveActionLabel(LiveActionType.assistencia), 'Assistência');
    expect(liveActionLabel(LiveActionType.defesa), 'Defesa');
  });

  testWidgets('confirmar lance com aviso e desfazer pelo próprio aviso', (
    t,
  ) async {
    await _mount(t);
    await _tap(t, find.byKey(const Key('live-goal-owner')));
    expect(find.text('Gol de Dono · Time A'), findsOneWidget);
    expect(_scoreA(t), '1');
    expect(find.textContaining('1 gol · 0 assistências · 0 defesas'), findsOne);
    await t.scrollUntilVisible(
      find.text('Gol · Dono'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Gol · Dono'), findsOneWidget);
    await t.tap(_snackUndo);
    await t.pumpAndSettle();
    expect(_scoreA(t), '0');
    expect(find.text('Lance desfeito'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('aviso some sozinho sem cobrir a súmula', (t) async {
    await _mount(t);
    await _tap(t, find.byKey(const Key('live-goal-owner')));
    expect(find.byKey(const Key('live-recorded')), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('live-recorded')), findsNothing);
  });

  testWidgets('não desfazer pelo aviso um lance que já não é o último', (
    t,
  ) async {
    final c = await _mount(t);
    await _tap(t, find.byKey(const Key('live-goal-owner')));
    // Outro lance entra sem passar pelo botão (ex.: registrado em seguida).
    await c.add(LiveActionType.gol, c.players.firstWhere((p) => p.uid == 'a2'));
    await t.pumpAndSettle();
    expect(_scoreA(t), '2');
    await t.tap(_snackUndo);
    await t.pumpAndSettle();
    expect(_scoreA(t), '2');
    expect(find.text('Lance desfeito'), findsNothing);
  });

  testWidgets('voltar ao resumo ao encerrar pelo botão do fim da lista', (
    t,
  ) async {
    await _mount(t);
    await _tap(t, find.byKey(const Key('live-goal-owner')));
    await t.scrollUntilVisible(
      find.byKey(const Key('live-finish-bottom')),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await _tap(t, find.byKey(const Key('live-finish-bottom')));
    await _tap(t, find.byKey(const Key('live-finish-confirm')));
    expect(find.text('Súmula e evolução'), findsOneWidget);
    // Visível na tela, não só montado fora da área rolada.
    expect(find.byKey(const Key('mvp-section')).hitTestable(), findsOneWidget);
  });

  testWidgets('mostrar evolução das cartas em tela cheia sem estourar', (
    t,
  ) async {
    t.view.physicalSize = const Size(540, 960);
    t.view.devicePixelRatio = 1.5;
    addTearDown(t.view.reset);
    PlayerAttributes all(int v) =>
        PlayerAttributes(rit: v, fin: v, pas: v, dri: v, def: v, fis: v);
    final entries = [
      CardEvolution(
        player: const TeamPlayer(
          uid: 'p1',
          name: 'Aleksandra Wiśniewska-Kowalczyk',
          position: 'ala',
          team: 'A',
        ),
        before: PlayerCareer(attributes: all(64)),
        after: PlayerCareer(attributes: all(66)),
      ),
      CardEvolution(
        player: const TeamPlayer(
          uid: 'p2',
          name: 'Jo',
          position: 'fixo',
          team: 'B',
        ),
        before: PlayerCareer(attributes: all(70)),
        after: PlayerCareer(attributes: all(71)),
      ),
    ];
    var closed = false;
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(1.3),
          ),
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                await Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => CardEvolutionScreen(entries: entries),
                  ),
                );
                closed = true;
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('abrir'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    // Durante a contagem aparece um valor intermediário.
    expect(find.textContaining('64 → '), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.text('As cartas evoluíram!'), findsOneWidget);
    expect(find.text('1 de 2 cartas'), findsOneWidget);
    expect(find.text('64 → 66'), findsOneWidget);
    expect(find.text('Subiu para Prata!'), findsOneWidget);
    expect(find.text('+12 XP RIT'), findsOneWidget);
    await t.tap(find.byKey(const Key('evolution-next')));
    await t.pumpAndSettle();
    expect(find.text('2 de 2 cartas'), findsOneWidget);
    expect(find.text('70 → 71'), findsOneWidget);
    expect(find.textContaining('Subiu para'), findsNothing);
    await t.tap(find.byKey(const Key('evolution-done')));
    await t.pumpAndSettle();
    expect(closed, isTrue);
    expect(t.takeException(), isNull);
  });
}
