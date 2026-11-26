import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'app.dart';
import 'core/config/emulator_config.dart';
import 'core/firebase/firebase_providers.dart';
import 'core/firebase/firebase_services.dart';

Future<void> main() async {
  if (usesAppBackGesture) setUrlStrategy(null);
  WidgetsFlutterBinding.ensureInitialized();
  final services = await FirebaseServices.initialize(
    EmulatorConfig.fromEnvironment(),
  );
  runApp(
    ProviderScope(
      overrides: [firebaseServicesProvider.overrideWithValue(services)],
      child: const WhereIsFutApp(),
    ),
  );
}

/// No iPhone (Safari e app da Tela de Início), o app não cria entradas no
/// histórico do navegador.
///
/// Com o histórico ligado, o Flutter web mantém uma entrada "de origem" atrás
/// da tela atual. Puxar pela lateral fazia o iOS voltar para ela e exibir a
/// foto que guardou da abertura do app, como se a página recarregasse, até o
/// Flutter repor a entrada. Sem entrada para onde voltar, o gesto da lateral
/// fica com o próprio app: no iPhone as telas usam a transição do iOS, que
/// acompanha o dedo e mostra a tela anterior de verdade.
///
/// Fora do iPhone nada muda: no Android e no computador, o voltar do
/// navegador continua fechando a tela atual do app.
bool get usesAppBackGesture =>
    kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
