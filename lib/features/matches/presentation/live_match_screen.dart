import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/theme/app_colors.dart';
import '../../cards/domain/player_attributes.dart';
import '../../cards/domain/player_career.dart';
import '../domain/live_match_models.dart';
import 'live_match_controller.dart';
import 'live_match_effects.dart';
import 'live_providers.dart';
import 'mvp_vote_section.dart';

String matchClockLabel(int ms) {
  final seconds = ms ~/ 1000, minutes = seconds ~/ 60;
  return minutes >= 60
      ? '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}'
      : '${minutes.toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
}

class LiveMatchScreen extends ConsumerStatefulWidget {
  const LiveMatchScreen({
    super.key,
    required this.uid,
    required this.groupId,
    required this.matchId,
  });
  final String uid, groupId, matchId;
  @override
  ConsumerState<LiveMatchScreen> createState() => _LiveMatchScreenState();
}

class _LiveMatchScreenState extends ConsumerState<LiveMatchScreen>
    with WidgetsBindingObserver {
  bool _active = true, _awake = false, _inputBusy = false, _limitAlarm = false;
  LiveMatchController? _current;
  LiveMatchKey get _key => (widget.uid, widget.groupId, widget.matchId);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    _keepAwake(
      _active &&
          (_current?.clock.running ?? false) &&
          _current?.state?.status == 'em_andamento',
    );
  }

  void _keepAwake(bool desired) {
    if (_awake == desired) return;
    _awake = desired;
    unawaited(
      ref.read(liveEffectsProvider).awake(desired).catchError((Object _) {}),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _act(Future<void> Function() action) async {
    if (_inputBusy) return;
    setState(() => _inputBusy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errorMessage(e))));
      }
    } finally {
      if (mounted) setState(() => _inputBusy = false);
    }
  }

  Future<void> _assist(LiveMatchController c, TeamPlayer p) async {
    final goals = c.availableGoals(p);
    if (goals.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não há gol sem assistência de outro jogador deste time.',
          ),
        ),
      );
      return;
    }
    final names = {for (final p in c.players) p.uid: p.name};
    final id = await showDialog<String>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => SimpleDialog(
        title: const Text('Assistência para qual gol?'),
        children: goals
            .map(
              (g) => SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, g.id),
                child: Text(
                  '${matchClockLabel(g.elapsedMs)} · Gol de ${names[g.playerId] ?? 'jogador'}',
                ),
              ),
            )
            .toList(),
      ),
    );
    if (id != null && mounted) {
      await _act(() => c.add(LiveActionType.assistencia, p, goalId: id));
    }
  }

  Future<void> _finish(LiveMatchController c) async {
    final wasLive = c.state?.status == 'em_andamento';
    if (wasLive) {
      final yes = await showDialog<bool>(
        context: context,
        useRootNavigator: false,
        builder: (ctx) => AlertDialog(
          title: const Text('Encerrar Fut?'),
          content: Text(
            'Placar: ${c.score('A')} × ${c.score('B')}. Os lances serão sincronizados e as estatísticas de todos os participantes serão contabilizadas. A súmula ficará fechada. Com menos de 10 minutos, os atributos não recebem XP.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Conferir lances'),
            ),
            FilledButton(
              key: const Key('live-finish-confirm'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Encerrar Fut'),
            ),
          ],
        ),
      );
      if (yes != true || !mounted) return;
    }
    await c.finish();
    if (!mounted) return;
    if (wasLive && c.state?.status == 'finalizada') {
      unawaited(
        ref.read(liveEffectsProvider).alarm().catchError((Object _) {}),
      );
    }
    final upgraded = c.players.where((p) {
      final r = c.results[p.uid];
      return r != null &&
          r.after.attributes.overall(p.position) >
              r.before.attributes.overall(p.position);
    }).toList();
    if (wasLive && upgraded.isNotEmpty && c.error == null) {
      await showDialog<void>(
        context: context,
        useRootNavigator: false,
        builder: (ctx) => AlertDialog(
          title: const Text('As cartas evoluíram!'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: upgraded.map((p) {
                final r = c.results[p.uid]!;
                final after = r.after.attributes;
                return ListTile(
                  title: Text(p.name),
                  subtitle: Text(
                    'OVR ${r.before.attributes.overall(p.position)} → ${after.overall(p.position)} · ${tierLabel(after.tier(p.position))}',
                  ),
                );
              }).toList(),
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Ver resumo'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _discard(LiveMatchController c) async {
    final yes = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Descartar alterações locais?'),
        content: const Text(
          'Os lances que ainda não chegaram ao servidor serão perdidos neste aparelho. O resultado confirmado será recarregado.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Manter rascunho'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) await _act(c.discardPending);
  }

  Widget _header(LiveMatchController c) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Column(
                  children: [
                    const Text('TIME A'),
                    Text(
                      '${c.score('A')}',
                      key: const Key('live-score-a'),
                      style: const TextStyle(
                        fontFamily: 'Oswald',
                        fontSize: 48,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const Text('×', style: TextStyle(fontSize: 24)),
                Column(
                  children: [
                    const Text('TIME B'),
                    Text(
                      '${c.score('B')}',
                      key: const Key('live-score-b'),
                      style: const TextStyle(
                        fontFamily: 'Oswald',
                        fontSize: 48,
                        color: AppColors.cyan,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (c.teamIds.length > 2) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                alignment: WrapAlignment.center,
                children: [
                  for (final team in c.teamIds.where(
                    (t) => t != 'A' && t != 'B',
                  ))
                    Chip(
                      key: Key('live-score-$team'),
                      label: Text('TIME $team: ${c.score(team)}'),
                    ),
                ],
              ),
            ],
            Text(
              matchClockLabel(c.clock.elapsedMs),
              key: const Key('live-clock'),
              style: const TextStyle(fontFamily: 'Oswald', fontSize: 32),
            ),
            Text(
              c.state?.status == 'finalizada'
                  ? 'Partida encerrada'
                  : c.clock.running
                  ? 'Bola rolando'
                  : 'Cronômetro pausado',
            ),
          ],
        ),
      ),
    );
  }

  Widget _player(LiveMatchController c, TeamPlayer p) {
    final enabled = c.canControl && !c.finishing && !_inputBusy;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(child: Text(p.overall.toString())),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '${cardPosition(p.position)} · ${p.goals} gol(s) · ${p.assists} assist. · ${p.saves} defesa(s)',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (c.state?.status == 'em_andamento')
              Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      key: Key('live-goal-${p.uid}'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: enabled
                          ? () => _act(() => c.add(LiveActionType.gol, p))
                          : null,
                      icon: const Icon(Icons.sports_soccer, size: 16),
                      label: const Text('+Gol'),
                    ),
                  ),
                  Expanded(
                    child: TextButton.icon(
                      key: Key('live-assist-${p.uid}'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: enabled ? () => _assist(c, p) : null,
                      icon: const Icon(
                        Icons.assistant_direction_outlined,
                        size: 16,
                      ),
                      label: const Text('+Assist'),
                    ),
                  ),
                  Expanded(
                    child: TextButton.icon(
                      key: Key('live-save-${p.uid}'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: enabled
                          ? () => _act(() => c.add(LiveActionType.defesa, p))
                          : null,
                      icon: Icon(
                        Icons.shield_outlined,
                        size: 16,
                        color: p.keeper ? const Color(0xffffd166) : null,
                      ),
                      label: const Text('+Defesa'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _summary(LiveMatchController c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Evolução das cartas',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(
          '${c.state!.applied.length} de ${c.players.length} cartas atualizadas',
          key: const Key('live-evolution-count'),
        ),
        if (c.state!.elapsedMs < 600000)
          const Text(
            'As estatísticas contam em qualquer duração. Menos de 10 minutos não concede XP aos atributos.',
          ),
        if (c.canApplyAll && c.state!.applied.length < c.players.length)
          FilledButton(
            key: const Key('live-apply-results'),
            onPressed: c.finishing ? null : () => _finish(c),
            child: Text(
              c.finishing
                  ? 'Atualizando cartas...'
                  : 'Concluir atualização das cartas',
            ),
          ),
        if (!c.canApplyAll &&
            c.players.any((p) => p.uid == widget.uid) &&
            !c.state!.applied.contains(widget.uid))
          FilledButton(
            onPressed: () => _act(c.applyMine),
            child: const Text('Atualizar minha carta'),
          ),
        ...c.players.map((p) {
          final r = c.results[p.uid];
          if (r == null) {
            return ListTile(
              title: Text(p.name),
              subtitle: Text(
                c.state!.applied.contains(p.uid)
                    ? 'Carregando evolução...'
                    : 'Atualização pendente',
              ),
            );
          }
          final old = r.before.attributes.overall(p.position),
              next = r.after.attributes.overall(p.position),
              xpBefore = Map<String, int>.from(r.before.toMap()['xp'] as Map),
              xpAfter = Map<String, int>.from(r.after.toMap()['xp'] as Map);
          final gains = PlayerCareer.keys
              .where((k) => xpAfter[k]! > xpBefore[k]!)
              .map(
                (k) => '+${xpAfter[k]! - xpBefore[k]!} XP ${k.toUpperCase()}',
              )
              .join(' · ');
          return ListTile(
            title: Text(p.name),
            subtitle: Text(
              gains.isEmpty ? 'Sem ganho de XP nesta partida' : gains,
            ),
            trailing: Text(
              '$old → $next',
              style: const TextStyle(fontFamily: 'Oswald', fontSize: 24),
            ),
          );
        }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(liveControllerProvider(_key));
    ref.watch(liveEffectsProvider);
    _current = c;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final finished = c.state?.status == 'finalizada';
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _keepAwake(_active && c.clock.running && !finished);
          if (c.clock.elapsedMs >= maxMatchMs && !_limitAlarm && !finished) {
            _limitAlarm = true;
            unawaited(
              ref.read(liveEffectsProvider).alarm().catchError((Object _) {}),
            );
          }
        });
        return Scaffold(
          appBar: AppBar(
            title: Text(finished ? 'Súmula e evolução' : 'Partida ao vivo'),
            actions: [
              if (c.canControl)
                IconButton(
                  key: const Key('live-finish'),
                  tooltip: 'Encerrar Fut',
                  onPressed: c.finishing ? null : () => _finish(c),
                  icon: const Icon(Icons.flag_outlined),
                ),
            ],
          ),
          body: SafeArea(
            child: c.loading || c.state == null
                ? Column(
                    children: [
                      if (c.error != null) InlineError(c.error!),
                      if (c.error == null)
                        const Center(child: CircularProgressIndicator()),
                      TextButton(
                        onPressed: () =>
                            ref.invalidate(liveControllerProvider(_key)),
                        child: const Text('Tentar novamente'),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      _header(c),
                      if (c.hasPending)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${c.pendingCount} alteração(ões) pendente(s) neste aparelho',
                                  key: const Key('live-pending'),
                                ),
                              ),
                              TextButton(
                                key: const Key('live-sync'),
                                onPressed: c.syncing ? null : c.sync,
                                child: Text(
                                  c.syncing
                                      ? 'Sincronizando...'
                                      : 'Sincronizar',
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (c.canControl)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  key: const Key('live-pause'),
                                  onPressed: c.finishing
                                      ? null
                                      : () => _act(c.toggleClock),
                                  icon: Icon(
                                    c.clock.running
                                        ? Icons.pause
                                        : Icons.play_arrow,
                                  ),
                                  label: Text(
                                    c.clock.running ? 'Pausar' : 'Retomar',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  key: const Key('live-undo'),
                                  onPressed:
                                      c.activeEvents.isEmpty || c.finishing
                                      ? null
                                      : () => _act(c.undo),
                                  icon: const Icon(Icons.undo),
                                  label: const Text('Desfazer'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            if (c.error != null) ...[
                              InlineError(c.error!),
                              if (c.hasPending && !c.syncing)
                                TextButton(
                                  onPressed: () => _discard(c),
                                  child: const Text(
                                    'Descartar alterações locais',
                                  ),
                                ),
                            ],
                            if (!c.canControl && !finished)
                              const Text(
                                'Você está acompanhando a partida. Somente quem iniciou controla esta súmula.',
                              ),
                            if (c.clock.elapsedMs >= maxMatchMs && !finished)
                              const InlineError(
                                'Limite de quatro horas atingido. Confira e encerre a súmula.',
                              ),
                            if (finished) ...[
                              MvpVoteSection(
                                uid: widget.uid,
                                groupId: widget.groupId,
                                matchId: widget.matchId,
                                players: c.players,
                              ),
                              const SizedBox(height: 16),
                              _summary(c),
                            ],
                            for (final team in c.teamIds) ...[
                              const SizedBox(height: 16),
                              Text(
                                'TIME $team',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              ...c.players
                                  .where((p) => p.team == team)
                                  .map((p) => _player(c, p)),
                            ],
                            const SizedBox(height: 24),
                            Text(
                              'Últimos lances',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            ...c.events
                                .where(
                                  (e) => [
                                    LiveActionType.gol,
                                    LiveActionType.assistencia,
                                    LiveActionType.defesa,
                                    LiveActionType.anular,
                                  ].contains(e.type),
                                )
                                .toList()
                                .reversed
                                .take(30)
                                .map((e) {
                                  final name =
                                      c.players
                                          .where((p) => p.uid == e.playerId)
                                          .firstOrNull
                                          ?.name ??
                                      '';
                                  return ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: Icon(
                                      e.type == LiveActionType.gol
                                          ? Icons.sports_soccer
                                          : e.type == LiveActionType.assistencia
                                          ? Icons.assistant_direction_outlined
                                          : e.type == LiveActionType.anular
                                          ? Icons.undo
                                          : Icons.shield_outlined,
                                    ),
                                    title: Text(
                                      e.type == LiveActionType.anular
                                          ? 'Lance desfeito'
                                          : '${e.type.name} · $name',
                                      style: TextStyle(
                                        decoration: e.cancelled
                                            ? TextDecoration.lineThrough
                                            : null,
                                      ),
                                    ),
                                    subtitle: Text(
                                      '${matchClockLabel(e.elapsedMs)}${e.team == null ? '' : ' · Time ${e.team}'}${e.cancelled ? ' · desfeito' : ''}',
                                    ),
                                  );
                                }),
                            if (c.canControl) ...[
                              const SizedBox(height: 24),
                              FilledButton.icon(
                                key: const Key('live-finish-bottom'),
                                onPressed: c.finishing
                                    ? null
                                    : () => _finish(c),
                                icon: const Icon(Icons.flag_outlined),
                                label: Text(
                                  c.finishing
                                      ? 'Encerrando e atualizando cartas...'
                                      : 'Encerrar Fut',
                                ),
                              ),
                            ],
                            const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}
