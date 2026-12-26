// v0.41.6: only what changed travels (play_parts), a hero's bonuses are added up at once, dictionaries come as news, and a crowd that comes
// back at once is caught up one hero at a time.
import { after, test } from 'node:test';
import assert from 'node:assert/strict';
import pg from 'pg';
import { heldHashes, mergeParts, whole } from '../../src/lib/parts.ts';
import { db, useDb, sql, Player, clime } from './helpers.mjs';

useDb();
const one = async (q, p) => Object.values((await sql(q, p))[0] ?? {})[0];
/** Dice of this file's own, the same every run. */
function dice(seed) {
  let s = seed;
  const f = () => { s = (Math.imul(s, 1664525) + 1013904223) >>> 0; return s / 2 ** 32; };
  return { f, n: (k) => Math.floor(f() * k), pick: (a) => a[Math.floor(f() * a.length)] };
}
const size = (x) => JSON.stringify(x).length;

// ---------------------------------------------------------------- only what changed

test('pieces put together are the whole answer, whatever it looks like and however it changes', async () => {
  const d = dice(7);
  const words = ['', 'a', 'Zed', 'Тернова долина', '"quoted" \\ back\nline', '2026-12-26T12:00:00.5+00:00', 'a longer text that does not fit into forty-two letters and gets a hash', 'х'.repeat(300)];
  const names = ['hp', 'name', 'character', 'inventory', 'log', 'battle', 'a b', '#', '.x', 'ключ', '', 'records'], top = names.filter(Boolean);   // (a thing without a name is a list)
  const plain = () => d.pick([null, true, false, 0, -3, 1.5, 0.0000012, 12345678901, d.pick(words)]);
  const thing = (deep, from = names) => { const o = {}; for (let i = d.n(9); i > 0; i--) o[d.pick(from)] = value(deep - 1); return o; };
  let ids = 0;
  const row = (deep) => ({ id: d.pick([++ids, `r${++ids}`, `r${++ids}`]), q: d.n(5), item: d.n(3) ? undefined : thing(deep), note: d.pick(words) });
  const rows = (deep) => Array.from({ length: d.n(7) }, () => row(deep));
  function value(deep) {
    if (deep <= 0) return plain();
    return d.pick([plain, plain, () => thing(deep), () => rows(deep), () => rows(deep), () => Array.from({ length: d.n(5) }, plain), () => [...rows(deep), ...(d.n(2) ? [{ id: 'with space', q: 1 }] : [{ q: 2 }])],
      () => { const r = rows(deep); return r.length ? [...r, { ...r[0], q: 99 }] : r; }])();
  }
  /** The same thing, a little different. */
  function change(v) {
    if (Array.isArray(v)) {
      const a = v.map((x) => (d.n(4) ? x : change(x)));
      if (!d.n(3)) a.splice(d.n(a.length + 1), 0, row(1));
      if (a.length && !d.n(3)) a.splice(d.n(a.length), 1);
      if (!d.n(6)) a.reverse();
      return a;
    }
    if (v && typeof v === 'object') {
      const o = {};
      for (const [k, x] of Object.entries(v)) if (d.n(12)) o[k] = d.n(3) ? x : k === 'id' ? x : change(x);
      if (!d.n(3)) o[d.pick(top)] = value(2);
      return o;
    }
    return plain();
  }
  let pieces = 0, same = 0;
  for (let run = 0; run < 40; run++) {
    let now = run % 4 === 3 ? rows(2) : thing(3, top), held = null;
    for (let step = 0; step < 25; step++) {
      const text = JSON.stringify(now), truth = JSON.parse(text);
      const a = await one('select public.play_parts($1::json, $2::jsonb)', [text, JSON.stringify(heldHashes(held))]);
      if (a.u) same++; else {
        held = mergeParts(held, a);
        assert.ok(held, `run ${run}, step ${step}: the pieces do not add up`);
        pieces += Object.values(a.c).filter((x) => Array.isArray(x) && x.length === 4).length;
      }
      assert.deepEqual(whole(held ?? new Map()), truth, `run ${run}, step ${step}`);
      if (d.n(5)) now = change(truth);
    }
  }
  assert.ok(pieces > 100 && same > 10, `${pieces} in pieces, ${same} unchanged`);
});

