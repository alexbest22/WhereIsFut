import {execFileSync} from 'node:child_process';
import {createHash, X509Certificate} from 'node:crypto';
import {copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, statSync, writeFileSync} from 'node:fs';
import {homedir} from 'node:os';
import {dirname, join, resolve} from 'node:path';
import {fileURLToPath} from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const argv = process.argv.slice(2);

function readOption(flag) {
  const index = argv.indexOf(flag);
  if (index === -1) return undefined;
  const value = argv[index + 1];
  if (!value || value.startsWith('--')) {
    throw new Error(`O argumento ${flag} exige um valor.`);
  }
  return value;
}

const auditOnly = argv.includes('--audit-only');
const allowApkVersion = argv.includes('--allow-apk-version');
const repo = readOption('--repo') || 'alexbest22/WhereIsFut';
const apkPath = resolve(root, readOption('--apk') || 'build/app/outputs/flutter-apk/app-release.apk');
const notesFileArg = readOption('--notes-file');
const notesInlineArg = readOption('--notes');
const customTag = readOption('--tag');
const customTitle = readOption('--title');
const rawTarget = readOption('--target');
let customTarget = rawTarget;
if (rawTarget && /^[0-9a-fA-F]{7,40}$/.test(rawTarget)) {
  customTarget = execFileSync('git', ['rev-parse', '--verify', `${rawTarget}^{commit}`], {
    cwd: root,
    encoding: 'utf8',
    stdio: ['ignore', 'pipe', 'pipe'],
  }).trim();
}

if (!existsSync(apkPath)) {
  throw new Error(
    `APK release não encontrado em ${apkPath}. Gere antes com: flutter build apk --release --dart-define-from-file=config/firebase.online.json`
  );
}

const pubspec = readFileSync(join(root, 'pubspec.yaml'), 'utf8');
const versionMatch = pubspec.match(/^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)\s*$/m);
if (!versionMatch) {
  throw new Error('Não foi possível ler a versão no formato X.Y.Z+N em pubspec.yaml.');
}
const [, pubspecVersionName, pubspecVersionCode] = versionMatch;

const sdkCandidates = [
  process.env.ANDROID_HOME,
  process.env.ANDROID_SDK_ROOT,
  process.env.LOCALAPPDATA ? join(process.env.LOCALAPPDATA, 'Android', 'Sdk') : undefined,
  join(homedir(), 'AppData', 'Local', 'Android', 'Sdk'),
  join(homedir(), 'Android', 'Sdk'),
].filter(Boolean);

const sdkRoot = sdkCandidates.find(dir => existsSync(join(dir, 'build-tools')));
if (!sdkRoot) {
  throw new Error('Android SDK build-tools não encontrado para auditar o APK.');
}

const buildToolsVersions = readdirSync(join(sdkRoot, 'build-tools')).sort((a, b) =>
  b.localeCompare(a, undefined, {numeric: true})
);
if (buildToolsVersions.length === 0) {
  throw new Error('Nenhuma versão de build-tools instalada no Android SDK.');
}
const buildToolsDir = join(sdkRoot, 'build-tools', buildToolsVersions[0]);
const exeSuffix = process.platform === 'win32' ? '.exe' : '';
const zipalignBin = join(buildToolsDir, `zipalign${exeSuffix}`);
const aaptBin = join(buildToolsDir, `aapt${exeSuffix}`);
const apksignerJar = join(buildToolsDir, 'lib', 'apksigner.jar');

const javaHome = [
  process.env.JAVA_HOME,
  process.env.FIREBASE_JAVA_HOME,
  join(homedir(), 'develop', 'jdk-17'),
  join(homedir(), 'develop', 'jdk-21'),
].find(home => home && existsSync(join(home, 'bin', `java${exeSuffix}`)));
const javaBin = javaHome ? join(javaHome, 'bin', `java${exeSuffix}`) : `java${exeSuffix}`;

execFileSync(zipalignBin, ['-c', '-P', '16', '4', apkPath], {stdio: 'pipe'});

