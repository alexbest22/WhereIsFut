import {before,after,test} from 'node:test';import assert from 'node:assert/strict';import {readFileSync} from 'node:fs';
import {initializeTestEnvironment,assertSucceeds,assertFails} from '@firebase/rules-unit-testing';
import {doc,getDoc,getDocs,collection,query,where,limit,writeBatch,updateDoc,runTransaction,serverTimestamp,Timestamp} from 'firebase/firestore';
import {profile,group,invite,join,match,change,op} from '../support/spark-client.mjs';
import {prepare,start,operate,action,mr,sr,initial,apply} from '../support/live-client.mjs';
let env;const db=u=>u?env.authenticatedContext(u,{email_verified:true}).firestore():env.unauthenticatedContext().firestore();
const endpoint=(process.env.FIRESTORE_EMULATOR_HOST||'127.0.0.1:8080').split(':'),projectId=process.env.FIREBASE_EMULATOR_PROJECT_ID||'demo-whereisfut';
if(endpoint.length!==2||endpoint[0]!=='127.0.0.1'||!Number.isInteger(Number(endpoint[1]))||Number(endpoint[1])<1||Number(endpoint[1])>65535||!projectId.startsWith('demo-'))throw Error('Use somente emuladores locais em projeto demo.');
before(async()=>{env=await initializeTestEnvironment({projectId,firestore:{host:endpoint[0],port:Number(endpoint[1]),rules:readFileSync('firestore.rules','utf8')}});});after(async()=>env?.cleanup());

const tr=(d,g,m)=>doc(d,'groups/'+g+'/matches/'+m+'/mvp/apuracao');
const vr=(d,g,m,u)=>doc(d,'groups/'+g+'/matches/'+m+'/mvpVotes/'+u);
const ar=(d,u,id)=>doc(d,'playerStats/'+u+'/premios/'+id);
const empty=()=>({votos:{},total:0,lideres:[],liderVotos:0,premiados:{},ultimoEleitor:null,ultimoPremiado:null});
const fields=s=>Object.fromEntries(Object.keys(initial()).map(k=>[k,s[k]]));

async function scenario(){const owner='craque-'+op(),ids=[owner,...Array.from({length:5},()=> 'atleta-'+op())];for(let i=0;i<ids.length;i++)await profile(db(ids[i]),ids[i],i>=4?'goleiro':'ala');const g=await group(db(owner),owner);for(const u of ids.slice(1))await join(db(u),u,await invite(db(owner),owner,g));const m=await match(db(owner),owner,g,6,2);for(const u of ids)await change(db(u),u,g,m);return{owner,ids,g,m,d:db(owner)};}
async function playing(){const s=await scenario();s.draw=await prepare(s.d,s.owner,s.g,s.m);await start(s.d,s.owner,s.g,s.m);return s;}
async function finished(long=false){const s=await playing();if(long){await env.withSecurityRulesDisabled(async c=>updateDoc(mr(c.firestore(),s.g,s.m),{'jogo.iniciadaEm':Timestamp.fromMillis(Date.now()-1200000)}));await operate(s.d,s.owner,s.g,s.m,action('relogio',s.owner,600000,{rodando:true}));}
 await operate(s.d,s.owner,s.g,s.m,action('finalizar',s.owner,long?600000:0,{rodando:false}));return s;}
// Simula o fim do prazo de 2 horas sem esperar o relógio real.
const closeVoting=s=>env.withSecurityRulesDisabled(async c=>updateDoc(mr(c.firestore(),s.g,s.m),{'jogo.finalizadaEm':Timestamp.fromMillis(Date.now()-7260000)}));

