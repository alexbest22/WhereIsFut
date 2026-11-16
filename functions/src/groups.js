import {createHash, randomBytes} from 'node:crypto';
import {getFirestore, FieldValue, Timestamp} from 'firebase-admin/firestore';
import {HttpsError} from 'firebase-functions/v2/https';
import {authenticatedCall, object, text, id, requireMember, requireProfile, requireCapacity, groupData, maxGroups} from './security.js';

const hash = value => createHash('sha256').update(value).digest('hex');
const memberRecord = (profile, role) => ({papel:role,ativo:true,nomeExibicao:profile.apelido || profile.nome,
  fotoUrl:profile.fotoUrl || '',posicaoNoGrupo:profile.posicaoPreferida,notaHabilidade:3,tipo:'avulso',entrouEm:FieldValue.serverTimestamp()});
const invalidInvite = () => new HttpsError('failed-precondition','Convite inválido, expirado ou sem usos disponíveis.');
function inviteCode(value) {
  const code = text(value,'Código do convite',43,43);
  if (!/^[a-zA-Z0-9_-]{43}$/.test(code)) throw invalidInvite();
  return code;
}

export const obterResumoGrupo = authenticatedCall(async (uid, payload) => {
  const data = object(payload,['groupId']);
  const group = getFirestore().doc('groups/' + id(data.groupId));
  return getFirestore().runTransaction(async transaction => {
    const member = requireMember(await transaction.get(group.collection('members').doc(uid)));
    const record = await transaction.get(group);
    if (!record.exists) throw new HttpsError('not-found','Grupo não encontrado.');
    return groupData(record,member);
  });
});

export const listarMeusGrupos = authenticatedCall(async (uid, payload) => {
  object(payload,[]);
  const db = getFirestore();
  return db.runTransaction(async transaction => {
    const index = await transaction.get(db.collection('users/' + uid + '/groups').limit(maxGroups + 1));
    if (index.size > maxGroups) throw new HttpsError('failed-precondition','Limite de grupos excedido.');
    const results = await Promise.all(index.docs.map(async entry => {
      const group = db.doc('groups/' + entry.id);
      const member = await transaction.get(group.collection('members').doc(uid));
      if (!member.exists || member.data().ativo !== true) return null;
      const record = await transaction.get(group);
      return record.exists ? groupData(record,member.data()) : null;
    }));
    return {groups:results.filter(Boolean).sort((a,b) => a.nomeGrupo.localeCompare(b.nomeGrupo,'pt-BR'))};
  });
});

export const criarGrupo = authenticatedCall(async (uid, payload) => {
  const data = object(payload,['operationId','nomeGrupo','local','diaSemana','horarioPadrao','fusoHorario']);
  const operationId = id(data.operationId);
  const nomeGrupo = text(data.nomeGrupo,'Nome do grupo',1,80);
  const local = text(data.local,'Local',1,160);
  if (!Number.isInteger(data.diaSemana) || data.diaSemana < 0 || data.diaSemana > 6
    || typeof data.horarioPadrao !== 'string' || !/^([01][0-9]|2[0-3]):[0-5][0-9]$/.test(data.horarioPadrao)) {
    throw new HttpsError('invalid-argument','Dia ou horário inválido.');
  }
  const fusoHorario = text(data.fusoHorario,'Fuso horário',1,80);
  try { new Intl.DateTimeFormat('pt-BR',{timeZone:fusoHorario}); }
  catch { throw new HttpsError('invalid-argument','Fuso horário inválido.'); }
  const input = {nomeGrupo,local,diaSemana:data.diaSemana,horarioPadrao:data.horarioPadrao,fusoHorario};
  const requestHash = hash(JSON.stringify(input));
  const db = getFirestore();
  const group = db.doc('groups/' + hash(uid + ':' + operationId).slice(0,32));
  const user = db.doc('users/' + uid);
  const operation = user.collection('operations').doc('criarGrupo_' + operationId);
  return db.runTransaction(async transaction => {
    const receipt = await transaction.get(operation);
    if (receipt.exists) {
      if (receipt.data().requestHash !== requestHash) throw new HttpsError('already-exists','Esta tentativa já foi usada com outros dados.');
      const member = requireMember(await transaction.get(group.collection('members').doc(uid)));
      const record = await transaction.get(group);
      if (!record.exists) throw new HttpsError('not-found','Grupo não encontrado.');
      return groupData(record,member);
    }
    const profile = requireProfile(await transaction.get(user));
    requireCapacity(await transaction.get(user.collection('groups').limit(maxGroups + 1)));
    const now = FieldValue.serverTimestamp();
    const member = memberRecord(profile,'proprietario');
    transaction.create(group,{...input,criadoEm:now});
    transaction.create(group.collection('members').doc(uid),member);
    transaction.create(user.collection('groups').doc(group.id),{groupId:group.id,entrouEm:now});
    transaction.create(operation,{tipo:'criarGrupo',groupId:group.id,requestHash,criadoEm:now});
    transaction.create(group.collection('audit').doc('criacao'),{autorUid:uid,acao:'criar_grupo',criadoEm:now});
    return {groupId:group.id,...input,papel:'proprietario'};
  });
});

