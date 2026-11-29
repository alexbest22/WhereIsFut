// Conferência em tela da versão web: serve o build, abre Edge/Chrome sem janela
// pelo protocolo de depuração (CDP) e executa um roteiro JSON de passos.
// Uso: node scripts/web-screen.mjs --steps <roteiro.json> --prefix <prefixo>
//      [--root build/web | --url http://127.0.0.1:<porta>] [--port 5500]
//      [--out .dart_tool/verification] [--profile <pasta>] [--browser <exe>]
//      [--autoplay gesture] (política real do navegador para som; padrão: liberado)
//      [--device iphone] (agente e plataforma do iPhone, com toque: o Flutter web passa a se comportar como no iOS)
//      [--device android] (agente e plataforma de um celular Android, com toque: o site oferece o APK)
import {spawn} from 'node:child_process';
import {createServer} from 'node:http';
import {existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {extname, join, normalize, resolve} from 'node:path';

const args = Object.fromEntries(process.argv.slice(2).reduce((pairs, value, index, list) => {
  if (value.startsWith('--')) pairs.push([value.slice(2), list[index + 1] ?? '']);
  return pairs;
}, []));
if (!args.steps || !args.prefix) throw Error('Informe --steps <roteiro.json> e --prefix <prefixo>.');
const out = resolve(args.out ?? '.dart_tool/verification');
// {ts} gera um sufixo único por execução, para e-mails de contas temporárias.
const runId = Date.now().toString(36);
// {hora} (HH:mm atual) e {data+N} (dd/MM/aaaa daqui a N dias) criam partidas distintas a cada execução.
const pad = (n) => String(n).padStart(2, '0'), started = new Date();
const steps = JSON.parse(readFileSync(args.steps, 'utf8').replaceAll('{ts}', runId)
  .replaceAll('{hora}', `${pad(started.getHours())}:${pad(started.getMinutes())}`)
  .replace(/\{data\+(\d+)\}/g, (_, days) => {
    const d = new Date(started.getTime() + Number(days) * 86400000);
    return `${pad(d.getDate())}/${pad(d.getMonth() + 1)}/${d.getFullYear()}`;
  }));
const emulatorProject = args.project ?? 'demo-whereisfut';
const authEmulator = 'http://127.0.0.1:9099', firestoreEmulator = 'http://127.0.0.1:8080';
mkdirSync(out, {recursive: true});
const sleep = (ms) => new Promise((done) => setTimeout(done, ms));

// Servidor estático com retorno para index.html, como no Firebase Hosting.
const types = {'.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json',
  '.png': 'image/png', '.ico': 'image/x-icon', '.wasm': 'application/wasm', '.otf': 'font/otf', '.ttf': 'font/ttf',
  '.wav': 'audio/wav', '.css': 'text/css', '.map': 'application/json', '.txt': 'text/plain'};
let server;
let base = args.url;
if (!base) {
  const root = resolve(args.root ?? 'build/web');
  if (!existsSync(join(root, 'index.html'))) throw Error(`Build web não encontrado em ${root}.`);
  server = createServer((request, response) => {
    const path = normalize(decodeURIComponent(new URL(request.url, 'http://x').pathname)).replace(/^([/\\])+/, '');
    let file = resolve(root, path);
    if (!file.startsWith(root) || !existsSync(file) || statSync(file).isDirectory()) file = join(root, 'index.html');
    response.writeHead(200, {'content-type': types[extname(file)] ?? 'application/octet-stream', 'cache-control': 'no-cache'});
    response.end(readFileSync(file));
  });
  const port = Number(args.port ?? 5500);
  await new Promise((done, fail) => server.once('error', fail).listen(port, '127.0.0.1', done));
  base = `http://127.0.0.1:${port}`;
}

// Navegador isolado: perfil temporário, salvo quando --profile for informado.
const candidates = [args.browser, process.env.WEB_SCREEN_BROWSER,
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
  'C:/Program Files/Microsoft/Edge/Application/msedge.exe'].filter(Boolean);
const browserPath = candidates.find((path) => existsSync(path));
if (!browserPath) throw Error('Chrome ou Edge não encontrado; informe --browser.');
const profile = args.profile ? resolve(args.profile) : mkdtempSync(join(tmpdir(), 'whereisfut-web-'));
// Sem --cdp-port, o navegador escolhe uma porta livre e a informa em
// DevToolsActivePort no perfil. Uma porta fixa faria duas execuções paralelas
// (outro worktree ou outro agente) controlarem o mesmo navegador.
const portFile = join(profile, 'DevToolsActivePort');
rmSync(portFile, {force: true});
let cdpPort = args['cdp-port'] ? Number(args['cdp-port']) : 0;
const browser = spawn(browserPath, ['--headless=new', `--remote-debugging-port=${cdpPort}`, `--user-data-dir=${profile}`,
  '--no-first-run', '--no-default-browser-check', '--disable-extensions',
  // --autoplay gesture mantém a exigência de gesto para tocar som, como no uso real.
  args.autoplay === 'gesture' ? '--autoplay-policy=document-user-activation-required' : '--autoplay-policy=no-user-gesture-required',
  'about:blank'], {stdio: 'ignore'});

let target;
for (let i = 0; i < 60 && !target; i++) {
  await sleep(500);
  try {
    if (!cdpPort) cdpPort = Number(readFileSync(portFile, 'utf8').split('\n')[0]);
    const list = await (await fetch(`http://127.0.0.1:${cdpPort}/json/list`)).json();
    target = list.find((item) => item.type === 'page');
  } catch { /* navegador ainda iniciando */ }
}
if (!target) throw Error('O navegador não abriu a porta de depuração.');

const socket = new WebSocket(target.webSocketDebuggerUrl);
await new Promise((done, fail) => { socket.onopen = done; socket.onerror = fail; });
let nextId = 0;
// Cada linha do console registra o passo em execução (#n), para localizar a origem.
let stepNumber = 0;
const pending = new Map(), console_ = [];
// Arquivo a entregar no próximo seletor de arquivos aberto pela página.
let pendingFile;
socket.onmessage = ({data}) => {
  const message = JSON.parse(data);
  if (message.id && pending.has(message.id)) {
    const {done, fail} = pending.get(message.id);
    pending.delete(message.id);
    message.error ? fail(Error(message.error.message)) : done(message.result);
  } else if (message.method === 'Runtime.consoleAPICalled') {
    const text = message.params.args.map((a) => a.value ?? a.description ?? '').join(' ');
    console_.push(`#${stepNumber} [${message.params.type}] ${text}`);
  } else if (message.method === 'Runtime.exceptionThrown') {
    const details = message.params.exceptionDetails;
    console_.push(`#${stepNumber} [exception] ${details.exception?.description ?? details.text}`);
  } else if (message.method === 'Page.fileChooserOpened' && pendingFile) {
    const files = [pendingFile];
    pendingFile = undefined;
    cdp('DOM.setFileInputFiles', {files, backendNodeId: message.params.backendNodeId})
      .catch((error) => console_.push(`#${stepNumber} [exception] seletor de arquivo: ${error.message}`));
  } else if (message.method === 'Log.entryAdded') {
    console_.push(`#${stepNumber} [${message.params.entry.level}] ${message.params.entry.text}`);
  }
};
const cdp = (method, params = {}) => new Promise((done, fail) => {
  const id = ++nextId;
  pending.set(id, {done, fail});
  socket.send(JSON.stringify({id, method, params}));
});
const evaluate = async (expression) => {
  const result = await cdp('Runtime.evaluate', {expression, returnByValue: true, awaitPromise: true});
  if (result.exceptionDetails) throw Error(result.exceptionDetails.text);
  return result.result.value;
};
for (const domain of ['Page', 'Runtime', 'Log', 'Network']) await cdp(`${domain}.enable`);
// O aviso do emulador do Authentication cobre a parte de baixo da tela e intercepta
// toques em folhas inferiores; só existe com emuladores e é ocultado nas capturas.
await cdp('Page.addScriptToEvaluateOnNewDocument', {source: "addEventListener('DOMContentLoaded', () => { const s = document.createElement('style'); s.textContent = '.firebase-emulator-warning { display: none !important; }'; document.head.append(s); });"});

// 360 × 640 lógicos com densidade 1,5 equivalem aos 540 × 960 px do AVD de referência.
let viewport = {width: 360, height: 640, deviceScaleFactor: 1.5, mobile: true};
const applyViewport = () => cdp('Emulation.setDeviceMetricsOverride', viewport);
await applyViewport();
// O Flutter web reconhece o iOS por navigator.platform e pelo agente. Não reproduz
// os gestos do próprio Safari: só o comportamento do app quando ele se vê num iPhone.
if (args.device === 'iphone') {
  await cdp('Emulation.setUserAgentOverride', {platform: 'iPhone',
    userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1'});
  await cdp('Emulation.setTouchEmulationEnabled', {enabled: true, maxTouchPoints: 5});
} else if (args.device === 'android') {
  // O Flutter web vê o Android pelo agente com "Android" numa plataforma Linux.
  await cdp('Emulation.setUserAgentOverride', {platform: 'Linux armv8l',
    userAgent: 'Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36'});
  await cdp('Emulation.setTouchEmulationEnabled', {enabled: true, maxTouchPoints: 5});
} else if (args.device) throw Error(`Dispositivo desconhecido: ${args.device}.`);
// Downloads da página vão para uma pasta própria do roteiro.
const downloads = join(out, `${args.prefix}-downloads`);
rmSync(downloads, {recursive: true, force: true});
mkdirSync(downloads, {recursive: true});
await cdp('Page.setDownloadBehavior', {behavior: 'allow', downloadPath: downloads});

// Liga a árvore de acessibilidade do Flutter, que expõe rótulos e campos no DOM.
async function enableSemantics() {
  for (let i = 0; i < 120; i++) {
    const state = await evaluate(`(() => {
      if (document.querySelector('flt-semantics')) return 'on';
      const placeholder = document.querySelector('flt-semantics-placeholder');
      // No modo celular (Android/iOS) o Flutter só liga a acessibilidade com um
      // clique no centro exato do marcador, como o do VoiceOver; click() usa (0, 0).
      if (placeholder) {
        const r = placeholder.getBoundingClientRect();
        placeholder.dispatchEvent(new MouseEvent('click', {bubbles: true, clientX: r.left + r.width / 2, clientY: r.top + r.height / 2}));
        return 'clicked';
      }
      return 'loading';
    })()`);
    if (state === 'on') return;
    await sleep(500);
  }
  throw Error('A árvore de acessibilidade do Flutter não apareceu.');
}

// Nós semânticos podem ser flt-semantics, h1–h6, links ou campos; todos têm o id prefixado.
const nodesScript = `(() => [...document.querySelectorAll('[id^="flt-semantic-node-"], input, textarea')].map((el) => {
  const r = el.getBoundingClientRect();
  const own = [...el.childNodes].filter((n) => n.nodeType === 3 || (n.nodeType === 1 && n.tagName === 'SPAN'))
    .map((n) => n.textContent).join(' ').trim();
  return {tag: el.tagName.toLowerCase(), role: el.getAttribute('role') ?? '', label: (el.getAttribute('aria-label') ?? own).trim(),
    value: el.type === 'password' ? (el.value ? '***' : '') : el.value ?? '', focused: document.activeElement === el,
    x: Math.round(r.x), y: Math.round(r.y), w: Math.round(r.width), h: Math.round(r.height)};
}).filter((n) => n.w > 0 && n.h > 0))()`;
const clean = (text) => text.normalize('NFC').replace(/\s+/g, ' ').trim().toLowerCase();
async function find(text, last = false) {
  const wanted = clean(text), nodes = await evaluate(nodesScript);
  const inside = nodes.filter((n) => n.y + n.h > 0 && n.y < viewport.height && n.label);
  const exact = inside.filter((n) => clean(n.label) === wanted);
  const partial = inside.filter((n) => clean(n.label).includes(wanted));
  // last: entre rótulos repetidos (título e botão), o mais abaixo na tela.
  const found = exact.length ? exact : partial;
  if (last) return found.sort((a, b) => b.y - a.y)[0];
  return found.sort((a, b) => a.w * a.h - b.w * b.h)[0];
}
async function waitFor(text, timeout = 20000, last = false) {
  for (const end = Date.now() + timeout; Date.now() < end; await sleep(400)) {
    // Uma lista de rótulos aceita o primeiro que aparecer (ex.: "Adicionar foto" ou "Alterar foto").
    for (const option of [text].flat()) {
      const node = await find(option, last);
      if (node) return node;
    }
  }
  throw Error(`Texto não encontrado na tela: "${text}".`);
}
async function tapAt(x, y) {
  // Sai do ponto antes de tocar: dois toques seguidos no mesmo lugar (como "Voltar"
  // duas vezes) não chegam ao Flutter sem um movimento entre eles.
  await cdp('Input.dispatchMouseEvent', {type: 'mouseMoved', x: viewport.width - 2, y: viewport.height - 2});
  for (const type of ['mouseMoved', 'mousePressed', 'mouseReleased']) {
    await cdp('Input.dispatchMouseEvent', {type, x, y, button: 'left', clickCount: 1});
  }
  // Tira o ponteiro de cima do botão para não abrir a dica (tooltip) na tela seguinte.
  await cdp('Input.dispatchMouseEvent', {type: 'mouseMoved', x: viewport.width - 2, y: viewport.height - 2});
}
function emulatorOnly() {
  if (!/^http:\/\/(127\.0\.0\.1|localhost):/.test(base) && !args['allow-emulator-actions']) {
    throw Error('Ações de conta só podem rodar contra o app servido localmente com emuladores.');
  }
}
async function emulatorFetch(url, init = {}) {
  const response = await fetch(url, init);
  if (!response.ok) throw Error(`Emulador respondeu ${response.status} em ${url}.`);
  return response.headers.get('content-type')?.includes('json') ? response.json() : response.text();
}

// Remove somente a conta temporária do roteiro e os documentos informados.
async function cleanup({email, password, documents = []}) {
  emulatorOnly();
  const login = await emulatorFetch(`${authEmulator}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo`, {
    method: 'POST', headers: {'content-type': 'application/json'},
    body: JSON.stringify({email, password, returnSecureToken: true})});
  for (const path of documents) {
    await emulatorFetch(`${firestoreEmulator}/v1/projects/${emulatorProject}/databases/(default)/documents/${path.replace('{uid}', login.localId)}`,
      {method: 'DELETE', headers: {authorization: 'Bearer owner'}});
  }
  await emulatorFetch(`${authEmulator}/identitytoolkit.googleapis.com/v1/accounts:delete?key=demo`, {
    method: 'POST', headers: {'content-type': 'application/json'}, body: JSON.stringify({idToken: login.idToken})});
}

const report = [], cleaned = new Set();
// Comentários não são ações; linhas extras do relatório também não são passos.
const totalSteps = steps.filter((step) => Object.keys(step).some((key) => key !== 'note')).length;
let completedSteps = 0;
let failure;
try {
  for (const step of steps) {
    const entry = Object.entries(step).find(([key]) => key !== 'note');
    stepNumber++;
    if (!entry) continue;
    const [action, value] = entry;
    // Senhas, mesmo de contas temporárias, não vão para os registros.
    const shown = step.secret ? '***' : action === 'cleanup' ? {...value, password: '***'} : value;
    report.push(`#${stepNumber} ${action}: ${typeof shown === 'string' ? shown : JSON.stringify(shown)}`);
    // --verbose mostra o andamento, útil para achar um passo que não termina.
    if ('verbose' in args) console.log(report.at(-1));
    if (action === 'goto' || action === 'reload') {
      if (action === 'goto') await cdp('Page.navigate', {url: new URL(value, base).href});
      else await cdp('Page.reload', {ignoreCache: false});
      await sleep(1500);
      if (step.semantics !== false) await enableSemantics();
    } else if (action === 'wait') await sleep(Number(value));
    else if (action === 'waitText') await waitFor(value, step.timeout);
    else if (action === 'tap') {
      const node = await waitFor(value, step.timeout, step.last);
      await tapAt(node.x + node.w / 2, node.y + node.h / 2);
      await sleep(step.after ?? 600);
    } else if (action === 'type') {
      // Confirma o texto digitado, como a conferência do XML no Android. O Flutter
      // pode recriar o campo ao focar; um campo ainda vazio recebe nova digitação.
      let typed;
      for (let attempt = 0; attempt < 2 && typed !== value; attempt++) {
        await cdp('Input.insertText', {text: value});
        for (let i = 0; i < 10 && typed !== value; i++) {
          await sleep(200);
          typed = await evaluate('document.activeElement?.value ?? null');
        }
        if (typed !== '') break;
      }
      if (typed !== value) {
        throw Error(step.secret
          ? 'Texto digitado divergente no campo secreto.'
          : `Texto digitado divergente: esperado "${value}", obtido "${typed}".`);
      }
    } else if (action === 'clear') {
      await evaluate(`(() => { const el = document.activeElement; if (el && 'value' in el) { el.select(); } })()`);
      await cdp('Input.dispatchKeyEvent', {type: 'keyDown', key: 'Backspace', code: 'Backspace', windowsVirtualKeyCode: 8});
      await cdp('Input.dispatchKeyEvent', {type: 'keyUp', key: 'Backspace', code: 'Backspace', windowsVirtualKeyCode: 8});
    } else if (action === 'scroll') {
      await cdp('Input.dispatchMouseEvent', {type: 'mouseWheel', x: viewport.width / 2, y: viewport.height / 2, deltaX: 0, deltaY: Number(value)});
      await sleep(700);
    } else if (action === 'drag') {
      // Arrasta de from até to ([x, y] lógicos) em passos, como um dedo; serve
      // para o gesto de voltar pela lateral da transição do iOS. "release": false
      // segura no meio (para uma captura) e "press": false continua dali.
      const [[x0, y0], [x1, y1]] = [value.from, value.to], count = value.steps ?? 12;
      if (value.press !== false) {
        await cdp('Input.dispatchMouseEvent', {type: 'mouseMoved', x: x0, y: y0});
        await cdp('Input.dispatchMouseEvent', {type: 'mousePressed', x: x0, y: y0, button: 'left', clickCount: 1});
      }
      for (let i = 1; i <= count; i++) {
        const x = x0 + (x1 - x0) * i / count, y = y0 + (y1 - y0) * i / count;
        await cdp('Input.dispatchMouseEvent', {type: 'mouseMoved', x, y, button: 'left', buttons: 1});
        await sleep(16);
      }
      if (value.release !== false) {
        await cdp('Input.dispatchMouseEvent', {type: 'mouseReleased', x: x1, y: y1, button: 'left', clickCount: 1});
      }
      await sleep(step.after ?? 900);
    } else if (action === 'shot') {
      const {data} = await cdp('Page.captureScreenshot', {format: 'png'});
      writeFileSync(join(out, `${args.prefix}-${value}.png`), Buffer.from(data, 'base64'));
      writeFileSync(join(out, `${args.prefix}-${value}.json`), JSON.stringify(await evaluate(nodesScript), null, 2));
    } else if (action === 'offline') {
      await cdp('Network.emulateNetworkConditions', {offline: Boolean(value), latency: 0, downloadThroughput: -1, uploadThroughput: -1});
    } else if (action === 'textScale') {
      // O Flutter web calcula a escala pelo tamanho de fonte da raiz (16 px = 1,0).
      await evaluate(`document.documentElement.style.fontSize = '${16 * Number(value)}px'`);
      await sleep(800);
    } else if (action === 'viewport') {
      viewport = {...viewport, ...value};
      await applyViewport();
      await sleep(800);
    } else if (action === 'file') {
      // O próximo seletor de arquivos recebe este arquivo em vez de abrir a janela.
      const file = resolve(value);
      if (!existsSync(file)) throw Error(`Arquivo não encontrado: ${value}.`);
      pendingFile = file;
      await cdp('Page.setInterceptFileChooserDialog', {enabled: true});
    } else if (action === 'download') {
      // Aguarda o arquivo baixado pela página e confere o tipo pelo cabeçalho.
      const file = join(downloads, value);
      const end = Date.now() + (step.timeout ?? 15000);
      while (!existsSync(file) && Date.now() < end) await sleep(300);
      if (!existsSync(file)) throw Error(`Download não encontrado: ${value} (pasta: ${readdirSync(downloads).join(', ') || 'vazia'}).`);
      const head = readFileSync(file).subarray(0, 8).toString('latin1');
      if (step.png && !head.includes('PNG')) throw Error(`${value} não é PNG.`);
      report.push(`   download: ${value} (${statSync(file).size} bytes)`);
    } else if (action === 'eval') {
      // Expressão na página; com expect, o resultado (JSON) precisa ser igual.
      const result = await evaluate(value);
      report.push(`   resultado: ${JSON.stringify(result)}`);
      if ('expect' in step && JSON.stringify(result) !== JSON.stringify(step.expect)) {
        throw Error(`Resultado divergente: esperado ${JSON.stringify(step.expect)}, obtido ${JSON.stringify(result)}.`);
      }
    } else if (action === 'confirmEmail') {
      emulatorOnly();
      const {oobCodes = []} = await emulatorFetch(`${authEmulator}/emulator/v1/projects/${emulatorProject}/oobCodes`);
      const code = oobCodes.filter((c) => c.email === value && c.requestType === 'VERIFY_EMAIL').at(-1);
      if (!code) throw Error(`Nenhum link de confirmação para ${value} no emulador.`);
      await emulatorFetch(code.oobLink);
    } else if (action === 'cleanup') {
      await cleanup(value);
      cleaned.add(step);
    } else throw Error(`Passo desconhecido: ${action}.`);
    completedSteps++;
  }
} catch (error) {
  failure = error;
  try {
    const {data} = await cdp('Page.captureScreenshot', {format: 'png'});
    writeFileSync(join(out, `${args.prefix}-falha.png`), Buffer.from(data, 'base64'));
    writeFileSync(join(out, `${args.prefix}-falha.json`), JSON.stringify(await evaluate(nodesScript), null, 2));
  } catch { /* página indisponível */ }
  // A limpeza do roteiro roda mesmo quando um passo anterior falhou.
  for (const step of steps.filter((s) => s.cleanup && !cleaned.has(s))) {
    try { await cleanup(step.cleanup); report.push('cleanup após falha: OK'); }
    catch (problem) { report.push(`cleanup após falha: ${problem.message}`); }
  }
} finally {
  writeFileSync(join(out, `${args.prefix}-console.log`), console_.join('\n') + '\n');
  writeFileSync(join(out, `${args.prefix}-passos.log`), report.join('\n') + (failure ? `\nFALHA: ${failure.message}\n` : '\nOK\n'));
  socket.close();
  browser.kill();
  server?.close();
  if (!args.profile) { await sleep(500); try { rmSync(profile, {recursive: true, force: true}); } catch { /* arquivo em uso */ } }
}

const alerts = console_.filter((line) => /Unhandled Exception|EXCEPTION CAUGHT|RenderFlex|Uncaught|\[exception\]|FATAL/i.test(line));
console.log(`Passos concluídos: ${completedSteps}/${totalSteps}. Evidências em ${out} com prefixo ${args.prefix}.`);
if (alerts.length) console.log(`Alertas no console (${alerts.length}):\n${alerts.join('\n')}`);
if (failure) { console.error(`FALHA: ${failure.message}`); process.exit(1); }
if (alerts.length) process.exit(2);
