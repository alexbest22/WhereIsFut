# WhereIsFut

Aplicativo Flutter para organizar grupos de futebol, partidas, presenças e filas de espera.

## Estado atual

Base compatível com o plano **Firebase Spark**: Authentication por e-mail/senha e Firestore, sem Cloud Functions, servidor externo ou conta de faturamento. Login com confirmação de e-mail e recuperação de senha, perfil privado com foto, carta de jogador, grupos, proprietário, gestão de papéis e remoção de integrantes, ranking e pódio por grupo (Top 3 Maior Overall, Artilheiro, Garçom e Paredão), convites, partidas, presença, sorteio balanceado, súmula ao vivo, votação de craque da partida e painel pessoal de estatísticas e histórico estão implementados. O Flutter solicita transações; as Security Rules validam a identidade e cada transição no servidor.

O ambiente padrão continua local, no projeto fictício `demo-whereisfut`. A execução online é explícita e usa `where-is-fut`. Banco online Standard `(default)` em São Paulo (`southamerica-east1`). Não há migração automática dos dados fictícios para a nuvem.

## Preparar o ambiente

Referência Windows: Flutter 3.50.0, Dart 3.14.0, Node 24.12+ na linha 24, JDK 17 para Android e JDK 21 para o Firestore Emulator. Execute:

```powershell
flutter doctor
flutter pub get
npm ci
```

## Rodar localmente

Em um terminal:

```powershell
npm run emulators:start
```

Em outro terminal:

```powershell
npm run emulators:seed
flutter run -d emulator-5554
```

Serviços locais vinculados apenas a `127.0.0.1`: Authentication `9099`, Firestore `8080` e painel `4000`. O Android acessa o computador por `10.0.2.2`. Nenhum emulador de Functions é necessário.

Contas fictícias do seed, todas com senha `SomenteDemo#2026`:

| Conta | Papel |
| --- | --- |
| `organizador@whereisfut.test` | Proprietário da Pelada de demonstração |
| `jogador@whereisfut.test` | Jogador ativo da mesma pelada |
| `visitante@whereisfut.test` | Proprietário de outro grupo |
| `inativo@whereisfut.test` | Vínculo inativo |

O seed atualiza somente os registros demonstrativos conhecidos. Ele recusa execução em projeto real ou endpoint externo. Reinicie o seed após esta atualização para recriar esses registros no esquema Spark versão 2. Grupos antigos criados manualmente no ambiente local não são migrados; recrie-os pela interface. Não use credenciais demonstrativas no ambiente online.

## Rodar com Firebase online no Spark

1. No Firebase Console do projeto `where-is-fut`, habilite Authentication por **E-mail/senha** e crie o Firestore **Standard**, banco `(default)`, inicialmente com regras fechadas. A região escolhida é São Paulo. A localização de um banco não pode ser alterada depois.
2. Autentique a CLI e obtenha a configuração Android:

```powershell
npx firebase-tools login
npm run firebase:configure
```

O script registra/encontra `com.whereisfut.where_is_fut` e cria `config/firebase.online.json`, ignorado pelo Git. Ele não altera faturamento, regras, Authentication ou localização do banco. O arquivo contém os identificadores públicos do SDK, nunca conta de serviço ou chave privada.

3. Publique as regras e índices revisados:

```powershell
npm run firebase:deploy:rules
```

Esse comando aponta explicitamente para `where-is-fut` e publica somente Firestore. O alias padrão da CLI permanece no projeto demo para proteger o desenvolvimento local.

4. Execute o aplicativo online:

```powershell
flutter run -d emulator-5554 --dart-define-from-file=config/firebase.online.json
```

No VS Code, selecione **WhereIsFut (Firebase Spark)** em Executar e Depurar. Para voltar aos dados locais, use **WhereIsFut (Android)**. Reinicie o app ao trocar de ambiente.

O Firebase online funciona mesmo com o computador e os emuladores de backend desligados. O emulador Android pode continuar sendo usado como aparelho para testar.

## App Check e distribuição

