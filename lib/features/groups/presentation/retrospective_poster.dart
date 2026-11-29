import 'package:material_ui/material_ui.dart';

import '../../../core/config/distribution_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/plural.dart';
import '../domain/achievements.dart';
import '../domain/season_retrospective.dart';
import 'achievements_screen.dart';

/// Arte compartilhada da retrospectiva, no formato de stories (9:16).
///
/// Desenhada em 360 × 640 e exportada com densidade 3 (1080 × 1920), como a
/// arte da carta. A escala de fonte do aparelho não muda a imagem.
class RetrospectivePoster extends StatelessWidget {
  const RetrospectivePoster({
    super.key,
    required this.retrospective,
    required this.playerName,
    required this.groupName,
    required this.period,
    this.card,
  });
  final SeasonRetrospective retrospective;
  final String playerName, groupName, period;

  /// Carta atual da pessoa, ao lado do título.
  final Widget? card;

  /// Conquistas citadas pelo nome na arte; as demais viram "e mais N".
  static const maxAchievements = 2;

  /// Uma linha só, para caber na arte com qualquer quantidade.
  static String achievementsSummary(List<AchievementKind> kinds) {
    final named = kinds.take(maxAchievements).map((k) => k.title).join(', ');
    final rest = kinds.length - maxAchievements;
    return rest > 0 ? 'Conquistas: $named e mais $rest' : 'Conquistas: $named';
  }

  static const size = Size(360, 640);

  @override
  Widget build(BuildContext context) {
    final r = retrospective;
    final gain = r.overallGain;
    return MediaQuery.withNoTextScaling(
      child: SizedBox.fromSize(
        size: size,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xff10251c),
                AppColors.background,
                Color(0xff1d1030),
              ],
            ),
          ),
          child: DefaultTextStyle(
            style: const TextStyle(fontFamily: 'Inter', color: AppColors.text),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Brand(),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            const Text(
                              'MINHA RETROSPECTIVA',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 2,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              r.window.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Oswald',
                                fontSize: 30,
                                fontWeight: FontWeight.w600,
                                height: 1.05,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              playerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              groupName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                            Text(
                              period,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (card != null) ...[
                        const SizedBox(width: 12),
                        SizedBox(width: 96, child: card),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _Stat(
                        value: r.games,
                        label: r.games == 1 ? 'partida' : 'partidas',
                      ),
                      const SizedBox(width: 10),
                      _Stat(
                        value: r.wins,
                        label: r.wins == 1 ? 'vitória' : 'vitórias',
                        color: AppColors.primary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _Stat(
                        value: r.goals,
                        label: r.goals == 1 ? 'gol' : 'gols',
                        color: AppColors.magenta,
                      ),
                      const SizedBox(width: 10),
                      _Stat(
                        value: r.position == 'goleiro' ? r.saves : r.assists,
                        label: r.position == 'goleiro'
                            ? (r.saves == 1 ? 'defesa' : 'defesas')
                            : (r.assists == 1 ? 'assistência' : 'assistências'),
                        color: r.position == 'goleiro'
                            ? AppColors.keeper
                            : AppColors.cyan,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _Line(
                    icon: Icons.star_rounded,
                    color: AppColors.keeper,
                    text: r.mvps == 0
                        ? 'Ainda sem título de craque'
                        : '${plural(r.mvps, 'vez', 'vezes')} craque da partida',
                  ),
                  if (r.partner != null)
                    _Line(
                      icon: Icons.handshake_outlined,
                      color: AppColors.cyan,
                      text:
                          'Dupla: ${r.partner!.name} · ${plural(r.partner!.wins, 'vitória', 'vitórias')} juntos',
                    ),
                  if (r.overallStart != null && r.overallEnd != null)
                    _Line(
                      icon: Icons.trending_up_rounded,
                      color: AppColors.primary,
                      text:
                          'Carta: ${r.overallStart} → ${r.overallEnd}${gain != null && gain > 0 ? ' (+$gain)' : ''}',
                    ),
                  if (r.achievements.isNotEmpty)
                    _Line(
                      icon: achievementIcon(r.achievements.first),
                      color: achievementColor(r.achievements.first),
                      text: achievementsSummary(r.achievements),
                    ),
                  const Spacer(),
                  const Center(
                    child: Text(
                      'Organize sua pelada e acompanhe sua evolução',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Center(
                    child: Text(
                      DistributionConfig.siteAddress,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 28,
        height: 28,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.primary,
        ),
        child: const Icon(
          Icons.sports_soccer,
          size: 18,
          color: Color(0xff002411),
        ),
      ),
      const SizedBox(width: 8),
      const Text(
        'WhereIsFut',
        style: TextStyle(
          fontFamily: 'Oswald',
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: .4,
        ),
      ),
    ],
  );
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.value,
    required this.label,
    this.color = AppColors.text,
  });
  final int value;
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: .85),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$value',
            style: TextStyle(
              fontFamily: 'Oswald',
              fontSize: 34,
              fontWeight: FontWeight.w600,
              height: 1.05,
              color: color,
            ),
          ),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      ),
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.color, required this.text});
  final IconData icon;
  final Color color;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
