import {before, after, test} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID, createHash} from 'node:crypto';
import {initializeApp, deleteApp} from 'firebase-admin/app';
import {getFirestore, Timestamp} from 'firebase-admin/firestore';
import {fixture, seedDemoData} from '../../scripts/seed-emulators.mjs';
import {configureLocalAdmin, projectId, emulatorAddress} from '../../scripts/local-firebase.mjs';

let app,db;
const password='SomenteTeste#2026';
const groupInput=()=>({operationId:randomUUID(),nomeGrupo:'Grupo de teste',local:'Quadra fictícia',diaSemana:6,horarioPadrao:'19:00',fusoHorario:'America/Bahia'});
const hash=code=>createHash('sha256').update(code).digest('hex');
before(async()=>{configureLocalAdmin();app=initializeApp({projectId},'grupos-testes');db=getFirestore(app);await seedDemoData();});
after(async()=>{await deleteApp(app);});
async function account(profile=true){
  const response=await fetch('http://'+emulatorAddress('auth')+'/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-whereisfut',{
    method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:'teste.'+randomUUID()+'@whereisfut.test',password,returnSecureToken:true}),signal:AbortSignal.timeout(10000)});
  const result=await response.json();assert.equal(response.status,200);
  const user={uid:result.localId,token:result.idToken};
  if(profile)assert.equal((await call('salvarPerfil',{nome:'Pessoa fictícia',apelido:'Demo',posicaoPreferida:'ala'},user)).status,200);
  return user;
}
async function call(name,data,user){
  const response=await fetch('http://'+emulatorAddress('functions')+'/'+projectId+'/us-central1/'+name,{
    method:'POST',headers:{'Content-Type':'application/json',...(user?{Authorization:'Bearer '+user.token}:{})},
    body:JSON.stringify({data}),signal:AbortSignal.timeout(30000)});
  const body=await response.json();return {status:response.status,result:body.result,error:body.error?.status};
}
async function create(user){const response=await call('criarGrupo',groupInput(),user);assert.equal(response.status,200);return response.result;}
async function invite(group,user){const response=await call('criarConvite',{groupId:group.groupId},user);assert.equal(response.status,200);return response.result.codigo;}
async function directRead(path,user){return fetch('http://'+emulatorAddress('firestore')+'/v1/projects/'+projectId+'/databases/(default)/documents/'+path,{headers:user?{Authorization:'Bearer '+user.token}:{},signal:AbortSignal.timeout(10000)});}

