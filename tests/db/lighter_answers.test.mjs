// v0.42.0 (migration 0325): the city, the weather map, a fight's skills and the list of the hero's things cost less, and say the same. The city and the helpers of a
// fight are compared with the old functions (reference/city_v0416.sql). The list of things is no longer built when nothing that goes in has changed: here every
// single thing that goes in is changed once, and the player has to see it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { heldHashes, mergeParts, whole } from '../../src/lib/parts.ts';
import { useDb, sql, Player, db, clime } from './helpers.mjs';

useDb();
const reference = readFileSync(new URL('./reference/city_v0416.sql', import.meta.url), 'utf8');
const one = async (q, p) => Object.values((await sql(q, p))[0] ?? {})[0];

/** A client that holds the state in parts and asks through play(). `look` asks once more; `seen` is what the player sees then, `raw` how it came. */
function client(p, f = 'get_my_state') {
  let n = 0;
  const c = { held: null, raw: null, async look(first = [], said = null) {
    const r = (await p.call('play', { p: JSON.stringify({ k: `lighter-${p.heroId.slice(0, 8)}-${++n}-zz`, i: 'tab-1', t: Date.now(), c: [...first, { f, p: said ?? heldHashes(c.held) }] }) })).r;
    for (const e of r) assert.ok(!e.e, JSON.stringify(e.e));
    const e = c.raw = r.at(-1);
    if ('d' in e) return e.d;
    if (!e.u) { c.held = mergeParts(c.held, e); assert.ok(c.held, 'the pieces do not add up'); }
    return whole(c.held);
  } };
  return c;
}
/** 25 things of every kind, some worn, tempered, cursed, made by hand, with a heart. */
async function furnish(p) {
  await sql(`select public.roll_item($1, x.id) from (select id from public.item_templates where base_id is null and slot in ('weapon', 'chest', 'ring', 'legs', 'artifact', 'belt', 'tool', 'mount', 'tome') order by md5(id) limit 25) x`, [p.heroId]);
  await sql(`update public.inventory set temper = 'ingot_3', temper_bonus = '{"str": 2}', bonus = coalesce(bonus, '{}') || '{"str": 2, "crit": 0.01}' where character_id = $1 and id % 3 = 1`, [p.heroId]);
  await sql(`update public.inventory set heart = 'heart_frost', heart_bonus = '{"agi": 3}', maker = 'Smith' where character_id = $1 and id % 4 = 1`, [p.heroId]);
  await sql(`select public.curse_item(id) from public.inventory where character_id = $1 and id % 5 = 0`, [p.heroId]);
  await sql(`update public.inventory set curse = curse || '{"known": true}' where character_id = $1 and curse is not null`, [p.heroId]);
}

// ---------------------------------------------------------------- the hero's things

