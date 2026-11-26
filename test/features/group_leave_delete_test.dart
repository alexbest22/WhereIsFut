import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';

import '../support/fake_repositories.dart';

const _owner = GroupMember(
  uid: 'conta-principal',
  name: 'Dono Pelada',
  position: 'ala',
  role: GroupRole.proprietario,
);
const _player = GroupMember(
  uid: 'jogador-1',
  name: 'Carlos Ala',
  position: 'ala',
  role: GroupRole.jogador,
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<FakeGroups> _open(
  WidgetTester tester, {
  required GroupRole role,
  List<GroupMember>? members,
}) async {
  final auth = FakeAuth();
  addTearDown(auth.close);
  final profiles = FakeProfiles();
  final groups = FakeGroups(auth);
  profiles.records['conta-principal'] = const UserProfile(
    uid: 'conta-principal',
    name: 'Dono Pelada',
    nickname: 'Dono',
    position: 'ala',
  );
  await auth.signIn(
    email: 'dono@whereisfut.test',
    password: 'SomenteDemo#2026',
  );
  groups.records['g1'] = PeladaGroup(
    id: 'g1',
    name: 'Pelada de Quinta',
    location: 'Quadra Central',
    role: role,
  );
  groups.owners['g1'] = 'conta-principal';
  if (members != null) groups.membersByGroup['g1'] = members;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        profileRepositoryProvider.overrideWithValue(profiles),
        groupRepositoryProvider.overrideWithValue(groups),
      ],
      child: const WhereIsFutApp(),
    ),
  );
  await tester.pumpAndSettle();
  await _tap(tester, find.text('Pelada de Quinta'));
  expect(find.byKey(const Key('group-details-name')), findsOneWidget);
  return groups;
}

void main() {
  testWidgets('jogador sai do grupo e volta à lista sem ele', (tester) async {
    final groups = await _open(
      tester,
      role: GroupRole.jogador,
      members: const [_owner, _player],
    );
    expect(find.byKey(const Key('group-delete')), findsNothing);

    await _tap(tester, find.byKey(const Key('group-leave')));
    expect(find.text('Sair do grupo?'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('group-leave-cancel')));
    expect(groups.leaves, 0);

    await _tap(tester, find.byKey(const Key('group-leave')));
    await _tap(tester, find.byKey(const Key('group-leave-confirm')));
    expect(groups.leaves, 1);
    expect(find.text('Você saiu de Pelada de Quinta.'), findsOneWidget);
    expect(find.text('Meus grupos'), findsOneWidget);
    expect(find.text('Pelada de Quinta'), findsNothing);
  });

  testWidgets(
    'proprietário sozinho só sai excluindo, com o nome do grupo digitado',
    (tester) async {
      final groups = await _open(
        tester,
        role: GroupRole.proprietario,
        members: const [_owner],
      );
      expect(find.byKey(const Key('group-leave')), findsNothing);
      expect(
        find.text('Você é o único integrante. Para sair, exclua o grupo.'),
        findsOneWidget,
      );

      await _tap(tester, find.byKey(const Key('group-delete')));
      expect(
        find.text('Para confirmar, digite o nome do grupo.'),
        findsOneWidget,
      );
      FilledButton confirm() => tester.widget<FilledButton>(
        find.byKey(const Key('group-delete-confirm')),
      );
      expect(confirm().onPressed, isNull);
      await tester.enterText(
        find.byKey(const Key('group-delete-name')),
        'Pelada de Sexta',
      );
      await tester.pump();
      expect(confirm().onPressed, isNull);
      await tester.enterText(
        find.byKey(const Key('group-delete-name')),
        ' PELADA  de   quinta ',
      );
      await tester.pump();
      expect(confirm().onPressed, isNotNull);
      await _tap(tester, find.byKey(const Key('group-delete-confirm')));

      expect(groups.deletions, 1);
      expect(find.text('Grupo Pelada de Quinta excluído.'), findsOneWidget);
      expect(find.text('Sua turma começa aqui'), findsOneWidget);
    },
  );

  testWidgets(
    'proprietário com integrantes é orientado a transferir e pode cancelar a exclusão',
    (tester) async {
      final groups = await _open(
        tester,
        role: GroupRole.proprietario,
        members: const [_owner, _player],
      );
      expect(
        find.textContaining('transfira o grupo a outro integrante'),
        findsOneWidget,
      );
      await _tap(tester, find.byKey(const Key('group-delete')));
      expect(
        find.textContaining('A outra pessoa do grupo será desvinculada'),
        findsOneWidget,
      );
      await _tap(tester, find.byKey(const Key('group-delete-cancel')));
      expect(groups.deletions, 0);
      expect(find.byKey(const Key('group-details-name')), findsOneWidget);
    },
  );

  testWidgets('falha na exclusão aparece na tela e mantém o grupo', (
    tester,
  ) async {
    final groups = await _open(
      tester,
      role: GroupRole.proprietario,
      members: const [_owner],
    );
    groups.managementError = StateError('Sem conexão.');
    await _tap(tester, find.byKey(const Key('group-delete')));
    await tester.enterText(
      find.byKey(const Key('group-delete-name')),
      'Pelada de Quinta',
    );
    await tester.pump();
    await _tap(tester, find.byKey(const Key('group-delete-confirm')));
    expect(find.text('Sem conexão.'), findsOneWidget);
    expect(find.byKey(const Key('group-details-name')), findsOneWidget);
  });

  testWidgets('seção e confirmação cabem com texto ampliado em 1,3', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(540, 960);
    tester.view.devicePixelRatio = 1.5;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(
      tester,
      role: GroupRole.proprietario,
      members: const [_owner, _player],
    );
    await tester.ensureVisible(find.byKey(const Key('group-delete')));
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const Key('group-delete')));
    expect(find.byKey(const Key('group-delete-confirm')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Teclado aberto (cerca de 300 pontos no AVD 540 × 960): o campo
    // focado continua à vista e tocável, e o botão é alcançado rolando.
    await tester.tap(find.byKey(const Key('group-delete-name')));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 1.5);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('group-delete-name')).hitTestable(),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const Key('group-delete-name')),
      'Pelada de Quinta',
    );
    await tester.ensureVisible(find.byKey(const Key('group-delete-confirm')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('group-delete-confirm')).hitTestable(),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
