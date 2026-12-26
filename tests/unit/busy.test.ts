// v0.41.2: an effect that starts an action runs once. The counter behind game.busy used to read itself while it was being
// written, so such an effect started itself again (the admin panel asked for one hero a thousand times).
import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { stripTypeScriptTypes } from 'node:module';
import { pathToFileURL } from 'node:url';
import { compileModule } from 'svelte/compiler';

/** The module as the browser gets it: Node by itself would take Svelte's server half, which has no effects. */
async function inBrowser(file: string, dir: string) {
  const at = (p: string) => new URL(`../../node_modules/svelte/src/${p}`, import.meta.url).href;
  const js = compileModule(stripTypeScriptTypes(readFileSync(new URL(`../../src/lib/${file}`, import.meta.url), 'utf8')), { generate: 'client', filename: file }).js.code
    .replaceAll(/(['"])svelte\/internal\/client\1/g, `'${at('internal/client/index.js')}'`)
    .replaceAll(/(['"])svelte\1/g, `'${at('index-client.js')}'`)
    .replace(/import (['"])svelte\/internal\/disclose-version\1;?/, '')
    .replace(/import (['"])svelte\/internal\/flags\/[a-z-]+\1;?/g, '');
  const out = join(dir, 'busy.mjs');
  writeFileSync(out, js);
  return { busy: await import(pathToFileURL(out).href), svelte: await import(at('internal/client/index.js')) };
}

test('an effect that starts an action runs once, and one that looks at it still hears of it', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'tv-busy-'));
  try {
    const { busy, svelte } = await inBrowser('busy.svelte.ts', dir);
    let started = 0;
    const seen: boolean[] = [];
    const stop = svelte.effect_root(() => {
      svelte.user_effect(() => { started++; busy.setBusy(true); });
      svelte.user_effect(() => { seen.push(busy.isBusy()); });
    });
    svelte.flush();
    assert.equal(started, 1);
    busy.setBusy(true);
    svelte.flush();
    busy.setBusy(false);
    svelte.flush();
    assert.equal(busy.isBusy(), true, 'two started, one done');
    busy.setBusy(false);
    svelte.flush();
    assert.equal(busy.isBusy(), false);
    busy.setBusy(false);
    assert.equal(busy.isBusy(), false, 'never below nothing');
    assert.equal(started, 1);
    assert.deepEqual([seen[0], seen.at(-1)], [true, false]);
    stop();
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
