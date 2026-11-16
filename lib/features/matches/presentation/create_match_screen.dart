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
  });
  final String groupId;
  final String timeZone;
  @override
  ConsumerState<CreateMatchScreen> createState() => _CreateMatchScreenState();
}

class _CreateMatchScreenState extends ConsumerState<CreateMatchScreen> {
  final _form = GlobalKey<FormState>();
  late final _date = TextEditingController(
    text: groupDate(
      DateTime.now().add(const Duration(days: 1)),
      widget.timeZone,
    ),
  );
  final _time = TextEditingController(text: '19:00');
  final _total = TextEditingController(text: '14');
  final _keepers = TextEditingController(text: '2');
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
    _operation ??= createOperationId();
    try {
      final matchId = await ref
          .read(matchRepositoryProvider)
          .createMatch(
            widget.groupId,
            MatchDraft(
              startsAt: parseGroupStart(
                _date.text,
                _time.text,
                widget.timeZone,
              ),
              maxPlayers: int.parse(_total.text),
              maxGoalkeepers: int.parse(_keepers.text),
            ),
            operationId: _operation!,
          );
      if (mounted) Navigator.of(context).pop(matchId);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Criar partida',
    child: Form(
      key: _form,
      onChanged: () {
        if (!_busy) _operation = null;
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Defina a próxima pelada e a reserva de vagas para goleiros.',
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
            key: const Key('match-create-submit'),
            onPressed: _busy ? null : _create,
            child: Text(_busy ? 'Criando...' : 'Criar partida'),
          ),
        ],
      ),
    ),
  );
}