test('exigir autenticação em todas as operações',async()=>{
  for(const name of ['salvarPerfil','criarGrupo','listarMeusGrupos','criarConvite','revogarConvite','entrarPorConvite']){
    const response=await call(name,{});assert.equal(response.error,'UNAUTHENTICATED');
  }
});
test('salvar perfil privado e rejeitar campos de privilégio ou identidade',async()=>{
  const user=await account(false);
  assert.equal((await call('criarGrupo',groupInput(),user)).error,'FAILED_PRECONDITION');
  for(const payload of [{nome:'Fulano',apelido:'',posicaoPreferida:'ala',papel:'proprietario'},
    {nome:'Fulano',apelido:'',posicaoPreferida:'ala',uid:'demo-organizador'},
    {nome:'x'.repeat(81),apelido:'',posicaoPreferida:'ala'},
    {nome:'Fulano',apelido:'',posicaoPreferida:'administrador'}]){
    assert.equal((await call('salvarPerfil',payload,user)).error,'INVALID_ARGUMENT');
  }
  assert.equal((await call('salvarPerfil',{nome:'Nova Pessoa',apelido:'',posicaoPreferida:'fixo'},user)).status,200);
  const profile=await db.doc('users/'+user.uid).get();assert.equal(profile.data().nome,'Nova Pessoa');
  assert.ok(profile.data().criadoEm instanceof Timestamp);assert.equal(profile.data().papel,undefined);
  assert.equal((await directRead('users/'+user.uid,user)).status,200);
  assert.equal((await directRead('users/demo-organizador',user)).status,403);
});
test('criar grupo e proprietário juntos e tornar repetição idempotente',async()=>{
  const owner=await account();const input=groupInput();
  const responses=await Promise.all([call('criarGrupo',input,owner),call('criarGrupo',input,owner)]);
  assert.ok(responses.every(result=>result.status===200));
  assert.equal(responses[0].result.groupId,responses[1].result.groupId);
  const group=responses[0].result;
  const member=await db.doc('groups/'+group.groupId+'/members/'+owner.uid).get();
  assert.equal(member.data().papel,'proprietario');assert.equal(member.data().ativo,true);
  assert.equal((await db.doc('users/'+owner.uid+'/groups/'+group.groupId).get()).exists,true);
  assert.equal((await db.collection('groups/'+group.groupId+'/members').get()).size,1);
  assert.equal((await call('criarGrupo',{...input,nomeGrupo:'Outra solicitação'},owner)).error,'ALREADY_EXISTS');
  for(const payload of [{...groupInput(),uid:'demo-organizador'},{...groupInput(),papel:'administrador'},{...groupInput(),diaSemana:9},{...groupInput(),horarioPadrao:'25:70'}]){
    assert.equal((await call('criarGrupo',payload,owner)).error,'INVALID_ARGUMENT');
  }
});
test('negar grupo por ID conhecido antes do convite e permitir só após ingresso',async()=>{
  const owner=await account();const visitor=await account();const group=await create(owner);
  assert.equal((await directRead('groups/'+group.groupId,visitor)).status,403);
  assert.equal((await directRead('groups/'+group.groupId)).status,403);
  assert.equal((await directRead('groups/'+group.groupId+'/members/'+owner.uid,visitor)).status,403);
  assert.equal((await call('obterResumoGrupo',{groupId:group.groupId},visitor)).error,'PERMISSION_DENIED');
  assert.deepEqual((await call('listarMeusGrupos',{},visitor)).result.groups,[]);
  assert.equal((await call('criarConvite',{groupId:group.groupId},visitor)).error,'PERMISSION_DENIED');
  const code=await invite(group,owner);const invitation=await db.doc('invites/'+hash(code)).get();
  assert.equal(invitation.exists,true);assert.equal(invitation.data().codigo,undefined);
  assert.equal((await directRead('invites/'+hash(code),owner)).status,403);
  assert.equal((await call('entrarPorConvite',{codigo:code,papel:'proprietario'},visitor)).error,'INVALID_ARGUMENT');
  const joined=await call('entrarPorConvite',{codigo:code},visitor);assert.equal(joined.status,200);assert.equal(joined.result.papel,'jogador');
  assert.equal((await directRead('groups/'+group.groupId,visitor)).status,200);
  assert.equal((await call('listarMeusGrupos',{},visitor)).result.groups[0].groupId,group.groupId);
  assert.equal((await call('criarConvite',{groupId:group.groupId},visitor)).error,'PERMISSION_DENIED');
  assert.equal((await call('revogarConvite',{groupId:group.groupId,codigo:code},visitor)).error,'PERMISSION_DENIED');
  assert.equal((await call('entrarPorConvite',{codigo:code},visitor)).status,200);
  assert.equal((await db.doc('invites/'+hash(code)).get()).data().usos,1);
});
test('consumir convite de uso único atomicamente em disputa entre usuários',async()=>{
  const owner=await account();const a=await account();const b=await account();const group=await create(owner);const code=await invite(group,owner);
  const results=await Promise.all([call('entrarPorConvite',{codigo:code},a),call('entrarPorConvite',{codigo:code},b)]);
  assert.equal(results.filter(result=>result.status===200).length,1);
  assert.equal(results.filter(result=>result.error==='FAILED_PRECONDITION').length,1);
  assert.equal((await db.doc('invites/'+hash(code)).get()).data().usos,1);
  assert.equal((await db.collection('groups/'+group.groupId+'/members').get()).size,2);
});
test('negar convites expirados, revogados, substituídos e inválidos',async()=>{
  const owner=await account();const visitor=await account();const group=await create(owner);
  const expired=await invite(group,owner);await db.doc('invites/'+hash(expired)).update({expiraEm:Timestamp.fromMillis(Date.now()-1000)});
  assert.equal((await call('entrarPorConvite',{codigo:expired},visitor)).error,'FAILED_PRECONDITION');
  const old=await invite(group,owner);const code=await invite(group,owner);
  assert.equal((await call('entrarPorConvite',{codigo:old},visitor)).error,'FAILED_PRECONDITION');
  assert.equal((await call('revogarConvite',{groupId:group.groupId,codigo:code},owner)).status,200);
  assert.equal((await call('revogarConvite',{groupId:group.groupId,codigo:code},owner)).status,200);
  assert.equal((await call('entrarPorConvite',{codigo:code},visitor)).error,'FAILED_PRECONDITION');
  assert.equal((await call('entrarPorConvite',{codigo:'A'.repeat(43)},visitor)).error,'FAILED_PRECONDITION');
  assert.equal((await db.doc('groups/'+group.groupId+'/members/'+visitor.uid).get()).exists,false);
});
test('não reativar integrante inativo e revalidar emissor e acesso em cada chamada',async()=>{
  const owner=await account();const visitor=await account();const group=await create(owner);const code=await invite(group,owner);
  await call('entrarPorConvite',{codigo:code},visitor);
  await db.doc('groups/'+group.groupId+'/members/'+visitor.uid).update({ativo:false});
  assert.equal((await directRead('groups/'+group.groupId,visitor)).status,403);
  assert.deepEqual((await call('listarMeusGrupos',{},visitor)).result.groups,[]);
  assert.equal((await call('obterResumoGrupo',{groupId:group.groupId},visitor)).error,'PERMISSION_DENIED');
  const another=await invite(group,owner);
  assert.equal((await call('entrarPorConvite',{codigo:another},visitor)).error,'PERMISSION_DENIED');
  await db.doc('groups/'+group.groupId+'/members/'+owner.uid).update({ativo:false});
  const outsider=await account();
  assert.equal((await call('entrarPorConvite',{codigo:another},outsider)).error,'FAILED_PRECONDITION');
});
test('propagar perfil compartilhado sem permitir mudar papel, nota ou posição oficial',async()=>{
  const user=await account();const group=await create(user);const member=db.doc('groups/'+group.groupId+'/members/'+user.uid);
  await member.update({notaHabilidade:4,posicaoNoGrupo:'goleiro'});
  assert.equal((await call('salvarPerfil',{nome:'Novo Nome',apelido:'Novo Apelido',posicaoPreferida:'pivo'},user)).status,200);
  const updated=await member.get();assert.equal(updated.data().nomeExibicao,'Novo Apelido');assert.equal(updated.data().papel,'proprietario');
  assert.equal(updated.data().notaHabilidade,4);assert.equal(updated.data().posicaoNoGrupo,'goleiro');
});


test('ignorar índice pessoal sem vínculo e impedir criação além da cota sem dados parciais',async()=>{
  const owner=await account();const visitor=await account();const group=await create(owner);
  await db.doc('users/'+visitor.uid+'/groups/'+group.groupId).set({groupId:group.groupId});
  assert.deepEqual((await call('listarMeusGrupos',{},visitor)).result.groups,[]);
  assert.equal((await directRead('groups/'+group.groupId,visitor)).status,403);
  const batch=db.batch();for(let i=0;i<49;i++)batch.set(db.doc('users/'+visitor.uid+'/groups/indice-'+i),{groupId:'indice-'+i});await batch.commit();
  const input=groupInput();assert.equal((await call('criarGrupo',input,visitor)).error,'RESOURCE_EXHAUSTED');
  const groupId=hash(visitor.uid+':'+input.operationId).slice(0,32);
  assert.equal((await db.doc('groups/'+groupId).get()).exists,false);
  assert.equal((await db.doc('groups/'+groupId+'/members/'+visitor.uid).get()).exists,false);
});
