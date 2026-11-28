import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/core/utils/group_time.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';
import 'package:where_is_fut/features/matches/presentation/match_providers.dart';

import '../support/fake_match_repository.dart';
import '../support/fake_repositories.dart';

const _zone = 'America/Bahia';
const _enabled = WeeklyMatchSettings(
  enabled: true,
  maxPlayers: 16,
  maxGoalkeepers: 2,
);

/// Dia da semana (0 = domingo) daqui a [days] dias, no fuso do grupo.
int _weekdayIn(int days) =>
    inGroupTime(DateTime.now().add(Duration(days: days)), _zone).weekday % 7;

PeladaGroup _group({
  GroupRole role = GroupRole.proprietario,
  WeeklyMatchSettings? weekly = _enabled,
  int weekday = 6,
  String startTime = '19:00',
}) => PeladaGroup(
  id: 'grupo',
  name: 'Nossa turma',
  location: 'Quadra A',
  weekday: weekday,
  startTime: startTime,
  role: role,
  weeklyMatch: weekly,
);

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Abre o app na lista de grupos; [open] entra nos detalhes do grupo.
Future<(FakeGroups, FakeMatches)> _mount(
  WidgetTester tester, {
  PeladaGroup? group,
  FakeMatches? matches,
  bool open = true,
}) async {
  final auth = FakeAuth();
  addTearDown(auth.close);
  await auth.signIn(email: 'pessoa@whereisfut.test', password: 'Ficticia#2026');
  final profiles = FakeProfiles();
  profiles.records[auth.user!.uid] = UserProfile(
    uid: auth.user!.uid,
    name: 'Pessoa Demo',
    nickname: '',
    position: 'ala',
  );
  final groups = FakeGroups(auth);
  if (group != null) {
    groups.records[group.id] = group;
    groups.owners[group.id] = auth.user!.uid;
  }
  final fakeMatches = matches ?? FakeMatches(auth.user!.uid);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        profileRepositoryProvider.overrideWithValue(profiles),
        groupRepositoryProvider.overrideWithValue(groups),
        matchRepositoryProvider.overrideWithValue(fakeMatches),
      ],
      child: const WhereIsFutApp(),
    ),
  );
  await tester.pumpAndSettle();
  if (open && group != null) await _tap(tester, 'group-${group.id}');
  return (groups, fakeMatches);
}

