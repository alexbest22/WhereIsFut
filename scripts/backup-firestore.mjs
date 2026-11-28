// Exporta e restaura o Firestore do WhereIsFut. O plano Spark não oferece
// exportação gerenciada nem recuperação para um ponto no tempo; este script
// roda fora do aplicativo (manualmente ou pelo GitHub Actions) com uma conta
// de serviço somente de leitura para o backup.
//
// Formato: JSON Lines compactado com gzip. A primeira linha é o cabeçalho;
// cada linha seguinte é um documento ({caminho, dados}), inclusive os
// "documentos ausentes" que só existem por terem subcoleções (dados: null).
// Datas, bytes (fotos), referências e coordenadas são preservados.
// Limitação: um decimal com valor inteiro (ex.: 3.0) volta como inteiro.
//
// Travas de segurança:
// - o backup aborta ao passar de --max-documents, para não esgotar a cota
//   diária de leituras do Spark;
// - a restauração só cria documentos ausentes; sobrescrever exige
//   --overwrite;
// - no projeto online, a restauração exige --confirm-project where-is-fut;
// - no projeto online, o backup exige --public-key e nunca grava o arquivo
//   aberto em disco;
// - o relatório mostra apenas contagens, sem dados pessoais.
//
// Criptografia (arquivo .jsonl.gz.enc): o gzip passa por AES-256-GCM com uma
// chave aleatória por backup, e essa chave é cifrada com RSA-OAEP (SHA-256)
// pela chave pública do projeto. Quem grava (o GitHub Actions) só tem a chave
// pública e não consegue ler os backups; abrir exige a chave privada, que fica
// fora do repositório. Layout: "WIFENC01" | tamanho da chave cifrada (uint16)
// | chave cifrada | IV (12 bytes) | dados cifrados | tag GCM (16 bytes).
import {
  constants,
  createCipheriv,
  createDecipheriv,
  createPrivateKey,
  createPublicKey,
  generateKeyPairSync,
  privateDecrypt,
  publicEncrypt,
  randomBytes,
} from 'node:crypto';
import {once} from 'node:events';
import {
  closeSync,
  createReadStream,
  createWriteStream,
  existsSync,
  fstatSync,
  mkdirSync,
  openSync,
  readFileSync,
  readSync,
  rmSync,
  writeFileSync,
} from 'node:fs';
import {homedir} from 'node:os';
import path from 'node:path';
import {createInterface} from 'node:readline';
import {pipeline} from 'node:stream/promises';
import {pathToFileURL} from 'node:url';
import {createGunzip, createGzip} from 'node:zlib';
import {deleteApp, initializeApp} from 'firebase-admin/app';
import {DocumentReference, GeoPoint, Timestamp, getFirestore} from 'firebase-admin/firestore';

const onlineProject = 'where-is-fut';
const demoProject = 'demo-whereisfut';
export const backupFormat = 'whereisfut-firestore-backup';
export const backupVersion = 1;
const typeKey = '__wif';
const readChunk = 300;
const encryptedMagic = Buffer.from('WIFENC01', 'ascii');
const ivLength = 12;
const tagLength = 16;
export const encryptedExtension = '.jsonl.gz.enc';
export const defaultPublicKeyFile = path.join('config', 'backup-public.pem');
export const defaultPrivateKeyFile = process.env.WHEREISFUT_BACKUP_PRIVATE_KEY
  || path.join(homedir(), '.android', 'whereisfut', 'backup-private.pem');

const loadPublicKey = key => (typeof key === 'string' && !key.includes('BEGIN') ? createPublicKey(readFileSync(key)) : createPublicKey(key));
const loadPrivateKey = key => (typeof key === 'string' && !key.includes('BEGIN') ? createPrivateKey(readFileSync(key)) : createPrivateKey(key));

// Gera o par RSA-4096. A privada nunca sobrescreve uma existente (perder a
// antiga tornaria ilegíveis os backups feitos com ela).
export function generateBackupKeys({privateFile = defaultPrivateKeyFile, publicFile = defaultPublicKeyFile} = {}) {
  if (existsSync(privateFile)) throw new Error('Já existe uma chave privada em ' + privateFile + '. Não foi alterada.');
  const {privateKey, publicKey} = generateKeyPairSync('rsa', {
    modulusLength: 4096,
    publicKeyEncoding: {type: 'spki', format: 'pem'},
    privateKeyEncoding: {type: 'pkcs8', format: 'pem'},
  });
  mkdirSync(path.dirname(privateFile), {recursive: true});
  writeFileSync(privateFile, privateKey, {mode: 0o600, flag: 'wx'});
  mkdirSync(path.dirname(publicFile), {recursive: true});
  writeFileSync(publicFile, publicKey);
  return {privateFile, publicFile};
}

