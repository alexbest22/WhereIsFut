# Validação em tela do painel de estatísticas e histórico

Conferência realizada em **17/11/2026**, seguindo o processo de [AGENTS.md](../AGENTS.md), no aplicativo Flutter normal com os SDKs reais de Authentication e Firestore conectados aos emuladores locais.

## Ambiente e escopo

* Checkout de estatísticas em `WhereIsFut`, separado do trabalho de confirmação de e-mail.
* Firebase fictício `demo-whereisfut`: Authentication `9099` e Firestore `8080`. Sem acesso ao Firebase online ou publicação de regras.
* AVD exclusivo `WhereIsFut_Painel_API_30`, Android 11/API 30, resolução 540 × 960, densidade 240 e 1536 MB de RAM. Nesta execução, dispositivo `emulator-5560`.
* APK debug x86_64 gerado a partir de `lib/main.dart`, sem substituição dos repositórios por doubles. Após o ajuste de pluralização, o código Dart atualizado foi conferido com hot restart no mesmo aplicativo.
* Fixtures exclusivas: uma conta sem partidas, um organizador e um goleiro com 23 resultados cada, além dos integrantes necessários para as súmulas. Dados preparados apenas para validar leitura e apresentação; esta conferência não simula a criação e finalização das 23 partidas pela interface.

## Resultados observados

| Cenário | Resultado |
| --- | --- |
| Acesso por Meus grupos | Abriu o painel do titular autenticado. |
| Conta sem partidas | Cinco totais zerados, orientação para a primeira partida e estado vazio legíveis após rolar a tela. |
| Organizador | 23 partidas, 12 vitórias, 23 gols, 23 assistências, 0 defesas e 52% de vitórias, conforme os dados preparados. |
| Histórico | Registros do mais recente para o mais antigo, com desempenho da partida, vitória/participação e XP por atributo. |
| Paginação | A primeira página terminou em 29/10; após carregar mais, apareceram os três registros restantes, até 26/10, e o botão de carregar mais deixou de aparecer. O conjunto preparado vai de 26/10 a 17/11. |
| Falha de conexão | Com Wi-Fi e dados desativados somente no AVD exclusivo, carregar a próxima página mostrou erro e opção de nova tentativa, preservando os registros já exibidos. |
| Reconexão | Após restaurar a rede, a nova tentativa carregou os registros restantes. |
| Atualização manual | A atualização voltou à primeira página e apresentou novamente a opção de carregar mais. |
| Ver súmula | Abriu a partida correspondente: placar 2 × 2, 12 minutos, partida encerrada e quatro cartas atualizadas. |
| Acesso por Minha carta | O botão abriu o mesmo painel pessoal. |
| Texto ampliado | Totais, desempenho, XP e botões permaneceram legíveis e acessíveis com escala de fonte 1,3. A configuração original foi restaurada. |
| Troca de conta | Após sair do organizador, o goleiro exibiu 23 partidas, 5 vitórias, 0 gols, 0 assistências, 46 defesas e 22% de vitórias; o histórico exibiu o desempenho próprio. |
| Consulta sem mutação | A conferência posterior confirmou as carreiras inalteradas e 23 recibos para organizador/goleiro, sem resultados para a conta vazia. |

Foram examinadas as capturas PNG e as hierarquias das telas. O título longo da barra superior usa reticências na largura testada; não houve sobreposição de controles ou overflow no conteúdo conferido. Os logs do processo do aplicativo não registraram `Unhandled Exception`, `RenderFlex`, `EXCEPTION CAUGHT` ou `FATAL EXCEPTION` durante a conferência.

## Ajuste encontrado e verificação adicional

O histórico apresentava “1 gols” e “1 assistências”. A pluralização foi corrigida para “1 gol”, “1 assistência” e “1 defesa”, preservando os plurais nos demais valores. A correção de gol e assistência foi confirmada visualmente no organizador após hot restart.

Depois do ajuste:

```powershell
flutter analyze
flutter test --concurrency=1 test/features/match_history_test.dart test/features/statistics_flow_test.dart
```

A análise estática ficou limpa e os **12 testes do módulo passaram**. Uma consulta adicional com o SDK cliente real confirmou autorização, totais e páginas de 20 + 3 registros nos emuladores.

## Evidências locais

Arquivos em `.dart_tool/verification/`, ignorados pelo Git:

* `panel-local-empty-panel.png` e `panel-local-empty-history.png` — totais zerados e ausência de partidas.
* `panel-local-owner-totals.png` — totais do organizador.
* `panel-local-corrected-history.png` — histórico com a pluralização corrigida.
* `panel-local-first-page-end.png` e `panel-local-second-page-end.png` — paginação.
* `panel-local-offline-page.png` e `panel-local-recovered-page.png` — falha de conexão e recuperação.
* `panel-local-owner-match.png` — acesso à súmula finalizada.
* `panel-local-card-entry.png` — entrada a partir da carta.
* `panel-local-large-text-totals.png` e `panel-local-large-text-history.png` — texto ampliado.
* `panel-local-player-totals.png` e `panel-local-player-history.png` — dados próprios após trocar a conta.
* `panel-local-build.log`, `panel-local-apk-hash.json`, `panel-local-final-analyze.log`, `panel-local-regression-tests.log`, `panel-local-data-check.json` e `panel-local-final-app.log` — build, identificação do APK, verificações e logs.
* `panel-local-cleanup-retry.log` e `panel-local-cleanup-check.json` — remoção e confirmação da ausência dos registros temporários.

Algumas capturas anteriores ao ajuste textual conservam os plurais antigos. `panel-local-corrected-history.png` documenta o texto final conferido.

## Limites desta validação

Esta execução valida o aplicativo normal em um Android emulado, com backend local e dados fictícios. Não representa teste em aparelho físico, Firebase online, APK release ou nova execução integral dos arquivos existentes de `integration_test`. Esses resultados devem ser comunicados separadamente.

A sessão foi encerrada e somente os dados exclusivos desta validação foram removidos. A primeira limpeza retornou cancelamento de quatro exclusões no emulador; a repetição concluiu a operação. A verificação posterior confirmou cinco contas removidas, ausência dos perfis/estatísticas e ausência do grupo e de suas subcoleções. O AVD exclusivo foi encerrado, com as configurações de rede e fonte restauradas. As instalações anteriores, os dados de demonstração e os serviços usados pela conversa paralela foram preservados.
