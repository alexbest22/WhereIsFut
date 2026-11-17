import {execFileSync} from 'node:child_process';
import {randomBytes, X509Certificate} from 'node:crypto';
import {chmodSync, existsSync, mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {homedir} from 'node:os';
import {dirname, isAbsolute, join, relative, resolve, sep} from 'node:path';
import {fileURLToPath} from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const propertiesFile = resolve(process.env.WHEREISFUT_SIGNING_PROPERTIES || join(homedir(), '.android', 'whereisfut', 'signing.properties'));
const directory = dirname(propertiesFile);
const inside = relative(root, propertiesFile);
if (inside !== '..' && !inside.startsWith(`..${sep}`) && !isAbsolute(inside)) {
  throw new Error('Guarde a assinatura e suas senhas fora do repositório.');
}
const keystoreFile = join(directory, 'whereisfut-release.keystore');
const certificateFile = join(directory, 'whereisfut-release.pem');
const alias = 'whereisfut-release';
const javaHome = [process.env.JAVA_HOME, join(homedir(), 'develop', 'jdk-17')]
  .find(home => home && existsSync(join(home, 'bin', process.platform === 'win32' ? 'keytool.exe' : 'keytool')));
const keytool = javaHome ? join(javaHome, 'bin', process.platform === 'win32' ? 'keytool.exe' : 'keytool') : 'keytool';

mkdirSync(directory, {recursive: true, mode: 0o700});
if (process.platform === 'win32') {
  const account = execFileSync('whoami.exe', ['/user', '/fo', 'csv', '/nh'], {encoding: 'utf8'});
  const sid = account.match(/S-1-5-[\d-]+/)?.[0];
  if (!sid) throw new Error('Não foi possível identificar o proprietário da chave.');
  execFileSync('icacls.exe', [directory, '/inheritance:r', '/grant:r', `*${sid}:(OI)(CI)F`, '*S-1-5-18:(OI)(CI)F', '*S-1-5-32-544:(OI)(CI)F'], {stdio: 'pipe'});
} else {
  chmodSync(directory, 0o700);
}

let password;
if (existsSync(propertiesFile)) {
  const properties = Object.fromEntries(readFileSync(propertiesFile, 'utf8').split(/\r?\n/)
    .filter(line => line && !line.startsWith('#')).map(line => {
      const at = line.indexOf('=');
      return [line.slice(0, at), line.slice(at + 1)];
    }));
  if (properties.storeFile !== keystoreFile.replaceAll('\\', '/') || properties.keyAlias !== alias ||
      !properties.storePassword || properties.storePassword !== properties.keyPassword || !existsSync(keystoreFile)) {
    throw new Error('A assinatura existente está incompleta ou usa outra configuração. Preserve e restaure o backup.');
  }
  password = properties.storePassword;
} else {
  if (existsSync(keystoreFile)) throw new Error('Já existe uma chave sem suas propriedades. Restaure o backup; a chave não será substituída.');
  password = randomBytes(32).toString('base64url');
  execFileSync(keytool, ['-genkeypair', '-noprompt', '-keystore', keystoreFile, '-storetype', 'PKCS12',
    '-alias', alias, '-keyalg', 'RSA', '-keysize', '4096', '-validity', '10000',
    '-dname', 'CN=WhereIsFut, OU=Android, O=WhereIsFut, C=BR',
    '-storepass:env', 'WHEREISFUT_KEY_PASSWORD', '-keypass:env', 'WHEREISFUT_KEY_PASSWORD'],
  {env: {...process.env, WHEREISFUT_KEY_PASSWORD: password}, stdio: 'pipe'});
  writeFileSync(propertiesFile, `storeFile=${keystoreFile.replaceAll('\\', '/')}\nstorePassword=${password}\nkeyAlias=${alias}\nkeyPassword=${password}\n`, {mode: 0o600, flag: 'wx'});
}

const pem = execFileSync(keytool, ['-exportcert', '-rfc', '-keystore', keystoreFile, '-alias', alias,
  '-storepass:env', 'WHEREISFUT_KEY_PASSWORD'], {env: {...process.env, WHEREISFUT_KEY_PASSWORD: password}, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe']});
const certificate = new X509Certificate(pem);
if (!certificate.subject.includes('CN=WhereIsFut')) throw new Error('Certificado de assinatura inesperado.');
writeFileSync(certificateFile, pem, {mode: 0o600});
if (process.platform !== 'win32') {
  for (const file of [keystoreFile, propertiesFile, certificateFile]) chmodSync(file, 0o600);
}
console.log(`Assinatura própria configurada em ${directory}`);
console.log(`SHA-1: ${certificate.fingerprint}`);
console.log(`SHA-256: ${certificate.fingerprint256}`);
console.log('Faça backup privado da pasta completa. A chave existente é reutilizada, nunca substituída.');
