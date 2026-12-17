import assert from 'node:assert/strict';
import { test } from 'node:test';
import { mkdir, mkdtemp, readFile, stat, symlink } from 'node:fs/promises';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { setTimeout as sleep } from 'node:timers/promises';
import { children, players, until } from './process-probe.mjs';

const { PI_ROOT, READ_ALOUD_PACKAGE: root, READ_ALOUD_MODEL: model, READ_ALOUD_TEST_HOME: home } = process.env;
assert(PI_ROOT && root && model && home && homedir() === home, 'Run in the disposable check.nix environment');
await mkdir(join(home, '.pi/models/tts'), { recursive: true });
await symlink(model, join(home, '.pi/models/tts/kokoro-multi-lang-v1_1'));
const { discoverAndLoadExtensions } = await import(pathToFileURL(join(PI_ROOT, 'dist/core/extensions/loader.js')));
const { createEventBus } = await import(pathToFileURL(join(PI_ROOT, 'dist/core/event-bus.js')));

async function load(t) {
  const agent = await mkdtemp(join(home, 'agent-'));
  const cwd = join(home, 'project');
  await mkdir(cwd, { recursive: true });
  process.env.PI_CODING_AGENT_DIR = agent;
  const bus = createEventBus();
  const loaded = await discoverAndLoadExtensions([root], cwd, agent, bus);
  assert.deepEqual(loaded.errors, []);
  assert.equal(loaded.extensions.length, 1);
  const extension = loaded.extensions[0];
  const notices = [], branch = [];
  const ctx = {
    cwd, hasUI: true, mode: 'rpc',
    ui: {
      notify: (message, level) => notices.push({ message, level }),
      setStatus: () => assert.fail('Unexpected footer status'),
    },
    sessionManager: { getBranch: () => branch, getEntry: id => branch.find(entry => entry.id === id) },
    waitForIdle: async () => {},
  };
  const emit = async (name, event = { reason: 'quit' }) => { for (const handler of extension.handlers.get(name) ?? []) await handler(event, ctx); };
  t.after(() => emit('session_shutdown'));
  await emit('session_start');
  return { extension, ctx, notices, branch, emit, log: join(agent, 'read-aloud.log'), bus };
}

test('loads only the manual controls and does not start background resources', async t => {
  const before = await children();
  const f = await load(t);
  assert.deepEqual([...f.extension.commands.keys()].sort(), ['voice-speak', 'voice-speak-stop']);
  assert.deepEqual([...f.extension.shortcuts.keys()], ['alt+r', 'alt+c']);
  assert.equal(f.extension.tools.size, 0);
  assert(!f.extension.handlers.has('agent_end'));
  await f.extension.commands.get('voice-speak').handler('', f.ctx);
  assert(f.notices.some(n => /No assistant reply/.test(n.message)));
  await f.extension.shortcuts.get('alt+c').handler(f.ctx);
  assert(f.notices.some(n => /No language tutor correction/.test(n.message)));
  await assert.rejects(stat(f.log), { code: 'ENOENT' });
  assert.deepEqual(await children(), before);
});

test('only the final successful turn is published once when Pi settles', async t => {
  const { branch, emit, bus } = await load(t);
  const replies = [];
  bus.on('pi-read-aloud:reply', reply => replies.push(reply));
  const turn = async (id, stopReason, toolResults = []) => {
    const message = { role: 'assistant', stopReason, content: [{ type: 'thinking', thinking: 'private' }, { type: 'text', text: `**${id}**` }] };
    branch.push({ type: 'message', id, message });
    await emit('turn_end', { message, messageEntryId: id, outcome: 'completed', toolResults });
  };
  await turn('tools', 'toolUse', [{ role: 'toolResult' }]);
  await emit('agent_settled');
  await turn('cancelled', 'stop');
  await emit('agent_settled', { aborted: true });
  for (const reason of ['pending', 'deferred', 'length', 'error', 'aborted', 'toolUse']) {
    await turn(reason, reason);
    await emit('agent_settled');
  }
  await turn('intermediate', 'stop');
  await emit('agent_start');
  await turn('final', 'stop');
  assert.deepEqual(replies, []);
  await emit('agent_settled');
  await emit('agent_settled');
  assert.deepEqual(replies, [{ entryId: 'final', text: '**final**' }]);
});

