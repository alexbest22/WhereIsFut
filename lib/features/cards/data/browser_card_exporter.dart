import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:web/web.dart' as web;

import 'card_exporter.dart';

/// Compartilhamento e download da carta no navegador.
CardExporter? browserCardExporter() => BrowserCardExporter();

/// Usa a Web Share API com arquivo quando o navegador a oferece (Android,
/// iPhone, Windows) e o download do PNG nos demais casos.
final class BrowserCardExporter implements CardExporter {
  late final bool _canShare = () {
    final JSObject navigator = web.window.navigator;
    if (!navigator.has('share') || !navigator.has('canShare')) return false;
    try {
      return web.window.navigator.canShare(_data(Uint8List(0)));
    } catch (_) {
      return false;
    }
  }();

  @override
  bool get canShare => _canShare;
  @override
  bool get canDownload => true;

  static web.ShareData _data(Uint8List png) => web.ShareData(
    title: cardShareTitle,
    text: cardShareText,
    files: [
      web.File(
        [png.toJS].toJS,
        cardFileName,
        web.FilePropertyBag(type: 'image/png'),
      ),
    ].toJS,
  );

  @override
  Future<CardExportResult> share(Uint8List png, ui.Rect origin) async {
    if (!_canShare) return download(png);
    try {
      await web.window.navigator.share(_data(png)).toDart;
      return CardExportResult.shared;
    } catch (error) {
      final name = _errorName(error);
      if (name == 'AbortError') return CardExportResult.dismissed;
      // Preparar a imagem demora; o navegador pode considerar que o toque
      // expirou. A imagem já pronta é compartilhada num novo toque.
      if (name == 'NotAllowedError') return CardExportResult.needsTap;
      rethrow;
    }
  }

  /// Nome do `DOMException` recusado pela Web Share API.
  static String _errorName(Object error) {
    try {
      final name = (error as JSObject).getProperty<JSAny?>('name'.toJS);
      if (name.isA<JSString>()) return (name as JSString).toDart;
    } catch (_) {
      // Erro que não veio do navegador.
    }
    return '';
  }

  @override
  Future<CardExportResult> download(Uint8List png) async {
    final url = web.URL.createObjectURL(
      web.Blob([png.toJS].toJS, web.BlobPropertyBag(type: 'image/png')),
    );
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..download = cardFileName
      ..style.display = 'none';
    web.document.body!.append(anchor);
    anchor.click();
    anchor.remove();
    // O navegador precisa da URL até começar o download.
    Timer(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
    return CardExportResult.downloaded;
  }
}
