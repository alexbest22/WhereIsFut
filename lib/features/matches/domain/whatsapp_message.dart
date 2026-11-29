/// Mensagens prontas para colar no WhatsApp: a lista de presença numerada,
/// como a turma já faz à mão, e os times depois do sorteio. Os asteriscos
/// viram negrito no WhatsApp.
library;

const _positionNames = {
  'goleiro': 'Goleiro',
  'fixo': 'Fixo',
  'ala': 'Ala',
  'pivo': 'Pivô',
};

/// Lista de presença com as vagas livres numeradas, para quem lê ver quantas
/// sobram, e a fila de espera de cada categoria.
String attendanceListMessage({
  required String groupName,
  required String location,
  required String when,
  required List<String> line,
  required int lineCapacity,
  required List<String> keepers,
  required int keeperCapacity,
  List<String> lineWaiting = const [],
  List<String> keeperWaiting = const [],
  required String siteUrl,
}) {
  List<String> numbered(List<String> names, int capacity) => [
    for (
      var i = 0;
      i < (names.length > capacity ? names.length : capacity);
      i++
    )
      '${i + 1}. ${i < names.length ? names[i] : ''}'.trimRight(),
  ];
  final place = location.trim();
  return [
    '⚽ *${groupName.trim()}*',
    '🗓️ $when',
    if (place.isNotEmpty) '📍 $place',
    '',
    '*Linha (${line.length}/$lineCapacity)*',
    ...numbered(line, lineCapacity),
    if (keeperCapacity > 0 || keepers.isNotEmpty) ...[
      '',
      '*Goleiros (${keepers.length}/$keeperCapacity)*',
      ...numbered(keepers, keeperCapacity),
    ],
    if (lineWaiting.isNotEmpty) ...[
      '',
      '*Espera de linha*',
      ...numbered(lineWaiting, 0),
    ],
    if (keeperWaiting.isNotEmpty) ...[
      '',
      '*Espera de goleiros*',
      ...numbered(keeperWaiting, 0),
    ],
    '',
    'Confirme sua presença no WhereIsFut: $siteUrl',
  ].join('\n');
}

/// Jogador de um time sorteado, na ordem em que a tela mostra.
typedef SharedTeamPlayer = ({String name, String position});

/// Times sorteados, com o goleiro marcado e a média de força de cada um.
String teamsMessage({
  required String groupName,
  required String when,
  required Map<String, List<SharedTeamPlayer>> teams,
  Map<String, String> averages = const {},
  required String siteUrl,
}) {
  final ids = teams.keys.toList()..sort();
  return [
    '⚽ *${groupName.trim()}* · times sorteados',
    '🗓️ $when',
    for (final id in ids) ...[
      '',
      averages[id] == null
          ? '*Time $id*'
          : '*Time $id* · média ${averages[id]}',
      for (final p in teams[id]!)
        p.position == 'goleiro'
            ? '🧤 ${p.name} (Goleiro)'
            : '• ${p.name} (${_positionNames[p.position] ?? p.position})',
    ],
    '',
    'Times sorteados com equilíbrio pelo WhereIsFut: $siteUrl',
  ].join('\n');
}
