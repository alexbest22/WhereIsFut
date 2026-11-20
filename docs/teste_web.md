# Testagem em tela da versão web

Este documento define como os agentes conferem o WhereIsFut no navegador. Ele complementa a testagem no Android ([testagem-em-tela](../.agents/skills/testagem-em-tela/SKILL.md)) e não a substitui.

## Fases de exigência

A versão web é publicada em <https://where-is-fut.web.app> a cada atualização, junto com o APK ([distribuição web](distribuicao_web.md)). A adaptação ainda está em andamento, nestas etapas:

1. Pasta `web/`, app web no Firebase e App Check com reCAPTCHA v3 opcional. **Concluída.**
2. Recuperação da foto restrita ao Android, sem quebrar a tela de grupos na web. **Concluída.**
3. Rascunho da súmula no armazenamento do navegador (IndexedDB).
4. Seleção, recorte e compressão da foto na web.
5. Apito de fim de partida, compartilhamento e download da carta.
6. Abertura do app sem internet (service worker próprio).

**Fase 1 (atual, até concluir as etapas 3 a 6):**

* **Publicação:** toda atualização integrada publica a web e confere o site com o [roteiro online](../tests/web/roteiro-online.json), conforme [distribuicao_web.md](distribuicao_web.md).
* **Teste web completo:** obrigatório quando a alteração tocar `web/`, `config/firebase.web*`, `scripts/configure-web.mjs`, `scripts/web-screen.mjs`, `tests/web/`, a seção `hosting` do `firebase.json`, código com `kIsWeb`, ou plugins e armazenamento que se comportem diferente no navegador.
* **Verificação rápida web:** nas demais alterações de código ou interface, executar o [roteiro base](../tests/web/roteiro-base.json): cadastro, confirmação de e-mail, perfil, grupos, entrada por convite, fonte 1,3, recarregamento com e sem conexão e tela larga.
* **Falhas esperadas:** os fluxos das etapas ainda não concluídas são registrados como "falha esperada (etapa N)" e não bloqueiam a entrega. Uma falha fora dessa lista é defeito e bloqueia.

**Fase 2 (após as etapas 3 a 6):** cada fluxo alterado precisa da mesma conferência no Android e na web, e a lista de falhas esperadas só pode conter limitações documentadas da plataforma.

### Falhas esperadas na fase 1

| Fluxo | Comportamento atual na web | Etapa que resolve |
|---|---|---|
| Súmula ao vivo (rascunho local) | O armazenamento em arquivo não existe no navegador | 3 |
| Adicionar ou trocar foto | O recorte e a compressão não estão configurados para a web | 4 |
| Apito de fim de partida | O navegador pode bloquear som sem toque do usuário | 5 |
| Compartilhar carta | Depende do suporte do navegador ao compartilhamento de arquivos | 5 |
| Recarregar ou abrir sem internet | O navegador mostra a própria página de erro | 6 |

Ao concluir uma etapa, remova a linha correspondente desta tabela e amplie o roteiro base.

## Ferramenta

[`scripts/web-screen.mjs`](../scripts/web-screen.mjs) automatiza o Edge ou o Chrome sem janela pelo protocolo de depuração (CDP). Ele não exige dependências além do Node do projeto.

* Serve `build/web` com retorno para `index.html`, como o Firebase Hosting, ou usa uma URL já servida (`--url`).
* Usa perfil temporário do navegador, descartado ao final, ou um perfil persistente com `--profile` para testar dados salvos entre execuções.
* Liga a árvore de acessibilidade do Flutter e localiza elementos pelo rótulo visível. É o equivalente web da hierarquia do UI Automator.
* Viewport padrão de 360 × 640 lógicos com densidade 1,5, igual aos 540 × 960 px do AVD de referência.
* Confere cada texto digitado no campo ativo antes de seguir. Campos de senha e passos `"secret": true` aparecem como `***` nas evidências.
* Salva em `.dart_tool/verification/` as capturas (`.png`), a árvore de cada tela (`.json`), o console do navegador (`-console.log`) e os passos executados (`-passos.log`).
* Termina com código 1 em falha de passo e código 2 quando o console contém `Unhandled Exception`, `EXCEPTION CAUGHT`, `RenderFlex`, `Uncaught` ou exceções.

### Passos do roteiro

| Passo | Efeito |
|---|---|
| `{"goto": "/"}` / `{"reload": true}` | Abre ou recarrega a página e liga a acessibilidade (`"semantics": false` pula essa etapa) |
| `{"waitText": "Entrar", "timeout": 20000}` | Aguarda um rótulo visível |
| `{"tap": "Criar conta", "after": 600}` | Toca no menor elemento visível com o rótulo |
| `{"type": "texto", "secret": false}` | Digita no campo focado e confere o valor |
| `{"scroll": 400}` | Rola a tela (positivo desce) |
| `{"shot": "05-grupos"}` | Salva captura e árvore |
| `{"textScale": 1.3}` | Escala de fonte; restaure com `1` |
| `{"viewport": {"width": 1280, "height": 800, "deviceScaleFactor": 1, "mobile": false}}` | Muda o tamanho da tela |
| `{"offline": true}` | Corta ou devolve a rede da página |
| `{"confirmEmail": "email"}` | Abre o link de confirmação gerado pelo emulador |
| `{"cleanup": {"email", "password", "documents": ["users/{uid}"]}}` | Remove a conta temporária e os documentos listados |
| `{"wait": 1000}` / `{"note": "..."}` | Pausa / comentário |

`{ts}` em qualquer valor vira um sufixo único por execução. Os passos `confirmEmail` e `cleanup` só funcionam com o app servido localmente com emuladores. O `cleanup` também roda quando um passo anterior falha.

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

* O Edge e o Chrome usam o mesmo motor (Chromium). O Safari do iPhone não pode ser automatizado a partir do Windows. Teste-o manualmente num iPhone real quando a alteração afetar armazenamento, som, câmera ou compartilhamento, e informe quando isso não foi feito.
* O modo celular do navegador não simula teclado virtual nem gestos de toque reais.
* A conferência online exige `config/firebase.web.json` (`npm run firebase:configure:web`). A chave do reCAPTCHA v3 é opcional enquanto o enforcement do App Check estiver desligado; sem ela, a web não envia tokens do App Check. Os passos `confirmEmail` e `cleanup` falam apenas com os emuladores locais e não alcançam o Firebase online. Use contas temporárias e limpe apenas o que o teste criou, como no Android.
