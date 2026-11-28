import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/verify_email.dart';

import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/core/config/emulator_config.dart';
import 'package:where_is_fut/core/firebase/firebase_services.dart';
import 'package:where_is_fut/core/firebase/firebase_providers.dart';
import 'package:where_is_fut/core/utils/operation_id.dart';
import 'package:where_is_fut/features/auth/data/firebase_profile_repository.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/groups/data/firebase_group_repository.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/matches/data/firebase_match_repository.dart';
import 'package:where_is_fut/features/matches/domain/match_repository.dart';
import 'package:where_is_fut/features/matches/presentation/live_providers.dart';

Future<void> settle(WidgetTester t) => t.pumpAndSettle(
  const Duration(milliseconds: 150),
  EnginePhase.sendSemanticsUpdate,
  const Duration(seconds: 60),
);
Future<void> waitUntil(WidgetTester t, bool Function() predicate) async {
  final timer = Stopwatch()..start();
  while (!predicate() && timer.elapsed < const Duration(seconds: 90)) {
    await t.pump(const Duration(milliseconds: 100));
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  expect(
    predicate(),
    isTrue,
    reason:
        'Condição não atendida. Textos: ${t.widgetList<Text>(find.byType(Text)).map((t) => t.data).take(18).join(' | ')}',
  );
}

Future<void> tap(WidgetTester t, String key) async {
  // Conclui animações pendentes (como o fechamento de uma caixa de
  // confirmação) antes de procurar o botão.
  await settle(t);
  // O aviso do lance registrado fica 3 s na parte de baixo da súmula; um
  // toque ali cairia no aviso, e não no botão por baixo dele.
  await waitUntil(t, () => find.byType(SnackBar).evaluate().isEmpty);
  final f = find.byKey(Key(key));
  if (f.evaluate().isEmpty && find.byType(Scrollable).evaluate().isNotEmpty) {
    // A lista só constrói as linhas próximas da tela, e scrollUntilVisible só
    // desce. Depois de um lance, a linha procurada pode estar acima (depende
    // do sorteio dos times): a busca recomeça do topo.
    t.state<ScrollableState>(find.byType(Scrollable).last).position.jumpTo(0);
    await t.pump();
    await t.scrollUntilVisible(
      f,
      250,
      scrollable: find.byType(Scrollable).last,
      maxScrolls: 40,
    );
  } else {
    await t.ensureVisible(f);
  }
  await waitUntil(t, () {
    if (f.evaluate().isEmpty) return false;
    final widget = t.widget(f);
    if (widget is ButtonStyleButton) return widget.onPressed != null;
    if (widget is IconButton) return widget.onPressed != null;
    return true;
  });
  await Scrollable.ensureVisible(t.element(f), alignment: 0.4);
  await settle(t);
  // Um toque que cai em outro elemento só gera aviso no log; aqui ele falha,
  // para o passo seguinte não seguir como se o botão tivesse sido tocado.
  final target = t.renderObject(f);
  expect(
    t
        .hitTestOnBinding(t.getCenter(f))
        .path
        .any((entry) => entry.target == target),
    isTrue,
    reason: 'Outro elemento cobre o botão $key.',
  );
  await t.tap(f);
  await settle(t);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'sortear iniciar registrar offline recuperar e finalizar súmula no Android',
    (t) async {
      final config = EmulatorConfig.fromEnvironment(),
          services = await FirebaseServices.initialize(
            EmulatorConfig.fromEnvironment(),
          );
      final nonce = DateTime.now().microsecondsSinceEpoch.toString();
      FirebaseApp? otherApp;
      FirebaseFirestore? otherStore;
      await services.auth.signOut();
      try {
        await services.auth.signInWithEmailAndPassword(
          email: 'organizador@whereisfut.test',
          password: 'SomenteDemo#2026',
        );
        final owner = services.auth.currentUser!.uid,
            profiles = FirebaseProfileRepository(services.firestore),
            groups = FirebaseGroupRepository(services.firestore, services.auth),
            matches = FirebaseMatchRepository(
              services.firestore,
              services.auth,
            );
        final profile = (await profiles.getProfile(owner))!;
        await profiles.saveProfile(profile);
        final group = await groups.createGroup(
          GroupDraft(
            name: 'Fut ao vivo $nonce',
            location: 'Quadra de teste',
            weekday: 6,
            startTime: '19:00',
          ),
          operationId: createOperationId(),
        );
        final match = await matches.createMatch(
          group.id,
          MatchDraft(
            startsAt: DateTime.now().add(const Duration(days: 1)),
            maxPlayers: 6,
            maxGoalkeepers: 2,
          ),
          operationId: createOperationId(),
        );
        await matches.confirm(
          group.id,
          match,
          operationId: createOperationId(),
        );
        otherApp = await Firebase.initializeApp(
          name: 'sumula-$nonce',
          options: services.app.options,
        );
        final otherAuth = FirebaseAuth.instanceFor(app: otherApp);
        await otherAuth.useAuthEmulator(
          config.host,
          EmulatorConfig.authPort,
          automaticHostMapping: false,
        );
        otherStore = FirebaseFirestore.instanceFor(app: otherApp);
        otherStore.settings = const Settings(persistenceEnabled: false);
        otherStore.useFirestoreEmulator(
          config.host,
          EmulatorConfig.firestorePort,
          automaticHostMapping: false,
        );
        final otherGroups = FirebaseGroupRepository(otherStore, otherAuth),
            otherProfiles = FirebaseProfileRepository(otherStore),
            otherMatches = FirebaseMatchRepository(otherStore, otherAuth);
        String? guestEmail;
        for (var i = 1; i <= 5; i++) {
          final email = 'sumula.$nonce.$i@whereisfut.test',
              user = (await otherAuth.createUserWithEmailAndPassword(
                email: email,
                password: 'SomenteAndroid#2026',
              )).user!;
          await verifyEmailInEmulator(otherAuth);
          guestEmail ??= email;
          await otherProfiles.saveProfile(
            UserProfile(
              uid: user.uid,
              name: 'Atleta $i',
              nickname: '',
              position: i >= 4
                  ? 'goleiro'
                  : i == 1
                  ? 'fixo'
                  : i == 2
                  ? 'pivo'
                  : 'ala',
            ),
          );
          final invite = await groups.createJoinCode(
            group.id,
            JoinCodeKind.individual,
          );
          await otherGroups.joinByInvite(invite.code);
          await otherMatches.confirm(
            group.id,
            match,
            operationId: createOperationId(),
          );
          await otherAuth.signOut();
        }
        await t.pumpWidget(
          ProviderScope(
            overrides: [firebaseServicesProvider.overrideWithValue(services)],
            child: const WhereIsFutApp(),
          ),
        );
        await settle(t);
        await waitUntil(
          t,
          () => find.byKey(const Key('groups-create')).evaluate().isNotEmpty,
        );
        final container = ProviderScope.containerOf(
              t.element(find.byType(WhereIsFutApp)),
            ),
            key = (owner, group.id, match);
        final live = container.read(liveRepositoryProvider(owner));
        await tap(t, 'group-${group.id}');
        await tap(t, 'group-matches');
        await tap(t, 'match-$match');
        await tap(t, 'match-teams');
        await waitUntil(
          t,
          () => find.byKey(const Key('teams-draw')).evaluate().isNotEmpty,
        );
        await tap(t, 'teams-draw');
        await waitUntil(
          t,
          () => find.byKey(const Key('teams-start')).evaluate().isNotEmpty,
        );
        final draw = (await live.draw(group.id, match))!;
        expect(draw.team('A').length, 3);
        expect(draw.team('B').length, 3);
        expect(draw.team('A').where((p) => p.keeper).length, 1);
        expect(draw.difference, 0);
        await tap(t, 'teams-start');
        await tap(t, 'live-start-confirm');
        await waitUntil(
          t,
          () => find.byKey(const Key('live-clock')).evaluate().isNotEmpty,
        );
        await expectLater(
          matches.cancel(group.id, match, operationId: createOperationId()),
          throwsA(anyOf(isA<StateError>(), isA<FirebaseException>())),
        );
        final lockedRoster =
            (await services.firestore
                    .doc('groups/${group.id}/matches/$match')
                    .get(const GetOptions(source: Source.server)))
                .data()!;
        expect(lockedRoster['status'], 'em_andamento');
        expect((lockedRoster['inscricoes'] as Map).length, 6);
        expect((lockedRoster['inscricoes'] as Map).containsKey(owner), isTrue);
        final controller = container.read(liveControllerProvider(key)),
            me = draw.players.singleWhere((p) => p.uid == owner),
            scorer = draw.players.firstWhere(
              (p) => p.team == me.team && p.uid != owner,
            );
        await tap(t, 'live-goal-${scorer.uid}');
        await waitUntil(
          t,
          () =>
              controller.score(me.team) == 1 &&
              controller.pendingCount == 0 &&
              !controller.syncing,
        );
        await tap(t, 'live-assist-$owner');
        // Só a opção da caixa de assistência: o aviso do gol registrado
        // ("Gol de … · Time A") também pode estar na tela.
        final goalOption = find.descendant(
          of: find.byType(SimpleDialog),
          matching: find.textContaining('Gol de ${scorer.name}'),
        );
        await waitUntil(t, () => goalOption.evaluate().isNotEmpty);
        await t.tap(goalOption);
        await settle(t);
        await waitUntil(
          t,
          () =>
              controller.players.singleWhere((p) => p.uid == owner).assists ==
                  1 &&
              controller.pendingCount == 0 &&
              !controller.syncing,
        );
        await tap(t, 'live-save-${me.uid}');
        // A defesa precisa estar registrada: sem ela, "Desfazer" anularia a
        // assistência, e o teste só perceberia no encerramento.
        await waitUntil(
          t,
          () =>
              controller.players.singleWhere((p) => p.uid == owner).saves ==
                  1 &&
              controller.pendingCount == 0 &&
              !controller.syncing,
        );
        await tap(t, 'live-undo');
        await waitUntil(
          t,
          () => controller.pendingCount == 0 && !controller.syncing,
        );
        final afterUndo = controller.players.singleWhere((p) => p.uid == owner);
        expect(afterUndo.saves, 0);
        expect(afterUndo.assists, 1);
        await tap(t, 'live-pause');
        await waitUntil(
          t,
          () =>
              !controller.clock.running &&
              !controller.hasPending &&
              !controller.syncing,
        );
        await tap(t, 'live-pause');
        await waitUntil(
          t,
          () =>
              controller.clock.running &&
              !controller.hasPending &&
              !controller.syncing,
        );
        await services.firestore.disableNetwork();
        await tap(t, 'live-goal-$owner');
        await waitUntil(
          t,
          () => controller.pendingCount > 0 && !controller.syncing,
        );
        expect(controller.score(me.team), 2);
        await t.tap(find.byType(BackButton));
        await settle(t);
        await tap(t, 'match-teams');
        await waitUntil(
          t,
          () => find.byKey(const Key('live-pending')).evaluate().isNotEmpty,
        );
        final recovered = container.read(liveControllerProvider(key));
        expect(recovered.score(me.team), 2);
        expect(recovered.pendingCount, greaterThan(0));
        await services.firestore.enableNetwork();
        await waitUntil(
          t,
          () => recovered.pendingCount == 0 && !recovered.syncing,
        );
        final server =
            (await services.firestore
                    .doc('groups/${group.id}/matches/$match')
                    .get(const GetOptions(source: Source.server)))
                .data()!;
        expect(
          (server['jogo'] as Map)[me.team == 'A' ? 'placarA' : 'placarB'],
          2,
        );
        await tap(t, 'live-finish');
        await tap(t, 'live-finish-confirm');
        await waitUntil(
          t,
          () =>
              recovered.state?.status == 'finalizada' &&
              recovered.state!.applied.length == 6 &&
              !recovered.finishing,
        );
        expect(recovered.results.length, 6);
        expect(
          recovered.results[owner]!.after.attributes.overall(profile.position),
          60,
        );
        expect(recovered.results[owner]!.after.games, 1);
        expect(recovered.results[owner]!.after.goals, 1);
        expect(recovered.results[owner]!.after.assists, 1);
        expect(recovered.results[owner]!.after.saves, 0);
        expect(recovered.results[owner]!.after.wins, 1);
        expect(recovered.results[scorer.uid]!.after.goals, 1);
        for (final player in draw.players) {
          final result = recovered.results[player.uid]!;
          expect(result.after.games, 1);
          expect(result.after.wins, player.team == me.team ? 1 : 0);
          expect(result.after.toMap()['xp'], result.before.toMap()['xp']);
        }
        await live.applyResult(group.id, match, owner);
        final stats =
            (await services.firestore
                    .doc('playerStats/$owner')
                    .get(const GetOptions(source: Source.server)))
                .data()!;
        expect(stats['versao'], 1);
        expect(stats['partidas'], 1);
        expect(stats['gols'], 1);
        expect(stats['assistencias'], 1);
        expect(stats['vitorias'], 1);
        await services.auth.signOut();
        await settle(t);
        expect(find.text('Súmula e evolução'), findsNothing);
        await services.auth.signInWithEmailAndPassword(
          email: guestEmail!,
          password: 'SomenteAndroid#2026',
        );
        await waitUntil(
          t,
          () => find.byKey(const Key('groups-create')).evaluate().isNotEmpty,
        );
        await tap(t, 'group-${group.id}');
        await tap(t, 'group-matches');
        await tap(t, 'match-$match');
        await tap(t, 'match-teams');
        await waitUntil(
          t,
          () => find.text('Súmula e evolução').evaluate().isNotEmpty,
        );
        expect(find.byKey(const Key('live-finish')), findsNothing);
        expect(find.byKey(const Key('live-pause')), findsNothing);
      } finally {
        await services.firestore.enableNetwork();
        await services.auth.signOut();
        await t.pumpWidget(const SizedBox.shrink());
        await settle(t);
        await otherStore?.terminate();
        await otherApp?.delete();
        await services.firestore.terminate();
      }
    },
    timeout: const Timeout(Duration(minutes: 12)),
  );
}
