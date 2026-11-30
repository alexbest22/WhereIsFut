# Distribuição web do WhereIsFut

A versão web é publicada no Firebase Hosting do projeto `where-is-fut`, no plano Spark:

* Endereço: <https://where-is-fut.web.app>
* Site do Hosting: `where-is-fut` (padrão do projeto)
* App Firebase: `WhereIsFut Web`, com `appId` próprio da web

**Padrão obrigatório:** toda atualização integrada na `main` que gera um APK também publica a web, a partir do mesmo commit e na mesma versão do `pubspec.yaml`. O APK e o site nunca devem ficar em versões diferentes depois de uma entrega.

## Configuração local

```powershell
npx firebase-tools login
npm run firebase:configure:web
```

O script cadastra o app web, se ainda não existir, e grava `config/firebase.web.json`. O arquivo fica fora do Git, assim como `config/firebase.online.json`. Cada checkout precisa da própria cópia.

A chave do reCAPTCHA v3 (`FIREBASE_APPCHECK_WEB_SITE_KEY`) é opcional enquanto o enforcement do App Check estiver desligado. Sem ela, a web não envia tokens do App Check. Antes de ativar o enforcement no Firestore ou no Authentication, crie a chave, execute o script com a variável definida e publique a web de novo; caso contrário, o site deixa de funcionar.

## Compilar, conferir e publicar

1. Execute `flutter analyze` e `flutter test --concurrency=1`.
2. Faça a conferência web local descrita em [teste_web.md](teste_web.md) com o build apontando para os emuladores.
3. Compile para o Firebase online e publique:

   ```powershell
   npm run web:build
   npm run firebase:deploy:web
   ```

   O primeiro comando usa `config/firebase.web.json`. Nunca publique um build feito com a configuração Android ou com os emuladores.
4. Confira o site publicado com `node scripts/web-screen.mjs --url https://where-is-fut.web.app --steps tests/web/roteiro-online.json --prefix <versao>-web-online`: tela de login, login com senha errada recusado pelo Firebase online e console sem erros nem o aviso `Auth Emulator`. Não crie contas reais nem use os passos `confirmEmail` e `cleanup`, que só funcionam com emuladores.
5. Registre a publicação na tabela abaixo.

O Hosting guarda as versões anteriores. Para desfazer uma publicação com defeito, use **Hosting → Histórico de versões → Reverter** no console do Firebase e registre o motivo.

## Publicações

