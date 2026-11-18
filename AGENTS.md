# Instruções para agentes do WhereIsFut

## Commits

Antes de sugerir ou executar um `git commit` neste repositório, leia e siga integralmente [docs/padrao_commits_ia.md](docs/padrao_commits_ia.md).

Cada novo commit deve alterar exatamente um arquivo. Separe arquivos relacionados em commits individuais e confira o staging antes de cada commit. Aplique esta regra daqui em diante, preservando o histórico já publicado.

Esse documento é a fonte das regras de mensagens em português do Brasil, Conventional Commits, separação de responsabilidades, revisão das alterações, validações prévias e proteção de segredos. Consulte-o novamente antes de cada commit para aplicar sua versão atual.

## Contexto compartilhado e trabalho em paralelo

Este arquivo é o ponto de entrada para agentes em outros chats. Consulte também o [README](README.md), a [distribuição Android](docs/distribuicao_android.md) e o documento da funcionalidade em andamento. Não presuma acesso ao histórico de outra conversa.

Pode haver outro agente trabalhando no mesmo repositório. Antes de editar, compilar, testar, instalar aplicativos ou publicar alterações:

* Confira `git status --short`, `git diff` e `git worktree list`; preserve alterações de outros chats.
* Use um checkout/worktree separado quando as tarefas disputarem os mesmos arquivos ou artefatos de build. A conversa de confirmação de e-mail já adotou esse isolamento.
* Confira dispositivos, portas e processos antes de iniciar ou encerrar emuladores. Não interrompa a suíte Firebase, o AVD ou a instalação usados por outro trabalho.
* Resultados de teste pertencem ao checkout, estado do código, ambiente e APK efetivamente testados. Mudanças de outro chat podem invalidar a correspondência entre um log antigo e o código atual.

## Ordem das funcionalidades complementares

Siga [funcionalidades_complementares.md](docs/funcionalidades_complementares.md): painel de estatísticas e histórico → ranking por grupo e gestão de integrantes → rateio e convites por link → MVP → rodízio e temporadas.

A súmula já possui rascunho offline e sincronização idempotente. Offline permanece na cobertura de regressão, fora do backlog de implementação. Preserve os testes de persistência, recuperação, isolamento por conta/projeto/partida e sincronização sem duplicação.

## Contas permanentes de testagem

As contas de teste fornecidas pelo usuário são permanentes. Consulte o registro local `info/whereisfut-protected-test-accounts.json` no diretório retornado por `git rev-parse --git-common-dir`; ele é compartilhado pelos worktrees e fica fora do versionamento.

Não excluir nem recriar essas identidades do Authentication ou seus perfis, não redefinir suas senhas e não incluí-las na limpeza dos testes. Limpezas devem atingir apenas registros temporários criados pela própria execução. Na ausência do registro local, não presumir que contas existentes sejam descartáveis.

Não registrar senhas nos arquivos do projeto, logs, capturas, commits ou descrições de PR. Os acessos permanecem na conversa ou em armazenamento privado apropriado.

## Confirmação de e-mail

O cadastro libera perfil, carta e grupos somente com usuário e ID token confirmados. O Firestore também exige a claim `email_verified`; testes com contexto autenticado devem fornecê-la explicitamente quando simularem uma conta confirmada. Não relaxe as regras para fazer fixtures antigas passarem.

Contas anteriores ainda não confirmadas devem usar o link de confirmação e atualizar o aplicativo. Não pré-confirme identidades reais pelo Admin SDK para contornar esse fluxo. O seed pré-confirma somente contas fictícias nos emuladores.

A validação e as limitações desse fluxo estão em [teste_confirmacao_email.md](docs/teste_confirmacao_email.md). Confira o ambiente antes de testar: a suíte isolada de e-mail usa o projeto fictício `demo-whereisfut-email` e portas próprias, sem substituir os serviços do outro checkout.
