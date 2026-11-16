import '../domain/match_repository.dart';

String matchStatusLabel(MatchStatus status) => switch (status) {
  MatchStatus.aberta => 'Lista aberta',
  MatchStatus.emAndamento => 'Em andamento',
  MatchStatus.finalizada => 'Finalizada',
};
