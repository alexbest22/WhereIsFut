import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/form_page.dart';
import '../../groups/presentation/pending_invite.dart';
import '../domain/auth_repository.dart';
import 'auth_providers.dart';

class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key, required this.user});
  final SessionUser user;

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen>
    with WidgetsBindingObserver {
  Timer? _cooldown;
  int _seconds = 0;
  bool _sending = false, _checking = false, _leaving = false, _sent = false;
  String? _error, _notice;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_send());
    });
  }

  @override
  void dispose() {
    _cooldown?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_check(silent: true));
  }

  String _message(Object error, String fallback) {
    if (error is FirebaseAuthException) {
      return switch (error.code) {
        'too-many-requests' => 'Muitas tentativas. Aguarde antes de reenviar.',
        'network-request-failed' =>
          'Sem conexão. Confira sua internet e tente novamente.',
        'user-disabled' ||
        'user-not-found' ||
        'user-token-expired' ||
        'invalid-user-token' =>
          'Sua sessão não está disponível. Saia e entre novamente.',
        _ => fallback,
      };
    }
    return error is StateError ? error.message.toString() : fallback;
  }

  Future<void> _send() async {
    if (_sending || _leaving || _seconds > 0) return;
    setState(() {
      _sending = true;
      _seconds = 60;
      _error = null;
      _notice = null;
    });
    _cooldown?.cancel();
    _cooldown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      setState(() => _seconds--);
      if (_seconds <= 0) timer.cancel();
    });
    try {
      await ref
          .read(authRepositoryProvider)
          .sendEmailVerification(widget.user.uid);
      if (mounted) setState(() => _sent = true);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = _message(
            error,
            'Não foi possível enviar o e-mail. Tente reenviar em instantes.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _check({bool silent = false}) async {
    if (_checking || _leaving) return;
    setState(() {
      _checking = true;
      if (!silent) {
        _error = null;
        _notice = null;
      }
    });
    try {
      final user = await ref
          .read(authRepositoryProvider)
          .reloadVerification(widget.user.uid);
      if (!mounted) return;
      if (user.emailVerified) {
        ref.invalidate(sessionProvider);
      } else if (!silent) {
        setState(
          () => _notice = 'Seu e-mail ainda não foi confirmado. Abra a mensagem e toque no link de confirmação.',
        );
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = _message(
            error,
            'Não foi possível conferir a confirmação. Tente novamente.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _confirmDelete() async {
    if (_leaving) return;
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Excluir cadastro?'),
        content: Text(
          'O cadastro de ${widget.user.email ?? 'este endereço'} ainda não foi confirmado e será excluído. Você poderá criar uma conta com outro e-mail.',
        ),
        actions: [
          TextButton(
            key: const Key('verify-delete-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('verify-delete-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _leaving) return;
    final repository = ref.read(authRepositoryProvider);
    final notice = ref.read(signedOutNoticeProvider.notifier);
    setState(() {
      _leaving = true;
      _error = null;
      _notice = null;
    });
    try {
      // A sessão pode terminar antes do retorno da exclusão: o aviso precisa
      // estar pronto para a tela de entrada.
      notice.set('Cadastro excluído. Crie sua conta com outro e-mail.');
      final deleted = await repository.deleteUnverifiedAccount(widget.user.uid);
      if (!deleted) {
        notice.set(
          'Você saiu da conta. O cadastro não confirmado será removido automaticamente.',
        );
        await repository.signOut();
      }
    } catch (error) {
      notice.set(null);
      if (mounted) {
        setState(
          () => _error = _message(
            error,
            'Não foi possível excluir o cadastro. Tente novamente.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _leaving = false);
    }
  }

  Future<void> _leave() async {
    if (_leaving) return;
    setState(() => _leaving = true);
    try {
      await ref.read(authRepositoryProvider).signOut();
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = _message(
            error,
            'Não foi possível sair. Tente novamente.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _leaving = false);
    }
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Confirme seu e-mail',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(
          Icons.mark_email_unread_outlined,
          size: 64,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 24),
        Text(
          'Falta confirmar seu e-mail',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 12),
        Text(
          widget.user.email ?? 'Entre novamente para conferir seu endereço.',
          key: const Key('verify-address'),
        ),
        const SizedBox(height: 16),
        Text(
          _sending
              ? 'Enviando o link de confirmação...'
              : _sent
              ? 'Enviamos um link para esse endereço. Abra a mensagem e confirme seu e-mail para continuar.'
              : 'Confirme que esse endereço é seu para completar o cadastro e acessar sua turma.',
        ),
        const SizedBox(height: 12),
        const Text(
          'Confira também a pasta de spam. Depois de abrir o link, volte ao WhereIsFut.',
        ),
        const PendingInviteNotice(
          margin: EdgeInsets.only(top: 16),
          message: 'O convite continua guardado. Depois de confirmar o e-mail e preencher o perfil, você entra no grupo.',
        ),
        if (_notice != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(_notice!, key: const Key('verify-notice')),
          ),
        if (_error != null) InlineError(_error!),
        const SizedBox(height: 24),
        FilledButton(
          key: const Key('verify-check'),
          onPressed: _checking || _leaving ? null : () => _check(),
          child: Text(_checking ? 'Conferindo...' : 'Já confirmei meu e-mail'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          key: const Key('verify-resend'),
          onPressed: _sending || _leaving || _seconds > 0 ? null : _send,
          child: Text(
            _seconds > 0 ? 'Reenviar em ${_seconds}s' : 'Reenviar e-mail',
          ),
        ),
        TextButton(
          key: const Key('verify-signout'),
          onPressed: _leaving ? null : _leave,
          child: const Text('Sair e usar outra conta'),
        ),
        if (widget.user.canDeleteUnverified)
          TextButton(
            key: const Key('verify-delete'),
            onPressed: _leaving ? null : _confirmDelete,
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Excluir cadastro e usar outro e-mail'),
          ),
      ],
    ),
  );
}
