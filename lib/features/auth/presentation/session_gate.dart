import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/app_loading_screen.dart';
import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/presentation/session_cache.dart';
import '../../groups/presentation/groups_screen.dart';
import '../../groups/presentation/pending_invite.dart';
import '../../reminders/presentation/reminder_providers.dart';
import 'auth_providers.dart';
import 'auth_screen.dart';
import 'profile_screen.dart';
import 'verify_email_screen.dart';

class SessionGate extends ConsumerWidget {
  const SessionGate({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Começa a ouvir os links de convite na abertura do app, antes do login,
    // sem reconstruir a sessão quando um chega.
    ref.listen(pendingInviteProvider, (_, _) {});
    ref.listen(sessionProvider, (previous, next) {
      // As cópias em memória da conta anterior saem junto com a sessão.
      if (previous?.asData?.value?.uid != next.asData?.value?.uid) {
        ref.read(sessionCacheProvider).clear();
        // Saída ou troca de conta: os lembretes da conta anterior somem. Na
        // abertura do app (sem conta anterior) eles ficam, inclusive sem
        // conexão para refazê-los.
        if (previous?.asData?.value?.uid != null) {
          ref.read(reminderServiceProvider)?.clear();
        }
      }
      if (previous?.asData?.value?.uid != next.asData?.value?.uid ||
          previous?.asData?.value?.emailVerified !=
              next.asData?.value?.emailVerified) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          final messenger = ScaffoldMessenger.maybeOf(context);
          messenger?.clearSnackBars();
          messenger?.removeCurrentSnackBar();
          if (next.hasValue && next.value == null) {
            final notice = ref.read(signedOutNoticeProvider.notifier).take();
            if (notice != null) {
              messenger?.showSnackBar(SnackBar(content: Text(notice)));
            }
          }
        });
      }
    });
    return _GateSwitcher(
      child: ref
          .watch(sessionProvider)
          .when(
            data: (user) => user == null
                ? const AuthScreen()
                : !user.emailVerified
                ? VerifyEmailScreen(key: ValueKey(user.uid), user: user)
                : _ProfileGate(key: ValueKey(user.uid), uid: user.uid),
            loading: () => const AppLoadingScreen(),
            error: (error, _) => FormPage(
              title: 'WhereIsFut',
              child: Column(
                children: [
                  InlineError(errorMessage(error)),
                  FilledButton(
                    onPressed: () => ref.invalidate(sessionProvider),
                    child: const Text('Tentar novamente'),
                  ),
                ],
              ),
            ),
          ),
    );
  }
}

/// Troca as telas da sessão (login, confirmação, perfil e grupos) com um
/// fade curto, em vez de substituí-las de uma vez. Acontece poucas vezes por
/// uso; com animações desativadas no aparelho, a troca é imediata.
class _GateSwitcher extends StatelessWidget {
  const _GateSwitcher({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200),
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeOutCubic,
    child: child,
  );
}

class _ProfileGate extends ConsumerStatefulWidget {
  const _ProfileGate({super.key, required this.uid});
  final String uid;
  @override
  ConsumerState<_ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends ConsumerState<_ProfileGate> {
  final _navigator = GlobalKey<NavigatorState>();

  /// O MaterialApp só anima Heroes no navegador raiz; este navegador interno
  /// precisa do próprio controlador para a carta voar até "Minha carta".
  final _heroes = MaterialApp.createMaterialHeroController();
  @override
  Widget build(BuildContext context) => _GateSwitcher(
    child: ref
        .watch(profileProvider(widget.uid))
        .when(
          data: (profile) => profile == null
              ? ProfileScreen(uid: widget.uid, requiredProfile: true)
              : NavigatorPopHandler<Object?>(
                  onPopWithResult: (result) =>
                      _navigator.currentState!.pop(result),
                  child: Navigator(
                    key: _navigator,
                    observers: [_heroes],
                    onGenerateRoute: (settings) => MaterialPageRoute<void>(
                      settings: settings,
                      builder: (_) => GroupsScreen(uid: widget.uid),
                    ),
                  ),
                ),
          loading: () => const AppLoadingScreen(label: 'Carregando seu perfil'),
          error: (error, _) => FormPage(
            title: 'Meu perfil',
            child: Column(
              children: [
                InlineError(errorMessage(error)),
                FilledButton(
                  onPressed: () => ref.invalidate(profileProvider(widget.uid)),
                  child: const Text('Tentar novamente'),
                ),
                TextButton(
                  onPressed: () async {
                    try {
                      await ref.read(authRepositoryProvider).signOut();
                    } catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(errorMessage(error))),
                        );
                      }
                    }
                  },
                  child: const Text('Sair'),
                ),
              ],
            ),
          ),
        ),
  );
}
