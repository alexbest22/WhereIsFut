import {before,after,test} from 'node:test';import assert from 'node:assert/strict';import {readFileSync} from 'node:fs';
import {initializeTestEnvironment,assertSucceeds,assertFails} from '@firebase/rules-unit-testing';
import {doc,getDoc,getDocs,collection,writeBatch,updateDoc,setDoc,serverTimestamp,Timestamp} from 'firebase/firestore';
import {profile,group,invite,join,match,change,op} from '../support/spark-client.mjs';
import {prepare,start,operate,action,mr,dr,pr,lr,sr,rr,initial,apply} from '../support/live-client.mjs';
let env;const db=u=>u?env.authenticatedContext(u,{email_verified:true}).firestore():env.unauthenticatedContext().firestore();
const endpoint=(process.env.FIRESTORE_EMULATOR_HOST||'127.0.0.1:8080').split(':'),projectId=process.env.FIREBASE_EMULATOR_PROJECT_ID||'demo-whereisfut';
if(endpoint.length!==2||endpoint[0]!=='127.0.0.1'||!Number.isInteger(Number(endpoint[1]))||Number(endpoint[1])<1||Number(endpoint[1])>65535||!projectId.startsWith('demo-'))throw Error('Use somente emuladores locais em projeto demo.');
before(async()=>{env=await initializeTestEnvironment({projectId,firestore:{host:endpoint[0],port:Number(endpoint[1]),rules:readFileSync('firestore.rules','utf8')}});});after(async()=>env?.cleanup());
async function scenario(){const owner='sumula-'+op(),ids=[owner,...Array.from({length:5},()=> 'atleta-'+op())];for(let i=0;i<ids.length;i++)await profile(db(ids[i]),ids[i],i>=4?'goleiro':'ala');const g=await group(db(owner),owner);for(const u of ids.slice(1))await join(db(u),u,await invite(db(owner),owner,g));const m=await match(db(owner),owner,g,6,2);for(const u of ids)await change(db(u),u,g,m);return{owner,ids,g,m,d:db(owner)};}
async function ready(){const s=await scenario();s.draw=await prepare(s.d,s.owner,s.g,s.m);return s;}
async function playing(){const s=await ready();await start(s.d,s.owner,s.g,s.m);return s;}
async function longGame(s){await env.withSecurityRulesDisabled(async c=>updateDoc(mr(c.firestore(),s.g,s.m),{'jogo.iniciadaEm':Timestamp.fromMillis(Date.now()-1200000)}));await operate(s.d,s.owner,s.g,s.m,action('relogio',s.owner,600000,{rodando:true}));}

test('negar acesso e lances do próprio mesário com e-mail não confirmado',async()=>{
 const s=await playing(),pending=env.authenticatedContext(s.owner,{email_verified:false}).firestore(),p=s.draw.players[0];
 await assertFails(getDoc(mr(pending,s.g,s.m)));
 await assertFails(getDoc(pr(pending,s.g,s.m,s.draw.id,p.uid)));
 await assertFails(operate(pending,s.owner,s.g,s.m,action('gol',s.owner,0,{jogadorUid:p.uid,time:p.time})));
 assert.equal((await getDoc(mr(s.d,s.g,s.m))).data().jogo.placarA,0);
});

