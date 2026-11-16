import {createHash} from 'node:crypto';
import {getFirestore, FieldValue, Timestamp} from 'firebase-admin/firestore';
import {HttpsError} from 'firebase-functions/v2/https';
import {authenticatedCall, object, id, requireMember} from './security.js';

const hash = value => createHash('sha256').update(value).digest('hex');
const activeStatuses = ['confirmado','espera'];
const categories = ['linha','goleiro'];
const maxAttendance = 200;
function invalidState() { return new HttpsError('failed-precondition','A configuração da partida precisa ser revisada por um responsável.'); }
function category(member) {
  if (!['goleiro','fixo','ala','pivo'].includes(member.posicaoNoGrupo)) throw invalidState();
  return member.posicaoNoGrupo === 'goleiro' ? 'goleiro' : 'linha';
}
function capacity(record) {
  if (!Number.isInteger(record.limiteJogadores) || record.limiteJogadores < 1 || record.limiteJogadores > 100
    || !Number.isInteger(record.limiteGoleiros) || record.limiteGoleiros < 0 || record.limiteGoleiros > record.limiteJogadores) throw invalidState();
  return {linha:record.limiteJogadores - record.limiteGoleiros, goleiro:record.limiteGoleiros};
}
function replay(receipt, uid, type, requestHash) {
  const data = receipt.data();
  if (data.autorUid !== uid || data.tipo !== type || data.requestHash !== requestHash) {
    throw new HttpsError('already-exists','Esta tentativa já foi usada com outros dados.');
  }
  return data.resultado;
}
function saveReceipt(transaction, ref, uid, type, requestHash, result) {
  transaction.create(ref,{autorUid:uid,tipo:type,requestHash,resultado:result,criadoEm:FieldValue.serverTimestamp()});
}

export const criarPartida = authenticatedCall(async (uid, payload) => {
  const data = object(payload,['groupId','operationId','dataHoraMillis','limiteJogadores','limiteGoleiros']);
  const groupId = id(data.groupId), operationId = id(data.operationId);
  try { capacity(data); } catch { throw new HttpsError('invalid-argument','Use de 1 a 100 vagas e uma reserva de goleiros entre zero e o total.'); }
  if (!Number.isSafeInteger(data.dataHoraMillis)) throw new HttpsError('invalid-argument','Data e hora inválidas.');
  const input = {groupId,dataHoraMillis:data.dataHoraMillis,limiteJogadores:data.limiteJogadores,limiteGoleiros:data.limiteGoleiros};
  const requestHash = hash(JSON.stringify(input));
  const db = getFirestore();
  const group = db.doc('groups/' + groupId);
  const match = group.collection('matches').doc(hash(uid + ':' + groupId + ':' + operationId).slice(0,32));
  const receipt = db.doc('users/' + uid + '/operations/criarPartida_' + operationId);
  return db.runTransaction(async transaction => {
    requireMember(await transaction.get(group.collection('members').doc(uid)),true);
    if (!(await transaction.get(group)).exists) throw new HttpsError('not-found','Grupo não encontrado.');
    const previous = await transaction.get(receipt);
    if (previous.exists) return replay(previous,uid,'criarPartida',requestHash);
    const now = Date.now();
    if (data.dataHoraMillis <= now || data.dataHoraMillis > now + 365 * 24 * 60 * 60 * 1000) {
      throw new HttpsError('invalid-argument','Escolha uma data futura dentro dos próximos 365 dias.');
    }
    const result = {matchId:match.id};
    transaction.create(match,{dataHora:Timestamp.fromMillis(data.dataHoraMillis),limiteJogadores:data.limiteJogadores,
      limiteGoleiros:data.limiteGoleiros,status:'aberta',confirmadosLinha:0,confirmadosGoleiros:0,proximaOrdem:1,
      versaoElenco:0,timesSorteados:null,responsavelSumulaUid:null,sessaoSumulaId:null,versaoSumula:0,
      criadoEm:FieldValue.serverTimestamp(),criadoPorUid:uid});
    saveReceipt(transaction,receipt,uid,'criarPartida',requestHash,result);
    transaction.create(group.collection('audit').doc('partida_' + match.id),{autorUid:uid,acao:'criar_partida',matchId:match.id,criadoEm:FieldValue.serverTimestamp()});
    return result;
  });
});

