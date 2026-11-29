import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../domain/invite_code.dart';
import 'group_providers.dart';

class JoinGroupScreen extends ConsumerStatefulWidget {
  const JoinGroupScreen({super.key, this.invite});

  /// Convite recebido pelo link: o campo já abre preenchido, e a entrada
  /// espera a pessoa tocar em "Entrar no grupo".
  final InviteInput? invite;
  @override
  ConsumerState<JoinGroupScreen> createState() => _JoinGroupScreenState();
}

class _JoinGroupScreenState extends ConsumerState<JoinGroupScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    if (widget.invite case final invite?) {
      _code.text = invite.display;
      _notice = 'Código recebido pelo link do convite.';
      return;
    }
    // Quem copiou a mensagem do convite encontra o campo já preenchido. No
    // navegador, ler a área de transferência sem toque abre um pedido de
    // permissão ou falha; lá o usuário usa o botão de colar.
    if (!kIsWeb) _fromClipboard(automatic: true);
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _fromClipboard({required bool automatic}) async {
    String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (_) {
      text = null;
    }
    if (!mounted || _busy) return;
    final found = text == null ? null : InviteInput.find(text);
    if (found == null) {
      if (!automatic) {
        setState(
          () => _notice = 'Nenhum código encontrado na área de transferência. Copie a mensagem recebida e tente de novo.',
        );
      }
      return;
    }
    if (automatic && _code.text.trim().isNotEmpty) return;
    _code.text = found.display;
    setState(() {
      _error = null;
      _notice = 'Código colado da área de transferência.';
    });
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
            // Hífens não separáveis mantêm o exemplo na mesma linha.
            'Digite o código que você recebeu (ex.: FUT‑K7M2‑QX9P) ou cole a mensagem do convite.',
          ),
          const SizedBox(height: 24),
          TextFormField(
            key: const Key('invite-input'),
            controller: _code,
            enabled: !_busy,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Código do convite',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                key: const Key('invite-paste'),
                tooltip: 'Colar da área de transferência',
                onPressed: _busy
                    ? null
                    : () => _fromClipboard(automatic: false),
                icon: const Icon(Icons.content_paste),
              ),
            ),
            textInputAction: TextInputAction.done,
            onChanged: (_) {
              if (_notice != null || _error != null) {
                setState(() {
                  _notice = null;
                  _error = null;
                });
              }
            },
            onFieldSubmitted: (_) => _join(),
            validator: (value) => InviteInput.parse(value ?? '') == null
                ? 'Confira o código: ele segue o formato FUT-XXXX-XXXX.'
                : null,
          ),
          if (_notice != null) ...[
            const SizedBox(height: 8),
            Text(
              _notice!,
              key: const Key('invite-notice'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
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