function nextTally(tally,u,target){
 const n=(tally.votos[target]??0)+1;let lideres=tally.lideres,liderVotos=tally.liderVotos;
 if(n>liderVotos){lideres=[target];liderVotos=n;}else if(n===liderVotos)lideres=[...lideres,target];
 return {votos:{...tally.votos,[target]:n},total:tally.total+1,lideres,liderVotos,premiados:tally.premiados,ultimoEleitor:u,ultimoPremiado:tally.ultimoPremiado,atualizadoEm:serverTimestamp()};
}
// Repete como o app quando a regra nega por disputa da apuração (outro voto entrou antes).
async function vote(d,u,g,m,target,mutate){
 for(let attempt=0;attempt<5;attempt++){let read;try{return await runTransaction(d,async tx=>{const tally=(await tx.get(tr(d,g,m))).data()??empty();read=tally.total;
  const next=nextTally(tally,u,target),ballot={eleitorUid:u,votadoUid:target,criadoEm:serverTimestamp()};
  if(mutate)mutate(next,ballot);tx.set(vr(d,g,m,u),ballot);tx.set(tr(d,g,m),next);});}
 catch(e){if(e.code!=='permission-denied'||attempt===4||read===undefined)throw e;if(((await getDoc(tr(d,g,m))).data()?.total??0)===read)throw e;}}
}
async function award(d,actor,g,m,w,mutate){
 const id=op();return runTransaction(d,async tx=>{const game=(await tx.get(mr(d,g,m))).data(),tally=(await tx.get(tr(d,g,m))).data()??empty();
  if(tally.premiados[w]&&!mutate)return(await tx.get(ar(d,w,tally.premiados[w]))).data();
  const before=fields((await tx.get(sr(d,w))).data()??initial()),bonus=game.jogo.tempoMs>=600000,after=structuredClone(before);
  after.xp.dri=Math.min(628,after.xp.dri+(bonus?2:0));after.xp.rit=Math.min(628,after.xp.rit+(bonus?1:0));after.versao++;
  const receipt={tipo:'mvp',groupId:g,matchId:m,uid:w,votos:tally.liderVotos,antes:before,depois:after,aplicadaPorUid:actor,criadoEm:serverTimestamp()},
   stats={...after,ultimaAplicacao:id,atualizadoEm:serverTimestamp()},marker={premiados:{...tally.premiados,[w]:id},ultimoPremiado:w,atualizadoEm:serverTimestamp()};
  if(mutate)mutate(stats,receipt,marker);tx.set(sr(d,w),stats);tx.set(ar(d,w,id),receipt);tx.set(tr(d,g,m),{...tally,...marker});return receipt;});
}

test('votar uma única vez dentro do prazo, sem voto próprio e somente entre participantes',async()=>{
 const s=await finished(),[,voter,target,other]=s.ids,outsider='externo-'+op(),bench='banco-'+op();
 await profile(db(outsider),outsider);await profile(db(bench),bench);await join(db(bench),bench,await invite(s.d,s.owner,s.g));
 await assertFails(vote(env.authenticatedContext(voter,{email_verified:false}).firestore(),voter,s.g,s.m,target));
 await assertFails(vote(db(voter),voter,s.g,s.m,voter));
 await assertFails(vote(db(outsider),outsider,s.g,s.m,target));
 await assertFails(vote(db(bench),bench,s.g,s.m,target));
 await assertFails(vote(db(voter),voter,s.g,s.m,bench));
 await assertFails(vote(db(voter),other,s.g,s.m,target));
 await assertSucceeds(vote(db(voter),voter,s.g,s.m,target));
 const tally=(await getDoc(tr(s.d,s.g,s.m))).data();
 assert.deepEqual({votos:tally.votos,total:tally.total,lideres:tally.lideres,liderVotos:tally.liderVotos,premiados:tally.premiados},{votos:{[target]:1},total:1,lideres:[target],liderVotos:1,premiados:{}});
 await assertFails(vote(db(voter),voter,s.g,s.m,other));
 await assertFails(vote(db(voter),voter,s.g,s.m,target));
 assert.equal((await getDoc(tr(s.d,s.g,s.m))).data().total,1);
 await assertSucceeds(getDoc(vr(db(voter),s.g,s.m,voter)));
 await assertFails(getDoc(vr(s.d,s.g,s.m,voter)));
 await assertFails(getDocs(collection(s.d,'groups/'+s.g+'/matches/'+s.m+'/mvpVotes')));
 await assertSucceeds(getDoc(tr(db(target),s.g,s.m)));
 await assertFails(getDoc(tr(db(outsider),s.g,s.m)));
 await env.withSecurityRulesDisabled(async c=>updateDoc(doc(c.firestore(),'groups/'+s.g+'/members/'+other),{ativo:false}));
 await assertFails(vote(db(other),other,s.g,s.m,target));
});

