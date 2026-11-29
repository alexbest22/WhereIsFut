import {before,after,test} from 'node:test';
import {readFileSync} from 'node:fs';
import {initializeTestEnvironment,assertSucceeds,assertFails} from '@firebase/rules-unit-testing';
import {doc,getDoc,getDocs,collection,setDoc,updateDoc,deleteDoc,writeBatch,serverTimestamp,Timestamp,Bytes} from 'firebase/firestore';
import {profile,group,invite,join,op} from '../support/spark-client.mjs';
// Fotos de perfil visíveis aos integrantes ativos do grupo (groups/{g}/fotos/{uid}).
let env;
const db=uid=>uid?env.authenticatedContext(uid,{email_verified:true}).firestore():env.unauthenticatedContext().firestore();
const foto=(d,g,u)=>doc(d,'groups/'+g+'/fotos/'+u);
const mem=(d,g,u)=>doc(d,'groups/'+g+'/members/'+u);
const endpoint=(process.env.FIRESTORE_EMULATOR_HOST||'127.0.0.1:8080').split(':'),projectId=process.env.FIREBASE_EMULATOR_PROJECT_ID||'demo-whereisfut';
if(endpoint.length!==2||endpoint[0]!=='127.0.0.1'||!Number.isInteger(Number(endpoint[1]))||Number(endpoint[1])<1||Number(endpoint[1])>65535||!projectId.startsWith('demo-'))throw Error('Use somente emuladores locais em projeto demo.');
before(async()=>{env=await initializeTestEnvironment({projectId,firestore:{host:endpoint[0],port:Number(endpoint[1]),rules:readFileSync('firestore.rules','utf8')}});});
after(async()=>env?.cleanup());
const jpeg=(n=6)=>Bytes.fromUint8Array(Uint8Array.from([255,216,255,224,...Array(Math.max(0,n-4)).fill(0)]));
const photo=(extra={})=>({jpeg:jpeg(),mime:'image/jpeg',width:512,height:512,atualizadoEm:serverTimestamp(),...extra});
async function scenario() {
 const owner='dono-'+op(),a='jogador-'+op(),b='jogador-'+op(),out='fora-'+op();
 for(const u of [owner,a,b,out]) await profile(db(u),u,'ala');
 const g=await group(db(owner),owner);
 for(const u of [a,b]) await join(db(u),u,await invite(db(owner),owner,g));
 return {owner,a,b,out,g};
}

test('o titular publica a própria foto e só integrantes ativos a veem',async()=>{
 const s=await scenario();
 await assertSucceeds(setDoc(foto(db(s.a),s.g,s.a),photo()));
 await assertSucceeds(getDoc(foto(db(s.b),s.g,s.a)));
 await assertSucceeds(getDoc(foto(db(s.owner),s.g,s.a)));
 await assertSucceeds(getDoc(foto(db(s.a),s.g,s.a)));
 await assertFails(getDoc(foto(db(s.out),s.g,s.a)));
 await assertFails(getDoc(foto(db(),s.g,s.a)));
 // Sem listagem: o app lê as fotos de quem está na tela.
 await assertFails(getDocs(collection(db(s.b),'groups/'+s.g+'/fotos')));
 // Atualizar a própria foto continua permitido.
 await assertSucceeds(setDoc(foto(db(s.a),s.g,s.a),photo({jpeg:jpeg(40)})));
});

test('negar foto de outra pessoa, formato inválido e conta sem e-mail confirmado',async()=>{
 const s=await scenario();
 await assertFails(setDoc(foto(db(s.b),s.g,s.a),photo()));
 await assertFails(setDoc(foto(db(s.owner),s.g,s.a),photo()));
 await assertFails(setDoc(foto(db(s.out),s.g,s.out),photo()));
 for(const extra of [{mime:'image/png'},{width:256},{height:1024},{atualizadoEm:Timestamp.fromMillis(1)},{extra:true},
  {jpeg:Bytes.fromUint8Array(Uint8Array.from([137,80,78,71,0,0]))},{jpeg:jpeg(65537)},{jpeg:'texto'}])
  await assertFails(setDoc(foto(db(s.a),s.g,s.a),photo(extra)));
 const pending=env.authenticatedContext(s.a,{email_verified:false}).firestore();
 await assertFails(setDoc(foto(pending,s.g,s.a),photo()));
 await assertSucceeds(setDoc(foto(db(s.a),s.g,s.a),photo()));
 await assertFails(getDoc(foto(env.authenticatedContext(s.b,{email_verified:false}).firestore(),s.g,s.a)));
});

test('quem sai ou é removido deixa de aparecer e de ver as fotos do grupo',async()=>{
 const s=await scenario();
 for(const u of [s.a,s.b]) await assertSucceeds(setDoc(foto(db(u),s.g,u),photo()));
 // Saída: a cópia continua guardada, mas ninguém a lê; o titular não grava outra.
 await assertSucceeds(updateDoc(mem(db(s.a),s.g,s.a),{ativo:false}));
 await assertFails(getDoc(foto(db(s.b),s.g,s.a)));
 await assertFails(getDoc(foto(db(s.owner),s.g,s.a)));
 await assertFails(getDoc(foto(db(s.a),s.g,s.b)));
 await assertFails(setDoc(foto(db(s.a),s.g,s.a),photo()));
 await assertSucceeds(deleteDoc(foto(db(s.a),s.g,s.a)));
 // Remoção pelo responsável: o mesmo vale para quem foi removido.
 await assertSucceeds(updateDoc(mem(db(s.owner),s.g,s.b),{ativo:false}));
 await assertFails(getDoc(foto(db(s.owner),s.g,s.b)));
});

test('apagar a cópia como titular ou responsável e negar a outro jogador',async()=>{
 const s=await scenario();
 for(const u of [s.a,s.b]) await assertSucceeds(setDoc(foto(db(u),s.g,u),photo()));
 await assertFails(deleteDoc(foto(db(s.b),s.g,s.a)));
 await assertFails(deleteDoc(foto(db(s.out),s.g,s.a)));
 await assertSucceeds(deleteDoc(foto(db(s.owner),s.g,s.a)));
 await assertSucceeds(deleteDoc(foto(db(s.b),s.g,s.b)));
 const gone=await env.withSecurityRulesDisabled(async c=>(await getDoc(doc(c.firestore(),'groups/'+s.g+'/fotos/'+s.a))).exists());
 if(gone) throw Error('A cópia deveria ter sido apagada.');
});

test('excluir a conta apaga as cópias da foto no mesmo lote dos vínculos',async()=>{
 const s=await scenario(),d=db(s.a);
 await assertSucceeds(setDoc(foto(d,s.g,s.a),photo()));
 const b=writeBatch(d);
 b.update(mem(d,s.g,s.a),{ativo:false,nomeExibicao:'Conta excluída'});
 b.delete(foto(d,s.g,s.a));
 await assertSucceeds(b.commit());
 await assertFails(getDoc(foto(db(s.b),s.g,s.a)));
 const left=await env.withSecurityRulesDisabled(async c=>(await getDoc(doc(c.firestore(),'groups/'+s.g+'/fotos/'+s.a))).exists());
 if(left) throw Error('A cópia deveria ter sido apagada com a conta.');
});
