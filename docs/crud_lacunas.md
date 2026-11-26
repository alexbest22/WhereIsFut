# Lacunas de CRUD: edição, cancelamento, transferência, volta ao grupo e exclusão de conta

Branch: `feat/crud-lacunas`, criada a partir da `origin/main` em `da588d1` (versão 0.2.1+12). Sair do grupo e excluir grupo ficaram com a branch `feat/grupos-sair-excluir`, de outro chat.

## O que foi adicionado

| Operação | Quem pode | Onde fica |
|---|---|---|
| Editar nome, local, dia e horário do grupo | Proprietário e administradores ativos | Lápis na barra de "Meu grupo" |
| Transferir a propriedade do grupo | Proprietário, para integrante ativo | Menu do integrante → "Transferir o grupo" |
| Voltar ao grupo depois de sair ou ser removido | Quem tem vínculo inativo, com **convite individual** | "Entrar por convite" |
| Editar data e vagas da partida aberta | Proprietário e administradores ativos | Menu ⋮ da partida → "Editar data e vagas" |
| Cancelar a partida antes do início | Proprietário e administradores ativos | Menu ⋮ da partida → "Cancelar partida" |
| Excluir a própria conta confirmada | Titular, com a senha atual | Fim da tela "Meu perfil" |

## Decisões

* **Edição do grupo preserva o fuso.** O formulário não mostra o fuso e reenvia o fuso atual. As regras aceitam somente nome, local, dia, horário, fuso e `atualizadoEm`.
* **Transferência em um único lote.** Mudam juntos o `ownerUid` do grupo, o papel do destino (`proprietario`) e o papel do antigo dono (`administrador`). As regras negam qualquer escrita parcial.
* **Volta somente com convite individual.** O código do grupo é divulgado à turma e desfaria a remoção feita por um responsável. A volta reativa o vínculo existente, com papel `jogador`, nome e posição do perfil atual. Recoloca o grupo em `groupIds` se ele não estiver lá.
* **Cancelar apaga o documento da partida aberta.** As versões anteriores do aplicativo rejeitam estados desconhecidos (`_match` lança `FormatException`). Um status `cancelada` quebraria a lista de partidas nos APKs antigos; o documento apagado simplesmente some. Subcoleções (recibos de presença e sorteio, se houver) ficam órfãs, sem leitura possível por listagem.
* **Editar a partida não mexe na lista.** As vagas não podem ficar abaixo dos confirmados (a transação recusa com mensagem; as regras repetem via `shape`). Vagas novas são preenchidas pela fila com `avancarFila`, na ordem de chegada. Se esse preenchimento falhar, a próxima confirmação ou cancelamento de qualquer integrante completa.
* **Exclusão de conta no cliente (plano Spark, sem Functions).**
  * A ordem é: senha, bloqueio de quem é proprietário, cancelamento da presença nas listas abertas (a fila é promovida), vínculos desativados e anonimizados como "Conta excluída" em lotes de 10, perfil e foto apagados, identidade apagada.
  * Os vínculos vão em lotes porque cada um faz as regras lerem o grupo, e o Firestore aceita até 20 leituras por lote.
  * O perfil é apagado por último: se algo falhar no meio, uma nova tentativa retoma pelos `groupIds`. O botão também aparece no perfil obrigatório, para concluir uma exclusão interrompida depois de apagar o perfil.
* **Limite de 1000 expressões nas regras.** A cláusula de edição da partida começa pelas condições baratas (`status` e campos alterados) porque as regras da súmula ao vivo dividem o mesmo limite por requisição. Na primeira versão, com `admin(g)` à frente, o teste "negar placar de queda adulterado" de `rotation.test.mjs` estourava o limite. As regras ao vivo já operam perto dele.

## Limitações conhecidas

* Súmulas, sorteios (`lineups/*/players.nome`) e o Hall da Fama (`seasons.destaques.nome`) guardam o nome usado na época e são imutáveis. A exclusão da conta não os altera, e o diálogo avisa.
* `playerStats/{uid}` (resultados e prêmios) e os recibos em `users/{uid}/operations` continuam no banco, sem nome, ligados apenas ao UID. Uma limpeza completa exigiria rotina administrativa.
* Quem é proprietário só exclui a conta depois de transferir o grupo. Até a integração da branch `feat/grupos-sair-excluir`, o proprietário de um grupo sem outros integrantes não tem como sair dessa situação.
* A posição oficial no grupo (`posicaoNoGrupo`) continua sem edição, como já previa o teste "atualizar nome nos próprios vínculos sem alterar nota ou posição oficial".

## Validação (26/11/2026, checkout `WhereIsFut-crud`)

* `flutter analyze`: sem problemas.
* `flutter test --concurrency=1`: 171 testes aprovados, incluindo `test/features/crud_flow_test.dart` (5 fluxos com doubles).
* Regras (emuladores locais, `demo-whereisfut`): 82 testes aprovados nas suítes `spark`, `live`, `statistics`, `rotation`, `mvp`, `crud` e `cleanup`.
  * `tests/security/crud.test.mjs` tem 7 cenários de ataque: papéis, campos protegidos, transferência parcial ou forjada, código do grupo na volta, convite reutilizado, anonimização de terceiros, conta não confirmada e partida em andamento ou finalizada.
  * O cenário de `spark.test.mjs` sobre integrante inativo passou a cobrir só o código do grupo: o convite individual agora é o caminho válido de volta.
* Android (AVD `WhereIsFut_Leve_API_30`, app normal em debug, Firebase local com seed). Evidências com prefixo `crud-local-` em `.dart_tool/verification/`. Fluxos conferidos:
  * edição do grupo e validação;
  * códigos do grupo e individual;
  * transferência e devolução da propriedade;
  * edição da partida: data passada recusada, vagas abaixo dos confirmados recusadas, edição válida;
  * cancelamento da partida com presença;
  * volta com código do grupo (recusada) e com convite individual (aceita);
  * jogador sem gestão da partida;
  * exclusão de conta: senha errada, sucesso e bloqueio do proprietário;
  * edição sem conexão e recuperação;
  * fonte 1,3 no perfil, no diálogo de exclusão, na edição do grupo e na transferência.

  O estado final no Firestore e no Authentication foi conferido pelo Admin SDK no emulador. O logcat não registrou `Unhandled Exception`, `RenderFlex`, `EXCEPTION CAUGHT` nem `FATAL EXCEPTION`.
* Web (fase 1): roteiro base 45/45 e roteiro de grupos completo, sobre `flutter build web --release` (prefixos `crud-web-local` e `crud-web-grupos`). O roteiro de grupos foi repetido em modo debug (`crud-web-debug`), sem `RenderFlex` nem exceções. Os erros de console vêm dos passos sem conexão e do 400 ao recarregar, já presente em execuções anteriores.
* Não feito: publicação das regras em `where-is-fut`, APK release, teste online e iPhone. Tudo isso fica para a integração com a `main`. As regras novas valem online só depois de `npm run firebase:deploy:rules`.