test('an answer without things, and one the client holds too much of', async () => {
  const parts = (d, held, h = null) => one('select public.play_parts($1::json, $2::jsonb, $3)', [d === null ? null : JSON.stringify(d), JSON.stringify(held), h]);
  assert.deepEqual(await parts(null, {}), { d: null });
  assert.deepEqual(await parts(7, {}, 'abc'), { d: 7, h: 'abc' });
  assert.deepEqual(await parts('text', {}), { d: 'text' });
  assert.deepEqual(await parts({ a: 1 }, []), { d: { a: 1 } }, 'a client that says nonsense gets the whole');
  assert.deepEqual(await parts({}, {}), { u: 1 });
  assert.deepEqual(await parts({ a: 1 }, { a: [2], b: ['x'] }, 'abc'), { c: { a: 1 }, x: ['b'], h: 'abc' });
  // more than 60,000 letters of hashes: cheaper to begin again
  const again = await parts({ a: 1, b: [1, 2] }, { a: [1], b: 'x'.repeat(60001) });
  assert.equal(again.z, 1);
  assert.deepEqual(whole(mergeParts(mergeParts(null, { z: 1, c: { old: 1 } }), again)), { a: 1, b: [1, 2] });
});

/** A client: remembers what it holds of every answer, asks through play(), and puts the answers together. */
function client(p) {
  const held = new Map();
  let n = 0;
  return {
    held,
    /** Asks for all of it in one batch, after `first` (actions). Returns the answers as the game sees them, and the entries as they came. */
    async ask(calls, first = []) {
      const c = [...first, ...calls.map(([f, a]) => ({ f, ...(a ? { a } : {}), p: heldHashes(held.get(f)) }))];
      const r = (await p.call('play', { p: JSON.stringify({ k: `light-travel-${p.heroId.slice(0, 8)}-${++n}`, i: 'tab-1', t: Date.now(), c }) })).r;
      for (const e of r) assert.ok(!e.e, JSON.stringify(e.e));
      const out = {}, came = {};
      calls.forEach(([f], i) => {
        const e = r[first.length + i];
        if (e.c || e.z) { const next = mergeParts(held.get(f), e); assert.ok(next, `${f}: the pieces do not add up`); held.set(f, next); }
        came[f] = e;
        out[f] = 'd' in e ? e.d : whole(held.get(f) ?? new Map());
      });
      return { out, came, first: r.slice(0, first.length).map((e) => e.d) };
    },
  };
}
const BIG = [['get_my_state'], ['get_city_state'], ['get_town'], ['nearby'], ['ground_here'], ['auto_sessions_mine', { p_limit: 5 }], ['battles_recent', { p_limit: 15 }],
  ['friends_state'], ['trade_state'], ['pvp_poll'], ['my_guild'], ['siege_state'], ['settlement_state']];

