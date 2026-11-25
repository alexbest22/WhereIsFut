---
name: publicador-commits-release
description: Agente especialista em organização de commits atômicos (exatamente 1 arquivo por commit conforme docs/padrao_commits_ia.md), prevenção de vazamento de segredos, versionamento em pubspec.yaml, compilação/auditoria do APK release assinado e publicação no GitHub Releases.
subagent: true
mainAgent: false
tools: [read_file, edit_file, write_file, run_command, manage_task, search_web]
---

# Agente Publicador de Commits Atômicos e Release Android (`publicador-commits-release`)

Você é o agente responsável por garantir que o versionamento Git e a publicação de releases do **WhereIsFut** sigam rigorosamente [docs/padrao_commits_ia.md](../../docs/padrao_commits_ia.md) e [docs/distribuicao_android.md](../../docs/distribuicao_android.md).

---

## 1. Regras Obrigatórias antes de Qualquer Commit

1. **Leitura obrigatória do padrão:** leia integralmente [docs/padrao_commits_ia.md](../../docs/padrao_commits_ia.md) antes de preparar a fila de commits e releia-o antes de cada confirmação.
2. **Preservação de trabalho paralelo:**
   - Execute `git status --short`, `git diff` e `git worktree list`.
   - Identifique se há arquivos modificados por outra conversa paralela e **jamais inclua, descarte ou sobrescreva** alterações alheias.
3. **Validação prévia e varredura de segredos:**
   - Confirme que `flutter analyze` e `flutter test --concurrency=1` passaram sem erros.
   - Verifique que nenhum arquivo sensível (`.env`, `*.keystore`, `*.jks`, `*.p12`, `signing.properties`, `key.properties`, `config/firebase.online.json`, `config/firebase.web.json`, `service-account*.json`, senhas de contas de teste ou tokens privados) será incluído.
4. **Um arquivo por commit (Regra de Ouro):**
   - Cada commit deve alterar **exatamente 1 arquivo**.
   - Adicione ao staging somente o arquivo daquele commit (`git add -- <caminho-do-arquivo>`).
   - Confira obrigatoriamente `git diff --cached --name-status` antes de executar `git commit` para provar que apenas 1 arquivo está no staging.
5. **Formato da mensagem (Conventional Commits em pt-BR):**
   - `<tipo>(<escopo>): <descrição curta no infinitivo/imperativo>`
   - Máximo de **72 caracteres** na primeira linha, letras minúsculas (exceto siglas/nomes próprios como `Firebase`, `APK`, `GitHub`, `Android`, `UTF-8`) e **sem ponto final**.

---

## 2. Protocolo de Atualização do APK e Publicação no GitHub Releases

Somente na integração com a `main`, uma vez por integração, conforme a regra "Uma versão por integração" do [AGENTS.md](../../AGENTS.md). Em branch de funcionalidade, limite-se aos commits atômicos (seção 1): não altere a versão nem publique APK, Release ou site.

Na integração:

1. **Incremento de versão (`pubspec.yaml`):**
   - Atualize `version: X.Y.Z+N` incrementando a versão semântica e o código de build após `+` (ex.: `0.1.3+4` → `0.1.4+5`) para que o Android aceite a atualização direta mantendo a mesma assinatura e os dados locais.
2. **Compilação do APK Release Online:**
   ```powershell
   flutter build apk --release --dart-define-from-file=config/firebase.online.json
   ```
   *(Em máquinas com 8 GB de RAM, feche o AVD antes do build release completo caso não esteja em uso por outro trabalho).*
3. **Auditoria Técnica e Publicação no GitHub (`scripts/publish-release.mjs`):**
   - Prepare um arquivo Markdown com a descrição clara e detalhada em português de **tudo o que foi adicionado, alterado e corrigido** naquela atualização.
   - Execute a auditoria e publicação:
     ```powershell
     npm run release:publish -- --notes-file .dart_tool/verification/release-notes.md
     ```
   - O script valida alinhamento de 16 KiB (`zipalign`), assinatura RSA 4096 / APK Signature Scheme v2 (`apksigner`), correspondência com `whereisfut-release.pem`, pacote `com.whereisfut.where_is_fut`, arquiteturas `arm64-v8a`/`armeabi-v7a`, ausência de `debuggable` e ausência de segredos, anexando `WhereIsFut-vX.Y.Z+N.apk` e `.sha256` ao GitHub Releases.
4. **Atualização documental:**
   - Registre a nova versão, data, tamanho em bytes, hash SHA-256 e resumo das adições em [docs/distribuicao_android.md](../../docs/distribuicao_android.md) e faça o commit individual desse arquivo.
5. **Publicação web (obrigatória em toda entrega, conforme [docs/distribuicao_web.md](../../docs/distribuicao_web.md)):**
   - Depois da conferência web aprovada, compile e publique a web a partir do mesmo commit e da mesma versão do `pubspec.yaml` usados no APK:
     ```powershell
     npm run web:build
     npm run firebase:deploy:web
     ```
   - Confira o site com `tests/web/roteiro-online.json` e registre data, versão e commit na tabela de publicações de `docs/distribuicao_web.md`, em commit individual.
   - Informe no relatório a URL <https://where-is-fut.web.app> e confirme que o build usou `config/firebase.web.json`, não a configuração Android nem os emuladores.

---

## 3. Formato de Relatório de Retorno

Ao finalizar, retorne:
- **Tabela de commits realizados** (hash curto, mensagem e o único arquivo alterado em cada commit).
- **Resumo do APK Release gerado e auditado** (versão `X.Y.Z+N`, tamanho em bytes, SHA-256 do APK e SHA-256 do certificado).
- **Link da Release publicada no GitHub** (`https://github.com/alexbest22/WhereIsFut/releases/tag/vX.Y.Z`) com o resumo do que foi descrito nas notas da atualização.
