import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/core/theme/app_theme.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/cards/data/card_exporter.dart';
import 'package:where_is_fut/features/cards/domain/player_attributes.dart';
import 'package:where_is_fut/features/cards/domain/player_career.dart';
import 'package:where_is_fut/features/groups/domain/achievements.dart';
import 'package:where_is_fut/features/groups/domain/group_ranking.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/domain/season_retrospective.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';
import 'package:where_is_fut/features/groups/presentation/group_ranking_screen.dart';
import 'package:where_is_fut/features/groups/presentation/retrospective_poster.dart';
import 'package:where_is_fut/core/widgets/player_card_widget.dart';
import 'package:where_is_fut/features/matches/domain/mvp_vote.dart';
import 'package:where_is_fut/features/matches/presentation/mvp_providers.dart';

import '../support/fake_mvp_repository.dart';
import '../support/fake_repositories.dart';

const card60 = PlayerAttributes(
  rit: 60,
  fin: 60,
  pas: 60,
  dri: 60,
  def: 60,
  fis: 60,
);
const card64 = PlayerAttributes(
  rit: 64,
  fin: 64,
  pas: 64,
  dri: 64,
  def: 64,
  fis: 64,
);

GroupMatchPlayerRecord p(
  String uid,
  String team, {
  String position = 'ala',
  int goals = 0,
  int assists = 0,
  int saves = 0,
  PlayerAttributes? card,
}) => GroupMatchPlayerRecord(
  uid: uid,
  position: position,
  team: team,
  goals: goals,
  assists: assists,
  saves: saves,
  attributes: card,
);

GroupMatchRecord match(
  int day,
  List<GroupMatchPlayerRecord> players, {
  int scoreA = 0,
  int scoreB = 0,
}) => GroupMatchRecord(
  matchId: 'm$day',
  scoreA: scoreA,
  scoreB: scoreB,
  players: players,
  finishedAt: DateTime.utc(2026, 11, day, 22),
);

/// Temporada de 1 a 20 de novembro; a partida do dia 25 já é da seguinte.
final matches = [
  match(
    2,
    [
      p('ana', 'A', goals: 3, card: card60),
      p('bia', 'A', position: 'goleiro'),
      p('caio', 'B', goals: 1),
    ],
    scoreA: 3,
    scoreB: 1,
  ),
  match(9, [
    p('ana', 'A', goals: 1, assists: 2),
    p('caio', 'A'),
    p('bia', 'B', position: 'goleiro', saves: 4),
  ], scoreA: 2),
  match(16, [
    p('ana', 'B', assists: 1),
    p('bia', 'B', position: 'goleiro'),
    p('caio', 'A', goals: 5),
  ], scoreB: 1),
  match(25, [p('ana', 'A', card: card64), p('caio', 'B')]),
];

const season = SeasonWindow(number: 1, name: 'Primavera', end: null);
final closed = SeasonWindow(
  number: 1,
  name: 'Primavera',
  end: DateTime.utc(2026, 11, 20),
);

