import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/core/widgets/avatar_image.dart';
import 'package:where_is_fut/core/widgets/player_card_widget.dart';
import 'package:where_is_fut/features/auth/data/avatar_picker.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';

import '../support/fake_repositories.dart';
import '../support/avatar_fixture.dart';

class PhotoPicker implements AvatarPicker {
  Uint8List? next, recovered;
  String? owner;
  final sources = <AvatarSource>[];

  /// Fotos devolvidas em ordem, antes de `next`.
  final queue = <Uint8List>[];
  @override
  Future<Uint8List?> pick(
    BuildContext context,
    String uid,
    AvatarSource source,
  ) async {
    sources.add(source);
    return queue.isNotEmpty ? queue.removeAt(0) : next;
  }

  @override
  Future<Uint8List?> recover(String uid) async {
    if (owner != uid) return null;
    final value = recovered;
    recovered = null;
    return value;
  }
}

Future<void> tap(WidgetTester t, String key) async {
  final f = find.byKey(Key(key));
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> mount(
  WidgetTester t,
  FakeAuth auth,
  FakeProfiles profiles,
  PhotoPicker picker,
) async {
  await auth.signIn(email: 'pessoa@whereisfut.test', password: 'Teste#2026');
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        profileRepositoryProvider.overrideWithValue(profiles),
        groupRepositoryProvider.overrideWithValue(FakeGroups(auth)),
        avatarPickerProvider.overrideWithValue(picker),
      ],
      child: const WhereIsFutApp(),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'foto escolhida ser prévia até salvar e aparecer na carta do cadastro',
    (t) async {
      final auth = FakeAuth(),
          profiles = FakeProfiles(),
          picker = PhotoPicker();
      addTearDown(auth.close);
      addTearDown(profiles.avatarChanges.close);
      final photo = await t.runAsync(() => avatarFixture());
      picker.next = photo;
      await mount(t, auth, profiles, picker);
      await t.enterText(
        find.byKey(const Key('profile-name')),
        'Pessoa da carta',
      );
      await tap(t, 'profile-add-photo');
      await tap(t, 'avatar-gallery');
      // A prévia mostra a foto recortada na carta antes de aplicá-la.
      expect(find.text('Assim ficará sua carta'), findsOneWidget);
      expect(
        t
            .widget<PlayerCardWidget>(
              find.descendant(
                of: find.byKey(const Key('card-photo-preview')),
                matching: find.byType(PlayerCardWidget),
              ),
            )
            .photo,
        photo,
      );
      await tap(t, 'card-photo-use');
      expect(profiles.avatars, isEmpty);
      expect(
        t
            .widget<PlayerCardWidget>(
              find.byKey(const Key('profile-card-preview')),
            )
            .photo,
        photo,
      );
      await tap(t, 'profile-save');
      expect(profiles.avatars['conta-principal'], photo);
      await tap(t, 'card-open');
      expect(find.byKey(const Key('my-player-card')), findsOneWidget);
      expect(
        t
            .widget<PlayerCardWidget>(find.byKey(const Key('my-player-card')))
            .photo,
        photo,
      );
      expect(picker.sources, [AvatarSource.gallery]);
    },
  );
  testWidgets('cancelar a prévia da carta manter a foto anterior', (t) async {
    final auth = FakeAuth(), profiles = FakeProfiles(), picker = PhotoPicker();
    addTearDown(auth.close);
    addTearDown(profiles.avatarChanges.close);
    final saved = await t.runAsync(avatarFixture),
        other = await t.runAsync(() => avatarFixture(color: 0xffff2a85));
    profiles.records['conta-principal'] = const UserProfile(
      uid: 'conta-principal',
      name: 'Pessoa',
      nickname: '',
      position: 'ala',
    );
    profiles.avatars['conta-principal'] = saved!;
    picker.next = other;
    await mount(t, auth, profiles, picker);
    await tap(t, 'profile-open');
    await tap(t, 'profile-add-photo');
    await tap(t, 'avatar-gallery');
    expect(find.text('Assim ficará sua carta'), findsOneWidget);
    await tap(t, 'card-photo-cancel');
    expect(find.text('Assim ficará sua carta'), findsNothing);
    expect(
      t.widget<AvatarImage>(find.byKey(const Key('profile-avatar'))).bytes,
      saved,
    );
    expect(picker.sources, [AvatarSource.gallery]);
  });
  testWidgets('escolher outra na prévia reabrir a origem e usar a nova foto', (
    t,
  ) async {
    final auth = FakeAuth(), profiles = FakeProfiles(), picker = PhotoPicker();
    addTearDown(auth.close);
    addTearDown(profiles.avatarChanges.close);
    final first = await t.runAsync(avatarFixture),
        second = await t.runAsync(() => avatarFixture(color: 0xffff2a85));
    picker.queue.addAll([first!, second!]);
    await mount(t, auth, profiles, picker);
    await t.enterText(find.byKey(const Key('profile-name')), 'Pessoa');
    await tap(t, 'profile-add-photo');
    await tap(t, 'avatar-gallery');
    await tap(t, 'card-photo-another');
    // A escolha da origem reaparece; a segunda foto passa pela prévia.
    await tap(t, 'avatar-camera');
    expect(find.text('Assim ficará sua carta'), findsOneWidget);
    await tap(t, 'card-photo-use');
    expect(
      t.widget<AvatarImage>(find.byKey(const Key('profile-avatar'))).bytes,
      second,
    );
    expect(picker.sources, [AvatarSource.gallery, AvatarSource.camera]);
    await tap(t, 'profile-save');
    expect(profiles.avatars['conta-principal'], second);
  });
  testWidgets('cancelar seletor preservar foto e remover somente após salvar', (
    t,
  ) async {
    final auth = FakeAuth(), profiles = FakeProfiles(), picker = PhotoPicker();
    addTearDown(auth.close);
    addTearDown(profiles.avatarChanges.close);
    final photo = await t.runAsync(avatarFixture);
    profiles.records['conta-principal'] = const UserProfile(
      uid: 'conta-principal',
      name: 'Pessoa',
      nickname: '',
      position: 'ala',
    );
    profiles.avatars['conta-principal'] = photo!;
    await mount(t, auth, profiles, picker);
    await tap(t, 'profile-open');
    await tap(t, 'profile-add-photo');
    await tap(t, 'avatar-camera');
    expect(
      t.widget<AvatarImage>(find.byKey(const Key('profile-avatar'))).bytes,
      photo,
    );
    await tap(t, 'profile-remove-photo');
    expect(profiles.avatars['conta-principal'], photo);
    await tap(t, 'profile-save');
    expect(profiles.avatars['conta-principal'], isNull);
  });
  testWidgets(
    'recuperar foto da própria conta para revisão sem salvar automaticamente',
    (t) async {
      final auth = FakeAuth(),
          profiles = FakeProfiles(),
          picker = PhotoPicker();
      addTearDown(auth.close);
      addTearDown(profiles.avatarChanges.close);
      final photo = await t.runAsync(avatarFixture);
      picker.owner = 'conta-principal';
      picker.recovered = photo;
      profiles.records['conta-principal'] = const UserProfile(
        uid: 'conta-principal',
        name: 'Pessoa',
        nickname: '',
        position: 'ala',
      );
      await mount(t, auth, profiles, picker);
      expect(find.text('Assim ficará sua carta'), findsOneWidget);
      await tap(t, 'card-photo-use');
      expect(find.text('Meu perfil'), findsOneWidget);
      expect(profiles.avatars, isEmpty);
      expect(
        t.widget<AvatarImage>(find.byKey(const Key('profile-avatar'))).bytes,
        photo,
      );
      await tap(t, 'profile-save');
      expect(profiles.avatars['conta-principal'], photo);
      ScaffoldMessenger.of(t.element(find.byKey(const Key('card-open'))))
          .showSnackBar(
            const SnackBar(content: Text('Mensagem da conta anterior')),
          );
      await t.pumpAndSettle();
      expect(find.text('Mensagem da conta anterior'), findsOneWidget);
      await auth.signOut();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('my-player-card')), findsNothing);
      // A carta ilustrativa das boas-vindas não tem foto; nenhuma foto da
      // conta anterior pode continuar na tela.
      expect(
        t
            .widgetList<AvatarImage>(find.byType(AvatarImage))
            .where((avatar) => avatar.bytes != null),
        isEmpty,
      );
      expect(find.text('Mensagem da conta anterior'), findsNothing);
    },
  );
}
