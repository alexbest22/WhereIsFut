# WhereIsFut

Aplicativo Flutter para organizar grupos de futebol e futsal, vagas, equipes e resultados das peladas.

## Estado atual

Base Android com tema, tela inicial, Riverpod e repositórios de autenticação, grupos e partidas. Authentication, Firestore e Functions funcionam localmente com dados fictícios. As telas de login/grupos e os fluxos de presença, convites, equipes e súmula ainda serão implementados. O aplicativo inicializa somente o projeto demonstrativo `demo-whereisfut`, sem recursos de nuvem.

## Ambiente de referência

| Ferramenta | Versão/configuração |
| --- | --- |
| Flutter | 3.50.0, canal stable |
| Dart | 3.14.0, incluído no Flutter |
| Java para Android | JDK 17 (Eclipse Temurin) |
| Java para Firebase | JDK 21, selecionado pelo script local |
| Node.js / npm | Node 24.12 ou superior na linha 24; referência 24.19.0 / npm 11.17.0 |
| Android SDK | Platform 36 e Build-Tools 36.0.0 |
| NDK | 28.2.13676358, usado pelo template Flutter |
| Dispositivo de desenvolvimento | AVD `WhereIsFut_Leve_API_30`, Android 11/API 30, Google APIs x86_64, 2 GB de RAM |
| Editor | VS Code com as extensões Dart e Flutter |

O arquivo `.flutter-version` registra a versão usada como referência; ele não seleciona automaticamente uma instalação do SDK.

## Preparar o ambiente

