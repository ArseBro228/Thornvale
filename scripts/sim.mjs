#!/usr/bin/env node
// v0.21.5: fight simulator for balance work (npm run sim).
//
//   TEST_DB_URL=postgres://postgres:postgres@127.0.0.1:54329/postgres npm run sim
//   ... npm run sim -- --levels 10,20,30,40,50,60,70 --classes warden,ranger --fights 6 --bosses 3
//   ... npm run sim -- --json > /tmp/sim.json
//   ... npm run sim -- --role 1            the class's second subclass (0 = first, the default)
//   ... npm run sim -- --temper ingot_5/leather_2   (v0.36.4) the weapon (and shield) and the armor get these tempers, where they fit
//   ... npm run sim -- --packs             (v0.41.4) the normal monsters are ones that hunt in packs, and the pack always comes
//   ... npm run sim -- --builds file.json  (v0.45.2) the shared tree is learned in the order of a file first: {"warden:50": ["w_heavy_hand_4", ...]}
//   ... npm run sim -- --patch old.sql     runs a SQL file first (rolled back too): compare rules without a second database
//
// For every class and level it builds a plain hero the way a player would at that level, inside one
// transaction that is rolled back at the end (the database is left as it was):
//   - class, its first subclass at 10 and a specialization of it at 20;
//   - every attribute point spent (about 60% on the class's main attribute, 25% Vitality, 15% the second one);
//   - shop gear of the level's tier: weapon, six armour pieces, two rings and a necklace, no upgrades or runes;
//   - passive points spent nearest-first from the class's start, subclass points towards the crown's keystones first (a rough but honest tree);
//   - the newest class and subclass skills the loadout can hold.
// Then it fights normal monsters of its own level and warlords four levels above it with the game's own
// Auto-Battle (battle_autoplay, default style), each fight on a fresh copy of the hero, and prints wins, turns and
// health left. Numbers are for comparing levels and classes with each other, not absolute truths.
import { readFileSync } from 'node:fs';
import pg from 'pg';

const arg = (k, d) => { const i = process.argv.indexOf('--' + k); return i > 0 ? process.argv[i + 1] : d; };
const LEVELS = arg('levels', '5,10,15,20,25,30,35,40,45,50,55,60,65,70').split(',').map(Number);
const FIGHTS = +arg('fights', 6), BOSSES = +arg('bosses', 3), ROLE = +arg('role', 0);
// class: [weapon type, armour type, main attribute, second attribute]
const KIT = {
  warden: ['slash2', 'heavy', 'str', 'resolve'], arcanist: ['staff', 'robe', 'intellect', 'spirit'],
  ranger: ['bow', 'light', 'dex', 'agi'], priest: ['staff', 'robe', 'spirit', 'intellect'],
  monk: ['knuckles', 'light', 'dex', 'agi'], necromancer: ['scythe', 'robe', 'intellect', 'resolve'],
  druid: ['totem', 'medium', 'intellect', 'spirit'], bard: ['lute', 'light', 'dex', 'spirit'], mimic: ['chain', 'light', 'agi', 'resolve'],
  artificer: ['crossbow', 'light', 'dex', 'intellect'],
  oathsworn: ['vowblade', 'heavy', 'resolve', 'str'],
  twinsoul: ['twinblade', 'light', 'spirit', 'agi'],
  marshal: ['bannerspear', 'heavy', 'str', 'spirit'],
  hourkeeper: ['clockhand', 'robe', 'intellect', 'vit'],
  augur: ['deck', 'robe', 'spirit', 'vit'],
  deathless: ['gravespade', 'medium', 'vit', 'str'],
  tidecaller: ['trident', 'light', 'agi', 'intellect'],
  unwritten: ['quill', 'robe', 'intellect', 'spirit'],
};
const PACKS = process.argv.includes('--packs');
const BUILDS = arg('builds', '') ? JSON.parse(readFileSync(arg('builds', ''), 'utf8')) : {};
const CLASSES = arg('classes', Object.keys(KIT).join(',')).split(',');

