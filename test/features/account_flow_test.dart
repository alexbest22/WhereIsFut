import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/core/presentation/privacy_policy_link.dart';
import 'package:where_is_fut/core/widgets/player_card_widget.dart';
import 'package:where_is_fut/features/cards/domain/player_attributes.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';

import '../support/fake_repositories.dart';

Future<void> tapKey(WidgetTester tester, String key) async {
  // Conclui a rolagem pendente do campo que acabou de receber texto; sem
  // isso, ela desfaz o ensureVisible em formulários mais altos que a tela.
  await tester.pumpAndSettle();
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
  testWidgets('boas-vindas mostrarem as duas escolhas sem rolar em 540 × 960', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(540, 960);
    tester.view.devicePixelRatio = 1.5;
    tester.view.padding = const FakeViewPadding(top: 36, bottom: 72);
    addTearDown(tester.view.reset);
    final auth = FakeAuth();
    addTearDown(auth.close);
    await mount(tester, auth, FakeProfiles(), FakeGroups(auth));
    expect(
      find.byKey(const Key('auth-start-register')).hitTestable(),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('auth-start-login')).hitTestable(),
      findsOneWidget,
    );
  });
  testWidgets('boas-vindas caberem em 540 × 960 com fonte 1,3', (tester) async {
    tester.view.physicalSize = const Size(540, 960);
    tester.view.devicePixelRatio = 1.5;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final auth = FakeAuth();
    addTearDown(auth.close);
    await mount(tester, auth, FakeProfiles(), FakeGroups(auth));
    expect(tester.takeException(), isNull);
    await tapKey(tester, 'auth-start-login');
    expect(find.byKey(const Key('auth-email')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('escolher entre criar conta e entrar e voltar às boas-vindas', (
    tester,
  ) async {
    final auth = FakeAuth();
    addTearDown(auth.close);
    await mount(tester, auth, FakeProfiles(), FakeGroups(auth));
    expect(find.text('Sua turma. Seu futebol.'), findsOneWidget);
    // A carta de exemplo é a Especial 95, não a carta base.
    final sample = tester.widget<PlayerCardWidget>(
      find.byType(PlayerCardWidget),
    );
    expect(sample.attributes.overall(sample.position), 95);
    expect(sample.attributes.tier(sample.position), CardTier.special);
    expect(find.byKey(const Key('auth-email')), findsNothing);

    await tapKey(tester, 'auth-start-register');
    expect(find.text('Crie sua conta'), findsOneWidget);
    expect(find.byKey(const Key('auth-confirm')), findsOneWidget);

    await tapKey(tester, 'auth-back');
    expect(find.byKey(const Key('auth-start-login')), findsOneWidget);

    await tapKey(tester, 'auth-start-login');
    expect(find.text('Entre na sua conta'), findsOneWidget);
    expect(find.byKey(const Key('auth-confirm')), findsNothing);
    // O voltar do aparelho também retorna às boas-vindas.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('auth-start-register')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('mostrar a política de privacidade só no cadastro', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(540, 960);
    tester.view.devicePixelRatio = 1.5;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final auth = FakeAuth();
    addTearDown(auth.close);
    await mount(tester, auth, FakeProfiles(), FakeGroups(auth));

    await tapKey(tester, 'auth-start-login');
    expect(find.byKey(const Key('privacy-policy-link')), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tapKey(tester, 'auth-start-register');
    expect(find.byKey(const Key('auth-privacy-notice')), findsOneWidget);
    expect(tester.takeException(), isNull);

    final opened = <Uri>[];
    final original = PrivacyPolicyLink.launcher;
    addTearDown(() => PrivacyPolicyLink.launcher = original);
    PrivacyPolicyLink.launcher = (url) async {
      opened.add(url);
      return true;
    };
    await tapKey(tester, 'privacy-policy-link');
    expect(opened, [Uri.parse(privacyPolicyUrl)]);
    expect(find.text('Copiar'), findsNothing);

    // Sem navegador, mostra o endereço para copiar.
    PrivacyPolicyLink.launcher = (_) async => false;
    await tapKey(tester, 'privacy-policy-link');
    expect(
      find.textContaining('where-is-fut.web.app/privacidade.html'),
      findsOneWidget,
    );
    expect(find.text('Copiar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('validar formulário e exibir falha de login sem deixar a tela', (
    tester,
  ) async {
    final auth = FakeAuth();
    addTearDown(auth.close);
    final profiles = FakeProfiles();
    final groups = FakeGroups(auth);
    await mount(tester, auth, profiles, groups);
    await tapKey(tester, 'auth-start-login');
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
      await tapKey(tester, 'auth-start-login');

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
      expect(tester.widget<TextButton>(resetButton).onPressed, isNull);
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
      await tapKey(tester, 'auth-start-register');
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
    expect(find.byKey(const Key('auth-start-login')), findsOneWidget);
    expect(find.text('Grupo reservado'), findsNothing);
    expect(find.byKey(const Key('invite-code')), findsNothing);
    await auth.signIn(email: 'outro@whereisfut.test', password: 'Teste#2026');
    await tester.pumpAndSettle();
    expect(find.text('Meus grupos'), findsOneWidget);
    expect(find.text('Grupo reservado'), findsNothing);
  });
}
