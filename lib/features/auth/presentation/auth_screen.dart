import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/presentation/privacy_policy_link.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/player_card_widget.dart';
import '../../cards/domain/player_attributes.dart';
import '../../groups/presentation/pending_invite.dart';
import 'auth_providers.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});
  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _register = false;

  /// Falso nas boas-vindas; verdadeiro depois de escolher criar conta ou
  /// entrar.
  bool _showForm = false;
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  String? _notice;
  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _clearFieldErrors() {
    final email = _email.value;
    final password = _password.value;
    final confirmation = _confirmation.value;
    _form.currentState?.reset();
    _email.value = email;
    _password.value = password;
    _confirmation.value = confirmation;
  }

  String _resetErrorMessage(Object error) {
    if (error is FirebaseAuthException) {
      return switch (error.code) {
        'invalid-email' || 'missing-email' => 'Informe um e-mail válido.',
        'user-not-found' =>
          'Não encontramos uma conta registrada com este e-mail.',
        'too-many-requests' => 'Muitas tentativas. Aguarde e tente novamente.',
        'network-request-failed' =>
          'Não foi possível conectar. Tente novamente.',
        _ =>
          'Não foi possível enviar o e-mail de redefinição. Tente novamente.',
      };
    }
    return errorMessage(error);
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _error = null;
      _notice = null;
    });
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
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

  Future<void> _resetPassword() async {
    if (_busy) return;
    _clearFieldErrors();
    final email = _email.text.trim();
    if (!_emailPattern.hasMatch(email)) {
      setState(() {
        _notice = null;
        _error = 'Informe um e-mail válido.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await ref.read(authRepositoryProvider).sendPasswordResetEmail(email);
      if (mounted) {
        setState(
          () => _notice =
              'Enviamos um link para redefinir a senha em $email. Confira também a pasta de spam.',
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = _resetErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toggleMode() {
    setState(() {
      _register = !_register;
      _error = null;
      _notice = null;
      _password.clear();
      _confirmation.clear();
      _form.currentState!.reset();
    });
  }

  void _start({required bool register}) => setState(() {
    _register = register;
    _showForm = true;
    _error = null;
    _notice = null;
  });

  void _backToWelcome() {
    if (_busy) return;
    setState(() {
      _showForm = false;
      _error = null;
      _notice = null;
      _password.clear();
      _confirmation.clear();
    });
  }

  @override
  Widget build(BuildContext context) => _showForm
      // O voltar do aparelho e do navegador retorna às boas-vindas, em vez
      // de fechar o app.
      ? PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _backToWelcome();
          },
          child: _buildForm(context),
        )
      : _Welcome(
          onRegister: () => _start(register: true),
          onLogin: () => _start(register: false),
        );

  Widget _buildForm(BuildContext context) => FormPage(
    title: 'WhereIsFut',
    leading: IconButton(
      key: const Key('auth-back'),
      tooltip: 'Voltar',
      onPressed: _busy ? null : _backToWelcome,
      icon: const Icon(Icons.arrow_back),
    ),
    child: AutofillGroup(
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _register ? 'Crie sua conta' : 'Entre na sua conta',
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              _register
                  ? 'Confirme seu e-mail pelo link que enviaremos. Depois, complete seu perfil.'
                  : 'Use o e-mail e a senha do seu cadastro.',
              style: const TextStyle(color: AppColors.muted),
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
              validator: (value) => _emailPattern.hasMatch(value?.trim() ?? '')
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
            if (_notice != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Semantics(
                  liveRegion: true,
                  child: Text(_notice!, key: const Key('auth-notice')),
                ),
              ),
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
            if (_register) ...[
              const SizedBox(height: 12),
              Text(
                'Ao criar a conta, seus dados são tratados como descrito na '
                'política de privacidade.',
                key: const Key('auth-privacy-notice'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const Center(
                child: PrivacyPolicyLink(
                  label: 'Ler a política de privacidade',
                ),
              ),
            ],
            if (!_register)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                children: [
                  TextButton(
                    key: const Key('auth-forgot-password'),
                    onPressed: _busy ? null : _resetPassword,
                    child: const Text('Esqueci a senha'),
                  ),
                  TextButton(
                    key: const Key('auth-toggle'),
                    onPressed: _busy ? null : _toggleMode,
                    child: const Text('Criar uma conta'),
                  ),
                ],
              )
            else
              TextButton(
                key: const Key('auth-toggle'),
                onPressed: _busy ? null : _toggleMode,
                child: const Text('Já tenho conta'),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Atributos da carta de exemplo das boas-vindas: Overall 95, nível Especial.
const _sampleOverall = 95;
const _sampleAttributes = PlayerAttributes(
  rit: _sampleOverall,
  fin: _sampleOverall,
  pas: _sampleOverall,
  dri: _sampleOverall,
  def: _sampleOverall,
  fis: _sampleOverall,
);

/// Boas-vindas: a pessoa escolhe entre criar uma conta e entrar numa que já
/// existe, antes de ver qualquer formulário.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.onRegister, required this.onLogin});
  final VoidCallback onRegister, onLogin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // A carta de exemplo é uma Especial 95, o topo da evolução, e não a carta
    // base: mostra até onde a carta de cada um pode chegar.
    final glow = CardThemeConfig.fromOverall(_sampleOverall).border;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 420,
                  minHeight: constraints.maxHeight - 44,
                ),
                // A largura é limitada antes de medir a altura. Com altura
                // definida, os botões ficam no fim da tela quando cabe tudo,
                // e a tela rola quando não cabe (fonte ampliada).
                child: IntrinsicHeight(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'WhereIsFut',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Oswald',
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                          letterSpacing: .5,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Column(
                          children: [
                            // Carta ilustrativa no nível Especial.
                            ExcludeSemantics(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: RadialGradient(
                                    colors: [
                                      glow.withValues(alpha: .3),
                                      glow.withValues(alpha: .08),
                                      glow.withValues(alpha: 0),
                                    ],
                                    stops: const [0, .45, .72],
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Transform.rotate(
                                    angle: -.05,
                                    child: const PlayerCardWidget(
                                      uid: 'boas-vindas',
                                      name: 'Sua carta',
                                      position: 'ala',
                                      attributes: _sampleAttributes,
                                      width: 112,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Sua turma. Seu futebol.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Organize peladas, sorteie times e veja sua carta evoluir a cada jogo.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const PendingInviteNotice(
                            message: 'Crie sua conta ou entre para participar do grupo. O convite fica guardado até lá.',
                          ),
                          FilledButton(
                            key: const Key('auth-start-register'),
                            onPressed: onRegister,
                            child: const Text('Criar conta'),
                          ),
                          const SizedBox(height: 10),
                          FilledButton.tonal(
                            key: const Key('auth-start-login'),
                            onPressed: onLogin,
                            child: const Text('Já tenho conta'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
