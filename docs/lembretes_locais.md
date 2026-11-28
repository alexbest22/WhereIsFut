# Lembretes no celular

Notificações agendadas no próprio aparelho Android, sem servidor de push (o plano Spark não tem Cloud Functions). São dois lembretes:

* **Presença:** "Pelada amanhã às 19:00 — Nossa turma: confirme sua presença na lista." Dispara **24 h antes** da partida aberta, só para quem ainda não está na lista (nem confirmado, nem na espera).
* **Craque:** "Votação do craque fecha às 21:10 — Nossa turma: vote no craque da partida." Dispara **30 min antes** de a votação (2 h após o encerramento) fechar, só para quem estava entre os confirmados e ainda não votou.

Lembrete cujo horário já passou não é disparado com atraso. Tocar na notificação abre o app.

## Como a pessoa ativa

* **Convite na tela inicial** (só com pelo menos um grupo): **Ativar lembretes** liga os dois; **Agora não** dispensa. O convite não volta depois de respondido.
* **Meu perfil → Lembretes no celular:** um interruptor para cada lembrete.
* Os lembretes começam desligados. A permissão de notificação (Android 13 ou mais novo) só é pedida ao ligar algum deles; se for negada, eles continuam desligados e o app explica onde liberar.
* Na web e no Safari do iPhone a opção não aparece: sem servidor de push, a página fechada não dispara nada.

## Funcionamento

* **Reconciliação:** a cada carga da lista de grupos (abertura do app, atualização manual, volta de outra tela), depois de confirmar ou cancelar presença e depois de votar, o app refaz a lista inteira de lembretes pendentes com IDs estáveis por tipo e partida. Repetir não duplica.
* **Dados lidos:** uma consulta por grupo (partidas de até 8 h atrás em diante, no máximo 20) e, só para a votação ainda aberta, a leitura do próprio voto (`mvpVotes/{uid}`, já permitida ao titular). Com os lembretes desligados, nada é lido. Sem mudança nas regras.
* **Sem conexão:** os lembretes já agendados ficam como estão; a próxima carga com conexão os refaz.
* **Troca de conta ou saída:** os lembretes da conta anterior são apagados. Na abertura do app eles são mantidos.
* **Horário:** inexato (`inexactAllowWhileIdle`), sem a permissão de alarme exato, restrita pela Play a apps de alarme e agenda. O Android pode atrasar alguns minutos; por isso o texto do craque diz a hora em que a votação fecha, e não "em 30 min".
* **Preferências:** arquivo `lembretes.json` no armazenamento do app, só no aparelho.

## Android

* `flutter_local_notifications` **^22.3.3**: a linha 23 exige `compileSdk` 37, que o Flutter atual (36) ainda não usa.
* `build.gradle.kts`: *core library desugaring* (`desugar_jdk_libs` 2.1.4), exigido pelo plugin.
* `AndroidManifest.xml`: `RECEIVE_BOOT_COMPLETED` e os receptores do plugin, para reagendar após reiniciar ou atualizar o app. `POST_NOTIFICATIONS` vem do plugin. Não há `SCHEDULE_EXACT_ALARM` nem `USE_EXACT_ALARM`.
* Ícone `res/drawable/ic_notificacao.xml` (bola de uma cor só; o ícone colorido do app aparecia como círculo cinza) protegido da redução de recursos do release por `res/raw/keep.xml`.

## Validação (28/11/2026)

* `flutter analyze` sem problemas; `flutter test --concurrency=1` com 208 testes, incluindo 15 novos em `test/features/reminders_test.dart` (regras de horário e público, ID estável, preferências, serviço com troca de conta, falta de conexão e permissão negada, convite e interruptores).
* Android (app normal em debug, Firebase local, AVD `WhereIsFut_Leve_API_30`, com partidas fictícias de horário próximo): convite e ativação; alarmes registrados no Android nos horários planejados; as duas notificações na bandeja (atrasos de 30 s e 1 min 18 s); tocar abre o app; confirmar presença remove o lembrete e cancelar o traz de volta; sair apaga todos; entrar de novo os recria; ícone novo na barra e na notificação; "Agora não"; convite e interruptores com fonte 1,3. Logcat sem exceções nem `RenderFlex`. Evidências com prefixo `lembretes-local-`.
* Web: compilação sem os módulos do Android; roteiro base 45/45 e roteiro da privacidade 46/46, sem alertas no console.
* Integração Android (mesmo AVD, com o convite dos lembretes visível na tela inicial): `firebase_emulators_test.dart` e `live_match_test.dart` passaram. O app normal foi reinstalado no AVD ao final.

**Não validado:** o pedido de permissão do Android 13 ou mais novo (os AVDs disponíveis são API 30, em que a permissão é concedida na instalação), o lembrete após reiniciar o aparelho, aparelho físico (economia de bateria de fabricantes pode atrasar ou bloquear alarmes) e o APK release.
