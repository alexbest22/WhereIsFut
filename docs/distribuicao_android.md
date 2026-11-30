# Distribuição Android do WhereIsFut

## Assinatura própria

O pacote Android permanece `com.whereisfut.where_is_fut`. A versão release usa uma chave RSA de 4096 bits, em keystore PKCS12, com certificado válido por 10.000 dias. A chave pertence à distribuição direta do WhereIsFut e deve ser preservada nas próximas atualizações.

Execute na raiz do projeto:

```powershell
node scripts/configure-signing.mjs
```

O script cria uma senha aleatória, sem exibi-la ou passá-la na linha de comando do keytool. Os arquivos ficam fora do repositório, em `%USERPROFILE%/.android/whereisfut` no Windows ou `~/.android/whereisfut` nos demais sistemas:

- `whereisfut-release.keystore`: chave privada e certificado
- `signing.properties`: caminho, alias e senhas usados pelo Gradle
- `whereisfut-release.pem`: somente o certificado público

O diretório recebe ACL restrita ao usuário, Administradores e SYSTEM no Windows. Nos demais sistemas, o diretório usa modo 700 e os arquivos gerados usam modo 600. O Gradle lê esse arquivo privado; a variável `WHEREISFUT_SIGNING_PROPERTIES` permite escolher outro caminho fora do projeto.

Executar novamente reutiliza a mesma chave. Um estado incompleto interrompe a configuração para evitar substituir uma identidade existente. Release sem configuração de assinatura falha; não há fallback para a chave de debug. Builds de desenvolvimento continuam usando sua assinatura de debug.

Faça backup privado da pasta completa em armazenamento protegido. Guarde as senhas em um gerenciador de senhas e preserve o keystore. Não envie a pasta junto do APK e não a publique no GitHub. Para compilar em outra máquina, restaure a mesma chave e suas propriedades; confira se `storeFile` aponta para o caminho restaurado. Sem a chave original, um APK direto não consegue atualizar instalações assinadas por ela.

## Certificados e Firebase

```powershell
npx firebase-tools login
node scripts/configure-release-firebase.mjs
```

O script exige `config/firebase.online.json` apontando para `where-is-fut`, verifica o pacote Android, registra os hashes públicos SHA-1 e SHA-256 e configura Play Integrity para distribuição direta do APK:

- versão não reconhecida pela Play Store permitida
- licença da Play Store não exigida
- integridade mínima do aparelho: `MEETS_DEVICE_INTEGRITY`

A configuração segue a tabela oficial do Firebase para distribuição fora da Play Store. O script preserva certificados existentes e não ativa o enforcement de Authentication/Firestore. Valide a atestação em um aparelho físico certificado e confira as métricas antes de exigir App Check. Um emulador não substitui essa validação.

## Gerar e instalar

O Android Gradle Plugin está fixado em 9.3.2. Essa revisão corrige a falha `List.removeLast()` do Android Lint no JDK 17 presente na versão 9.3.1. As verificações de lint de release continuam habilitadas.

```powershell
flutter analyze
flutter test --concurrency=1
flutter build apk --release --dart-define-from-file=config/firebase.online.json
```

Arquivo: `build/app/outputs/flutter-apk/app-release.apk`. O APK universal inclui as arquiteturas suportadas pelo Flutter, incluindo ARM e ARM64, e usa o Firebase online. Transfira somente esse APK ao celular, abra-o e permita instalação pela origem escolhida quando o Android solicitar.

Instalações de debug usam outro certificado. A migração exige remover a versão de debug após sincronizar os rascunhos; essa remoção apaga dados locais. Os registros já sincronizados permanecem no Firebase. Não remova uma instalação com rascunhos pendentes sem recuperá-los antes.

Para próximas versões, mantenha a chave e incremente o número depois de `+` em `pubspec.yaml`. Um `versionCode` maior permite que o novo APK seja instalado como atualização da versão release anterior, preservando seus dados locais.

## Conferir o arquivo

Com `apksigner` e `zipalign` do Android SDK, execute:

```powershell
apksigner verify --verbose --print-certs build/app/outputs/flutter-apk/app-release.apk
zipalign -c -P 16 4 build/app/outputs/flutter-apk/app-release.apk
```

O SHA-256 do certificado mostrado pelo apksigner deve coincidir com o informado pelo script de assinatura. Confira também o pacote, versão, ausência de `debuggable` e presença das bibliotecas ARM/ARM64 no APK. A validação de inicialização deve usar aparelho ou emulador isolado, preservando a instalação de desenvolvimento existente.

Em 17/11/2026, o APK 0.1.0+1 passou na assinatura RSA 4096 com esquema v2, pacote esperado, target API 36, ausência de `debuggable` e alinhamento de 16 KiB. As bibliotecas ARM, ARM64 e x86_64 estão presentes. A inspeção do pacote não encontrou a chave, as propriedades privadas ou a senha da assinatura. Análise estática e 41 testes Flutter passaram.

