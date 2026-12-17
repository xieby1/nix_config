import assert from 'node:assert/strict';
import { test } from 'node:test';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

const root = process.env.READ_ALOUD_PACKAGE ?? new URL('..', import.meta.url).pathname;
const { createPlugin } = await import(pathToFileURL(join(root, 'web/browser.mjs')).href);

function activate() {
  let onSession;
  let onAbort;
  const plugin = createPlugin().activate({
    svg: strings => strings.join(''),
    lifetimeSignal: { addEventListener: (_name, handler) => { onAbort = handler; } },
    selection: { subscribe: handler => { onSession = handler; return () => {}; } },
  });
  return {
    action: plugin.contributions.messageActions[0],
    selectSession: id => onSession({ selectedSession: { id } }),
    dispose: () => onAbort(),
  };
}

test('read-aloud action starts playback, aborts fetch on stop without a second RPC, and handles odd byte boundaries', async () => {
  const requests = [], urls = [], signals = [], scheduled = [];
  const oldAudio = globalThis.AudioContext;
  const oldFetch = globalThis.fetch;

  const pcm = Buffer.alloc(6);
  pcm.writeInt16LE(-32768, 0);
  pcm.writeInt16LE(16384, 2);
  pcm.writeInt16LE(32767, 4);

  globalThis.fetch = async (_url, { signal }) => {
    signals.push(signal);
    return {
      ok: true,
      body: new ReadableStream({
        start(controller) {
          controller.enqueue(pcm.subarray(0, 3));
          controller.enqueue(pcm.subarray(3));
        },
      }),
    };
  };
  globalThis.AudioContext = class {
    currentTime = 0;
    destination = {};
    async resume() {}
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
    assert.match(action.icon, /<svg width="16" height="16"/);
    const peer = {
      request: async (operation, input) => { requests.push([operation, input]); return { id: 'job-1' }; },
      resourceUrl: (operation, input) => { urls.push([operation, input]); return 'http://example.test/audio'; },
    };
    const backend = { forScope: scope => { assert.deepEqual(scope, { kind: 'machine' }); return peer; } };
    const message = { entryId: 'entry-1', role: 'assistant', text: 'Hello.' };

    assert.equal(action.visible({ message }), true);
    assert.equal((await action.run({ backend, message })).title, 'Reading');
    await new Promise(resolve => setImmediate(resolve));
    assert.deepEqual(requests, [['speech.start', { text: 'Hello.' }]]);
    assert.deepEqual(urls, [['speech.read', { id: 'job-1' }]]);
    assert.equal(signals[0].aborted, false);
    assert.equal(scheduled.flat().length, 3);
    assert.equal(scheduled.flat()[0], -1);

    // Clicking the same reply stops locally and aborts the fetch without creating another server job.
    assert.equal((await action.run({ backend, message })).title, 'Stopped');
    assert.equal(signals[0].aborted, true);
    assert.equal(requests.length, 1);

    // Clicking again starts a fresh read.
    assert.equal((await action.run({ backend, message })).title, 'Reading');
    assert.equal(requests.length, 2);
    dispose();
    assert.equal(signals[1].aborted, true);
  } finally {
    globalThis.AudioContext = oldAudio;
    globalThis.fetch = oldFetch;
  }
});

test('action is hidden for non-assistant messages and rejects when backend is unavailable', async () => {
  const { action } = activate();
  assert.equal(action.visible({ message: { role: 'user', text: 'Hello.' } }), false);
  await assert.rejects(action.run({ peer: {}, message: { entryId: 'e', role: 'assistant', text: 'Hello.' } }), /unavailable/);
});

test('closes the owning message actions menu on success but leaves it open on error', async () => {
  let closed = 0;
  const menu = { close() { closed++; } };
  const button = { closest: selector => (selector === 'pi-message-actions-menu' ? menu : null) };
  const oldDocument = globalThis.document;
  const oldAudio = globalThis.AudioContext;
  const oldFetch = globalThis.fetch;
  globalThis.document = { activeElement: { shadowRoot: { activeElement: button } } };
  globalThis.fetch = async () => ({ ok: true, body: new ReadableStream({ start() {} }) });
  globalThis.AudioContext = class {
    currentTime = 0;
    destination = {};
    async resume() {}
    async close() {}
    createBuffer() { return { duration: 0, getChannelData: () => new Float32Array() }; }
    createBufferSource() { return { connect() {}, start() {}, stop() {}, addEventListener() {} }; }
  };
  try {
    const { action, dispose } = activate();
    const peer = {
      request: async () => ({ id: 'job' }),
      resourceUrl: () => 'http://example.test/audio',
    };
    const message = { entryId: 'entry', role: 'assistant', text: 'Hello.' };

    await assert.rejects(action.run({ peer: {}, message }), /unavailable/);
    assert.equal(closed, 0);

    await action.run({ peer, message });
    assert.equal(closed, 1);

    await action.run({ peer, message });
    assert.equal(closed, 2);
    dispose();
  } finally {
    globalThis.document = oldDocument;
    globalThis.AudioContext = oldAudio;
    globalThis.fetch = oldFetch;
  }
});