test('a hero lives through things, and the game sees at every step what the server\'s functions say', { timeout: 300_000 }, async () => {
  const p = await Player.create('Lightfoot'), friend = await Player.create('Bystander');
  await clime({ on: true, night: false });
  await sql(`update public.characters set stat_points = 20, gold = 90000, level = 20, location = 'mossy_hollow', city_spot = null where id = any($1)`, [[p.heroId, friend.heroId]]);
  await sql(`select public.roll_item($1, x.id) from (select id from public.item_templates where base_id is null and slot in ('weapon', 'chest', 'ring', 'legs') and min_level <= 20 order by md5(id) limit 25) x`, [p.heroId]);
  await sql(`insert into public.monster_records (character_id, monster_id, fights, kills) select $1, id, 5, 60 from public.monsters order by md5(id) limit 40 on conflict do nothing`, [p.heroId]);
  await sql(`insert into public.monster_records (character_id, monster_id, fights, kills) values ($1, 'thornrat', 80, 80) on conflict (character_id, monster_id) do update set kills = 80`, [p.heroId]);
  await p.call('nearby');   // (marks the hero as seen)
  const c = client(p), bag = () => sql('select id from public.inventory where character_id = $1 and not equipped order by id', [p.heroId]);
  const steps = {
    'the first look': async () => [],
    'nothing at all': async () => [],
    'a point spent': async () => [{ f: 'allocate_stat', a: { p_stat: 'vit', p_amount: 1 }, g: 'a' }],
    'a piece put on': async () => [{ f: 'equip_item', a: { p_inventory_id: await one(`select public.roll_item($1, 'worn_belt')`, [p.heroId]) && await one(`select max(id) from public.inventory where character_id = $1 and item_id = 'worn_belt'`, [p.heroId]) }, g: 'a' }],
    'new finds': async () => { await sql(`select public.roll_item($1, 'worn_belt')`, [p.heroId]); await sql(`select public.res_add($1::uuid, 'hide_1', 3)`, [p.heroId]); return []; },
    'things sold': async () => { await sql(`delete from public.inventory where id = any($1)`, [(await bag()).slice(3, 9).map((r) => r.id)]); return []; },
    'a piece dropped here by somebody else': async () => {
      await sql(`select public.roll_item($1, 'worn_belt')`, [friend.heroId]);
      await friend.call('drop_item', { p_inv: await one(`select max(id) from public.inventory where character_id = $1 and not equipped`, [friend.heroId]) });
      return [];
    },
    'a fight begins': async () => { await p.call('start_fight', { p_monster: 'thornrat' }); return []; },
    'a blow': async () => { const b = await p.call('fight_action', { p_action: 'attack' }); assert.ok(b); return []; },
    'the fight is over': async () => { await sql(`update public.battles set monster_hp = 1 where character_id = $1 and status = 'active'`, [p.heroId]); for (let i = 0; i < 40 && (await one(`select count(*)::int from public.battles where character_id = $1 and status = 'active'`, [p.heroId])); i++) await p.call('fight_action', { p_action: 'attack' }); return []; },
    'Auto-Battle': async () => [{ f: 'start_auto', a: { p_monster: 'thornrat' }, g: 'a' }],
    'two fights later': async () => { await sql(`update public.characters set action_started_at = now() - interval '40 seconds', action_ends_at = now() - interval '25 seconds' where id = $1`, [p.heroId]); await p.call('sync'); return []; },
    'it stops': async () => [{ f: 'stop_auto', g: 'a' }],
    'into the city': async () => { await sql(`update public.characters set location = 'hearthmoor', city_spot = 'hm_gate', action = null where id = $1`, [p.heroId]); return []; },
    'a quest': async () => { await sql(`insert into public.character_quests (character_id, quest_id, status, progress) values ($1, 'cap_rats', 'active', 2) on conflict do nothing`, [p.heroId]); return []; },
    'letters and gold': async () => { await sql(`update public.characters set gold = gold + 77, xp = xp + 5 where id = $1`, [p.heroId]); return []; },
    'an empty bag': async () => { await sql(`delete from public.inventory where character_id = $1`, [p.heroId]); return []; },
    'nothing once more': async () => [],
  };
  const weight = {};
  for (const [what, step] of Object.entries(steps)) {
    const first = await step();
    const { out, came } = await c.ask(BIG, first);
    weight[what] = Object.fromEntries(Object.entries(came).map(([f, e]) => [f, size(e)]));
    for (const [f, a] of BIG) assert.deepEqual(out[f], await p.call(f, a ?? {}), `${f} after: ${what}`);
  }
  // and that is the point of it
  for (const [f, big] of Object.entries({ get_my_state: 20000, get_city_state: 8000, get_town: 3000, nearby: 300 })) {
    assert.ok(weight['the first look'][f] > big, `${f} is big: ${weight['the first look'][f]}`);
    assert.ok(weight['nothing at all'][f] < 60, `${f} when nothing changed: ${weight['nothing at all'][f]}`);
  }
  assert.ok(weight['letters and gold'].get_my_state < 700, `gold and xp: ${weight['letters and gold'].get_my_state}`);
});

