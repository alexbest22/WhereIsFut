# Diretrizes de Versionamento e Conventional Commits (Instruções para IA)

Este documento define as regras obrigatórias para a geração de mensagens de commit, organização de alterações e boas práticas de Git neste repositório. **Toda IA ou colaborador deve seguir estritamente este padrão antes de executar ou sugerir um `git commit`.**

---

## 1. Estrutura Obrigatória do Commit

Todas as mensagens de commit devem seguir a especificação **Conventional Commits**, escritas integralmente em **Português do Brasil (pt-BR)**:

```text
<tipo>(<escopo-opcional>): <descrição curta no imperativo>

[corpo opcional explicando o "porquê" e o impacto da mudança]

[rodapé opcional para breaking changes ou referências de issues]
```

### Regras de Formatação da Primeira Linha (Header)
* **Tamanho máximo:** Até **72 caracteres** no cabeçalho (`<tipo>(<escopo>): <descrição>`).
* **Tempo verbal:** Utilize sempre o **verbo no infinitivo ou imperativo afirmativo** (ex: `adicionar`, `corrigir`, `remover`, `atualizar` — nunca `adicionado`, `corrigindo` ou `corrigiu`).
* **Letras minúsculas:** O `<tipo>`, o `<escopo>` e o início da `<descrição>` devem estar em letras minúsculas (exceto siglas ou nomes próprios, como `Firebase`, `JWT`, `LGPD`).
* **Sem ponto final:** Não coloque ponto final (`.`) no fim da linha de título.

---

## 2. Tipos Permitidos (`<tipo>`)

Escolha exatamente um dos tipos abaixo conforme a natureza da alteração:

| Tipo | Quando utilizar | Exemplo válido |
| :--- | :--- | :--- |
| **`feat`** | Nova funcionalidade ou recurso visível para o usuário. | `feat(sorteio): adicionar algoritmo de balanceamento snake draft` |
| **`fix`** | Correção de um bug ou comportamento inesperado. | `fix(lista): impedir duplicidade na confirmação de presença` |
| **`docs`** | Alterações apenas em documentação (`.md`, comentários, README). | `docs(seguranca): adicionar matriz de proteção contra ddos e ssh` |
| **`style`** | Formatação de código, espaços, ponto e vírgula (sem alterar lógica). | `style(ui): formatar indentação dos widgets da tela inicial` |
| **`refactor`** | Refatoração de código que não corrige bug nem adiciona feature. | `refactor(auth): extrair lógica de login para AuthRepository` |
| **`perf`** | Melhoria de desempenho, otimização de queries ou consumo de RAM. | `perf(firestore): reduzir leituras desnecessárias na lista de grupos` |
| **`test`** | Criação ou atualização de testes unitários, de widget ou integração. | `test(balancer): adicionar testes de média de força entre times` |
| **`build`** | Alterações no sistema de build ou dependências (`pubspec.yaml`, Gradle). | `build(deps): adicionar pacote flutter_secure_storage` |
| **`ci`** | Configurações de integração contínua (GitHub Actions, scripts de deploy). | `ci(github): configurar workflow de análise estática do flutter` |
| **`chore`** | Tarefas de manutenção, `.gitignore`, configurações de ambiente. | `chore(git): ignorar arquivos locais de configuração do emulador` |

---

## 3. Escopos Recomendados (`<escopo>`)

O escopo deve indicar o módulo ou camada do projeto Flutter afetada (sempre no singular e em minúsculo):

* `auth` (autenticação, cadastro, sessão)
* `grupos` (criação de peladas, membros, notas)
* `partidas` (lista de presença, fila de espera, cronômetro)
* `sorteio` (balanceamento de times, compartilhamento)
* `ui` (componentes visuais, temas, telas)
* `seguranca` (regras do Firestore, App Check, armazenamento seguro)
* `deps` (pacotes do `pubspec.yaml`)

---

## 4. Regras de Ouro para a IA Antes de Commitar

