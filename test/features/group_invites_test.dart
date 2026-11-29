import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/domain/invite_code.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';
import 'package:where_is_fut/features/groups/presentation/invite_share.dart';

import '../support/fake_repositories.dart';

/// Token longo gerado pelas versões até 0.1.5, ainda aceito na entrada.
const _legacyToken = 'aB3_dE5-fG7hI9jK1lM3nO5pQ7rS9tU1vW3xY5zA7b0';

class _RecordingSharer implements InviteSharer {
  final texts = <String>[];
  @override
  Future<void> share(String text, {required String subject}) async {
    texts.add(text);
  }
}

const _group = PeladaGroup(
  id: 'g',
  name: 'Futsal de Quarta',
  location: 'Quadra',
  role: GroupRole.proprietario,
);

const _groupId = 'grupo-convites';

/// Área de transferência simulada no canal da plataforma.
String? _clipboard;
void _mockClipboard(WidgetTester tester) {
  _clipboard = null;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.getData') {
        return _clipboard == null ? null : {'text': _clipboard};
      }
      if (call.method == 'Clipboard.setData') {
        _clipboard = (call.arguments as Map)['text'] as String?;
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      180,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _dialog(WidgetTester tester, {required bool confirm}) async {
  await tester.tap(
    find.byKey(
      Key(confirm ? 'join-code-dialog-confirm' : 'join-code-dialog-cancel'),
    ),
  );
  await tester.pumpAndSettle();
}

Future<(FakeAuth, FakeGroups, _RecordingSharer)> _mount(
  WidgetTester tester, {
  GroupRole role = GroupRole.proprietario,
}) async {
  final auth = FakeAuth();
  addTearDown(auth.close);
  final profiles = FakeProfiles();
  final groups = FakeGroups(auth);
  final sharer = _RecordingSharer();
  profiles.records['conta-principal'] = const UserProfile(
    uid: 'conta-principal',
    name: 'Pessoa Demo',
    nickname: '',
    position: 'ala',
  );
  await auth.signIn(email: 'titular@whereisfut.test', password: 'Teste#2026');
  groups.records[_groupId] = PeladaGroup(
    id: _groupId,
    name: 'Futsal de Quarta',
    location: 'Quadra Central',
    role: role,
  );
  groups.owners[_groupId] = 'conta-principal';
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        profileRepositoryProvider.overrideWithValue(profiles),
        groupRepositoryProvider.overrideWithValue(groups),
        inviteSharerProvider.overrideWithValue(sharer),
      ],
      child: const WhereIsFutApp(),
    ),
  );
  await tester.pumpAndSettle();
  return (auth, groups, sharer);
}

