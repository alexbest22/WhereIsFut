# WhereIsFut

Aplicativo Flutter para organizar grupos de futebol e futsal, vagas, equipes e resultados das peladas.

## Estado atual

Base Android criada com tela inicial e tema do WhereIsFut. Login, grupos, presenças, súmula e integração Firebase ainda fazem parte das próximas etapas. A tela inicial funciona sem conta ou serviços de nuvem.

## Ambiente de referência

| Ferramenta | Versão/configuração |
| --- | --- |
| Flutter | 3.50.0, canal stable |
| Dart | 3.14.0, incluído no Flutter |
| Java | JDK 17 (Eclipse Temurin) |
| Android SDK | Platform 36 e Build-Tools 36.0.0 |
| NDK | 28.2.13676358, usado pelo template Flutter |
| Dispositivo de desenvolvimento | AVD `WhereIsFut_API_35`, Android 15/API 35, Google APIs x86_64 |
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
android sdk install platforms/android-36 build-tools/36.0.0 emulator system-images/android-35/google_apis/x86_64 ndk/28.2.13676358
```

Confira e aceite as licenças apresentadas pelas ferramentas. Verifique a seção Android toolchain no `flutter doctor -v`. Android Studio não é necessário para executar os comandos deste README quando o SDK de linha de comando está configurado.

## Executar no emulador Android

Abra o terminal na raiz do projeto:

```powershell
flutter pub get
flutter emulators
flutter emulators --launch WhereIsFut_API_35
flutter devices
flutter run -d emulator-5554
```

Espere o Android terminar de iniciar antes de executar o aplicativo. O identificador pode ser diferente de `emulator-5554`; use o informado por `flutter devices`. Se o emulador já estiver aberto, pule o comando de inicialização.

Com `flutter run` ativo: `r` faz hot reload, `R` reinicia o app, `q` encerra a sessão. No VS Code, selecione o emulador e pressione F5 usando a configuração WhereIsFut (Android). As configurações do workspace desativam a importação automática de Gradle pelas extensões Java/Gradle para evitar compilações concorrentes com o Flutter; isso não desativa a compilação Android pelo Flutter.

Para criar um AVD equivalente em outra máquina, depois de instalar a imagem do sistema:

```powershell
avdmanager create avd --name WhereIsFut_API_35 --package "system-images;android-35;google_apis;x86_64" --device pixel_2
```

Quando solicitado, mantenha o perfil padrão de hardware. Ajuste o AVD para 2560 MB de RAM, 2 núcleos e resolução de 720 × 1280; na máquina preparada esses ajustes já foram aplicados. O emulador aplicou 2560 MB nesta imagem Android 15 mesmo quando solicitado um valor menor. Virtualização/aceleração deve estar disponível no host:

```powershell
emulator -accel-check
```

## Executar em um celular Android

Ative as opções de desenvolvedor e a depuração USB, conecte o cabo e autorize o computador na tela do aparelho. Depois:

```powershell
adb devices
flutter devices
flutter run -d ID_DO_APARELHO
```

## Verificações e APK de desenvolvimento

```powershell
dart format --output=none --set-exit-if-changed lib
flutter analyze
flutter build apk --debug
```

O APK de desenvolvimento fica em `build/app/outputs/flutter-apk/app-debug.apk`. A assinatura padrão de debug serve para desenvolvimento; configure uma assinatura própria antes de publicar uma versão de produção.

## Validação realizada

Em 16/11/2026, foram verificados neste ambiente: `flutter doctor -v` sem pendências, `flutter analyze` sem problemas, compilação do APK debug com `--target-platform android-x64` e execução no emulador Android 15/API 35. A tela inicial foi conferida visualmente e os logs da aplicação não apresentaram erros fatais, exceções Flutter ou overflow. A execução final usou o APK já compilado com `flutter run -d emulator-5554 --no-resident --use-application-binary=build/app/outputs/flutter-apk/app-debug.apk`.

## Estrutura inicial

```text
lib/
  main.dart                         entrada do aplicativo
  app.dart                          configuração do MaterialApp
  core/theme/app_theme.dart         tema do aplicativo
  features/home/presentation/       tela inicial
android/                            projeto nativo Android
docs/                               planejamento técnico e segurança
.vscode/                            extensões recomendadas e execução
```

O template Flutter 3.50 usa o pacote `material_ui` para os componentes Material. As demais funcionalidades serão adicionadas por feature conforme o planejamento, sem criar camadas vazias antecipadamente.

## Problemas comuns

- **`flutter` não é reconhecido:** reabra o terminal após ajustar o PATH ou use o caminho completo do SDK.
- **Dispositivo não encontrado:** confira `flutter devices` e espere o emulador completar o boot; a primeira inicialização pode levar vários minutos. Se o ADB continuar mostrando `offline`, execute `adb kill-server` e `adb start-server` e confira novamente.
- **Emulador lento:** use apenas um AVD, feche programas pesados e confira `emulator -accel-check`. A compilação já limita o Gradle a 2 GB de heap e dois workers.
- **Timeout de lock do Gradle:** aguarde ou cancele a importação Gradle do editor antes de compilar novamente. O workspace já desativa a detecção automática que causou esse conflito no primeiro preparo.
- **Primeira compilação demorada:** Flutter e Gradle baixam dependências; mantenha acesso à internet e espaço em disco.
- **Aviso sobre Android Studio:** confira separadamente se Android toolchain está válido; o editor pode ser VS Code.

## Documentação e segurança

- [Planejamento técnico](docs/plano_tecnico_app.md).
- [Arquitetura de segurança](docs/arquitetura_de_seguranca.md).

Os documentos descrevem também requisitos ainda não implementados. Não há Firebase de produção conectado nesta etapa. Arquivos locais, senhas, chaves privadas de serviço e de assinatura não devem ser versionados; `.gitignore` inclui exclusões para os formatos previstos.
