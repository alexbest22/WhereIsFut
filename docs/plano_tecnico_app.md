# WhereIsFut — Planejamento Técnico

Documento base do **WhereIsFut**: arquitetura, modelagem de dados, regras de negócio e implementação em **Flutter** para trabalho acadêmico.

**Revisão:** 16/11/2026. **Estado:** base Flutter/Android com Riverpod, cadastro/login, perfil, criação de grupo com proprietário, integrantes, convites, partidas, presenças e espera implementados no Firebase Emulator Suite. Os demais contratos de negócio e exemplos deste plano permanecem planejados. As instruções para executar a base estão no [README](../README.md). Este documento deve ser lido junto à [arquitetura de segurança](arquitetura_de_seguranca.md).

---

## 1. Visão Geral e Escopo

Aplicativo mobile para organizar partidas recreativas de futebol/futsal: controlar vagas, manter lista de espera, distribuir equipes por habilidade e registrar gols e assistências durante o jogo.

* **Grupo:** turma recorrente com integrantes, responsáveis, local e horário padrão.
* **Partida:** encontro específico do grupo, com data, participantes, escalação e resultado próprios. O horário padrão não implica geração automática de partidas no MVP.
* **Fluxo:** cadastro → entrada por convite → presença → montagem dos times → súmula → sincronização e finalização → ranking do grupo.
* **Offline:** consulta ao conteúdo previamente carregado e operação local da súmula. Entrada em grupos, confirmação de vagas, mudanças de permissão e publicação de resultados exigem conexão.
* **Fora do MVP:** pagamentos, prioridade de mensalistas, localização contínua e administração de servidores próprios. Mensalista/avulso é apenas uma classificação até existir regra de negócio específica.

---

## 2. Arquitetura e Stack Tecnológica

### 2.1. Arquitetura de referência do MVP

* **Aplicativo:** Flutter (Dart), com separação de apresentação, domínio e dados por funcionalidade. Controllers/view models coordenam a interface e os casos de uso.
* **Backend escolhido:** Firebase Authentication, Cloud Firestore e Cloud Functions callable, com emuladores locais nesta etapa. Cloud Messaging e App Check permanecem previstos para etapas posteriores. Não há projeto Firebase de produção configurado.
* **Estado escolhido:** Riverpod 3, com `ProviderScope` no bootstrap, providers manuais para serviços/repositórios e `StreamProvider` para a sessão. Sem geração de código nesta base.
* **Persistência local:** escolher Drift ou Hive para a súmula e sua fila de envio persistente. SharedPreferences fica restrito a preferências não sensíveis, como tema.
* **Credenciais:** manter a sessão pelo SDK oficial de autenticação. Se houver outros segredos locais, avaliar `flutter_secure_storage`; não copiar tokens para SharedPreferences.

```text
Flutter ── autenticação ─────────────────────────> Firebase Authentication
Flutter ── leituras permitidas ─────────────────> Security Rules ──> Firestore
Flutter ── operações críticas autenticadas ─────> Cloud Functions ─> Firestore
Flutter ── súmula sem conexão ──────────────────> banco local / fila de envio
```

O cliente apresenta e solicita operações. A autoridade sobre vagas, fila, papéis, resultados e totais fica no servidor. As funções verificam identidade, vínculo ativo, permissão e estado da partida. O Admin SDK não passa pelas Security Rules: a autorização precisa existir também nas funções.

### 2.2. Pacotes previstos

* **Já instalados:** `flutter_riverpod`, `firebase_core`, `firebase_auth`, `cloud_firestore` e `cloud_functions`; testes Android com `integration_test`. Versões exatas em `pubspec.lock`.
* **Firebase ainda previsto:** `firebase_messaging` e `firebase_app_check`.
* **Navegação/deep links:** `go_router`. A navegação não concede autorização por si só.
* **Compartilhamento:** `share_plus`, com prévia revisável da lista/escalação antes de enviar pelo WhatsApp.
* **Partida:** `audioplayers` para apito, `wakelock_plus` para manter a tela ativa e `flutter_local_notifications` para alertas locais, sujeitos às permissões e limitações do sistema operacional.
* **Datas:** `timezone` interpreta e apresenta os horários pelo fuso IANA do grupo, com persistência UTC. Datas inexistentes são rejeitadas no formulário.
* **Banco local:** Drift ou Hive, decisão pendente. O cache automático do Firestore não substitui a fila de eventos nem a resolução de conflitos.