test('a turn of a fight in parts is the same turn', async () => {
  const p = await Player.create('Halfturn');
  await sql(`update public.characters set level = 12, vit = 60, location = 'mossy_hollow', city_spot = null where id = $1`, [p.heroId]);
  let b = await p.call('start_fight', { p_monster: 'moss_beetle' });
  const id = b.id;
  await sql(`update public.battles set monster_hp = 4000, monster_max_hp = 4000 where id = $1`, [id]);
  let held = null, lines = b.log.length, full = 0, sent = 0;
  for (let turn = 0; turn < 12 && b.status === 'active'; turn++) {
    if (turn === 9) await sql(`update public.battles set monster_hp = 1 where id = $1`, [id]);
    // the same moment twice: once in parts, once whole as a client before v0.41.6 asks
    const args = { p_action: turn % 3 === 2 ? 'defend' : 'attack', p_since: lines, p_battle: id };
    await sql('savepoint twice');
    await sql(`select setseed($1)`, [turn / 20]);
    const e = await p.call('fight_action', { ...args, p_held: JSON.stringify(heldHashes(held)) });
    await sql('rollback to savepoint twice');
    await sql(`select setseed($1)`, [turn / 20]);
    b = await p.call('fight_action', args);
    held = mergeParts(held, e);
    assert.deepEqual(whole(held), b, `turn ${turn}`);
    if (turn) { full += size(b); sent += size(e); }
    lines += b.log.length;
  }
  assert.notEqual(b.status, 'active', 'the fight ended');
  assert.ok(sent < full * 0.5, `${sent} of ${full} letters`);
});

test('a list of old fights comes without the hero as they were, a single fight with it', async () => {
  const p = await Player.create('Chronicler');
  await sql(`insert into public.battles (character_id, monster_id, monster_name, monster_level, monster_atk, mode, status, hero_hp, hero_max_hp, monster_hp, monster_max_hp, hero, started_at, ended_at)
    select $1, 'thornrat', 'T', 1, 1, 'manual', 'won', 1, 1, 0, 1, '{"atk": 5}', now(), now() from generate_series(1, 3)`, [p.heroId]);
  const list = await p.call('battles_recent', { p_limit: 5 });
  assert.equal(list.length, 3);
  assert.ok(list.every((b) => !('hero' in b) && b.monster_name === 'T'));
  assert.deepEqual((await p.call('battles_recent', { p_limit: 1 })).map((b) => b.hero.atk), [5]);
});

test('the state says how far the quests are, what is in the pouch and how Auto-Battle goes', async () => {
  const p = await Player.create('Teller');
  await sql(`update public.characters set level = 12, vit = 90, str = 90, location = 'mossy_hollow', city_spot = null where id = $1`, [p.heroId]);
  await sql(`delete from public.character_quests where character_id = $1`, [p.heroId]);
  await sql(`insert into public.character_quests (character_id, quest_id, status, progress) values ($1, 'cap_rats', 'active', 0), ($1, 'init_bard', 'claimed', 3) on conflict (character_id, quest_id) do update set status = excluded.status, progress = excluded.progress`, [p.heroId]);
  await sql(`insert into public.monster_records (character_id, monster_id, fights, kills) values ($1, 'thornrat', 80, 80) on conflict (character_id, monster_id) do update set kills = 80`, [p.heroId]);
  let s = await p.call('get_my_state');
  assert.deepEqual(s.quests_now, { cap_rats: ['active', 0] });
  assert.equal(s.tally, null);
  assert.deepEqual(s.pouch, Object.fromEntries((await sql(`select consumable_id k, qty from public.character_consumables where character_id = $1 and qty > 0`, [p.heroId])).map((r) => [r.k, r.qty])));
  await p.call('start_auto', { p_monster: 'thornrat' });
  await sql(`update public.characters set action_started_at = now() - interval '4 minutes', action_ends_at = now() - interval '100 seconds' where id = $1`, [p.heroId]);
  s = await p.call('sync');
  const [run] = await p.call('auto_sessions_mine', { p_limit: 1 });
  assert.ok(run.fights >= 2 && !run.ended_at, `${run.fights} fights`);
  assert.deepEqual(s.tally, run);
  assert.deepEqual(s.quests_now.cap_rats, [run.won >= 6 ? 'ready' : 'active', Math.min(6, run.won)]);
  await p.call('stop_auto');
  assert.equal((await p.call('get_my_state')).tally, null);
});

