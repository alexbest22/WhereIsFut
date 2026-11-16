import {getFirestore, FieldValue} from 'firebase-admin/firestore';
import {HttpsError} from 'firebase-functions/v2/https';
import {authenticatedCall, object, text, maxGroups} from './security.js';

export const salvarPerfil = authenticatedCall(async (uid, payload) => {
  const data = object(payload,['nome','apelido','posicaoPreferida']);
  const nome = text(data.nome,'Nome',1,80);
  const apelido = text(data.apelido,'Apelido',0,30);
  if (!['goleiro','fixo','ala','pivo'].includes(data.posicaoPreferida)) {
    throw new HttpsError('invalid-argument','Escolha uma posição válida.');
  }
  const db = getFirestore();
  const profileRef = db.doc('users/' + uid);
  await db.runTransaction(async transaction => {
    const previous = await transaction.get(profileRef);
    const index = await transaction.get(profileRef.collection('groups').limit(maxGroups + 1));
    if (index.size > maxGroups) throw new HttpsError('failed-precondition','Não foi possível atualizar todos os grupos.');
    const members = await Promise.all(index.docs.map(entry => transaction.get(db.doc('groups/' + entry.id + '/members/' + uid))));
    const now = FieldValue.serverTimestamp();
    const fotoUrl = previous.data()?.fotoUrl || '';
    transaction.set(profileRef,{nome,apelido,fotoUrl,posicaoPreferida:data.posicaoPreferida,
      criadoEm:previous.data()?.criadoEm || now,atualizadoEm:now});
    for (const member of members) {
      if (member.exists) transaction.update(member.ref,{nomeExibicao:apelido || nome,fotoUrl});
    }
  });
  return {salvo:true};
});
