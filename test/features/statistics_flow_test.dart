import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/core/theme/app_theme.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/cards/domain/player_career.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';
import 'package:where_is_fut/features/matches/domain/mvp_vote.dart';
import 'package:where_is_fut/features/statistics/domain/match_history.dart';
import 'package:where_is_fut/features/statistics/presentation/statistics_providers.dart';
import 'package:where_is_fut/features/statistics/presentation/statistics_screen.dart';

import '../support/fake_repositories.dart';

MatchHistoryEntry entry(String id) => MatchHistoryEntry(
  id: id,
  uid: 'u',
  groupId: 'g',
  matchId: 'm',
  recordedAt: DateTime.utc(2026, 11, 17, 20),
  before: const PlayerCareer(games: 1, goals: 100, version: 1),
  after: const PlayerCareer(
    games: 2,
    goals: 102,
    assists: 1,
    wins: 1,
    version: 2,
  ),
);

class FakeHistory implements MatchHistoryRepository {
  final calls = <String?>[];
  final pages = <String?, MatchHistoryPage>{
    null: const MatchHistoryPage(entries: []),
  };
  Object? error;
  Completer<MatchHistoryPage>? pending;

  @override
  Future<MatchHistoryPage> loadPage({String? afterResultId}) async {
    calls.add(afterResultId);
    if (pending != null) return pending!.future;
    if (error != null) throw error!;
    return pages[afterResultId]!;
  }
}

