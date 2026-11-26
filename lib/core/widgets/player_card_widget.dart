import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../features/cards/domain/player_attributes.dart';
import 'avatar_image.dart';

final class CardThemeConfig {
  const CardThemeConfig(
    this.tier,
    this.background,
    this.border,
    this.text,
    this.secondary,
    this.divider,
  );
  final CardTier tier;
  final List<Color> background;
  final Color border, text, secondary, divider;
  bool get special => tier == CardTier.special;
  factory CardThemeConfig.fromOverall(int overall) =>
      switch (tierForOverall(overall)) {
        CardTier.bronze => const CardThemeConfig(
          CardTier.bronze,
          [Color(0xffe2b49a), Color(0xffc99272), Color(0xffa66e4e)],
          Color(0xfff2cbb5),
          Color(0xff2b180e),
          Color(0xff4a2b1b),
          Color(0x552b180e),
        ),
        CardTier.silver => const CardThemeConfig(
          CardTier.silver,
          [Color(0xffe5e9ec), Color(0xffc5ccd1), Color(0xffa2abb2)],
          Color(0xfff4f7f9),
          Color(0xff1e2429),
          Color(0xff3a434b),
          Color(0x551e2429),
        ),
        CardTier.gold => const CardThemeConfig(
          CardTier.gold,
          [Color(0xfff6e27a), Color(0xffe3c152), Color(0xffc99e2c)],
          Color(0xfffff3b0),
          Color(0xff2b2308),
          Color(0xff4a3d12),
          Color(0x552b2308),
        ),
        CardTier.special => const CardThemeConfig(
          CardTier.special,
          [Color(0xff15192b), Color(0xff0e1324), Color(0xff1a102e)],
          Color(0xff00f5d4),
          Colors.white,
          Color(0xffff2a85),
          Color(0x4d00f5d4),
        ),
      };
}

