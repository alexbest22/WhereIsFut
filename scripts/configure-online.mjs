import {execFileSync} from 'node:child_process';
import {createRequire} from 'node:module';
import {fileURLToPath} from 'node:url';
import {resolve,dirname} from 'node:path';
import {writeFileSync,mkdirSync} from 'node:fs';
const project='where-is-fut',packageName='com.whereisfut.where_is_fut';
const require=createRequire(import.meta.url),cli=resolve(dirname(require.resolve('firebase-tools/package.json')),'lib/bin/firebase.js');
const root=fileURLToPath(new URL('../',import.meta.url));
function command(args){
 const result=JSON.parse(execFileSync(process.execPath,[cli,...args,'--project',project,'--json','--non-interactive'],{cwd:root,encoding:'utf8',maxBuffer:4e6}));
 if(result.status!=='success')throw Error('A CLI recusou a configuração. Confira o login e o projeto.');return result.result;
}
let apps=command(['apps:list','ANDROID']);
let app=apps.find(a=>a.packageName===packageName);
if(!app) { app=command(['apps:create','ANDROID','WhereIsFut','--package-name',packageName]); }
const result=command(['apps:sdkconfig','ANDROID',app.appId]);
const config=JSON.parse(result.fileContents);
if(config.project_info.project_id!==project)throw Error('Projeto divergente.');
const android=config.client.find(c=>c.client_info.android_client_info?.package_name===packageName);
if(!android)throw Error('Aplicativo Android divergente.');
const output={FIREBASE_USE_EMULATORS:false,FIREBASE_PROJECT_ID:project,FIREBASE_API_KEY:android.api_key[0].current_key,FIREBASE_APP_ID:android.client_info.mobilesdk_app_id,FIREBASE_MESSAGING_SENDER_ID:config.project_info.project_number};
mkdirSync(resolve(root,'config'),{recursive:true});writeFileSync(resolve(root,'config/firebase.online.json'),JSON.stringify(output,null,2)+'\n');
console.log('Projeto '+project+' configurado em config/firebase.online.json (arquivo local ignorado pelo Git).');
