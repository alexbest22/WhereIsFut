import {before,after,test} from 'node:test';import assert from 'node:assert/strict';import {readFileSync} from 'node:fs';
import {initializeTestEnvironment,assertSucceeds,assertFails} from '@firebase/rules-unit-testing';
import {doc,getDoc,getDocs,setDoc,collection,query,orderBy,writeBatch,updateDoc,deleteDoc,serverTimestamp,Timestamp} from 'firebase/firestore';
import {profile,group,invite,join,match,change,op} from '../support/spark-client.mjs';
import {prepare,start,operate,action,mr,pr,sr,apply,rotation,roundWinner} from '../support/live-client.mjs';
let env;const db=u=>u?env.authenticatedContext(u,{email_verified:true}).firestore():env.unauthenticatedContext().firestore();
const endpoint=(process.env.FIRESTORE_EMULATOR_HOST||'127.0.0.1:8080').split(':'),projectId=process.env.FIREBASE_EMULATOR_PROJECT_ID||'demo-whereisfut';
if(endpoint.length!==2||endpoint[0]!=='127.0.0.1'||!Number.isInteger(Number(endpoint[1]))||Number(endpoint[1])<1||Number(endpoint[1])>65535||!projectId.startsWith('demo-'))throw Error('Use somente emuladores locais em projeto demo.');
before(async()=>{env=await initializeTestEnvironment({projectId,firestore:{host:endpoint[0],port:Number(endpoint[1]),rules:readFileSync('firestore.rules','utf8')}});});after(async()=>env?.cleanup());

async function scenario(){const owner='rodizio-'+op(),ids=[owner,...Array.from({length:5},()=> 'atleta-'+op())];for(let i=0;i<ids.length;i++)await profile(db(ids[i]),ids[i],i>=4?'goleiro':'ala');const g=await group(db(owner),owner);for(const u of ids.slice(1))await join(db(u),u,await invite(db(owner),owner,g));const m=await match(db(owner),owner,g,6,2);for(const u of ids)await change(db(u),u,g,m);return{owner,ids,g,m,d:db(owner)};}
// A: ids0 + goleiro ids4; B: ids1 + goleiro ids5; C: ids2 + ids3.
async function rotating(criterio='saem_ambos'){
 const s=await scenario(),[o,b,c1,c2,k1,k2]=s.ids,map={[o]:'A',[k1]:'A',[b]:'B',[k2]:'B',[c1]:'C',[c2]:'C'};
 s.draw=await prepare(s.d,s.owner,s.g,s.m,map,null,op(),{quantidadeEquipes:3});
 await start(s.d,s.owner,s.g,s.m,op(),null,rotation(3,criterio));
 s.team=t=>s.draw.players.filter(p=>p.time===t);return s;
}
const game=async s=>(await getDoc(mr(s.d,s.g,s.m))).data().jogo;
const goal=(s,p,extra={})=>action('gol',s.owner,0,{jogadorUid:p.uid,time:p.time,...extra});
async function endRound(s,penalty,mutate){const r=(await game(s)).rodizio,w=roundWinner(r,penalty);return operate(s.d,s.owner,s.g,s.m,action('queda',s.owner,0,{time:w>=0?r.quadra[w]:null}),mutate);}
async function longGame(s){await env.withSecurityRulesDisabled(async c=>updateDoc(mr(c.firestore(),s.g,s.m),{'jogo.iniciadaEm':Timestamp.fromMillis(Date.now()-1200000)}));await operate(s.d,s.owner,s.g,s.m,action('relogio',s.owner,600000,{rodando:true}));}

