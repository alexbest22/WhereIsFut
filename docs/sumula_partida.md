# Súmula, evolução das cartas e sorteio balanceado

Revisão de 16/11/2026. Especificação adaptada e implementada no Flutter/Riverpod e no Firebase Spark do WhereIsFut.

## Fluxo da partida

1. **Aberta:** integrantes confirmam/cancelam presença e entram na espera. Um responsável publica o sorteio. Alterações nas presenças invalidam esse sorteio para o início.
2. **Em andamento:** o responsável toca em **Iniciar Fut**, confirma o fechamento da lista e assume como mesário. Horário de início, responsável e composição dos times ficam registrados no servidor. Presença e times ficam fechados.
3. **Finalizada:** o mesário confere o placar e toca em **Encerrar Fut**. Todos os lances locais precisam ser sincronizados. A súmula é congelada e as cartas são atualizadas por participante, com recuperação em caso de interrupção.

O horário agendado não inicia uma partida automaticamente. O cronômetro é progressivo, pode pausar/retomar e tem limite de quatro horas. A tela pode permanecer acesa enquanto visível; um alerta sonoro acompanha o encerramento. Não há encerramento automático por tempo.

Integrantes acompanham placar, times e lances. Somente o mesário que iniciou, enquanto continuar responsável ativo, controla a partida. Use um aparelho para controlar o relógio; alterações concorrentes incompatíveis precisam ser conferidas antes de descartar um rascunho.

## Sorteio balanceado

O sorteio usa somente **confirmados ativos**, incluindo goleiros. Não inclui a espera. Aceita de 2 a 100 jogadores.

- A força padrão é o Overall da carta, calculado para a posição canônica no grupo.
- O responsável pode ajustar **Nível para o sorteio**, de 50 a 99, sem alterar XP, atributos ou Overall oficial da carta. **Usar carta** remove esse ajuste.
- Os tamanhos dos times e as quantidades de goleiros e de jogadores de linha diferem em, no máximo, uma pessoa.
- A divisão procura o mínimo global da **diferença de força total**, respeitando essas quantidades. Isso permite compensar uma pessoa extra com notas menores quando o total for ímpar.
- Médias continuam visíveis. Entre divisões com a mesma força total, consideram-se qualidade dos goleiros, distribuição de posições e atributos. Empates usam uma semente aleatória para variar os times.
- Ajustes posteriores entre jogadores de mesma força melhoram posições/atributos sem sacrificar o ótimo de força total.

Exemplo: forças 90, 80, 70 e 60 permitem 90+60 contra 80+70, ambos com total 150. Com três jogadores 99, 50 e 50, a melhor compensação por força total é 99 contra 50+50.

Não é possível inventar equilíbrio quando as notas disponíveis o impedem. Dois jogadores 99 e 50, por exemplo, continuarão diferentes. A tela informa a diferença e orienta conferir níveis ou reunir mais jogadores. Novos cadastros têm atributos 60; o ajuste do grupo é útil enquanto não existe histórico suficiente. As notas são uma estimativa da habilidade, não garantia de placar.

### Publicação segura

O cálculo roda fora da thread de interface. A preparação grava snapshots individuais, vinculados à versão do elenco. As regras conferem UID, vínculo ativo, nome, posição, XP/atributos canônicos e eventual ajuste de força.