A versão online inicializa App Check: provedor de debug em builds de desenvolvimento e Play Integrity em builds de release. Cadastre o aplicativo e seus certificados no Firebase Console. Para testar com enforcement ativo, registre o token de debug exibido no log local; não o publique. Confira as métricas antes de exigir App Check no Firestore/Authentication.

As regras de autorização funcionam independentemente do App Check. App Check ajuda a reduzir abuso e não substitui vínculo, papel, cotas e validação dos dados. O release usa assinatura própria, guardada fora do repositório. Retenção, exclusão de conta e validação do App Check em aparelho físico continuam pendências para o lançamento público.

## Gerar APK release assinado

Na primeira configuração desta máquina:

```powershell
node scripts/configure-signing.mjs
node scripts/configure-release-firebase.mjs
```

A chave e as senhas ficam em `%USERPROFILE%/.android/whereisfut`, com acesso restrito no Windows. O script reutiliza a chave existente. Faça backup privado da pasta completa: ela será necessária para atualizar as instalações feitas com esse APK. Em outra máquina, restaure o mesmo backup em vez de gerar outra chave. `WHEREISFUT_SIGNING_PROPERTIES` permite indicar outro arquivo privado fora do projeto.

O segundo script registra os certificados públicos no Firebase e configura Play Integrity para APK externo, sem exigir instalação pela Play Store, mas exigindo integridade do aparelho. Ele não ativa o enforcement dos serviços.

```powershell
flutter build apk --release --dart-define-from-file=config/firebase.online.json
```

O arquivo gerado é `build/app/outputs/flutter-apk/app-release.apk`, com suporte às arquiteturas Android do Flutter, incluindo ARM e ARM64. Abra-o no celular para instalar. Atualizações devem conservar a assinatura e aumentar o número após `+` em `pubspec.yaml`.

Uma instalação de debug tem outro certificado e não pode receber esse APK como atualização. Para migrar, sincronize os rascunhos e remova a versão de debug antes de instalar; a remoção apaga dados locais. Os dados já sincronizados no Firebase continuam vinculados à conta.

Detalhes de assinatura, backup, validação e futura Play Store em [distribuição Android](docs/distribuicao_android.md).

## Confirmação de e-mail

Após criar a conta, o aplicativo envia um link de confirmação pelo Firebase Authentication, em português. Abra a mensagem, toque no link, conclua a verificação na página do Firebase e volte ao app. Toque em **Já confirmei meu e-mail** se a tela não avançar ao retornar. O reenvio fica disponível após 60 segundos; falhas de envio são exibidas e não desfazem a conta criada.

O perfil e a carta são criados depois da confirmação. Contas anteriores com e-mail ainda não confirmado também passam por essa tela, preservando os dados existentes. As regras do Firestore exigem a informação `email_verified` do token, inclusive para acessar o próprio perfil: esconder a tela no cliente não libera dados. O app renova o token antes de prosseguir. Instalações antigas precisam atualizar o aplicativo para completar esse fluxo.

No ambiente local, o emulador não envia e-mail real: abra o link de confirmação exibido no terminal do Authentication Emulator. As contas do seed já têm confirmação fictícia. Os testes de integração consomem códigos apenas do projeto demo.

### Cadastros não confirmados

O Firebase cria a conta no Authentication antes da confirmação; sem ela, a conta não acessa nenhum dado do Firestore. Para não acumular endereços digitados errado ou inexistentes:

* **No aplicativo:** a tela de confirmação oferece **Excluir cadastro e usar outro e-mail**, com confirmação. O botão aparece apenas para cadastros criados a partir de 18/11/2026, que ainda não têm dados. **Sair e usar outra conta** continua apenas encerrando a sessão. Se o Authentication exigir login recente, o app sai da conta e deixa o cadastro para a limpeza automática.
* **Limpeza automática:** o workflow [limpar-contas-nao-confirmadas](.github/workflows/limpar-contas-nao-confirmadas.yml) roda a cada dois dias no GitHub Actions e executa `scripts/cleanup-unverified-accounts.mjs` em `where-is-fut`. Ele remove somente contas não confirmadas criadas há mais de 48 horas, preserva as contas protegidas e qualquer conta com perfil ou estatísticas no Firestore, aborta sem excluir se houver mais de 200 candidatas e registra apenas contagens no log.

