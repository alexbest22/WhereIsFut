import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/distribution_config.dart';
import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/decimal.dart';
import '../../../core/utils/group_time.dart';
import '../../../core/utils/operation_id.dart';
import '../../../core/utils/plural.dart';
import '../../groups/presentation/group_providers.dart';
import '../domain/live_match_models.dart';
import '../domain/team_rotation.dart';
import '../domain/teammate_history.dart';
import '../domain/whatsapp_message.dart';
import 'live_providers.dart';
import 'live_match_screen.dart';
import 'match_providers.dart';
import 'share_message_button.dart';

class TeamsScreen extends ConsumerStatefulWidget {
  const TeamsScreen({
    super.key,
    required this.uid,
    required this.groupId,
    required this.matchId,
    required this.canManage,
  });
  final String uid, groupId, matchId;
  final bool canManage;
  @override
  ConsumerState<TeamsScreen> createState() => _TeamsScreenState();
}

class _TeamsScreenState extends ConsumerState<TeamsScreen> {
  bool _busy = false, _ratingsChanged = false, _separateTeammates = true;
  int _teamCount = 2;
  int? _playersPerTeam;
  String? _error, _drawOperation, _startOperation;
  LiveMatchKey get _key => (widget.uid, widget.groupId, widget.matchId);
  Future<void> _draw() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    _drawOperation ??= createOperationId();
    try {
      await ref
          .read(liveRepositoryProvider(widget.uid))
          .prepareTeams(
            widget.groupId,
            widget.matchId,
            operationId: _drawOperation!,
            teamCount: _teamCount,
            playersPerTeam: _playersPerTeam,
            separateTeammates: _separateTeammates,
          );
      _drawOperation = null;
      _ratingsChanged = false;
      ref.invalidate(teamDrawProvider(_key));
    } catch (e) {
      if (e is StateError || e is ArgumentError) _drawOperation = null;
      if (mounted) _error = errorMessage(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start(TeamDraw draw) async {
    final rotating = draw.teamIds.length >= 3;
    var rule = TieRule.saemAmbos;
    final yes = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Iniciar Fut?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Os times e a lista de presença serão fechados. Você será responsável pelo cronômetro e pelos lances desta súmula.',
                ),
                if (rotating) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Rodízio "quem ganha fica"',
                    style: Theme.of(c).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Times A e B começam em quadra; ${draw.teamIds.skip(2).map((t) => 'Time $t').join(', ')} aguarda${draw.teamIds.length > 3 ? 'm' : ''} na fila. Quem vence fica e o perdedor vai para o fim da fila. Em caso de empate:',
                  ),
                  for (final option in TieRule.values)
                    ListTile(
                      key: Key('tie-rule-${option.id}'),
                      contentPadding: EdgeInsets.zero,
                      selected: rule == option,
                      leading: Icon(
                        rule == option
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                      ),
                      title: Text(option.label),
                      subtitle: Text(option.description),
                      onTap: () => set(() => rule = option),
                    ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Voltar'),
            ),
            FilledButton(
              key: const Key('live-start-confirm'),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Iniciar Fut'),
            ),
          ],
        ),
      ),
    );
    if (yes != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    _startOperation ??= createOperationId();
    try {
      await ref
          .read(liveRepositoryProvider(widget.uid))
          .start(
            widget.groupId,
            widget.matchId,
            operationId: _startOperation!,
            tieRule: rotating ? rule : null,
          );
      if (mounted) {
        await Navigator.of(context).pushReplacement<void, void>(
          MaterialPageRoute(
            builder: (_) => LiveMatchScreen(
              uid: widget.uid,
              groupId: widget.groupId,
              matchId: widget.matchId,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) _error = errorMessage(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _strength(TeamPlayer p) async {
    final text = TextEditingController(
      text: (p.strengthOverride ?? p.overall).toString(),
    );
    int? value;
    bool accepted = false;
    String? invalid;
    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text('Nível de ${p.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Ajuste somente a força usada neste grupo. Os atributos da carta permanecem oficiais.',
              ),
              TextField(
                key: const Key('team-strength-input'),
                controller: text,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Força entre 50 e 99',
                  errorText: invalid,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                accepted = true;
                value = null;
                Navigator.pop(c);
              },
              child: const Text('Usar carta'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final parsed = int.tryParse(text.text);
                if (parsed == null || parsed < 50 || parsed > 99) {
                  set(() => invalid = 'Informe um número entre 50 e 99.');
                  return;
                }
                accepted = true;
                value = parsed;
                Navigator.pop(c);
              },
              child: const Text('Salvar nível'),
            ),
          ],
        ),
      ),
    );
    text.dispose();
    if (!accepted || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(liveRepositoryProvider(widget.uid))
          .setStrength(widget.groupId, p.uid, value);
      _ratingsChanged = true;
      _drawOperation = null;
    } catch (e) {
      _error = errorMessage(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _team(
    TeamDraw draw,
    String id,
    bool editable,
    Map<String, Uint8List> photos,
  ) {
    final players = draw.team(id);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('TIME $id', style: Theme.of(context).textTheme.headlineSmall),
            Text(
              'Força total ${draw.totalStrength(id)} · média ${decimal(draw.average(id), 1)} · ${plural(players.length, 'jogador', 'jogadores')}',
            ),
            const SizedBox(height: 8),
            ...players.map(
              (p) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _StrengthAvatar(
                  strength: p.strength,
                  photo: photos[p.uid],
                ),
                title: Text(p.name),
                subtitle: Text(
                  '${p.position.toUpperCase()} · Carta ${p.overall}${p.strengthOverride == null ? '' : ' · nível ajustado'}',
                ),
                trailing: editable
                    ? IconButton(
                        tooltip: 'Ajustar nível para o sorteio',
                        onPressed: _busy ? null : () => _strength(p),
                        icon: const Icon(Icons.tune),
                      )
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Times no formato do WhatsApp, na mesma ordem da tela.
  String _teamsMessage(TeamDraw draw) {
    final group = ref
        .read(groupDetailsProvider((widget.uid, widget.groupId)))
        .asData
        ?.value;
    final match = ref.read(matchProvider(_key)).asData?.value;
    return teamsMessage(
      groupName: group?.name ?? 'Pelada',
      when: match == null || group == null
          ? ''
          : groupDateTime(match.startsAt, group.timeZone),
      teams: {
        for (final id in draw.teamIds)
          id: [
            for (final p in draw.team(id)) (name: p.name, position: p.position),
          ],
      },
      averages: {
        for (final id in draw.teamIds) id: decimal(draw.average(id), 1),
      },
      siteUrl: DistributionConfig.siteUrl,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Nome, data e fuso do grupo entram nos times compartilhados.
    ref.watch(groupDetailsProvider((widget.uid, widget.groupId)));
    ref.watch(matchProvider(_key));
    final state = ref.watch(liveStateProvider(_key));
    return FormPage(
      title: 'Times da partida',
      child: state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Column(
          children: [
            InlineError(errorMessage(e)),
            TextButton(
              onPressed: () => ref.invalidate(liveStateProvider(_key)),
              child: const Text('Tentar novamente'),
            ),
          ],
        ),
        data: (s) {
          final open = s.status == 'aberta';
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                open ? 'Equilíbrio antes da bola rolar' : 'Times fechados',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              const Text(
                'O sorteio minimiza a diferença de força total, distribui goleiros e considera posições. Jogadores novos começam com carta 60; o responsável pode calibrar o nível usado no grupo.',
              ),
              const SizedBox(height: 16),
              if (widget.canManage && open) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Quantidade de equipes',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final count in [2, 3, 4, 5, 6])
                              ChoiceChip(
                                key: Key('teams-count-$count'),
                                label: Text('$count equipes'),
                                selected:
                                    _playersPerTeam == null &&
                                    _teamCount == count,
                                onSelected: _busy
                                    ? null
                                    : (_) => setState(() {
                                        _teamCount = count;
                                        _playersPerTeam = null;
                                        _drawOperation = null;
                                      }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Jogadores por time',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              key: const Key('teams-size-auto'),
                              label: const Text('Automático'),
                              selected: _playersPerTeam == null,
                              onSelected: _busy
                                  ? null
                                  : (_) => setState(() {
                                      _playersPerTeam = null;
                                      _drawOperation = null;
                                    }),
                            ),
                            for (final size in [2, 3, 4, 5, 6, 7, 8])
                              ChoiceChip(
                                key: Key('teams-size-$size'),
                                label: Text('$size por time'),
                                selected: _playersPerTeam == size,
                                onSelected: _busy
                                    ? null
                                    : (_) => setState(() {
                                        _playersPerTeam = size;
                                        _drawOperation = null;
                                      }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SwitchListTile(
                          key: const Key('teams-separate-teammates'),
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Separar panelinhas'),
                          subtitle: const Text(
                            'Evita repetir no mesmo time quem jogou junto nas '
                            'últimas ${TeammateHistory.recentMatches} partidas, '
                            'aceitando até 1 ponto de força a mais por jogador.',
                          ),
                          value: _separateTeammates,
                          onChanged: _busy
                              ? null
                              : (value) => setState(() {
                                  _separateTeammates = value;
                                  _drawOperation = null;
                                }),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('teams-draw'),
                  onPressed: _busy ? null : _draw,
                  icon: const Icon(Icons.shuffle),
                  label: Text(
                    _busy ? 'Preparando times...' : 'Sortear times balanceados',
                  ),
                ),
              ],
              if (_error != null) InlineError(_error!),
              ref
                  .watch(teamDrawProvider(_key))
                  .when(
                    loading: () => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (e, _) => InlineError(errorMessage(e)),
                    data: (draw) {
                      if (draw == null) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Text(
                            'O responsável ainda não publicou os times.',
                          ),
                        );
                      }
                      final stale = draw.rosterVersion != s.rosterVersion;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 16),
                          if (stale || _ratingsChanged)
                            const InlineError(
                              'As presenças ou os níveis mudaram. Sorteie novamente antes de iniciar.',
                            ),
                          Text(
                            'Formato: ${draw.teamIds.length} equipes${draw.playersPerTeam != null ? ' · até ${draw.playersPerTeam} jogadores por time' : ''}',
                            key: const Key('teams-format-summary'),
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Diferença de força total: ${draw.difference.toStringAsFixed(0)}',
                            key: const Key('teams-difference'),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (draw.normalizedDifference > 5)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                'Esta é a menor diferença possível com estas notas e goleiros. Confira os níveis ou reúna mais jogadores para melhorar o equilíbrio.',
                              ),
                            ),
                          if (draw.hasUnevenTeams)
                            Text(
                              draw.teamIds.length == 2
                                  ? 'Há um número ímpar de jogadores: um time ficará com uma pessoa a mais.'
                                  : 'Total não divisível igualmente: a diferença máxima entre equipes é de 1 jogador.',
                            ),
                          for (final id in draw.teamIds)
                            _team(
                              draw,
                              id,
                              widget.canManage && open,
                              ref
                                      .watch(
                                        groupPhotosProvider((
                                          widget.uid,
                                          widget.groupId,
                                          (draw.players
                                                  .map((p) => p.uid)
                                                  .toList()
                                                ..sort())
                                              .join(','),
                                        )),
                                      )
                                      .asData
                                      ?.value ??
                                  const {},
                            ),
                          if (!stale && !_ratingsChanged) ...[
                            const SizedBox(height: 12),
                            ShareMessageButton(
                              key: const Key('teams-share'),
                              label: 'Compartilhar times',
                              subject: 'Times da pelada',
                              message: () => _teamsMessage(draw),
                            ),
                          ],
                          const SizedBox(height: 16),
                          if (open && widget.canManage)
                            FilledButton.icon(
                              key: const Key('teams-start'),
                              onPressed: _busy || stale || _ratingsChanged
                                  ? null
                                  : () => _start(draw),
                              icon: const Icon(Icons.play_arrow),
                              label: const Text('Iniciar Fut'),
                            ),
                          if (!open)
                            FilledButton(
                              key: const Key('teams-live'),
                              onPressed: () =>
                                  Navigator.of(context)
                                      .pushReplacement<void, void>(
                                        MaterialPageRoute(
                                          builder: (_) => LiveMatchScreen(
                                            uid: widget.uid,
                                            groupId: widget.groupId,
                                            matchId: widget.matchId,
                                          ),
                                        ),
                                      ),
                              child: Text(
                                s.status == 'finalizada'
                                    ? 'Ver súmula, evolução e craque'
                                    : 'Acompanhar partida',
                              ),
                            ),
                        ],
                      );
                    },
                  ),
            ],
          );
        },
      ),
    );
  }
}

/// Bolinha do jogador nos times: a foto do perfil, quando a pessoa tem uma
/// visível no grupo, com a força num selo; sem foto, só o número.
class _StrengthAvatar extends StatelessWidget {
  const _StrengthAvatar({required this.strength, this.photo});
  final int strength;
  final Uint8List? photo;

  @override
  Widget build(BuildContext context) {
    final image = photo;
    if (image == null) return CircleAvatar(child: Text('$strength'));
    return SizedBox(
      width: 40,
      height: 40,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: AppColors.surface,
            backgroundImage: ResizeImage(
              MemoryImage(image),
              width: 120,
              height: 120,
            ),
          ),
          Positioned(
            right: -6,
            bottom: -4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.surface, width: 2),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                child: Text(
                  '$strength',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xff002411),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
