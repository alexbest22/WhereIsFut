import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:where_is_fut/core/theme/app_theme.dart';
import 'package:where_is_fut/features/cards/domain/player_attributes.dart';

import 'package:where_is_fut/features/auth/data/avatar_picker.dart';
import 'package:where_is_fut/features/auth/domain/avatar.dart';
import 'package:where_is_fut/features/cards/data/card_exporter.dart';
import 'package:where_is_fut/core/widgets/player_card_widget.dart';

import '../test/support/avatar_fixture.dart';

import 'package:where_is_fut/core/utils/operation_id.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:where_is_fut/features/matches/data/firebase_match_repository.dart';
import 'package:where_is_fut/features/matches/domain/match_repository.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/verify_email.dart';

import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/core/config/emulator_config.dart';
import 'package:where_is_fut/core/firebase/firebase_providers.dart';
import 'package:where_is_fut/core/firebase/firebase_services.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';
import 'package:where_is_fut/features/matches/presentation/match_providers.dart';

class TestAvatarPicker implements AvatarPicker {
  int calls = 0;
  @override
  Future<Uint8List?> recover(String uid) async => null;
  @override
  Future<Uint8List?> pick(
    BuildContext context,
    String uid,
    AvatarSource source,
  ) async => NativeAvatarPicker.normalize(
    await avatarFixture(color: calls++ % 2 == 0 ? 0xff00e676 : 0xffff2a85),
  );
}

Future<void> settle(WidgetTester tester) => tester.pumpAndSettle(
  const Duration(milliseconds: 200),
  EnginePhase.sendSemanticsUpdate,
  const Duration(seconds: 60),
);

