import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/player_card_widget.dart';
import '../../cards/domain/player_attributes.dart';
import '../../cards/domain/player_career.dart';
import '../domain/live_match_models.dart';

/// Uma carta que subiu de Overall ao fim da partida.
final class CardEvolution {
  const CardEvolution({
    required this.player,
    required this.before,
    required this.after,
  });
  final TeamPlayer player;
  final PlayerCareer before, after;

  int get from => before.attributes.overall(player.position);
  int get to => after.attributes.overall(player.position);
  CardTier get tier => after.attributes.tier(player.position);
  bool get tierUp => before.attributes.tier(player.position) != tier;

  /// Ganhos de XP por atributo, do maior para o menor ("+40 XP FIN").
  List<String> get gains {
    final xpBefore = Map<String, int>.from(before.toMap()['xp'] as Map),
        xpAfter = Map<String, int>.from(after.toMap()['xp'] as Map);
    final list = [
      for (final k in PlayerCareer.keys)
        if (xpAfter[k]! > xpBefore[k]!) (k, xpAfter[k]! - xpBefore[k]!),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final (k, xp) in list) '+$xp XP ${k.toUpperCase()}'];
  }
}

/// Tela cheia na cor de destaque para o momento raro em que as cartas
/// evoluem: uma página por carta, com o Overall contando até o valor novo.
class CardEvolutionScreen extends StatefulWidget {
  const CardEvolutionScreen({super.key, required this.entries});
  final List<CardEvolution> entries;

  @override
  State<CardEvolutionScreen> createState() => _CardEvolutionScreenState();
}

/// Texto e ícones sobre o verde de destaque.
const _ink = Color(0xff002411);

class _CardEvolutionScreenState extends State<CardEvolutionScreen> {
  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_page >= widget.entries.length - 1) {
      Navigator.of(context).pop();
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(_page + 1);
    } else {
      _pages.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.entries.length;
    final last = _page >= total - 1;
    return Scaffold(
      backgroundColor: AppColors.primary,
      body: SafeArea(
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: _ink),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                    child: Row(
                      children: [
                        IconButton(
                          key: const Key('evolution-close'),
                          tooltip: 'Fechar',
                          color: _ink,
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close),
                        ),
                        Expanded(
                          child: Text(
                            total == 1
                                ? '1 carta'
                                : '${_page + 1} de $total cartas',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ),
                  Text(
                    total == 1 ? 'A carta evoluiu!' : 'As cartas evoluíram!',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(color: _ink, fontWeight: FontWeight.w800),
                  ),
                  Expanded(
                    child: PageView(
                      controller: _pages,
                      onPageChanged: (page) => setState(() => _page = page),
                      children: [
                        for (final entry in widget.entries)
                          _EvolutionPage(entry: entry),
                      ],
                    ),
                  ),
                  if (total > 1)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: ExcludeSemantics(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (var i = 0; i < total; i++)
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                                width: i == _page ? 18 : 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(3),
                                  color: i == _page
                                      ? _ink
                                      : _ink.withValues(alpha: .3),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                    child: FilledButton(
                      key: Key(last ? 'evolution-done' : 'evolution-next'),
                      onPressed: _next,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        backgroundColor: AppColors.background,
                        foregroundColor: AppColors.text,
                      ),
                      child: Text(
                        last ? 'Ver resumo da partida' : 'Próxima carta',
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

class _EvolutionPage extends StatelessWidget {
  const _EvolutionPage({required this.entry});
  final CardEvolution entry;

  @override
  Widget build(BuildContext context) {
    final p = entry.player;
    final animate = !MediaQuery.disableAnimationsOf(context);
    return SingleChildScrollView(
      key: Key('evolution-${p.uid}'),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                colors: [
                  Colors.white.withValues(alpha: .55),
                  Colors.white.withValues(alpha: .12),
                  Colors.white.withValues(alpha: 0),
                ],
                stops: const [0, .45, .72],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: PlayerCardWidget(
                uid: p.uid,
                name: p.name,
                position: p.position,
                attributes: entry.after.attributes,
                width: 190,
              ),
            ),
          ),
          Text(
            p.name,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          if (entry.tierUp) ...[
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                child: Text(
                  'Subiu para ${tierLabel(entry.tier)}!',
                  style: const TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
          ],
          Semantics(
            label: 'Overall de ${entry.from} para ${entry.to}',
            excludeSemantics: true,
            child: TweenAnimationBuilder<double>(
              tween: Tween(
                begin: entry.from.toDouble(),
                end: entry.to.toDouble(),
              ),
              duration: animate
                  ? const Duration(milliseconds: 700)
                  : Duration.zero,
              curve: Curves.easeOutCubic,
              builder: (_, value, _) => Text(
                '${entry.from} → ${value.round()}',
                style: const TextStyle(
                  fontFamily: 'Oswald',
                  fontSize: 44,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                  height: 1.1,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final gain in entry.gains)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: _ink.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Text(
                      gain,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
