import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/plural.dart';
import '../../../core/widgets/player_card_widget.dart';
import '../../../core/widgets/tabular_digits.dart';
import '../../cards/domain/player_attributes.dart';
import '../../cards/domain/player_career.dart';
import '../domain/live_match_models.dart';
import '../domain/team_rotation.dart';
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

String _teams(Iterable<String> ids) {
  final names = ids.map((t) => 'Time $t').toList();
  if (names.length <= 1) return names.join();
  return '${names.sublist(0, names.length - 1).join(', ')} e ${names.last}';
}

/// Nome do lance como aparece na súmula ("Assistência", não "assistencia").
String liveActionLabel(LiveActionType type) => switch (type) {
  LiveActionType.gol => 'Gol',
  LiveActionType.assistencia => 'Assistência',
  LiveActionType.defesa => 'Defesa',
  LiveActionType.anular => 'Lance desfeito',
  LiveActionType.queda => 'Fim de queda',
  LiveActionType.substituicao => 'Substituição',
  LiveActionType.saida => 'Saída antecipada',
  LiveActionType.iniciar => 'Início',
  LiveActionType.relogio => 'Cronômetro',
  LiveActionType.finalizar => 'Encerramento',
};

/// Explica o que acontece ao encerrar a queda atual.
String roundConsequence(TeamRotation r, {String? penaltyWinner}) {
  final w = r.stayingIndex(penaltyWinner: penaltyWinner);
  if (r.needsPenaltyWinner && w < 0) {
    return 'Empate. Informe quem venceu nos pênaltis.';
  }
  if (w < 0) {
    final line = [...r.queue, ...r.court];
    return 'Empate: os dois times vão para o fim da fila. Entram ${_teams(line.take(2))}.';
  }
  final stay = r.court[w], out = r.court[1 - w];
  final reason = r.tied
      ? (r.tieRule == TieRule.penaltis
            ? ' (vitória nos pênaltis)'
            : ' (empate: fica quem entrou depois, sem somar vitória)')
      : '';
  return 'Time $stay fica em quadra$reason. Time $out vai para o fim da fila e entra o Time ${r.queue.first}.';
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

  /// Libera o apito do navegador. Com o leitor de tela (árvore de
  /// acessibilidade da web), o toque chega como ação semântica e não passa
  /// pelo Listener; por isso as ações da súmula também liberam o som.
  void _unlockSound() => ref.read(liveEffectsProvider).unlock();

  Future<void> _act(Future<void> Function() action) async {
    _unlockSound();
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

  /// Registra um lance e confirma na hora: vibração curta e aviso com
  /// "Desfazer". Na quadra, a lista de lances fica fora da tela e sem esse
  /// retorno não dá para saber se o toque contou.
  Future<void> _record(
    LiveMatchController c,
    LiveActionType type,
    TeamPlayer p, {
    String? goalId,
  }) async {
    final before = c.activeEvents.length;
    await _act(() => c.add(type, p, goalId: goalId));
    if (!mounted) return;
    final active = c.activeEvents;
    // Falha (já avisada por _act) ou toque ignorado: nada a confirmar.
    if (active.length <= before) return;
    final id = active.last.id;
    unawaited(HapticFeedback.lightImpact());
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const Key('live-recorded'),
          duration: const Duration(seconds: 3),
          // Com ação, o SnackBar ficaria parado por padrão; na quadra ele
          // cobriria a lista. O botão Desfazer da tela continua disponível.
          persist: false,
          content: Text(
            '${liveActionLabel(type)} de ${p.name} · Time ${p.team}',
          ),
          action: SnackBarAction(
            label: 'Desfazer',
            onPressed: () {
              // Só desfaz se este ainda for o último lance; o botão
              // "Desfazer" da tela pode já ter anulado outro.
              final last = c.activeEvents.lastOrNull;
              if (mounted && c.canUndo && last?.id == id) {
                unawaited(_act(c.undo));
              }
            },
          ),
        ),
      );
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
      await _record(c, LiveActionType.assistencia, p, goalId: id);
    }
  }

  Future<void> _endRound(LiveMatchController c) async {
    final r = c.rotation;
    if (r == null) return;
    String? penalty;
    final yes = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('Encerrar a ${r.round}ª queda?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Placar: Time ${r.court[0]} ${r.score[0]} × ${r.score[1]} Time ${r.court[1]}',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                if (r.needsPenaltyWinner) ...[
                  const SizedBox(height: 12),
                  const Text('Quem venceu nos pênaltis?'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final t in r.court)
                        ChoiceChip(
                          key: Key('live-penalty-$t'),
                          label: Text('Time $t'),
                          selected: penalty == t,
                          onSelected: (_) => set(() => penalty = t),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  roundConsequence(r, penaltyWinner: penalty),
                  key: const Key('live-round-consequence'),
                ),
                const SizedBox(height: 8),
                const Text(
                  'O fim da queda não pode ser desfeito. Os lances desta queda deixam de poder ser desfeitos.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Voltar'),
            ),
            FilledButton(
              key: const Key('live-end-round-confirm'),
              onPressed: r.needsPenaltyWinner && penalty == null
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: const Text('Encerrar queda'),
            ),
          ],
        ),
      ),
    );
    if (yes == true && mounted) {
      await _act(() => c.endRound(penaltyWinner: penalty));
    }
  }

  Future<void> _playerAction(
    LiveMatchController c,
    TeamPlayer p,
    String action,
  ) async {
    if (action.startsWith('time:')) {
      await _act(() => c.movePlayer(p, action.substring(5)));
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: Text('Registrar saída de ${p.name}?'),
        content: const Text(
          'Gols, assistências e defesas já registrados continuam na súmula. Depois da saída, não é possível registrar novos lances para essa pessoa.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Voltar'),
          ),
          FilledButton(
            key: const Key('live-leave-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Registrar saída'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) await _act(() => c.markLeft(p));
  }

  String _finishSummary(LiveMatchController c) {
    final r = c.rotation;
    if (r == null) return 'Placar: ${c.score('A')} × ${c.score('B')}.';
    final leader = r.leader;
    final pending = r.score[0] + r.score[1] > 0
        ? ' A queda em andamento (${r.score[0]} × ${r.score[1]}) não entra na contagem de vitórias; encerre-a antes se ela valeu.'
        : '';
    return '${leader == null ? 'Sem campeão do dia: não há time com mais quedas vencidas que os demais.' : 'Campeão do dia: Time $leader, com ${plural(r.wins[leader]!, 'queda vencida', 'quedas vencidas')}.'}$pending';
  }

  Future<void> _finish(LiveMatchController c) async {
    _unlockSound();
    final wasLive = c.state?.status == 'em_andamento';
    if (wasLive) {
      final yes = await showDialog<bool>(
        context: context,
        useRootNavigator: false,
        builder: (ctx) => AlertDialog(
          title: const Text('Encerrar Fut?'),
          content: SingleChildScrollView(
            child: Text(
              '${_finishSummary(c)} Os lances serão sincronizados e as estatísticas de todos os participantes serão contabilizadas. A súmula ficará fechada. Com menos de 10 minutos, os atributos não recebem XP.',
            ),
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
    // O aviso do último lance não deve continuar sobre o resumo.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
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
      unawaited(HapticFeedback.mediumImpact());
      await showDialog<void>(
        context: context,
        useRootNavigator: false,
        builder: (ctx) => AlertDialog(
          title: const Text('As cartas evoluíram!'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final p in upgraded)
                  CardEvolutionRow(
                    player: p,
                    before: c.results[p.uid]!.before.attributes,
                    after: c.results[p.uid]!.after.attributes,
                  ),
              ],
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

  Widget _status(LiveMatchController c) => Text(
    c.state?.status == 'finalizada'
        ? 'Partida encerrada'
        : c.clock.running
        ? 'Bola rolando'
        : 'Cronômetro pausado',
  );

  Widget _rotationHeader(LiveMatchController c, TeamRotation r) {
    final finished = c.state?.status == 'finalizada';
    Widget side(int i, Color color) => Expanded(
      child: Column(
        children: [
          Text('TIME ${r.court[i]}', textAlign: TextAlign.center),
          _AnimatedScore(
            r.score[i],
            textKey: Key('live-round-score-$i'),
            style: TextStyle(fontFamily: 'Oswald', fontSize: 40, color: color),
          ),
        ],
      ),
    );
    final wins = [
      for (final t in r.teams.toList()..sort())
        if ((r.wins[t] ?? 0) > 0) '$t ${r.wins[t]}',
    ];
    // Cabeçalho compacto: em 540 × 960 com fonte 1.3 a lista de jogadores
    // precisa continuar visível abaixo dos controles.
    final running = finished
        ? ''
        : (c.clock.running ? ' · bola rolando' : ' · pausado');
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          children: [
            Text(
              finished
                  ? 'Rodízio encerrado após ${plural(r.round - 1, 'queda completa', 'quedas completas')}'
                  : '${r.round}ª QUEDA · ${matchClockLabel((c.clock.elapsedMs - r.roundStartMs).clamp(0, maxMatchMs))}',
              key: const Key('live-round-title'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontFeatures: _tabular),
            ),
            if (!finished)
              Row(
                children: [
                  side(0, AppColors.primary),
                  const Text('×', style: TextStyle(fontSize: 24)),
                  side(1, AppColors.cyan),
                ],
              ),
            if (!finished)
              Text(
                'Próximos: ${r.queue.map((t) => 'Time $t').join(' → ')}',
                key: const Key('live-round-queue'),
                textAlign: TextAlign.center,
              ),
            if (wins.isNotEmpty)
              Text(
                'Quedas vencidas: ${wins.join(' · ')}',
                key: const Key('live-round-wins'),
                textAlign: TextAlign.center,
              ),
            if (finished)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  r.champion == null
                      ? 'Sem campeão do dia (empate em quedas vencidas)'
                      : 'Campeão do dia: Time ${r.champion}',
                  key: const Key('live-champion'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(color: AppColors.primary),
                ),
              ),
            Text(
              'Total ${matchClockLabel(c.clock.elapsedMs)}$running · empate: ${r.tieRule.label.toLowerCase()}',
              key: const Key('live-clock'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(fontFeatures: _tabular),
            ),
            if (finished) _status(c),
          ],
        ),
      ),
    );
  }

  Widget _header(LiveMatchController c) {
    final r = c.rotation;
    if (r != null) return _rotationHeader(c, r);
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
                    _AnimatedScore(
                      c.score('A'),
                      textKey: const Key('live-score-a'),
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
                    _AnimatedScore(
                      c.score('B'),
                      textKey: const Key('live-score-b'),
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
            // Relógio e situação numa linha só, para sobrar espaço para a
            // lista de jogadores em 540 × 960 com fonte 1,3.
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              children: [
                TabularDigits(
                  matchClockLabel(c.clock.elapsedMs),
                  key: const Key('live-clock'),
                  style: const TextStyle(fontFamily: 'Oswald', fontSize: 28),
                ),
                _status(c),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _player(LiveMatchController c, TeamPlayer p) {
    final control = c.canControl && !c.finishing && !_inputBusy;
    final enabled = control && c.canRecord(p);
    final live = c.state?.status == 'em_andamento';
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
                        '${cardPosition(p.position)} · ${plural(p.goals, 'gol', 'gols')} · ${plural(p.assists, 'assistência', 'assistências')} · ${plural(p.saves, 'defesa', 'defesas')}',
                      ),
                      if (p.left)
                        Text(
                          'Saiu da partida',
                          key: Key('live-left-${p.uid}'),
                          style: const TextStyle(color: Color(0xffffd166)),
                        ),
                    ],
                  ),
                ),
                if (live && c.canControl && !p.left)
                  PopupMenuButton<String>(
                    key: Key('live-player-menu-${p.uid}'),
                    tooltip: 'Substituição ou saída de ${p.name}',
                    enabled: control,
                    onSelected: (a) => _playerAction(c, p, a),
                    itemBuilder: (_) => [
                      for (final t in c.teamIds.where((t) => t != p.team))
                        PopupMenuItem(
                          key: Key('live-move-${p.uid}-$t'),
                          value: 'time:$t',
                          child: Text('Trocar para o Time $t'),
                        ),
                      PopupMenuItem(
                        key: Key('live-leave-${p.uid}'),
                        value: 'saida',
                        child: const Text('Registrar saída antecipada'),
                      ),
                    ],
                  ),
              ],
            ),
            if (live && c.canRecord(p))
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
                          ? () => _record(c, LiveActionType.gol, p)
                          : null,
                      icon: const Icon(Icons.sports_soccer, size: 16),
                      label: const _ActionLabel('+Gol'),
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
                      label: const _ActionLabel('+Assist'),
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
                          ? () => _record(c, LiveActionType.defesa, p)
                          : null,
                      icon: Icon(
                        Icons.shield_outlined,
                        size: 16,
                        color: p.keeper ? const Color(0xffffd166) : null,
                      ),
                      label: const _ActionLabel('+Defesa'),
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

  List<String> _teamOrder(LiveMatchController c) {
    final r = c.rotation;
    if (r == null || c.state?.status == 'finalizada') return c.teamIds;
    return r.teams;
  }

  String _teamTitle(LiveMatchController c, String team) {
    final r = c.rotation;
    if (r == null || c.state?.status == 'finalizada') return 'TIME $team';
    if (r.onCourt(team)) return 'TIME $team · em quadra';
    return 'TIME $team · ${r.queue.indexOf(team) + 1}º na fila';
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
        // O toque libera o apito no navegador, que só toca som sozinho
        // depois de um gesto do usuário. No Android não faz nada.
        return Listener(
          onPointerDown: (_) => _unlockSound(),
          onPointerUp: (_) => _unlockSound(),
          child: Scaffold(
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
              // Em telas largas a súmula fica numa coluna central, sem
              // esticar placar, botões e cartões até as bordas.
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: math.max(
                    0,
                    (MediaQuery.sizeOf(context).width - _maxLiveWidth) / 2,
                  ),
                ),
                child: c.loading || c.state == null
                    // Carregando: só o indicador, centralizado. "Tentar
                    // novamente" aparece apenas quando houve erro.
                    ? Center(
                        child: c.error == null
                            ? const CircularProgressIndicator()
                            : Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    InlineError(c.error!),
                                    TextButton(
                                      key: const Key('live-load-retry'),
                                      onPressed: () => ref.invalidate(
                                        liveControllerProvider(_key),
                                      ),
                                      child: const Text('Tentar novamente'),
                                    ),
                                  ],
                                ),
                              ),
                      )
                    : Column(
                        children: [
                          _header(c),
                          if (c.hasPending)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${plural(c.pendingCount, 'alteração pendente', 'alterações pendentes')} neste aparelho',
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
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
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
                                      onPressed: !c.canUndo || c.finishing
                                          ? null
                                          : () => _act(c.undo),
                                      icon: const Icon(Icons.undo),
                                      label: const Text('Desfazer'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (c.canControl && c.rotation != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                              child: SizedBox(
                                width: double.infinity,
                                child: FilledButton.tonalIcon(
                                  key: const Key('live-end-round'),
                                  onPressed: c.finishing || _inputBusy
                                      ? null
                                      : () => _endRound(c),
                                  icon: const Icon(Icons.sports),
                                  label: const Text('Encerrar queda'),
                                ),
                              ),
                            ),
                          Expanded(
                            child: ListView(
                              // Ao encerrar, a súmula vira outra lista, que
                              // começa no topo: votação de craque e evolução
                              // das cartas. Sem a troca, quem encerrou pelo
                              // botão do fim (ou rolou até um jogador) via só
                              // o fim da súmula; vale também para quem
                              // acompanha e recebe o encerramento do servidor.
                              key: ValueKey('live-list-$finished'),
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
                                if (c.clock.elapsedMs >= maxMatchMs &&
                                    !finished)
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
                                for (final team in _teamOrder(c)) ...[
                                  const SizedBox(height: 16),
                                  Text(
                                    _teamTitle(c, team),
                                    key: Key('live-team-title-$team'),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge,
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
                                      (e) => scoreSheetActions.contains(e.type),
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
                                        leading: Icon(switch (e.type) {
                                          LiveActionType.gol =>
                                            Icons.sports_soccer,
                                          LiveActionType.assistencia =>
                                            Icons.assistant_direction_outlined,
                                          LiveActionType.anular => Icons.undo,
                                          LiveActionType.queda => Icons.sports,
                                          LiveActionType.substituicao =>
                                            Icons.swap_horiz,
                                          LiveActionType.saida => Icons.logout,
                                          _ => Icons.shield_outlined,
                                        }),
                                        title: Text(
                                          switch (e.type) {
                                            LiveActionType.anular =>
                                              'Lance desfeito',
                                            LiveActionType.queda =>
                                              e.team == null
                                                  ? 'Fim de queda · saem os dois times'
                                                  : 'Fim de queda · Time ${e.team} fica',
                                            LiveActionType.substituicao =>
                                              'Substituição · $name',
                                            LiveActionType.saida =>
                                              'Saída antecipada · $name',
                                            _ =>
                                              '${liveActionLabel(e.type)} · $name',
                                          },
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
            ),
          ),
        );
      },
    );
  }
}

/// Rótulo dos botões de lance: uma linha só, reduzida quando a fonte ampliada
/// não cabe na largura do botão (ex.: "+Defesa" com escala 1,3).
class _ActionLabel extends StatelessWidget {
  const _ActionLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, maxLines: 1, softWrap: false),
  );
}

const _tabular = [FontFeature.tabularFigures()];

/// Largura máxima da súmula em telas largas (computador e tablet).
const _maxLiveWidth = 560.0;

/// Placar que confirma a mudança: o número novo entra com um leve aumento
/// (de 85% para 100%) e fade, em 180 ms. Com animações desativadas no
/// aparelho, troca na hora.
class _AnimatedScore extends StatelessWidget {
  const _AnimatedScore(
    this.value, {
    required this.textKey,
    required this.style,
  });
  final int value;
  final Key textKey;
  final TextStyle style;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180),
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeOutCubic,
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween<double>(begin: .85, end: 1).animate(animation),
        child: child,
      ),
    ),
    child: KeyedSubtree(
      key: ValueKey(value),
      child: Text('$value', key: textKey, style: style),
    ),
  );
}