test('negar voto antes do encerramento e depois de duas horas',async()=>{
 const live=await playing();
 await assertFails(vote(db(live.ids[1]),live.ids[1],live.g,live.m,live.ids[2]));
 const s=await finished();await closeVoting(s);
 await assertFails(vote(db(s.ids[1]),s.ids[1],s.g,s.m,s.ids[2]));
 assert.equal((await getDoc(tr(s.d,s.g,s.m))).exists(),false);
});

test('apurar líderes e empates e negar contagem adulterada',async()=>{
 const s=await finished(),[owner,a,b,c,d]=s.ids;
 await assertFails(vote(db(a),a,s.g,s.m,b,next=>{next.votos[b]=2;next.liderVotos=2;}));
 await assertFails(vote(db(a),a,s.g,s.m,b,next=>{next.total=2;}));
 await assertFails(vote(db(a),a,s.g,s.m,b,next=>{next.lideres=[c];}));
 await assertFails(vote(db(a),a,s.g,s.m,b,next=>{next.premiados={[b]:op()};}));
 await assertFails(vote(db(a),a,s.g,s.m,b,(_,ballot)=>{ballot.votadoUid=c;}));
 const da=db(a);await assertFails(writeBatch(da).set(vr(da,s.g,s.m,a),{eleitorUid:a,votadoUid:b,criadoEm:serverTimestamp()}).commit());
 await assertSucceeds(vote(db(a),a,s.g,s.m,b));
 await assertFails(updateDoc(tr(db(a),s.g,s.m),{'votos':{[b]:5},liderVotos:5,total:5,atualizadoEm:serverTimestamp()}));
 await assertSucceeds(vote(db(b),b,s.g,s.m,c));
 let tally=(await getDoc(tr(s.d,s.g,s.m))).data();
 assert.deepEqual([tally.lideres,tally.liderVotos,tally.total],[[b,c],1,2]);
 await assertSucceeds(vote(db(c),c,s.g,s.m,b));
 tally=(await getDoc(tr(s.d,s.g,s.m))).data();
 assert.deepEqual([tally.lideres,tally.liderVotos,tally.votos],[[b],2,{[b]:2,[c]:1}]);
 await assertSucceeds(vote(db(d),d,s.g,s.m,c));
 await assertSucceeds(vote(db(owner),owner,s.g,s.m,a));
 tally=(await getDoc(tr(s.d,s.g,s.m))).data();
 assert.deepEqual([tally.lideres,tally.liderVotos,tally.total],[[b,c],2,5]);
});

test('registrar votos simultâneos sem perder contagem',async()=>{
 const s=await finished(),[,a,b,c,d,e]=s.ids;
 await Promise.all([a,c,d,e].map(u=>vote(db(u),u,s.g,s.m,b)));
 const tally=(await getDoc(tr(s.d,s.g,s.m))).data();
 assert.deepEqual([tally.votos,tally.total,tally.lideres,tally.liderVotos],[{[b]:4},4,[b],4]);
});