test('iniciar rodízio somente com três ou mais equipes e fila na ordem do sorteio',async()=>{
 const two=await scenario();await prepare(two.d,two.owner,two.g,two.m);
 await assertFails(start(two.d,two.owner,two.g,two.m,op(),null,rotation(3)));
 const s=await scenario(),map={[s.ids[0]]:'A',[s.ids[4]]:'A',[s.ids[1]]:'B',[s.ids[5]]:'B',[s.ids[2]]:'C',[s.ids[3]]:'C'};
 await prepare(s.d,s.owner,s.g,s.m,map,null,op(),{quantidadeEquipes:3});
 for(const bad of [{...rotation(3),fila:['D']},{...rotation(3),quadra:['A','C'],fila:['B']},{...rotation(3),criterio:'sorteio'},{...rotation(3),vitorias:{A:1}},{...rotation(3),extra:1}])
  await assertFails(start(s.d,s.owner,s.g,s.m,op(),null,bad));
 await assertSucceeds(start(s.d,s.owner,s.g,s.m,op(),null,rotation(3,'penaltis')));
 assert.deepEqual((await game(s)).rodizio.fila,['C']);
});

test('quem ganha fica: placar da queda, fila, vitórias e campeão do dia',async()=>{
 const s=await rotating(),[a]=s.team('A'),[b]=s.team('B'),[c]=s.team('C');
 await assertFails(operate(s.d,s.owner,s.g,s.m,goal(s,c)));
 await operate(s.d,s.owner,s.g,s.m,goal(s,a));
 assert.deepEqual((await game(s)).rodizio.placar,[1,0]);
 await assertFails(operate(s.d,s.owner,s.g,s.m,action('queda',s.owner,0,{time:'B'})));
 await assertFails(operate(db(s.ids[1]),s.ids[1],s.g,s.m,action('queda',s.ids[1],0,{time:'A'})));
 await endRound(s);
 let r=(await game(s)).rodizio;
 assert.deepEqual([r.quadra,r.fila,r.queda,r.placar,r.vitorias,r.jogos,r.sofridos,r.desde],[['A','C'],['B'],2,[0,0],{A:1},{A:1,B:1},{A:0,B:1},[1,2]]);
 await operate(s.d,s.owner,s.g,s.m,goal(s,c));
 await assertFails(operate(s.d,s.owner,s.g,s.m,goal(s,b)));
 await operate(s.d,s.owner,s.g,s.m,goal(s,a));
 await endRound(s);
 r=(await game(s)).rodizio;
 assert.deepEqual([r.quadra,r.fila,r.vitorias,r.desde],[['B','A'],['C'],{A:1},[3,3]]);
 await operate(s.d,s.owner,s.g,s.m,goal(s,b));
 for(const campeao of ['B',null])await assertFails(operate(s.d,s.owner,s.g,s.m,action('finalizar',s.owner,0,{rodando:false}),u=>{u.jogo.rodizio.campeao=campeao;}));
 await longGame(s);await operate(s.d,s.owner,s.g,s.m,action('finalizar',s.owner,600000,{rodando:false}));
 assert.equal((await game(s)).rodizio.campeao,'A');
 for(const p of s.draw.players)await apply(s.d,s.owner,s.g,s.m,p.uid);
 // Quedas encerradas: A jogou a 1ª e a 2ª (venceu a 1ª), B a 1ª, C a 2ª; a 3ª, em andamento, não conta.
 const rounds={A:[2,1],B:[1,0],C:[1,0]};
 for(const p of s.draw.players){const stats=(await getDoc(sr(s.d,p.uid))).data();assert.equal(stats.vitorias,p.time==='A'?1:0);assert.equal(stats.partidas,1);assert.deepEqual([stats.quedas,stats.quedasVencidas],rounds[p.time]);}
 const keeperA=s.team('A').find(p=>p.posicao==='goleiro'),keeperB=s.team('B').find(p=>p.posicao==='goleiro');
 // A sofreu gol na segunda queda e na queda em andamento: só o bônus de campeão (+1 DEF).
 assert.equal((await getDoc(sr(s.d,keeperA.uid))).data().xp.def,40+1);
 assert.equal((await getDoc(sr(s.d,keeperB.uid))).data().xp.def,40);
});

