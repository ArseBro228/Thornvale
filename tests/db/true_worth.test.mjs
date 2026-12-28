// v0.40.7 (migration 0314): what is yours is worth what it says.
import { test, before } from 'node:test';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';
import { useDb, sql, Player, GameError } from './helpers.mjs';

useDb();

const gold = async (p) => (await p.hero()).gold;
const refused = (k) => (e) => { assert.ok(e instanceof GameError, e.message); assert.equal(JSON.parse(e.details ?? '{}').k, k, e.message); return true; };
/** Strong heroes in the city with this much gold. */
async function heroes(names, g = 1000) {
  const out = [];
  for (const n of names) {
    const p = await Player.create(n);
    await sql(`update public.characters set gold = $2, level = 10 where id = $1`, [p.heroId, g]);
    out.push(p);
  }
  return out;
}
async function party(lead, ...mates) {
  for (const m of mates) {
    await lead.call('party_invite', { p_name: (await m.hero()).name });
    await m.call('party_accept', { p_party: (await m.call('party_state')).invites[0].party_id });
  }
}

test('a stake binds the two who agreed: their friends neither pay nor win', async () => {
  const [a, a2, b, b2, b3] = await heroes(['Stakeone', 'Friendone', 'Staketwo', 'Friendtwo', 'Friendthree']);
  await party(a, a2);
  await party(b2, b, b3);   // the one who accepts does not have to be the leader
  await sql('update public.characters set gold = 0 where id = $1', [b3.heroId]);   // nor do friends need the gold
  const id = await a.call('pvp_challenge', { p_target: b.heroId, p_stake: 900 });
  const [{ body }] = await sql('select body from public.adventure_log where character_id = $1 order by id desc limit 1', [b.heroId]);
  assert.match(body, /Stakeone and you stake 900 gold each, the others fight for honour/);
  const f = await b.call('pvp_accept', { p_id: id });
  assert.deepEqual([...f.stakers].sort(), [a.heroId, b.heroId].sort());
  assert.ok(f.log.some((l) => /^Stakeone and Staketwo stake 900 gold each\. The others fight for honour\.$/.test(l.x)), JSON.stringify(f.log));
  assert.deepEqual([await gold(a), await gold(a2), await gold(b), await gold(b2), await gold(b3)], [100, 1000, 100, 1000, 0]);
  // The one who staked falls out, the friends fight on; then they give up too.
  for (const p of [b, b2, b3]) {
    for (let i = 0; i < 40; i++) {
      const s = await p.call('pvp_state', { p_id: id });
      if (s.status !== 'active' || s.fighters.find((x) => x.id === p.heroId).out) break;
      await p.call('pvp_act', { p_id: id, p_action: 'yield', p_target: null }).catch(async () => {
        await sql(`update public.pvp_fights set turn_ends_at = now() - interval '1 second' where id = $1`, [id]);
      });
    }
  }
  const [w] = await sql('select status, winner from public.pvp_fights where id = $1', [id]);
  assert.deepEqual(w, { status: 'done', winner: 'a' });
  assert.deepEqual([await gold(a), await gold(a2), await gold(b), await gold(b2), await gold(b3)], [1900, 1000, 100, 1000, 0]);
});

/** A staked party fight, brought to an end by the server's own function. */
async function ended(win, old) {
  const [a, a2, b] = await heroes(['Enda', 'Endb', 'Endc']);
  await party(a, a2);
  const id = await a.call('pvp_challenge', { p_target: b.heroId, p_stake: 300 });
  await b.call('pvp_accept', { p_id: id });
  if (old) {   // as it began before 0314: no names in its state, everybody paid
    await sql(`update public.pvp_fights set state = state - 'stakers' where id = $1`, [id]);
    await sql('update public.characters set gold = gold - 300 where id = $1', [a2.heroId]);
  }
  await sql('select public.pvp_save(public.pvp_finish(p, $2)) from public.pvp_fights p where id = $1', [id, win]);
  return [await gold(a), await gold(a2), await gold(b)];
}

