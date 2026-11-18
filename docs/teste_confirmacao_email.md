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
