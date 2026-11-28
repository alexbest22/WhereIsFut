import 'dart:typed_data';

import '../data/avatar_picker.dart';
import '../../cards/domain/player_attributes.dart';
import '../../../core/widgets/avatar_image.dart';
import '../../../core/widgets/player_card_widget.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/presentation/privacy_policy_link.dart';
import '../domain/profile_repository.dart';
import 'auth_providers.dart';
import '../../reminders/presentation/reminder_settings_section.dart';
import 'card_photo_preview_sheet.dart';
import 'delete_account_section.dart';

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
    this.initialAvatar,
  });
  final String uid;
  final UserProfile? profile;
  final bool requiredProfile;
  final Uint8List? initialAvatar;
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
  bool _photoBusy = false, _removePhoto = false;
  Uint8List? _photo;
  @override
  void initState() {
    super.initState();
    // A foto recuperada pela tela inicial também passa pela prévia na carta.
    final recovered = widget.initialAvatar;
    if (recovered == null) {
      Future.microtask(_recoverPhoto);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _review(recovered);
      });
    }
  }

  Future<void> _recoverPhoto() async {
    try {
      final bytes = await ref.read(avatarPickerProvider).recover(widget.uid);
      if (bytes != null && mounted) await _review(bytes);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    }
  }

  /// Mostra a foto recortada na carta antes de aplicá-la ao formulário.
  /// Retorna `true` quando a pessoa pede para escolher outra foto.
  Future<bool> _review(Uint8List bytes) async {
    final choice = await CardPhotoPreviewSheet.show(
      context,
      uid: widget.uid,
      name: _nickname.text.trim().isEmpty
          ? _name.text.trim()
          : _nickname.text.trim(),
      position: _position,
      attributes:
          ref.read(careerProvider(widget.uid)).asData?.value.attributes ??
          widget.profile?.attributes ??
          const PlayerAttributes(),
      photo: bytes,
    );
    if (!mounted) return false;
    if (choice == CardPhotoChoice.use) {
      setState(() {
        _photo = bytes;
        _removePhoto = false;
      });
    }
    return choice == CardPhotoChoice.pickAnother;
  }

  Future<void> _pickPhoto() async {
    final source = await showModalBottomSheet<AvatarSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const Key('avatar-camera'),
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Câmera'),
              onTap: () => Navigator.pop(context, AvatarSource.camera),
            ),
            ListTile(
              key: const Key('avatar-gallery'),
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Galeria'),
              onTap: () => Navigator.pop(context, AvatarSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    setState(() {
      _photoBusy = true;
      _error = null;
    });
    var again = false;
    try {
      final bytes = await ref
          .read(avatarPickerProvider)
          .pick(context, widget.uid, source);
      if (bytes != null && mounted) again = await _review(bytes);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
    if (again && mounted) await _pickPhoto();
  }

  String? _error;
  @override
  void dispose() {
    _name.dispose();
    _nickname.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || _photoBusy || !_form.currentState!.validate()) return;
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
              attributes:
                  widget.profile?.attributes ?? const PlayerAttributes(),
            ),
            avatarBytes: _photo,
            removeAvatar: _removePhoto,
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
  Widget build(BuildContext context) {
    final avatar = ref.watch(avatarProvider(widget.uid));
    final career = ref.watch(careerProvider(widget.uid)).asData?.value;
    final image = _removePhoto ? null : (_photo ?? avatar.asData?.value);
    return FormPage(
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
            const SizedBox(height: 20),
            Center(
              child: Semantics(
                label: 'Foto de perfil',
                child: SizedBox(
                  width: 96,
                  height: 96,
                  child: ClipOval(
                    child: AvatarImage(
                      key: const Key('profile-avatar'),
                      bytes: image,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('profile-add-photo'),
              onPressed: _busy || _photoBusy ? null : _pickPhoto,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(
                _photoBusy
                    ? 'Preparando foto...'
                    : image == null
                    ? 'Adicionar foto'
                    : 'Alterar foto',
              ),
            ),
            if (image != null)
              TextButton(
                key: const Key('profile-remove-photo'),
                onPressed: _busy || _photoBusy
                    ? null
                    : () => setState(() {
                        _photo = null;
                        _removePhoto = true;
                      }),
                child: const Text('Remover foto'),
              ),
            const Text(
              'A mesma foto aparece na sua carta.',
              textAlign: TextAlign.center,
            ),
            if (avatar.hasError)
              TextButton(
                onPressed: () => ref.invalidate(avatarProvider(widget.uid)),
                child: const Text('Tentar carregar foto novamente'),
              ),
            const SizedBox(height: 24),
            TextFormField(
              key: const Key('profile-name'),
              onChanged: (_) => setState(() {}),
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
              onChanged: (_) => setState(() {}),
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
              onPressed: _busy || _photoBusy ? null : _save,
              child: Text(_busy ? 'Salvando...' : 'Salvar perfil'),
            ),
            const SizedBox(height: 32),
            Text(
              'Sua carta',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            Center(
              child: PlayerCardWidget(
                key: const Key('profile-card-preview'),
                uid: widget.uid,
                name: _nickname.text.trim().isEmpty
                    ? _name.text.trim()
                    : _nickname.text.trim(),
                position: _position,
                attributes:
                    career?.attributes ??
                    widget.profile?.attributes ??
                    const PlayerAttributes(),
                photo: image,
              ),
            ),
            if (!widget.requiredProfile) ...[
              const SizedBox(height: 32),
              const ReminderSettingsSection(),
            ],
            // Também no perfil obrigatório: se a exclusão parar depois de
            // apagar o perfil, a pessoa volta aqui e conclui.
            DeleteAccountSection(uid: widget.uid, enabled: !_busy),
            const SizedBox(height: 16),
            const Center(child: PrivacyPolicyLink()),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
