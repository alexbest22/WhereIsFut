# Especificação de Funcionalidades Complementares e Evolução do Produto

Este documento reúne os módulos complementares necessários para tornar o **Aplicativo Organizador de Rachas e Peladas** completo sob a ótica operacional, financeira, social e de resiliência técnica, fechando todo o ciclo de vida de um grupo esportivo.

## Sequência de execução aprovada

**Painel de estatísticas e histórico → ranking por grupo e gestão de integrantes → rateio e convites por link → MVP → rodízio e temporadas.**

A implementação começa pela etapa 1. Cada etapa deve entregar interface, regras de acesso e validações antes de avançar à seguinte. A resiliência offline já existente sai do backlog de implementação e permanece como cobertura obrigatória de regressão.

### Etapa 1 — Painel de estatísticas e histórico

**Estado:** implementada, validada localmente e em tela, e publicada no projeto online `where-is-fut` (APK **0.1.2+3**). Disponível em **Meus grupos → Estatísticas e histórico** e em **Minha carta**.

* **Painel pessoal:** partidas, vitórias, gols, assistências, defesas e percentual de vitórias, considerando todos os grupos e somente resultados já aplicados à carta.
* **Histórico pessoal paginado:** resultados mais recentes primeiro, em páginas de até 20 registros; exibir desempenho individual, vitória quando registrada, XP efetivamente acrescentado e acesso à súmula.
* **Fonte existente:** totais em `playerStats/{uid}` e recibos imutáveis em `playerStats/{uid}/results/{id}`, sem duplicar contadores ou aplicar resultados durante a consulta.
* **Privacidade:** somente o titular pode listar os próprios recibos, com limite por consulta. Preservar a autorização existente para leitura individual e acesso à súmula por integrantes ativos do grupo.
* **Compatibilidade:** recibos existentes não distinguem empate de derrota nem guardam a data da partida; exibir “Participação” quando não houver vitória e identificar a data como registro do resultado. O histórico continua disponível ao titular mesmo após perder acesso ao grupo; a súmula mantém suas regras de acesso.
* **Estados de interface:** carregamento, ausência de partidas, erro com nova tentativa, atualização manual e carregamento de mais registros sem perder os anteriores.

**Validação:** 56 testes Flutter e 47 testes de regras passaram na implementação inicial, incluindo 12 novos testes de domínio/interface e 4 de autorização, paginação e idempotência do histórico. Os testes existentes de rascunho e recuperação offline permanecem na suíte. A conferência visual posterior passou no app normal em Android API 30 com Firebase local: estado vazio, totais, paginação de 20 + 3 resultados, falha de conexão/recuperação, súmula, texto ampliado e troca de conta. Após corrigir a pluralização do histórico, a análise estática e os 12 testes do módulo passaram novamente. Consulte o [relatório de teste em tela](teste_painel_estatisticas.md). Os arquivos existentes de `integration_test` não foram reexecutados nessa conferência.

### Etapa 2 — Ranking por grupo e gestão de integrantes

**Estado:** implementada, validada localmente e em tela, e publicada no projeto online `where-is-fut` (APK **0.1.3+4**). Disponível em **Detalhes do grupo → Ranking e pódio do grupo** e no menu de gestão dos integrantes ativos.

* **Quadros de liderança por grupo:** abas **Maior Overall**, **Artilheiro**, **Garçom** e **Paredão**, apresentando o Top 3 em cartas estilo EA FC e o desempenho individual restrito exclusivamente às partidas encerradas do grupo e aos integrantes ativos.
* **Gestão de papéis e remoção:** o proprietário (`ownerUid` / `proprietario`) pode promover jogadores ativos a administradores, rebaixar administradores a jogadores e remover integrantes não proprietários; administradores podem remover apenas jogadores comuns.
* **Proteção do proprietário e fila de partidas:** as Security Rules impedem alterar o papel ou desativar o proprietário e impedem reativar vínculos inativos por `update`. Após a remoção, o repositório executa nas partidas abertas do grupo a limpeza das inscrições do integrante (`limparInativo`) e o avanço da fila de espera (`avancarFila`), cada transição validada pelas regras.
* **Estados de interface:** abas interativas, estados vazios quando não há partidas encerradas ou destaques na categoria, atualização manual, tratamento de erro sem conexão com recuperação e compatibilidade com texto ampliado (`1.3x`).

