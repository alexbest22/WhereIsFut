import 'package:material_ui/material_ui.dart';

/// Leva a carta da tela inicial até "Minha carta" (e de volta), mostrando de
/// onde a tela veio.
///
/// A [PlayerCardWidget] calcula o próprio layout a partir da largura recebida;
/// durante o voo ela é desenhada no tamanho maior e apenas redimensionada, em
/// vez de ser comprimida no retângulo intermediário.
class PlayerCardHero extends StatelessWidget {
  const PlayerCardHero({super.key, required this.uid, required this.child});
  final String uid;
  final Widget child;

  static Object tag(String uid) => 'player-card-$uid';

  @override
  Widget build(BuildContext context) => Hero(
    tag: tag(uid),
    flightShuttleBuilder: (_, _, direction, from, to) {
      final larger = direction == HeroFlightDirection.push ? to : from;
      return FittedBox(child: (larger.widget as Hero).child);
    },
    child: child,
  );
}
