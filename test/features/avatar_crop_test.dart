import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/core/theme/app_theme.dart';
import 'package:where_is_fut/features/auth/domain/avatar.dart';
import 'package:where_is_fut/features/auth/presentation/avatar_crop_screen.dart';

const red = Color(0xffff0000),
    blue = Color(0xff0000ff),
    green = Color(0xff00ff00);

/// Foto 300 × 100: terço esquerdo vermelho, centro verde e direito azul.
Future<Uint8List> stripes() async {
  final recorder = ui.PictureRecorder(), canvas = Canvas(recorder);
  for (final (i, color) in [red, green, blue].indexed) {
    canvas.drawRect(
      Rect.fromLTWH(i * 100.0, 0, 100, 100),
      Paint()..color = color,
    );
  }
  final picture = recorder.endRecording(),
      image = await picture.toImage(300, 100);
  try {
    return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
        .asUint8List();
  } finally {
    image.dispose();
    picture.dispose();
  }
}

Future<ui.Image> decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  return (await codec.getNextFrame()).image;
}

Future<Color> pixel(ui.Image image, int x, int y) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final i = (y * image.width + x) * 4;
  return Color.fromARGB(
    data.getUint8(i + 3),
    data.getUint8(i),
    data.getUint8(i + 1),
    data.getUint8(i + 2),
  );
}

void main() {
  test('área visível sem zoom ser o quadrado central da foto', () {
    const image = Size(300, 100), viewport = 200.0;
    // Cobertura: 200 / 100 = 2; foto exibida com 600 × 200, centralizada.
    final rect = AvatarCropScreen.sourceRect(
      image: image,
      viewport: viewport,
      transform: Matrix4.translationValues(-200, 0, 0),
    );
    expect(rect, const Rect.fromLTWH(100, 0, 100, 100));
  });

  test(
    'área visível acompanhar zoom e deslocamento e ficar dentro da foto',
    () {
      const image = Size(300, 100), viewport = 200.0;
      final zoomed = AvatarCropScreen.sourceRect(
        image: image,
        viewport: viewport,
        transform: Matrix4.identity()
          ..translateByDouble(-100, -100, 0, 1)
          ..scaleByDouble(2, 2, 1, 1),
      );
      expect(zoomed, const Rect.fromLTWH(25, 25, 50, 50));
      final outside = AvatarCropScreen.sourceRect(
        image: image,
        viewport: viewport,
        transform: Matrix4.translationValues(500, 0, 0),
      );
      expect(outside.left, 0);
    },
  );

  testWidgets('recortar o centro da foto em 512 px ao confirmar sem ajuste', (
    t,
  ) async {
    final source = (await t.runAsync(stripes))!;
    final image = (await t.runAsync(() => decode(source)))!;
    addTearDown(image.dispose);
    Uint8List? result;
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<Uint8List>(
                MaterialPageRoute(
                  builder: (_) => AvatarCropScreen(image: image),
                ),
              );
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    expect(find.text('Ajustar foto'), findsOneWidget);
    expect(find.byKey(const Key('avatar-crop-zoom')), findsOneWidget);
    await t.tap(find.byKey(const Key('avatar-crop-confirm')));
    for (var i = 0; i < 5 && result == null; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(find.text('Ajustar foto'), findsNothing);
    final png = (await t.runAsync(() => decode(result!)))!;
    addTearDown(png.dispose);
    expect((png.width, png.height), (AvatarLimits.edge, AvatarLimits.edge));
    // Sem ajuste, o recorte é o terço central, verde.
    expect(await t.runAsync(() => pixel(png, 10, 256)), green);
    expect(await t.runAsync(() => pixel(png, 500, 256)), green);
  });

  testWidgets('abrir pelo seletor, confirmar e fechar o recorte sem erro', (
    t,
  ) async {
    final source = (await t.runAsync(stripes))!;
    Uint8List? result;
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await AvatarCropScreen.open(context, source);
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await t.tap(find.text('abrir'));
    for (
      var i = 0;
      i < 10 && find.text('Ajustar foto').evaluate().isEmpty;
      i++
    ) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump();
    }
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('avatar-crop-confirm')));
    for (var i = 0; i < 5 && result == null; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump();
    }
    // Quadros da transição de saída: a rota ainda desenha a imagem. A liberação
    // antecipada só falha no motor web (modo debug), conferido pelo roteiro web.
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 60));
    }
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Ajustar foto'), findsNothing);
    expect(result, isNotNull);
  });

  testWidgets('aproximar pelo controle mantendo o centro e cancelar sem foto', (
    t,
  ) async {
    final image = (await t.runAsync(() async => decode(await stripes())))!;
    addTearDown(image.dispose);
    Uint8List? result = Uint8List(1);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<Uint8List>(
                MaterialPageRoute(
                  builder: (_) => AvatarCropScreen(image: image),
                ),
              );
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    final slider = find.byKey(const Key('avatar-crop-zoom'));
    await t.drag(slider, const Offset(400, 0));
    await t.pumpAndSettle();
    expect(t.widget<Slider>(slider).value, greaterThan(4));
    final viewer = t.widget<InteractiveViewer>(
      find.byKey(const Key('avatar-crop-area')),
    );
    final rect = AvatarCropScreen.sourceRect(
      image: const Size(300, 100),
      viewport: t.getSize(find.byKey(const Key('avatar-crop-area'))).width,
      transform: viewer.transformationController!.value,
    );
    expect(rect.center.dx, closeTo(150, 0.5));
    expect(rect.center.dy, closeTo(50, 0.5));
    expect(rect.width, lessThan(25));
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(result, isNull);
  });

  testWidgets('recortar exatamente a área pedida da foto original', (t) async {
    final image = (await t.runAsync(() async => decode(await stripes())))!;
    addTearDown(image.dispose);
    final png = (await t.runAsync(
      () => AvatarCropScreen.crop(image, const Rect.fromLTWH(200, 0, 100, 100)),
    ))!;
    expect(png.sublist(1, 4), 'PNG'.codeUnits);
    final out = (await t.runAsync(() => decode(png)))!;
    addTearDown(out.dispose);
    expect(await t.runAsync(() => pixel(out, 5, 5)), blue);
    expect(await t.runAsync(() => pixel(out, 506, 506)), blue);
  });
}
