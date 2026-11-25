import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/core/widgets/pitch_cover.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/cards/domain/player_career.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';

import '../support/fake_repositories.dart';

Future<void> _mount(WidgetTester t, {PlayerCareer? career}) async {
  final auth = FakeAuth(), profiles = FakeProfiles();
  if (career != null) profiles.careers['conta-principal'] = career;
  addTearDown(auth.close);
  addTearDown(profiles.avatarChanges.close);
  profiles.records['conta-principal'] = UserProfile(
    uid: 'conta-principal',
    name: 'Aleksandra Wiśniewska-Kowalczyk',
    nickname: '',
    position: 'ala',
  );
  await auth.signIn(email: 'pessoa@whereisfut.test', password: 'Teste#2026');
  final groups = FakeGroups(auth);
  await groups.createGroup(
    const GroupDraft(
      name: 'Pelada da quinta-feira com a turma do bairro',
      location: 'Quadra do Bairro',
      weekday: 4,
      startTime: '19:30',
    ),
    operationId: 'grupo-layout',
  );
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        profileRepositoryProvider.overrideWithValue(profiles),
        groupRepositoryProvider.overrideWithValue(groups),
      ],
      child: const WhereIsFutApp(),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  for (final scale in [1.0, 1.3]) {
    testWidgets('início e Minha carta caberem em 540 × 960 com fonte $scale', (
      t,
    ) async {
      t.view.physicalSize = const Size(540, 960);
      t.view.devicePixelRatio = 1.5;
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await _mount(t);

      expect(
        find.text('Olá, Aleksandra Wiśniewska-Kowalczyk!'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Overall 60 de 99'), findsOneWidget);
      expect(find.text('Meus grupos'), findsOneWidget);
      // A capa do grupo ocupa a largura do card (no Stack ela encolhia).
      expect(t.getSize(find.byType(PitchCover)).width, greaterThan(200));
      await t.scrollUntilVisible(
        find.byKey(const Key('statistics-open')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(t.takeException(), isNull);

      await t.scrollUntilVisible(
        find.byKey(const Key('card-open')),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(find.byKey(const Key('card-open')));
      await t.pumpAndSettle();
      expect(
        find.text('Bronze · OVR 60 · faltam 5 pontos para Prata'),
        findsOneWidget,
      );
      await t.scrollUntilVisible(
        find.byKey(const Key('card-statistics')),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Progresso dos atributos'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  for (final scale in [1.0, 1.3]) {
    testWidgets('mostrar quedas jogadas e vencidas na carta com fonte $scale', (
      t,
    ) async {
      t.view.physicalSize = const Size(540, 960);
      t.view.devicePixelRatio = 1.5;
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await _mount(
        t,
        career: const PlayerCareer(games: 3, rounds: 12, roundWins: 1),
      );
      await t.ensureVisible(find.byKey(const Key('card-open')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('card-open')));
      await t.pumpAndSettle();
      final line = find.text('12 quedas no rodízio · 1 vencida');
      await t.scrollUntilVisible(
        line,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(line, findsOneWidget);
      expect(find.text('3 partidas'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
