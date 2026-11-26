# Plano técnico do WhereIsFut

**Revisão: 18/11/2026. Arquitetura vigente: Firebase Spark, esquema 2.**

Aplicativo Flutter para organizar grupos de futebol e futsal. Esta revisão substitui o contrato baseado em Cloud Functions. Authentication e Firestore atendem o MVP online sem Blaze. Consulte também a [arquitetura de segurança](arquitetura_de_seguranca.md) e os comandos do [README](../README.md).

## Entregas atuais e futuras

Implementado: login/cadastro com confirmação por e-mail e recuperação de senha, perfil privado com foto, carta pessoal, criação de grupo com proprietário, integrantes, gestão de papéis e remoção de integrantes, convite de uso único, criação de partida, confirmação, espera por categoria, cancelamento, promoção FIFO, sorteio balanceado em múltiplas equipes (2 a 6 na interface, até 10 nas regras), início/pausa/finalização, súmula ao vivo, rascunho offline, evolução das cartas, painel pessoal de estatísticas e histórico, ranking/pódio por grupo e votação de craque da partida (MVP).

Planejado: rateio e convites por link, rodízio e temporadas (na ordem de [funcionalidades complementares](funcionalidades_complementares.md)), edição de capacidade, notificações, exclusão/exportação e sincronização offline de outros módulos. Essas operações continuam bloqueadas nas regras. Não existe backend agendado no Spark.

## Camadas e ambientes

Flutter usa Riverpod e a separação `data/domain/presentation` por funcionalidade. Interfaces de repositório isolam a apresentação do Firestore. Não há chamadas a Functions nem serviço externo.

O cliente propõe transações. As Security Rules são a autoridade que decide se cada alteração pode ser gravada. As verificações no formulário servem à experiência do usuário e não concedem permissão.

| Ambiente | Projeto | Acesso |
| --- | --- | --- |
| Local, padrão | `demo-whereisfut` | Authentication 9099 e Firestore 8080, somente loopback |
| Online, explícito | `where-is-fut` | Firebase Spark; Firestore Standard em `southamerica-east1` |

O build online recebe as opções por `config/firebase.online.json`. A configuração incompleta falha antes da inicialização. Persistência em disco do Firestore desativada; consultas sensíveis usam `Source.server` e streams descartam snapshots de cache. A última resposta de algumas consultas fica só em memória, isolada por UID, para reabrir telas na hora enquanto o servidor responde (veja `SessionCache` em [arquitetura_de_seguranca.md](arquitetura_de_seguranca.md)). Providers e rotas privadas são isolados por UID e descartados no logout.

## Cadastro e confirmação de e-mail

A conta nasce no Authentication, ainda sem acesso ao Firestore. A tela de confirmação envia o link em português, permite reenvio após 60 segundos e consulta o estado ao retornar ao app ou tocar em **Já confirmei meu e-mail**. Falhas de envio mantêm a conta e permitem tentar novamente.

A sessão só libera perfil, carta e grupos quando o usuário e o token atualizado indicam confirmação. A consulta executa `reload()` e renova o ID token antes de prosseguir. As regras exigem `email_verified == true` em todas as operações de negócio. Nenhum campo editável do perfil concede essa permissão.

Contas existentes sem confirmação devem confirmar antes de continuar; dados anteriores são preservados. Instalações antigas devem atualizar o app. O link usa o tratamento hospedado pelo Firebase Authentication, sem Cloud Functions. O emulador fornece links fictícios; apenas o seed local pré-confirma contas demonstrativas.

A confirmação foi publicada em `where-is-fut` em **17/11/2026**, junto à integração do código na `main`. O APK **0.1.1+2** mantém o pacote e a chave anteriores. Aplicativos antigos devem ser atualizados para oferecer o fluxo de confirmação antes das operações protegidas. As contas permanentes de teste e seus perfis são preservados; não há migração nem exclusão automática de usuários. Evidências na [validação da confirmação](teste_confirmacao_email.md).

## Modelo de dados

