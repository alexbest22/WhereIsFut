# Arquitetura de segurança do WhereIsFut

**Revisão: 18/11/2026. Firebase Spark, esquema 2.** Complementa o [plano técnico](plano_tecnico_app.md). As regras e o cliente foram redesenhados para não depender de Cloud Functions. Esta revisão descreve o MVP e suas limitações; não certifica prontidão para usuários reais.

## Fronteira de confiança

Flutter é um cliente não confiável: formulários e repositórios podem ser alterados por um atacante. Authentication fornece a identidade; Firestore Security Rules valida cada leitura/escrita, inclusive transações. IDs, papéis, categoria, ordem, contadores e timestamps propostos não são aceitos sem verificação.

Não há Admin SDK nem credencial privilegiada no app, e não há serviço próprio executando na nuvem. Admin SDK existe no seed local, com projeto/hosts verificados, na limpeza de cadastros não confirmados e no backup do Firestore. Credenciais da CLI não entram no Git nem no APK.

A limpeza roda no GitHub Actions a cada dois dias, fora do Firebase, com uma conta de serviço dedicada cuja chave fica somente no segredo `FIREBASE_CLEANUP_SERVICE_ACCOUNT` do repositório. Os papéis concedidos são o mínimo necessário: administrar o Authentication (listar/excluir usuários) e ler o Firestore (conferir se a conta tem dados). A chave não deve ser copiada para o projeto, o APK ou máquinas de teste; revogue-a no Google Cloud se houver suspeita de exposição.

O backup semanal do Firestore também roda no GitHub Actions, com outra conta de serviço, somente leitura (`roles/datastore.viewer`), no segredo `FIREBASE_BACKUP_SERVICE_ACCOUNT`. O arquivo fica como artefato privado por 14 dias e contém dados pessoais (nomes, fotos, estatísticas); as contas do Authentication não entram. A restauração usa o Admin SDK, ignora as regras e, por padrão, só cria documentos ausentes; no projeto online exige confirmação explícita e uma credencial com escrita, que não fica no repositório. Detalhes em [backup do Firestore](backup_firestore.md).

## Ambientes

- Local padrão: `demo-whereisfut`, endpoints apenas em loopback, dados fictícios. Acesso Android por `10.0.2.2`. HTTP em texto claro permitido somente no manifesto de debug.
- Online explícito: `where-is-fut`, Authentication e Firestore Standard no Spark. Banco `(default)` em `southamerica-east1`, com proteção contra exclusão. O projeto precisa ser selecionado explicitamente no build/deploy.
- `firebase.json` não inclui Functions. O alias padrão continua demo; o script de publicação aponta somente ao Firestore do projeto online.
- Configuração pública do SDK fica em arquivo local ignorado pelo Git. Nenhuma conta de serviço é necessária no celular.

## Matriz de acesso implementada

| Recurso | Leitura | Escrita |
| --- | --- | --- |
| Perfil privado | Apenas titular, GET | Titular; atributos iniciais protegidos e vínculos validados |
| Foto privada | Apenas titular, GET; listagem proibida | Titular, JPEG limitado a 64 KiB; substituição/exclusão permitidas |
| Grupo | Integrante ativo | Criação atômica com proprietário; edição/exclusão bloqueadas |
| Vínculo | Próprio GET ou integrantes ativos do grupo | Criação vinculada ao grupo/convite; titular sincroniza nome/foto; responsável calibra `forcaSorteio`; proprietário alterna jogador/administrador; desativação pelo proprietário ou, para jogadores comuns, por administrador; exclusão proibida |
| Estado privado de convite | Responsáveis ativos | Troca validada com revogação do anterior |
| Convite por hash | GET autenticado por capacidade conhecida; listagem proibida | Emissão/revogação por responsável ou consumo atômico com novo vínculo |
| Partida/elenco | Integrantes ativos | Criação por responsável; presença validada, publicação de sorteio e ciclo de vida/súmula próprios |
| Recibo de presença | Próprio autor com vínculo ativo; listagem proibida | Criação junto da transição; atualização/exclusão proibidas |
| Recibo de criação | Titular | Criação junto do grupo/partida; imutável |
| XP e totais competitivos | GET autenticado por UID conhecido; listagem proibida | Inicialização própria em 60 ou aplicação validada de súmula |
| Recibo de evolução | Titular ou integrantes do grupo envolvido | Criação recíproca com carreira/marcador; imutável |
| Sorteio e snapshots | Integrantes ativos | Preparação por responsável, com valores canônicos e versão do elenco |
| Operações da súmula | Integrantes ativos | Mesário responsável ativo; autoria, placar, contadores e anulações validados |
| Voto de craque | Apenas o eleitor, GET; listagem proibida | Participante ativo, uma vez, em outro participante, nas 2 horas após o encerramento; imutável |
| Apuração do craque | Integrantes ativos | Incremento recíproco com o voto; concessão do bônus por integrante ativo após o prazo, uma vez por líder |
| Recibo de prêmio | Titular ou integrantes do grupo envolvido; listagem limitada ao titular | Criação recíproca com carreira/apuração; imutável |
| Demais caminhos | Bloqueada | Bloqueada |

