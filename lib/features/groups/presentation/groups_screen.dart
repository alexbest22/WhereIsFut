import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/presentation/session_cache.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/grouped_section.dart';
import '../../../core/widgets/overall_ring.dart';
import '../../../core/widgets/pitch_cover.dart';
import '../../../core/widgets/player_card_hero.dart';
import '../../../core/widgets/player_card_widget.dart';
import '../../auth/data/avatar_picker.dart';
import '../../auth/domain/profile_repository.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../auth/presentation/profile_screen.dart';
import '../../cards/presentation/my_card_screen.dart';
import '../../reminders/presentation/reminder_providers.dart';
import '../../reminders/presentation/reminder_settings_section.dart';
import '../../statistics/presentation/statistics_screen.dart';
import '../domain/group_repository.dart';
import 'create_group_screen.dart';
import 'group_details_screen.dart';
import 'group_labels.dart';
import 'group_providers.dart';
import 'join_group_screen.dart';
import 'pending_invite.dart';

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
    // Cada carga da lista de grupos (abertura, atualização, volta de outra
    // tela) refaz os lembretes do aparelho com as partidas desses grupos.
    ref.listenManual(myGroupsProvider(uid), (_, next) {
      if (next.asData?.value case final groups?) {
        ref.read(reminderServiceProvider)?.sync(uid, groups.forReminders);
      }
    }, fireImmediately: true);
    // Convite recebido por link: abre ao chegar à tela inicial (depois de
    // entrar, confirmar o e-mail e preencher o perfil) ou na hora, se o link
    // chegar com o app aberto.
    ref.listenManual(pendingInviteProvider, (_, next) {
      if (next != null) _openPendingInvite();
    }, fireImmediately: true);
  }

  /// Fora do ciclo de construção: o convite sai do provedor ao abrir.
  void _openPendingInvite() =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final invite = ref.read(pendingInviteProvider.notifier).take();
        if (invite != null) _openForm(JoinGroupScreen(invite: invite));
      });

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

  Future<void> _openForm(Widget page) async {
    final group = await Navigator.of(context)
        .push<PeladaGroup>(MaterialPageRoute(builder: (_) => page));
    if (group == null || !mounted) return;
    ref.reloadMyGroups(uid);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => GroupDetailsScreen(uid: uid, groupId: group.id),
      ),
    );
  }

  void _open(Widget page) =>
      Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));

  Future<void> _logout() async {
    try {
      await ref.read(authRepositoryProvider).signOut();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errorMessage(error))));
      }
    }
  }

  Future<void> _refresh() async {
    try {
      ref.reloadMyGroups(uid);
      await ref.read(myGroupsProvider(uid).future);
    } catch (error) {
      if (mounted) {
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
    final photo = ref.watch(avatarProvider(uid)).asData?.value;
    final groups = ref.watch(myGroupsProvider(uid));
    final side = math.max(
      20.0,
      (MediaQuery.sizeOf(context).width - _maxContentWidth) / 2,
    );
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          // Poucos blocos fixos (os grupos ficam numa Column): tudo é
          // construído de uma vez, inclusive o que está abaixo da dobra.
          child: SingleChildScrollView(
            // Em telas largas o conteúdo fica centralizado com a largura
            // máxima dos formulários; a rolagem e o gesto de atualizar
            // continuam ocupando a largura inteira.
            padding: EdgeInsets.fromLTRB(side, 16, side, 28),
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Greeting(
                  name: profile?.displayName ?? 'jogador',
                  onProfile: profile == null
                      ? null
                      : () => _open(ProfileScreen(uid: uid, profile: profile)),
                  onLogout: _logout,
                ),
                if (profile != null) ...[
                  const SizedBox(height: 20),
                  _CardHeader(
                    uid: uid,
                    profile: profile,
                    photo: photo,
                    onOpen: () => _open(MyCardScreen(uid: uid)),
                  ),
                ],
                const SizedBox(height: 28),
                Text(
                  'Meus grupos',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                groups.whenCached(
                  data: (items) => items.isEmpty
                      ? const _EmptyGroups()
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final group in items) ...[
                              _GroupCard(
                                group: group,
                                onTap: () => _open(
                                  GroupDetailsScreen(
                                    uid: uid,
                                    groupId: group.id,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                            // Só com grupos há partida para lembrar.
                            const ReminderInviteCard(),
                          ],
                        ),
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (error, _) => Column(
                    children: [
                      InlineError(errorMessage(error)),
                      TextButton(
                        onPressed: () => ref.reloadMyGroups(uid),
                        child: const Text('Tentar novamente'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                GroupedSection(
                  children: [
                    GroupedRow(
                      key: const Key('groups-create'),
                      icon: Icons.add,
                      label: 'Criar grupo',
                      onTap: () => _openForm(const CreateGroupScreen()),
                    ),
                    GroupedRow(
                      key: const Key('groups-join'),
                      icon: Icons.group_add_outlined,
                      label: 'Entrar por convite',
                      onTap: () => _openForm(const JoinGroupScreen()),
                    ),
                    GroupedRow(
                      key: const Key('statistics-open'),
                      icon: Icons.bar_chart,
                      label: 'Estatísticas e histórico',
                      onTap: () => _open(StatisticsScreen(uid: uid)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Saudação com título grande e as ações da conta em botões redondos.
class _Greeting extends StatelessWidget {
  const _Greeting({
    required this.name,
    required this.onProfile,
    required this.onLogout,
  });
  final String name;
  final VoidCallback? onProfile, onLogout;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Olá, $name!',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            const Text(
              'Organize sua turma ou entre na próxima pelada.',
              style: TextStyle(color: AppColors.muted),
            ),
          ],
        ),
      ),
      const SizedBox(width: 8),
      _RoundButton(
        key: const Key('profile-open'),
        tooltip: 'Meu perfil',
        icon: Icons.person_outline,
        onPressed: onProfile,
      ),
      const SizedBox(width: 8),
      _RoundButton(
        key: const Key('auth-logout'),
        tooltip: 'Sair',
        icon: Icons.logout,
        onPressed: onLogout,
      ),
    ],
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Icon(icon, size: 20),
    style: IconButton.styleFrom(
      fixedSize: const Size.square(44),
      backgroundColor: AppColors.surface,
      side: const BorderSide(color: AppColors.border),
    ),
  );
}

/// Carta ao lado do Overall e dos seis atributos, com o atalho para a carta.
class _CardHeader extends StatelessWidget {
  const _CardHeader({
    required this.uid,
    required this.profile,
    required this.photo,
    required this.onOpen,
  });
  final String uid;
  final UserProfile profile;
  final Uint8List? photo;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final a = profile.attributes;
    return Row(
      children: [
        PlayerCardHero(
          uid: uid,
          child: PlayerCardWidget(
            uid: uid,
            name: profile.displayName,
            position: profile.position,
            attributes: a,
            photo: photo,
            width: 112,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  OverallRing(overall: a.overall(profile.position), size: 64),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _AttributeGrid(
                      values: [
                        ('RIT', a.rit),
                        ('FIN', a.fin),
                        ('PAS', a.pas),
                        ('DRI', a.dri),
                        ('DEF', a.def),
                        ('FIS', a.fis),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              FilledButton.tonal(
                key: const Key('card-open'),
                onPressed: onOpen,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: const Text('Ver minha carta'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AttributeGrid extends StatelessWidget {
  const _AttributeGrid({required this.values});
  final List<(String, int)> values;

  @override
  Widget build(BuildContext context) {
    Widget cell((String, int) v) => Expanded(
      child: Semantics(
        label: '${v.$1} ${v.$2}',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              v.$1,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                letterSpacing: .8,
                color: AppColors.muted,
              ),
            ),
            Text(
              '${v.$2}',
              style: const TextStyle(
                fontFamily: 'Oswald',
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
    return Column(
      children: [
        Row(children: [for (final v in values.take(3)) cell(v)]),
        const SizedBox(height: 6),
        Row(children: [for (final v in values.skip(3)) cell(v)]),
      ],
    );
  }
}

/// Card de grupo com capa desenhada, nome sobre a capa e o horário fixo.
class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group, required this.onTap});
  final PeladaGroup group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: AppColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      key: ValueKey('group-${group.id}'),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              PitchCover(seed: group.id, height: 112),
              Positioned(
                top: 12,
                right: 12,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.background.withValues(alpha: .72),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    child: Text(
                      roleLabel(group.role),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 12,
                child: Text(
                  group.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    shadows: [Shadow(blurRadius: 8, color: Color(0x99000000))],
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.location,
                        style: const TextStyle(color: AppColors.muted),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${weekdays[group.weekday]} · ${group.startTime}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: AppColors.muted),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _EmptyGroups extends StatelessWidget {
  const _EmptyGroups();

  @override
  Widget build(BuildContext context) => const Card(
    margin: EdgeInsets.zero,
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
  );
}
