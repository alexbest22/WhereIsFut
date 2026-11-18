# Validação da confirmação de e-mail

## Ambiente e escopo

Conferência do aplicativo normal realizada em **17/11/2026**, em checkout separado do painel de estatísticas. O Authentication e o Firestore locais usam o projeto fictício `demo-whereisfut-email`, portas `9199` e `8180`, e host Android `10.0.2.2`.

O AVD exclusivo `WhereIsFut_Email_API_30` usa Android 11/API 30, resolução 540 × 960, densidade 240, 1536 MB de RAM e duas CPUs. Nesta execução, o dispositivo foi `emulator-5570`. Nenhum emulador ou aplicativo do trabalho de estatísticas foi interrompido.

## Conferência no aplicativo normal

| Cenário | Resultado |
| --- | --- |
| Cadastro | Conta fictícia criada pela interface; apareceu a tela de confirmação antes do perfil. |
| Envio | O aplicativo solicitou um link ao Authentication Emulator; o reenvio permaneceu desabilitado durante a contagem. |
| Conferência antes do link | A consulta informou que o e-mail ainda não estava confirmado e manteve o bloqueio. |
| Sem conexão | Wi-Fi e dados foram desativados somente no AVD exclusivo. A consulta exibiu falha e permitiu tentar novamente. |
| Recuperação | A rede foi restaurada; uma nova consulta voltou a informar corretamente que faltava confirmar. |
| Reenvio | Após o intervalo, outro código foi gerado pelo próprio aplicativo. Os dois envios foram encontrados no emulador. |
| Link | O link fictício foi aberto no navegador do AVD, que confirmou o endereço. |
| Retorno | Ao retornar ao aplicativo, a sessão renovou o token e abriu automaticamente o cadastro do perfil. |
| Perfil e carta | O perfil foi salvo pela interface. A tela de grupos exibiu a carta Bronze, Overall 60 e os seis atributos em 60. |
| Navegação e leitura | A rolagem permitiu acessar os controles inferiores; mensagens e botões permaneceram legíveis, sem sobreposição. |

As capturas e hierarquias foram examinadas. O teste usa o aplicativo normal e SDKs reais conectados aos emuladores. Não usa doubles da interface de autenticação. O emulador não envia mensagens a uma caixa postal real.

## Automação

A análise estática e os testes Flutter verificam a sessão, envio, reenvio, retomada do aplicativo, falhas e descarte de respostas após logout. Os testes de regras incluem tokens com claim ausente ou falsa, mesmo com perfil, vínculo ou papel de mesário legítimos.

Um cenário com os SDKs do Firebase nos emuladores confirmou cadastro, negação de leitura/escrita antes do link, consumo do código, renovação de `email_verified` e criação do perfil permitida.

A primeira execução da integração Android identificou uma espera insuficiente no próprio teste: `pumpAndSettle` não aguarda uma requisição de rede sem frames agendados. A conferência da mensagem passou a aguardar explicitamente o widget esperado. A repetição completa passou no mesmo AVD, com dois cadastros confirmados, perfil/foto, carta, grupo, convite, promoção observada ao vivo e disputa concorrente pela última vaga. O seletor de fotos é substituído na integração; a compressão e os SDKs são nativos.

## Evidências locais

Arquivos em `.dart_tool/verification/`, ignorados pelo Git:

- `email-android-unverified.png`: cadastro bloqueado e intervalo de reenvio.
- `email-android-still-unverified.png`: consulta antes da confirmação.
- `email-android-offline.png`: falha durante a consulta sem rede.
- `email-android-resent.png`: solicitação de reenvio.
- `email-android-browser-confirmation.png`: confirmação pelo navegador local.
- `email-android-profile.png` e `email-android-after-confirmation.png`: perfil e carta após confirmar.
- `email-publish-analyze.log`, `email-publish-flutter-tests.log` e `email-rules-tests.log`: análise limpa, 44 testes Flutter e 43 testes de regras aprovados.
- `email-android-integration-fixed.log`: integração Android completa aprovada.
- `email-release-build.log`, `email-release-signature.log`, `email-release-badging.log` e `email-release-manifest.log`: APK assinado 0.1.1+2 compilado e auditado.

## Firebase online e contas permanentes

As duas contas permanentes fornecidas para testes foram identificadas antes da publicação. Seus UIDs e hashes dos perfis ficam em registro local fora do Git, sem senhas. Não devem ser excluídas, recriadas ou incluídas na limpeza das fixtures.

A conferência local não comprova a entrega de uma mensagem em uma caixa postal real, a atestação Play Integrity em aparelho físico ou os fluxos do painel de estatísticas mantido no outro checkout. Os resultados online e do APK assinado precisam ser registrados separadamente quando executados.


## Publicação e release online

O PR #1 foi integrado à main remota em 17/11/2026, preservando um arquivo por commit. Somente as regras do Firestore foram publicadas em `where-is-fut`; a leitura posterior do ruleset confirmou correspondência com o código revisado. O trabalho de estatísticas do outro checkout permaneceu separado.

O APK assinado **0.1.1+2** passou na verificação v2/RSA 4096, comparação do certificado anterior, alinhamento de 16 KiB, pacote, target 36, arquiteturas ARM/ARM64/x86_64 e inspeção de arquivos/senhas privados e flags de desenvolvimento. SHA-256: `B76F18932E3B157183ED52235CFA4E3769525A055765E07FA244945942973D6A`.

Esse APK foi instalado no AVD exclusivo, com os SDKs conectados ao Firebase online. Uma conta temporária confirmou os seguintes comportamentos:

- Leitura e criação de perfil negadas antes da confirmação.
- Login no release exibindo a tela de confirmação e solicitando o envio pelo Authentication.
- Consulta manual mantendo o bloqueio antes do link.
- Link real do projeto aberto no navegador; clique em **Concluir a verificação** e confirmação do endereço pelo Firebase.
- Retorno automático ao aplicativo, renovação do token e abertura do cadastro do perfil.
- Perfil salvo, carta Bronze com Overall 60 exibida na lista de grupos e na tela da carta, e logout.
- Leitura posterior pelo SDK confirmando nome do perfil, claim verificada e carreira inicial com zero partidas.

Para conferir o navegador sem depender de uma caixa postal fictícia, um link de teste da conta temporária foi obtido pela API administrativa com `returnOobLink`. O endereço não foi marcado como confirmado pelo Admin SDK: a confirmação ocorreu na página hospedada do Firebase. A entrega da mensagem a uma caixa postal real não foi verificada.

Uma solicitação imediata de segundo link recebeu `TOO_MANY_ATTEMPTS_TRY_LATER`. A validação respeitou o intervalo antes de prosseguir. A página online exige clicar no botão de conclusão; apenas abri-la não confirma o e-mail. Esse passo foi incluído na conferência. O carregamento assíncrono da carta também foi aguardado antes da captura.

As identidades e os documentos temporários criados em cada tentativa foram removidos. A comparação final confirmou os mesmos UIDs e hashes dos dois perfis permanentes, sem alterações nas contas fornecidas. Ambas continuam sem pré-confirmação administrativa e devem confirmar o endereço para usar as operações protegidas.

Evidências adicionais em `.dart_tool/verification/`: `email-deploy-rules.log`, `online-after-release.json`, `email-release-audit.json`, `email-release-online-native-final.log` e capturas `email-release-online-unverified.png`, `email-release-online-browser-confirmed.png`, `email-release-online-groups.png` e `email-release-online-card.png`.
