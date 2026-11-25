import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/core/theme/app_theme.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/cards/data/card_exporter.dart';
import 'package:where_is_fut/features/cards/presentation/my_card_screen.dart';

import '../support/fake_repositories.dart';

class FakeExporter implements CardExporter {
  FakeExporter({required this.canShare, required this.canDownload});
  @override
  final bool canShare, canDownload;
  final calls = <String>[];
  final shareResults = <CardExportResult>[];
  Uint8List? last;
  @override
  Future<CardExportResult> share(Uint8List png, ui.Rect origin) async {
    calls.add('share');
    last = png;
    return shareResults.isEmpty
        ? CardExportResult.shared
        : shareResults.removeAt(0);
  }

  @override
  Future<CardExportResult> download(Uint8List png) async {
    calls.add('download');
    last = png;
    return CardExportResult.downloaded;
  }
}

Future<void> mount(WidgetTester t, FakeExporter exporter) async {
  final profiles = FakeProfiles();
  addTearDown(profiles.avatarChanges.close);
  profiles.records['u'] = const UserProfile(
    uid: 'u',
    name: 'Pessoa Teste',
    nickname: '',
    position: 'ala',
  );
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        profileRepositoryProvider.overrideWithValue(profiles),
        cardExporterProvider.overrideWithValue(exporter),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: const MyCardScreen(uid: 'u'),
      ),
    ),
  );
  await t.pumpAndSettle();
}

/// A captura da carta usa o rasterizador real; o teste espera fora do relógio
/// simulado e depois redesenha.
Future<void> tapAndCapture(WidgetTester t, String key) async {
  final button = find.byKey(Key(key));
  await t.ensureVisible(button);
  await t.tap(button);
  for (var i = 0; i < 5; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await t.pump();
  }
  await t.pumpAndSettle();
}

void main() {
  testWidgets('no Android mostrar só compartilhar, sem botão de download', (
    t,
  ) async {
    final exporter = FakeExporter(canShare: true, canDownload: false);
    await mount(t, exporter);
    expect(find.byKey(const Key('card-share')), findsOneWidget);
    expect(find.byKey(const Key('card-download')), findsNothing);
    await tapAndCapture(t, 'card-share');
    expect(exporter.calls, ['share']);
    expect(exporter.last!.sublist(1, 4), 'PNG'.codeUnits);
    expect(find.textContaining('Carta baixada'), findsNothing);
  });

  testWidgets('navegador sem Web Share baixar a carta e avisar', (t) async {
    final exporter = FakeExporter(canShare: false, canDownload: true);
    await mount(t, exporter);
    expect(find.byKey(const Key('card-share')), findsNothing);
    await tapAndCapture(t, 'card-download');
    expect(exporter.calls, ['download']);
    expect(exporter.last!.sublist(1, 4), 'PNG'.codeUnits);
    expect(
      find.text('Carta baixada. Confira a pasta de downloads.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'toque expirado pedir confirmação e compartilhar a imagem já pronta',
    (t) async {
      final exporter = FakeExporter(canShare: true, canDownload: true)
        ..shareResults.add(CardExportResult.needsTap);
      await mount(t, exporter);
      expect(find.byKey(const Key('card-download')), findsOneWidget);
      await tapAndCapture(t, 'card-share');
      expect(find.text('Sua carta está pronta'), findsOneWidget);
      final prepared = exporter.last;
      await t.tap(find.byKey(const Key('card-share-confirm')));
      await t.pumpAndSettle();
      expect(exporter.calls, ['share', 'share']);
      expect(identical(exporter.last, prepared), isTrue);
      expect(find.text('Sua carta está pronta'), findsNothing);
    },
  );
}