```text
users/{uid}                         perfil privado, atributos legados e grupos
  media/avatar                      JPEG privado 512 × 512, até 64 KiB
  operations/{id}                   recibos imutáveis de criação
groups/{groupId}                   configuração imutável, ownerUid, schemaVersion:2
  members/{uid}                     vínculo canônico, papel, posição e nome compartilhado
  private/inviteState               hash do convite atual, restrito aos responsáveis
  matches/{matchId}                  configuração e estado completo do elenco
    operations/{uid_operationId}    recibos imutáveis de presença
playerStats/{uid}                  XP e totais competitivos sem identidade/grupo
  results/{proofId}                 recibos privados de evolução
  premios/{proofId}                 recibos do bônus de craque
.../matches/{matchId}/lineups/{id}   preparação e publicação do sorteio
  players/{uid}                     snapshot de jogadores e contadores
.../matches/{matchId}/liveOperations/{id}  histórico da súmula
.../matches/{matchId}/mvpVotes/{uid}       voto imutável de craque, lido só pelo eleitor
.../matches/{matchId}/mvp/apuracao         contagem, líderes e prêmios concedidos
invites/{hash}                    capacidade imprevisível de ingresso
```

Não há mais subcoleção ativa `attendance` nem índice `users/{uid}/groups`. As estatísticas competitivas só mudam pela aplicação validada de uma súmula finalizada.

### Perfil e grupos

O perfil contém nome, apelido, posição preferida, timestamps e até 50 IDs de grupos. Esses IDs ajudam na descoberta; o acesso é sempre decidido pelo vínculo canônico ativo.

Criar grupo exige gravar juntos: grupo, vínculo de proprietário, ID no perfil e recibo. `ownerUid` e `creationOperationId` ficam imutáveis. O cliente gera IDs estáveis derivados de UID/identificador; o recibo impede reutilizar uma criação para outro documento. Repetir com conteúdo diferente é rejeitado.

O ingresso usa a mesma atualização atômica de perfil/vínculo, mais o consumo do convite. Não há reativação de vínculo inativo. Apenas dados de exibição do próprio vínculo podem acompanhar uma edição do perfil; papel, nota e posição oficial ficam protegidos. A posição preferida não muda automaticamente a posição já atribuída no grupo.

A edição do perfil pode atualizar o nome nos próprios 50 vínculos na mesma transação. As regras dessas atualizações consultam o mesmo perfil por `getAfter`, respeitando o limite de acessos com o reaproveitamento das leituras.

Fusos aceitos nesta etapa: America/Bahia, America/Sao_Paulo, America/Manaus, America/Rio_Branco, America/Noronha e UTC. O pacote `timezone` converte horários do grupo para persistência UTC e rejeita datas inexistentes.

### Carta e foto do perfil

Cada UID possui uma carta com nome/foto do perfil privado e atributos derivados do XP canônico de `playerStats`. Os seis atributos começam em 60 e não são editáveis pelo titular; o Overall é ponderado pela posição preferida e o tier é derivado (Bronze 50–64, Prata 65–79, Gold 80–89 e Especial 90–99). Perfis antigos recebem os valores iniciais como fallback e os persistem ao salvar. Não se alteram notas ou posições oficiais do grupo.

A foto compacta fica em `users/{uid}/media/avatar`, separada do perfil e sem indexação binária. Somente o titular lê e escreve. O fluxo câmera/galeria → recorte 1:1 → JPEG 512 × 512 sem EXIF limita a 64 KiB e mantém o Spark. Foto e edição de perfil são atômicas. A prévia não é enviada antes de salvar, e uma recuperação Android verifica UID/projeto antes de permitir revisão.

A carta pode ser exportada para PNG por escolha explícita do usuário. A progressão usa a súmula finalizada, com recibo único por jogador/partida e custos crescentes de XP por atributo. Detalhes no [design system](design_system_e_sistema_de_cartas.md).

### Convites

Código de 32 bytes aleatórios, base64url sem padding, e documento identificado por SHA-256. Somente responsáveis ativos geram/revogam. Gerar novo código grava o estado e revoga o anterior atomicamente.

O horário de criação vem do servidor. Validade: `request.time < criadoEm + 24h`. Uso único por `usadoPorUid` e `usadoEm`, preenchidos na mesma transação do vínculo. A regra do vínculo revalida o emissor como responsável ativo.

Como não há callable de resgate, GET por hash conhecido é permitido a usuários autenticados. Esse documento expõe somente grupo, emissor, criação, revogação e consumo; não permite enumerar códigos nem ler dados privados do grupo. O hash também funciona como credencial de convite e deve ser protegido.