Future<void> tap(WidgetTester tester, String key) async {
  final target = find.byKey(Key(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> mount(
  WidgetTester tester,
  FakeHistory history, {
  bool failTotals = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        careerProvider('u').overrideWith(
          (_) => failTotals
              ? Stream.error(StateError('Totais indisponíveis.'))
              : Stream.value(
                  const PlayerCareer(
                    games: 10,
                    wins: 4,
                    goals: 102,
                    assists: 12,
                    saves: 30,
                  ),
                ),
        ),
        matchHistoryRepositoryProvider('u').overrideWithValue(history),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: const StatisticsScreen(uid: 'u'),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('exibir totais e carregar páginas sem repetir partidas', (
    tester,
  ) async {
    final history = FakeHistory()
      ..pages[null] = MatchHistoryPage(entries: [entry('a')], nextResultId: 'a')
      ..pages['a'] = MatchHistoryPage(entries: [entry('a'), entry('b')]);
    await mount(tester, history);
    expect(find.text('40% de vitórias'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('stat-Gols'))).data,
      '102',
    );
    expect(find.text('2 gols'), findsOneWidget);
    await tap(tester, 'history-load-more');
    expect(history.calls, [null, 'a']);
    expect(find.byKey(const ValueKey('history-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('history-b')), findsOneWidget);
    expect(find.byKey(const Key('history-load-more')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mostrar selo de craque na partida premiada', (tester) async {
    final other = MatchHistoryEntry(
      id: 'c',
      uid: 'u',
      groupId: 'g',
      matchId: 'outra',
      recordedAt: DateTime.utc(2026, 11, 18, 20),
      before: const PlayerCareer(games: 2, version: 2),
      after: const PlayerCareer(games: 3, version: 3),
    );
    final history = FakeHistory()
      ..pages[null] = MatchHistoryPage(
        entries: [entry('a'), other],
        mvpAwards: {
          'm': MvpHistoryAward(
            votes: 3,
            earnedXp: MvpAward.earnedXp(durationMs: 1200000),
          ),
        },
      );
    await mount(tester, history);
    expect(find.byKey(const ValueKey('history-mvp-a')), findsOneWidget);
    expect(
      find.text('Craque da partida · 3 votos · +1 XP RIT • +2 XP DRI'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('history-mvp-c')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('preservar registros e repetir a página após falha de conexão', (
    tester,
  ) async {
    final history = FakeHistory()
      ..pages[null] = MatchHistoryPage(entries: [entry('a')], nextResultId: 'a')
      ..pages['a'] = MatchHistoryPage(entries: [entry('b')]);
    await mount(tester, history);
    history.error = StateError('Sem conexão para carregar.');
    await tap(tester, 'history-load-more');
    expect(find.byKey(const ValueKey('history-a')), findsOneWidget);
    expect(find.text('Sem conexão para carregar.'), findsOneWidget);
    history.error = null;
    await tap(tester, 'history-retry');
    expect(history.calls, [null, 'a', 'a']);
    expect(find.byKey(const ValueKey('history-b')), findsOneWidget);
  });

  testWidgets(
    'repetir atualização da primeira página e remover resultados antigos',
    (tester) async {
      final history = FakeHistory()
        ..pages[null] = MatchHistoryPage(
          entries: [entry('a')],
          nextResultId: 'a',
        );
      await mount(tester, history);
      history.error = StateError('Atualização indisponível.');
      await tap(tester, 'statistics-refresh');
      history.error = null;
      history.pages[null] = MatchHistoryPage(entries: [entry('novo')]);
      await tap(tester, 'history-retry');
      expect(history.calls, [null, null, null]);
      expect(find.byKey(const ValueKey('history-a')), findsNothing);
      expect(find.byKey(const ValueKey('history-novo')), findsOneWidget);
    },
  );

  testWidgets('mostrar vazio e erro dos totais sem inventar valores zero', (
    tester,
  ) async {
    await mount(tester, FakeHistory(), failTotals: true);
    expect(find.text('Totais indisponíveis.'), findsOneWidget);
    expect(find.byKey(const ValueKey('stat-Gols')), findsNothing);
    expect(
      find.textContaining('Você ainda não tem partidas registradas.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('statistics-retry-totals')), findsOneWidget);
  });

  testWidgets('repetir primeira carga após erro sem mostrar histórico vazio', (
    tester,
  ) async {
    final history = FakeHistory()..error = StateError('Falha no histórico.');
    await mount(tester, history);
    expect(
      find.textContaining('Você ainda não tem partidas registradas.'),
      findsNothing,
    );
    history.error = null;
    await tap(tester, 'history-retry');
    expect(history.calls, [null, null]);
    expect(
      find.textContaining('Você ainda não tem partidas registradas.'),
      findsOneWidget,
    );
  });

  testWidgets('adaptar histórico a tela estreita e texto ampliado', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await mount(
      tester,
      FakeHistory()..pages[null] = MatchHistoryPage(entries: [entry('a')]),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('descartar consulta pendente ao sair e isolar a próxima conta', (
    tester,
  ) async {
    final auth = FakeAuth();
    addTearDown(auth.close);
    final profiles = FakeProfiles();
    for (final uid in ['conta-principal', 'outra-conta']) {
      profiles.records[uid] = UserProfile(
        uid: uid,
        name: 'Pessoa Demo',
        nickname: '',
        position: 'ala',
      );
    }
    final first = FakeHistory()..pending = Completer<MatchHistoryPage>();
    final second = FakeHistory();
    await auth.signIn(email: 'titular@whereisfut.test', password: 'Teste#2026');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          profileRepositoryProvider.overrideWithValue(profiles),
          groupRepositoryProvider.overrideWithValue(FakeGroups(auth)),
          matchHistoryRepositoryProvider('conta-principal')
              .overrideWithValue(first),
          matchHistoryRepositoryProvider('outra-conta')
              .overrideWithValue(second),
        ],
        child: const WhereIsFutApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('statistics-open')));
    await tester.tap(find.byKey(const Key('statistics-open')));
    await tester.pump(const Duration(seconds: 1));
    expect(first.calls, [null]);
    await auth.signOut();
    await tester.pumpAndSettle();
    first.pending!.complete(MatchHistoryPage(entries: [entry('privado')]));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('auth-start-login')), findsOneWidget);
    await auth.signIn(email: 'outro@whereisfut.test', password: 'Teste#2026');
    await tester.pumpAndSettle();
    await tap(tester, 'statistics-open');
    expect(second.calls, [null]);
    expect(find.byKey(const ValueKey('history-privado')), findsNothing);
    expect(
      find.textContaining('Você ainda não tem partidas registradas.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
