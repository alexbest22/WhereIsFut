# Convite por link

Branch `feat/convite-link`, a partir da `main` 0.3.0+16 (`7a831d8`). Sem mudança nas regras do Firestore: o código recebido pelo link passa pela mesma validação de **Entrar por convite**.

## Como funciona

A mensagem compartilhada pelo organizador passa a levar um link tocável, em linha própria, antes do código:

```text
Bora pro racha! Entre no grupo "Futsal de Quarta" no WhereIsFut.

Toque no link para entrar:
https://where-is-fut.web.app/convite/FUT-K7M2-QX9P

Código do grupo: FUT-K7M2-QX9P

Se o link não abrir, copie esta mensagem, abra o WhereIsFut e toque em Meus grupos → Entrar por convite. O código é preenchido automaticamente.

Ainda não tem o app? O link abre o WhereIsFut no navegador. Para instalar no Android: https://github.com/alexbest22/WhereIsFut/releases/latest
```

O WhatsApp só torna tocáveis endereços `https://`, por isso o link é do próprio site, e não um esquema como `whereisfut://`.

* **App Android instalado:** o link abre o app direto em **Entrar por convite**, com o código preenchido e o aviso "Código recebido pelo link do convite.". A entrada espera a pessoa tocar em **Entrar no grupo**. Sem login, o convite fica guardado: as boas-vindas e a confirmação do e-mail mostram o aviso **Convite FUT-…**, e a tela abre ao chegar à tela inicial, depois do perfil.
* **Sem o app (Android, iPhone ou computador):** o link abre o site, que é o próprio app no navegador, no mesmo fluxo. No navegador de um Android, o aviso traz o botão **Baixar o app Android**, que abre a Release mais recente.
* **Convite guardado:** o código fica no aparelho (arquivo do app no Android, `localStorage` na web) por até 7 dias, para não se perder se o Android encerrar o app ou a pessoa fechar a aba enquanto confirma o e-mail. Sai do aparelho quando a tela do convite abre. Voltar sem entrar não o reabre.
* **Endereço limpo na web:** o site tira `/convite/...` do endereço ao ler o código, preservando o histórico do Flutter. Recarregar a página depois não reabre o convite.
* **Link de download:** `DistributionConfig.downloadUrl` passa a ter como padrão `https://github.com/alexbest22/WhereIsFut/releases/latest`, porque o repositório agora é público. `--dart-define=APP_DOWNLOAD_URL=...` troca o endereço, e o valor vazio tira a linha de instalação da mensagem.

## Peças

| Onde | O quê |
|---|---|
| `lib/features/groups/domain/invite_link.dart` | Monta o link, reconhece `/convite/<código>` (aceita minúsculas, sem prefixo e barra final; recusa outras páginas, tokens antigos e esquemas que não sejam `http(s)`) e define o registro guardado com validade de 7 dias. |
| `lib/features/groups/data/invite_link_platform*.dart` | Android: `app_links` (^7.2.2) e arquivo `convite_pendente.json` no diretório do app. Web: `Uri.base`, `history.replaceState` e `localStorage` (`whereisfut.convitePendente`). Testes no Windows: sem links e convite só na memória. |
| `lib/features/groups/presentation/pending_invite.dart` | Provedor do convite pendente (o link recebido vale mais que um registro guardado lido depois), aviso das boas-vindas e da confirmação e botão de download. |
| `SessionGate`, `GroupsScreen`, `JoinGroupScreen` | O portão ouve os links desde a abertura do app; a tela inicial abre o convite; a tela do convite aceita o código vindo do link e, nesse caso, não lê a área de transferência. |
| `android/app/src/main/AndroidManifest.xml` | Filtro `VIEW`/`BROWSABLE` com `autoVerify` para `https://where-is-fut.web.app/convite/…` e `flutter_deeplinking_enabled=false`, para o Flutter não tentar abrir o caminho como rota. |
| `web/.well-known/assetlinks.json` | Declaração dos App Links para `com.whereisfut.where_is_fut` com o SHA-256 do certificado release (`CF:C8:E6:F6:…:17:CA`), o mesmo do APK 0.3.0+16 conferido com `apksigner`. O `ignore` do Hosting (`**/.*`) ignora só arquivos que começam com ponto, então o arquivo dentro de `.well-known` é publicado. |
| `firebase.json` | Páginas `/convite/...` com `X-Frame-Options`, `frame-ancestors 'none'` e `no-cache`, como `index.html`. |
| `scripts/web-screen.mjs` | Opção `--device android` (agente e plataforma de um celular Android, com toque). |
| `tests/web/roteiro-convite-link.json` | Roteiro web com as contas do seed: o organizador gera o código, sai, e uma conta nova abre o link, cria o cadastro, recarrega na confirmação e entra no grupo. |