function encryptionHeader(publicKey) {
  const key = randomBytes(32);
  const iv = randomBytes(ivLength);
  const wrapped = publicEncrypt({key: loadPublicKey(publicKey), padding: constants.RSA_PKCS1_OAEP_PADDING, oaepHash: 'sha256'}, key);
  const size = Buffer.alloc(2);
  size.writeUInt16BE(wrapped.length);
  return {cipher: createCipheriv('aes-256-gcm', key, iv), header: Buffer.concat([encryptedMagic, size, wrapped, iv])};
}

export function isEncryptedBackup(file) {
  const fd = openSync(file, 'r');
  try {
    const magic = Buffer.alloc(encryptedMagic.length);
    return readSync(fd, magic, 0, magic.length, 0) === magic.length && magic.equals(encryptedMagic);
  } finally {
    closeSync(fd);
  }
}

// Devolve os fluxos [arquivo, decifrador] que entregam o gzip aberto. A tag
// GCM é conferida no fim da leitura: um arquivo alterado faz a leitura falhar
// antes de readBackup devolver qualquer documento.
function decryptStreams(file, privateKey) {
  if (!privateKey) throw new Error('Backup criptografado: informe a chave privada (--private-key).');
  const fd = openSync(file, 'r');
  let decipher, start, end;
  try {
    const size = fstatSync(fd).size;
    const prefix = Buffer.alloc(encryptedMagic.length + 2);
    readSync(fd, prefix, 0, prefix.length, 0);
    const wrappedLength = prefix.readUInt16BE(encryptedMagic.length);
    const meta = Buffer.alloc(wrappedLength + ivLength);
    readSync(fd, meta, 0, meta.length, prefix.length);
    const tag = Buffer.alloc(tagLength);
    start = prefix.length + meta.length;
    end = size - tagLength;
    if (end <= start) throw new Error('Backup criptografado incompleto.');
    readSync(fd, tag, 0, tagLength, end);
    let key;
    try {
      key = privateDecrypt({key: loadPrivateKey(privateKey), padding: constants.RSA_PKCS1_OAEP_PADDING, oaepHash: 'sha256'}, meta.subarray(0, wrappedLength));
    } catch {
      throw new Error('A chave privada não abre este backup.');
    }
    decipher = createDecipheriv('aes-256-gcm', key, meta.subarray(wrappedLength));
    decipher.setAuthTag(tag);
  } finally {
    closeSync(fd);
  }
  return [createReadStream(file, {start, end: end - 1}), decipher];
}

export function encodeValue(value) {
  if (value === null || typeof value === 'string' || typeof value === 'boolean') return value;
  if (typeof value === 'number') {
    return Number.isFinite(value) ? value : {[typeKey]: 'numero', valor: String(value)};
  }
  if (Array.isArray(value)) return value.map(encodeValue);
  if (value instanceof Timestamp) return {[typeKey]: 'data', s: value.seconds, n: value.nanoseconds};
  if (value instanceof Uint8Array) return {[typeKey]: 'bytes', base64: Buffer.from(value).toString('base64')};
  if (value instanceof GeoPoint) return {[typeKey]: 'geo', lat: value.latitude, lng: value.longitude};
  if (value instanceof DocumentReference) return {[typeKey]: 'ref', caminho: value.path};
  if (typeof value === 'object' && Object.getPrototypeOf(value) === Object.prototype) {
    if (typeKey in value) throw new Error(`Campo reservado ${typeKey} encontrado nos dados.`);
    return Object.fromEntries(Object.entries(value).map(([key, item]) => [key, encodeValue(item)]));
  }
  throw new Error('Tipo de valor não suportado no backup: ' + (value?.constructor?.name ?? typeof value));
}

export function decodeValue(value, firestore) {
  if (value === null || typeof value !== 'object') return value;
  if (Array.isArray(value)) return value.map(item => decodeValue(item, firestore));
  switch (value[typeKey]) {
    case undefined:
      return Object.fromEntries(Object.entries(value).map(([key, item]) => [key, decodeValue(item, firestore)]));
    case 'numero': return Number(value.valor);
    case 'data': return new Timestamp(value.s, value.n);
    case 'bytes': return Buffer.from(value.base64, 'base64');
    case 'geo': return new GeoPoint(value.lat, value.lng);
    case 'ref': return firestore.doc(value.caminho);
    default: throw new Error('Tipo desconhecido no backup: ' + value[typeKey]);
  }
}

