import {onCall, HttpsError} from 'firebase-functions/v2/https';

export const maxGroups = 50;
export function authenticatedCall(handler) {
  return onCall({region:'us-central1', maxInstances:1, memory:'256MiB', timeoutSeconds:30,
    enforceAppCheck:process.env.FUNCTIONS_EMULATOR !== 'true'}, async request => {
    if (process.env.FUNCTIONS_EMULATOR !== 'true' || process.env.GCLOUD_PROJECT !== 'demo-whereisfut'
      || !['127.0.0.1:8080','localhost:8080'].includes(process.env.FIRESTORE_EMULATOR_HOST)) {
      throw new HttpsError('failed-precondition','Este backend está configurado somente para emuladores locais.');
    }
    if (!request.auth) throw new HttpsError('unauthenticated','Entre na sua conta para continuar.');
    return handler(request.auth.uid, request.data);
  });
}
export function object(data, required, optional = []) {
  if (!data || typeof data !== 'object' || Array.isArray(data)
    || required.some(key => !Object.hasOwn(data,key))
    || Object.keys(data).some(key => !required.includes(key) && !optional.includes(key))) {
    throw new HttpsError('invalid-argument','Dados ausentes ou campos não permitidos.');
  }
  return data;
}
export function text(value, label, min, max) {
  if (typeof value !== 'string' || value.length > max || value.trim().length < min) {
    throw new HttpsError('invalid-argument',label + ' inválido.');
  }
  return value.trim();
}
export function id(value) {
  if (typeof value !== 'string' || !/^[a-zA-Z0-9_-]{1,128}$/.test(value)) {
    throw new HttpsError('invalid-argument','Identificador inválido.');
  }
  return value;
}
export function requireMember(snapshot, admin = false) {
  const member = snapshot.data();
  if (!snapshot.exists || member.ativo !== true
    || (admin && !['proprietario','administrador'].includes(member.papel))) {
    throw new HttpsError('permission-denied',admin ? 'Somente responsáveis ativos podem realizar esta ação.' : 'Você não participa deste grupo.');
  }
  return member;
}
export function requireProfile(snapshot) {
  if (!snapshot.exists) throw new HttpsError('failed-precondition','Complete seu perfil antes de continuar.');
  const profile = snapshot.data();
  if (typeof profile.nome !== 'string' || !['goleiro','fixo','ala','pivo'].includes(profile.posicaoPreferida)) {
    throw new HttpsError('failed-precondition','Atualize seu perfil antes de continuar.');
  }
  return profile;
}
export function requireCapacity(index) {
  if (index.size >= maxGroups) throw new HttpsError('resource-exhausted','Você atingiu o limite de 50 grupos.');
}
export function groupData(group, member) {
  return {groupId:group.id, nomeGrupo:group.data().nomeGrupo, local:group.data().local,
    diaSemana:group.data().diaSemana, horarioPadrao:group.data().horarioPadrao,
    fusoHorario:group.data().fusoHorario, papel:member.papel};
}
