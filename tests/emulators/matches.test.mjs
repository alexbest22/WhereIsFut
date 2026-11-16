import {before, after, test} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {initializeApp, deleteApp} from 'firebase-admin/app';
import {getFirestore, Timestamp} from 'firebase-admin/firestore';
import {configureLocalAdmin, projectId, emulatorAddress} from '../../scripts/local-firebase.mjs';

let app,db,owner,players,goalkeepers;
async function rpc(name,data,user) {
  const response=await fetch('http://'+emulatorAddress('functions')+'/'+projectId+'/us-central1/'+name,{
    method:'POST',headers:{'Content-Type':'application/json',...(user?{Authorization:'Bearer '+user.token}:{})},
    body:JSON.stringify({data}),signal:AbortSignal.timeout(45000)});
  const body=await response.json();return {status:response.status,result:body.result,error:body.error?.status};
}
async function account(position='ala') {
  const email='presenca.'+randomUUID()+'@whereisfut.test';
  const response=await fetch('http://'+emulatorAddress('auth')+'/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-whereisfut',{
    method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email,password:'SomentePresenca#2026',returnSecureToken:true})});
  const body=await response.json();assert.equal(response.status,200);
  const user={uid:body.localId,token:body.idToken,position};
  assert.equal((await rpc('salvarPerfil',{nome:'Pessoa de teste',apelido:'',posicaoPreferida:position},user)).status,200);return user;
}
before(async()=>{
  configureLocalAdmin();app=initializeApp({projectId},'partidas-testes');db=getFirestore(app);
  owner=await account();players=await Promise.all([account(),account(),account(),account()]);goalkeepers=await Promise.all([account('goleiro'),account('goleiro')]);
});
after(async()=>{await deleteApp(app);});
function creation(groupId,total=1,keepers=0){return {groupId,operationId:randomUUID(),dataHoraMillis:Date.now()+86400000,limiteJogadores:total,limiteGoleiros:keepers};}
async function scenario(total=1,keepers=0) {
  const group=await rpc('criarGrupo',{operationId:randomUUID(),nomeGrupo:'Grupo de presença',local:'Quadra fictícia',diaSemana:6,horarioPadrao:'19:00',fusoHorario:'America/Bahia'},owner);
  assert.equal(group.status,200);const groupId=group.result.groupId;
  // Os vínculos são fixtures administrativas; as operações em teste usam tokens reais do Authentication.
  const batch=db.batch();for(const user of [...players,...goalkeepers])batch.set(db.doc('groups/'+groupId+'/members/'+user.uid),{
    papel:'jogador',ativo:true,posicaoNoGrupo:user.position,nomeExibicao:'Pessoa de teste',fotoUrl:'',notaHabilidade:3,tipo:'avulso',entrouEm:Timestamp.now()});await batch.commit();
  const result=await rpc('criarPartida',creation(groupId,total,keepers),owner);assert.equal(result.status,200);
  return {groupId,matchId:result.result.matchId};
}
const command=(ids,operationId=randomUUID())=>({...ids,operationId});
const path=ids=>'groups/'+ids.groupId+'/matches/'+ids.matchId;
const record=async ids=>(await db.doc(path(ids)).get()).data();
const entry=async(ids,user)=>(await db.doc(path(ids)+'/attendance/'+user.uid).get()).data();
async function direct(ids,user,method='GET',suffix='',fields) {
  return fetch('http://'+emulatorAddress('firestore')+'/v1/projects/'+projectId+'/databases/(default)/documents/'+path(ids)+suffix,{
    method,headers:{'Content-Type':'application/json',...(user?{Authorization:'Bearer '+user.token}:{})},...(fields?{body:JSON.stringify({fields})}:{})});
}

