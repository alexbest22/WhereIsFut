---
name: testagem-em-tela
description: >-
  Executa o protocolo de testagem visual em tela no Android (AVD) e no
  navegador (versão web, conforme docs/teste_web.md), auditoria de APK release
  assinado e publicação de release no GitHub com notas do que foi adicionado.
  Use quando a alteração atender aos critérios de "Quando acionar" em
  .agents/agents/testador-em-tela.md (app, assets, plataforma, dependências,
  regras que mudem fluxos do app, configurações do console que afetem o app
  ou integração com a main).
---

# Testagem em Tela e Publicação de APK Release (`testagem-em-tela`)

Esta skill define o procedimento passo a passo para validar alterações do **WhereIsFut** diretamente na tela do Android (aplicativo normal, sem doubles) e atualizar o APK release no GitHub Releases a cada integração com a `main`.

Antes de começar, confira na tabela [Quando acionar](../../agents/testador-em-tela.md#0-quando-acionar) se a alteração aciona a testagem e quais plataformas e fluxos entram. Alterações só de documentação, CI, scripts de manutenção ou testes dispensam a testagem em tela; registre a dispensa e o critério na entrega.

## 1. Pré-checagem de Ambiente e Trabalho Paralelo

1. Verifique o estado do repositório e de outros chats antes de agir:
   ```powershell
   git status --short
   git worktree list
   & "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" devices -l
   ```
2. Preserve alterações em andamento de outros agentes e não interrompa emuladores (`9099` / `8080`) ou AVDs em uso.
3. Consulte as contas permanentes protegidas no diretório comum do Git (`git rev-parse --git-common-dir` → `info/whereisfut-protected-test-accounts.json`) para nunca alterá-las ou removê-las.

## 2. Execução da Conferência Visual em Tela no Android

1. Com o emulador Android disponível (referência `WhereIsFut_Leve_API_30`, 540 × 960, API 30, apenas um AVD aberto por vez em 8 GB de RAM), instale e abra o aplicativo normal (`lib/main.dart`).
2. Percorra os fluxos alterados observando a tela e capturando evidências em `.dart_tool/verification/`:
   ```powershell
   & "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" -s <device> shell uiautomator dump --compressed /sdcard/window.xml
   & "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" -s <device> exec-out cat /sdcard/window.xml > .dart_tool/verification/<prefixo>-<etapa>.xml
   & "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" -s <device> exec-out screencap -p > .dart_tool/verification/<prefixo>-<etapa>.png
   ```
3. Confira em tela, nos fluxos afetados:
   - Textos digitados confirmados no XML antes de enviar formulários;
   - Navegação, rolagem completa, legibilidade e ausência de cortes/sobreposições;
   - Escala de fonte ampliada (`adb shell settings put system font_scale 1.3`, restaurando `1.0` ao final);
   - Estado vazio, estado carregando, dados preenchidos e atualização manual;
   - Falha sem conexão (`adb shell svc wifi disable`; `adb shell svc data disable`) e recuperação ao reconectar (`svc wifi enable`; `svc data enable`);
   - Permissões entre organizador, jogador e visitante/não confirmado, além da troca de conta;
   - Ausência de `Unhandled Exception`, `RenderFlex`, `EXCEPTION CAUGHT` ou `FATAL EXCEPTION` no `adb logcat`.
4. Inspecione visualmente os arquivos `.png` gerados e limpe apenas os dados temporários criados pelo teste.
5. **Exibição obrigatória das screenshots ao final dos testes:** copie todas as capturas `.png` da bateria de testes em tela (`.dart_tool/verification/<prefixo>-*.png`) para o diretório de artefatos ou temporário da conversa, conforme a ferramenta em uso, e apresente ao usuário um artefato visual (página, Markdown com imagens embutidas ou carrossel, conforme o recurso disponível) mostrando todas as telas testadas ao final de cada entrega, organizadas por funcionalidade.

## 2.1 Conferência no Navegador

Siga [docs/teste_web.md](../../../docs/teste_web.md). Na fase 1, execute o teste web completo para alterações próprias da web e a verificação rápida nas demais:

```powershell
flutter build web --release
node scripts/web-screen.mjs --steps tests/web/roteiro-base.json --prefix <funcionalidade>-web-local
```

Para telas alteradas, repita com o app em modo debug (`flutter run -d web-server --web-hostname 127.0.0.1 --web-port 5600` e `--url http://127.0.0.1:5600`), porque `RenderFlex overflowed` só aparece em debug. Registre como "falha esperada (etapa N)" apenas os fluxos da tabela do documento e apresente as capturas web em seção própria junto com as do Android.

## 3. Atualização do APK e Publicação no GitHub Releases

Somente na integração com a `main`, uma vez por integração, conforme a regra "Uma versão por integração" do [AGENTS.md](../../../AGENTS.md). Em branch de funcionalidade, não altere a versão nem publique APK, Release ou site.

Na integração:

1. Incremente a versão e o número de build (`+<build>`) em `pubspec.yaml` (ex.: `0.1.2+3`).
2. Execute a análise estática e as suítes de teste:
   ```powershell
   flutter analyze
   flutter test --concurrency=1
   ```
3. Compile o APK release assinado para o ambiente online (`where-is-fut`):
   ```powershell
   flutter build apk --release --dart-define-from-file=config/firebase.online.json
   ```
4. Audite o APK e publique o release no GitHub com o arquivo `.apk` para download e a descrição detalhada do que foi adicionado:
   ```powershell
   npm run release:publish -- --notes-file .dart_tool/verification/release-notes.md
   ```
   Para apenas auditar o APK e gerar os artefatos locais (`WhereIsFut-v<versao>.apk` e `.sha256`) sem publicar:
   ```powershell
   npm run release:audit -- --notes-file .dart_tool/verification/release-notes.md
   ```
5. Atualize [docs/distribuicao_android.md](../../docs/distribuicao_android.md) com a versão, data, tamanho em bytes, hash SHA-256 e resumo do que foi entregue.