/// Uma carta no diálogo "As cartas evoluíram!": a carta nova, o Overall
/// contando do valor antigo até o novo e o destaque quando muda de nível.
/// É um momento raro e de comemoração; com animações desativadas, o valor
/// final aparece direto.
class CardEvolutionRow extends StatelessWidget {
  const CardEvolutionRow({
    super.key,
    required this.player,
    required this.before,
    required this.after,
  });
  final TeamPlayer player;
  final PlayerAttributes before, after;
  @override
  Widget build(BuildContext context) {
    final position = player.position;
    final from = before.overall(position), to = after.overall(position);
    final tier = after.tier(position);
    final tierUp = before.tier(position) != tier;
    final theme = Theme.of(context);
    return Padding(
      key: Key('live-evolution-${player.uid}'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          PlayerCardWidget(
            uid: player.uid,
            name: player.name,
            position: position,
            attributes: after,
            width: 64,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(player.name, style: theme.textTheme.titleMedium),
                Semantics(
                  label: 'Overall de $from para $to',
                  excludeSemantics: true,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: from.toDouble(), end: to.toDouble()),
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 700),
                    curve: Curves.easeOutCubic,
                    builder: (_, value, _) => Text(
                      'OVR $from → ${value.round()}',
                      style: const TextStyle(
                        fontFamily: 'Oswald',
                        fontSize: 22,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
                Text(
                  tierUp ? 'Subiu para ${tierLabel(tier)}!' : tierLabel(tier),
                  style: tierUp
                      ? theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
