import {after, before, test} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {deleteApp, initializeApp} from 'firebase-admin/app';
import {getAuth} from 'firebase-admin/auth';
import {getFirestore} from 'firebase-admin/firestore';
import {configureLocalAdmin, projectId} from '../../scripts/local-firebase.mjs';
import {cleanupUnverifiedAccounts} from '../../scripts/cleanup-unverified-accounts.mjs';

let app, auth, firestore;
const now = new Date('2026-11-20T12:00:00Z');
const old = '2026-11-15T12:00:00Z';
const recent = '2026-11-20T06:00:00Z';

before(() => {
  configureLocalAdmin();
  app = initializeApp({projectId}, 'limpeza-teste-' + randomUUID());
  auth = getAuth(app);
  firestore = getFirestore(app);
});
after(async () => app && deleteApp(app));

// Cada teste usa um prefixo próprio e limita a limpeza a ele, sem afetar
// contas de outras suítes ou do seed no mesmo emulador.
async function scenario() {
  const prefix = 'limpeza-' + randomUUID().slice(0, 8) + '-';
  const account = (name, emailVerified, creationTime) => ({
    uid: prefix + name,
    email: `${prefix}${name}@whereisfut.test`,
    emailVerified,
    metadata: {creationTime, lastSignInTime: creationTime},
  });
  const users = [
    account('confirmada', true, old),
    account('abandonada', false, old),
    account('recente', false, recent),
    account('protegida-uid', false, old),
    account('protegida-email', false, old),
    account('com-perfil', false, old),
    account('com-carreira', false, old),
  ];
  const result = await auth.importUsers(users);
  assert.equal(result.failureCount, 0);
  await firestore.doc(`users/${prefix}com-perfil`).set({nome: 'Conta legada'});
  await firestore.doc(`playerStats/${prefix}com-carreira`).set({partidas: 3});
  return {
    prefix,
    options: {
      auth,
      firestore,
      now,
      protectedUids: [prefix + 'protegida-uid'],
      protectedEmails: [`${prefix.toUpperCase()}PROTEGIDA-EMAIL@WHEREISFUT.TEST`],
      scope: user => user.uid.startsWith(prefix),
    },
  };
}

async function remaining(prefix) {
  const page = await auth.listUsers(1000);
  return page.users.filter(user => user.uid.startsWith(prefix)).map(user => user.uid.slice(prefix.length)).sort();
}

test('excluir somente cadastros não confirmados antigos, sem dados e não protegidos', async () => {
  const {prefix, options} = await scenario();
  const summary = await cleanupUnverifiedAccounts(options);
  assert.deepEqual(summary, {
    analisadas: 7, confirmadas: 1, recentes: 1, protegidas: 2, comDados: 2,
    candidatas: 1, excluidas: 1, falhas: 0, simulacao: false,
  });
  assert.deepEqual(await remaining(prefix), [
    'com-carreira', 'com-perfil', 'confirmada', 'protegida-email', 'protegida-uid', 'recente',
  ]);
  const again = await cleanupUnverifiedAccounts(options);
  assert.equal(again.candidatas, 0);
  assert.equal(again.excluidas, 0);
});

test('simular sem excluir nenhuma conta', async () => {
  const {prefix, options} = await scenario();
  const summary = await cleanupUnverifiedAccounts({...options, dryRun: true});
  assert.equal(summary.candidatas, 1);
  assert.equal(summary.excluidas, 0);
  assert.equal(summary.simulacao, true);
  assert.equal((await remaining(prefix)).length, 7);
});

test('respeitar a idade mínima configurada', async () => {
  const {prefix, options} = await scenario();
  // Com 7 dias, as contas criadas há 5 dias também são recentes; as
  // protegidas continuam contadas como protegidas.
  const summary = await cleanupUnverifiedAccounts({...options, minAgeHours: 24 * 7});
  assert.equal(summary.recentes, 4);
  assert.equal(summary.protegidas, 2);
  assert.equal(summary.candidatas, 0);
  assert.equal(summary.excluidas, 0);
  assert.equal((await remaining(prefix)).length, 7);
});

test('abortar sem excluir quando as candidatas excedem o limite', async () => {
  const {prefix, options} = await scenario();
  await assert.rejects(
    cleanupUnverifiedAccounts({...options, maxDeletions: 0}),
    /Limpeza abortada: 1 candidatas excedem o limite de 0/,
  );
  assert.equal((await remaining(prefix)).length, 7);
});
