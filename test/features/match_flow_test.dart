import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';
import 'package:where_is_fut/features/matches/domain/match_repository.dart';
import 'package:where_is_fut/features/matches/presentation/match_providers.dart';

import '../support/fake_repositories.dart';
import '../support/fake_match_repository.dart';

Future<void> tap(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> mount(
  WidgetTester tester,
  FakeAuth auth,
  FakeMatches matches, {
  bool owner = true,
}) async {
  await auth.signIn(email: 'pessoa@whereisfut.test', password: 'Ficticia#2026');
  final profiles = FakeProfiles();
  profiles.records[auth.user!.uid] = UserProfile(
    uid: auth.user!.uid,
    name: 'Pessoa Demo',
    nickname: '',
    position: 'ala',
  );
  final groups = FakeGroups(auth);
  groups.records['grupo'] = PeladaGroup(
    id: 'grupo',
    name: 'Nossa turma',
    location: 'Quadra A',
    role: owner ? GroupRole.proprietario : GroupRole.jogador,
  );
  groups.owners['grupo'] = auth.user!.uid;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        profileRepositoryProvider.overrideWithValue(profiles),
        groupRepositoryProvider.overrideWithValue(groups),
        matchRepositoryProvider.overrideWithValue(matches),
      ],
      child: const WhereIsFutApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tap(tester, 'group-grupo');
  await tap(tester, 'group-matches');
}

FootballMatch fixture() => FootballMatch(
  id: 'partida',
  groupId: 'grupo',
  startsAt: DateTime.now().add(const Duration(days: 1)),
  maxPlayers: 1,
  maxGoalkeepers: 0,
  status: MatchStatus.aberta,
);
void main() {
  testWidgets('validar cotas e criar partida pelo formulário administrativo', (
    tester,
  ) async {
    final auth = FakeAuth();
    final matches = FakeMatches('conta-principal');
    addTearDown(auth.close);
    addTearDown(matches.close);
    await mount(tester, auth, matches);
    await tap(tester, 'matches-create');
    await tester.enterText(find.byKey(const Key('match-total')), '1');
    await tester.enterText(find.byKey(const Key('match-keepers')), '2');
    await tap(tester, 'match-create-submit');
    expect(matches.creates, 0);
    await tester.enterText(find.byKey(const Key('match-keepers')), '0');
    await tap(tester, 'match-create-submit');
    expect(matches.creates, 1);
    expect(find.byKey(const Key('attendance-confirm')), findsOneWidget);
  });
  testWidgets('aguardar servidor e atualizar espera e promoção por stream', (
    tester,
  ) async {
    final auth = FakeAuth();
    final matches = FakeMatches('conta-principal');
    addTearDown(auth.close);
    addTearDown(matches.close);
    matches.publish(fixture(), []);
    final response = Completer<AttendanceResult>();
    matches.confirmOverride = () => response.future;
    await mount(tester, auth, matches, owner: false);
    expect(find.byKey(const Key('matches-create')), findsNothing);
    await tap(tester, 'match-partida');
    await tap(tester, 'attendance-confirm');
    expect(find.text('Você não está na lista.'), findsOneWidget);
    expect(find.byKey(const Key('attendance-confirm')), findsOneWidget);
    matches.publish(fixture(), [
      const AttendanceEntry(
        uid: 'conta-principal',
        status: AttendanceStatus.espera,
        category: SpotCategory.linha,
        order: 2,
      ),
    ]);
    response.complete(
      const AttendanceResult(status: AttendanceStatus.espera, promotedCount: 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('Você está na fila de espera.'), findsOneWidget);
    matches.publish(fixture(), [
      const AttendanceEntry(
        uid: 'conta-principal',
        status: AttendanceStatus.confirmado,
        category: SpotCategory.linha,
        order: 2,
      ),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Sua presença está confirmada.'), findsOneWidget);
    await tap(tester, 'attendance-cancel');
    expect(find.text('Você não está na lista.'), findsOneWidget);
  });
  testWidgets(
    'manter operação na repetição de falha sem confirmação otimista',
    (tester) async {
      final auth = FakeAuth();
      final matches = FakeMatches('conta-principal');
      addTearDown(auth.close);
      addTearDown(matches.close);
      matches.publish(fixture(), []);
      matches.confirmOverride = () async => throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'deadline-exceeded',
        message: 'Timeout',
      );
      await mount(tester, auth, matches);
      await tap(tester, 'match-partida');
      await tap(tester, 'attendance-confirm');
      expect(find.text('Você não está na lista.'), findsOneWidget);
      matches.confirmOverride = null;
      await tap(tester, 'attendance-confirm');
      expect(matches.confirmationIds.length, 2);
      expect(matches.confirmationIds[0], matches.confirmationIds[1]);
      expect(find.text('Sua presença está confirmada.'), findsOneWidget);
      await tap(tester, 'attendance-cancel');
      expect(
        matches.cancellationIds.single,
        isNot(matches.confirmationIds.last),
      );
    },
  );
}
