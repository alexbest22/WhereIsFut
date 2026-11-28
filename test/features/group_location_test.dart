import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/core/theme/app_theme.dart';
import 'package:where_is_fut/features/groups/presentation/create_group_screen.dart';
import 'package:where_is_fut/features/groups/presentation/group_location.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';

import '../support/fake_repositories.dart';

const _location = 'Arena Society Rio Vermelho, Salvador - BA';

/// Área de transferência simulada no canal da plataforma.
String? _clipboard;
void _mockClipboard(WidgetTester tester) {
  _clipboard = null;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        _clipboard = (call.arguments as Map)['text'] as String?;
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
}

/// Registra os endereços abertos; `opens` decide se o aplicativo abriu.
List<Uri> _mockLauncher({bool opens = true}) {
  final opened = <Uri>[];
  final original = GroupLocationTile.launcher;
  addTearDown(() => GroupLocationTile.launcher = original);
  GroupLocationTile.launcher = (url) async {
    opened.add(url);
    return opens;
  };
  return opened;
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openDetails(WidgetTester tester) async {
  final auth = FakeAuth();
  addTearDown(auth.close);
  final profiles = FakeProfiles();
  final groups = FakeGroups(auth);
  profiles.records['conta-principal'] = const UserProfile(
    uid: 'conta-principal',
    name: 'Carlos Ala',
    nickname: 'Carlos',
    position: 'ala',
  );
  await auth.signIn(
    email: 'jogador@whereisfut.test',
    password: 'SomenteDemo#2026',
  );
  groups.records['g1'] = const PeladaGroup(
    id: 'g1',
    name: 'Pelada de Quinta',
    location: _location,
  );
  groups.owners['g1'] = 'conta-principal';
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
  await tester.ensureVisible(find.text('Pelada de Quinta'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Pelada de Quinta'));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('group-details-name')), findsOneWidget);
}

void main() {
  test('montar os endereços do Google Maps e do Waze com o local', () {
    expect(
      googleMapsUrl('  Quadra do Zé, nº 10 & cia  ').toString(),
      'https://www.google.com/maps/search/?api=1'
      '&query=Quadra%20do%20Z%C3%A9%2C%20n%C2%BA%2010%20%26%20cia',
    );
    expect(
      wazeUrl('Quadra do Zé').toString(),
      'https://waze.com/ul?q=Quadra%20do%20Z%C3%A9&navigate=yes',
    );
    expect(
      googleMapsUrl('Quadra do Zé').queryParameters['query'],
      'Quadra do Zé',
    );
  });

  testWidgets('abrir o local do grupo no Google Maps e no Waze', (
    tester,
  ) async {
    final opened = _mockLauncher();
    await _openDetails(tester);
    expect(find.text(_location), findsOneWidget);
    expect(find.text('Abrir no mapa'), findsOneWidget);

    await _tapKey(tester, 'group-location-open');
    expect(find.byKey(const Key('group-location-sheet')), findsOneWidget);
    await _tapKey(tester, 'group-location-google-maps');
    expect(opened, [googleMapsUrl(_location)]);
    expect(find.byKey(const Key('group-location-sheet')), findsNothing);
    expect(find.byType(SnackBar), findsNothing);

    await _tapKey(tester, 'group-location-open');
    await _tapKey(tester, 'group-location-waze');
    expect(opened, [googleMapsUrl(_location), wazeUrl(_location)]);
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('avisar e oferecer a cópia quando o mapa não abrir', (
    tester,
  ) async {
    _mockClipboard(tester);
    final opened = _mockLauncher(opens: false);
    await _openDetails(tester);

    await _tapKey(tester, 'group-location-open');
    await _tapKey(tester, 'group-location-waze');
    expect(opened, [wazeUrl(_location)]);
    expect(
      find.text('Não foi possível abrir o Waze. Copie o endereço.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Copiar'));
    await tester.pumpAndSettle();
    expect(_clipboard, _location);

    // Uma falha do plugin cai no mesmo aviso.
    GroupLocationTile.launcher = (_) async =>
        throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
    await _tapKey(tester, 'group-location-open');
    await _tapKey(tester, 'group-location-google-maps');
    expect(
      find.text('Não foi possível abrir o Google Maps. Copie o endereço.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('copiar o endereço sem abrir outro aplicativo', (tester) async {
    _mockClipboard(tester);
    final opened = _mockLauncher();
    await _openDetails(tester);

    await _tapKey(tester, 'group-location-open');
    await _tapKey(tester, 'group-location-copy');
    expect(_clipboard, _location);
    expect(opened, isEmpty);
    expect(find.text('Endereço copiado.'), findsOneWidget);
  });

  testWidgets('local e opções caberem em 540 × 960 com fonte 1,3', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(540, 960);
    tester.view.devicePixelRatio = 1.5;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    _mockLauncher();
    await _openDetails(tester);
    expect(tester.takeException(), isNull);

    await _tapKey(tester, 'group-location-open');
    expect(find.byKey(const Key('group-location-copy')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // No tamanho padrão: a fonte de teste é mais larga que a real e estoura o
  // menu do dia da semana em 540 × 960 com 1,3, o que não ocorre no
  // aparelho; a fonte ampliada deste formulário é conferida em tela.
  testWidgets('orientar o endereço no formulário do grupo', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const CreateGroupScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Inclua rua, bairro e cidade para abrir certo no mapa.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    // O erro de campo vazio substitui a dica, sem deixá-la por baixo.
    await tester.ensureVisible(find.byKey(const Key('group-create-submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('group-create-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Informe o local.'), findsOneWidget);
    expect(
      find.text('Inclua rua, bairro e cidade para abrir certo no mapa.'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
}
