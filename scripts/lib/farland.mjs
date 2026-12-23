// The generator behind the far lands of levels 81 and more (scripts/sunless/gen.mjs, scripts/worldsend/gen.mjs). scripts/whalefall/gen.mjs is its older brother and stays as it was
// when 0288 was written.
//
// A land gives its names (fauna.mjs, items.mjs) and a few settings; farland() works out who lives where, the roads and the landings, and hands back the rows as SQL between the
// hand-written parts. Everything follows from the names and the map: the same database gives the same file.
import pg from 'pg';
import { existsSync, readFileSync } from 'node:fs';
import { hash } from './lootthemes.mjs';
import { cellsNear, circleOutline, seaPoints } from '../../src/lib/mapgeo.ts';
import { FAR_LANDS, FAR_RIM } from '../../src/lib/farlands.ts';

const RES = { poison: { poison: 0.4, fire: -0.25 }, shadow: { shadow: 0.4, arcane: -0.25 }, fire: { fire: 0.4, frost: -0.3 }, frost: { frost: 0.45, fire: -0.3 }, lightning: { lightning: 0.45, poison: -0.2 },
  arcane: { arcane: 0.4, physical: -0.15 }, physical: { physical: 0.15, lightning: -0.2 } };
const RAGE = { physical: 'It stops holding back. Every blow lands twice as hard.', fire: 'It catches fire from within and burns brighter with every wound.', frost: 'The cold deepens around it. Its wounds freeze shut.',
  poison: 'Its blood turns to venom. Every cut it takes smokes.', shadow: 'The light dims around it. It feeds on the dark.', lightning: 'The air crackles. It moves faster than the eye can follow.', arcane: 'Its eyes go white. Something older is moving it now.' };
const ARCH = { tank: [1.25, 0.85], glass: [0.8, 1.2], avg: [1, 1] };
const TERRAINS = new Set(['highland', 'coast', 'wither', 'desert', 'crystal', 'fungal', 'ice', 'fog', 'volcano', 'storm', 'meadow', 'fen', 'ash', 'mountain', 'cavern']);

