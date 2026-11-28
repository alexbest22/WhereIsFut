# Política de privacidade do WhereIsFut

A versão oficial fica em [`web/privacidade.html`](../web/privacidade.html), publicada em <https://where-is-fut.web.app/privacidade.html> junto com o site. O app abre essa página na tela de cadastro e em **Meu perfil** ([`privacy_policy_link.dart`](../lib/core/presentation/privacy_policy_link.dart)).

Mantenha uma única cópia do texto: altere somente o HTML, atualize a data da versão no topo da página e cite a mudança nas notas da Release. A página é estática e não carrega o Flutter, então abre rápido e funciona mesmo quando o app web falha.

Ao mudar o funcionamento do app, confira se a política continua correta, principalmente:

* dados coletados e quem vê cada um (regras do Firestore e telas);
* serviços de terceiros (Firebase, App Check, GitHub);
* retenção após a exclusão de conta e prazo das cópias de segurança ([backup do Firestore](backup_firestore.md));
* contato do responsável e regra de idade.
