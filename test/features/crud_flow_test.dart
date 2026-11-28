import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/features/auth/domain/account_repository.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';
import 'package:where_is_fut/features/matches/domain/match_repository.dart';
import 'package:where_is_fut/features/matches/presentation/match_providers.dart';

import '../support/fake_match_repository.dart';
import '../support/fake_repositories.dart';

// Edição do grupo e da partida, transferência de propriedade e exclusão de conta.

const _password = 'Ficticia#2026';

class FakeAccount implements AccountRepository {
  FakeAccount(this.auth);
  final FakeAuth auth;
  final attempts = <String>[];
  Object? error;
  @override
  Future<void> deleteAccount(String uid, {required String password}) async {
    attempts.add(password);
    if (error != null) throw error!;
    if (password != _password) {
      throw StateError('Senha incorreta. Confira e tente novamente.');
    }
    await auth.signOut();
  }
}

Future<void> tapKey(WidgetTester tester, String key) async {
  // Conclui a rolagem pendente do campo que acabou de receber texto; sem
  // isso, ela desfaz o ensureVisible em formulários mais altos que a tela.
  await tester.pumpAndSettle();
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

class _World {
  _World({GroupRole role = GroupRole.proprietario}) {
    groups.records['grupo'] = PeladaGroup(
      id: 'grupo',
      name: 'Nossa turma',
      location: 'Quadra A',
      weekday: 3,
      startTime: '20:00',
      timeZone: 'America/Manaus',
      role: role,
    );
    groups.owners['grupo'] = 'conta-principal';
    groups.membersByGroup['grupo'] = [
      GroupMember(
        uid: 'conta-principal',
        name: 'Pessoa Demo',
        position: 'ala',
        role: role,
      ),
      const GroupMember(
        uid: 'jogador-1',
        name: 'Carlos Ala',
        position: 'ala',
        role: GroupRole.jogador,
      ),
    ];
    profiles.records['conta-principal'] = const UserProfile(
      uid: 'conta-principal',
      name: 'Pessoa Demo',
      nickname: '',
      position: 'ala',
    );
  }
  final auth = FakeAuth();
  final profiles = FakeProfiles();
  late final groups = FakeGroups(auth);
  final matches = FakeMatches('conta-principal');
  late final account = FakeAccount(auth);

  Future<void> mount(WidgetTester tester) async {
    addTearDown(auth.close);
    addTearDown(matches.close);
    await auth.signIn(email: 'pessoa@whereisfut.test', password: _password);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          profileRepositoryProvider.overrideWithValue(profiles),
          groupRepositoryProvider.overrideWithValue(groups),
          matchRepositoryProvider.overrideWithValue(matches),
          accountRepositoryProvider.overrideWithValue(account),
        ],
        child: const WhereIsFutApp(),
      ),
    );
    await tester.pumpAndSettle();
  }
}

FootballMatch _match({int confirmed = 0}) => FootballMatch(
  id: 'partida',
  groupId: 'grupo',
  startsAt: DateTime.now().add(const Duration(days: 2)),
  maxPlayers: 10,
  maxGoalkeepers: 2,
  status: MatchStatus.aberta,
  confirmedPlayers: confirmed,
);