O APK foi instalado em um AVD API 30 separado. Login online, exibição da carta e leitura de grupo privado passaram com conta fictícia. A conta e todos os seus documentos temporários foram removidos. A atestação Play Integrity em aparelho físico continua sendo uma verificação própria antes do enforcement.

O APK **0.1.1+2**, gerado em **17/11/2026**, acrescenta a confirmação de e-mail e reutiliza a mesma assinatura. Passou nas verificações de assinatura v2/RSA 4096, alinhamento de 16 KiB, pacote, target 36 e bibliotecas ARM/ARM64/x86_64. A auditoria não encontrou arquivos privados, senhas da assinatura, flags de debug ou permissão de HTTP local no release. Tamanho: **57.892.881 bytes**.

SHA-256 do arquivo:

```text
B76F18932E3B157183ED52235CFA4E3769525A055765E07FA244945942973D6A
```

O release foi instalado em AVD exclusivo e confirmou o bloqueio online antes da verificação, o link no navegador, o retorno automático, a criação do perfil, a carta Bronze e o logout. As contas e documentos temporários foram removidos; os dois usuários permanentes e seus perfis foram preservados. Consulte os resultados e limites no [relatório da confirmação](teste_confirmacao_email.md). A integração Android e a conferência do aplicativo normal com Firebase local também passaram; a atestação em aparelho físico permanece uma validação separada.

O APK **0.1.2+3**, gerado em **18/11/2026**, adiciona o painel pessoal de estatísticas e histórico paginado de partidas e o fluxo de recuperação de senha por e-mail (**Esqueci a senha**), preservando a mesma assinatura RSA 4096. Passou na auditoria de assinatura v2, alinhamento de 16 KiB, pacote `com.whereisfut.where_is_fut`, target 36, arquiteturas ARM/ARM64/x86_64 e ausência de `debuggable` ou segredos, além da atualização direta (`adb install -r`) e conferência em tela no AVD isolado. Tamanho: **58.138.873 bytes**.

SHA-256 do arquivo:

```text
7F3ABBCC9762BD3E808FFAF9E56F12038AC423B105910E48AB0AF4E79A0D9C7D
```

O APK **0.1.3+4**, gerado em **18/11/2026**, adiciona o ranking e pódio por grupo (Top 3 de **Maior Overall**, **Artilheiro**, **Garçom** e **Paredão** restritos a integrantes ativos e partidas finalizadas do grupo) e a gestão de papéis e remoção de integrantes com proteção ao proprietário nas Security Rules e limpeza automática das filas de partidas abertas. Passou na auditoria de assinatura RSA 4096/v2, alinhamento de 16 KiB, pacote `com.whereisfut.where_is_fut`, target 36, arquiteturas ARM/ARM64/x86_64 e ausência de `debuggable` ou segredos, além da conferência visual completa em tela no AVD API 30. Tamanho: **58.548.669 bytes**.

SHA-256 do arquivo:

```text
8CE45DF884EB04469837240229A8C70FB23399B2C73F5E0BD012547D226C4265
```

O APK **0.1.4+5**, gerado em **18/11/2026**, adiciona a divisão do sorteio em múltiplas equipes (**2 a 6 equipes** na interface e até **10 equipes: Time A a Time J** no motor e nas Security Rules), a seleção de **jogadores por time** (**Automático** ou **2 a 8 jogadores por time**) e o suporte a múltiplos times na súmula ao vivo. Passou na auditoria de assinatura RSA 4096/v2, alinhamento de 16 KiB, pacote `com.whereisfut.where_is_fut`, target 36, arquiteturas ARM/ARM64/x86_64 e ausência de `debuggable` ou segredos, além da conferência visual em tela no AVD API 30. Tamanho: **58.663.357 bytes**.

SHA-256 do arquivo:

```text
503957227670F61CC9A61625F2E862FC3CC9E5DD103A4BC3E74E658FA6686118
```

O APK **0.1.5+6**, gerado em **18/11/2026**, adiciona a exclusão do cadastro não confirmado na tela de confirmação (**Excluir cadastro e usar outro e-mail**) e corrige a sessão de conta removida: o app volta à tela de entrada em vez de ficar preso em “Não foi possível entrar”. Acompanha a limpeza agendada de cadastros não confirmados no GitHub Actions, que roda fora do APK. Passou na auditoria de assinatura RSA 4096/v2 com o mesmo certificado, alinhamento de 16 KiB, pacote `com.whereisfut.where_is_fut`, target 36, arquiteturas ARM/ARM64/x86_64 e ausência de `debuggable` ou segredos. Foi instalado como atualização direta da 0.1.3 no AVD exclusivo `WhereIsFut_Release_API_30`. Com o Firebase online, uma conta temporária fictícia foi criada pela interface e excluída pelo próprio app; o login da conta passou a ser recusado. Tamanho: **58.827.197 bytes**.

