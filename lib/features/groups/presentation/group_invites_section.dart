import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../domain/group_repository.dart';
import '../domain/invite_code.dart';
import 'group_providers.dart';
import 'invite_share.dart';

/// Textos e chaves de cada cartão. As chaves `invite-*` do convite individual
/// são usadas também pelos testes de integração.
final class _CardSpec {
  const _CardSpec({
    required this.prefix,
    required this.valueKey,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.noun,
    required this.empty,
    required this.generate,
    required this.generateAgain,
    required this.copy,
  });
  final String prefix, valueKey;
  final IconData icon;
  final String title, subtitle, noun, empty, generate, generateAgain, copy;
}

const _specs = {
  JoinCodeKind.group: _CardSpec(
    prefix: 'join-code',
    valueKey: 'join-code-value',
    icon: Icons.groups_outlined,
    title: 'Código do grupo',
    subtitle:
        'Para a turma toda, ideal no grupo do WhatsApp. Não expira: vale até '
        'você gerar um novo código.',
    noun: 'código',
    empty: 'Nenhum código ativo. Gere um para compartilhar.',
    generate: 'Gerar código',
    generateAgain: 'Gerar novo código',
    copy: 'Código copiado.',
  ),
  JoinCodeKind.individual: _CardSpec(
    prefix: 'invite',
    valueKey: 'invite-code',
    icon: Icons.person_add_outlined,
    title: 'Convite individual',
    subtitle:
        'Para uma pessoa, enviado no privado. Não expira: vale para uma '
        'entrada ou até você gerar outro.',
    noun: 'convite',
    empty: 'Nenhum convite individual ativo.',
    generate: 'Gerar convite',
    generateAgain: 'Gerar novo convite',
    copy: 'Convite copiado.',
  ),
};

/// Convites do grupo: código de vários usos e convite individual, ambos no
/// formato `FUT-XXXX-XXXX` e sem validade.
class GroupInvitesSection extends ConsumerStatefulWidget {
  const GroupInvitesSection({
    super.key,
    required this.uid,
    required this.group,
  });
  final String uid;
  final PeladaGroup group;
  @override
  ConsumerState<GroupInvitesSection> createState() =>
      _GroupInvitesSectionState();
}

class _GroupInvitesSectionState extends ConsumerState<GroupInvitesSection> {
  /// Cartão com uma ação em andamento; as ações dos dois ficam bloqueadas.
  JoinCodeKind? _busy;
  String? _error;

  /// Cartão onde a última falha aconteceu, para exibi-la junto da ação.
  JoinCodeKind _errorKind = JoinCodeKind.group;

  /// Hífens não separáveis mantêm o código numa linha dentro dos diálogos.
  static String _unbroken(String code) =>
      formatInviteCode(code).replaceAll('-', '‑');

  (String, String, JoinCodeKind) _key(JoinCodeKind kind) =>
      (widget.uid, widget.group.id, kind);

  void _fail(JoinCodeKind kind, String message) {
    if (!mounted) return;
    setState(() {
      _errorKind = kind;
      _error = message;
    });
  }

  Future<void> _run(JoinCodeKind kind, Future<void> Function() action) async {
    if (_busy != null) return;
    setState(() {
      _busy = kind;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      _fail(kind, errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<bool> _confirm(String title, String message, String action) async {
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            key: const Key('join-code-dialog-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('join-code-dialog-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed == true && mounted;
  }

  Future<void> _generate(JoinCodeKind kind, GroupJoinCode? current) async {
    if (_busy != null) return;
    final spec = _specs[kind]!;
    // Substituir um código ainda válido pede confirmação.
    if (current != null &&
        !current.isUsed &&
        !await _confirm(
          '${spec.generateAgain}?',
          'O ${spec.noun} ${_unbroken(current.code)} deixará de '
              'funcionar, inclusive nas mensagens já enviadas.',
          'Gerar novo',
        )) {
      return;
    }
    await _run(kind, () async {
      await ref
          .read(groupRepositoryProvider)
          .createJoinCode(widget.group.id, kind);
      ref.invalidate(groupJoinCodeProvider(_key(kind)));
    });
  }

  Future<void> _revoke(JoinCodeKind kind, GroupJoinCode current) async {
    final spec = _specs[kind]!;
    if (_busy != null ||
        !await _confirm(
          'Revogar ${spec.noun}?',
          'Ninguém mais conseguirá entrar com '
              '${_unbroken(current.code)}. Quem já entrou continua '
              'no grupo.',
          'Revogar',
        )) {
      return;
    }
    await _run(kind, () async {
      await ref
          .read(groupRepositoryProvider)
          .revokeJoinCode(widget.group.id, kind);
      ref.invalidate(groupJoinCodeProvider(_key(kind)));
    });
  }

  Future<void> _share(JoinCodeKind kind, String text) async {
    if (_busy != null) return;
    setState(() => _error = null);
    try {
      await ref
          .read(inviteSharerProvider)
          .share(text, subject: 'Convite para ${widget.group.name}');
    } catch (_) {
      _fail(
        kind,
        'Não foi possível abrir o compartilhamento. Copie e envie manualmente.',
      );
    }
  }

  Future<void> _copy(JoinCodeKind kind, String text) async {
    if (_busy != null) return;
    setState(() => _error = null);
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_specs[kind]!.copy)));
      }
    } catch (_) {
      _fail(
        kind,
        'Não foi possível copiar. Selecione o texto para copiar manualmente.',
      );
    }
  }

