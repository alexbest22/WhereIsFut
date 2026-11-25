import 'dart:math' as math;

import '../../auth/data/avatar_picker.dart';
import '../../cards/presentation/my_card_screen.dart';
import '../../statistics/presentation/statistics_screen.dart';
import '../../../core/widgets/player_card_hero.dart';
import '../../../core/widgets/player_card_widget.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../auth/presentation/profile_screen.dart';
import '../domain/group_repository.dart';
import 'create_group_screen.dart';
import 'join_group_screen.dart';
import 'group_details_screen.dart';
import 'group_providers.dart';
import 'group_labels.dart';

class GroupsScreen extends ConsumerStatefulWidget {
  const GroupsScreen({super.key, required this.uid});
  final String uid;
  @override
  ConsumerState<GroupsScreen> createState() => _GroupsScreenState();
}

/// Mesma largura útil do [FormPage]: 480 de conteúdo.
const _maxContentWidth = 480.0;

class _GroupsScreenState extends ConsumerState<GroupsScreen> {
  String get uid => widget.uid;
  @override
  void initState() {
    super.initState();
    Future.microtask(_recoverPhoto);
  }

  Future<void> _recoverPhoto() async {
    try {
      final bytes = await ref.read(avatarPickerProvider).recover(uid);
      if (bytes == null || !mounted) return;
      final profile = await ref.read(profileProvider(uid).future);
      if (!mounted || profile == null) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) =>
              ProfileScreen(uid: uid, profile: profile, initialAvatar: bytes),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errorMessage(error))));
      }
    }
  }

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref,
    Widget page,
  ) async {
    final group = await Navigator.of(context)
        .push<PeladaGroup>(MaterialPageRoute(builder: (_) => page));
    if (group == null || !context.mounted) return;
    ref.invalidate(myGroupsProvider(uid));
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => GroupDetailsScreen(uid: uid, groupId: group.id),
      ),
    );
  }

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(authRepositoryProvider).signOut();
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errorMessage(error))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final savedProfile = ref.watch(profileProvider(uid)).asData?.value;
    final career = ref.watch(careerProvider(uid)).asData?.value;
    final profile = career == null
        ? savedProfile
        : savedProfile?.withAttributes(career.attributes);
    final groups = ref.watch(myGroupsProvider(uid));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Meus grupos'),
        actions: [
          IconButton(
            key: const Key('profile-open'),
            tooltip: 'Meu perfil',
            onPressed: profile == null
                ? null
                : () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => ProfileScreen(uid: uid, profile: profile),
                    ),
                  ),
            icon: const Icon(Icons.person_outline),
          ),
          IconButton(
            key: const Key('auth-logout'),
            tooltip: 'Sair',
            onPressed: () => _logout(context, ref),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            try {
              ref.invalidate(myGroupsProvider(uid));
              await ref.read(myGroupsProvider(uid).future);
            } catch (error) {
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(errorMessage(error))));
              }
            }
          },
          // A tela tem poucos blocos fixos (os grupos já ficam numa Column),
          // então tudo é construído de uma vez, inclusive o que está abaixo
          // da dobra em telas largas.
          child: SingleChildScrollView(
            // Em telas largas o conteúdo fica centralizado com a largura
            // máxima dos formulários, sem esticar os botões. A rolagem e o
            // gesto de atualizar continuam ocupando a largura inteira.
            padding: EdgeInsets.symmetric(
              horizontal: math.max(
                20,
                (MediaQuery.sizeOf(context).width - _maxContentWidth) / 2,
              ),
              vertical: 20,
            ),
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Olá, ${profile?.displayName ?? 'jogador'}!',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                const Text('Organize sua turma ou entre na próxima pelada.'),
                const SizedBox(height: 20),
                if (profile != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          PlayerCardHero(
                            uid: uid,
                            child: PlayerCardWidget(
                              uid: uid,
                              name: profile.displayName,
                              position: profile.position,
                              attributes: profile.attributes,
                              photo: ref
                                  .watch(avatarProvider(uid))
                                  .asData
                                  ?.value,
                              width: 104,
                            ),
                          ),
                          const SizedBox(width: 20),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Sua carta',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 8),
                                const Text('Seu nome. Seu futebol.'),
                                const SizedBox(height: 12),
                                TextButton(
                                  key: const Key('card-open'),
                                  onPressed: () => Navigator.of(context)
                                      .push<void>(
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              MyCardScreen(uid: uid),
                                        ),
                                      ),
                                  child: const Text('Ver minha carta'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  key: const Key('statistics-open'),
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => StatisticsScreen(uid: uid),
                    ),
                  ),
                  icon: const Icon(Icons.bar_chart),
                  label: const Text('Estatísticas e histórico'),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const Key('groups-create'),
                  onPressed: () =>
                      _openForm(context, ref, const CreateGroupScreen()),
                  icon: const Icon(Icons.add),
                  label: const Text('Criar grupo'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('groups-join'),
                  onPressed: () =>
                      _openForm(context, ref, const JoinGroupScreen()),
                  icon: const Icon(Icons.group_add_outlined),
                  label: const Text('Entrar por convite'),
                ),
                const SizedBox(height: 28),
                groups.when(
                  data: (items) => items.isEmpty
                      ? const Card(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Column(
                              children: [
                                Icon(Icons.groups_outlined, size: 48),
                                SizedBox(height: 12),
                                Text('Sua turma começa aqui'),
                                SizedBox(height: 8),
                                Text(
                                  'Crie seu primeiro grupo ou entre com um convite.',
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        )
                      : Column(
                          children: items
                              .map(
                                (group) => Card(
                                  child: ListTile(
                                    key: ValueKey('group-${group.id}'),
                                    leading: const Icon(Icons.sports_soccer),
                                    title: Text(group.name),
                                    subtitle: Text(
                                      '${group.location}\n${weekdays[group.weekday]} • ${group.startTime}\n${roleLabel(group.role)}',
                                    ),
                                    isThreeLine: true,
                                    trailing: const Icon(Icons.chevron_right),
                                    onTap: () => Navigator.of(context)
                                        .push<void>(
                                          MaterialPageRoute(
                                            builder: (_) => GroupDetailsScreen(
                                              uid: uid,
                                              groupId: group.id,
                                            ),
                                          ),
                                        ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, _) => Column(
                    children: [
                      InlineError(errorMessage(error)),
                      TextButton(
                        onPressed: () => ref.invalidate(myGroupsProvider(uid)),
                        child: const Text('Tentar novamente'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
