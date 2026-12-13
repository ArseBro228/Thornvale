#!/usr/bin/env node
// v0.20.4 (world overhaul, stage 5b): new hunting lands for every kingdom, the Thornwild and the neutral middle.
//
//   TEST_DB_URL=postgres://postgres:postgres@127.0.0.1:54329/postgres node scripts/landgen.mjs > supabase/migrations/0141_kingdom_lands.sql
//   ... node scripts/landgen.mjs --check        (counts per side and level)
//   ... node scripts/landgen.mjs --svg > /tmp/lands.svg
//
// Reads the round world from a database that has every migration up to 0140, fills the empty parts of the
// disc with new lands (a hex grid, jittered, kept clear of the old lands, the cities, the crater and the
// Hearth Sound) and writes the migration. Each new land is one hunting place with three monsters of one
// family of its kingdom, a warlord (the land's ruler), a garrison guard, two gathering spots, a signature
// item for each monster and two keepsakes for the place. Monster numbers are copied from the existing
// monster of that kind nearest in level (in SQL, so every later stat column comes along) and nudged for
// tanky or glassy monsters; loot follows the same rules as v0.18.3 (scripts/lib/lootthemes.mjs).
// Re-running the script on the same database gives the same file.
import pg from 'pg';
import { readFileSync } from 'node:fs';
import { hash, LAND, THEMES } from './lib/lootthemes.mjs';
import { FAMILIES, NAMES } from './lib/kingdomfauna.mjs';

const url = process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres';
const db = new pg.Client({ connectionString: url });
await db.connect();
const regions = (await db.query(`select id, name, x::float x, y::float y, side, min_level, terrain, water, open,
  exists (select 1 from public.zones z where z.region = r.id and z.city) city from public.regions r`)).rows;
const ships = (await db.query(`select a, b, seconds from public.region_roads where kind = 'ship'`)).rows;
const takenItem = new Set((await db.query(`select lower(name) n from public.item_templates`)).rows.map((r) => r.n));
const takenName = new Set((await db.query(`select lower(name) n from public.regions union select lower(name) from public.zones
  union select lower(name) from public.monsters`)).rows.map((r) => r.n));
const takenId = new Set((await db.query(`select id from public.regions union select id from public.zones union select id from public.monsters`)).rows.map((r) => r.id));
await db.end();
if (regions.some((r) => r.id.startsWith('kl_'))) throw new Error('run on a database without 0141 (the new lands are already there)');

// v0.20.4 makes the world bigger: every old land moves out by SCALE, the disc grows from 20 to 27.
const SCALE = 1.35;
const R_WORLD = 27;
for (const r of regions) { r.x = +(r.x * SCALE).toFixed(2); r.y = +(r.y * SCALE).toFixed(2); }
const W = 360 / 7;
const WEDGE = { kaldmark: 0, duskmere: W, sunreach: 2 * W, varnholt: 3 * W, thornwild: 4 * W, sylvarran: 5 * W, valdremar: 6 * W };
const bearingOf = ([x, y]) => ((Math.atan2(x, -y) * 180) / Math.PI + 360) % 360;
const angDiff = (a, b) => ((a - b + 540) % 360) - 180;
const ISLE_C = [0, +(16.6 * SCALE).toFixed(2)];
function capitalOf(side) {
  return { kaldmark: 'skarnhold_land', duskmere: 'saltgrave_land', sunreach: 'aurelis_land', varnholt: 'emberdeep_land',
    sylvarran: 'lirethal_land', valdremar: 'crownwatch_land' }[side];
}

// ---- Where the new lands go -----------------------------------------------------------------------------------
const MIN_D = 1.9, STEP = 2.06;
const pts = regions.map((r) => [r.x, r.y]);
const fresh = [];
for (let row = -16; row <= 16; row++)
  for (let col = -16; col <= 16; col++) {
    const j = hash(`${row}:${col}`);
    const x = (col + (row & 1 ? 0.5 : 0)) * STEP + ((j % 100) / 100 - 0.5) * 0.5;
    const y = row * STEP * 0.866 + (((j >>> 8) % 100) / 100 - 0.5) * 0.5;
    const r = Math.hypot(x, y);
    if (r > R_WORLD - 0.9 || r < 2.2) continue;
    if (Math.hypot(x - ISLE_C[0], y - ISLE_C[1]) < 6.2) continue;
    if ([...pts, ...fresh.map((f) => f.p)].some((p) => Math.hypot(p[0] - x, p[1] - y) < MIN_D)) continue;
    fresh.push({ p: [+x.toFixed(2), +y.toFixed(2)] });
  }

