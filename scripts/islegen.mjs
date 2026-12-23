#!/usr/bin/env node
// The wide sea (step 1 of the ships): seven groups of islands for levels 20 to 70, and six port cities.
//
//   TEST_DB_URL=postgres://postgres:postgres@127.0.0.1:54329/postgres node scripts/islegen.mjs > supabase/migrations/NNNN_islands.sql
//   ... node scripts/islegen.mjs --check        (what stands where, no SQL)
//
// The islands are named by hand in scripts/lib/islefauna.mjs. This script gives each of them a hunting place with three monsters
// and a lord, a garrison, a signature drop per monster and two keepsakes per place, and writes them as rows; the hand-written part
// (scripts/islegen-body.sql) turns the rows into lands. Run it on a database without the migration it writes; the same database
// gives the same file. Where the saved spots of the places come from: scripts/placegen.ts, run afterwards.
import pg from 'pg';
import { existsSync, readFileSync } from 'node:fs';
import { hash, LAND, THEMES } from './lib/lootthemes.mjs';
import { ISLE_THEMES } from './lib/islethemes.mjs';
import { GROUPS, PORTS } from './lib/islefauna.mjs';
import { cellsNear, circleOutline, seaPoints } from '../src/lib/mapgeo.ts';
import { FAR_LANDS, FAR_RIM } from '../src/lib/farlands.ts';

