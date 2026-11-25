import {before, after, test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {initializeTestEnvironment, assertSucceeds, assertFails} from '@firebase/rules-unit-testing';
import {
  collection, collectionGroup, documentId, getDocs, getDoc, doc,
  query, orderBy, limit, startAfter, writeBatch, updateDoc, deleteDoc, Timestamp,
} from 'firebase/firestore';
import {profile, group, invite, join, match, change, op} from '../support/spark-client.mjs';
import {prepare, start, operate, action, apply, sr, initial} from '../support/live-client.mjs';

let env;
const db = uid => uid
  ? env.authenticatedContext(uid, {email_verified: true}).firestore()
  : env.unauthenticatedContext().firestore();
const results = (database, uid) => collection(database, `playerStats/${uid}/results`);
const page = (database, uid, size = 20) => query(
  results(database, uid), orderBy('criadoEm', 'desc'), orderBy(documentId(), 'desc'), limit(size),
);

// Mesmo contrato das demais suítes: emulador local e projeto demo, configuráveis para execuções isoladas.
const endpoint = (process.env.FIRESTORE_EMULATOR_HOST || '127.0.0.1:8080').split(':');
const projectId = process.env.FIREBASE_EMULATOR_PROJECT_ID || 'demo-whereisfut';
if (endpoint.length !== 2 || endpoint[0] !== '127.0.0.1' || !Number.isInteger(Number(endpoint[1]))
  || Number(endpoint[1]) < 1 || Number(endpoint[1]) > 65535 || !projectId.startsWith('demo-')) {
  throw Error('Use somente emuladores locais em projeto demo.');
}

before(async () => {
  env = await initializeTestEnvironment({
    projectId,
    firestore: {host: endpoint[0], port: Number(endpoint[1]), rules: readFileSync('firestore.rules', 'utf8')},
  });
});
after(async () => env?.cleanup());

async function seedHistory() {
  const uid = `historico-${op()}`, peer = `integrante-${op()}`, groupId = `grupo-${op()}`;
  await env.withSecurityRulesDisabled(async context => {
    const database = context.firestore(), batch = writeBatch(database);
    batch.set(sr(database, uid), initial());
    batch.set(doc(database, `groups/${groupId}/members/${uid}`), {ativo: false, papel: 'jogador'});
    batch.set(doc(database, `groups/${groupId}/members/${peer}`), {ativo: true, papel: 'proprietario'});
    for (let n = 0; n < 23; n++) {
      batch.set(doc(results(database, uid), `resultado-${String(n).padStart(2, '0')}`), {
        uid, groupId, matchId: `partida-${n}`, antes: initial(),
        depois: {...initial(), partidas: 1, versao: 1},
        // Precisão abaixo de microssegundos e datas empatadas para validar cursor.
        criadoEm: new Timestamp(1794945600 + Math.floor(n / 2), 123456789),
        aplicadaPorUid: peer,
      });
    }
    await batch.commit();
  });
  return {uid, peer, groupId};
}

test('paginar recibos anteriores com datas empatadas sem perda nem duplicação', async () => {
  const {uid} = await seedHistory(), database = db(uid);
  const first = await assertSucceeds(getDocs(page(database, uid)));
  const next = await assertSucceeds(getDocs(query(page(database, uid), startAfter(first.docs.at(-1)))));
  assert.equal(first.size, 20);
  assert.equal(next.size, 3);
  assert.deepEqual([...first.docs, ...next.docs].map(d => d.id),
    Array.from({length: 23}, (_, n) => `resultado-${String(22 - n).padStart(2, '0')}`));
  assert.deepEqual((await getDoc(sr(database, uid))).data(), initial());
});

test('restringir listagem ao titular verificado mesmo após sair do grupo', async () => {
  const {uid, peer} = await seedHistory();
  await assertSucceeds(getDocs(page(db(uid), uid)));
  for (const database of [db(), db(peer), db(`externo-${op()}`), env.authenticatedContext(uid, {email_verified: false}).firestore()]) {
    await assertFails(getDocs(page(database, uid)));
  }
  await assertFails(getDocs(query(collectionGroup(db(uid), 'results'), limit(20))));
  await assertFails(getDocs(collection(db(uid), 'playerStats')));
});

test('exigir paginação limitada e manter recibos imutáveis', async () => {
  const {uid} = await seedHistory(), database = db(uid);
  await assertFails(getDocs(results(database, uid)));
  await assertFails(getDocs(page(database, uid, 21)));
  const receipt = doc(results(database, uid), 'resultado-00');
  await assertSucceeds(getDoc(receipt));
  await assertFails(updateDoc(receipt, {'depois.gols': 999}));
  await assertFails(deleteDoc(receipt));
});

test('consultar resultado real reaplicado sem duplicar histórico ou totais', async () => {
  const owner = `painel-${op()}`, player = `jogador-${op()}`, database = db(owner);
  await profile(database, owner);
  await profile(db(player), player);
  const g = await group(database, owner);
  await join(db(player), player, await invite(database, owner, g));
  const m = await match(database, owner, g, 2, 0);
  await change(database, owner, g, m);
  await change(db(player), player, g, m);
  const draw = await prepare(database, owner, g, m);
  const team = draw.players.find(p => p.uid === owner).time;
  await start(database, owner, g, m);
  await operate(database, owner, g, m, action('gol', owner, 0, {jogadorUid: owner, time: team}));
  await operate(database, owner, g, m, action('finalizar', owner, 0, {rodando: false}));
  await apply(database, owner, g, m, owner);
  await apply(database, owner, g, m, owner);
  for (let attempt = 0; attempt < 2; attempt++) {
    const history = await getDocs(page(database, owner));
    assert.equal(history.size, 1);
    const receipt = history.docs[0].data();
    assert.equal(receipt.depois.gols - receipt.antes.gols, 1);
    assert.equal(receipt.depois.partidas - receipt.antes.partidas, 1);
    assert.equal(receipt.matchId, m);
  }
  assert.equal((await getDoc(sr(database, owner))).data().partidas, 1);
});