const near = (p, k) => regions.filter((r) => !r.water && !r.city && r.open)
  .map((r) => [r, Math.hypot(r.x - p[0], r.y - p[1])]).sort((a, b) => a[1] - b[1]).slice(0, k);
for (const f of fresh) {
  const [x, y] = f.p, r = Math.hypot(x, y), br = bearingOf(f.p);
  let side;
  if (r < 5.6 * SCALE) side = 'ashcross';
  else side = Object.entries(WEDGE).sort((a, b) => Math.abs(angDiff(br, a[1])) - Math.abs(angDiff(br, b[1])))[0][0];
  f.side = side;
  let L;
  if (side === 'ashcross') L = 36 + (5.6 * SCALE - r) * 0.9;
  else if (side === 'thornwild') L = 31 + Math.abs(r - 16) * 0.7;
  else {
    const c = regions.find((q) => q.id === capitalOf(side));
    const d = Math.hypot(c.x - x, c.y - y);
    L = 2 + 2.3 * d;
    if (r < 12) L = Math.max(L, 29 + (12 - r) * 1.7);
    if (r > 23) L = Math.max(L, 24 + (r - 23) * 3.5);
    const nb = near(f.p, 3).filter(([, dd]) => dd < 3.2);
    if (nb.length) L = 0.85 * L + 0.15 * (nb.reduce((a, [q]) => a + q.min_level, 0) / nb.length);
  }
  f.level = Math.max(6, Math.min(40, Math.round(L)));
}
fresh.sort((a, b) => a.side.localeCompare(b.side) || a.level - b.level || a.p[0] - b.p[0]);