const db = new pg.Client({ connectionString: process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres' });
await db.connect();
const all = async (s) => (await db.query(s)).rows;
if ((await all(`select 1 from public.regions where continent like 'isle%' limit 1`)).length) throw new Error('the islands are already on this database');
const usedItem = new Set((await all('select lower(name) n from public.item_templates')).map((r) => r.n));
const usedName = new Set((await all(`select lower(name) n from public.regions union select lower(name) from public.zones union select lower(name) from public.monsters`)).map((r) => r.n));
const usedId = new Set((await all(`select id from public.regions union select id from public.zones union select id from public.monsters`)).map((r) => r.id));
const at = new Map((await all('select id, x::float8 x, y::float8 y, side, entry, continent from public.regions')).map((r) => [r.id, r]));
const home = [...at.values()].filter((r) => !r.continent);
await db.end();

const slug = (s) => s.toLowerCase().replace(/'/g, '').replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, ''), strip = (s) => s.replace(/^The /, '');
const freeId = (id) => { if (usedId.has(id)) throw new Error('id taken: ' + id); usedId.add(id); return id; };
const freeName = (n) => { if (usedName.has(n.toLowerCase())) throw new Error('name taken: ' + n); usedName.add(n.toLowerCase()); return n; };
const RES = { poison: { poison: 0.4, fire: -0.25 }, shadow: { shadow: 0.4, arcane: -0.25 }, fire: { fire: 0.4, frost: -0.3 }, frost: { frost: 0.45, fire: -0.3 },
  lightning: { lightning: 0.45, poison: -0.2 }, arcane: { arcane: 0.4, physical: -0.15 }, physical: { physical: 0.15, lightning: -0.2 } };
const RAGE = { physical: 'It stops holding back. Every blow lands twice as hard.', fire: 'It catches fire from within and burns brighter with every wound.',
  frost: 'The cold deepens around it. Its wounds freeze shut.', poison: 'Its blood turns to venom. Every cut it takes smokes.',
  shadow: 'The light dims around it. It feeds on the dark.', lightning: 'The air crackles. It moves faster than the eye can follow.', arcane: 'Its eyes go white. Something older is moving it now.' };
const ARCH = { tank: [1.3, 0.82], glass: [0.78, 1.22], avg: [1, 1] };

// How a monster fights, by what it is: [words in its name, traits (one is picked), its two own moves, reach, move]. Everything also has the
// two announced blows every monster of the world has (pierce and windup). First match wins; the rest fight like beasts.
const KITS = [
  [/thief|magpie|runner|picker|ape|frog/i, ['evasive', 'coward'], ['steal', 'flurry'], 1, 2],
  [/shot|scout|flinger|skipper|fuse|kite|spitter|dancer|lookout|swinger|nomad|harpoon|hunter|novice/i, ['evasive', 'frenzy'], ['bleed', 'sunder'], 4, 1],
  [/ghost|wraith|spirit|lantern|drowned|dead|deckhand|keeper|walker|shape|explorer|saint|man$/i, ['phasing', 'devour'], ['hex', 'drain'], 3, 1],
  [/priest|nun|drummer|menhir|bearer|mourner|preacher|bosun|matron|bell-voiced/i, ['tenacity', 'caller'], ['silence', 'barrier'], 3, 1],
  [/crab|golem|stone|colossus|sentry|figurehead|pebblekin|ogre|giant|champion|brute|bully|reaver|bull/i, ['shell', 'thorns', 'tenacity'], ['daze', 'guard'], 1, 1],
  [/moth|crow|parrot|bat$|petrel|cormorant|harpy|roc$|gryphon|vulture|swift|gull|wyvern/i, ['evasive', 'frenzy'], ['flurry', 'bleed'], 1, 2],
  [/lightning|cloud|devil|eel|swarm|grub|prism/i, ['splitter', 'martyr'], ['mana_burn', 'daze'], 3, 2],
  [/skeleton|sailor|mate|corsair|wrecker|smuggler|bosun|bell-watch/i, ['regrowth', 'tenacity'], ['sunder', 'counter'], 1, 1],
  [/./, ['frenzy', 'devour', 'regrowth'], ['bleed', 'rally'], 1, 2],
];
const DMG_MOVE = { fire: 'burn', frost: 'enfeeble', poison: 'poison', shadow: 'drain', lightning: 'daze', arcane: 'mana_burn', physical: 'sunder' };
function kit(name, dmg) {
  const [, traits, own, reach, move] = KITS.find(([re]) => re.test(name)), h = hash(name);
  return { traits: [traits[h % traits.length]], moves: [...new Set([DMG_MOVE[dmg], ...own, 'pierce', 'windup'])], reach, move };
}

const lands = [], zones = [], mons = [], items = [], roads = [];
for (const g of GROUPS) {
  const uses = {}; // so that neighbours of one family do not all get the same three monsters
  for (const [name, x, y, level, terrain, famId, place, lord, desc] of g.lands) {
    const fam = g.fams[famId], s = slug(strip(name)), rid = freeId('il_' + s), pid = freeId('ip_' + s), n = (uses[famId] = (uses[famId] ?? -1) + 1);
    lands.push({ id: rid, name: freeName(name), x, y, group: g.id, level, terrain, desc, place: pid, boss: freeId(slug(strip(lord)) + '_' + s) });
    zones.push({ id: pid, name: freeName(place), desc: fam.placeDesc, level, region: rid });
    [0, 1, 2].map((k) => fam.mons[(n * 2 + k) % fam.mons.length]).forEach(([mn, arch, dmg, flavor, pack], k) =>
      mons.push({ id: freeId(`${slug(mn)}_${s}`), zone: pid, name: mn, level: Math.min(72, level + k), kind: 'normal', arch, dmg, flavor, pack: pack === undefined ? fam.pack : pack, ...kit(mn, dmg) }));
    mons.push({ id: lands.at(-1).boss, zone: pid, name: freeName(lord), level: Math.min(74, level + 4), kind: 'boss', arch: 'avg', dmg: fam.dmg, flavor: fam.bossFlavor, pack: null });
    mons.push({ id: freeId('guard_' + rid), zone: pid, name: `${strip(name)} Garrison`, level: Math.min(72, level + 2), kind: 'guard', arch: 'tank', dmg: 'physical',
      flavor: `Whoever holds ${name} keeps soldiers here.`, pack: null });
  }
}
const taken = [...new Set(mons.filter((q) => q.kind === 'normal').map((q) => q.name.toLowerCase()))].filter((m) => usedName.has(m));
if (taken.length) throw new Error('monster names taken: ' + taken.join(', '));

// ---- Loot: two keepsakes per place and a signature piece per monster, as in v0.18.3 and v0.20.4 --------------------
for (const z of zones) {
  const land = LAND[lands.find((l) => l.id === z.region).terrain] ?? LAND.meadow;
  [0, 1].forEach((tier) => {
    const opts = land[tier], h = hash(z.id + ':' + tier);
    for (let i = 0; i < opts.length; i++) {
      const o = opts[(h + i) % opts.length], name = `${strip(z.name)} ${o.noun}`;
      if (usedItem.has(name.toLowerCase())) continue;
      usedItem.add(name.toLowerCase());
      items.push({ id: `loc_${z.id}_${tier + 1}`, name, ...o, rarity: tier ? 'rare' : 'uncommon', level: Math.min(70, z.level + (tier ? 3 : 1)), zone: z.id, monster: null, chance: tier ? 0.0075 : 0.02,
        flavor: tier ? `A keepsake of ${z.name}. Any monster there may carry one, but seldom.` : `Made and worn only around ${z.name}; any monster there may drop it.` });
      break;
    }
  });
}
for (const m of mons.filter((q) => q.kind === 'normal')) {
  const theme = ISLE_THEMES.find((t) => t.re.test(m.name)) ?? THEMES.find((t) => t.id !== 'any' && t.re.test(m.name.split(' ').pop())) ?? THEMES.find((t) => t.re.test(m.name)), z = zones.find((q) => q.id === m.zone), h = hash(m.id), opts = [];
  for (let i = 0; i < theme.opts.length; i++) {
    const o = theme.opts[(h + i) % theme.opts.length];
    if (m.name.toLowerCase().split(' ').includes(o.noun.split(' ')[0].toLowerCase())) continue;
    opts.push([theme.own && !/s$/.test(m.name) && !m.name.includes("'") ? `${m.name}'s ${o.noun}` : `${m.name} ${o.noun}`, o]);
  }
  const land = lands.find((l) => l.id === z.region);
  const pick = [...opts, ...opts.map(([n, o]) => [`${strip(land.name)} ${n}`, o])].find(([n]) => !usedItem.has(n.toLowerCase()));
  if (!pick) throw new Error('no item name for ' + m.id);
  usedItem.add(pick[0].toLowerCase());
  items.push({ id: `sig_${m.id}`, name: pick[0], ...pick[1], rarity: 'common', level: Math.min(70, m.level), zone: null, monster: m.id, chance: 0.03, flavor: `Only the ${m.name} of ${land.name} drops this.` });
}

// ---- Roads: only between lands of one island (they share a border, as the map draws it). From island to island you need a ship.
const every = [...lands.map((l) => [l.x, l.y]), ...[...at.values()].map((r) => [r.x, r.y]), ...FAR_LANDS.flatMap((f) => f.pts)];
const disc = Math.max(20, ...home.map((r) => Math.hypot(r.x, r.y) + 0.9));
const cells = cellsNear([...every, ...seaPoints(every, disc, FAR_RIM)], circleOutline(0, 0, FAR_RIM), 4);
const side = (i, k) => { const p = cells[i].poly[k], o = cells[i].poly[(k + 1) % cells[i].poly.length]; return Math.hypot(p[0] - o[0], p[1] - o[1]); };
// Where one fishes: in the sea or through the ice, or in a lake where a land has no shore of its own.
lands.forEach((l, i) => {
  const shore = cells[i].across.reduce((n, j, k) => n + (j >= every.length ? side(i, k) : 0), 0);
  l.water = shore < 0.7 ? 'lake' : l.terrain === 'ice' ? 'ice' : 'sea';
});
lands.forEach((a, i) => cells[i].across.forEach((j, k) => {
  if (j <= i || j >= lands.length) return;
  const b = lands[j], d = Math.hypot(a.x - b.x, a.y - b.y);
  if (side(i, k) < 0.4) return;
  if (a.group !== b.group) throw new Error('two groups touch: ' + a.name + ', ' + b.name);
  roads.push([a.id, b.id, Math.max(1800, Math.min(3600, Math.round((1100 + (d / 1.35) * 380 + 18 * Math.max(a.level, b.level)) / 60) * 60))]);
}));
for (const p of PORTS) {
  freeId(p.id); freeName(p.name);
  const r = at.get(p.land);
  if (!r || r.side !== p.side || !r.entry) throw new Error('no such coast land: ' + p.land);
}

if (process.argv.includes('--check')) {
  for (const g of GROUPS) {
    console.log(g.name);
    for (const l of lands.filter((q) => q.group === g.id)) console.log('  ', String(l.level).padStart(2), l.name.padEnd(20), roads.filter((r) => r.includes(l.id)).length, 'roads |', mons.filter((m) => m.zone === l.place && m.kind === 'normal').map((m) => m.name).join(', '), '|', mons.find((m) => m.id === l.boss).name);
  }
  console.log(lands.length, 'lands', mons.length, 'monsters', items.length, 'items', roads.length, 'roads');
  process.exit(0);
}

// The saved spots (TEST_DB_URL=... npx tsx scripts/placegen.ts --shore --rows > scripts/lib/islespots.txt, on a database with the migration).
const file = new URL('./lib/islespots.txt', import.meta.url), spots = !existsSync(file) ? '-- (none yet)'
  : `insert into public.place_spots (key, region, dx, dy) values\n${readFileSync(file, 'utf8').trim()}\non conflict (key) do nothing;`;
const q = (s) => (s == null ? 'null' : typeof s === 'number' ? s : `'${String(s).replace(/'/g, "''")}'`), rows = (a) => a.map((r) => `(${r.map(q).join(', ')})`).join(',\n');
console.log(`-- The wide sea: seven groups of islands for levels 20 to 70 and six port cities (step 1 of the ships, approved by Arsen on 2026-12-23).
-- Generated by scripts/islegen.mjs (names: scripts/lib/islefauna.mjs, hand-written part: scripts/islegen-body.sql); do not edit by hand.
--
-- ${lands.length} islands with ${mons.filter((m) => m.kind === 'normal').length} monsters, ${lands.length} lords and garrisons, ${items.length} signature drops and keepsakes. Nobody can walk to them and no ferry sails there:
-- they wait for the players' own ships. Every kingdom gets one port city, inside a coast land that is on the map today. Re-runnable.

create temp table tv_il_group (id text primary key, sort int) on commit drop;
create temp table tv_il_land (id text primary key, name text, description text, lvl int, x numeric, y numeric, grp text, terrain text, place text, place_name text, place_desc text, boss text, water text) on commit drop;
create temp table tv_il_mon (id text primary key, zone text, name text, lvl int, kind text, hpf numeric, atkf numeric, dmg text, resist jsonb, flavor text, pack text, rage text, traits text[], moves text[], reach int, move int) on commit drop;
create temp table tv_il_loot (id text primary key, name text, slot text, typ text, rarity text, lvl int, seed jsonb, flavor text, zone_id text, monster_id text, chance numeric) on commit drop;
create temp table tv_il_road (a text, b text, seconds int) on commit drop;
create temp table tv_il_port (id text primary key, name text, side text, land text, description text, sort int) on commit drop;

insert into tv_il_group values
${rows(GROUPS.map((g, i) => [g.id, i]))};

insert into tv_il_land values
${rows(lands.map((l) => { const z = zones.find((k) => k.id === l.place); return [l.id, l.name, l.desc, l.level, l.x, l.y, l.group, l.terrain, l.place, z.name, z.desc, l.boss, l.water]; }))};

insert into tv_il_mon values
${rows(mons.map((m) => [m.id, m.zone, m.name, m.level, m.kind, ...ARCH[m.arch], m.dmg, JSON.stringify(RES[m.dmg]), m.flavor, m.pack, RAGE[m.dmg], m.traits ? `{${m.traits}}` : null, m.moves ? `{${m.moves}}` : null, m.reach ?? null, m.move ?? null]))};

insert into tv_il_loot values
${rows(items.map((r) => [r.id, r.name, r.slot, r.type, r.rarity, r.level, JSON.stringify(r.seed), r.flavor, r.zone, r.monster, r.chance]))};

insert into tv_il_road values
${rows(roads)};

insert into tv_il_port values
${rows(PORTS.map((p, i) => [p.id, p.name, p.side, p.land, p.desc, i]))};

${readFileSync(new URL('./islegen-body.sql', import.meta.url), 'utf8').replace('-- @placegen', spots)}`);
