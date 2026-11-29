# Validação dos convites por código

Conferência realizada em **19 e 20/11/2026**, seguindo o processo de [AGENTS.md](../AGENTS.md), no aplicativo Flutter normal (`lib/main.dart`) com os SDKs reais de Authentication e Firestore conectados aos emuladores locais. Branch `feat/etapa3-convites-codigo`.

## O que foi entregue

* **Um único formato, `FUT-XXXX-XXXX`, para os dois convites.** São 8 símbolos de um alfabeto de 32 caracteres sem `0`, `1`, `I` e `O` (2^40 combinações), gerados com `Random.secure()`.
  * **Código do grupo:** vale para a turma toda, sem limite de entradas. A tela mostra quantas pessoas entraram com ele.
  * **Convite individual:** vale para uma entrada. Depois de usado, aparece riscado como "Já usado", e gerar outro não pede confirmação.
* **Sem validade.** Os dois valem até o responsável gerar um novo (o anterior é revogado na mesma transação) ou revogar o atual. A revogação não remove quem já entrou.
* **Os códigos ficam salvos.** O texto de cada código fica em `groups/{g}/private/codeState` (grupo) e `singleState` (individual), legível somente pelos responsáveis. Assim os dois reaparecem ao reabrir o grupo. A regra confere `hashing.sha256(codigo)` contra o ID público `invites/{hash}`.
* **Compartilhamento** pela folha nativa do Android, com uma mensagem pronta para cada tipo. O link de download vem de `--dart-define=APP_DOWNLOAD_URL=...`. Sem ele, a mensagem orienta a pedir o instalador, pois o repositório do GitHub é privado.
* **Preenchimento automático:** a tela *Entrar por convite* procura um código na área de transferência ao abrir e oferece o botão *Colar*. Aceita o código com ou sem prefixo, hífens e minúsculas.
* **Regras** (`firestore.rules`): `limiteUsos` é `null` no código do grupo e `1` no individual, coerente com o documento privado de cada tipo. `usos` é incrementado na mesma transação da entrada. São recusados os códigos revogados ou substituídos, os individuais já usados, os de outro grupo e os de emissor rebaixado ou inativo.
* **Compatibilidade:** o token de 43 caracteres e o `inviteState` do APK 0.1.5 continuam aceitos, mas o aplicativo não gera mais esse formato.
* **Concorrência:** entradas simultâneas repetem a transação quando o contador mudou. No convite individual, só uma pessoa entra.

Ficou para depois, por decisão do usuário: rateio da quadra e botão de Pix. Links clicáveis (App Links com domínio) também ficaram fora, porque o WhatsApp não torna clicáveis esquemas próprios como `whereisfut://`.

> **Atualização (28/11/2026):** os links clicáveis chegaram com o [convite por link](convite_por_link.md), num endereço `https://` do site. A mensagem descrita neste relatório (sem link e com "peça o instalador") vale até a 0.3.0.

## Ambiente

* Suíte de emuladores isolada, criada na área temporária da sessão: projeto fictício `demo-whereisfut`, Authentication `9299`, Firestore `8280`, hub `4410`. As portas padrão `8080`/`9099` estavam em uso por outro checkout (`WhereIsFut-web`), que não foi interrompido.
* Dados de `emulators:seed` e cópia exata de `firestore.rules`. Nenhum acesso ao Firebase online; as regras **não foram publicadas** em `where-is-fut`.
* AVD `WhereIsFut_Leve_API_30` (`emulator-5554`), Android 11/API 30, 540 × 960.
* APK debug do aplicativo normal compilado com `FIREBASE_AUTH_EMULATOR_PORT=9299` e `FIREBASE_FIRESTORE_EMULATOR_PORT=8280`. O SHA-256 do binário final começa com `bf445d1578a9191f`.
* Conta temporária fictícia `temp-convites2@whereisfut.test`, criada somente no emulador e removida ao final.