A publicação e o início exigem o conjunto completo de confirmados, sem duplicação, além das quantidades equilibradas. Preparar por jogador evita exceder os limites de acesso a documentos das regras em uma única operação. [Limites das operações atômicas](https://firebase.google.com/docs/firestore/manage-data/transactions).

As regras validam a integridade dos snapshots, a cobertura do elenco e a distribuição quantitativa. A busca do ótimo é executada e testada no cliente; não se presume que as regras executem o algoritmo de otimização.

Código: [sorteio](../lib/features/matches/domain/balanced_team_draw.dart) e [repositório](../lib/features/matches/data/firebase_live_match_repository.dart).

## Registro dos lances

Cada jogador tem ações **+Gol**, **+Assist** e **+Defesa**. A assistência exige escolher um gol ainda sem assistência, do mesmo time e marcado por outra pessoa. Uma defesa de jogador de linha representa defesa/desarme.

Placar e contadores mudam junto com o registro da operação. **Desfazer** anula o último lance ativo, preservando o histórico. Para desfazer um gol com assistência, desfaça a assistência primeiro. Ninguém de fora do snapshot dos times recebe lances ou evolução.

IDs aleatórios e estáveis identificam as operações. Repetir uma solicitação confirmada retorna seu resultado sem somar novamente. As regras exigem reciprocidade entre partida, jogador e operação; um placar ou contador isolado não pode ser gravado.

## Rodízio "quem ganha fica"

Partidas sorteadas em 3 a 10 equipes iniciam com rodízio, e o critério de empate é escolhido em **Iniciar Fut**. O estado fica em `jogo.rodizio`:

```text
criterio   saem_ambos | menos_tempo | penaltis
quadra     [mais antigo, desafiante]        desde   queda em que cada um entrou
fila       próximos times, em ordem         queda   número da queda atual (até 500)
placar     placar da queda, paralelo à quadra
inicioMs   cronômetro no início da queda    base    lances ativos no início da queda
vitorias / jogos / sofridos   contadores por time (quedas encerradas)
campeao    definido no encerramento do Fut
```

- **Lances:** somente jogadores dos dois times em quadra, que não tenham saído. O gol soma no placar da queda (e, para A e B, também no placar A × B legado). Desfazer e dar assistência valem apenas para lances da queda atual (`eventosAtivos` após `base`).
- **Operação `queda`:** o campo `time` guarda quem fica (`null` quando saem os dois). As regras recalculam o vencedor pelo placar e pelo critério: o vencedor fica (mantém `desde`), o perdedor vai para o fim da fila e entra o primeiro da fila. Quando saem os dois, a fila passa a ser `fila + quadra`. Vitória da queda só por gols ou pênaltis; "fica quem entrou depois" não soma vitória e, na primeira queda, faz saírem os dois.
- **Encerramento:** `campeao` é o único time com mais quedas vencidas, ou `null`. Na carreira, a vitória do dia vale para o campeão; no XP, cada queda vencida pelo time conta como vitória (veja [Evolução diferenciada](#evolução-diferenciada)). Zero gols sofridos exige queda encerrada (`jogos > 0`) e soma os gols sofridos na queda em andamento. A queda em andamento no encerramento não entra em quedas jogadas nem vencidas.
- **Substituições (`substituicao`) e saída (`saida`):** alteram somente `time` ou `saiu` do snapshot do jogador, na mesma gravação da operação. Funcionam também sem rodízio. Os números do jogador permanecem e a evolução usa o time final.
- **Sem conexão:** essas operações entram no mesmo rascunho e na mesma fila idempotente dos lances. O controlador reconstrói o rodízio a partir de todas as operações (servidor, confirmadas e pendentes) e a escalação aplicando as trocas em ordem.
- **Limite de expressões:** cada requisição das regras avalia no máximo 1.000 expressões. O formato da operação é validado somente na atualização da partida (`operationShape` em `startLive`/`liveStep`), e as gravações vinculadas (jogador e lances) não repetem as verificações de mesário já feitas ali. Os lances são avaliados antes dos demais ramos, por serem os mais frequentes.

Partidas sem `rodizio` (dois times ou APKs anteriores) mantêm o comportamento anterior.

Código: [rodízio](../lib/features/matches/domain/team_rotation.dart), [resultado](../lib/features/matches/domain/match_outcome.dart) e testes de regras em [rotation.test.mjs](../tests/security/rotation.test.mjs).

## Cronômetro e funcionamento sem conexão

O mesário usa tempo monotônico enquanto a tela está aberta. Atualizações do servidor não reiniciam seu relógio local. Ao reabrir, o tempo é reconstruído por uma âncora UTC, limitada a quatro horas. O servidor limita a duração declarada ao tempo transcorrido desde o início, com pequena tolerância de relógio.

Lances, jogadores, relógio e solicitações pendentes são persistidos no diretório privado do aplicativo. O arquivo é separado por **projeto, UID, grupo e partida**, com escrita serializada e substituição do arquivo temporário. Dados de outra conta ou ambiente são rejeitados. Backup Android do app foi desabilitado.

A interface identifica alterações pendentes; a confirmação oficial só ocorre após o servidor aceitar. A sincronização repete os mesmos IDs após perda de resposta. A súmula pode ser fechada somente online e depois de sincronizar tudo.

Limites: 1.000 lances ativos, 2.000 operações de lance/anulação, até 1.000 solicitações locais pendentes e arquivo local de até 2 MiB. Se o servidor já encerrou ou alterou a partida de forma incompatível, o rascunho é preservado para conferência; descartar exige confirmação na interface.

Código: [controlador](../lib/features/matches/presentation/live_match_controller.dart), [relógio](../lib/features/matches/domain/match_clock.dart) e [persistência local](../lib/features/matches/data/live_match_store.dart).

## Evolução diferenciada

**Todo encerramento contabiliza as estatísticas dos participantes**, independentemente da duração: partidas, gols, assistências, defesas e vitórias, e, com rodízio, as quedas encerradas jogadas e vencidas pelo time (`quedas` e `quedasVencidas` em `playerStats`). Empates e derrotas não somam vitória. Os totais são aplicados uma única vez por participante/partida; repetir o encerramento ou concluir uma atualização interrompida não duplica os números.

A **partida é o Fut inteiro**, do início ao encerramento da súmula, com todas as quedas do rodízio. Partidas com **dez minutos ou mais** no total também concedem XP; quedas curtas (por exemplo, de 8 minutos) não impedem o XP quando o Fut inteiro passa de dez minutos. A duração mínima afeta somente a evolução dos atributos; partidas menores contam todas as estatísticas sem conceder XP. O XP é calculado uma vez por participante, no encerramento, sobre os totais do Fut.

A tabela concede **XP**, limitado a **4 por atributo por partida**. Com rodízio, o teto sobe **1 a cada 2 quedas jogadas pelo time**, até **8**, para quem joga muitas quedas não bater no teto cedo:

| Evento | Linha | Goleiro |
| --- | --- | --- |
| Gol | +2 FIN e +1 DRI por gol | +1 FIN por gol |
| Assistência | +2 PAS | +1 PAS |
| Duas defesas/desarmes | +1 DEF | +2 DEF e +1 RIT |
| Vitória (sem rodízio: placar; com rodízio: cada queda vencida) | +1 RIT e +1 FIS | +1 DEF e +1 FIS |
| Zero gols sofridos | +1 DEF | +3 DEF |
| Partida concluída | +1 FIS | +1 FIS |

O teto é aplicado **depois de somar** os eventos e bônus. Sem rodízio, vitória e partida concluída somam até 2 FIS; com rodízio, cada queda vencida soma mais 1 FIS, até o teto. Empate não concede vitória. O bônus de zero gols sofridos considera o placar adversário na súmula final.

Exemplo: um ala cujo time venceu 4 de 4 quedas e marcou 4 gols recebe +4 RIT, +6 FIN (8 limitado ao teto 6), +4 DRI, +1 DEF e +5 FIS.

**Compatibilidade:** cartas gravadas antes de `quedas`/`quedasVencidas` contam zero. As regras aceitam recibos no formato anterior (sem esses campos) enquanto APKs antigos circulam; como a fórmula mudou com rodízio, um APK antigo só consegue aplicar resultados de partidas sem rodízio até ser atualizado.

### Custo dos pontos

O custo depende do **valor do próprio atributo**, independentemente do Overall da carta:

| Valor atual do atributo | XP para aumentar um ponto |
| --- | --- |
| 50–64 | 4 |
| 65–79 | 8 |
| 80–89 | 16 |
| 90–98 | 32 |
| 99 | Máximo |

O XP excedente passa para o próximo ponto. O valor 60 inicial corresponde a 40 XP acumulados; 65 a 60 XP, 80 a 180 XP, 90 a 340 XP e 99 a 628 XP. Somente o XP canônico é persistido. Atributos e progresso são derivados dessa tabela; não existem duas cópias oficiais editáveis.

Isso evita saltos de vários pontos em uma única partida e torna os níveis altos mais difíceis. A tela da carta mostra o progresso de cada atributo. O resumo pós-jogo mostra o XP recebido e a mudança de Overall; quando alguém sobe, apresenta o resumo da evolução.

Os tiers permanecem **Bronze 50–64, Prata 65–79, Gold 80–89 e Especial 90–99**. Overall continua sendo a média ponderada pela posição, conforme o [design system](design_system_e_sistema_de_cartas.md).

Código: [carreira](../lib/features/cards/domain/player_career.dart), [atributos](../lib/features/cards/domain/player_attributes.dart) e [motor de evolução](../lib/features/matches/domain/match_evolution_engine.dart).

## Dados, privacidade e aplicação dos resultados

```text
users/{uid}                                      perfil privado e atributos legados
users/{uid}/media/avatar                         foto privada
playerStats/{uid}                                XP e totais competitivos, sem nome/foto/grupo
playerStats/{uid}/results/{proofId}               recibo privado com antes/depois e origem
 groups/{groupId}/matches/{matchId}               presença, estado, relógio e placar
 groups/{groupId}/matches/{matchId}/lineups/{id}   preparação e publicação do sorteio
 .../lineups/{id}/players/{uid}                   snapshot dos jogadores e contadores
 .../liveOperations/{id}                         histórico de operações (lances, quedas e substituições)
 groups/{groupId}/seasons/{n}                     Hall da Fama: temporada encerrada, imutável
 groups/{groupId}/seasonState/current             número e início da temporada atual
```

Atributos do perfil antigo permanecem imutáveis para compatibilidade. A carta atual lê `playerStats`. Perfis antigos sem esse documento começam em 60; o cadastro/edição inicializa sua carreira quando necessário.

`playerStats` permite consulta de um UID conhecido por usuários autenticados, sem listagem. Contém apenas XP, totais, versão, timestamp e um identificador opaco. O grupo e a partida de origem ficam no recibo, que somente o titular ou integrantes do grupo podem consultar. Perfis, e-mail e fotos continuam privados. O sorteio e a súmula compartilhados não recebem cópias de fotos pessoais.

O encerramento congela a súmula. Depois, cada participante recebe uma transação com **carreira + recibo + marcador na partida**. As regras recalculam o XP esperado e bloqueiam alteração direta, aplicação por pessoa sem autoridade e processamento repetido do mesmo participante/partida. Concorrência usa a versão atual da carreira; falhas transitórias podem ser repetidas.

O mesário aplica todos os resultados, com progresso e opção de concluir uma atualização interrompida. O próprio participante também pode aplicar seu resultado pendente. Sem Functions no Spark, esse trabalho exige um cliente conectado; não existe processador automático na nuvem. Uma falha entre participantes não desfaz recibos já confirmados nem os concede outra vez.

As regras validam autoria e consistência dos eventos relatados pelo mesário. Elas não comprovam que uma jogada ocorreu fisicamente.

## Craque da partida (MVP)

A súmula encerrada mostra a votação de craque. Ela abre no encerramento registrado pelo servidor e fica disponível por **2 horas**.

- Votam somente os participantes do sorteio publicado que continuam integrantes ativos. Cada um vota uma vez, em outro participante. O voto é imutável e só o eleitor o lê.
- A apuração pública guarda contagem por jogador, total e líderes. Cada voto atualiza a apuração na mesma transação, e as regras conferem incremento, total e líderes. Maioria estrita troca o líder; empate no topo soma ao grupo de líderes.
- Durante a votação, a tela mostra apenas o total de votos. Depois do prazo, mostra os craques e os votos recebidos.
- Empatados no topo dividem o título: cada um recebe o selo e o bônus.
- O bônus é de **+2 XP DRI e +1 XP RIT**, fora do teto de 4 XP da súmula e limitado ao máximo 99. Partidas com menos de dez minutos concedem só o selo. Partidas, gols e vitórias não mudam.
- Sem Functions, o bônus é registrado pelo primeiro integrante ativo que abrir a súmula depois do prazo. A transação grava carreira, recibo e marcador na apuração. Repetir não concede de novo, e falhas podem ser repetidas pelo botão **Registrar craque na carta**.

```text
 groups/{groupId}/matches/{matchId}/mvpVotes/{uid}   voto imutável, lido só pelo eleitor
 groups/{groupId}/matches/{matchId}/mvp/apuracao     contagem, líderes e prêmios concedidos
playerStats/{uid}/premios/{proofId}                  recibo do bônus com antes/depois
```

Os recibos de prêmio ficam fora de `results`, porque o histórico dos APKs anteriores exige que cada recibo some uma partida. O histórico atual consulta os prêmios das partidas exibidas e mostra o selo **Craque da partida**. Código: [votação](../lib/features/matches/domain/mvp_vote.dart), [repositório](../lib/features/matches/data/firebase_mvp_repository.dart) e [tela](../lib/features/matches/presentation/mvp_vote_section.dart).

## Verificação

Testes cobrem busca exaustiva de divisões pequenas, 100 jogadores, tabelas de XP, faixas, teto 99, relógio, isolamento de rascunhos, recuperação offline, perda de resposta, edição por mesário, assistências, anulações, falsificação e idempotência.

Em 16/11/2026, a validação atual passou na análise estática, em 41 testes Flutter e 41 testes de regras. A integração Android API 30 passou com seis participantes, times 3 × 3, um goleiro por time, lances, pausa, rascunho offline recuperado ao reabrir, sincronização e encerramento. No Spark online, passaram as transições da súmula, bloqueios e aplicação única dos resultados; as contas temporárias foram removidas. A regressão de partidas curtas verifica contagem das estatísticas sem XP; ganhos e faixas também são verificados nas suítes Flutter e de regras. O som não foi validado auditivamente no AVD sem áudio.

```powershell
flutter analyze
flutter test --concurrency=1
npm run test:backend
flutter test integration_test/live_match_test.dart -d emulator-5554
```

Com a suíte Firebase já aberta, reutilize-a com `node --test --test-concurrency=1 tests/security/spark.test.mjs tests/security/live.test.mjs tests/security/rotation.test.mjs`.
