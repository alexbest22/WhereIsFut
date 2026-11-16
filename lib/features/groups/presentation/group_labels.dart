import '../domain/group_repository.dart';

const weekdays = [
  'Domingo',
  'Segunda-feira',
  'Terça-feira',
  'Quarta-feira',
  'Quinta-feira',
  'Sexta-feira',
  'Sábado',
];
String roleLabel(GroupRole role) => switch (role) {
  GroupRole.proprietario => 'Proprietário',
  GroupRole.administrador => 'Administrador',
  GroupRole.jogador => 'Jogador',
};
