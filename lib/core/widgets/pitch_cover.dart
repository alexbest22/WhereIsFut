import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Capa desenhada de um grupo: marcações de campo sobre um degradê. Os grupos
/// não têm foto; a tonalidade varia pelo identificador para diferenciar os
/// cards sem depender de imagem.
class PitchCover extends StatelessWidget {
  const PitchCover({super.key, required this.seed, this.height = 120});
  final String seed;
  final double height;

  /// Gramado, mar, noite e entardecer: tons médios o bastante para a capa se
  /// destacar do fundo do card.
  static const _tones = [
    Color(0xff13603f),
    Color(0xff0f5566),
    Color(0xff27467a),
    Color(0xff503a80),
  ];

  @override
  Widget build(BuildContext context) {
    final tone =
        _tones[seed.codeUnits.fold(0, (a, b) => a + b) % _tones.length];
    // Largura explícita: dentro de um Stack a capa recebe largura livre e,
    // sem isso, encolheria até zero.
    return SizedBox(
      width: double.infinity,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [tone, Color.lerp(tone, AppColors.background, .6)!],
          ),
        ),
        child: const CustomPaint(painter: _PitchLines()),
      ),
    );
  }
}

class _PitchLines extends CustomPainter {
  const _PitchLines();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = Colors.white.withValues(alpha: .2);
    final w = size.width, h = size.height;
    final field = Rect.fromLTWH(16, 14, w - 32, h * 1.25);
    canvas.drawRect(field, p);
    canvas.drawLine(Offset(w / 2, field.top), Offset(w / 2, field.bottom), p);
    canvas.drawCircle(Offset(w / 2, field.center.dy), h * .24, p);
    final box = Size(w * .15, h * .5);
    canvas.drawRect(
      Rect.fromLTWH(
        field.left,
        field.center.dy - box.height / 2,
        box.width,
        box.height,
      ),
      p,
    );
    canvas.drawRect(
      Rect.fromLTWH(
        field.right - box.width,
        field.center.dy - box.height / 2,
        box.width,
        box.height,
      ),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant _PitchLines old) => false;
}
