import {randomBytes,createHash} from 'node:crypto';
import {doc,getDoc,writeBatch,runTransaction,serverTimestamp,Timestamp} from 'firebase/firestore';
export const op=()=>randomBytes(24).toString('base64url');
export const hash=s=>createHash('sha256').update(s).digest('hex');
export const member=(p,role='jogador',inviteHash=null)=>({papel:role,ativo:true,nomeExibicao:p.apelido||p.nome,fotoUrl:'',posicaoNoGrupo:p.posicaoPreferida,notaHabilidade:3,tipo:'avulso',entrouEm:serverTimestamp(),inviteHash});
export async function profile(db,uid,position='ala') {
 await writeBatch(db).set(doc(db,'users/'+uid),{nome:'Pessoa '+uid,apelido:'',fotoUrl:'',posicaoPreferida:position,criadoEm:serverTimestamp(),atualizadoEm:serverTimestamp(),groupIds:[],ultimoGrupo:''}).commit();
}
export async function group(db,uid,id=hash(uid+op()).slice(0,32),operationId=op()) {
 const p=(await getDoc(doc(db,'users/'+uid))).data();const b=writeBatch(db);
 b.set(doc(db,'groups/'+id),{schemaVersion:2,ownerUid:uid,creationOperationId:operationId,nomeGrupo:'Pelada Spark',local:'Quadra fictícia',diaSemana:6,horarioPadrao:'19:00',fusoHorario:'America/Bahia',criadoEm:serverTimestamp()});
 b.set(doc(db,'groups/'+id+'/members/'+uid),member(p,'proprietario'));
 b.update(doc(db,'users/'+uid),{groupIds:[...p.groupIds,id],ultimoGrupo:id,atualizadoEm:serverTimestamp()});
 b.set(doc(db,'users/'+uid+'/operations/criarGrupo_'+operationId),{tipo:'criarGrupo',groupId:id,criadoEm:serverTimestamp()});await b.commit();return id;
}
export async function invite(db,uid,g) {
 const code=randomBytes(32).toString('base64url'),h=hash(code),state=doc(db,'groups/'+g+'/private/inviteState');
 await runTransaction(db,async tx=>{const old=(await tx.get(state)).data();if(old)tx.update(doc(db,'invites/'+old.tokenHash),{revogado:true});
 tx.set(doc(db,'invites/'+h),{groupId:g,criadoPorUid:uid,criadoEm:serverTimestamp(),revogado:false,usadoPorUid:null,usadoEm:null});tx.set(state,{tokenHash:h});});return h;
}
export async function join(db,uid,h) {
 return runTransaction(db,async tx=>{const i=(await tx.get(doc(db,'invites/'+h))).data();const p=(await tx.get(doc(db,'users/'+uid))).data();
 const ref=doc(db,'groups/'+i.groupId+'/members/'+uid),m=await tx.get(ref);if(m.exists()){if(!m.data().ativo)throw Error('inativo');return i.groupId;}
 tx.set(ref,member(p,'jogador',h));tx.update(doc(db,'users/'+uid),{groupIds:[...p.groupIds,i.groupId],ultimoGrupo:i.groupId,atualizadoEm:serverTimestamp()});
 tx.update(doc(db,'invites/'+h),{usadoPorUid:uid,usadoEm:serverTimestamp()});return i.groupId;});
}
export const codeAlphabet='23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
export const newCode=()=>Array.from(randomBytes(8),b=>codeAlphabet[b%32]).join('');
// Sem validade: o código do grupo não tem limite (null); o individual vale para uma entrada.
export const codeDoc=(uid,g,single=false)=>({tipo:'codigo',groupId:g,criadoPorUid:uid,criadoEm:serverTimestamp(),limiteUsos:single?1:null,usos:0,revogado:false});
export async function joinCode(db,uid,g,{single=false,code=newCode(),data,state}={}) {
 const h=hash(code),ref=doc(db,'groups/'+g+'/private/'+(single?'singleState':'codeState'));
 await runTransaction(db,async tx=>{const old=(await tx.get(ref)).data();if(old)tx.update(doc(db,'invites/'+old.tokenHash),{revogado:true});
 tx.set(doc(db,'invites/'+h),{...codeDoc(uid,g,single),...data});tx.set(ref,state??{tokenHash:h,codigo:code});});return {code,h};
}
// Repete como o app quando a regra nega por disputa do contador `usos`.
export async function joinWithCode(db,uid,h,{uses=1}={}) {
 for(let attempt=0;attempt<5;attempt++){let read;try {return await runTransaction(db,async tx=>{const i=(await tx.get(doc(db,'invites/'+h))).data();const p=(await tx.get(doc(db,'users/'+uid))).data();
 const ref=doc(db,'groups/'+i.groupId+'/members/'+uid),m=await tx.get(ref);if(m.exists()){if(!m.data().ativo)throw Error('inativo');return i.groupId;}
 read=i.usos;tx.set(ref,member(p,'jogador',h));tx.update(doc(db,'users/'+uid),{groupIds:[...p.groupIds,i.groupId],ultimoGrupo:i.groupId,atualizadoEm:serverTimestamp()});
 if(uses)tx.update(doc(db,'invites/'+h),{usos:i.usos+uses});return i.groupId;});}
 catch(e){if(e.code!=='permission-denied'||attempt===4||read===undefined)throw e;if((await getDoc(doc(db,'invites/'+h))).data().usos===read)throw e;}}
}
export function matchData(uid,id,total=1,keepers=0) {return {schemaVersion:2,dataHora:Timestamp.fromMillis(Date.now()+86400000),limiteJogadores:total,limiteGoleiros:keepers,status:'aberta',confirmadosLinha:0,confirmadosGoleiros:0,proximaOrdem:1,versaoElenco:0,linha:[],goleiros:[],esperaLinha:[],esperaGoleiros:[],inscricoes:{},ultimaOperacao:null,criadoEm:serverTimestamp(),criadoPorUid:uid,creationOperationId:id,atualizadoEm:serverTimestamp()};}
export async function match(db,uid,g,total=1,keepers=0,id=op()) {
 const m=hash(uid+g+id).slice(0,32),b=writeBatch(db);b.set(doc(db,'groups/'+g+'/matches/'+m),matchData(uid,id,total,keepers));
 b.set(doc(db,'users/'+uid+'/operations/criarPartida_'+id),{tipo:'criarPartida',groupId:g,matchId:m,criadoEm:serverTimestamp()});await b.commit();return m;
}
export function delta(d,uid,type,id,category,target) {
 const entries={...d.inscricoes},mine=entries[uid],c=category??mine?.categoriaVaga??'linha';
 const l={linha:[...d.linha],goleiros:[...d.goleiros],esperaLinha:[...d.esperaLinha],esperaGoleiros:[...d.esperaGoleiros]};
 const a=l[c==='linha'?'linha':'goleiros'],w=l[c==='linha'?'esperaLinha':'esperaGoleiros'],cap=c==='linha'?d.limiteJogadores-d.limiteGoleiros:d.limiteGoleiros;
 let next=d.proximaOrdem,promoted=null;
 if(type==='confirmarPresenca'&&!mine){entries[uid]={categoriaVaga:c,ordemEntrada:next++};(a.length<cap&&w.length===0?a:w).push(uid);}
 if(type==='cancelarPresenca'){if(a.includes(uid)){a.splice(a.indexOf(uid),1);if(w.length){promoted=w.shift();a.push(promoted);}}if(w.includes(uid))w.splice(w.indexOf(uid),1);delete entries[uid];}
 if(['promoverEspera','avancarFila'].includes(type)){promoted=w.shift();a.push(promoted);}
 if(type==='limparInativo'){for(const list of Object.values(l))if(list.includes(target))list.splice(list.indexOf(target),1);delete entries[target];}
 const operation={id,autorUid:uid,tipo:type,categoria:c,alvoUid:type==='limparInativo'?target:promoted};
 const version=d.versaoElenco+1,status=uid in entries?(l.linha.includes(uid)||l.goleiros.includes(uid)?'confirmado':'espera'):'cancelado';
 return {update:{...l,inscricoes:entries,proximaOrdem:next,versaoElenco:version,confirmadosLinha:l.linha.length,confirmadosGoleiros:l.goleiros.length,ultimaOperacao:operation,atualizadoEm:serverTimestamp()},receipt:{...operation,versaoElenco:version,status,criadoEm:serverTimestamp()}};
}
export async function change(db,uid,g,m,type='confirmarPresenca',id=op(),category,target,mutate) {
 const ref=doc(db,'groups/'+g+'/matches/'+m),r=doc(db,'groups/'+g+'/matches/'+m+'/operations/'+uid+'_'+id);
 for(let attempt=0;attempt<5;attempt++){let readVersion;try {return await runTransaction(db,async tx=>{const previous=await tx.get(r);if(previous.exists())return previous.data();const d=(await tx.get(ref)).data();readVersion=d.versaoElenco;const a=(await tx.get(doc(db,'groups/'+g+'/members/'+uid))).data();
 const x=delta(d,uid,type,id,category??d.inscricoes[uid]?.categoriaVaga??(a.posicaoNoGrupo==='goleiro'?'goleiro':'linha'),target);if(mutate)mutate(x,d);tx.update(ref,x.update);tx.set(r,x.receipt);return x.receipt;});}catch(e){if(e.code!=='permission-denied'||attempt===4||readVersion===undefined)throw e;const latest=(await getDoc(ref)).data();if(latest.versaoElenco===readVersion)throw e;}}
}
