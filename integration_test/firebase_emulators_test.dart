import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/core/config/emulator_config.dart';
import 'package:where_is_fut/core/firebase/firebase_providers.dart';
import 'package:where_is_fut/core/firebase/firebase_services.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';
import 'package:where_is_fut/features/matches/presentation/match_providers.dart';

Future<void> settle(WidgetTester tester) => tester.pumpAndSettle(
  const Duration(milliseconds: 200),
  EnginePhase.sendSemanticsUpdate,
  const Duration(seconds: 60),
);
Future<void> tap(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await settle(tester);
}

Future<void> waitFor(WidgetTester tester, Finder finder) async {
  final clock = Stopwatch()..start();
  while (finder.evaluate().isEmpty &&
      clock.elapsed < const Duration(seconds: 60)) {
    await tester.pump(const Duration(milliseconds: 100));
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  expect(
    finder,
    findsOneWidget,
    reason:
        'A tela esperada não apareceu. Textos visíveis: ${tester.widgetList<Text>(find.byType(Text)).map((text) => text.data ?? '').take(16).join(' | ')}',
  );
}

Future<void> register(WidgetTester tester, String email, String name) async {
  await tap(tester, 'auth-toggle');
  await tester.enterText(find.byKey(const Key('auth-email')), email);
  await tester.enterText(
    find.byKey(const Key('auth-password')),
    'SomenteAndroid#2026',
  );
  await tester.enterText(
    find.byKey(const Key('auth-confirm')),
    'SomenteAndroid#2026',
  );
  await tap(tester, 'auth-submit');
  await waitFor(tester, find.byKey(const Key('profile-name')));
  expect(find.text('Complete seu perfil'), findsOneWidget);
  await tester.enterText(find.byKey(const Key('profile-name')), name);
  await tap(tester, 'profile-save');
  await waitFor(tester, find.byKey(const Key('groups-create')));
  expect(find.text('Meus grupos'), findsOneWidget);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'cadastrar perfil, criar grupo e autorizar entrada por convite entre duas contas',
    (tester) async {
      final services = await FirebaseServices.initialize(
        EmulatorConfig.fromEnvironment(),
      );
      await services.auth.signOut();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [firebaseServicesProvider.overrideWithValue(services)],
          child: const WhereIsFutApp(),
        ),
      );
      await settle(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(WhereIsFutApp)),
      );
      final auth = container.read(authRepositoryProvider);
      final groups = container.read(groupRepositoryProvider);
      try {
        // Preserva a cobertura dos SDKs e da partida fictícia existente.
        await auth.signIn(
          email: 'jogador@whereisfut.test',
          password: 'SomenteDemo#2026',
        );
        await settle(tester);
        expect(
          (await groups.getGroup('racha-demo')).name,
          'Pelada de demonstração',
        );
        expect((await groups.getSummary('racha-demo')).role, GroupRole.jogador);
        expect(
          (await container
                  .read(matchRepositoryProvider)
                  .listMatches('racha-demo'))
              .single
              .maxPlayers,
          14,
        );
        await auth.signOut();
        await settle(tester);
        final nonce = DateTime.now().microsecondsSinceEpoch.toString();
        final ownerEmail = 'dono.android.$nonce@whereisfut.test';
        await register(tester, ownerEmail, 'Dono Android');
        await tap(tester, 'groups-create');
        await tester.enterText(
          find.byKey(const Key('group-name')),
          'Pelada Android $nonce',
        );
        await tester.enterText(
          find.byKey(const Key('group-location')),
          'Quadra fictícia Android',
        );
        await tap(tester, 'group-create-submit');
        await waitFor(tester, find.byKey(const Key('group-details-name')));
        expect(find.text('Seu papel: Proprietário'), findsOneWidget);
        final group = (await groups.listMyGroups()).single;
        await tap(tester, 'invite-generate');
        await waitFor(tester, find.byKey(const Key('invite-code')));
        final code = tester
            .widget<SelectableText>(find.byKey(const Key('invite-code')))
            .data!;
        // Expiração/logout enquanto uma página privada está aberta deve descartá-la.
        await auth.signOut();
        await settle(tester);
        expect(find.byKey(const Key('invite-code')), findsNothing);
        await waitFor(tester, find.byKey(const Key('auth-submit')));
        expect(find.byKey(const Key('auth-submit')), findsOneWidget);
        await register(
          tester,
          'convidado.android.$nonce@whereisfut.test',
          'Pessoa Convidada',
        );
        expect(find.text(group.name), findsNothing);
        await expectLater(
          services.firestore
              .doc('groups/${group.id}')
              .get(const GetOptions(source: Source.server)),
          throwsA(
            isA<FirebaseException>().having(
              (error) => error.code,
              'code',
              'permission-denied',
            ),
          ),
        );
        await expectLater(
          groups.getSummary(group.id),
          throwsA(
            isA<FirebaseFunctionsException>().having(
              (error) => error.code,
              'code',
              'permission-denied',
            ),
          ),
        );
        await tap(tester, 'groups-join');
        await tester.enterText(find.byKey(const Key('invite-input')), code);
        await tap(tester, 'invite-join-submit');
        await waitFor(tester, find.byKey(const Key('group-details-name')));
        expect(find.text('Seu papel: Jogador'), findsOneWidget);
        expect(find.byKey(const Key('invite-generate')), findsNothing);
        expect((await groups.getGroup(group.id)).role, GroupRole.jogador);
        expect((await groups.listMembers(group.id)).length, 2);
        await tester.pageBack();
        await settle(tester);
        await tap(tester, 'profile-open');
        await tester.enterText(
          find.byKey(const Key('profile-nickname')),
          'Convidado Demo',
        );
        await tap(tester, 'profile-save');
        await waitFor(tester, find.text('Olá, Convidado Demo!'));
        expect(find.text('Olá, Convidado Demo!'), findsOneWidget);
        expect(
          (await groups.listMembers(group.id))
              .any((member) => member.name == 'Convidado Demo'),
          isTrue,
        );
        await tap(tester, 'auth-logout');
        expect(find.text(group.name), findsNothing);
        expect(find.byKey(const Key('auth-submit')), findsOneWidget);
      } finally {
        await auth.signOut();
        await tester.pumpWidget(const SizedBox.shrink());
        await services.firestore.terminate();
      }
    },
  );
}
