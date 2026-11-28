import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';
import 'package:where_is_fut/features/reminders/domain/match_reminder.dart';
import 'package:where_is_fut/features/reminders/domain/reminder_service.dart';
import 'package:where_is_fut/features/reminders/presentation/reminder_providers.dart';

import '../support/fake_repositories.dart';

const _group = ReminderGroup(
  id: 'g1',
  name: 'Nossa turma',
  timeZone: 'America/Bahia',
);
const _all = ReminderSettings(attendance: true, mvp: true, invited: true);

// 28/11/2026, 12:00 em Salvador (UTC-3).
final _now = DateTime.utc(2026, 11, 28, 15);

ReminderMatch _open({
  String id = 'm1',
  required DateTime startsAt,
  bool enrolled = false,
}) => ReminderMatch(
  groupId: 'g1',
  matchId: id,
  startsAt: startsAt,
  open: true,
  enrolled: enrolled,
);

ReminderMatch _finished({
  String id = 'm2',
  required DateTime finishedAt,
  bool participant = true,
  bool voted = false,
}) => ReminderMatch(
  groupId: 'g1',
  matchId: id,
  startsAt: finishedAt.subtract(const Duration(hours: 1)),
  open: false,
  enrolled: true,
  finishedAt: finishedAt,
  participant: participant,
  voted: voted,
);

List<MatchReminder> _plan(
  List<ReminderMatch> matches, {
  ReminderSettings settings = _all,
}) => planReminders(
  now: _now,
  settings: settings,
  groups: const {'g1': _group},
  matches: matches,
);

final class _FakeScheduler implements ReminderScheduler {
  bool grant = true;
  int permissionRequests = 0, cancels = 0;
  List<MatchReminder>? scheduled;
  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return grant;
  }

  @override
  Future<void> replaceAll(List<MatchReminder> reminders) async =>
      scheduled = reminders;
  @override
  Future<void> cancelAll() async {
    cancels++;
    scheduled = null;
  }
}

final class _MemoryStore implements ReminderSettingsStore {
  ReminderSettings value = const ReminderSettings();
  @override
  Future<ReminderSettings> read() async => value;
  @override
  Future<void> write(ReminderSettings settings) async => value = settings;
}

final class _FakeSource implements ReminderSource {
  final byUid = <String, List<ReminderMatch>>{};
  Object? error;
  final loads = <String>[];
  @override
  Future<List<ReminderMatch>> load(
    String uid,
    List<ReminderGroup> groups,
    DateTime now,
  ) async {
    loads.add(uid);
    if (error case final e?) throw e;
    return byUid[uid] ?? const [];
  }
}

({
  ReminderService service,
  _FakeScheduler scheduler,
  _MemoryStore store,
  _FakeSource source,
})
_service({ReminderSettings settings = _all}) {
  final scheduler = _FakeScheduler(),
      store = _MemoryStore(),
      source = _FakeSource();
  store.value = settings;
  return (
    service: ReminderService(
      scheduler: scheduler,
      store: store,
      source: source,
      clock: () => _now,
    ),
    scheduler: scheduler,
    store: store,
    source: source,
  );
}

