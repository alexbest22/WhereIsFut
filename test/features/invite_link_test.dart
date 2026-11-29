import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/domain/invite_link.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';
import 'package:where_is_fut/features/groups/presentation/join_group_screen.dart';
import 'package:where_is_fut/features/groups/presentation/pending_invite.dart';

import '../support/fake_repositories.dart';

const _groupId = 'grupo-link';
final _link = Uri.parse('https://where-is-fut.web.app/convite/FUT-K7M2-QX9P');

/// Links entregues pelo "sistema" quando o teste quiser.
final class _Links implements InviteLinkSource {
  final controller = StreamController<Uri>.broadcast();
  @override
  Stream<Uri> get links => controller.stream;
}

/// Registro guardado que só termina de ler quando o teste libera.
final class _SlowStore implements PendingInviteStore {
  final gate = Completer<void>();
  final _memory = MemoryPendingInviteStore();
  @override
  Future<String?> read() async {
    await gate.future;
    return _memory.read();
  }

  @override
  Future<void> write(String code) => _memory.write(code);
  @override
  Future<void> clear() => _memory.clear();
}

String _inputText(WidgetTester tester) => tester
    .widget<TextField>(
      find.descendant(
        of: find.byKey(const Key('invite-input')),
        matching: find.byType(TextField),
      ),
    )
    .controller!
    .text;

/// Área de transferência com outro código: o link precisa prevalecer.
void _clipboardWithOtherCode(WidgetTester tester) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async => call.method == 'Clipboard.getData'
        ? {'text': 'Código do grupo: FUT-H4ZR-8WNA'}
        : null,
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
}

Future<(FakeAuth, FakeGroups, _Links, MemoryPendingInviteStore)> _mount(
  WidgetTester tester, {
  bool signedIn = false,
  bool verified = true,
  String? stored,
}) async {
  _clipboardWithOtherCode(tester);
  final auth = FakeAuth()..signInVerified = verified;
  addTearDown(auth.close);
  final profiles = FakeProfiles();
  final groups = FakeGroups(auth);
  final links = _Links();
  addTearDown(links.controller.close);
  final store = MemoryPendingInviteStore();
  if (stored != null) await store.write(stored);
  profiles.records['conta-principal'] = const UserProfile(
    uid: 'conta-principal',
    name: 'Pessoa Demo',
    nickname: '',
    position: 'ala',
  );
  groups.records[_groupId] = const PeladaGroup(
    id: _groupId,
    name: 'Futsal de Quarta',
    location: 'Quadra Central',
    role: GroupRole.jogador,
  );
  if (signedIn) {
    await auth.signIn(email: 'titular@whereisfut.test', password: 'Teste#2026');
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        profileRepositoryProvider.overrideWithValue(profiles),
        groupRepositoryProvider.overrideWithValue(groups),
        inviteLinkSourceProvider.overrideWithValue(links),
        pendingInviteStoreProvider.overrideWithValue(store),
      ],
      child: const WhereIsFutApp(),
    ),
  );
  await tester.pumpAndSettle();
  return (auth, groups, links, store);
}

