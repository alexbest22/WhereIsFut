import 'teams_screen.dart';
import 'live_match_screen.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/distribution_config.dart';
import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/utils/group_time.dart';
import '../../../core/utils/operation_id.dart';
import '../../../core/utils/plural.dart';
import '../../groups/domain/group_repository.dart';
import '../../groups/presentation/group_providers.dart';
import '../../reminders/presentation/reminder_providers.dart';
import '../domain/match_repository.dart';
import '../domain/whatsapp_message.dart';
import 'create_match_screen.dart';
import 'share_message_button.dart';
import 'match_providers.dart';
import 'match_labels.dart';

class MatchDetailsScreen extends ConsumerStatefulWidget {
  const MatchDetailsScreen({
    super.key,
    required this.uid,
    required this.groupId,
    required this.matchId,
    required this.timeZone,
    required this.canManage,
  });
  final String uid;
  final String groupId;
  final String matchId;
  final String timeZone;
  final bool canManage;
  @override
  ConsumerState<MatchDetailsScreen> createState() => _MatchDetailsScreenState();
}

class _MatchDetailsScreenState extends ConsumerState<MatchDetailsScreen> {
  bool _busy = false;
  String? _error;
  String? _operation;
  String? _intent;
  Future<void> _act(String intent) async {
    if (_busy) return;
    if (_intent != intent) {
      _intent = intent;
      _operation = null;
    }
    _operation ??= createOperationId();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repository = ref.read(matchRepositoryProvider);
      String message;
      if (intent == 'confirm') {
        final result = await repository.confirm(
          widget.groupId,
          widget.matchId,
          operationId: _operation!,
        );
        message = result.status == AttendanceStatus.confirmado
            ? 'Presença confirmada.'
            : 'Você entrou na fila de espera.';
      } else if (intent == 'cancel') {
        final result = await repository.cancel(
          widget.groupId,
          widget.matchId,
          operationId: _operation!,
        );
        message = result.promotedCount > 0
            ? 'Presença cancelada. A fila foi promovida automaticamente.'
            : 'Inscrição cancelada.';
      } else {
        final category = intent == 'promote-line'
            ? SpotCategory.linha
            : SpotCategory.goleiro;
        await repository.promote(
          widget.groupId,
          widget.matchId,
          category,
          operationId: _operation!,
        );
        message = 'Próximo integrante elegível promovido.';
      }
      _operation = null;
      // Confirmar tira o lembrete de presença desta partida; cancelar o traz
      // de volta.
      ref.resyncReminders();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(FootballMatch match) async {
    final saved = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => CreateMatchScreen(
          groupId: widget.groupId,
          timeZone: widget.timeZone,
          match: match,
        ),
      ),
    );
    if (saved != null && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Partida atualizada.')));
    }
  }

  Future<void> _confirmDelete(FootballMatch match) async {
    if (_busy) return;
    final people = match.confirmedPlayers + match.confirmedGoalkeepers;
    final audience = people == 0
        ? 'Ninguém confirmou presença ainda.'
        : '${plural(people, 'pessoa confirmada deixará', 'pessoas confirmadas deixarão')} de ver a partida.';
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancelar a partida?'),
        content: Text(
          'A partida de ${groupDateTime(match.startsAt, widget.timeZone)} '
          'sai da lista do grupo, junto com a presença e o sorteio. $audience',
        ),
        actions: [
          TextButton(
            key: const Key('match-delete-back'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Voltar'),
          ),
          FilledButton(
            key: const Key('match-delete-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Cancelar partida'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ref
          .read(matchRepositoryProvider)
          .deleteMatch(widget.groupId, widget.matchId);
      messenger.showSnackBar(
        const SnackBar(content: Text('Partida cancelada.')),
      );
      if (mounted) navigator.pop();
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _people(
    String title,
    List<AttendanceEntry> entries,
    List<GroupMember> members,
  ) {
    final names = {for (final member in members) member.uid: member.name};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        if (entries.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('Ninguém nesta lista.'),
          ),
        ...entries.map((entry) {
          final isMe = entry.uid == widget.uid;
          final name = names[entry.uid] ?? 'Participante';
          return ListTile(
            contentPadding: EdgeInsets.zero,
            key: ValueKey('attendance-${entry.uid}'),
            leading: CircleAvatar(
              child: Icon(
                entry.category == SpotCategory.goleiro
                    ? Icons.sports_handball
                    : Icons.person_outline,
              ),
            ),
            title: Text(isMe ? '$name (você)' : name),
            subtitle: Text(
              entry.category == SpotCategory.goleiro ? 'Goleiro' : 'Linha',
            ),
            trailing: entry.status == AttendanceStatus.espera
                ? Text((entries.indexOf(entry) + 1).toString())
                : const Icon(Icons.check_circle_outline),
          );
        }),
      ],
    );
  }

  /// Lista numerada no formato que a turma já usa no WhatsApp.
  String _listMessage(
    FootballMatch match,
    List<AttendanceEntry> confirmed,
    List<AttendanceEntry> waiting,
    List<GroupMember> members,
  ) {
    final names = {for (final member in members) member.uid: member.name};
    final group = ref
        .read(groupDetailsProvider((widget.uid, widget.groupId)))
        .asData
        ?.value;
    List<String> of(List<AttendanceEntry> list, SpotCategory category) => [
      for (final entry in list)
        if (entry.category == category) names[entry.uid] ?? 'Participante',
    ];
    return attendanceListMessage(
      groupName: group?.name ?? 'Pelada',
      location: group?.location ?? '',
      when: groupDateTime(match.startsAt, widget.timeZone),
      line: of(confirmed, SpotCategory.linha),
      lineCapacity: match.lineCapacity,
      keepers: of(confirmed, SpotCategory.goleiro),
      keeperCapacity: match.maxGoalkeepers,
      lineWaiting: of(waiting, SpotCategory.linha),
      keeperWaiting: of(waiting, SpotCategory.goleiro),
      siteUrl: DistributionConfig.siteUrl,
    );
  }

  Widget _roster(
    FootballMatch match,
    List<AttendanceEntry> entries,
    List<GroupMember> members,
  ) {
    final mine = entries.where((entry) => entry.uid == widget.uid).firstOrNull;
    final confirmed = entries
        .where((entry) => entry.status == AttendanceStatus.confirmado)
        .toList();
    final waiting = entries
        .where((entry) => entry.status == AttendanceStatus.espera)
        .toList();
    final myLabel = mine == null
        ? 'Você não está na lista.'
        : mine.status == AttendanceStatus.confirmado
        ? 'Sua presença está confirmada.'
        : 'Você está na fila de espera.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(myLabel, key: const Key('attendance-my-status')),
          ),
        ),
        if (match.status == MatchStatus.aberta) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            key: Key(mine == null ? 'attendance-confirm' : 'attendance-cancel'),
            onPressed: _busy
                ? null
                : () => _act(mine == null ? 'confirm' : 'cancel'),
            icon: Icon(mine == null ? Icons.check : Icons.close),
            label: Text(
              _busy
                  ? 'Aguarde...'
                  : mine == null
                  ? 'Confirmar presença'
                  : 'Cancelar inscrição',
            ),
          ),
        ] else
          const Text('A lista está fechada para alterações.'),
        if (_error != null) InlineError(_error!),
        const SizedBox(height: 12),
        ShareMessageButton(
          key: const Key('attendance-share'),
          label: 'Compartilhar lista',
          subject: 'Lista da pelada',
          message: () => _listMessage(match, confirmed, waiting, members),
        ),
        _people('Confirmados', confirmed, members),
        _people(
          'Espera de linha',
          waiting
              .where((entry) => entry.category == SpotCategory.linha)
              .toList(),
          members,
        ),
        _people(
          'Espera de goleiros',
          waiting
              .where((entry) => entry.category == SpotCategory.goleiro)
              .toList(),
          members,
        ),
        if (widget.canManage &&
            match.status == MatchStatus.aberta &&
            waiting.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'O cancelamento promove automaticamente o primeiro integrante ativo da mesma categoria. A promoção manual também exige vaga livre e respeita essa ordem.',
          ),
          if (waiting.any((entry) => entry.category == SpotCategory.linha))
            OutlinedButton(
              key: const Key('attendance-promote-line'),
              onPressed: _busy ? null : () => _act('promote-line'),
              child: const Text('Promover próximo de linha'),
            ),
          if (waiting.any((entry) => entry.category == SpotCategory.goleiro))
            OutlinedButton(
              key: const Key('attendance-promote-keeper'),
              onPressed: _busy ? null : () => _act('promote-keeper'),
              child: const Text('Promover próximo goleiro'),
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final key = (widget.uid, widget.groupId, widget.matchId);
    final members =
        ref
            .watch(groupMembersProvider((widget.uid, widget.groupId)))
            .asData
            ?.value ??
        const <GroupMember>[];
    // Nome e local do grupo entram na lista compartilhada.
    ref.watch(groupDetailsProvider((widget.uid, widget.groupId)));
    final current = ref.watch(matchProvider(key)).asData?.value;
    final canChange = widget.canManage && current?.status == MatchStatus.aberta;
    return FormPage(
      title: 'Presença na partida',
      actions: [
        if (canChange)
          PopupMenuButton<String>(
            key: const Key('match-actions'),
            tooltip: 'Gerenciar partida',
            enabled: !_busy,
            onSelected: (action) =>
                action == 'edit' ? _edit(current!) : _confirmDelete(current!),
            itemBuilder: (_) => const [
              PopupMenuItem<String>(
                key: Key('match-edit'),
                value: 'edit',
                child: Text('Editar data e vagas'),
              ),
              PopupMenuItem<String>(
                key: Key('match-delete'),
                value: 'delete',
                child: Text('Cancelar partida'),
              ),
            ],
          ),
      ],
      child: ref
          .watch(matchProvider(key))
          .when(
            data: (match) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  groupDateTime(match.startsAt, widget.timeZone),
                  key: const Key('match-details-date'),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text('Fuso do grupo: ${widget.timeZone}'),
                Text(matchStatusLabel(match.status)),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  key: const Key('match-teams'),
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => match.status == MatchStatus.aberta
                          ? TeamsScreen(
                              uid: widget.uid,
                              groupId: widget.groupId,
                              matchId: widget.matchId,
                              canManage: widget.canManage,
                            )
                          : LiveMatchScreen(
                              uid: widget.uid,
                              groupId: widget.groupId,
                              matchId: widget.matchId,
                            ),
                    ),
                  ),
                  icon: const Icon(Icons.groups_outlined),
                  label: Text(
                    match.status == MatchStatus.aberta
                        ? 'Times e sorteio'
                        : match.status == MatchStatus.finalizada
                        ? 'Ver súmula, evolução e craque'
                        : 'Acompanhar partida ao vivo',
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Linha: ${match.confirmedPlayers}/${match.lineCapacity} • Goleiros: ${match.confirmedGoalkeepers}/${match.maxGoalkeepers}',
                  key: const Key('match-capacity'),
                ),
                ref
                    .watch(attendanceProvider(key))
                    .when(
                      data: (entries) => _roster(match, entries, members),
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (error, _) => InlineError(errorMessage(error)),
                    ),
              ],
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Column(
              children: [
                InlineError(errorMessage(error)),
                TextButton(
                  onPressed: () => ref.invalidate(matchProvider(key)),
                  child: const Text('Tentar novamente'),
                ),
              ],
            ),
          ),
    );
  }
}
