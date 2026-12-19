import assert from 'node:assert/strict';
import { test } from 'node:test';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

const root = process.env.READ_ALOUD_PACKAGE ?? new URL('..', import.meta.url).pathname;
const { CachedBackend } = await import(pathToFileURL(join(root, 'synthesis/cache.mjs')).href);

const clip = (length = 4, value = 0.5) => ({
  samples: new Float32Array(length).fill(value),
  sampleRate: 24000,
});

test('reuses cached audio for repeated chunks and still honors pre-aborted signals', async () => {
  const calls = [];
  const backend = {
    async synthesize(text) { calls.push(text); return clip(4, calls.length); },
    async close() {},
  };
  const cache = new CachedBackend(backend);

  const first = await cache.synthesize('Hello.');
  const second = await cache.synthesize('Hello.');
  assert.equal(second, first);
  assert.deepEqual(calls, ['Hello.']);

  await assert.rejects(cache.synthesize('Hello.', { signal: AbortSignal.abort() }), { name: 'AbortError' });
  assert.deepEqual(calls, ['Hello.']);
});

test('never caches failed or aborted synthesis requests', async () => {
  let attempts = 0;
  const backend = {
    async synthesize(text, { signal }) {
      attempts++;
      signal?.throwIfAborted();
      if (attempts === 1) throw new Error('temporary failure');
      return clip(4, 0.25);
    },
    async close() {},
  };
  const cache = new CachedBackend(backend);

  await assert.rejects(cache.synthesize('Retry me.'), /temporary failure/);
  const ok = await cache.synthesize('Retry me.');
  assert.equal(ok.samples[0], 0.25);
  assert.equal(await cache.synthesize('Retry me.'), ok);
  assert.equal(attempts, 2);
});

test('evicts least-recently-used entries when exceeding maxBytes and skips oversized clips', async () => {
  const calls = [];
  const backend = {
    async synthesize(text) {
      calls.push(text);
      return clip(text === 'huge' ? 10 : 4); // 4 floats = 16 bytes, 10 floats = 40 bytes.
    },
    async close() {},
  };
  const cache = new CachedBackend(backend, { maxBytes: 32 }); // Holds at most 2 normal clips.

  await cache.synthesize('a');
  await cache.synthesize('b');
  await cache.synthesize('a'); // Refresh 'a' so 'b' becomes LRU.
  await cache.synthesize('c'); // Evicts 'b', keeps 'a' and 'c'.
  assert.deepEqual(calls, ['a', 'b', 'c']);

  await cache.synthesize('a'); // Hit.
  await cache.synthesize('c'); // Hit.
  assert.deepEqual(calls, ['a', 'b', 'c']);

  await cache.synthesize('b'); // Miss; evicts 'a'.
  assert.deepEqual(calls, ['a', 'b', 'c', 'b']);

  // Oversized clip is returned without evicting existing entries.
  await cache.synthesize('huge');
  await cache.synthesize('huge');
  await cache.synthesize('c'); // Still cached.
  assert.deepEqual(calls, ['a', 'b', 'c', 'b', 'huge', 'huge']);
});

test('close clears cached entries and delegates to the underlying backend', async () => {
  let calls = 0, closed = false;
  const backend = {
    async synthesize() { calls++; return clip(); },
    async close() { closed = true; },
  };
  const cache = new CachedBackend(backend);

  await cache.synthesize('Hello.');
  await cache.close();
  assert.equal(closed, true);

  await cache.synthesize('Hello.');
  assert.equal(calls, 2);
});