class PlayerCardWidget extends StatelessWidget {
  const PlayerCardWidget({
    super.key,
    required this.uid,
    required this.name,
    required this.position,
    required this.attributes,
    this.photo,
    this.width = 264,
  });
  final String uid, name, position;
  final PlayerAttributes attributes;
  final Uint8List? photo;
  final double width;
  @override
  Widget build(BuildContext context) {
    final overall = attributes.overall(position),
        theme = CardThemeConfig.fromOverall(overall),
        h = width * 1.48;
    TextStyle type(
      double scale, {
      bool accent = false,
      FontWeight weight = FontWeight.w600,
    }) => TextStyle(
      fontFamily: 'Oswald',
      fontSize: width * scale,
      fontWeight: weight,
      color: accent && theme.special ? theme.secondary : theme.text,
      height: 1.05,
    );
    Widget stat(String label, int value) => Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: type(
              .048,
              weight: FontWeight.w400,
            ).copyWith(color: theme.text.withValues(alpha: .75)),
          ),
          Text('$value', style: type(.075, weight: FontWeight.w700)),
        ],
      ),
    );
    // Foto em faixa diagonal, separada do overall (canto) e do bloco de nome
    // e atributos (base), com filete na cor do nível acompanhando o corte.
    final line = theme.divider;
    final shown = (name.isEmpty ? 'Sua carta' : name).toUpperCase();
    // As duas linhas de atributos encolhem juntas quando faltam alguns pixels
    // (filetes fixos de 1,2 px não acompanham a escala da carta).
    final grid = LayoutBuilder(
      builder: (context, box) => FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: box.maxWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  stat('RIT', attributes.rit),
                  stat('FIN', attributes.fin),
                  stat('PAS', attributes.pas),
                ],
              ),
              SizedBox(height: h * .006),
              Row(
                children: [
                  stat('DRI', attributes.dri),
                  stat('DEF', attributes.def),
                  stat('FIS', attributes.fis),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return MediaQuery.withNoTextScaling(
      child: Semantics(
        container: true,
        label:
            'Carta de $name. ${tierLabel(theme.tier)}. Overall $overall. Posição ${cardPosition(position)}',
        child: SizedBox(
          width: width,
          height: h,
          child: CustomPaint(
            painter: _CardBorder(theme, glow: true),
            child: ClipPath(
              clipper: const _ShieldClipper(),
              child: CustomPaint(
                foregroundPainter: _CardBorder(theme),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: theme.background,
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(painter: _Pattern(theme)),
                      ),
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _CardBorder(theme, inner: true),
                        ),
                      ),
                      Positioned(
                        left: width * .24,
                        top: 0,
                        right: 0,
                        height: h * .56,
                        child: ClipPath(
                          clipper: const _SashClipper(),
                          child: AvatarImage(
                            bytes: photo,
                            fallbackColor: theme.text.withValues(alpha: .24),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _SashLine(
                            theme.special ? theme.secondary : theme.border,
                          ),
                        ),
                      ),
                      Positioned(
                        top: h * .1,
                        left: width * .04,
                        width: width * .2,
                        child: Column(
                          children: [
                            Text(
                              '$overall',
                              key: ValueKey('card-overall-$uid'),
                              style: type(
                                .16,
                                accent: true,
                                weight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              cardPosition(position),
                              style: type(.07, accent: true),
                            ),
                            SizedBox(height: h * .015),
                            Container(
                              width: width * .1,
                              height: 1.2,
                              color: line,
                            ),
                            SizedBox(height: h * .015),
                            Icon(
                              Icons.sports_soccer,
                              size: width * .085,
                              color: theme.text,
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        top: h * .6,
                        left: width * .08,
                        right: width * .08,
                        bottom: h * .095,
                        child: Column(
                          children: [
                            Text(
                              shown,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: type(
                                shown.length <= 14 ? .085 : .065,
                                accent: true,
                                weight: FontWeight.w700,
                              ),
                            ),
                            Container(
                              margin: EdgeInsets.symmetric(
                                horizontal: width * .06,
                                vertical: h * .01,
                              ),
                              height: 1.2,
                              color: line,
                            ),
                            Expanded(child: grid),
                            SizedBox(height: h * .008),
                            Text(
                              'WHEREISFUT',
                              style: type(
                                .043,
                                accent: true,
                                weight: FontWeight.w500,
                              ).copyWith(letterSpacing: width * .006),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Recorte da foto em faixa diagonal, como a faixa de uma camisa: borda
/// esquerda inclinada e base subindo para a direita.
class _SashClipper extends CustomClipper<Path> {
  const _SashClipper();
  @override
  Path getClip(Size s) => Path()
    ..moveTo(s.width * .158, 0)
    ..lineTo(s.width, 0)
    ..lineTo(s.width, s.height * .833)
    ..lineTo(0, s.height)
    ..close();

  @override
  bool shouldReclip(covariant _SashClipper old) => false;
}

/// Filete na cor do nível acompanhando os dois cortes da foto.
class _SashLine extends CustomPainter {
  _SashLine(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) => canvas.drawPath(
    Path()
      ..moveTo(s.width * .36, 0)
      ..lineTo(s.width * .24, s.height * .56)
      ..lineTo(s.width, s.height * .467),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width * .011
      ..strokeJoin = StrokeJoin.miter
      ..color = color,
  );

  @override
  bool shouldRepaint(covariant _SashLine old) => old.color != color;
}

class _ShieldClipper extends CustomClipper<Path> {
  const _ShieldClipper();
  @override
  Path getClip(Size s) {
    final w = s.width, h = s.height;
    return Path()
      ..moveTo(w * .5, 0)
      ..quadraticBezierTo(w * .76, h * .015, w * .94, h * .075)
      ..lineTo(w, h * .11)
      ..lineTo(w, h * .84)
      ..quadraticBezierTo(w * .98, h * .93, w * .62, h * .96)
      ..quadraticBezierTo(w * .53, h * .975, w * .5, h)
      ..quadraticBezierTo(w * .47, h * .975, w * .38, h * .96)
      ..quadraticBezierTo(w * .02, h * .93, 0, h * .84)
      ..lineTo(0, h * .11)
      ..lineTo(w * .06, h * .075)
      ..quadraticBezierTo(w * .24, h * .015, w * .5, 0)
      ..close();
  }

  @override
  bool shouldReclip(covariant _ShieldClipper old) => false;
}

class _CardBorder extends CustomPainter {
  _CardBorder(this.theme, {this.glow = false, this.inner = false});
  final CardThemeConfig theme;

  /// `glow`: sombra e brilho atrás da carta. `inner`: filete recuado, pintado
  /// sob a foto. Sem os dois: filete externo, por cima de tudo.
  final bool glow, inner;
  @override
  void paint(Canvas canvas, Size size) {
    final path = const _ShieldClipper().getClip(size);
    if (inner) {
      canvas.save();
      canvas.translate(size.width * .02, size.height * .015);
      canvas.scale(.96, .97);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = theme.special ? 2 : size.width * .005
          ..color = theme.special
              ? theme.secondary
              : theme.border.withValues(alpha: .7),
      );
      canvas.restore();
      return;
    }
    if (glow) {
      // Sombra suave para a carta se destacar do fundo.
      canvas.drawShadow(path, Colors.black, size.width * .03, false);
      if (theme.special) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..color = theme.border.withValues(alpha: .4)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
        );
      }
      return;
    }
    if (theme.special) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5
          ..color = theme.border,
      );
    } else {
      // Borda metálica: filete externo com brilho e sombra ao longo do
      // escudo, como o reflexo de uma placa.
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * .012
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              theme.border,
              theme.background.last,
              theme.border,
              theme.background.last,
            ],
            stops: const [0, .45, .7, 1],
          ).createShader(Offset.zero & size),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CardBorder old) =>
      old.theme.tier != theme.tier || old.glow != glow || old.inner != inner;
}

class _Pattern extends CustomPainter {
  _Pattern(this.theme);
  final CardThemeConfig theme;
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = theme.text.withValues(alpha: theme.special ? 0.08 : 0.06);
    c.drawCircle(Offset(s.width * .25, s.height * .22), s.width * .22, p);
    c.drawCircle(Offset(s.width * .75, s.height * .3), s.width * .28, p);
  }

  @override
  bool shouldRepaint(covariant _Pattern old) => old.theme.tier != theme.tier;
}
