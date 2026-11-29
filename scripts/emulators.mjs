import {existsSync, readFileSync} from 'node:fs';
import {createRequire} from 'node:module';
import {homedir} from 'node:os';
import path from 'node:path';
import {spawn, spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {configureLocalAdmin, projectId, rootDirectory} from './local-firebase.mjs';

const mode = process.argv[2];
if (!['start', 'test'].includes(mode)) throw new Error('Use start ou test.');
configureLocalAdmin();
const require = createRequire(import.meta.url);
const packagePath = require.resolve('firebase-tools/package.json');
const cliPackage = JSON.parse(readFileSync(packagePath, 'utf8'));
const cliPath = path.resolve(path.dirname(packagePath), cliPackage.bin.firebase);
const javaName = process.platform === 'win32' ? 'java.exe' : 'java';
const candidates = [process.env.FIREBASE_JAVA_HOME, path.join(homedir(), 'develop', 'jdk-21'), process.env.JAVA_HOME].filter(Boolean);
let selectedJavaHome;
for (const candidate of candidates) {
  const executable = path.join(candidate, 'bin', javaName);
  if (!existsSync(executable)) continue;
  const result = spawnSync(executable, ['-version'], {encoding:'utf8'});
  const version = ((result.stderr || '') + (result.stdout || '')).match(/version "([0-9]+)/);
  if (result.status === 0 && Number(version?.[1]) >= 21) { selectedJavaHome = candidate; break; }
}
if (!selectedJavaHome) {
  const result = spawnSync('java', ['-version'], {encoding:'utf8'});
  const version = ((result.stderr || '') + (result.stdout || '')).match(/version "([0-9]+)/);
  if (result.status !== 0 || Number(version?.[1]) < 21 || !version) {
    throw new Error('Instale JDK 21 e configure FIREBASE_JAVA_HOME para os emuladores.');
  }
}
const environment = {...process.env, JAVA_TOOL_OPTIONS: process.env.FIREBASE_EMULATOR_JAVA_OPTIONS || '-Xms64m -Xmx512m'};
if (selectedJavaHome) {
  environment.JAVA_HOME = selectedJavaHome;
  if (process.platform === 'win32') delete environment.Path;
  environment.PATH = path.join(selectedJavaHome, 'bin') + path.delimiter + process.env.PATH;
}
delete environment.GOOGLE_APPLICATION_CREDENTIALS;
delete environment.DEBUG;
const args = [cliPath, mode === 'start' ? 'emulators:start' : 'emulators:exec', '--project', projectId, '--only', 'auth,firestore', '--non-interactive'];
if (mode === 'test') args.push('node --test --test-concurrency=1 tests/security/spark.test.mjs tests/security/live.test.mjs tests/security/statistics.test.mjs tests/security/rotation.test.mjs tests/security/mvp.test.mjs tests/security/crud.test.mjs tests/security/fotos.test.mjs tests/maintenance/cleanup.test.mjs tests/maintenance/backup.test.mjs');
const child = spawn(process.execPath, args, {cwd:fileURLToPath(rootDirectory), env:environment, stdio:'inherit'});
process.on('SIGINT', () => {});
process.on('SIGTERM', () => child.kill('SIGTERM'));
child.on('error', error => { console.error(error.message); process.exitCode = 1; });
child.on('exit', (code, signal) => { process.exitCode = code ?? (signal ? 130 : 1); });
