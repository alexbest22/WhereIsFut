import {readFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {resolve} from 'node:path';
import {initializeApp, deleteApp} from 'firebase-admin/app';
import {getAuth} from 'firebase-admin/auth';
import {getFirestore, FieldValue, Timestamp} from 'firebase-admin/firestore';
import {configureLocalAdmin, projectId} from './local-firebase.mjs';

export const fixture = JSON.parse(readFileSync(new URL('./fixtures/demo.json', import.meta.url), 'utf8'));

export async function seedDemoData() {
  configureLocalAdmin();
  if (fixture.projectId !== projectId || fixture.onlyEmulators !== true) throw new Error('Fixture fora do projeto demo.');
  const app = initializeApp({projectId}, 'seed-' + Date.now());
  try {
    const auth = getAuth(app);
    const db = getFirestore(app);
    for (const user of fixture.users) {
      const properties = {email:user.email, displayName:user.name, password:fixture.password, emailVerified:true};
      try { await auth.getUser(user.uid); await auth.updateUser(user.uid, properties); }
      catch (error) { if (error.code !== 'auth/user-not-found') throw error; await auth.createUser({uid:user.uid, ...properties}); }
    }
    const batch = db.batch();
    const now = FieldValue.serverTimestamp();
    for (const user of fixture.users) {
      batch.set(db.doc('users/' + user.uid), {nome:user.name, apelido:user.nickname, fotoUrl:'', posicaoPreferida:user.position, criadoEm:now, atualizadoEm:now});
    }
    const group = fixture.group;
    batch.set(db.doc('groups/' + group.id), {nomeGrupo:group.name, local:group.location, diaSemana:6, horarioPadrao:'19:00', fusoHorario:'America/Bahia', criadoEm:now});
    batch.set(db.doc('groups/' + fixture.otherGroupId), {nomeGrupo:'Outro grupo fictício', local:'Quadra fictícia B', diaSemana:6, horarioPadrao:'19:00', fusoHorario:'America/Bahia', criadoEm:now});
    for (const user of fixture.users) {
      const memberGroup = user.role === 'visitante' ? fixture.otherGroupId : group.id;
      batch.set(db.doc('users/' + user.uid + '/groups/' + memberGroup), {groupId:memberGroup,entrouEm:now});
      batch.set(db.doc('groups/' + memberGroup + '/members/' + user.uid), {papel:user.role === 'organizador' || user.role === 'visitante' ? 'proprietario' : 'jogador', ativo:user.role !== 'inativo', nomeExibicao:user.name, fotoUrl:'', posicaoNoGrupo:user.position, notaHabilidade:3, tipo:'avulso', entrouEm:now});
    }
    batch.set(db.doc('groups/' + group.id + '/matches/' + fixture.matchId), {dataHora:Timestamp.fromDate(new Date(fixture.matchDate)), limiteJogadores:14, limiteGoleiros:2, confirmadosLinha:1, confirmadosGoleiros:0, proximaOrdem:2, status:'aberta', versaoElenco:1, timesSorteados:null, responsavelSumulaUid:null, sessaoSumulaId:null, versaoSumula:0});
    batch.set(db.doc('groups/' + group.id + '/matches/' + fixture.matchId + '/attendance/demo-organizador'), {status:'confirmado', categoriaVaga:'linha', ordemEntrada:1, solicitadoEm:now, confirmadoEm:now});
    batch.set(db.doc('groups/' + group.id + '/matches/' + fixture.matchId + '/operations/recibo-demo'), {autorUid:'demo-organizador', tipo:'confirmar', resultado:'confirmado'});
    batch.set(db.doc('groups/' + group.id + '/audit/evento-demo'), {autorUid:'demo-organizador', acao:'criar_grupo', criadoEm:now});
    batch.set(db.doc('groups/' + group.id + '/stats/demo-organizador'), {gols:0, assistencias:0, partidas:0, versaoCalculo:1});
    await batch.commit();
  } finally { await deleteApp(app); }
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  await seedDemoData();
  console.log('Dados fictícios carregados em demo-whereisfut: quatro contas, dois grupos e uma partida.');
}