| Data | Versão | Commit | Observações |
|---|---|---|---|
| 20/11/2026 | 0.1.7+8 | `da0c1cb` | Primeira publicação. Conferida com o roteiro online no celular e no computador; login recusado pelo Firebase online e console sem erros além da recusa esperada. App Check web desligado (sem chave reCAPTCHA). Súmula, foto, apito e compartilhamento da carta ainda não funcionam na web. |
| 20/11/2026 | 0.1.8+9 | `497ffe5` | Novos ícones do site: `favicon.ico`, `favicon.png` (32 px), `apple-touch-icon.png` (180 px) e ícones do manifesto 192/512 px, comuns e recortáveis. Os seis arquivos servidos pelo Hosting conferem com o repositório. Roteiro online aprovado; console apenas com a recusa esperada do login. Antes da publicação, o roteiro base passou 45/45 com o Firebase local. |
| 25/11/2026 | 0.1.9+10 | `33ec925` | Etapas 3 a 5 da web: rascunho da súmula no IndexedDB, apito liberado no primeiro toque, recorte da foto e download da carta. Inclui a votação de craque e o rodízio com temporadas. O `main.dart.js` servido confere com o build publicado. Roteiro online aprovado (12/12); console apenas com a recusa esperada do login. Antes da publicação, com o Firebase local, o roteiro base passou 45/45 e o de súmula, foto e carta 161/161 em release e debug. |
| 25/11/2026 | 0.2.0+11 | `9348821` | Visual novo (boas-vindas, tela inicial com a carta no topo, Minha carta e evolução em tela cheia), arte de compartilhamento com o site, textos do Material em português e carregamento em HTML sem tela branca. O `version.json` servido mostra 0.2.0+11. Roteiro online aprovado, começando pelas boas-vindas; console apenas com a recusa esperada do login (a primeira tentativa falhou por instabilidade de rede da máquina, não do site). Antes da publicação, com o Firebase local, o roteiro base passou 45/45 e o de súmula, foto e carta 166/166. |
| 25/11/2026 | 0.2.1+12 | `1c63398` | Carta com foto em faixa diagonal e borda dupla, prévia **Assim ficará sua carta** ao escolher a foto (também na web, após o recorte) e grupos que reabrem na hora com a cópia em memória da sessão. O `version.json` servido confere com 0.2.1+12, e o roteiro online passou no celular e no computador sem exceções no console. |
| 26/11/2026 | 0.2.2+13 | `c6d44b7` | Edição do grupo e da partida aberta, cancelamento da partida, transferência de propriedade, volta ao grupo por convite individual e exclusão da conta no perfil. As regras foram publicadas antes do site. O `version.json` servido confere com 0.2.2+13. O roteiro online passou no celular e no computador; o console mostra apenas a recusa esperada do login. Antes da publicação, com o Firebase local, o roteiro base passou 45/45 e o de grupos passou em release e debug. |
| 27/11/2026 | 0.2.3+14 | `c6e37f1` | Sair do grupo, exclusão do grupo pelo proprietário desvinculando todos e, no iPhone, gesto de voltar pela lateral do próprio app em vez do histórico do navegador. As regras foram publicadas antes do site. O `version.json` servido confere com 0.2.3+14. O roteiro online passou 13/13 no celular e no iPhone simulado; o console mostra apenas a recusa esperada do login. Antes da publicação, com o Firebase local, passaram em release os roteiros base (45/45), grupos (64/64), saída (21/21), exclusão (50/50), voltar no iPhone (27/27) e voltar do navegador (17/17). O Safari num iPhone real não foi conferido. |
| 28/11/2026 | 0.2.4+15 | `264d63a` | Política de privacidade publicada em `/privacidade.html`, links no cadastro e em **Meu perfil**, e cabeçalhos de segurança no Hosting. O `version.json` servido confere com 0.2.4+15. O roteiro online passou 20/20 no celular e no computador, com a política e os cabeçalhos conferidos no site publicado (`X-Frame-Options` e `frame-ancestors` nas páginas, `nosniff` e `Referrer-Policy` em tudo; `/__/auth/iframe` sem proteção contra enquadramento). O console mostra apenas a recusa esperada do login. Antes da publicação, com o Firebase local, passaram em release os roteiros da privacidade (46/46) e base (45/45). O Safari num iPhone real não foi conferido. |
| 28/11/2026 | 0.3.0+16 | `2a1f05e` | Partida semanal criada ao abrir o grupo, sugestão de data em **Criar partida**, local do grupo no Google Maps ou no Waze com dica no formulário e política com a seção dos lembretes (que só existem no app Android; na web a opção não aparece). As regras foram publicadas antes do site. O `version.json` servido confere com 0.3.0+16 e a política publicada traz a versão de 28/11/2026. O roteiro online passou 20/20, sem exceções no console. Antes da publicação, com o Firebase local, passaram em release os roteiros base (45/45), grupos (64/64), mapa (41/41), partida semanal (33/33) e privacidade (46/46). O Safari num iPhone real não foi conferido. |
| 29/11/2026 | 0.3.1+17 | `051afc2` | Convite por link: o site aberto em `/convite/<código>` guarda o convite no `localStorage`, limpa o endereço e mostra o aviso nas boas-vindas e na confirmação do e-mail, com o botão **Baixar o app Android** no navegador de um Android. `/.well-known/assetlinks.json` publicado com o certificado release (servido como `application/json` e reconhecido pela API Digital Asset Links do Google); páginas `/convite/...` com `X-Frame-Options`, `frame-ancestors 'none'` e `no-cache`. O `version.json` servido confere com 0.3.1+17. O roteiro online passou 20/20, e a abertura de `/convite/FUT-K7M2-QX9P` no site publicado passou 9/9 como celular Android, sem criar contas; o console mostra apenas a recusa esperada do login. Antes da publicação, com o Firebase local, passaram os roteiros do convite por link (68/68) e base (45/45). O Safari num iPhone real não foi conferido. |
| 29/11/2026 | 0.4.0+18 | `bc42518` | Compartilhar lista e times no WhatsApp, separar panelinhas no sorteio, foto de perfil nos times, 14 conquistas e retrospectiva da temporada com a carta atual (no navegador a arte também pode ser baixada). Política na versão de 29/11/2026: a foto passa a ser vista pelos integrantes ativos dos grupos. As regras e os índices foram publicados antes do site. O `version.json` servido confere com 0.4.0+18 e a política publicada traz a versão de 29/11/2026. O roteiro online passou 20/20, sem exceções no console. Antes da publicação, com o Firebase local, passaram em release os roteiros base (45/45), grupos (64/64) e privacidade (46/46), e o das telas novas (60/60) em release e debug. O Safari num iPhone real não foi conferido. |
