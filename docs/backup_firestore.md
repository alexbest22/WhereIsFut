# Backup do Firestore

O plano Spark não oferece exportação gerenciada nem recuperação para um ponto no tempo (PITR). O banco `(default)` tem proteção contra exclusão, mas isso não desfaz um bug, uma regra errada ou um administrador que apague partidas. Este backup cobre essa lacuna sem Cloud Functions.

## O que existe

* **Script:** [`scripts/backup-firestore.mjs`](../scripts/backup-firestore.mjs) exporta todas as coleções e subcoleções para um arquivo `firestore-<projeto>-<data>.jsonl.gz.enc` (criptografado) e restaura a partir dele. Nos emuladores, sem `--public-key`, grava o `.jsonl.gz` aberto.
* **Workflow:** [`backup-firestore.yml`](../.github/workflows/backup-firestore.yml) roda às segundas-feiras, às 05:00 de Brasília, e pode ser disparado manualmente. O arquivo criptografado fica como artefato do repositório por **14 dias**.
* **Teste:** [`tests/maintenance/backup.test.mjs`](../tests/maintenance/backup.test.mjs), na suíte `npm run test:backend`. Confere subcoleções, documentos ausentes que só têm subcoleções, datas, bytes, referências, coordenadas, restauração idêntica, preservação do que mudou depois, o limite de documentos e a criptografia (abrir só com a chave certa, recusar arquivo adulterado ou cortado, exigir a chave pública no projeto online).

## Criptografia

O backup do projeto online sai sempre criptografado: o script recusa `--project where-is-fut --out` sem `--public-key`, e o workflow ainda confere o cabeçalho antes de enviar o artefato. Os dados passam pelo gzip e, no mesmo fluxo, por **AES-256-GCM** com uma chave aleatória por backup; essa chave é cifrada com **RSA-OAEP (SHA-256)** pela chave pública de 4096 bits. Nada aberto é gravado em disco no GitHub Actions.

| Chave | Onde fica | Quem usa |
| :--- | :--- | :--- |
| Pública | [`config/backup-public.pem`](../config/backup-public.pem), no Git | O workflow, para criptografar. Não abre backups; pode ser pública. |
| Privada | `%USERPROFILE%\.android\whereisfut\backup-private.pem`, ao lado da chave de assinatura do APK, **fora do Git e do GitHub** | O responsável do projeto, para restaurar. |

Assim, mesmo com o repositório público, quem baixar o artefato não consegue ler os dados. **Sem a chave privada, nenhum backup pode ser restaurado.** Guarde uma cópia dela fora deste computador (gerenciador de senhas ou mídia offline), nunca no OneDrive aberto, no repositório, em capturas ou em conversas.

Outro caminho para a chave privada pode ser informado com `--private-key <arquivo>` ou pela variável `WHEREISFUT_BACKUP_PRIVATE_KEY`. Na restauração, o script usa o caminho padrão quando o arquivo existe.

**Trocar o par de chaves** (perda, vazamento ou troca de responsável): mova a privada atual para outro lugar, rode `node scripts/backup-firestore.mjs --generate-keys`, versione a nova pública e guarde a privada antiga enquanto houver backups feitos com ela (até 14 dias). O script nunca sobrescreve uma chave privada existente.

O arquivo preserva datas (com a precisão de microssegundos do Firestore), bytes das fotos, referências e coordenadas. Um decimal com valor inteiro (ex.: `3.0`) volta como inteiro; as regras atuais só verificam `is int`, então isso não faz um dado restaurado ser recusado.

**Não entra no backup:** as contas do Authentication (e-mail, senha, confirmação). Restaurar o Firestore não recria logins. As regras e os índices já estão no Git.

## Configuração única do workflow

Feita pelo responsável do projeto:

1. No Google Cloud Console de `where-is-fut`, em **IAM → Contas de serviço**, crie uma conta dedicada ao backup com **somente** o papel **Leitor do Cloud Datastore** (`roles/datastore.viewer`) e gere uma chave JSON. Não reutilize a conta da limpeza, que pode excluir usuários.
2. No GitHub, em **Settings → Secrets and variables → Actions**, crie `FIREBASE_BACKUP_SERVICE_ACCOUNT` com o conteúdo da chave. Apague a cópia local da chave.
3. Em **Actions → Backup do Firestore → Run workflow**, rode uma vez e confira no log as contagens por coleção.

Sem o segredo, o workflow falha sem ler nada. A chave pública já está no repositório; o workflow não precisa de segredo para criptografar.

## Cota e limite

Cada documento custa por volta de três leituras (listagem, leitura e consulta de subcoleções). O Spark libera 50 mil leituras por dia, compartilhadas com o app. O workflow usa `--max-documents 20000` e **aborta sem gravar arquivo** ao passar disso. Se o crescimento for real, aumente o limite sabendo que o backup pode consumir boa parte da cota do dia; rodar às segundas de madrugada reduz o impacto.

## Privacidade

O arquivo contém nomes, fotos de perfil, estatísticas e participações em grupos. Os artefatos ficam visíveis para quem vê o repositório (qualquer pessoa, se ele for público); por isso o conteúdo vai criptografado, e só a chave privada o abre. O nome do arquivo, o tamanho e as contagens por coleção no log continuam visíveis. Ao restaurar, o conteúdo aberto fica só na memória do script. Uma conta excluída pelo titular continua nos backups até eles expirarem (até 14 dias).

Backups feitos antes da criptografia (`.jsonl.gz`, até 28/11/2026) devem ser apagados dos artefatos antes de o repositório ficar público.

## Baixar um backup

```powershell
gh run list --workflow backup-firestore.yml --limit 5
gh run download <id-da-execução> --dir <pasta-privada>
```

## Conferir um backup localmente

Restaure nos emuladores para inspecionar sem tocar no projeto online. Use uma suíte local sem dados de outro trabalho em andamento:

```powershell
npm run emulators:start
node scripts/backup-firestore.mjs --project demo-whereisfut --restore <arquivo.jsonl.gz.enc>
```

O script reconhece o arquivo criptografado pelo conteúdo e usa a chave privada do caminho padrão. Ele recusa o arquivo quando a chave não confere ou quando o conteúdo foi alterado, antes de gravar qualquer documento. Também avisa quando o backup veio de outro projeto.

## Restaurar no projeto online

A restauração usa o Admin SDK, que **ignora as regras de segurança**. Restaure o conjunto do backup, não documentos soltos, para não criar estados que as regras nunca aceitariam (por exemplo, uma partida sem o recibo correspondente).

1. Use uma credencial sua com permissão de escrita no Firestore em `GOOGLE_APPLICATION_CREDENTIALS` (a conta do backup é somente leitura) e remova as variáveis dos emuladores.
2. Por padrão, o script **só cria documentos ausentes**: nada que existe hoje é apagado ou substituído. Isso recupera o que foi excluído e preserva o que mudou depois do backup.

   ```powershell
   node scripts/backup-firestore.mjs --project where-is-fut --restore <arquivo.jsonl.gz.enc> --confirm-project where-is-fut
   ```

3. `--overwrite` substitui documentos inteiros pela versão do backup. Use somente quando dados foram corrompidos, sabendo que alterações feitas depois do backup nesses documentos se perdem.

O relatório mostra apenas contagens: criados, substituídos, já existentes (mantidos), ausentes ignorados e falhas.
