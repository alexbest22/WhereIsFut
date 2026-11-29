# Instruções para agentes do WhereIsFut

## Commits

Antes de sugerir ou executar um `git commit` neste repositório, leia e siga integralmente [docs/padrao_commits_ia.md](docs/padrao_commits_ia.md).

Cada novo commit deve alterar exatamente um arquivo. Separe arquivos relacionados em commits individuais e confira o staging antes de cada commit. Aplique esta regra daqui em diante, preservando o histórico já publicado.

Esse documento é a fonte das regras de mensagens em português do Brasil, Conventional Commits, separação de responsabilidades, revisão das alterações, validações prévias e proteção de segredos. Consulte-o novamente antes de cada commit para aplicar sua versão atual.

## Contexto compartilhado e trabalho em paralelo

Este arquivo é o ponto de entrada para agentes em outros chats. Consulte também o [README](README.md), a [distribuição Android](docs/distribuicao_android.md), a [distribuição web](docs/distribuicao_web.md) e o documento da funcionalidade em andamento. Não presuma acesso ao histórico de outra conversa.

Pode haver outro agente trabalhando no mesmo repositório. Antes de editar, compilar, testar, instalar aplicativos ou publicar alterações:

* Confira `git status --short`, `git diff` e `git worktree list`; preserve alterações de outros chats.
* Use um checkout/worktree separado quando as tarefas disputarem os mesmos arquivos ou artefatos de build. A conversa de confirmação de e-mail já adotou esse isolamento.
* Confira dispositivos, portas e processos antes de iniciar ou encerrar emuladores. Não interrompa a suíte Firebase, o AVD ou a instalação usados por outro trabalho.
* Resultados de teste pertencem ao checkout, estado do código, ambiente e APK efetivamente testados. Mudanças de outro chat podem invalidar a correspondência entre um log antigo e o código atual.

## Subagentes especializados do projeto

Os subagentes do repositório ficam em `.agents/agents/` e devem ser acionados conforme a natureza da tarefa (ou ter seus protocolos executados diretamente quando subagentes não estiverem disponíveis na sessão):

