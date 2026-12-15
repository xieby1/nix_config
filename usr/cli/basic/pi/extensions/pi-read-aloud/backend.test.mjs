import assert from 'node:assert/strict';
import { test } from 'node:test';
import { mkdtemp, readFile, realpath, rm, stat } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { setTimeout as sleep } from 'node:timers/promises';

const root = process.env.READ_ALOUD_PACKAGE ?? new URL('.', import.meta.url).pathname;
const { Kokoro } = await import(pathToFileURL(join(root, 'backend.mjs')));
const children = () => readFile(`/proc/${process.pid}/task/${process.pid}/children`, 'utf8');
const modelDir = process.env.READ_ALOUD_MODEL;
assert(modelDir, 'Run through check.nix or set READ_ALOUD_MODEL');

async function fixture(t) {
  const dir = await mkdtemp(join(tmpdir(), 'read-aloud-backend-'));
  const logPath = join(dir, 'native.log');
  const backend = new Kokoro({ modelDir, logPath });
  t.after(async () => { await backend.close(); await rm(dir, { recursive: true, force: true }); });
  return { backend, logPath };
}
function valid(audio) {
  assert(audio.samples instanceof Float32Array);
  assert.equal(audio.sampleRate, 24000);
  assert(audio.samples.length > 2400);
  assert(audio.samples.every(Number.isFinite));
  assert(audio.samples.some(x => Math.abs(x) > 0.01));
}

test('native synthesis stays outside the parent and writes only to its private log', { timeout: 60000 }, async t => {
  const { backend, logPath } = await fixture(t);
  valid(await backend.synthesize('你好，语音准备好了。'));
  const pid = (await children()).trim();
  assert.match(pid, /^\d+$/, 'Expected one speech worker');
  for (const fd of [1, 2]) assert.equal(await realpath(`/proc/${pid}/fd/${fd}`), await realpath(logPath));
  // A mixed sentence can still produce audio when the engine silently drops unknown words.
  for (const text of ['The server manager drinks water.', '检查 tokenizer 和 server。', 'tokenizer', 'NixOS', 'Alt+R']) {
    valid(await backend.synthesize(text));
    assert.equal((await children()).trim(), pid, 'Reuse the warm worker');
  }
  assert(!(await readFile('/proc/self/maps', 'utf8')).includes('libsherpa-onnx'));
  assert.equal((await stat(logPath)).mode & 0o777, 0o600);
});

test('cancel during model loading and synthesize again without a stuck worker', { timeout: 60000 }, async t => {
  const { backend } = await fixture(t);
  const abort = new AbortController();
  const pending = backend.synthesize('你好。', { signal: abort.signal });
  abort.abort();
  await assert.rejects(pending, { name: 'AbortError' });
  valid(await backend.synthesize('Hello again.'));
});

test('reject empty, oversized and pre-cancelled requests before starting native work', async t => {
  const { backend, logPath } = await fixture(t);
  await assert.rejects(backend.synthesize(' '), /empty/i);
  await assert.rejects(backend.synthesize('a'.repeat(601)), /600/);
  await assert.rejects(backend.synthesize('Hello', { signal: AbortSignal.abort() }), { name: 'AbortError' });
  await assert.rejects(stat(logPath), { code: 'ENOENT' });
});

test('bad model paths produce a normal error instead of killing the caller', { timeout: 10000 }, async t => {
  const dir = await mkdtemp(join(tmpdir(), 'read-aloud-missing-'));
  const backend = new Kokoro({ modelDir: join(dir, 'missing'), logPath: join(dir, 'native.log') });
  t.after(async () => { await backend.close(); await rm(dir, { recursive: true, force: true }); });
  await assert.rejects(backend.synthesize('Hello.'), /model|ENOENT/i);
});

test('native worker crashes reject promptly and the next request restarts it', { timeout: 60000 }, async t => {
  const { backend } = await fixture(t);
  const childrenFile = `/proc/${process.pid}/task/${process.pid}/children`;
  const before = new Set((await readFile(childrenFile, 'utf8')).trim().split(/\s+/));
  const pending = backend.synthesize('This request will be interrupted.');
  const rejected = assert.rejects(pending, /exited|disconnected/);
  await assert.rejects(backend.synthesize('Do not queue unlimited work.'), /busy/);
  const children = (await readFile(childrenFile, 'utf8')).trim().split(/\s+/);
  const pid = children.find(pid => pid && !before.has(pid));
  assert(pid, 'A separate worker must exist');
  process.kill(Number(pid), 'SIGKILL');
  await rejected;
  valid(await backend.synthesize('Recovered.'));
  await backend.close();
  assert.equal((await readFile(childrenFile, 'utf8')).trim(), [...before].join(' ').trim());
});

test('five idle minutes reap the worker, but never interrupt synthesis or prevent reuse', { timeout: 60000 }, async t => {
  const { backend } = await fixture(t);
  const before = await children();
  t.mock.timers.enable({ apis: ['setTimeout'] });
  valid(await backend.synthesize('First.'));
  const warm = await children();
  assert.notEqual(warm, before);
  t.mock.timers.tick(299_999);
  const pending = backend.synthesize('Still speaking.');
  t.mock.timers.tick(300_000);
  valid(await pending);
  t.mock.timers.tick(299_999);
  assert.equal(await children(), warm);
  t.mock.timers.tick(1);
  for (let i = 0; i < 100 && await children() !== before; i++) await sleep(20);
  assert.equal(await children(), before);
  valid(await backend.synthesize('重新开始。'));
});

test('close rejects pending synthesis and reaps the child', { timeout: 10000 }, async t => {
  const { backend } = await fixture(t);
  const pending = backend.synthesize('This request is cancelled by shutdown.');
  const rejected = assert.rejects(pending, { name: 'AbortError' });
  await backend.close();
  await rejected;
});
