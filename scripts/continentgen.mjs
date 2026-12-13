#!/usr/bin/env node
// v0.21.4 (level 70 plan, stage 3): three continents across the Open Sea for levels 41-70.
//
//   TEST_DB_URL=postgres://postgres:postgres@127.0.0.1:54329/postgres node scripts/continentgen.mjs > supabase/migrations/0150_continents.sql
//   ... node scripts/continentgen.mjs --check        (counts per continent and level)
//   ... node scripts/continentgen.mjs --svg > /tmp/continents.svg
//
// Reads the round world from a database that has every migration up to 0149 (but not this one) and writes the
// migration. Each continent is a crescent of land beyond the coast of the round world, separated from it by the
// Open Sea: Varrowmere (41-50) to the east, the Kharzul Wastes (50-60) to the north and the Briar Cradle
// (60-70) to the west. Each has one neutral port town (a full city) on its inner shore; land levels climb with
// the distance from the port. Ships sail from every kingdom's capital to Varrow Landing, from there to
// Dustwater and from there to Last Wharf, for a fare. Lands are made like scripts/landgen.mjs makes them: one
// hunting place with three monsters of one family, a warlord who rules the land, a garrison, a mine and a wood
// or herb patch, a signature drop per monster and two keepsakes per place. Re-running the script on the same
// database gives the same file.
import pg from 'pg';
import { readFileSync } from 'node:fs';
import { hash, LAND, THEMES } from './lib/lootthemes.mjs';
import { CONTINENTS, FAMILIES, NAMES } from './lib/continentfauna.mjs';

const url = process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres';
const db = new pg.Client({ connectionString: url });
await db.connect();
const regions = (await db.query(`select id, name, x::float x, y::float y, side, min_level, water, open,
  exists (select 1 from public.zones z where z.region = r.id and z.city) city from public.regions r`)).rows;
const takenItem = new Set((await db.query(`select lower(name) n from public.item_templates`)).rows.map((r) => r.n));
const takenName = new Set((await db.query(`select lower(name) n from public.regions union select lower(name) from public.zones
  union select lower(name) from public.monsters`)).rows.map((r) => r.n));
const takenId = new Set((await db.query(`select id from public.regions union select id from public.zones union select id from public.monsters`)).rows.map((r) => r.id));
await db.end();
if (regions.some((r) => r.id.startsWith('cl_'))) throw new Error('run on a database without 0150 (the continents are already there)');

const CAPITALS = ['skarnhold_land', 'saltgrave_land', 'aurelis_land', 'emberdeep_land', 'lirethal_land', 'crownwatch_land'];
const pol = (bearing, r) => {
  const a = (bearing * Math.PI) / 180;
  return [+(r * Math.sin(a)).toFixed(2), +(-r * Math.cos(a)).toFixed(2)];
};
const bearingOf = ([x, y]) => ((Math.atan2(x, -y) * 180) / Math.PI + 360) % 360;
const angDiff = (a, b) => ((a - b + 540) % 360) - 180;
/** Smooth noise along the coast: a few sines with phases from the continent's id. */
const wave = (id, k, t) => {
  const h = hash(id + ':' + k);
  return 0.55 * Math.sin(t * 3 + (h % 628) / 100) + 0.3 * Math.sin(t * 7 + ((h >>> 9) % 628) / 100) + 0.15 * Math.sin(t * 13 + ((h >>> 18) % 628) / 100);
};

