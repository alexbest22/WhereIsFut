import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../auth/presentation/profile_screen.dart';
import '../domain/group_repository.dart';
import '../../matches/presentation/matches_screen.dart';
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
  GroupInvite? _invite;
  bool _busy = false;
  String? _error;
  Future<void> _generate() async {
    if (_busy) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final invite = await ref
          .read(groupRepositoryProvider)
          .createInvite(widget.groupId);
      if (mounted) setState(() => _invite = invite);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke() async {
    if (_busy) {
      return;
    }
    final invite = _invite;
    if (invite == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(groupRepositoryProvider)
          .revokeInvite(widget.groupId, invite.code);
      if (mounted) setState(() => _invite = null);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy() async {
    if (_busy) {
      return;
    }
    final invite = _invite;
    if (invite == null) return;
    try {
      await Clipboard.setData(ClipboardData(text: invite.code));
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Código copiado.')));
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = 'Não foi possível copiar. Selecione o código para copiar manualmente.',
        );
      }
    }
  }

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
                  ),
                ),
              ),
            ),
            const SizedBox(height: 28),
            if (group.canManageInvites) ...[
              Text(
                'Convide sua turma',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'O código vale por 24 horas para uma pessoa. Gerar outro substitui o anterior.',
              ),
              if (_invite != null) ...[
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText(
                      _invite!.code,
                      key: const Key('invite-code'),
                      style: const TextStyle(fontFamily: 'monospace'),
                    ),
                  ),
                ),
                const Text('Compartilhe apenas com quem vai participar.'),
                OutlinedButton.icon(
                  key: const Key('invite-copy'),
                  onPressed: _busy ? null : _copy,
                  icon: const Icon(Icons.copy),
                  label: const Text('Copiar código'),
                ),
                TextButton(
                  key: const Key('invite-revoke'),
                  onPressed: _busy ? null : _revoke,
                  child: const Text('Revogar convite'),
                ),
              ],
                FilledButton.icon(
                key: const Key('invite-generate'),
                onPressed: _busy ? null : _generate,
                icon: const Icon(Icons.person_add_outlined),
                label: Text(
                  _busy
                      ? 'Aguarde...'
                      : _invite == null
                      ? 'Gerar convite'
                      : 'Gerar novo convite',
                ),
              ),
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
                  onPressed: () => ref.invalidate(groupMembersProvider(key)),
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
