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

test('paused replies retain their next chunk across skipped notifications and playback in another tab', async () => {
  const texts = [];
  const plugin = createPlugin({ backend: {
    async synthesize(text) { texts.push(text); return audio(); }, async close() {},
  } }).activate();
  const start = text => plugin.peer.request({ operation: 'speech.start', input: { text } });
  const { id, count } = await start('One. Two. Three.');
  assert.equal(count, 3);
  const read = async (index, jobId = id) => {
    const stream = plugin.peer.resource({ operation: 'speech.read', input: { id: jobId, index }, signal: new AbortController().signal });
    for await (const _ of stream.body) {}
  };
  await read(0);
  for (let i = 0; i < 20; i++) await start('Skipped.');
  assert.deepEqual(texts, ['One.']);
  await assert.rejects(read(0), /Unknown/);
  await assert.rejects(read(2), /Unknown/);
  await read(1);
  const other = await start('Other. Tab.');
  await read(0, other.id);
  await read(2);
  await read(1, other.id);
  assert.deepEqual(texts, ['One.', 'Two.', 'Other.', 'Three.', 'Tab.']);
  await assert.rejects(read(3), /Unknown/);
  await plugin.dispose();
});

test('a channel creates single-use jobs only for new replies from the selected hosted session', async () => {
  const texts = [], frames = [];
  const server = createPlugin({ backend: {
    async synthesize(text) { texts.push(text); return audio(); }, async close() {},
  } });
  const plugin = server.activate();
  const runtime = new AbortController();
  let publish;
  plugin.start({ capabilities: { resolve: token => token.parse({
    version: 1,
    async connect(selection) {
      assert.deepEqual(selection, { projectId: 'p', workspaceId: 'w', sessionId: 's' });
      return {
        signal: runtime.signal,
        on(name, handler) { assert.equal(name, 'pi-read-aloud:reply'); publish = handler; },
        close() { runtime.abort(); },
      };
    },
  }) } });
  const client = new AbortController();
  const open = {
    operation: 'speech.subscribe', input: { sessionId: 's' }, signal: client.signal,
    scope: { kind: 'workspace', workspace: { projectId: 'p', id: 'w' } }, send: data => frames.push(data),
  };
  await assert.rejects(plugin.peer.openChannel({ ...open, scope: { kind: 'machine' } }), /workspace/);
  const channel = await plugin.peer.openChannel(open);
  assert.deepEqual(frames, []);
  publish({ entryId: 'code', text: '```\nskip\n```' });
  publish({ entryId: 'reply', text: '**a_b**' });
  assert.equal(frames.length, 1);
  assert.match(frames[0].id, /.+/);
  assert.deepEqual(frames[0], { entryId: 'reply', id: frames[0].id, count: 1 });
  assert.deepEqual(texts, []);
  const stream = plugin.peer.resource({ operation: 'speech.read', input: frames[0], signal: client.signal });
  for await (const _chunk of stream.body) {}
  assert.deepEqual(texts, ['a b']);
  client.abort();
  await channel.closed;
  assert(runtime.signal.aborted);
  await plugin.dispose();
});

test('overlapping tabs share one synthesizer without cancelling each other or billing a cancelled request', async () => {
  const calls = [];
  const hold = Promise.withResolvers();
  const started = Promise.withResolvers();
  const plugin = createPlugin({ backend: {
    async synthesize(text, { signal }) {
      calls.push(text);
      if (text === 'First.') {
        started.resolve();
        await hold.promise;
        signal.throwIfAborted();
      }
      return audio();
    },
    async close() {},
  } }).activate();
  const read = async (text, signal = new AbortController().signal) => {
    const input = plugin.peer.request({ operation: 'speech.start', input: { text } });
    const stream = plugin.peer.resource({ operation: 'speech.read', input, signal });
    for await (const _ of stream.body) {}
  };
  const first = read('First.');
  await started.promise;
  const cancel = new AbortController();
  const skipped = assert.rejects(read('Skipped.', cancel.signal), { name: 'AbortError' });
  const second = read('Second.');
  cancel.abort();
  await new Promise(resolve => setImmediate(resolve));
  assert.deepEqual(calls, ['First.']);
  hold.resolve();
  await Promise.all([first, skipped, second]);
  assert.deepEqual(calls, ['First.', 'Second.']);
  await plugin.dispose();
});

test('client disconnect and dispose abort active synthesis and release the backend', async () => {
  let closed = false;
  let started;
  const backend = {
    async synthesize(text, { signal }) {
      started.resolve();
      await new Promise((_resolve, reject) => {
        signal.addEventListener('abort', () => reject(signal.reason), { once: true });
      });
    },
    async close() { closed = true; },
  };
  const plugin = createPlugin({ backend }).activate();
  for (const cancel of [client => client.abort(), () => plugin.dispose()]) {
    const client = new AbortController();
    started = Promise.withResolvers();
    const input = plugin.peer.request({ operation: 'speech.start', input: { text: 'First.' } });
    const stream = plugin.peer.resource({ operation: 'speech.read', input, signal: client.signal });
    const failure = assert.rejects(stream.body.next(), { name: 'AbortError' });
    await started.promise;
    await cancel(client);
    await failure;
  }
  assert.equal(closed, true);
});