test('a draw returns the stake to those who put it up', async () => assert.deepEqual(await ended('draw'), [1000, 1000, 1000]));
test('the one who accepted takes the whole pot', async () => assert.deepEqual(await ended('b'), [700, 1000, 1300]));
test('a fight that began under the old rule is paid by the old rule', async () => assert.deepEqual(await ended('a', true), [1150, 1150, 700]));
test('a draw under the old rule returns the stake to everybody', async () => assert.deepEqual(await ended('draw', true), [1000, 1000, 1000]));

test('a stake needs the gold of the one who offers and of the one who accepts', async () => {
  const [a, b] = await heroes(['Poora', 'Poorb'], 100);
  await assert.rejects(a.call('pvp_challenge', { p_target: b.heroId, p_stake: 101 }), refused('e_need_gold_for_that_stake'));
  const id = await a.call('pvp_challenge', { p_target: b.heroId, p_stake: 100 });
  await sql('update public.characters set gold = 99 where id = $1', [b.heroId]);
  await assert.rejects(b.call('pvp_accept', { p_id: id }), refused('e_need_gold_for_that_stake'));
  await sql('update public.characters set gold = case when id = $1 then 100 else 99 end where id in ($1, $2)', [b.heroId, a.heroId]);
  await assert.rejects(b.call('pvp_accept', { p_id: id }), refused('e_challenger_no_longer_has'));
  assert.deepEqual([await gold(a), await gold(b)], [99, 100]);
});

// ---- what a piece is worth: Auto-Dismantle, and the same three functions in the client ----
let N;
before(async () => {
  const words = `export const __t = (s) => s, trObj = (x) => x, trData = (x) => x, U = (n, u) => n + u, fmtDur = (x) => x; __t.w = (n, a, b) => a;`;
  const r = await build({ stdin: { contents: `export * from './itemnums'; export { BONUS_INFO } from './types';`, resolveDir: fileURLToPath(new URL('../../src/lib', import.meta.url)), loader: 'ts' }, bundle: true, format: 'esm', write: false, logLevel: 'error',
    plugins: [{ name: 'words', setup(b) { b.onResolve({ filter: /i18n\/index\.svelte$/ }, () => ({ path: 'words', namespace: 'words' })); b.onLoad({ filter: /.*/, namespace: 'words' }, () => ({ contents: words, loader: 'js' })); } }] });
  N = await import('data:text/javascript;base64,' + Buffer.from(r.outputFiles[0].text).toString('base64'));
});
const near = (a, b) => { for (const k of new Set([...Object.keys(a), ...Object.keys(b)])) assert.ok(Math.abs((a[k] ?? 0) - (b[k] ?? 0)) < 1e-6, `${k}: ${a[k]} / ${b[k]}`); };

test('client and server count the same lines and give them the same worth', async () => {
  const keys = [...Object.keys(N.BONUS_INFO), 'spell_power', 'capacity', 'res_capacity', 'belt_uses', 'belt_carry', 'mount_speed'];
  const rows = await sql(`select k, l, public.line_worth(k, l)::float8 w from unnest($1::text[]) k, unnest(array[1, 17, 60, 70]) l`, [keys]);
  for (const r of rows) assert.ok(Math.abs(N.lineWorth(r.k, r.l) / r.w - 1) < 1e-9, `${r.k} at ${r.l}: ${N.lineWorth(r.k, r.l)} / ${r.w}`);
  // every kind of piece, in several qualities and with upgrades
  const pieces = await sql(`select to_jsonb(t) t, i.quality_mult::float8 q, i.upgrade, i.rarity, i.bonus, public.item_lines(i, t) lines
    from public.item_templates t, lateral (select * from jsonb_populate_record(null::public.inventory, jsonb_build_object('quality_mult', (array[0.85, 1, 1.1, 1.3])[1 + length(t.id) % 4],
      'upgrade', length(t.name) % 6, 'rarity', (array['common', 'epic'])[1 + length(t.id) % 2], 'bonus', '{"crit": 0.03, "vit": 4, "day:taken": -0.02}'::jsonb))) i
    where t.slot in ('belt', 'backpack', 'mount') or t.mods <> '{}' or length(t.id) % 9 = 0`);
  assert.ok(pieces.length > 200);
  const lines = pieces.map((p) => { const mine = N.itemNums({ item: p.t, quality_mult: p.q, upgrade: p.upgrade, rarity: p.rarity, bonus: p.bonus }); near(mine, p.lines); return mine; });
  const pairs = lines.slice(0, 400).map((a, i) => [a, lines[(i * 7 + 3) % lines.length], 1 + (i % 70)]);
  const says = await sql(`select public.lines_beat(p -> 0, p -> 1, (p ->> 2)::int) v from jsonb_array_elements($1::jsonb) with ordinality x(p, n) order by n`, [JSON.stringify(pairs)]);
  pairs.forEach((p, i) => { assert.equal(N.linesBeat(...p), says[i].v, JSON.stringify(p)); if (N.allBetter(p[0], p[1])) assert.equal(N.linesBeat(p[1], p[0], p[2]), false, 'a green arrow is always kept'); });
});

