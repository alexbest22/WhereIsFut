import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

abstract interface class CardExporter {
  Future<void> share(Uint8List png, ui.Rect origin);
}

final cardExporterProvider = Provider<CardExporter>(
  (ref) => NativeCardExporter(),
);

final class NativeCardExporter implements CardExporter {
  @override
  Future<void> share(Uint8List png, ui.Rect origin) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(png, mimeType: 'image/png')],
        fileNameOverrides: ['minha-carta-whereisfut.png'],
        title: 'Minha carta WhereIsFut',
        sharePositionOrigin: origin,
      ),
    );
  }
}

Future<Uint8List> capturePlayerCard(GlobalKey key) async {
  await WidgetsBinding.instance.endOfFrame;
  final boundary = key.currentContext?.findRenderObject();
  if (boundary is! RenderRepaintBoundary || boundary.debugNeedsPaint) {
    throw StateError('Aguarde a carta terminar de carregar.');
  }
  final image = await boundary.toImage(pixelRatio: 3);
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) throw StateError('Não foi possível exportar a carta.');
    return bytes.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
