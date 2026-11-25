import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';

import '../support/fake_repositories.dart';

/// A carta em voo é a da tela de destino, desenhada no tamanho dela e só
/// redimensionada (FittedBox), em vez de comprimida no retângulo do voo.
final _flyingCard = find.descendant(
  of: find.byType(FittedBox),
  matching: find.byKey(const Key('my-player-card')),
);

void main() {
  testWidgets('carta voar da tela inicial até Minha carta e voltar', (t) async {
    final auth = FakeAuth(), profiles = FakeProfiles();
    addTearDown(auth.close);
    addTearDown(profiles.avatarChanges.close);
    profiles.records['conta-principal'] = UserProfile(
      uid: 'conta-principal',
      name: 'Pessoa Demo',
      nickname: '',
      position: 'ala',
    );
    await auth.signIn(email: 'pessoa@whereisfut.test', password: 'Teste#2026');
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

    await t.tap(find.byKey(const Key('card-open')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(_flyingCard, findsOneWidget);
    await t.pumpAndSettle();
    expect(_flyingCard, findsNothing);
    expect(find.byKey(const Key('my-player-card')), findsOneWidget);
    // Textos do próprio Material em português (leitor de tela e roteiro web).
    expect(find.byTooltip('Voltar'), findsOneWidget);
    expect(find.byTooltip('Back'), findsNothing);

    await t.tap(find.byType(BackButton));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(_flyingCard, findsOneWidget);
    await t.pumpAndSettle();
    expect(find.text('Meus grupos'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