const db = new pg.Client({ connectionString: process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres' });
await db.connect();
const q = async (s, p = []) => (await db.query(s, p)).rows;
await q('begin');
await q(`select setseed(0.42)`);
await q(`select set_config('tv.rng_pg', '1', true)`);   // seeded dice: two runs of the same rules give the same numbers
if (arg('patch', '')) await db.query(readFileSync(arg('patch', ''), 'utf8'));
if (PACKS) await q(`update public.monsters set pack_chance = 1 where pack_max > 0`);

/** A statement that may fail without spoiling the transaction. */
async function tryq(s, p = []) {
  await q('savepoint t');
  try { const r = await q(s, p); await q('release savepoint t'); return r; } catch (e) { await q('rollback to savepoint t'); return { error: e.message }; }
}
let n = 0;
async function as(uid, fn, args = []) {
  await q('savepoint rpc');
  try {
    await q('set local role authenticated');
    await q(`select set_config('request.jwt.claim.sub', $1, true)`, [uid]);
    const r = await q(`select ${fn} as r`, args);
    await q('release savepoint rpc');
    return r[0].r;
  } catch (e) {
    await q('rollback to savepoint rpc');
    return { error: e.message };
  } finally {
    await q('set local role postgres');
  }
}

async function build(cls, L) {
  const [{ id: uid }] = await q(`insert into auth.users (id) values (gen_random_uuid()) returning id`);
  const cid = await as(uid, `public.create_character(p_name => $1, p_class => null)`, [`Sim${process.pid % 9000}n${++n}`]);
  const xp = (await q(`select coalesce(sum(public.xp_to_next(l)), 0)::bigint s from generate_series(1, $1 - 1) l`, [L]))[0].s;
  await q(`update public.characters set class = $2 where id = $1`, [cid, cls]);
  if (+xp > 0) await q(`select public.give_xp($1, $2::int)`, [cid, Math.min(+xp, 2e9)]);
  await q(`update public.characters set level = $2 where id = $1 and level < $2`, [cid, L]);
  const role = (await q(`select id from public.class_roles where class = $1 order by id offset $2 limit 1`, [cls, ROLE]))[0]?.id;
  if (L >= 10 && role) await as(uid, `public.choose_role($1)`, [role]);
  if (L >= 20 && role) {
    const sub = (await q(`select id from public.subclasses where role = $1 order by id limit 1`, [role]))[0]?.id;
    if (sub) await as(uid, `public.choose_subclass($1)`, [sub]);
  }
  // Gear of the level's tier.
  const [w, armor, a1, a2] = KIT[cls];
  const [{ t, tier }] = await q(`select public.mat_no(public.level_tier($1)) t, public.level_tier($1) tier`, [L]);   // v0.38.9: since the 18 tiers the number in an id is not the tier
  const ids = [`shop_${w}_${t}`, ...['chest', 'feet', 'hands', 'head', 'legs', 'shoulders'].map((s) => `shop_${armor}_${s}_${t}`)];
  const jewel = { str: 'might', dex: 'swift', agi: 'swift', intellect: 'sage', spirit: 'sage', resolve: 'might', vit: 'might' }[a1];
  // A belt, and a quiver for bows (the best arrows the fletcher sells at this level).
  ids.push(`craft_belt_${t}`);
  // One-handed fist weapons are worn as a pair.
  if (w === 'knuckles') ids.push(`shop_${w}_${t}`);
  if (w === 'bow') ids.push((await q(`select id from public.item_templates where slot = 'arrows' and min_level <= $1 order by min_level desc limit 1`, [L]))[0].id);
  if (t >= 2) ids.push(`craft_${jewel}_${t}`, `craft_${jewel}_${t}`, `craft_${['intellect', 'spirit'].includes(a1) ? 'focus' : 'fang'}_${t}`);
  // Attributes: first what the gear asks for, then about 60% main, 25% Vitality, 15% second.
  {
    const [k] = await q(`select stat_points p, str, agi, intellect, dex from public.characters where id = $1`, [cid]);
    const [need] = await q(`select max(req_str) str, max(req_agi) agi, max(req_int) intellect, max(req_dex) dex
                              from public.item_templates where id = any($1)`, [ids]);
    let left = k.p;
    for (const a of ['str', 'agi', 'intellect', 'dex']) {
      const want = Math.min(left, Math.max(0, (need[a] ?? 0) - k[a]));
      if (want > 0) { await as(uid, `public.allocate_stat($1, $2)`, [a, want]); left -= want; }
    }
    const p1 = Math.round(left * 0.6), pv = Math.round(left * 0.25), p2 = left - p1 - pv;
    for (const [st, v] of [[a1, p1], ['vit', pv], [a2, p2]]) if (v > 0) await as(uid, `public.allocate_stat($1, $2)`, [st, v]);
  }
  // A player who wears tier t gear has practised its proficiencies at least that far.
  await q(`insert into public.character_proficiencies (character_id, prof_id, xp)
           select $1, p.id, public.prof_xp_for(least(100, public.prof_need($2) + 5)) from public.proficiencies p
           on conflict (character_id, prof_id) do update set xp = excluded.xp`, [cid, tier]);
  // The starter weapon goes first, so a one-handed class weapon lands in the main hand.
  await q(`delete from public.inventory where character_id = $1 and equip_slot in ('hand1', 'hand2')`, [cid]);
  for (const item of ids) {
    const r = await q(`insert into public.inventory (character_id, item_id) select $1, id from public.item_templates where id = $2 and min_level <= $3 returning id`, [cid, item, L]);
    if (!r[0]) { if (process.argv.includes("--debug")) console.error("no item", item); continue; }
    const e = await as(uid, `public.equip_item($1, null)`, [r[0].id]);
    if (e?.error && process.argv.includes("--debug")) console.error("equip", item, e.error);
  }
  const [tw, ta] = arg('temper', '/').split('/');
  for (const [m, where] of [[tw, `t.slot in ('weapon', 'shield')`], [ta, `t.slot not in ('weapon', 'shield')`]]) if (m)
    await q(`with u as (update public.inventory i set temper = $2 from public.item_templates t where t.id = i.item_id and i.character_id = $1 and i.equipped and ${where}
      and public.temper_family(t) = (select family from public.tempers where id = $2) returning i.id) select count(*) from u`, [cid, m]);
  await q(`select public.temper_sync(id) from public.inventory where character_id = $1 and temper is not null`, [cid]);
  // Medicine and mana potions on the belt: the best the Apothecary or the alchemy bench gives at this level.
  const med = (await q(`select id from public.consumables where slot = 'heal' and min_level <= $1 order by heal_pct desc, min_level desc limit 1`, [L]))[0].id;
  const mana = (await q(`select id from public.consumables where slot = 'mana' and min_level <= $1 order by mana_pct desc, min_level desc limit 1`, [L]))[0].id;
  await q(`insert into public.character_consumables (character_id, consumable_id, qty) values ($1, $2, 50), ($1, $3, 50)
           on conflict (character_id, consumable_id) do update set qty = 50`, [cid, med, mana]);
  await q(`insert into public.character_belt (character_id, consumable_id, mana_id) values ($1, $2, $3)
           on conflict (character_id) do update set consumable_id = excluded.consumable_id, mana_id = excluded.mana_id`, [cid, med, mana]);
  // What this hero has done so far, for the nodes that grow with it.
  await tryq(`insert into public.hero_deeds (character_id, d) values ($1, $2)`, [cid, { wins: L * 8, night: L * 2, boss: L >> 1, party: L, blows: L * 20, combos: L * 6, crits: L * 15, breaks: L * 2, long: L, close: L >> 2, clean: L >> 1 }]);
  // Passive and subclass points.
  for (const tree of ['web', 'branch']) {
    const [c] = await q(`select class, role, subclass from public.characters where id = $1`, [cid]);
    if (tree === 'branch' && !c.role) continue;
    const start = tree === 'web'
      ? (await q(`select id from public.perks where class = 'web' and kind = 'start' and start_class = $1`, [cls]))[0]?.id
      : (await q(`select id from public.perks where class = 'branch' and kind = 'start' and req_role = $1`, [c.role]))[0]?.id;
    if (!start) continue;
    const nodes = await q(`select id, links, req_level, req_start, req_role, subclass_id, kind, fork from public.perks where class = $1`, [tree]);
    const adj = new Map(nodes.map((x) => [x.id, []]));
    for (const x of nodes) for (const l of x.links ?? []) if (adj.has(l)) { adj.get(x.id).push(l); adj.get(l).push(x.id); }
    const by = new Map(nodes.map((x) => [x.id, x]));
    const ok = (x) => x.kind !== 'start' && x.req_level <= L && (!x.req_start || x.req_start === cls)
      && (tree === 'web' || (x.req_role === c.role && (!x.subclass_id || x.subclass_id === c.subclass)));
    const have = new Set([start]);
    const learn = async (id) => { const r = await as(uid, `public.learn_perk($1)`, [id]); if (!r?.error) have.add(id); return r?.error ?? null; };
    if (tree === 'web') for (const id of BUILDS[`${cls}:${L}`] ?? []) { const e = await learn(id); if (e) { console.error(cls, L, id, e); break; } }
    // On the subclass tree a player goes for the keystones of their own crown first, then for the rest of the crown and the forks, then for what is near.
    if (tree === 'branch')
      for (let done = false; !done;) {
        done = true;
        const from = new Map([...have].map((x) => [x, null])), line = [...have];
        for (let i = 0; i < line.length; i++) for (const nb of adj.get(line[i])) if (!from.has(nb) && ok(by.get(nb)) && by.get(nb).kind !== 'curse') { from.set(nb, line[i]); line.push(nb); }
        const goal = line.find((x) => by.get(x).kind === 'keystone' && !have.has(x)) ?? line.find((x) => by.get(x).subclass_id && !have.has(x) && !by.get(x).fork) ?? line.find((x) => by.get(x).fork && !have.has(x) && !line.some((y) => have.has(y) && by.get(y).fork === by.get(x).fork));
        const way = []; for (let x = goal; x && !have.has(x); x = from.get(x)) way.unshift(x);
        for (const x of way) { if (await learn(x)) { done = true; break; } done = false; }
      }
    const seen = new Set(have), queue = [...have];
    for (let fails = 0; queue.length && fails < 40;) {
      const cur = queue.shift();
      for (const nb of adj.get(cur) ?? []) {
        if (seen.has(nb) || !ok(by.get(nb))) continue;
        seen.add(nb);
        const e = await learn(nb);
        if (e) { if (/points left/.test(e)) { queue.length = 0; break; } fails++; continue; }
        queue.push(nb);
      }
    }
  }
  // Skills: the newest ones the loadout holds.
  const [{ slots }] = await q(`select public.skill_slots($1) slots`, [L]);
  const [c] = await q(`select role, subclass from public.characters where id = $1`, [cid]);
  const sk = await tryq(`insert into public.character_skills (character_id, skill_id, equipped)
           select $1, id, true from (select id from public.skills where min_level <= $3
             and ((scope = 'class' and class = $2) or (scope = 'role' and role = $4) or (scope = 'subclass' and subclass = $5))
             order by ($4 = 'siegewright' and fx ? 'machine' and dot_pct >= 0.45) desc   -- a Siegewright brings the machines
               , min_level desc, id limit $6) s
           on conflict do nothing`, [cid, cls, L, c.role, c.subclass, slots]);
  if (sk.error) console.error('skills:', sk.error);
  // An Unwritten has a Combo book that is about half full and writes a skill for every slot: with the newest inks, and with Great Works where the level allows them.
  if (cls === 'unwritten') {
    const great = Math.min(L >= 45 ? 2 : L >= 25 ? 1 : 0, slots - 2);
    const e = await tryq(`with a as (delete from public.character_skills where character_id = $1 returning 1),
        b as (insert into public.hero_combos (character_id, combo_id) select $1, id from (select id from public.combos order by md5(id) limit $2) x union select $1, unnest(array['black_sun', 'mountainfall', 'the_unmaking']) on conflict do nothing returning 1)
      select (select count(*) from a), (select count(*) from b)`, [cid, 10 + (L >> 1)]);
    if (e.error) console.error('combos:', e.error);
    const f = await tryq(`insert into public.character_skills (character_id, skill_id, equipped) select $1, id, false from (select id from public.skills where fx ? 'ink' and min_level <= $2
        and ((scope = 'class' and class = 'unwritten') or role = $3 or subclass = $4) order by min_level desc, id limit $5) x`, [cid, L, c.role, c.subclass, slots]);
    if (f.error) console.error('inks:', f.error);
    const g = await tryq(`select public.page_drafts($1, $2, true)`, [cid, slots - great]);
    if (g.error) console.error('drafts:', g.error);
    for (let k = 0; k < great; k++) {
      const [w] = await q(`select b from public.hero_pages h join public.skills s on s.id = h.skill_id where h.character_id = $1 and s.fx ->> 'page' is not null order by s.sort desc offset $2 limit 1`, [cid, k]);
      const r = await as(uid, `public.write_skill($1, $2, $3, null, $4)`, [`wr_${slots - great + k + 1}`, w.b, ['mountainfall', 'black_sun'][k], `Great ${k + 1}`]);
      if (r?.error) console.error('great work:', r.error);
    }
    await tryq(`update public.character_skills set equipped = true where character_id = $1 and skill_id like 'wr\\_%'`, [cid]);
  }
  // A Mimic of this level has met the moves of everything up to it, and one last guardian. It wears the Echoes that hit hardest.
  if (cls === 'mimic') {
    const e = await tryq(`insert into public.character_skills (character_id, skill_id, equipped, points_paid)
      select $1, k.id, row_number() over (partition by k.fx ? 'of' order by (case when k.fx ? 'of' then k.min_level else 0 end) desc, k.mult * k.hits + k.dot_pct * k.dot_turns * 0.5 desc)
             <= case when k.fx ? 'of' then public.echo_great_slots($2) else public.echo_slots($2) end, 0
        from public.skills k where k.scope = 'echo' and k.min_level <= $2
         and (case when k.fx ? 'of' then k.min_level <= $2 - 3 else exists (select 1 from public.monsters m where m.level <= $2 and k.fx ->> 'echo' = any (m.moves)) end)
      on conflict do nothing`, [cid, L]);
    if (e.error) console.error('echoes:', e.error);
    if (c.role === 'ravener')
      await tryq(`insert into public.character_hides (character_id, trait, worn) select $1, trait, row_number() over (order by trait in ('devour', 'unbreakable') desc, sort) <= public.hide_slots($2) from public.hides`, [cid, L]);
  }
  const err = await tryq(`select public.set_hp($1, 1000000000)`, [cid]);
  if (err.error) console.error('set_hp:', err.error);
  if (process.argv.includes('--debug')) {
    const [d] = await q(`select c.level, c.role, c.subclass, c.stat_points, c.str, c.dex, c.intellect, c.vit,
        (select count(*) from public.character_perks p where p.character_id = c.id) perks,
        (select count(*) from public.character_skills k where k.character_id = c.id and k.equipped) skills,
        (select count(*) from public.inventory i where i.character_id = c.id and i.equip_slot is not null) worn
      from public.characters c where c.id = $1`, [cid]);
    const st = await tryq(`select to_jsonb(s) j from public.char_stats($1) s`, [cid]);
    console.error(cls, L, JSON.stringify(d), JSON.stringify(st[0]?.j ?? st).slice(0, 400));
  }
  return cid;
}

async function fight(cid, mid) {
  await q('savepoint f');
  try {
    const [r] = await q(`select (b).status, (b).turn, public.soul_hp(b) as hero_hp, (b).hero_max_hp from
      (select public.battle_autoplay(public.battle_new($1, $2, 'auto'), public.default_auto_style()) b) x`, [cid, mid]);
    return r;
  } catch (e) {
    return { status: 'error', error: e.message };
  } finally {
    await q('rollback to savepoint f');
  }
}

const out = [];
const pad = (s, k) => String(s).padEnd(k);
if (!process.argv.includes('--json'))
  console.log(pad('class', 12) + pad('lv', 4) + pad('normal won', 12) + pad('turns', 7) + pad('hp left', 9) + pad('warlord won', 13) + pad('turns', 7) + 'hp left');
for (const cls of CLASSES)
  for (const L of LEVELS) {
    const cid = await build(cls, L);
    const mons = await q(`select m.id from public.monsters m join public.zones z on z.id = m.zone_id
        where m.kind = 'normal' and not z.city and (not $3 or (m.pack_max > 0 and m.phase2 is null))
          and m.level = (select level from public.monsters where kind = 'normal' and (not $3 or (pack_max > 0 and level >= 4 and phase2 is null)) order by abs(level - $1), level limit 1)
        order by md5(m.id) limit $2`, [L, FIGHTS, PACKS]);
    const boss = await q(`select m.id from public.monsters m where m.kind = 'boss'
        and m.level = (select level from public.monsters where kind = 'boss' order by abs(level - $1 - 4), level limit 1)
        and exists (select 1 from public.regions r where r.ruler_ref = m.id) order by md5(m.id) limit $2`, [L, BOSSES]);
    const sum = async (list) => {
      const rs = [];
      for (const m of list) rs.push(await fight(cid, m.id));
      const won = rs.filter((r) => r.status === 'won');
      const err = rs.find((r) => r.status === 'error');
      return {
        n: rs.length, won: won.length,
        turns: won.length ? +(won.reduce((a, r) => a + r.turn, 0) / won.length).toFixed(1) : null,
        hp: won.length ? Math.round((100 * won.reduce((a, r) => a + r.hero_hp / r.hero_max_hp, 0)) / won.length) : null,
        error: err?.error,
      };
    };
    const a = await sum(mons), b = await sum(boss);
    out.push({ cls, L, normal: a, boss: b });
    if (!process.argv.includes('--json'))
      console.log(pad(cls, 12) + pad(L, 4) + pad(`${a.won}/${a.n}`, 12) + pad(a.turns ?? '-', 7) + pad(a.hp != null ? a.hp + '%' : '-', 9)
        + pad(`${b.won}/${b.n}`, 13) + pad(b.turns ?? '-', 7) + (b.hp != null ? b.hp + '%' : '-') + (a.error || b.error ? '  ! ' + (a.error || b.error) : ''));
  }
if (process.argv.includes('--json')) console.log(JSON.stringify(out, null, 1));
await q('rollback');
await db.end();