test('stop cancels a read command that is still waiting for the agent', async t => {
  const f = await load(t);
  const idle = Promise.withResolvers();
  f.ctx.waitForIdle = () => idle.promise;
  const pending = f.extension.commands.get('voice-speak').handler('', f.ctx);
  await f.extension.commands.get('voice-speak-stop').handler('', f.ctx);
  idle.resolve(); await pending;
  assert.deepEqual(f.notices, []);
  await assert.rejects(stat(f.log), { code: 'ENOENT' });
});

test('session shutdown invalidates pending commands before they resume', async t => {
  const f = await load(t);
  const idle = Promise.withResolvers();
  f.ctx.waitForIdle = () => idle.promise;
  const pending = f.extension.commands.get('voice-speak').handler('', f.ctx);
  await f.emit('session_shutdown');
  idle.resolve(); await pending;
  assert.deepEqual(f.notices, []);
  await assert.rejects(stat(f.log), { code: 'ENOENT' });
});

test('real Pi controls drive isolated native synthesis and mpv then clean up on branch change and shutdown', { timeout: 60000 }, async t => {
  const before = await children();
  const f = await load(t);
  const shortcut = f.extension.shortcuts.get('alt+r').handler;
  const answer = id => ({ id, type: 'message', message: { role: 'assistant', stopReason: 'stop', content: [{ type: 'text', text: '你好，这是暂停测试。The server manager drinks water.' }] } });
  f.branch.push(answer('one'));
  f.ctx.waitForIdle = () => { throw new Error('A shortcut must not wait for the agent'); };
  await shortcut(f.ctx);
  await shortcut(f.ctx);
  await sleep(100);
  assert.deepEqual(await players(), []);
  await shortcut(f.ctx);
  const original = await until(async () => (await players())[0]);
  f.branch.push(answer('two'));
  await shortcut({ ...f.ctx, sessionManager: { getBranch: () => assert.fail('Pause must not scan the branch') } });
  assert.deepEqual(await players(), [original], 'A newer answer must not replace a currently reading answer on the first keypress');
  await shortcut(f.ctx);
  const replacement = await until(async () => (await players()).find(pid => pid !== original));
  assert(replacement);
  await f.emit('session_tree');
  assert.deepEqual(await players(), []);
  await f.extension.commands.get('voice-speak').handler('Explicit speech still works. 中文也可以。', f.ctx);
  await until(async () => (await players())[0]);
  await f.extension.commands.get('voice-speak-stop').handler('', f.ctx);
  assert.deepEqual(await players(), []);
  f.bus.emit('language-tutor:review', { id: 'review-1', text: 'Your corrected sentence is spoken here.' });
  await f.extension.shortcuts.get('alt+c').handler(f.ctx);
  await until(async () => (await players())[0]);
  await f.extension.commands.get('voice-speak-stop').handler('', f.ctx);
  assert.deepEqual(await players(), []);
  f.bus.emit('language-tutor:review', { id: 'review-2', text: '' });
  await f.extension.shortcuts.get('alt+c').handler(f.ctx);
  assert(f.notices.some(n => /No language tutor correction/.test(n.message)));
  f.notices.length = 0;
  await f.emit('session_shutdown');
  assert.deepEqual(await children(), before);
  assert.deepEqual(f.notices, []);
  assert((await stat(f.log)).isFile());
  assert(!(await readFile('/proc/self/maps', 'utf8')).includes('libsherpa-onnx'));
});