SHA-256 do arquivo:

```text
47603D5F3DD704033A18F780AC821C2318A8FE8E0802B7582E30A0478AE026FA
```

O APK **0.1.6+7**, gerado em **20/11/2026**, adiciona os convites por código no formato `FUT-XXXX-XXXX`:

* o código do grupo, para a turma toda e sem limite de entradas;
* o convite individual, de uso único.

Nenhum dos dois expira: valem até o organizador gerar outro ou revogar. A versão também traz a mensagem pronta para compartilhar e o preenchimento automático do código na tela **Entrar por convite**. O convite longo da 0.1.5 deixou de ser gerado, mas continua aceito. Rateio e Pix ficaram para depois.

As regras correspondentes foram publicadas em `where-is-fut` antes da release.

O APK passou na auditoria do script de publicação:

* assinatura RSA 4096/v2 com o mesmo certificado;
* alinhamento de 16 KiB;
* pacote `com.whereisfut.where_is_fut` e target 36;
* arquiteturas ARM/ARM64/x86_64;
* ausência de `debuggable` e de segredos.

Foi instalado como atualização direta da 0.1.5 no AVD exclusivo `WhereIsFut_Release_API_30`. Abriu conectado ao Firebase online, sem exceções no logcat. O fluxo de convites foi conferido em tela com Firebase local ([relatório](teste_convites_codigo.md)). Online, ele não foi exercitado por falta de uma conta confirmada disponível para o teste. Tamanho: **58.925.757 bytes**.

SHA-256 do arquivo:

```text
CD83ADAC360993247CE2D791F1AD62FEA704340882CC05CAC05B0AF9935EABD3
```

O APK **0.1.7+8**, gerado em **20/11/2026**, acompanha a primeira publicação da versão web em <https://where-is-fut.web.app> ([distribuição web](distribuicao_web.md)). No Android, não há mudança de uso. A inicialização passou a conferir se o `appId` da configuração corresponde à plataforma. A recuperação de foto ficou restrita ao Android e a leitura automática do código de convite ficou restrita aos apps nativos, sem efeito para quem usa o APK.

O APK passou na auditoria do script de publicação:

* assinatura RSA 4096/v2 com o mesmo certificado;
* alinhamento de 16 KiB;
* pacote `com.whereisfut.where_is_fut` e target 36;
* arquiteturas ARM/ARM64/x86_64;
* ausência de `debuggable` e de segredos.

Foi instalado como atualização direta da 0.1.6+7 no AVD exclusivo `WhereIsFut_Release_API_30`. Abriu conectado ao Firebase online, recusou o login de uma conta inexistente com a mensagem de credenciais (sem erro de conexão) e não registrou exceções no logcat. Análise estática e 86 testes Flutter passaram. Tamanho: **58.925.713 bytes**.

SHA-256 do arquivo:

```text
EAC19010F08D4EF5D29606BC81DA383004B5C13977513A2030DC984E453F8FBE
```

O APK **0.1.8+9**, gerado em **20/11/2026**, troca o ícone padrão do Flutter pelo escudo do WhereIsFut. O ícone é gerado por `scripts/generate-icons.ps1` a partir da arte em `favicon/`. O Android 8 ou superior usa o ícone adaptativo (`mipmap-anydpi-v26/ic_launcher.xml`, fundo `#0F162A`), com o escudo dentro da área segura de 66 dp. As versões anteriores usam `mipmap-*/ic_launcher.png`. Não há mudança de telas, regras ou dados.

O APK passou na auditoria do script de publicação:

* assinatura RSA 4096/v2 com o mesmo certificado;
* alinhamento de 16 KiB;
* pacote `com.whereisfut.where_is_fut` e target 36;
* arquiteturas ARM/ARM64/x86_64;
* ausência de `debuggable` e de segredos.

Foi instalado como atualização direta da 0.1.7+8 no AVD exclusivo `WhereIsFut_Release_API_30`. A gaveta de apps passou do ícone do Flutter para o escudo, recortado em círculo pelo launcher sem cortar o desenho. O app abriu pela gaveta na tela de entrada e não registrou exceções no logcat. Análise estática e 86 testes Flutter passaram. Tamanho: **59.432.505 bytes**.

SHA-256 do arquivo:

```text
4E8762F5079BA3ACA24F73F410E72A82FC83504BAA546E524147F18872D8DF35
```

O APK **0.1.9+10**, gerado em **25/11/2026**, é o primeiro lançado por integração única de branches paralelas (commit `33ec925`):