void main() {
  group('quais lembretes agendar', () {
    test('presença um dia antes, só para quem não está na lista', () {
      final startsAt = DateTime.utc(2026, 11, 29, 22); // domingo, 19:00
      final plan = _plan([
        _open(startsAt: startsAt),
        _open(id: 'm3', startsAt: startsAt, enrolled: true),
      ]);
      expect(plan, hasLength(1));
      expect(plan.single.kind, ReminderKind.attendance);
      expect(plan.single.at, DateTime.utc(2026, 11, 28, 22));
      expect(plan.single.title, 'Pelada amanhã às 19:00');
      expect(plan.single.body, 'Nossa turma: confirme sua presença na lista.');
    });

    test('não disparar com atraso quando o horário do aviso já passou', () {
      // Começa daqui a 20 h: o aviso de 24 h antes ficou no passado.
      expect(
        _plan([_open(startsAt: _now.add(const Duration(hours: 20)))]),
        isEmpty,
      );
    });

    test('craque meia hora antes do fim, para quem jogou e não votou', () {
      final finishedAt = DateTime.utc(2026, 11, 28, 14, 30);
      final plan = _plan([
        _finished(finishedAt: finishedAt),
        _finished(id: 'votou', finishedAt: finishedAt, voted: true),
        _finished(id: 'fora', finishedAt: finishedAt, participant: false),
      ]);
      expect(plan, hasLength(1));
      expect(plan.single.kind, ReminderKind.mvp);
      expect(plan.single.at, DateTime.utc(2026, 11, 28, 16));
      // Fecha às 16:30 UTC, 13:30 em Salvador.
      expect(plan.single.title, 'Votação do craque fecha às 13:30');
      expect(plan.single.body, 'Nossa turma: vote no craque da partida.');
      // Encerrada há 1 h 40: o aviso de 30 min antes já passou.
      expect(
        _plan([
          _finished(finishedAt: _now.subtract(const Duration(minutes: 100))),
        ]),
        isEmpty,
      );
    });

    test('respeitar cada preferência e ignorar grupo desconhecido', () {
      final matches = [
        _open(startsAt: DateTime.utc(2026, 11, 30, 22)),
        _finished(finishedAt: DateTime.utc(2026, 11, 28, 14, 30)),
      ];
      expect(
        _plan(
          matches,
          settings: const ReminderSettings(attendance: true),
        ).map((r) => r.kind),
        [ReminderKind.attendance],
      );
      expect(
        _plan(
          matches,
          settings: const ReminderSettings(mvp: true),
        ).map((r) => r.kind),
        [ReminderKind.mvp],
      );
      expect(
        planReminders(
          now: _now,
          settings: _all,
          groups: const {},
          matches: matches,
        ),
        isEmpty,
      );
    });

    test('ID estável por tipo e partida', () {
      final a = reminderId(ReminderKind.attendance, 'g1', 'm1');
      expect(reminderId(ReminderKind.attendance, 'g1', 'm1'), a);
      expect(reminderId(ReminderKind.mvp, 'g1', 'm1'), isNot(a));
      expect(reminderId(ReminderKind.attendance, 'g1', 'm2'), isNot(a));
      expect(a, inInclusiveRange(0, 0x7fffffff));
    });

    test('preferências começam desligadas e sobrevivem ao arquivo', () {
      expect(const ReminderSettings().any, isFalse);
      final back = ReminderSettings.fromJson(_all.toJson());
      expect(back.attendance && back.mvp && back.invited, isTrue);
      expect(ReminderSettings.fromJson(const {}).any, isFalse);
    });
  });

  group('serviço de lembretes', () {
    test('agendar os planejados e cancelar tudo quando desligados', () async {
      final s = _service();
      s.source.byUid['ana'] = [_open(startsAt: DateTime.utc(2026, 11, 30, 22))];
      await s.service.sync('ana', const [_group]);
      expect(s.scheduler.scheduled, hasLength(1));

      final off = _service(settings: const ReminderSettings(invited: true));
      await off.service.sync('ana', const [_group]);
      expect(off.scheduler.cancels, 1);
      expect(off.source.loads, isEmpty);
    });

    test('sem conexão, manter os lembretes já agendados', () async {
      final s = _service();
      s.source.byUid['ana'] = [_open(startsAt: DateTime.utc(2026, 11, 30, 22))];
      await s.service.sync('ana', const [_group]);
      s.source.error = StateError('Sem conexão.');
      await s.service.resync();
      expect(s.scheduler.scheduled, hasLength(1));
      expect(s.scheduler.cancels, 0);
    });

    test('trocar de conta não deixa nem perde lembretes', () async {
      final s = _service();
      s.source.byUid['ana'] = [_open(startsAt: DateTime.utc(2026, 11, 30, 22))];
      s.source.byUid['bia'] = [
        _open(id: 'outra', startsAt: DateTime.utc(2026, 12, 1, 22)),
        _open(id: 'mais', startsAt: DateTime.utc(2026, 12, 2, 22)),
      ];
      await s.service.sync('ana', const [_group]);
      // A saída e a nova conta chegam juntas: a limpeza não apaga a nova.
      final clear = s.service.clear();
      final next = s.service.sync('bia', const [_group]);
      await Future.wait([clear, next]);
      expect(s.scheduler.cancels, 1);
      expect(s.scheduler.scheduled, hasLength(2));
      // Depois da saída, refazer não traz nada da conta anterior.
      await s.service.clear();
      await s.service.resync();
      expect(s.scheduler.scheduled, isNull);
    });

    test('permissão negada mantém tudo desligado', () async {
      final s = _service(settings: const ReminderSettings());
      s.scheduler.grant = false;
      await s.service.sync('ana', const [_group]);
      expect(await s.service.update(_all), isFalse);
      expect(s.store.value.any, isFalse);
      expect(s.store.value.invited, isTrue);

      s.scheduler.grant = true;
      expect(
        await s.service.update(const ReminderSettings(attendance: true)),
        isTrue,
      );
      expect(s.store.value.attendance, isTrue);
      expect(s.store.value.mvp, isFalse);
      // Desligar não pede permissão.
      final before = s.scheduler.permissionRequests;
      await s.service.update(const ReminderSettings(invited: true));
      expect(s.scheduler.permissionRequests, before);
    });
  });

  group('telas dos lembretes', () {
    Future<_FakeScheduler> mount(
      WidgetTester tester, {
      ReminderSettings settings = const ReminderSettings(),
      bool grant = true,
      bool withGroup = true,
    }) async {
      final auth = FakeAuth();
      addTearDown(auth.close);
      await auth.signIn(
        email: 'pessoa@whereisfut.test',
        password: 'Ficticia#2026',
      );
      final profiles = FakeProfiles();
      profiles.records[auth.user!.uid] = UserProfile(
        uid: auth.user!.uid,
        name: 'Pessoa Demo',
        nickname: '',
        position: 'ala',
      );
      final groups = FakeGroups(auth);
      if (withGroup) {
        groups.records['g1'] = const PeladaGroup(
          id: 'g1',
          name: 'Nossa turma',
          location: 'Quadra A',
        );
        groups.owners['g1'] = auth.user!.uid;
      }
      final s = _service(settings: settings);
      s.scheduler.grant = grant;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(auth),
            profileRepositoryProvider.overrideWithValue(profiles),
            groupRepositoryProvider.overrideWithValue(groups),
            remindersSupportedProvider.overrideWithValue(true),
            reminderServiceProvider.overrideWithValue(s.service),
          ],
          child: const WhereIsFutApp(),
        ),
      );
      await tester.pumpAndSettle();
      return s.scheduler;
    }

    Future<void> tap(WidgetTester tester, String key) async {
      await tester.pumpAndSettle();
      final finder = find.byKey(Key(key));
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('convidar na tela inicial e ativar os dois lembretes', (
      tester,
    ) async {
      final scheduler = await mount(tester);
      expect(find.byKey(const Key('reminders-invite')), findsOneWidget);
      await tap(tester, 'reminders-invite-enable');
      expect(scheduler.permissionRequests, 1);
      expect(find.byKey(const Key('reminders-invite')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('"Agora não" dispensa sem pedir permissão', (tester) async {
      final scheduler = await mount(tester);
      await tap(tester, 'reminders-invite-dismiss');
      expect(scheduler.permissionRequests, 0);
      expect(find.byKey(const Key('reminders-invite')), findsNothing);
    });

    testWidgets('avisar quando a permissão for negada', (tester) async {
      await mount(tester, grant: false);
      await tap(tester, 'reminders-invite-enable');
      expect(
        find.textContaining('Sem permissão para notificações'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('reminders-invite')), findsNothing);
    });

    testWidgets('sem grupos, não convidar', (tester) async {
      await mount(tester, withGroup: false);
      expect(find.byKey(const Key('reminders-invite')), findsNothing);
    });

    testWidgets('ligar e desligar cada lembrete em "Meu perfil"', (
      tester,
    ) async {
      final scheduler = await mount(
        tester,
        settings: const ReminderSettings(invited: true),
      );
      expect(find.byKey(const Key('reminders-invite')), findsNothing);
      await tap(tester, 'profile-open');
      expect(find.byKey(const Key('reminders-settings')), findsOneWidget);
      bool value(String key) =>
          tester.widget<SwitchListTile>(find.byKey(Key(key))).value;
      expect(value('reminders-attendance'), isFalse);
      await tap(tester, 'reminders-attendance');
      expect(value('reminders-attendance'), isTrue);
      expect(value('reminders-mvp'), isFalse);
      expect(scheduler.permissionRequests, 1);
      await tap(tester, 'reminders-attendance');
      expect(value('reminders-attendance'), isFalse);
      expect(tester.takeException(), isNull);
    });
  });
}