/// Fecha o teclado e espera ele sumir. No aparelho, a altura visível muda a
/// cada quadro enquanto o teclado fecha, e um toque calculado nesse meio
/// tempo cai fora do botão.
Future<void> closeKeyboard(WidgetTester tester) async {
  Future<void> waitClosed() async {
    final clock = Stopwatch()..start();
    while (tester.view.viewInsets.bottom > 0 &&
        clock.elapsed < const Duration(seconds: 3)) {
      await tester.pump(const Duration(milliseconds: 100));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  FocusManager.instance.primaryFocus?.unfocus();
  await waitClosed();
  // Depois de uma execução interrompida, o teclado do Android pode continuar
  // aberto sem campo com foco no Flutter; só o pedido direto o fecha.
  if (tester.view.viewInsets.bottom > 0) {
    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    await waitClosed();
  }
  await settle(tester);
}

Future<void> tap(WidgetTester tester, String key) async {
  await closeKeyboard(tester);
  final finder = find.byKey(Key(key));
  // A troca de telas da sessão (por exemplo, ao sair) chega de forma
  // assíncrona e pode vir depois de a animação anterior terminar.
  await waitFor(tester, finder);
  await tester.ensureVisible(finder);
  await tester.pump();
  // Um toque que cai em outro elemento (como o teclado) só gera aviso no
  // log; aqui ele falha na hora, com o motivo, em vez de esperar 60 s pela
  // tela seguinte.
  final target = tester.renderObject(finder);
  expect(
    tester
        .hitTestOnBinding(tester.getCenter(finder))
        .path
        .any((entry) => entry.target == target),
    isTrue,
    reason:
        'Outro elemento cobre o botão $key '
        '(teclado: ${tester.view.viewInsets.bottom}).',
  );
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
  await tap(tester, 'auth-start-register');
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
  await waitFor(tester, find.byKey(const Key('verify-check')));
  await waitFor(tester, find.textContaining('Enviamos um link'));
  expect(
    tester
        .widget<OutlinedButton>(find.byKey(const Key('verify-resend')))
        .onPressed,
    isNull,
  );
  await tap(tester, 'verify-check');
  await waitFor(tester, find.byKey(const Key('verify-notice')));
  final container = ProviderScope.containerOf(
    tester.element(find.byType(WhereIsFutApp)),
  );
  final services = container.read(firebaseServicesProvider);
  await expectLater(
    services.firestore
        .doc('users/${services.auth.currentUser!.uid}')
        .get(const GetOptions(source: Source.server)),
    throwsA(
      isA<FirebaseException>().having(
        (error) => error.code,
        'code',
        'permission-denied',
      ),
    ),
  );
  await verifyEmailInEmulator(services.auth, send: false, refresh: false);
  await tap(tester, 'verify-check');
  await waitFor(tester, find.byKey(const Key('profile-name')));
  expect(find.text('Complete seu perfil'), findsOneWidget);
  await tester.enterText(find.byKey(const Key('profile-name')), name);
  await tap(tester, 'profile-add-photo');
  await tap(tester, 'avatar-gallery');
  await tap(tester, 'card-photo-use');
  await waitFor(tester, find.text('Alterar foto'));
  await tap(tester, 'profile-save');
  await waitFor(tester, find.byKey(const Key('groups-create')));
  expect(find.text('Meus grupos'), findsOneWidget);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'integrar contas, grupo, partida, espera e promoção entre duas contas',
    (tester) async {
      final services = await FirebaseServices.initialize(
        EmulatorConfig.fromEnvironment(),
      );
      await services.auth.signOut();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            firebaseServicesProvider.overrideWithValue(services),
            avatarPickerProvider.overrideWithValue(TestAvatarPicker()),
          ],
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
        final ownerUid = services.auth.currentUser!.uid;
        final profiles = container.read(profileRepositoryProvider);
        final firstPhoto = await profiles.watchAvatar(ownerUid).first;
        expect(firstPhoto, isNotNull);
        AvatarLimits.validate(firstPhoto!);
        expect(
          (await profiles.getProfile(ownerUid))!.attributes.toMap().values,
          everyElement(60),
        );
        await tap(tester, 'profile-open');
        await tap(tester, 'profile-add-photo');
        await tap(tester, 'avatar-gallery');
        await tap(tester, 'card-photo-use');
        await waitFor(tester, find.text('Alterar foto'));
        await tap(tester, 'profile-save');
        await waitFor(tester, find.byKey(const Key('card-open')));
        final replacedPhoto = await profiles.watchAvatar(ownerUid).first;
        expect(replacedPhoto, isNot(equals(firstPhoto)));
        await tap(tester, 'card-open');
        await waitFor(tester, find.byKey(const Key('my-player-card')));
        await waitFor(
          tester,
          find.byWidgetPredicate(
            (w) =>
                w is PlayerCardWidget &&
                w.key == const Key('my-player-card') &&
                w.photo != null,
          ),
        );
        await precacheImage(
          MemoryImage(replacedPhoto!),
          tester.element(find.byKey(const Key('my-player-card'))),
        );
        await settle(tester);
        final card = tester.widget<PlayerCardWidget>(
          find.byKey(const Key('my-player-card')),
        );
        expect(card.uid, ownerUid);
        expect(card.photo, equals(replacedPhoto));
        final capture = find
            .ancestor(
              of: find.byKey(const Key('my-player-card')),
              matching: find.byWidgetPredicate(
                (w) => w is RepaintBoundary && w.key is GlobalKey,
              ),
            )
            .first;
        final imageFuture = capturePlayerCard(
          tester.widget<RepaintBoundary>(capture).key! as GlobalKey,
        );
        await tester.pump();
        final png = await imageFuture;
        expect(png.take(8).toList(), [137, 80, 78, 71, 13, 10, 26, 10]);
        await tester.tap(find.byType(BackButton));
        await settle(tester);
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
        await tap(tester, 'group-matches');
        await waitFor(tester, find.byKey(const Key('matches-create')));
        await tap(tester, 'matches-create');
        await tester.enterText(find.byKey(const Key('match-total')), '1');
        await tester.enterText(find.byKey(const Key('match-keepers')), '0');
        await tap(tester, 'match-create-submit');
        await waitFor(tester, find.byKey(const Key('match-details-date')));
        await waitFor(tester, find.byKey(const Key('attendance-confirm')));
        final match =
            (await container
                    .read(matchRepositoryProvider)
                    .listMatches(group.id))
                .single;
        final otherApp = await Firebase.initializeApp(
          name: 'spark-segundo-aparelho',
          demoProjectId: EmulatorConfig.projectId,
        );
        final otherAuth = FirebaseAuth.instanceFor(app: otherApp);
        await otherAuth.useAuthEmulator(
          EmulatorConfig.fromEnvironment().host,
          EmulatorConfig.authPort,
          automaticHostMapping: false,
        );
        await otherAuth.signInWithEmailAndPassword(
          email: ownerEmail,
          password: 'SomenteAndroid#2026',
        );
        final otherStore = FirebaseFirestore.instanceFor(app: otherApp);
        otherStore.settings = const Settings(persistenceEnabled: false);
        otherStore.useFirestoreEmulator(
          EmulatorConfig.fromEnvironment().host,
          EmulatorConfig.firestorePort,
          automaticHostMapping: false,
        );
        await tap(tester, 'attendance-confirm');
        await waitFor(tester, find.text('Sua presença está confirmada.'));
        await tester.tap(find.byType(BackButton));
        await settle(tester);
        await tester.tap(find.byType(BackButton));
        await settle(tester);

        await tap(tester, 'invite-generate');
        await waitFor(tester, find.byKey(const Key('invite-code')));
        final code = tester
            .widget<SelectableText>(find.byKey(const Key('invite-code')))
            .data!;
        // Expiração/logout enquanto uma página privada está aberta deve descartá-la.
        await auth.signOut();
        await settle(tester);
        expect(find.byKey(const Key('invite-code')), findsNothing);
        await waitFor(tester, find.byKey(const Key('auth-start-register')));
        expect(find.byKey(const Key('auth-start-register')), findsOneWidget);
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
            isA<FirebaseException>().having(
              (error) => error.code,
              'code',
              'permission-denied',
            ),
          ),
        );
        // Os streams novos não podem entregar dados do cache da conta anterior.
        final matchRepository = container.read(matchRepositoryProvider);
        for (final stream in <Stream<Object?>>[
          matchRepository.watchMatches(group.id),
          matchRepository.watchMatch(group.id, match.id),
          groups.watchMembers(group.id),
          profiles.watchAvatar(ownerUid),
        ]) {
          await expectLater(
            stream.first,
            throwsA(
              isA<FirebaseException>().having(
                (error) => error.code,
                'code',
                'permission-denied',
              ),
            ),
          );
        }
        await tap(tester, 'groups-join');
        await tester.enterText(find.byKey(const Key('invite-input')), code);
        await tap(tester, 'invite-join-submit');
        await waitFor(tester, find.byKey(const Key('group-details-name')));
        expect(find.text('Seu papel: Jogador'), findsOneWidget);
        expect(find.byKey(const Key('invite-generate')), findsNothing);
        expect((await groups.getGroup(group.id)).role, GroupRole.jogador);
        expect((await groups.listMembers(group.id)).length, 2);
        await tap(tester, 'group-matches');
        await waitFor(tester, find.byKey(Key('match-${match.id}')));
        expect(find.byKey(const Key('matches-create')), findsNothing);
        await tap(tester, 'match-${match.id}');
        await waitFor(tester, find.byKey(const Key('attendance-confirm')));
        await tap(tester, 'attendance-confirm');
        await waitFor(tester, find.text('Você está na fila de espera.'));
        await FirebaseMatchRepository(
          otherStore,
          otherAuth,
        ).cancel(group.id, match.id, operationId: createOperationId());
        await waitFor(tester, find.text('Sua presença está confirmada.'));
        await tap(tester, 'attendance-cancel');
        await waitFor(tester, find.text('Você não está na lista.'));
        final after = await services.firestore
            .doc('groups/${group.id}/matches/${match.id}')
            .get(const GetOptions(source: Source.server));
        expect(after.data()!['confirmadosLinha'], 0);
        final ownerMatches = FirebaseMatchRepository(otherStore, otherAuth);
        final disputed = await ownerMatches.createMatch(
          group.id,
          MatchDraft(
            startsAt: DateTime.now().add(const Duration(days: 1)),
            maxPlayers: 1,
            maxGoalkeepers: 0,
          ),
          operationId: createOperationId(),
        );
        final responses = await Future.wait([
          ownerMatches.confirm(
            group.id,
            disputed,
            operationId: createOperationId(),
          ),
          matchRepository.confirm(
            group.id,
            disputed,
            operationId: createOperationId(),
          ),
        ]);
        expect(responses.map((r) => r.status.name).toList()..sort(), [
          'confirmado',
          'espera',
        ]);
        await ownerMatches.cancel(
          group.id,
          disputed,
          operationId: createOperationId(),
        );
        await matchRepository.cancel(
          group.id,
          disputed,
          operationId: createOperationId(),
        );
        await otherAuth.signOut();
        await otherStore.terminate();
        await otherApp.delete();
        await tester.tap(find.byType(BackButton));
        await settle(tester);
        await tester.tap(find.byType(BackButton));
        await settle(tester);

        await tester.tap(find.byType(BackButton));
        await settle(tester);
        await tap(tester, 'profile-open');
        await tester.enterText(
          find.byKey(const Key('profile-nickname')),
          'Convidado Demo',
        );
        await tap(tester, 'profile-remove-photo');
        await tap(tester, 'profile-save');
        await waitFor(tester, find.byKey(const Key('card-open')));
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 1000));
        await settle(tester);
        await waitFor(tester, find.text('Olá, Convidado Demo!'));
        expect(
          await profiles.watchAvatar(services.auth.currentUser!.uid).first,
          isNull,
        );
        expect(find.text('Olá, Convidado Demo!'), findsOneWidget);
        expect(
          (await groups.listMembers(group.id))
              .any((member) => member.name == 'Convidado Demo'),
          isTrue,
        );
        await tap(tester, 'auth-logout');
        expect(find.text(group.name), findsNothing);
        await tap(tester, 'auth-start-login');
        await tester.enterText(find.byKey(const Key('auth-email')), ownerEmail);
        await tap(tester, 'auth-forgot-password');
        await waitFor(tester, find.byKey(const Key('auth-notice')));
        await resetPasswordInEmulator(
          services.auth,
          email: ownerEmail,
          newPassword: 'NovaSenhaAndroid#2026',
        );
        await tester.enterText(
          find.byKey(const Key('auth-password')),
          'NovaSenhaAndroid#2026',
        );
        await tap(tester, 'auth-submit');
        await waitFor(tester, find.byKey(const Key('auth-logout')));
        await tap(tester, 'auth-logout');
        expect(find.byKey(const Key('auth-start-login')), findsOneWidget);
        // Artefatos visuais usam somente uma silhueta fictícia e dados de teste.
        final demoPhoto = await NativeAvatarPicker.normalize(
          await avatarFixture(),
        );
        final cache = await getTemporaryDirectory();
        await File('${cache.path}/avatar-crop-test.png')
            .writeAsBytes(await avatarFixture());
        for (final overall in [60, 70, 85, 95]) {
          final key = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.dark,
              home: Scaffold(
                body: Center(
                  child: RepaintBoundary(
                    key: key,
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: PlayerCardWidget(
                        uid: 'visual-$overall',
                        name: 'Álex WhereIsFut',
                        position: 'pivo',
                        attributes: PlayerAttributes(
                          rit: overall,
                          fin: overall,
                          pas: overall,
                          dri: overall,
                          def: overall,
                          fis: overall,
                        ),
                        photo: demoPhoto,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await precacheImage(
            MemoryImage(demoPhoto),
            tester.element(find.byType(PlayerCardWidget)),
          );
          await settle(tester);
          final capture = capturePlayerCard(key);
          await tester.pump();
          await File('${cache.path}/card-$overall.png')
              .writeAsBytes(await capture);
        }
      } finally {
        await auth.signOut();
        await tester.pumpWidget(const SizedBox.shrink());
        await services.firestore.terminate();
      }
    },
  );
}
