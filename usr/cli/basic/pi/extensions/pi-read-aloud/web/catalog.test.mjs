import assert from 'node:assert/strict';
import { test } from 'node:test';
import { join } from 'node:path';

const packageRoot = process.env.READ_ALOUD_PACKAGE;
const piWebRoot = process.env.PI_WEB_ROOT;
assert(packageRoot && piWebRoot, 'Run with the built package and installed PI WEB');

test('the built package is discoverable by the real PI WEB catalog', async () => {
  const { PiWebPluginCatalog } = await import(join(piWebRoot, 'dist/server/piWebPluginCatalog.js'));
  const catalog = new PiWebPluginCatalog({
    roots: [{ path: join(packageRoot, '..'), source: 'local', scope: 'local' }],
    packageProvider: false,
    configProvider: () => ({}),
  });
  const snapshot = await catalog.snapshot();
  assert.deepEqual(snapshot.diagnostics, []);
  const plugin = snapshot.plugins.find(entry => entry.id === 'pi-read-aloud');
  assert(plugin);
  assert.equal(plugin.enabled, true);
  assert.equal(plugin.machineSpecific, true);
  assert.equal(plugin.browserRoot?.path, 'web');
  assert.equal(plugin.browserModule?.path, 'web/browser.mjs');
  assert.equal(plugin.serverModule?.path, 'web/server.mjs');
});