1. Instale [Git](https://git-scm.com/downloads), [Flutter](https://docs.flutter.dev/install/manual) e um JDK 17, como [Eclipse Temurin](https://adoptium.net/installation).
2. Instale o Android SDK e seus componentes seguindo a [configuração Android para Flutter](https://docs.flutter.dev/platform-integration/android/setup). É possível usar Android Studio ou as ferramentas de linha de comando.
3. Adicione `flutter/bin`, `JAVA_HOME/bin`, `ANDROID_HOME/platform-tools`, `ANDROID_HOME/emulator` e `ANDROID_HOME/cmdline-tools/latest/bin` ao PATH do usuário.
4. Configure `JAVA_HOME` e `ANDROID_HOME` com as pastas reais da sua instalação. Feche e reabra o terminal/VS Code após alterar o PATH.

Nesta máquina, o SDK Flutter e o JDK foram instalados em pastas do usuário fora do OneDrive; o SDK Android usa o diretório padrão do perfil. Se necessário, prepare o terminal PowerShell atual assim:

```powershell
$env:JAVA_HOME = "$env:USERPROFILE\develop\jdk-17"
$env:ANDROID_HOME = "$env:LOCALAPPDATA\Android\Sdk"
$env:Path = "$env:USERPROFILE\develop\flutter\bin;$env:JAVA_HOME\bin;$env:ANDROID_HOME\platform-tools;$env:ANDROID_HOME\emulator;$env:ANDROID_HOME\cmdline-tools\latest\bin;$env:Path"
flutter config --android-sdk "$env:ANDROID_HOME" --jdk-dir "$env:JAVA_HOME"
flutter doctor -v
```

Adapte os caminhos em outros computadores. SDKs, emuladores, caches e credenciais não são distribuídos pelo repositório.

Com Android Command-line Tools 23, os componentes podem ser instalados pelo Android CLI:

```powershell
android sdk install platforms/android-34 platforms/android-36 build-tools/36.0.0 emulator system-images/android-30/google_apis/x86_64 ndk/28.2.13676358
```

Confira e aceite as licenças apresentadas pelas ferramentas. Verifique a seção Android toolchain no `flutter doctor -v`. Android Studio não é necessário para executar os comandos deste README quando o SDK de linha de comando está configurado.

## Preparar o backend local

Instale [Node.js 24 LTS](https://nodejs.org/en/download) e JDK 21. Mantenha o JDK 17 configurado para o Flutter/Android. O script Firebase busca o JDK em `FIREBASE_JAVA_HOME`, em `~/develop/jdk-21`, em `JAVA_HOME` ou no PATH, exigindo versão 21 ou superior. Nesta máquina o JDK 21 já está em `~/develop/jdk-21`.

Na raiz do projeto, instale as dependências e inicie os serviços:

```powershell
flutter pub get
npm ci
# Se o JDK 21 estiver em outra pasta, adapte:
$env:FIREBASE_JAVA_HOME = "$env:USERPROFILE\develop\jdk-21"
npm run emulators:start
```

Mantenha esse terminal aberto. No primeiro uso a CLI baixa os binários dos emuladores; o download requer internet. Não é necessário fazer `firebase login`, criar projeto na nuvem nem fornecer conta de serviço. A CLI Firebase fica nas dependências locais.

Em outro terminal, na mesma raiz:

```powershell
npm run emulators:seed
```

O seed cria/atualiza quatro contas, dois grupos e uma partida de demonstração. Ele sobrescreve somente os registros conhecidos do cenário, sem apagar os demais dados locais. Reinicie o seed após iniciar uma sessão nova; não há exportação/importação automática de dados.

| Serviço | Endereço no computador |
| --- | --- |
| Painel Emulator Suite | http://127.0.0.1:4000 |
| Authentication | 127.0.0.1:9099 |
| Firestore | 127.0.0.1:8080 |
| Functions | 127.0.0.1:5001 |
| Hub / logs | 127.0.0.1:4400 / 127.0.0.1:4500 |
| WebSocket do Firestore UI | 127.0.0.1:9150 |

Todos os serviços escutam somente no loopback. No AVD Android, o app usa `10.0.2.2` para acessar esse computador. Projeto, portas e região local `us-central1` ficam em `EmulatorConfig`, `firebase.json` e `.firebaserc`. Alterá-los exige manter SDKs, scripts e testes coerentes. A configuração recusa projetos externos e endpoints administrativos fora do loopback.

| Conta fictícia | Papel no cenário |
| --- | --- |
| organizador@whereisfut.test | Proprietário do grupo `racha-demo` |
| jogador@whereisfut.test | Membro ativo de `racha-demo` |
| visitante@whereisfut.test | Proprietário de outro grupo |
| inativo@whereisfut.test | Membro inativo de `racha-demo` |

A senha de todas é `SomenteDemo#2026`, definida em [scripts/fixtures/demo.json](scripts/fixtures/demo.json). São credenciais públicas de teste, exclusivas dos emuladores; nunca reutilizá-las em contas reais. Por enquanto a autenticação é exercitada pelos repositórios e testes, sem formulário de login na tela.

Encerre a suíte com Ctrl+C. O script limita a JVM a 512 MB de heap; esse limite não representa todo o consumo dos processos. Para ajustá-lo, use `FIREBASE_EMULATOR_JAVA_OPTIONS`. O AVD Android é um processo separado e exige mais memória. Feche-o quando terminar, principalmente em computadores com 8 GB de RAM.

## Executar no emulador Android

O AVD recomendado nesta máquina com 8 GB de RAM é `WhereIsFut_Leve_API_30`. Ele usa Android 11, 2 núcleos, 2 GB de RAM, resolução de 540 × 960 e GPU do computador. O emulador elevou automaticamente a tentativa de 1536 MB para 2048 MB. O perfil Android 15/API 35 exigia 2560 MB e apresentou travamentos da System UI durante a compilação.

Com o backend local iniciado e o seed carregado, abra outro terminal na raiz do projeto. Na primeira execução, ou após alterar código Android/dependências nativas, compile com o AVD fechado para reduzir o pico de memória:

```powershell
flutter pub get
flutter build apk --debug
# Após a compilação, sem outras compilações Gradle em andamento:
.\android\gradlew.bat --stop
```

Depois, inicie somente o AVD leve:

```powershell
flutter emulators --launch WhereIsFut_Leve_API_30
```

Espere o Android terminar de iniciar. Se já estiver aberto, pule a inicialização. Confira o identificador e utilize o APK compilado:

```powershell
flutter devices
flutter run -d emulator-5554 --use-application-binary=build/app/outputs/flutter-apk/app-debug.apk
```

O identificador pode ser diferente de `emulator-5554`; use o informado por `flutter devices`. Para o fluxo usual com compilação incremental, também é possível executar `flutter run -d emulator-5554`. Recompile o APK quando mudar código nativo ou dependências nativas antes de reutilizá-lo.

Com `flutter run` ativo: `r` faz hot reload, `R` reinicia o app, `q` encerra a sessão. No VS Code, selecione o AVD leve e pressione F5 usando a configuração WhereIsFut (Android). As configurações do workspace desativam a importação automática de Gradle pelas extensões Java/Gradle para evitar compilações concorrentes com o Flutter; isso não desativa a compilação Android pelo Flutter.

Para criar um AVD equivalente em outra máquina, depois de instalar a imagem do sistema:

```powershell
avdmanager create avd --name WhereIsFut_Leve_API_30 --package "system-images;android-30;google_apis;x86_64" --device pixel_2
```

Com esse AVD parado, ajuste as propriedades abaixo em `~/.android/avd/WhereIsFut_Leve_API_30.avd/config.ini`, substituindo os valores existentes sem duplicar as chaves:

```ini
hw.ramSize=2048
hw.cpu.ncore=2
hw.lcd.width=540
hw.lcd.height=960
hw.lcd.density=240
hw.gpu.enabled=yes
hw.gpu.mode=host
fastboot.forceColdBoot=yes
fastboot.forceFastBoot=no
skin.name=540x960
skin.dynamic=yes
```

Na máquina preparada esses ajustes já foram aplicados. As câmeras e o áudio virtuais também foram desativados no AVD leve. A inicialização a frio evita restaurar snapshots incompatíveis. Depois do boot, é possível reduzir o trabalho visual desativando as animações do Android, como foi feito neste perfil:

```powershell
adb -s emulator-5554 shell settings put global window_animation_scale 0
adb -s emulator-5554 shell settings put global transition_animation_scale 0
adb -s emulator-5554 shell settings put global animator_duration_scale 0
```

As configurações do AVD ficam no perfil local do usuário, fora do repositório. A configuração Android do app mantém `minSdk` 24 e `targetSdk` 36; usar API 30 para desenvolvimento não muda esses valores. A base também foi testada anteriormente no API 35. Virtualização/aceleração deve estar disponível no host:

```powershell
emulator -accel-check
```

## Executar em um celular Android

Ative as opções de desenvolvedor e a depuração USB, conecte o cabo e autorize o computador na tela do aparelho. Depois:

```powershell
adb devices
adb -s ID_DO_APARELHO reverse tcp:9099 tcp:9099
adb -s ID_DO_APARELHO reverse tcp:8080 tcp:8080
adb -s ID_DO_APARELHO reverse tcp:5001 tcp:5001
flutter devices
flutter run -d ID_DO_APARELHO --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1
```

O redirecionamento USB mantém os serviços restritos ao computador, sem abrir portas na rede. Repita os comandos de redirecionamento após reconectar o aparelho. O host do app aceita somente `10.0.2.2`, `127.0.0.1` ou `localhost`.

## Verificações e APK de desenvolvimento

```powershell
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test
npm run check:backend
# Com a suíte manual parada: inicia serviços, testa e encerra automaticamente
npm run test:backend
flutter build apk --debug
```

O APK de desenvolvimento fica em `build/app/outputs/flutter-apk/app-debug.apk`. A assinatura padrão de debug serve para desenvolvimento; configure uma assinatura própria antes de publicar uma versão de produção.

## Validação realizada

Em 16/11/2026, passaram `flutter analyze`, os dois testes Flutter, os onze testes de regras/backend, a compilação do APK debug com `--target-platform android-x64` e o teste de integração Android no AVD API 35. A configuração inicial do ambiente também foi conferida com `flutter doctor -v`. O teste Android confirmou login, sessão Riverpod, consulta de grupo/partidas, chamada à Function e negação de acesso após logout. Posteriormente, a instalação do APK e a tela inicial foram conferidas no AVD leve API 30; o usuário confirmou melhora de resposta após a troca de perfil.

O teste de integração Android usa os três serviços reais da suíte local. Com os serviços iniciados, seed carregado e AVD disponível:

```powershell
flutter test integration_test/firebase_emulators_test.dart -d emulator-5554
```

Há dois testes Flutter para configuração/sessão e onze testes de backend para regras e Functions. Os testes do backend atualizam os dados fictícios conhecidos. Execute-os somente no cenário local e sem outra suíte ocupando as mesmas portas.

As dependências de execução das Functions passaram em `npm audit --omit=dev --workspace @whereisfut/functions` sem alertas em 16/11/2026. A auditoria completa ainda aponta 13 alertas moderados na cadeia de ferramentas de desenvolvimento da CLI Firebase. O lock inclui a atualização compatível de `@grpc/grpc-js`; revisar novas versões da CLI e evitar `npm audit fix --force` sem avaliar as mudanças de versão.

## Estrutura inicial

```text
lib/
  main.dart                         Firebase local e ProviderScope
  app.dart                          configuração do MaterialApp
  core/config/                      configuração local validada
  core/firebase/                    bootstrap e injeção dos serviços
  core/theme/                       tema do aplicativo
  features/home/presentation/       tela inicial
  features/auth/                    sessão: domain, data, presentation
  features/groups/                  consultas: domain, data, presentation
  features/matches/                 consultas: domain, data, presentation
functions/src/                      callable obterResumoGrupo
scripts/                            inicialização e seed local protegido
firestore.rules                     autorização das leituras e perfil
firestore.indexes.json              índices (vazio nesta base)
test/                               testes Flutter sem serviços externos
integration_test/                   integração dos SDKs no Android
tests/security/                     testes das regras Firestore
tests/emulators/                    testes Authentication/Functions
android/                            projeto nativo Android
docs/                               planejamento técnico e segurança
.vscode/                            extensões recomendadas e execução
```

O template Flutter 3.50 usa o pacote `material_ui` para os componentes Material. Os providers Riverpod são declarados manualmente, sem geração de código. As interfaces do domínio não dependem de Firebase; a camada de dados implementa os repositórios, e a apresentação os recebe por providers. Novas telas e casos de uso entram na funcionalidade correspondente.

## Problemas comuns

- **`npm.ps1` bloqueado no PowerShell:** use `npm.cmd` no lugar de `npm` nos comandos.
- **`flutter` não é reconhecido:** reabra o terminal após ajustar o PATH ou use o caminho completo do SDK.
- **Dispositivo não encontrado:** confira `flutter devices` e espere o emulador completar o boot; a primeira inicialização pode levar vários minutos. Se o ADB continuar mostrando `offline`, execute `adb kill-server` e `adb start-server` e confira novamente.
- **Emulador lento ou “System UI isn't responding”:** use somente o AVD leve, compile antes de abri-lo e reutilize o APK. Evite manter os perfis API 30 e API 35 abertos juntos. O Gradle pode consumir até 2 GB de heap durante a compilação, além da memória do Android virtual e do Firebase.
- **Emulador encerra com código 1:** confira virtualização e espaço livre, evite iniciar o mesmo AVD duas vezes e tente uma inicialização sem snapshot: `emulator -avd WhereIsFut_Leve_API_30 -no-snapshot`. O perfil leve está configurado para iniciar a frio.
- **Timeout de lock do Gradle:** aguarde ou cancele a importação Gradle do editor antes de compilar novamente. O workspace já desativa a detecção automática que causou esse conflito no primeiro preparo.
- **Falha ao conectar ao Firebase:** confira a suíte, o seed, as portas e o host do app. HTTP sem TLS é permitido somente pelo manifesto Android de debug para esses serviços locais.
- **JDK inadequado para Firebase:** configure `FIREBASE_JAVA_HOME` apontando para um JDK 21; não substitua a configuração Android do Flutter.
- **Porta ocupada:** encerre outra execução da suíte antes de iniciar `test:backend` ou `emulators:start`.
- **Primeira compilação demorada:** Flutter e Gradle baixam dependências; mantenha acesso à internet e espaço em disco.
- **Aviso sobre Android Studio:** confira separadamente se Android toolchain está válido; o editor pode ser VS Code.

## Documentação e segurança

- [Planejamento técnico](docs/plano_tecnico_app.md).
- [Arquitetura de segurança](docs/arquitetura_de_seguranca.md).

Os documentos descrevem também requisitos ainda não implementados. Não há Firebase de produção conectado nesta etapa. Dados pessoais, credenciais reais, chaves privadas de serviço e de assinatura não devem ser versionados; `.gitignore` inclui exclusões para os formatos previstos.