## Partidas, vagas e espera

Cada partida guarda a configuração, os contadores, as listas `linha`, `goleiros`, `esperaLinha`, `esperaGoleiros` e o mapa `inscricoes`. O mapa associa UID a categoria e ordem. O status da pessoa é derivado de sua presença nas listas.

Essa modelagem permite às regras verificar transições sem consultar arbitrariamente uma subcoleção ou percorrer todos os seus documentos. O limite é de 200 inscrições ativas e 100 vagas totais. Goleiros reservam entre zero e o total; linha recebe a diferença. As cotas não se convertem.

### Transições aceitas

| Ação | Efeito validado |
| --- | --- |
| Confirmar | Apenas o próprio UID; categoria oficial do vínculo; próxima ordem; vaga se livre e sem espera anterior, senão final da fila |
| Cancelar | Remover apenas a própria inscrição; se confirmado e houver espera, promover a cabeça ativa da mesma categoria na mesma transação |
| Promover próximo | Responsável ativo, vaga livre e cabeça ativa da categoria; não recebe pessoa escolhida |
| Limpar inativo | Qualquer integrante ativo pode retirar exatamente uma inscrição cujo vínculo esteja ausente/inativo |
| Avançar fila | Qualquer integrante ativo pode preencher uma vaga livre com a cabeça ativa, após manutenção validada |

A limpeza de inativos e o avanço usam transações separadas e limitadas. O repositório as executa antes da ação solicitada. Se o app fechar entre etapas, não há vagas excedentes nem promoção fora de ordem; outro cliente pode retomar. O cancelamento normal e sua promoção são uma única transação.

Não há execução independente do aplicativo. Ao remover um integrante, o repositório executa em seguida a limpeza e o avanço da fila nas partidas abertas do grupo, com as mesmas transições validadas; notificações/agendamentos exigem outra solução ou futura adoção de backend.

A categoria fica congelada no mapa até cancelar e reinscrever. A ordem é monotônica e validada como `proximaOrdem + 1`. Reinscrever coloca a pessoa no final. Timestamps do aparelho não definem prioridade.

### Concorrência e idempotência

Toda mutação atualiza `versaoElenco` e `ultimaOperacao` e cria um recibo correspondente. As regras exigem estado anterior, sucessor exato, capacidade, contadores iguais ao tamanho das listas, autor e recibo no mesmo commit. O recibo também exige a alteração correspondente da partida; não pode ser criado isoladamente.

`operationId` tem 32 caracteres base64url e permanece estável nas tentativas da mesma intenção. O ID do recibo combina UID e operação; o recibo vincula tipo, categoria, alvo, versão e resultado. Não pode ser editado/apagado. O cliente rejeita o mesmo identificador com outro tipo/categoria.

Retries retornam o recibo original, mas a tela acompanha o estado atual pelos streams. Um recibo antigo pode descrever uma confirmação que já foi cancelada. Vínculo revogado impede leitura e novas alterações.

Transações do SDK são usadas para a disputa por uma única vaga. Se a validação de uma proposta concorrente retornar negação e a versão tiver avançado, o repositório relê e tenta a mesma intenção até cinco vezes. Uma negação com a mesma versão é propagada; não se relaxam as regras.

Confirmação é online e não usa atualização otimista. Sem conexão, não se exibe uma intenção pendente como vaga confirmada.

## Sorteio, partida ao vivo e evolução

O responsável publica times com força total equilibrada, usando Overall ou ajuste de nível do grupo. O algoritmo encontra o mínimo global da diferença de força total sob limites de tamanho e goleiros; posições e atributos servem ao desempate. A preparação valida snapshots individualmente, e a publicação exige cobertura completa da versão do elenco.

Iniciar fecha os times e a presença e grava mesário/horário no servidor. Gol, assistência, defesa e anulação mantêm placar, contadores e histórico coerentes. Assistência exige gol válido de outro jogador do time. Finalizar congela a súmula; depois disso não se alteram lances.

O cronômetro usa tempo monotônico no aparelho do mesário, com reconstrução UTC ao reabrir. O rascunho próprio da súmula é persistido em arquivo privado por projeto/UID/grupo/partida. Firestore continua sem persistência geral; encerramento e aplicação oficial exigem conexão.