**Validação:** 62 testes Flutter e 49 testes de regras/emuladores passaram, incluindo testes unitários de cálculo de ranking/desempate, testes de widget das abas e permissões de gestão e teste de segurança para promoção, rebaixamento, proteção do proprietário e limpeza de fila após remoção. A conferência visual em tela passou no app normal em Android API 30 (`WhereIsFut_Leve_API_30`, 540 × 960) com 0 crashes ou overflows no `adb logcat`.

O sorteio em múltiplas equipes (2 a 6 na interface, até 10 no servidor) e a escolha de jogadores por time foram entregues fora desta sequência, no APK **0.1.4+5**.

### Etapa 3 — Convites por código (rateio adiado)

**Estado:** implementada, validada em tela e publicada no APK 0.1.6+7, com as regras publicadas em `where-is-fut`. O rateio da quadra e o botão de Pix ficaram para uma etapa futura, por decisão do usuário.

* **Dois tipos de convite no mesmo formato `FUT-XXXX-XXXX`** (8 símbolos sem caracteres ambíguos), na coleção `invites`: o código do grupo, sem limite de entradas, e o convite individual, de uso único. Nenhum dos dois expira: valem até o responsável gerar outro ou revogar.
* **Compatibilidade:** o token de 43 caracteres do APK 0.1.5 continua aceito nas regras e na tela de entrada, mas o aplicativo não gera mais esse formato.
* **Sem domínio próprio (até a 0.3.0):** o WhatsApp não torna clicáveis esquemas como `whereisfut://`. A mensagem compartilhada trazia só o código, e a tela *Entrar por convite* preenche o campo a partir da área de transferência.
* **Link de download:** desde que o repositório ficou público, a mensagem aponta para a Release mais recente no GitHub. `--dart-define=APP_DOWNLOAD_URL=...` troca o endereço, e o valor vazio o omite.

**Validação:** consulte o [relatório de teste em tela](teste_convites_codigo.md).

**Convite por link:** a mensagem passa a levar `https://where-is-fut.web.app/convite/FUT-XXXX-XXXX`, que abre o app Android direto no convite (App Links verificados pelo Firebase Hosting) ou, sem o app, o próprio site. Detalhes em [convite_por_link.md](convite_por_link.md). O rateio permanece como evolução futura.

### Etapa 4 — Votação de craque da partida (MVP)

**Estado:** implementada, validada e publicada no APK e no site 0.1.9+10, com as regras publicadas em `where-is-fut`. Disponível na súmula encerrada (**Ver súmula, evolução e craque**) e no histórico pessoal.

* **Janela de 2 horas** contada a partir do encerramento registrado pelo servidor (`jogo.finalizadaEm`). Antes do encerramento e depois do prazo, as regras recusam novos votos.
* **Quem vota:** participantes do sorteio publicado que continuam integrantes ativos. Cada um vota uma única vez, em outro participante; o voto não pode ser alterado e só o próprio eleitor o lê.
* **Apuração pública** em `groups/{g}/matches/{m}/mvp/apuracao`: contagem por jogador, total e líderes. Como as regras não percorrem coleções, cada voto atualiza os líderes na mesma transação, e as regras conferem o incremento. Durante a votação a tela mostra só o total de votos, para não influenciar os eleitores.
* **Empate no topo:** os empatados dividem o título, e cada um recebe o selo e o bônus (decisão do usuário).
* **Bônus:** +2 XP DRI e +1 XP RIT, na tabela de XP da súmula e fora do teto de 4 XP por partida. Partidas com menos de 10 minutos dão só o selo, sem XP, como já ocorre na evolução. Partidas, gols e vitórias não mudam.
* **Concessão sem Functions:** depois do prazo, qualquer integrante ativo que abrir a súmula registra o selo e o bônus de cada craque, numa transação com carreira + recibo + marcador na apuração. Repetir não concede de novo, e o bônus independe da ordem em relação à evolução da partida.
* **Recibos de prêmio** em `playerStats/{uid}/premios/{id}`, separados de `results`, para não alterar o histórico lido pelos APKs anteriores. O histórico consulta os prêmios das partidas exibidas e mostra o selo **Craque da partida**.
* **Sem escopo nesta etapa:** o sistema anti-furo (seção 3.2), descrito junto da votação mas fora do backlog aprovado.

