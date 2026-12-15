// From this directory, against the installed Pi:
// pi=$(readlink -f "$(command -v pi)")
// PI_ROOT="${pi%/bin/pi}/lib/node_modules/pi-monorepo" nix-shell -p nodejs --run 'node --test test.mjs'
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { test } from 'node:test';
import { stripVTControlCharacters as plain } from 'node:util';

const root = process.env.PI_ROOT;
assert.ok(root, 'PI_ROOT must point to the built pi-monorepo package');
const { SessionManager } = await import(`${root}/dist/core/session-manager.js`);
const { KeybindingsManager } = await import(`${root}/dist/core/keybindings.js`);
const { setKeybindings } = await import(`${root}/node_modules/@earendil-works/pi-tui/dist/index.js`);
const { initTheme } = await import(`${root}/dist/modes/interactive/theme/theme.js`);
const { TreeSelectorComponent } = await import(`${root}/dist/modes/interactive/components/tree-selector.js`);
initTheme('dark');
setKeybindings(new KeybindingsManager());

const prune = '\x1b[127;3u', bulk = '\x1b[127;4u', reveal = '\x1b[104;5u', undo = '\x1f';

test('pruning changes the view, never the conversation', t => {
  const dir = mkdtempSync(`${tmpdir()}/prune-`);
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  let session = SessionManager.create(dir, dir);
  const add = name => session.appendMessage({ role: 'user', content: `item-${name}`, timestamp: Date.now() });
  add('other');
  session.resetLeaf();
  const a = add('A');
  const b = add('B');
  add('D');
  session.branch(a);
  const c = add('C');
  session.appendCustomEntry('some-extension');
  const h = add('H');
  session.branch(c);
  add('E');
  const f = add('F');
  const file = session.getSessionFile();
  const original = readFileSync(file, 'utf8');
  const context = session.buildSessionContext();
  const open = id => new TreeSelectorComponent(session.getTree(), session.getLeafId(), 60,
    () => {}, () => {}, undefined, id, 'default', session);
  let tree = open(a);
  const press = key => tree.handleInput(key);
  const view = () => plain(tree.render(120).join('\n'));
  const rows = () => tree.getTreeList().render(120).map(plain).filter(line => line.includes('item-'));
  const names = () => rows().map(line => line.match(/item-(\w+)/)[1]).join(' ');
  press(prune);
  assert.equal(readFileSync(file, 'utf8'), original);
  tree = open(b);
  press(prune);
  assert.equal(names(), 'A C E F H other');
  assert.equal(tree.getTreeList().getSelectedNode().entry.id, a);
  press('\x01'); // all entries
  press('item-D');
  assert.equal(rows().length, 0);
  press(reveal);
  assert.equal(names(), 'D');
  press('\x1b');
  assert.match(view(), /✂.*item-B/);
  assert.doesNotMatch(view(), /tree-prune/);
  tree = open(h);
  press(bulk); // Retain the active path even with the cursor on H.
  assert.equal(names(), 'A C E F');
  assert.equal(new Set(rows().map(line => line.indexOf('item-'))).size, 1);
  assert.match(view(), /3 pruned/);
  assert.equal(session.getLeafId(), f);
  assert.deepEqual(session.buildSessionContext(), context);
  assert.ok(readFileSync(file, 'utf8').startsWith(original));
  const after = readFileSync(file, 'utf8');
  press(reveal);
  assert.match(view(), /✂.*item-H/);
  assert.equal(readFileSync(file, 'utf8'), after);
  session = SessionManager.open(file);
  assert.equal(session.getLeafId(), f);
  assert.deepEqual(session.buildSessionContext(), context);
  tree = open();
  assert.equal(names(), 'A C E F');
  press(undo);
  assert.equal(names(), 'A C E F H other');
  press(bulk);
  session.branch(c);
  add('new');
  tree = open();
  assert.equal(names(), 'A C new E F');
  press(reveal);
  press('item-H');
  assert.equal(tree.getTreeList().getSelectedNode().entry.id, h);
  press(prune);
  press('\x1b');
  press(reveal);
  assert.equal(names(), 'A C new H E F');
});