test('negar placar de queda adulterado, desfazer lance de queda encerrada e assistência antiga',async()=>{
 const s=await rotating(),[a1,a2]=s.team('A'),[c]=s.team('C');
 await assertFails(operate(s.d,s.owner,s.g,s.m,goal(s,a1),u=>{u.jogo.rodizio.placar=[2,0];}));
 await assertFails(operate(s.d,s.owner,s.g,s.m,goal(s,a1),u=>{u.jogo.rodizio.vitorias={A:5};}));
 const first=goal(s,a1);await operate(s.d,s.owner,s.g,s.m,first);
 await assertFails(endRound(s,null,u=>{u.jogo.rodizio.fila=['C'];}));
 await assertFails(endRound(s,null,u=>{u.jogo.rodizio.vitorias={A:2};}));
 await assertFails(endRound(s,null,u=>{u.jogo.rodizio.base=0;}));
 await endRound(s);
 await assertFails(operate(s.d,s.owner,s.g,s.m,action('anular',s.owner,0,{alvoId:first.id})));
 await assertFails(operate(s.d,s.owner,s.g,s.m,action('assistencia',s.owner,0,{jogadorUid:a2.uid,time:'A',golId:first.id})));
 const second=goal(s,c),c2=s.team('C')[1];await operate(s.d,s.owner,s.g,s.m,second);
 const assist=action('assistencia',s.owner,0,{jogadorUid:c2.uid,time:'C',golId:second.id});
 await assertSucceeds(operate(s.d,s.owner,s.g,s.m,assist));
 await assertSucceeds(operate(s.d,s.owner,s.g,s.m,action('anular',s.owner,0,{alvoId:assist.id})));
 await assertSucceeds(operate(s.d,s.owner,s.g,s.m,action('anular',s.owner,0,{alvoId:second.id})));
 assert.deepEqual((await game(s)).rodizio.placar,[0,0]);
});

test('aplicar critérios de empate: saem ambos, menos tempo e pênaltis',async()=>{
 const both=await rotating('saem_ambos');await endRound(both);
 assert.deepEqual((await game(both)).rodizio.quadra,['C','A']);
 const time=await rotating('menos_tempo');
 await endRound(time);
 assert.deepEqual((await game(time)).rodizio.quadra,['C','A']);
 const [a]=time.team('A');await operate(time.d,time.owner,time.g,time.m,goal(time,a));await endRound(time);
 let r=(await game(time)).rodizio;assert.deepEqual([r.quadra,r.desde],[['A','B'],[2,3]]);
 await assertFails(operate(time.d,time.owner,time.g,time.m,action('queda',time.owner,0,{time:null})));
 await operate(time.d,time.owner,time.g,time.m,action('queda',time.owner,0,{time:'B'}));
 // B fica pelo critério de menos tempo, sem somar vitória.
 r=(await game(time)).rodizio;assert.deepEqual([r.quadra,r.fila,r.vitorias],[['B','C'],['A'],{A:1}]);
 const pen=await rotating('penaltis');
 await assertFails(operate(pen.d,pen.owner,pen.g,pen.m,action('queda',pen.owner,0,{time:null})));
 await assertFails(operate(pen.d,pen.owner,pen.g,pen.m,action('queda',pen.owner,0,{time:'C'})));
 await endRound(pen,'B');
 r=(await game(pen)).rodizio;assert.deepEqual([r.quadra,r.fila,r.vitorias],[['B','C'],['A'],{B:1}]);
 await longGame(pen);await operate(pen.d,pen.owner,pen.g,pen.m,action('finalizar',pen.owner,600000,{rodando:false}));
 const keeper=t=>pen.team(t).find(p=>p.posicao==='goleiro');
 for(const t of ['A','B'])await apply(pen.d,pen.owner,pen.g,pen.m,keeper(t).uid);
 // 0 × 0 nas quedas encerradas: zero gols sofridos para A e B; B campeão nos pênaltis.
 assert.equal((await getDoc(sr(pen.d,keeper('A').uid))).data().xp.def,43);
 const champ=(await getDoc(sr(pen.d,keeper('B').uid))).data();assert.deepEqual([champ.xp.def,champ.vitorias],[44,1]);
});

