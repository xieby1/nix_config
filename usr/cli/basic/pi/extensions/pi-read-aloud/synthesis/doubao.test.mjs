import assert from 'node:assert/strict';
import { test } from 'node:test';
import { createServer } from 'node:http';
import { once } from 'node:events';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { setTimeout as sleep } from 'node:timers/promises';

const root = process.env.READ_ALOUD_PACKAGE ?? new URL('..', import.meta.url).pathname;
const { Doubao } = await import(pathToFileURL(join(root, 'synthesis/doubao.mjs')));

async function serve(t, handler) {
  const server = createServer(handler);
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => server.closeAllConnections?.() ?? server.close());
  return `http://127.0.0.1:${server.address().port}/tts`;
}

const pcm = samples => Buffer.from(new Int16Array(samples).buffer).toString('base64');

test('sends the documented request and decodes streamed PCM', async t => {
  let request;
  const endpoint = await serve(t, async (req, res) => {
    const chunks = [];
    for await (const chunk of req) chunks.push(chunk);
    request = { url: req.url, headers: req.headers, body: JSON.parse(Buffer.concat(chunks).toString()) };
    res.writeHead(200, { 'Content-Type': 'text/plain; charset=utf-8' });
    const audio = JSON.stringify({ event: 'audio', audio: pcm([0, 16384, -16384]) });
    res.write(JSON.stringify({ event: 'ready' }) + '\n' + audio.slice(0, 20));
    await sleep(20);
    res.write(audio.slice(20) + '\n');
    res.end(JSON.stringify({ event: 'final', is_final: true }) + '\n');
  });
  const backend = new Doubao({ apiKey: 'test-key', voice: 'voice 1', speed: 1.2, endpoint });
  const audio = await backend.synthesize('你好，世界。');
  assert.equal(request.url, '/tts/voice%201/streaming');
  assert.equal(request.headers['x-api-key'], 'test-key');
  assert.equal(request.headers['content-type'], 'application/json');
  assert.match(request.headers['x-request-id'], /^[0-9a-f-]{36}$/);
  assert.equal(request.body.text, '你好，世界。');
  assert.deepEqual(request.body.output_format, { format: 'pcm', sample_rate: 24000 });
  assert.deepEqual(request.body.voice_settings, { speed: 1.2 });
  assert.equal(audio.sampleRate, 24000);
  assert.deepEqual([...audio.samples], [0, 0.5, -0.5]);
});

test('surfaces error events and HTTP failures', async t => {
  const endpoint = await serve(t, (req, res) => {
    if (req.url.includes('/bad/')) {
      res.writeHead(200, { 'Content-Type': 'text/plain; charset=utf-8' });
      res.end(JSON.stringify({ event: 'error', error: { message: 'Unsupported voice' } }) + '\n');
    } else {
      res.writeHead(401, { 'Content-Type': 'text/plain; charset=utf-8' });
      res.end(JSON.stringify({ event: 'error', error: { message: 'invalid api key' } }) + '\n');
    }
  });
  await assert.rejects(new Doubao({ apiKey: 'k', voice: 'bad', endpoint }).synthesize('你好'), /Unsupported voice/);
  await assert.rejects(new Doubao({ apiKey: 'k', voice: 'worse', endpoint }).synthesize('你好'),
    error => /401/.test(error.message) && /invalid api key/.test(error.message));
});

test('rejects empty and pre-cancelled requests without a network call', async t => {
  let calls = 0;
  const endpoint = await serve(t, (req, res) => { calls++; res.writeHead(500).end(); });
  const backend = new Doubao({ apiKey: 'k', voice: 'v', endpoint });
  await assert.rejects(backend.synthesize(' '), /empty/i);
  await assert.rejects(backend.synthesize('你好', { signal: AbortSignal.abort() }), { name: 'AbortError' });
  assert.equal(calls, 0);
});

test('aborts a stalled stream', { timeout: 10000 }, async t => {
  const endpoint = await serve(t, (req, res) => {
    res.writeHead(200, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.write(JSON.stringify({ event: 'ready' }) + '\n');
    res.write(JSON.stringify({ event: 'audio', audio: pcm([1, 2]) }) + '\n');
  });
  const backend = new Doubao({ apiKey: 'k', voice: 'v', endpoint });
  const abort = new AbortController();
  const pending = backend.synthesize('你好', { signal: abort.signal });
  await sleep(200);
  abort.abort();
  await assert.rejects(pending, { name: 'AbortError' });
});
