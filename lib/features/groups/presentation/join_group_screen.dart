import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import 'group_providers.dart';

class JoinGroupScreen extends ConsumerStatefulWidget {
  const JoinGroupScreen({super.key});
  @override
  ConsumerState<JoinGroupScreen> createState() => _JoinGroupScreenState();
}

class _JoinGroupScreenState extends ConsumerState<JoinGroupScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final group = await ref
          .read(groupRepositoryProvider)
          .joinByInvite(_code.text.trim());
      if (mounted) Navigator.of(context).pop(group);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Entrar por convite',
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Cole o código que um responsável pelo grupo compartilhou com você.',
          ),
          const SizedBox(height: 24),
          TextFormField(
            key: const Key('invite-input'),
            controller: _code,
            enabled: !_busy,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              labelText: 'Código do convite',
              border: OutlineInputBorder(),
            ),
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _join(),
            validator: (value) =>
                RegExp(r'^[a-zA-Z0-9_-]{43}$').hasMatch(value?.trim() ?? '')
                ? null
                : 'Cole o código completo do convite.',
          ),
          if (_error != null) InlineError(_error!),
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('invite-join-submit'),
            onPressed: _busy ? null : _join,
            child: Text(_busy ? 'Entrando...' : 'Entrar no grupo'),
          ),
        ],
      ),
    ),
  );
}
