import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/config/distribution_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/player_card_widget.dart';
import '../domain/player_attributes.dart';
import '../domain/player_career.dart';

/// Arte compartilhada da carta, no formato de stories (9:16).
///
/// Desenhada em 360 × 640 e exportada com densidade 3 (1080 × 1920). Além da
/// carta, mostra a marca, os números da carreira e onde conhecer o app, para
/// quem recebe a imagem saber de onde ela vem.
class CardSharePoster extends StatelessWidget {
  const CardSharePoster({
    super.key,
    required this.uid,
    required this.name,
    required this.position,
    required this.positionLabel,
    required this.attributes,
    this.photo,
    this.career,
  });
  final String uid, name, position, positionLabel;
  final PlayerAttributes attributes;
  final Uint8List? photo;
  final PlayerCareer? career;

  static const size = Size(360, 640);

  @override
  Widget build(BuildContext context) {
    final overall = attributes.overall(position);
    final tier = attributes.tier(position);
    final theme = CardThemeConfig.fromOverall(overall);
    final glow = theme.special ? theme.border : theme.background.first;
    // A arte tem tamanho fixo: a escala de fonte do aparelho não pode mudar a
    // imagem que outras pessoas vão ver.
    return MediaQuery.withNoTextScaling(
      child: SizedBox.fromSize(
        size: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -.2),
              radius: .9,
              colors: [
                Color.lerp(AppColors.background, glow, .22)!,
                AppColors.background,
              ],
            ),
          ),
          child: CustomPaint(
            painter: const _PitchBackdrop(),
            child: DefaultTextStyle(
              style: const TextStyle(
                fontFamily: 'Inter',
                color: AppColors.text,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.primary,
                          ),
                          child: const Icon(
                            Icons.sports_soccer,
                            size: 20,
                            color: Color(0xff002411),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'WhereIsFut',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Oswald',
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                              letterSpacing: .4,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: glow),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            child: Text(
                              tierLabel(tier).toUpperCase(),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.2,
                                color: glow,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    PlayerCardWidget(
                      uid: uid,
                      name: name,
                      position: position,
                      attributes: attributes,
                      photo: photo,
                      width: 196,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$positionLabel · Overall $overall',
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (career != null) _Numbers(career: career!),
                    const Spacer(),
                    const Text(
                      'Monte sua carta e organize sua pelada',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      DistributionConfig.siteAddress,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Partidas, gols, assistências e defesas da carreira, lado a lado.
class _Numbers extends StatelessWidget {
  const _Numbers({required this.career});
  final PlayerCareer career;

  @override
  Widget build(BuildContext context) {
    Widget item(String label, int value) => Expanded(
      child: Column(
        children: [
          Text(
            '$value',
            style: const TextStyle(
              fontFamily: 'Oswald',
              fontSize: 24,
              fontWeight: FontWeight.w600,
              height: 1.1,
            ),
          ),
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: .85),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            item(career.games == 1 ? 'partida' : 'partidas', career.games),
            item(career.goals == 1 ? 'gol' : 'gols', career.goals),
            item(
              career.assists == 1 ? 'assistência' : 'assistências',
              career.assists,
            ),
            item(career.saves == 1 ? 'defesa' : 'defesas', career.saves),
          ],
        ),
      ),
    );
  }
}

/// Marcações de meio de campo atrás da carta: círculo central e linha.
class _PitchBackdrop extends CustomPainter {
  const _PitchBackdrop();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = Colors.white.withValues(alpha: .06);
    final center = Offset(size.width / 2, size.height * .38);
    canvas.drawLine(Offset(0, center.dy), Offset(size.width, center.dy), p);
    canvas.drawCircle(center, size.width * .42, p);
    canvas.drawCircle(center, 3, p..style = PaintingStyle.fill);
  }

  @override
  bool shouldRepaint(covariant _PitchBackdrop old) => false;
}