## Resultados observados

| Cenário | Resultado |
| --- | --- |
| Estado vazio (organizador) | Dois cartões explicando que os convites não expiram. Sem escolha de validade. |
| Gerar código do grupo | `FUT-FCP8-8Z27`, "Nenhuma entrada ainda", sem data de validade. |
| Gerar convite individual | `FUT-8PQV-5VPB` no mesmo formato, "Ainda não usado". Os dois reapareceram ao sair e reabrir o grupo. |
| Compartilhar | Folha nativa com "Você recebeu um convite para o grupo…". |
| Visitante | Digitou `fut-8pqv-5vpb` em minúsculas e entrou como Jogador. |
| Individual reutilizado | A conta temporária recebeu "Este convite individual já foi usado…". O organizador viu o código riscado e "Já usado". |
| Substituir código do grupo | Diálogo "Gerar novo código?" e novo código `FUT-PVEQ-V9QX`, copiado pelo botão *Copiar código*. |
| Preenchimento automático | Ao abrir *Entrar por convite* na conta temporária, o campo veio com `FUT-PVEQ-V9QX` e o aviso "Código colado da área de transferência." |
| Código substituído | `FUT-FCP8-8Z27` recebeu "Este código não vale mais: foi substituído por um novo ou revogado…". |
| Entrada pelo código | Após *Colar*, a conta temporária entrou como Jogador. O organizador viu "1 entrada com este código". |
| Sem conexão | Com Wi-Fi e dados desligados, "Gerar novo convite" mostrou o erro dentro do cartão individual. Após religar, gerou `FUT-GTEC-3ZF9` direto, sem confirmação, pois o anterior já tinha sido usado. |
| Revogar individual | Diálogo "Revogar convite?" e o cartão voltou a "Nenhum convite individual ativo". |
| Fonte 1,3 | Cartões, botões e tela de entrada legíveis. No diálogo o código quebrava em `FUT-` / `GTEC-3ZF9`; o texto passou a usar hífens não separáveis e a correção foi conferida em tela. Escala restaurada para 1,0. |
| Logcat | Nenhum `Unhandled Exception`, `RenderFlex` ou `EXCEPTION CAUGHT`. O único `FATAL EXCEPTION` registrado é do próprio `uiautomator` ("UiAutomationService already registered"), durante uma lentidão do sistema, e não do aplicativo. |

Limitação observada: no AVD, a ação *Copy* da folha de compartilhamento do Android não deixou texto na área de transferência; nem o menu *Colar* do próprio campo apareceu. O preenchimento a partir da mensagem completa é coberto pelos testes de widget. Em tela, ele foi conferido com o botão *Copiar código* do aplicativo, e a rodada anterior também o conferiu com a mensagem completa.

Evidências: `.dart_tool/verification/convites-v2-local-*.png`, `*.xml`, `convites-v2-local-logcat.log`, `convites-v2-local-logcat-correcao.log` e `convites-v2-local-limpeza.log`. Os arquivos `convites-local-*` são da versão anterior, com validade de 24 horas ou 7 dias e token individual longo, e não validam esta versão.

## Testes automatizados

* `flutter analyze`: sem problemas.
* `flutter test --concurrency=1`: 84 testes. Em `test/features/group_invites_test.dart`: normalização, busca na mensagem, geração, mensagens sem validade, estado "usado", os fluxos dos dois cartões, individual já usado, falhas por cartão, papel jogador, preenchimento automático, limpeza do erro e 540 × 960 com fonte 1,3.
* `npm run test:backend`: 58 testes. Os de código cobrem:
  * uso sem limite no grupo;
  * ausência de expiração mesmo após um ano;
  * individual de uso único;
  * recusa após substituição ou revogação;
  * coerência entre `limiteUsos` e o documento privado;
  * independência entre os dois tipos;
  * concorrência no convite individual.

## Fechamento das pendências (20/11/2026)

