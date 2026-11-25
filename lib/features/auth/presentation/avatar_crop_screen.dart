import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/decimal.dart';
import '../domain/avatar.dart';

/// Recorte quadrado da foto, feito em Flutter. Usado na web, onde não existe
/// o editor nativo do Android. Devolve um PNG de 512 × 512 px ainda sem
/// compressão; o seletor converte para JPEG de até 64 KB.
class AvatarCropScreen extends StatefulWidget {
  const AvatarCropScreen({super.key, required this.image});
  final ui.Image image;

  /// Decodifica a foto escolhida e abre o recorte. Retorna `null` se o
  /// usuário cancelar.
  static Future<Uint8List?> open(BuildContext context, Uint8List bytes) async {
    if (bytes.length > 32 * 1024 * 1024) {
      throw const FormatException('Escolha uma foto menor.');
    }
    final ui.Image image;
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        image = (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    } catch (_) {
      throw const FormatException(
        'Não foi possível abrir esta imagem. Escolha uma foto JPEG ou PNG.',
      );
    }
    if (!context.mounted) {
      image.dispose();
      return null;
    }
    final route = MaterialPageRoute<Uint8List>(
      fullscreenDialog: true,
      builder: (_) => AvatarCropScreen(image: image),
    );
    // A animação de saída ainda desenha a imagem depois do pop; liberar antes
    // dispara "This image has been disposed" ao reconstruir a rota.
    unawaited(route.completed.whenComplete(image.dispose));
    return Navigator.of(context).push(route);
  }

  /// Área da imagem original visível no quadro de recorte.
  static Rect sourceRect({
    required Size image,
    required double viewport,
    required Matrix4 transform,
  }) {
    final cover = viewport / math.min(image.width, image.height);
    final scale = transform.getMaxScaleOnAxis();
    final translation = transform.getTranslation();
    final side = viewport / scale / cover;
    final left = (-translation.x / scale / cover).clamp(
      0.0,
      image.width - side,
    );
    final top = (-translation.y / scale / cover).clamp(
      0.0,
      image.height - side,
    );
    return Rect.fromLTWH(left, top, side, side);
  }

  /// Desenha a área escolhida em 512 × 512 px.
  static Future<Uint8List> crop(ui.Image image, Rect source) async {
    final recorder = ui.PictureRecorder();
    const edge = AvatarLimits.edge;
    Canvas(recorder).drawImageRect(
      image,
      source,
      const Rect.fromLTWH(0, 0, edge * 1.0, edge * 1.0),
      Paint()..filterQuality = FilterQuality.high,
    );
    final picture = recorder.endRecording();
    final output = await picture.toImage(edge, edge);
    picture.dispose();
    try {
      final data = await output.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) {
        throw const FormatException('Não foi possível processar a foto.');
      }
      return data.buffer.asUint8List();
    } finally {
      output.dispose();
    }
  }

  @override
  State<AvatarCropScreen> createState() => _AvatarCropScreenState();
}

class _AvatarCropScreenState extends State<AvatarCropScreen> {
  static const _maxZoom = 5.0;
  final _transform = TransformationController();
  double _viewport = 0, _zoom = 1;
  bool _busy = false;
  String? _error;

  Size get _imageSize =>
      Size(widget.image.width.toDouble(), widget.image.height.toDouble());
  double get _cover =>
      _viewport / math.min(_imageSize.width, _imageSize.height);