const q = (s) => (s == null ? 'null' : typeof s === 'number' ? s : `'${String(s).replace(/'/g, "''")}'`);
export const rows = (a) => a.map((r) => `(${r.map(q).join(', ')})`).join(',\n');
export const arr = (a) => `{${a.join(',')}}`;
export const strip = (s) => s.replace(/^The /, '');
export const slug = (s) => strip(s).toLowerCase().replace(/'/g, '').replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '');

/** land: { id (as in FAR_LANDS), region, place (prefixes of the ids), cap (highest level), vermin(level), last (who has the pieces of the lord of the highest level), more (others who have pieces of that rarity), lordTricks(level, own tricks),
 *  FAMS, KIN, OWN_KIN, DISTRICTS, PORT, VILLAGES, ITEMS, DIG, LANDINGS, spots (url of spots.txt),
 *  chains: the districts are pieces that hang together by chains (at most `max` from one to the next, and `gaps` between points that are no neighbours), and what lies at the rim is known } */
export async function farland(land) {
  const { FAMS, DISTRICTS, PORT, VILLAGES, ITEMS, DIG } = land;
  const db = new pg.Client({ connectionString: process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres' });
  await db.connect();
  const all = async (s) => (await db.query(s)).rows;
  if ((await all(`select 1 from public.regions where continent = '${land.id}' limit 1`)).length) throw new Error(land.id + ' is already on this database');
  const usedName = new Set((await all(`select lower(name) n from public.regions union select lower(name) from public.zones union select lower(name) from public.monsters`)).map((r) => r.n));
  const usedItem = new Set((await all('select lower(name) n from public.item_templates')).map((r) => r.n));
  const usedId = new Set((await all(`select id from public.regions union select id from public.zones union select id from public.monsters`)).map((r) => r.id));
  const at = (await all('select id, x::float8 x, y::float8 y, side, continent from public.regions'));
  const waters = await all('select id, x::float8 x, y::float8 y, kind, poly::float8[] poly from public.sea_waters');
  await db.end();

  const problems = [];
  const freeId = (id) => { if (usedId.has(id)) problems.push('id taken: ' + id); usedId.add(id); return id; };
  const freeName = (n) => { if (usedName.has(n.toLowerCase())) problems.push('name taken: ' + n); usedName.add(n.toLowerCase()); return n; };
  const P = FAR_LANDS.find((f) => f.id === land.id).pts;

  // ---- Lands, places, monsters ------------------------------------------------------------------------------------------
  const lands = [], mons = [], turn = {};
  for (const d of DISTRICTS) for (const [n, name, level, terrain, famId, place, lord, desc] of d.lands) {
    const fam = FAMS[famId], s = slug(name), k = (turn[famId] = (turn[famId] ?? -1) + 1), id = freeId(land.region + s), pid = freeId(land.place + s);
    if (!fam || !TERRAINS.has(terrain)) problems.push('no such family or terrain: ' + name);
    lands.push({ n, id, name: freeName(name), level, terrain, part: d.id, desc, place: pid, placeName: freeName(place), placeDesc: fam.placeDesc, boss: freeId(slug(lord).slice(0, 40) + '_' + s), fam: famId, x: P[n][0], y: P[n][1] });
    // Two kinds of giants in every land, so that neighbours of one family are not alike, their lord with more tricks than any of them, and the vermin.
    const at4 = [k % 4, (k + 1 + ((k >> 2) % 3)) % 4];
    at4.map((i) => fam.giants[i]).forEach(([mn, arch, dmg, tricks, trait, moves, flavor], i) => mons.push({ id: freeId(`${slug(mn)}_${s}`), zone: pid, name: mn, level: Math.min(land.cap, level + i), kind: 'normal', arch, dmg, tricks, traits: [trait],
      moves: [...new Set([...moves, 'pierce', 'windup'])], flavor, kin: land.OWN_KIN[mn] ?? land.KIN[famId], part: d.id }));
    const lv = Math.min(land.cap, level + 1), own = fam.giants[k % 4];
    mons.push({ id: lands.at(-1).boss, zone: pid, name: freeName(lord), level: lv, kind: 'boss', arch: 'avg', dmg: fam.dmg, tricks: land.lordTricks(level, own[3], k), traits: [own[4]], moves: [...new Set([...own[5], 'heavy', 'pierce', 'windup'])], flavor: fam.bossFlavor, kin: land.KIN[famId], part: d.id, top: level === land.cap });
    const [vn, vd, vf] = fam.vermin;
    mons.push({ id: freeId(`${slug(vn)}_${s}`), zone: pid, name: vn, level: land.vermin(level), kind: 'aggressive', arch: 'glass', dmg: vd, tricks: [], traits: ['evasive'], moves: ['flurry', 'pierce', 'bleed', 'windup'], flavor: vf, kin: land.OWN_KIN[vn] ?? land.KIN[famId], part: d.id });
  }
  if (new Set(lands.map((l) => l.n)).size !== P.length || lands.length !== P.length) problems.push(`${lands.length} lands for ${P.length} points: missing ${P.map((_, i) => i).filter((i) => !lands.some((l) => l.n === i))}`);
  lands.sort((a, b) => a.n - b.n);
  for (const m of new Set(mons.filter((m) => m.kind !== 'boss').map((m) => m.name))) if (usedName.has(m.toLowerCase())) problems.push('monster name taken: ' + m);
  const small = new Set(Object.values(FAMS).map((f) => f.vermin[0])), kinds = new Set([...small, ...Object.values(FAMS).flatMap((f) => f.giants.map((g) => g[0])), ...DISTRICTS.map((d) => d.id), land.last, ...(land.more ?? [])]);
  for (const [who, name] of ITEMS) { if (!kinds.has(who)) problems.push('nobody has it: ' + name); if (usedItem.has(name.toLowerCase())) problems.push('item name taken: ' + name); usedItem.add(name.toLowerCase()); }
  for (const k of kinds) if (!ITEMS.some(([who]) => who === k)) problems.push('has nothing: ' + k);

  // ---- Roads: between neighbours on the map ---------------------------------------------------------------------------------
  const every = [...P, ...at.filter((r) => !FAR_LANDS.some((f) => f.id === r.continent)).map((r) => [r.x, r.y]), ...FAR_LANDS.filter((f) => f.id !== land.id).flatMap((f) => f.pts)];
  const disc = Math.max(20, ...at.filter((r) => !r.continent).map((r) => Math.hypot(r.x, r.y) + 0.9));
  const cells = cellsNear([...every, ...seaPoints(every, disc, FAR_RIM)], circleOutline(0, 0, FAR_RIM), 4);
  const long = (i, k) => { const p = cells[i].poly[k], o = cells[i].poly[(k + 1) % cells[i].poly.length]; return Math.hypot(p[0] - o[0], p[1] - o[1]); };
  const edges = [];
  P.forEach((_, i) => cells[i].across.forEach((j, k) => { if (j > i && j < P.length && long(i, k) >= 0.4) edges.push({ a: i, b: j, d: Math.hypot(P[i][0] - P[j][0], P[i][1] - P[j][1]) }); }));
  if (land.chains) {
    // A way from one piece to another is a chain. It has a direction (0 to 7, as the wind has), and those that are kept lead in directions as different as possible: some wind or other lets somebody across.
    const part = new Map(lands.map((l) => [l.n, l.part])), dir = (a, b) => ((Math.round(Math.atan2(P[b][1] - P[a][1], P[b][0] - P[a][0]) / (Math.PI / 4)) % 8) + 8) % 8;
    for (const [a, b] of land.chains.gaps) edges.push({ a: Math.min(a, b), b: Math.max(a, b), d: Math.hypot(P[a][0] - P[b][0], P[a][1] - P[b][1]), gap: true });
    const pairs = new Map();
    for (const e of edges) if (e.gap || part.get(e.a) !== part.get(e.b)) {
      e.chain = dir(e.a, e.b);
      const k = [part.get(e.a), part.get(e.b)].sort().join('|');
      pairs.set(k, [...(pairs.get(k) ?? []), e]);
    }
    for (const all of pairs.values()) {
      const kept = all.filter((e) => e.gap);
      while (kept.length < land.chains.max && kept.length < all.length) kept.push(all.filter((e) => !kept.includes(e)).map((e) => ({ e, v: kept.filter((o) => o.chain % 4 === e.chain % 4).length * 10 - Math.min(9, ...kept.map((o) => Math.hypot(P[o.a][0] - P[e.a][0], P[o.a][1] - P[e.a][1]))) + e.d / 10 })).sort((x, y) => x.v - y.v)[0].e);
      for (const e of all) if (!kept.includes(e)) edges.splice(edges.indexOf(e), 1);
    }
    for (const d of DISTRICTS) {
      const own = new Set(d.lands.map((l) => l[0])), seen = [d.lands[0][0]];
      for (const i of seen) for (const e of edges) if (e.chain == null || e.gap) for (const [x, y] of [[e.a, e.b], [e.b, e.a]]) if (x === i && own.has(y) && !seen.includes(y)) seen.push(y);
      if (seen.length < own.size) problems.push(`${d.name} is not one piece: ${[...own].filter((i) => !seen.includes(i))} cannot be reached from ${d.lands[0][0]}`);
    }
  }
  const near = new Map(P.map((_, i) => [i, []]));
  for (const e of edges) { near.get(e.a).push([e.b, e.d]); near.get(e.b).push([e.a, e.d]); }
  const dist = new Map([[PORT.land, 0]]), todo = new Set(P.keys());
  while (todo.size) {
    const i = [...todo].reduce((m, j) => ((dist.get(j) ?? 1e9) < (dist.get(m) ?? 1e9) ? j : m));
    if (!dist.has(i)) { problems.push('no road to ' + i); break; }
    todo.delete(i);
    for (const [j, d] of near.get(i)) if (dist.get(i) + d < (dist.get(j) ?? 1e9)) dist.set(j, dist.get(i) + d);
  }
  const byN = new Map(lands.map((l) => [l.n, l]));
  const roads = edges.map((e) => [byN.get(e.a)?.id, byN.get(e.b)?.id, Math.max(600, Math.min(1500, Math.round((300 + e.d * 320) / 60) * 60)), ...(land.chains ? [e.chain ?? null] : [])]);

  // ---- The sea: who can land where ---------------------------------------------------------------------------------------------
  const segs = (poly) => poly.map((p, i) => [p, poly[(i + 1) % poly.length]]);
  const inWater = (w, p) => { let c = false; const o = w.poly; for (let i = 0, j = o.length - 2; i < o.length; j = i, i += 2) if ((o[i + 1] > p[1]) !== (o[j + 1] > p[1]) && p[0] < ((o[j] - o[i]) * (p[1] - o[i + 1])) / (o[j + 1] - o[i + 1]) + o[i]) c = !c; return c; };
  const touch = new Map();   // water -> lands on its shore
  for (const l of lands) for (const [[x0, y0], [x1, y1]] of segs(cells[l.n].poly)) {
    if (Math.hypot(x1 - x0, y1 - y0) < 0.3) continue;
    const mx = (x0 + x1) / 2, my = (y0 + y1) / 2, dx = mx - l.x, dy = my - l.y, dd = Math.hypot(dx, dy);
    for (const f of [0.35, 0.8]) { const w = waters.find((o) => inWater(o, [mx + (dx / dd) * f, my + (dy / dd) * f])); if (w) { touch.set(w.id, (touch.get(w.id) ?? new Set()).add(l)); break; } }
  }
  const shore = [...touch].map(([id, ls]) => [id, [...ls].filter((l) => land.LANDINGS.includes(l.n)).map((l) => l.id)]).sort((a, b) => a[0] - b[0]);
  for (const n of land.LANDINGS) if (![...touch.values()].some((s) => s.has(byN.get(n)))) problems.push('no water before ' + byN.get(n)?.name);
  // The rim: lands with nothing behind them, and the way that nothing lies.
  const rim = !land.chains ? [] : lands.flatMap((l) => {
    let ox = 0, oy = 0;
    for (const [[x0, y0], [x1, y1]] of segs(cells[l.n].poly)) {
      const mx = (x0 + x1) / 2, my = (y0 + y1) / 2, dx = mx - l.x, dy = my - l.y, dd = Math.hypot(dx, dy), len = Math.hypot(x1 - x0, y1 - y0);
      const out = [mx + (dx / dd) * 0.5, my + (dy / dd) * 0.5], w = waters.find((o) => inWater(o, out));
      if (len >= 0.5 && mx * dx + my * dy > 0 && (w ? w.kind === 4 : Math.hypot(...out) > FAR_RIM - 0.6)) { ox += (dx / dd) * len; oy += (dy / dd) * len; }
    }
    return ox || oy ? [[l.id, ((Math.round(Math.atan2(oy, ox) / (Math.PI / 4)) % 8) + 8) % 8]] : [];
  });
  const wet = new Set([...touch.values()].flatMap((s) => [...s].map((l) => l.n)));

  // ---- Digging, cutting, picking, fishing ----------------------------------------------------------------------------------------
  const digs = lands.flatMap((l) => {
    const h = hash(l.id), herb = land.herbs.includes(l.terrain) || h % 3 === 0, water = !wet.has(l.n) ? 'lake' : l.terrain === 'ice' ? 'ice' : 'sea';
    return [['mine', DIG.mine, null], [herb ? 'herbs' : 'forest', DIG[herb ? 'herbs' : 'forest'], null], ['water', DIG[water], water]].map(([kind, [nouns, text], w], i) => { freeId(`g_${kind}_${l.id}`); return [l.id, kind, freeName(`${strip(l.name)} ${nouns[(h >>> (i * 3)) % nouns.length]}`), text, w]; });
  });
  const homes = [{ ...PORT, size: 'city', makes: PORT.makes, needs: PORT.needs, land: byN.get(PORT.land)?.id },
    ...VILLAGES.map((v) => ({ id: 'v_' + byN.get(v.land)?.id, name: v.name, size: v.size, makes: v.makes, needs: v.needs, desc: v.desc, land: byN.get(v.land)?.id }))];
  for (const h of homes) { freeId(h.id); freeName(h.name); }
  if (problems.length) { console.error(problems.join('\n')); process.exit(1); }

  if (process.argv.includes('--check')) {
    for (const d of DISTRICTS) { console.log(d.name); for (const l of lands.filter((o) => o.part === d.id)) console.log('  ', l.n, l.level, l.name.padEnd(20), 'roads', roads.filter((r) => r.includes(l.id)).length, '| from the port', Math.round(dist.get(l.n)), '|', mons.filter((m) => m.zone === l.place).map((m) => `${m.name} ${m.level} ${m.tricks.map((t) => t.slice(0, 2)).join('')}`).join(', '), wet.has(l.n) ? '~' : ''); }
    if (land.chains) { console.log('chains', roads.filter((r) => r[3] != null).map((r) => `${byN.get(lands.find((l) => l.id === r[0]).n).name} - ${lands.find((l) => l.id === r[1]).name} (${r[3]})`).join(', ')); console.log('rim', rim.length, rim.map((r) => r.join(' ')).join(', ')); }
    console.log(lands.length, 'lands', mons.length, 'monsters', ITEMS.length, 'items', roads.length, 'roads', touch.size, 'waters', [...touch.keys()].filter((id) => waters.find((w) => w.id === id).kind === 1).length, 'of them were home waters');
    process.exit(0);
  }
  const rarity = (who) => (who === land.last || land.more?.includes(who) ? 'legendary' : who === who.toLowerCase() ? 'epic' : small.has(who) ? 'uncommon' : 'rare');
  return {
    lands, mons, roads, homes, rimRows: rows(rim), kinds: new Set(mons.filter((m) => m.tricks.length && m.kind === 'normal').map((m) => m.name)).size,
    spots: existsSync(land.spots) ? `insert into public.place_spots (key, region, dx, dy) values\n${readFileSync(land.spots, 'utf8').trim()}\non conflict (key) do nothing;` : '-- (no spots yet)',
    landRows: rows(lands.map((l) => [l.n, l.id, l.name, l.desc, l.level, l.x, l.y, l.terrain, l.part, l.place, l.placeName, l.placeDesc, l.boss])),
    monRows: rows(mons.map((m) => [m.id, m.zone, m.name, m.level, m.kind, ...ARCH[m.arch], m.dmg, JSON.stringify(RES[m.dmg]), m.flavor, RAGE[m.dmg], arr(m.traits), arr(m.moves), arr(m.tricks), m.kin, m.top ? land.last : m.part])),
    itemRows: rows(ITEMS.map(([who, name, slot, typ, seed, flavor]) => [land.region + slug(name), name, slot, typ, rarity(who), JSON.stringify(seed), flavor, who])),
    roadRows: rows(roads), waterRows: rows(shore.map(([id, s]) => [id, arr(s)])), digRows: rows(digs), homeRows: rows(homes.map((h) => [h.id, h.name, h.land, h.size, arr(h.makes), arr(h.needs), h.desc])),
  };
}

export const PATCH = `drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare d text := pg_get_functiondef(fn);
begin
  if position(b in d) > 0 then return; end if;
  if position(a in d) = 0 then raise exception 'patch: text not found in %: %', fn, a; end if;
  execute replace(d, a, b);
end $$;`;