function attendanceOperation(type) {
  return authenticatedCall(async (uid, payload) => {
    const data = object(payload,type === 'promoverEspera' ? ['groupId','matchId','operationId','categoria'] : ['groupId','matchId','operationId']);
    const groupId = id(data.groupId), matchId = id(data.matchId), operationId = id(data.operationId);
    if (type === 'promoverEspera' && !categories.includes(data.categoria)) throw new HttpsError('invalid-argument','Categoria inválida.');
    const requestHash = hash(JSON.stringify({type,groupId,matchId,...(type === 'promoverEspera' ? {categoria:data.categoria} : {})}));
    const db = getFirestore();
    const group = db.doc('groups/' + groupId);
    const match = group.collection('matches').doc(matchId);
    const receipt = match.collection('operations').doc(hash(uid + ':' + operationId));
    return db.runTransaction(async transaction => {
      const actor = requireMember(await transaction.get(group.collection('members').doc(uid)),type === 'promoverEspera');
      if (!(await transaction.get(group)).exists) throw new HttpsError('not-found','Grupo não encontrado.');
      const previous = await transaction.get(receipt);
      if (previous.exists) return replay(previous,uid,type,requestHash);
      const snapshot = await transaction.get(match);
      if (!snapshot.exists) throw new HttpsError('not-found','Partida não encontrada.');
      const record = snapshot.data();
      if (record.status !== 'aberta') throw new HttpsError('failed-precondition','A lista só pode ser alterada enquanto a partida está aberta.');
      const limits = capacity(record);
      if (!Number.isSafeInteger(record.proximaOrdem) || record.proximaOrdem < 1 || record.proximaOrdem >= Number.MAX_SAFE_INTEGER
        || !Number.isSafeInteger(record.versaoElenco) || record.versaoElenco < 0 || record.versaoElenco >= Number.MAX_SAFE_INTEGER) throw invalidState();
      const active = await transaction.get(match.collection('attendance').where('status','in',activeStatuses).limit(maxAttendance + 1));
      if (active.size > maxAttendance) throw invalidState();
      const members = await Promise.all(active.docs.map(entry => transaction.get(group.collection('members').doc(entry.id))));
      const entries = new Map();
      const changes = new Map();
      const orders = new Set();
      const now = FieldValue.serverTimestamp();
      let nextOrder = record.proximaOrdem;
      let newEntrant = null;
      // Toda leitura ocorre antes das escritas, inclusive revalidação da fila.
      active.docs.forEach((entry,index) => {
        const value = entry.data();
        if (!categories.includes(value.categoriaVaga) || !Number.isSafeInteger(value.ordemEntrada) || value.ordemEntrada < 1
          || value.ordemEntrada >= nextOrder || orders.has(value.ordemEntrada)) throw invalidState();
        orders.add(value.ordemEntrada);
        if (!members[index].exists || members[index].data().ativo !== true) {
          changes.set(entry.id,{status:'cancelado',canceladoEm:now});
        } else {
          entries.set(entry.id,{...value,uid:entry.id});
        }
      });
      const counts = () => ({linha:[...entries.values()].filter(e => e.status === 'confirmado' && e.categoriaVaga === 'linha').length,
        goleiro:[...entries.values()].filter(e => e.status === 'confirmado' && e.categoriaVaga === 'goleiro').length});
      const before = counts();
      if (before.linha > limits.linha || before.goleiro > limits.goleiro) throw invalidState();
      if (type === 'confirmarPresenca' && !entries.has(uid)) {
        if (entries.size >= maxAttendance) throw new HttpsError('resource-exhausted','Esta partida atingiu o limite de 200 inscrições ativas.');
        newEntrant = uid;
        const value = {status:'espera',categoriaVaga:category(actor),ordemEntrada:nextOrder++,solicitadoEm:now,confirmadoEm:null};
        entries.set(uid,{...value,uid});
        changes.set(uid,value);
      }
      if (type === 'cancelarPresenca' && entries.has(uid)) {
        entries.delete(uid);
        changes.set(uid,{status:'cancelado',canceladoEm:now});
      }
      const promoted = [];
      for (const currentCategory of categories) {
        if (type === 'promoverEspera' && data.categoria !== currentCategory) continue;
        let available = limits[currentCategory] - counts()[currentCategory];
        const queue = [...entries.values()].filter(e => e.status === 'espera' && e.categoriaVaga === currentCategory)
          .sort((a,b) => a.ordemEntrada - b.ordemEntrada);
        for (const candidate of queue) {
          if (available <= 0 || (type === 'promoverEspera' && promoted.length === 1)) break;
          candidate.status = 'confirmado';
          candidate.confirmadoEm = now;
          entries.set(candidate.uid,candidate);
          changes.set(candidate.uid,{...(changes.get(candidate.uid) || {}),status:'confirmado',confirmadoEm:now});
          if (candidate.uid !== newEntrant) promoted.push(candidate.uid);
          available--;
        }
      }
      if (type === 'promoverEspera' && promoted.length === 0) {
        throw new HttpsError('failed-precondition','Não há vaga livre e integrante elegível nessa fila.');
      }
      const after = counts();
      const changed = changes.size > 0 || record.confirmadosLinha !== after.linha || record.confirmadosGoleiros !== after.goleiro;
      const version = record.versaoElenco + (changed ? 1 : 0);
      const mine = entries.get(uid);
      const result = {status:type === 'promoverEspera' ? 'promovido' : mine?.status || 'cancelado',
        categoriaVaga:mine?.categoriaVaga || null,ordemEntrada:mine?.ordemEntrada || null,promovidos:promoted,versaoElenco:version};
      for (const [person,value] of changes) {
        const ref = match.collection('attendance').doc(person);
        // Nova entrada substitui um eventual registro cancelado anterior.
        if (type === 'confirmarPresenca' && person === uid && value.solicitadoEm) transaction.set(ref,value);
        else transaction.update(ref,value);
      }
      if (changed) transaction.update(match,{confirmadosLinha:after.linha,confirmadosGoleiros:after.goleiro,
        proximaOrdem:nextOrder,versaoElenco:version,atualizadoEm:now});
      saveReceipt(transaction,receipt,uid,type,requestHash,result);
      transaction.create(group.collection('audit').doc('presenca_' + matchId + '_' + receipt.id),{autorUid:uid,acao:type,matchId,
        promovidos:promoted,criadoEm:now});
      return result;
    });
  });
}
export const confirmarPresenca = attendanceOperation('confirmarPresenca');
export const cancelarPresenca = attendanceOperation('cancelarPresenca');
export const promoverEspera = attendanceOperation('promoverEspera');