test('substituir jogador e registrar saída sem perder lances',async()=>{
 const s=await rotating(),[a]=s.team('A'),[b]=s.team('B'),[c]=s.team('C');
 const g1=goal(s,a);await operate(s.d,s.owner,s.g,s.m,g1);
 await assertFails(operate(s.d,s.owner,s.g,s.m,action('substituicao',s.owner,0,{jogadorUid:a.uid,time:'D'})));
 await assertFails(operate(s.d,s.owner,s.g,s.m,action('substituicao',s.owner,0,{jogadorUid:a.uid,time:'A'})));
 await assertFails(operate(db(s.ids[1]),s.ids[1],s.g,s.m,action('substituicao',s.ids[1],0,{jogadorUid:a.uid,time:'B'})));
 await assertFails(updateDoc(pr(s.d,s.g,s.m,s.draw.id,a.uid),{time:'B'}));
 await assertFails(operate(s.d,s.owner,s.g,s.m,action('substituicao',s.owner,0,{jogadorUid:a.uid,time:'B'}),(u,r,updates)=>{updates[0][1].gols=0;}));
 await operate(s.d,s.owner,s.g,s.m,action('substituicao',s.owner,0,{jogadorUid:a.uid,time:'B'}));
 let player=(await getDoc(pr(s.d,s.g,s.m,s.draw.id,a.uid))).data();assert.deepEqual([player.time,player.gols],['B',1]);
 await assertFails(operate(s.d,s.owner,s.g,s.m,goal(s,a)));
 await operate(s.d,s.owner,s.g,s.m,goal(s,{uid:a.uid,time:'B'}));
 assert.deepEqual((await game(s)).rodizio.placar,[1,1]);
 await operate(s.d,s.owner,s.g,s.m,action('anular',s.owner,0,{alvoId:(await game(s)).eventosAtivos.at(-1)}));
 await operate(s.d,s.owner,s.g,s.m,action('anular',s.owner,0,{alvoId:g1.id}));
 await operate(s.d,s.owner,s.g,s.m,goal(s,b));
 await operate(s.d,s.owner,s.g,s.m,action('saida',s.owner,0,{jogadorUid:b.uid}));
 await assertFails(operate(s.d,s.owner,s.g,s.m,goal(s,b)));
 await assertFails(operate(s.d,s.owner,s.g,s.m,action('substituicao',s.owner,0,{jogadorUid:b.uid,time:'C'})));
 await assertFails(operate(s.d,s.owner,s.g,s.m,action('saida',s.owner,0,{jogadorUid:c.uid,time:'C'})));
 player=(await getDoc(pr(s.d,s.g,s.m,s.draw.id,b.uid))).data();assert.deepEqual([player.saiu,player.gols,player.time],[true,1,'B']);
 await operate(s.d,s.owner,s.g,s.m,action('finalizar',s.owner,0,{rodando:false}));
 await apply(s.d,s.owner,s.g,s.m,b.uid);assert.equal((await getDoc(sr(s.d,b.uid))).data().gols,1);
});

test('permitir substituição também em partida de dois times sem rodízio',async()=>{
 const s=await scenario();const draw=await prepare(s.d,s.owner,s.g,s.m);await start(s.d,s.owner,s.g,s.m);
 const p=draw.players.find(x=>x.time==='A');
 await assertFails(operate(s.d,s.owner,s.g,s.m,action('queda',s.owner,0,{time:'A'})));
 await assertFails(operate(s.d,s.owner,s.g,s.m,action('substituicao',s.owner,0,{jogadorUid:p.uid,time:'C'})));
 await operate(s.d,s.owner,s.g,s.m,action('substituicao',s.owner,0,{jogadorUid:p.uid,time:'B'}));
 await operate(s.d,s.owner,s.g,s.m,action('gol',s.owner,0,{jogadorUid:p.uid,time:'B'}));
 assert.equal((await getDoc(mr(s.d,s.g,s.m))).data().jogo.placarB,1);
});

