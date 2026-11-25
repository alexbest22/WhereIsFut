import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/core/theme/app_theme.dart';
import 'package:where_is_fut/features/cards/domain/player_career.dart';
import 'package:where_is_fut/features/matches/domain/live_match_models.dart';
import 'package:where_is_fut/features/matches/domain/mvp_vote.dart';
import 'package:where_is_fut/features/matches/presentation/mvp_providers.dart';
import 'package:where_is_fut/features/matches/presentation/mvp_vote_section.dart';

import '../support/fake_mvp_repository.dart';

const roster = [
  TeamPlayer(uid: 'owner', name: 'Dono', position: 'ala', team: 'A'),
  TeamPlayer(uid: 'a2', name: 'Parceiro', position: 'fixo', team: 'A'),
  TeamPlayer(uid: 'b1', name: 'Rival', position: 'pivo', team: 'B'),
  TeamPlayer(uid: 'b2', name: 'Goleiro', position: 'goleiro', team: 'B'),
];
final finished = DateTime(2026, 11, 24, 20);

Future<void> mount(
  WidgetTester t,
  FakeMvp repo, {
  required DateTime now,
  String uid = 'owner',
  double textScale = 1,
}) async {
  // Remonta do zero: cada cenário usa sua própria conta e substituições.
  await t.pumpWidget(const SizedBox.shrink());
  await t.pumpWidget(
    ProviderScope(
      overrides: [mvpRepositoryProvider(uid).overrideWithValue(repo)],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(540, 960),
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: MvpVoteSection(
                uid: uid,
                groupId: 'g',
                matchId: 'm',
                players: roster,
                now: () => now,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, String key) async {
  final target = find.byKey(Key(key));
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  group('apuração', () {
    test('trocar líder por maioria e somar empatados na ordem dos votos', () {
      var tally = MvpTally.empty.withVote('v1', 'a');
      expect(
        [tally.leaders, tally.leaderVotes, tally.total],
        [
          ['a'],
          1,
          1,
        ],
      );
      tally = tally.withVote('v2', 'b');
      expect(tally.leaders, ['a', 'b']);
      tally = tally.withVote('v3', 'b');
      expect(
        [tally.leaders, tally.leaderVotes],
        [
          ['b'],
          2,
        ],
      );
      tally = tally.withVote('v4', 'c');
      expect(
        [tally.leaders, tally.votes, tally.lastVoter],
        [
          ['b'],
          {'a': 1, 'b': 2, 'c': 1},
          'v4',
        ],
      );
      tally = tally.withVote('v5', 'a');
      expect(tally.leaders, ['b', 'a']);
      expect(tally.pendingAwards, ['b', 'a']);
      final copy = MvpTally.fromMap(tally.toMap());
      expect(copy.toMap(), tally.toMap());
      expect(MvpTally.empty.hasWinner, isFalse);
      expect(
        () => MvpTally.fromMap({
          'votos': {'a': -1},
          'total': 1,
          'liderVotos': 1,
        }),
        throwsFormatException,
      );
    });

    test('abrir por duas horas após o encerramento', () {
      final ballot = MvpBallot(finishedAt: finished, durationMs: 599999);
      expect(ballot.isOpen(finished.add(const Duration(minutes: 119))), isTrue);
      expect(ballot.isOpen(finished.add(const Duration(hours: 2))), isFalse);
      expect(ballot.grantsXp, isFalse);
      expect(
        const MvpBallot(finishedAt: null, durationMs: 0).isOpen(finished),
        isFalse,
      );
    });
  });

  group('bônus do craque', () {
    test('somar 2 XP DRI e 1 XP RIT sem contar partida', () {
      const before = PlayerCareer(games: 3, goals: 2, wins: 1, version: 5);
      final after = MvpAward.apply(before, durationMs: 600000);
      final xp = Map<String, int>.from(after.toMap()['xp'] as Map);
      expect(xp, {
        'rit': 41,
        'fin': 40,
        'pas': 40,
        'dri': 42,
        'def': 40,
        'fis': 40,
      });
      expect(
        [after.games, after.goals, after.wins, after.version],
        [3, 2, 1, 6],
      );
    });

    test('dar somente o selo em partida curta e respeitar o teto 99', () {
      final short = MvpAward.apply(const PlayerCareer(), durationMs: 599999);
      expect(short.toMap()['xp'], const PlayerCareer().toMap()['xp']);
      expect(short.version, 1);
      final top = PlayerCareer.fromMap({
        ...const PlayerCareer().toMap(),
        'xp': {
          'rit': 628,
          'fin': 40,
          'pas': 40,
          'dri': 627,
          'def': 40,
          'fis': 40,
        },
      });
      final capped = MvpAward.apply(top, durationMs: 1200000);
      expect((capped.toMap()['xp'] as Map)['dri'], 628);
      expect(capped.attributes.dri, 99);
    });
  });

  group('tela de votação', () {
    testWidgets('votar uma vez em outro participante com confirmação', (
      t,
    ) async {
      final repo = FakeMvp(uid: 'owner', finishedAt: finished);
      addTearDown(repo.close);
      await mount(t, repo, now: finished.add(const Duration(minutes: 30)));
      expect(find.text('Craque da partida'), findsOneWidget);
      expect(find.textContaining('faltam 1 h 30 min'), findsOneWidget);
      expect(find.byKey(const Key('mvp-candidate-owner')), findsNothing);
      expect(
        t.widget<FilledButton>(find.byKey(const Key('mvp-vote'))).onPressed,
        isNull,
      );
      await tap(t, 'mvp-candidate-b1');
      expect(find.text('Votar em Rival'), findsOneWidget);
      await tap(t, 'mvp-vote');
      expect(find.text('Votar em Rival?'), findsOneWidget);
      await tap(t, 'mvp-vote-confirm');
      expect(repo.votes, {'owner': 'b1'});
      expect(find.byKey(const Key('mvp-my-vote')), findsOneWidget);
      expect(find.text('Seu voto: Rival.'), findsOneWidget);
      expect(find.textContaining('1 voto até agora'), findsOneWidget);
      expect(find.byKey(const Key('mvp-vote')), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('informar quem não jogou e mostrar erro do voto', (t) async {
      final viewer = FakeMvp(uid: 'viewer', finishedAt: finished);
      addTearDown(viewer.close);
      await mount(
        t,
        viewer,
        uid: 'viewer',
        now: finished.add(const Duration(minutes: 1)),
      );
      expect(find.byKey(const Key('mvp-not-eligible')), findsOneWidget);
      expect(find.byKey(const Key('mvp-vote')), findsNothing);

      final repo = FakeMvp(uid: 'owner', finishedAt: finished)
        ..voteError = StateError(
          'O voto não foi aceito. A votação pode ter sido encerrada.',
        );
      addTearDown(repo.close);
      await mount(t, repo, now: finished.add(const Duration(minutes: 119)));
      expect(find.textContaining('faltam 1 minuto'), findsOneWidget);
      await tap(t, 'mvp-candidate-a2');
      await tap(t, 'mvp-vote');
      await tap(t, 'mvp-vote-confirm');
      expect(
        find.text('O voto não foi aceito. A votação pode ter sido encerrada.'),
        findsOneWidget,
      );
      expect(repo.votes, isEmpty);
    });

    testWidgets('encerrar com empate e registrar o selo dos dois craques', (
      t,
    ) async {
      final repo = FakeMvp(uid: 'owner', finishedAt: finished)
        ..castBy('owner', 'b1')
        ..castBy('b1', 'a2')
        ..castBy('b2', 'b1')
        ..castBy('a2', 'b1')
        ..castBy('x', 'a2')
        ..castBy('y', 'a2');
      addTearDown(repo.close);
      await mount(t, repo, now: finished.add(const Duration(hours: 3)));
      expect(repo.awardCalls, ['b1', 'a2']);
      expect(
        find.text('Empate no topo: os craques dividem o título.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('mvp-winner-b1')), findsOneWidget);
      expect(find.byKey(const Key('mvp-winner-a2')), findsOneWidget);
      expect(
        find.textContaining('Selo registrado na carta · 3 votos'),
        findsNWidgets(2),
      );
      expect(
        find.text('Bônus do craque: +2 XP DRI e +1 XP RIT na carta.'),
        findsOneWidget,
      );
      expect(find.textContaining('6 votos no total'), findsOneWidget);
      expect(repo.careers['b1']!.version, 1);
      expect((repo.careers['a2']!.toMap()['xp'] as Map)['dri'], 42);
      expect(t.takeException(), isNull);
    });

    testWidgets('permitir nova tentativa quando o registro do selo falhar', (
      t,
    ) async {
      final repo =
          FakeMvp(uid: 'owner', finishedAt: finished, durationMs: 300000)
            ..castBy('a2', 'b2')
            ..awardError = StateError('Sem conexão com o servidor.');
      addTearDown(repo.close);
      await mount(
        t,
        repo,
        now: finished.add(const Duration(hours: 2, seconds: 30)),
      );
      expect(find.text('Sem conexão com o servidor.'), findsOneWidget);
      expect(
        find.textContaining('Registrando o selo na carta'),
        findsOneWidget,
      );
      expect(
        find.text('Partida com menos de 10 minutos: somente o selo, sem XP.'),
        findsOneWidget,
      );
      repo.awardError = null;
      await tap(t, 'mvp-award-retry');
      expect(
        find.textContaining('Selo registrado na carta · 1 voto'),
        findsOneWidget,
      );
      expect(
        repo.careers['b2']!.toMap()['xp'],
        const PlayerCareer().toMap()['xp'],
      );
      expect(find.byKey(const Key('mvp-award-retry')), findsNothing);
    });

    testWidgets('mostrar partida sem craque e falha ao carregar', (t) async {
      final repo = FakeMvp(uid: 'owner', finishedAt: finished);
      addTearDown(repo.close);
      await mount(t, repo, now: finished.add(const Duration(days: 1)));
      expect(find.byKey(const Key('mvp-no-votes')), findsOneWidget);
      expect(repo.awardCalls, isEmpty);

      final broken = FakeMvp(uid: 'owner', finishedAt: finished)
        ..watchError = StateError('Você não tem acesso a estes dados.');
      addTearDown(broken.close);
      await mount(t, broken, now: finished);
      expect(find.text('Você não tem acesso a estes dados.'), findsOneWidget);
      broken.watchError = null;
      await tap(t, 'mvp-retry');
      expect(find.byKey(const Key('mvp-deadline')), findsOneWidget);
    });

    testWidgets('caber em 540 × 960 com texto ampliado', (t) async {
      t.view.physicalSize = const Size(540, 960);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final open = FakeMvp(uid: 'owner', finishedAt: finished);
      addTearDown(open.close);
      await mount(
        t,
        open,
        now: finished.add(const Duration(minutes: 5)),
        textScale: 1.3,
      );
      await tap(t, 'mvp-candidate-b2');
      expect(t.takeException(), isNull);
      final closed = FakeMvp(uid: 'owner', finishedAt: finished)
        ..castBy('a2', 'b1')
        ..castBy('b1', 'a2');
      addTearDown(closed.close);
      await mount(
        t,
        closed,
        now: finished.add(const Duration(hours: 4)),
        textScale: 1.3,
      );
      expect(find.byKey(const Key('mvp-winner-a2')), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
