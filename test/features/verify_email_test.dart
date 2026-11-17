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
    expect(find.byKey(const Key('auth-submit')), findsOneWidget);
    auth.verificationGate!.complete();
    await t.pumpAndSettle();
    expect(find.text('antiga@whereisfut.test'), findsNothing);
    expect(profiles.reads, 0);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