Configuração única do workflow, feita pelo responsável do projeto:

1. No Google Cloud Console do projeto `where-is-fut`, em **IAM → Contas de serviço**, crie uma conta de serviço dedicada à limpeza com os papéis **Administrador do Firebase Authentication** e **Leitor do Cloud Datastore**, e gere uma chave JSON.
2. No GitHub, em **Settings → Secrets and variables → Actions**, crie `FIREBASE_CLEANUP_SERVICE_ACCOUNT` com o conteúdo da chave e `WHEREISFUT_PROTECTED_UIDS` com os UIDs das contas permanentes de teste, separados por vírgula. Apague a cópia local da chave.
3. Em **Actions → Limpar contas não confirmadas → Run workflow**, rode primeiro com **simulação** e confira as contagens.

Sem esses segredos, o workflow falha sem excluir nada. Para executar localmente: `node scripts/cleanup-unverified-accounts.mjs --project demo-whereisfut --dry-run` com os emuladores abertos, ou `--project where-is-fut` com credencial administrativa em `GOOGLE_APPLICATION_CREDENTIALS`. Neste checkout, o registro local das contas protegidas também é respeitado.

### Backup do Firestore

O workflow [backup-firestore](.github/workflows/backup-firestore.yml) exporta o Firestore de `where-is-fut` às segundas-feiras, com uma conta de serviço somente leitura, e guarda o arquivo como artefato privado por 14 dias. As contas do Authentication não entram no backup. Configuração, cota, privacidade e restauração em [backup do Firestore](docs/backup_firestore.md).

### Envio da confirmação

O envio usa o Firebase Authentication no Spark, sem Functions ou Storage. O modelo da mensagem pode ser personalizado em **Authentication → Modelos → Verificação de endereço de e-mail** no Firebase Console. O tratamento do link usa a página hospedada do Firebase.

Em **17/11/2026**, a confirmação foi integrada à `main` e suas regras foram publicadas no Firebase `where-is-fut`. Para usar a tela nova, instale o APK assinado **0.1.1+2** ou execute a versão atual da `main` com a configuração online. As contas anteriores ainda não confirmadas precisam abrir o link antes de acessar os dados. As contas permanentes de teste e seus perfis foram preservados. Detalhes e limites na [validação da confirmação](docs/teste_confirmacao_email.md).

## Sua carta e foto de perfil

Cada cadastro tem automaticamente uma carta inicial Bronze, com os seis atributos em 60. Cadastros anteriores também recebem essa carta, sem precisar criar outra conta. Em **Meus grupos**, toque em **Ver minha carta**.

Para adicionar uma foto, abra **Meu perfil → Adicionar foto**, escolha câmera/galeria, ajuste o recorte quadrado e toque em **Salvar perfil**. A mesma imagem aparece no avatar e na carta. É possível trocar ou remover a foto; cancelar a seleção preserva a imagem anterior.

A foto é privada e fica em um documento separado do Firestore, como JPEG 512 × 512 sem EXIF e limitado a 64 KiB. Isso mantém o fluxo no Spark, sem Storage ou serviço externo. A compressão começa em qualidade 80 e reduz se necessário. O campo da imagem não é indexado. Cada conta guarda apenas uma foto compacta; não use esse formato para álbuns ou arquivos originais.

**Compartilhar carta** gera um PNG e abre o seletor de compartilhamento do Android. O usuário escolhe o destino. Atributos e tiers não são editáveis pelo jogador. A evolução vem da súmula finalizada, com XP validado no servidor e processamento único por participante/partida. Consulte o progresso na tela da carta.

O tema escuro e as fontes Inter/Oswald são embarcados no app. Consulte o [design system e fluxo de cartas](docs/design_system_e_sistema_de_cartas.md).

## Testar o fluxo

