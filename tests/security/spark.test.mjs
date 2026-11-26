import {before,after,test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {initializeTestEnvironment,assertSucceeds,assertFails} from '@firebase/rules-unit-testing';
import {initializeApp,deleteApp} from 'firebase/app';
import {getAuth,connectAuthEmulator,createUserWithEmailAndPassword,sendPasswordResetEmail,confirmPasswordReset,signInWithEmailAndPassword} from 'firebase/auth';
import {doc,getDoc,getDocs,collection,setDoc,updateDoc,writeBatch,serverTimestamp,Timestamp,Bytes,deleteDoc,runTransaction} from 'firebase/firestore';
import {profile,group,invite,join,match,change,delta,op,member,matchData,hash,joinCode,joinWithCode,newCode,codeDoc} from '../support/spark-client.mjs';
let env;
const db=uid=>uid?env.authenticatedContext(uid,{email_verified:true}).firestore():env.unauthenticatedContext().firestore();
const ref=(d,g,m)=>doc(d,'groups/'+g+'/matches/'+m);
const endpoint=(process.env.FIRESTORE_EMULATOR_HOST||'127.0.0.1:8080').split(':'),projectId=process.env.FIREBASE_EMULATOR_PROJECT_ID||'demo-whereisfut';
if(endpoint.length!==2||endpoint[0]!=='127.0.0.1'||!Number.isInteger(Number(endpoint[1]))||Number(endpoint[1])<1||Number(endpoint[1])>65535||!projectId.startsWith('demo-'))throw Error('Use somente emuladores locais em projeto demo.');
before(async()=>{env=await initializeTestEnvironment({projectId,firestore:{host:endpoint[0],port:Number(endpoint[1]),rules:readFileSync('firestore.rules','utf8')}});});
after(async()=>env?.cleanup());
test('bloquear conta sem e-mail confirmado mesmo com perfil e vínculo existentes',async()=>{
 const u='verificacao-'+op();await profile(db(u),u);const g=await group(db(u),u),h=await invite(db(u),u,g);
 for(const claims of [{},{email_verified:false}]){
  const pending=env.authenticatedContext(u,claims).firestore();
  await assertFails(getDoc(doc(pending,'users/'+u)));
  await assertFails(getDoc(doc(pending,'groups/'+g)));
  await assertFails(getDoc(doc(pending,'groups/'+g+'/members/'+u)));
  await assertFails(getDoc(doc(pending,'invites/'+h)));
  await assertFails(getDoc(doc(pending,'playerStats/'+u)));
  await assertFails(updateDoc(doc(pending,'users/'+u),{nome:'Não confirmado',atualizadoEm:serverTimestamp()}));
  const fresh='novo-'+op();await assertFails(profile(env.authenticatedContext(fresh,claims).firestore(),fresh));
 }
 await assertSucceeds(getDoc(doc(db(u),'users/'+u)));
 await assertSucceeds(getDoc(doc(db(u),'groups/'+g)));
});
async function scenario(total=1,keepers=0) {
 const owner='dono-'+op(),a='linha-'+op(),b='linha-'+op(),c='linha-'+op(),k='goleiro-'+op(),k2='goleiro-'+op();
 for(const u of [owner,a,b,c,k,k2]) await profile(db(u),u,[k,k2].includes(u)?'goleiro':'ala');
 const g=await group(db(owner),owner);
 for(const u of [a,b,c,k,k2]) await join(db(u),u,await invite(db(owner),owner,g));
 const m=await match(db(owner),owner,g,total,keepers);
 return {owner,a,b,c,k,k2,g,m};
}
test('criar perfil privado e impedir campos e identidade forjados',async()=>{
 const u='perfil-'+op(),d=db(u);await assertSucceeds(profile(d,u));
 await assertFails(getDoc(doc(db('outro'),'users/'+u)));await assertFails(getDocs(collection(d,'users')));
 for(const data of [{papel:'proprietario'},{nome:''},{apelido:'x'.repeat(31)},{posicaoPreferida:'admin'},{groupIds:['forjado'],ultimoGrupo:'forjado',atualizadoEm:serverTimestamp()}])await assertFails(updateDoc(doc(d,'users/'+u),data));
 await assertFails(profile(db(),op()));
});
test('criar proprietário e grupo juntos; proteger papéis e vínculo canônico',async()=>{
 const s=await scenario();const d=db(s.a);
 await assertFails(updateDoc(doc(d,'groups/'+s.g+'/members/'+s.a),{papel:'proprietario'}));
 await assertFails(updateDoc(doc(db(s.owner),'groups/'+s.g+'/members/'+s.a),{posicaoNoGrupo:'goleiro'}));
 await assertFails(setDoc(doc(d,'groups/forjado'),{nomeGrupo:'Forjado'}));
 await assertFails(getDoc(doc(db('visitante'),'groups/'+s.g)));
 await assertFails(getDocs(collection(d,'groups')));
});
test('consumir convite uma vez e revogar o anterior ao gerar outro',async()=>{
 const s=await scenario();const u='novo-'+op(),v='novo-'+op();await profile(db(u),u);await profile(db(v),v);
 const old=await invite(db(s.owner),s.owner,s.g),h=await invite(db(s.owner),s.owner,s.g);
 await assertFails(join(db(u),u,old));
 await join(db(u),u,h);await assertFails(join(db(v),v,h));
 assert.equal((await getDoc(doc(db(s.owner),'groups/'+s.g+'/members/'+u))).data().papel,'jogador');
 await assertFails(getDocs(collection(db(u),'invites')));
});
test('criar partidas apenas como responsável e validar cotas',async()=>{
 const s=await scenario();await assertFails(match(db(s.a),s.a,s.g));
 for(const [n,k] of [[0,0],[101,0],[2,3],[1,-1]])await assertFails(match(db(s.owner),s.owner,s.g,n,k));
 await assertFails(updateDoc(ref(db(s.owner),s.g,s.m),{confirmadosLinha:99}));
});
test('duas contas disputar a última vaga em três rodadas sem exceder capacidade',async()=>{
 const s=await scenario();
 for(let i=0;i<3;i++){
 const m=await match(db(s.owner),s.owner,s.g),ids=[op(),op()];
 const r=await Promise.all([change(db(s.a),s.a,s.g,m,'confirmarPresenca',ids[0]),change(db(s.b),s.b,s.g,m,'confirmarPresenca',ids[1])]);
 assert.deepEqual(r.map(x=>x.status).sort(),['confirmado','espera']);
 const d=(await getDoc(ref(db(s.owner),s.g,m))).data();assert.equal(d.confirmadosLinha,1);assert.equal(d.esperaLinha.length,1);assert.equal(d.proximaOrdem,3);
 assert.deepEqual(Object.values(d.inscricoes).map(x=>x.ordemEntrada).sort(),[1,2]);
 const again=await change(db(s.a),s.a,s.g,m,'confirmarPresenca',ids[0]);assert.equal(again.versaoElenco,r[0].versaoElenco);
 }
});
test('cancelar e promover a primeira pessoa da mesma categoria; reinscrever no final',async()=>{
 const s=await scenario();for(const u of [s.a,s.b,s.c])await change(db(u),u,s.g,s.m);
 await change(db(s.a),s.a,s.g,s.m,'cancelarPresenca');let d=(await getDoc(ref(db(s.owner),s.g,s.m))).data();assert.deepEqual(d.linha,[s.b]);assert.deepEqual(d.esperaLinha,[s.c]);
 await change(db(s.a),s.a,s.g,s.m);d=(await getDoc(ref(db(s.owner),s.g,s.m))).data();assert.deepEqual(d.esperaLinha,[s.c,s.a]);assert.equal(d.inscricoes[s.a].ordemEntrada,4);
});
test('reservar goleiros sem converter vagas e manter categoria da inscrição',async()=>{
 const s=await scenario(2,1);for(const u of [s.a,s.b,s.k,s.k2])await change(db(u),u,s.g,s.m);
 let d=(await getDoc(ref(db(s.owner),s.g,s.m))).data();assert.deepEqual(d.linha,[s.a]);assert.deepEqual(d.goleiros,[s.k]);assert.deepEqual(d.esperaLinha,[s.b]);
 await change(db(s.k),s.k,s.g,s.m,'cancelarPresenca');d=(await getDoc(ref(db(s.owner),s.g,s.m))).data();assert.deepEqual(d.goleiros,[s.k2]);assert.deepEqual(d.esperaLinha,[s.b]);
 await assertFails(change(db(s.b),s.b,s.g,s.m,'confirmarPresenca',op(),'goleiro'));
});
test('negar confirmação de visitante e gravações sem recibo atômico',async()=>{
 const s=await scenario();await assertFails(change(db('fora'), 'fora',s.g,s.m));
 const d=(await getDoc(ref(db(s.a),s.g,s.m))).data(),x=delta(d,s.a,'confirmarPresenca',op());
 await assertFails(updateDoc(ref(db(s.a),s.g,s.m),x.update));
 await assertFails(setDoc(doc(db(s.a),'groups/'+s.g+'/matches/'+s.m+'/attendance/'+s.a),{status:'confirmado'}));
});

async function force(path,data){await env.withSecurityRulesDisabled(async c=>updateDoc(doc(c.firestore(),path),data));}
test('impedir criação parcial de grupo e edição do proprietário',async()=>{
 const u='parcial-'+op(),d=db(u);await profile(d,u);const g=op(),id=op();
 await assertFails(setDoc(doc(d,'groups/'+g),{schemaVersion:2,ownerUid:u,creationOperationId:id,nomeGrupo:'Teste',local:'Quadra',diaSemana:6,horarioPadrao:'19:00',fusoHorario:'America/Bahia',criadoEm:serverTimestamp()}));
 const real=await group(d,u);await assertFails(updateDoc(doc(d,'groups/'+real),{ownerUid:'outra-conta'}));
});
test('atualizar nome nos próprios vínculos sem alterar nota ou posição oficial',async()=>{
 const s=await scenario(),d=db(s.a),u=doc(d,'users/'+s.a),m=doc(d,'groups/'+s.g+'/members/'+s.a);
 const b=writeBatch(d);b.update(u,{apelido:'Novo apelido',posicaoPreferida:'goleiro',atualizadoEm:serverTimestamp()});b.update(m,{nomeExibicao:'Novo apelido',fotoUrl:''});await assertSucceeds(b.commit());
 assert.equal((await getDoc(m)).data().posicaoNoGrupo,'ala');
 await assertFails(updateDoc(m,{nomeExibicao:'Nome sem perfil'}));await assertFails(updateDoc(m,{notaHabilidade:5}));
});
test('negar convite expirado, revogado ou emitido por responsável inativo',async()=>{
 const s=await scenario();
 for(const reason of ['expirado','revogado','inativo']){
 const u='novo-'+op();await profile(db(u),u);const h=await invite(db(s.owner),s.owner,s.g);
 if(reason==='expirado')await force('invites/'+h,{criadoEm:Timestamp.fromMillis(Date.now()-25*3600000)});
 if(reason==='revogado')await updateDoc(doc(db(s.owner),'invites/'+h),{revogado:true});
 if(reason==='inativo')await force('groups/'+s.g+'/members/'+s.owner,{ativo:false});
 await assertFails(join(db(u),u,h));
 }
});
test('consumo concorrente do convite permitir somente uma nova pessoa',async()=>{
 const s=await scenario(),a='convidado-'+op(),b='convidado-'+op();for(const u of [a,b])await profile(db(u),u);
 const h=await invite(db(s.owner),s.owner,s.g);
 const results=await Promise.allSettled([join(db(a),a,h),join(db(b),b,h)]);
 assert.equal(results.filter(r=>r.status==='fulfilled').length,1);
 const token=(await getDoc(doc(db(s.owner),'invites/'+h))).data();assert.ok([a,b].includes(token.usadoPorUid));
});
test('negar novo ingresso por convite de integrante inativo',async()=>{
 const s=await scenario(),h=await invite(db(s.owner),s.owner,s.g);await force('groups/'+s.g+'/members/'+s.a,{ativo:false});
 await assert.rejects(join(db(s.a),s.a,h));await assertFails(getDoc(ref(db(s.a),s.g,s.m)));
});
test('impedir forjar presença de terceiro, ordem, estado, capacidade ou recibo',async()=>{
 const s=await scenario(2,0);
 const attacks=[
 x=>{x.update.linha=[s.b];x.update.inscricoes={[s.b]:{categoriaVaga:'linha',ordemEntrada:1}};},
 x=>{x.update.inscricoes[s.a].ordemEntrada=999;},
 x=>{x.update.proximaOrdem=999;},
 x=>{x.update.status='finalizada';},
 x=>{x.update.limiteJogadores=100;},
 x=>{x.update.ultimaOperacao.autorUid=s.b;x.receipt.autorUid=s.b;},
 x=>{x.receipt.status='espera';},
 x=>{x.update.versaoElenco=99;x.receipt.versaoElenco=99;},
 x=>{x.update.atualizadoEm=Timestamp.fromMillis(1);},
 x=>{x.update.confirmadosLinha=1.1;}
 ];
 for(const attack of attacks)await assertFails(change(db(s.a),s.a,s.g,s.m,'confirmarPresenca',op(),undefined,undefined,attack));
 assert.equal((await getDoc(ref(db(s.owner),s.g,s.m))).data().versaoElenco,0);
});
test('impedir pular fila, omitir promoção ou excluir presença de terceiro ao cancelar',async()=>{
 const s=await scenario();for(const u of [s.a,s.b,s.c])await change(db(u),u,s.g,s.m);
 await assertFails(change(db(s.a),s.a,s.g,s.m,'cancelarPresenca',op(),undefined,undefined,x=>{
 x.update.linha=[s.c];x.update.esperaLinha=[s.b];x.update.ultimaOperacao.alvoUid=s.c;x.receipt.alvoUid=s.c;
 }));
 await assertFails(change(db(s.a),s.a,s.g,s.m,'cancelarPresenca',op(),undefined,undefined,x=>{
 x.update.linha=[];x.update.confirmadosLinha=0;x.update.esperaLinha=[s.b,s.c];x.update.ultimaOperacao.alvoUid=null;x.receipt.alvoUid=null;
 }));
 await assertFails(change(db(s.c),s.c,s.g,s.m,'cancelarPresenca',op(),undefined,undefined,x=>{delete x.update.inscricoes[s.a];x.update.linha=[];x.update.confirmadosLinha=0;}));
});
test('limpar somente inativos e promover o primeiro elegível sem converter cotas',async()=>{
 const s=await scenario();for(const u of [s.a,s.b,s.c])await change(db(u),u,s.g,s.m);
 await assertFails(change(db(s.owner),s.owner,s.g,s.m,'limparInativo',op(),'linha',s.b));
 await force('groups/'+s.g+'/members/'+s.b,{ativo:false});
 await change(db(s.owner),s.owner,s.g,s.m,'limparInativo',op(),'linha',s.b);
 await change(db(s.a),s.a,s.g,s.m,'cancelarPresenca');
 assert.deepEqual((await getDoc(ref(db(s.owner),s.g,s.m))).data().linha,[s.c]);
});
test('promoção manual exigir responsável, vaga livre e cabeça da fila',async()=>{
 const s=await scenario();for(const u of [s.a,s.b,s.c])await change(db(u),u,s.g,s.m);
 await assertFails(change(db(s.owner),s.owner,s.g,s.m,'promoverEspera',op(),'linha'));
 await force('groups/'+s.g+'/members/'+s.a,{ativo:false});await change(db(s.owner),s.owner,s.g,s.m,'limparInativo',op(),'linha',s.a);
 await assertFails(change(db(s.c),s.c,s.g,s.m,'promoverEspera',op(),'linha'));
 await assertFails(change(db(s.owner),s.owner,s.g,s.m,'promoverEspera',op(),'linha',undefined,x=>{x.update.linha=[s.c];x.update.esperaLinha=[s.b];x.update.ultimaOperacao.alvoUid=s.c;x.receipt.alvoUid=s.c;}));
 await change(db(s.owner),s.owner,s.g,s.m,'promoverEspera',op(),'linha');assert.deepEqual((await getDoc(ref(db(s.owner),s.g,s.m))).data().linha,[s.b]);
});
test('qualquer integrante poder avançar uma fila elegível após limpeza validada',async()=>{
 const s=await scenario();for(const u of [s.a,s.b])await change(db(u),u,s.g,s.m);
 await force('groups/'+s.g+'/members/'+s.a,{ativo:false});await change(db(s.b),s.b,s.g,s.m,'limparInativo',op(),'linha',s.a);
 await change(db(s.b),s.b,s.g,s.m,'avancarFila',op(),'linha');assert.deepEqual((await getDoc(ref(db(s.b),s.g,s.m))).data().linha,[s.b]);
});
test('bloquear mutações em partida fechada e não reutilizar recibos para outra ação',async()=>{
 const s=await scenario(),id=op();await change(db(s.a),s.a,s.g,s.m,'confirmarPresenca',id);
 await assertFails(setDoc(doc(db(s.a),'groups/'+s.g+'/matches/'+s.m+'/operations/'+s.a+'_'+id),{status:'cancelado'}));
 for(const status of ['em_andamento','finalizada']){
 await force('groups/'+s.g+'/matches/'+s.m,{status});await assertFails(change(db(s.a),s.a,s.g,s.m,'cancelarPresenca'));
 }
 const r=await change(db(s.a),s.a,s.g,s.m,'confirmarPresenca',id);assert.equal(r.status,'confirmado');
 await force('groups/'+s.g+'/members/'+s.a,{ativo:false});await assertFails(getDoc(doc(db(s.a),'groups/'+s.g+'/matches/'+s.m+'/operations/'+s.a+'_'+id)));
});
test('preservar categoria oficial até cancelar e receber nova ordem na reinscrição',async()=>{
 const s=await scenario(2,1);await change(db(s.a),s.a,s.g,s.m);await force('groups/'+s.g+'/members/'+s.a,{posicaoNoGrupo:'goleiro'});
 await change(db(s.a),s.a,s.g,s.m);let d=(await getDoc(ref(db(s.a),s.g,s.m))).data();assert.equal(d.inscricoes[s.a].categoriaVaga,'linha');
 await change(db(s.a),s.a,s.g,s.m,'cancelarPresenca');await change(db(s.a),s.a,s.g,s.m);d=(await getDoc(ref(db(s.a),s.g,s.m))).data();assert.equal(d.inscricoes[s.a].categoriaVaga,'goleiro');assert.equal(d.inscricoes[s.a].ordemEntrada,2);
});
test('respeitar limite de 200 inscrições e negar excesso sem escrita parcial',async()=>{
 const s=await scenario(100,0),entries={},waiting=[];
 for(let i=1;i<=200;i++){const u='limite-'+i;entries[u]={categoriaVaga:'linha',ordemEntrada:i};waiting.push(u);}
 await force('groups/'+s.g+'/matches/'+s.m,{inscricoes:entries,esperaLinha:waiting,proximaOrdem:201});
 await assertFails(change(db(s.a),s.a,s.g,s.m));const d=(await getDoc(ref(db(s.owner),s.g,s.m))).data();assert.equal(d.proximaOrdem,201);assert.equal(d.inscricoes[s.a],undefined);
});

test('respeitar 50 grupos e propagar nome atomicamente nos 50 vínculos',async()=>{
 const u='cinquenta-'+op(),d=db(u),ids=Array.from({length:49},(_,i)=>'grupo-'+u+'-'+i);await profile(d,u);
 await env.withSecurityRulesDisabled(async ctx=>{const a=ctx.firestore(),b=writeBatch(a);b.update(doc(a,'users/'+u),{groupIds:ids,ultimoGrupo:ids.at(-1)});for(const id of ids)b.set(doc(a,'groups/'+id+'/members/'+u),{papel:'proprietario',ativo:true,nomeExibicao:'Pessoa '+u,fotoUrl:'',posicaoNoGrupo:'ala',notaHabilidade:3,tipo:'avulso',entrouEm:Timestamp.now(),inviteHash:null});await b.commit();});
 const last=await group(d,u);ids.push(last);await assertFails(group(d,u));
 const batch=writeBatch(d);batch.update(doc(d,'users/'+u),{apelido:'Nome comum',atualizadoEm:serverTimestamp()});
 for(const id of ids)batch.update(doc(d,'groups/'+id+'/members/'+u),{nomeExibicao:'Nome comum',fotoUrl:''});await assertSucceeds(batch.commit());
 assert.equal((await getDoc(doc(d,'groups/'+last+'/members/'+u))).data().nomeExibicao,'Nome comum');
});
test('negar datas inválidas e criação de partida sem recibo correspondente',async()=>{
 const s=await scenario();
 for(const date of [Timestamp.fromMillis(1),Timestamp.fromMillis(Date.now()+400*86400000)]) {
 const id=op(),m=op(),d=db(s.owner),b=writeBatch(d);b.set(ref(d,s.g,m),{...matchData(s.owner,id),dataHora:date});b.set(doc(d,'users/'+s.owner+'/operations/criarPartida_'+id),{tipo:'criarPartida',groupId:s.g,matchId:m,criadoEm:serverTimestamp()});await assertFails(b.commit());
 }
 await assertFails(setDoc(ref(db(s.owner),s.g,op()),matchData(s.owner,op())));
});

test('dar atributos iniciais a cada cadastro e impedir elevação pelo titular',async()=>{
 const u='carta-'+op(),d=db(u),initial={rit:60,fin:60,pas:60,dri:60,def:60,fis:60};await profile(d,u);
 await assertSucceeds(updateDoc(doc(d,'users/'+u),{atributos:initial,atualizadoEm:serverTimestamp()}));
 for(const attrs of [{...initial,fin:99},{...initial,rit:60.0,fin:'60'},{...initial,ovr:99}]) await assertFails(updateDoc(doc(d,'users/'+u),{atributos:attrs,atualizadoEm:serverTimestamp()}));
 const other='carta-forjada-'+op();await assertFails(setDoc(doc(db(other),'users/'+other),{nome:'Nome',apelido:'',fotoUrl:'',posicaoPreferida:'ala',criadoEm:serverTimestamp(),atualizadoEm:serverTimestamp(),groupIds:[],ultimoGrupo:'',atributos:{...initial,rit:99}}));
});

const photoDoc=(d,u)=>doc(d,'users/'+u+'/media/avatar');
const photoData=(bytes=Uint8Array.from([255,216,255,224,0,0]))=>({jpeg:Bytes.fromUint8Array(bytes),mime:'image/jpeg',width:512,height:512,atualizadoEm:serverTimestamp()});
test('salvar, ler, substituir e remover foto privada sem Storage',async()=>{
 const u='foto-'+op(),d=db(u);await profile(d,u);
 await assertSucceeds(setDoc(photoDoc(d,u),photoData()));await assertSucceeds(getDoc(photoDoc(d,u)));
 await assertSucceeds(setDoc(photoDoc(d,u),photoData(Uint8Array.from([255,216,255,224,1,2,3]))));
 await assertSucceeds(deleteDoc(photoDoc(d,u)));assert.equal((await getDoc(photoDoc(d,u))).exists(),false);
});
test('negar foto fora do titular inclusive a integrante do mesmo grupo',async()=>{
 const s=await scenario(),d=db(s.owner);await setDoc(photoDoc(d,s.owner),photoData());
 for(const client of [db(),db(s.a),db('externo')]) {await assertFails(getDoc(photoDoc(client,s.owner)));await assertFails(setDoc(photoDoc(client,s.owner),photoData()));await assertFails(deleteDoc(photoDoc(client,s.owner)));}
 await assertFails(getDocs(collection(d,'users/'+s.owner+'/media')));
});
test('rejeitar foto acima de 64 KB, formato, tamanho e campos inesperados',async()=>{
 const u='limite-foto-'+op(),d=db(u);await profile(d,u);
 const large=new Uint8Array(65537);large.set([255,216,255]);
 for(const data of [photoData(large),photoData(new Uint8Array(0)),photoData(new Uint8Array([1,2,3,4])),{...photoData(),mime:'image/png'},{...photoData(),width:1024},{...photoData(),height:511},{...photoData(),publica:true},{...photoData(),atualizadoEm:Timestamp.fromMillis(1)}])await assertFails(setDoc(photoDoc(d,u),data));
 const limit=new Uint8Array(65536);limit.set([255,216,255]);await assertSucceeds(setDoc(photoDoc(d,u),photoData(limit)));
});
test('perfil e foto serem atômicos e rejeitar avatar sem cadastro',async()=>{
 const u='atomico-foto-'+op(),d=db(u);await assertFails(setDoc(photoDoc(d,u),photoData()));
 await profile(d,u);const bad=writeBatch(d);bad.update(doc(d,'users/'+u),{apelido:'Não gravar',atualizadoEm:serverTimestamp()});bad.set(photoDoc(d,u),{...photoData(),mime:'image/png'});await assertFails(bad.commit());
 assert.equal((await getDoc(doc(d,'users/'+u))).data().apelido,'');
 const ok=writeBatch(d);ok.update(doc(d,'users/'+u),{apelido:'Com foto',atualizadoEm:serverTimestamp()});ok.set(photoDoc(d,u),photoData());await assertSucceeds(ok.commit());
});
test('enviar link de redefinição de senha para o e-mail registrado e atualizar credencial',async()=>{
 const authHost=process.env.FIREBASE_AUTH_EMULATOR_HOST||'127.0.0.1:9099';
 const app=initializeApp({projectId,apiKey:'demo-api-key'},'reset-'+op());
 try{
  const auth=getAuth(app);connectAuthEmulator(auth,`http://${authHost}`,{disableWarnings:true});
  const email=`recuperar.${op().toLowerCase()}@whereisfut.test`;
  await createUserWithEmailAndPassword(auth,email,'SenhaAntiga#2026');
  await sendPasswordResetEmail(auth,email);
  const res=await fetch(`http://${authHost}/emulator/v1/projects/${projectId}/oobCodes`);
  assert.equal(res.status,200);
  const {oobCodes}=await res.json();
  const reset=oobCodes.findLast(c=>c.email===email&&c.requestType==='PASSWORD_RESET');
  assert.ok(reset?.oobCode);
  await confirmPasswordReset(auth,reset.oobCode,'SenhaNova#2026');
  await assert.rejects(signInWithEmailAndPassword(auth,email,'SenhaAntiga#2026'));
  const credential=await signInWithEmailAndPassword(auth,email,'SenhaNova#2026');
  assert.equal(credential.user.email,email);
 }finally{
  await deleteApp(app);
 }
});
test('gerir papéis e remover integrantes preservando o proprietário e a fila da partida',async()=>{
 const s=await scenario(1,0);
 const ownerDb=db(s.owner),adminDb=db(s.a),playerDb=db(s.b);
 const ownerMember=doc(ownerDb,'groups/'+s.g+'/members/'+s.owner);
 const mA=doc(ownerDb,'groups/'+s.g+'/members/'+s.a);
 const mB=doc(ownerDb,'groups/'+s.g+'/members/'+s.b);
 const mC=doc(ownerDb,'groups/'+s.g+'/members/'+s.c);
 await assertFails(updateDoc(ownerMember,{papel:'administrador'}));
 await assertFails(updateDoc(ownerMember,{ativo:false}));
 await assertFails(updateDoc(mA,{papel:'proprietario'}));
 await assertFails(updateDoc(doc(playerDb,'groups/'+s.g+'/members/'+s.a),{papel:'administrador'}));
 await assertFails(updateDoc(doc(playerDb,'groups/'+s.g+'/members/'+s.c),{ativo:false}));
 await assertSucceeds(updateDoc(mA,{papel:'administrador'}));
 await assertFails(updateDoc(doc(adminDb,'groups/'+s.g+'/members/'+s.owner),{ativo:false}));
 await assertFails(updateDoc(doc(adminDb,'groups/'+s.g+'/members/'+s.b),{papel:'administrador'}));
 await change(db(s.b),s.b,s.g,s.m);
 await change(db(s.c),s.c,s.g,s.m);
 await assertSucceeds(updateDoc(doc(adminDb,'groups/'+s.g+'/members/'+s.b),{ativo:false}));
 await assertFails(updateDoc(mB,{ativo:true}));
 await assertFails(getDoc(doc(db(s.b),'groups/'+s.g)));
 await change(ownerDb,s.owner,s.g,s.m,'limparInativo',op(),'linha',s.b);
 await change(ownerDb,s.owner,s.g,s.m,'avancarFila',op(),'linha');
 const matchState=(await getDoc(ref(ownerDb,s.g,s.m))).data();
 assert.deepEqual(matchState.linha,[s.c]);
 assert.deepEqual(matchState.esperaLinha,[]);
 await assertSucceeds(updateDoc(mA,{papel:'jogador'}));
 await assertSucceeds(updateDoc(mA,{ativo:false}));
});
test('código do grupo aceitar várias pessoas, contar cada entrada e ficar restrito aos responsáveis',async()=>{
 const s=await scenario(),ownerDb=db(s.owner);
 await assertFails(joinCode(db(s.a),s.a,s.g));
 const {code,h}=await joinCode(ownerDb,s.owner,s.g);
 assert.equal((await getDoc(doc(ownerDb,'groups/'+s.g+'/private/codeState'))).data().codigo,code);
 await assertFails(getDoc(doc(db(s.a),'groups/'+s.g+'/private/codeState')));
 await assertFails(getDocs(collection(db(s.a),'invites')));
 const [u,v,w]=['codigo-'+op(),'codigo-'+op(),'codigo-'+op()];for(const x of [u,v,w])await profile(db(x),x);
 await assertSucceeds(joinWithCode(db(u),u,h));await assertSucceeds(joinWithCode(db(v),v,h));
 assert.equal((await getDoc(doc(ownerDb,'invites/'+h))).data().usos,2);
 assert.equal((await getDoc(doc(ownerDb,'groups/'+s.g+'/members/'+v))).data().papel,'jogador');
 await assertFails(joinWithCode(db(w),w,h,{uses:0}));
 await assertFails(joinWithCode(db(w),w,h,{uses:2}));
 await assertFails(join(db(w),w,h));
 await assertFails(updateDoc(doc(db(w),'invites/'+h),{usos:3}));
 await assertFails(updateDoc(doc(db(s.a),'invites/'+h),{revogado:true}));
 await assertFails(updateDoc(doc(db(u),'invites/'+h),{usos:0}));
 // Sem limite de entradas no código do grupo.
 await force('invites/'+h,{usos:500});
 await assertSucceeds(joinWithCode(db(w),w,h));
 assert.equal((await getDoc(doc(ownerDb,'invites/'+h))).data().usos,501);
});
test('códigos não expirarem e serem negados quando revogados, usados, de outro grupo ou de responsável rebaixado',async()=>{
 const s=await scenario(),ownerDb=db(s.owner);
 const fresh=async()=>{const u='codigo-'+op();await profile(db(u),u);return u;};
 // Um ano depois, os dois códigos continuam valendo.
 let c=await joinCode(ownerDb,s.owner,s.g);await force('invites/'+c.h,{criadoEm:Timestamp.fromMillis(Date.now()-365*86400000)});
 let u=await fresh();await assertSucceeds(joinWithCode(db(u),u,c.h));
 const single=await joinCode(ownerDb,s.owner,s.g,{single:true});await force('invites/'+single.h,{criadoEm:Timestamp.fromMillis(Date.now()-365*86400000)});
 u=await fresh();await assertSucceeds(joinWithCode(db(u),u,single.h));
 assert.equal((await getDoc(doc(ownerDb,'invites/'+single.h))).data().usos,1);
 // O individual vale para uma única entrada.
 u=await fresh();await assertFails(joinWithCode(db(u),u,single.h));
 // Gerar outro código revoga o anterior, inclusive para quem tem a mensagem antiga.
 const replaced=c;c=await joinCode(ownerDb,s.owner,s.g);
 assert.equal((await getDoc(doc(ownerDb,'invites/'+replaced.h))).data().revogado,true);
 await assertFails(joinWithCode(db(u),u,replaced.h));
 await assertSucceeds(updateDoc(doc(ownerDb,'invites/'+c.h),{revogado:true}));
 await assertFails(joinWithCode(db(u),u,c.h));
 await assertSucceeds(updateDoc(doc(ownerDb,'groups/'+s.g+'/members/'+s.a),{papel:'administrador'}));
 c=await joinCode(db(s.a),s.a,s.g);
 await assertSucceeds(updateDoc(doc(ownerDb,'groups/'+s.g+'/members/'+s.a),{papel:'jogador'}));
 await assertFails(joinWithCode(db(u),u,c.h));
 const other=await group(db(s.owner),s.owner);c=await joinCode(ownerDb,s.owner,s.g);
 const du=db(u);await assertFails(runTransaction(du,async tx=>{const p=(await tx.get(doc(du,'users/'+u))).data();const i=(await tx.get(doc(du,'invites/'+c.h))).data();
  tx.set(doc(du,'groups/'+other+'/members/'+u),member(p,'jogador',c.h));tx.update(doc(du,'users/'+u),{groupIds:[...p.groupIds,other],ultimoGrupo:other,atualizadoEm:serverTimestamp()});tx.update(doc(du,'invites/'+c.h),{usos:i.usos+1});}));
 await assertSucceeds(joinWithCode(db(u),u,c.h));
});
test('gerar código exigir hash, alfabeto, limite coerente com o tipo e revogação do anterior',async()=>{
 const s=await scenario(),ownerDb=db(s.owner);
 await assertFails(joinCode(ownerDb,s.owner,s.g,{data:{validadeHoras:168}}));
 await assertFails(joinCode(ownerDb,s.owner,s.g,{data:{limiteUsos:50}}));
 await assertFails(joinCode(ownerDb,s.owner,s.g,{data:{limiteUsos:1}}));
 await assertFails(joinCode(ownerDb,s.owner,s.g,{single:true,data:{limiteUsos:null}}));
 await assertFails(joinCode(ownerDb,s.owner,s.g,{single:true,data:{limiteUsos:2}}));
 await assertFails(joinCode(ownerDb,s.owner,s.g,{data:{usos:5}}));
 await assertFails(joinCode(ownerDb,s.owner,s.g,{data:{revogado:true}}));
 await assertFails(joinCode(ownerDb,s.owner,s.g,{data:{usadoPorUid:null}}));
 const code=newCode();
 await assertFails(joinCode(ownerDb,s.owner,s.g,{code,state:{tokenHash:hash(code),codigo:newCode()}}));
 await assertFails(joinCode(ownerDb,s.owner,s.g,{code,state:{tokenHash:hash(code),codigo:code,extra:true}}));
 await assertFails(joinCode(ownerDb,s.owner,s.g,{code:'ABCD0O1I'}));
 await assertFails(joinCode(ownerDb,s.owner,s.g,{code:code.toLowerCase()}));
 const first=await joinCode(ownerDb,s.owner,s.g);
 const second=newCode(),h2=hash(second);
 await assertFails(runTransaction(ownerDb,async tx=>{tx.set(doc(ownerDb,'invites/'+h2),codeDoc(s.owner,s.g));tx.set(doc(ownerDb,'groups/'+s.g+'/private/codeState'),{tokenHash:h2,codigo:second});}));
 await assertFails(setDoc(doc(ownerDb,'invites/'+h2),codeDoc(s.owner,s.g)));
 await assertSucceeds(joinCode(ownerDb,s.owner,s.g));
 assert.equal((await getDoc(doc(ownerDb,'invites/'+first.h))).data().revogado,true);
 // O convite individual tem estado próprio: gerar um não revoga o código do grupo.
 const groupCode=await joinCode(ownerDb,s.owner,s.g);
 const one=await joinCode(ownerDb,s.owner,s.g,{single:true});
 assert.equal((await getDoc(doc(ownerDb,'groups/'+s.g+'/private/singleState'))).data().codigo,one.code);
 await assertFails(getDoc(doc(db(s.a),'groups/'+s.g+'/private/singleState')));
 await joinCode(ownerDb,s.owner,s.g,{single:true});
 assert.equal((await getDoc(doc(ownerDb,'invites/'+one.h))).data().revogado,true);
 assert.equal((await getDoc(doc(ownerDb,'invites/'+groupCode.h))).data().revogado,false);
});
test('negar códigos a contas não confirmadas, inativos e emissores ou revogações forjados',async()=>{
 const s=await scenario(),ownerDb=db(s.owner);
 const groupCode=await joinCode(ownerDb,s.owner,s.g),single=await joinCode(ownerDb,s.owner,s.g,{single:true});
 const outsider='codigo-'+op();await profile(db(outsider),outsider);
 const outsiderProfile=(await getDoc(doc(db(outsider),'users/'+outsider))).data();
 for(const claims of [{},{email_verified:false}]){
  const pendingOwner=env.authenticatedContext(s.owner,claims).firestore();
  await assertFails(getDoc(doc(pendingOwner,'groups/'+s.g+'/private/codeState')));
  await assertFails(getDoc(doc(pendingOwner,'groups/'+s.g+'/private/singleState')));
  await assertFails(joinCode(pendingOwner,s.owner,s.g));
  await assertFails(updateDoc(doc(pendingOwner,'invites/'+groupCode.h),{revogado:true}));
  const pending=env.authenticatedContext(outsider,claims).firestore();
  await assertFails(getDoc(doc(pending,'invites/'+groupCode.h)));
  await assertFails(runTransaction(pending,async tx=>{
   tx.set(doc(pending,'groups/'+s.g+'/members/'+outsider),member(outsiderProfile,'jogador',groupCode.h));tx.update(doc(pending,'invites/'+groupCode.h),{usos:1});}));
 }
 // Integrante inativo não volta ao grupo pelo código do grupo; a volta exige
 // convite individual e reativa o vínculo existente (veja crud.test.mjs).
 await assertSucceeds(updateDoc(doc(ownerDb,'groups/'+s.g+'/members/'+s.b),{ativo:false}));
 const inactive=db(s.b);
 for(const code of [groupCode]){
  await assertFails(runTransaction(inactive,async tx=>{const p=(await tx.get(doc(inactive,'users/'+s.b))).data();const i=(await tx.get(doc(inactive,'invites/'+code.h))).data();
   tx.set(doc(inactive,'groups/'+s.g+'/members/'+s.b),member(p,'jogador',code.h));tx.update(doc(inactive,'invites/'+code.h),{usos:i.usos+1});}));
 }
 await assertFails(updateDoc(doc(inactive,'groups/'+s.g+'/members/'+s.b),{ativo:true}));
 assert.equal((await getDoc(doc(ownerDb,'invites/'+groupCode.h))).data().usos,0);
 // O emissor precisa ser quem grava; a revogação não pode ser desfeita.
 await assertFails(joinCode(ownerDb,s.owner,s.g,{data:{criadoPorUid:s.a}}));
 await assertFails(joinCode(ownerDb,s.owner,s.g,{data:{criadoEm:Timestamp.fromMillis(Date.now()-86400000)}}));
 await assertSucceeds(updateDoc(doc(ownerDb,'invites/'+single.h),{revogado:true}));
 await assertFails(updateDoc(doc(ownerDb,'invites/'+single.h),{revogado:false}));
 await assertFails(updateDoc(doc(ownerDb,'invites/'+groupCode.h),{usos:7}));
 await assertFails(deleteDoc(doc(ownerDb,'invites/'+groupCode.h)));
 await assertSucceeds(joinWithCode(db(outsider),outsider,groupCode.h));
});
test('entradas simultâneas somarem o contador e o convite individual aceitar só uma',async()=>{
 const s=await scenario(),ownerDb=db(s.owner);const people=[];
 for(let i=0;i<4;i++){const u='codigo-'+op();await profile(db(u),u);people.push(u);}
 const {h}=await joinCode(ownerDb,s.owner,s.g);
 const both=await Promise.allSettled([joinWithCode(db(people[0]),people[0],h),joinWithCode(db(people[1]),people[1],h)]);
 assert.deepEqual(both.map(r=>r.status),['fulfilled','fulfilled']);
 assert.equal((await getDoc(doc(ownerDb,'invites/'+h))).data().usos,2);
 const single=await joinCode(ownerDb,s.owner,s.g,{single:true});
 const last=await Promise.allSettled([joinWithCode(db(people[2]),people[2],single.h),joinWithCode(db(people[3]),people[3],single.h)]);
 assert.equal(last.filter(r=>r.status==='fulfilled').length,1);
 assert.equal((await getDoc(doc(ownerDb,'invites/'+single.h))).data().usos,1);
});
