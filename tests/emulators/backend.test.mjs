import {before, test} from 'node:test';
import assert from 'node:assert/strict';
import {seedDemoData, fixture} from '../../scripts/seed-emulators.mjs';
import {projectId, emulatorAddress} from '../../scripts/local-firebase.mjs';

before(async () => { await seedDemoData(); });
async function signIn(uid, password = fixture.password) {
  const user = fixture.users.find(user => user.uid === uid);
  const response = await fetch('http://' + emulatorAddress('auth') + '/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-whereisfut', {method:'POST', headers:{'Content-Type':'application/json'}, body:JSON.stringify({email:user.email, password, returnSecureToken:true}), signal:AbortSignal.timeout(10000)});
  return {status:response.status, body:await response.json()};
}
async function summary(data, token) {
  const response = await fetch('http://' + emulatorAddress('functions') + '/' + projectId + '/us-central1/obterResumoGrupo', {method:'POST', headers:{'Content-Type':'application/json', ...(token ? {Authorization:'Bearer ' + token} : {})}, body:JSON.stringify({data}), signal:AbortSignal.timeout(15000)});
  return {status:response.status, body:await response.json()};
}

test('autenticar conta fictícia e recusar senha incorreta', async () => {
  const denied = await signIn('demo-jogador', 'senha-invalida');
  assert.equal(denied.status, 400);
  const authenticated = await signIn('demo-jogador');
  assert.equal(authenticated.status, 200);
  assert.equal(authenticated.body.localId, 'demo-jogador');
});
test('chamar Functions com token do Authentication e consultar Firestore', async () => {
  const login = await signIn('demo-jogador');
  const result = await summary({groupId:fixture.group.id}, login.body.idToken);
  assert.equal(result.status, 200);
  assert.deepEqual(result.body.result, {groupId:fixture.group.id, nomeGrupo:fixture.group.name, local:fixture.group.location, diaSemana:6, horarioPadrao:'19:00', fusoHorario:'America/Bahia', papel:'jogador'});
});
test('negar callable sem login, fora do grupo e com vínculo inativo', async () => {
  assert.equal((await summary({groupId:fixture.group.id})).body.error.status, 'UNAUTHENTICATED');
  for (const uid of ['demo-visitante', 'demo-inativo']) {
    const login = await signIn(uid);
    const result = await summary({groupId:fixture.group.id}, login.body.idToken);
    assert.equal(result.status, 403);
    assert.equal(result.body.error.status, 'PERMISSION_DENIED');
  }
});
test('validar payload e não aceitar UID informado pelo cliente', async () => {
  const login = await signIn('demo-jogador');
  for (const data of [{groupId:fixture.group.id, uid:'demo-organizador'}, {groupId:'racha-demo/members/demo-organizador'}, {groupId:42}]) {
    const result = await summary(data, login.body.idToken);
    assert.equal(result.status, 400);
    assert.equal(result.body.error.status, 'INVALID_ARGUMENT');
  }
});