async function seasonGroup(){
 const owner='temporada-'+op(),admin='adm-'+op(),player='jog-'+op();
 for(const u of [owner,admin,player])await profile(db(u),u,'ala');
 const g=await group(db(owner),owner);for(const u of [admin,player])await join(db(u),u,await invite(db(owner),owner,g));
 await env.withSecurityRulesDisabled(async c=>updateDoc(doc(c.firestore(),'groups/'+g+'/members/'+admin),{papel:'administrador'}));
 return {owner,admin,player,g};
}
const seasonState=(d,g)=>doc(d,'groups/'+g+'/seasonState/current');
const seasonDoc=(d,g,n)=>doc(d,'groups/'+g+'/seasons/'+n);
async function closeSeason(d,uid,g,mutate){
 const state=(await getDoc(seasonState(d,g))).data(),n=state?.numero??1,inicio=state?.inicio??(await getDoc(doc(d,'groups/'+g))).data().criadoEm;
 const record={numero:n,nome:'Temporada '+n,inicio,fim:serverTimestamp(),encerradaPorUid:uid,partidas:3,destaques:{artilheiro:{uid,nome:'Artilheiro',valor:5},garcom:null,paredao:null,vitorias:{uid,nome:'Vencedor',valor:2}}};
 const next={numero:n+1,inicio:serverTimestamp(),encerradaPorUid:uid};if(mutate)mutate(record,next);
 const b=writeBatch(d);b.set(seasonDoc(d,g,String(record.numero)),record);b.set(seasonState(d,g),next);await b.commit();return n;
}

test('encerrar temporada salvando Hall da Fama imutável e reiniciar o ciclo',async()=>{
 const s=await seasonGroup(),d=db(s.admin);
 await assertFails(closeSeason(db(s.player),s.player,s.g));
 await assertFails(closeSeason(env.authenticatedContext(s.admin,{email_verified:false}).firestore(),s.admin,s.g));
 await assertFails(closeSeason(db('externo-'+op()),'externo',s.g));
 for(const mutate of [r=>{r.numero=2;},r=>{r.inicio=Timestamp.fromMillis(Date.now()-60000);},r=>{r.encerradaPorUid=s.owner;},r=>{r.destaques.artilheiro.uid='fora-'+op();},r=>{r.destaques.extra=null;},r=>{r.nome='';},(r,n)=>{n.numero=3;},(r,n)=>{n.inicio=Timestamp.fromMillis(Date.now()-60000);}])
  await assertFails(closeSeason(d,s.admin,s.g,mutate));
 await assertFails(writeBatch(d).set(seasonState(d,s.g),{numero:2,inicio:serverTimestamp(),encerradaPorUid:s.admin}).commit());
 assert.equal(await closeSeason(d,s.admin,s.g),1);
 const state=(await getDoc(seasonState(db(s.player),s.g))).data();assert.equal(state.numero,2);
 const first=(await getDoc(seasonDoc(db(s.player),s.g,'1'))).data();assert.equal(first.destaques.artilheiro.valor,5);
 await assertFails(updateDoc(seasonDoc(d,s.g,'1'),{nome:'Outra'}));await assertFails(deleteDoc(seasonDoc(d,s.g,'1')));
 await assertFails(closeSeason(d,s.admin,s.g,r=>{r.numero=1;}));
 assert.equal(await closeSeason(db(s.owner),s.owner,s.g,r=>{r.destaques.vitorias=null;}),2);
 const second=(await getDoc(seasonDoc(d,s.g,'2'))).data();assert.deepEqual(second.inicio,state.inicio);
 const hall=await getDocs(query(collection(db(s.player),'groups/'+s.g+'/seasons'),orderBy('numero','desc')));assert.deepEqual(hall.docs.map(x=>x.id),['2','1']);
 await assertFails(getDocs(collection(db('externo-'+op()),'groups/'+s.g+'/seasons')));
});

