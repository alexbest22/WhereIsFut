# Backup do Firestore

O plano Spark não oferece exportação gerenciada nem recuperação para um ponto no tempo (PITR). O banco `(default)` tem proteção contra exclusão, mas isso não desfaz um bug, uma regra errada ou um administrador que apague partidas. Este backup cobre essa lacuna sem Cloud Functions.

## O que existe

* **Script:** [`scripts/backup-firestore.mjs`](../scripts/backup-firestore.mjs) exporta todas as coleções e subcoleções para um arquivo `firestore-<projeto>-<data>.jsonl.gz` e restaura a partir dele.
* **Workflow:** [`backup-firestore.yml`](../.github/workflows/backup-firestore.yml) roda às segundas-feiras, às 05:00 de Brasília, e pode ser disparado manualmente. O arquivo fica como artefato do repositório por **14 dias**.
* **Teste:** [`tests/maintenance/backup.test.mjs`](../tests/maintenance/backup.test.mjs), na suíte `npm run test:backend`. Confere subcoleções, documentos ausentes que só têm subcoleções, datas, bytes, referências, coordenadas, restauração idêntica, preservação do que mudou depois e o limite de documentos.

O arquivo preserva datas (com a precisão de microssegundos do Firestore), bytes das fotos, referências e coordenadas. Um decimal com valor inteiro (ex.: `3.0`) volta como inteiro; as regras atuais só verificam `is int`, então isso não faz um dado restaurado ser recusado.

**Não entra no backup:** as contas do Authentication (e-mail, senha, confirmação). Restaurar o Firestore não recria logins. As regras e os índices já estão no Git.

## Configuração única do workflow

Feita pelo responsável do projeto:

1. No Google Cloud Console de `where-is-fut`, em **IAM → Contas de serviço**, crie uma conta dedicada ao backup com **somente** o papel **Leitor do Cloud Datastore** (`roles/datastore.viewer`) e gere uma chave JSON. Não reutilize a conta da limpeza, que pode excluir usuários.
2. No GitHub, em **Settings → Secrets and variables → Actions**, crie `FIREBASE_BACKUP_SERVICE_ACCOUNT` com o conteúdo da chave. Apague a cópia local da chave.
3. Em **Actions → Backup do Firestore → Run workflow**, rode uma vez e confira no log as contagens por coleção.

Sem o segredo, o workflow falha sem ler nada.

## Cota e limite

Cada documento custa por volta de três leituras (listagem, leitura e consulta de subcoleções). O Spark libera 50 mil leituras por dia, compartilhadas com o app. O workflow usa `--max-documents 20000` e **aborta sem gravar arquivo** ao passar disso. Se o crescimento for real, aumente o limite sabendo que o backup pode consumir boa parte da cota do dia; rodar às segundas de madrugada reduz o impacto.

## Privacidade

O arquivo contém nomes, fotos de perfil, estatísticas e participações em grupos. O repositório é privado e o artefato só fica visível para quem tem acesso a ele. Ao baixar um backup, guarde-o fora de pastas sincronizadas ou compartilhadas e apague-o depois do uso. Uma conta excluída pelo titular continua nos backups até eles expirarem (até 14 dias).

## Baixar um backup

```powershell
gh run list --workflow backup-firestore.yml --limit 5
gh run download <id-da-execução> --dir <pasta-privada>
```

## Conferir um backup localmente

Restaure nos emuladores para inspecionar sem tocar no projeto online. Use uma suíte local sem dados de outro trabalho em andamento:

```powershell
npm run emulators:start
node scripts/backup-firestore.mjs --project demo-whereisfut --restore <arquivo.jsonl.gz>
```

O script avisa quando o backup veio de outro projeto.

## Restaurar no projeto online

A restauração usa o Admin SDK, que **ignora as regras de segurança**. Restaure o conjunto do backup, não documentos soltos, para não criar estados que as regras nunca aceitariam (por exemplo, uma partida sem o recibo correspondente).

1. Use uma credencial sua com permissão de escrita no Firestore em `GOOGLE_APPLICATION_CREDENTIALS` (a conta do backup é somente leitura) e remova as variáveis dos emuladores.
2. Por padrão, o script **só cria documentos ausentes**: nada que existe hoje é apagado ou substituído. Isso recupera o que foi excluído e preserva o que mudou depois do backup.

   ```powershell
   node scripts/backup-firestore.mjs --project where-is-fut --restore <arquivo.jsonl.gz> --confirm-project where-is-fut
   ```

3. `--overwrite` substitui documentos inteiros pela versão do backup. Use somente quando dados foram corrompidos, sabendo que alterações feitas depois do backup nesses documentos se perdem.

O relatório mostra apenas contagens: criados, substituídos, já existentes (mantidos), ausentes ignorados e falhas.
