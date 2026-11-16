import {initializeApp} from 'firebase-admin/app';
import {getFirestore} from 'firebase-admin/firestore';
import {onCall, HttpsError} from 'firebase-functions/v2/https';

const projectId = 'demo-whereisfut';
initializeApp({projectId});

export const obterResumoGrupo = onCall(
  {region:'us-central1', maxInstances:1, memory:'256MiB', timeoutSeconds:10, enforceAppCheck:process.env.FUNCTIONS_EMULATOR !== 'true'},
  async request => {
    if (process.env.FUNCTIONS_EMULATOR !== 'true' || process.env.GCLOUD_PROJECT !== projectId || !['127.0.0.1:8080', 'localhost:8080'].includes(process.env.FIRESTORE_EMULATOR_HOST)) {
      throw new HttpsError('failed-precondition', 'Este backend está configurado somente para emuladores locais.');
    }
    if (!request.auth) throw new HttpsError('unauthenticated', 'Autenticação necessária.');
    const data = request.data;
    if (!data || typeof data !== 'object' || Array.isArray(data) || Object.keys(data).length !== 1 || typeof data.groupId !== 'string' || !/^[a-zA-Z0-9_-]{1,128}$/.test(data.groupId)) {
      throw new HttpsError('invalid-argument', 'Informe somente um groupId válido.');
    }
    const group = getFirestore().collection('groups').doc(data.groupId);
    const member = await group.collection('members').doc(request.auth.uid).get();
    if (!member.exists || member.data().ativo !== true) throw new HttpsError('permission-denied', 'Vínculo ativo com o grupo necessário.');
    const document = await group.get();
    if (!document.exists) throw new HttpsError('not-found', 'Grupo não encontrado.');
    const record = document.data();
    if (typeof record.nomeGrupo !== 'string' || typeof record.local !== 'string') throw new HttpsError('internal', 'Dados de grupo inválidos.');
    return {groupId:document.id, nomeGrupo:record.nomeGrupo, local:record.local};
  },
);