1. Cadastre uma conta, complete o perfil e crie um grupo. Ela será proprietária.
2. Gere um convite e entre com outra conta. Antes do ingresso, essa conta não pode ler o grupo ou as partidas.
3. No grupo, abra **Ver partidas e presenças → Criar partida**.
4. Para testar a última vaga, escolha total **1** e goleiros **0**. Confirme com duas pessoas de linha: uma confirma e a outra entra na espera.
5. Cancele a presença confirmada. A primeira pessoa ativa da mesma categoria é promovida na mesma transação, e a interface acompanha a alteração em tempo real.

Vagas de linha e goleiro não se convertem. A categoria da inscrição fica fixa até cancelar e reinscrever. A nova inscrição recebe nova ordem. Responsáveis podem usar **Promover próximo**, sempre com vaga livre e respeitando o início da fila.

Limites: 1–100 vagas, até 200 inscrições ativas por partida, 50 grupos por conta e partidas nos próximos 365 dias. Confirmação exige conexão. Capacidade, papéis oficiais e estado da partida não são editáveis nesta etapa.

## Sortear times e jogar

Na partida, abra **Times e sorteio → Sortear times balanceados**. É possível escolher a **quantidade de equipes** (2 a 6 equipes na interface, com suporte a até 10 times no servidor) ou selecionar **quantos jogadores por time** (2 a 8 por time ou automático). O responsável pode ajustar o nível usado no grupo, de 50 a 99, ou voltar a usar o Overall da carta. A busca minimiza a diferença de força total, distribui goleiros e mantém os tamanhos dos times próximos. Diferenças inevitáveis ficam visíveis.

Toque em **Iniciar Fut** para fechar presença e times. Quem inicia assume a súmula: pode pausar/retomar, registrar gol/assistência/defesa e desfazer o último lance. Assistências se vinculam a gols de outro jogador do mesmo time. Os demais integrantes acompanham a partida.

Lances sem conexão ficam em um rascunho privado, identificado por conta, projeto e partida. O app recupera o relógio e as alterações ao reabrir. **Encerrar Fut** exige conexão e sincronização dos lances. Uma atualização interrompida das cartas pode ser concluída sem duplicar ganhos.

Todo encerramento contabiliza partidas, gols, assistências, defesas e vitórias dos participantes, independentemente da duração e sem duplicar resultados. A evolução dos atributos concede até 4 XP por atributo por partida a partir de dez minutos jogados. O custo por ponto cresce com o valor do próprio atributo: 4, 8, 16 ou 32 XP. Os tiers e pesos do Overall permanecem iguais. Detalhes na [súmula e sorteio](docs/sumula_partida.md).

Os dados numéricos competitivos ficam em `playerStats/{uid}`: consulta por UID conhecido exige login, e listagem é proibida. Não contêm nome, e-mail, foto ou identificação de grupo. A origem da evolução fica em recibos privados. Perfil e foto permanecem restritos ao titular.

## Estatísticas e histórico

Em **Meus grupos → Estatísticas e histórico**, acompanhe partidas, vitórias, gols, assistências, defesas e percentual de vitórias. A mesma tela pode ser aberta por **Minha carta**. Os totais consideram todos os seus grupos e os resultados já aplicados à carta.

O histórico exibe até 20 resultados por página, desempenho individual, vitória quando registrada, XP efetivamente acrescentado e o botão **Ver súmula**. Use **Carregar mais partidas** para consultar registros anteriores e o ícone de atualização para buscar novos resultados. Uma falha ao buscar a próxima página preserva os registros já carregados.

Os recibos existentes não distinguem empate de derrota; nesses casos a tela mostra **Participação**. A data exibida é a do registro do resultado na carta. Somente o titular pode listar os próprios recibos, mesmo se seu vínculo com um grupo ficar inativo; abrir a súmula continua exigindo acesso ao grupo. Consultar o painel não aplica evolução nem altera contadores.

A implementação usa `playerStats/{uid}` e seus recibos em `results`, sem migração ou novos índices compostos. As regras atualizadas de `firestore.rules` estão publicadas no projeto online `where-is-fut`.

Partidas premiadas mostram o selo **Craque da partida** com o bônus recebido.

## Craque da partida