test('everything a line of the things is made of is in its hash: the functions, the tables, nothing else', async () => {
  const fns = new Map();
  for (const r of await sql(`select proname n, prosrc s from pg_proc where pronamespace = 'public'::regnamespace`)) fns.set(r.n, (fns.get(r.n) ?? '') + '\n' + r.s.replace(/--[^\n]*/g, '').replace(/\/\*[\s\S]*?\*\//g, ''));
  const tables = new Set((await sql(`select relname n from pg_class where relkind in ('r', 'v', 'm') and relnamespace = 'public'::regnamespace`)).map((r) => r.n));
  const seen = new Set(), reads = new Set(), todo = ['inv_row'];
  while (todo.length) {
    const f = todo.pop();
    if (seen.has(f)) continue;
    seen.add(f);
    const src = fns.get(f);
    for (const m of src.matchAll(/\b([a-z_][a-z0-9_]*)\s*\(/g)) if (fns.has(m[1])) todo.push(m[1]);
    for (const m of src.matchAll(/\bpublic\.([a-z_0-9]+)\b(?!\s*\()/g)) if (tables.has(m[1])) reads.add(m[1]);
    assert.doesNotMatch(src, /current_setting|now\(\)|clock_timestamp|current_date|current_timestamp|auth\.uid|\brnd\(|random\(/, `${f}() asks for more than the thing itself: inv_parts() has to know of it`);
  }
  const rules = await one('select public.inv_rules()');
  assert.deepEqual([...seen, 'inv_parts'].sort(), [...rules].sort(), 'inv_rules() names the functions a line is made with');
  assert.deepEqual([...reads].sort(), ['inventory', 'item_templates', 'weapon_types'], 'a new table goes into the hash of inv_parts()');
  // and a function that is replaced is a new one
  const p = await Player.create('Ruleskeeper');
  const hash = async () => (await one(`select public.inv_parts($1, '')`, [p.heroId]))[0];
  let had = await hash();
  assert.equal(await hash(), had, 'nothing changed');
  assert.equal(await one('select public.inv_parts($1, $2)', [p.heroId, had]), null, 'and nothing is said');
  for (const f of rules) {
    for (const { a } of await sql(`select oid::regprocedure::text a from pg_proc where pronamespace = 'public'::regnamespace and proname = $1`, [f])) await sql(`alter function ${a} cost 77`);
    const h = await hash();
    assert.notEqual(h, had, `${f}() was replaced`);
    had = h;
  }
});

test('whatever changes about a thing, its template, the piece it was forged into or a weapon type, the player sees it', { timeout: 300_000 }, async () => {
  const p = await Player.create('Collector');
  await furnish(p);
  const c = client(p);
  let shown = 0;
  const check = async (what) => {
    const truth = (await p.call('get_my_state')).inventory, before = JSON.stringify(whole(c.held ?? new Map()).inventory);
    assert.deepEqual((await c.look()).inventory, truth, what);
    if (JSON.stringify(truth) !== before) shown++;
  };
  await check('the first look');
  await c.look();
  assert.ok(!c.raw.c?.inventory, 'nothing new: no word about the things');
  const [w] = await sql(`select i.id, i.item_id from public.inventory i join public.item_templates t on t.id = i.item_id where character_id = $1 and t.slot = 'weapon' and not i.equipped and i.reforged is null order by id limit 1`, [p.heroId]);
  const forged = await one(`select id from public.item_templates where slot = 'weapon' and id <> $1 order by md5(id) limit 1`, [w.item_id]);

  // every column of a thing
  const thing = { item_id: `'${forged}'`, equipped: 'true', acquired_at: `now() - interval '9 days'`, quality: `'superior'`, quality_mult: '1.21', rarity: `'epic'`, bonus: `'{"atk": 9, "agi": 1}'`, durability: '3', max_durability: '61', enchanted: 'not enchanted',
    locked: 'not locked', upgrade: '7', equip_slot: `'hand2'`, mount_train: `'{"gait": 1}'`, ench: `'{"atk": 3}'`, ench_count: '2', rune_bonus: `'{"def": 3}'`, curse: `'{"known": true, "stats": {"atk": -2}}'`, maker_id: `'${p.heroId}'`, maker: `'Anvil'`,
    temper: `'plank_4'`, temper_bonus: `'{"vit": 1}'`, heart: `'heart_fire'`, heart_bonus: `'{"int": 1}'`, reforged: `'${forged}'` };
  const columns = async (t) => (await sql(`select column_name n from information_schema.columns where table_schema = 'public' and table_name = $1 order by ordinal_position`, [t])).map((r) => r.n);
  assert.deepEqual((await columns('inventory')).filter((k) => !['id', 'character_id'].includes(k)).sort(), Object.keys(thing).sort(), 'a new column: say here what it can hold');
  for (const [k, v] of Object.entries(thing)) {
    if (k === 'equip_slot') await sql(`update public.inventory set equipped = false, equip_slot = null where character_id = $1 and equip_slot like 'hand%'`, [p.heroId]);
    await sql(`update public.inventory set ${k} = ${v} where id = $1`, [w.id]);
    await check(`inventory.${k}`);
  }
  assert.ok(shown >= 20, `${shown} of them can be seen`);

  // every column of its template and of the piece it was forged into: another value that occurs in the table, or one more
  const { item_id } = (await sql('select item_id from public.inventory where id = $1', [w.id]))[0];
  await sql(`update public.inventory set reforged = $2 where id = $1`, [w.id, w.item_id]);
  const tried = new Set();
  for (const id of [item_id, w.item_id]) for (const k of (await columns('item_templates')).filter((x) => x !== 'id')) {
    const type = await one(`select data_type from information_schema.columns where table_schema = 'public' and table_name = 'item_templates' and column_name = $1`, [k]);
    const plain = k === 'base_id' ? `'${forged}'` : { text: `coalesce(${k}, '') || 'x'`, boolean: `not coalesce(${k}, false)`, jsonb: `coalesce(nullif(${k}, 'null'), '{}') || '{"zz": 1}'` }[type] ?? `coalesce(${k}, 0) + 1`;
    let ok = false;
    for (const v of [`(select x.${k} from public.item_templates x where x.${k} is distinct from t.${k} and x.${k} is not null order by md5(x.id) limit 1)`, plain]) {
      await db.query('savepoint col');
      try { ok = (await sql(`update public.item_templates t set ${k} = ${v} where id = $1 and ${v} is not null returning id`, [id])).length > 0; await db.query('release savepoint col'); } catch { await db.query('rollback to savepoint col'); }
      if (ok) break;
    }
    if (ok) { tried.add(k); await check(`item_templates.${k}`); }
  }
  assert.deepEqual((await columns('item_templates')).filter((k) => k !== 'id' && !tried.has(k)), [], 'columns that could not be changed');
  const before = shown;
  await sql(`update public.item_templates set name = 'Old Faithful' where id = $1`, [w.item_id]);
  await check('the name of the piece it was forged into');
  assert.equal(shown, before + 1);
  assert.ok(JSON.stringify((await c.look()).inventory).includes('Old Faithful'));

  // two hands instead of one: more comes out of the furnace
  await sql(`update public.weapon_types set hands = 3 - hands where true`);
  await check('weapon_types.hands');
  assert.equal(shown, before + 2);
  // a new column in the template, a function with another answer
  await sql(`alter table public.item_templates add column just_new integer not null default 5`);
  await check('a new column of the templates');
  assert.equal(shown, before + 3);
  await sql(`create or replace function public.junk_pay_plain(i public.inventory, t public.item_templates) returns integer language plpgsql immutable as $f$ begin return 4711; end $f$`);
  await check('junk_pay_plain()');
  assert.ok((await c.look()).inventory.every((i) => i.value === 4711));
});

test('things come, go and change hands, also twice in one batch; a page from before the update and nonsense get the whole', async () => {
  const p = await Player.create('Trader'), q = await Player.create('Buyer');
  await furnish(p);
  const a = client(p, 'sync'), b = client(q);
  const same = async (c, who, what, first) => assert.deepEqual((await c.look(first)).inventory, (await who.call('get_my_state')).inventory, what);
  const ids = () => sql(`select id from public.inventory where character_id = $1 and not equipped order by id`, [p.heroId]);
  await same(a, p, 'the first look');
  await same(b, q, 'the first look of the other');
  const all = Object.values(a.raw.c.inventory)[1].length;
  const [x, y, z] = (await ids()).map((r) => r.id);
  await sql(`update public.inventory set character_id = $2 where id = $1`, [x, q.heroId]);
  await same(a, p, 'given away');
  assert.deepEqual([a.raw.c.inventory[1].length, a.raw.c.inventory[2].length, a.raw.c.inventory[3]], [1, 3, all - 2], 'only the order is new, a thing with its template and the old order are gone');
  await same(b, q, 'received');
  await sql(`update public.inventory set durability = 1, max_durability = 9 where id = $1`, [y]);
  await same(a, p, 'worn');
  assert.deepEqual(a.raw.c.inventory[1].map((e) => e[0]), [`#${y}`], 'only the thing itself, not its template');
  await sql(`update public.inventory set locked = true where id = $1`, [z]);
  await same(a, p, 'a point spent and the state twice in one batch', [{ f: 'pulse' }, { f: 'sync', p: heldHashes(a.held) }]);
  await sql(`delete from public.inventory where character_id = $1`, [p.heroId]);
  await same(a, p, 'nothing left');
  assert.deepEqual((await a.look()).inventory, []);
  await furnish(p);
  await same(a, p, 'new things');
  // what a page holds that was opened before the update: other hashes, and big fields as pieces of their own
  const now = await p.call('get_my_state'), old = new Map(whole(a.held) && a.held);
  old.set('inventory', { h: 'oldhash', pieces: new Map([['#', { h: 'aaaaaaa', v: now.inventory.map((i) => String(i.id)) }],
    ...now.inventory.flatMap(({ item, curse, ...i }, n) => [[`#${i.id}`, { h: `b${String(n).padStart(6, '0')}`, v: i }], [`#${i.id} item`, { h: `c${String(n).padStart(6, '0')}`, v: item }], ...(n % 2 ? [[`#${i.id} curse`, { h: `d${String(n).padStart(6, '0')}`, v: curse }]] : [])])]) });
  a.held = old;
  await same(a, p, 'after the update');
  assert.equal(a.raw.c.inventory[2].length, 1 + 2 * now.inventory.length + Math.floor(now.inventory.length / 2), 'nothing of the old pieces stays');
  a.held = new Map([...old, ['inventory', { h: 'oldhash', v: now.inventory }]]);
  await same(a, p, 'a list that came whole');
  // nonsense
  for (const said of [{}, { inventory: 'x' }, { inventory: [1] }, { inventory: { a: 1 } }, { inventory: 'y'.repeat(70_000) }, { inventory: 'ü'.repeat(700) }]) {
    a.held = null;
    await a.look([], said);
    assert.deepEqual(whole(a.held).inventory, now.inventory, JSON.stringify(said).slice(0, 60));
  }
  for (const said of [[], 7, 'x', null]) assert.deepEqual((await a.look([], said)).inventory ?? now.inventory, now.inventory);
  // whoever does not say what they hold gets the whole, also right after somebody who did
  const r = (await p.call('play', { p: JSON.stringify({ i: 't', t: Date.now(), k: 'lighter-whole-1', c: [{ f: 'sync', p: heldHashes(a.held) }, { f: 'get_my_state' }] }) })).r;
  assert.deepEqual(r[1].d.inventory, now.inventory);
});

// ---------------------------------------------------------------- fights

test('the skills of a fight, remembered: the same as worked out anew, after every change', async () => {
  await sql(reference);
  const p = await Player.create('Remembrancer');
  await sql(`update public.characters set class = 'unwritten', role = (select id from public.class_roles where class = 'unwritten' order by id limit 1), level = 60, stat_points = 0 where id = $1`, [p.heroId]);
  await sql(`insert into public.character_skills (character_id, skill_id, equipped) select $1, id, true from public.skills where scope in ('universal', 'class', 'page') and (class is null or class = 'unwritten') and min_level <= 60 on conflict (character_id, skill_id) do update set equipped = true`, [p.heroId]);
  await sql(`insert into public.battles (character_id, monster_id, monster_name, monster_level, monster_atk, mode, status, hero_hp, hero_max_hp, monster_hp, monster_max_hp, hero)
    values ($1, 'thornrat', 'T', 1, 1, 'manual', 'active', 900, 900, 90, 90, '{"class": "unwritten", "level": 60, "web": {"w": {"single:dmg": 0.2, "cost:less": 0.1}}}')`, [p.heroId]);
  await sql(`select set_config('tv.cs_on', '1', true), public.stats_forget()`);
  const page = await one(`select id from public.skills where scope = 'page' order by id limit 1`), plain = await one(`select skill_id from public.character_skills cs join public.skills s on s.id = cs.skill_id where character_id = $1 and scope <> 'page' and s.mult > 0 and s.summon is null order by 1 limit 1`, [p.heroId]);
  const combos = (await sql('select id from public.combos order by id limit 3')).map((r) => r.id);
  const sigil = await one(`select id from public.sigils where id = 'echo'`);
  const steps = {
    'at first': null,
    'nothing': null,
    'a sigil owned': [`insert into public.hero_sigils (character_id, sigil) values ($1, '${sigil}')`],
    'a sigil set': [`update public.character_skills set sigils = '{${sigil}}' where character_id = $1 and skill_id = '${plain}'`],
    'a page written': [`insert into public.hero_pages (character_id, skill_id, name, a, b) values ($1, '${page}', 'Own Words', '${combos[0]}', '${combos[1]}')`],
    'a page written anew': [`update public.hero_pages set b = '${combos[2]}', name = 'Other Words' where character_id = $1`],
    'a page burned': [`delete from public.hero_pages where character_id = $1`],
    'a skill put away': [`update public.character_skills set equipped = false where character_id = $1 and skill_id = '${plain}'`],
    'a skill forgotten': [`delete from public.character_skills where character_id = $1 and skill_id = (select max(skill_id) from public.character_skills where character_id = $1 and equipped)`],
    'a passive with a rule': [`insert into public.character_perks (character_id, perk_id, rank) select $1, id, 1 from public.perks where rule_key in ('thousand_cuts', 'iron_oath', 'unbroken') on conflict do nothing`],
    'another fight, a lower level': [`update public.battles set hero = hero || '{"level": 12}' where character_id = $1`],
    'other lines on the gear': [`update public.battles set hero = jsonb_set(hero, '{web,w}', '{"single:dmg": 0.9, "stun:weak": 0.3}') where character_id = $1`],
    'another way of the class': [`update public.characters set role = (select id from public.class_roles where class = 'unwritten' order by id desc limit 1) where id = $1`],
    'another class': [`update public.battles set hero = hero || '{"class": "warden"}' where character_id = $1`, `update public.characters set class = 'warden', role = null where id = $1`],
  };
  let last = null, moved = 0;
  for (const [what, qs] of Object.entries(steps)) {
    for (const q of qs ?? []) await sql(q, [p.heroId]);
    const [r] = await sql(`select (select coalesce(jsonb_agg(to_jsonb(s)), '[]') from public.battle_skills(b) s) n1, (select coalesce(jsonb_agg(to_jsonb(s)), '[]') from public.battle_skills(b) s) n2,
      (select coalesce(jsonb_agg(to_jsonb(s)), '[]') from pg_temp.ref_battle_skills(b) s) o, current_setting('tv.bs_' || (hashtext(b.character_id::text) & 255), true) drawer from public.battles b where character_id = $1`, [p.heroId]);
    assert.deepEqual(r.n1, r.o, what);
    assert.deepEqual(r.n2, r.o, `${what}, asked again`);
    assert.ok(r.drawer, 'it is remembered');
    if (JSON.stringify(r.o) !== last) moved++;
    last = JSON.stringify(r.o);
  }
  assert.ok(moved >= 11, `${moved} of the changes make a difference`);
  // outside of a fight that is being worked out nothing is remembered
  await sql(`select set_config('tv.cs_on', '0', true), set_config('tv.bs_' || (hashtext($1) & 255), '', true)`, [p.heroId]);
  await sql(`select count(*) from public.battles b, public.battle_skills(b) where character_id = $1`, [p.heroId]);
  assert.equal(await one(`select current_setting('tv.bs_' || (hashtext($1) & 255), true)`, [p.heroId]), '');
});

test('what a hero\'s instinct says of a skill, the weight of a tier and a line of the log are what they were', async () => {
  await sql(reference);
  // every kind of resource at every height, with the marks that the rules look at
  const kinds = ['luck', 'likeness', 'hunger', 'grit', 'chi', 'aim', 'momentum', 'attune', 'harmony', 'grace', 'cards', 'hours', 'page', 'tide', 'ghost'], classes = ['augur', 'hourkeeper', 'marshal', 'mimic', 'warden'];
  const marks = [{}, { uw: 1 }, { wa: 1, bt: 0 }, { wa: 1, bt: 2 }, { wk: 2, wm: 9, gh: 1 }, { wk: 9, wm: 9, bo: 1 }, { wk: 3, wm: 9, bh: 1, bm: 9 }, { rw: 'bb' }, { rw: 'bs' }, { aw: [1, 2] }, { db: [1] }, { db: [1, 2, 3] }, { mem: [{ d: 5 }] }, { oh: 1 }, { ob: { by: 3 }, ot: 1 },
    { ob: { by: 9 }, ot: 1 }, { kn: 1 }, { el: 'fire', h: 'atk' }, { el: 'frost' }, { song: { id: 'x', cres: 4 } }, { song: { id: 'x', cres: 1 } }, { x: { 'press:safe': 0.6, 'likeness:need': 2 } }];
  const cms = [null, {}];
  for (const [i, k] of kinds.entries()) for (const [j, m] of marks.entries()) cms.push({ k, c: classes[(i + j) % classes.length], n: (i * 3 + j) % 11, ...m });
  const [r] = await sql(`select count(*)::int n, count(*) filter (where public.cm_priority(c.v, s) is distinct from pg_temp.ref_cm_priority(c.v, s))::int bad, count(distinct pg_temp.ref_cm_priority(c.v, s))::int kinds
    from public.skills s cross join (select nullif(e.value, 'null') v, e.i from jsonb_array_elements($1::jsonb) with ordinality e(value, i)) c where (hashtext(s.id) + c.i) % 29 = 0`, [JSON.stringify(cms)]);
  assert.equal(r.bad, 0);
  assert.ok(r.n > 3000 && r.kinds >= 15, `${r.n} answers, ${r.kinds} different ones`);
  assert.deepEqual(await one(`select array_agg(t) from (select generate_series(-1, 20, 0.25) t union all select null) x where public.tier_pow(t) is distinct from pg_temp.ref_tier_pow(t)`), null);
  assert.deepEqual(await one(`select count(*)::int from (values (1, 'hero', 'k', null::jsonb, 'x'), (null, null, null, '[]', null), (7, 'm', 'kk', '[1, "a"]', 'Hit')) v(t, w, k, p, x) where public.log_ev(t, w, k, p, x) is distinct from pg_temp.ref_log_ev(t, w, k, p, x)`), 0);
});

// ---------------------------------------------------------------- the city and the sky

test('the city tells every hero in every land what it told them before', { timeout: 300_000 }, async () => {
  await sql(reference);
  const p = await Player.create('Citizen'), id = p.heroId;
  await furnish(p);
  const cities = (await sql(`select distinct on (r.id) z.id from public.zones z join public.regions r on r.id = z.region where coalesce(z.city, false) order by r.id, z.id`)).map((r) => r.id);
  const some = cities.filter((_, i) => i % Math.ceil(cities.length / 24) === 0), sides = [null, ...(await sql('select id from public.sides order by id')).map((r) => r.id)];
  assert.ok(some.length > 15, `${some.length} cities`);
  const sorts = new Map((await sql('select id, sort from public.quests')).map((r) => [r.id, r.sort]));
  let quests = 0, afar = 0, dear = 0;
  for (const [i, zone] of some.entries()) {
    await sql(`update public.characters set location = $2, city_spot = null, level = $3, side = $4, class = $5 where id = $1`, [id, zone, [1, 4, 12, 25, 40, 58, 70][i % 7], sides[i % sides.length], [null, 'warden', 'bard'][i % 3]]);
    await sql(`delete from public.character_quests where character_id = $1`, [id]);
    // some done, some under way, among them tasks of boards far away
    if (i % 2) await sql(`insert into public.character_quests (character_id, quest_id, status, progress, times_done, claimed_at) select $1, id, (array['active', 'ready', 'claimed'])[1 + length(id) % 3], 1, length(id) % 2, now() - interval '3 hours'
      from public.quests order by md5(id || $2) limit 90`, [id, zone]);
    const [r] = await sql(`select public.get_city_state_core() n, pg_temp.ref_get_city_state_core() o from (select set_config('request.jwt.claim.sub', $1, true)) x`, [p.userId]);
    // (two quests of one person with the same number stood in the order of the disk; now the id decides)
    const by = (a, b) => (a.npc < b.npc ? -1 : a.npc > b.npc ? 1 : 0) || sorts.get(a.id) - sorts.get(b.id) || (a.id < b.id ? -1 : 1);
    assert.deepEqual(r.n.quests.map((q) => [q.npc, sorts.get(q.id)]), r.o.quests.map((q) => [q.npc, sorts.get(q.id)]), `${zone}, hero ${i}: the order`);
    for (const x of [r.n, r.o]) x.quests.sort(by);
    assert.deepEqual(r.n, r.o, `${zone}, hero ${i}`);
    quests += r.n.quests.length; afar += r.n.quests.filter((q) => q.afar).length; dear += Object.values(r.n.upgrades).filter((u) => u.cost > 0).length;
  }
  assert.ok(quests > 300 && afar > 0 && dear > 100, `${quests} quests, ${afar} far away, ${dear} prices`);
  // by index, not by reading all of them
  await sql(`set local plan_cache_mode = 'force_generic_plan'`); await sql('set local random_page_cost = 1.1');
  const scans = async () => Number(await one(`select pg_stat_get_xact_numscans('public.quests'::regclass)`)), rows = async () => Number(await one(`select pg_stat_get_xact_tuples_returned('public.quests'::regclass)`));
  const [s0, r0] = [await scans(), await rows()];
  await p.call('get_city_state'); await p.call('get_town');
  assert.ok((await rows()) - r0 < 2500, `${(await rows()) - r0} lines of quests read in ${(await scans()) - s0} looks`);
});

test('the block of hours of a land is written into the query, and the weather of the map is the weather of the land', async () => {
  await clime({ on: true, night: false });
  const plan = (await sql(`explain (verbose, costs off) select r.id from public.regions r join public.weather_now n on n.region = r.id and n.block = public.weather_block(r.wcell, now())`)).map((r) => r['QUERY PLAN']).join('\n');
  assert.doesNotMatch(plan, /weather_block/);
  assert.equal(await one(`select count(*)::int from unnest(array['a', '', null, 'ü7']) c, generate_series(0, 40) h where public.weather_block(c, now() + h * interval '37 minutes') <> floor((extract(epoch from now() + h * interval '37 minutes') + abs(hashtext(coalesce(c, ''))) % 7200) / 10800)::bigint`), 0);
  const p = await Player.create('Skywatcher');
  await sql('delete from public.weather_now where true');
  const bare = await p.call('clime_map');
  await sql('select public.weather_fill()');
  const map = await p.call('clime_map');
  assert.deepEqual(map.weather, bare.weather, 'written down or worked out');
  assert.ok(Object.keys(map.weather).length > 5);
});

test('a hero arrives at a door once the walk is over, and not before', async () => {
  const p = await Player.create('Walker');
  const at = async () => (await sql('select city_spot, walk_to, action, action_ends_at from public.characters where id = $1', [p.heroId]))[0];
  await sql(`update public.characters set city_spot = 'hm_gate', walk_to = 'hearthmoor_kitchen', action = 'walk', action_started_at = now(), action_ends_at = now() + interval '5 seconds' where id = $1`, [p.heroId]);
  await sql('select public.city_settle($1)', [p.heroId]);
  assert.deepEqual([(await at()).city_spot, (await at()).action], ['hm_gate', 'walk']);
  await sql(`update public.characters set action_ends_at = now() where id = $1`, [p.heroId]);
  await sql('select public.city_settle($1)', [p.heroId]);
  assert.deepEqual(await at(), { city_spot: 'hearthmoor_kitchen', walk_to: null, action: null, action_ends_at: null });
});

test('the journal and the guild chat are read by their owners alone', async () => {
  const p = await Player.create('Diarist'), q = await Player.create('Stranger');
  await sql(`insert into public.adventure_log (character_id, kind, body) values ($1, 'info', 'mine'), ($2, 'info', 'theirs')`, [p.heroId, q.heroId]);
  const [ours, yours] = (await sql(`insert into public.guilds (name, tag) values ('Inkers of the Vale', 'INK'), ('Others of the Vale', 'OTH') returning id`)).map((r) => r.id);
  await sql(`insert into public.guild_members (guild_id, character_id) values ($1, $2), ($3, $4)`, [ours, p.heroId, yours, q.heroId]);
  await sql(`insert into public.guild_chat (guild_id, character_id, author, body) values ($1, $2, 'Diarist', 'ours'), ($3, $4, 'Stranger', 'yours')`, [ours, p.heroId, yours, q.heroId]);
  const read = async (who, text) => {
    await db.query('set local role authenticated');
    await db.query(`select set_config('request.jwt.claim.sub', $1, true)`, [who]);
    try { return (await db.query(text)).rows.map((r) => r.body); } finally { await db.query('set local role postgres'); }
  };
  const log = `select body from public.adventure_log where body in ('mine', 'theirs')`, chat = `select body from public.guild_chat where body in ('ours', 'yours')`;
  assert.deepEqual([await read(p.userId, log), await read(q.userId, log)], [['mine'], ['theirs']]);
  assert.deepEqual([await read(p.userId, chat), await read(q.userId, chat)], [['ours'], ['yours']]);
  assert.deepEqual([await read('00000000-0000-0000-0000-000000000001', log), await read('00000000-0000-0000-0000-000000000001', chat)], [[], []]);
});
