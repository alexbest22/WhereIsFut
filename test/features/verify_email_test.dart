import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';

import '../support/fake_repositories.dart';

Future<void> tap(WidgetTester t, String key) async {
  final f = find.byKey(Key(key));
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> mount(WidgetTester t, FakeAuth auth, FakeProfiles profiles) async {
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        profileRepositoryProvider.overrideWithValue(profiles),
        groupRepositoryProvider.overrideWithValue(FakeGroups(auth)),
      ],
      child: const WhereIsFutApp(),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets('exigir confirmação em conta existente e limitar reenvios', (
    t,
  ) async {
    final auth = FakeAuth()..signInVerified = false;
    addTearDown(auth.close);
    final profiles = FakeProfiles();
    await auth.signIn(
      email: 'pendente@whereisfut.test',
      password: 'Teste#2026',
    );
    await mount(t, auth, profiles);
    expect(find.byKey(const Key('verify-address')), findsOneWidget);
    expect(profiles.reads, 0);
    expect(auth.verificationSends, 1);
    expect(
      t
          .widget<OutlinedButton>(find.byKey(const Key('verify-resend')))
          .onPressed,
      isNull,
    );
    await tap(t, 'verify-check');
    expect(find.byKey(const Key('verify-notice')), findsOneWidget);
    expect(profiles.reads, 0);
    await t.pump(const Duration(seconds: 61));
    await t.pumpAndSettle();
    await tap(t, 'verify-resend');
    expect(auth.verificationSends, 2);
    auth.verificationCompleted = true;
    await tap(t, 'verify-check');
    expect(find.text('Complete seu perfil'), findsOneWidget);
    expect(profiles.reads, 1);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'mostrar falha de envio e permitir conferir confirmação ao retornar',
    (t) async {
      final auth = FakeAuth()
        ..verificationError = FirebaseAuthException(
          code: 'network-request-failed',
        );
      addTearDown(auth.close);
      final profiles = FakeProfiles();
      await auth.register(
        email: 'semrede@whereisfut.test',
        password: 'Teste#2026',
      );
      await mount(t, auth, profiles);
      expect(
        find.text('Sem conexão. Confira sua internet e tente novamente.'),
        findsOneWidget,
      );
      expect(find.textContaining('Enviamos um link'), findsNothing);
      auth.verificationCompleted = true;
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(find.text('Complete seu perfil'), findsOneWidget);
      expect(auth.verificationChecks, 1);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('excluir cadastro não confirmado após confirmação explícita', (
    t,
  ) async {
    final auth = FakeAuth();
    addTearDown(auth.close);
    final profiles = FakeProfiles();
    await auth.register(
      email: 'errado@whereisfut.test',
      password: 'Teste#2026',
    );
    await mount(t, auth, profiles);
    await tap(t, 'verify-delete');
    expect(find.text('Excluir cadastro?'), findsOneWidget);
    await tap(t, 'verify-delete-cancel');
    expect(auth.deletions, 0);
    expect(find.byKey(const Key('verify-address')), findsOneWidget);
    await tap(t, 'verify-delete');
    await tap(t, 'verify-delete-confirm');
    expect(auth.deletions, 1);
    expect(find.byKey(const Key('auth-start-login')), findsOneWidget);
    expect(
      find.text('Cadastro excluído. Crie sua conta com outro e-mail.'),
      findsOneWidget,
    );
    expect(profiles.reads, 0);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('encerrar sessão quando a exclusão exigir login recente', (
    t,
  ) async {
    final auth = FakeAuth()..deleteRequiresRecentLogin = true;
    addTearDown(auth.close);
    await auth.register(
      email: 'antigo@whereisfut.test',
      password: 'Teste#2026',
    );
    await mount(t, auth, FakeProfiles());
    await tap(t, 'verify-delete');
    await tap(t, 'verify-delete-confirm');
    expect(find.byKey(const Key('auth-start-login')), findsOneWidget);
    expect(
      find.textContaining('será removido automaticamente'),
      findsOneWidget,
    );
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('manter falha de exclusão visível na tela de confirmação', (
    t,
  ) async {
    final auth = FakeAuth()
      ..deleteError = FirebaseAuthException(code: 'network-request-failed');
    addTearDown(auth.close);
    await auth.register(
      email: 'semrede@whereisfut.test',
      password: 'Teste#2026',
    );
    await mount(t, auth, FakeProfiles());
    await tap(t, 'verify-delete');
    await tap(t, 'verify-delete-confirm');
    expect(
      find.text('Sem conexão. Confira sua internet e tente novamente.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('verify-address')), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('não oferecer exclusão para cadastro anterior à exigência', (
    t,
  ) async {
    final auth = FakeAuth()
      ..registeredAt = DateTime.utc(2026, 11, 10)
      ..signInVerified = false;
    addTearDown(auth.close);
    await auth.register(
      email: 'legado@whereisfut.test',
      password: 'Teste#2026',
    );
    await mount(t, auth, FakeProfiles());
    expect(find.byKey(const Key('verify-address')), findsOneWidget);
    expect(find.byKey(const Key('verify-delete')), findsNothing);
    await auth.signOut();
    await auth.signIn(
      email: 'sem-data@whereisfut.test',
      password: 'Teste#2026',
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('verify-delete')), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('descartar retorno de envio após sair e trocar de conta', (
    t,
  ) async {
    final auth = FakeAuth()..verificationGate = Completer<void>();
    addTearDown(auth.close);
    final profiles = FakeProfiles();
    await auth.register(
      email: 'antiga@whereisfut.test',
      password: 'Teste#2026',
    );
    await mount(t, auth, profiles);
    await tap(t, 'verify-signout');
    expect(find.byKey(const Key('auth-start-login')), findsOneWidget);
    auth.verificationGate!.complete();
    await t.pumpAndSettle();
    expect(find.text('antiga@whereisfut.test'), findsNothing);
    expect(profiles.reads, 0);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
