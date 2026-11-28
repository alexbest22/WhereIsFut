import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../domain/live_match_models.dart';
import '../../reminders/presentation/reminder_providers.dart';
import '../domain/mvp_vote.dart';
import 'mvp_providers.dart';

const mvpGold = Color(0xffffd166);

String mvpVotesLabel(int n) => '$n ${n == 1 ? 'voto' : 'votos'}';

String mvpRemainingLabel(Duration left) {
  final minutes = left.inMinutes;
  if (minutes < 1) return 'menos de 1 minuto';
  if (minutes < 60) return '$minutes ${minutes == 1 ? 'minuto' : 'minutos'}';
  final rest = minutes % 60;
  return '${minutes ~/ 60} h${rest == 0 ? '' : ' $rest min'}';
}

/// Votação de craque da partida, exibida na súmula encerrada.
class MvpVoteSection extends ConsumerStatefulWidget {
  const MvpVoteSection({
    super.key,
    required this.uid,
    required this.groupId,
    required this.matchId,
    required this.players,
    this.now = DateTime.now,
  });
  final String uid, groupId, matchId;
  final List<TeamPlayer> players;
  final DateTime Function() now;

  @override
  ConsumerState<MvpVoteSection> createState() => _MvpVoteSectionState();
}

class _MvpVoteSectionState extends ConsumerState<MvpVoteSection> {
  String? _choice, _error, _awardError;
  bool _busy = false, _awarding = false, _autoTried = false;
  Timer? _timer;
  DateTime? _timerAt;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _name(String uid) =>
      widget.players.where((p) => p.uid == uid).firstOrNull?.name ??
      'Participante';

  /// Redesenha ao fim do prazo, com folga para o relógio do servidor.
  void _refreshAt(DateTime at) {
    if (_timerAt == at) return;
    _timer?.cancel();
    _timerAt = at;
    final wait = at.difference(widget.now());
    if (wait.isNegative) return;
    _timer = Timer(wait, () {
      if (mounted) setState(() {});
    });
  }