test('the spell power of a piece grows with its quality: in its lines, on the hero, and when better is weighed against worn', async () => {
  const [p] = await heroes(['Spellhand']);
  await sql('update public.characters set level = 60, str = 900, dex = 900, agi = 900, intellect = 900 where id = $1', [p.heroId]);
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) select $1, id, public.prof_xp_for(100) from public.proficiencies on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId]);
  await sql('delete from public.inventory where character_id = $1', [p.heroId]);
  const [{ id: staff, spell_power: own }] = await sql(`select id, spell_power::float8 from public.item_templates where wtype = 'staff' and spell_power > 0.1 and mods = '{}' and min_level < 50 order by spell_power, id limit 1`);
  const add = async (q, at = null) => (await sql(`insert into public.inventory (character_id, item_id, quality_mult, equipped, equip_slot) values ($1, $2, $3, $4, $5) returning id`, [p.heroId, staff, q, !!at, at]))[0].id;
  const lines = async (id) => (await sql(`select public.item_lines(i, t) l, to_jsonb(t) t, i.quality_mult::float8 q from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1`, [id]))[0];
  const worn = await add(1.1, 'hand1'), fine = await add(1.3), poor = await add(0.9);
  for (const [id, q] of [[worn, 1.1], [fine, 1.3], [poor, 0.9]]) {
    const { l, t } = await lines(id);
    near({ s: l.spell_power }, { s: own * q });
    near({ s: N.itemNums({ item: t, quality_mult: q, bonus: {} }).spell_power }, { s: own * q });
  }
  const has = Number((await sql(`select public.gear_info_v0110($1) ->> 'spell_bonus' n`, [p.heroId]))[0].n);
  assert.ok(Math.abs(has - own * 1.1) < 0.0006, `${has} / ${own * 1.1}`);
  // attack aside (it is the same for all three then), the finer one stays in the bag and the poorer one goes
  await sql(`update public.item_templates set atk = 0 where id = $1`, [staff]);
  const cfg = JSON.stringify({ on: true, keep: { better: true }, rules: [{ slots: ['weapon'] }] });
  const says = async (id) => { const r = (await sql('select public.auto_salvage_check($1, i, $3) r from public.inventory i where id = $2', [p.heroId, id, cfg]))[0].r; return r.keep ?? 'taken'; };
  assert.deepEqual([await says(fine), await says(poor)], ['better', 'taken']);
});