Conhecer o ID de um grupo não concede acesso. `groupIds` no perfil é descoberta, não autoridade. O vínculo canônico deve existir e estar ativo. `notaHabilidade` legada e posição oficial não podem ser alteradas, nem pelo proprietário. O campo separado `forcaSorteio` pode ser calibrado pelo responsável entre 50 e 99, sem alterar atributos da carta.

O papel muda somente pela gestão de integrantes: o proprietário promove um jogador ativo a administrador ou rebaixa um administrador a jogador, alterando apenas o campo `papel`. A remoção altera apenas `ativo` para falso: o proprietário pode remover qualquer integrante não proprietário, e um administrador, somente jogadores comuns. Ninguém altera o próprio vínculo por essas operações, o papel ou a atividade do proprietário, nem reativa um vínculo inativo.

## Proteção das vagas e da fila

O elenco fica no mesmo documento da partida: quatro listas ordenadas e um mapa UID → categoria/ordem. O estado inicial é vazio e cada transição deve ser uma transformação exata do estado anterior. Isso evita depender de uma consulta arbitrária a toda a fila nas regras.

- Confirmação inclui apenas o autor e usa a posição oficial do vínculo. Não aceita UID escolhido pelo cliente.
- A nova ordem deve ser exatamente o próximo contador. Inscrições existentes não podem ter ordem/categoria reescritas.
- Uma confirmação só ocupa vaga se a cota estiver livre e não houver espera anterior; caso contrário, entra no final da fila.
- Cancelamento remove apenas o autor e promove exatamente a cabeça ativa da mesma categoria, atomicamente. O cliente não pode omitir a promoção ou escolher outra pessoa.
- Promoção administrativa exige papel, vaga livre e cabeça ativa. O avanço de manutenção segue os mesmos critérios e pode ser solicitado por um integrante ativo.
- Limpeza remove exatamente uma inscrição comprovadamente inativa/ausente. Não permite apagar alguém ativo.
- Uma operação de presença exige partida aberta e não altera estado, capacidade ou data. Início/finalização possuem regras específicas.
- Contadores precisam ser inteiros e iguais ao tamanho das listas; cotas nunca podem ser excedidas. O máximo é 100 vagas e 200 inscrições ativas.

A limpeza de vários inativos acontece em commits separados. Se interrompida, pode deixar vagas livres temporárias, mas preserva capacidade e ordem. Sem um cliente conectado, não há manutenção autônoma. Após remover um integrante, o repositório limpa suas inscrições e avança a fila nas partidas abertas do grupo, uma transição validada por vez; se interrompida, qualquer integrante ativo pode retomar a manutenção.

## Atomicidade e recibos

Partida e recibo verificam um ao outro com `getAfter`. Cada alteração precisa incrementar a versão em um e indicar UID, identificador, tipo, categoria e eventual alvo. O recibo só é criado se a partida mudar na mesma operação. Reutilizar/editar/apagar recibos é proibido.

O repositório preserva o identificador entre tentativas. Uma repetição consulta o resultado original; o estado exibido vem dos streams. O servidor exige vínculo ativo para a leitura, inclusive de recibos anteriores.

