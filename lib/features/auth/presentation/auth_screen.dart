import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import 'auth_providers.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});
  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _register = false;
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repository = ref.read(authRepositoryProvider);
      if (_register) {
        await repository.register(
          email: _email.text.trim(),
          password: _password.text,
        );
      } else {
        await repository.signIn(
          email: _email.text.trim(),
          password: _password.text,
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'WhereIsFut',
    child: AutofillGroup(
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              Icons.sports_soccer,
              size: 64,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 24),
            Text(
              _register ? 'Crie sua conta' : 'Sua turma. Seu futebol.',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            Text(
              _register
                  ? 'Confirme seu e-mail pelo link que enviaremos. Depois, complete seu perfil.'
                  : 'Entre para organizar suas peladas.',
            ),
            const SizedBox(height: 28),
            TextFormField(
              key: const Key('auth-email'),
              controller: _email,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'E-mail',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              maxLength: 254,
              autocorrect: false,
              validator: (value) =>
                  RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                      .hasMatch(value?.trim() ?? '')
                  ? null
                  : 'Informe um e-mail válido.',
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('auth-password'),
              controller: _password,
              enabled: !_busy,
              obscureText: _obscure,
              enableSuggestions: false,
              autocorrect: false,
              maxLength: 128,
              textInputAction: _register
                  ? TextInputAction.next
                  : TextInputAction.done,
              autofillHints: [
                _register ? AutofillHints.newPassword : AutofillHints.password,
              ],
              onFieldSubmitted: (_) {
                if (!_register) _submit();
              },
              decoration: InputDecoration(
                labelText: 'Senha',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Mostrar senha' : 'Ocultar senha',
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) return 'Informe sua senha.';
                if (_register && value.length < 8) {
                  return 'Use pelo menos 8 caracteres.';
                }
                return null;
              },
            ),
            if (_register) ...[
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('auth-confirm'),
                controller: _confirmation,
                enabled: !_busy,
                obscureText: _obscure,
                enableSuggestions: false,
                autocorrect: false,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  labelText: 'Confirmar senha',
                  border: OutlineInputBorder(),
                ),
                validator: (value) => value == _password.text
                    ? null
                    : 'As senhas precisam ser iguais.',
              ),
            ],
            if (_error != null) InlineError(_error!),
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('auth-submit'),
              onPressed: _busy ? null : _submit,
              child: Text(
                _busy
                    ? 'Aguarde...'
                    : _register
                    ? 'Criar conta'
                    : 'Entrar',
              ),
            ),
            TextButton(
              key: const Key('auth-toggle'),
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _register = !_register;
                      _error = null;
                      _password.clear();
                      _confirmation.clear();
                      _form.currentState!.reset();
                    }),
              child: Text(_register ? 'Já tenho conta' : 'Criar uma conta'),
            ),
          ],
        ),
      ),
    ),
  );
}
