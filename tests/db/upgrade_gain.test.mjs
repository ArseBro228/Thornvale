// v0.42.1: what the smith's list promises for an upgrade (src/lib/upgradegain.ts) is what the server does.
import { test, before } from 'node:test';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

let G, N;
before(async () => {
  const load = async (f) => {
    const r = await build({ entryPoints: [fileURLToPath(new URL(`../../src/lib/${f}`, import.meta.url))], bundle: true, format: 'esm', write: false, logLevel: 'error', plugins: [{ name: 'words', setup(b) {
      b.onResolve({ filter: /i18n\/index\.svelte$/ }, () => ({ path: 'words', namespace: 's' }));
      b.onLoad({ filter: /.*/, namespace: 's' }, () => ({ loader: 'js', contents: 'export const __t = (s) => s, trObj = (x) => x, trData = (x) => x, plural = (n, a, b) => n + b, U = (n, u) => n + u, fmtDur = (x) => x, i18n = {};' }));
    } }] });
    return import('data:text/javascript;base64,' + Buffer.from(r.outputFiles[0].text).toString('base64'));
  };
  G = await load('upgradegain.ts'); N = await load('itemnums.ts');
});

test('the numbers named before the upgrade are the numbers after it, for a weapon, armor, a belt, a bag and a small piece', async () => {
  const p = await Player.create('Hammerfall');
  await sql(`update public.characters set level = 60, gold = 900000000, side = 'sunreach', class = 'warden', action = null, city_spot = 'hm_smithy' where id = $1`, [p.heroId]);
  const step = (await p.call('get_city_state')).upgrade_step;
  assert.ok(step > 0);
  // One piece of every kind that has numbers of its own: a strong one and the weakest.
  const kinds = await sql(`select distinct on (k, ord) id, k from (
      select t.id, case when t.slot in ('weapon', 'belt', 'backpack', 'bag', 'shield', 'chest') then t.slot end k, t.min_level, o.ord,
             row_number() over (partition by t.slot, o.ord order by case when o.ord = 1 then t.min_level else -t.min_level end, t.id) rn
        from public.item_templates t cross join (values (1), (2)) o(ord)) x where k is not null and rn = 1 order by k, ord, id`);
  assert.ok(kinds.length >= 8, JSON.stringify(kinds));
  kinds.push(...await sql(`select id, 'spells' k from public.item_templates where wtype = 'wand' and spell_power > 0 order by min_level, id limit 1`));   // its spell power grows, too
  const entry = async (id) => (await p.call('sync')).inventory.find((e) => e.id === id);
  let grew = 0, waited = 0;
  for (const { id: item } of kinds) {
    const [{ id: raw }] = await sql(`insert into public.inventory (character_id, item_id, quality_mult) values ($1, $2, 1) returning id`, [p.heroId, item]), id = Number(raw);
    for (let up = 0; up < 4; up++) {
      const e = await entry(id), g = G.upgradeGain(e, up, step);
      assert.equal(await p.call('upgrade_item', { p_inventory_id: id }), up + 1);
      const was = N.itemNums(e), is = N.itemNums(await entry(id)), rows = N.numRows(was, is);
      const real = rows.map((r) => [r.key, N.numText(r, was[r.key] ?? 0), N.numText(r, is[r.key] ?? 0)]).filter(([, a, b]) => a !== b);
      assert.deepEqual(g.rows.map((r) => [r.key, r.now, r.then]), real, `${item} +${up + 1}`);
      if (g.rows.length) grew++;
      else if (g.later) { waited++; assert.ok(g.later.up > up + 1); }
    }
    await sql(`delete from public.inventory where id = $1`, [id]);
  }
  assert.ok(grew > 10 && waited > 0, `${grew} grew, ${waited} waited`);
});

test('what a hero hits with grows by what the smith named', async () => {
  const p = await Player.create('Hammerhand');
  await sql(`update public.characters set level = 20, gold = 900000000, side = 'sunreach', class = 'warden', action = null, city_spot = 'hm_smithy' where id = $1`, [p.heroId]);
  const [{ id: raw }] = await sql(`insert into public.inventory (character_id, item_id, quality_mult) values ($1, 'pale_cleaver', 1) returning id`, [p.heroId]), id = Number(raw);
  const own = async () => (await sql(`select round(t.atk * i.quality_mult)::int n from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1`, [id]))[0].n;
  const step = (await p.call('get_city_state')).upgrade_step, e = (await p.call('sync')).inventory.find((x) => x.id === id);
  const atk = G.upgradeGain(e, 0, step).rows.find((r) => r.key === 'atk');
  assert.equal(String(await own()), atk.now);
  await p.call('upgrade_item', { p_inventory_id: id });
  assert.equal(String(await own()), atk.then);
});