Propostas concorrentes baseadas em uma versão antiga são rejeitadas. O cliente relê e repete a intenção com o mesmo ID; a disputa pela última vaga não altera limites nem relaxa regras.

## Perfil, proprietário e convites

Criar grupo exige quatro mudanças coerentes no mesmo commit: configuração, proprietário, lista pessoal e recibo. Ingressar exige perfil válido, consumo de convite, vínculo de jogador e atualização da lista pessoal. A lista é única e limitada a 50 grupos.

Perfil e nomes dos próprios vínculos podem ser atualizados atomicamente, mas dados de jogo e papel ficam imutáveis. A preferência do perfil não altera a categoria já inscrita nem a posição oficial no grupo.

Convites usam 256 bits aleatórios e SHA-256. Como o Spark não oferece uma função privada de resgate, o hash é também uma capacidade de acesso: seu conhecimento permite GET autenticado dos metadados mínimos e tentativa de ingresso. Listagem é proibida; não registrar código/hash em analytics, logs públicos ou URLs compartilhadas sem intenção.

O horário de criação vem do servidor. Validade de 24 horas verificada contra `request.time`. O emissor precisa continuar responsável ativo; convites revogados, expirados ou consumidos não criam vínculos. Um novo convite revoga o anterior. Vínculo inativo não é reativado.

## Fotos e cartas no Spark

A carta usa o UID do perfil e não expõe outro perfil privado. Os seis atributos devem começar em 60 e permanecem iguais durante edições; as regras impedem alterar atributos legados ou gravar Overall/tier arbitrários. A carta atual deriva seus valores do XP competitivo, com transições de evolução validadas. Perfis anteriores mantêm leitura compatível; ranking continua sem autorização de escrita.

`users/{uid}/media/avatar` permite somente ao titular ler, gravar e excluir.

**Foto visível no grupo (decisão do usuário em 29/11/2026).** A foto aparece para os integrantes ativos dos grupos da pessoa, como na tela de times. A leitura do avatar não sabe de qual grupo vem o pedido, e quem foi removido continua com o grupo em `groupIds`; por isso o avatar continua privado e cada pessoa grava uma cópia em `groups/{g}/fotos/{uid}`, com o mesmo formato (`photoShape`):

* gravação somente pelo titular, ativo no grupo e com e-mail confirmado;
* leitura (`get`) somente por integrante ativo e enquanto o **titular** também estiver ativo: quem sai, é removido ou exclui a conta deixa de aparecer na hora, mesmo que a cópia continue guardada;
* sem listagem; o app lê as fotos de quem está na tela;
* exclusão pelo titular ou por um responsável. A saída do grupo e a exclusão da conta apagam a cópia (a exclusão, no mesmo lote que anonimiza o vínculo).

Sem Cloud Functions, a cópia é sincronizada pelo aplicativo quando a pessoa abre o grupo (`syncMine`): grava, troca ou apaga conforme a foto atual. Até a pessoa abrir o grupo, os outros podem ver a foto anterior. Cópias de grupos excluídos ficam órfãs, como as demais subcoleções (pendência abaixo), e sem leitura, porque ninguém continua ativo. Cota: cada foto lida custa 1 leitura mais 2 nas regras (os dois vínculos), então a tela de times com 12 jogadores lê até 36 documentos; a sincronização ao abrir o grupo lê 2 documentos e só grava quando a foto mudou. O campo `jpeg` de `fotos` tem isenção de indexação em `firestore.indexes.json`, como o avatar. Cobertura em `tests/security/fotos.test.mjs`. Os campos são limitados a Blob JPEG, MIME, largura/altura e timestamp de servidor; até 65.536 bytes. As regras conferem o prefixo JPEG e as dimensões declaradas; não decodificam pixels. O cliente inspeciona dimensões codificadas antes da renderização e usa silhueta se inválidas. O campo binário tem isenção de indexação.

Perfil e foto são gravados no mesmo commit. Recorte e reencodificação 512 × 512 removem EXIF/localização. Não se guarda URL arbitrária, original em alta resolução ou imagem duplicada nos grupos. Limites do Firestore também se aplicam ao armazenamento e à leitura desses avatares; acompanhar a cota Spark.

