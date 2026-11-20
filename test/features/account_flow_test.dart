import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';

import '../support/fake_repositories.dart';

Future<void> tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> mount(
  WidgetTester tester,
  FakeAuth auth,
  FakeProfiles profiles,
  FakeGroups groups,
) async {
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
}

void main() {
  testWidgets('validar formulário e exibir falha de login sem deixar a tela', (
    tester,
  ) async {
    final auth = FakeAuth();
    addTearDown(auth.close);
    final profiles = FakeProfiles();
    final groups = FakeGroups(auth);
    await mount(tester, auth, profiles, groups);
    await tapKey(tester, 'auth-submit');
    expect(auth.calls, 0);
    expect(find.text('Informe um e-mail válido.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('auth-email')),
      'pessoa@whereisfut.test',
    );
    await tester.enterText(find.byKey(const Key('auth-password')), 'incorreta');
    await tapKey(tester, 'auth-submit');
    expect(auth.calls, 1);
    expect(
      find.text('Não foi possível entrar. Confira seu e-mail e sua senha.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('auth-submit')), findsOneWidget);
  });
  testWidgets(
    'enviar link de redefinição de senha para o e-mail informado e tratar falhas',
    (tester) async {
      final auth = FakeAuth();
      addTearDown(auth.close);
      final profiles = FakeProfiles();
      final groups = FakeGroups(auth);
      await mount(tester, auth, profiles, groups);

      await tapKey(tester, 'auth-forgot-password');
      expect(auth.passwordResetSends, 0);
      expect(find.text('Informe um e-mail válido.'), findsOneWidget);
      expect(find.text('Informe sua senha.'), findsNothing);

      auth.passwordResetGate = Completer<void>();
      await tester.enterText(
        find.byKey(const Key('auth-email')),
        '  pessoa@whereisfut.test  ',
      );
      final resetButton = find.byKey(const Key('auth-forgot-password'));
      await tester.ensureVisible(resetButton);
      await tester.pumpAndSettle();
      await tester.tap(resetButton);
      await tester.pump();
      expect(
        tester.widget<TextButton>(resetButton).onPressed,
        isNull,
      );
      auth.passwordResetGate!.complete();
      auth.passwordResetGate = null;
      await tester.pumpAndSettle();

      expect(auth.passwordResetSends, 1);
      expect(auth.lastPasswordResetEmail, 'pessoa@whereisfut.test');
      expect(find.byKey(const Key('auth-notice')), findsOneWidget);
      expect(
        find.text(
          'Enviamos um link para redefinir a senha em pessoa@whereisfut.test. Confira também a pasta de spam.',
        ),
        findsOneWidget,
      );

      auth.passwordResetError = FirebaseAuthException(code: 'user-not-found');
      await tapKey(tester, 'auth-forgot-password');
      expect(auth.passwordResetSends, 2);
      expect(find.byKey(const Key('auth-notice')), findsNothing);
      expect(
        find.text('Não encontramos uma conta registrada com este e-mail.'),
        findsOneWidget,
      );

      auth.passwordResetError = FirebaseAuthException(
        code: 'network-request-failed',
      );
      await tapKey(tester, 'auth-forgot-password');
      expect(auth.passwordResetSends, 3);
      expect(
        find.text('Não foi possível conectar. Tente novamente.'),
        findsOneWidget,
      );

      auth.passwordResetError = null;
      await tapKey(tester, 'auth-forgot-password');
      expect(auth.passwordResetSends, 4);
      expect(find.byKey(const Key('auth-notice')), findsOneWidget);

      await tapKey(tester, 'auth-toggle');
      expect(find.byKey(const Key('auth-forgot-password')), findsNothing);
      expect(find.byKey(const Key('auth-notice')), findsNothing);
    },
  );
  testWidgets(
    'cadastrar, completar perfil e criar grupo com convite pela interface',
    (tester) async {
      final auth = FakeAuth();
      addTearDown(auth.close);
      final profiles = FakeProfiles();
      final groups = FakeGroups(auth);
      await mount(tester, auth, profiles, groups);
      await tapKey(tester, 'auth-toggle');
      await tester.enterText(
        find.byKey(const Key('auth-email')),
        'novo@whereisfut.test',
      );
      await tester.enterText(
        find.byKey(const Key('auth-password')),
        'SenhaFicticia#2026',
      );
      await tester.enterText(
        find.byKey(const Key('auth-confirm')),
        'SenhaFicticia#2026',
      );
      await tapKey(tester, 'auth-submit');
      expect(find.text('Confirme seu e-mail'), findsOneWidget);
      expect(profiles.reads, 0);
      expect(auth.verificationSends, 1);
      auth.verificationCompleted = true;
      await tapKey(tester, 'verify-check');
      expect(find.text('Complete seu perfil'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('profile-name')),
        'Pessoa Nova',
      );
      await tester.enterText(
        find.byKey(const Key('profile-nickname')),
        'Peladeiro',
      );
      await tapKey(tester, 'profile-save');
      expect(find.text('Meus grupos'), findsOneWidget);
      expect(find.text('Olá, Peladeiro!'), findsOneWidget);
      await tapKey(tester, 'groups-create');
      await tapKey(tester, 'group-create-submit');
      expect(groups.creates, 0);
      await tester.enterText(
        find.byKey(const Key('group-name')),
        'Turma da quadra',
      );
      await tester.enterText(
        find.byKey(const Key('group-location')),
        'Quadra A',
      );
      await tapKey(tester, 'group-create-submit');
      expect(groups.creates, 1);
      expect(find.text('Seu papel: Proprietário'), findsOneWidget);
      await tapKey(tester, 'invite-generate');
      expect(find.byKey(const Key('invite-code')), findsOneWidget);
      await tapKey(tester, 'invite-revoke');
      await tapKey(tester, 'join-code-dialog-confirm');
      expect(find.byKey(const Key('invite-code')), findsNothing);
    },
  );
  testWidgets('remover páginas protegidas e convite na troca de conta', (
    tester,
  ) async {
    final auth = FakeAuth();
    addTearDown(auth.close);
    final profiles = FakeProfiles();
    final groups = FakeGroups(auth);
    for (final uid in ['conta-principal', 'outra-conta']) {
      profiles.records[uid] = UserProfile(
        uid: uid,
        name: 'Pessoa Demo',
        nickname: '',
        position: 'ala',
      );
    }
    await auth.signIn(email: 'titular@whereisfut.test', password: 'Teste#2026');
    final created = await groups.createGroup(
      const GroupDraft(
        name: 'Grupo reservado',
        location: 'Quadra',
        weekday: 6,
        startTime: '19:00',
      ),
      operationId: 'grupo-ui',
    );
    await mount(tester, auth, profiles, groups);
    await tapKey(tester, 'group-${created.id}');
    await tapKey(tester, 'invite-generate');
    expect(find.byKey(const Key('invite-code')), findsOneWidget);
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('auth-submit')), findsOneWidget);
    expect(find.text('Grupo reservado'), findsNothing);
    expect(find.byKey(const Key('invite-code')), findsNothing);
    await auth.signIn(email: 'outro@whereisfut.test', password: 'Teste#2026');
    await tester.pumpAndSettle();
    expect(find.text('Meus grupos'), findsOneWidget);
    expect(find.text('Grupo reservado'), findsNothing);
  });
}