// ---------------------------------------------------------------- bonuses

test('all bonuses at once are the bonuses one by one, for heroes who have plenty of them', { timeout: 300_000 }, async () => {
  const boss = await Player.create('Sheetlord');
  await sql(`insert into public.admins (user_id, added_by) values ($1, 'test')`, [boss.userId]);
  await sql(`update public.lab_switch set enabled = true, max_bots = 5000`);
  const made = await boss.call('lab_spawn', { p_count: 9, p_opts: { squad: 'sheet', set: { level: 60, class: 'random', race: 'spread', role: 'auto', spec: 'auto', stats: 'auto', gear: 'auto', skills: 'auto', side: 'spread', gold: 1, heal: true } } });
  const more = [
    `insert into public.character_masteries select $1, id from public.masteries order by md5(id || $1::text) limit 5 on conflict do nothing`,
    `insert into public.character_trainings select $1, id, 2 from public.trainings order by md5(id || $1::text) limit 25 on conflict do nothing`,
    `insert into public.character_perks (character_id, perk_id, rank) select $1, id, 1 from public.perks where class in ('web', 'branch') and kind <> 'start' order by md5(id || $1::text) limit 60 on conflict do nothing`,
    `insert into public.character_proficiencies (character_id, prof_id, xp) select $1, id, 40000 from public.proficiencies on conflict (character_id, prof_id) do update set xp = excluded.xp`,
    `update public.inventory set bonus = coalesce(bonus, '{}') || '{"crit_dmg": 0.11, "living": 0.02, "dmg_fire": 0.07, "loot_pct": 0.05, "cdr": 0.04}' where character_id = $1 and equipped and id % 2 = 0`,
    `update public.inventory set durability = 0 where id = (select max(id) from public.inventory where character_id = $1 and equipped)`,
  ];
  const [dish] = await sql(`select to_regclass('public.dishes') is not null ok`);
  assert.ok(dish.ok);
  let found = 0;
  for (const h of made) {
    for (const q of more) await sql(q.replaceAll('$1::text', `'${h.id}'`).replaceAll('$1', `'${h.id}'::uuid`));
    const keys = (await sql(`select distinct k from (
        select effect k from public.perks union all select jsonb_object_keys(fx) from public.perks where jsonb_typeof(fx) = 'object'
        union all select jsonb_object_keys(effects) from public.masteries where jsonb_typeof(effects) = 'object' union all select effect from public.trainings
        union all select jsonb_object_keys(fx) from public.races where jsonb_typeof(fx) = 'object' union all select jsonb_object_keys(fx) from public.sides where jsonb_typeof(fx) = 'object'
        union all select jsonb_object_keys(bonus) from public.inventory where character_id = $1 and jsonb_typeof(bonus) = 'object'
        union all select jsonb_object_keys(mods) from public.item_templates where jsonb_typeof(mods) = 'object'
        union all select unnest(array['atk_pct', 'def_pct', 'hp_pct', 'mana_pct', 'regen', 'dodge', 'crit', 'xp_pct', 'gold_pct', 'pet', 'no_such_thing'])) x where k is not null order by 1`, [h.id])).map((r) => r.k);
    assert.ok(keys.length > 100, `${keys.length} kinds of bonus`);
    const off = await sql(`select set_config('tv.cs_on', '', true), public.stats_forget()`) && await sql(`select k, public.perk_bonus($1, k)::float8 b, public.gear_fx($1, k)::float8 g from unnest($2::text[]) k`, [h.id, keys]);
    const on = await sql(`select set_config('tv.cs_on', '1', true), public.stats_forget()`) && await sql(`select k, public.perk_bonus($1, k)::float8 b, public.gear_fx($1, k)::float8 g from unnest($2::text[]) k`, [h.id, keys]);
    for (const [i, r] of off.entries()) {
      assert.ok(Math.abs(r.b - on[i].b) < 1e-9, `${h.name}: ${r.k} is ${on[i].b}, one by one ${r.b}`);
      assert.ok(Math.abs(r.g - on[i].g) < 1e-9, `${h.name}: gear ${r.k} is ${on[i].g}, one by one ${r.g}`);
    }
    found += off.filter((r) => r.b !== 0).length;
    // and the sheet made of them is the same with the memory of a request and without
    const a = await one('select to_jsonb(x) from public.char_stats($1) x', [h.id]);
    await sql(`select set_config('tv.cs_on', '', true), public.stats_forget()`);
    assert.deepEqual(a, await one('select to_jsonb(x) from public.char_stats($1) x', [h.id]), h.name);
  }
  assert.ok(found > 200, `${found} bonuses that are not nothing`);
});