test('sortear iniciar registrar gol assistência defesa desfazer e evoluir uma vez',async()=>{
 const s=await playing(),[a,b,c]=s.draw.players.filter(p=>p.time==='A'),scorer=a.uid,assistor=b.uid;
 const goal=action('gol',s.owner,0,{jogadorUid:scorer,time:'A'});await operate(s.d,s.owner,s.g,s.m,goal);await operate(s.d,s.owner,s.g,s.m,goal);
 await operate(s.d,s.owner,s.g,s.m,action('assistencia',s.owner,0,{jogadorUid:assistor,time:'A',golId:goal.id}));
 const save=action('defesa',s.owner,0,{jogadorUid:c.uid,time:'A'});await operate(s.d,s.owner,s.g,s.m,save);await operate(s.d,s.owner,s.g,s.m,action('anular',s.owner,0,{alvoId:save.id}));
 await longGame(s);await operate(s.d,s.owner,s.g,s.m,action('finalizar',s.owner,600000,{rodando:false}));
 for(const u of s.ids)await apply(s.d,s.owner,s.g,s.m,u);
 const before=(await getDoc(sr(s.d,scorer))).data();await apply(s.d,s.owner,s.g,s.m,scorer);assert.deepEqual((await getDoc(sr(s.d,scorer))).data(),before);assert.equal(before.gols,1);assert.equal(before.xp.fin,42);
 const game=(await getDoc(mr(s.d,s.g,s.m))).data();assert.equal(game.status,'finalizada');assert.equal(game.jogo.placarA,1);assert.equal(Object.keys(game.jogo.evoluidos).length,6);
});