// ---- Where the lands go ---------------------------------------------------------------------------------------
const R_IN = 30.6, R_OUT = 40.4, MIN_D = 1.6, STEP = 2.06;
const conts = CONTINENTS.map((c) => ({ ...c, lands: [] }));
const pts = [];
for (const c of conts) {
  // The coast: inner and outer radius and the two ends wobble with the bearing.
  const inside = (p) => {
    const r = Math.hypot(p[0], p[1]), d = angDiff(bearingOf(p), c.bearing), t = (d / c.half) * Math.PI;
    const rin = R_IN + 0.9 * wave(c.id, 'in', t) + 0.6, rout = R_OUT + 1.3 * wave(c.id, 'out', t);
    const half = c.half + 3 * wave(c.id, 'end', r / 4);
    return r > rin && r < rout && Math.abs(d) < half;
  };
  const port = pol(c.bearing, R_IN + 1.6);
  c.portP = port;
  pts.push(port);
  for (let row = -30; row <= 30; row++)
    for (let col = -30; col <= 30; col++) {
      const j = hash(`${c.id}:${row}:${col}`);
      const x = (col + (row & 1 ? 0.5 : 0)) * STEP + ((j % 100) / 100 - 0.5) * 0.4;
      const y = row * STEP * 0.866 + (((j >>> 8) % 100) / 100 - 0.5) * 0.4;
      if (!inside([x, y])) continue;
      if (pts.some((p) => Math.hypot(p[0] - x, p[1] - y) < MIN_D)) continue;
      pts.push([x, y]);
      c.lands.push({ p: [+x.toFixed(2), +y.toFixed(2)] });
    }
  // Levels climb with the distance from the port, evenly: as many lands of each level.
  const byD = [...c.lands].sort((a, b) => Math.hypot(a.p[0] - port[0], a.p[1] - port[1]) - Math.hypot(b.p[0] - port[0], b.p[1] - port[1]));
  byD.forEach((f, i) => {
    f.level = c.lv[0] + Math.floor((i / byD.length) * (c.lv[1] - c.lv[0] + 1));
    f.cont = c.id;
  });
  c.lands.sort((a, b) => a.level - b.level || a.p[0] - b.p[0] || a.p[1] - b.p[1]);
}

