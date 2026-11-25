import {doc,getDoc,writeBatch,runTransaction,serverTimestamp} from 'firebase/firestore';
import {op} from './spark-client.mjs';
export const initial=()=>({xp:{rit:40,fin:40,pas:40,dri:40,def:40,fis:40},partidas:0,gols:0,assistencias:0,defesas:0,vitorias:0,quedas:0,quedasVencidas:0,versao:0});
export const mr=(db,g,m)=>doc(db,'groups/'+g+'/matches/'+m);
export const dr=(db,g,m,id)=>doc(db,'groups/'+g+'/matches/'+m+'/lineups/'+id);
export const pr=(db,g,m,id,u)=>doc(db,'groups/'+g+'/matches/'+m+'/lineups/'+id+'/players/'+u);
export const lr=(db,g,m,id)=>doc(db,'groups/'+g+'/matches/'+m+'/liveOperations/'+id);
export const sr=(db,u)=>doc(db,'playerStats/'+u);
export const rr=(db,u,id)=>doc(db,'playerStats/'+u+'/results/'+id);
export const action=(type,uid,elapsed=0,extra={})=>({id:op(),tipo:type,tempoMs:elapsed,jogadorUid:null,time:null,golId:null,alvoId:null,anulado:false,assistenciaId:null,rodando:null,autorUid:uid,...extra});
const fields=s=>Object.fromEntries(Object.keys(initial()).map(k=>[k,s[k]??(k.startsWith('quedas')?0:s[k])]));
const overall=(a,p)=>{const w=p==='pivo'?[20,30,15,25,5,5]:p==='ala'?[25,15,25,25,5,5]:p==='fixo'?[10,5,20,5,35,25]:[10,2,15,3,50,20];return Math.round(['rit','fin','pas','dri','def','fis'].reduce((s,k,i)=>s+a[k]*w[i],0)/100);};
const value=x=>x<60?50+Math.floor(x/4):x<180?65+Math.floor((x-60)/8):x<340?80+Math.floor((x-180)/16):90+Math.floor((x-340)/32);
const attributes=c=>Object.fromEntries(Object.entries(c.xp).map(([k,x])=>[k,value(x)]));
export async function prepare(db,uid,g,m,teams,mutate,id=op(),options={}){
 const game=(await getDoc(mr(db,g,m))).data(),roster=[...game.linha,...game.goleiros];
 const meta={versaoElenco:game.versaoElenco,elenco:roster,preparados:[],timeA:[],timeB:[],forcaA:0,forcaB:0,goleirosA:0,goleirosB:0,ultimoUid:null,publicado:false,criadoPorUid:uid,criadoEm:serverTimestamp(),publicadoEm:null,...(options.quantidadeEquipes?{quantidadeEquipes:options.quantidadeEquipes}:{}),...(options.jogadoresPorTime?{jogadoresPorTime:options.jogadoresPorTime}:{})};
 await writeBatch(db).set(dr(db,g,m,id),meta).commit();
 const players=[];
 for(let i=0;i<roster.length;i++){
  const u=roster[i],member=(await getDoc(doc(db,'groups/'+g+'/members/'+u))).data(),stats=(await getDoc(sr(db,u))).data()??initial();
  const p={uid:u,nome:member.nomeExibicao,posicao:member.posicaoNoGrupo,atributos:attributes(stats),forcaManual:member.forcaSorteio??null,forca:member.forcaSorteio??overall(attributes(stats),member.posicaoNoGrupo),versaoCarta:stats.versao,time:teams?.[u]??(i%2?'B':'A'),gols:0,assistencias:0,defesas:0};
  if(mutate)mutate(p,i);
  const t=p.time;meta.preparados.push(u);if(t==='A'||t==='B'){meta[t==='A'?'timeA':'timeB'].push(u);meta[t==='A'?'forcaA':'forcaB']+=p.forca;meta[t==='A'?'goleirosA':'goleirosB']+=p.posicao==='goleiro'?1:0;}meta.ultimoUid=u;
  const b=writeBatch(db);b.set(pr(db,g,m,id,u),p);b.update(dr(db,g,m,id),{preparados:[...meta.preparados],timeA:[...meta.timeA],timeB:[...meta.timeB],forcaA:meta.forcaA,forcaB:meta.forcaB,goleirosA:meta.goleirosA,goleirosB:meta.goleirosB,ultimoUid:u});await b.commit();players.push(p);
 }
 const b=writeBatch(db);b.update(dr(db,g,m,id),{publicado:true,publicadoEm:serverTimestamp()});b.update(mr(db,g,m),{sorteioAtual:id,atualizadoEm:serverTimestamp()});await b.commit();return {id,players};
}
export const rotation=(k,criterio='saem_ambos')=>({criterio,quadra:['A','B'],desde:[1,1],fila:'CDEFGHIJ'.split('').slice(0,k-2),queda:1,placar:[0,0],inicioMs:0,base:0,vitorias:{},jogos:{},sofridos:{},campeao:null});
export function roundWinner(r,penalty){const [a,b]=r.placar;if(a>b)return 0;if(b>a)return 1;if(r.criterio==='penaltis')return r.quadra.indexOf(penalty);if(r.criterio==='menos_tempo'&&r.desde[0]!==r.desde[1])return r.desde[0]>r.desde[1]?0:1;return -1;}
export function nextRound(r,o,size){
 const w=roundWinner(r,o.time),q=r.quadra,s=r.placar,n=structuredClone(r);n.queda++;n.placar=[0,0];n.inicioMs=o.tempoMs;n.base=size;n.campeao=null;
 if(w>=0){n.quadra=[q[w],r.fila[0]];n.desde=[r.desde[w],r.queda+1];n.fila=[...r.fila.slice(1),q[1-w]];if(s[0]!==s[1]||r.criterio==='penaltis')n.vitorias={...r.vitorias,[q[w]]:(r.vitorias[q[w]]??0)+1};}
 else{const line=[...r.fila,...q];n.quadra=line.slice(0,2);n.desde=[r.queda+1,r.queda+1];n.fila=line.slice(2);}
 n.jogos={...r.jogos,[q[0]]:(r.jogos[q[0]]??0)+1,[q[1]]:(r.jogos[q[1]]??0)+1};n.sofridos={...r.sofridos,[q[0]]:(r.sofridos[q[0]]??0)+s[1],[q[1]]:(r.sofridos[q[1]]??0)+s[0]};return n;
}
export function champion(v){const e=Object.entries(v),max=Math.max(0,...e.map(x=>x[1])),top=e.filter(x=>x[1]===max);return max>0&&top.length===1?top[0][0]:null;}
export async function start(db,uid,g,m,id=op(),mutate,rodizio){
 const j={mesarioUid:uid,iniciadaEm:serverTimestamp(),relogioEm:serverTimestamp(),rodando:true,tempoMs:0,versao:0,placarA:0,placarB:0,eventosAtivos:[],eventosTotal:0,ultimaOperacao:id,finalizadaEm:null,evoluidos:{},ultimoEvoluido:null,...(rodizio?{rodizio}:{})};
 const o=action('iniciar',uid,0,{id,rodando:true,versao:0,criadoEm:serverTimestamp()});if(mutate)mutate(j,o);
 const b=writeBatch(db);b.update(mr(db,g,m),{status:'em_andamento',jogo:j,atualizadoEm:serverTimestamp()});b.set(lr(db,g,m,id),o);await b.commit();return id;
}
export async function operate(db,uid,g,m,o,mutate){
 for(let attempt=0;attempt<5;attempt++) {let version;try{return await runTransaction(db,async tx=>{
  const existing=await tx.get(lr(db,g,m,o.id));if(existing.exists())return existing.data();
  const game=(await tx.get(mr(db,g,m))).data(),j={...game.jogo,eventosAtivos:[...game.jogo.eventosAtivos],...(game.jogo.rodizio?{rodizio:structuredClone(game.jogo.rodizio)}:{})};version=j.versao;
  let effective=o,original=null,target=null,goal=null,goalRef=null,player=null,playerRef=null;
  if(o.tipo==='anular'){target=lr(db,g,m,o.alvoId);original=(await tx.get(target)).data();effective=original;}
  const event=['gol','assistencia','defesa'].includes(effective.tipo),undo=o.tipo==='anular';
  if(event){playerRef=pr(db,g,m,game.sorteioAtual,effective.jogadorUid);player=(await tx.get(playerRef)).data();if(effective.tipo==='assistencia'){goalRef=lr(db,g,m,effective.golId);goal=(await tx.get(goalRef)).data();}}
  const updates=[];
  if(['substituicao','saida'].includes(o.tipo))updates.push([pr(db,g,m,game.sorteioAtual,o.jogadorUid),o.tipo==='saida'?{saiu:true}:{time:o.time}]);
  if(o.tipo==='queda'&&j.rodizio)j.rodizio=nextRound(j.rodizio,o,j.eventosAtivos.length);
  if(o.tipo==='finalizar'&&j.rodizio)j.rodizio.campeao=champion(j.rodizio.vitorias);
  if(event){const sign=undo?-1:1,field=effective.tipo==='gol'?'gols':effective.tipo==='assistencia'?'assistencias':'defesas';updates.push([playerRef,{[field]:player[field]+sign}]);if(effective.tipo==='gol'&&(effective.time==='A'||effective.time==='B'))j[effective.time==='A'?'placarA':'placarB']+=sign;if(effective.tipo==='gol'&&j.rodizio){const i=j.rodizio.quadra.indexOf(effective.time);if(i>=0)j.rodizio.placar[i]+=sign;}if(goal)updates.push([goalRef,{assistenciaId:undo?null:o.id}]);if(undo){updates.push([target,{anulado:true}]);j.eventosAtivos=j.eventosAtivos.filter(x=>x!==o.alvoId);}else j.eventosAtivos.push(o.id);j.eventosTotal++;}
  if(['relogio','finalizar'].includes(o.tipo)){j.tempoMs=o.tempoMs;j.rodando=o.rodando;j.relogioEm=serverTimestamp();}
  if(o.tipo==='finalizar')j.finalizadaEm=serverTimestamp();j.versao++;j.ultimaOperacao=o.id;
  const receipt={...o,versao:j.versao,criadoEm:serverTimestamp()};
  const change={jogo:j,atualizadoEm:serverTimestamp(),...(o.tipo==='finalizar'?{status:'finalizada'}:{})};if(mutate)mutate(change,receipt,updates);
  for(const [ref,value] of updates)tx.update(ref,value);tx.update(mr(db,g,m),change);tx.set(lr(db,g,m,o.id),receipt);return receipt;
 });}catch(e){if(e.code!=='permission-denied'||attempt===4||version===undefined)throw e;if((await getDoc(mr(db,g,m))).data().jogo.versao===version)throw e;}}
}
export const cost=v=>v<65?4:v<80?8:v<90?16:32;
export function evolution(before,p,j){
 const r=j.rodizio,conceded=r?(r.sofridos[p.time]??0)+(r.quadra[0]===p.time?r.placar[1]:r.quadra[1]===p.time?r.placar[0]:0):0;
 const result=structuredClone(before),eligible=j.tempoMs>=600000,k=p.posicao==='goleiro',won=r?r.campeao===p.time:p.time==='A'?j.placarA>j.placarB:(p.time==='B'?j.placarB>j.placarA:false),clean=r?(r.jogos[p.time]??0)>0&&conceded===0:(p.time==='A'?j.placarB:(p.time==='B'?j.placarA:0))===0;
 // Com rodízio cada queda vencida conta como vitória no XP e o teto sobe 1 a cada 2 quedas jogadas, até 8.
 const played=r?(r.jogos[p.time]??0):0,roundWins=r?(r.vitorias[p.time]??0):0,w=r?roundWins:(won?1:0),cap=r?Math.min(8,4+Math.floor(played/2)):4;
 const xp=eligible?{rit:k?Math.floor(p.defesas/2):w,fin:p.gols*(k?1:2),pas:p.assistencias*(k?1:2),dri:k?0:p.gols,def:Math.floor(p.defesas/2)*(k?2:1)+(clean?(k?3:1):0)+(k?w:0),fis:1+w}:{rit:0,fin:0,pas:0,dri:0,def:0,fis:0};
 for(const key of Object.keys(xp)) result.xp[key]=Math.min(628,before.xp[key]+Math.min(cap,xp[key]));
 result.partidas++;result.gols+=p.gols;result.assistencias+=p.assistencias;result.defesas+=p.defesas;if(won)result.vitorias++;result.quedas+=played;result.quedasVencidas+=roundWins;result.versao++;return result;
}
export async function apply(db,actor,g,m,u,mutate){
 const proofId=op();return runTransaction(db,async tx=>{const game=(await tx.get(mr(db,g,m))).data(),oldId=game.jogo.evoluidos[u];if(oldId)return(await tx.get(rr(db,u,oldId))).data();const p=(await tx.get(pr(db,g,m,game.sorteioAtual,u))).data(),before=fields((await tx.get(sr(db,u))).data()??initial()),after=evolution(before,p,game.jogo);const receipt={groupId:g,matchId:m,uid:u,antes:before,depois:after,aplicadaPorUid:actor,criadoEm:serverTimestamp()},stats={...after,ultimaAplicacao:proofId,atualizadoEm:serverTimestamp()},update={jogo:{...game.jogo,evoluidos:{...game.jogo.evoluidos,[u]:proofId},ultimoEvoluido:u},atualizadoEm:serverTimestamp()};if(mutate)mutate(stats,receipt,update);tx.set(sr(db,u),stats);tx.set(rr(db,u,proofId),receipt);tx.update(mr(db,g,m),update);return receipt;});
}
