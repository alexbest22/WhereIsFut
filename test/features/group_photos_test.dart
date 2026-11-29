import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/core/theme/app_theme.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';
import 'package:where_is_fut/features/matches/domain/live_match_models.dart';
import 'package:where_is_fut/features/matches/presentation/live_providers.dart';
import 'package:where_is_fut/features/matches/presentation/teams_screen.dart';

import '../support/avatar_fixture.dart';
import '../support/fake_live_match_repository.dart';

void main() {
  testWidgets('mostrar a foto do grupo na bolinha com a força no selo', (
    t,
  ) async {
    final repo = FakeLiveMatches(() => DateTime.utc(2026, 12, 3));
    repo.state = const LiveMatchState(
      status: 'aberta',
      drawId: 'draw',
      rosterVersion: 4,
    );
    addTearDown(repo.close);
    final photo = (await t.runAsync(avatarFixture))!;
    final requested = <String>[];
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          liveRepositoryProvider('owner').overrideWithValue(repo),
          // Só "Rival" tem foto visível no grupo; os demais ficam com o número.
          groupPhotosProvider.overrideWith((ref, key) async {
            requested.add(key.$3);
            return {'b1': photo};
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const TeamsScreen(
            uid: 'owner',
            groupId: 'g',
            matchId: 'm',
            canManage: true,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    // Uma leitura com todos os jogadores do sorteio, em ordem estável.
    expect(requested, ['a2,b1,b2,owner']);
    final withPhoto = find.byWidgetPredicate(
      (w) => w is CircleAvatar && w.backgroundImage != null,
    );
    expect(withPhoto, findsOneWidget);
    final rival = find.ancestor(
      of: find.text('Rival'),
      matching: find.byType(ListTile),
    );
    expect(
      find.descendant(of: rival, matching: withPhoto),
      findsOneWidget,
      reason: 'a foto fica na linha de quem é dono dela',
    );
    final owner = find.ancestor(
      of: find.text('Dono'),
      matching: find.byType(ListTile),
    );
    expect(find.descendant(of: owner, matching: withPhoto), findsNothing);
    expect(t.takeException(), isNull);
  });
}