O contexto de recuperação do seletor guarda UID/projeto em arquivo privado. Uma imagem recuperada só é oferecida à mesma conta/ambiente para revisão e nunca é enviada automaticamente. Ao trocar/remover uma foto, a interface descarta resultados de validação anteriores; logout descarta as rotas e os providers associados ao UID, além dos avisos da sessão anterior.

Compartilhar PNG é uma ação explícita: abre o seletor nativo e não envia mensagens automaticamente. Somente nome de exibição, posição, atributos e imagem da carta entram no arquivo. Cópias exportadas podem permanecer no cache do sistema ou fora do app após excluir a foto privada.

## Sorteio, súmula e XP

O sorteio registra por jogador a posição canônica, a força e os atributos derivados do XP vigente. Cada inclusão tem reciprocidade com a preparação; publicar exige o conjunto exato da versão do elenco e quantidades equilibradas de jogadores/goleiros. A otimização da força total é calculada no cliente. As regras validam origem, integridade e cobertura dos snapshots, sem alegar executar a busca combinatória.

Início grava mesário e horário do servidor, fecha a presença e fixa os times. Somente esse mesário, enquanto responsável ativo, pode registrar eventos e controlar o relógio. Os lances são operações com ID estável, versão e timestamps; partida, contadores e operação precisam mudar juntos. Assistências se vinculam a gols de outro jogador do time. Anulação é restrita ao último lance ativo e preserva o histórico.

A duração declarada é limitada pelo tempo desde o início no servidor. Toda partida encerrada contabiliza partidas, gols, assistências, defesas e vitórias, sem duração mínima. Partidas menores que dez minutos não concedem XP aos atributos. A finalização congela os lances. Cada resultado atualiza carreira, recibo e marcador na partida atomicamente; o servidor confere os totais da súmula, os ganhos da tabela, o teto de XP, os tipos numéricos e o processamento único por UID/partida.

`playerStats/{uid}` permite GET autenticado por UID conhecido, sem listagem. Contém somente XP, totais competitivos, versão, timestamp e ID opaco; não expõe nome, e-mail, avatar ou grupo. Os detalhes de origem ficam em recibos privados para o titular ou integrantes do grupo. Os atributos não são duplicados como valores oficiais editáveis.

O rascunho é um arquivo privado por projeto/UID/grupo/partida, com gravações serializadas, contexto validado e limite de 2 MiB. Logout descarta o controlador e interrompe novos envios; operações conferem o UID autenticado. O backup Android foi desabilitado. Lances pendentes são preservados após falha; descartá-los exige confirmação na interface.

A votação de craque usa o horário do servidor no encerramento (`jogo.finalizadaEm`) para abrir e fechar o prazo de 2 horas. As regras não percorrem coleções, então cada voto atualiza a apuração na mesma escrita e o servidor confere incremento, total e líderes. O bônus de +2 XP DRI e +1 XP RIT exige prazo encerrado, líder ainda não premiado, carreira com versão seguinte e recibo em `premios` com a mesma origem. `applyMvp` é avaliada antes de `applyCareer` e sem erro quando não há prêmio, porque um erro numa expressão `||` nega a escrita inteira.

A aplicação das cartas é retomável por participante. Uma interrupção não duplica recibos anteriores, mas exige um cliente conectado para concluir os demais. Regras verificam a consistência do relato autorizado; não comprovam a ocorrência física dos lances. Detalhes na [súmula](sumula_partida.md).

## Confirmação de e-mail

Toda leitura/escrita de negócio exige identidade autenticada e `request.auth.token.email_verified == true`. A função compartilhada de autorização nega tanto o valor falso quanto a ausência da claim. A criação/leitura do perfil, avatar e carreira também ficam bloqueadas antes da confirmação. Nome, vínculo e atributos editáveis não podem substituir a claim assinada pelo Authentication.

