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
// - o relatório mostra apenas contagens, sem dados pessoais.
import {once} from 'node:events';
import {createReadStream, createWriteStream, mkdirSync, rmSync} from 'node:fs';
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
// não deixa arquivo parcial que pareça completo.
export async function writeBackup({firestore, project, file, maxDocuments, collections, now = new Date()}) {
  mkdirSync(path.dirname(file), {recursive: true});
  const gzip = createGzip();
  const written = pipeline(gzip, createWriteStream(file));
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

export async function readBackup(file) {
  const reader = createInterface({input: createReadStream(file).pipe(createGunzip()), crlfDelay: Infinity});
  let header;
  const documents = [];
  for await (const line of reader) {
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

function parseArgs(argv) {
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
    else throw new Error('Argumento desconhecido: ' + arg);
  }
  if (!Number.isInteger(options.maxDocuments) || options.maxDocuments < 1) throw new Error('--max-documents inválido.');
  if (!options.out === !options.restore) throw new Error('Informe --out <pasta> para exportar ou --restore <arquivo> para restaurar.');
  return options;
}

async function main() {
  const options = parseArgs(process.argv.slice(2));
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
      const file = path.join(options.out, `firestore-${options.project}-${stamp}.jsonl.gz`);
      const summary = await writeBackup({firestore, project: options.project, file, maxDocuments: options.maxDocuments});
      console.log(`Projeto: ${options.project}`);
      console.log(`Documentos: ${summary.documentos} (ausentes com subcoleções: ${summary.ausentes})`);
      for (const [collection, count] of Object.entries(summary.colecoes).sort()) console.log(`  ${collection}: ${count}`);
      console.log('Arquivo: ' + file);
    } else {
      const {header, documents} = await readBackup(options.restore);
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
