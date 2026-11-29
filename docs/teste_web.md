# Testagem em tela da versão web

Este documento define como os agentes conferem o WhereIsFut no navegador. Ele complementa a testagem no Android ([testagem-em-tela](../.agents/skills/testagem-em-tela/SKILL.md)) e não a substitui.

## Fases de exigência

A versão web é publicada em <https://where-is-fut.web.app> a cada atualização, junto com o APK ([distribuição web](distribuicao_web.md)). A adaptação ainda está em andamento, nestas etapas:

1. Pasta `web/`, app web no Firebase e App Check com reCAPTCHA v3 opcional. **Concluída.**
2. Recuperação da foto restrita ao Android, sem quebrar a tela de grupos na web. **Concluída.**
3. Rascunho da súmula no armazenamento do navegador (IndexedDB), com trava para a mesma súmula não ficar editável em duas abas. **Concluída.**
4. Seleção, recorte e compressão da foto na web, com tela de recorte própria em Flutter. **Concluída.**
5. Apito de fim de partida liberado no primeiro toque na súmula, compartilhamento (Web Share API) e download da carta. **Concluída.**
6. Abertura do app sem internet (service worker próprio). **Adiada** por decisão do usuário.

**Fase 1 (atual, até concluir a etapa 6):**

* **Publicação:** toda atualização integrada publica a web e confere o site com o [roteiro online](../tests/web/roteiro-online.json), conforme [distribuicao_web.md](distribuicao_web.md).
* **Teste web completo:** obrigatório quando a alteração tocar `web/`, `config/firebase.web*`, `scripts/configure-web.mjs`, `scripts/web-screen.mjs`, `tests/web/`, a seção `hosting` do `firebase.json`, código com `kIsWeb`, ou plugins e armazenamento que se comportem diferente no navegador.
* **Verificação rápida web:** nas demais alterações que acionam a testagem em tela (critérios em [Quando acionar](../.agents/agents/testador-em-tela.md#0-quando-acionar)), executar o [roteiro base](../tests/web/roteiro-base.json): cadastro, confirmação de e-mail, perfil, grupos, entrada por convite, fonte 1,3, recarregamento com e sem conexão e tela larga.
* **Súmula, foto e carta:** alterações nesses fluxos também executam o [roteiro das etapas 3 a 5](../tests/web/roteiro-sumula-foto-carta.json) com os emuladores e o seed (`npm run emulators:seed`). Ele cria uma partida nova a cada execução, confirma os dois jogadores fictícios, recorta e salva uma foto, baixa a carta, registra lances com e sem conexão, recarrega a página e encerra a súmula conferindo o apito. Mudanças no armazenamento do navegador executam também a [conferência do IndexedDB](../tests/web/armazenamento_navegador.dart) (seção "Armazenamento do navegador").
* **Voltar no iPhone:** alterações na navegação, nas rotas ou no histórico do navegador executam o [roteiro do iPhone](../tests/web/roteiro-iphone-voltar.json) com `--device iphone` e o [roteiro do voltar do navegador](../tests/web/roteiro-voltar-navegador.json) sem `--device`, com os emuladores e o seed. O primeiro confere que o app não cria entradas no histórico e que o arraste pela lateral volta uma tela (com a anterior aparecendo por baixo); o segundo, que fora do iPhone o voltar do navegador continua fechando a tela atual.
* **Sair e excluir grupo:** alterações na saída, na exclusão do grupo ou nas regras de vínculo executam o [roteiro de saída](../tests/web/roteiro-sair-grupo.json) e o [roteiro de exclusão](../tests/web/roteiro-sair-excluir-grupo.json) com os emuladores, rodando `npm run emulators:seed` antes de cada um e no fim, porque eles alteram os dados do seed.
* **Convite por link:** alterações no link do convite, no convite guardado, nas boas-vindas ou na tela *Entrar por convite* executam o [roteiro do convite por link](../tests/web/roteiro-convite-link.json) com `--device android`, os emuladores e o seed antes e depois. O organizador gera o código, sai, e uma conta nova abre `/convite/<código>`: o roteiro confere o endereço limpo, o convite no `localStorage` após recarregar, o botão **Baixar o app Android**, o aviso na confirmação, o campo preenchido (também com fonte 1,3), a entrada como Jogador e que recarregar depois não reabre o convite. Com os emuladores, recarregar na tela de confirmação do e-mail faz o SDK do Authentication consultar o servidor real e a confirmação falhar; o roteiro não recarrega nesse ponto.
* **Grupos e cópia em memória da sessão:** alterações na lista de grupos, nos detalhes, nos integrantes, no ranking, no Hall da Fama ou no `SessionCache` também executam o [roteiro de grupos](../tests/web/roteiro-grupos-cache.json) com os emuladores e o seed. Ele usa só as contas fictícias, sem gravar dados: abre grupo e ranking, reabre os dois sem conexão (a última resposta aparece na hora), confere o erro da atualização manual sem conexão e a recuperação, e troca para a conta com vínculo inativo (lista vazia, sem erro de permissão) e para outra conta (sem o grupo da anterior).
* **Local no mapa:** alterações na abertura do local do grupo executam o [roteiro do mapa](../tests/web/roteiro-mapa.json) com os emuladores e o seed, de preferência em modo debug (`--url`). Ele usa só a conta fictícia de jogador, sem gravar dados: substitui `window.open` para registrar os endereços do Google Maps e do Waze sem abrir abas, confere a cópia do endereço, a folha de opções com fonte 1,3 e a dica do campo de local no formulário do grupo.
* **Partida semanal:** alterações na partida semanal ou na sugestão de **Criar partida** executam o [roteiro da partida semanal](../tests/web/roteiro-partida-semanal.json) com os emuladores e o seed, de preferência em modo debug (`--url`). Ele usa só a conta fictícia de organizador, sem gravar dados: confere a chave e as vagas no formulário do grupo, com fonte 1,3, e a data sugerida em **Criar partida**. A criação automática depende do dia da execução e fica com o Android e os testes de widget ([partida semanal](partida_semanal.md)).
* **Política de privacidade e cabeçalhos do site:** alterações em `web/privacidade.html`, nos links da política ou nos cabeçalhos do `firebase.json` executam o [roteiro da privacidade](../tests/web/roteiro-privacidade.json) com os emuladores: a página no celular, com texto ampliado e em tela larga, e os links no cadastro e em **Meu perfil**, com conta temporária removida no fim. Nem o servidor do `web-screen.mjs` nem o emulador de Hosting aplicam os cabeçalhos do `firebase.json`; eles só são conferidos no site publicado, pelos últimos passos do [roteiro online](../tests/web/roteiro-online.json).
* **Falhas esperadas:** os fluxos das etapas ainda não concluídas são registrados como "falha esperada (etapa N)" e não bloqueiam a entrega. Uma falha fora dessa lista é defeito e bloqueia.

**Fase 2 (após a etapa 6):** cada fluxo alterado precisa da mesma conferência no Android e na web, e a lista de falhas esperadas só pode conter limitações documentadas da plataforma.

### Falhas esperadas na fase 1

| Fluxo | Comportamento atual na web | Etapa que resolve |
|---|---|---|
| Recarregar ou abrir sem internet | O navegador mostra a própria página de erro | 6 |

Ao concluir uma etapa, remova a linha correspondente desta tabela e amplie o roteiro base.

## Ferramenta

[`scripts/web-screen.mjs`](../scripts/web-screen.mjs) automatiza o Edge ou o Chrome sem janela pelo protocolo de depuração (CDP). Ele não exige dependências além do Node do projeto.

* Serve `build/web` com retorno para `index.html`, como o Firebase Hosting, ou usa uma URL já servida (`--url`).
* Usa perfil temporário do navegador, descartado ao final, ou um perfil persistente com `--profile` para testar dados salvos entre execuções.
* Deixa o navegador escolher uma porta de depuração livre (lida em `DevToolsActivePort` no perfil), para execuções paralelas de outros worktrees não controlarem o mesmo navegador. `--cdp-port` fixa a porta quando necessário. Em execuções paralelas, use também `--port` diferente para o servidor do build.
* Liga a árvore de acessibilidade do Flutter e localiza elementos pelo rótulo visível. É o equivalente web da hierarquia do UI Automator.
* Viewport padrão de 360 × 640 lógicos com densidade 1,5, igual aos 540 × 960 px do AVD de referência.
* Confere cada texto digitado no campo ativo antes de seguir. Campos de senha e passos `"secret": true` ficam mascarados nas evidências, inclusive quando a digitação diverge do valor esperado.
* Salva em `.dart_tool/verification/` as capturas (`.png`), a árvore de cada tela (`.json`), o console do navegador (`-console.log`) e os passos executados (`-passos.log`).
* `--device iphone` troca o agente e a plataforma do navegador pelos do iPhone e liga o toque. O Flutter web passa a se comportar como no iOS (transição de telas com gesto de voltar pela lateral e app sem entradas no histórico do navegador). Não reproduz o Safari: os gestos e as fotos de histórico do próprio iOS só aparecem num iPhone real.
* Liga a acessibilidade com um clique no centro do marcador do Flutter, que é o que o modo celular (Android/iOS) exige.
* Oculta o aviso do emulador do Authentication, que cobre a parte de baixo da tela e intercepta toques em folhas inferiores. Os nomes das evidências identificam o ambiente local.
* Afasta o ponteiro depois de cada toque, para a dica (tooltip) do botão não segurar o toque seguinte no mesmo lugar.
* `--autoplay gesture` mantém a política real de som do navegador (gesto exigido). Sem ele, o som toca sem gesto. `--verbose` mostra cada passo enquanto executa.
* Termina com código 1 em falha de passo e código 2 quando o console contém `Unhandled Exception`, `EXCEPTION CAUGHT`, `RenderFlex`, `Uncaught` ou exceções.
* O resumo `Passos concluídos: X/Y` conta apenas ações executáveis; `X` aumenta depois que a ação termina com sucesso. Entradas só com `note` e linhas auxiliares de resultados ou downloads não são ações. A limpeza compensatória após uma falha continua sendo executada, mas não aumenta a contagem de concluídas.

### Passos do roteiro

| Passo | Efeito |
|---|---|
| `{"goto": "/"}` / `{"reload": true}` | Abre ou recarrega a página e liga a acessibilidade (`"semantics": false` pula essa etapa) |
| `{"waitText": "Entrar", "timeout": 20000}` | Aguarda um rótulo visível |
| `{"tap": "Criar conta", "after": 600}` | Toca no menor elemento visível com o rótulo; `"last": true` escolhe o mais abaixo entre rótulos repetidos (título e botão); uma lista de rótulos aceita o primeiro que aparecer |
| `{"type": "texto", "secret": false}` | Digita no campo focado e confere o valor |
| `{"scroll": 400}` | Rola a tela (positivo desce) |
| `{"shot": "05-grupos"}` | Salva captura e árvore |
| `{"textScale": 1.3}` | Escala de fonte; restaure com `1` |
| `{"viewport": {"width": 1280, "height": 800, "deviceScaleFactor": 1, "mobile": false}}` | Muda o tamanho da tela |
| `{"offline": true}` | Corta ou devolve a rede da página |
| `{"confirmEmail": "email"}` | Abre o link de confirmação gerado pelo emulador |
| `{"cleanup": {"email", "password", "documents": ["users/{uid}"]}}` | Remove a conta temporária e os documentos listados |
| `{"file": "favicon/jpg icon.jpg"}` | Entrega o arquivo ao próximo seletor de arquivos aberto pela página (galeria da foto) |
| `{"download": "minha-carta-whereisfut.png", "png": true}` | Aguarda o arquivo baixado em `<prefixo>-downloads/` e confere o cabeçalho PNG |
| `{"eval": "expressão", "expect": valor}` | Avalia uma expressão (ou promessa) na página e compara o resultado em JSON |
| `{"drag": {"from": [3, 360], "to": [350, 360], "steps": 12}}` | Arrasta como um dedo, em coordenadas lógicas; `"release": false` segura no meio (para uma captura) e `"press": false` continua dali. Serve para o gesto de voltar pela lateral do iOS |
| `{"wait": 1000}` / `{"note": "..."}` | Pausa / comentário |

`{ts}` em qualquer valor vira um sufixo único por execução; `{hora}` vira o horário atual (HH:mm) e `{data+N}` a data daqui a N dias (dd/MM/aaaa), para criar partidas com rótulo único. Os passos `confirmEmail` e `cleanup` só funcionam com o app servido localmente com emuladores. O `cleanup` também roda quando um passo anterior falha.

## Execução local

1. Confira `git status --short`, `git worktree list` e as portas `9099`/`8080`. Reutilize emuladores abertos por outro trabalho sem encerrá-los. Se estiverem parados, inicie com `npm run emulators:start`.
2. Para conferir `RenderFlex` e outros avisos de depuração, sirva o app em modo debug e aponte o roteiro para ele:

   ```powershell
   flutter run -d web-server --web-hostname 127.0.0.1 --web-port 5600
   node scripts/web-screen.mjs --url http://127.0.0.1:5600 --steps tests/web/roteiro-base.json --prefix <funcionalidade>-web-debug
   ```

   Os avisos de layout só existem em modo debug. Um build release não comprova ausência de `RenderFlex overflowed`.
3. Para conferir o pacote que será publicado, compile e use o servidor embutido:

   ```powershell
   flutter build web --release
   node scripts/web-screen.mjs --steps tests/web/roteiro-base.json --prefix <funcionalidade>-web-local
   ```

4. Examine visualmente cada captura, leia o `-console.log` e confirme no emulador que a limpeza removeu a conta temporária.
5. Copie as capturas para os artefatos da conversa e apresente-as junto com as do Android, em seção própria "Web".

Nesta máquina com 8 GB de RAM, não compile a web enquanto um build Android ou o AVD estiver em uso pesado. Encerre o `flutter run` web ao concluir.

## Armazenamento do navegador

O rascunho da súmula na web fica no IndexedDB (banco `whereisfut`, tabela `sumulas`), com o mesmo envelope do arquivo do Android: identidade `projeto|conta|grupo|partida`, esquema e limite de 2 MB. Uma trava do navegador (Web Locks) deixa cada súmula editável em uma aba só. A segunda aba mostra "Esta súmula está aberta em outra aba deste navegador" e não grava lances.

O `flutter test --platform chrome` não carrega nesta máquina (sem Chrome; com o Edge a suíte para por tempo esgotado). Por isso os cenários do IndexedDB rodam num alvo web próprio:

```powershell
flutter build web --release -t tests/web/armazenamento_navegador.dart -o build/web-armazenamento
node scripts/web-screen.mjs --root build/web-armazenamento --steps tests/web/roteiro-armazenamento.json --prefix armazenamento-web-local
```

Os quatro cenários são: gravações em ordem com reabertura e isolamento por conta, projeto e partida; recusa de rascunho de outra identidade; trava entre abas; e transferência da trava ao sair e voltar rápido para a súmula.

## Checklist do teste web completo

* Viewport de celular (360 × 640) e tela larga de computador (1280 × 800).
* Escala de fonte 1,3 sem cortes, restaurando 1,0.
* Estados vazio, carregando, preenchido, erro sem conexão (`offline`) e recuperação.
* Recarregar a página no meio do fluxo e confirmar que a sessão e os dados voltam.
* Troca de conta sem dados da sessão anterior, inclusive no armazenamento do navegador.
* Botão "voltar" do navegador nas telas alteradas.
* Organizador, jogador e conta sem e-mail confirmado quando a alteração envolver permissões.
* Fluxos da tabela de falhas esperadas registrados como tais, com captura.

## Limites do método

* O Edge e o Chrome usam o mesmo motor (Chromium). O Safari do iPhone não pode ser automatizado a partir do Windows. O apito usa um elemento de áudio liberado no primeiro toque na súmula, que é o que o Safari exige; isso só se confirma num iPhone real.
* A folha de compartilhamento da Web Share API não é exercitada pela automação (no navegador sem janela ela não abre). O download da carta é conferido pelo arquivo baixado. Teste-o manualmente num iPhone real quando a alteração afetar armazenamento, som, câmera ou compartilhamento, e informe quando isso não foi feito.
* O modo celular do navegador não simula teclado virtual nem gestos de toque reais.
* A conferência online exige `config/firebase.web.json` (`npm run firebase:configure:web`). A chave do reCAPTCHA v3 é opcional enquanto o enforcement do App Check estiver desligado; sem ela, a web não envia tokens do App Check. Os passos `confirmEmail` e `cleanup` falam apenas com os emuladores locais e não alcançam o Firebase online. Use contas temporárias e limpe apenas o que o teste criou, como no Android.