## Validação na branch (28/11/2026)

Firebase local (`demo-whereisfut`, Authentication `9099`, Firestore `8080`) com o seed. Contas fictícias do seed e uma conta temporária, removida ao final.

* **Análise e testes Flutter:** `flutter analyze` sem problemas; `flutter test --concurrency=1` com **237 testes**. Em `test/features/invite_link_test.dart` (10): montagem e leitura do link, links recusados, validade de 7 dias, link que vale mais que o registro lido depois dele, aviso nas boas-vindas e na confirmação, convite aberto depois do login e da reabertura do app, sem reabrir ao voltar, link com o app aberto e 540 × 960 com fonte 1,3. A mensagem compartilhada é conferida em `group_invites_test.dart`.
* **Regras do Firestore:** sem mudança; os testes de backend não foram executados.
* **Web** (`flutter build web --release`, servidor local com retorno para `index.html`):
  * [roteiro do convite por link](../tests/web/roteiro-convite-link.json) com `--device android`: **68/68**. O organizador gerou o código e saiu. O site, aberto em `/convite/<código>`, limpou o endereço, guardou o código no `localStorage` e mostrou o aviso com **Baixar o app Android**. O aviso continuou depois de recarregar. Depois vieram o cadastro, o aviso na confirmação do e-mail, o perfil, o campo preenchido (também com fonte 1,3) e a entrada como Jogador. O registro foi apagado e recarregar não reabriu o convite.
  * [roteiro base](../tests/web/roteiro-base.json): **45/45**.
  * Console sem exceções nem `RenderFlex`.
  * **Limitação do ambiente local:** recarregar a página na tela de confirmação faz o SDK web do Authentication consultar `identitytoolkit.googleapis.com` em vez do emulador, que recusa a chave fictícia, e a confirmação falha. A mesma falha ocorre sem convite. É anterior a esta branch e não ocorre online, onde o servidor real é o correto.
* **Integração Android:** `integration_test/firebase_emulators_test.dart` passou no mesmo AVD (contas, perfil, carta, grupo, convite, presença e promoção). Depois dele, o app normal foi reinstalado.
* **Android** (AVD `WhereIsFut_Leve_API_30`, API 30, 540 × 960, APK de debug do app normal):
  * o filtro ficou registrado (`where-is-fut.web.app`, prefixo `/convite/`, `AutoVerify=true`);
  * com o app aberto e logado, o link abriu **Entrar por convite** com o código e o aviso "Código recebido pelo link do convite.";
  * com o app encerrado e sem login, o link abriu as boas-vindas com o aviso **Convite FUT-…**, sem o botão de download;
  * depois de encerrar o app à força e reabri-lo pelo ícone, o aviso continuou, e o arquivo `convite_pendente.json` estava no diretório do app;
  * com o login de `visitante@whereisfut.test`, a tela do convite abriu, o arquivo foi apagado e a conta entrou na *Pelada de demonstração* como Jogador;
  * o link aberto sem pacote definido, como pelo WhatsApp, mostrou o seletor **Open with** (WhereIsFut ou Chrome), com o domínio em estado `ask`. É o esperado no build de debug;
  * com fonte 1,3, o código ficou inteiro numa linha e o aviso coube na tela. A escala voltou a 1,0;
  * o logcat não registrou `Unhandled Exception`, `RenderFlex`, `EXCEPTION CAUGHT` nem `FATAL EXCEPTION`;
  * o vínculo de teste foi removido, o seed recarregado e o AVD voltou ao login do Organizador.
* **Evidências:** `.dart_tool/verification/convite-link-web-local-*`, `convite-link-web-base-*` e `convite-link-android-local-*` (PNG, XML e logcat).

## Publicação na 0.3.1+17 (29/11/2026)

O site foi publicado antes da instalação do APK. Com o APK release instalado como atualização da 0.3.0 no AVD `WhereIsFut_Release_API_30`, o Android verificou o domínio (estado `always`), e o link aberto sem indicar o aplicativo abriu o app direto, sem o seletor. A API Digital Asset Links do Google reconhece a declaração publicada. Detalhes em [distribuição Android](distribuicao_android.md) e [distribuição web](distribuicao_web.md).

Continuam sem conferência: o link num WhatsApp real, o Safari de um iPhone real e a entrada num grupo pelo link com conta online.

## Limite da verificação no Android

A verificação dos App Links liga o site ao certificado do **APK release**. Builds de debug usam outro certificado: no Android 11, o link abre o seletor de apps em vez de ir direto ao app. A abertura direta só pode ser confirmada com o APK release instalado e o `assetlinks.json` já publicado no site. Nos testes de desenvolvimento, o link é entregue ao app com `adb shell am start -a android.intent.action.VIEW -d <link> com.whereisfut.where_is_fut`.
