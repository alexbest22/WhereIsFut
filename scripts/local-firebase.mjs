import {readFileSync} from 'node:fs';

export const projectId = 'demo-whereisfut';
export const rootDirectory = new URL('../', import.meta.url);
export const firebaseConfig = JSON.parse(readFileSync(new URL('../firebase.json', import.meta.url), 'utf8'));
const aliases = JSON.parse(readFileSync(new URL('../.firebaserc', import.meta.url), 'utf8'));

if (aliases.projects?.default !== projectId) {
  throw new Error('Este ambiente aceita apenas o projeto demo-whereisfut.');
}

export function emulatorAddress(service) {
  const endpoint = firebaseConfig.emulators?.[service];
  if (endpoint?.host !== '127.0.0.1' || !Number.isInteger(endpoint.port) || endpoint.port < 1 || endpoint.port > 65535) {
    throw new Error('Configure ' + service + ' somente no loopback local.');
  }
  return endpoint.host + ':' + endpoint.port;
}

export function configureLocalAdmin() {
  for (const name of ['GCLOUD_PROJECT', 'GOOGLE_CLOUD_PROJECT']) {
    if (process.env[name] && process.env[name] !== projectId) {
      throw new Error('Projeto externo recusado: use apenas o ambiente demo.');
    }
    process.env[name] = projectId;
  }
  for (const [variable, service] of [['FIREBASE_AUTH_EMULATOR_HOST', 'auth'], ['FIRESTORE_EMULATOR_HOST', 'firestore']]) {
    const expected = emulatorAddress(service);
    if (process.env[variable] && process.env[variable] !== expected) {
      throw new Error(variable + ' deve apontar para o emulador local configurado.');
    }
    process.env[variable] = expected;
  }
}
