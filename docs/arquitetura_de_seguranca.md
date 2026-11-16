# Arquitetura de segurança do WhereIsFut

**Revisão: 16/11/2026. Firebase Spark, esquema 2.** Complementa o [plano técnico](plano_tecnico_app.md). As regras e o cliente foram redesenhados para não depender de Cloud Functions. Esta revisão descreve o MVP e suas limitações; não certifica prontidão para usuários reais.

## Fronteira de confiança

Flutter é um cliente não confiável: formulários e repositórios podem ser alterados por um atacante. Authentication fornece a identidade; Firestore Security Rules valida cada leitura/escrita, inclusive transações. IDs, papéis, categoria, ordem, contadores e timestamps propostos não são aceitos sem verificação.

Não há Admin SDK nem credencial privilegiada no app, e não há serviço próprio executando na nuvem. Admin SDK existe apenas no seed local, com projeto/hosts verificados. Credenciais da CLI não entram no Git nem no APK.

## Ambientes

- Local padrão: `demo-whereisfut`, endpoints apenas em loopback, dados fictícios. Acesso Android por `10.0.2.2`. HTTP em texto claro permitido somente no manifesto de debug.
- Online explícito: `where-is-fut`, Authentication e Firestore Standard no Spark. Banco `(default)` em `southamerica-east1`, com proteção contra exclusão. O projeto precisa ser selecionado explicitamente no build/deploy.
- `firebase.json` não inclui Functions. O alias padrão continua demo; o script de publicação aponta somente ao Firestore do projeto online.
- Configuração pública do SDK fica em arquivo local ignorado pelo Git. Nenhuma conta de serviço é necessária no celular.

## Matriz de acesso implementada

| Recurso | Leitura | Escrita |
| --- | --- | --- |
| Perfil privado/carta | Apenas titular, GET | Titular; atributos iniciais protegidos e vínculos validados |
| Foto privada | Apenas titular, GET; listagem proibida | Titular, JPEG limitado a 64 KiB; substituição/exclusão permitidas |
| Grupo | Integrante ativo | Criação atômica com proprietário; edição/exclusão bloqueadas |
| Vínculo | Próprio GET ou integrantes ativos do grupo | Criação vinculada ao grupo/convite; titular só sincroniza nome/foto com perfil |
| Estado privado de convite | Responsáveis ativos | Troca validada com revogação do anterior |
| Convite por hash | GET autenticado por capacidade conhecida; listagem proibida | Emissão/revogação por responsável ou consumo atômico com novo vínculo |
| Partida/elenco | Integrantes ativos | Criação por responsável; somente transições de presença previstas |
| Recibo de presença | Próprio autor com vínculo ativo; listagem proibida | Criação junto da transição; atualização/exclusão proibidas |
| Recibo de criação | Titular | Criação junto do grupo/partida; imutável |
| Estatísticas futuras | Integrantes ativos | Bloqueada |
| Demais caminhos | Bloqueada | Bloqueada |

Conhecer o ID de um grupo não concede acesso. `groupIds` no perfil é descoberta, não autoridade. O vínculo canônico deve existir e estar ativo. Papéis, notas e posição oficial não podem ser alterados nesta etapa, nem pelo proprietário. Gestão futura exige regras específicas.

## Proteção das vagas e da fila

O elenco fica no mesmo documento da partida: quatro listas ordenadas e um mapa UID → categoria/ordem. O estado inicial é vazio e cada transição deve ser uma transformação exata do estado anterior. Isso evita depender de uma consulta arbitrária a toda a fila nas regras.

- Confirmação inclui apenas o autor e usa a posição oficial do vínculo. Não aceita UID escolhido pelo cliente.
- A nova ordem deve ser exatamente o próximo contador. Inscrições existentes não podem ter ordem/categoria reescritas.
- Uma confirmação só ocupa vaga se a cota estiver livre e não houver espera anterior; caso contrário, entra no final da fila.
- Cancelamento remove apenas o autor e promove exatamente a cabeça ativa da mesma categoria, atomicamente. O cliente não pode omitir a promoção ou escolher outra pessoa.
- Promoção administrativa exige papel, vaga livre e cabeça ativa. O avanço de manutenção segue os mesmos critérios e pode ser solicitado por um integrante ativo.
- Limpeza remove exatamente uma inscrição comprovadamente inativa/ausente. Não permite apagar alguém ativo.
- A partida deve continuar aberta. Estado, capacidade, data e demais metadados ficam imutáveis.
- Contadores precisam ser inteiros e iguais ao tamanho das listas; cotas nunca podem ser excedidas. O máximo é 100 vagas e 200 inscrições ativas.

A limpeza de vários inativos acontece em commits separados. Se interrompida, pode deixar vagas livres temporárias, mas preserva capacidade e ordem. Sem um cliente conectado, não há manutenção autônoma. A remoção de integrantes ainda não tem interface.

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

A carta usa o UID do perfil e não expõe outro perfil privado. Os seis atributos devem começar em 60 e permanecem iguais durante edições; as regras impedem gravar atributos elevados, Overall/tier arbitrários ou progressão. Perfis anteriores sem atributos mantêm leitura compatível. Súmula/ranking continuam sem autorização de escrita.