* **Craque da partida (MVP):** votação de 2 horas na súmula encerrada, voto único e secreto, empate dividido, bônus de +2 XP DRI e +1 XP RIT e selo no histórico.
* **Rodízio e temporadas:** "quem ganha fica" com 3 a 10 times, critérios de empate, campeão do dia, substituições e saída antecipada, encerramento de temporada, Hall da Fama e aba de vitórias no ranking.
* **Súmula, foto e carta na web:** rascunho no navegador com trava entre abas, apito liberado no primeiro toque, recorte da foto em Flutter e download da carta. No Android, o recorte e o compartilhamento continuam nativos.
* **Correção:** "+Defesa" não quebra mais em duas linhas com o texto ampliado.

As regras e os índices do Firestore foram publicados em `where-is-fut` antes da release.

O APK passou na auditoria do script de publicação:

* assinatura RSA 4096/v2 com o mesmo certificado;
* alinhamento de 16 KiB;
* pacote `com.whereisfut.where_is_fut` e target 36;
* arquiteturas ARM/ARM64/x86_64;
* ausência de `debuggable` e de segredos.

Foi instalado como atualização direta da 0.1.8+9 no AVD exclusivo `WhereIsFut_Release_API_30`. Abriu conectado ao Firebase online, recusou o login de uma conta inexistente com a mensagem de credenciais e não registrou exceções no logcat. No código integrado, a análise estática, 125 testes Flutter e 73 testes de regras passaram, e a conferência em tela foi feita no Android e na web com Firebase local. Tamanho: **59.842.545 bytes**.

SHA-256 do arquivo:

```text
CD0E8E0CF804C60998E7AC6431B772251ACA960FFA84D6C64EEC30C6AD5FFCA1
```

O APK **0.2.0+11**, gerado em **25/11/2026**, integra as branches de acabamento e de estilo novo da interface (commit `9348821`), com **61.300.685 bytes**:

* **Visual novo:** boas-vindas com **Criar conta** e **Já tenho conta**, tela inicial com a carta no topo (anel de Overall e atributos), cards de grupo com capa de campo, **Minha carta** redesenhada e a evolução das cartas em tela cheia.
* **Compartilhamento:** arte de stories (1080 × 1920) com marca, nível, carta, números e o endereço do site, e legenda com o link.
* **Súmula:** aviso com **Desfazer** e vibração ao registrar lances, placar animado, relógio estável e retorno ao resumo ao encerrar.
* **Rodízio:** cada queda vencida conta como vitória no XP e o teto por atributo sobe 1 a cada 2 quedas jogadas, até 8. A carreira registra quedas jogadas e vencidas.
* **Correções:** textos do Material em português, plurais, decimal com vírgula e carregamento do site sem tela branca.

As regras do Firestore foram publicadas em `where-is-fut` antes da release. Elas aceitam o recibo no formato anterior para APKs antigos em partidas sem rodízio; com rodízio, a atualização é necessária.

O APK passou na auditoria do script de publicação:

* assinatura RSA 4096/v2 com o mesmo certificado;
* alinhamento de 16 KiB;
* pacote `com.whereisfut.where_is_fut` e target 36;
* arquiteturas ARM/ARM64/x86_64;
* ausência de `debuggable` e de segredos.

Foi instalado como atualização direta da 0.1.8+9 no AVD exclusivo `WhereIsFut_Release_API_30`. Abriu nas boas-vindas conectado ao Firebase online, recusou o login de uma conta inexistente com a mensagem de credenciais e não registrou exceções no logcat. No código integrado, a análise estática, 152 testes Flutter e 75 testes de regras passaram; as integrações Android e a conferência em tela no Android e na web foram feitas com Firebase local na branch, com o mesmo código.

SHA-256 do arquivo:

```text
FA55558294E5984765A09EDF83AC84F5DC6C3725BF3B7C33367981E2AF53623C
```

O APK **0.2.1+12**, gerado em **25/11/2026**, integra as branches da carta com foto e do cache de grupos (commit `1c63398`), com **61.399.033 bytes**:

* **Carta:** foto em faixa diagonal com filete na cor do nível, Overall livre no canto, atributos em 3 × 2 com o rótulo acima do valor, borda dupla metálica com sombra e `WHEREISFUT` no rodapé.
* **Prévia da foto:** depois do recorte, a folha **Assim ficará sua carta** permite usar a foto, escolher outra ou cancelar mantendo a anterior, inclusive para a foto recuperada após o Android encerrar o app.
* **Grupos:** lista, detalhes, integrantes, ranking e Hall da Fama reabrem na hora com a cópia em memória da sessão, apagada ao trocar de conta; lista, detalhes e ranking são lidos em paralelo.

As regras do Firestore não mudaram nesta versão.