test('quedas vencidas contam no XP e o teto sobe com as quedas jogadas',async()=>{
 const s=await rotating(),[a,keeperA]=[s.team('A').find(p=>p.posicao!=='goleiro'),s.team('A').find(p=>p.posicao==='goleiro')];
 // A vence quatro quedas seguidas (contra B, C, B e C): 4 quedas jogadas, teto 4 + 2 = 6.
 for(let i=0;i<4;i++){await operate(s.d,s.owner,s.g,s.m,goal(s,a));await endRound(s);}
 const r=(await game(s)).rodizio;assert.deepEqual([r.jogos.A,r.vitorias.A],[4,4]);
 await longGame(s);await operate(s.d,s.owner,s.g,s.m,action('finalizar',s.owner,600000,{rodando:false}));
 const strip=c=>{delete c.quedas;delete c.quedasVencidas;return c;};
 // Fórmula anterior (vitória só do campeão, teto 4) e recibo sem quedas são recusados no rodízio.
 await assertFails(apply(s.d,s.owner,s.g,s.m,a.uid,(stats,receipt)=>{for(const c of [stats,receipt.depois]){c.xp.fin=44;c.xp.rit=41;c.xp.fis=42;}}));
 await assertFails(apply(s.d,s.owner,s.g,s.m,a.uid,(stats,receipt)=>{strip(stats);strip(receipt.antes);strip(receipt.depois);}));
 // Quedas infladas ou com tipo trocado também são recusadas.
 for(const tamper of [c=>{c.quedas+=1;},c=>{c.quedasVencidas+=1;},c=>{c.quedas=String(c.quedas);}])
  await assertFails(apply(s.d,s.owner,s.g,s.m,a.uid,(stats,receipt)=>{tamper(stats);tamper(receipt.depois);}));
 await assertSucceeds(apply(s.d,s.owner,s.g,s.m,a.uid));
 const stats=(await getDoc(sr(s.d,a.uid))).data();
 // 4 gols: FIN 8 limitado a 6 (antes era 4); RIT 4 vitórias; FIS 1 + 4; DRI 4.
 assert.deepEqual(stats.xp,{rit:44,fin:46,pas:40,dri:44,def:41,fis:45});
 assert.deepEqual([stats.vitorias,stats.quedas,stats.quedasVencidas],[1,4,4]);
 await assertSucceeds(apply(s.d,s.owner,s.g,s.m,keeperA.uid));
 // Goleiro sem gols sofridos: 3 + 4 vitórias = 7, limitado a 6.
 assert.equal((await getDoc(sr(s.d,keeperA.uid))).data().xp.def,46);
});

test('aceitar recibo no formato anterior às quedas em partida sem rodízio',async()=>{
 const s=await scenario();s.draw=await prepare(s.d,s.owner,s.g,s.m);await start(s.d,s.owner,s.g,s.m);
 await longGame(s);await operate(s.d,s.owner,s.g,s.m,action('finalizar',s.owner,600000,{rodando:false}));
 const strip=c=>{delete c.quedas;delete c.quedasVencidas;return c;};
 const [p,q]=s.draw.players;
 // Sem rodízio não há quedas a somar; carta nova também não nasce com quedas.
 await assertFails(apply(s.d,s.owner,s.g,s.m,q.uid,stats=>{stats.quedas=2;}));
 const fresh='novo-'+op();await profile(db(fresh),fresh,'ala');
 await assertFails(setDoc(sr(db(fresh),fresh),{xp:{rit:40,fin:40,pas:40,dri:40,def:40,fis:40},partidas:0,gols:0,assistencias:0,defesas:0,vitorias:0,quedas:5,quedasVencidas:0,versao:0,ultimaAplicacao:null,atualizadoEm:serverTimestamp()}));
 await assertSucceeds(apply(s.d,s.owner,s.g,s.m,p.uid,(stats,receipt)=>{strip(stats);strip(receipt.antes);strip(receipt.depois);}));
 await assertSucceeds(apply(s.d,s.owner,s.g,s.m,q.uid));
 const stats=(await getDoc(sr(s.d,q.uid))).data();assert.deepEqual([stats.quedas,stats.quedasVencidas],[0,0]);
});
