# Instruções para agentes do WhereIsFut

## Commits

Antes de sugerir ou executar um `git commit` neste repositório, leia e siga integralmente [docs/padrao_commits_ia.md](docs/padrao_commits_ia.md).

Cada novo commit deve alterar exatamente um arquivo. Separe arquivos relacionados em commits individuais e confira o staging antes de cada commit. Aplique esta regra daqui em diante, preservando o histórico já publicado.

Esse documento é a fonte das regras de mensagens em português do Brasil, Conventional Commits, separação de responsabilidades, revisão das alterações, validações prévias e proteção de segredos. Consulte-o novamente antes de cada commit para aplicar sua versão atual.

## Contas permanentes de testagem

As contas de teste fornecidas pelo usuário são permanentes. Consulte o registro local `info/whereisfut-protected-test-accounts.json` no diretório retornado por `git rev-parse --git-common-dir`; ele é compartilhado pelos worktrees e fica fora do versionamento.

Não excluir nem recriar essas identidades do Authentication ou seus perfis, não redefinir suas senhas e não incluí-las na limpeza dos testes. Limpezas devem atingir apenas registros temporários criados pela própria execução. Na ausência do registro local, não presumir que contas existentes sejam descartáveis.

Não registrar senhas nos arquivos do projeto, logs, capturas, commits ou descrições de PR. Os acessos permanecem na conversa ou em armazenamento privado apropriado.

## Confirmação de e-mail

O cadastro libera perfil, carta e grupos somente com usuário e ID token confirmados. O Firestore também exige a claim `email_verified`; testes com contexto autenticado devem fornecê-la explicitamente quando simularem uma conta confirmada. Não relaxe as regras para fazer fixtures antigas passarem.

Contas anteriores ainda não confirmadas devem usar o link de confirmação e atualizar o aplicativo. Não pré-confirme identidades reais pelo Admin SDK para contornar esse fluxo. O seed pré-confirma somente contas fictícias nos emuladores.

A validação e as limitações desse fluxo estão em [teste_confirmacao_email.md](docs/teste_confirmacao_email.md). Confira o ambiente antes de testar: a suíte isolada de e-mail usa o projeto fictício `demo-whereisfut-email` e portas próprias, sem substituir os serviços do outro checkout.