O APK passou na auditoria do script de publicação (assinatura RSA 4096/v2 com o mesmo certificado, alinhamento de 16 KiB, pacote `com.whereisfut.where_is_fut`, target 36, arquiteturas ARM/ARM64/x86_64, ausência de `debuggable` e de segredos). Foi instalado como atualização direta da 0.2.0+11 no AVD exclusivo `WhereIsFut_Release_API_30`. Abriu nas boas-vindas conectado ao Firebase online, recusou o login de uma conta inexistente com a mensagem de credenciais e não registrou exceções no logcat. No código integrado, a análise estática e 166 testes Flutter passaram; na integração, os roteiros web base, de grupos e de foto e carta passaram com Firebase local, e a conferência no Android cobriu início, carta, grupo, ranking e reabertura do grupo. A folha de prévia não foi aberta pelo seletor nativo no AVD, cuja câmera e seletor de arquivos não responderam; no Android ela foi coberta pelos testes de widget.

SHA-256 do arquivo:

```text
461BB00BA684A209850EDB76510D8D4E608A1605DD0749A61F02AB30FEA1793D
```

O APK **0.2.2+13**, gerado em **26/11/2026**, integra a branch das lacunas de CRUD (commit `c6d44b7`), com **61.513.777 bytes**:

* **Grupos:** proprietário e administradores editam nome, local, dia e horário, sem mudar o fuso. O proprietário transfere o grupo a um integrante ativo e continua como administrador. Quem saiu ou foi removido volta somente com convite individual.
* **Partidas:** antes do início, os responsáveis editam data e vagas, sem ficar abaixo dos confirmados e promovendo a fila nas vagas novas, ou cancelam a partida, que é apagada da lista do grupo.
* **Conta:** exclusão da conta confirmada no fim de **Meu perfil**, com a senha. Retira a pessoa das listas abertas, anonimiza os vínculos como "Conta excluída" e apaga perfil, foto e login. Proprietários precisam transferir o grupo antes.

As regras do Firestore mudaram e foram publicadas em `where-is-fut` antes do APK. Detalhes e limitações em [crud_lacunas.md](crud_lacunas.md).

O APK passou na auditoria do script de publicação (assinatura RSA 4096/v2 com o mesmo certificado, alinhamento de 16 KiB, pacote `com.whereisfut.where_is_fut`, target 36, arquiteturas ARM/ARM64/x86_64, ausência de `debuggable` e de segredos). Foi instalado como atualização direta da 0.2.1+12 no AVD exclusivo `WhereIsFut_Release_API_30`. Abriu nas boas-vindas conectado ao Firebase online, recusou o login de uma conta inexistente com a mensagem de credenciais e não registrou exceções no logcat.

No código integrado passaram:

* a análise estática e os 171 testes Flutter;
* 82 testes de regras;
* as integrações `firebase_emulators_test` e `live_match_test` no AVD com Firebase local;
* a conferência em tela no Android, que cobriu todos os fluxos novos com fonte 1,3, sem conexão e com troca de conta;
* os roteiros web base e de grupos, em release e debug.

SHA-256 do arquivo:

```text
2F94B8BFA65DB6ADAF2C95295898A54000DE0C512650DF8DC71CB027CAD0777B
```

O APK **0.2.3+14**, gerado em **27/11/2026**, integra as branches `fix/iphone-voltar` e `feat/sair-excluir-grupo` (commit da versão `c6e37f1`), com **61.546.577 bytes**:

* **Sair do grupo:** jogadores e administradores saem pelo fim de **Meu grupo**. A presença nas listas abertas é cancelada antes, com a fila promovida, e a volta exige convite individual. Se a confirmação da gravação se perder na reconexão, o app confere o vínculo no servidor antes de mostrar erro.
* **Excluir o grupo:** o proprietário exclui numa tela própria, digitando o nome do grupo (sem diferenciar maiúsculas e acentos). Os códigos são revogados, todos os vínculos desativados e o grupo apagado junto com o vínculo do proprietário. Sozinho no grupo, o proprietário sai excluindo. A exclusão da conta passa a sugerir excluir o grupo.
* **Voltar no iPhone (web):** o app não cria entradas no histórico do navegador no iPhone, e o gesto da lateral passa a ser a transição do iOS do próprio app. No Android nada muda.

As regras do Firestore mudaram e foram publicadas em `where-is-fut` antes do APK. Detalhes e limitações em [sair_excluir_grupo.md](sair_excluir_grupo.md).

O APK passou na auditoria do script de publicação (assinatura RSA 4096/v2 com o mesmo certificado, alinhamento de 16 KiB, pacote `com.whereisfut.where_is_fut`, target 36, arquiteturas ARM/ARM64/x86_64, ausência de `debuggable` e de segredos). Foi instalado como atualização direta da 0.2.2+13 no AVD exclusivo `WhereIsFut_Release_API_30`. Abriu nas boas-vindas conectado ao Firebase online, recusou o login de uma conta inexistente com a mensagem de credenciais e não registrou exceções no logcat.