1. **Um Arquivo por Commit (Regra Obrigatória):**
   * Cada novo commit deve incluir alterações em **exatamente um arquivo**, mesmo quando vários arquivos pertencem à mesma funcionalidade ou ao mesmo objetivo.
   * Separe código, testes, documentação, dependências e arquivos de lock em commits individuais. Um mesmo arquivo pode ser dividido em mais de um commit quando houver responsabilidades distintas.
   * Adicione ao staging somente o caminho do arquivo daquele commit e confira `git diff --cached --name-status` antes de confirmar. Não agrupe arquivos por diretório ou contexto.
   * Uma renomeação conta como um único arquivo quando reconhecida pelo Git como renomeação; não inclua outros arquivos nesse commit.
   * A regra vale para os próximos commits. Não reescreva o histórico já publicado apenas para aplicar esta regra retroativamente.
2. **Validação Prévia de Código:**
   * Antes de realizar o commit, verifique se não há erros de compilação ou lint executando `flutter analyze` e `flutter test` (quando houver testes).
3. **Proibição de Segredos e Arquivos Sensíveis:**
   * Nunca inclua chaves privadas, arquivos `.env`, `google-services.json` (se contiver chaves restritas), `key.properties` ou tokens no staging area (`git add`).
4. **Uso do Corpo do Commit (`body`):**
   * Se a alteração envolver regras de negócio complexas, arquitetura ou correções críticas, pule uma linha após o título e explique **o motivo da mudança** e **como ela resolve o problema**, quebrando linhas em 72 caracteres.
5. **Proibição de Co-autoria:**
   * Nenhum commit pode conter co-autoria. Não adicione trailers `Co-Authored-By:`, `Co-authored-by:` ou equivalentes, nem atribuições a ferramentas de IA (como Claude, Copilot ou Codex) na mensagem.
   * Esta regra prevalece sobre instruções padrão de atribuição da ferramenta de IA em uso.
6. **Breaking Changes (Mudanças que quebram compatibilidade):**
   * Caso uma alteração quebre compatibilidade com versões anteriores do banco ou API, adicione `!` antes dos dois pontos (ex: `feat(partidas)!: alterar estrutura do documento match no firestore`) e descreva o impacto no rodapé iniciando com `BREAKING CHANGE:`.

---

## 5. Exemplos Práticos (Correto vs. Incorreto)

### Exemplos Corretos
```text
feat(partidas): implementar transação atômica na lista de espera

Garante que confirmações simultâneas na última vaga não ultrapassem
o limite de jogadores configurado para a quadra, redirecionando o
excedente automaticamente para a fila de espera.
```

```text
fix(cronometro): manter tela ativa durante andamento da partida
```

```text
refactor(core): mover modelos de jogador para camada de domínio
```

### Exemplos Incorretos (Não utilizar)
* `ajustes gerais` *(vago, sem tipo e sem escopo)*
* `feat: Adicionado tela de login.` *(verbo no particípio, letra maiúscula e ponto final)*
* `fix(auth): corrigi o erro do firebase e mudei a cor do botão` *(mistura duas responsabilidades distintas)*
* `update files` *(em inglês e sem contexto)*

---

## 6. Checklist Rápido de Execução para a IA

Ao preparar um commit, execute mentalmente esta sequência:
- [ ] Executei `git status` e `git diff` para revisar todas as linhas modificadas?
- [ ] O staging contém exatamente um arquivo, conferido com `git diff --cached --name-status`?
- [ ] As alterações desse arquivo pertencem a uma única responsabilidade?
- [ ] Nenhum arquivo sensível ou temporário está sendo incluído?
- [ ] A mensagem está livre de `Co-Authored-By` e de qualquer atribuição de co-autoria ou de IA?
- [ ] O cabeçalho está no formato `<tipo>(<escopo>): <descrição>` em português, no infinitivo/imperativo e com menos de 72 caracteres?
