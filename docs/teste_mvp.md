# Teste da votação de craque (MVP)

Validação da etapa 4 em 25/11/2026, na branch `feat/etapa4-mvp` (worktree isolado). Ambiente **somente local**: as regras não foram publicadas em `where-is-fut`.

## Ambiente

- Emuladores Firebase isolados no projeto fictício `demo-whereisfut-mvp`: Authentication em `127.0.0.1:9299` e Firestore em `127.0.0.1:8280`. A suíte local padrão (`8080`/`9099`), usada por outro trabalho, não foi alterada.
- AVD próprio `WhereIsFut_MVP_API_30`, criado com a configuração do `WhereIsFut_Leve_API_30` (API 30, 540 × 960), para preservar a instalação de desenvolvimento.
- App normal (`lib/main.dart`, sem doubles), APK debug com `--dart-define=FIREBASE_EMULATOR_PROJECT_ID=demo-whereisfut-mvp`, `FIREBASE_AUTH_EMULATOR_PORT=9299` e `FIREBASE_FIRESTORE_EMULATOR_PORT=8280`.
- Dados fictícios: cinco contas `*.mvp@demo.test`, o grupo **Pelada do Craque** e três súmulas encerradas, uma com votação aberta, uma encerrada com empate e uma encerrada sem votos. As súmulas foram criadas por seed local, sem lances, por isso o placar aparece 0 × 0. Votos, apuração, bônus e histórico passaram pelas regras reais.

## Resultados automatizados

| Verificação | Resultado |
| --- | --- |
| `flutter analyze` | Sem problemas |
| `flutter test --concurrency=1` | 97 testes aprovados, incluindo 9 novos da votação e 1 do selo no histórico |
| Regras: `spark`, `live`, `statistics` e `mvp` | 62 testes aprovados, 7 deles novos de votação e bônus |

Os testes de regras cobrem: voto único e imutável; voto próprio, de não participante, de integrante inativo, de conta sem e-mail confirmado e em nome de outro; prazo antes do encerramento e após 2 horas; contagem, total e líderes adulterados; voto sem apuração; votos simultâneos; empate; bônus antes do prazo, para não líder, repetido, adulterado e por quem não integra o grupo; partida curta somente com selo; leitura secreta do voto; listagem limitada dos recibos de prêmio.

`tests/maintenance/cleanup.test.mjs` não foi executado no emulador isolado, porque depende das portas padrão; a alteração não toca a limpeza de contas.

## Conferência em tela (Android)

| Cenário | Resultado |
| --- | --- |
| Votação aberta: prazo, contagem e candidatos sem a própria conta | Aprovado |
| Seleção, confirmação e voto registrado | Aprovado: "Seu voto: Caio Pivô" |
| Texto ampliado 1.3 | Aprovado, sem cortes; escala restaurada para 1.0 |
| Sem conexão: voto recusado com aviso e escolha preservada | Aprovado |
| Recuperação: novo voto após religar a rede | Aprovado: 2 votos, voto do outro eleitor mantido secreto |
| Integrante que não jogou | Aprovado: "Somente quem jogou esta partida pode votar." |
| Encerrada com empate: selo e bônus registrados automaticamente para os dois | Aprovado, concedidos por integrante ativo (Eva) |
| Encerrada sem votos | Aprovado: "Esta partida ficou sem craque." |
| Histórico com selo "Craque da partida", também com texto 1.3 | Aprovado |
| Troca de conta entre organizadora, jogador e integrante fora da partida | Aprovado |
| `adb logcat` do processo do app | Nenhum `Unhandled Exception`, `RenderFlex`, `EXCEPTION CAUGHT` ou `FATAL EXCEPTION` |

Estado conferido no servidor após a tela: a carta da Olívia passou de DRI 41 para 43 e de RIT 41 para 42, sem somar partida (versão 1 → 2); a do Caio recebeu +2 XP DRI e +1 XP RIT; os dois recibos de prêmio registram 1 voto.

Evidências locais em `.dart_tool/verification/` com o prefixo `mvp-local-`.

## Limitações

- As integrações `integration_test/firebase_emulators_test.dart` e `live_match_test.dart` não foram reexecutadas: a máquina estava com pouca memória livre e a suíte padrão estava em uso por outro trabalho. A votação não altera o encerramento nem a evolução da súmula, cobertos por testes de widget e de regras.
- Verificação web (fase 1, roteiro base): o build web release compilou, mas o roteiro foi interrompido sem nenhuma captura. A máquina chegou a 15 MB de RAM livre enquanto outro trabalho também rodava testes no navegador. A seção não usa recursos próprios da web; repetir `web-screen` antes da publicação.
- A passagem do prazo foi simulada pelo horário de encerramento no seed e nos testes de regras, sem esperar 2 horas reais.
- Validação online, APK release e publicação web ficam para a entrega da versão.
