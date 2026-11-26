import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../domain/account_repository.dart';
import 'auth_providers.dart';

/// Fim da tela de perfil: exclusão definitiva da conta confirmada.
class DeleteAccountSection extends StatelessWidget {
  const DeleteAccountSection({
    super.key,
    required this.uid,
    this.enabled = true,
  });
  final String uid;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 48),
        Text('Excluir conta', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        const Text(
          'Apaga sua conta, perfil e foto. Esta ação não pode ser desfeita.',
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const Key('profile-delete-account'),
          style: OutlinedButton.styleFrom(
            foregroundColor: colors.error,
            side: BorderSide(color: colors.error),
          ),
          onPressed: enabled
              ? () => showDialog<void>(
                  context: context,
                  useRootNavigator: false,
                  barrierDismissible: false,
                  builder: (_) => DeleteAccountDialog(uid: uid),
                )
              : null,
          icon: const Icon(Icons.delete_forever_outlined),
          label: const Text('Excluir minha conta'),
        ),
      ],
    );
  }
}

/// Pede a senha, explica o que acontece com os dados e exclui a conta. Ao
/// terminar, a sessão acaba e a tela de entrada mostra o aviso.
class DeleteAccountDialog extends ConsumerStatefulWidget {
  const DeleteAccountDialog({super.key, required this.uid});
  final String uid;
  @override
  ConsumerState<DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<DeleteAccountDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  bool _hidden = true;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_busy) return;
    if (_password.text.isEmpty) {
      setState(() => _error = 'Informe sua senha para confirmar.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final notice = ref.read(signedOutNoticeProvider.notifier);
    try {
      // A sessão termina antes do retorno: o aviso já precisa estar pronto
      // para a tela de entrada.
      notice.set('Sua conta foi excluída.');
      await ref
          .read(accountRepositoryProvider)
          .deleteAccount(widget.uid, password: _password.text);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      notice.set(null);
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Excluir sua conta?'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Sua conta, seu perfil e sua foto serão apagados. Você sai das '
            'listas de presença abertas e dos grupos, onde passa a aparecer '
            'como "$deletedAccountName".',
          ),
          const SizedBox(height: 12),
          const Text(
            'Súmulas, sorteios e o Hall da Fama já registrados continuam com '
            'o nome usado na época. Se você for proprietário de um grupo, '
            'transfira-o antes.',
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('delete-account-password'),
            controller: _password,
            enabled: !_busy,
            obscureText: _hidden,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(
              labelText: 'Senha atual',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _hidden ? 'Mostrar senha' : 'Ocultar senha',
                onPressed: () => setState(() => _hidden = !_hidden),
                icon: Icon(
                  _hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
            onSubmitted: (_) => _delete(),
          ),
          if (_error != null) InlineError(_error!),
        ],
      ),
      actions: [
        TextButton(
          key: const Key('delete-account-cancel'),
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('delete-account-confirm'),
          style: FilledButton.styleFrom(
            backgroundColor: colors.error,
            foregroundColor: colors.onError,
          ),
          onPressed: _busy ? null : _delete,
          child: Text(_busy ? 'Excluindo...' : 'Excluir conta'),
        ),
      ],
    );
  }
}