---

## 3. Modelagem de Dados

### 3.1. Estrutura canônica no Firestore

```text
users/{uid}                                   perfil privado do titular
  devices/{deviceId}                          tokens de notificação privados
  groups/{groupId}                            índice privado de descoberta, sem autoridade
  operations/{operationId}                    recibos privados de criação de grupo/partida
groups/{groupId}                              configuração do grupo
  members/{uid}                               vínculo, papel e perfil compartilhado
  stats/{uid}                                 totais derivados por grupo
  audit/{auditId}                              alterações administrativas
  private/inviteState                         hash do último convite, somente backend
  matches/{matchId}                            configuração e estado da partida
    attendance/{uid}                          uma presença por jogador
    events/{eventId}                          eventos aceitos da súmula
    operations/{operationId}                  recibos privados de idempotência
invites/{tokenHash}                            convites consumidos pelo backend
```

Uma pessoa pode participar de vários grupos; um grupo possui várias partidas. Confirmados e espera são consultas a `attendance`, não arrays editáveis no documento da partida. Subcoleções precisam de regras explícitas, compatíveis com o acesso ao grupo.

### 3.2. Campos e responsabilidades

| Documento | Campos principais | Autoridade de escrita |
| --- | --- | --- |
| `users/{uid}` | `nome`, `apelido`, `fotoUrl`, `posicaoPreferida`, `criadoEm`, `atualizadoEm` | Callable do titular valida campos e propaga nome/apelido; escrita direta negada |
| `members/{uid}` | `papel`, `ativo`, `nomeExibicao`, `fotoUrl`, `posicaoNoGrupo`, `notaHabilidade`, `tipo`, `entrouEm` | Backend; responsáveis autorizados administram nota e posição no grupo |
| `groups/{groupId}` | `nomeGrupo`, `local`, `diaSemana`, `horarioPadrao`, `fusoHorario`, `criadoEm` | Backend após autorização administrativa |
| `matches/{matchId}` | `dataHora`, `limiteJogadores`, `limiteGoleiros`, `confirmadosLinha`, `confirmadosGoleiros`, `proximaOrdem`, `status`, `versaoElenco`, `timesSorteados`, `responsavelSumulaUid`, `sessaoSumulaId`, `versaoSumula` | Backend |
| `attendance/{uid}` | `status`, `categoriaVaga`, `ordemEntrada`, `solicitadoEm`, `confirmadoEm`, `canceladoEm` | Backend, identificado pelo UID autenticado |
| `events/{eventId}` | `tipo`, `jogadorUid`, `assistenteUid`, `tempoDecorridoMs`, `sessaoSumulaId`, `autorUid`, `recebidoEm`, `payloadHash` | Backend após validar o envio |
| `stats/{uid}` | `gols`, `assistencias`, `partidas`, `versaoCalculo` | Backend, a partir das partidas finalizadas |

* **Papéis:** `proprietario`, `administrador` e `jogador`, registrados em `members/{uid}`. Esse vínculo é a fonte de autorização; não manter `adminIds` como fonte independente.
* **Avaliação:** nota de 1 a 5 por grupo, atribuída por administrador/proprietário no MVP. O jogador não altera a própria nota oficial. Revisões são auditadas e não modificam retroativamente escalações publicadas.
* **Perfil compartilhado:** integrantes consultam os perfis em `members` do próprio grupo; não recebem acesso geral aos documentos privados de `users`. A callable `salvarPerfil` propaga nome/apelido e foto existente de forma atômica aos vínculos do usuário. Não altera nota, papel ou posição oficial no grupo. A UI atual edita nome, apelido e posição preferida; upload de foto permanece futuro.
* **Datas:** `Timestamp` em UTC no banco, com apresentação no fuso IANA do grupo. Horários de recebimento/auditoria são atribuídos pelo servidor; o relógio do celular não define prioridade.
* **Estatísticas gerais entre grupos:** fora do MVP; não criar contadores globais editáveis pelo jogador.

---

## 4. Regras de Negócio

### 4.1. Presença, capacidade e espera

