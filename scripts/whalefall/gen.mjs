#!/usr/bin/env node
// Whalefall, the land for levels 71 to 80 (step 4 of the ships and the bigger map).
//
//   TEST_DB_URL=... node scripts/whalefall/gen.mjs > supabase/migrations/0288_whalefall.sql        (--check: what stands where, no SQL)
//
// fauna.mjs and items.mjs hold the names, written by hand; this script works out who lives where, the roads and the landings, and puts them as rows between the
// hand-written parts engine.sql (the giants' rules) and body.sql. Run it on a database without the migration. The same database gives the same file.
// Where the places stand inside their lands: npx tsx scripts/placegen.ts --shore --rows > scripts/whalefall/spots.txt, on a database with the migration, then this again.
// The Ukrainian at its end stays; that of a new land is a word list: `npm run l10n -- <number>`.
import pg from 'pg';
import { existsSync, readFileSync } from 'node:fs';
import { hash } from '../lib/lootthemes.mjs';
import { DISTRICTS, FAMS, PORT, VILLAGES } from './fauna.mjs';
import { ITEMS } from './items.mjs';
import { cellsNear, circleOutline, seaPoints } from '../../src/lib/mapgeo.ts';
import { FAR_LANDS, FAR_RIM } from '../../src/lib/farlands.ts';