**Validação:** consulte o [relatório de teste](teste_mvp.md).

### Etapa 5 — Rodízio e temporadas

**Estado:** implementada e validada localmente (análise estática, testes Flutter e testes de regras nos emuladores), desenvolvida em paralelo à etapa 4 (MVP) por decisão do usuário. Conferida em tela e publicada no APK e no site 0.1.9+10, com as regras publicadas em `where-is-fut`.

* **Rodízio "quem ganha fica":** partidas sorteadas em 3 a 10 equipes iniciam com A e B em quadra e as demais na fila, na ordem do sorteio. O mesário toca em **Encerrar queda**: o vencedor fica, o perdedor vai para o fim da fila e entra o próximo time. Gols, assistências e defesas só podem ser registrados para os dois times em quadra.
* **Critério de empate,** escolhido ao tocar em **Iniciar Fut**: **saem os dois** (ambos vão para o fim da fila), **fica quem entrou depois** (permanece o time com menos tempo em quadra, sem somar vitória; se os dois entraram juntos, saem os dois) ou **disputa de pênaltis** (o mesário informa o vencedor, que soma a vitória da queda; os gols dos pênaltis não entram nas estatísticas).
* **Campeão do dia:** único time com mais quedas vencidas. Ele recebe a vitória na carta (XP e total de vitórias). Empate no topo não concede vitória a ninguém. Os jogos sem sofrer gol exigem ao menos uma queda encerrada e somam os gols sofridos também na queda em andamento. A queda em andamento no encerramento do Fut não conta como vitória.
* **Substituições e saída antecipada:** no menu de cada jogador, o mesário pode trocá-lo de time (por exemplo, para goleiro fixo) ou registrar a saída antecipada. Os números já registrados permanecem; quem saiu não recebe novos lances. Vitória e gols sofridos usam o time final do jogador.
* **Desfazer:** somente lances da queda em andamento; o fim de uma queda não pode ser desfeito.
* **Funcionamento sem conexão:** quedas, substituições e saídas entram no rascunho local e na fila de sincronização idempotente. O rodízio é reconstruído a partir dos lances, inclusive dos pendentes.
* **Temporadas e Hall da Fama:** em **Ranking e pódio do grupo**, proprietário e administradores podem **encerrar a temporada**. Os líderes (artilheiro, garçom, paredão por defesas e mais vitórias) vão para o **Hall da Fama**, imutável. O ranking passa a considerar somente as partidas encerradas desde o início da nova temporada. Cartas, XP e o histórico pessoal não são zerados. Há também a aba **Vitórias** no ranking.
* **Segurança:** as regras validam a configuração inicial do rodízio, cada transição de queda (vencedor, fila, contadores e base de lances), o placar da queda, o campeão no encerramento, as substituições vinculadas à operação e o XP com vitória e jogos sem sofrer gol do rodízio. As temporadas exigem responsável ativo, numeração sequencial, início igual ao fim da anterior (ou à criação do grupo) e destaques de integrantes ativos. Partidas de dois times e partidas antigas mantêm a regra anterior.
* **Compatibilidade:** APKs anteriores continuam iniciando partidas sem rodízio. Substituições também funcionam em partidas de dois times.

**Validação:** 104 testes Flutter (18 novos: domínio do rodízio, controlador offline, tela da súmula, ranking por temporada e Hall da Fama) e 66 testes de regras (7 novos em `tests/security/rotation.test.mjs`) passaram nos emuladores locais. Para caber no limite de 1.000 expressões por requisição das regras, a validação de formato da operação passou a ocorrer somente na atualização da partida, e as gravações vinculadas deixaram de repetir as verificações já feitas por ela.

