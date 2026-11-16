# WhereIsFut — Arquitetura de Segurança da Informação e Proteção de Dados

Documento complementar ao [planejamento técnico](plano_tecnico_app.md) do **WhereIsFut**, aplicativo organizador de rachas e peladas desenvolvido em Flutter.

**Revisão:** 16/11/2026. **Estado:** arquitetura do MVP com uma base local implementada e testada para cadastro/login, perfil privado, criação atômica de grupo/proprietário, convites, presenças, espera e isolamento por grupo. Equipes, súmula, ranking e configuração de produção continuam pendentes; não houve validação em produção. A base mobile e as instruções de execução estão no [README](../README.md). Os riscos descritos são lacunas de projeto, não vulnerabilidades comprovadas em uma aplicação implantada.

---

## 1. Escopo, Ativos e Fronteiras de Confiança

A arquitetura de referência do MVP usa Flutter, Firebase Authentication, Firestore, Cloud Functions callable, Cloud Messaging e App Check. Defesa em profundidade significa controles complementares de identidade, autorização, integridade dos dados, proteção local e operação.

**Ativos:** contas, vínculos com grupos, papéis administrativos, locais/horários, presenças, fila, notas, escalações, súmula, ranking, tokens de notificação e registros de auditoria.

**Ameaças consideradas:** usuário sem login; usuário autenticado de outro grupo; integrante tentando alterar privilégios ou estatísticas; abuso automatizado; aparelho com dados locais alterados; reenvio de requisições e edições concorrentes durante períodos offline.

O aplicativo, seus parâmetros, relógio e armazenamento local não são fontes de autoridade. O backend verifica cada operação. Conhecer um ID, abrir um convite ou visualizar um botão não concede permissão.

```text
Flutter ── dados permitidos ─────> Security Rules ──> Firestore
Flutter ── operações críticas ───> Cloud Functions ─> Firestore via Admin SDK
Flutter ── sem conexão ──────────> fila local pendente de validação
```