// ---- What lives there -----------------------------------------------------------------------------------------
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
for (const c of conts) {
  for (const id of [c.port.id, c.port.id + '_land']) if (usedId.has(id)) throw new Error('port id taken: ' + id);
  usedId.add(c.port.id); usedId.add(c.port.id + '_land');
  if (usedName.has(c.port.name.toLowerCase())) throw new Error('port name taken: ' + c.port.name);
  usedName.add(c.port.name.toLowerCase());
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

const lands = [], zones = [], mons = [], items = [];
const famCount = {};
for (const c of conts)
  for (const f of c.lands) {
    const fams = FAMILIES[c.id], names = NAMES[c.id];
    const fit = fams.filter((fm) => f.level >= fm.lv[0] && f.level <= fm.lv[1]);
    const pool = fit.length ? fit : fams;
    // Families rotate so neighbours differ: fewest used first, then the one whose lands are furthest away.
    const far = (fm) => Math.min(99, ...lands.filter((l) => l.fam === fm).map((l) => Math.hypot(l.x - f.p[0], l.y - f.p[1])));
    pool.sort((a, b) => far(b) - far(a) || (famCount[a.id] ?? 0) - (famCount[b.id] ?? 0) || hash(a.id + f.p) - hash(b.id + f.p));
    const fam = pool[0];
    famCount[fam.id] = (famCount[fam.id] ?? 0) + 1;
    const h = hash(`${f.p[0]},${f.p[1]}`);
    const cands = [];
    for (let i = 0; i < names.pre.length * fam.post.length; i++) {
      const pre = names.pre[(h + i) % names.pre.length], post = fam.post[((h >>> 4) + i * 7) % fam.post.length];
      const pl = pre.toLowerCase(), po = post.trim().toLowerCase();
      if (po.startsWith(pl.slice(-3)) || pl.endsWith(po.slice(0, 3)) || po.includes(pl) || (pl.endsWith(po[0]) && po[0] === po[1])) continue;
      if (!post.startsWith(' ') && pl.slice(-1) === po[0]) continue;
      cands.push(post.startsWith(' ') ? `The ${pre}${post}` : `${pre}${post}`);
    }
    const lname = freeName(cands);
    if (!lname) throw new Error('no land name left for ' + c.id + ' ' + fam.id);
    const rid = freeId('cl_' + slug(lname.replace(/^The /, '')));
    const stem = lname.startsWith('The ') ? lname.slice(4).split(' ')[0] : lname;
    const placeName = freeName([...fam.place].sort((a, b) => hash(a + rid) - hash(b + rid)).map((p) => p.replace('%', stem))) ?? `${stem} Wilds`;
    const pid = freeId(rid.replace(/^cl_/, 'cp_'));
    lands.push({ id: rid, name: lname, x: f.p[0], y: f.p[1], cont: c.id, level: f.level, terrain: fam.terrain, fam,
      desc: fam.desc.replace('%', lname), place: pid });
    zones.push({ id: pid, name: placeName, desc: fam.placeDesc, level: f.level, region: rid });
    const pick = [...fam.mons].sort((a, b) => hash(a[0] + rid) - hash(b[0] + rid)).slice(0, 3);
    pick.forEach(([name, arch, dmg, flavor, pack], k) => {
      const id = freeId(`${slug(name)}_${rid.replace(/^cl_/, '')}`);
      mons.push({ id, zone: pid, name, level: Math.min(72, f.level + k), kind: 'normal', arch, dmg, flavor,
        pack: pack === undefined ? fam.pack ?? null : pack });
    });
    const bh = hash(rid + ':boss');
    let bname = null;
    for (let i = 0; i < 60 && !bname; i++) {
      const t = fam.boss[(bh + i) % fam.boss.length];
      const pn = names.people[((bh >>> 3) + i * 5) % names.people.length];
      bname = freeName([t.replace('%', pn)]);
    }
    if (!bname) throw new Error('no boss name for ' + rid);
    const bid = freeId(slug(bname.replace(/^The /, '')));
    mons.push({ id: bid, zone: pid, name: bname, level: Math.min(74, f.level + 4), kind: 'boss', arch: 'avg', dmg: fam.dmg,
      flavor: fam.bossFlavor, pack: null });
    lands[lands.length - 1].boss = { id: bid, name: bname };
    mons.push({ id: freeId(`guard_${rid}`), zone: pid, name: `${lname.replace(/^The /, '')} Garrison`, level: Math.min(72, f.level + 2),
      kind: 'guard', arch: 'tank', dmg: 'physical', flavor: `Whoever holds ${lname} keeps soldiers here.`, pack: null });
  }

// ---- Loot: a signature piece per monster, two keepsakes per place (as in v0.18.3 and v0.20.4) --------------------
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
      items.push({ id: `loc_${z.id}_${tier + 1}`, name, ...o, rarity: tier ? 'rare' : 'uncommon', level: Math.min(70, z.level + (tier ? 3 : 1)),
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
  items.push({ id: `sig_${m.id}`, name: pick[0], ...pick[1], rarity: 'common', level: Math.max(1, Math.min(70, m.level)), zone: null,
    monster: m.id, chance: 0.03, flavor: `Only the ${m.name} of ${z.name} drops this.` });
}

// ---- Roads: between lands of one continent that share a border; ships between the ports ------------------------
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
const roads = [];
for (const c of conts) {
  const all = [{ id: c.port.id + '_land', p: c.portP, lvl: c.lv[0] }, ...lands.filter((l) => l.cont === c.id).map((l) => ({ id: l.id, p: [l.x, l.y], lvl: l.level }))];
  const cellOf = new Map();
  for (const a of all) {
    // Each land's area reaches at most 1.4 steps out, so lands across a bay do not touch.
    let poly = Array.from({ length: 16 }, (_, k) => [a.p[0] + 1.4 * Math.sin((k * Math.PI) / 8), a.p[1] - 1.4 * Math.cos((k * Math.PI) / 8)]);
    for (const b of all) if (a !== b && Math.hypot(a.p[0] - b.p[0], a.p[1] - b.p[1]) < 4)
      poly = clip(poly, [(a.p[0] + b.p[0]) / 2, (a.p[1] + b.p[1]) / 2], [b.p[0] - a.p[0], b.p[1] - a.p[1]]);
    cellOf.set(a.id, poly);
  }
  const border = (a, b) => {
    const m = [(a.p[0] + b.p[0]) / 2, (a.p[1] + b.p[1]) / 2], n = [b.p[0] - a.p[0], b.p[1] - a.p[1]], nl = Math.hypot(...n);
    const on = (p) => Math.abs(((p[0] - m[0]) * n[0] + (p[1] - m[1]) * n[1]) / nl) < 1e-6;
    const poly = cellOf.get(a.id);
    let len = 0;
    for (let k = 0; k < poly.length; k++) { const x = poly[k], y = poly[(k + 1) % poly.length]; if (on(x) && on(y)) len += Math.hypot(y[0] - x[0], y[1] - x[1]); }
    return len;
  };
  for (let i = 0; i < all.length; i++)
    for (let j = i + 1; j < all.length; j++) {
      const a = all[i], b = all[j], d = Math.hypot(a.p[0] - b.p[0], a.p[1] - b.p[1]);
      if (d > 2.8 || border(a, b) < 0.4) continue;
      const secs = Math.max(1800, Math.min(3600, Math.round((1100 + (d / 1.35) * 380 + 18 * Math.max(a.lvl, b.lvl)) / 60) * 60));
      roads.push([a.id, b.id, secs, 'road', 0]);
    }
  // Everything must be reachable from the port.
  const seen = new Set([all[0].id]), st = [all[0].id];
  while (st.length) { const x = st.pop(); for (const [a, b] of roads) { const o = a === x ? b : b === x ? a : null; if (o && !seen.has(o)) { seen.add(o); st.push(o); } } }
  const lost = all.filter((a) => !seen.has(a.id)).map((a) => a.id);
  if (lost.length && !process.argv.includes('--svg')) throw new Error('unreachable on ' + c.id + ': ' + lost.join(', '));
}
// Fares are guesses: about an hour of hunting at the level you need to survive there.
const [c1, c2, c3] = conts.map((c) => c.port.id + '_land');
for (const cap of CAPITALS) roads.push([cap, c1, 3000, 'ship', 400]);
roads.push([c1, c2, 3000, 'ship', 1200]);
roads.push([c2, c3, 3600, 'ship', 3000]);

// ---- Output -----------------------------------------------------------------------------------------------------
if (process.argv.includes('--check')) {
  for (const c of conts) {
    const ls = lands.filter((l) => l.cont === c.id);
    console.log(c.id.padEnd(11), ls.length, 'lands', ls.map((l) => l.level).join(' '));
    const fc = {};
    for (const l of ls) fc[l.fam.id] = (fc[l.fam.id] ?? 0) + 1;
    console.log('  ', JSON.stringify(fc));
  }
  console.log(lands.length, 'lands', mons.length, 'monsters', items.length, 'items', roads.length, 'roads');
  if (process.argv.includes('-v'))
    for (const l of lands) console.log(l.id.padEnd(28), String(l.level).padStart(2), l.fam.id.padEnd(14), l.name, '|', zones.find((z) => z.id === l.place).name, '|', l.boss.name, '|', mons.filter((m) => m.zone === l.place && m.kind === 'normal').map((m) => m.name).join(', '));
  process.exit(0);
}
if (process.argv.includes('--svg')) {
  const S = 12, E = 44;
  let s = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${-E * S} ${-E * S} ${2 * E * S} ${2 * E * S}" width="1000" height="1000" style="background:#123"><circle r="${27 * S}" fill="#554"/>`;
  const P = Object.fromEntries([...regions.map((r) => [r.id, [r.x, r.y]]), ...lands.map((l) => [l.id, [l.x, l.y]]), ...conts.map((c) => [c.port.id + '_land', c.portP])]);
  for (const [a, b, , k] of roads) s += `<line x1="${P[a][0] * S}" y1="${P[a][1] * S}" x2="${P[b][0] * S}" y2="${P[b][1] * S}" stroke="${k === 'ship' ? '#6cf' : '#000'}" stroke-dasharray="${k === 'ship' ? '6 4' : ''}" stroke-width="1"/>`;
  for (const r of regions) s += `<circle cx="${r.x * S}" cy="${r.y * S}" r="3" fill="${r.water ? '#36c' : r.city ? '#fc3' : '#aaa'}"/>`;
  const col = { varrowmere: '#7a9', kharzul: '#db7', cradle: '#a6a' };
  for (const l of lands) s += `<circle cx="${l.x * S}" cy="${l.y * S}" r="4" fill="${col[l.cont]}"/><text x="${l.x * S}" y="${l.y * S - 5}" font-size="7" fill="#fff" text-anchor="middle">${l.level}</text>`;
  for (const c of conts) s += `<circle cx="${c.portP[0] * S}" cy="${c.portP[1] * S}" r="6" fill="#fc3"/>`;
  console.log(s + '</svg>');
  process.exit(0);
}

const q = (s) => (s == null ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
const ARCH = { tank: [1.3, 0.82], glass: [0.78, 1.22], avg: [1, 1] };
const out = [];
out.push(`-- v0.21.4: three continents across the Open Sea for levels 41-70 (level 70 plan, stage 3).
-- Generated by scripts/continentgen.mjs (names: scripts/lib/continentfauna.mjs, loot themes: scripts/lib/lootthemes.mjs,
-- hand-written part: scripts/continentgen-body.sql); do not edit by hand.
--
-- ${conts.map((c) => `${c.name.replace(/^the /, 'The ')} (levels ${c.lv[0]}-${c.lv[1]}, ${lands.filter((l) => l.cont === c.id).length} lands, port ${c.port.name})`).join(';\n-- ')}.
-- ${lands.length} lands with ${mons.filter((m) => m.kind === 'normal').length} monsters, ${lands.length} warlords and garrisons, ${items.length} signature drops and keepsakes,
-- gathering of tiers 8-10, gear of tiers 8-10 (levels 42, 52, 62) in the shops and workshops, six new potions,
-- three port towns with every city service, and ships from the capitals with a fare. Re-runnable.

create temp table tv_cl_cont (id text primary key, name text, description text, port text, port_name text, port_desc text,
  port_terrain text, x numeric, y numeric, lo int, hi int, sort int) on commit drop;
create temp table tv_cl_land (id text primary key, name text, description text, lvl int, x numeric, y numeric, cont text,
  terrain text, place text, place_name text, place_desc text, boss text) on commit drop;
create temp table tv_cl_mon (id text primary key, zone text, name text, lvl int, kind text, hpf numeric, atkf numeric,
  dmg text, resist jsonb, flavor text, pack text, rage text) on commit drop;
create temp table tv_unique_loot (id text primary key, name text not null, slot text not null, typ text not null,
  rarity text not null, lvl int not null, seed jsonb not null, flavor text not null, zone_id text, monster_id text,
  chance numeric not null) on commit drop;
create temp table tv_road (a text, b text, seconds int, kind text, fare int) on commit drop;
`);
out.push('insert into tv_cl_cont values\n' + conts.map((c, i) => `(${q(c.id)}, ${q(c.name)}, ${q(c.desc)}, ${q(c.port.id)}, ${q(c.port.name)}, ${q(c.port.desc)}, ${q(c.port.terrain)}, ${c.portP[0]}, ${c.portP[1]}, ${c.lv[0]}, ${c.lv[1]}, ${i})`).join(',\n') + ';');
out.push('insert into tv_cl_land values\n' + lands.map((l) => `(${q(l.id)}, ${q(l.name)}, ${q(l.desc)}, ${l.level}, ${l.x}, ${l.y}, ${q(l.cont)}, ${q(l.terrain)}, ${q(l.place)}, ${q(zones.find((z) => z.id === l.place).name)}, ${q(zones.find((z) => z.id === l.place).desc)}, ${q(l.boss.id)})`).join(',\n') + ';');
out.push('insert into tv_cl_mon values\n' + mons.map((m) => `(${q(m.id)}, ${q(m.zone)}, ${q(m.name)}, ${m.level}, ${q(m.kind)}, ${ARCH[m.arch][0]}, ${ARCH[m.arch][1]}, ${q(m.dmg)}, ${q(JSON.stringify(RES[m.dmg] ?? {}))}, ${q(m.flavor)}, ${q(m.pack)}, ${q(RAGE[m.dmg])})`).join(',\n') + ';');
out.push('insert into tv_unique_loot values\n' + items.map((r) => `(${q(r.id)}, ${q(r.name)}, ${q(r.slot)}, ${q(r.type)}, ${q(r.rarity)}, ${r.level}, ${q(JSON.stringify(r.seed))}, ${q(r.flavor)}, ${q(r.zone)}, ${q(r.monster)}, ${r.chance})`).join(',\n') + ';');
out.push('insert into tv_road values\n' + roads.map(([a, b, sec, k, fare]) => `(${q(a)}, ${q(b)}, ${sec}, ${q(k)}, ${fare})`).join(',\n') + ';');
out.push(readFileSync(new URL('./continentgen-body.sql', import.meta.url), 'utf8'));
console.log(out.join('\n\n'));
