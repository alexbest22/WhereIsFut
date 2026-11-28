import {after, before, test} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import path from 'node:path';
import {deleteApp, initializeApp} from 'firebase-admin/app';
import {GeoPoint, Timestamp, getFirestore} from 'firebase-admin/firestore';
import {configureLocalAdmin, projectId} from '../../scripts/local-firebase.mjs';
import {
  encodeValue,
  generateBackupKeys,
  isEncryptedBackup,
  parseArgs,
  readBackup,
  restoreFirestore,
  writeBackup,
} from '../../scripts/backup-firestore.mjs';

let app, firestore, folder;

before(() => {
  configureLocalAdmin();
  app = initializeApp({projectId}, 'backup-teste-' + randomUUID());
  firestore = getFirestore(app);
  folder = mkdtempSync(path.join(tmpdir(), 'whereisfut-backup-'));
});
after(async () => {
  rmSync(folder, {recursive: true, force: true});
  if (app) await deleteApp(app);
});

// Cada teste usa uma coleção própria e limita o backup a ela, sem ler nem
// alterar dados de outras suítes ou do seed no mesmo emulador.
async function scenario() {
  const root = 'backup-teste-' + randomUUID().slice(0, 8);
  const documents = {
    [`${root}/a`]: {
      nome: 'Jogador fictício',
      inteiro: 60,
      decimal: 2.5,
      ativo: true,
      vazio: null,
      infinito: Number.POSITIVE_INFINITY,
      quando: new Timestamp(1795000000, 123456000),
      foto: Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]),
      local: new GeoPoint(-23.55, -46.63),
      outro: firestore.doc(`${root}/b`),
      mapa: {lista: [1, 'dois', {tres: [new Timestamp(1, 0)]}], vazio: {}},
    },
    [`${root}/b`]: {nome: 'Outro'},
    [`${root}/a/sub/x`]: {valor: 1},
    // O pai "fantasma" não existe; só a subcoleção dele.
    [`${root}/fantasma/filhos/y`]: {valor: 2},
  };
  for (const [caminho, dados] of Object.entries(documents)) await firestore.doc(caminho).set(dados);
  return {root, documents, file: path.join(folder, root + '.jsonl.gz')};
}

async function current(documents) {
  const snapshots = await firestore.getAll(...Object.keys(documents).map(caminho => firestore.doc(caminho)));
  return Object.fromEntries(snapshots.map(snapshot => [snapshot.ref.path, snapshot.exists ? encodeValue(snapshot.data()) : null]));
}

const encoded = documents => Object.fromEntries(Object.entries(documents).map(([caminho, dados]) => [caminho, encodeValue(dados)]));

async function wipe(root) {
  await firestore.recursiveDelete(firestore.collection(root));
}

test('exporta subcoleções, documentos ausentes e tipos especiais', async () => {
  const {root, documents, file} = await scenario();
  const summary = await writeBackup({firestore, project: projectId, file, collections: [root]});
  assert.deepEqual(summary, {documentos: 5, ausentes: 1, colecoes: {[root]: 5}});

  const {header, documents: lines} = await readBackup(file);
  assert.equal(header.projeto, projectId);
  const byPath = Object.fromEntries(lines.map(line => [line.caminho, line.dados]));
  assert.equal(byPath[`${root}/fantasma`], null);
  assert.deepEqual(byPath[`${root}/a`].quando, {__wif: 'data', s: 1795000000, n: 123456000});
  assert.deepEqual(byPath[`${root}/a`].foto, {__wif: 'bytes', base64: '/9j/4AAQ'});
  assert.deepEqual(byPath[`${root}/a`].outro, {__wif: 'ref', caminho: `${root}/b`});
  await wipe(root);
});

test('restaura os dados idênticos depois de apagados', async () => {
  const {root, documents, file} = await scenario();
  await writeBackup({firestore, project: projectId, file, collections: [root]});
  await wipe(root);
  assert.ok(Object.values(await current(documents)).every(value => value === null));

  const {documents: lines} = await readBackup(file);
  const summary = await restoreFirestore({firestore, documents: lines});
  assert.deepEqual(summary, {criados: 4, substituidos: 0, existentes: 0, ausentes: 1, falhas: 0});
  assert.deepEqual(await current(documents), encoded(documents));
  assert.equal((await firestore.doc(`${root}/fantasma`).get()).exists, false);
  await wipe(root);
});