O app envia o link pelo SDK do Firebase, em português, e limita reenvios na tela a um por minuto. Esse intervalo melhora a experiência; as cotas do Authentication continuam sendo a proteção do serviço contra abuso. Falhas são exibidas sem declarar envio bem-sucedido. Ao retornar ou conferir manualmente, o app recarrega o usuário e força a renovação do token antes de abrir os dados privados. Operações assíncronas conferem o UID e descartam respostas após saída/troca de conta.

O Authentication cria a conta antes da confirmação. Cadastros não confirmados criados a partir de 18/11/2026 podem ser excluídos pelo próprio titular na tela de confirmação; como as regras nunca permitiram que eles gravassem no Firestore, a exclusão não deixa dados órfãos. Os demais ficam para a limpeza automática, que remove apenas contas não confirmadas com mais de 48 horas, sem perfil nem estatísticas no Firestore e fora da lista protegida. O script recusa o projeto online sem lista protegida, aborta acima de 200 candidatas e registra apenas contagens.

Contas anteriores sem confirmação também passam pelo bloqueio. Não se marca automaticamente nenhum e-mail real como confirmado e não se remove dado existente. A mudança requer atualização de aplicativos antigos. O seed pré-confirma somente identidades fictícias no projeto demo; testes de regras cobrem tokens falsos e sem claim mesmo com UID e vínculo legítimos.

## Sessão, cache e transporte

O SDK Auth mantém a sessão; o app não armazena senhas/tokens manualmente. Persistência em disco do Firestore desativada. Consultas privadas usam servidor; streams incluem alterações de metadados e filtram eventos de cache para impedir a exibição de dados da conta anterior antes da autorização.

Para reabrir telas sem espera, o app guarda em memória a última resposta do servidor de algumas consultas (`SessionCache`, hoje usado pelos dados de grupo: lista, detalhes, integrantes, ranking e Hall da Fama). A cópia nunca vai para o disco e some ao recarregar a página ou fechar o app. Ela pertence a um único UID: toda leitura informa o UID, a troca de conta descarta o conteúdo antes de devolver qualquer valor, respostas atrasadas da conta anterior são ignoradas e o `SessionGate` limpa tudo ao trocar ou encerrar a sessão. A tela mostra a cópia enquanto busca a versão atual no servidor, que sempre é consultado. Uma falha continua aparecendo como erro quando terminam as novas tentativas automáticas do Riverpod (cerca de 40 s); até lá, a cópia segue na tela (`whenCached`). Atualização manual, "Tentar novamente" e o recarregamento depois de alterações da própria pessoa vão direto ao servidor.

Logout/troca de UID descarta navegação privada, convites e providers associados. Se a conta guardada no aparelho for excluída, desativada ou tiver o token recusado (inclusive `INVALID_REFRESH_TOKEN`, que o SDK Android entrega como `unknown`), o app encerra a sessão e volta à tela de entrada. O teste Android tenta ler os mesmos dados por outra conta antes de entrar no grupo.

O manifesto principal tem permissão de internet para a versão online. A exceção de HTTP local permanece somente no debug. O release exige assinatura própria e não usa a chave de debug como fallback. Keystore PKCS12 e propriedades com senhas ficam fora do repositório, no diretório privado `.android/whereisfut` do usuário, com ACL restrita no Windows. A chave existente é reutilizada; sua perda impede atualizar instalações diretas assinadas com ela. Detalhes em [distribuição Android](distribuicao_android.md).

## App Check, abuso e cotas

A versão online inicializa App Check com debug em desenvolvimento e Play Integrity em release. Os certificados públicos SHA-1/SHA-256 do release são registrados no aplicativo Firebase. Para distribuição direta do APK, a configuração permite versão não reconhecida pela Play Store, não exige licença da loja e exige `MEETS_DEVICE_INTEGRITY`, conforme a orientação oficial para esse canal. O script não altera enforcement dos serviços. Validar atestação em aparelho físico e conferir métricas antes de ativá-lo; o emulador não comprova integridade de um celular real. Tokens de debug não devem ser publicados.

App Check não substitui autorização. Regras fortes também não garantem disponibilidade contra consumo abusivo das cotas: leitura por integrante, consultas e manutenção de fila consomem operações. O Spark interrompe operações ao atingir limites aplicáveis; não há cobrança excedente automática sem mudança de plano. Monitorar uso e limitar a distribuição inicial.

