import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/utils/group_time.dart';
import '../../../core/utils/operation_id.dart';
import '../domain/match_repository.dart';
import 'match_providers.dart';

class CreateMatchScreen extends ConsumerStatefulWidget {
  const CreateMatchScreen({
    super.key,
    required this.groupId,
    required this.timeZone,
    this.match,
    this.suggestion,
  });
  final String groupId;
  final String timeZone;

  /// Partida aberta a editar; sem ela, a tela cria uma partida nova.
  final FootballMatch? match;

  /// Valores iniciais da partida nova: a próxima data do horário semanal do
  /// grupo e as vagas da partida semanal.
  final MatchDraft? suggestion;
  @override
  ConsumerState<CreateMatchScreen> createState() => _CreateMatchScreenState();
}

class _CreateMatchScreenState extends ConsumerState<CreateMatchScreen> {
  final _form = GlobalKey<FormState>();
  late final DateTime? _start =
      widget.match?.startsAt ?? widget.suggestion?.startsAt;
  late final _date = TextEditingController(
    text: groupDate(
      _start ?? DateTime.now().add(const Duration(days: 1)),
      widget.timeZone,
    ),
  );
  late final _time = TextEditingController(
    text: _start == null ? '19:00' : groupTime(_start, widget.timeZone),
  );
  late final _total = TextEditingController(
    text: '${widget.match?.maxPlayers ?? widget.suggestion?.maxPlayers ?? 14}',
  );
  late final _keepers = TextEditingController(
    text:
        '${widget.match?.maxGoalkeepers ?? widget.suggestion?.maxGoalkeepers ?? 2}',
  );
  bool get _editing => widget.match != null;
  String? _operation;
  String? _error;
  bool _busy = false;
  @override
  void dispose() {
    _date.dispose();
    _time.dispose();
    _total.dispose();
    _keepers.dispose();
    super.dispose();
  }

  String? _validateDate(String? _) {
    try {
      final date = parseGroupStart(_date.text, _time.text, widget.timeZone);
      if (!date.isAfter(DateTime.now()) ||
          date.isAfter(DateTime.now().add(const Duration(days: 365)))) {
        return 'Escolha uma data futura nos próximos 365 dias.';
      }
      return null;
    } catch (error) {
      return 'Use uma data existente (dd/MM/aaaa) e hora HH:mm.';
    }
  }

  Future<void> _create() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final draft = MatchDraft(
      startsAt: parseGroupStart(_date.text, _time.text, widget.timeZone),
      maxPlayers: int.parse(_total.text),
      maxGoalkeepers: int.parse(_keepers.text),
    );
    final repository = ref.read(matchRepositoryProvider);
    try {
      final String matchId;
      if (_editing) {
        matchId = widget.match!.id;
        await repository.updateMatch(widget.groupId, matchId, draft);
      } else {
        _operation ??= createOperationId();
        matchId = await repository.createMatch(
          widget.groupId,
          draft,
          operationId: _operation!,
        );
      }
      if (mounted) Navigator.of(context).pop(matchId);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: _editing ? 'Editar partida' : 'Criar partida',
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
                ? 'As vagas não podem ficar abaixo dos confirmados. Se houver vagas novas, a fila de espera é promovida na ordem de chegada.'
                : 'Defina a próxima pelada e a reserva de vagas para goleiros.',
          ),
          const SizedBox(height: 8),
          Text('Horários no fuso do grupo: ${widget.timeZone}'),
          const SizedBox(height: 24),
          TextFormField(
            key: const Key('match-date'),
            controller: _date,
            enabled: !_busy,
            keyboardType: TextInputType.datetime,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Data (dd/MM/aaaa)',
              border: OutlineInputBorder(),
            ),
            validator: _validateDate,
          ),
          const SizedBox(height: 20),
          TextFormField(
            key: const Key('match-time'),
            controller: _time,
            enabled: !_busy,
            keyboardType: TextInputType.datetime,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Horário (HH:mm)',
              border: OutlineInputBorder(),
            ),
            validator: _validateDate,
          ),
          const SizedBox(height: 20),
          TextFormField(
            key: const Key('match-total'),
            controller: _total,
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
            key: const Key('match-keepers'),
            controller: _keepers,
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
              final total = int.tryParse(_total.text) ?? 0;
              return number == null || number < 0 || number > total
                  ? 'Use de zero até o total de vagas.'
                  : null;
            },
          ),
          const SizedBox(height: 12),
          const Text(
            'As vagas reservadas para goleiros não se convertem automaticamente em vagas de linha.',
          ),
          if (_error != null) InlineError(_error!),
          const SizedBox(height: 24),
          FilledButton(
            key: Key(_editing ? 'match-edit-submit' : 'match-create-submit'),
            onPressed: _busy ? null : _create,
            child: Text(
              _editing
                  ? (_busy ? 'Salvando...' : 'Salvar alterações')
                  : (_busy ? 'Criando...' : 'Criar partida'),
            ),
          ),
        ],
      ),
    ),
  );
}