No código integrado passaram:

* a análise estática e os 191 testes Flutter;
* 85 testes de regras e 4 testes do relatório da conferência web;
* as integrações `firebase_emulators_test` e `live_match_test` no AVD com Firebase local;
* a conferência em tela no Android: o jogador inscrito numa lista aberta saiu (presença cancelada e vínculo inativo), e o organizador excluiu o grupo com o jogador ainda vinculado, com fonte 1,3 e teclado aberto (grupo apagado e vínculos inativos);
* os roteiros web em release: base, grupos, saída, exclusão, voltar no iPhone (simulado) e voltar do navegador.

O gesto do Safari num iPhone real não é automatizável no Windows e não foi conferido.

SHA-256 do arquivo:

```text
788459BC3317C38A46EA21AB8D6208F7CEC60F75209D8FA4797B3CD8F78F5C27
```

O APK **0.2.4+15**, gerado em **28/11/2026**, integra a branch `feat/privacidade-publica` (commit da versão `264d63a`), com **61.563.221 bytes**. Antes dela, a `main` já tinha recebido sem versão nova o backup semanal do Firestore, as actions fixadas por SHA com Dependabot e o texto da política, que entram nas notas desta Release:

* **Política de privacidade pública:** `web/privacidade.html`, servida em <https://where-is-fut.web.app/privacidade.html>, passa a ser a versão oficial do texto. O app abre a página pelo link no cadastro e no fim de **Meu perfil** (`url_launcher`); sem navegador, mostra o endereço com a opção de copiar.
* **Cabeçalhos de segurança do site:** `X-Frame-Options: DENY` e `frame-ancestors 'none'` nas páginas, `nosniff` e `Referrer-Policy` em todos os arquivos. Os caminhos reservados do Firebase em `/__/` não recebem a proteção contra enquadramento.

As regras do Firestore não mudaram.

O APK passou na auditoria do script de publicação (assinatura RSA 4096/v2 com o mesmo certificado, alinhamento de 16 KiB, pacote `com.whereisfut.where_is_fut`, target 36, arquiteturas ARM/ARM64/x86_64, ausência de `debuggable` e de segredos). Foi instalado como atualização direta da 0.2.3+14 no AVD exclusivo `WhereIsFut_Release_API_30`. Recusou o login de uma conta inexistente com a mensagem de credenciais, o que confirma o Firebase online; o link do cadastro abriu a política publicada no Chrome, e o voltar retornou ao app. O logcat não registrou exceções.

No código integrado passaram:

* a análise estática e os 193 testes Flutter;
* os 90 testes de backend (regras, limpeza e backup);
* a integração `firebase_emulators_test` no AVD com Firebase local. A primeira execução falhou ao procurar a prévia da foto logo depois da compilação; a segunda passou, e a mesma suíte passou na `main` anterior, sem a branch;
* a conferência em tela no Android com Firebase local: os links do cadastro e de **Meu perfil**, com fonte 1,0 e 1,3, abriram `where-is-fut.web.app/privacidade.html` no Chrome;
* os roteiros web da privacidade (46/46) e base (45/45) em release, servidos pelo emulador de Hosting.

O link de **Meu perfil** não foi conferido no APK release, porque exige uma conta online confirmada. O iPhone real não foi conferido.

SHA-256 do arquivo:

```text
E8420DAF41B333119F3F6043EC7F50EF759FCD755B9C49DB78D27A8383B352A6
```

O APK **0.3.0+16**, gerado em **28/11/2026**, integra as branches `feat/abrir-local-mapa`, `feat/partida-semanal`, `feat/lembretes-locais`, `test/integracao-sumula-aviso` e `test/integracao-cadastro` (commit da versão `2a1f05e`), com **62.333.638 bytes**:

* **Partida toda semana:** chave no formulário do grupo, com vagas; a partida `semanal_AAAAMMDD` nasce quando um responsável abre o grupo, 3 dias antes do horário, sem duplicar nem recriar a semana cancelada. **Criar partida** sugere a próxima data do horário semanal. Ver [partida semanal](partida_semanal.md).
* **Lembretes no celular:** presença 24 h antes para quem não está na lista e craque 30 min antes do fim da votação, agendados no aparelho (`flutter_local_notifications` 22.3.3, horário inexato). Permissões novas: `POST_NOTIFICATIONS`, `VIBRATE` e `RECEIVE_BOOT_COMPLETED`; sem alarme exato. Ver [lembretes locais](lembretes_locais.md).
* **Local no mapa:** o local do grupo abre no Google Maps ou no Waze, ou é copiado; o campo do formulário sugere rua, bairro e cidade.
* **Política de privacidade:** seção dos lembretes, versão de 28/11/2026.
* **Testes de integração:** a súmula esperava o aviso de lance sumir antes de tocar em botões, e o cadastro fecha o teclado preso de execuções interrompidas.