void main() {
  group('quando criar a partida semanal', () {
    // 26/11/2026, quinta-feira, 09:00 em Salvador; o sábado às 19:00 fica
    // a 2 dias e 10 horas.
    final thursday = DateTime.utc(2026, 11, 26, 12);
    test('abrir a lista a partir de 3 dias antes do horário', () {
      final next = _group().nextOccurrence(thursday);
      expect(next.matchId, 'semanal_20261128');
      expect(next.isDue(DateTime.utc(2026, 11, 25, 21, 59)), isFalse);
      expect(next.isDue(DateTime.utc(2026, 11, 25, 22)), isTrue);
      expect(_group().dueWeeklyMatch(thursday)?.key, '20261128');
    });
    test('não criar para jogador, desligada, longe ou semana já tratada', () {
      expect(_group(role: GroupRole.jogador).dueWeeklyMatch(thursday), isNull);
      expect(_group(weekly: null).dueWeeklyMatch(thursday), isNull);
      expect(
        _group(weekly: const WeeklyMatchSettings(enabled: false))
            .dueWeeklyMatch(thursday),
        isNull,
      );
      // Domingo fica a 3 dias e meio.
      expect(_group(weekday: 0).dueWeeklyMatch(thursday), isNull);
      expect(
        _group(
          weekly: const WeeklyMatchSettings(
            enabled: true,
            lastCreated: '20261128',
          ),
        ).dueWeeklyMatch(thursday),
        isNull,
      );
      expect(
        _group(role: GroupRole.administrador).dueWeeklyMatch(thursday)?.key,
        '20261128',
      );
    });
  });

  testWidgets('criar a partida da semana ao abrir o grupo, uma única vez', (
    tester,
  ) async {
    final (_, matches) = await _mount(
      tester,
      group: _group(weekday: _weekdayIn(1)),
    );
    expect(matches.weeklyCalls, hasLength(1));
    final occurrence = matches.weeklyCalls.single;
    expect(occurrence.matchId, startsWith('semanal_'));
    expect(
      find.text(
        'Partida de ${groupDateTime(occurrence.startsAt, _zone)} criada. '
        'A lista de presença já está aberta.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('group-weekly-info')), findsOneWidget);

    await _tap(tester, 'group-matches');
    expect(find.byKey(Key('match-${occurrence.matchId}')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('não criar para jogador nem fora do prazo', (tester) async {
    final (_, playerMatches) = await _mount(
      tester,
      group: _group(role: GroupRole.jogador, weekday: _weekdayIn(1)),
    );
    expect(playerMatches.weeklyCalls, isEmpty);
    expect(find.byKey(const Key('group-weekly-info')), findsOneWidget);

    final (_, farMatches) = await _mount(
      tester,
      group: _group(weekday: _weekdayIn(5)),
    );
    expect(farMatches.weeklyCalls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sem conexão, não avisar nem repetir na mesma tela', (
    tester,
  ) async {
    final matches = FakeMatches('conta-principal')
      ..weeklyError = StateError('Sem conexão.');
    await _mount(
      tester,
      group: _group(weekday: _weekdayIn(1)),
      matches: matches,
    );
    expect(matches.weeklyCalls, hasLength(1));
    expect(find.byType(SnackBar), findsNothing);
    expect(find.byKey(const Key('group-details-name')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ligar a partida semanal ao criar o grupo e editar as vagas', (
    tester,
  ) async {
    final (groups, _) = await _mount(tester);
    await _tap(tester, 'groups-create');
    await tester.enterText(find.byKey(const Key('group-name')), 'Pelada nova');
    await tester.enterText(
      find.byKey(const Key('group-location')),
      'Quadra do bairro',
    );
    expect(find.byKey(const Key('group-weekly-total')), findsNothing);
    await _tap(tester, 'group-weekly');
    await tester.enterText(find.byKey(const Key('group-weekly-total')), '0');
    await _tap(tester, 'group-create-submit');
    expect(find.text('Use de 1 a 100 vagas.'), findsOneWidget);
    expect(groups.creates, 0);

    await tester.enterText(find.byKey(const Key('group-weekly-total')), '18');
    await tester.enterText(find.byKey(const Key('group-weekly-keepers')), '3');
    await _tap(tester, 'group-create-submit');
    final created = groups.records.values.single.weeklyMatch!;
    expect(created.enabled, isTrue);
    expect(created.maxPlayers, 18);
    expect(created.maxGoalkeepers, 3);
    expect(created.lastCreated, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desligar preserva as vagas e a última semana criada', (
    tester,
  ) async {
    final (groups, _) = await _mount(
      tester,
      group: _group(
        weekday: _weekdayIn(5),
        weekly: const WeeklyMatchSettings(
          enabled: true,
          maxPlayers: 20,
          maxGoalkeepers: 4,
          lastCreated: '20261128',
        ),
      ),
    );
    await _tap(tester, 'group-edit');
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(const Key('group-weekly-total')),
              matching: find.byType(TextField),
            ),
          )
          .controller!
          .text,
      '20',
    );
    await _tap(tester, 'group-weekly');
    expect(find.byKey(const Key('group-weekly-total')), findsNothing);
    await _tap(tester, 'group-edit-submit');
    final weekly = groups.records['grupo']!.weeklyMatch!;
    expect(weekly.enabled, isFalse);
    expect(weekly.maxPlayers, 20);
    expect(weekly.maxGoalkeepers, 4);
    expect(weekly.lastCreated, '20261128');
    expect(find.byKey(const Key('group-weekly-info')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('"Criar partida" sugerir a próxima data do horário semanal', (
    tester,
  ) async {
    final weekday = _weekdayIn(5);
    await _mount(
      tester,
      group: _group(weekday: weekday, startTime: '20:30'),
    );
    await _tap(tester, 'group-matches');
    await _tap(tester, 'matches-create');
    final next = nextWeeklyStart(DateTime.now(), weekday, '20:30', _zone);
    String field(String key) => tester
        .widget<TextField>(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(TextField),
          ),
        )
        .controller!
        .text;
    expect(field('match-date'), groupDate(next.startsAt, _zone));
    expect(field('match-time'), '20:30');
    expect(field('match-total'), '16');
    expect(field('match-keepers'), '2');
  });
}
