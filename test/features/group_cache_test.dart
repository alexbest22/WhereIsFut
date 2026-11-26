import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';

import '../support/fake_repositories.dart';

/// Servidor que pode demorar ou ficar sem conexão.
class _SlowGroups extends FakeGroups {
  _SlowGroups(super.auth);
  Completer<void>? gate;
  bool offline = false;

  @override
  Future<PeladaGroup> getGroup(String groupId) async {
    if (gate != null) await gate!.future;
    // Como o FirebaseException: uma Exception, que o Riverpod tenta de novo.
    if (offline) throw Exception('sem conexão');
    return super.getGroup(groupId);
  }
}

Future<_SlowGroups> _openAndReturn(WidgetTester tester) async {
  final auth = FakeAuth();
  addTearDown(auth.close);
  final profiles = FakeProfiles();
  final groups = _SlowGroups(auth);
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
  await groups.createGroup(
    const GroupDraft(
      name: 'Pelada da Cópia',
      location: 'Quadra Central',
      weekday: 6,
      startTime: '19:00',
    ),
    operationId: 'grupo-copia',
  );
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
  await tester.tap(find.text('Pelada da Cópia'));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('group-details-name')), findsOneWidget);
  await tester.tap(find.byTooltip('Voltar'));
  await tester.pumpAndSettle();
  return groups;
}

void main() {
  testWidgets(
    'reabrir o grupo mostra a última resposta enquanto o servidor demora',
    (tester) async {
      final groups = await _openAndReturn(tester);
      groups.gate = Completer<void>();
      await tester.tap(find.text('Pelada da Cópia'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('group-details-name')), findsOneWidget);
      groups.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('group-details-name')), findsOneWidget);
    },
  );

  testWidgets(
    'sem conexão, a última resposta fica na tela durante as novas tentativas e o erro aparece no fim',
    (tester) async {
      final groups = await _openAndReturn(tester);
      groups.offline = true;
      await tester.tap(find.text('Pelada da Cópia'));
      await tester.pump();
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 700));
        expect(find.byKey(const Key('group-details-name')), findsOneWidget);
      }
      // As novas tentativas do Riverpod somam cerca de 38 s.
      await tester.pump(const Duration(seconds: 60));
      await tester.pumpAndSettle();
      expect(find.text('Tentar novamente'), findsOneWidget);

      groups.offline = false;
      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('group-details-name')), findsOneWidget);
    },
  );
}