// Percorre as coleções em profundidade e entrega cada documento a onDocument.
// listDocuments inclui os documentos ausentes que ainda têm subcoleções.
export async function exportFirestore({firestore, onDocument, maxDocuments = 20000, collections}) {
  const summary = {documentos: 0, ausentes: 0, colecoes: {}};
  const roots = collections
    ? collections.map(id => firestore.collection(id))
    : await firestore.listCollections();
  const visit = async (collection, root) => {
    const refs = await collection.listDocuments();
    for (let start = 0; start < refs.length; start += readChunk) {
      const chunk = refs.slice(start, start + readChunk);
      const snapshots = await firestore.getAll(...chunk);
      for (const snapshot of snapshots) {
        summary.documentos++;
        if (summary.documentos > maxDocuments) {
          throw new Error(`Backup abortado: mais de ${maxDocuments} documentos. Aumente --max-documents se o crescimento for esperado.`);
        }
        summary.colecoes[root] = (summary.colecoes[root] ?? 0) + 1;
        if (!snapshot.exists) summary.ausentes++;
        await onDocument({caminho: snapshot.ref.path, dados: snapshot.exists ? encodeValue(snapshot.data()) : null});
        for (const child of await snapshot.ref.listCollections()) await visit(child, root);
      }
    }
  };
  for (const collection of roots) await visit(collection, collection.id);
  return summary;
}

// Grava em fluxo, sem manter o banco inteiro na memória. Um backup abortado
// não deixa arquivo parcial que pareça completo. Com publicKey, os dados são
// cifrados no próprio fluxo: o conteúdo aberto não chega ao disco.
export async function writeBackup({firestore, project, file, maxDocuments, collections, publicKey, now = new Date()}) {
  const stages = [];
  const gzip = createGzip();
  if (publicKey) {
    const {cipher, header} = encryptionHeader(publicKey);
    stages.push(cipher, async function* (source) {
      yield header;
      for await (const chunk of source) yield chunk;
      yield cipher.getAuthTag();
    });
  }
  mkdirSync(path.dirname(file), {recursive: true});
  const written = pipeline(gzip, ...stages, createWriteStream(file));
  const write = async entry => {
    if (!gzip.write(JSON.stringify(entry) + '\n')) await once(gzip, 'drain');
  };
  try {
    await write({formato: backupFormat, versao: backupVersion, projeto: project, criadoEm: now.toISOString()});
    const summary = await exportFirestore({firestore, maxDocuments, collections, onDocument: write});
    gzip.end();
    await written;
    return summary;
  } catch (error) {
    gzip.destroy();
    await written.catch(() => {});
    rmSync(file, {force: true});
    throw error;
  }
}

// Lê o backup aberto (.jsonl.gz) ou criptografado (.jsonl.gz.enc); o formato
// é reconhecido pelo conteúdo, não pela extensão.
export async function readBackup(file, {privateKey} = {}) {
  const encrypted = isEncryptedBackup(file);
  const sources = encrypted ? decryptStreams(file, privateKey) : [createReadStream(file)];
  const gunzip = createGunzip();
  const done = pipeline(...sources, gunzip);
  done.catch(() => {});
  let header;
  const documents = [];
  try {
    for await (const line of createInterface({input: gunzip, crlfDelay: Infinity})) {
      if (!line) continue;
      const entry = JSON.parse(line);
      if (!header) {
        if (entry.formato !== backupFormat || entry.versao !== backupVersion) {
          throw new Error('Arquivo não é um backup do WhereIsFut nesta versão de formato.');
        }
        header = entry;
      } else {
        documents.push(entry);
      }
    }
    await done;
  } catch (error) {
    sources.forEach(stream => stream.destroy());
    if (encrypted) throw new Error('Backup criptografado alterado ou corrompido; nada foi lido.', {cause: error});
    throw error;
  }
  if (!header) throw new Error('Backup vazio ou sem cabeçalho.');
  return {header, documents};
}

// Por padrão só cria o que não existe: restaurar um backup antigo não apaga
// nem substitui o que mudou depois. --overwrite substitui documentos inteiros.
export async function restoreFirestore({firestore, documents, overwrite = false}) {
  const summary = {criados: 0, substituidos: 0, existentes: 0, ausentes: 0, falhas: 0};
  const writer = firestore.bulkWriter();
  writer.onWriteError(error => {
    if (error.code === 6 /* ALREADY_EXISTS */) { summary.existentes++; return false; }
    if (error.failedAttempts < 5) return true;
    summary.falhas++;
    return false;
  });
  for (const document of documents) {
    if (document.dados === null) { summary.ausentes++; continue; }
    const ref = firestore.doc(document.caminho);
    const data = decodeValue(document.dados, firestore);
    if (overwrite) writer.set(ref, data).then(() => summary.substituidos++, () => {});
    else writer.create(ref, data).then(() => summary.criados++, () => {});
  }
  await writer.close();
  return summary;
}

