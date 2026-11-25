import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'features/auth/presentation/session_gate.dart';

/// Único idioma do app. Sem ele, os textos do próprio Material (dica do botão
/// voltar, contador de caracteres, seletores de data) ficam em inglês, e é
/// isso que o leitor de tela fala.
const appLocale = Locale('pt', 'BR');

class WhereIsFutApp extends StatelessWidget {
  const WhereIsFutApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WhereIsFut',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      locale: appLocale,
      supportedLocales: const [appLocale],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const SessionGate(),
    );
  }
}