1. Apenas membros ativos confirmam a própria presença em partidas `aberta`. Presenças de terceiros, se necessárias, exigem operação administrativa separada e auditada.
2. `limiteJogadores` é um inteiro positivo e representa o total, incluindo goleiros. `limiteGoleiros` é um inteiro entre zero e esse total e reserva vagas dessa categoria; vagas de linha são `limiteJogadores - limiteGoleiros`. As cotas não se convertem automaticamente.
3. A categoria vem da posição no grupo e fica registrada na presença. Alterações posteriores do perfil não modificam a inscrição; mudar a categoria exige cancelamento e nova solicitação validados no servidor.
4. Confirmação, cancelamento e promoção usam transações no backend, atualizando presença, contadores e `versaoElenco` juntos. Duas requisições não podem ocupar a mesma última vaga.
5. A fila usa `ordemEntrada`, atribuída por contador na transação. Ao cancelar, promover o membro ativo mais antigo da mesma categoria. Cancelar e entrar novamente gera nova ordem.
6. Remover integrante exige tratar suas presenças futuras e vagas liberadas. Membros inativos não podem ser promovidos nem incluídos em novo sorteio.
7. Operações mutáveis recebem `operationId`, estável nas tentativas da mesma ação. Repetir a operação não repete seus efeitos; reutilizar o identificador com conteúdo diferente é rejeitado.
8. Confirmar exige internet. Uma intenção local pendente não deve aparecer como vaga confirmada antes da resposta do servidor.

**Implementado localmente:** `criarPartida`, `confirmarPresenca`, `cancelarPresenca` e `promoverEspera`. A criação exige proprietário/administrador ativo e recebe um identificador estável. A confirmação e o cancelamento operam apenas sobre o UID autenticado. A promoção administrativa seleciona o primeiro integrante ativo da categoria, somente com vaga livre; não aceita UID de terceiro.

As transações leem todas as inscrições ativas e revalidam os vínculos antes de escrever. Inscrições de integrantes inativos são canceladas, os contadores são recalculados e as vagas livres são preenchidas em ordem. A criação aceita até 100 vagas; cada partida suporta até 200 inscrições ativas. Isso limita o volume de leitura e escrita por transação. A data de criação deve estar nos próximos 365 dias. Editar a capacidade e iniciar/finalizar a partida pela interface continuam futuros.

Os recibos de presença ficam em `matches/{matchId}/operations`, com ID derivado do autor e do identificador da operação. Vinculam tipo, hash da solicitação e resultado. Repetição revalida a autorização atual e retorna o resultado original sem alterar a fila, inclusive se a partida já tiver sido fechada. O cliente acompanha o estado atual por streams, pois um recibo não representa necessariamente o estado mais recente.

---

### 4.2. Balanceamento de equipes

Separar goleiros e distribuir jogadores de linha, ordenados por nota, em serpentina (`A → B → C → C → B → A`). É uma heurística: não garante equilíbrio ótimo, cobertura de todas as posições ou tamanhos adequados em qualquer configuração.

O exemplo Dart da seção 6 gera uma prévia. Publicar a escalação é uma ação administrativa no backend, usando participantes e notas canônicos e conferindo `versaoElenco`. Registrar entrada, resultado e versão do algoritmo. Calcular o desempate aleatório antes da ordenação; nunca gerar novo sorteio dentro do comparador.

Antes da publicação, validar tamanho dos times, número de participantes e política para falta/excesso de goleiros. Revezamento de goleiros e reservas devem ser definidos antes da Sprint 3. Não aceitar uma escalação arbitrária enviada pelo cliente como resultado oficial.

### 4.3. Súmula, sincronização e finalização