export function parseArgs(argv) {
  const options = {maxDocuments: 20000, overwrite: false};
  for (let index = 0; index < argv.length; index++) {
    const arg = argv[index];
    const value = () => {
      const next = argv[++index];
      if (next === undefined) throw new Error(arg + ' exige um valor.');
      return next;
    };
    if (arg === '--project') options.project = value();
    else if (arg === '--out') options.out = value();
    else if (arg === '--restore') options.restore = value();
    else if (arg === '--max-documents') options.maxDocuments = Number(value());
    else if (arg === '--overwrite') options.overwrite = true;
    else if (arg === '--confirm-project') options.confirmProject = value();
    else if (arg === '--public-key') options.publicKey = value();
    else if (arg === '--private-key') options.privateKey = value();
    else if (arg === '--generate-keys') options.generateKeys = true;
    else throw new Error('Argumento desconhecido: ' + arg);
  }
  if (options.generateKeys) return options;
  if (!Number.isInteger(options.maxDocuments) || options.maxDocuments < 1) throw new Error('--max-documents inválido.');
  if (!options.out === !options.restore) throw new Error('Informe --out <pasta> para exportar ou --restore <arquivo> para restaurar.');
  if (options.out && options.project === onlineProject && !options.publicKey) {
    throw new Error(`O backup de ${onlineProject} contém dados pessoais e exige --public-key (ex.: ${defaultPublicKeyFile.replaceAll('\\', '/')}).`);
  }
  if (options.restore && !options.privateKey && existsSync(defaultPrivateKeyFile)) options.privateKey = defaultPrivateKeyFile;
  return options;
}

async function main() {
  const options = parseArgs(process.argv.slice(2));
  if (options.generateKeys) {
    const {privateFile, publicFile} = generateBackupKeys();
    console.log('Chave privada (guarde uma cópia fora deste computador): ' + privateFile);
    console.log('Chave pública (versionada, usada pelo workflow): ' + publicFile);
    return;
  }
  if (options.project === demoProject) {
    const {configureLocalAdmin} = await import('./local-firebase.mjs');
    configureLocalAdmin();
  } else if (options.project === onlineProject) {
    if (process.env.FIREBASE_AUTH_EMULATOR_HOST || process.env.FIRESTORE_EMULATOR_HOST) {
      throw new Error('Remova as variáveis dos emuladores antes de usar o projeto online.');
    }
    if (options.restore && options.confirmProject !== onlineProject) {
      throw new Error(`Restaurar no projeto online exige --confirm-project ${onlineProject}.`);
    }
  } else {
    throw new Error(`Informe --project ${onlineProject} ou --project ${demoProject}.`);
  }
  const app = initializeApp({projectId: options.project}, 'backup-' + Date.now());
  try {
    const firestore = getFirestore(app);
    if (options.out) {
      const stamp = new Date().toISOString().replace(/[:.]/g, '-');
      const extension = options.publicKey ? encryptedExtension : '.jsonl.gz';
      const file = path.join(options.out, `firestore-${options.project}-${stamp}${extension}`);
      const summary = await writeBackup({
        firestore,
        project: options.project,
        file,
        maxDocuments: options.maxDocuments,
        publicKey: options.publicKey,
      });
      console.log(`Projeto: ${options.project}`);
      console.log(`Documentos: ${summary.documentos} (ausentes com subcoleções: ${summary.ausentes})`);
      for (const [collection, count] of Object.entries(summary.colecoes).sort()) console.log(`  ${collection}: ${count}`);
      console.log('Arquivo: ' + file);
    } else {
      const {header, documents} = await readBackup(options.restore, {privateKey: options.privateKey});
      if (header.projeto !== options.project) {
        console.log(`Atenção: backup de ${header.projeto} restaurado em ${options.project}.`);
      }
      const summary = await restoreFirestore({firestore, documents, overwrite: options.overwrite});
      console.log(`Projeto: ${options.project} | backup de ${header.criadoEm}`);
      console.log(`Criados: ${summary.criados} | substituídos: ${summary.substituidos} | já existentes (mantidos): ${summary.existentes} | ausentes ignorados: ${summary.ausentes} | falhas: ${summary.falhas}`);
      if (summary.falhas > 0) process.exitCode = 1;
    }
  } finally {
    await deleteApp(app);
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  main().catch(error => {
    console.error(error.message);
    process.exitCode = 1;
  });
}