A carreira competitiva guarda XP, totais, versão e um identificador opaco, com GET autenticado por UID conhecido e sem listagem. Não guarda nome, foto ou grupo. A origem e o antes/depois ficam em recibos consultáveis pelo titular ou pelo grupo envolvido. Perfil e avatar mantêm acesso privado.

Cada aplicação atualiza carreira, recibo e marcador da partida na mesma transação. As regras derivam o XP esperado da súmula congelada e impedem duplicação. O mesário processa todos os participantes, com retomada após falha; o próprio participante também pode aplicar um resultado pendente. Não há processamento autônomo no Spark.

Todo encerramento soma partidas, gols, assistências, defesas e vitórias dos participantes, independentemente da duração, com aplicação única. Atributos permanecem entre 50 e 99. Ganho máximo de 4 XP por atributo/partida; custo por ponto de 4/8/16/32 conforme a faixa do atributo. Jogos abaixo de dez minutos contam estatísticas, mas não concedem XP. Tabela e limites na [especificação da súmula](sumula_partida.md).

## Migração

O esquema 2 quebra o formato das presenças da base anterior. As Functions e seus testes foram removidos, e o deploy contém somente regras/índices Firestore. O projeto online recém-criado começa vazio.

O seed recria somente os registros fictícios conhecidos. Dados locais criados manualmente no esquema anterior são preservados, mas precisam ser recriados pela interface; não há conversão automática. Nunca executar o seed no projeto online.

## Verificações

Contagem atual, após o sorteio em múltiplas equipes: 64 testes Flutter e 50 testes de regras/emuladores locais, conforme o [README](../README.md). O registro abaixo descreve a revisão de 16/11/2026.

43 testes de regras cobrem operações legítimas e ataques: vagas e convites concorrentes, FIFO, cotas, avatar, snapshots, mesário, lances, limite temporal, XP derivado e recibos privados/idempotentes. 44 testes Flutter verificam sessão, formulários, streams, fuso, foto, sorteio comparado à busca exaustiva, 100 jogadores, curva de XP, relógio, recuperação offline e encerramento dos diálogos privados ao sair.

O teste Android usa dois SDKs Authentication/Firestore como dois aparelhos, percorre o fluxo pela interface e disputa a última vaga. O fluxo passou no Android 11/API 30, com isolamento entre contas, promoção observada ao vivo e disputa concorrente pela última vaga, além de cadastro com foto, substituição/remoção, compressão nativa e captura PNG. O seletor é substituído no teste automatizado. A galeria e o recorte nativos, o salvamento e o seletor de compartilhamento também foram conferidos no aplicativo normal com imagem fictícia, sem envio externo. A câmera física não foi validada no AVD sem câmera.

No projeto online `where-is-fut`, passaram perfil/foto atômicos, sorteio, início, gol idempotente, encerramento e aplicação única dos resultados. Acesso privado indevido, controle por participante e elevação direta de XP foram negados. Contas e documentos temporários foram removidos. O faturamento continuou desabilitado, com regras e isenções de índice publicadas.

A integração da súmula também passou no Android API 30 com seis contas fictícias, sorteio 3 × 3, lances, pausa/retomada, recuperação do rascunho offline, sincronização única, encerramento e consulta por outro participante.

## Próximas etapas

1. Validar o piloto online e configurar o enforcement do App Check e a observabilidade de cotas. A assinatura própria já está configurada.
2. Implementar rateio e convites por link, respeitando o convite de uso único e a validação no servidor.
3. Evoluir gestão de períodos e substituições preservando os snapshots da súmula.
4. Definir a reconciliação offline para os demais módulos antes de escolher suas transações/regras. Não transferir algoritmos arbitrários ao cliente sem validação equivalente.

## Referências

- [Planos e cotas Firebase](https://firebase.google.com/pricing).
- [Transações Firestore](https://firebase.google.com/docs/firestore/manage-data/transactions).
- [Condições e getAfter nas Security Rules](https://firebase.google.com/docs/firestore/security/rules-conditions).
- [Listas nas regras](https://firebase.google.com/docs/reference/rules/rules.List).
- [App Check no Flutter](https://firebase.google.com/docs/app-check/flutter/default-providers).