Security Rules protegem o acesso direto do cliente. Funções com Admin SDK fazem autorização própria porque esse acesso não passa pelas regras do Firestore. Authentication comprova identidade; a autorização determina o que ela pode fazer. [Condições das regras](https://firebase.google.com/docs/firestore/security/rules-conditions).

---

### 1.1. Controles presentes na base de desenvolvimento

* Projeto fixo `demo-whereisfut`, sem projeto real, conta de serviço ou configuração de produção. Scripts recusam alias/projeto divergente e endpoints administrativos fora do loopback. Os SDKs Flutter usam a mesma aplicação Firebase demonstrativa por injeção no Riverpod.
* Authentication, Firestore, Functions e painel escutam somente em `127.0.0.1`. O app aceita somente hosts locais conhecidos. HTTP sem TLS é liberado apenas no manifesto Android de debug; o manifesto de release não recebe essa exceção.
* `firestore.rules` nega por padrão, exige vínculo ativo para ler dados do grupo, restringe leituras de perfil ao titular e nega todas as escritas diretas em perfil, índice, grupo e vínculos. A validação de campos/tamanhos/posições e os timestamps ficam nas callables. Papéis, notas, presenças, resultados e ranking não podem ser escritos diretamente pelo cliente, inclusive proprietário.
* As callables usam o UID autenticado e rejeitam atributos inesperados. `salvarPerfil` valida e propaga dados permitidos, `criarGrupo` grava proprietário e grupo juntos, e as operações de convite verificam papel/vínculo ativo. O consumo é transacional, com uso único, validade de 24 horas e hash do código armazenado. As operações de partida e presença validam capacidade, categoria canônica e estado. Todas recusam execução fora do cenário local; súmula e ranking continuam futuros.
* O índice privado de grupos não concede permissão. Leituras via Admin SDK conferem o vínculo canônico atual; a geração de outro convite revoga o anterior e um emissor removido/rebaixado não mantém a capacidade de conceder acesso por códigos antigos.
* A persistência em disco do Firestore está desativada. Os repositórios consultam o servidor e filtram snapshots de cache nos streams. Isso impede reutilizar dados da conta anterior antes de uma resposta autorizada do servidor. O SDK Auth mantém a sessão; não há armazenamento manual de senha ou token. Rotas privadas e estado dos convites são descartados ao trocar de usuário; os providers de perfil/grupos são separados por UID e têm descarte automático.
* Os dados fictícios e sua senha compartilhada são exclusivos do Emulator Suite. Os endpoints dos emuladores não oferecem as garantias de segurança de produção; manter o acesso local e nunca inserir dados reais. Caches, logs, dependências e dados exportados são ignorados pelo Git.

11 testes Flutter verificam configuração, sessão, formulários, criação, fila, fuso horário e descarte de páginas privadas; 32 testes de regras/backend passaram nos emuladores. Cobrem anônimo, titular, membro ativo, integrante inativo, proprietário e visitante de outro grupo, além de payloads inválidos e escritas proibidas. O teste Android também passou com duas contas novas, edição de perfil, criação do proprietário, geração/consumo de convite, bloqueio de leitura antes da entrada e descarte das páginas no logout. No Android, uma segunda conta entrou na espera e acompanhou a promoção após o cancelamento da primeira; streams sem vínculo não expuseram o cache anterior. A disputa simultânea pela última vaga passou em três rodadas, sempre com uma confirmação e uma espera. A matriz a seguir continua sendo a política alvo. Perfil, grupos, convites, criação de partida e operações de presença/espera estão implementados. Alterações de papéis, remoção/reativação de integrantes, início/finalização e súmula seguem sem interface nesta base.

Os scripts limitam a JVM a 512 MB de heap e não alteram a configuração Java do Android. A auditoria de dependências de execução das Functions não apresentou alertas em 16/11/2026. Persistem 13 alertas moderados na cadeia de dependências de desenvolvimento da CLI Firebase; acompanhar atualizações, preservando o isolamento local. Ver os comandos no [README](../README.md#preparar-o-backend-local).

---

## 2. Papéis e Matriz de Permissões

O vínculo `groups/{groupId}/members/{uid}` contém `papel` e `ativo` e é a fonte canônica de autorização. Não manter uma segunda lista `adminIds` como fonte independente. Os papéis são locais ao grupo, nunca um privilégio global obtido no perfil do jogador.

| Operação | Política do MVP |
| --- | --- |
| Ler/editar perfil privado | Apenas o titular; escrita limitada aos campos de perfil permitidos |
| Consultar grupo, integrantes, partidas e ranking | Apenas membros ativos daquele grupo |
| Entrar por convite | Usuário autenticado; backend valida e consome convite; entrada como `jogador` |
| Confirmar/cancelar presença | Membro ativo, sobre si próprio, por função e enquanto a partida está aberta |
| Alterar presença de terceiro | Somente operação administrativa específica, se implementada, com auditoria |
| Criar/configurar/iniciar/finalizar partida | Proprietário ou administrador ativo; validar transições e pendências da súmula |
| Atribuir nota e posição no grupo | Proprietário ou administrador; nota de 1 a 5, alteração auditada |
| Publicar escalação | Proprietário ou administrador; backend valida elenco, notas e versão |
| Registrar eventos da súmula | Somente o responsável ativo da sessão vigente; ser administrador não dispensa essa designação |
| Remover integrante comum e gerir convites | Proprietário ou administrador, dentro do próprio grupo |
| Promover/rebaixar administrador ou transferir propriedade | Somente proprietário; impedir remoção do último proprietário |
| Alterar contadores, ranking, recibos e auditoria | Somente backend, após validação da operação de origem |

A criação do grupo e do primeiro proprietário é atômica na base local, junto do índice privado, recibo idempotente e auditoria. Mudanças de papel ou remoção exigem autenticação, autorização atual e auditoria. Revogar vínculo bloqueia novas operações no servidor, mas não apaga cópias já armazenadas em dispositivos offline.

---

## 3. Presenças e Integridade das Regras de Negócio

### 3.1. Identidade e validação de entrada

A função `confirmarPresenca` recebe `groupId`, `matchId` e `operationId`. A identidade vem do contexto autenticado; não aceitar `uid`, nome, nota ou privilégio fornecido pelo cliente como prova de autoridade.

O backend verifica vínculo ativo, partida aberta, configuração de capacidade e categoria do jogador nos dados canônicos. Validar tipos, campos permitidos, tamanhos, enumerações e intervalos. Rejeitar atributos inesperados em vez de gravar o objeto recebido integralmente.

### 3.2. Transações, cotas e fila

A implementação local executa confirmação, cancelamento e promoção em transações. Uma transação resolve a disputa pela última vaga; ela não cria, por si só, uma política de autorização. O código anterior que escrevia arrays de confirmados/espera pelo cliente é substituído pelo contrato de função do planejamento técnico.

* Usar `attendance/{uid}` para uma presença por jogador.
* `limiteJogadores` é um inteiro positivo e inclui goleiros; `limiteGoleiros` é um inteiro entre zero e esse total e reserva essa cota. A cota de linha é a diferença e não se converte automaticamente.
* Atualizar presença, contadores, `proximaOrdem` e `versaoElenco` juntos.
* Atribuir ordem no servidor e promover o primeiro membro ativo elegível da categoria quando houver cancelamento.
* Não permitir que o celular escolha horário de prioridade, posição na fila, capacidade ou registros de terceiros.
* Cancelar e se reinscrever gera nova ordem. Remoção de membro exige tratar inscrições futuras e vagas liberadas.

As leituras necessárias, inclusive da fila elegível, precedem as escritas na transação. Efeitos externos, como notificações, ficam após o commit e precisam tolerar repetição. [Transações do Firestore](https://firebase.google.com/docs/firestore/manage-data/transactions).

A operação administrativa `promoverEspera` exige responsável ativo, vaga livre e fila elegível, sem aceitar um integrante escolhido pelo cliente. Leituras, cancelamento de inativos, contadores, ordem e versão são consistentes na mesma transação. Os limites locais são 100 vagas e 200 inscrições ativas por partida.

### 3.3. Idempotência

O recibo em `matches/{matchId}/operations` usa um ID derivado de autor/identificador e vincula tipo, hash da solicitação e resultado. Repetir o mesmo conteúdo retorna o recibo sem repetir efeitos; o mesmo ID com conteúdo diferente é rejeitado. Conferir a permissão atual antes de revelar recibos.

O fechamento não pode somar o ranking duas vezes. Definir retenção dos recibos junto à janela máxima de retries; pedidos antigos não podem virar ações novas depois da expiração silenciosa do controle de duplicidade.

---

## 4. Política de Acesso Direto ao Firestore

Começar com negação por padrão e liberar apenas caminhos/operações necessários. Não usar uma regra geral que permita todo o banco a qualquer usuário autenticado. [Orientações de segurança do Firebase](https://firebase.google.com/support/guides/security-checklist).

* `users/{uid}`: leitura privada do titular e escrita direta negada. `salvarPerfil` aceita somente nome, apelido e posição preferida; metadados são atribuídos no servidor. Ela não permite modificar papéis, nota ou posição oficial nos vínculos.
* `users/{uid}/groups`: leitura apenas do titular e escrita exclusiva do backend; não usar o índice como prova de participação. `users/{uid}/operations` e `groups/{groupId}/private/inviteState` não têm acesso direto pelo cliente.
* `users/{uid}/devices`: registro de tokens por função validada; titular pode consultar/remover seus dispositivos pelo fluxo autorizado. Tokens não ficam no perfil compartilhado.
* Grupo, membros, partidas, presenças, eventos e ranking: leitura conforme vínculo ativo; escritas de negócio somente pelas funções.
* Convites e recibos de operações: sem leitura/escrita direta pelo cliente; acesso por funções autorizadas.
* Auditoria: gravação exclusiva do backend e leitura administrativa restrita.
* Queries: devem respeitar as regras e o escopo do grupo. Regras não filtram automaticamente documentos proibidos de uma consulta ampla.

Campos privados e compartilhados ficam em documentos separados: integrantes leem `members` do grupo, não o perfil privado de `users`. Firestore não oferece ocultação de campos na leitura de um mesmo documento pelas regras; para escrita, usar lista explícita de campos permitidos. [Controle de campos](https://firebase.google.com/docs/firestore/security/rules-fields).

Regras e funções são controles diferentes: testar ambos. Uma função privilegiada vulnerável não é corrigida por negar escrita direta no Firestore.

---

## 5. Súmula Offline e Sincronização

### 5.1. Registro local

Persistir cada evento antes de atualizar a interface. O registro local inclui `eventId`, partida, `sessaoSumulaId`, tipo, jogador, assistência opcional, tempo decorrido e estado de envio. Manter também a versão conhecida para informar `versaoBase` no envio dos lotes. Separar dados por conta e por partida; não atribuir eventos pendentes de uma conta a outra após troca de usuário.

O cronômetro deve ser restaurável após fechamento/reinício. Horários e tempo decorrido do dispositivo servem à experiência local, não como prova de permissão ou de ordem de chegada ao servidor.

### 5.2. Aceitação pelo servidor

Ao reconectar, revalidar autenticação, vínculo ativo, responsável designado, sessão vigente, jogadores envolvidos, formato e estado da partida. Atribuir `autorUid` e `recebidoEm` no backend.

* Mesmo `eventId` e conteúdo já aceito: devolver recibo, sem novo gol.
* Mesmo `eventId` e conteúdo diferente: rejeitar como conflito.
* Lotes com eventos novos: comparar `versaoBase` e incrementar `versaoSumula` atomicamente. Versão divergente exige reconciliação, sem sobrescrever silenciosamente o trabalho de outro aparelho. Reconhecer eventos já aceitos antes da verificação de versão dos novos eventos.
* Evento novo de sessão antiga, membro removido ou partida finalizada: rejeitar sem sobrescrever resultado; manter pendência local visível para resolução.
* Troca de responsável: somente online, com nova sessão e tratamento das pendências anteriores.
* Finalização: exigir lote final confirmado da sessão vigente e conflitos resolvidos. Encerramento offline é local e pendente até confirmação do backend.

No MVP há um responsável por súmula. Correções devem referenciar o evento original e ser auditadas; não permitir reescrita silenciosa de totais. Reabertura de partida finalizada fica fora do fluxo inicial.

Cache e sincronização automáticos não garantem essa semântica. Sobrescritas concorrentes no mesmo documento podem perder dados; manter eventos identificados e validação explícita. [Persistência offline do Firestore](https://firebase.google.com/docs/firestore/manage-data/enable-offline).

---

## 6. Segurança no Aplicativo Mobile

### 6.1. Credenciais, cache e troca de conta

Manter a sessão no SDK oficial, sem duplicar senhas/tokens em SharedPreferences. Se forem necessários outros segredos locais, avaliar `flutter_secure_storage`, com os mecanismos de proteção da plataforma. Proteção por hardware depende do dispositivo e da configuração; não é garantia universal nem torna seguro um aparelho comprometido.

SharedPreferences guarda somente preferências não sensíveis. A súmula usa banco local estruturado. Definir limpeza de cache, política de backups do aparelho e tratamento de dados pendentes no logout, preservando-os somente no escopo da conta original até envio ou descarte explícito. Remover acesso na nuvem não elimina dados previamente baixados por outro aparelho.

### 6.2. Transporte e pinning

Usar HTTPS e validação normal de certificados; não aceitar qualquer certificado nem desabilitar verificações TLS para resolver falhas de desenvolvimento. Conferir as garantias efetivas de cada serviço e plataforma, sem prometer TLS 1.3 ou AES-256 em todo componente e banco local.

Certificate pinning não é requisito do MVP Firebase. Considerá-lo apenas para endpoints próprios, com análise de ameaça, rotação e recuperação de certificados. Configurar um interceptor no Dio não protege automaticamente conexões feitas pelos SDKs Firebase.

### 6.3. Ofuscação e ambiente adulterado

Ofuscação dificulta a leitura dos símbolos, mas não criptografa recursos ou protege segredos embutidos. Pode ser usada no release, preservando os símbolos para diagnóstico:

```bash
flutter build apk --release --obfuscate --split-debug-info=build/app/outputs/symbols
```

A segurança não depende de esconder endpoints ou regras de negócio no binário. Detecção de root/jailbreak é um sinal complementar, sujeito a contorno; bloqueio obrigatório não faz parte do MVP. [Limitações da ofuscação Flutter](https://docs.flutter.dev/deployment/obfuscate).

---

## 7. App Check, Abuso e Custos

Ativar App Check para os serviços usados que ofereçam suporte e exigir sua validação nas callables de produção. Usar Play Integrity no Android e App Attest quando compatível com os dispositivos Apple, com estratégia de compatibilidade documentada. Provedores/tokens de debug são exclusivos de desenvolvimento.

App Check complementa identidade e autorização e reduz alguns vetores de abuso; não garante ausência de bots ou DDoS. [App Check](https://firebase.google.com/docs/app-check), [configuração Flutter](https://firebase.google.com/docs/app-check/flutter/default-providers) e [enforcement nas funções](https://firebase.google.com/docs/app-check/cloud-functions).

Para operações críticas, limitar frequência no backend por usuário e operação, usando controles atômicos e tempo do servidor. IP pode ser um sinal adicional; um limite por IP sozinho pode afetar vários jogadores na mesma rede da quadra. Não tratar um limite implementado na interface como controle de segurança.

Configurar limites de instâncias/concorrência das funções, limitar lotes e tamanhos de entrada, evitar listeners e consultas amplos e monitorar falhas, tráfego e consumo. Limites de escala não substituem limites por usuário. Alertas de orçamento notificam; não presumir que interrompem todos os serviços automaticamente. [Gestão das funções](https://firebase.google.com/docs/functions/manage-functions).

---

## 8. Convites, Compartilhamento e Notificações

* Gerar convites com aleatoriedade criptograficamente segura, armazenar hash do token e definir validade, revogação e número máximo de usos. Consumir convite e criar vínculo de forma atômica e idempotente.
* O token permite solicitar entrada como jogador, não escolher papel administrativo. Não usar apenas `groupId` como credencial.
* Evitar registrar tokens de convite em logs, analytics ou mensagens de erro. Conhecer um link não permite consultar dados privados do grupo antes da entrada autorizada.
* Exibir prévia antes de compartilhar listas/escalações. Evitar e-mails, tokens e detalhes privados; conteúdo enviado para WhatsApp sai do controle de acesso do aplicativo.
* Registrar tokens de dispositivos no escopo do titular por função; enviar notificações somente pelo backend após validar destinatários e vínculo. Remover inscrições/tokens inválidos e impedir manutenção de acesso por tópicos após saída do grupo.
* Evitar dados pessoais desnecessários em notificações, que podem aparecer na tela bloqueada.

---

## 9. Privacidade e Ciclo de Vida dos Dados

Coletar dados proporcionais à finalidade: identificação/perfil do jogador, autenticação e informações necessárias à organização. Não coletar CPF, RG ou localização contínua para o fluxo proposto. E-mail da autenticação não precisa ser exposto aos colegas.

Documentar finalidade, base legal aplicável, controlador, contato, compartilhamentos e retenção. Implementar acesso/correção e os fluxos aplicáveis de exportação e exclusão, considerando as hipóteses legais de conservação. A arquitetura é um conjunto de requisitos, não uma certificação de conformidade com a LGPD. [Direitos dos titulares — ANPD](https://www.gov.br/anpd/pt-br/assuntos/titular-de-dados-1/direito-dos-titulares), [LGPD — texto atualizado](https://www2.camara.leg.br/legin/fed/lei/2018/lei-13709-14-agosto-2018-787077-normaatualizada-pl.html).

Excluir a conta no Authentication, isoladamente, não é um fluxo completo de eliminação dos dados da aplicação. O processo deve:

1. Confirmar a identidade, tratar transferência de propriedade e bloquear novas operações da conta em exclusão.
2. Remover dados privados, dispositivos, convites pessoais e arquivos, se existirem.
3. Remover/anonimizar vínculos, nomes/fotos copiados e referências pessoais em presenças, súmula e auditoria, conforme a política aplicável. Pseudonimizar um UID, sozinho, não garante anonimização.
4. Tratar exportações, backups e retenções documentadas e informar eventuais limites de exclusão de cópias compartilhadas fora do app.
5. Executar e acompanhar o trabalho no backend de forma idempotente, com tratamento de falhas e confirmação do resultado ao usuário.

Extensões de exclusão podem ajudar em caminhos configurados, mas não substituem o levantamento das cópias e referências do projeto. [Delete User Data](https://firebase.google.com/docs/extensions/official/delete-user-data).

---

## 10. Segredos, Auditoria e Operação

Chaves privadas de conta de serviço, credenciais administrativas e segredos de integrações ficam no ambiente do servidor, fora do aplicativo e do repositório. Usar identidades de serviço com menor privilégio e acesso administrativo restrito.

As configurações/chaves de cliente destinadas aos serviços Firebase identificam o projeto e não são uma senha do banco. Restringi-las às APIs pertinentes e proteger dados por autorização e App Check; não misturar chaves de outros serviços que exijam segredo. [Chaves Firebase](https://firebase.google.com/docs/projects/api-keys).

Registrar no backend autor, grupo, partida, ação, data do servidor, operação e alteração administrativa relevante. Auditar papéis, notas, remoções, escalações, troca de responsável e fechamento. Não registrar tokens, senhas ou payloads pessoais completos sem necessidade.

Separar ambientes de desenvolvimento e produção; versionar regras, índices e funções; executar testes antes do deploy; definir retenção e acesso aos logs. Preparar backup/restauração conforme a necessidade dos dados e um procedimento para revogar credenciais, bloquear operações abusivas e investigar incidentes.

---

## 11. Controles Condicionais Fora da Arquitetura do MVP

### 11.1. VPS e APIs próprias

Firebase gerenciado não exige manter SSH, UFW ou Fail2ban para este aplicativo. Se houver servidor próprio no futuro, revisar a arquitetura e acrescentar atualizações do sistema, autenticação SSH por chave, bloqueio de login root/senha conforme a política, firewall com exposição mínima, acesso administrativo por VPN/IP restrito e monitoramento de tentativas. Alterar a porta SSH não substitui esses controles.

Proxy, WAF e proteção de borda são opções para endpoints próprios compatíveis. Não presumir que Cloudflare protege chamadas diretas feitas pelos SDKs aos serviços Firebase; caminhos que não atravessam o proxy precisam de proteção própria.

### 11.2. Alternativa Supabase

Uma migração exigiria políticas RLS no PostgreSQL, autorização equivalente por grupo e implementação própria dos fluxos transacionais e offline descritos. Os exemplos de Firestore Rules não são políticas SQL intercambiáveis. [Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security).

---

## 12. Prioridades, Testes e Aceite

| Prioridade | Controle | Entrega prevista |
| --- | --- | --- |
| Alta | Autenticação, isolamento por grupo, papéis, regras por padrão restritivas e testes de negação | Sprint 1 |
| Alta | UID do token, cotas, fila, transações e idempotência de presença | Sprint 2 |
| Alta | Convites restritos e proteção contra autopromoção | Sprints 1–2 |
| Alta | Nota por grupo, publicação autorizada e versão do elenco | Sprint 3 |
| Alta | Responsável único, eventos identificados, revogação na sincronização e fechamento único | Sprint 4 |
| Média | Cache por conta, ciclo de vida dos dados, auditoria e limites contra abuso | Transversal; concluir antes de disponibilizar |
| Condicional | Pinning, bloqueio por root/jailbreak, VPS e WAF próprio | Somente após necessidade demonstrada |

Testar com identidades sem login, titular, membro, administrador e integrante de outro grupo. Incluir:

* Tentativas de leitura por IDs conhecidos e queries incompatíveis com o escopo do grupo.
* Escrita direta em campos protegidos, nota, papel, presença, resultado, ranking e recibos.
* Confirmação em nome de terceiro, limite de goleiros e disputa pela última vaga.
* Cancelamento repetido, promoção por categoria, membro removido e última propriedade protegida.
* Convite expirado/revogado, consumo concorrente, repetido e acima do limite de usos.
* Comparador de sorteio consistente e publicação com elenco alterado.
* Reconexão após reinício, reenvio do mesmo evento, payload divergente e dois aparelhos.
* Revogação/troca de responsável durante o offline e envio para partida finalizada.
* Repetição do fechamento sem dupla contagem e falhas parciais no fluxo de exclusão.
* Troca de conta sem vazamento de cache ou envio de pendências sob a identidade errada.

Validar Security Rules no Emulator Suite e testar as funções separadamente, incluindo a autorização do Admin SDK. Testes locais não substituem verificar enforcement e configuração no ambiente real antes da publicação. [Testes de regras](https://firebase.google.com/docs/rules/unit-tests).

**Pendências:** configuração de login/recuperação/verificação para produção; armazenamento local; limites por operação; retenção de eventos/recibos/auditoria; tratamento de backups; políticas de exportação/exclusão e regras finais de goleiros/reservas. Manter essas decisões sincronizadas com o planejamento técnico.

Mesmo um responsável autorizado pode registrar um lance incorreto. O aplicativo garante controles de acesso e rastreabilidade; a veracidade esportiva depende também de conferência pelos organizadores. Somente os controles identificados na seção 1.1 têm implementação e evidência de testes locais nesta etapa. Os demais precisam de implementação e validação antes de serem tratados como garantias do aplicativo.