const db = new pg.Client({ connectionString: process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres' });
await db.connect();
const all = async (s) => (await db.query(s)).rows;
if ((await all(`select 1 from public.regions where continent = 'whalefall' limit 1`)).length) throw new Error('Whalefall is already on this database');
const usedName = new Set((await all(`select lower(name) n from public.regions union select lower(name) from public.zones union select lower(name) from public.monsters`)).map((r) => r.n));
const usedItem = new Set((await all('select lower(name) n from public.item_templates')).map((r) => r.n));
const usedId = new Set((await all(`select id from public.regions union select id from public.zones union select id from public.monsters`)).map((r) => r.id));
const at = (await all('select id, x::float8 x, y::float8 y, side, continent from public.regions'));
const waters = await all('select id, x::float8 x, y::float8 y, kind, poly::float8[] poly from public.sea_waters');
await db.end();

const strip = (s) => s.replace(/^The /, ''), slug = (s) => strip(s).toLowerCase().replace(/'/g, '').replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '');
const problems = [];
const freeId = (id) => { if (usedId.has(id)) problems.push('id taken: ' + id); usedId.add(id); return id; };
const freeName = (n) => { if (usedName.has(n.toLowerCase())) problems.push('name taken: ' + n); usedName.add(n.toLowerCase()); return n; };
const P = FAR_LANDS.find((f) => f.id === 'whalefall').pts;

const RES = { poison: { poison: 0.4, fire: -0.25 }, shadow: { shadow: 0.4, arcane: -0.25 }, fire: { fire: 0.4, frost: -0.3 }, frost: { frost: 0.45, fire: -0.3 }, lightning: { lightning: 0.45, poison: -0.2 },
  arcane: { arcane: 0.4, physical: -0.15 }, physical: { physical: 0.15, lightning: -0.2 } };
const RAGE = { physical: 'It stops holding back. Every blow lands twice as hard.', fire: 'It catches fire from within and burns brighter with every wound.', frost: 'The cold deepens around it. Its wounds freeze shut.',
  poison: 'Its blood turns to venom. Every cut it takes smokes.', shadow: 'The light dims around it. It feeds on the dark.', lightning: 'The air crackles. It moves faster than the eye can follow.', arcane: 'Its eyes go white. Something older is moving it now.' };
const ARCH = { tank: [1.25, 0.85], glass: [0.8, 1.2], avg: [1, 1] };
const KIN = { hullback: 'beast', barnacle: 'undead', whaler: 'undead', gut: 'horror', marrow: 'beast', sky: 'beast', singer: 'spirit', dream: 'spirit', tooth: 'folk', blood: 'horror', spine: 'stone', fluke: 'beast' };
// A kin of its own where a monster is not like its family.
const OWN_KIN = { 'Swallowed Pilgrim': 'undead', Gastrolith: 'stone', 'Bile Toad': 'beast', 'Acid Eel': 'beast', 'Throat Warden': 'folk', 'Lamprey Choir': 'beast', 'Lamprey Fry': 'beast', 'Lantern Monk': 'folk', 'Dream Moth': 'beast', 'Pilot Shark': 'beast', 'Tooth Rat': 'beast',
  'Vein Strangler': 'plant', 'Pulse Hound': 'beast', 'Clot Leech': 'beast', 'Nerve Serpent': 'beast', 'Rib-Ladder Ogre': 'folk', 'Cartilage Ooze': 'plant', 'Fin Reaper': 'spirit', 'Bilge Rat King': 'beast', 'Gut Fluke': 'beast', 'Try-Pot Tender': 'undead' };
const TERRAINS = new Set(['highland', 'coast', 'wither', 'desert', 'crystal', 'fungal', 'ice', 'fog', 'volcano', 'storm', 'meadow', 'fen', 'ash', 'mountain', 'cavern']);

// ---- Lands, places, monsters ------------------------------------------------------------------------------------------
const lands = [], mons = [], turn = {};
for (const d of DISTRICTS) for (const [n, name, level, terrain, famId, place, lord, desc] of d.lands) {
  const fam = FAMS[famId], s = slug(name), k = (turn[famId] = (turn[famId] ?? -1) + 1), id = freeId('wf_' + s), pid = freeId('wp_' + s);
  if (!fam || !TERRAINS.has(terrain)) problems.push('no such family or terrain: ' + name);
  lands.push({ n, id, name: freeName(name), level, terrain, part: d.id, desc, place: pid, placeName: freeName(place), placeDesc: fam.placeDesc, boss: freeId(slug(lord).slice(0, 40) + '_' + s), fam: famId, x: P[n][0], y: P[n][1] });
  // Two kinds of giants in every land, so that neighbours of one family are not alike, their lord with all three tricks, and the vermin.
  const at4 = [k % 4, (k + 1 + ((k >> 2) % 3)) % 4];
  at4.map((q) => fam.giants[q]).forEach(([mn, arch, dmg, tricks, trait, moves, flavor], q) => mons.push({ id: freeId(`${slug(mn)}_${s}`), zone: pid, name: mn, level: Math.min(80, level + q), kind: 'normal', arch, dmg, tricks, traits: [trait],
    moves: [...new Set([...moves, 'pierce', 'windup'])], flavor, kin: OWN_KIN[mn] ?? KIN[famId], part: d.id }));
  mons.push({ id: lands.at(-1).boss, zone: pid, name: freeName(lord), level: Math.min(80, level + 1), kind: 'boss', arch: 'avg', dmg: fam.dmg, tricks: ['grip', 'blow', 'sweep'], traits: [fam.giants[k % 4][4]], moves: [...new Set([...fam.giants[k % 4][5], 'heavy', 'pierce', 'windup'])], flavor: fam.bossFlavor, kin: KIN[famId], part: d.id });
  const [vn, vd, vf] = fam.vermin;
  mons.push({ id: freeId(`${slug(vn)}_${s}`), zone: pid, name: vn, level: 70 + Math.ceil((level - 70) / 2.5), kind: 'aggressive', arch: 'glass', dmg: vd, tricks: [], traits: ['evasive'], moves: ['flurry', 'pierce', 'bleed', 'windup'], flavor: vf, kin: OWN_KIN[vn] ?? KIN[famId], part: d.id });
}
if (new Set(lands.map((l) => l.n)).size !== P.length) problems.push(`${lands.length} lands for ${P.length} points`);
lands.sort((a, b) => a.n - b.n);
for (const m of new Set(mons.filter((q) => q.kind !== 'boss').map((q) => q.name))) if (usedName.has(m.toLowerCase())) problems.push('monster name taken: ' + m);
const small = new Set(Object.values(FAMS).map((f) => f.vermin[0])), kinds = new Set([...small, ...Object.values(FAMS).flatMap((f) => f.giants.map((g) => g[0])), ...DISTRICTS.map((d) => d.id), 'heart']);
for (const [who, name] of ITEMS) { if (!kinds.has(who)) problems.push('nobody has it: ' + name); if (usedItem.has(name.toLowerCase())) problems.push('item name taken: ' + name); usedItem.add(name.toLowerCase()); }

// ---- Roads: between neighbours on the map ---------------------------------------------------------------------------------
const every = [...P, ...at.map((r) => [r.x, r.y]), ...FAR_LANDS.filter((f) => f.id !== 'whalefall').flatMap((f) => f.pts)];
const disc = Math.max(20, ...at.filter((r) => !r.continent).map((r) => Math.hypot(r.x, r.y) + 0.9));
const cells = cellsNear([...every, ...seaPoints(every, disc, FAR_RIM)], circleOutline(0, 0, FAR_RIM), 4);
const long = (i, k) => { const p = cells[i].poly[k], o = cells[i].poly[(k + 1) % cells[i].poly.length]; return Math.hypot(p[0] - o[0], p[1] - o[1]); };
const edges = [];
P.forEach((_, i) => cells[i].across.forEach((j, k) => { if (j > i && j < P.length && long(i, k) >= 0.4) edges.push({ a: i, b: j, d: Math.hypot(P[i][0] - P[j][0], P[i][1] - P[j][1]), w: long(i, k) }); }));
// The way everybody uses is never closed: from every land one road leads towards the harbour (the shortest ways to it). All the others open and close with the heart.
const near = new Map(P.map((_, i) => [i, []]));
for (const e of edges) { near.get(e.a).push([e.b, e.d]); near.get(e.b).push([e.a, e.d]); }
const dist = new Map([[PORT.land, 0]]), from = new Map(), todo = new Set(P.keys());
while (todo.size) {
  const i = [...todo].reduce((m, j) => ((dist.get(j) ?? 1e9) < (dist.get(m) ?? 1e9) ? j : m));
  if (!dist.has(i)) { problems.push('no road to ' + i); break; }
  todo.delete(i);
  for (const [j, d] of near.get(i)) if (dist.get(i) + d < (dist.get(j) ?? 1e9)) { dist.set(j, dist.get(i) + d); from.set(j, i); }
}
const byN = new Map(lands.map((l) => [l.n, l]));
const roads = edges.map((e) => { const l = byN.get(e.a), m = byN.get(e.b), main = from.get(e.a) === e.b || from.get(e.b) === e.a;
  // A back is flat: half as long on the road as between the islands.
  return [l.id, m.id, Math.max(600, Math.min(1500, Math.round((300 + e.d * 320) / 60) * 60)), main ? null : (e.a * 7 + e.b * 3) % 3]; });

// ---- The sea: who can land where ---------------------------------------------------------------------------------------------
// A boat can be pulled up at the ends of the bones and on the beaches. Everywhere else the bone stands too steep.
const LANDINGS = [55, 24, 40, 16, 12, 28, 51, 64, 78, 95, 94, 117, 73, 1, 5];
const segs = (poly) => poly.map((p, i) => [p, poly[(i + 1) % poly.length]]);
const inWater = (w, p) => { let c = false; const q = w.poly; for (let i = 0, j = q.length - 2; i < q.length; j = i, i += 2) if ((q[i + 1] > p[1]) !== (q[j + 1] > p[1]) && p[0] < ((q[j] - q[i]) * (p[1] - q[i + 1])) / (q[j + 1] - q[i + 1]) + q[i]) c = !c; return c; };
const touch = new Map();   // water -> lands on its shore
for (const l of lands) for (const [[x0, y0], [x1, y1]] of segs(cells[l.n].poly)) {
  const len = Math.hypot(x1 - x0, y1 - y0); if (len < 0.3) continue;
  let mx = (x0 + x1) / 2, my = (y0 + y1) / 2; const dx = mx - l.x, dy = my - l.y, dd = Math.hypot(dx, dy);
  for (const f of [0.35, 0.8]) { const w = waters.find((q) => inWater(q, [mx + (dx / dd) * f, my + (dy / dd) * f])); if (w) { touch.set(w.id, (touch.get(w.id) ?? new Set()).add(l)); break; } }
}
const shore = [...touch].map(([id, ls]) => [id, [...ls].filter((l) => LANDINGS.includes(l.n)).map((l) => l.id)]).sort((a, b) => a[0] - b[0]);
for (const n of LANDINGS) if (![...touch.values()].some((s) => s.has(byN.get(n)))) problems.push('no water before ' + byN.get(n).name);
const wet = new Set([...touch.values()].flatMap((s) => [...s].map((l) => l.n)));

// ---- Digging, cutting, picking, fishing ----------------------------------------------------------------------------------------
const DIG = {
  mine: [['Bone Cuts', 'Bone Pit', 'Marrow Shaft'], 'Steps cut into the great bone. Deep in it runs Godmarrow, white and heavy, and sometimes a pearl has grown in a hollow. Bring a pickaxe.'],
  forest: [['Bonewood', 'Standing Bonewood', 'Bonewood Grove'], 'Trees that grew on bone and turned into something in between. They ring when you hit them. Bring a woodaxe.'],
  herbs: [['Marrowcaps', 'Cap Field', 'Pale Meadow'], 'Marrowcaps, white and fat, in every crack where it is warm. Bring a sickle, and do not breathe through your mouth.'],
  sea: [['Undertow', 'Bone Shallows', 'Shore'], 'The sea comes in between the bones, and big fish come with it. Bring a fishing rod, and a friend who watches your back.'],
  ice: [['Ice Holes', 'Black Ice', 'Seal Holes'], 'Holes in the ice, as black as ink. Bring a fishing rod and warm gloves.'],
  lake: [['Still Pool', 'Warm Pool', 'Ichor Pool'], 'A pool in a hollow of the body, warm and a little too red. Fish live in it. Nobody asks what they eat. Bring a fishing rod.'],
};
const digs = lands.flatMap((l) => {
  const h = hash(l.id), herb = ['fungal', 'fen', 'meadow', 'wither', 'fog', 'cavern', 'volcano'].includes(l.terrain) || h % 3 === 0, water = !wet.has(l.n) ? 'lake' : l.terrain === 'ice' ? 'ice' : 'sea';
  return [['mine', DIG.mine, null], [herb ? 'herbs' : 'forest', DIG[herb ? 'herbs' : 'forest'], null], ['water', DIG[water], water]].map(([kind, [nouns, text], w], i) => { freeId(`g_${kind}_${l.id}`); return [l.id, kind, freeName(`${strip(l.name)} ${nouns[(h >>> (i * 3)) % 3]}`), text, w]; });
});

const homes = [{ ...PORT, size: 'city', makes: ['sea', 'luxury', 'craft'], needs: ['farm', 'timber', 'drink'], land: byN.get(PORT.land).id },
  ...VILLAGES.map((v) => ({ id: 'v_' + byN.get(v.land).id, name: v.name, size: v.size, makes: v.makes, needs: v.needs, desc: v.desc, land: byN.get(v.land).id }))];
for (const h of homes) { freeId(h.id); freeName(h.name); }
if (problems.length) { console.error(problems.join('\n')); process.exit(1); }

if (process.argv.includes('--check')) {
  for (const d of DISTRICTS) { console.log(d.name); for (const l of lands.filter((q) => q.part === d.id)) console.log('  ', l.level, l.name.padEnd(20), 'roads', roads.filter((r) => r.includes(l.id)).length, 'open', roads.filter((r) => r.includes(l.id) && r[3] == null).length, '| from the port', Math.round(dist.get(l.n)), '|', mons.filter((m) => m.zone === l.place).map((m) => `${m.name} ${m.level}`).join(', '), wet.has(l.n) ? '~' : ''); }
  console.log(lands.length, 'lands', mons.length, 'monsters', ITEMS.length, 'items', roads.length, 'roads', roads.filter((r) => r[3] == null).length, 'always open', touch.size, 'waters', [...touch.keys()].filter((id) => waters.find((w) => w.id === id).kind === 1).length, 'of them were home waters');
  process.exit(0);
}

const q = (s) => (s == null ? 'null' : typeof s === 'number' ? s : `'${String(s).replace(/'/g, "''")}'`), rows = (a) => a.map((r) => `(${r.map(q).join(', ')})`).join(',\n'), arr = (a) => `{${a.join(',')}}`;
const read = (f) => readFileSync(new URL(f, import.meta.url), 'utf8').trim();
const file = new URL('./spots.txt', import.meta.url);
const spots = existsSync(file) ? `insert into public.place_spots (key, region, dx, dy) values\n${readFileSync(file, 'utf8').trim()}\non conflict (key) do nothing;` : '-- (no spots yet)';
console.log(`-- v0.38.2 "Whalefall" (step 4 of the plan Arsen approved on 2026-12-23: "monsters up to 100 lvl, which can be defeated almost just in parties", "we can make our map much bigger").
-- Written by scripts/whalefall/gen.mjs from engine.sql, body.sql, fauna.mjs and items.mjs; do not edit by hand. Re-runnable.
--
-- ${lands.length} lands on the body of a dead god, ${mons.filter((m) => m.tricks.length).length} giants of 48 kinds and ${lands.length} lords, one harbour. Rules in docs/DEVELOPMENT.md "Giants" and "Whalefall".

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare d text := pg_get_functiondef(fn);
begin
  if position(b in d) > 0 then return; end if;
  if position(a in d) = 0 then raise exception 'patch: text not found in %: %', fn, a; end if;
  execute replace(d, a, b);
end $$;

${read('./engine.sql')}

create temp table tv_wf_land (n int, id text primary key, name text, description text, lvl int, x numeric, y numeric, terrain text, part text, place text, place_name text, place_desc text, boss text) on commit drop;
create temp table tv_wf_mon (id text primary key, zone text, name text, lvl int, kind text, hpf numeric, atkf numeric, dmg text, resist jsonb, flavor text, rage text, traits text[], moves text[], tricks text[], kin text, part text) on commit drop;
create temp table tv_wf_item (id text primary key, name text, slot text, typ text, rarity text, seed jsonb, flavor text, kind text) on commit drop;
create temp table tv_wf_road (a text, b text, seconds int, beat int) on commit drop;
create temp table tv_wf_water (id int primary key, shore text[]) on commit drop;
create temp table tv_wf_dig (land text, kind text, name text, description text, water text) on commit drop;
create temp table tv_wf_home (id text primary key, name text, region text, size text, makes text[], needs text[], description text) on commit drop;

insert into tv_wf_land values
${rows(lands.map((l) => [l.n, l.id, l.name, l.desc, l.level, l.x, l.y, l.terrain, l.part, l.place, l.placeName, l.placeDesc, l.boss]))};
insert into tv_wf_mon values
${rows(mons.map((m) => [m.id, m.zone, m.name, m.level, m.kind, ...ARCH[m.arch], m.dmg, JSON.stringify(RES[m.dmg]), m.flavor, RAGE[m.dmg], arr(m.traits), arr(m.moves), arr(m.tricks), m.kin, m.part]))};
insert into tv_wf_item values
${rows(ITEMS.map(([who, name, slot, typ, seed, flavor]) => ['wf_' + slug(name), name, slot, typ, who === 'heart' ? 'legendary' : who === who.toLowerCase() ? 'epic' : small.has(who) ? 'uncommon' : 'rare', JSON.stringify(seed), flavor, who]))};
insert into tv_wf_road values
${rows(roads)};
insert into tv_wf_water values
${rows(shore.map(([id, s]) => [id, arr(s)]))};
insert into tv_wf_dig values
${rows(digs)};
insert into tv_wf_home values
${rows(homes.map((h) => [h.id, h.name, h.land, h.size, arr(h.makes), arr(h.needs), h.desc]))};

${read('./body.sql').replace('-- @placegen', () => `-- Where everything stands inside its land (from scripts/placegen.ts)\n${spots}`)}`);
