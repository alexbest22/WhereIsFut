import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/config/distribution_config.dart';

import 'browser_card_exporter_stub.dart'
    if (dart.library.js_interop) 'browser_card_exporter.dart';

const cardFileName = 'minha-carta-whereisfut.png';
const cardShareTitle = 'Minha carta WhereIsFut';

/// Legenda enviada junto com a imagem (WhatsApp, Instagram etc.), para quem
/// recebe saber de onde a carta vem e onde montar a sua.
const cardShareText =
    'Minha carta no WhereIsFut. Monte a sua e organize sua pelada: '
    '${DistributionConfig.siteUrl}';

/// Nome do arquivo, título e legenda de uma imagem compartilhada.
final class ShareImage {
  const ShareImage({
    required this.fileName,
    required this.title,
    required this.text,
  });

  /// A carta do jogador, em "Minha carta".
  static const card = ShareImage(
    fileName: cardFileName,
    title: cardShareTitle,
    text: cardShareText,
  );

  final String fileName, title, text;
}

enum CardExportResult {
  /// A folha de compartilhamento foi aberta e concluída.
  shared,

  /// A imagem foi baixada pelo navegador.
  downloaded,

  /// O usuário fechou a folha de compartilhamento.
  dismissed,

  /// O navegador exige um novo toque para compartilhar a imagem já pronta.
  needsTap,
}

abstract interface class CardExporter {
  /// Se o compartilhamento de arquivos está disponível. No navegador depende
  /// do suporte à Web Share API com arquivos.
  bool get canShare;

  /// Se a imagem pode ser baixada como arquivo (somente na web).
  bool get canDownload;
  Future<CardExportResult> share(
    Uint8List png,
    ui.Rect origin, {
    ShareImage image = ShareImage.card,
  });
  Future<CardExportResult> download(
    Uint8List png, {
    ShareImage image = ShareImage.card,
  });
}

final cardExporterProvider = Provider<CardExporter>(
  (ref) => browserCardExporter() ?? NativeCardExporter(),
);

final class NativeCardExporter implements CardExporter {
  @override
  bool get canShare => true;
  @override
  bool get canDownload => false;
  @override
  Future<CardExportResult> share(
    Uint8List png,
    ui.Rect origin, {
    ShareImage image = ShareImage.card,
  }) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(png, mimeType: 'image/png')],
        fileNameOverrides: [image.fileName],
        title: image.title,
        text: image.text,
        sharePositionOrigin: origin,
      ),
    );
    return result.status == ShareResultStatus.dismissed
        ? CardExportResult.dismissed
        : CardExportResult.shared;
  }

  @override
  Future<CardExportResult> download(
    Uint8List png, {
    ShareImage image = ShareImage.card,
  }) => throw UnsupportedError('Use o compartilhamento para salvar a imagem.');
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
    if (bytes == null) throw StateError('Não foi possível exportar a imagem.');
    return bytes.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
