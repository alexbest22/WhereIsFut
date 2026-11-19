import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../groups/presentation/groups_screen.dart';
import 'auth_providers.dart';
import 'auth_screen.dart';
import 'profile_screen.dart';
import 'verify_email_screen.dart';

class SessionGate extends ConsumerWidget {
  const SessionGate({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(sessionProvider, (previous, next) {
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
    return ref
        .watch(sessionProvider)
        .when(
          data: (user) => user == null
              ? const AuthScreen()
              : !user.emailVerified
              ? VerifyEmailScreen(key: ValueKey(user.uid), user: user)
              : _ProfileGate(key: ValueKey(user.uid), uid: user.uid),
          loading: () => const FormPage(
            title: 'WhereIsFut',
            child: Center(child: CircularProgressIndicator()),
          ),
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
        );
  }
}

class _ProfileGate extends ConsumerStatefulWidget {
  const _ProfileGate({super.key, required this.uid});
  final String uid;
  @override
  ConsumerState<_ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends ConsumerState<_ProfileGate> {
  final _navigator = GlobalKey<NavigatorState>();
  @override
  Widget build(BuildContext context) => ref
      .watch(profileProvider(widget.uid))
      .when(
        data: (profile) => profile == null
            ? ProfileScreen(uid: widget.uid, requiredProfile: true)
            : NavigatorPopHandler<Object?>(
                onPopWithResult: (result) =>
                    _navigator.currentState!.pop(result),
                child: Navigator(
                  key: _navigator,
                  onGenerateRoute: (settings) => MaterialPageRoute<void>(
                    settings: settings,
                    builder: (_) => GroupsScreen(uid: widget.uid),
                  ),
                ),
              ),
        loading: () => const FormPage(
          title: 'Carregando seu perfil',
          child: Center(child: CircularProgressIndicator()),
        ),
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
      );
}
