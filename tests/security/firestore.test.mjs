import {before, after, test} from 'node:test';
import {readFileSync} from 'node:fs';
import {initializeTestEnvironment, assertFails, assertSucceeds} from '@firebase/rules-unit-testing';
import {doc, getDoc, getDocs, collection, setDoc, updateDoc, serverTimestamp} from 'firebase/firestore';
import {seedDemoData, fixture} from '../../scripts/seed-emulators.mjs';
import {projectId} from '../../scripts/local-firebase.mjs';

let environment;
before(async () => {
  environment = await initializeTestEnvironment({projectId, firestore:{host:'127.0.0.1', port:8080, rules:readFileSync(new URL('../../firestore.rules', import.meta.url),'utf8')}});
  await seedDemoData();
});
after(async () => { await environment?.cleanup(); });
const database = uid => uid ? environment.authenticatedContext(uid).firestore() : environment.unauthenticatedContext().firestore();
const groupPath = 'groups/' + fixture.group.id;

test('negar acesso sem login e de integrante de outro grupo', async () => {
  await assertFails(getDoc(doc(database(), groupPath)));
  await assertFails(getDoc(doc(database('demo-visitante'), groupPath)));
  await assertFails(getDoc(doc(database('demo-inativo'), groupPath)));
});
test('permitir leitura do grupo e partidas somente a membro ativo', async () => {
  const db = database('demo-jogador');
  await assertSucceeds(getDoc(doc(db, groupPath)));
  await assertSucceeds(getDocs(collection(db, groupPath + '/matches')));
  await assertFails(getDocs(collection(db, 'groups')));
});
test('manter perfis privados por titular', async () => {
  const db = database('demo-jogador');
  await assertSucceeds(getDoc(doc(db, 'users/demo-jogador')));
  await assertFails(getDoc(doc(db, 'users/demo-organizador')));
  await assertFails(getDocs(collection(db, 'users')));
});
test('aceitar perfil válido e negar campos administrativos e tamanhos inválidos', async () => {
  const db = database('demo-jogador');
  const profile = doc(db, 'users/demo-jogador');
  await assertSucceeds(updateDoc(profile, {apelido:'Apelido de teste', atualizadoEm:serverTimestamp()}));
  await assertFails(updateDoc(profile, {papel:'proprietario', atualizadoEm:serverTimestamp()}));
  await assertFails(updateDoc(profile, {apelido:'x'.repeat(31), atualizadoEm:serverTimestamp()}));
  await assertFails(updateDoc(profile, {posicaoPreferida:'administrador', atualizadoEm:serverTimestamp()}));
  await assertFails(updateDoc(doc(db, 'users/demo-organizador'), {apelido:'Alterado', atualizadoEm:serverTimestamp()}));
});
test('criar perfil somente no próprio UID com timestamps do servidor', async () => {
  const db = database('demo-novo');
  const profile = {nome:'Novo Demo', apelido:'Novo', posicaoPreferida:'ala', criadoEm:serverTimestamp(), atualizadoEm:serverTimestamp()};
  await assertSucceeds(setDoc(doc(db, 'users/demo-novo'), profile));
  await assertFails(setDoc(doc(db, 'users/demo-terceiro'), profile));
});
test('impedir escrita direta de vínculo, presença, resultado e ranking', async () => {
  for (const uid of ['demo-jogador', 'demo-organizador']) {
    const db = database(uid);
    await assertFails(updateDoc(doc(db, groupPath + '/members/demo-jogador'), {papel:'proprietario'}));
    await assertFails(setDoc(doc(db, groupPath + '/matches/' + fixture.matchId + '/attendance/demo-jogador'), {status:'confirmado'}));
    await assertFails(updateDoc(doc(db, groupPath + '/matches/' + fixture.matchId), {status:'finalizada'}));
    await assertFails(setDoc(doc(db, groupPath + '/stats/demo-jogador'), {gols:999}));
  }
});
test('ocultar recibos, dispositivos e convites; restringir auditoria', async () => {
  const db = database('demo-jogador');
  await assertFails(getDoc(doc(db, groupPath + '/matches/' + fixture.matchId + '/operations/recibo-demo')));
  await assertFails(getDoc(doc(db, 'users/demo-jogador/devices/aparelho-demo')));
  await assertFails(getDoc(doc(db, 'invites/convite-demo')));
  await assertFails(getDoc(doc(db, groupPath + '/audit/evento-demo')));
  await assertSucceeds(getDoc(doc(database('demo-organizador'), groupPath + '/audit/evento-demo')));
});
