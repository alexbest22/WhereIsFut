# Sair do grupo e excluir o grupo

Branch: `feat/sair-excluir-grupo`, criada a partir da `origin/main` em `3663398` (versão 0.2.2+13). Substitui a `feat/grupos-sair-excluir`, que ficou sem commits.

## O que foi adicionado

| Operação | Quem pode | Onde fica |
|---|---|---|
| Sair do grupo | Jogador e administrador ativos | Fim da tela "Meu grupo" → "Sair do grupo" |
| Excluir o grupo, desvinculando todos | Proprietário | Fim da tela "Meu grupo" → "Excluir grupo" → tela de confirmação |

O proprietário não sai do grupo. Com outros integrantes, ele transfere o grupo pelo menu de um deles e então sai como administrador, ou exclui o grupo. Sozinho, sair é excluir: a tela diz isso e oferece só a exclusão.

## Decisões

* **Sair cancela a presença antes de desativar o vínculo.** Igual à exclusão de conta: com o vínculo ainda ativo, a pessoa cancela a presença em cada lista aberta em que está, e a fila de espera é promovida como num cancelamento comum. Depois disso, o vínculo fica com `ativo: false`.
* **Quem saiu volta só com convite individual**, como quem foi removido (`rejoinCode`). O código do grupo não traz ninguém de volta.
* **`groupIds` não muda ao sair ou ao ter o grupo excluído.** É o mesmo comportamento da remoção. A lista de grupos ignora vínculos inativos, e a volta ao grupo exige o ID em `groupIds`.
* **Exclusão em três passos no cliente (plano Spark, sem Functions):**
  1. revoga os códigos do grupo, o individual e o convite antigo de 24 h, para ninguém entrar durante a exclusão;
  2. desativa os demais vínculos em lotes de 10, pela regra de remoção que o proprietário já tinha;
  3. apaga o documento do grupo no mesmo lote em que desativa o próprio vínculo.

  Se algo falhar antes do passo 3, o proprietário continua ativo e uma nova tentativa retoma do início.
* **As regras não conferem se todos foram desvinculados.** Elas não listam integrantes. Por isso a lista de grupos ignora um grupo apagado cujo vínculo ainda esteja ativo, em vez de falhar a lista inteira.
* **Confirmação numa tela própria, digitando o nome do grupo.** Num diálogo, com o teclado aberto e texto em 1,3 no AVD de 540 × 960, o campo do nome ficava fora da vista. A tela "Excluir grupo" mostra o aviso, quantas outras pessoas serão desvinculadas e o campo. "Excluir definitivamente" só libera com o nome igual, sem diferenciar maiúsculas, acentos e espaços repetidos.
* **Exclusão de conta:** o aviso ao proprietário passa a oferecer "transfira a propriedade ou exclua o grupo". Antes, o dono de um grupo sem outros integrantes não tinha como excluir a conta.

## Regras (`firestore.rules`)

* `groups/{g}` `delete`: `owner(g)`, com o próprio vínculo `ativo == false` depois do lote.
* `members/{uid}` `update`, duas cláusulas novas:
  * **saída**: o próprio vínculo, ativo, de quem não é proprietário; altera somente `ativo` para `false`;
  * **proprietário na exclusão**: altera somente `ativo` para `false`, e apenas quando o grupo deixa de existir no mesmo lote (`!existsAfter`).

Leituras nas regras: a exclusão usa `owner(g)` (grupo e vínculo de quem age) e o vínculo depois do lote. Os lotes de desvinculação reaproveitam a regra de remoção, com o mesmo custo por vínculo. Não há consulta nem índice novo.

## Limitações conhecidas

* Partidas, súmulas, sorteios, temporadas, recibos e documentos privados do grupo continuam no banco depois da exclusão, sem acesso por ninguém, porque no plano Spark não há como apagar subcoleções pelo servidor. Uma limpeza completa exigiria rotina administrativa.
* `playerStats/{uid}` (XP e resultados de cada jogador) não muda: a carreira continua contando as partidas do grupo excluído.
* O ID do grupo continua em `groupIds` de quem foi desvinculado e conta no limite de 50 grupos, como já acontecia com quem saía por remoção.
* Quem está com a tela do grupo aberta durante a exclusão vê o erro de acesso na próxima leitura.

## Validação (26/11/2026, checkout `WhereIsFut-sair-excluir`)

* `flutter analyze`: sem problemas.
* `test/features/group_leave_delete_test.dart`: 5 fluxos com doubles. Cobrem o jogador saindo, o proprietário sozinho, o proprietário com integrantes, a falha na exclusão e o texto em 1,3 com o teclado aberto.
* Regras (emuladores locais, `demo-whereisfut`): 85 testes aprovados nas suítes `spark`, `live`, `statistics`, `rotation`, `mvp`, `crud` e `cleanup`. São 3 testes novos em `crud.test.mjs`:
  * sair do grupo e voltar só com convite individual;
  * excluir desvinculando todos e negar exclusões parciais, de terceiros e sem e-mail confirmado;
  * negar a exclusão sem o vínculo do proprietário no mesmo lote.
* Web (debug, emuladores e seed): [roteiro de saída](../tests/web/roteiro-sair-grupo.json), [roteiro de exclusão com integrantes](../tests/web/roteiro-sair-excluir-grupo.json) e roteiro base, sem exceções no console.
* Android (app normal, AVD `WhereIsFut_Leve_API_30`, Firebase local), sem exceções no logcat:
  * o jogador inscrito numa lista aberta sai; o banco registra `cancelarPresenca` e depois o vínculo inativo;
  * o organizador exclui com o jogador ainda vinculado, com texto em 1,3 e o teclado aberto; o grupo some (404) e os três vínculos ficam inativos;
  * o jogador desvinculado entra e vê a lista vazia, sem erro.
* As regras novas **não foram publicadas** em `where-is-fut`: isso acontece na integração com a `main`.