const signerOutput = execFileSync(
  javaBin,
  ['-jar', apksignerJar, 'verify', '--verbose', '--print-certs', apkPath],
  {encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe']}
);

if (!signerOutput.includes('Verified using v2 scheme (APK Signature Scheme v2): true')) {
  throw new Error('O APK release não passou na verificação de assinatura APK Signature Scheme v2.');
}
if (!signerOutput.includes('Signer #1 key algorithm: RSA') || !signerOutput.includes('Signer #1 key size (bits): 4096')) {
  throw new Error('O APK release não está assinado com a chave RSA de 4096 bits esperada.');
}

const certSha256Match = signerOutput.match(/Signer #1 certificate SHA-256 digest:\s*([0-9a-fA-F]{64})/);
if (!certSha256Match) {
  throw new Error('Não foi possível extrair o SHA-256 do certificado de assinatura do APK.');
}
const apkCertSha256 = certSha256Match[1].toUpperCase();

const propertiesFile = resolve(
  process.env.WHEREISFUT_SIGNING_PROPERTIES || join(homedir(), '.android', 'whereisfut', 'signing.properties')
);
const pemFile = join(dirname(propertiesFile), 'whereisfut-release.pem');
if (existsSync(pemFile)) {
  const certificate = new X509Certificate(readFileSync(pemFile));
  const expectedCertSha256 = certificate.fingerprint256.replaceAll(':', '').toUpperCase();
  if (apkCertSha256 !== expectedCertSha256) {
    throw new Error('O certificado do APK diverge de whereisfut-release.pem. Preserve a mesma chave de distribuição.');
  }
}

const badgingOutput = execFileSync(aaptBin, ['dump', 'badging', apkPath], {
  encoding: 'utf8',
  stdio: ['ignore', 'pipe', 'pipe'],
});

const pkgMatch = badgingOutput.match(
  /package:\s+name='([^']+)'\s+versionCode='([^']+)'\s+versionName='([^']+)'/
);
if (!pkgMatch) {
  throw new Error('Não foi possível ler os metadados de pacote do APK via aapt.');
}
const [, packageName, apkVersionCode, apkVersionName] = pkgMatch;
if (packageName !== 'com.whereisfut.where_is_fut') {
  throw new Error(`Pacote Android inesperado no APK: ${packageName}`);
}
if (badgingOutput.includes('application-debuggable')) {
  throw new Error('O APK contém a flag application-debuggable e não pode ser publicado como release.');
}
if (!allowApkVersion && (apkVersionName !== pubspecVersionName || apkVersionCode !== pubspecVersionCode)) {
  throw new Error(
    `A versão do APK (${apkVersionName}+${apkVersionCode}) diverge do pubspec.yaml (${pubspecVersionName}+${pubspecVersionCode}). Recompile o APK release após atualizar a versão.`
  );
}

const targetSdkMatch = badgingOutput.match(/targetSdkVersion:'([^']+)'/);
const targetSdk = targetSdkMatch ? targetSdkMatch[1] : 'desconhecido';
const nativeMatch = badgingOutput.match(/native-code:\s*(.+)/);
const nativeAbis = nativeMatch
  ? [...nativeMatch[1].matchAll(/'([^']+)'/g)].map(m => m[1])
  : [];
for (const requiredAbi of ['arm64-v8a', 'armeabi-v7a']) {
  if (!nativeAbis.includes(requiredAbi)) {
    throw new Error(`O APK release não contém a arquitetura obrigatória ${requiredAbi}.`);
  }
}

const apkBytes = readFileSync(apkPath);
const forbiddenPatterns = [
  'whereisfut-release.keystore',
  'signing.properties',
  'key.properties',
  'firebase-adminsdk',
  'service-account',
];
const apkAscii = apkBytes.toString('latin1');
for (const pattern of forbiddenPatterns) {
  if (apkAscii.includes(pattern)) {
    throw new Error(`Arquivo ou segredo proibido detectado no pacote APK: ${pattern}`);
  }
}

const apkSize = statSync(apkPath).size;
const apkSha256 = createHash('sha256').update(apkBytes).digest('hex').toUpperCase();

let changeNotes = '';
if (notesFileArg) {
  changeNotes = readFileSync(resolve(root, notesFileArg), 'utf8').trim();
} else if (notesInlineArg) {
  changeNotes = notesInlineArg.trim();
}

if (!changeNotes) {
  throw new Error(
    'Informe obrigatoriamente a descrição do que foi adicionado nesta atualização usando --notes "<texto>" ou --notes-file <caminho>.'
  );
}