  Future<void> _vote(String target) async {
    final yes = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: Text('Votar em ${_name(target)}?'),
        content: const Text(
          'O voto é secreto e não pode ser alterado depois de confirmado.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Voltar'),
          ),
          FilledButton(
            key: const Key('mvp-vote-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar voto'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(mvpRepositoryProvider(widget.uid))
          .vote(widget.groupId, widget.matchId, target);
      // Quem já votou não recebe o lembrete de que a votação vai fechar.
      ref.resyncReminders();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Voto registrado. Obrigado!')),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _award(List<String> winners) async {
    if (_awarding) return;
    setState(() {
      _awarding = true;
      _awardError = null;
    });
    try {
      final repository = ref.read(mvpRepositoryProvider(widget.uid));
      for (final winner in winners) {
        await repository.award(widget.groupId, widget.matchId, winner);
      }
    } catch (e) {
      if (mounted) setState(() => _awardError = errorMessage(e));
    } finally {
      _autoTried = true;
      if (mounted) setState(() => _awarding = false);
    }
  }

  Widget _open(MvpBallot ballot, DateTime now) {
    final closes = ballot.closesAt!.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final played = widget.players.any((p) => p.uid == widget.uid);
    final candidates = widget.players.where((p) => p.uid != widget.uid).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Votação aberta até ${two(closes.hour)}:${two(closes.minute)} · faltam ${mvpRemainingLabel(ballot.closesAt!.difference(now))}',
          key: const Key('mvp-deadline'),
        ),
        Text(
          '${mvpVotesLabel(ballot.tally.total)} até agora. O resultado aparece quando a votação encerrar.',
          key: const Key('mvp-total'),
        ),
        const SizedBox(height: 12),
        if (!played)
          const Text(
            'Somente quem jogou esta partida pode votar.',
            key: Key('mvp-not-eligible'),
          )
        else if (ballot.myVote != null)
          Text(
            'Seu voto: ${_name(ballot.myVote!)}.',
            key: const Key('mvp-my-vote'),
            style: Theme.of(context).textTheme.titleMedium,
          )
        else ...[
          const Text(
            'Escolha quem jogou melhor. O voto é secreto, não pode ser alterado e não vale votar em si mesmo.',
          ),
          const SizedBox(height: 8),
          for (final p in candidates)
            ListTile(
              key: Key('mvp-candidate-${p.uid}'),
              contentPadding: EdgeInsets.zero,
              selected: _choice == p.uid,
              leading: Icon(
                _choice == p.uid
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
              ),
              title: Text(p.name),
              subtitle: Text('Time ${p.team}'),
              onTap: _busy ? null : () => setState(() => _choice = p.uid),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('mvp-vote'),
            onPressed: _busy || _choice == null ? null : () => _vote(_choice!),
            icon: const Icon(Icons.how_to_vote_outlined),
            label: Text(
              _busy
                  ? 'Registrando voto...'
                  : _choice == null
                  ? 'Escolha um jogador'
                  : 'Votar em ${_name(_choice!)}',
            ),
          ),
        ],
        if (_error != null) InlineError(_error!),
      ],
    );
  }

  Widget _closed(MvpBallot ballot, DateTime now) {
    final tally = ballot.tally;
    if (!tally.hasWinner) {
      return const Text(
        'Votação encerrada sem votos. Esta partida ficou sem craque.',
        key: Key('mvp-no-votes'),
      );
    }
    final pending = tally.pendingAwards;
    final settled = now.isAfter(
      ballot.closesAt!.add(const Duration(seconds: 5)),
    );
    if (pending.isNotEmpty && settled && !_autoTried && !_awarding) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_autoTried) _award(pending);
      });
    }
    final ranking = tally.votes.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tally.leaders.length > 1
              ? 'Empate no topo: os craques dividem o título.'
              : 'Votação encerrada.',
        ),
        for (final winner in tally.leaders)
          ListTile(
            key: Key('mvp-winner-$winner'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.emoji_events, color: mvpGold, size: 32),
            title: Text(
              _name(winner),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: Text(
              tally.awarded.containsKey(winner)
                  ? 'Selo registrado na carta · ${mvpVotesLabel(tally.leaderVotes)}'
                  : 'Registrando o selo na carta... · ${mvpVotesLabel(tally.leaderVotes)}',
            ),
          ),
        Text(
          ballot.grantsXp
              ? 'Bônus do craque: +2 XP DRI e +1 XP RIT na carta.'
              : 'Partida com menos de 10 minutos: somente o selo, sem XP.',
          key: const Key('mvp-bonus'),
        ),
        if (_awardError != null) ...[
          InlineError(_awardError!),
          OutlinedButton(
            key: const Key('mvp-award-retry'),
            onPressed: _awarding ? null : () => _award(pending),
            child: const Text('Registrar craque na carta'),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          'Votos recebidos · ${mvpVotesLabel(tally.total)} no total',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        for (final entry in ranking)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(child: Text(_name(entry.key))),
                Text(mvpVotesLabel(entry.value)),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final key = (widget.uid, widget.groupId, widget.matchId);
    final state = ref.watch(mvpBallotProvider(key));
    return Card(
      key: const Key('mvp-section'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.emoji_events_outlined, color: mvpGold),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Craque da partida',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            state.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InlineError(errorMessage(error)),
                  TextButton(
                    key: const Key('mvp-retry'),
                    onPressed: () => ref.invalidate(mvpBallotProvider(key)),
                    child: const Text('Tentar carregar a votação novamente'),
                  ),
                ],
              ),
              data: (ballot) {
                if (ballot.closesAt == null) {
                  return const Text(
                    'A votação abre quando o encerramento for confirmado.',
                  );
                }
                final now = widget.now();
                _refreshAt(ballot.closesAt!.add(const Duration(seconds: 6)));
                return ballot.isOpen(now)
                    ? _open(ballot, now)
                    : _closed(ballot, now);
              },
            ),
          ],
        ),
      ),
    );
  }
}
