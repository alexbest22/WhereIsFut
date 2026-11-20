import {execFileSync} from 'node:child_process';
import {createRequire} from 'node:module';
import {fileURLToPath} from 'node:url';
import {resolve,dirname} from 'node:path';
import {existsSync,readFileSync,writeFileSync,mkdirSync} from 'node:fs';
const project='where-is-fut',displayName='WhereIsFut Web';
const require=createRequire(import.meta.url),cli=resolve(dirname(require.resolve('firebase-tools/package.json')),'lib/bin/firebase.js');
const root=fileURLToPath(new URL('../',import.meta.url)),target=resolve(root,'config/firebase.web.json');
function command(args){
 const result=JSON.parse(execFileSync(process.execPath,[cli,...args,'--project',project,'--json','--non-interactive'],{cwd:root,encoding:'utf8',maxBuffer:4e6}));
 if(result.status!=='success')throw Error('A CLI recusou a configuração. Confira o login e o projeto.');return result.result;
}
// A chave do reCAPTCHA v3 é criada no console e informada por variável de ambiente.
const previous=existsSync(target)?JSON.parse(readFileSync(target,'utf8')):{};
const siteKey=process.env.FIREBASE_APPCHECK_WEB_SITE_KEY||previous.FIREBASE_APPCHECK_WEB_SITE_KEY||'';
let app=command(['apps:list','WEB']).find(a=>a.displayName===displayName);
if(!app) { app=command(['apps:create','WEB',displayName]); }
const result=command(['apps:sdkconfig','WEB',app.appId]);
const config=result.sdkConfig??JSON.parse(result.fileContents);
if(config.projectId!==project)throw Error('Projeto divergente.');
if(!String(config.appId).includes(':web:'))throw Error('Aplicativo web divergente.');
const output={FIREBASE_USE_EMULATORS:false,FIREBASE_PROJECT_ID:project,FIREBASE_API_KEY:config.apiKey,FIREBASE_APP_ID:config.appId,FIREBASE_MESSAGING_SENDER_ID:config.messagingSenderId,FIREBASE_APPCHECK_WEB_SITE_KEY:siteKey};
mkdirSync(resolve(root,'config'),{recursive:true});writeFileSync(target,JSON.stringify(output,null,2)+'\n');
console.log('Aplicativo web configurado em config/firebase.web.json (arquivo local ignorado pelo Git).');
if(!siteKey)console.log('Sem FIREBASE_APPCHECK_WEB_SITE_KEY: a web funciona sem App Check enquanto o enforcement estiver desligado. Crie a chave reCAPTCHA v3 antes de ativá-lo.');
