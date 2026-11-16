import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../domain/profile_repository.dart';
import 'auth_providers.dart';

const positionLabels = {
  'goleiro': 'Goleiro',
  'fixo': 'Fixo',
  'ala': 'Ala',
  'pivo': 'Pivô',
};

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({
    super.key,
    required this.uid,
    this.profile,
    this.requiredProfile = false,
  });
  final String uid;
  final UserProfile? profile;
  final bool requiredProfile;
  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.profile?.name ?? '',
  );
  late final TextEditingController _nickname = TextEditingController(
    text: widget.profile?.nickname ?? '',
  );
  late String _position = widget.profile?.position ?? 'ala';
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _name.dispose();
    _nickname.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(profileRepositoryProvider)
          .saveProfile(
            UserProfile(
              uid: widget.uid,
              name: _name.text.trim(),
              nickname: _nickname.text.trim(),
              position: _position,
            ),
          );
      ref.invalidate(profileProvider(widget.uid));
      if (mounted && !widget.requiredProfile) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    try {
      await ref.read(authRepositoryProvider).signOut();
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: widget.requiredProfile ? 'Complete seu perfil' : 'Meu perfil',
    actions: widget.requiredProfile
        ? [
            IconButton(
              tooltip: 'Sair',
              onPressed: _busy ? null : _logout,
              icon: const Icon(Icons.logout),
            ),
          ]
        : null,
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Conte como você quer ser chamado nas peladas.'),
          const SizedBox(height: 24),
          TextFormField(
            key: const Key('profile-name'),
            controller: _name,
            enabled: !_busy,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Nome',
              border: OutlineInputBorder(),
            ),
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            validator: (value) =>
                (value?.trim().isEmpty ?? true) ? 'Informe seu nome.' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('profile-nickname'),
            controller: _nickname,
            enabled: !_busy,
            maxLength: 30,
            decoration: const InputDecoration(
              labelText: 'Apelido (opcional)',
              border: OutlineInputBorder(),
            ),
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: const Key('profile-position'),
            initialValue: _position,
            decoration: const InputDecoration(
              labelText: 'Posição preferida',
              border: OutlineInputBorder(),
            ),
            items: positionLabels.entries
                .map(
                  (entry) => DropdownMenuItem(
                    value: entry.key,
                    child: Text(entry.value),
                  ),
                )
                .toList(),
            onChanged: _busy
                ? null
                : (value) => setState(() => _position = value!),
          ),
          if (_error != null) InlineError(_error!),
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('profile-save'),
            onPressed: _busy ? null : _save,
            child: Text(_busy ? 'Salvando...' : 'Salvar perfil'),
          ),
        ],
      ),
    ),
  );
}