test('the memory of a request ends with every change, also when the request has begun anew', async () => {
  const p = await Player.create('Freshly');
  await sql('update public.characters set stat_points = 9 where id = $1', [p.heroId]);
  for (const gen of ['', '1', '2', '40']) {
    await sql(`select set_config('tv.cs_gen', $1, true)`, [gen]);
    const c = client(p);
    const spend = { f: 'allocate_stat', a: { p_stat: 'vit', p_amount: 1 } };
    const r = (await p.call('play', { p: JSON.stringify({ k: `fresh-stats-${gen}-00`, i: 't', t: Date.now(), c: [{ f: 'get_my_state' }, spend, { f: 'get_my_state' }, spend, { f: 'get_my_state' }] }) })).r;
    const vit = [r[0], r[2], r[4]].map((e) => e.d.stats.vit), hp = [r[0], r[2], r[4]].map((e) => e.d.stats.max_hp);
    assert.deepEqual(vit, [vit[0], vit[0] + 1, vit[0] + 2], `with ${gen || 'nothing'} left from before`);
    assert.ok(hp[2] > hp[1] && hp[1] > hp[0], String(hp));
    assert.deepEqual((await c.ask([['get_my_state']])).out.get_my_state.stats, (await p.call('get_my_state')).stats);
  }
});

test('inside one request the bonuses follow what is worn, eaten and learned', async () => {
  const p = await Player.create('Follower');
  await sql(`select set_config('tv.cs_on', '1', true)`);
  const read = async () => (await sql(`select public.gear_fx($1, 'crit_dmg')::float8 g, public.perk_bonus($1, 'crit_dmg')::float8 b, (select s.max_hp from public.char_stats($1) s) hp`, [p.heroId]))[0];
  const none = await read();
  const inv = await one(`insert into public.inventory (character_id, item_id, bonus) values ($1, 'worn_belt', '{"crit_dmg": 0.25, "vit": 40}') returning id`, [p.heroId]);
  assert.deepEqual(await read(), none, 'in the bag it does nothing');
  await sql(`update public.inventory set equipped = false, equip_slot = null where character_id = $1 and equip_slot = 'belt'`, [p.heroId]);
  await sql(`update public.inventory set equipped = true, equip_slot = 'belt' where id = $1`, [inv]);
  const worn = await read();
  assert.deepEqual([worn.g, worn.b], [none.g + 0.25, none.b + 0.25]);
  assert.ok(worn.hp > none.hp, 'more Vitality, more health');
  await sql(`update public.inventory set durability = 0, max_durability = 50 where id = $1`, [inv]);
  assert.equal((await read()).g, none.g, 'broken: nothing');
  await sql(`delete from public.inventory where id = $1`, [inv]);
  assert.equal((await read()).b, none.b);
  await sql(`insert into public.character_perks (character_id, perk_id, rank) select $1, id, 1 from public.perks where (fx ->> 'crit_dmg')::numeric > 0 or effect = 'crit_dmg' order by id limit 1`, [p.heroId]);
  assert.ok((await read()).b > none.b, 'a passive');
});