test('restringir ajuste de força ao responsável e preservar papéis e atributos oficiais',async()=>{
 const s=await scenario(),u=s.ids[1],ref=doc(s.d,'groups/'+s.g+'/members/'+u);
 await assertFails(updateDoc(doc(db(u),'groups/'+s.g+'/members/'+u),{forcaSorteio:99}));
 for(const v of [49,100,'99'])await assertFails(updateDoc(ref,{forcaSorteio:v}));
 await assertSucceeds(updateDoc(ref,{forcaSorteio:85}));await assertFails(updateDoc(ref,{forcaSorteio:90,papel:'administrador'}));
 const result=await prepare(s.d,s.owner,s.g,s.m);assert.equal(result.players.find(p=>p.uid===u).forca,85);
 await assertSucceeds(updateDoc(ref,{forcaSorteio:null}));await assertFails(getDoc(doc(db('externo'),'users/'+u)));
});
test('negar snapshots com atributos posição ou força inventados',async()=>{
 for(const mutate of [p=>{p.atributos.fin=99;},p=>{p.forca=99;},p=>{p.posicao='goleiro';},p=>{p.versaoCarta=99;}]){
  const s=await scenario();await assertFails(prepare(s.d,s.owner,s.g,s.m,null,mutate));
 }
});
test('bloquear sorteio incompleto e início com presenças desatualizadas',async()=>{
 const s=await ready();await change(db(s.ids[1]),s.ids[1],s.g,s.m,'cancelarPresenca');await assertFails(start(s.d,s.owner,s.g,s.m));
 await assertFails(updateDoc(mr(s.d,s.g,s.m),{status:'em_andamento'}));
 const other=await ready();await assertFails(start(db(other.ids[1]),other.ids[1],other.g,other.m));
 await assertFails(getDoc(dr(db('externo'),s.g,s.m,s.draw.id)));await assertFails(getDoc(pr(db('externo'),s.g,s.m,s.draw.id,s.owner)));
});
test('manter times e presença fechados e limitar controle ao mesário',async()=>{
 const s=await playing(),u=s.draw.players[0];
 await assertFails(change(db(s.ids[1]),s.ids[1],s.g,s.m,'cancelarPresenca'));
 await assertFails(prepare(s.d,s.owner,s.g,s.m));
 await assertFails(operate(db(s.ids[1]),s.ids[1],s.g,s.m,action('gol',s.ids[1],0,{jogadorUid:u.uid,time:u.time})));
 await assertFails(updateDoc(pr(s.d,s.g,s.m,s.draw.id,u.uid),{time:u.time==='A'?'B':'A'}));
 await assertFails(updateDoc(mr(s.d,s.g,s.m),{'jogo.mesarioUid':s.ids[1]}));
 await env.withSecurityRulesDisabled(async c=>updateDoc(doc(c.firestore(),'groups/'+s.g+'/members/'+s.owner),{papel:'jogador'}));
 await assertFails(operate(s.d,s.owner,s.g,s.m,action('defesa',s.owner,0,{jogadorUid:u.uid,time:u.time})));
});
test('vincular assistência a gol do mesmo time de outro jogador e desfazer em ordem',async()=>{
 const s=await playing(),team=s.draw.players.filter(p=>p.time==='A'),other=s.draw.players.find(p=>p.time==='B');
 const goal=action('gol',s.owner,0,{jogadorUid:team[0].uid,time:'A'});await operate(s.d,s.owner,s.g,s.m,goal);
 for(const p of [team[0],other])await assertFails(operate(s.d,s.owner,s.g,s.m,action('assistencia',s.owner,0,{jogadorUid:p.uid,time:p.time,golId:goal.id})));
 const assist=action('assistencia',s.owner,0,{jogadorUid:team[1].uid,time:'A',golId:goal.id});await operate(s.d,s.owner,s.g,s.m,assist);
 await assertFails(operate(s.d,s.owner,s.g,s.m,action('assistencia',s.owner,0,{jogadorUid:team[2].uid,time:'A',golId:goal.id})));
 await assertFails(operate(s.d,s.owner,s.g,s.m,action('anular',s.owner,0,{alvoId:goal.id})));
 await operate(s.d,s.owner,s.g,s.m,action('anular',s.owner,0,{alvoId:assist.id}));await operate(s.d,s.owner,s.g,s.m,action('anular',s.owner,0,{alvoId:goal.id}));
 assert.equal((await getDoc(mr(s.d,s.g,s.m))).data().jogo.placarA,0);assert.equal((await getDoc(pr(s.d,s.g,s.m,s.draw.id,team[1].uid))).data().assistencias,0);
});
test('negar placar contadores e recibos adulterados sem escrita parcial',async()=>{
 const s=await playing(),p=s.draw.players[0];
 const a=()=>action('gol',s.owner,0,{jogadorUid:p.uid,time:p.time});
 for(const mutate of [(u)=>{u.jogo.placarA+=5;},(u,r)=>{r.autorUid=s.ids[1];},(u,r,updates)=>{updates[0][1].gols=200;},(u)=>{u.jogo.eventosAtivos.push(op());}])await assertFails(operate(s.d,s.owner,s.g,s.m,a(),mutate));
 assert.equal((await getDoc(pr(s.d,s.g,s.m,s.draw.id,p.uid))).data().gols,0);
 await assertFails(updateDoc(pr(s.d,s.g,s.m,s.draw.id,p.uid),{gols:1}));
});
test('validar relógio no servidor e congelar a súmula após encerramento',async()=>{
 const s=await playing(),p=s.draw.players[0];
 await assertFails(operate(s.d,s.owner,s.g,s.m,action('relogio',s.owner,600000,{rodando:true})));
 await assertFails(operate(s.d,s.owner,s.g,s.m,action('defesa',s.owner,-1,{jogadorUid:p.uid,time:p.time})));
 await assertFails(operate(s.d,s.owner,s.g,s.m,action('defesa',s.owner,600000,{jogadorUid:p.uid,time:p.time})));
 await operate(s.d,s.owner,s.g,s.m,action('relogio',s.owner,0,{rodando:false}));
 await operate(s.d,s.owner,s.g,s.m,action('finalizar',s.owner,0,{rodando:false}));
 await assertFails(operate(s.d,s.owner,s.g,s.m,action('gol',s.owner,0,{jogadorUid:p.uid,time:p.time})));
 await assertFails(updateDoc(mr(s.d,s.g,s.m),{status:'aberta'}));
 await apply(s.d,s.owner,s.g,s.m,p.uid);const stats=(await getDoc(sr(s.d,p.uid))).data();assert.deepEqual(stats.xp,initial().xp);assert.equal(stats.partidas,1);assert.equal(stats.vitorias,0);assert.equal(typeof stats.ultimaAplicacao,'string');assert.equal(JSON.stringify(stats).includes(s.g),false);
});
test('contabilizar partida curta gols assistências defesas e vitória uma única vez',async()=>{
 const s=await playing(),[scorer,assistor,keeper]=s.draw.players.filter(p=>p.time==='A');
 const goal=action('gol',s.owner,0,{jogadorUid:scorer.uid,time:'A'});
 await operate(s.d,s.owner,s.g,s.m,goal);await operate(s.d,s.owner,s.g,s.m,goal);
 await operate(s.d,s.owner,s.g,s.m,action('assistencia',s.owner,0,{jogadorUid:assistor.uid,time:'A',golId:goal.id}));
 await operate(s.d,s.owner,s.g,s.m,action('defesa',s.owner,0,{jogadorUid:keeper.uid,time:'A'}));
 await operate(s.d,s.owner,s.g,s.m,action('finalizar',s.owner,0,{rodando:false}));
 for(const mutate of [(stats,receipt)=>{stats.partidas=0;receipt.depois.partidas=0;},(stats,receipt)=>{stats.gols++;receipt.depois.gols++;}])await assertFails(apply(s.d,s.owner,s.g,s.m,scorer.uid,mutate));
 for(const p of s.draw.players){
  await apply(s.d,s.owner,s.g,s.m,p.uid);const stats=(await getDoc(sr(s.d,p.uid))).data();
  assert.equal(stats.partidas,1);assert.equal(stats.gols,p.uid===scorer.uid?1:0);assert.equal(stats.assistencias,p.uid===assistor.uid?1:0);assert.equal(stats.defesas,p.uid===keeper.uid?1:0);assert.equal(stats.vitorias,p.time==='A'?1:0);assert.equal(stats.versao,1);assert.deepEqual(stats.xp,initial().xp);
  await apply(db(p.uid),p.uid,s.g,s.m,p.uid);await apply(s.d,s.owner,s.g,s.m,p.uid);assert.deepEqual((await getDoc(sr(s.d,p.uid))).data(),stats);
 }
});
test('bloquear XP direto recibo falso e evolução com valores adulterados',async()=>{
 const s=await playing(),p=s.draw.players[0];await longGame(s);await operate(s.d,s.owner,s.g,s.m,action('finalizar',s.owner,600000,{rodando:false}));
 for(const mutate of [(x,r)=>{x.xp.fin=628;r.depois.xp.fin=628;},(x,r)=>{x.partidas=100;r.depois.partidas=100;},(x,r)=>{r.antes.xp.rit=0;},(x,r,u)=>{u.jogo.placarA=99;}])await assertFails(apply(s.d,s.owner,s.g,s.m,p.uid,mutate));
 await assertFails(setDoc(sr(s.d,p.uid),{...initial(),xp:{...initial().xp,fin:628},ultimaAplicacao:null,atualizadoEm:serverTimestamp()}));
 await apply(s.d,s.owner,s.g,s.m,p.uid);const game=(await getDoc(mr(s.d,s.g,s.m))).data(),proof=game.jogo.evoluidos[p.uid];
 await assertFails(updateDoc(rr(s.d,p.uid,proof),{depois:initial()}));
 await assertFails(getDoc(rr(db('externo'),p.uid,proof)));await assertFails(getDocs(collection(s.d,'playerStats')));
 await assertFails(getDoc(sr(db(),p.uid)));await assertSucceeds(getDoc(sr(db('autenticado'),p.uid)));
});
test('processar duas solicitações simultâneas da mesma evolução sem duplicar XP',async()=>{
 const s=await playing();await longGame(s);const p=s.draw.players[0];await operate(s.d,s.owner,s.g,s.m,action('gol',s.owner,600000,{jogadorUid:p.uid,time:p.time}));await operate(s.d,s.owner,s.g,s.m,action('finalizar',s.owner,600000,{rodando:false}));
 const results=await Promise.allSettled([apply(s.d,s.owner,s.g,s.m,p.uid),apply(db(p.uid),p.uid,s.g,s.m,p.uid)]);assert.ok(results.some(r=>r.status==='fulfilled'));
 await apply(s.d,s.owner,s.g,s.m,p.uid);assert.equal((await getDoc(sr(s.d,p.uid))).data().versao,1);assert.equal(Object.keys((await getDoc(mr(s.d,s.g,s.m))).data().jogo.evoluidos).length,1);
});
test('impedir uso de outro grupo para aplicar evolução e preservar o teto 99',async()=>{
 const s=await playing(),p=s.draw.players[0];await longGame(s);await operate(s.d,s.owner,s.g,s.m,action('gol',s.owner,600000,{jogadorUid:p.uid,time:p.time}));await operate(s.d,s.owner,s.g,s.m,action('finalizar',s.owner,600000,{rodando:false}));
 await assertFails(apply(db(s.ids[1]),s.ids[1],s.g,s.m,p.uid));
 await env.withSecurityRulesDisabled(async c=>setDoc(sr(c.firestore(),p.uid),{...initial(),xp:{rit:627,fin:627,pas:627,dri:627,def:627,fis:627},ultimaAplicacao:null,atualizadoEm:Timestamp.now()}));
 await apply(s.d,s.owner,s.g,s.m,p.uid);const x=(await getDoc(sr(s.d,p.uid))).data().xp;assert.ok(Object.values(x).every(v=>v<=628));assert.equal(x.fin,628);
});
test('publicar cem jogadores por etapas sem exceder limites das regras',async()=>{
 const actor='cem-'+op(),g='cem-'+op(),m=op(),ids=Array.from({length:100},(_,i)=>i===0?actor:'cem-'+op());
 await env.withSecurityRulesDisabled(async c=>{const d=c.firestore(),b=writeBatch(d);b.set(doc(d,'groups/'+g),{ownerUid:actor});for(const u of ids)b.set(doc(d,'groups/'+g+'/members/'+u),{papel:u===actor?'proprietario':'jogador',ativo:true,nomeExibicao:'Atleta',posicaoNoGrupo:'ala'});b.set(mr(d,g,m),{schemaVersion:2,status:'aberta',linha:ids,goleiros:[],esperaLinha:[],esperaGoleiros:[],confirmadosLinha:100,confirmadosGoleiros:0,limiteJogadores:100,limiteGoleiros:0,inscricoes:Object.fromEntries(ids.map((u,i)=>[u,{categoriaVaga:'linha',ordemEntrada:i+1}])),versaoElenco:100,proximaOrdem:101,ultimaOperacao:{id:op(),autorUid:actor,tipo:'confirmarPresenca',categoria:'linha',alvoUid:null}});await b.commit();});
 const draw=await prepare(db(actor),actor,g,m);assert.equal(draw.players.length,100);await assertSucceeds(start(db(actor),actor,g,m));
});
test('sortear em três equipes com jogadores por time e registrar lances do Time C',async()=>{
 const s=await scenario(),map={[s.ids[0]]:'A',[s.ids[1]]:'B',[s.ids[2]]:'C',[s.ids[3]]:'C',[s.ids[4]]:'A',[s.ids[5]]:'B'};
 await assertFails(prepare(s.d,s.owner,s.g,s.m,map,null,op(),{quantidadeEquipes:2}));
 const draw=await prepare(s.d,s.owner,s.g,s.m,map,null,op(),{quantidadeEquipes:3,jogadoresPorTime:2});
 assert.equal(draw.players.filter(p=>p.time==='C').length,2);
 await start(s.d,s.owner,s.g,s.m);
 const [c1,c2]=draw.players.filter(p=>p.time==='C');
 const goal=action('gol',s.owner,0,{jogadorUid:c1.uid,time:'C'});
 await operate(s.d,s.owner,s.g,s.m,goal);
 await operate(s.d,s.owner,s.g,s.m,action('assistencia',s.owner,0,{jogadorUid:c2.uid,time:'C',golId:goal.id}));
 await longGame(s);await operate(s.d,s.owner,s.g,s.m,action('finalizar',s.owner,600000,{rodando:false}));
 await apply(s.d,s.owner,s.g,s.m,c1.uid);
 const stats=(await getDoc(sr(s.d,c1.uid))).data();
 assert.equal(stats.partidas,1);assert.equal(stats.gols,1);assert.equal(stats.xp.fin,42);
});