Executado na `main` local `dc25ed2`, que soma a versão web do outro chat aos convites.

* **Auditoria de segurança:** `signed()` exige `email_verified` em `invites` e `private/*`. Foi acrescentado um teste de ataque: conta não confirmada não lê o código, não gera, não revoga e não entra; integrante inativo não volta por código válido; emissor e `criadoEm` falsificados são recusados; a revogação não pode ser desfeita; `usos` não é editável e `invites` não é excluível. `npm run test:backend`: **59 testes aprovados**.
* **Cotas do Spark:** a entrada por código faz três leituras nas regras (convite, emissor e `getAfter` do convite), além das já existentes do integrante. Cada código substituído permanece em `invites` como revogado; o volume é baixo e não há limpeza automática.
* **Análise e testes Flutter:** `flutter analyze` sem problemas; `flutter test --concurrency=1` com **86 testes**.
* **Integração Android** (AVD `WhereIsFut_Leve_API_30`, emuladores com seed): `firebase_emulators_test.dart` e `live_match_test.dart` passaram, este último convidando os atletas pelo convite individual por código. A primeira tentativa falhou por falta do seed e a segunda porque outro trabalho encerrou o AVD; nenhuma das duas foi defeito do código.
* **Web:**
  * `roteiro-base` passou com 45/45 passos.
  * Um roteiro do organizador passou em build release (44/44) e em debug (41/41). Ele cobre o código salvo entre sessões, a substituição com confirmação, o convite individual, a revogação, a fonte 1,3 e a tela larga.
  * O console ficou sem `RenderFlex` e sem exceções.
  * Na web, o código não é lido automaticamente da área de transferência; o botão *Colar* continua disponível.
  * O recarregamento sem conexão é a falha esperada da etapa 6.
  * Evidências: `convites-web-local-*` e `convites-web-debug-*`.
* **Site:** publicado pelo chat da versão web na 0.1.7+8 (`da0c1cb`), que já contém os convites.

## Conferência online (20/11/2026)

Feita com o APK **0.1.7+8** baixado da release do GitHub (SHA-256 conferido), no AVD exclusivo `WhereIsFut_Release_API_30`, com o Firebase `where-is-fut` e a conta permanente de teste andrei@teste.com.

* A conta não tinha o e-mail confirmado. A tela de confirmação enviou automaticamente um e-mail de confirmação. **A pedido do usuário**, o campo `emailVerified` dessa conta foi marcado como verdadeiro pela API do Authentication, com o login da CLI do dono do projeto. A senha, o perfil e os vínculos não foram alterados.
* **Como Jogadora** no grupo existente, a conta não viu a área de convites. Um código inexistente recebeu "Código não encontrado".
* **Grupo temporário** "Teste convites temporario", criado pela própria conta:
  * o código do grupo e o convite individual foram gerados pelas regras publicadas;
  * os dois reapareceram ao reabrir o grupo;
  * a folha de compartilhamento abriu;
  * a substituição passou pela confirmação;
  * o convite individual foi revogado.
* **Estado no Firestore:** o código substituído ficou revogado, o individual ficou revogado com limite 1 e o código vigente ficou com limite nulo.
* **Limpeza:** foram removidos somente o grupo temporário (integrante único, sem partidas), seus documentos privados, os 3 convites e o recibo de criação. O grupo foi retirado da lista da conta. O grupo existente da conta foi preservado e conferido no app.
* **Logcat:** sem exceções.
* **Evidências:** `convites-online-*` e `convites-online-limpeza.log`.
* **Limitação:** a entrada de outra pessoa pelo código não foi exercitada online, pois só havia uma conta disponível. Essa entrada está coberta pelos testes de regras e pela conferência local, com as mesmas regras publicadas.

## Limitações
* O WhatsApp real não foi usado no AVD; o compartilhamento foi conferido até a folha nativa do Android.
* O Safari do iPhone não foi testado.