* **Estados:** `aberta → em_andamento → finalizada`. Início e finalização são operações administrativas online. Bloquear novas confirmações após o início; reabertura/correção exige fluxo próprio auditado, fora do MVP inicial.
* **Responsável:** um membro ativo designado para a súmula, com uma sessão vigente (`sessaoSumulaId`). Trocar responsável exige conexão, nova sessão e resolução explícita das pendências antigas.
* **Persistência:** salvar cada evento e o estado do cronômetro no banco local antes de atualizar a interface. Restaurar a sessão após fechamento/reinício. O tempo local não comprova autorização ou prioridade.
* **Fila:** cada evento tem `eventId` persistente e estado `pendente`, `aceito`, `rejeitado` ou `conflito`. O servidor atribui `autorUid` e `recebidoEm` e valida sessão, participante, formato e estado da partida. Lotes informam a `versaoBase` conhecida; aceitar eventos novos exige comparar e incrementar `versaoSumula` atomicamente. Divergências retornam conflito para reconciliação, sem sobrescrita silenciosa; eventos já aceitos são reconhecidos antes de aplicar essa verificação aos eventos novos.
* **Idempotência:** evento aceito com o mesmo ID e conteúdo retorna o recibo sem novo efeito. Reutilização do ID com conteúdo diferente é rejeitada. Novos eventos de sessão antiga ou partida encerrada não sobrescrevem o resultado.
* **Revogação:** revalidar permissões na sincronização. Registros de alguém removido ou substituído enquanto offline ficam preservados localmente para resolução, sem publicação automática.
* **Encerramento:** finalizar exige o lote final confirmado da sessão vigente e ausência de conflitos conhecidos. Offline, exibir encerramento local pendente; somente o backend torna o resultado oficial.
* **Ranking:** calcular placar e totais pelos eventos aceitos. Aplicar o fechamento uma única vez, inclusive com repetição da requisição. Não confiar em somas enviadas pelo celular.

O cache do Firestore auxilia consultas, mas não substitui esse protocolo. Transações do cliente falham offline e sobrescritas no mesmo documento podem perder alterações concorrentes.

### 4.4. Grupos, convites e administração

Criar grupo e seu vínculo de proprietário de forma atômica. Somente o proprietário transfere a propriedade ou promove/rebaixa administradores; não permitir remover o último proprietário. Administradores gerenciam partidas, notas e integrantes comuns dentro do próprio grupo.

Convites usam 32 bytes aleatórios, codificação base64url e hash SHA-256 como ID armazenado. Nesta etapa são de uso único, válidos por 24 horas. Criar um novo revoga o anterior, e a revogação explícita é idempotente. O backend revalida o emissor como responsável ativo, consome o convite e cria o vínculo de `jogador` na mesma transação. Repetir a entrada de um membro já ativo não consome outro uso. Convite não reativa vínculo inativo; conhecer o ID do grupo não concede acesso.

A criação usa `operationId`: repetir a mesma solicitação retorna o grupo atual, sem duplicar; reutilizar o ID com conteúdo diferente falha. Grupo, proprietário, índice privado, recibo e auditoria são gravados juntos. O índice `users/{uid}/groups` não é fonte de autorização: `listarMeusGrupos` revalida cada vínculo canônico. Há limite de 50 vínculos por conta para limitar o trabalho das transações de perfil e grupos.

---

## 5. Estrutura de Pastas e Base Local

```text
lib/
├── core/
│   ├── config/          # Projeto, host e portas dos emuladores
│   ├── firebase/        # Inicialização dos SDKs e provider dos serviços
│   ├── theme/           # Cores, tipografia e temas
│   ├── utils/           # Formatadores
│   └── local/           # Banco local e fila persistente por conta
├── features/
│   ├── auth/            # Sessão (data, domain, presentation)
│   ├── groups/          # Grupos e convites (data, domain, presentation)
│   └── matches/
│       ├── data/        # Repositórios, consultas e chamadas às Functions
│       ├── domain/      # Entidades, casos de uso e prévia de times
│       └── presentation/# Telas e controllers/view models
└── main.dart

functions/src/           # Autorização, vagas, fila, súmula, ranking e convites
firestore.rules          # Acesso direto do cliente e validação de campos
firestore.indexes.json   # Índices das consultas
tests/security/         # Testes de regras e operações no Emulator Suite
```

A base já contém `core/config`, `core/firebase`, tema e as três camadas em `auth`, `groups` e `matches`. Foram implementados formulários de login/cadastro, perfil, lista e criação de grupos, integrantes, geração/revogação de convites e entrada por código. As rotas privadas ficam em um Navigator por conta, descartado na troca de sessão, e os providers de dados são separados por UID. `matches` agora inclui criação, listas em tempo real, confirmação, cancelamento e promoção da fila. `core/local`, notificações, equipes, súmula e ranking funcional continuam futuros. A autorização do backend não depende dos controllers Flutter.

