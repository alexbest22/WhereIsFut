import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../auth/presentation/profile_screen.dart';
import '../domain/group_repository.dart';
import '../../matches/presentation/matches_screen.dart';
import 'group_invites_section.dart';
import 'group_providers.dart';
import 'group_labels.dart';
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
      ref.invalidate(groupMembersProvider(key));
      ref.invalidate(groupRankingProvider(key));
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
      ref.invalidate(groupMembersProvider(key));
      ref.invalidate(groupRankingProvider(key));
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
      child: details.when(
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
            const SizedBox(height: 12),
            Text(group.location),
            Text('${weekdays[group.weekday]} • ${group.startTime}'),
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
                    ref.invalidate(groupMembersProvider(key));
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
                .when(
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
                        trailing: (canChangeRole || canRemove)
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
          ],
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Column(
          children: [
            InlineError(errorMessage(error)),
            TextButton(
              onPressed: () => ref.invalidate(groupDetailsProvider(key)),
              child: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
    );
  }
}
