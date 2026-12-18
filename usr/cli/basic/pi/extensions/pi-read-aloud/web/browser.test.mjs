import assert from 'node:assert/strict';
import { test } from 'node:test';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

const root = process.env.READ_ALOUD_PACKAGE ?? new URL('..', import.meta.url).pathname;
const { createPlugin } = await import(pathToFileURL(join(root, 'web/browser.mjs')).href);

function activate() {
  let onSession;
  let onAbort;
  let snapshot = { selectedMachine: { id: 'local' }, selectedWorkspace: { id: 'w', projectId: 'p' }, selectedSession: { id: 'first' } };
  const plugin = createPlugin().activate({
    svg: strings => strings.join(''),
    lifetimeSignal: { addEventListener: (_name, handler) => { onAbort = handler; } },
    selection: { getSnapshot: () => snapshot, subscribe: handler => { onSession = handler; return () => {}; } },
  });
  return {
    action: plugin.contributions.messageActions[0],
    toggle: plugin.contributions.actions?.[0],
    selectSession: id => onSession(snapshot = { ...snapshot, selectedSession: { id } }),
    dispose: () => onAbort(),
  };
}

test('message pauses and resumes the same audio, switching replies cancels it', async () => {
  const requests = [], urls = [], signals = [], scheduled = [], clock = [];
  const oldAudio = globalThis.AudioContext;
  const oldFetch = globalThis.fetch;

  const pcm = Buffer.alloc(6);
  pcm.writeInt16LE(-32768, 0);
  pcm.writeInt16LE(16384, 2);
  pcm.writeInt16LE(32767, 4);

  globalThis.fetch = async (_url, { signal }) => {
    signals.push(signal);
    return new Response(pcm);
  };
  globalThis.AudioContext = class {
    currentTime = 0;
    destination = {};
    async resume() { clock.push('resume'); }
    async suspend() { clock.push('pause'); }
    async close() {}
    createBuffer(_channels, length, sampleRate) {
      const data = new Float32Array(length);
      return { duration: length / sampleRate, sampleRate, getChannelData: () => data, data };
    }
    createBufferSource() {
      const source = {
        connect() {},
        start() { scheduled.push([...source.buffer.data]); },
        stop() {},
        addEventListener() {},
      };
      return source;
    }
  };

  try {
    const { action, dispose } = activate();
    const peer = {
      request: async (operation, input) => { requests.push([operation, input]); return { id: 'job-1', count: 1 }; },
      resourceUrl: (operation, input) => { urls.push([operation, input]); return 'http://example.test/audio'; },
    };
    const backend = { forScope: scope => { assert.deepEqual(scope, { kind: 'machine' }); return peer; } };
    const message = { entryId: 'entry-1', role: 'assistant', text: 'Hello.' };

    assert.equal(action.visible({ message }), true);
    await action.run({ backend, message });
    await new Promise(resolve => setImmediate(resolve));
    assert.deepEqual(requests, [['speech.start', { text: 'Hello.' }]]);
    assert.deepEqual(urls, [['speech.read', { id: 'job-1', index: 0 }]]);
    assert.equal(signals[0].aborted, false);
    assert.equal(scheduled.flat().length, 3);
    assert.equal(scheduled.flat()[0], -1);

    await action.run({ backend, message });
    await action.run({ backend, message });
    assert.deepEqual(clock, ['resume', 'pause', 'resume']);
    assert.equal(signals[0].aborted, false);
    assert.equal(requests.length, 1);
    assert.equal(scheduled.flat().length, 3);

    await action.run({ backend, message });
    await action.run({ backend, message: { ...message, entryId: 'other' } });
    assert.equal(signals[0].aborted, true);
    assert.equal(clock.at(-1), 'resume');
    assert.equal(requests.length, 2);
    dispose();
    assert.equal(signals[1].aborted, true);
  } finally {
    globalThis.AudioContext = oldAudio;
    globalThis.fetch = oldFetch;
  }
});

test('prefetches one chunk, waits while paused, and resumes without replaying a chunk', async t => {
  const original = globalThis.AudioContext;
  t.after(() => { globalThis.AudioContext = original; });
  const ended = [], fetched = [];
  globalThis.AudioContext = class {
    currentTime = 0;
    async resume() {}
    async suspend() {}
    async close() {}
    createBuffer() { return { duration: 1, getChannelData: () => new Float32Array(1) }; }
    createBufferSource() {
      return { connect() {}, start() {}, stop() {}, addEventListener(_, end) { ended.push(end); } };
    }
  };
  t.mock.method(globalThis, 'fetch', async index => {
    fetched.push(index);
    return new Response(new Uint8Array([1, 0]));
  });
  const { action, dispose, selectSession } = activate();
  const context = { message: { entryId: 'e', text: 'One. Two. Three. Four.' }, peer: {
    request: async () => ({ id: 'job', count: 4 }), resourceUrl: (_, { index }) => index,
  } };
  const flush = () => new Promise(resolve => setImmediate(resolve));
  await action.run(context);
  await flush();
  assert.deepEqual(fetched, [0, 1]);
  await action.run(context);
  ended[0]();
  await flush();
  assert.deepEqual(fetched, [0, 1]);
  await action.run(context);
  await flush();
  assert.deepEqual(fetched, [0, 1, 2]);
  selectSession('other');
  ended[1]();
  await flush();
  assert.deepEqual(fetched, [0, 1, 2]);

  // Natural completion must not cancel a different message's pending start request.
  context.peer.request = async () => ({ id: 'short', count: 1 });
  await action.run(context);
  await flush();
  const next = action.run({ ...context, message: { entryId: 'next', text: 'Next.' } });
  ended.at(-1)();
  await next;
  assert.deepEqual(fetched, [0, 1, 2, 0, 0]);
  dispose();
});

