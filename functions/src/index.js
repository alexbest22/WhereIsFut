import {initializeApp} from 'firebase-admin/app';
initializeApp({projectId:'demo-whereisfut'});
export {salvarPerfil} from './profile.js';
export {obterResumoGrupo, listarMeusGrupos, criarGrupo, criarConvite, revogarConvite, entrarPorConvite} from './groups.js';
export {criarPartida, confirmarPresenca, cancelarPresenca, promoverEspera} from './matches.js';