// ---- What lives there ---------------------------------------------------------------------------------------
const usedName = new Set(takenName), usedItem = new Set(takenItem), usedId = new Set(takenId);
const slug = (s) => s.toLowerCase().replace(/'/g, '').replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '');
function freeId(base) {
  let id = base, n = 2;
  while (usedId.has(id)) id = `${base}_${n++}`;
  usedId.add(id);
  return id;
}
function freeName(cands) {
  for (const n of cands) if (!usedName.has(n.toLowerCase())) { usedName.add(n.toLowerCase()); return n; }
  return null;
}
const RES = {
  poison: { poison: 0.4, fire: -0.25 }, shadow: { shadow: 0.4, arcane: -0.25 }, fire: { fire: 0.4, frost: -0.3 },
  frost: { frost: 0.45, fire: -0.3 }, lightning: { lightning: 0.45, poison: -0.2 }, arcane: { arcane: 0.4, physical: -0.15 },
  physical: { physical: 0.15, lightning: -0.2 },
};
const RAGE = {
  physical: 'It stops holding back. Every blow lands twice as hard.', fire: 'It catches fire from within and burns brighter with every wound.',
  frost: 'The cold deepens around it. Its wounds freeze shut.', poison: 'Its blood turns to venom. Every cut it takes smokes.',
  shadow: 'The light dims around it. It feeds on the dark.', lightning: 'The air crackles. It moves faster than the eye can follow.',
  arcane: 'Its eyes go white. Something older is moving it now.',
};

const lands = [], zones = [], mons = [], items = [], paths = [];
const famCount = {};
for (const f of fresh) {
  const fams = FAMILIES[f.side];
  const names = NAMES[f.side];
  // Families rotate so neighbours differ, but each fits the level band it was written for.
  const fit = fams.filter((fm) => f.level >= fm.lv[0] && f.level <= fm.lv[1]);
  const pool = fit.length ? fit : fams;
  pool.sort((a, b) => (famCount[a.id] ?? 0) - (famCount[b.id] ?? 0) || hash(a.id + f.p) - hash(b.id + f.p));
  const fam = pool[0];
  famCount[fam.id] = (famCount[fam.id] ?? 0) + 1;
  const h = hash(`${f.p[0]},${f.p[1]}`);
  // Land name: a stem of the kingdom and an ending of the family's landscape.
  const cands = [];
  for (let i = 0; i < names.pre.length * fam.post.length; i++) {
    const pre = names.pre[(h + i) % names.pre.length], post = fam.post[((h >>> 4) + i * 7) % fam.post.length];
    const pl = pre.toLowerCase(), po = post.trim().toLowerCase();
    if (po.startsWith(pl.slice(-3)) || pl.endsWith(po.slice(0, 3)) || po.includes(pl) || (pl.endsWith(po[0]) && po[0] === po[1])) continue;
    if (!post.startsWith(' ') && pl.slice(-1) === po[0]) continue;
    cands.push(post.startsWith(' ') ? `The ${pre}${post}` : `${pre}${post}`);
  }
  const lname = freeName(cands);
  if (!lname) throw new Error('no land name left for ' + f.side + ' ' + fam.id);
  const rid = freeId('kl_' + slug(lname.replace(/^The /, '')));
  // The place takes the land's stem: "The Gorse Thickets" -> "The Gorse Thorn Maze", "Grimfell" -> "The Grimfell Den".
  const stem = lname.startsWith('The ') ? lname.slice(4).split(' ')[0] : lname;
  const placeName = freeName([...fam.place].sort((a, b) => hash(a + rid) - hash(b + rid)).map((p) => p.replace('%', stem))) ?? `${stem} Wilds`;
  const pid = freeId(rid.replace(/^kl_/, 'kp_'));
  const terrain = fam.terrain;
  lands.push({ id: rid, name: lname, x: f.p[0], y: f.p[1], side: f.side === 'thornwild' ? null : f.side, level: f.level, terrain, fam,
    desc: fam.desc.replace('%', lname), place: pid });
  zones.push({ id: pid, name: placeName, desc: fam.placeDesc, level: f.level, region: rid });
  // Monsters: three of the family, levels L..L+2.
  const pick = [...fam.mons].sort((a, b) => hash(a[0] + rid) - hash(b[0] + rid)).slice(0, 3);
  pick.forEach(([name, arch, dmg, flavor, pack], k) => {
    const id = freeId(`${slug(name)}_${rid.replace(/^kl_/, '')}`);
    mons.push({ id, zone: pid, name, level: Math.min(41, f.level + k), kind: 'normal', arch, dmg, flavor, pack: pack ?? fam.pack ?? null });
  });
  // The warlord, who rules the land.
  const bh = hash(rid + ':boss');
  let bname = null;
  for (let i = 0; i < 60 && !bname; i++) {
    const t = fam.boss[(bh + i) % fam.boss.length];
    const pn = names.people[((bh >>> 3) + i * 5) % names.people.length];
    bname = freeName([t.replace('%', pn)]);
  }
  if (!bname) throw new Error('no boss name for ' + rid);
  const bid = freeId(slug(bname.replace(/^The /, '')));
  mons.push({ id: bid, zone: pid, name: bname, level: Math.min(43, f.level + 4), kind: 'boss', arch: 'avg', dmg: fam.dmg,
    flavor: fam.bossFlavor, pack: null });
  lands[lands.length - 1].boss = { id: bid, name: bname };
  mons.push({ id: freeId(`guard_${rid}`), zone: pid, name: `${lname.replace(/^The /, '')} Garrison`, level: Math.min(41, f.level + 2),
    kind: 'guard', arch: 'tank', dmg: 'physical', flavor: `Whoever holds ${lname} keeps soldiers here.`, pack: null });
}

// ---- Loot: a signature piece per monster, two keepsakes per place (same rules as v0.18.3) ---------------------
const strip = (s) => s.replace(/^The /, '');
for (const z of zones) {
  const land = LAND[lands.find((l) => l.id === z.region).terrain] ?? LAND.meadow;
  [0, 1].forEach((tier) => {
    const opts = land[tier], h = hash(z.id + ':' + tier);
    for (let i = 0; i < opts.length; i++) {
      const o = opts[(h + i) % opts.length];
      const name = `${strip(z.name)} ${o.noun}`;
      if (usedItem.has(name.toLowerCase())) continue;
      usedItem.add(name.toLowerCase());
      items.push({ id: `loc_${z.id}_${tier + 1}`, name, ...o, rarity: tier ? 'rare' : 'uncommon', level: Math.min(40, z.level + (tier ? 3 : 1)),
        zone: z.id, monster: null, chance: tier ? 0.0075 : 0.02,
        flavor: tier ? `A keepsake of ${z.name}. Any monster there may carry one, but seldom.` : `Made and worn only around ${z.name}; any monster there may drop it.` });
      break;
    }
  });
}
for (const m of mons.filter((m) => m.kind === 'normal')) {
  const last = m.name.split(' ').pop();
  const theme = THEMES.find((t) => t.id !== 'any' && t.re.test(last)) ?? THEMES.find((t) => t.re.test(m.name));
  const base = strip(m.name), z = zones.find((q) => q.id === m.zone), h = hash(m.id);
  const opts = [];
  for (let i = 0; i < theme.opts.length; i++) {
    const o = theme.opts[(h + i) % theme.opts.length];
    if (base.toLowerCase().split(' ').includes(o.noun.split(' ')[0].toLowerCase())) continue;
    opts.push([theme.own && !/s$/.test(base) && !base.includes("'") ? `${base}'s ${o.noun}` : `${base} ${o.noun}`, o]);
  }
  let pick = null;
  for (const [n, o] of [...opts, ...opts.map(([n, o]) => [`${strip(z.name)} ${n}`, o])]) {
    if (usedItem.has(n.toLowerCase())) continue;
    usedItem.add(n.toLowerCase());
    pick = [n, o];
    break;
  }
  if (!pick) throw new Error('no item name for ' + m.id);
  items.push({ id: `sig_${m.id}`, name: pick[0], ...pick[1], rarity: 'common', level: Math.max(1, Math.min(40, m.level)), zone: null,
    monster: m.id, chance: 0.03, flavor: `Only the ${m.name} of ${z.name} drops this.` });
}


// ---- Roads: rebuilt between all lands that share a border (old and new), ships kept --------------------------
const all = [...regions.map((r) => ({ id: r.id, p: [r.x, r.y], lvl: r.min_level, water: r.water, open: r.open })),
  ...lands.map((l) => ({ id: l.id, p: [l.x, l.y], lvl: l.level, water: false, open: true }))];
const ISLE = new Set(['hearthmoor_vale', 'hollin_farm', 'quarry_road', 'millbrook', 'eastmarch']);
function clip(poly, m, n) {
  const sd = (p) => (p[0] - m[0]) * n[0] + (p[1] - m[1]) * n[1];
  const o = [];
  for (let i = 0; i < poly.length; i++) {
    const a = poly[i], b = poly[(i + 1) % poly.length], sa = sd(a), sb = sd(b);
    if (sa <= 0) o.push(a);
    if ((sa < 0 && sb > 0) || (sa > 0 && sb < 0)) { const t = sa / (sa - sb); o.push([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]); }
  }
  return o;
}
const disc = Array.from({ length: 96 }, (_, k) => [R_WORLD * Math.sin((k * Math.PI) / 48), -R_WORLD * Math.cos((k * Math.PI) / 48)]);
const cellOf = new Map();
for (const a of all) {
  let poly = disc;
  for (const b of all) if (a !== b && Math.hypot(a.p[0] - b.p[0], a.p[1] - b.p[1]) < 7)
    poly = clip(poly, [(a.p[0] + b.p[0]) / 2, (a.p[1] + b.p[1]) / 2], [b.p[0] - a.p[0], b.p[1] - a.p[1]]);
  cellOf.set(a.id, poly);
}
function border(a, b) {
  const m = [(a.p[0] + b.p[0]) / 2, (a.p[1] + b.p[1]) / 2], n = [b.p[0] - a.p[0], b.p[1] - a.p[1]], nl = Math.hypot(...n);
  const on = (p) => Math.abs(((p[0] - m[0]) * n[0] + (p[1] - m[1]) * n[1]) / nl) < 1e-6;
  const poly = cellOf.get(a.id);
  let len = 0;
  for (let k = 0; k < poly.length; k++) { const x = poly[k], y = poly[(k + 1) % poly.length]; if (on(x) && on(y)) len += Math.hypot(y[0] - x[0], y[1] - x[1]); }
  return len;
}
const SEALED = new Set(['southern_pass', 'beyond_throne']);
const landsAll = all.filter((a) => !a.water && !SEALED.has(a.id) && a.open);
const roads = [];
for (let i = 0; i < landsAll.length; i++)
  for (let j = i + 1; j < landsAll.length; j++) {
    const a = landsAll[i], b = landsAll[j];
    if (ISLE.has(a.id) !== ISLE.has(b.id)) continue;
    const d = Math.hypot(a.p[0] - b.p[0], a.p[1] - b.p[1]);
    if (d > 7 || border(a, b) < 0.5) continue;
    // Same times as before the world grew: distance counted in old map steps.
    const secs = Math.max(1800, Math.min(3600, Math.round((1100 + (d / SCALE) * 380 + 18 * Math.max(a.lvl, b.lvl)) / 60) * 60));
    roads.push([a.id, b.id, secs, 'road']);
  }
for (const sh of ships) roads.push([sh.a, sh.b, sh.seconds, 'ship']);
{
  const seen = new Set(['hearthmoor_vale']), st = ['hearthmoor_vale'];
  while (st.length) { const c = st.pop(); for (const [a, b] of roads) { const o = a === c ? b : b === c ? a : null; if (o && !seen.has(o)) { seen.add(o); st.push(o); } } }
  const lost = landsAll.filter((a) => !seen.has(a.id)).map((a) => a.id);
  if (lost.length) throw new Error('unreachable: ' + lost.join(', '));
}

// ---- Output -------------------------------------------------------------------------------------------------
if (process.argv.includes('--check')) {
  const by = {};
  for (const l of lands) (by[l.side ?? 'thornwild'] ??= []).push(l.level);
  for (const [s, ls] of Object.entries(by)) console.log(s.padEnd(10), ls.length, ls.sort((a, b) => a - b).join(' '));
  console.log(lands.length, 'lands', mons.length, 'monsters', items.length, 'items', roads.length, 'roads');
  for (const l of lands.slice(0, 400)) console.log(l.id.padEnd(28), String(l.level).padStart(2), (l.side ?? '-').padEnd(10), l.fam.id.padEnd(16), l.name, '|', zones.find((z) => z.id === l.place).name, '|', l.boss.name, '|', mons.filter((m) => m.zone === l.place && m.kind === 'normal').map((m) => m.name).join(', '));
  process.exit(0);
}
if (process.argv.includes('--svg')) {
  const S = 20;
  let s = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${-R_WORLD * S} ${-R_WORLD * S} ${2 * R_WORLD * S} ${2 * R_WORLD * S}" width="1000" height="1000" style="background:#222"><circle r="${R_WORLD * S}" fill="#333"/>`;
  for (const r of regions) s += `<circle cx="${r.x * S}" cy="${r.y * S}" r="5" fill="${r.water ? '#36c' : r.city ? '#fc3' : '#aaa'}"/><text x="${r.x * S}" y="${r.y * S - 7}" font-size="8" fill="#ccc" text-anchor="middle">${r.city ? r.name : r.min_level}</text>`;
  for (const l of lands) s += `<circle cx="${l.x * S}" cy="${l.y * S}" r="5" fill="#e55"/><text x="${l.x * S}" y="${l.y * S - 7}" font-size="8" fill="#f99" text-anchor="middle">${l.level}</text>`;
  console.log(s + '</svg>');
  process.exit(0);
}

const q = (s) => (s == null ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
const ARCH = { tank: [1.3, 0.82], glass: [0.78, 1.22], avg: [1, 1] };
const out = [];
out.push(`-- v0.20.4: new hunting lands for every kingdom (world overhaul, stage 5b). Generated by scripts/landgen.mjs
-- (names: scripts/lib/kingdomfauna.mjs; loot themes: scripts/lib/lootthemes.mjs); do not edit by hand.
--
-- ${lands.length} new lands fill the round world: each kingdom gets lands from level 6 near its capital up to
-- level 40 toward the crater and the coast, the Thornwild gets dangerous wilds (level 31+), and the neutral middle
-- around Ashcross gets the hardest hunting grounds (level 36-40). Every new land has one hunting place with three
-- monsters of one family of its kingdom (${mons.filter((m) => m.kind === 'normal').length} monsters in all), a warlord who rules it, a garrison,
-- a mine and a wood or herb patch, a signature drop for each monster and two keepsakes for the place
-- (${items.length} new items). Monster numbers are copied in SQL from the existing monster of the same kind nearest
-- in level, so they fit the rebalanced curve; tanky monsters get more health and less attack, glassy ones the
-- reverse. Roads are rebuilt between all neighbouring lands. Re-runnable.

create temp table tv_kl_land (id text primary key, name text, description text, lvl int, x numeric, y numeric, side text,
  terrain text, place text, place_name text, place_desc text, boss text) on commit drop;
create temp table tv_kl_mon (id text primary key, zone text, name text, lvl int, kind text, hpf numeric, atkf numeric,
  dmg text, resist jsonb, flavor text, pack text, rage text) on commit drop;
create temp table tv_unique_loot (id text primary key, name text not null, slot text not null, typ text not null,
  rarity text not null, lvl int not null, seed jsonb not null, flavor text not null, zone_id text, monster_id text,
  chance numeric not null) on commit drop;
create temp table tv_road (a text, b text, seconds int, kind text) on commit drop;
`);
out.push('insert into tv_kl_land values\n' + lands.map((l) => `(${q(l.id)}, ${q(l.name)}, ${q(l.desc)}, ${l.level}, ${l.x}, ${l.y}, ${q(l.side)}, ${q(l.terrain)}, ${q(l.place)}, ${q(zones.find((z) => z.id === l.place).name)}, ${q(zones.find((z) => z.id === l.place).desc)}, ${q(l.boss.id)})`).join(',\n') + ';');
out.push('insert into tv_kl_mon values\n' + mons.map((m) => `(${q(m.id)}, ${q(m.zone)}, ${q(m.name)}, ${m.level}, ${q(m.kind)}, ${ARCH[m.arch][0]}, ${ARCH[m.arch][1]}, ${q(m.dmg)}, ${q(JSON.stringify(RES[m.dmg] ?? {}))}, ${q(m.flavor)}, ${q(m.pack)}, ${q(RAGE[m.dmg])})`).join(',\n') + ';');
out.push('insert into tv_unique_loot values\n' + items.map((r) => `(${q(r.id)}, ${q(r.name)}, ${q(r.slot)}, ${q(r.type)}, ${q(r.rarity)}, ${r.level}, ${q(JSON.stringify(r.seed))}, ${q(r.flavor)}, ${q(r.zone)}, ${q(r.monster)}, ${r.chance})`).join(',\n') + ';');
out.push('insert into tv_road values\n' + roads.map(([a, b, sec, k]) => `(${q(a)}, ${q(b)}, ${sec}, ${q(k)})`).join(',\n') + ';');
out.push(`-- Every old land moves out (once): the world grows from radius 20 to ${R_WORLD}.
do $$
begin
  if exists (select 1 from public.migration_flags where id = 'v0204_world_scale') then return; end if;
  update public.regions set x = round(x * ${SCALE}, 2), y = round(y * ${SCALE}, 2);
  insert into public.migration_flags (id) values ('v0204_world_scale');
end $$;`);
out.push(readFileSync(new URL('./landgen-body.sql', import.meta.url), 'utf8'));
console.log(out.join('\n\n'));