String _text(WidgetTester tester, String key) {
  final widget = tester.widget(find.byKey(Key(key)));
  return switch (widget) {
    SelectableText(:final data) => data!,
    Text(:final data) => data!,
    _ => throw StateError('Sem texto em $key'),
  };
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

void main() {
  group('códigos FUT-XXXX-XXXX', () {
    test(
      'normalizar código digitado com ou sem prefixo, hífens e minúsculas',
      () {
        for (final raw in [
          'FUT-K7M2-QX9P',
          'fut-k7m2-qx9p',
          ' K7M2QX9P ',
          'k7m2 qx9p',
          'FUTK7M2QX9P',
        ]) {
          final input = InviteInput.parse(raw);
          expect(input?.legacy, isFalse, reason: raw);
          expect(input?.value, 'K7M2QX9P', reason: raw);
          expect(input?.display, 'FUT-K7M2-QX9P', reason: raw);
        }
        final token = InviteInput.parse(' $_legacyToken ');
        expect(token?.legacy, isTrue);
        expect(token?.value, _legacyToken);
      },
    );

    test(
      'recusar códigos curtos demais, símbolos ambíguos e tokens incompletos',
      () {
        for (final raw in [
          '',
          'FUT-8492',
          'ABCD0O1I',
          'K7M2QX9',
          'K7M2QX9PP',
          _legacyToken.substring(1),
          'FUT-K7M2-QX9P extra',
        ]) {
          expect(InviteInput.parse(raw), isNull, reason: raw);
        }
      },
    );

    test('encontrar o código dentro da mensagem copiada do WhatsApp', () {
      for (final kind in JoinCodeKind.values) {
        final message = joinCodeMessage(
          group: _group,
          code: GroupJoinCode(code: 'K7M2QX9P', kind: kind, uses: 0),
        );
        final found = InviteInput.find(message);
        expect(found?.legacy, isFalse, reason: kind.name);
        expect(found?.value, 'K7M2QX9P', reason: kind.name);
      }
      expect(
        InviteInput.find('Seu convite:\n$_legacyToken\nVálido.')?.legacy,
        isTrue,
      );
      expect(InviteInput.find('Bora jogar K7M2QX9P amanhã'), isNull);
      expect(InviteInput.find('Nada para colar aqui.'), isNull);
    });

    test('gerar oito símbolos do alfabeto sem caracteres ambíguos', () {
      final random = Random(7);
      for (var i = 0; i < 200; i++) {
        final code = generateInviteCode(random);
        expect(code, hasLength(inviteCodeLength));
        expect(code.split('').every(inviteCodeAlphabet.contains), isTrue);
        expect(InviteInput.parse(formatInviteCode(code))?.value, code);
      }
      expect(inviteCodeAlphabet, hasLength(32));
      expect(inviteCodeAlphabet, isNot(contains(RegExp('[01IO]'))));
    });

    test(
      'mensagens trazerem grupo, link, código e orientação, sem validade',
      () {
        const code = GroupJoinCode(
          code: 'K7M2QX9P',
          kind: JoinCodeKind.group,
          uses: 3,
        );
        final message = joinCodeMessage(group: _group, code: code);
        expect(message, contains('"Futsal de Quarta"'));
        // Em linha própria, para o WhatsApp torná-lo tocável sem pontuação.
        expect(
          message,
          contains('\nhttps://where-is-fut.web.app/convite/FUT-K7M2-QX9P\n'),
        );
        expect(message, contains('Código do grupo: FUT-K7M2-QX9P'));
        expect(message, isNot(contains('Válido')));
        expect(message, contains('Entrar por convite'));
        // Desde que o repositório ficou público, a Release serve de download.
        expect(
          message,
          contains(
            'Para instalar no Android: '
            'https://github.com/alexbest22/WhereIsFut/releases/latest',
          ),
        );
        expect(message, isNot(contains('Peça o instalador')));
        expect(
          joinCodeMessage(
            group: _group,
            code: code,
            downloadUrl: 'https://exemplo.test/app.apk',
          ),
          contains('Para instalar no Android: https://exemplo.test/app.apk'),
        );
        final noDownload = joinCodeMessage(
          group: _group,
          code: code,
          downloadUrl: '',
        );
        expect(noDownload, contains('O link abre o WhereIsFut no navegador.'));
        expect(noDownload, isNot(contains('Para instalar')));
        final invite = joinCodeMessage(
          group: _group,
          code: const GroupJoinCode(
            code: 'P3RT6YBC',
            kind: JoinCodeKind.individual,
            uses: 0,
          ),
        );
        expect(
          invite,
          contains('Código individual (vale para uma pessoa): FUT-P3RT-6YBC'),
        );
        expect(invite, isNot(contains('Válido')));
      },
    );

    test('convite individual ficar usado após uma entrada', () {
      const fresh = GroupJoinCode(
        code: 'P3RT6YBC',
        kind: JoinCodeKind.individual,
        uses: 0,
      );
      const used = GroupJoinCode(
        code: 'P3RT6YBC',
        kind: JoinCodeKind.individual,
        uses: 1,
      );
      const busyGroup = GroupJoinCode(
        code: 'K7M2QX9P',
        kind: JoinCodeKind.group,
        uses: 500,
      );
      expect(fresh.isUsed, isFalse);
      expect(used.isUsed, isTrue);
      expect(busyGroup.isUsed, isFalse);
    });
  });

  testWidgets(
    'responsável gerar, compartilhar, copiar, substituir e revogar o código do grupo',
    (tester) async {
      _mockClipboard(tester);
      final (_, groups, sharer) = await _mount(tester);
      await _tapKey(tester, 'group-$_groupId');
      expect(find.byKey(const Key('join-code-empty')), findsOneWidget);
      expect(find.byKey(const Key('join-code-validity')), findsNothing);

      await _tapKey(tester, 'join-code-generate');
      expect(groups.joinCodeCreates[JoinCodeKind.group], 1);
      expect(_text(tester, 'join-code-value'), 'FUT-K7M2-QX9P');
      expect(_text(tester, 'join-code-uses'), 'Nenhuma entrada ainda');
      expect(find.textContaining('Válido até'), findsNothing);

      await _tapKey(tester, 'join-code-share');
      expect(sharer.texts.single, contains('FUT-K7M2-QX9P'));
      expect(sharer.texts.single, contains('Futsal de Quarta'));

      await _tapKey(tester, 'join-code-copy');
      expect(_clipboard, 'FUT-K7M2-QX9P');
      expect(find.text('Código copiado.'), findsOneWidget);

      await _tapKey(tester, 'join-code-generate');
      expect(find.text('Gerar novo código?'), findsOneWidget);
      await _dialog(tester, confirm: false);
      expect(groups.joinCodeCreates[JoinCodeKind.group], 1);

      await _tapKey(tester, 'join-code-generate');
      await _dialog(tester, confirm: true);
      expect(groups.joinCodeCreates[JoinCodeKind.group], 2);
      expect(_text(tester, 'join-code-value'), 'FUT-H4ZR-8WNA');

      await _tapKey(tester, 'join-code-revoke');
      await _dialog(tester, confirm: true);
      expect(groups.joinCodeRevokes[JoinCodeKind.group], 1);
      expect(find.byKey(const Key('join-code-empty')), findsOneWidget);
      // O convite individual não foi afetado.
      expect(groups.joinCodeCreates[JoinCodeKind.individual], 0);
    },
  );

  testWidgets(
    'convite individual no formato FUT, compartilhado, substituído e revogado',
    (tester) async {
      _mockClipboard(tester);
      final (_, groups, sharer) = await _mount(tester);
      await _tapKey(tester, 'group-$_groupId');
      expect(find.byKey(const Key('invite-empty')), findsOneWidget);

      await _tapKey(tester, 'invite-generate');
      expect(_text(tester, 'invite-code'), 'FUT-P3RT-6YBC');
      expect(_text(tester, 'invite-uses'), 'Ainda não usado');

      await _tapKey(tester, 'invite-share');
      expect(sharer.texts.single, contains('FUT-P3RT-6YBC'));
      expect(sharer.texts.single, contains('vale para uma pessoa'));

      await _tapKey(tester, 'invite-copy');
      expect(_clipboard, 'FUT-P3RT-6YBC');
      expect(find.text('Convite copiado.'), findsOneWidget);

      await _tapKey(tester, 'invite-generate');
      expect(find.text('Gerar novo convite?'), findsOneWidget);
      await _dialog(tester, confirm: true);
      expect(_text(tester, 'invite-code'), 'FUT-W8NE-5JHD');

      await _tapKey(tester, 'invite-revoke');
      expect(find.text('Revogar convite?'), findsOneWidget);
      await _dialog(tester, confirm: true);
      expect(groups.joinCodeRevokes[JoinCodeKind.individual], 1);
      expect(find.byKey(const Key('invite-empty')), findsOneWidget);
      expect(groups.joinCodeCreates[JoinCodeKind.group], 0);
    },
  );

  testWidgets('convite individual usado esconder envio e gerar outro direto', (
    tester,
  ) async {
    _mockClipboard(tester);
    final (_, groups, _) = await _mount(tester);
    groups.joinCodes[(_groupId, JoinCodeKind.individual)] = const GroupJoinCode(
      code: 'P3RT6YBC',
      kind: JoinCodeKind.individual,
      uses: 1,
    );
    groups.joinCodes[(_groupId, JoinCodeKind.group)] = const GroupJoinCode(
      code: 'K7M2QX9P',
      kind: JoinCodeKind.group,
      uses: 2,
    );
    await _tapKey(tester, 'group-$_groupId');
    expect(_text(tester, 'join-code-uses'), '2 entradas com este código');
    expect(find.byKey(const Key('invite-used')), findsOneWidget);
    expect(_text(tester, 'invite-uses'), 'Já usado');
    expect(find.byKey(const Key('invite-share')), findsNothing);
    expect(find.byKey(const Key('invite-copy')), findsNothing);
    // Um convite já usado é substituído sem pedir confirmação.
    await _tapKey(tester, 'invite-generate');
    expect(find.text('Gerar novo convite?'), findsNothing);
    expect(_text(tester, 'invite-code'), 'FUT-P3RT-6YBC');
    expect(_text(tester, 'invite-uses'), 'Ainda não usado');
  });

  testWidgets('falha ao carregar o código oferecer nova tentativa', (
    tester,
  ) async {
    _mockClipboard(tester);
    final (_, groups, _) = await _mount(tester);
    groups.joinCodeError = StateError('Sem conexão com o servidor.');
    await _tapKey(tester, 'group-$_groupId');
    expect(find.text('Sem conexão com o servidor.'), findsNWidgets(2));
    groups.joinCodeError = null;
    await _tapKey(tester, 'join-code-retry');
    expect(find.byKey(const Key('join-code-empty')), findsOneWidget);
    await _tapKey(tester, 'invite-retry');
    expect(find.byKey(const Key('invite-empty')), findsOneWidget);
  });

  testWidgets('falha ao gerar aparecer junto do cartão da ação', (
    tester,
  ) async {
    _mockClipboard(tester);
    final (_, groups, _) = await _mount(tester);
    await _tapKey(tester, 'group-$_groupId');
    groups.joinCodeError = StateError('Sem conexão ao gerar.');
    await _tapKey(tester, 'join-code-generate');
    final error = find.text('Sem conexão ao gerar.');
    expect(error, findsOneWidget);
    expect(
      tester.getTopLeft(error).dy,
      lessThan(tester.getTopLeft(find.text('Convite individual')).dy),
    );
    groups.joinCodeError = null;
    await _tapKey(tester, 'join-code-generate');
    expect(error, findsNothing);
    expect(_text(tester, 'join-code-value'), 'FUT-K7M2-QX9P');

    groups.joinCodeError = StateError('Sem conexão ao gerar.');
    await _tapKey(tester, 'invite-generate');
    expect(error, findsOneWidget);
    expect(
      tester.getTopLeft(error).dy,
      greaterThan(tester.getTopLeft(find.text('Convite individual')).dy),
    );
  });

  testWidgets('jogador não ver a área de convites', (tester) async {
    _mockClipboard(tester);
    await _mount(tester, role: GroupRole.jogador);
    await _tapKey(tester, 'group-$_groupId');
    expect(find.text('Convide sua turma'), findsNothing);
    expect(find.byKey(const Key('join-code-generate')), findsNothing);
    expect(find.byKey(const Key('invite-generate')), findsNothing);
  });

  testWidgets('entrar por convite preencher o código da mensagem copiada', (
    tester,
  ) async {
    _mockClipboard(tester);
    final (_, groups, _) = await _mount(tester);
    _clipboard = 'Bora pro racha!\n\nCódigo do grupo: fut-k7m2-qx9p';
    await _tapKey(tester, 'groups-join');
    expect(_inputText(tester), 'FUT-K7M2-QX9P');
    expect(
      find.text('Código colado da área de transferência.'),
      findsOneWidget,
    );
    await _tapKey(tester, 'invite-join-submit');
    expect(groups.joinedWith, ['FUT-K7M2-QX9P']);
  });

  testWidgets('colar manualmente, avisar sem código e validar o campo', (
    tester,
  ) async {
    _mockClipboard(tester);
    final (_, groups, _) = await _mount(tester);
    await _tapKey(tester, 'groups-join');
    expect(_inputText(tester), isEmpty);
    _clipboard = 'Mensagem sem convite.';
    await _tapKey(tester, 'invite-paste');
    expect(find.textContaining('Nenhum código encontrado'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('invite-input')), 'FUT-8492');
    await _tapKey(tester, 'invite-join-submit');
    expect(
      find.text('Confira o código: ele segue o formato FUT-XXXX-XXXX.'),
      findsOneWidget,
    );
    expect(groups.joinedWith, isEmpty);
    _clipboard = 'Código individual (vale para uma pessoa): FUT-P3RT-6YBC';
    await _tapKey(tester, 'invite-paste');
    await _tapKey(tester, 'invite-join-submit');
    expect(groups.joinedWith, ['FUT-P3RT-6YBC']);
  });

  testWidgets('erro da tentativa anterior sumir ao editar o campo', (
    tester,
  ) async {
    _mockClipboard(tester);
    final (_, groups, _) = await _mount(tester);
    _clipboard = 'Código do grupo: FUT-K7M2-QX9P';
    groups.joinError = StateError('Seu vínculo está inativo.');
    await _tapKey(tester, 'groups-join');
    await _tapKey(tester, 'invite-join-submit');
    expect(find.text('Seu vínculo está inativo.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('invite-input')),
      'FUT-K7M2-QX9',
    );
    await tester.pumpAndSettle();
    expect(find.text('Seu vínculo está inativo.'), findsNothing);
    expect(find.byKey(const Key('invite-notice')), findsNothing);
  });

  testWidgets('convites caberem em 540 × 960 com fonte 1,3', (tester) async {
    tester.view.physicalSize = const Size(540, 960);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    _mockClipboard(tester);
    final (_, groups, _) = await _mount(tester);
    groups.joinCodes[(_groupId, JoinCodeKind.group)] = const GroupJoinCode(
      code: 'K7M2QX9P',
      kind: JoinCodeKind.group,
      uses: 12,
    );
    await _tapKey(tester, 'group-$_groupId');
    await _tapKey(tester, 'invite-generate');
    for (final key in [
      'join-code-value',
      'join-code-uses',
      'join-code-share',
      'join-code-copy',
      'join-code-generate',
      'invite-code',
      'invite-share',
      'invite-copy',
      'invite-generate',
    ]) {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await _tapKey(tester, 'groups-join');
    expect(tester.takeException(), isNull);
  });
}
