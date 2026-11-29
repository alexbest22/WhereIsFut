import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/presentation/session_cache.dart';
import '../../../core/utils/group_time.dart';
import '../../auth/presentation/profile_screen.dart';
import '../domain/group_repository.dart';
import '../../matches/domain/match_repository.dart';
import '../../matches/presentation/match_providers.dart';
import '../../matches/presentation/matches_screen.dart';
import 'create_group_screen.dart';
import 'group_invites_section.dart';
import 'group_providers.dart';
import 'group_labels.dart';
import 'group_location.dart';
import 'group_ranking_screen.dart';

class GroupDetailsScreen extends ConsumerStatefulWidget {
  const GroupDetailsScreen({
    super.key,
    required this.uid,
    required this.groupId,
  });
  final String uid;
  final String groupId;
  @override
  ConsumerState<GroupDetailsScreen> createState() => _GroupDetailsScreenState();
}

class _GroupDetailsScreenState extends ConsumerState<GroupDetailsScreen> {
  bool _busy = false;
  String? _error;

  /// Semana já tentada nesta tela: uma falha (por exemplo, sem conexão) não
  /// se repete a cada atualização do grupo; a próxima abertura tenta de novo.
  String? _weeklyTried;

  @override
  void initState() {
    super.initState();
    ref.listenManual(groupDetailsProvider((widget.uid, widget.groupId)), (
      _,
      next,
    ) {
      if (next.asData?.value case final group?) _ensureWeekly(group);
    }, fireImmediately: true);
    _syncPhoto();
  }

  /// Sem Cloud Functions, a cópia da foto de perfil no grupo é atualizada
  /// quando a pessoa abre o grupo. Uma falha só adia a troca da foto.
  Future<void> _syncPhoto() async {
    try {
      await ref.read(groupPhotoRepositoryProvider).syncMine(widget.groupId);
    } catch (error) {
      debugPrint('Foto do grupo não sincronizada: $error');
    }
  }