void main() {
  testWidgets('responsável editar o grupo preservando o fuso', (tester) async {
    final world = _World();
    await world.mount(tester);
    await tapKey(tester, 'group-grupo');
    await tapKey(tester, 'group-edit');
    expect(find.text('Editar grupo'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Nossa turma'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('group-name')), '');
    await tapKey(tester, 'group-edit-submit');
    expect(find.text('Informe o nome do grupo.'), findsOneWidget);
    expect(world.groups.edits, 0);

    await tester.enterText(find.byKey(const Key('group-name')), 'Turma nova');
    await tester.enterText(find.byKey(const Key('group-location')), 'Quadra B');
    await tester.enterText(find.byKey(const Key('group-time')), '21:30');
    await tapKey(tester, 'group-edit-submit');
    expect(world.groups.edits, 1);
    final saved = world.groups.records['grupo']!;
    expect(saved.name, 'Turma nova');
    expect(saved.startTime, '21:30');
    expect(saved.weekday, 3);
    expect(saved.timeZone, 'America/Manaus');
    expect(find.byKey(const Key('group-details-name')), findsOneWidget);
    expect(find.text('Turma nova'), findsOneWidget);
    expect(find.text('Grupo atualizado.'), findsOneWidget);
  });

  testWidgets('jogador não ver edição do grupo nem gestão da partida', (
    tester,
  ) async {
    final world = _World(role: GroupRole.jogador);
    world.matches.publish(_match(), []);
    await world.mount(tester);
    await tapKey(tester, 'group-grupo');
    expect(find.byKey(const Key('group-edit')), findsNothing);
    expect(find.byKey(const Key('member-actions-jogador-1')), findsNothing);
    await tapKey(tester, 'group-matches');
    await tapKey(tester, 'match-partida');
    expect(find.byKey(const Key('match-actions')), findsNothing);
  });

  testWidgets('proprietário transferir o grupo e continuar administrador', (
    tester,
  ) async {
    final world = _World();
    await world.mount(tester);
    await tapKey(tester, 'group-grupo');
    await tapKey(tester, 'member-actions-jogador-1');
    await tapKey(tester, 'member-transfer-jogador-1');
    expect(find.text('Transferir o grupo?'), findsOneWidget);
    await tapKey(tester, 'member-transfer-cancel');
    expect(world.groups.transfers, 0);

    await tapKey(tester, 'member-actions-jogador-1');
    await tapKey(tester, 'member-transfer-jogador-1');
    await tapKey(tester, 'member-transfer-confirm');
    expect(world.groups.transfers, 1);
    expect(find.text('Carlos Ala agora é o proprietário.'), findsOneWidget);
    expect(find.text('Ala • Proprietário'), findsOneWidget);
    expect(find.text('Seu papel: Administrador'), findsOneWidget);
    // Administrador não transfere nem altera o novo proprietário.
    expect(find.byKey(const Key('member-actions-jogador-1')), findsNothing);
  });

  testWidgets('editar data e vagas e cancelar a partida aberta', (
    tester,
  ) async {
    final world = _World();
    world.matches.publish(_match(confirmed: 3), []);
    await world.mount(tester);
    await tapKey(tester, 'group-grupo');
    await tapKey(tester, 'group-matches');
    await tapKey(tester, 'match-partida');

    await tapKey(tester, 'match-actions');
    await tapKey(tester, 'match-edit');
    expect(find.text('Editar partida'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '10'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('match-total')), '12');
    await tester.enterText(find.byKey(const Key('match-keepers')), '1');
    await tapKey(tester, 'match-edit-submit');
    expect(world.matches.edits['partida']!.maxPlayers, 12);
    expect(world.matches.edits['partida']!.maxGoalkeepers, 1);
    expect(find.text('Partida atualizada.'), findsOneWidget);
    expect(find.textContaining('Linha: 3/11'), findsOneWidget);

    await tapKey(tester, 'match-actions');
    await tapKey(tester, 'match-delete');
    expect(find.text('Cancelar a partida?'), findsOneWidget);
    expect(
      find.textContaining('3 pessoas confirmadas deixarão de ver a partida.'),
      findsOneWidget,
    );
    await tapKey(tester, 'match-delete-back');
    expect(world.matches.deletions, isEmpty);

    await tapKey(tester, 'match-actions');
    await tapKey(tester, 'match-delete');
    await tapKey(tester, 'match-delete-confirm');
    expect(world.matches.deletions, ['partida']);
    expect(find.text('Partida cancelada.'), findsOneWidget);
    expect(find.byKey(const Key('match-partida')), findsNothing);
    expect(find.text('Partidas do grupo'), findsOneWidget);
  });

  testWidgets('mostrar a política de privacidade no fim do perfil', (
    tester,
  ) async {
    final world = _World();
    await world.mount(tester);
    await tapKey(tester, 'profile-open');
    expect(find.byKey(const Key('privacy-policy-link')), findsOneWidget);
    expect(find.text('Política de privacidade'), findsOneWidget);
  });

  testWidgets('excluir a conta pedindo a senha e encerrar a sessão', (
    tester,
  ) async {
    final world = _World();
    await world.mount(tester);
    await tapKey(tester, 'profile-open');
    await tapKey(tester, 'profile-delete-account');
    expect(find.text('Excluir sua conta?'), findsOneWidget);
    expect(find.textContaining('"Conta excluída"'), findsOneWidget);

    await tapKey(tester, 'delete-account-confirm');
    expect(find.text('Informe sua senha para confirmar.'), findsOneWidget);
    expect(world.account.attempts, isEmpty);

    await tester.enterText(
      find.byKey(const Key('delete-account-password')),
      'errada',
    );
    await tapKey(tester, 'delete-account-confirm');
    expect(
      find.text('Senha incorreta. Confira e tente novamente.'),
      findsOneWidget,
    );
    expect(world.auth.user, isNotNull);

    world.account.error = StateError(
      'Antes de excluir a conta, transfira a propriedade de "Nossa turma" a outro integrante.',
    );
    await tester.enterText(
      find.byKey(const Key('delete-account-password')),
      _password,
    );
    await tapKey(tester, 'delete-account-confirm');
    expect(find.textContaining('transfira a propriedade'), findsOneWidget);
    expect(world.auth.user, isNotNull);

    world.account.error = null;
    await tapKey(tester, 'delete-account-confirm');
    expect(world.auth.user, isNull);
    expect(find.text('Sua conta foi excluída.'), findsOneWidget);
  });
}
