import assert from 'node:assert/strict';
import { test } from 'node:test';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

const root = process.env.READ_ALOUD_PACKAGE ?? new URL('..', import.meta.url).pathname;
const { createPlugin } = await import(pathToFileURL(join(root, 'web/server.mjs')).href);

const audio = () => ({ samples: Float32Array.from([-1, -0.5, 0.5, 1]), sampleRate: 24000 });

test('server creates single-use speech jobs and streams 24 kHz s16le PCM', async () => {
  const texts = [];
  const backend = {
    async synthesize(text) { texts.push(text); return audio(); },
    async close() {},
  };
  const plugin = createPlugin({ backend }).activate();
  const { id } = await plugin.peer.request({ operation: 'speech.start', input: { text: 'Read `foo_bar`.' } });
  assert.equal(typeof id, 'string');

  const response = plugin.peer.resource({ operation: 'speech.read', input: { id }, signal: new AbortController().signal });
  assert.equal(response.contentType, 'application/octet-stream');
  const chunks = [];
  for await (const chunk of response.body) chunks.push(chunk);
  assert.deepEqual(texts, ['Read foo bar.']);
  assert.equal(chunks.length, 1);
  assert.deepEqual([...new Int16Array(chunks[0].buffer, chunks[0].byteOffset, 4)], [-32768, -16384, 16384, 32767]);

  assert.throws(
    () => plugin.peer.resource({ operation: 'speech.read', input: { id }, signal: new AbortController().signal }),
    /Unknown read-aloud request/,
  );
  await plugin.dispose();
});

test('client disconnect aborts synthesis, new stream supersedes old, and dispose closes backend', async () => {
  let firstAborted = false, closed = false;
  const started = Promise.withResolvers();
  const backend = {
    async synthesize(text, { signal }) {
      if (text === 'First.') {
        started.resolve();
        await new Promise((_resolve, reject) => {
          signal.addEventListener('abort', () => {
            firstAborted = true;
            reject(new DOMException('Aborted', 'AbortError'));
          }, { once: true });
        });
      }
      return audio();
    },
    async close() { closed = true; },
  };
  const plugin = createPlugin({ backend }).activate();
  const first = await plugin.peer.request({ operation: 'speech.start', input: { text: 'First.' } });
  const firstStream = plugin.peer.resource({ operation: 'speech.read', input: { id: first.id }, signal: new AbortController().signal });
  const firstPending = (async () => { for await (const _chunk of firstStream.body) {} })();
  await started.promise;

  // Starting a second stream supersedes and aborts the first so Kokoro stays single-flight.
  const second = await plugin.peer.request({ operation: 'speech.start', input: { text: 'Second.' } });
  const secondStream = plugin.peer.resource({ operation: 'speech.read', input: { id: second.id }, signal: new AbortController().signal });
  await assert.rejects(firstPending, /Aborted/);
  assert.equal(firstAborted, true);

  const chunks = [];
  for await (const chunk of secondStream.body) chunks.push(chunk);
  assert.equal(chunks.length, 1);

  // Client disconnect via resource signal aborts an active stream.
  const third = await plugin.peer.request({ operation: 'speech.start', input: { text: 'First.' } });
  const clientAbort = new AbortController();
  firstAborted = false;
  const thirdStream = plugin.peer.resource({ operation: 'speech.read', input: { id: third.id }, signal: clientAbort.signal });
  const thirdPending = (async () => { for await (const _chunk of thirdStream.body) {} })();
  clientAbort.abort();
  await assert.rejects(thirdPending);
  assert.equal(firstAborted, true);

  await plugin.dispose();
  assert.equal(closed, true);
});