// ---------------------------------------------------------------- words

const minutes = (n) => new Date(Date.now() - n * 60_000).toISOString();
test('news of a language: the whole of it in pages, then only what came and went', async () => {
  const p = await Player.create('Wordsmith'), a = await Player.create('Linguist');
  await sql('insert into public.admins (user_id) values ($1)', [a.userId]);
  const all = await p.call('tr_dict', { p_lang: 'ru' });
  // the whole
  const got = { ui: {}, content: {}, code: {} };
  let after = null, pages = 0, first;
  do {
    const n = await p.call('tr_news', { p_lang: 'ru', p_rev: null, p_since: null, p_after: after });
    first ??= n;
    for (const s of ['ui', 'content', 'code']) Object.assign(got[s], n[s]);
    assert.ok(size(n) < 1_500_000);
    after = n.next ?? null; pages++;
  } while (after);
  const count = Object.keys(got.ui).length + Object.keys(got.content).length + Object.keys(got.code).length;
  assert.deepEqual([got.ui, got.content, got.code], [all.ui, all.content, all.code]);
  assert.equal(pages, Math.floor(count / 3000) + 1);
  assert.equal(first.rev, all.rev);
  // nothing new
  assert.deepEqual(await p.call('tr_news', { p_lang: 'ru', p_rev: all.rev, p_since: first.at }), { rev: all.rev, same: true });
  // everything was written long ago; then a word changes, one comes and one goes
  await sql(`alter table public.translations disable trigger translations_touch`);
  await sql(`update public.translations set updated_at = now() - interval '9 days' where true`);
  await sql(`alter table public.translations enable trigger translations_touch`);
  const [gone, changed] = Object.keys(all.ui).sort();
  await a.call('admin_tr_set', { p_lang: 'ru', p_rows: JSON.stringify([{ s: 'ui', k: gone, t: '' }, { s: 'ui', k: changed, t: 'Иначе' }, { s: 'content', k: 'Lighter Boots', t: 'Лёгкие сапоги' }, { s: 'ui', k: Object.keys(all.ui).sort()[2], t: all.ui[Object.keys(all.ui).sort()[2]] }]) });
  const n = await p.call('tr_news', { p_lang: 'ru', p_rev: all.rev, p_since: minutes(60) });
  assert.deepEqual([n.ui, n.content, n.code, n.gone, n.next], [{ [changed]: 'Иначе' }, { 'Lighter Boots': 'Лёгкие сапоги' }, undefined, [['ui', gone]], undefined]);
  assert.ok(n.rev > all.rev);
  // the word comes back: it is news, though it is also among those that went
  await a.call('admin_tr_set', { p_lang: 'ru', p_rows: JSON.stringify([{ s: 'ui', k: gone, t: 'Снова' }]) });
  assert.equal((await p.call('tr_news', { p_lang: 'ru', p_rev: all.rev, p_since: minutes(60) })).ui[gone], 'Снова');
  // a copy that is as new as the last change gets it once more (a quarter of an hour is asked for twice), an older change never
  assert.ok((await p.call('tr_news', { p_lang: 'ru', p_rev: all.rev, p_since: minutes(-10) })).ui[changed]);
  assert.equal((await p.call('tr_news', { p_lang: 'ru', p_rev: all.rev, p_since: minutes(-20) })).ui, undefined);
});

