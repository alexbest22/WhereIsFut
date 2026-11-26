import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {test} from 'node:test';
import {runInNewContext} from 'node:vm';

// Executa o laço real do CLI após a preparação do navegador, com I/O simulado.
// Assim, uma regressão no contador ou no tratamento de falhas é observada sem
// abrir um navegador nem conectar aos emuladores.
const source = readFileSync(new URL('../../scripts/web-screen.mjs', import.meta.url), 'utf8');
const marker = 'const report = [], cleaned = new Set();';
assert.ok(source.includes(marker), 'O laço do roteiro precisa estar disponível para o teste.');
const execution = source.slice(source.indexOf(marker));

async function runSteps(steps, {typedValue} = {}) {
  const output = [], exits = [], files = new Map();
  let cleanups = 0, downloads = 0;
  const context = {
    steps, args: {prefix: 'relatorio-teste', profile: 'perfil-simulado'},
    out: '/evidencias', downloads: '/downloads', stepNumber: 0,
    console_: [], nodesScript: 'nodes', Buffer,
    console: {log: (message) => output.push(message), error: (message) => output.push(message)},
    process: {exit: (code) => exits.push(code)},
    join: (...parts) => parts.join('/'),
    writeFileSync: (file, data) => files.set(file, data),
    existsSync: () => { downloads++; return true; },
    readFileSync: () => Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    statSync: () => ({size: 8}), readdirSync: () => [],
    sleep: async () => {},
    evaluate: async (expression) => expression === 'nodes' ? []
      : expression === 'document.activeElement?.value ?? null' ? typedValue
      : expression === 'true',
    cdp: async () => ({data: Buffer.from('captura-simulada').toString('base64')}),
    cleanup: async () => { cleanups++; },
    socket: {close() {}}, browser: {kill() {}}, server: undefined,
  };
  await runInNewContext(`(async () => {${execution}\n})()`, context, {timeout: 1000});
  return {output: output.join('\n'), exits, files, cleanups, downloads};
}

test('conta ações concluídas sem contar comentários nem linhas de resultado', async () => {
  const result = await runSteps([
    {note: 'Preparação do cenário.'},
    {wait: 0},
    {eval: 'true', expect: true},
    {download: 'carta.png', png: true},
    {note: 'Cenário terminado.'},
  ]);
  assert.match(result.output, /Passos concluídos: 3\/3\./);
  assert.deepEqual(result.exits, []);
  const log = result.files.get('/evidencias/relatorio-teste-passos.log');
  assert.match(log, /resultado: true/);
  assert.match(log, /download: carta\.png \(8 bytes\)/);
  assert.match(log, /#4 download:/, 'A numeração deve preservar a posição no roteiro.');
  assert.match(log, /\nOK\n$/);
});

test('uma ação com falha e o cleanup de recuperação não aumentam as concluídas', async () => {
  const result = await runSteps([
    {note: 'Cenário com falha.'},
    {wait: 0},
    {eval: 'false', expect: true},
    {download: 'nao-executado.png', png: true},
    {cleanup: {email: 'temporario@example.test', password: 'valor-simulado'}},
  ]);
  assert.match(result.output, /Passos concluídos: 1\/4\./);
  assert.deepEqual(result.exits, [1]);
  assert.equal(result.downloads, 0, 'A execução deve parar na primeira falha.');
  assert.equal(result.cleanups, 1, 'A limpeza precisa continuar após a falha.');
  const log = result.files.get('/evidencias/relatorio-teste-passos.log');
  assert.match(log, /cleanup após falha: OK/);
  assert.match(log, /FALHA: Resultado divergente/);
  assert.doesNotMatch(log, /valor-simulado/);
});

test('um roteiro só com comentários informa zero ações executáveis', async () => {
  const result = await runSteps([{note: 'Sem ações.'}, {}]);
  assert.match(result.output, /Passos concluídos: 0\/0\./);
  assert.deepEqual(result.exits, []);
});

test('falha de digitação secreta não registra o valor esperado nem o recebido', async () => {
  const expected = 'segredo-completo-do-cenario', received = 'segredo-incompleto';
  const result = await runSteps([{type: expected, secret: true}], {typedValue: received});
  assert.match(result.output, /Passos concluídos: 0\/1\./);
  assert.deepEqual(result.exits, [1]);
  const log = result.files.get('/evidencias/relatorio-teste-passos.log');
  assert.match(log, /type: \*\*\*/);
  assert.match(log, /Texto digitado divergente no campo secreto/);
  for (const text of [result.output, log]) {
    assert.ok(!text.includes(expected), 'O valor esperado deve ficar protegido.');
    assert.ok(!text.includes(received), 'O valor recebido deve ficar protegido.');
  }
});
