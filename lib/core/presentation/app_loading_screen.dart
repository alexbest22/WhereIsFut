import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Tela de carregamento da abertura do app.
///
/// Repete o visual do carregamento em HTML de `web/index.html` (fundo, marca
/// e indicador), para que a troca para o Flutter no navegador não pisque.
class AppLoadingScreen extends StatelessWidget {
  const AppLoadingScreen({super.key, this.label = 'Carregando'});

  /// Texto lido por leitores de tela enquanto o indicador gira.
  final String label;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'WhereIsFut',
            style: TextStyle(
              fontFamily: 'Oswald',
              fontSize: 32,
              fontWeight: FontWeight.w600,
              letterSpacing: .5,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 24),
          SizedBox.square(
            dimension: 28,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              semanticsLabel: label,
            ),
          ),
        ],
      ),
    ),
  );
}