test('Auto-Dismantle keeps what may be better: belts by use and load, rings by their shares', async () => {
  const [p] = await heroes(['Keeper']);
  await sql('update public.characters set level = 60 where id = $1', [p.heroId]);
  await sql('delete from public.inventory where character_id = $1', [p.heroId]);
  const cfg = JSON.stringify({ on: true, keep: { better: true }, rules: [{ rarities: ['trash', 'common', 'uncommon', 'rare'] }] });
  const add = async (item, over = {}) => (await sql(`insert into public.inventory (character_id, item_id, equipped, equip_slot, bonus, rarity) values ($1, $2, $3, $4, $5, 'uncommon') returning id`,
    [p.heroId, item, !!over.at, over.at ?? null, JSON.stringify(over.bonus ?? {})]))[0].id;
  const says = async (id) => { const r = (await sql('select public.auto_salvage_check($1, i, $3) r from public.inventory i where id = $2', [p.heroId, id, cfg]))[0].r; return r.keep ?? 'taken'; };
  const belts = (await sql(`select id from public.item_templates where slot = 'belt' and shape is null and rarity in ('trash', 'common', 'uncommon', 'rare') order by belt_uses, belt_carry`)).map((r) => r.id);
  const [weak, strong] = [belts[0], belts.at(-1)];
  await add(weak, { at: 'belt' });
  const a = await add(strong), b = await add(strong), c = await add(weak);
  assert.deepEqual([await says(a), await says(b), await says(c)], ['better', 'taken', 'taken'], 'the better belt, its spare copy, one like the worn');
  const ring = (await sql(`select id from public.item_templates where slot = 'ring' and shape is null and min_level between 20 and 40 and mods = '{}' order by id limit 1`))[0].id;
  await add(ring, { at: 'ring1' }); await add(ring, { at: 'ring2' });
  const plain = await add(ring), shares = await add(ring, { bonus: { hp_pct: 0.05, crit: 0.03 } }), calm = await add(ring, { bonus: { 'day:taken': -0.027 } }), third = await add(ring, { bonus: { crit: 0.02 } });
  assert.deepEqual([await says(plain), await says(shares), await says(calm)], ['taken', 'better', 'better']);
  assert.equal(await says(third), 'better', 'two fingers: beaten by one copy only');
});

/** A master smith at the bench of a city workshop with everything the pattern asks for. */
async function smith(name, recipe) {
  const [p] = await heroes([name], 10_000_000);
  await sql(`update public.characters set level = 100, str = 500, city_spot = (select id from public.city_spots where city = 'hearthmoor' and station = $2 limit 1) where id = $1`, [p.heroId, recipe.station]);
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, $2, public.prof_xp_for(100)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId, recipe.prof]);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) select $1, key, 900 from jsonb_each_text($2::jsonb)
             on conflict (character_id, resource_id) do update set qty = 900`, [p.heroId, JSON.stringify(recipe.inputs)]);
  return p;
}
async function work(p, recipe, n) {
  const before = await gold(p);
  await p.call('craft_start', { p_recipe: recipe.id, p_times: n });
  await sql(`update public.characters set action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await p.call('sync');
  return { last: (await p.hero()).craft_last, paid: before - (await gold(p)) };
}
const dearest = async () => (await sql(`select * from public.recipes where tier = 18 and kind = 'weapon' and prof = 'smithing' order by gold desc limit 1`))[0];

test('a tool saves a share of what the workshop was paid, however good it is', async () => {
  const r = await dearest(), p = await smith('Thrifty', r);
  const bare = await work(p, r, 5);
  assert.equal(bare.last.paid, r.gold * 5);
  assert.ok(bare.paid >= r.gold * 5);
  const kind = (await sql(`select public.prof_tool('smithing') k`))[0].k;
  const [{ id: tool }] = await sql(`insert into public.inventory (character_id, item_id, quality, quality_mult, rarity, upgrade, equipped, equip_slot)
    values ($1, (select id from public.item_templates where tool_kind = $2 and tool_tier = 1 and shape is null limit 1), 'normal', 1, 'common', 0, true, 'tool_' || $2) returning id`, [p.heroId, kind]);
  const first = await work(p, r, 5);
  assert.equal(bare.paid - first.paid, Math.floor(r.gold * 5 * 0.04), 'a plain tool of the first tier: 4%');
  await sql(`update public.inventory set item_id = (select id from public.item_templates where tool_kind = $2 and tool_tier = 18 and shape is null limit 1), quality = 'masterwork', quality_mult = 1.3, upgrade = 40 where id = $1`, [tool, kind]);
  const best = await work(p, r, 5);
  assert.ok(best.paid > r.gold * 5 * 0.1 && best.paid < first.paid, `${best.paid} of ${r.gold * 5}`);
  await sql(`insert into public.character_charters (character_id, prof) values ($1, 'smithing') on conflict do nothing`, [p.heroId]);
  await sql(`insert into public.character_charter_nodes (character_id, node_id, rank) select $1, id, 10 from public.charter_nodes where effect = 'craft_fee' and prof = 'smithing' limit 1`, [p.heroId]);
  const fair = await work(p, r, 5);
  assert.ok(fair.last.paid < r.gold * 5, 'Fair Prices still make the work cheaper');
  assert.ok(fair.paid > fair.last.paid * 0.1 && fair.paid < best.paid, `${fair.paid} of ${fair.last.paid}`);
});