test('auto-read follows selection, skips paused replies and does not interrupt playback when toggled', async t => {
  const channels = [], streams = [];
  const originalAudio = globalThis.AudioContext;
  t.after(() => { globalThis.AudioContext = originalAudio; });
  let resumes = 0;
  globalThis.AudioContext = class {
    currentTime = 0;
    async resume() { resumes++; }
    async suspend() {}
    async close() {}
  };
  t.mock.method(globalThis, 'fetch', async (url, { signal }) => {
    streams.push({ url, signal });
    return new Response(new ReadableStream());
  });
  const { action, toggle, selectSession, dispose } = activate();
  const backend = { machineId: 'local', forScope: scope => ({
    async openChannel(operation, input, options) {
      channels.push({ scope, operation, input, ...options });
      return { closed: new Promise(() => {}) };
    },
    resourceUrl: (operation, { id }) => `${operation}/${id}`,
  }) };
  const flush = () => new Promise(resolve => setImmediate(resolve));
  assert.equal(resumes, 0);
  await toggle.run({ backend });
  assert.equal(resumes, 1);
  assert.equal(channels[0].operation, 'speech.subscribe');
  assert.deepEqual(channels[0].scope, { kind: 'workspace', projectId: 'p', workspaceId: 'w' });
  assert.deepEqual(channels[0].input, { sessionId: 'first' });
  assert.equal(streams.length, 0);
  const reply = { entryId: 'entry', id: 'job', count: 1 };
  channels[0].onData(reply);
  channels[0].onData(reply);
  await flush();
  assert.deepEqual(streams.map(s => s.url), ['speech.read/job']);
  const message = { entryId: 'entry' };
  await action.run({ message });
  channels[0].onData({ entryId: 'skipped', id: 'skipped', count: 1 });
  await action.run({ message });
  await flush();
  assert.equal(streams.length, 1);
  assert(!streams[0].signal.aborted);
  selectSession('second');
  assert(channels[0].signal.aborted && streams[0].signal.aborted);
  assert.deepEqual(channels[1].input, { sessionId: 'second' });
  channels[0].onData({ entryId: 'late', id: 'old', count: 1 });
  channels[1].onData(reply);
  await flush();
  assert.deepEqual(streams.map(s => s.url), ['speech.read/job', 'speech.read/job']);
  await action.run({ message });
  await toggle.run({ backend });
  assert(channels[1].signal.aborted && !streams[1].signal.aborted);
  const before = resumes;
  await toggle.run({ backend });
  assert.equal(resumes, before);
  assert(!streams[1].signal.aborted);
  await action.run({ message });
  channels[2].onData({ entryId: 'next', id: 'cancelled', count: 1 });
  await toggle.run({ backend });
  assert(channels[2].signal.aborted && streams[1].signal.aborted);
  selectSession('third');
  await flush();
  assert.equal(channels.length, 3);
  assert.equal(streams.length, 2);
  await toggle.run({ backend });
  dispose();
  assert(channels[3].signal.aborted);
});

test('stopping before the first chunk arrives cancels the fetch without reporting a playback error', async t => {
  const original = globalThis.AudioContext;
  t.after(() => { globalThis.AudioContext = original; });
  globalThis.AudioContext = class { async resume() {} async close() {} };
  const started = Promise.withResolvers();
  t.mock.method(globalThis, 'fetch', (_, { signal }) => new Promise((_, reject) => {
    signal.addEventListener('abort', () => reject(signal.reason), { once: true });
    started.resolve(signal);
  }));
  const { action, selectSession, dispose } = activate();
  const reading = action.run({ message: { entryId: 'e', text: 'Hello.' }, peer: {
    request: async () => ({ id: 'job', count: 1 }), resourceUrl: () => 'speech.read',
  } });
  const signal = await started.promise;
  selectSession('other');
  assert(signal.aborted);
  await reading;
  dispose();
});

test('action is hidden for non-assistant messages and rejects when backend is unavailable', async () => {
  const { action } = activate();
  assert.equal(action.visible({ message: { role: 'user', text: 'Hello.' } }), false);
  await assert.rejects(action.run({ peer: {}, message: { entryId: 'e', role: 'assistant', text: 'Hello.' } }), /unavailable/);
});

test('closes the owning message actions menu on success but leaves it open on error', async () => {
  let closed = 0;
  const menu = { localName: 'pi-message-actions-menu', close() { closed++; } };
  let click;
  const oldDocument = globalThis.document;
  const oldAudio = globalThis.AudioContext;
  const oldFetch = globalThis.fetch;
  globalThis.document = { addEventListener: (_, handler) => { click = handler; } };
  globalThis.fetch = async () => new Response(new ReadableStream());
  globalThis.AudioContext = class {
    currentTime = 0;
    async resume() {}
    async suspend() {}
    async close() {}
  };
  try {
    const { action, dispose } = activate();
    const peer = {
      request: async () => ({ id: 'job', count: 1 }),
      resourceUrl: () => 'http://example.test/audio',
    };
    const message = { entryId: 'entry', role: 'assistant', text: 'Hello.' };

    const select = () => click({ composedPath: () => [{}, menu] });
    select();
    await assert.rejects(action.run({ peer: {}, message }), /unavailable/);
    assert.equal(closed, 0);

    select();
    const starting = action.run({ peer, message });
    click({ composedPath: () => [{ ...menu, close: () => assert.fail('Closed a different menu') }] });
    await starting;
    assert.equal(closed, 1);

    select();
    await action.run({ peer, message });
    assert.equal(closed, 2);
    dispose();
  } finally {
    globalThis.document = oldDocument;
    globalThis.AudioContext = oldAudio;
    globalThis.fetch = oldFetch;
  }
});