export const criarConvite = authenticatedCall(async (uid, payload) => {
  const data = object(payload,['groupId']);
  const db = getFirestore();
  const group = db.doc('groups/' + id(data.groupId));
  const code = randomBytes(32).toString('base64url');
  const tokenHash = hash(code);
  const expiresAt = Timestamp.fromMillis(Date.now() + 24 * 60 * 60 * 1000);
  await db.runTransaction(async transaction => {
    requireMember(await transaction.get(group.collection('members').doc(uid)),true);
    const groupRecord = await transaction.get(group);
    if (!groupRecord.exists) throw new HttpsError('not-found','Grupo não encontrado.');
    const stateRef = group.collection('private').doc('inviteState');
    const previous = await transaction.get(stateRef);
    const oldHash = previous.data()?.tokenHash;
    const oldInvite = oldHash ? await transaction.get(db.doc('invites/' + oldHash)) : null;
    if (oldInvite?.exists) transaction.update(oldInvite.ref,{revogado:true});
    transaction.create(db.doc('invites/' + tokenHash),{groupId:group.id,criadoPorUid:uid,criadoEm:FieldValue.serverTimestamp(),
      expiraEm:expiresAt,limiteUsos:1,usos:0,revogado:false});
    transaction.set(stateRef,{tokenHash});
    transaction.create(group.collection('audit').doc('convite_' + tokenHash),{autorUid:uid,acao:'criar_convite',criadoEm:FieldValue.serverTimestamp()});
  });
  return {codigo:code,expiraEm:expiresAt.toDate().toISOString(),limiteUsos:1};
});

export const revogarConvite = authenticatedCall(async (uid, payload) => {
  const data = object(payload,['groupId','codigo']);
  const db = getFirestore();
  const group = db.doc('groups/' + id(data.groupId));
  const invite = db.doc('invites/' + hash(inviteCode(data.codigo)));
  await db.runTransaction(async transaction => {
    requireMember(await transaction.get(group.collection('members').doc(uid)),true);
    const record = await transaction.get(invite);
    if (!record.exists || record.data().groupId !== group.id) throw invalidInvite();
    if (!record.data().revogado) {
      transaction.update(invite,{revogado:true});
      transaction.set(group.collection('audit').doc('revogacao_' + invite.id),{autorUid:uid,acao:'revogar_convite',criadoEm:FieldValue.serverTimestamp()});
    }
  });
  return {revogado:true};
});

export const entrarPorConvite = authenticatedCall(async (uid, payload) => {
  const data = object(payload,['codigo']);
  const db = getFirestore();
  const invite = db.doc('invites/' + hash(inviteCode(data.codigo)));
  return db.runTransaction(async transaction => {
    const inviteRecord = await transaction.get(invite);
    if (!inviteRecord.exists) throw invalidInvite();
    const invitation = inviteRecord.data();
    const group = db.doc('groups/' + id(invitation.groupId));
    const [record,member,issuer,profile,index] = await Promise.all([
      transaction.get(group), transaction.get(group.collection('members').doc(uid)),
      transaction.get(group.collection('members').doc(invitation.criadoPorUid)),
      transaction.get(db.doc('users/' + uid)),
      transaction.get(db.collection('users/' + uid + '/groups').limit(maxGroups + 1)),
    ]);
    if (!record.exists || invitation.revogado || !(invitation.expiraEm instanceof Timestamp)
      || invitation.expiraEm.toMillis() <= Date.now() || !issuer.exists || issuer.data().ativo !== true
      || !['proprietario','administrador'].includes(issuer.data().papel)) throw invalidInvite();
    if (member.exists) {
      const current = requireMember(member);
      return groupData(record,current);
    }
    if (!Number.isInteger(invitation.usos) || invitation.usos < 0 || invitation.limiteUsos !== 1 || invitation.usos >= invitation.limiteUsos) throw invalidInvite();
    const privateProfile = requireProfile(profile);
    requireCapacity(index);
    const membership = memberRecord(privateProfile,'jogador');
    transaction.create(group.collection('members').doc(uid),membership);
    transaction.set(db.doc('users/' + uid + '/groups/' + group.id),{groupId:group.id,entrouEm:FieldValue.serverTimestamp()});
    transaction.update(invite,{usos:invitation.usos + 1});
    transaction.create(group.collection('audit').doc('entrada_' + uid),{autorUid:uid,acao:'entrar_por_convite',criadoEm:FieldValue.serverTimestamp()});
    return groupData(record,membership);
  });
});