test('conceder bônus de craque uma única vez após o prazo, inclusive aos empatados',async()=>{
 const s=await finished(true),[owner,a,b,c,,e]=s.ids;
 await vote(db(owner),owner,s.g,s.m,a);await vote(db(c),c,s.g,s.m,b);
 await assertFails(award(db(e),e,s.g,s.m,a));
 await closeVoting(s);
 await assertFails(award(db(e),e,s.g,s.m,c));
 const receipt=await assertSucceeds(award(db(e),e,s.g,s.m,a));
 assert.equal(receipt.votos,1);
 let stats=(await getDoc(sr(s.d,a))).data();
 assert.deepEqual([stats.xp.dri,stats.xp.rit,stats.xp.fin,stats.partidas,stats.versao],[42,41,40,0,1]);
 await award(db(e),e,s.g,s.m,a);
 await assertFails(award(db(e),e,s.g,s.m,a,()=>{}));
 assert.deepEqual((await getDoc(sr(s.d,a))).data().versao,1);
 await assertSucceeds(award(db(b),b,s.g,s.m,b));
 const tally=(await getDoc(tr(s.d,s.g,s.m))).data();
 assert.deepEqual(Object.keys(tally.premiados).sort(),[a,b].sort());
 await apply(s.d,s.owner,s.g,s.m,a);
 stats=(await getDoc(sr(s.d,a))).data();
 assert.equal(stats.partidas,1);assert.equal(stats.versao,2);assert.equal(stats.xp.dri,42);
 const mine=query(collection(db(a),'playerStats/'+a+'/premios'),where('matchId','in',[s.m]),limit(20));
 assert.equal((await assertSucceeds(getDocs(mine))).size,1);
 await assertFails(getDocs(query(collection(db(b),'playerStats/'+a+'/premios'),limit(20))));
 await assertFails(getDocs(collection(db(a),'playerStats/'+a+'/premios')));
 await assertSucceeds(getDoc(ar(db(b),a,tally.premiados[a])));
 await assertFails(updateDoc(ar(db(a),a,tally.premiados[a]),{votos:9}));
});

test('negar bônus adulterado, sem votos ou concedido por quem não integra o grupo',async()=>{
 const s=await finished(true),[owner,a,b]=s.ids,outsider='externo-'+op();await profile(db(outsider),outsider);
 await vote(db(b),b,s.g,s.m,a);await closeVoting(s);
 await assertFails(award(db(outsider),outsider,s.g,s.m,a));
 await assertFails(award(env.authenticatedContext(owner,{email_verified:false}).firestore(),owner,s.g,s.m,a));
 await assertFails(award(s.d,owner,s.g,s.m,a,stats=>{stats.xp.dri+=1;}));
 await assertFails(award(s.d,owner,s.g,s.m,a,stats=>{stats.partidas+=1;}));
 await assertFails(award(s.d,owner,s.g,s.m,a,(_,receipt)=>{receipt.votos=3;}));
 await assertFails(award(s.d,owner,s.g,s.m,a,(_,receipt)=>{receipt.depois={...receipt.depois,gols:5};}));
 await assertFails(award(s.d,owner,s.g,s.m,a,(_,__,marker)=>{marker.ultimoPremiado=b;}));
 assert.equal((await getDoc(sr(s.d,a))).exists(),false);
 await assertSucceeds(award(s.d,owner,s.g,s.m,a));
 const quiet=await finished(true);await closeVoting(quiet);
 await assertFails(award(quiet.d,quiet.owner,quiet.g,quiet.m,quiet.ids[1]));
});

test('conceder somente o selo em partida curta, sem XP',async()=>{
 const s=await finished(),[owner,a]=s.ids;
 await vote(db(owner),owner,s.g,s.m,a);await closeVoting(s);
 await assertFails(award(s.d,owner,s.g,s.m,a,stats=>{stats.xp.dri+=2;stats.xp.rit+=1;}));
 await assertSucceeds(award(s.d,owner,s.g,s.m,a));
 const stats=(await getDoc(sr(s.d,a))).data();
 assert.deepEqual([stats.xp,stats.versao],[initial().xp,1]);
});
