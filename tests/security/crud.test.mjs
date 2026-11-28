import {before,after,test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {initializeTestEnvironment,assertSucceeds,assertFails} from '@firebase/rules-unit-testing';
import {doc,getDoc,setDoc,updateDoc,deleteDoc,writeBatch,runTransaction,serverTimestamp,Timestamp,Bytes} from 'firebase/firestore';
import {profile,group,invite,join,match,matchData,member,hash,change,op,joinCode,joinWithCode} from '../support/spark-client.mjs';
// Edição do grupo e da partida, transferência de propriedade, volta ao grupo e exclusão da conta.
let env;
const db=uid=>uid?env.authenticatedContext(uid,{email_verified:true}).firestore():env.unauthenticatedContext().firestore();
const ref=(d,g,m)=>doc(d,'groups/'+g+'/matches/'+m);
const mem=(d,g,u)=>doc(d,'groups/'+g+'/members/'+u);
const endpoint=(process.env.FIRESTORE_EMULATOR_HOST||'127.0.0.1:8080').split(':'),projectId=process.env.FIREBASE_EMULATOR_PROJECT_ID||'demo-whereisfut';
if(endpoint.length!==2||endpoint[0]!=='127.0.0.1'||!Number.isInteger(Number(endpoint[1]))||Number(endpoint[1])<1||Number(endpoint[1])>65535||!projectId.startsWith('demo-'))throw Error('Use somente emuladores locais em projeto demo.');
before(async()=>{env=await initializeTestEnvironment({projectId,firestore:{host:endpoint[0],port:Number(endpoint[1]),rules:readFileSync('firestore.rules','utf8')}});});
after(async()=>env?.cleanup());
async function force(path,data){await env.withSecurityRulesDisabled(async c=>updateDoc(doc(c.firestore(),path),data));}
async function scenario(total=1,keepers=0) {
 const owner='dono-'+op(),a='linha-'+op(),b='linha-'+op(),c='linha-'+op(),k='goleiro-'+op();
 for(const u of [owner,a,b,c,k]) await profile(db(u),u,u===k?'goleiro':'ala');
 const g=await group(db(owner),owner);
 for(const u of [a,b,c,k]) await join(db(u),u,await invite(db(owner),owner,g));
 const m=await match(db(owner),owner,g,total,keepers);
 return {owner,a,b,c,k,g,m};
}
const day=n=>Timestamp.fromMillis(Date.now()+n*86400000);
const groupInfo=(extra={})=>({nomeGrupo:'Pelada editada',local:'Quadra nova',diaSemana:2,horarioPadrao:'20:30',fusoHorario:'America/Sao_Paulo',atualizadoEm:serverTimestamp(),...extra});

test('editar o grupo como responsável e negar jogador, campos protegidos ou valores inválidos',async()=>{
 const s=await scenario(),g=doc(db(s.owner),'groups/'+s.g);
 await assertSucceeds(updateDoc(g,groupInfo()));
 let data=(await getDoc(g)).data();assert.equal(data.nomeGrupo,'Pelada editada');assert.equal(data.diaSemana,2);assert.equal(data.ownerUid,s.owner);
 await assertFails(updateDoc(doc(db(s.a),'groups/'+s.g),groupInfo({nomeGrupo:'Jogador'})));
 await assertSucceeds(updateDoc(mem(db(s.owner),s.g,s.a),{papel:'administrador'}));
 await assertSucceeds(updateDoc(doc(db(s.a),'groups/'+s.g),groupInfo({nomeGrupo:'Administrador'})));
 for(const extra of [{nomeGrupo:''},{nomeGrupo:'x'.repeat(81)},{local:''},{diaSemana:7},{diaSemana:1.5},{horarioPadrao:'25:00'},{fusoHorario:'Europe/Lisbon'},
  {ownerUid:s.a},{creationOperationId:op()},{criadoEm:serverTimestamp()},{schemaVersion:3},{atualizadoEm:Timestamp.fromMillis(1)}])
  await assertFails(updateDoc(g,groupInfo(extra)));
 await assertFails(updateDoc(g,{nomeGrupo:'Sem carimbo'}));
 await assertFails(updateDoc(doc(db('visitante'),'groups/'+s.g),groupInfo()));
 await assertSucceeds(updateDoc(mem(db(s.owner),s.g,s.a),{ativo:false}));
 await assertFails(updateDoc(doc(db(s.a),'groups/'+s.g),groupInfo({nomeGrupo:'Inativo'})));
 data=(await getDoc(g)).data();assert.equal(data.nomeGrupo,'Administrador');
});

function transfer(d,g,from,to,{group=true,target=true,actor=true}={}) {
 const b=writeBatch(d);
 if(group)b.update(doc(d,'groups/'+g),{ownerUid:to});
 if(target)b.update(mem(d,g,to),{papel:'proprietario'});
 if(actor)b.update(mem(d,g,from),{papel:'administrador'});
 return b.commit();
}
test('transferir a propriedade em um único lote e negar transferências parciais ou forjadas',async()=>{
 const s=await scenario(),d=db(s.owner);
 for(const partial of [{target:false,actor:false},{group:false,actor:false},{group:false,target:false},{actor:false},{target:false},{group:false}])
  await assertFails(transfer(d,s.g,s.owner,s.a,partial));
 await assertSucceeds(updateDoc(mem(d,s.g,s.b),{ativo:false}));
 await assertFails(transfer(d,s.g,s.owner,s.b));
 await assertFails(transfer(d,s.g,s.owner,'fora-'+op()));
 await assertFails(transfer(d,s.g,s.owner,s.owner));
 await assertSucceeds(updateDoc(mem(d,s.g,s.c),{papel:'administrador'}));
 await assertFails(transfer(db(s.c),s.g,s.owner,s.c));
 await assertFails(transfer(db(s.c),s.g,s.c,s.c));
 const forged=writeBatch(d);forged.update(doc(d,'groups/'+s.g),{ownerUid:s.a});forged.update(mem(d,s.g,s.a),{papel:'proprietario'});forged.update(mem(d,s.g,s.owner),{papel:'jogador'});
 await assertFails(forged.commit());
 await assertSucceeds(transfer(d,s.g,s.owner,s.a));
 assert.equal((await getDoc(doc(d,'groups/'+s.g))).data().ownerUid,s.a);
 assert.equal((await getDoc(mem(d,s.g,s.a))).data().papel,'proprietario');
 assert.equal((await getDoc(mem(d,s.g,s.owner))).data().papel,'administrador');
 // O antigo proprietário perde a gestão de papéis; o novo assume, inclusive sobre ele.
 await assertFails(updateDoc(mem(d,s.g,s.k),{papel:'administrador'}));
 await assertFails(transfer(d,s.g,s.owner,s.c));
 await assertSucceeds(updateDoc(mem(db(s.a),s.g,s.k),{papel:'administrador'}));
 await assertFails(updateDoc(mem(db(s.owner),s.g,s.a),{ativo:false}));
 await assertSucceeds(updateDoc(mem(db(s.a),s.g,s.owner),{papel:'jogador'}));
 await assertSucceeds(transfer(db(s.a),s.g,s.a,s.owner));
 assert.equal((await getDoc(doc(d,'groups/'+s.g))).data().ownerUid,s.owner);
});

// Volta ao grupo como o aplicativo faz: reativa o vínculo e conta o uso do código.
async function rejoin(d,uid,h,{data={},uses=1,addGroup=true}={}) {
 return runTransaction(d,async tx=>{
  const i=(await tx.get(doc(d,'invites/'+h))).data(),p=(await tx.get(doc(d,'users/'+uid))).data(),m=mem(d,i.groupId,uid);
  await tx.get(m);
  tx.update(m,{ativo:true,papel:'jogador',nomeExibicao:p.apelido||p.nome,posicaoNoGrupo:p.posicaoPreferida,entrouEm:serverTimestamp(),inviteHash:h,...data});
  if(addGroup&&!p.groupIds.includes(i.groupId))tx.update(doc(d,'users/'+uid),{groupIds:[...p.groupIds,i.groupId],ultimoGrupo:i.groupId,atualizadoEm:serverTimestamp()});
  if(uses)tx.update(doc(d,'invites/'+h),{usos:i.usos+uses});
 });
}
test('voltar ao grupo somente com convite individual depois de remoção',async()=>{
 const s=await scenario(),o=db(s.owner);
 await assertSucceeds(updateDoc(mem(o,s.g,s.a),{papel:'administrador'}));
 for(const u of [s.a,s.b])await assertSucceeds(updateDoc(mem(o,s.g,u),{ativo:false}));
 await assertFails(updateDoc(mem(db(s.b),s.g,s.b),{ativo:true}));
 const shared=await joinCode(o,s.owner,s.g);
 await assertFails(rejoin(db(s.b),s.b,shared.h));
 await assert.rejects(join(db(s.b),s.b,await invite(o,s.owner,s.g)));
 const single=await joinCode(o,s.owner,s.g,{single:true});
 for(const attack of [{data:{papel:'administrador'}},{data:{nomeExibicao:'Outro nome'}},{data:{posicaoNoGrupo:'goleiro'}},{data:{notaHabilidade:5}},{data:{entrouEm:Timestamp.fromMillis(1)}},{uses:0},{uses:2}])
  await assertFails(rejoin(db(s.b),s.b,single.h,attack));
 await assertSucceeds(rejoin(db(s.b),s.b,single.h));
 const back=(await getDoc(mem(o,s.g,s.b))).data();assert.equal(back.ativo,true);assert.equal(back.papel,'jogador');assert.equal(back.inviteHash,single.h);
 assert.equal((await getDoc(doc(o,'invites/'+single.h))).data().usos,1);
 await assertSucceeds(getDoc(doc(db(s.b),'groups/'+s.g)));
 // O convite individual vale uma vez; o administrador removido volta como jogador.
 await assertFails(rejoin(db(s.a),s.a,single.h));
 const next=await joinCode(o,s.owner,s.g,{single:true});
 await assertSucceeds(rejoin(db(s.a),s.a,next.h));
 assert.equal((await getDoc(mem(o,s.g,s.a))).data().papel,'jogador');
 // Quem já está ativo não consome convite.
 const spare=await joinCode(o,s.owner,s.g,{single:true});
 await assertFails(rejoin(db(s.c),s.c,spare.h));
 // Sem o grupo em groupIds, a volta precisa recolocá-lo na mesma transação.
 await assertSucceeds(updateDoc(mem(o,s.g,s.c),{ativo:false}));
 await env.withSecurityRulesDisabled(async c=>updateDoc(doc(c.firestore(),'users/'+s.c),{groupIds:[],ultimoGrupo:''}));
 await assertFails(rejoin(db(s.c),s.c,spare.h,{addGroup:false}));
 await assertSucceeds(rejoin(db(s.c),s.c,spare.h));
 assert.deepEqual((await getDoc(doc(db(s.c),'users/'+s.c))).data().groupIds,[s.g]);
});

test('excluir a conta anonimizando os próprios vínculos e apagando perfil e foto',async()=>{
 const s=await scenario(),gone={ativo:false,nomeExibicao:'Conta excluída'};
 await assertFails(updateDoc(mem(db(s.owner),s.g,s.owner),gone));
 await assertFails(updateDoc(mem(db(s.a),s.g,s.b),gone));
 // Só {ativo:false} é a saída do grupo, testada em "sair do grupo".
 for(const data of [{ativo:false,nomeExibicao:'Outro'},{...gone,papel:'administrador'},{...gone,posicaoNoGrupo:'goleiro'}])
  await assertFails(updateDoc(mem(db(s.a),s.g,s.a),data));
 await assertSucceeds(updateDoc(mem(db(s.owner),s.g,s.b),{ativo:false}));
 const other=await group(db(s.owner),s.owner);
 await assertSucceeds(join(db(s.a),s.a,await invite(db(s.owner),s.owner,other)));
 // Vínculos ativos e o inativo de quem já tinha sido removido.
 const da=db(s.a),b=writeBatch(da);for(const g of [s.g,other])b.update(mem(da,g,s.a),gone);await assertSucceeds(b.commit());
 await assertSucceeds(updateDoc(mem(db(s.b),s.g,s.b),gone));
 for(const [g,u] of [[s.g,s.a],[other,s.a],[s.g,s.b]]){const x=(await getDoc(mem(db(s.owner),g,u))).data();assert.equal(x.ativo,false);assert.equal(x.nomeExibicao,'Conta excluída');}
 await assertFails(getDoc(doc(db(s.a),'groups/'+s.g)));
 await setDoc(doc(db(s.a),'users/'+s.a+'/media/avatar'),{jpeg:Bytes.fromUint8Array(Uint8Array.from([255,216,255,224,0,0])),mime:'image/jpeg',width:512,height:512,atualizadoEm:serverTimestamp()});
 await assertFails(deleteDoc(doc(db(s.b),'users/'+s.a)));
 await assertFails(deleteDoc(doc(db(),'users/'+s.a)));
 const del=writeBatch(da);del.delete(doc(da,'users/'+s.a+'/media/avatar'));del.delete(doc(da,'users/'+s.a));await assertSucceeds(del.commit());
 assert.equal((await getDoc(doc(db(s.a),'users/'+s.a))).exists(),false);
 const pending=env.authenticatedContext(s.c,{email_verified:false}).firestore();
 await assertFails(deleteDoc(doc(pending,'users/'+s.c)));
 // Depois de excluído, o nome anônimo não volta pelo vínculo inativo.
 await assertFails(updateDoc(mem(db(s.a),s.g,s.a),{nomeExibicao:'Pessoa '+s.a,fotoUrl:''}));
});

test('editar data e vagas da partida aberta somente como responsável',async()=>{
 const s=await scenario(2,1),o=db(s.owner),m=ref(o,s.g,s.m);
 for(const u of [s.a,s.b,s.k])await change(db(u),u,s.g,s.m);
 let d=(await getDoc(m)).data();assert.deepEqual(d.linha,[s.a]);assert.deepEqual(d.esperaLinha,[s.b]);assert.deepEqual(d.goleiros,[s.k]);
 const edit=(extra={})=>({dataHora:day(2),limiteJogadores:3,limiteGoleiros:1,atualizadoEm:serverTimestamp(),...extra});
 await assertFails(updateDoc(ref(db(s.a),s.g,s.m),edit()));
 for(const extra of [{dataHora:Timestamp.fromMillis(Date.now()-60000)},{dataHora:day(366)},{limiteJogadores:1,limiteGoleiros:1},{limiteGoleiros:0},
  {limiteJogadores:101},{limiteGoleiros:4},{atualizadoEm:Timestamp.fromMillis(1)},{status:'finalizada'},{confirmadosLinha:2},{linha:[s.a,s.b]},{versaoElenco:9}])
  await assertFails(updateDoc(m,edit(extra)));
 await assertSucceeds(updateDoc(m,edit()));
 d=(await getDoc(m)).data();assert.equal(d.limiteJogadores,3);assert.deepEqual(d.esperaLinha,[s.b]);assert.equal(d.versaoElenco,3);
 // A vaga nova é preenchida pela fila, na ordem de chegada.
 await change(o,s.owner,s.g,s.m,'avancarFila',op(),'linha');
 d=(await getDoc(m)).data();assert.deepEqual(d.linha,[s.a,s.b]);assert.deepEqual(d.esperaLinha,[]);
 await assertFails(updateDoc(m,edit({limiteJogadores:2,limiteGoleiros:1})));
 await assertSucceeds(updateDoc(mem(o,s.g,s.c),{papel:'administrador'}));
 await assertSucceeds(updateDoc(ref(db(s.c),s.g,s.m),edit({limiteJogadores:4})));
 for(const status of ['em_andamento','finalizada']){await force('groups/'+s.g+'/matches/'+s.m,{status});await assertFails(updateDoc(m,edit({limiteJogadores:5})));}
});

test('cancelar a partida aberta apagando o documento somente como responsável',async()=>{
 const s=await scenario(2,0),o=db(s.owner);
 await change(db(s.a),s.a,s.g,s.m);
 await assertFails(deleteDoc(ref(db(s.a),s.g,s.m)));
 await assertFails(deleteDoc(ref(db('visitante'),s.g,s.m)));
 await assertSucceeds(deleteDoc(ref(o,s.g,s.m)));
 assert.equal((await getDoc(ref(o,s.g,s.m))).exists(),false);
 await assert.rejects(change(db(s.b),s.b,s.g,s.m));
 for(const status of ['em_andamento','finalizada']){
  const m=await match(o,s.owner,s.g);await force('groups/'+s.g+'/matches/'+m,{status});
  await assertFails(deleteDoc(ref(o,s.g,m)));
 }
 await assertSucceeds(updateDoc(mem(o,s.g,s.c),{papel:'administrador'}));
 const m=await match(o,s.owner,s.g);
 await assertSucceeds(deleteDoc(ref(db(s.c),s.g,m)));
 await assertSucceeds(updateDoc(mem(o,s.g,s.c),{ativo:false}));
 const n=await match(o,s.owner,s.g);
 await assertFails(deleteDoc(ref(db(s.c),s.g,n)));
});

test('negar as operações novas a contas sem e-mail confirmado',async()=>{
 const s=await scenario(2,0),o=db(s.owner);
 await assertSucceeds(updateDoc(mem(o,s.g,s.c),{ativo:false}));
 const single=await joinCode(o,s.owner,s.g,{single:true});
 for(const claims of [{},{email_verified:false}]){
  const as=u=>env.authenticatedContext(u,claims).firestore();
  await assertFails(updateDoc(doc(as(s.owner),'groups/'+s.g),groupInfo()));
  await assertFails(transfer(as(s.owner),s.g,s.owner,s.a));
  await assertFails(updateDoc(mem(as(s.a),s.g,s.a),{ativo:false,nomeExibicao:'Conta excluída'}));
  await assertFails(deleteDoc(doc(as(s.a),'users/'+s.a)));
  await assertFails(rejoin(as(s.c),s.c,single.h));
  await assertFails(updateDoc(ref(as(s.owner),s.g,s.m),{dataHora:day(3),limiteJogadores:4,limiteGoleiros:0,atualizadoEm:serverTimestamp()}));
  await assertFails(deleteDoc(ref(as(s.owner),s.g,s.m)));
 }
 // Com a conta confirmada, as mesmas operações passam.
 await assertSucceeds(rejoin(db(s.c),s.c,single.h));
 await assertSucceeds(deleteDoc(ref(o,s.g,s.m)));
});

test('sair do grupo desativando somente o próprio vínculo e voltar só com convite individual',async()=>{
 const s=await scenario(),o=db(s.owner);
 const unverified=u=>env.authenticatedContext(u,{email_verified:false}).firestore();
 await assertFails(updateDoc(mem(unverified(s.a),s.g,s.a),{ativo:false}));
 // Somente o campo ativo, somente o próprio vínculo.
 await assertFails(updateDoc(mem(db(s.a),s.g,s.a),{ativo:false,papel:'administrador'}));
 await assertFails(updateDoc(mem(db(s.a),s.g,s.a),{ativo:false,nomeExibicao:'Outro nome'}));
 await assertFails(updateDoc(mem(db(s.b),s.g,s.a),{ativo:false}));
 await assertFails(updateDoc(mem(db('visitante'),s.g,s.a),{ativo:false}));
 await assertSucceeds(updateDoc(mem(db(s.a),s.g,s.a),{ativo:false}));
 // A confirmação da saída relê somente o próprio vínculo inativo no servidor.
 const departed=await assertSucceeds(getDoc(mem(db(s.a),s.g,s.a)));
 assert.equal(departed.data().ativo,false);
 for(const claims of [{},{email_verified:false}]){
  const d=env.authenticatedContext(s.a,claims).firestore();
  await assertFails(getDoc(mem(d,s.g,s.a)));
 }
 await assertFails(getDoc(doc(db(s.a),'groups/'+s.g)));
 // Administrador também sai; o proprietário não sai sem transferir ou excluir.
 await assertSucceeds(updateDoc(mem(o,s.g,s.c),{papel:'administrador'}));
 await assertSucceeds(updateDoc(mem(db(s.c),s.g,s.c),{ativo:false}));
 await assertFails(updateDoc(mem(o,s.g,s.owner),{ativo:false}));
 // O código do grupo não traz de volta quem saiu; o convite individual traz.
 const shared=await joinCode(o,s.owner,s.g);
 await assertFails(rejoin(db(s.a),s.a,shared.h));
 const single=await joinCode(o,s.owner,s.g,{single:true});
 await assertSucceeds(rejoin(db(s.a),s.a,single.h));
 assert.equal((await getDoc(mem(o,s.g,s.a))).data().papel,'jogador');
});

// Exclusão como o aplicativo faz: códigos revogados, demais vínculos desativados
// e, por fim, o grupo apagado no mesmo lote que desativa o vínculo do proprietário.
function finish(d,g,owner,{self=true,remove=true}={}) {
 const b=writeBatch(d);
 if(self)b.update(mem(d,g,owner),{ativo:false});
 if(remove)b.delete(doc(d,'groups/'+g));
 return b.commit();
}
test('excluir o grupo como proprietário desvinculando todos e negar exclusões parciais ou de terceiros',async()=>{
 const s=await scenario(2,0),o=db(s.owner);
 await change(db(s.a),s.a,s.g,s.m);
 const shared=await joinCode(o,s.owner,s.g),single=await joinCode(o,s.owner,s.g,{single:true});
 const unverified=env.authenticatedContext(s.owner,{email_verified:false}).firestore();
 await assertFails(finish(unverified,s.g,s.owner));
 // Partes isoladas do último lote não passam.
 await assertFails(finish(o,s.g,s.owner,{remove:false}));
 await assertFails(finish(o,s.g,s.owner,{self:false}));
 // Administrador, jogador e visitante não excluem.
 await assertSucceeds(updateDoc(mem(o,s.g,s.b),{papel:'administrador'}));
 for(const u of [s.b,s.c,'visitante']){
  await assertFails(finish(db(u),s.g,u));
  await assertFails(deleteDoc(doc(db(u),'groups/'+s.g)));
 }
 // 1. Revogação dos códigos pelo proprietário.
 for(const h of [shared.h,single.h])await assertSucceeds(updateDoc(doc(o,'invites/'+h),{revogado:true}));
 // 2. Demais integrantes desvinculados em lote.
 const b=writeBatch(o);for(const u of [s.a,s.b,s.c,s.k])b.update(mem(o,s.g,u),{ativo:false});
 await assertSucceeds(b.commit());
 // 3. Grupo apagado com o vínculo do proprietário.
 await assertSucceeds(finish(o,s.g,s.owner));
 await env.withSecurityRulesDisabled(async c=>{
  assert.equal((await getDoc(doc(c.firestore(),'groups/'+s.g))).exists(),false);
  for(const u of [s.owner,s.a,s.b,s.c,s.k])assert.equal((await getDoc(doc(c.firestore(),'groups/'+s.g+'/members/'+u))).data().ativo,false);
 });
 // Ninguém lê o que sobrou nem entra de novo.
 for(const u of [s.owner,s.a,s.k]){
  await assertFails(getDoc(ref(db(u),s.g,s.m)));
  await assertFails(getDoc(mem(db(u),s.g,s.c)));
 }
 const outsider='fora-'+op();await profile(db(outsider),outsider);
 await assert.rejects(joinWithCode(db(outsider),outsider,shared.h));
 await assertFails(rejoin(db(s.a),s.a,single.h));
});

test('negar ao proprietário apagar o grupo sem se desvincular no mesmo lote mesmo depois de desvincular os demais',async()=>{
 const s=await scenario(),o=db(s.owner);
 const b=writeBatch(o);for(const u of [s.a,s.b,s.c,s.k])b.update(mem(o,s.g,u),{ativo:false});
 await assertSucceeds(b.commit());
 await assertFails(deleteDoc(doc(o,'groups/'+s.g)));
 await assertFails(updateDoc(mem(o,s.g,s.owner),{ativo:false}));
 await assertFails(updateDoc(mem(o,s.g,s.owner),{ativo:false,papel:'jogador'}));
 // Exclusão concluída por quem ainda é proprietário: nenhuma outra escrita no grupo.
 await assertSucceeds(finish(o,s.g,s.owner));
 await assertFails(updateDoc(doc(o,'groups/'+s.g),groupInfo()));
});

// Partida semanal: configuração em `recorrencia` no grupo e partida `semanal_AAAAMMDD` criada
// na mesma escrita que marca a semana, para não duplicar nem recriar a semana cancelada.
const weekly=(extra={})=>({ativa:true,limiteJogadores:14,limiteGoleiros:2,ultimaCriada:null,...extra});
function weeklyMatch(d,uid,g,key,{group=true,match=true}={}) {
 const id=op(),m='semanal_'+key,b=writeBatch(d);
 if(match){b.set(ref(d,g,m),matchData(uid,id,14,2));b.set(doc(d,'users/'+uid+'/operations/criarPartida_'+id),{tipo:'criarPartida',groupId:g,matchId:m,criadoEm:serverTimestamp()});}
 if(group)b.update(doc(d,'groups/'+g),{'recorrencia.ultimaCriada':key,atualizadoEm:serverTimestamp()});
 return b.commit();
}
test('configurar a partida semanal como responsável e negar jogador, inativo ou formato inválido',async()=>{
 const s=await scenario(),g=doc(db(s.owner),'groups/'+s.g);
 await assertSucceeds(updateDoc(g,groupInfo({recorrencia:weekly()})));
 assert.deepEqual((await getDoc(g)).data().recorrencia,weekly());
 for(const bad of [{ativa:'sim'},{limiteJogadores:0},{limiteJogadores:101},{limiteJogadores:1.5},{limiteGoleiros:-1},{limiteGoleiros:15},
  {ultimaCriada:'2026-12-05'},{ultimaCriada:'2026120'},{ultimaCriada:20261205},{extra:true}])
  await assertFails(updateDoc(g,groupInfo({recorrencia:weekly(bad)})));
 const {ultimaCriada,...missing}=weekly();
 await assertFails(updateDoc(g,groupInfo({recorrencia:missing})));
 await assertFails(updateDoc(g,groupInfo({recorrencia:'ligada'})));
 // Desligar preserva vagas e semana; o jogador não muda nada.
 await assertSucceeds(updateDoc(g,groupInfo({recorrencia:weekly({ativa:false,ultimaCriada:'20261205'})})));
 await assertFails(updateDoc(doc(db(s.a),'groups/'+s.g),groupInfo({recorrencia:weekly()})));
 await assertFails(updateDoc(doc(db(s.a),'groups/'+s.g),{'recorrencia.ultimaCriada':'20261212',atualizadoEm:serverTimestamp()}));
 await assertSucceeds(updateDoc(mem(db(s.owner),s.g,s.b),{papel:'administrador'}));
 await assertSucceeds(updateDoc(doc(db(s.b),'groups/'+s.g),groupInfo({recorrencia:weekly({ultimaCriada:'20261205'})})));
 await assertSucceeds(updateDoc(mem(db(s.owner),s.g,s.b),{ativo:false}));
 await assertFails(updateDoc(doc(db(s.b),'groups/'+s.g),groupInfo({recorrencia:weekly({ativa:false})})));
 for(const claims of [{},{email_verified:false}])
  await assertFails(updateDoc(doc(env.authenticatedContext(s.owner,claims).firestore(),'groups/'+s.g),groupInfo({recorrencia:weekly({ativa:false})})));
 assert.equal((await getDoc(g)).data().recorrencia.ativa,true);
});
test('criar o grupo já com a partida semanal, sem semana marcada',async()=>{
 const owner='dono-'+op();await profile(db(owner),owner);
 const create=(extra)=>{
  const d=db(owner),id=hash(owner+op()).slice(0,32),operationId=op();
  return getDoc(doc(d,'users/'+owner)).then(p=>{const b=writeBatch(d),data=p.data();
   b.set(doc(d,'groups/'+id),{schemaVersion:2,ownerUid:owner,creationOperationId:operationId,nomeGrupo:'Pelada semanal',local:'Quadra fictícia',diaSemana:6,horarioPadrao:'19:00',fusoHorario:'America/Bahia',criadoEm:serverTimestamp(),...extra});
   b.set(doc(d,'groups/'+id+'/members/'+owner),member(data,'proprietario'));
   b.update(doc(d,'users/'+owner),{groupIds:[...data.groupIds,id],ultimoGrupo:id,atualizadoEm:serverTimestamp()});
   b.set(doc(d,'users/'+owner+'/operations/criarGrupo_'+operationId),{tipo:'criarGrupo',groupId:id,criadoEm:serverTimestamp()});return b.commit();});
 };
 await assertFails(create({recorrencia:weekly({ultimaCriada:'20261205'})}));
 await assertFails(create({recorrencia:weekly({limiteGoleiros:20})}));
 await assertSucceeds(create({recorrencia:weekly()}));
});
test('criar a partida semanal marcando a semana na mesma escrita e só como responsável',async()=>{
 const s=await scenario(),o=db(s.owner);
 await assertSucceeds(updateDoc(doc(o,'groups/'+s.g),groupInfo({recorrencia:weekly()})));
 await assertFails(weeklyMatch(db(s.a),s.a,s.g,'20261205'));
 await assertFails(weeklyMatch(db(s.a),s.a,s.g,'20261205',{match:false}));
 await assertSucceeds(weeklyMatch(o,s.owner,s.g,'20261205'));
 assert.equal((await getDoc(doc(o,'groups/'+s.g))).data().recorrencia.ultimaCriada,'20261205');
 assert.equal((await getDoc(ref(o,s.g,'semanal_20261205'))).data().limiteJogadores,14);
 // O mesmo ID não é criado duas vezes (a segunda escrita seria atualização).
 await assertFails(weeklyMatch(o,s.owner,s.g,'20261205'));
 // Partida feita à mão no mesmo dia: só a semana é marcada.
 await assertSucceeds(weeklyMatch(o,s.owner,s.g,'20261212',{match:false}));
 await assertFails(weeklyMatch(o,s.owner,s.g,'2026-12-19',{match:false}));
 // Jogador continua sem criar partidas pelo caminho comum.
 await assertFails(weeklyMatch(db(s.a),s.a,s.g,'20261219',{group:false}));
});