void main() {
  test('resumir a temporada encerrada de uma pessoa', () {
    final r = SeasonRetrospective.calculate(
      uid: 'ana',
      window: closed,
      allMatches: matches,
      names: const {'ana': 'Ana', 'bia': 'Bia', 'caio': 'Caio'},
      tallies: {
        'm2': MvpTally.empty.withVote('bia', 'ana'),
        'm9': MvpTally.empty.withVote('caio', 'caio'),
      },
      now: DateTime.utc(2026, 11, 29),
    );
    expect(r.seasonMatches, 3);
    expect(r.games, 3);
    expect(r.wins, 3);
    expect(r.winRate, 100);
    expect(r.goals, 4);
    expect(r.assists, 3);
    expect(r.mvps, 1);
    // Ana e Bia venceram juntas duas vezes (dias 2 e 16); com Caio, uma.
    expect(r.partner?.name, 'Bia');
    expect(r.partner?.wins, 2);
    expect(r.partner?.games, 2);
    // Caio fez 6 gols na temporada: Ana é a segunda artilheira.
    expect(r.scorerRank, 2);
    expect(r.bestMatch?.matchId, 'm9');
    // A carta do primeiro sorteio depois da temporada marca o fim dela.
    expect(r.overallStart, card60.overall('ala'));
    expect(r.overallEnd, card64.overall('ala'));
    expect(r.overallGain, greaterThan(0));
    // Gol e 2 assistências no dia 9: faz tudo.
    expect(r.achievements, [
      AchievementKind.firstGoal,
      AchievementKind.firstWin,
      AchievementKind.allRounder,
      AchievementKind.hatTrick,
    ]);
  });

  test('não contar craque com a votação ainda aberta', () {
    final r = SeasonRetrospective.calculate(
      uid: 'ana',
      window: closed,
      allMatches: matches,
      names: const {},
      tallies: {'m16': MvpTally.empty.withVote('bia', 'ana')},
      now: DateTime.utc(2026, 11, 16, 23),
    );
    expect(r.mvps, 0);
    expect(r.partner, isNull, reason: 'sem nome, o parceiro não aparece');
  });

  test(
    'temporada em andamento usa a carta atual e o goleiro conta defesas',
    () {
      final r = SeasonRetrospective.calculate(
        uid: 'bia',
        window: season,
        allMatches: matches,
        names: const {'ana': 'Ana'},
        currentAttributes: card64,
        now: DateTime.utc(2026, 11, 29),
      );
      expect(r.games, 3);
      expect(r.position, 'goleiro');
      expect(r.saves, 4);
      // O time de Bia sofreu 1 gol no dia 2, 2 no dia 9 e nenhum no dia 16.
      expect(r.cleanSheets, 1);
      expect(r.overallStart, isNull, reason: 'sorteio sem carta registrada');
      expect(r.overallEnd, card64.overall('goleiro'));
      expect(r.achievements, contains(AchievementKind.cleanSheet));
    },
  );

  test('artilharia dividida quando outra pessoa tem os mesmos gols', () {
    final r = SeasonRetrospective.calculate(
      uid: 'ana',
      window: season,
      allMatches: [
        match(1, [p('ana', 'A', goals: 2), p('caio', 'B', goals: 2)]),
        match(2, [p('ana', 'A', goals: 1), p('bia', 'B')]),
      ],
      names: const {},
      now: DateTime.utc(2026, 11, 29),
    );
    expect(r.scorerRank, 1);
    expect(r.scorerShared, isFalse);
    final tied = SeasonRetrospective.calculate(
      uid: 'ana',
      window: season,
      allMatches: [
        match(1, [p('ana', 'A', goals: 2), p('caio', 'B', goals: 2)]),
      ],
      names: const {},
      now: DateTime.utc(2026, 11, 29),
    );
    expect(tied.scorerRank, 1);
    expect(tied.scorerShared, isTrue);
  });

  test('sem partidas na temporada a retrospectiva fica vazia', () {
    final r = SeasonRetrospective.calculate(
      uid: 'dani',
      window: closed,
      allMatches: matches,
      names: const {},
      now: DateTime.utc(2026, 11, 29),
    );
    expect(r.played, isFalse);
    expect(r.seasonMatches, 3);
    expect(r.overallEnd, isNull);
  });

  testWidgets('arte cabe no pior caso de nomes, carta e conquistas', (t) async {
    final r = SeasonRetrospective(
      window: const SeasonWindow(
        number: 12,
        name: 'Temporada de Verão dos Campeões Invictos',
      ),
      seasonMatches: 120,
      games: 118,
      wins: 99,
      goals: 345,
      assists: 210,
      saves: 9,
      cleanSheets: 0,
      mvps: 45,
      position: 'ala',
      scorerRank: 1,
      partner: const RetrospectivePartner(
        uid: 'x',
        name: 'Maximiliano Bartolomeu de Albuquerque',
        games: 99,
        wins: 88,
      ),
      overallStart: 60,
      overallEnd: 99,
      achievements: AchievementKind.values,
    );
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Center(
          child: RetrospectivePoster(
            retrospective: r,
            playerName: 'Maximiliano Bartolomeu de Albuquerque',
            groupName: 'Pelada dos Amigos do Condomínio Jardim',
            period: '01/01/2026 a 31/12/2026',
            card: const PlayerCardWidget(
              uid: 'x',
              name: 'Maximiliano',
              position: 'ala',
              attributes: card64,
              width: 96,
            ),
          ),
        ),
      ),
    );
    expect(t.takeException(), isNull);
    expect(
      find.text('Conquistas: Primeiro gol, Primeira vitória e mais 12'),
      findsOneWidget,
    );
  });

  testWidgets('percorrer a retrospectiva e compartilhar a arte', (t) async {
    final groups = FakeGroups(FakeAuth())
      ..membersByGroup['g'] = const [
        GroupMember(
          uid: 'ana',
          name: 'Ana',
          position: 'ala',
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
          position: 'pivo',
          role: GroupRole.jogador,
        ),
      ]
      ..matchesByGroup['g'] = matches.take(3).toList();
    final mvp = FakeMvp(uid: 'ana', finishedAt: null)
      ..talliesByMatch['m2'] = MvpTally.empty.withVote('bia', 'ana');
    addTearDown(mvp.close);
    final exporter = _Exporter(canDownload: true);
    t.view.physicalSize = const Size(540, 960);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          groupRepositoryProvider.overrideWithValue(groups),
          mvpRepositoryProvider('ana').overrideWithValue(mvp),
          careerProvider('ana').overrideWith(
            (ref) => Stream.value(const PlayerCareer(attributes: card64)),
          ),
          profileProvider('ana').overrideWith(
            (ref) async => const UserProfile(
              uid: 'ana',
              name: 'Ana Souza',
              nickname: 'Ana',
              position: 'ala',
            ),
          ),
          avatarProvider('ana').overrideWith((ref) => Stream.value(null)),
          cardExporterProvider.overrideWithValue(exporter),
        ],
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
    await t.ensureVisible(find.byKey(const Key('ranking-retrospective')));
    await t.tap(find.byKey(const Key('ranking-retrospective')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('retro-slide-intro')), findsOneWidget);
    expect(find.text('Temporada 1'), findsWidgets);
    expect(mvp.tallyRequests.single, ['m2', 'm9', 'm16']);

    await t.tap(find.byKey(const Key('retro-next')));
    await t.pumpAndSettle();
    expect(find.text('partidas jogadas'), findsOneWidget);
    await t.tap(find.byKey(const Key('retro-next')));
    await t.pumpAndSettle();
    expect(
      find.text('2º lugar entre os artilheiros do grupo.'),
      findsOneWidget,
    );
    await t.tap(find.byKey(const Key('retro-next')));
    await t.pumpAndSettle();
    expect(find.text('vez craque da partida'), findsOneWidget);
    expect(
      find.text('Sua dupla: Bia, com 2 vitórias juntos em 2 partidas.'),
      findsOneWidget,
    );
    await t.tap(find.byKey(const Key('retro-next')));
    await t.pumpAndSettle();
    // A arte escondida para a captura também lista as conquistas.
    expect(find.text('Hat-trick'), findsWidgets);
    expect(find.text('Conquistas da temporada:'), findsOneWidget);
    // A carta atual aparece na página e na arte escondida para a captura.
    expect(find.text('Sua carta hoje'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('^Carta de Ana. .*Overall 64')),
      findsWidgets,
    );
    await t.tap(find.byKey(const Key('retro-next')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('retro-next')), findsNothing);

    await t.tap(find.byKey(const Key('retro-share')));
    for (var i = 0; i < 5; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(exporter.calls, ['share']);
    expect(exporter.images.single.fileName, 'retrospectiva-whereisfut.png');

    // No navegador, baixar o PNG fica ao lado de compartilhar.
    await t.tap(find.byKey(const Key('retro-download')));
    for (var i = 0; i < 5; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(exporter.calls, ['share', 'download']);
    expect(exporter.images.last.fileName, 'retrospectiva-whereisfut.png');
    expect(
      find.text('Imagem baixada. Confira a pasta de downloads.'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });
}

class _Exporter implements CardExporter {
  _Exporter({this.canDownload = false});
  final images = <ShareImage>[];
  final calls = <String>[];
  @override
  bool get canShare => true;
  @override
  final bool canDownload;
  @override
  Future<CardExportResult> share(
    Uint8List png,
    ui.Rect origin, {
    ShareImage image = ShareImage.card,
  }) async {
    calls.add('share');
    images.add(image);
    return CardExportResult.shared;
  }

  @override
  Future<CardExportResult> download(
    Uint8List png, {
    ShareImage image = ShareImage.card,
  }) async {
    calls.add('download');
    images.add(image);
    return CardExportResult.downloaded;
  }
}
