import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/utils/operation_id.dart';
import '../domain/group_repository.dart';
import 'group_providers.dart';
import 'group_labels.dart';

class CreateGroupScreen extends ConsumerStatefulWidget {
  const CreateGroupScreen({super.key, this.group});

  /// Grupo a editar; sem ele, a tela cria um grupo novo.
  final PeladaGroup? group;
  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.group?.name);
  late final _location = TextEditingController(text: widget.group?.location);
  late final _time = TextEditingController(
    text: widget.group?.startTime ?? '19:00',
  );
  late int _day = widget.group?.weekday ?? 6;
  late bool _weekly = widget.group?.weeklyMatch?.enabled ?? false;
  late final _weeklyPlayers = TextEditingController(
    text: '${widget.group?.weeklyMatch?.maxPlayers ?? defaultWeeklyPlayers}',
  );
  late final _weeklyKeepers = TextEditingController(
    text:
        '${widget.group?.weeklyMatch?.maxGoalkeepers ?? defaultWeeklyGoalkeepers}',
  );
  bool get _editing => widget.group != null;
  String? _operation;
  String? _error;
  bool _busy = false;
  @override
  void dispose() {
    _name.dispose();
    _location.dispose();
    _time.dispose();
    _weeklyPlayers.dispose();
    _weeklyKeepers.dispose();
    super.dispose();
  }

  /// Só grava a partida semanal quando ligada ou já configurada antes; ao
  /// desligar, as vagas ficam guardadas para quando ela voltar.
  WeeklyMatchSettings? get _weeklyDraft {
    final current = widget.group?.weeklyMatch;
    if (!_weekly && current == null) return null;
    final players = int.tryParse(_weeklyPlayers.text);
    final keepers = int.tryParse(_weeklyKeepers.text);
    final valid =
        players != null &&
        keepers != null &&
        players >= 1 &&
        players <= 100 &&
        keepers >= 0 &&
        keepers <= players;
    return WeeklyMatchSettings(
      enabled: _weekly,
      maxPlayers: valid ? players : current?.maxPlayers ?? defaultWeeklyPlayers,
      maxGoalkeepers: valid
          ? keepers
          : current?.maxGoalkeepers ?? defaultWeeklyGoalkeepers,
    );
  }

  Future<void> _create() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final draft = GroupDraft(
      name: _name.text.trim(),
      location: _location.text.trim(),
      weekday: _day,
      startTime: _time.text.trim(),
      // A tela não muda o fuso: a edição preserva o do grupo.
      timeZone: widget.group?.timeZone ?? 'America/Bahia',
      weeklyMatch: _weeklyDraft,
    );
    final repository = ref.read(groupRepositoryProvider);
    try {
      final PeladaGroup group;
      if (_editing) {
        group = await repository.updateGroup(widget.group!.id, draft);
      } else {
        _operation ??= createOperationId();
        group = await repository.createGroup(draft, operationId: _operation!);
      }
      if (mounted) Navigator.of(context).pop(group);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: _editing ? 'Editar grupo' : 'Criar grupo',
    child: Form(
      key: _form,
      onChanged: () {
        if (!_busy) _operation = null;
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _editing
                ? 'As mudanças aparecem para todos os integrantes.'
                : 'Você será o proprietário e poderá convidar sua turma.',
          ),
          const SizedBox(height: 24),
          TextFormField(
            key: const Key('group-name'),
            controller: _name,
            enabled: !_busy,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Nome do grupo',
              border: OutlineInputBorder(),
            ),
            textInputAction: TextInputAction.next,
            validator: (value) => (value?.trim().isEmpty ?? true)
                ? 'Informe o nome do grupo.'
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('group-location'),
            controller: _location,
            enabled: !_busy,
            maxLength: 160,
            decoration: const InputDecoration(
              labelText: 'Local da pelada',
              // O botão "Abrir no mapa" busca este texto no Google Maps e no
              // Waze; rua, bairro e cidade levam direto ao lugar.
              helperText:
                  'Inclua rua, bairro e cidade para abrir certo no mapa.',
              helperMaxLines: 3,
              border: OutlineInputBorder(),
            ),
            textInputAction: TextInputAction.next,
            validator: (value) =>
                (value?.trim().isEmpty ?? true) ? 'Informe o local.' : null,
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            initialValue: _day,
            decoration: const InputDecoration(
              labelText: 'Dia da semana',
              border: OutlineInputBorder(),
            ),
            items: List.generate(
              7,
              (day) => DropdownMenuItem(value: day, child: Text(weekdays[day])),
            ),
            onChanged: _busy
                ? null
                : (value) => setState(() {
                    _day = value!;
                    _operation = null;
                  }),
          ),
          const SizedBox(height: 20),
          TextFormField(
            key: const Key('group-time'),
            controller: _time,
            enabled: !_busy,
            decoration: const InputDecoration(
              labelText: 'Horário semanal',
              hintText: '19:00',
              border: OutlineInputBorder(),
            ),
            keyboardType: TextInputType.datetime,
            textInputAction: _weekly
                ? TextInputAction.next
                : TextInputAction.done,
            onFieldSubmitted: (_) => _weekly ? null : _create(),
            validator: (value) =>
                RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$')
                    .hasMatch(value?.trim() ?? '')
                ? null
                : 'Use o formato HH:mm.',
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            key: const Key('group-weekly'),
            contentPadding: EdgeInsets.zero,
            value: _weekly,
            onChanged: _busy
                ? null
                : (value) => setState(() {
                    _weekly = value;
                    _operation = null;
                  }),
            title: const Text('Criar a partida toda semana'),
            subtitle: const Text(
              'A lista abre 3 dias antes do horário, quando um responsável '
              'abrir o grupo. Uma semana cancelada não volta.',
            ),
          ),
          if (_weekly) ...[
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('group-weekly-total'),
              controller: _weeklyPlayers,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Total de vagas (inclui goleiros)',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final number = int.tryParse(value ?? '');
                return number == null || number < 1 || number > 100
                    ? 'Use de 1 a 100 vagas.'
                    : null;
              },
            ),
            const SizedBox(height: 20),
            TextFormField(
              key: const Key('group-weekly-keepers'),
              controller: _weeklyKeepers,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _create(),
              decoration: const InputDecoration(
                labelText: 'Vagas reservadas para goleiros',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final number = int.tryParse(value ?? '');
                final total = int.tryParse(_weeklyPlayers.text) ?? 0;
                return number == null || number < 0 || number > total
                    ? 'Use de zero até o total de vagas.'
                    : null;
              },
            ),
          ],
          if (_error != null) InlineError(_error!),
          const SizedBox(height: 24),
          FilledButton(
            key: Key(_editing ? 'group-edit-submit' : 'group-create-submit'),
            onPressed: _busy ? null : _create,
            child: Text(
              _editing
                  ? (_busy ? 'Salvando...' : 'Salvar alterações')
                  : (_busy ? 'Criando...' : 'Criar grupo'),
            ),
          ),
        ],
      ),
    ),
  );
}