test('exigir autenticação, papel administrativo e dados válidos para criar partida',async()=>{
  const ids=await scenario();
  for(const name of ['criarPartida','confirmarPresenca','cancelarPresenca','promoverEspera'])assert.equal((await rpc(name,{})).error,'UNAUTHENTICATED');
  assert.equal((await rpc('criarPartida',creation(ids.groupId),players[0])).error,'PERMISSION_DENIED');
  for(const bad of [{...creation(ids.groupId),limiteJogadores:0},{...creation(ids.groupId),limiteGoleiros:2},
    {...creation(ids.groupId),dataHoraMillis:Date.now()-10000},{...creation(ids.groupId),dataHoraMillis:Date.now()+400*86400000},
    {...creation(ids.groupId),uid:owner.uid},{...creation(ids.groupId),confirmadosLinha:99}])assert.equal((await rpc('criarPartida',bad,owner)).error,'INVALID_ARGUMENT');
  const input=creation(ids.groupId,4,1);const a=await rpc('criarPartida',input,owner);const b=await rpc('criarPartida',input,owner);
  assert.equal(a.result.matchId,b.result.matchId);assert.equal((await rpc('criarPartida',{...input,limiteJogadores:5},owner)).error,'ALREADY_EXISTS');
  const created=await record({groupId:ids.groupId,matchId:a.result.matchId});assert.equal(created.proximaOrdem,1);assert.equal(created.versaoElenco,0);
  assert.equal(created.confirmadosLinha,0);assert.equal(created.confirmadosGoleiros,0);assert.equal(created.status,'aberta');
});
test('duas pessoas disputando a última vaga: confirmar uma e colocar a outra na espera',async()=>{
  for(let round=0;round<3;round++) {
    const ids=await scenario();const requests=[command(ids),command(ids)];
    const responses=await Promise.all(players.slice(0,2).map((user,i)=>rpc('confirmarPresenca',requests[i],user)));
    assert.ok(responses.every(response=>response.status===200));
    assert.deepEqual(responses.map(r=>r.result.status).sort(),['confirmado','espera']);
    const match=await record(ids);assert.equal(match.confirmadosLinha,1);assert.equal(match.confirmadosGoleiros,0);assert.equal(match.proximaOrdem,3);
    const entries=await Promise.all(players.slice(0,2).map(user=>entry(ids,user)));
    assert.deepEqual(entries.map(e=>e.ordemEntrada).sort(),[1,2]);assert.ok(entries.every(e=>e.solicitadoEm instanceof Timestamp));
    const replay=await rpc('confirmarPresenca',requests[0],players[0]);assert.deepEqual(replay.result,responses[0].result);
    assert.equal((await record(ids)).proximaOrdem,3);
  }
});
test('cancelar confirmado promove automaticamente o primeiro da fila e reinscrição vai ao final',async()=>{
  const ids=await scenario();const [a,b,c]=players;
  for(const user of [a,b,c])assert.equal((await rpc('confirmarPresenca',command(ids),user)).status,200);
  const cancel=command(ids);const result=await rpc('cancelarPresenca',cancel,a);
  assert.equal(result.result.status,'cancelado');assert.deepEqual(result.result.promovidos,[b.uid]);
  assert.equal((await entry(ids,b)).status,'confirmado');assert.equal((await entry(ids,c)).status,'espera');
  assert.equal((await record(ids)).confirmadosLinha,1);
  assert.deepEqual((await rpc('cancelarPresenca',cancel,a)).result,result.result);
  assert.equal((await rpc('confirmarPresenca',command(ids),a)).result.status,'espera');
  assert.equal((await entry(ids,a)).ordemEntrada,4);
  assert.deepEqual((await rpc('cancelarPresenca',command(ids),b)).result.promovidos,[c.uid]);
  assert.equal((await entry(ids,a)).status,'espera');
});
test('não duplicar confirmação ou cancelamento e rejeitar reuso da operação com outra ação',async()=>{
  const ids=await scenario();const user=players[0];const input=command(ids);
  const responses=await Promise.all([rpc('confirmarPresenca',input,user),rpc('confirmarPresenca',input,user)]);
  assert.deepEqual(responses[0].result,responses[1].result);assert.equal((await record(ids)).proximaOrdem,2);
  assert.equal((await rpc('cancelarPresenca',input,user)).error,'ALREADY_EXISTS');
  await rpc('confirmarPresenca',command(ids),user);assert.equal((await record(ids)).proximaOrdem,2);
  await rpc('cancelarPresenca',command(ids),user);const version=(await record(ids)).versaoElenco;
  await rpc('cancelarPresenca',command(ids),user);assert.equal((await record(ids)).versaoElenco,version);assert.equal((await record(ids)).confirmadosLinha,0);
});
test('preservar reservas de goleiros sem converter cotas e promover somente a mesma categoria',async()=>{
  const ids=await scenario(3,1);const [a,b,c]=players;const [g1,g2]=goalkeepers;
  for(const user of [a,b,c])await rpc('confirmarPresenca',command(ids),user);
  assert.equal((await entry(ids,c)).status,'espera');assert.equal((await record(ids)).confirmadosGoleiros,0);
  for(const user of [g1,g2])await rpc('confirmarPresenca',command(ids),user);
  const result=await rpc('cancelarPresenca',command(ids),g1);assert.deepEqual(result.result.promovidos,[g2.uid]);
  assert.equal((await entry(ids,c)).status,'espera');assert.equal((await entry(ids,g2)).status,'confirmado');
  const onlyKeepers=await scenario(2,2);assert.equal((await rpc('confirmarPresenca',command(onlyKeepers),a)).result.status,'espera');
  const noKeepers=await scenario(2,0);assert.equal((await rpc('confirmarPresenca',command(noKeepers),g1)).result.status,'espera');
});
test('manter categoria da inscrição e obter uma nova pela posição canônica ao reinscrever',async()=>{
  const ids=await scenario(2,1);const user=players[0];await rpc('confirmarPresenca',command(ids),user);
  await db.doc('groups/'+ids.groupId+'/members/'+user.uid).update({posicaoNoGrupo:'goleiro'});
  assert.equal((await rpc('confirmarPresenca',command(ids),user)).result.categoriaVaga,'linha');
  await rpc('cancelarPresenca',command(ids),user);const again=await rpc('confirmarPresenca',command(ids),user);
  assert.equal(again.result.categoriaVaga,'goleiro');assert.equal(again.result.ordemEntrada,2);
  assert.equal((await rpc('confirmarPresenca',{...command(ids),categoriaVaga:'linha'},goalkeepers[0])).error,'INVALID_ARGUMENT');
});
test('pular integrante inativo da espera sem pular integrantes ativos mais antigos',async()=>{
  const ids=await scenario();const [a,b,c]=players;
  for(const user of [a,b,c])await rpc('confirmarPresenca',command(ids),user);
  await db.doc('groups/'+ids.groupId+'/members/'+b.uid).update({ativo:false});
  const result=await rpc('cancelarPresenca',command(ids),a);assert.deepEqual(result.result.promovidos,[c.uid]);
  assert.equal((await entry(ids,b)).status,'cancelado');assert.equal((await entry(ids,c)).status,'confirmado');
});
test('promover por operação administrativa somente com vaga e sem escolher terceiro ou furar fila',async()=>{
  const ids=await scenario();const [a,b,c]=players;
  for(const user of [a,b,c])await rpc('confirmarPresenca',command(ids),user);
  assert.equal((await rpc('promoverEspera',{...command(ids),categoria:'linha'},b)).error,'PERMISSION_DENIED');
  assert.equal((await rpc('promoverEspera',{...command(ids),categoria:'linha'},owner)).error,'FAILED_PRECONDITION');
  assert.equal((await rpc('promoverEspera',{...command(ids),categoria:'linha',uid:c.uid},owner)).error,'INVALID_ARGUMENT');
  await db.doc('groups/'+ids.groupId+'/members/'+a.uid).update({ativo:false});
  const input={...command(ids),categoria:'linha'};const result=await rpc('promoverEspera',input,owner);
  assert.equal(result.status,200);assert.deepEqual(result.result.promovidos,[b.uid]);
  assert.deepEqual((await rpc('promoverEspera',input,owner)).result,result.result);assert.equal((await entry(ids,c)).status,'espera');
  assert.equal((await record(ids)).confirmadosLinha,1);
});
test('negar acesso fora do grupo, UID forjado, escrita direta e operações de partidas fechadas',async()=>{
  const ids=await scenario();const outsider=await account();const user=players[0];
  assert.equal((await direct(ids,outsider)).status,403);assert.equal((await direct(ids)).status,403);
  assert.equal((await rpc('confirmarPresenca',command(ids),outsider)).error,'PERMISSION_DENIED');
  for(const extra of [{uid:players[1].uid},{ordemEntrada:1},{solicitadoEm:0},{status:'confirmado'}])
    assert.equal((await rpc('confirmarPresenca',{...command(ids),...extra},user)).error,'INVALID_ARGUMENT');
  assert.equal((await direct(ids,owner,'PATCH','',{confirmadosLinha:{integerValue:'99'}})).status,403);
  assert.equal((await direct(ids,user,'PATCH','/attendance/'+user.uid,{status:{stringValue:'confirmado'}})).status,403);
  const original=command(ids);await rpc('confirmarPresenca',original,user);
  for(const status of ['em_andamento','finalizada']) {
    await db.doc(path(ids)).update({status});
    for(const name of ['confirmarPresenca','cancelarPresenca'])assert.equal((await rpc(name,command(ids),user)).error,'FAILED_PRECONDITION');
    assert.equal((await rpc('promoverEspera',{...command(ids),categoria:'linha'},owner)).error,'FAILED_PRECONDITION');
  }
  assert.equal((await rpc('confirmarPresenca',original,user)).result.status,'confirmado');
  await db.doc('groups/'+ids.groupId+'/members/'+user.uid).update({ativo:false});
  assert.equal((await rpc('confirmarPresenca',original,user)).error,'PERMISSION_DENIED');
});
test('usar inscrições reais para reparar contadores sem ultrapassar a capacidade',async()=>{
  const ids=await scenario();await rpc('confirmarPresenca',command(ids),players[0]);
  await db.doc(path(ids)).update({confirmadosLinha:0});
  assert.equal((await rpc('confirmarPresenca',command(ids),players[1])).result.status,'espera');
  assert.equal((await record(ids)).confirmadosLinha,1);
});
test('limitar inscrições ativas sem escritas parciais ao exceder a cota',async()=>{
  const ids=await scenario(100,0);const batch=db.batch();
  for(let i=1;i<=200;i++) {
    const uid='lotacao-'+i;
    batch.set(db.doc('groups/'+ids.groupId+'/members/'+uid),{ativo:true,papel:'jogador',posicaoNoGrupo:'ala'});
    batch.set(db.doc(path(ids)+'/attendance/'+uid),{status:i<=100?'confirmado':'espera',categoriaVaga:'linha',ordemEntrada:i,solicitadoEm:Timestamp.now()});
  }
  batch.update(db.doc(path(ids)),{proximaOrdem:201,confirmadosLinha:100});await batch.commit();
  assert.equal((await rpc('confirmarPresenca',command(ids),players[0])).error,'RESOURCE_EXHAUSTED');
  assert.equal((await db.doc(path(ids)+'/attendance/'+players[0].uid).get()).exists,false);
  assert.equal((await record(ids)).proximaOrdem,201);
});
