// Remove do Firebase Authentication os cadastros que nunca confirmaram o
// e-mail. O plano Spark não oferece Cloud Functions; este script roda fora do
// aplicativo (manualmente ou pelo GitHub Actions) com credencial administrativa.
//
// Travas de segurança:
// - somente contas com e-mail não confirmado e criadas há mais de
//   --min-age-hours (padrão 48 h);
// - nunca remove contas protegidas (UIDs ou e-mails informados);
// - nunca remove contas com perfil ou estatísticas no Firestore, como os
//   cadastros anteriores à exigência de confirmação;
// - aborta sem excluir quando há mais candidatas que --max-deletions;
// - no projeto online, exige uma lista de contas protegidas;
// - o relatório mostra apenas contagens, sem e-mails ou UIDs.
import {execFileSync} from 'node:child_process';
import {existsSync, readFileSync} from 'node:fs';
import path from 'node:path';
import {pathToFileURL} from 'node:url';
import {deleteApp, initializeApp} from 'firebase-admin/app';
import {getAuth} from 'firebase-admin/auth';
import {getFirestore} from 'firebase-admin/firestore';

const onlineProject = 'where-is-fut';
const demoProject = 'demo-whereisfut';

export async function cleanupUnverifiedAccounts({
  auth,
  firestore,
  now = new Date(),
  minAgeHours = 48,
  maxDeletions = 200,
  protectedUids = [],
  protectedEmails = [],
  dryRun = false,
  scope = () => true,
}) {
  if (!Number.isFinite(minAgeHours) || minAgeHours < 0) throw new Error('--min-age-hours inválido.');
  if (!Number.isInteger(maxDeletions) || maxDeletions < 0) throw new Error('--max-deletions inválido.');
  const uids = new Set(protectedUids.map(value => value.trim()).filter(Boolean));
  const emails = new Set(protectedEmails.map(value => value.trim().toLowerCase()).filter(Boolean));
  const cutoff = now.getTime() - minAgeHours * 3600 * 1000;
  const summary = {analisadas: 0, confirmadas: 0, recentes: 0, protegidas: 0, comDados: 0, candidatas: 0, excluidas: 0, falhas: 0, simulacao: dryRun};
  const pending = [];
  let pageToken;
  do {
    const page = await auth.listUsers(1000, pageToken);
    pageToken = page.pageToken;
    for (const user of page.users) {
      if (!scope(user)) continue;
      summary.analisadas++;
      if (user.emailVerified) { summary.confirmadas++; continue; }
      if (uids.has(user.uid) || (user.email && emails.has(user.email.toLowerCase()))) { summary.protegidas++; continue; }
      const created = Date.parse(user.metadata.creationTime);
      if (!Number.isFinite(created) || created > cutoff) { summary.recentes++; continue; }
      pending.push(user.uid);
    }
  } while (pageToken);

  const candidates = [];
  for (let start = 0; start < pending.length; start += 100) {
    const chunk = pending.slice(start, start + 100);
    const refs = chunk.flatMap(uid => [firestore.doc('users/' + uid), firestore.doc('playerStats/' + uid)]);
    const snapshots = await firestore.getAll(...refs);
    chunk.forEach((uid, index) => {
      if (snapshots[index * 2].exists || snapshots[index * 2 + 1].exists) summary.comDados++;
      else candidates.push(uid);
    });
  }
  summary.candidatas = candidates.length;
  if (candidates.length > maxDeletions) {
    throw new Error(`Limpeza abortada: ${candidates.length} candidatas excedem o limite de ${maxDeletions}. Nada foi excluído.`);
  }
  if (dryRun) return summary;
  for (let start = 0; start < candidates.length; start += 1000) {
    const result = await auth.deleteUsers(candidates.slice(start, start + 1000));
    summary.excluidas += result.successCount;
    summary.falhas += result.failureCount;
  }
  return summary;
}

function listFromEnv(name) {
  return (process.env[name] || '').split(/[\s,;]+/).filter(Boolean);
}

function localProtectedAccounts() {
  try {
    const commonDir = execFileSync('git', ['rev-parse', '--git-common-dir'], {encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore']}).trim();
    const file = path.resolve(commonDir, 'info', 'whereisfut-protected-test-accounts.json');
    if (!existsSync(file)) return {uids: [], emails: []};
    const data = JSON.parse(readFileSync(file, 'utf8'));
    return {uids: data.protectedUids || [], emails: data.protectedEmails || []};
  } catch {
    return {uids: [], emails: []};
  }
}

function parseArgs(argv) {
  const options = {dryRun: false, minAgeHours: 48, maxDeletions: 200};
  for (let index = 0; index < argv.length; index++) {
    const arg = argv[index];
    const value = () => {
      const next = argv[++index];
      if (next === undefined) throw new Error(arg + ' exige um valor.');
      return next;
    };
    if (arg === '--project') options.project = value();
    else if (arg === '--min-age-hours') options.minAgeHours = Number(value());
    else if (arg === '--max-deletions') options.maxDeletions = Number(value());
    else if (arg === '--dry-run') options.dryRun = true;
    else throw new Error('Argumento desconhecido: ' + arg);
  }
  return options;
}

async function main() {
  const options = parseArgs(process.argv.slice(2));
  if (options.project === demoProject) {
    const {configureLocalAdmin} = await import('./local-firebase.mjs');
    configureLocalAdmin();
  } else if (options.project === onlineProject) {
    if (process.env.FIREBASE_AUTH_EMULATOR_HOST || process.env.FIRESTORE_EMULATOR_HOST) {
      throw new Error('Remova as variáveis dos emuladores antes de limpar o projeto online.');
    }
  } else {
    throw new Error(`Informe --project ${onlineProject} ou --project ${demoProject}.`);
  }
  const local = localProtectedAccounts();
  const protectedUids = [...listFromEnv('WHEREISFUT_PROTECTED_UIDS'), ...local.uids];
  const protectedEmails = [...listFromEnv('WHEREISFUT_PROTECTED_EMAILS'), ...local.emails];
  if (options.project === onlineProject && protectedUids.length === 0 && protectedEmails.length === 0) {
    throw new Error('Nenhuma conta protegida informada. Configure WHEREISFUT_PROTECTED_UIDS antes de limpar o projeto online.');
  }
  const app = initializeApp({projectId: options.project}, 'limpeza-' + Date.now());
  try {
    const summary = await cleanupUnverifiedAccounts({
      auth: getAuth(app),
      firestore: getFirestore(app),
      minAgeHours: options.minAgeHours,
      maxDeletions: options.maxDeletions,
      protectedUids,
      protectedEmails,
      dryRun: options.dryRun,
    });
    console.log(`Projeto: ${options.project}${summary.simulacao ? ' (simulação, nada foi excluído)' : ''}`);
    console.log(`Contas analisadas: ${summary.analisadas}`);
    console.log(`Confirmadas: ${summary.confirmadas} | recentes (< ${options.minAgeHours} h): ${summary.recentes} | protegidas: ${summary.protegidas} | com dados no Firestore: ${summary.comDados}`);
    console.log(`Não confirmadas elegíveis: ${summary.candidatas} | excluídas: ${summary.excluidas} | falhas: ${summary.falhas}`);
    if (summary.falhas > 0) process.exitCode = 1;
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