### 5.1. Desenvolvimento com dados fictícios

Usar exclusivamente o projeto `demo-whereisfut` nesta base, sem credenciais ou recursos reais. Authentication (9099), Firestore (8080), Functions (5001) e painel (4000) escutam em `127.0.0.1`. O AVD acessa o host por `10.0.2.2`. A região `us-central1` é uma convenção local; a região de produção exige decisão antes da implantação.

Os scripts `npm run emulators:start`, `npm run emulators:seed` e `npm run test:backend` iniciam, populam e verificam os serviços. Pré-requisitos: Node 24.12+ na linha 24 e JDK 21 para a suíte, mantendo JDK 17 para o Android. Dados de teste usam endereços `.test`, dois grupos e identidades de proprietário, jogador, visitante e inativo. Consulte comandos completos e credenciais fictícias no [README](../README.md#preparar-o-backend-local).

As regras negam operações por padrão e isolam grupos por vínculo ativo. Perfil, grupos e membros só podem ser escritos pelas funções autorizadas. As callables são `salvarPerfil`, `criarGrupo`, `listarMeusGrupos`, `obterResumoGrupo`, `criarConvite`, `revogarConvite`, `entrarPorConvite`, `criarPartida`, `confirmarPresenca`, `cancelarPresenca` e `promoverEspera`. Todas exigem identidade e campos permitidos; as operações de grupo revalidam vínculo e papel quando aplicável.

O cache persistente Firestore está desativado. Consultas usam `Source.server`; streams incluem mudanças de metadados e só entregam snapshots confirmados pelo servidor, evitando exibir o cache da conta anterior. A leitura offline do escopo do MVP ainda não está implementada. Há 11 testes Flutter, 32 testes locais de regras/backend e um teste de integração Android aprovado que percorre cadastro/perfil de duas contas, criação do proprietário, convite, isolamento antes do ingresso, edição de perfil e descarte das páginas no logout. No Android, a segunda conta entrou na espera e viu sua promoção em tempo real após o cancelamento da primeira, depois cancelou a própria inscrição. Streams da conta sem vínculo não entregaram dados do cache anterior. A disputa simultânea pela última vaga, cotas, cancelamento e promoção estão cobertos no backend. Sorteio e súmula permanecem contratos futuros.

---

## 6. Exemplos e Contratos de Implementação

### 6.1. Prévia de Times (`lib/features/matches/domain/team_balancer.dart`)

Exemplo didático sem persistência. Corrige o comparador aleatório e valida a entrada; a publicação ainda exige todas as verificações da seção 4.2 no backend.

```dart
import 'dart:math';

enum Posicao { goleiro, fixo, ala, pivo }

class JogadorRacha {
  final String uid;
  final String nome;
  final Posicao posicao;
  final double nota; // Escala de 1.0 a 5.0

  JogadorRacha({
    required this.uid,
    required this.nome,
    required this.posicao,
    required this.nota,
  });
}

class TimeGerado {
  final String nomeTime;
  final List<JogadorRacha> jogadores;

  TimeGerado({required this.nomeTime, required this.jogadores});

  double get mediaForca {
    if (jogadores.isEmpty) return 0.0;
    final soma = jogadores.fold(0.0, (acc, j) => acc + j.nota);
    return double.parse((soma / jogadores.length).toStringAsFixed(2));
  }
}

class TeamBalancer {
  /// Gera uma prévia por serpentina; não garante equilíbrio ótimo.
  static List<TimeGerado> sortearTimes({
    required List<JogadorRacha> confirmados,
    required int quantidadeTimes,
    bool adicionarAleatoriedadeEmpate = true,
    Random? random,
  }) {
    if (quantidadeTimes < 2) {
      throw ArgumentError('É necessário pelo menos 2 times para o sorteio.');
    }

    if (confirmados.length < quantidadeTimes) {
      throw ArgumentError('É necessário pelo menos um jogador por time.');
    }
    if (confirmados.map((j) => j.uid).toSet().length != confirmados.length) {
      throw ArgumentError('A lista contém jogadores duplicados.');
    }
    if (confirmados.any((j) =>
        j.uid.isEmpty || !j.nota.isFinite || j.nota < 1 || j.nota > 5)) {
      throw ArgumentError('Jogadores precisam de UID e nota válida de 1 a 5.');
    }

    final gerador = random ?? Random();
    final desempates = <String, int>{
      for (final jogador in confirmados)
        jogador.uid: adicionarAleatoriedadeEmpate
            ? gerador.nextInt(1 << 31)
            : 0,
    };

    // 1. Separa goleiros dos jogadores de linha
    final goleiros = confirmados
        .where((j) => j.posicao == Posicao.goleiro)
        .toList();
    final linha = confirmados
        .where((j) => j.posicao != Posicao.goleiro)
        .toList();

    // 2. Usa chaves fixas por execução: o comparador permanece consistente.
    int compararJogadores(JogadorRacha a, JogadorRacha b) {
      final porNota = b.nota.compareTo(a.nota);
      if (porNota != 0) return porNota;
      final porDesempate = desempates[a.uid]!.compareTo(desempates[b.uid]!);
      if (porDesempate != 0) return porDesempate;
      return a.uid.compareTo(b.uid);
    }

    goleiros.sort(compararJogadores);
    linha.sort(compararJogadores);

    // 3. Inicializa os times
    final times = List.generate(
      quantidadeTimes,
      (index) => TimeGerado(
        nomeTime: 'Time ${String.fromCharCode(65 + index)}', // Time A, B, C...
        jogadores: [],
      ),
    );

    // 4. Distribui goleiros; falta/excesso exige uma política de revezamento.
    for (int i = 0; i < goleiros.length; i++) {
      times[i % quantidadeTimes].jogadores.add(goleiros[i]);
    }

    // 5. Distribui jogadores de linha usando Snake Draft (Serpentina)
    int timeAtual = 0;
    int direcao = 1; // 1 = indo (0 -> N-1), -1 = voltando (N-1 -> 0)

    for (final jogador in linha) {
      times[timeAtual].jogadores.add(jogador);

      timeAtual += direcao;

      // Inverte a direção ao atingir as pontas
      if (timeAtual >= quantidadeTimes) {
        timeAtual = quantidadeTimes - 1;
        direcao = -1;
      } else if (timeAtual < 0) {
        timeAtual = 0;
        direcao = 1;
      }
    }

    return times;
  }
}
```

### 6.2. Cliente de Confirmação de Presença

O Flutter chama uma função e não escreve diretamente em presenças ou contadores. O UID é obtido da autenticação no backend. A instância injetada usa a região configurada para as funções.

```dart
import 'package:cloud_functions/cloud_functions.dart';

enum StatusPresenca { confirmado, espera }

class MatchRepository {
  final FirebaseFunctions _functions;

  MatchRepository(this._functions);

  Future<StatusPresenca> confirmarPresenca({
    required String groupId,
    required String matchId,
    required String operationId,
  }) async {
    final resultado = await _functions.httpsCallable('confirmarPresenca').call({
      'groupId': groupId,
      'matchId': matchId,
      'operationId': operationId,
    });
    final dados = Map<String, dynamic>.from(resultado.data as Map);
    if (dados['status'] == 'confirmado') return StatusPresenca.confirmado;
    if (dados['status'] == 'espera') return StatusPresenca.espera;
    throw const FormatException('Resposta de presença inválida.');
  }
}
```

O controller mantém `operationId` nas tentativas da mesma ação, trata `FirebaseFunctionsException` e consulta a presença atual após a resposta. Um recibo repetido representa a operação original e não substitui a consulta ao estado atual.

### 6.3. Função de Confirmação

Resumo do contrato implementado em `functions/src/matches.js`, ainda restrito aos emuladores locais:

```text
exigir autenticação, ambiente local e campos permitidos
executar transação:
  verificar vínculo ativo e grupo canônico antes de revelar recibos
  se recibo existe: conferir autor, tipo e hash e retornar o resultado
  exigir partida aberta, contadores de ordem/versão e capacidade válidos
  ler inscrições ativas e seus vínculos antes de qualquer escrita
  cancelar inscrições de inativos e recalcular ocupação canônica
  se não inscrito: obter categoria do membro e atribuir proximaOrdem
  preencher vagas por categoria em ordemEntrada, sem ultrapassar cotas
  gravar mudanças de presença, contadores, ordem, versão e recibo juntos
  atribuir timestamps pelo servidor e registrar auditoria
retornar resultado da operação
```

App Check está desativado somente no ambiente local. Limites por frequência de requisições permanecem pendentes antes da produção. Cancelamento e promoção seguem o mesmo princípio e leem a fila elegível dentro da transação. Transações podem ser repetidas: notificações e outros efeitos externos ocorrem após o commit por processamento idempotente, nunca dentro do callback transacional.

---

## 7. Cronograma do MVP

* **Sprint 1:** Flutter/Firebase, autenticação, perfil privado, papéis, regras com negação por padrão, estrutura das Functions e testes de isolamento. Preparar App Check e separar desenvolvimento de produção.
* **Sprint 2:** Grupos, convites e partidas; confirmação/cancelamento com cotas, promoção automática e idempotência. Validar concorrência, autorização e remoção de integrantes.
* **Sprint 3:** Prévia e publicação de times, avaliação por grupo, política de goleiros/reservas e compartilhamento revisável no WhatsApp. Testar desempates e alteração concorrente do elenco.
* **Sprint 4:** Súmula com responsável único, cronômetro persistente, fila offline, sincronização validada, fechamento idempotente e ranking. Concluir exportação/exclusão, auditoria e monitoramento antes da disponibilização a usuários reais.

---

## 8. Critérios de Aceite e Pendências

### 8.1. Verificações na implementação

* Negar acesso sem login ou de outro grupo, mesmo com IDs conhecidos.
* Negar autopromoção, edição da nota oficial e gravação direta de presenças/totais.
* Disputar a última vaga e verificar cotas de linha e goleiro sem excedentes.
* Repetir confirmação/cancelamento sem efeitos adicionais; promover o próximo elegível da categoria.
* Rejeitar confirmação após início e publicação com `versaoElenco` desatualizada.
* Verificar comparador consistente, ausência de duplicatas, conservação dos jogadores e limites da heurística.
* Restaurar cronômetro e eventos após reinício; sincronizar sem duplicação após perda da resposta.
* Rejeitar novos eventos de membro removido, sessão antiga ou partida finalizada, preservando conflitos locais.
* Repetir o fechamento e verificar que o ranking não é duplicado.
* Validar exportação/exclusão de perfil, vínculos, tokens, cópias compartilhadas e referências pessoais conforme a política.

### 8.2. Decisões ainda necessárias

Riverpod e Firebase foram escolhidos para estado e backend. O login por e-mail existe somente no ambiente fictício; definir provedores de produção, banco local e região dos serviços antes da implementação correspondente. Definir composição dos times, goleiros, reservas e apresentação do ranking antes da Sprint 3. Fixar retenção de eventos, recibos, auditoria e dados pessoais antes da publicação, mantendo a janela de retries compatível com a retenção dos recibos.

Este documento reúne entregas locais e contratos futuros. O estado implementado e as verificações executadas estão na seção 5.1 e no README. Presença e espera têm implementação e testes locais. Sorteio e súmula continuam didáticos e precisam de implementação e testes antes do uso em produção.

---

## 9. Referências Técnicas

* [Arquitetura de aplicações Flutter](https://docs.flutter.dev/app-architecture).
* [Configuração do Firebase para Flutter](https://firebase.google.com/docs/flutter/setup) e [autenticação por e-mail/senha](https://firebase.google.com/docs/auth/flutter/password-auth).
* [Cloud Functions callable](https://firebase.google.com/docs/functions/callable) e [pacote cloud_functions](https://pub.dev/packages/cloud_functions).
* [Transações do Firestore](https://firebase.google.com/docs/firestore/manage-data/transactions) e [persistência offline](https://firebase.google.com/docs/firestore/manage-data/enable-offline).
* [Condições das Security Rules](https://firebase.google.com/docs/firestore/security/rules-conditions), [controle de campos](https://firebase.google.com/docs/firestore/security/rules-fields) e [testes de regras](https://firebase.google.com/docs/rules/unit-tests).
* [Fusos IANA com timezone](https://pub.dev/packages/timezone).
* [App Check para Flutter](https://firebase.google.com/docs/app-check/flutter/default-providers).
* [Arquitetura de segurança do projeto](arquitetura_de_seguranca.md).
