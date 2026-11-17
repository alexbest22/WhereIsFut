import {createRequire} from 'node:module';
import {readFileSync} from 'node:fs';
import {X509Certificate} from 'node:crypto';
import {homedir} from 'node:os';
import {dirname, join, resolve} from 'node:path';
import {fileURLToPath} from 'node:url';

const require = createRequire(import.meta.url);
const {requireAuth} = require('firebase-tools/lib/requireAuth.js');
const {getGlobalDefaultAccount} = require('firebase-tools/lib/auth.js');
const {listAppAndroidSha, createAppAndroidSha} = require('firebase-tools/lib/management/apps.js');
const {Client} = require('firebase-tools/lib/apiv2.js');
const root = fileURLToPath(new URL('../', import.meta.url));
const config = JSON.parse(readFileSync(join(root, 'config/firebase.online.json'), 'utf8'));
if (config.FIREBASE_PROJECT_ID !== 'where-is-fut' || config.FIREBASE_USE_EMULATORS !== false) {
  throw new Error('A assinatura de distribuição exige o projeto online where-is-fut.');
}
const propertiesFile = resolve(process.env.WHEREISFUT_SIGNING_PROPERTIES || join(homedir(), '.android', 'whereisfut', 'signing.properties'));
const certificate = new X509Certificate(readFileSync(join(dirname(propertiesFile), 'whereisfut-release.pem')));
if (!certificate.subject.includes('CN=WhereIsFut')) throw new Error('Certificado de outro aplicativo.');
await requireAuth({project: 'where-is-fut', nonInteractive: true, ...getGlobalDefaultAccount()});
const management = new Client({urlPrefix: 'https://firebase.googleapis.com', apiVersion: 'v1beta1'});
const app = (await management.get(`projects/where-is-fut/androidApps/${config.FIREBASE_APP_ID}`)).body;
if (app.packageName !== 'com.whereisfut.where_is_fut') throw new Error('Pacote Android divergente.');
const certificates = await listAppAndroidSha('where-is-fut', config.FIREBASE_APP_ID);
const normalize = value => value.replaceAll(':', '').toUpperCase();
for (const [certType, shaHash] of [['SHA_1', certificate.fingerprint], ['SHA_256', certificate.fingerprint256]]) {
  if (!certificates.some(c => normalize(c.shaHash) === normalize(shaHash))) {
    await createAppAndroidSha('where-is-fut', config.FIREBASE_APP_ID, {certType, shaHash: normalize(shaHash)});
  }
}
const appCheck = new Client({urlPrefix: 'https://firebaseappcheck.googleapis.com', apiVersion: 'v1'});
const name = `projects/${config.FIREBASE_MESSAGING_SENDER_ID}/apps/${config.FIREBASE_APP_ID}/playIntegrityConfig`;
const previous = (await appCheck.get(name)).body;
if (previous.appIntegrity?.allowUnrecognizedVersion !== true ||
    previous.deviceIntegrity?.minDeviceRecognitionLevel !== 'MEETS_DEVICE_INTEGRITY' ||
    previous.accountDetails?.requireLicensed === true) {
  await appCheck.patch(name, {
    name,
    appIntegrity: {allowUnrecognizedVersion: true},
    deviceIntegrity: {minDeviceRecognitionLevel: 'MEETS_DEVICE_INTEGRITY'},
    accountDetails: {requireLicensed: false},
  }, {queryParams: {updateMask: 'appIntegrity,deviceIntegrity,accountDetails'}});
}
const current = (await appCheck.get(name)).body;
if (current.appIntegrity?.allowUnrecognizedVersion !== true ||
    current.deviceIntegrity?.minDeviceRecognitionLevel !== 'MEETS_DEVICE_INTEGRITY' ||
    current.accountDetails?.requireLicensed === true) {
  throw new Error('A configuração de APK externo não foi confirmada.');
}
console.log('Certificados SHA-1/SHA-256 registrados para o release do WhereIsFut.');
console.log('Play Integrity configurado para APK externo, com integridade do aparelho.');
console.log('O enforcement dos serviços permanece sob controle do Firebase Console.');