**Conferência em tela (25/11/2026):** app normal com Firebase local isolado (`demo-whereisfut-rodizio`) e AVD API 30 exclusivo (540 × 960). Foram conferidos sorteio em 3 times com escolha do critério, gols e fim de queda (bloqueio de desfazer da queda anterior), queda empatada sem conexão com sincronização posterior, substituição, saída antecipada, texto ampliado 1.3 sem overflow, encerramento com campeão do dia e XP das cartas, aba de vitórias, encerramento da temporada, Hall da Fama (organizador e jogador) e critério de pênaltis. O logcat não registrou `RenderFlex`, `EXCEPTION` nem `FATAL`. As evidências usam o prefixo `rodizio-local-` em `.dart_tool/verification/`. Na web (fase 1), o roteiro base passou em 40 de 40 passos (`rodizio-web-local-b-`); a recarga sem conexão segue como falha esperada (etapa 6). Nessa execução, o script travou em vez de falhar porque as chamadas ao navegador não têm tempo-limite, e a conta temporária foi removida manualmente. Telas da súmula e da temporada não foram percorridas na web. O teste manual no iPhone não foi feito.

---

## 1. Gestão Financeira e Rateio da Quadra

Módulo voltado para eliminar planilhas manuais e cobranças informais no WhatsApp antes ou depois da partida.

### Regras de Negócio
* **Cálculo Dinâmico por Perfil:** O organizador informa o valor total da locação (ex: `R$ 180,00`) e define regras de isenção (ex: goleiros isentos, mensalistas com valor fixo e avulsos dividindo o restante).
* **Recálculo Automático:** Caso um jogador avulso entre da lista de espera ou desista antes do fechamento, o valor individual é recalculado automaticamente.
* **Status de Pagamento na Lista:** Exibição visual ao lado de cada jogador (`Pago`, `Pendente`, `Isento`).
* **Integração Pix Rápida:** Botão **"Copiar Chave Pix"** (cadastrada no grupo pelo administrador) e opção de compartilhar cobrança formatada no WhatsApp com a lista de pendentes.

### Estrutura de Dados (`matches/{matchId}/finance`)
```json
{
  "valorTotalQuadra": 180.00,
  "chavePix": "organizador@email.com",
  "isentarGoleiros": true,
  "valorPorAvulso": 15.00,
  "pagamentos": {
    "uid_1": "pago",
    "uid_2": "pendente",
    "uid_3": "isento"
  }
}
```

---

## 2. Regras de Rotação de Times ("Quem Ganha Fica")

Em peladas com 3 ou mais equipes (15 a 24 jogadores), o racha funciona em formato de mini-partidas (ex: 7 a 10 minutos ou 2 gols) com fila de espera de equipes.