test('sem --overwrite, preserva o que mudou depois do backup', async () => {
  const {root, documents, file} = await scenario();
  await writeBackup({firestore, project: projectId, file, collections: [root]});
  await firestore.doc(`${root}/b`).set({nome: 'Alterado depois'});
  const {documents: lines} = await readBackup(file);

  const kept = await restoreFirestore({firestore, documents: lines});
  assert.deepEqual(kept, {criados: 0, substituidos: 0, existentes: 4, ausentes: 1, falhas: 0});
  assert.equal((await firestore.doc(`${root}/b`).get()).get('nome'), 'Alterado depois');

  const replaced = await restoreFirestore({firestore, documents: lines, overwrite: true});
  assert.equal(replaced.substituidos, 4);
  assert.deepEqual(await current(documents), encoded(documents));
  await wipe(root);
});

test('aborta acima do limite de documentos sem deixar arquivo parcial', async () => {
  const {root, file} = await scenario();
  await assert.rejects(
    writeBackup({firestore, project: projectId, file, collections: [root], maxDocuments: 2}),
    /Backup abortado: mais de 2 documentos/,
  );
  assert.equal(existsSync(file), false);
  await wipe(root);
});

// Par de chaves fictício, gerado só para estes testes e apagado no after.
function keys(name) {
  return generateBackupKeys({
    privateFile: path.join(folder, name, 'backup-private.pem'),
    publicFile: path.join(folder, name, 'backup-public.pem'),
  });
}

test('criptografado: só a chave privada abre e restaura os dados idênticos', async () => {
  const {root, documents} = await scenario();
  const {privateFile, publicFile} = keys('par-' + root);
  const file = path.join(folder, root + '.jsonl.gz.enc');
  await writeBackup({firestore, project: projectId, file, collections: [root], publicKey: publicFile});

  assert.equal(isEncryptedBackup(file), true);
  const bytes = readFileSync(file);
  assert.equal(bytes.subarray(0, 8).toString('ascii'), 'WIFENC01');
  await assert.rejects(readBackup(file), /informe a chave privada/);

  await wipe(root);
  const {header, documents: lines} = await readBackup(file, {privateKey: privateFile});
  assert.equal(header.projeto, projectId);
  const summary = await restoreFirestore({firestore, documents: lines});
  assert.deepEqual(summary, {criados: 4, substituidos: 0, existentes: 0, ausentes: 1, falhas: 0});
  assert.deepEqual(await current(documents), encoded(documents));
  await wipe(root);
});

test('criptografado: recusa outra chave e arquivo adulterado', async () => {
  const {root} = await scenario();
  const {privateFile, publicFile} = keys('par-' + root);
  const other = keys('outra-' + root);
  const file = path.join(folder, root + '.jsonl.gz.enc');
  await writeBackup({firestore, project: projectId, file, collections: [root], publicKey: publicFile});
  await wipe(root);

  await assert.rejects(readBackup(file, {privateKey: other.privateFile}), /não abre este backup/);

  const tampered = readFileSync(file);
  tampered[tampered.length - 40] ^= 0x01;
  const tamperedFile = path.join(folder, root + '-alterado.jsonl.gz.enc');
  writeFileSync(tamperedFile, tampered);
  await assert.rejects(readBackup(tamperedFile, {privateKey: privateFile}), /alterado ou corrompido/);

  const cut = path.join(folder, root + '-cortado.jsonl.gz.enc');
  writeFileSync(cut, readFileSync(file).subarray(0, -1));
  await assert.rejects(readBackup(cut, {privateKey: privateFile}), /alterado ou corrompido/);
});

test('backup online exige chave pública e chave privada nunca é sobrescrita', () => {
  assert.throws(() => parseArgs(['--project', 'where-is-fut', '--out', 'backup']), /exige --public-key/);
  assert.equal(parseArgs(['--project', 'where-is-fut', '--out', 'backup', '--public-key', 'p.pem']).publicKey, 'p.pem');
  assert.equal(parseArgs(['--project', 'demo-whereisfut', '--out', 'backup']).publicKey, undefined);

  const {privateFile, publicFile} = keys('unica');
  const before = readFileSync(privateFile, 'utf8');
  assert.throws(() => generateBackupKeys({privateFile, publicFile}), /Já existe uma chave privada/);
  assert.equal(readFileSync(privateFile, 'utf8'), before);
});

test('recusa dados com o campo reservado e tipos desconhecidos', () => {
  assert.throws(() => encodeValue({__wif: 'data'}), /Campo reservado/);
  assert.throws(() => encodeValue(new Map()), /não suportado/);
});