  /// Sem Cloud Functions, a partida semanal nasce quando um responsável
  /// abre o grupo, a partir de 3 dias antes do horário.
  Future<void> _ensureWeekly(PeladaGroup group) async {
    final occurrence = group.dueWeeklyMatch(DateTime.now());
    if (occurrence == null || _weeklyTried == occurrence.key) return;
    _weeklyTried = occurrence.key;
    try {
      final created = await ref
          .read(matchRepositoryProvider)
          .ensureWeeklyMatch(group.id, occurrence);
      if (!mounted) return;
      ref.reloadGroup((widget.uid, widget.groupId));
      if (created == null) return;
      // Substitui o "Grupo atualizado." quando a criação vem logo depois de
      // ligar a partida semanal: o aviso da partida é o que importa.
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Partida de '
              '${groupDateTime(occurrence.startsAt, group.timeZone)} criada. '
              'A lista de presença já está aberta.',
            ),
          ),
        );
    } catch (_) {
      // Sem conexão ou recusa das regras: a próxima abertura tenta de novo.
    }
  }

  /// "Criar partida" já vem com a próxima data do horário semanal e as vagas
  /// da partida semanal (ou as sugeridas).
  MatchDraft _suggestion(PeladaGroup group) => MatchDraft(
    startsAt: group.nextOccurrence(DateTime.now()).startsAt,
    maxPlayers: group.weeklyMatch?.maxPlayers ?? defaultWeeklyPlayers,
    maxGoalkeepers:
        group.weeklyMatch?.maxGoalkeepers ?? defaultWeeklyGoalkeepers,
  );

  Future<void> _changeRole(GroupMember member, GroupRole newRole) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final key = (widget.uid, widget.groupId);
    try {
      await ref
          .read(groupRepositoryProvider)
          .updateMemberRole(widget.groupId, member.uid, newRole);
      ref.reloadMembers(key);
      ref.reloadRanking(key);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmRemove(GroupMember member) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remover integrante?'),
        content: Text(
          '${member.name} perderá o acesso ao grupo e sairá das listas de presença abertas.',
        ),
        actions: [
          TextButton(
            key: const Key('member-remove-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('member-remove-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final key = (widget.uid, widget.groupId);
    try {
      await ref
          .read(groupRepositoryProvider)
          .removeMember(widget.groupId, member.uid);
      ref.reloadMembers(key);
      ref.reloadRanking(key);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(PeladaGroup group) async {
    final updated = await Navigator.of(context).push<PeladaGroup>(
      MaterialPageRoute(builder: (_) => CreateGroupScreen(group: group)),
    );
    if (updated == null || !mounted) return;
    ref.reloadGroup((widget.uid, widget.groupId));
    ref.reloadMyGroups(widget.uid);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Grupo atualizado.')));
  }

  Future<void> _confirmTransfer(GroupMember member) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Transferir o grupo?'),
        content: Text(
          '${member.name} passará a ser o proprietário e poderá alterar papéis, '
          'remover integrantes e transferir o grupo. Você continuará como '
          'administrador.',
        ),
        actions: [
          TextButton(
            key: const Key('member-transfer-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('member-transfer-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Transferir'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final key = (widget.uid, widget.groupId);
    try {
      await ref
          .read(groupRepositoryProvider)
          .transferOwnership(widget.groupId, member.uid);
      ref.reloadGroup(key);
      ref.reloadMembers(key);
      ref.reloadMyGroups(widget.uid);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${member.name} agora é o proprietário.')),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Volta à lista de grupos, já sem este, e avisa o que aconteceu.
  void _closeGroup(String message) {
    final messenger = ScaffoldMessenger.of(context);
    ref.reloadMyGroups(widget.uid);
    Navigator.of(context).pop();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _leave(PeladaGroup group) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sair do grupo?'),
        content: Text(
          'Você deixa de ver ${group.name} e sai das listas de presença '
          'abertas. Para voltar, peça um convite individual a quem administra '
          'o grupo.',
        ),
        actions: [
          TextButton(
            key: const Key('group-leave-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('group-leave-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sair'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(groupRepositoryProvider).leaveGroup(widget.groupId);
      if (mounted) _closeGroup('Você saiu de ${group.name}.');
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(PeladaGroup group, int otherMembers) async {
    if (_busy) return;
    final confirmed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            _DeleteGroupPage(groupName: group.name, otherMembers: otherMembers),
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(groupRepositoryProvider).deleteGroup(widget.groupId);
      if (mounted) _closeGroup('Grupo ${group.name} excluído.');
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final key = (widget.uid, widget.groupId);
    final details = ref.watch(groupDetailsProvider(key));
    return FormPage(
      title: 'Meu grupo',
      actions: [
        if (details.asData?.value case final group? when group.canEdit)
          IconButton(
            key: const Key('group-edit'),
            tooltip: 'Editar grupo',
            onPressed: _busy ? null : () => _edit(group),
            icon: const Icon(Icons.edit_outlined),
          ),
      ],
      child: details.whenCached(
        data: (group) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              Icons.sports_soccer,
              size: 52,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 20),
            Text(
              group.name,
              key: const Key('group-details-name'),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 4),
            GroupLocationTile(location: group.location),
            const SizedBox(height: 4),
            Text('${weekdays[group.weekday]} • ${group.startTime}'),
            if (group.weeklyMatch?.enabled ?? false)
              Text(
                'Partida toda semana, com a lista aberta 3 dias antes.',
                key: const Key('group-weekly-info'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const SizedBox(height: 12),
            Text('Seu papel: ${roleLabel(group.role)}'),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('group-matches'),
              icon: const Icon(Icons.event),
              label: const Text('Ver partidas e presenças'),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => MatchesScreen(
                    uid: widget.uid,
                    groupId: widget.groupId,
                    timeZone: group.timeZone,
                    canManage: group.role != GroupRole.jogador,
                    suggestion: _suggestion(group),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('group-ranking'),
              icon: const Icon(Icons.emoji_events_outlined),
              label: const Text('Ranking e pódio do grupo'),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => GroupRankingScreen(
                    uid: widget.uid,
                    groupId: widget.groupId,
                    groupName: group.name,
                    timeZone: group.timeZone,
                    canManage: group.role != GroupRole.jogador,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 28),
            if (group.canManageInvites) ...[
              GroupInvitesSection(uid: widget.uid, group: group),
              const SizedBox(height: 28),
            ],
            if (_error != null) InlineError(_error!),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Integrantes',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Atualizar integrantes',
                  onPressed: () {
                    ref.reloadMembers(key);
                    // Novas entradas também mudam os contadores dos códigos.
                    if (group.canManageInvites) {
                      for (final kind in JoinCodeKind.values) {
                        ref.invalidate(
                          groupJoinCodeProvider((key.$1, key.$2, kind)),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            ref
                .watch(groupMembersProvider(key))
                .whenCached(
                  data: (members) => Column(
                    children: members.map((member) {
                      final canChangeRole = group.canChangeRoleOf(
                        member,
                        actorUid: widget.uid,
                      );
                      final canRemove = group.canRemoveMember(
                        member,
                        actorUid: widget.uid,
                      );
                      final canTransfer = group.canTransferTo(
                        member,
                        actorUid: widget.uid,
                      );
                      return ListTile(
                        key: Key('member-tile-${member.uid}'),
                        contentPadding: EdgeInsets.zero,
                        leading: const CircleAvatar(
                          child: Icon(Icons.person_outline),
                        ),
                        title: Text(member.name),
                        subtitle: Text(
                          '${positionLabels[member.position] ?? member.position} • ${roleLabel(member.role)}',
                        ),
                        trailing: (canChangeRole || canRemove || canTransfer)
                            ? PopupMenuButton<String>(
                                key: Key('member-actions-${member.uid}'),
                                tooltip: 'Gerenciar ${member.name}',
                                enabled: !_busy,
                                onSelected: (action) {
                                  if (action == 'promote') {
                                    _changeRole(
                                      member,
                                      GroupRole.administrador,
                                    );
                                  } else if (action == 'demote') {
                                    _changeRole(member, GroupRole.jogador);
                                  } else if (action == 'remove') {
                                    _confirmRemove(member);
                                  } else if (action == 'transfer') {
                                    _confirmTransfer(member);
                                  }
                                },
                                itemBuilder: (_) => [
                                  if (canChangeRole &&
                                      member.role == GroupRole.jogador)
                                    PopupMenuItem<String>(
                                      key: Key('member-promote-${member.uid}'),
                                      value: 'promote',
                                      child: const Text('Tornar administrador'),
                                    ),
                                  if (canChangeRole &&
                                      member.role == GroupRole.administrador)
                                    PopupMenuItem<String>(
                                      key: Key('member-demote-${member.uid}'),
                                      value: 'demote',
                                      child: const Text('Tornar jogador'),
                                    ),
                                  if (canTransfer)
                                    PopupMenuItem<String>(
                                      key: Key('member-transfer-${member.uid}'),
                                      value: 'transfer',
                                      child: const Text('Transferir o grupo'),
                                    ),
                                  if (canRemove)
                                    PopupMenuItem<String>(
                                      key: Key('member-remove-${member.uid}'),
                                      value: 'remove',
                                      child: const Text('Remover do grupo'),
                                    ),
                                ],
                              )
                            : null,
                      );
                    }).toList(),
                  ),
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, _) => InlineError(errorMessage(error)),
                ),
            const SizedBox(height: 32),
            _LeaveSection(
              group: group,
              members: ref.watch(groupMembersProvider(key)).asData?.value,
              busy: _busy,
              onLeave: () => _leave(group),
              onDelete: (otherMembers) => _delete(group, otherMembers),
            ),
          ],
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Column(
          children: [
            InlineError(errorMessage(error)),
            TextButton(
              onPressed: () => ref.reloadGroup(key),
              child: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Saída do grupo. O proprietário não sai: transfere o grupo pelo menu de
/// outro integrante ou o exclui; sozinho, sair é excluir.
class _LeaveSection extends StatelessWidget {
  const _LeaveSection({
    required this.group,
    required this.members,
    required this.busy,
    required this.onLeave,
    required this.onDelete,
  });

  final PeladaGroup group;

  /// Integrantes ativos, ou null enquanto carregam.
  final List<GroupMember>? members;
  final bool busy;
  final VoidCallback onLeave;
  final void Function(int otherMembers) onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final danger = OutlinedButton.styleFrom(
      foregroundColor: colors.error,
      side: BorderSide(color: colors.error),
    );
    if (!group.isOwner) {
      return OutlinedButton.icon(
        key: const Key('group-leave'),
        style: danger,
        onPressed: busy ? null : onLeave,
        icon: const Icon(Icons.logout),
        label: const Text('Sair do grupo'),
      );
    }
    final others = members == null ? null : members!.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Sair ou excluir', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(
          others == 0
              ? 'Você é o único integrante. Para sair, exclua o grupo.'
              : 'Para sair, transfira o grupo a outro integrante pelo menu '
                    'dele ou exclua o grupo.',
          key: const Key('group-owner-leave-hint'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const Key('group-delete'),
          style: danger,
          onPressed: busy || others == null ? null : () => onDelete(others),
          icon: const Icon(Icons.delete_outline),
          label: const Text('Excluir grupo'),
        ),
      ],
    );
  }
}

/// Confirmação da exclusão numa tela própria: num diálogo, com o teclado
/// aberto e texto ampliado, o campo do nome não cabia à vista. O botão só
/// libera com o nome do grupo digitado.
class _DeleteGroupPage extends StatefulWidget {
  const _DeleteGroupPage({required this.groupName, required this.otherMembers});

  final String groupName;
  final int otherMembers;

  @override
  State<_DeleteGroupPage> createState() => _DeleteGroupPageState();
}

class _DeleteGroupPageState extends State<_DeleteGroupPage> {
  final _name = TextEditingController();

  /// Sem diferenciar maiúsculas, acentos e espaços repetidos: confirma a
  /// intenção sem exigir o nome caractere por caractere.
  static String _fold(String text) {
    const from = 'áàâãäéèêëíìîïóòôõöúùûüç', to = 'aaaaaeeeeiiiiooooouuuuc';
    final lower = text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    return String.fromCharCodes(
      lower.runes.map((r) {
        final i = from.indexOf(String.fromCharCode(r));
        return i < 0 ? r : to.codeUnitAt(i);
      }),
    );
  }

  bool get _matches => _fold(_name.text) == _fold(widget.groupName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final others = widget.otherMembers;
    final who = switch (others) {
      0 => 'O grupo some da sua lista.',
      1 =>
        'A outra pessoa do grupo será desvinculada e o grupo some da lista '
            'de todos.',
      _ =>
        'As $others outras pessoas do grupo serão desvinculadas e o grupo '
            'some da lista de todos.',
    };
    return FormPage(
      title: 'Excluir grupo',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.groupName,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          Text(
            '$who Partidas, ranking e Hall da Fama deixam de ficar '
            'acessíveis. Não dá para desfazer.',
          ),
          const SizedBox(height: 20),
          Text(
            'Para confirmar, digite o nome do grupo.',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('group-delete-name'),
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'Nome do grupo',
              hintText: widget.groupName,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            key: const Key('group-delete-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            ),
            onPressed: _matches ? () => Navigator.of(context).pop(true) : null,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Excluir definitivamente'),
          ),
          const SizedBox(height: 8),
          TextButton(
            key: const Key('group-delete-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
  }
}