void main() {
  group('link do convite', () {
    test('montar o endereço do site com o código formatado', () {
      expect(
        inviteLink('K7M2QX9P'),
        'https://where-is-fut.web.app/convite/FUT-K7M2-QX9P',
      );
      expect(
        inviteFromLink(Uri.parse(inviteLink('P3RT6YBC')))?.value,
        'P3RT6YBC',
      );
    });

    test('reconhecer o convite no link, com ou sem barra e em minúsculas', () {
      for (final raw in [
        'https://where-is-fut.web.app/convite/FUT-K7M2-QX9P',
        'https://where-is-fut.web.app/convite/FUT-K7M2-QX9P/',
        'https://where-is-fut.web.app/Convite/fut-k7m2-qx9p',
        'https://where-is-fut.web.app/convite/K7M2QX9P?utm=whatsapp',
        'http://localhost:8080/convite/FUT-K7M2-QX9P',
      ]) {
        final invite = inviteFromLink(Uri.parse(raw));
        expect(invite?.value, 'K7M2QX9P', reason: raw);
        expect(invite?.legacy, isFalse, reason: raw);
      }
    });

    test('ignorar links de outras páginas e códigos inválidos', () {
      for (final raw in [
        'https://where-is-fut.web.app/',
        'https://where-is-fut.web.app/privacidade.html',
        'https://where-is-fut.web.app/convite',
        'https://where-is-fut.web.app/convite/FUT-8492',
        'https://where-is-fut.web.app/convite/FUT-K7M2-QX9P/extra',
        'https://where-is-fut.web.app/outro/FUT-K7M2-QX9P',
        'https://where-is-fut.web.app/convite/'
            'aB3_dE5-fG7hI9jK1lM3nO5pQ7rS9tU1vW3xY5zA7b0',
        'whereisfut://convite/FUT-K7M2-QX9P',
      ]) {
        expect(inviteFromLink(Uri.parse(raw)), isNull, reason: raw);
      }
    });

    test('guardar o código por sete dias e descartar registros estranhos', () {
      final now = DateTime(2026, 11, 28, 20);
      final record = pendingInviteRecord('K7M2QX9P', now);
      expect(pendingInviteFromRecord(record, now), 'K7M2QX9P');
      expect(
        pendingInviteFromRecord(record, now.add(const Duration(days: 7))),
        'K7M2QX9P',
      );
      expect(
        pendingInviteFromRecord(
          record,
          now.add(const Duration(days: 7, minutes: 1)),
        ),
        isNull,
      );
      expect(
        pendingInviteFromRecord(
          record,
          now.subtract(const Duration(minutes: 1)),
        ),
        isNull,
      );
      for (final bad in <Object?>[
        null,
        'K7M2QX9P',
        {'codigo': 'K7M2QX9P'},
        {'codigo': 'FUT-8492', 'recebidoEm': now.millisecondsSinceEpoch},
        {'codigo': 7, 'recebidoEm': now.millisecondsSinceEpoch},
      ]) {
        expect(pendingInviteFromRecord(bad, now), isNull, reason: '$bad');
      }
    });

    test('link recebido valer mais que o registro lido depois dele', () async {
      final links = _Links();
      final store = _SlowStore();
      await store.write('P3RT6YBC');
      final container = ProviderContainer(
        overrides: [
          inviteLinkSourceProvider.overrideWithValue(links),
          pendingInviteStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);
      container.listen(pendingInviteProvider, (_, _) {});
      links.controller.add(_link);
      await pumpEventQueue();
      expect(container.read(pendingInviteProvider)?.value, 'K7M2QX9P');
      store.gate.complete();
      await pumpEventQueue();
      expect(container.read(pendingInviteProvider)?.value, 'K7M2QX9P');
      expect(await store.read(), 'K7M2QX9P');

      expect(
        container.read(pendingInviteProvider.notifier).take()?.value,
        'K7M2QX9P',
      );
      await pumpEventQueue();
      expect(container.read(pendingInviteProvider), isNull);
      expect(await store.read(), isNull);
      await links.controller.close();
    });
  });

  testWidgets(
    'link antes do login: aviso nas boas-vindas e convite aberto ao entrar',
    (tester) async {
      final (auth, groups, links, store) = await _mount(tester);
      expect(find.byKey(const Key('pending-invite')), findsNothing);

      links.controller.add(_link);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pending-invite')), findsOneWidget);
      expect(find.text('Convite FUT‑K7M2‑QX9P'), findsOneWidget);
      // No app instalado não faz sentido oferecer o download.
      expect(find.byKey(const Key('app-download')), findsNothing);
      expect(await store.read(), 'K7M2QX9P');

      await auth.signIn(
        email: 'titular@whereisfut.test',
        password: 'Teste#2026',
      );
      await tester.pumpAndSettle();
      expect(find.byType(JoinGroupScreen), findsOneWidget);
      expect(_inputText(tester), 'FUT-K7M2-QX9P');
      expect(
        find.text('Código recebido pelo link do convite.'),
        findsOneWidget,
      );
      expect(await store.read(), isNull);
      // A entrada espera a confirmação da pessoa.
      expect(groups.joinedWith, isEmpty);

      await tester.tap(find.byKey(const Key('invite-join-submit')));
      await tester.pumpAndSettle();
      expect(groups.joinedWith, ['FUT-K7M2-QX9P']);
      expect(find.byType(JoinGroupScreen), findsNothing);
    },
  );

  testWidgets('convite guardado mantido na confirmação do e-mail', (
    tester,
  ) async {
    final (auth, _, links, store) = await _mount(tester, verified: false);
    links.controller.add(_link);
    await tester.pumpAndSettle();
    await auth.signIn(email: 'titular@whereisfut.test', password: 'Teste#2026');
    await tester.pumpAndSettle();
    expect(find.text('Confirme seu e-mail'), findsWidgets);
    expect(find.byKey(const Key('pending-invite')), findsOneWidget);
    expect(find.textContaining('O convite continua guardado'), findsOneWidget);
    expect(find.byType(JoinGroupScreen), findsNothing);
    expect(await store.read(), 'K7M2QX9P');
  });

  testWidgets(
    'convite guardado no aparelho abre ao reabrir o app e não volta depois',
    (tester) async {
      final (_, groups, _, store) = await _mount(
        tester,
        signedIn: true,
        stored: 'P3RT6YBC',
      );
      expect(find.byType(JoinGroupScreen), findsOneWidget);
      expect(_inputText(tester), 'FUT-P3RT-6YBC');
      expect(await store.read(), isNull);

      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      expect(find.byType(JoinGroupScreen), findsNothing);
      expect(find.byKey(const Key('groups-join')), findsOneWidget);
      expect(groups.joinedWith, isEmpty);
    },
  );

  testWidgets('link com o app aberto na tela inicial abre o convite na hora', (
    tester,
  ) async {
    final (_, _, links, _) = await _mount(tester, signedIn: true);
    expect(find.byType(JoinGroupScreen), findsNothing);

    links.controller.add(
      Uri.parse('https://where-is-fut.web.app/privacidade.html'),
    );
    await tester.pumpAndSettle();
    expect(find.byType(JoinGroupScreen), findsNothing);

    links.controller.add(_link);
    await tester.pumpAndSettle();
    expect(find.byType(JoinGroupScreen), findsOneWidget);
    expect(_inputText(tester), 'FUT-K7M2-QX9P');
  });

  testWidgets('aviso do convite caber em 540 × 960 com fonte 1,3', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(540, 960);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final (auth, _, links, _) = await _mount(tester, verified: false);
    links.controller.add(_link);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.byKey(const Key('auth-start-login')),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);

    await auth.signIn(email: 'titular@whereisfut.test', password: 'Teste#2026');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pending-invite')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