const versionLabel = `${apkVersionName}+${apkVersionCode}`;
const tag = customTag || `v${apkVersionName}`;
const title = customTitle || `WhereIsFut v${apkVersionName} (build ${apkVersionCode})`;
const apkDir = dirname(apkPath);
const namedApkName = `WhereIsFut-v${apkVersionName}+${apkVersionCode}.apk`;
const namedApkPath = join(apkDir, namedApkName);

copyFileSync(apkPath, namedApkPath);
writeFileSync(`${apkPath}.sha256`, `${apkSha256.toLowerCase()}  app-release.apk\n`, 'utf8');
writeFileSync(`${namedApkPath}.sha256`, `${apkSha256.toLowerCase()}  ${namedApkName}\n`, 'utf8');

const releaseNotesMarkdown = [
  `## O que foi adicionado e atualizado (${versionLabel})`,
  '',
  changeNotes,
  '',
  '## Download e instalação no Android',
  '',
  `- Baixe o arquivo **\`${namedApkName}\`** anexado abaixo em **Assets** e abra-o no Android.`,
  '- Assinado com a chave oficial do WhereIsFut: instalações anteriores assinadas pela mesma chave recebem a atualização diretamente, preservando os dados locais.',
  '',
  '## Verificação técnica do APK',
  '',
  '| Item | Valor |',
  '| --- | --- |',
  `| **Versão** | \`${apkVersionName}\` (build \`+${apkVersionCode}\`) |`,
  `| **Pacote Android** | \`${packageName}\` |`,
  `| **Target SDK** | API ${targetSdk} |`,
  `| **Arquiteturas** | \`${nativeAbis.join('`, `')}\` |`,
  `| **Assinatura** | RSA 4096 bits · APK Signature Scheme v2 · Alinhamento 16 KiB |`,
  `| **Tamanho** | ${apkSize.toLocaleString('pt-BR')} bytes |`,
  `| **SHA-256 do APK** | \`${apkSha256}\` |`,
  `| **SHA-256 do Certificado** | \`${apkCertSha256}\` |`,
  '',
].join('\n');

const verificationDir = join(root, '.dart_tool', 'verification');
mkdirSync(verificationDir, {recursive: true});
const safeTag = `${apkVersionName}-${apkVersionCode}`;
const generatedNotesPath = join(verificationDir, `release-${safeTag}-notes.md`);
const auditJsonPath = join(verificationDir, `release-${safeTag}-audit.json`);

writeFileSync(generatedNotesPath, releaseNotesMarkdown, 'utf8');
const auditSummary = {
  tag,
  title,
  repo,
  packageName,
  versionName: apkVersionName,
  versionCode: Number(apkVersionCode),
  targetSdk: Number(targetSdk) || targetSdk,
  nativeAbis,
  apkSize,
  apkSha256,
  certificateSha256: apkCertSha256,
  apkPath,
  namedApkPath,
  generatedNotesPath,
  auditedAt: new Date().toISOString(),
};
writeFileSync(auditJsonPath, `${JSON.stringify(auditSummary, null, 2)}\n`, 'utf8');

console.log(`APK auditado com sucesso: ${namedApkName}`);
console.log(`Versão: ${versionLabel} | Tamanho: ${apkSize} bytes`);
console.log(`SHA-256 do APK: ${apkSha256}`);
console.log(`Notas da release salvas em: ${generatedNotesPath}`);

if (auditOnly) {
  process.exit(0);
}

let releaseExists = false;
try {
  execFileSync('gh', ['release', 'view', tag, '-R', repo], {stdio: 'ignore'});
  releaseExists = true;
} catch {
  releaseExists = false;
}

if (releaseExists) {
  execFileSync(
    'gh',
    ['release', 'upload', tag, namedApkPath, `${namedApkPath}.sha256`, '--clobber', '-R', repo],
    {stdio: 'inherit'}
  );
  execFileSync(
    'gh',
    ['release', 'edit', tag, '--title', title, '--notes-file', generatedNotesPath, '-R', repo],
    {stdio: 'inherit'}
  );
  console.log(`Release ${tag} atualizado no GitHub (${repo}).`);
} else {
  const createArgs = [
    'release',
    'create',
    tag,
    namedApkPath,
    `${namedApkPath}.sha256`,
    '--title',
    title,
    '--notes-file',
    generatedNotesPath,
    '-R',
    repo,
  ];
  if (customTarget) {
    createArgs.push('--target', customTarget);
  }
  execFileSync('gh', createArgs, {stdio: 'inherit'});
  console.log(`Release ${tag} criado no GitHub (${repo}).`);
}