### Regras de Negócio
**Implementado na etapa 5** em `jogo.rodizio` (quadra, fila, placar da queda, vitórias, jogos e gols sofridos por time). Detalhes em [súmula da partida](sumula_partida.md#rodízio-quem-ganha-fica).

* **Fila de Próximos (`teamQueue`):** Gerenciamento automático da ordem das equipes (`[Time A, Time B, Time C, Time D]`).
* **Critério de Vitória:** Ao encerrar o tempo de uma queda, o time vencedor permanece na quadra, o perdedor vai para o final da fila e o próximo time da fila assume a vaga.
* **Critério de Empate:** Configurável pelo administrador (`saem_ambos`, `fica_quem_estava_menos_tempo` ou `disputa_penaltis`).
* **Gestão de Substituições / Goleiro Fixo:** Permite mover um jogador de time ou registrar saída antecipada durante o evento sem perder os gols, assistências e defesas já contabilizados na súmula geral do dia.

---

## 3. Votação Pós-Jogo: Craque da Partida (MVP) e Reputação

Sistema social para engajar os jogadores após o apito final e alimentar diretamente os atributos das cartas estilo EA FC.

### 3.1. Votação de Craque da Partida (MVP)
* **Janela de Votação:** Abre automaticamente ao encerrar o racha e permanece ativa por **2 horas**.
* **Regra de Integridade:** Apenas jogadores confirmados que participaram da partida podem votar, sendo proibido votar em si mesmo (`voterUid != targetUid`).
* **Recompensa na Carta:** O jogador mais votado recebe o selo de MVP no histórico e um bônus de **`+2 DRI`** e **`+1 RIT`** na sua carta. Implementado na etapa 4 como XP (+2 XP DRI e +1 XP RIT); empatados no topo dividem o título.

### 3.2. Sistema Anti-Furo ("Cartão Amarelo")
* **Cancelamento Tardio:** Jogadores que cancelam presença com menos de 2 horas de antecedência ou faltam sem avisar podem ser marcados como *"Furo"* pelo administrador.
* **Penalidade:** Redução de **`-1 RIT`** (assiduidade) na carta e perda de prioridade na lista de presença da semana seguinte.

---

## 4. Onboarding e Convites via Código / Deep Link

Facilita a entrada de novos amigos no grupo sem atrito de cadastro ou busca manual.

* **Código de Convite Único:** Cada grupo possui um código curto alfanumérico (ex: `FUT-8492`) gerado na criação.
* **Deep Link (`go_router` + `share_plus`):** Compartilhamento de link direto (`https://rachaapp.page.link/convite?code=FUT-8492`) que abre o aplicativo diretamente na tela de entrada do grupo, solicitando apenas a posição preferida para gerar a carta inicial (Overall base 60).

---

## 5. Rankings, Hall da Fama e Temporadas

Camada de gamificação de longo prazo para manter a competitividade saudável do grupo.

* **Quadros de Liderança (Abas no Grupo):** implementados na etapa 2.
  * **Artilheiro:** Top 3 maiores marcadores de gols.
  * **Garçom:** Top 3 líderes em assistências.
  * **Paredão:** Top 3 goleiros com mais defesas e *clean sheets*.
  * **Maior Overall:** Pódio exibindo as 3 cartas de maior nível do grupo em destaque.
* **Fechamento de Temporada (Mensal / Semestral):** implementado na etapa 5. O administrador encerra a temporada quando quiser; os campeões ficam no **Hall da Fama** (`groups/{g}/seasons/{n}`) e o ranking recomeça a partir de `groups/{g}/seasonState/current`. Cartas e histórico pessoal são preservados.

---

## 6. Resiliência Offline durante a Partida — Cobertura de Testes

Quadras cobertas e ginásios frequentemente possuem sinal instável de internet móvel. A súmula já possui rascunho local privado e sincronização idempotente. Este módulo não integra mais o backlog de implementação; as verificações abaixo devem permanecer nas suítes de regressão.

* **Persistência e recuperação:** registrar gol, assistência e defesa sem conexão; reabrir a súmula e recuperar lances e cronômetro do rascunho local.
* **Sincronização segura:** reconectar e sincronizar os lances uma única vez, preservando anulações e evitando contagem duplicada de desempenho ou evolução.
* **Isolamento:** impedir reaproveitamento de rascunhos entre contas, projetos ou partidas.
* **Encerramento:** exigir conexão e sincronização dos lances antes de finalizar; testar retomada após interrupções.

Cobertura existente: `test/features/live_match_store_test.dart`, `test/features/live_match_controller_test.dart` e `integration_test/live_match_test.dart`.

---

## 7. Backlog de Implementação na Ordem de Execução

| Ordem | Módulo | Entrega / Critério de conclusão |
| :--- | :--- | :--- |
| **1** | Painel de estatísticas e histórico | Implementado, validado e publicado (APK 0.1.2+3): totais pessoais, histórico paginado, autorização e testes. |
| **2** | Ranking por grupo e gestão de integrantes | Implementado e validado: quadros Top 3 por grupo, pódio de cartas, gestão de papéis/remoção nas Security Rules preservando o proprietário e limpeza de fila (APK 0.1.3+4). |
| **3** | Convites por código (rateio adiado) | Implementado, validado e publicado (APK 0.1.6+7): código do grupo e convite individual no formato `FUT-XXXX-XXXX`, sem validade, substituíveis e revogáveis, com preenchimento automático. Rateio, Pix e links clicáveis ficam para depois. |
| **4** | Votação de craque (MVP) | Implementado, validado e publicado (APK e site 0.1.9+10): janela de 2 horas, participantes elegíveis, voto único e secreto sem voto próprio, empate dividido e bônus de +2 XP DRI e +1 XP RIT aplicado uma única vez, com selo no histórico. |
| **5** | Rodízio e temporadas | Implementado, validado e publicado (APK e site 0.1.9+10): fila "quem ganha fica", critérios de empate, campeão do dia, substituições e saída antecipada, fechamento de temporada e Hall da Fama. O XP por queda vencida entrou na 0.2.0+11. |

**Offline:** fora deste backlog; manter os cenários da seção 6 na cobertura de testes ao evoluir os módulos.

As seções de regras de negócio descrevem a visão de produto. Nas etapas futuras, compatibilizar as propostas com o esquema Spark e a segurança já existentes: convites atuais usam token aleatório de uso único com validade de 24 horas, e a evolução das cartas é validada por recibos. O exemplo de deep link deve ser substituído por um domínio e uma estratégia de links suportados pelo aplicativo antes da etapa 3.

---

## 8. Melhorias de 29/11/2026

Em 29/11/2026, o usuário escolheu quatro melhorias de uma lista de ideias e, no mesmo dia, pediu mais conquistas, a carta atual na retrospectiva e a foto de perfil nos times. Cada parte está em uma branch própria e entra na próxima integração, conforme a regra de uma versão por integração. Só as fotos no grupo mudam `firestore.rules` e `firestore.indexes.json`; as regras precisam ser publicadas em `where-is-fut` na integração, antes do APK e do site.

| Melhoria | Branch | O que entrega |
| :--- | :--- | :--- |
| Sorteio que separa as panelinhas | `feat/sorteio-panelinhas` | Opção **Separar panelinhas**, ligada por padrão, na tela de times. O sorteio lê os times das últimas 5 partidas encerradas e evita repetir as mesmas duplas, aceitando até 1 ponto de força total por jogador de cada time. Sem histórico, o resultado é idêntico ao sorteio anterior. |
| Lista e times no WhatsApp | `feat/compartilhar-lista` (sobre a anterior) | **Compartilhar lista** na presença: lista numerada com vagas livres, goleiros e espera. **Compartilhar times** depois do sorteio: times na ordem da tela, com o goleiro marcado e a média de força. Cada botão permite enviar a outro app ou copiar o texto. |
| Conquistas | `feat/conquistas` | **Ranking → Conquistas**: 14 conquistas calculadas no aparelho a partir das súmulas encerradas de todas as temporadas, medidas numa partida (faz tudo, hat-trick, poker, garçom, muralha, paredão, rei da quadra), no total do grupo (primeiro gol, primeira vitória, goleador, veterano) ou em sequência (5 e 10 jogos seguidos, embalado). Mostra primeiro as desbloqueadas, o progresso das que faltam e quem da turma já conseguiu cada uma. |
| Retrospectiva da temporada | `feat/retrospectiva-temporada` (sobre a anterior) | **Ranking → Retrospectiva** (temporada atual) e **Hall da Fama → Minha retrospectiva** (encerradas). Páginas no estilo stories com partidas, vitórias, gols, títulos de craque, dupla, melhor partida, evolução da carta, carta atual com foto e conquistas, e uma arte de 1080 × 1920 para compartilhar (ou baixar, no navegador). |
| Foto de perfil nos times | `feat/fotos-no-grupo` (sobre `feat/compartilhar-lista`) | A foto aparece na bolinha de cada jogador nos times, com a força num selo. A foto passa a ser vista pelos integrantes ativos do grupo, por decisão do usuário: uma cópia por grupo em `groups/{g}/fotos/{uid}`, atualizada ao abrir o grupo e apagada ao sair ou excluir a conta. Política de privacidade na versão de 29/11/2026. Desenho e cotas em [arquitetura de segurança](arquitetura_de_seguranca.md#fotos-e-cartas-no-spark). |

Na integração, traga primeiro `feat/sorteio-panelinhas` e `feat/conquistas`; depois `feat/compartilhar-lista`, `feat/retrospectiva-temporada` e, por último, `feat/fotos-no-grupo`.

## 9. Ideias para próximas versões

Ideias levantadas em 29/11/2026 que ainda não foram escolhidas. O rateio com Pix (seção 1) e o anti-furo (seção 3.2) continuam no plano de produto. Itens marcados com **(rápida)** cabem em poucas horas.

### Na quadra
* **Placar em modo telão (rápida):** tela cheia na horizontal, com números grandes e cronômetro, para deixar o celular apoiado e todo mundo ver.
* **Apito no fim da queda (rápida):** vibração e som quando o tempo ou o limite de gols da queda acaba.
* **Escolha por capitães:** os capitães escolhem jogadores alternadamente ao vivo, como alternativa ao sorteio.
* **Gol contra e cartões na súmula:** os cartões alimentam um ranking de fair play.
* **Cor do colete de cada time** no sorteio e no placar.
* **Tarefas da semana:** quem leva a bola e quem lava os coletes, em rodízio.

### Organização da pelada
* **Adicionar à agenda (rápida):** gerar um arquivo `.ics` ou um link para o Google Agenda.
* **Previsão do tempo do dia do jogo:** a Open-Meteo é gratuita e não pede chave. Dá para avisar quando houver chuva.
* **Vaga da espera com prazo:** quando abre uma vaga, o próximo da fila tem algumas horas para confirmar ou perde a vez.
* **Convidado sem conta ("+1"):** o organizador adiciona um amigo avulso só pelo nome.
* **Mensalistas com prioridade** na lista, o que se liga ao rateio.
* **Check-in na quadra por QR Code:** o organizador mostra o código e quem lê confirma que veio. Serve de base para o anti-furo.
* **Enquete de dia e horário** para grupos novos.
* **Caixa do grupo:** saldo, despesas como bola, colete e água, e quem pagou, junto com o rateio.

### Social e gamificação
* **Mais conquistas** sobre a base da seção 8, como 50 partidas, craque da partida (usa as apurações) e virada.
* **Conquistas de todos os grupos em Minha carta**, somando os grupos da pessoa.
* **Sequência de presença por semanas:** contador de semanas seguidas jogando.
* **Confronto direto:** retrospecto quando dois jogadores estão em times opostos.
* **Seleção da rodada:** os melhores do dia numa formação, com arte para compartilhar.
* **Comparar duas cartas** lado a lado.
* **Apelido e número da camisa** na carta.

### Segurança e privacidade
* **Registro de auditoria:** quem removeu alguém, anulou um gol ou mudou um papel, gravado de forma imutável e garantido pelas regras.
* **Confirmar a senha de novo** antes de excluir a conta, excluir o grupo ou transferir a propriedade.
* **Denunciar ou bloquear um integrante** dentro do grupo.
* **Limites de criação nas regras:** contadores por usuário e por dia, por exemplo para convites e partidas. Substituem o rate limiting que o Spark não tem.
* **Comparação automática das regras no CI:** confere se o ruleset publicado em `where-is-fut` é igual ao do repositório.
* **Varredura de segredos e dependências no CI:** gitleaks para segredos e `osv-scanner` para `pubspec.lock` e `package-lock.json`.
* **Testes de regras com dados aleatórios:** gerar muitos documentos malformados para procurar brechas.
* **Login com Google:** reduz senhas fracas, e o e-mail já vem confirmado.
* Pendências já registradas em [arquitetura de segurança](arquitetura_de_seguranca.md#verificações-e-pendências): App Check com enforcement, exportação de dados, CSP completa, Workload Identity, restrição das chaves de API, bloqueio de conta e limpeza das subcoleções órfãs após excluir um grupo.

### Técnico e qualidade
* **Aviso de nova versão no app (rápida):** como o APK é instalado fora da loja, o app consulta a última Release do GitHub e oferece a atualização.
* **Crashlytics:** gratuito no Spark. Mostra erros reais nos celulares dos jogadores.
* **Widget Android na tela inicial** com a próxima partida e quantas vagas restam.
* **Site instalável no iPhone (PWA):** ícone, tela cheia e a barra no tom do app.
* **Acessibilidade com TalkBack:** rótulos na carta, no placar e na súmula.
* **Testes de imagem (golden) das cartas** em cada raridade, para pegar regressões visuais.
* **Notificações enviadas pelo GitHub Actions**, por exemplo "a lista abriu", com a conta de serviço já usada no backup. É um contorno da falta de servidor e exige cuidado com a cota e com a chave.

### Apresentação acadêmica
* **Modo demonstração:** um grupo de exemplo carregado com um toque, para apresentar sem depender de dados reais.
* **Página do projeto no site:** prints, link do APK, arquitetura de segurança e testes.
