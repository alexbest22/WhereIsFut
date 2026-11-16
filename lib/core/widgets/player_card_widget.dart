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
    Widget stat(String label, int value) => Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text('$value', style: type(.072, weight: FontWeight.w700)),
        SizedBox(width: width * .025),
        Text(label, style: type(.06, weight: FontWeight.w400)),
      ],
    );
    final image = AvatarImage(
      bytes: photo,
      fallbackColor: theme.text.withValues(alpha: .24),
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
                      Positioned(
                        top: h * .11,
                        right: width * .03,
                        width: width * .64,
                        height: h * .43,
                        child: theme.special
                            ? ShaderMask(
                                shaderCallback: (r) => const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.white,
                                    Colors.white,
                                    Colors.transparent,
                                  ],
                                  stops: [0, .72, 1],
                                ).createShader(r),
                                blendMode: BlendMode.dstIn,
                                child: image,
                              )
                            : image,
                      ),
                      Positioned(
                        top: h * .12,
                        left: width * .11,
                        child: Column(
                          children: [
                            Text(
                              '$overall',
                              key: ValueKey('card-overall-$uid'),
                              style: type(
                                .18,
                                accent: true,
                                weight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              cardPosition(position),
                              style: type(.075, accent: true),
                            ),
                            SizedBox(height: h * .015),
                            Container(
                              width: width * .11,
                              height: 1.2,
                              color: theme.divider,
                            ),
                            SizedBox(height: h * .015),
                            Icon(
                              Icons.sports_soccer,
                              size: width * .09,
                              color: theme.text,
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        top: h * .54,
                        left: width * .08,
                        right: width * .08,
                        bottom: h * .06,
                        child: Column(
                          children: [
                            if (!theme.special)
                              Container(height: 1.2, color: theme.divider),
                            SizedBox(height: h * .012),
                            Text(
                              (name.isEmpty ? 'Sua carta' : name).toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: type(
                                .093,
                                accent: true,
                                weight: FontWeight.w700,
                              ),
                            ),
                            Container(
                              margin: EdgeInsets.symmetric(
                                horizontal: width * .05,
                                vertical: h * .012,
                              ),
                              height: 1.2,
                              color: theme.divider,
                            ),
                            Expanded(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceEvenly,
                                      children: [
                                        stat('RIT', attributes.rit),
                                        stat('FIN', attributes.fin),
                                        stat('PAS', attributes.pas),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    width: 1.2,
                                    margin: EdgeInsets.symmetric(
                                      vertical: h * .008,
                                    ),
                                    color: theme.divider,
                                  ),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceEvenly,
                                      children: [
                                        stat('DRI', attributes.dri),
                                        stat('DEF', attributes.def),
                                        stat('FIS', attributes.fis),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: h * .01),
                            Text(
                              'WHEREISFUT',
                              style: type(
                                .043,
                                accent: true,
                                weight: FontWeight.w500,
                              ),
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
  _CardBorder(this.theme, {this.glow = false});
  final CardThemeConfig theme;
  final bool glow;
  @override
  void paint(Canvas canvas, Size size) {
    final path = const _ShieldClipper().getClip(size);
    if (glow) {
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
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = (theme.special ? 4.5 : 3.2)
        ..color = theme.border,
    );
    if (theme.special) {
      canvas.save();
      canvas.translate(size.width * .02, size.height * .015);
      canvas.scale(.96, .97);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = theme.secondary,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _CardBorder old) =>
      old.theme.tier != theme.tier || old.glow != glow;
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