Ao encerrar o Fut, a súmula abre a votação de craque por 2 horas. Cada participante vota uma vez, em outro jogador; o voto é secreto e não pode ser alterado. Durante a votação a tela mostra só o total de votos.

Depois do prazo, a súmula mostra o craque e os votos recebidos. Empatados no topo dividem o título. Cada craque recebe o selo no histórico e +2 XP DRI e +1 XP RIT na carta; partidas com menos de 10 minutos dão só o selo. O bônus é registrado uma única vez pelo primeiro integrante que abrir a súmula depois do prazo. Detalhes na [súmula](docs/sumula_partida.md#craque-da-partida-mvp).

A sequência dos próximos módulos está em [funcionalidades complementares](docs/funcionalidades_complementares.md): rateio, rodízio e temporadas. Offline permanece na cobertura de regressão da súmula.

O convite compartilhado leva um link (`https://where-is-fut.web.app/convite/FUT-XXXX-XXXX`) que abre o app Android direto no convite ou, sem o app, o site. Detalhes no [convite por link](docs/convite_por_link.md).

## Como a segurança funciona no Spark

A partida armazena listas ordenadas por categoria e um mapa de inscrições no mesmo documento. As regras comparam o estado anterior com o proposto e aceitam somente as transições previstas. Cada alteração grava também um recibo imutável, atomicamente. O cliente não pode escolher um terceiro para confirmar, alterar a própria ordem ou promover alguém fora da cabeça da fila.

A limpeza de inscrições inativas é validada individualmente antes de novas ações. O cliente ativo executa essas transações e avança vagas elegíveis. Não existe execução autônoma em segundo plano: sem um cliente conectado, não há limpeza, notificações ou tarefas agendadas. O cancelamento normal e sua promoção são atômicos.

Convites têm 256 bits aleatórios, hash SHA-256, validade de 24 horas pelo horário do servidor e uso único. Um usuário autenticado que conhece o hash pode consultar os metadados mínimos do convite; a listagem é proibida. Gerar outro convite revoga o anterior.

Detalhes no [plano técnico](docs/plano_tecnico_app.md) e na [arquitetura de segurança](docs/arquitetura_de_seguranca.md). O que é coletado, quem vê e por quanto tempo fica guardado está na [política de privacidade](docs/politica_privacidade.md).

## Verificação

Com os emuladores parados, o comando abaixo inicia uma suíte isolada de Authentication e Firestore, executa os testes e encerra os serviços:

```powershell
npm run test:backend
```

Se a suíte local já estiver aberta, reutilize-a:

```powershell
node --test --test-concurrency=1 tests/security/spark.test.mjs tests/security/live.test.mjs tests/security/statistics.test.mjs tests/security/rotation.test.mjs tests/security/mvp.test.mjs tests/security/crud.test.mjs tests/security/fotos.test.mjs tests/maintenance/cleanup.test.mjs tests/maintenance/backup.test.mjs
flutter analyze
flutter test
flutter test integration_test/firebase_emulators_test.dart -d emulator-5554
flutter test integration_test/live_match_test.dart -d emulator-5554
```

A validação de confirmação de e-mail acrescenta bloqueios para tokens sem confirmação e testes de envio, reenvio, retorno ao aplicativo e troca de conta. A cobertura inclui isolamento de fotos, concorrência de vagas/convites, FIFO, sorteio ótimo, XP, autorização da súmula, recibos, recuperação offline e fechamento dos diálogos ao sair da sessão.

Na implementação do painel de estatísticas e histórico, da recuperação de senha (**Esqueci a senha**), do ranking por grupo com gestão de integrantes e do sorteio em múltiplas equipes com seleção de jogadores por time, passaram 64 testes Flutter e 50 testes de regras/emuladores locais. A cobertura verifica desempenho e XP por partida, paginação com datas empatadas, restrição da listagem ao titular, envio e confirmação de redefinição de senha, quadros Top 3 por grupo, promoção/rebaixamento de papéis, remoção de integrantes preservando o proprietário e a fila da partida, divisão em 3+ equipes e cálculo por jogadores por time, além de falhas de carregamento e troca de conta durante consulta pendente. A cobertura offline permanece nas suítes existentes.

A conferência visual posterior passou no aplicativo normal em Android API 30, com Firebase local: estado vazio, totais, histórico em páginas de 20 + 3 registros, falha de conexão e recuperação, atualização manual, súmula, acesso pela carta, texto ampliado e troca de conta. A pluralização do histórico foi corrigida e conferida em tela; a análise estática e os 12 testes do módulo passaram novamente. Evidências e limites estão no [relatório do painel](docs/teste_painel_estatisticas.md). Os arquivos existentes de `integration_test` não foram reexecutados nessa conferência.

A integração Android API 30 passou com cadastro e edição/remoção de foto, compressão nativa, carta e captura PNG, duas contas, grupo/convite, bloqueio antes do ingresso, promoção ao vivo e disputa pela última vaga. O teste automatizado substitui o seletor de imagens. Separadamente, galeria, recorte quadrado, salvamento, foto na carta e abertura do seletor de compartilhamento foram conferidos no aplicativo normal, com imagem fictícia e sem envio. A câmera física não foi validada neste AVD, configurado sem câmera.

A nova integração da súmula passou no mesmo Android com seis contas fictícias: times 3 × 3 e um goleiro por time, início, gol/assistência, defesa/anulação, pausa/retomada, lance offline, recuperação ao reabrir, sincronização única, encerramento e consulta por outro participante. O som não foi conferido auditivamente no AVD sem áudio.

No Firebase online, foram verificados perfil/foto gravados atomicamente, leitura própria, bloqueio de acesso anônimo e rejeição de atributos elevados. A nova verificação confirmou sorteio, início, gol idempotente, encerramento e aplicação única dos resultados, além de negar controle pelo participante e XP forjado. Contas e documentos temporários foram removidos; dados existentes foram preservados. O faturamento permaneceu desabilitado. Regras e isenções de índice estão publicadas no projeto `where-is-fut`.

O build Android atual passa, mas `flutter_image_compress_common` ainda emite aviso sobre a migração futura para Built-in Kotlin. Reavalie essa dependência antes de atualizar o Flutter para uma versão que torne essa migração obrigatória.

A auditoria npm mantém 13 avisos moderados nas ferramentas de desenvolvimento da CLI; não há dependências Node em execução na nuvem. Evite `npm audit fix --force` sem avaliar as mudanças.

## Android nesta máquina

AVD recomendado: `WhereIsFut_Leve_API_30`, Android 11, 2 núcleos, 2 GB de RAM, resolução 540 × 960 e GPU do computador. Mantenha apenas um emulador aberto. Em uma máquina com 8 GB, fechar o AVD durante uma compilação completa reduz a pressão de memória.

```powershell
flutter emulators --launch WhereIsFut_Leve_API_30
flutter devices
```

## Limites gratuitos

O Spark oferece cotas gratuitas do Firestore Standard, atualmente 1 GiB armazenado, 50 mil leituras/dia e 20 mil escritas/dia. Listeners, validações que leem documentos e a manutenção de filas também consomem operações. Atingir a cota pode interromper operações; acompanhe Uso no console. Cloud Functions não está disponível nesse plano. [Preços oficiais](https://firebase.google.com/pricing).

## Estrutura

```text
lib/core/config/         seleção explícita do ambiente
lib/core/firebase/       SDKs e contrato dos documentos Spark
lib/features/auth/       login, perfil, foto e sessão
lib/features/cards/      atributos, carta e compartilhamento PNG
lib/features/groups/     grupos, integrantes, papéis, ranking e convites
lib/features/matches/    presença, espera, sorteio, súmula e evolução
lib/features/statistics/ painel pessoal e histórico paginado de resultados
firestore.rules          validação obrigatória no servidor
scripts/                 configuração online e desenvolvimento local
tests/security/         testes de operações permitidas e ataques
```

Rateio financeiro, votação de MVP, substituições durante a partida e temporadas continuam planejados. A súmula possui rascunho offline próprio; a lista de presença continua exigindo confirmação online.