Limites por frequência, quotas de cadastro e proteção contra abuso devem ser avaliados no piloto. Não há servidor próprio para rate limiting, notificações, tarefas agendadas ou cálculo privilegiado de ranking.

As regras com `email_verified` foram publicadas em `where-is-fut` em **17/11/2026**, somente no escopo `firestore:rules`. A leitura posterior do ruleset confirmou correspondência com o código integrado na `main`. A atualização preservou os dois usuários permanentes de teste e seus perfis. O APK **0.1.1+2** fornece a tela de confirmação exigida pelas novas permissões; instalações anteriores precisam ser atualizadas. A validação e suas limitações estão no [relatório da confirmação](teste_confirmacao_email.md).

## Verificações e pendências

Contagem atual, após o sorteio em múltiplas equipes: 64 testes Flutter e 50 testes de regras/emuladores locais, incluindo histórico pessoal, ranking por grupo, promoção/rebaixamento, proteção do proprietário, remoção com limpeza de fila e sorteio em 3+ equipes. Consulte o [README](../README.md). O parágrafo seguinte registra a revisão de 16/11/2026.

43 testes de regras cobrem acesso anônimo/externo, vínculo inativo, perfil privado, proprietário atômico, falsificação de papel/nota/posição, convites concorrentes, vagas, FIFO, cotas e avatar. A disputa pela última vaga ocorre em três rodadas. A súmula acrescenta snapshots de até 100 jogadores, exclusividade do mesário, assistências, anulação, limite temporal, XP calculado, recibos privados e aplicação única sob concorrência. 44 testes Flutter cobrem os fluxos anteriores, sorteio ótimo, curva de XP, rascunho isolado, recuperação offline, resposta perdida e diálogos encerrados com a sessão.

A integração Android passou no API 30. Usa dois SDKs como aparelhos distintos, tanto para promoção observada ao vivo quanto para concorrência real no cliente Flutter. Verifica ainda a negação dos streams antes do ingresso por convite, cadastro com foto, substituição/remoção, compressão nativa e captura PNG da carta. O seletor de imagens é substituído no teste automatizado. Galeria, recorte nativo, salvamento e abertura do seletor de compartilhamento passaram na conferência manual, com imagem fictícia e sem envio. A câmera física não foi validada no AVD sem câmera.

A verificação online no Spark confirmou perfil/foto atômicos e seus bloqueios. Também confirmou sorteio, início, gol sem duplicação, encerramento e aplicação única dos resultados; controle por participante e XP forjado foram negados. As contas temporárias e seus documentos foram removidos; nenhum dado existente foi alterado. O faturamento estava desabilitado.

No Android API 30, o novo fluxo verificou seis participantes, bloqueio de cancelamento após o início, autoria dos lances, rascunho offline recuperado ao reabrir, sincronização única e recibos aplicados aos seis participantes no encerramento.

Antes do lançamento público: validar App Check em aparelho físico e configurar enforcement após métricas, exclusão/exportação, retenção de recibos/dados pessoais, observabilidade e resposta a abuso. A recuperação de senha já está implementada e a assinatura própria já está configurada; o backup privado precisa ser mantido pelo responsável. Rateio, MVP, substituições, temporadas e offline dos demais módulos exigem novo desenho e provas das regras antes de liberar escritas.

## Referências

- [Gerenciar usuários e verificar e-mail no Flutter](https://firebase.google.com/docs/auth/flutter/manage-users).
- [Authentication e claims nas regras](https://firebase.google.com/docs/rules/rules-and-auth).
- [Authentication Emulator e links fictícios](https://firebase.google.com/docs/emulator-suite/connect_auth).
- [Condições e limites das Security Rules](https://firebase.google.com/docs/firestore/security/rules-conditions).
- [Transações e operações atômicas](https://firebase.google.com/docs/firestore/manage-data/transactions).
- [Planos do Firebase](https://firebase.google.com/pricing).
- [App Check no Flutter](https://firebase.google.com/docs/app-check/flutter/default-providers).