* **[testador-em-tela](.agents/agents/testador-em-tela.md)** (junto da skill [testagem-em-tela](.agents/skills/testagem-em-tela/SKILL.md)): acionado somente nas alterações listadas em [Quando acionar](.agents/agents/testador-em-tela.md#0-quando-acionar): app (`lib/` com efeito em execução), assets, `android/`, web, dependências, regras que mudem fluxos do app, configurações do console do Firebase/Google Cloud que afetem o app e integração com a `main`. Documentação, CI, scripts de manutenção e testes isolados dispensam a testagem em tela. Executa a conferência visual real no aplicativo normal (`lib/main.dart`, sem doubles) no Android/AVD e no navegador conforme a fase de [teste_web.md](docs/teste_web.md), apresenta as screenshots em artefato visual e valida o APK release.
* **[auditor-seguranca-spark](.agents/agents/auditor-seguranca-spark.md)**: obrigatório ao criar ou alterar regras em `firestore.rules`, índices em `firestore.indexes.json`, esquemas de documentos ou transações. Verifica exigência de `email_verified`, separação de papéis, recibos imutáveis, cotas do plano Spark e cobertura em `tests/security/*.test.mjs`.
* **[validador-offline-concorrencia](.agents/agents/validador-offline-concorrencia.md)**: acionado em alterações que toquem em partidas, súmula, grupos, estatísticas, ranking, MVP ou rodízio. Garante isolamento do rascunho offline (`conta + projeto + partida`), sincronização idempotente sem duplicar gols/XP e concorrência FIFO na lista de presença e espera.
* **[revisor-ui-ux](.agents/agents/revisor-ui-ux.md)**: acionado em alterações visuais e novas telas. Revisa aderência ao tema escuro e tipografia (`Inter`/`Oswald`), responsividade em `540 × 960` com escala de fonte `1.3` sem `RenderFlex overflowed`, estados de tela (vazio, carregando, erro offline) e pluralização/acentuação em português.
* **[publicador-commits-release](.agents/agents/publicador-commits-release.md)**: acionado no fechamento de entregas para organizar commits atômicos (exatamente 1 arquivo por commit conforme [padrao_commits_ia.md](docs/padrao_commits_ia.md)) e, somente na integração com a `main`, incrementar a versão em `pubspec.yaml` uma vez, compilar/auditar o APK release assinado e publicar a Release no GitHub.

### Skills de design e animação

As skills de interface e movimento (`animate`, `improve-animations`, `find-animation-opportunities`, `break-ui`, `mobile-native`, `emil-design-eng` e as demais listadas em [skills-lock.json](skills-lock.json)) ficam em `.agents/skills/`. Vêm de [emilkowalski/skills](https://github.com/emilkowalski/skills), no commit registrado no lock, sob licença MIT ([aviso](.agents/skills/LICENSE-emilkowalski-skills.txt)). Foram escritas para web e React; neste projeto, aplique os princípios ao Flutter e ao `web/index.html`.

O Claude Code lê skills de `.claude/skills/`, que fica fora do Git (`.gitignore`) porque só contém atalhos para `.agents/skills/`: com `core.symlinks=false` no Windows, versionar os atalhos gravaria caminhos locais como texto. Depois de clonar, recrie os atalhos como junções, que não exigem modo de desenvolvedor:

```powershell
New-Item -ItemType Directory -Force .claude\skills | Out-Null
Get-ChildItem .agents\skills -Directory | ForEach-Object { cmd /c mklink /J ".claude\skills\$($_.Name)" $_.FullName }
```

Ao atualizar as skills, altere juntos as pastas em `.agents/skills/` e o `skills-lock.json`, e mantenha o aviso de licença.

## Processo de testagem

O processo estabelecido combina análise estática, testes automatizados, integração Android e conferência visual do aplicativo. **Teste de widget não substitui teste em tela**, e compilar um APK não comprova que o fluxo funciona no Android.

### 1. Análise e testes locais

Execute os checks pertinentes à alteração e corrija as falhas antes de declarar a entrega validada:

```powershell
flutter analyze
flutter test --concurrency=1
```

A execução serial é a referência nesta máquina com pouca memória. Para regras do Firestore, permissões, transações, concorrência ou consultas novas, execute também os testes de backend.

Com a suíte Firebase parada e as portas disponíveis:

```powershell
npm run test:backend
```

Esse comando inicia os emuladores, executa os testes e encerra os serviços que iniciou. Se a suíte local já estiver aberta, reutilize-a sem iniciar outra nem encerrar a existente:

```powershell
node --test --test-concurrency=1 tests/security/spark.test.mjs tests/security/live.test.mjs tests/security/statistics.test.mjs tests/security/rotation.test.mjs tests/security/mvp.test.mjs tests/security/crud.test.mjs tests/security/fotos.test.mjs tests/maintenance/cleanup.test.mjs tests/maintenance/backup.test.mjs
```

O backend local usa o projeto fictício `demo-whereisfut`, Authentication em `127.0.0.1:9099` e Firestore em `127.0.0.1:8080`. No Android, o host é `10.0.2.2`. `npm run emulators:seed` prepara somente os dados demonstrativos locais; nunca use o seed no Firebase online.

### 2. Integração no Android

Confira `flutter devices` e `adb devices` antes de escolher o aparelho. `emulator-5554` é um exemplo usado nos testes anteriores, não um identificador garantido. O AVD de referência é `WhereIsFut_Leve_API_30` (Android 11/API 30, 540 × 960, 2 GB de RAM).

Com o backend local e o dispositivo disponíveis, execute a integração afetada pela mudança:

```powershell
flutter test integration_test/firebase_emulators_test.dart -d <id-do-dispositivo>
flutter test integration_test/live_match_test.dart -d <id-do-dispositivo>
```

O primeiro fluxo cobre contas, perfil/foto, carta, grupo, convite, presença e promoção. O segundo cobre sorteio, súmula, lances, recuperação offline, sincronização e encerramento. Esses testes não comprovam automaticamente uma tela nova; amplie a integração quando necessário.

Nesta máquina com 8 GB de RAM, evite compilação completa e múltiplos AVDs simultâneos. A conversa anterior também compilou a integração com o AVD fechado, preservou o APK de teste e o executou depois no dispositivo. Ao usar essa alternativa, confirme que o binário corresponde ao alvo de integração e ao ambiente correto; um build posterior pode substituir `app-debug.apk`.

### 3. Conferência visual em tela (Agente `testador-em-tela`)

As alterações que atendem aos critérios de [Quando acionar](.agents/agents/testador-em-tela.md#0-quando-acionar) passam pelo agente [testador-em-tela](.agents/agents/testador-em-tela.md) e seguem o protocolo de [testagem-em-tela](.agents/skills/testagem-em-tela/SKILL.md), somente nas plataformas e nos fluxos afetados. As demais registram na entrega "testagem em tela dispensada" e o critério usado, sem deixar de executar os checks da seção 1. Em caso de dúvida, acione a testagem. Abra o aplicativo normal (`lib/main.dart`, sem doubles) no Android e percorra integralmente a funcionalidade implementada. Confira navegação, rolagem, legibilidade, texto ampliado (`font_scale 1.3`, restaurando `1.0` ao final), estados vazios, carregamento, erro sem conexão e recuperação, atualização manual, troca de conta e permissões relevantes entre organizador e jogador.

* Acione o subagente `testador-em-tela` ao concluir uma alteração que atenda aos critérios ou execute diretamente todas as etapas de `.agents/agents/testador-em-tela.md` quando subagentes não estiverem disponíveis na sessão.
* Use contas e dados fictícios de teste. Identifique se está no Firebase local ou online antes de agir.
* Aguarde a inicialização do Android, o teclado e as transições de tela; confirme o texto digitado na hierarquia XML e o resultado antes de avançar. Na validação anterior, um login falhou porque a automação digitou o e-mail incompleto.
* Salve evidências locais em `.dart_tool/verification/`: logs, capturas PNG e a hierarquia XML da tela. Use nomes que identifiquem funcionalidade e ambiente. Examine visualmente as capturas PNG e confira no `adb logcat` a ausência de `Unhandled Exception`, `RenderFlex`, `EXCEPTION CAUGHT` ou `FATAL EXCEPTION`; apenas gerar arquivos não constitui revisão visual.
* **Exibição obrigatória de screenshots ao final dos testes:** ao concluir a testagem em tela, copie sempre as capturas `.png` geradas em `.dart_tool/verification/` para o diretório de artefatos da conversa e apresente ao usuário um artefato visual contendo as screenshots das telas testadas (organizadas em seções ou carrosséis).
* A automação Android usa ADB/UI Automator para observar a hierarquia, interagir e capturar telas. Use os recursos disponíveis na sessão e siga as instruções da habilidade de controle escolhida.
* Os seletores substituídos por doubles na integração não validam a experiência nativa completa. Galeria/recorte/compartilhamento devem ser conferidos no app normal quando afetados. Não declare câmera física ou áudio validados sem observação efetiva.
* Após uma integração que instala um aplicativo de teste, reabra/reinstale o aplicativo normal quando necessário. Não deixe um binário de integração apresentado como versão normal validada.

### 3.1 Conferência no navegador (versão web)

A versão web é publicada em <https://where-is-fut.web.app> a cada atualização (seção 4) e ainda está em adaptação, em duas fases descritas em [teste_web.md](docs/teste_web.md):

* **Fase 1 (atual, até concluir as etapas 3 a 6):** teste web completo quando a alteração tocar arquivos ou comportamentos próprios da web; nas demais alterações que acionam a testagem em tela, verificação rápida com `node scripts/web-screen.mjs --steps tests/web/roteiro-base.json --prefix <funcionalidade>-web-local` sobre `flutter build web --release`. Fluxos ainda não adaptados entram como "falha esperada (etapa N)" e não bloqueiam; qualquer outra falha bloqueia.
* **Fase 2 (após as etapas 3 a 6):** a mesma exigência do Android em todas as entregas.
* `RenderFlex overflowed` só aparece em debug: para telas alteradas, repita o roteiro com `flutter run -d web-server` e `--url`.
* O Safari do iPhone não é automatizável no Windows. Informe quando o teste manual em iPhone não foi feito.
* Compilar a web exige o suporte web do Flutter ativo (`flutter config --enable-web`); nesta máquina ele já está ativado. Builds Android não são afetados.

### 4. Ambiente online, atualização obrigatória do APK e Release no GitHub

O projeto online é `where-is-fut`, no plano Spark, sem Cloud Functions. A execução online é explícita:

```powershell
flutter run -d <id-do-dispositivo> --dart-define-from-file=config/firebase.online.json
```

Não misture esse ambiente com os emuladores Firebase. Regras alteradas precisam de publicação para valer online; informe quando a validação foi somente local. Não publique mudanças de outro chat como parte da sua tarefa.

**Uma versão por integração:** branches de funcionalidade não alteram `version:` no `pubspec.yaml`, não geram APK release, não executam `release:publish` e não publicam o site. Elas terminam com commits de um arquivo e os testes da própria funcionalidade passando. O lançamento acontece uma única vez, na integração com a `main`:

1. Crie a branch de integração a partir da `main` remota (`git switch -c integracao/<versao> origin/main`).
2. Traga cada branch pronta por rebase e avanço rápido, mantendo o histórico linear da `main` sem commits de merge: `git switch <branch>`, `git rebase integracao/<versao>`, `git switch integracao/<versao>` e `git merge --ff-only <branch>`. Como cada commit altera um arquivo, o conflito é resolvido dentro do próprio arquivo e a regra de um arquivo por commit se mantém. Integre primeiro as branches das quais outras dependem e deixe para o fim as que ainda estão em andamento.
3. Valide o código integrado por completo (seções 1 a 3), porque cada branch testou apenas a sua parte.
4. Faça um único incremento de versão e siga a regra abaixo, com notas da Release que reúnam o que veio de todas as branches integradas.
5. Envie o resultado para a `main` (`git push origin integracao/<versao>:main`).

**Regra obrigatória de entrega de APK, site e GitHub Release:** cada integração na `main` deve ser atualizada também no APK release assinado, publicada no [GitHub Releases](https://github.com/alexbest22/WhereIsFut/releases) para download do aplicativo e publicada no site <https://where-is-fut.web.app>, descrevendo claramente em português tudo o que foi adicionado, alterado ou corrigido naquela atualização:

1. Incremente a versão e o número após `+` em `pubspec.yaml` (ex.: `0.1.2+3`), permitindo que instalações Android anteriores assinadas pela mesma chave recebam a atualização sem perder dados locais.
2. Gere o APK release assinado seguindo [distribuição Android](docs/distribuicao_android.md):

```powershell
flutter analyze
flutter test --concurrency=1
flutter build apk --release --dart-define-from-file=config/firebase.online.json
```

3. Audite o APK (`apksigner` RSA 4096/v2, `zipalign` 16 KiB, pacote `com.whereisfut.where_is_fut`, arquiteturas ARM/ARM64/x86_64, ausência de `debuggable` e de segredos), instale e confira os fluxos em tela em **AVD separado** para preservar a instalação de desenvolvimento e seus rascunhos.
4. Publique (ou atualize) o release no GitHub anexando o APK assinado (`WhereIsFut-v<versao>+<build>.apk` e `.sha256`) e informando obrigatoriamente a descrição detalhada do que foi adicionado:

```powershell
npm run release:publish -- --notes-file <arquivo-com-o-que-foi-adicionado.md>
```

5. Registre a nova versão, data, tamanho em bytes, hash SHA-256 e resumo das adições em [docs/distribuicao_android.md](docs/distribuicao_android.md).
6. Publique o site a partir do mesmo commit e da mesma versão, seguindo [distribuição web](docs/distribuicao_web.md). O build usa `config/firebase.web.json` (local, fora do Git; gere com `npm run firebase:configure:web`):

```powershell
npm run web:build
npm run firebase:deploy:web
node scripts/web-screen.mjs --url https://where-is-fut.web.app --steps tests/web/roteiro-online.json --prefix <versao>-web-online
```

7. Registre data, versão e commit da publicação web em [docs/distribuicao_web.md](docs/distribuicao_web.md).

No teste online anterior foram usados conta e grupo temporários, com conferência de login, carta e acesso ao grupo privado; os dados temporários foram removidos ao final. Em novas validações online, mantenha a limpeza restrita aos registros criados pelo próprio teste e preserve os demais dados. Nunca registre credenciais, tokens ou assinatura privada em commits, screenshots compartilhadas ou documentação.

### 5. Evidências e comunicação do resultado

Ao concluir, informe separadamente: análise estática, testes Flutter, testes de regras, integração Android, conferência visual (Android e web, com as falhas esperadas da fase) e validação online/release, conforme o que realmente executou. Registre falhas corrigidas e limitações. Não apresente resultados históricos de outra conversa como testes da alteração atual.

Os registros da conversa paralela e os artefatos anteriores em `.dart_tool/verification/` confirmam testes Android e visuais de funcionalidades anteriores e do APK release. Eles **não validam automaticamente alterações posteriores**. Arquivos antigos com prefixo `stats-` tratam da contabilização na súmula e não comprovam o painel novo.

O painel pessoal teve sua conferência visual concluída em 17/11/2026, no app normal com Firebase local e AVD API 30 exclusivo. Foram conferidos estado vazio, totais, histórico, páginas de 20 + 3 resultados, erro sem conexão e recuperação, atualização manual, súmula, acesso pela carta, texto ampliado e troca de conta. Consulte [o relatório e as evidências](docs/teste_painel_estatisticas.md). Os artefatos dessa validação usam o prefixo `panel-local-`. A execução integral dos arquivos existentes de `integration_test`, o aparelho físico e o ambiente online/release não fazem parte dessa conferência.

## Ordem das funcionalidades complementares

Siga [funcionalidades_complementares.md](docs/funcionalidades_complementares.md): painel de estatísticas e histórico → ranking por grupo e gestão de integrantes → rateio e convites por link → MVP → rodízio e temporadas.

A súmula já possui rascunho offline e sincronização idempotente. Offline permanece na cobertura de regressão, fora do backlog de implementação. Preserve os testes de persistência, recuperação, isolamento por conta/projeto/partida e sincronização sem duplicação.

## Contas permanentes de testagem

As contas de teste fornecidas pelo usuário são permanentes. Consulte o registro local `info/whereisfut-protected-test-accounts.json` no diretório retornado por `git rev-parse --git-common-dir`; ele é compartilhado pelos worktrees e fica fora do versionamento.

Não excluir nem recriar essas identidades do Authentication ou seus perfis, não redefinir suas senhas e não incluí-las na limpeza dos testes. Limpezas devem atingir apenas registros temporários criados pela própria execução. Na ausência do registro local, não presumir que contas existentes sejam descartáveis.

Não registrar senhas nos arquivos do projeto, logs, capturas, commits ou descrições de PR. Os acessos permanecem na conversa ou em armazenamento privado apropriado.

A limpeza automática de cadastros não confirmados (`scripts/cleanup-unverified-accounts.mjs`, agendada em `.github/workflows/limpar-contas-nao-confirmadas.yml`) preserva essas contas pelo registro local e pelo segredo `WHEREISFUT_PROTECTED_UIDS` do GitHub. Ao adicionar uma conta permanente, atualize os dois. Na tela de confirmação, use **Sair e usar outra conta** com contas permanentes; **Excluir cadastro** apaga a identidade.

## Confirmação de e-mail

O cadastro libera perfil, carta e grupos somente com usuário e ID token confirmados. O Firestore também exige a claim `email_verified`; testes com contexto autenticado devem fornecê-la explicitamente quando simularem uma conta confirmada. Não relaxe as regras para fazer fixtures antigas passarem.

Contas anteriores ainda não confirmadas devem usar o link de confirmação e atualizar o aplicativo. Não pré-confirme identidades reais pelo Admin SDK para contornar esse fluxo. O seed pré-confirma somente contas fictícias nos emuladores.

A validação e as limitações desse fluxo estão em [teste_confirmacao_email.md](docs/teste_confirmacao_email.md). Confira o ambiente antes de testar: a suíte isolada de e-mail usa o projeto fictício `demo-whereisfut-email` e portas próprias, sem substituir os serviços do outro checkout.

## Publicação da confirmação de e-mail

Em 17/11/2026, o PR #1 foi integrado na main remota em `5ae8ac1` e as regras de `where-is-fut` passaram a exigir `email_verified`. O APK 0.1.1+2 mantém a chave anterior. As contas permanentes e seus perfis foram preservados; não foram pré-confirmados.

Este checkout integrou a main remota antes da publicação do painel de estatísticas, preservando a exigência da claim e os contextos de contas confirmadas. O código antigo não deve substituir as regras online publicadas. Consulte o relatório [teste_confirmacao_email.md](docs/teste_confirmacao_email.md) para os resultados da outra implementação.