As regras do Firestore mudaram (campo `recorrencia` do grupo) e precisam ser publicadas em `where-is-fut` antes do APK.

O APK passou na auditoria do script de publicação (assinatura RSA 4096/v2 com o mesmo certificado, alinhamento de 16 KiB, pacote `com.whereisfut.where_is_fut`, target 36, arquiteturas ARM/ARM64/x86_64, ausência de `debuggable` e de segredos). O ícone `ic_notificacao` está no APK release. Foi instalado como atualização direta da 0.2.4+15 no AVD exclusivo `WhereIsFut_Release_API_30`; recusou o login de uma conta inexistente com a mensagem de credenciais, o que confirma o Firebase online. O logcat não registrou exceções.

No código integrado passaram:

* a análise estática e os 227 testes Flutter;
* os 96 testes de backend (regras, limpeza e backup);
* as integrações `firebase_emulators_test` e `live_match_test` no AVD com Firebase local;
* a conferência em tela no Android com Firebase local: convite dos lembretes na tela inicial, local tocável nos detalhes e formulário com a dica do local e a chave da partida semanal, com fonte 1,0 e 1,3;
* os roteiros web base (45/45), grupos (64/64), mapa (41/41), partida semanal (33/33) e privacidade (46/46) em release.

Os lembretes, a partida semanal e o mapa não foram conferidos no APK release com conta online, porque exigem uma conta confirmada. O pedido de permissão do Android 13 ou mais novo e o iPhone real não foram conferidos.

SHA-256 do arquivo:

```text
C92A116798646E2E7A0D6627676DF75A86FD400783DB73605B012682C4B37D33
```

O APK **0.3.1+17**, gerado em **29/11/2026**, integra a branch `feat/convite-link` (commit da versão `051afc2`), com **62.368.238 bytes**:

* **Convite por link:** a mensagem compartilhada traz `https://where-is-fut.web.app/convite/FUT-XXXX-XXXX`. O app Android abre direto em **Entrar por convite**, com o código preenchido (App Links verificados por `/.well-known/assetlinks.json`, plugin `app_links` 7.2.2). Sem o app, abre o site. O convite fica guardado no aparelho por até 7 dias, durante o cadastro e a confirmação do e-mail. Ver [convite por link](convite_por_link.md).
* **Download:** a mensagem aponta para a Release mais recente no GitHub, agora que o repositório é público.
* **Site:** páginas `/convite/...` com os mesmos cabeçalhos de segurança da página inicial.

As regras do Firestore não mudaram. O site foi publicado antes da instalação do APK, porque a verificação do domínio acontece na instalação.

O APK passou na auditoria do script de publicação (assinatura RSA 4096/v2 com o mesmo certificado, alinhamento de 16 KiB, pacote `com.whereisfut.where_is_fut`, target 36, arquiteturas ARM/ARM64/x86_64, ausência de `debuggable` e de segredos). O manifesto do APK traz o filtro `autoVerify` para `where-is-fut.web.app` com o prefixo `/convite/`. Foi instalado como atualização direta da 0.3.0+16 no AVD exclusivo `WhereIsFut_Release_API_30`:

* o Android verificou o domínio (estado `always` em `dumpsys package d`) e a API Digital Asset Links do Google reconheceu a declaração do site;
* o link aberto sem indicar o aplicativo, como faz o WhatsApp, abriu o app direto, sem o seletor, nas boas-vindas com o aviso do convite;
* o login de uma conta inexistente foi recusado com a mensagem de credenciais, o que confirma o Firebase online;
* o logcat não registrou exceções.

No código integrado, idêntico ao da branch validada, passaram a análise estática e os 237 testes Flutter. Na branch passaram também a integração `firebase_emulators_test`, a conferência em tela no Android com Firebase local e os roteiros web do convite por link (68/68) e base (45/45).

A entrada num grupo pelo link não foi conferida no APK release com conta online, porque exige uma conta confirmada. O WhatsApp real e o iPhone real não foram conferidos.

SHA-256 do arquivo:

```text
DE645E76C2577EF9D04420E9227F79E6CA18ACBD0919BBD49C0A05F8DCB5F629
```

O APK **0.4.0+18**, gerado em **29/11/2026**, integra as branches `feat/sorteio-panelinhas`, `feat/conquistas`, `feat/compartilhar-lista`, `feat/retrospectiva-temporada`, `feat/fotos-no-grupo` e `docs/melhorias-futuras` (commit da versão `bc42518`), com **62.943.846 bytes**:

* **Lista e times no WhatsApp:** **Compartilhar lista** na presença (lista numerada com vagas livres, goleiros e espera) e **Compartilhar times** depois do sorteio, para enviar ou copiar.
* **Separar panelinhas:** opção ligada por padrão no sorteio; evita repetir as duplas das últimas 5 partidas, com até 1 ponto de força a mais por jogador.
* **Foto nos times:** a foto de perfil aparece na bolinha de cada jogador, com a força num selo.
* **Conquistas:** 14 conquistas por grupo em **Ranking → Conquistas**, com progresso e quem da turma já conseguiu.
* **Retrospectiva da temporada:** páginas no estilo stories com a carta atual e uma arte de 1080 × 1920 para compartilhar.
* **Política de privacidade:** versão de 29/11/2026; a foto passa a ser vista pelos integrantes ativos dos grupos. Ver [funcionalidades complementares](funcionalidades_complementares.md#8-melhorias-de-29112026).

As regras e os índices do Firestore mudaram (`groups/{g}/fotos/{uid}` e a isenção de indexação do JPEG) e foram publicados em `where-is-fut` antes do APK.

O APK passou na auditoria do script de publicação (assinatura RSA 4096/v2 com o mesmo certificado, alinhamento de 16 KiB, pacote `com.whereisfut.where_is_fut`, target 36, arquiteturas ARM/ARM64/x86_64, ausência de `debuggable` e de segredos). Foi instalado como atualização direta da 0.3.1+17 no AVD exclusivo `WhereIsFut_Release_API_30` (versionCode 18, sem `debuggable`); recusou o login de uma conta inexistente com a mensagem de credenciais, o que confirma o Firebase online. O logcat não registrou exceções.

No código integrado passaram:

* a análise estática e os 265 testes Flutter;
* os 101 testes de backend (regras, com os novos das fotos do grupo, limpeza e backup);
* as integrações `firebase_emulators_test` e `live_match_test` no AVD com Firebase local.

A conferência em tela foi feita no código das branches juntas, idêntico ao integrado exceto por `docs/funcionalidades_complementares.md`: no Android com Firebase local (sorteio, lista e times no WhatsApp, fotos nos times inclusive para o jogador e depois de inativar um integrante, conquistas, retrospectiva atual e encerrada, sem conexão e recuperação, fonte 1,0 e 1,3) e na web com os roteiros base (45/45), grupos (64/64), privacidade (46/46) e o das telas novas (60/60, em release e debug).

As funções novas não foram conferidas no APK release com conta online, porque exigem uma conta confirmada. O iPhone real não foi conferido.

SHA-256 do arquivo:

```text
3AB591FFE53433C911EB9539723F4983EA481EB1165F11BDC4F0AE7670E1764F
```

## Publicar no GitHub Releases

Cada nova alteração validada deve atualizar a versão em `pubspec.yaml`, recompilar o APK release assinado e publicar (ou atualizar) uma release em `https://github.com/alexbest22/WhereIsFut/releases` para download direto do aplicativo, descrevendo em português tudo o que foi adicionado naquela versão:

```powershell
npm run release:audit -- --notes-file .dart_tool/verification/release-notes.md
npm run release:publish -- --notes-file .dart_tool/verification/release-notes.md
```

O script `scripts/publish-release.mjs` valida automaticamente o alinhamento de 16 KiB (`zipalign`), a assinatura RSA 4096 com APK Signature Scheme v2 (`apksigner`), a correspondência do certificado com `whereisfut-release.pem`, o pacote `com.whereisfut.where_is_fut`, a versão em `pubspec.yaml`, as arquiteturas `arm64-v8a`/`armeabi-v7a`, a ausência de `debuggable` e a ausência de segredos no pacote antes de enviar `WhereIsFut-v<versao>+<build>.apk` e seu `.sha256` para o GitHub Releases.

## Futura publicação na Play Store

A assinatura do APK direto e a chave de upload da Play Store são conceitos diferentes. Ao adotar Play App Signing, decida como preservar a mesma identidade caso precise atualizar instalações diretas pelo Google Play. O certificado da assinatura de distribuição gerida pela Play Store também precisará ser registrado no Firebase.

Política de privacidade, exclusão de conta/dados, declarações da loja, testes exigidos e revisão da Google Play continuam sendo etapas próprias da publicação na loja.

## Referências

- [Build e release Android no Flutter](https://docs.flutter.dev/deployment/android)
- [Assinatura de aplicativos Android](https://developer.android.com/studio/publish/app-signing)
- [Play Integrity e distribuição externa no Firebase](https://firebase.google.com/docs/app-check/android/play-integrity-provider)
- [Correções do Android Gradle Plugin 9.3](https://developer.android.com/build/releases/agp-9-3-0-release-notes)