  @override
  void initState() {
    super.initState();
    _transform.addListener(_syncZoom);
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _syncZoom() {
    final zoom = _transform.value.getMaxScaleOnAxis().clamp(1.0, _maxZoom);
    if ((zoom - _zoom).abs() > 0.001) setState(() => _zoom = zoom);
  }

  /// Centraliza a foto ao abrir ou quando o quadro muda de tamanho.
  void _reset(double viewport) {
    _viewport = viewport;
    // Evita o setState do listener durante o build.
    _zoom = 1;
    final width = _imageSize.width * _cover,
        height = _imageSize.height * _cover;
    _transform.value = Matrix4.translationValues(
      (viewport - width) / 2,
      (viewport - height) / 2,
      0,
    );
  }

  /// Aproxima mantendo o centro do quadro e sem deixar sobra fora da foto.
  void _setZoom(double zoom) {
    final current = _transform.value;
    final scale = current.getMaxScaleOnAxis();
    final t = current.getTranslation();
    final center = _viewport / 2;
    final focusX = (center - t.x) / scale, focusY = (center - t.y) / scale;
    final width = _imageSize.width * _cover * zoom,
        height = _imageSize.height * _cover * zoom;
    final x = (center - focusX * zoom).clamp(_viewport - width, 0.0);
    final y = (center - focusY * zoom).clamp(_viewport - height, 0.0);
    _transform.value = Matrix4.identity()
      ..translateByDouble(x, y, 0, 1)
      ..scaleByDouble(zoom, zoom, 1, 1);
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final png = await AvatarCropScreen.crop(
        widget.image,
        AvatarCropScreen.sourceRect(
          image: _imageSize,
          viewport: _viewport,
          transform: _transform.value,
        ),
      );
      if (mounted) Navigator.of(context).pop(png);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorMessage(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ajustar foto'),
        leading: IconButton(
          tooltip: 'Cancelar',
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close),
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Quadro quadrado que cabe na tela, com espaço para os controles.
            final viewport = math
                .min(
                  math.min(constraints.maxWidth - 32, 420.0),
                  constraints.maxHeight - 220,
                )
                .clamp(160.0, 420.0)
                .floorToDouble();
            if (viewport != _viewport) _reset(viewport);
            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Center(
                    child: SizedBox.square(
                      dimension: viewport,
                      child: ClipRect(
                        child: Stack(
                          children: [
                            Semantics(
                              label: 'Área de recorte da foto',
                              child: InteractiveViewer(
                                key: const Key('avatar-crop-area'),
                                transformationController: _transform,
                                constrained: false,
                                minScale: 1,
                                maxScale: _maxZoom,
                                boundaryMargin: EdgeInsets.zero,
                                child: SizedBox(
                                  width: _imageSize.width * _cover,
                                  height: _imageSize.height * _cover,
                                  child: RawImage(
                                    image: widget.image,
                                    fit: BoxFit.fill,
                                    filterQuality: FilterQuality.medium,
                                  ),
                                ),
                              ),
                            ),
                            const Positioned.fill(
                              child: IgnorePointer(
                                child: CustomPaint(painter: _CropGuide()),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Arraste a foto para posicionar e use o controle para aproximar.',
                    textAlign: TextAlign.center,
                  ),
                  Row(
                    children: [
                      const Icon(Icons.zoom_out),
                      Expanded(
                        child: Slider(
                          key: const Key('avatar-crop-zoom'),
                          value: _zoom,
                          min: 1,
                          max: _maxZoom,
                          label: 'Aproximação',
                          semanticFormatterCallback: (value) =>
                              'Aproximação ${decimal(value, 1)} vezes',
                          onChanged: _busy ? null : _setZoom,
                        ),
                      ),
                      const Icon(Icons.zoom_in),
                    ],
                  ),
                  if (_error != null) InlineError(_error!),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: const Text('Cancelar'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          key: const Key('avatar-crop-confirm'),
                          onPressed: _busy ? null : _confirm,
                          child: Text(_busy ? 'Preparando...' : 'Usar foto'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Escurece os cantos e marca o círculo que aparece na carta.
class _CropGuide extends CustomPainter {
  const _CropGuide();
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(rect),
        Path()..addOval(rect.deflate(1)),
      ),
      Paint()..color = AppColors.background.withValues(alpha: 0.55),
    );
    canvas.drawOval(
      rect.deflate(1),
      Paint()
        ..color = AppColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _CropGuide oldDelegate) => false;
}
