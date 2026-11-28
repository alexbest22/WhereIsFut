# Partida semanal

O grupo já guarda o dia e o horário semanal. Com a partida semanal ligada, a próxima partida nasce sozinha a partir desse horário, e **Criar partida** já vem preenchida com a próxima data.

## Como funciona

* **Onde ligar:** em **Criar grupo** ou **Editar grupo**, chave **Criar a partida toda semana**, com o total de vagas (inclui goleiros) e as vagas reservadas para goleiros. Padrão: 14 e 2.
* **Quando nasce:** a partir de **3 dias antes** do horário, quando um **proprietário ou administrador** abre o grupo. Sem Cloud Functions (plano Spark), nada roda sozinho no servidor; se nenhum responsável abrir o grupo, a partida não é criada.
* **Aviso:** "Partida de dd/mm/aaaa às hh:mm criada. A lista de presença já está aberta." Integrantes veem nos detalhes do grupo "Partida toda semana, com a lista aberta 3 dias antes."
* **Semana cancelada não volta:** cancelar a partida semanal não faz o app criá-la de novo naquela semana.
* **Partida feita à mão no mesmo dia:** o app só marca a semana, sem criar outra.
* **Criar partida:** sugere a próxima ocorrência do horário semanal (no fuso do grupo) e as vagas da partida semanal, ou 14 e 2.
* **Desligar:** as vagas ficam guardadas para quando a partida semanal voltar.

## Dados e regras

Campo opcional `recorrencia` no documento do grupo:

```json
{"ativa": true, "limiteJogadores": 14, "limiteGoleiros": 2, "ultimaCriada": "20261205"}
```

* `ultimaCriada` é a última semana tratada (`AAAAMMDD`, dia da ocorrência no fuso do grupo).
* A partida tem ID `semanal_AAAAMMDD` e segue a regra comum de criação (responsável ativo, recibo `criarPartida_*`).
* A criação acontece numa transação que lê o grupo e a partida, cria a partida e grava `ultimaCriada`. Se dois responsáveis abrirem o grupo ao mesmo tempo, a segunda transação repete a leitura e encontra a semana marcada; o mesmo ID também não pode ser criado duas vezes.
* As regras (`weekly()` em `firestore.rules`) aceitam `recorrencia` na criação (sem semana marcada) e na edição do grupo, só por responsáveis com e-mail confirmado, com o formato e os limites acima.
* APKs anteriores ignoram o campo e continuam editando o grupo sem apagá-lo.
* Cota do Spark: uma consulta de até 1 documento e uma transação de 2 leituras por semana e grupo, só quando a partida está para nascer.

## Validação (28/11/2026)

* `flutter analyze` sem problemas; `flutter test --concurrency=1` com 206 testes, incluindo 5 de cálculo da próxima ocorrência (fuso, virada de dia, mês e ano) e 8 da partida semanal (domínio, criação ao abrir o grupo, jogador, fora do prazo, sem conexão, formulário e sugestão).
* `npm run test:backend`: 96 testes, incluindo 3 novos em `tests/security/crud.test.mjs` (configuração por responsável, jogador, inativo, e-mail não confirmado, formatos inválidos, criação do grupo com a partida semanal e criação da partida com a semana marcada na mesma escrita).
* Android (app normal em debug, Firebase local, AVD `WhereIsFut_Leve_API_30`): ligar no grupo e criação ao salvar, com o aviso; lista com a partida de 16 vagas; cancelamento sem recriação ao reabrir; reabertura sem duplicar; sugestão em **Criar partida**; jogador com a informação e confirmação de presença na partida semanal; formulário com fonte 1,3. Logcat sem exceções nem `RenderFlex`. Evidências com prefixo `semanal-local-`.
* Web: roteiro base 45/45 e roteiro de grupos 64/64 (release) e [roteiro da partida semanal](../tests/web/roteiro-partida-semanal.json) 33/33 (debug), sem alertas no console.
* Integração Android (mesmo AVD, Firebase local com as regras novas e o seed):
  * `integration_test/firebase_emulators_test.dart` (contas, perfil, carta, grupo, convite, presença e promoção): **passou** na branch. Antes, falhou duas vezes na branch e uma na `main`, em pontos diferentes do cadastro pela interface (botão "Criar conta" ainda ausente após sair; envio do cadastro sem avançar). As falhas não se repetiram nas duas execuções seguintes da branch e não envolvem o código alterado: é instabilidade de tempo da automação nesta máquina.
  * `integration_test/live_match_test.dart` (sorteio, súmula, offline, sincronização e encerramento): **falha igual na `main` e na branch**, na linha 330, que espera 1 assistência do organizador depois da recuperação offline e recebe 0. A falha já existia antes da partida semanal e fica registrada para investigação própria. Numa das execuções da branch, a falha anterior foi a rolagem até o botão de gol, também instabilidade da automação.
  * O aplicativo normal foi reinstalado no AVD ao final.

**Não validado:** dois responsáveis abrindo o grupo ao mesmo tempo em aparelhos reais (coberto pela transação e pelos testes de regras), aparelho físico, iPhone e ambiente online. As regras precisam ser publicadas em `where-is-fut` na integração com a `main`; antes disso, o app novo no ambiente online recebe recusa ao ligar a partida semanal.