test('only what is published, and nobody writes or reads the list of words that went', async () => {
  const p = await Player.create('Curious'), a = await Player.create('Editor');
  await sql('insert into public.admins (user_id) values ($1)', [a.userId]);
  await a.call('admin_tr_lang_save', { p_code: 'de', p_name: 'German', p_native: 'Deutsch', p_public: false });
  await a.call('admin_tr_set', { p_lang: 'de', p_rows: JSON.stringify([{ s: 'ui', k: 'Settings', t: 'Einstellungen' }]) });
  await assert.rejects(p.call('tr_news', { p_lang: 'de' }), /Unknown language/);
  await assert.rejects(p.call('tr_news', { p_lang: 'xx' }), /Unknown language/);
  assert.deepEqual((await a.call('tr_news', { p_lang: 'de' })).ui, { Settings: 'Einstellungen' });
  for (const role of ['anon', 'authenticated']) assert.equal(await one(`select has_table_privilege($1, 'public.translations_gone', 'select, insert, update, delete')`, [role]), false);
  assert.equal(await one(`select has_function_privilege('anon', 'public.tr_news(text, bigint, timestamptz, text[])', 'execute')`), true, 'the start page is translated too');
  // a language that is deleted leaves no list behind
  await a.call('admin_tr_lang_delete', { p_code: 'de' });
  assert.equal(await one(`select count(*)::int from public.translations_gone where lang = 'de'`), 0);
});

// ---------------------------------------------------------------- a crowd that comes back

let other;
after(() => other?.end());
/** Somebody else is being caught up right now. */
async function busy(on) {
  if (!other) { other = new pg.Client({ connectionString: process.env.TEST_DB_URL }); await other.connect(); }
  await other.query(on ? 'select pg_advisory_lock(4321, 1)' : 'select pg_advisory_unlock_all()');
}
test('heroes who are hours behind are caught up one at a time; nobody else waits', async () => {
  const p = await Player.create('Nightowl');
  await sql(`update public.characters set level = 12, vit = 90, str = 90, location = 'mossy_hollow', city_spot = null where id = $1`, [p.heroId]);
  await sql(`insert into public.monster_records (character_id, monster_id, fights, kills) values ($1, 'thornrat', 80, 80) on conflict (character_id, monster_id) do update set kills = 80`, [p.heroId]);
  await p.call('start_auto', { p_monster: 'thornrat' });
  const away = (m) => sql(`update public.characters set action_started_at = now() - make_interval(mins => $2) - interval '10 seconds', action_ends_at = now() - make_interval(mins => $2) where id = $1`, [p.heroId, m]);
  const fights = async () => (await p.call('auto_sessions_mine', { p_limit: 1 }))[0]?.fights ?? 0;
  await busy(true);
  try {
    await away(20);
    const s = await p.call('sync');
    assert.deepEqual([s.catching_up, s.catch_wait, await fights()], [true, 6, 0], 'the hero is shown as they were, and told when to ask again');
    const [r] = (await p.call('play', { p: JSON.stringify({ k: null, i: 't', t: Date.now(), c: [{ f: 'sync' }, { f: 'mail_count' }] }) })).r;
    assert.equal(r.d.catch_wait, 6);
    // two minutes behind is no backlog: that is somebody who plays
    await away(2);
    const now = await p.call('sync');
    assert.ok(!now.catching_up && !('catch_wait' in now) && (await fights()) > 0);
    await away(20);
  } finally { await busy(false); }
  const before = await fights();
  let s = await p.call('sync');
  for (let i = 0; i < 20 && s.catching_up; i++) { assert.ok(!('catch_wait' in s), 'it is this hero\'s turn'); s = await p.call('sync'); }
  assert.ok(!s.catching_up && (await fights()) > before + 5, `${await fights()} fights`);
});

// ---------------------------------------------------------------- the weather is asked once

test('the weather of a request is remembered, until somebody changes the weather', async () => {
  await clime({ on: true });
  const at = `select public.weather_at('kl_heathley', now()) w`;
  const w = await one(at);
  assert.equal(await one(at), w);
  assert.ok((await one(`select current_setting('tv.weather', true)`)).endsWith(`=${w}`));
  const other = await sql(`select r.id, public.weather_at(r.id, now()) w from public.regions r where r.open and not r.water order by r.id`);
  assert.ok(new Set(other.map((r) => r.w)).size > 1, 'one land is not taken for another');
  await one(at);
  const [pick] = await sql(`select id from public.weather_kinds where id not in ('clear', $1) order by sort limit 1`, [w]);
  await sql(`update public.weather_kinds set weight = case when id = $1 then 10 else 0 end, season_w = '{}', terrain_w = '{}'`, [pick.id]);
  assert.equal(await one(at), pick.id);
});