test('the bench names the pieces it made', async () => {
  const r = await dearest(), p = await smith('Maker', r);
  const { last } = await work(p, r, 5);
  const mine = (await sql(`select id::float8 id from public.inventory where character_id = $1 and item_id = $2 order by id`, [p.heroId, r.out_id])).map((x) => x.id);
  assert.equal(last.made.length, last.ok + last.junk);
  assert.deepEqual([...last.made].sort((a, b) => a - b), mine);
});

test('a reforge and a vault answer to what the screen showed', async () => {
  const [p] = await heroes(['Twotaps'], 10_000_000);
  await sql(`update public.characters set level = 100, city_spot = (select id from public.city_spots where city = 'hearthmoor' and station = 'melee' limit 1) where id = $1`, [p.heroId]);
  const line = await sql(`select * from public.recipes where out_id like 'shop\\_slash1\\_%' and kind = 'weapon' and station = 'melee' order by tier limit 4`);
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, $2, public.prof_xp_for(100)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId, line[0].prof]);
  for (const r of line) for (const k of Object.keys(r.inputs)) await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, 900) on conflict (character_id, resource_id) do update set qty = 900`, [p.heroId, k]);
  const [{ id }] = await sql(`insert into public.inventory (character_id, item_id) values ($1, $2) returning id`, [p.heroId, line[0].out_id]);
  const args = { p_inv: Number(id), p_station: 'melee', p_keep: true, p_from: line[0].out_id };
  await p.call('reforge_item', args);
  const paid = await gold(p);
  await assert.rejects(p.call('reforge_item', args), refused('e_bag_changed'));
  assert.equal(await gold(p), paid);
  assert.equal((await sql(`select item_id from public.inventory where id = $1`, [id]))[0].item_id, line[1].out_id);
  await p.moveTo('rimeholt');
  await sql(`update public.characters set city_spot = 'rimeholt_bank' where id = $1`, [p.heroId]);
  assert.equal(await p.call('bank_vault_buy', { p_grade: 1 }), 1);
  const left = await gold(p);
  await assert.rejects(p.call('bank_vault_buy', { p_grade: 1 }), refused('e_vault_changed'));
  assert.equal(await gold(p), left);
  assert.equal(await p.call('bank_vault_buy', { p_grade: 2 }), 2);
});

test('what is made of wood comes apart into wood', async () => {
  const odd = await sql(`select t.id from public.recipes r join public.item_templates t on t.id = r.out_id
    where r.out_kind = 'item' and (t.wtype in ('deck', 'quill', 'bow') or t.tool_kind in ('fishrod', 'rod', 'hammer'))
      and not exists (select 1 from jsonb_object_keys(public.dismantle_yield(jsonb_populate_record(null::public.inventory, '{"quality": "normal", "upgrade": 0}'), t)) k
                       where r.inputs ? k or (k like 'wood\\_%' and r.inputs ? replace(k, 'wood', 'plank')) or (k like 'ore\\_%' and r.inputs ? replace(k, 'ore', 'ingot')))`);
  assert.deepEqual(odd, []);
});