`users/{uid}/media/avatar` permite somente ao titular ler, gravar e excluir. A foto não é pública nem compartilhada automaticamente com integrantes de grupo. Os campos são limitados a Blob JPEG, MIME, largura/altura e timestamp de servidor; até 65.536 bytes. As regras conferem o prefixo JPEG e as dimensões declaradas; não decodificam pixels. O cliente inspeciona dimensões codificadas antes da renderização e usa silhueta se inválidas. O campo binário tem isenção de indexação.

Perfil e foto são gravados no mesmo commit. Recorte e reencodificação 512 × 512 removem EXIF/localização. Não se guarda URL arbitrária, original em alta resolução ou imagem duplicada nos grupos. Limites do Firestore também se aplicam ao armazenamento e à leitura desses avatares; acompanhar a cota Spark.

O contexto de recuperação do seletor guarda UID/projeto em arquivo privado. Uma imagem recuperada só é oferecida à mesma conta/ambiente para revisão e nunca é enviada automaticamente. Ao trocar/remover uma foto, a interface descarta resultados de validação anteriores; logout descarta as rotas e os providers associados ao UID, além dos avisos da sessão anterior.

Compartilhar PNG é uma ação explícita: abre o seletor nativo e não envia mensagens automaticamente. Somente nome de exibição, posição, atributos e imagem da carta entram no arquivo. Cópias exportadas podem permanecer no cache do sistema ou fora do app após excluir a foto privada.

## Sessão, cache e transporte

O SDK Auth mantém a sessão; o app não armazena senhas/tokens manualmente. Persistência em disco do Firestore desativada. Consultas privadas usam servidor; streams incluem alterações de metadados e filtram eventos de cache para impedir a exibição de dados da conta anterior antes da autorização.

Logout/troca de UID descarta navegação privada, convites e providers associados. O teste Android tenta ler os mesmos dados por outra conta antes de entrar no grupo.

O manifesto principal tem permissão de internet para a versão online. A exceção de HTTP local permanece somente no debug. Builds públicos precisam de assinatura definitiva; o template ainda usa chave de debug no release.

## App Check, abuso e cotas

A versão online inicializa App Check com debug em desenvolvimento e Play Integrity em release. Registro do aplicativo/certificados, tokens de debug, métricas e enforcement precisam ser configurados no console antes da distribuição. Tokens de debug não devem ser publicados.

App Check não substitui autorização. Regras fortes também não garantem disponibilidade contra consumo abusivo das cotas: leitura por integrante, consultas e manutenção de fila consomem operações. O Spark interrompe operações ao atingir limites aplicáveis; não há cobrança excedente automática sem mudança de plano. Monitorar uso e limitar a distribuição inicial.

Limites por frequência, quotas de cadastro e proteção contra abuso devem ser avaliados no piloto. Não há servidor próprio para rate limiting, notificações, tarefas agendadas ou cálculo privilegiado de ranking.

## Verificações e pendências

28 testes de regras cobrem acesso anônimo/externo, vínculo inativo, perfil privado, proprietário atômico, falsificação de papel/nota/posição, convites de uso único e concorrentes, validade, capacidade, ordem, FIFO, reciprocidade dos recibos, partidas fechadas e limites de 50 grupos/200 inscrições. A disputa simultânea pela última vaga ocorre em três rodadas. 21 testes Flutter cobrem sessão, formulários, streams, fuso, repetição após falha, tiers e edição/recuperação de foto. Os testes de regras também cobrem isolamento e limites do avatar e atributos forjados.

A integração Android passou no API 30. Usa dois SDKs como aparelhos distintos, tanto para promoção observada ao vivo quanto para concorrência real no cliente Flutter. Verifica ainda a negação dos streams antes do ingresso por convite, cadastro com foto, substituição/remoção, compressão nativa e captura PNG da carta. O seletor de imagens é substituído no teste automatizado. Galeria, recorte nativo, salvamento e abertura do seletor de compartilhamento passaram na conferência manual, com imagem fictícia e sem envio. A câmera física não foi validada no AVD sem câmera.

A verificação online no Spark confirmou gravação atômica de perfil/foto, leitura própria, negação de leitura anônima e bloqueio de atributos elevados. A conta temporária e seus documentos foram removidos; nenhum dado existente foi alterado. O faturamento estava desabilitado.

Antes de usuários reais: configurar enforcement de App Check após métricas, assinatura, verificação/recuperação de e-mail, exclusão/exportação, retenção de recibos/dados pessoais, observabilidade e resposta a abuso. Sorteio, súmula, ranking e offline exigem novo desenho e provas das regras antes de liberar escritas.

## Referências

- [Condições e limites das Security Rules](https://firebase.google.com/docs/firestore/security/rules-conditions).
- [Transações e operações atômicas](https://firebase.google.com/docs/firestore/manage-data/transactions).
- [Planos do Firebase](https://firebase.google.com/pricing).
- [App Check no Flutter](https://firebase.google.com/docs/app-check/flutter/default-providers).