  Widget _cardTitle(_CardSpec spec) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(spec.icon, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(spec.title, style: theme.textTheme.titleMedium),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(spec.subtitle, style: theme.textTheme.bodySmall),
      ],
    );
  }

  String _usesText(GroupJoinCode code) {
    if (code.kind == JoinCodeKind.individual) {
      return code.isUsed ? 'Já usado' : 'Ainda não usado';
    }
    return switch (code.uses) {
      0 => 'Nenhuma entrada ainda',
      1 => '1 entrada com este código',
      final n => '$n entradas com este código',
    };
  }

  Widget _activeCode(_CardSpec spec, GroupJoinCode code) {
    final theme = Theme.of(context);
    final formatted = formatInviteCode(code.code);
    final message = joinCodeMessage(group: widget.group, code: code);
    final blocked = _busy != null || code.isUsed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SelectableText(
          formatted,
          key: Key(spec.valueKey),
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontFamily: 'Oswald',
            letterSpacing: 2,
            color: code.isUsed
                ? theme.colorScheme.onSurfaceVariant
                : theme.colorScheme.primary,
            decoration: code.isUsed ? TextDecoration.lineThrough : null,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _usesText(code),
          key: Key('${spec.prefix}-uses'),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
        if (code.isUsed) ...[
          const SizedBox(height: 8),
          Text(
            'Este convite já foi usado. Gere outro para convidar mais alguém.',
            key: Key('${spec.prefix}-used'),
            textAlign: TextAlign.center,
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ] else ...[
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: Key('${spec.prefix}-share'),
                onPressed: blocked ? null : () => _share(code.kind, message),
                icon: const Icon(Icons.share),
                label: const Text('Compartilhar'),
              ),
              OutlinedButton.icon(
                key: Key('${spec.prefix}-copy'),
                onPressed: blocked ? null : () => _copy(code.kind, formatted),
                icon: const Icon(Icons.copy),
                label: Text('Copiar ${spec.noun}'),
              ),
            ],
          ),
          TextButton(
            key: Key('${spec.prefix}-revoke'),
            onPressed: _busy != null ? null : () => _revoke(code.kind, code),
            child: Text('Revogar ${spec.noun}'),
          ),
        ],
      ],
    );
  }

  Widget _card(JoinCodeKind kind) {
    final spec = _specs[kind]!;
    final key = _key(kind);
    final joinCode = ref.watch(groupJoinCodeProvider(key));
    final current = joinCode.asData?.value;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _cardTitle(spec),
            const SizedBox(height: 16),
            joinCode.when(
              data: (code) => code == null
                  ? Text(
                      spec.empty,
                      key: Key('${spec.prefix}-empty'),
                      textAlign: TextAlign.center,
                    )
                  : _activeCode(spec, code),
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (error, _) => Column(
                children: [
                  InlineError(errorMessage(error)),
                  TextButton(
                    key: Key('${spec.prefix}-retry'),
                    onPressed: () => ref.invalidate(groupJoinCodeProvider(key)),
                    child: const Text('Tentar novamente'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              key: Key('${spec.prefix}-generate'),
              onPressed: _busy != null || joinCode.isLoading
                  ? null
                  : () => _generate(kind, current),
              icon: const Icon(Icons.autorenew),
              label: Text(
                _busy == kind
                    ? 'Aguarde...'
                    : current == null
                    ? spec.generate
                    : spec.generateAgain,
              ),
            ),
            if (_error != null && _errorKind == kind) InlineError(_error!),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Convide sua turma', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      const Text(
        'Envie o código do grupo para a turma toda ou um convite individual '
        'para uma pessoa específica.',
      ),
      const SizedBox(height: 16),
      _card(JoinCodeKind.group),
      const SizedBox(height: 12),
      _card(JoinCodeKind.individual),
    ],
  );
}
