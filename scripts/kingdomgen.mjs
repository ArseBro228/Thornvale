// Generates supabase/migrations/0140_kingdom_map.sql (v0.20.3, world overhaul stage 5): the round world.
//
//   node scripts/kingdomgen.mjs > supabase/migrations/0140_kingdom_map.sql
//   node scripts/kingdomgen.mjs --check      (prints the layout, close pairs and roads per land)
//   node scripts/kingdomgen.mjs --svg > /tmp/map.svg
//
// The world is a disc. Its middle is neutral: the Heartstone Crater (beyond_throne, still sealed) with the
// Free City of Ashcross and its two towns around it. Around that, seven wedges: six kingdoms and the
// Thornwild (no kingdom yet). Each kingdom has a capital and two towns. Every existing land keeps its id,
// monsters, ruler and owner; it only moves into the wedge that fits its landscape. Hearthmoor and its four
// low provinces become Hearthmoor Isle in a bay on the south coast, reached by ship from every capital.
//
// Coordinates: x east, y south (as on the screen), in map steps. Bearings are compass degrees (0 = north).

const R_WORLD = 20; // radius of the disc
const MIN_D = 1.95; // lands closer than this are pushed apart

// Wedge centres (compass bearings). 360 / 7 = 51.43 degrees each.
const W = 360 / 7;
const WEDGE = { kaldmark: 0, duskmere: W, sunreach: 2 * W, varnholt: 3 * W, thornwild: 4 * W, sylvarran: 5 * W, valdremar: 6 * W };

const pol = (bearing, r) => {
  const a = (bearing * Math.PI) / 180;
  return [+(r * Math.sin(a)).toFixed(2), +(-r * Math.cos(a)).toFixed(2)];
};
const bearingOf = ([x, y]) => ((Math.atan2(x, -y) * 180) / Math.PI + 360) % 360;
const angDiff = (a, b) => ((a - b + 540) % 360) - 180;

// ---- Cities ----------------------------------------------------------------------------------------------
// [zone id, name, side, bearing offset from the wedge centre, radius, capital?, description]
const CITIES = [
  ['skarnhold', 'Skarnhold', 'kaldmark', 0, 12.2, true, 'The jarl-hall of Kaldmark, cut into the side of a frozen mountain. Its gates are whale ribs and its fires never go out.'],
  ['rimeholt', 'Rimeholt', 'kaldmark', -15, 9.6, false, 'A walled market town on the ice road, where furs are traded for southern grain.'],
  ['gallowsund', 'Gallowsund', 'kaldmark', 14, 15.6, false, 'A fjord town of longhouses and drying racks. Oathbreakers hang from the old gallows rock.'],
  ['saltgrave', 'Saltgrave', 'duskmere', 0, 12.4, true, 'Duskmere\'s capital, built on the hulls of sunken ships. Its lanterns burn green, and the dead are buried at sea.'],
  ['wreckhollow', 'Wreckhollow', 'duskmere', -14, 15.4, false, 'A cove town of salvagers. Everything here was once on a ship, including most of the people.'],
  ['pale_harbour', 'Pale Harbour', 'duskmere', 15, 9.8, false, 'A quiet harbour wrapped in sea fog, where the bells ring for ships that never arrive.'],
  ['aurelis', 'Aurelis', 'sunreach', 0, 12.2, true, 'The golden city of the Sunreach Dominion: white walls, bright banners and a market that never closes.'],
  ['saltreach', 'Saltreach', 'sunreach', 15, 15.6, false, 'A port of salt traders on the eastern sea. Every second house is a counting house.'],
  ['glasswater_town', 'Glasswater', 'sunreach', -14, 9.6, false, 'A town around a still lake that reflects the sky so well that birds fly into it.'],
  ['emberdeep', 'Emberdeep', 'varnholt', 0, 12.0, true, 'Varnholt\'s forge-capital, half under the mountain. The hammers ring day and night.'],
  ['cinderfall', 'Cinderfall', 'varnholt', -15, 15.0, false, 'A mining town under an ash cloud. Its smelters light the sky red.'],
  ['grimgate', 'Grimgate', 'varnholt', 13, 9.4, false, 'The iron gate of the Stonekin holds, guarding the deep roads.'],
  ['lirethal', 'Lirethal', 'sylvarran', 0, 12.2, true, 'The Covenant\'s capital, grown rather than built: halls of living wood under a canopy of silver leaves.'],
  ['mossgrave', 'Mossgrave', 'sylvarran', 15, 15.4, false, 'A hamlet among moss-covered barrows. The Sylvan keep their dead here, and listen to them.'],
  ['fenhollow', 'Fenhollow', 'sylvarran', -14, 9.8, false, 'Stilt houses over the fen, joined by rope bridges and old songs.'],
  ['crownwatch', 'Crownwatch', 'valdremar', 0, 12.2, true, 'The royal seat of Valdremar: a hill fortress of grey stone where the old crown is kept under guard.'],
  ['oathford', 'Oathford', 'valdremar', -15, 15.6, false, 'A river town where knights swear their oaths on the old ford stones.'],
  ['greymantle', 'Greymantle', 'valdremar', 14, 9.6, false, 'A cloister town of grey-cloaked monks and hospitallers, and the best healers in the north.'],
  ['ashcross', 'Ashcross', 'ashcross', 180, 3.0, true, 'The Free City at the heart of the world, built where four old roads cross on the rim of the Heartstone Crater. It bows to no crown.'],
  ['waystone', 'Waystone', 'ashcross', 60, 4.6, false, 'A free town around a standing stone that points the way to every kingdom.'],
  ['lastlight', 'Lastlight', 'ashcross', 300, 4.6, false, 'The last lit town before the crater fog. Its lamps are kept burning by an old oath.'],
];
const cityRegion = (z) => `${z}_land`;

// ---- Where the existing lands go ---------------------------------------------------------------------------
// Groups (a main land and its provinces) go to a wedge at a band radius and a bearing offset.
const GROUPS = {
  rimefang_reach: ['kaldmark', 14.6, -10],
  stormcrag_peaks: ['kaldmark', 8.2, 6],
  frozen_crown: ['kaldmark', 17.6, 6],
  saltreach_coast: ['duskmere', 14.4, 6],
  blightmarsh: ['duskmere', 8.4, -6],
  sunscour_barrens: ['sunreach', 13.6, 8],
  crystal_wastes: ['sunreach', 8.2, -4],
  glass_sea: ['sunreach', 17.8, -8],
  emberfall_caldera: ['varnholt', 14.2, 10],
  ashen_marches: ['varnholt', 16.8, -10],
  hollow_deep: ['varnholt', 8.4, -4],
  ember_deeps: ['varnholt', 18.0, 8],
  withered_reach: ['thornwild', 12.0, 6],
  gloomwood: ['sylvarran', 13.2, -6],
  lisle_fens: ['sylvarran', 16.4, 12],
  thornspire_heights: ['valdremar', 13.2, 6],
};
// Single lands placed by hand.
const FIXED = {
  beyond_throne: [0, 0],
  southern_pass: pol(WEDGE.thornwild + 14, 18.4),
  southwatch_keep: pol(WEDGE.valdremar - 12, 9.0),
};
// Hearthmoor Isle, in a bay on the south coast.
const ISLE_C = [0, 16.6];
const ISLE = {
  hearthmoor_vale: [0, 16.6],
  hollin_farm: [-1.75, 16.0],
  quarry_road: [1.75, 16.0],
  millbrook: [-1.0, 18.25],
  eastmarch: [1.0, 18.25],
};
const BAY_R = 4.0; // no mainland land within this of the isle centre

// ---- Read the current lands from the database dump passed on stdin? No: list them here. ------------------
// id -> [parent, level]. Taken from the live table (v0.20.2); new lands come in stage 5b.
const LANDS = {
  southern_pass: [null, 1], hearthmoor_vale: [null, 1], hollin_farm: ['hearthmoor_vale', 2], millbrook: ['hearthmoor_vale', 3],
  quarry_road: ['hearthmoor_vale', 4], gloomwood: [null, 5], mossdeep: ['gloomwood', 6], eastmarch: ['hearthmoor_vale', 6],
  webhollow: ['gloomwood', 6], rotmire: ['gloomwood', 8], lanternglade: ['gloomwood', 8], lisle_fens: [null, 8],
  blackwater: ['lisle_fens', 9], deepshade: ['gloomwood', 10], sedgemoor: ['lisle_fens', 10], saltreach_coast: [null, 10],
  gull_isles: ['saltreach_coast', 11], frogmire: ['lisle_fens', 11], seal_rocks: ['saltreach_coast', 11],
  lantern_point: ['saltreach_coast', 12], thornspire_heights: [null, 13], drowned_bay: ['saltreach_coast', 13],
  briar_downs: ['thornspire_heights', 14], hedgekeep: ['thornspire_heights', 14], emberfall_caldera: [null, 15],
  witchwood: ['gloomwood', 15], cinder_plain: ['emberfall_caldera', 16], smugglers_cove: ['saltreach_coast', 16],
  sulphur_springs: ['emberfall_caldera', 16], stag_ridge: ['thornspire_heights', 16], ashfall_ridge: ['emberfall_caldera', 17],
  sunscour_barrens: [null, 18], obsidian_flats: ['emberfall_caldera', 18], southwatch_keep: ['hearthmoor_vale', 18],
  bone_wadi: ['sunscour_barrens', 19], mirage_oasis: ['sunscour_barrens', 19], salt_pans: ['sunscour_barrens', 19],
  ashen_marches: [null, 20], caravan_rest: ['sunscour_barrens', 20], scorpion_flats: ['sunscour_barrens', 21],
  cinder_fields: ['ashen_marches', 21], khans_road: ['ashen_marches', 22], rimefang_reach: [null, 22],
  snowveil: ['rimefang_reach', 23], frostwolf_pass: ['rimefang_reach', 23], warbanner_hill: ['ashen_marches', 23],
  burned_steppe: ['ashen_marches', 24], iceworm_holes: ['rimefang_reach', 25], hoarfrost_fjord: ['rimefang_reach', 25],
  hollow_deep: [null, 26], deepdelve: ['hollow_deep', 27], glowworm_grotto: ['hollow_deep', 27], dwarfgate: ['hollow_deep', 28],
  withered_reach: [null, 29], stormcrag_peaks: [null, 30], ghostfen: ['withered_reach', 30], gallows_moor: ['withered_reach', 30],
  ruined_abbey: ['withered_reach', 31], gale_pass: ['stormcrag_peaks', 31], black_orchard: ['withered_reach', 32],
  skyreach: ['stormcrag_peaks', 32], raven_eyrie: ['stormcrag_peaks', 33], blightmarsh: [null, 33], thunder_crag: ['stormcrag_peaks', 33],
  crystal_wastes: [null, 34], rotting_lake: ['blightmarsh', 34], geode_hollow: ['crystal_wastes', 35], maggot_mounds: ['blightmarsh', 35],
  glass_sea: [null, 35], sporefall: ['blightmarsh', 35], prism_fields: ['crystal_wastes', 35], sunken_oasis: ['glass_sea', 36],
  frozen_crown: [null, 36], mirror_dunes: ['glass_sea', 36], resonant_vale: ['crystal_wastes', 36], shardmere: ['crystal_wastes', 37],
  sandglass_city: ['glass_sea', 37], ember_deeps: [null, 37], frostfang_peaks: ['frozen_crown', 37], wyrmscar: ['ember_deeps', 38],
  rimeheart: ['frozen_crown', 38], glacier_maw: ['frozen_crown', 38], ashen_cauldron: ['ember_deeps', 38], molten_falls: ['ember_deeps', 39],
  beyond_throne: [null, 40],
};
const SEALED = new Set(['southern_pass', 'beyond_throne']);
const groupOf = (id) => (GROUPS[id] ? id : LANDS[id]?.[0] && GROUPS[LANDS[id][0]] ? LANDS[id][0] : null);

// ---- Seas: the three old open-sea cells plus the Hearth Sound around the isle --------------------------------
const SEAS = {};
{
  const ring = [];
  for (let k = 0; k < 14; k++) {
    const a = (k / 14) * 360;
    const p = [ISLE_C[0] + 3.7 * Math.sin((a * Math.PI) / 180), ISLE_C[1] - 3.7 * Math.cos((a * Math.PI) / 180)];
    if (Math.hypot(...p) < R_WORLD - 0.3) ring.push(p);
  }
  const ids = ['open_sea_1', 'open_sea_2', 'open_sea_3'];
  ring.forEach((p, i) => (SEAS[ids[i] ?? `hearth_sound_${i - 2}`] = p.map((v) => +v.toFixed(2))));
}

// ---- Place the grouped lands ------------------------------------------------------------------------------
const P = {};
const fixed = new Set();
for (const [z, , side, off, r] of CITIES) {
  P[cityRegion(z)] = side === 'ashcross' ? pol(off, r) : pol(WEDGE[side] + off, r);
  fixed.add(cityRegion(z));
}
for (const [id, p] of Object.entries({ ...FIXED, ...ISLE, ...SEAS })) { P[id] = p; fixed.add(id); }

const sideOfLand = {};
for (const id of Object.keys(LANDS)) {
  if (P[id]) continue;
  const g = groupOf(id);
  if (!g) throw new Error('no group for ' + id);
  const [side, band, off] = GROUPS[g];
  sideOfLand[id] = side;
  const members = Object.keys(LANDS).filter((x) => groupOf(x) === g);
  const k = members.indexOf(id), n = members.length;
  // Spread the group in a small cluster around its centre.
  const ang = WEDGE[side] + off + (n > 1 ? (k - (n - 1) / 2) * (7.5 * 12 / band) : 0);
  const rr = band + (k % 2 ? 1.0 : -0.6);
  P[id] = pol(ang, rr);
}
// Relax: push apart, keep in wedge, ring and out of the bay.
const movers = Object.keys(P).filter((id) => !fixed.has(id));
const all = Object.keys(P);
for (let it = 0; it < 900; it++) {
  for (const a of movers) {
    let [x, y] = P[a];
    for (const b of all) {
      if (a === b) continue;
      const dx = x - P[b][0], dy = y - P[b][1], d = Math.hypot(dx, dy) || 0.01;
      if (d < MIN_D) { const f = (MIN_D - d) * (fixed.has(b) ? 0.6 : 0.3); x += (dx / d) * f; y += (dy / d) * f; }
    }
    // Keep inside the wedge (with a margin) and the ring.
    const side = sideOfLand[a], c = WEDGE[side];
    let br = bearingOf([x, y]), r = Math.hypot(x, y);
    const lim = W / 2 - 3.2;
    const dd = angDiff(br, c);
    if (Math.abs(dd) > lim) br = c + Math.sign(dd) * lim;
    r = Math.max(6.4, Math.min(R_WORLD - 1.4, r));
    [x, y] = pol(br, r);
    const db = Math.hypot(x - ISLE_C[0], y - ISLE_C[1]);
    if (db < BAY_R + 1.2) { x = ISLE_C[0] + ((x - ISLE_C[0]) / db) * (BAY_R + 1.2); y = ISLE_C[1] + ((y - ISLE_C[1]) / db) * (BAY_R + 1.2); }
    P[a] = [x, y];
  }
}
for (const id of movers) P[id] = P[id].map((v) => +v.toFixed(2));

// Side of each land: the wedge it lies in, neutral near the middle, none for the isle and the sea.
const SIDE = {};
for (const id of all) {
  if (SEAS[id] || ISLE[id]) continue;
  const city = CITIES.find(([z]) => cityRegion(z) === id);
  if (city) { SIDE[id] = city[2]; continue; }
  const r = Math.hypot(...P[id]);
  if (r < 5.6) { SIDE[id] = 'ashcross'; continue; }
  const br = bearingOf(P[id]);
  const side = Object.entries(WEDGE).sort((a, b) => Math.abs(angDiff(br, a[1])) - Math.abs(angDiff(br, b[1])))[0][0];
  SIDE[id] = side === 'thornwild' ? null : side;
}

// ---- Voronoi cells inside the disc, and roads across shared borders -----------------------------------------
function clip(poly, m, n) {
  const sd = (p) => (p[0] - m[0]) * n[0] + (p[1] - m[1]) * n[1];
  const out = [];
  for (let i = 0; i < poly.length; i++) {
    const a = poly[i], b = poly[(i + 1) % poly.length];
    const sa = sd(a), sb = sd(b);
    if (sa <= 0) out.push(a);
    if ((sa < 0 && sb > 0) || (sa > 0 && sb < 0)) { const t = sa / (sa - sb); out.push([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]); }
  }
  return out;
}
const disc = Array.from({ length: 72 }, (_, k) => pol(k * 5, R_WORLD));
const cell = {};
for (const i of all) {
  let poly = disc;
  for (const j of all) if (i !== j) poly = clip(poly, [(P[i][0] + P[j][0]) / 2, (P[i][1] + P[j][1]) / 2], [P[j][0] - P[i][0], P[j][1] - P[i][1]]);
  cell[i] = poly;
}
function sharedBorder(i, j) {
  const m = [(P[i][0] + P[j][0]) / 2, (P[i][1] + P[j][1]) / 2], n = [P[j][0] - P[i][0], P[j][1] - P[i][1]];
  const nl = Math.hypot(...n);
  const on = (p) => Math.abs(((p[0] - m[0]) * n[0] + (p[1] - m[1]) * n[1]) / nl) < 1e-6;
  let len = 0;
  const poly = cell[i];
  for (let k = 0; k < poly.length; k++) {
    const a = poly[k], b = poly[(k + 1) % poly.length];
    if (on(a) && on(b)) len += Math.hypot(b[0] - a[0], b[1] - a[1]);
  }
  return len;
}
const LVL = (id) => LANDS[id]?.[1] ?? 1;
const land = all.filter((id) => !SEAS[id] && !SEALED.has(id));
const roads = [];
for (let x = 0; x < land.length; x++)
  for (let y = x + 1; y < land.length; y++) {
    const a = land[x], b = land[y];
    if (!!ISLE[a] !== !!ISLE[b]) continue; // the isle is reached by ship only
    if (sharedBorder(a, b) < 0.5) continue;
    const d = Math.hypot(P[a][0] - P[b][0], P[a][1] - P[b][1]);
    // 30 to 60 minutes like before: longer for longer roads and for dangerous lands.
    const secs = Math.max(1800, Math.min(3600, Math.round((1100 + d * 380 + 18 * Math.max(LVL(a), LVL(b))) / 60) * 60));
    roads.push([a, b, secs, 'road']);
  }
// Ships from Hearthmoor to every capital, 40 minutes.
for (const [z, , , , , cap] of CITIES) if (cap) roads.push(['hearthmoor_vale', cityRegion(z), 2400, 'ship']);
{
  const seen = new Set(['hearthmoor_vale']), st = ['hearthmoor_vale'];
  while (st.length) { const c = st.pop(); for (const [a, b] of roads) { const o = a === c ? b : b === c ? a : null; if (o && !seen.has(o)) { seen.add(o); st.push(o); } } }
  const lost = land.filter((i) => !seen.has(i));
  if (lost.length) throw new Error('unreachable: ' + lost.join(', '));
}

// ---- Output ------------------------------------------------------------------------------------------------
const q = (s) => (s == null ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
if (process.argv.includes('--check')) {
  for (let x = 0; x < all.length; x++)
    for (let y = x + 1; y < all.length; y++) {
      const d = Math.hypot(P[all[x]][0] - P[all[y]][0], P[all[x]][1] - P[all[y]][1]);
      if (d < 1.6) console.log('close', all[x], all[y], d.toFixed(2));
    }
  console.log(roads.length, 'roads');
  for (const i of land) console.log(i.padEnd(22), String(LVL(i)).padStart(2), (SIDE[i] ?? '-').padEnd(10), P[i].join(','), roads.filter((r) => r[0] === i || r[1] === i).length);
  process.exit(0);
}
if (process.argv.includes('--svg')) {
  const S = 20, col = { kaldmark: '#7fb2d9', duskmere: '#5f8f86', sunreach: '#e0b24a', varnholt: '#d9733f', sylvarran: '#6fae5f', valdremar: '#b0485a', ashcross: '#a89f91' };
  let s = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${-R_WORLD * S - 10} ${-R_WORLD * S - 10} ${2 * R_WORLD * S + 20} ${2 * R_WORLD * S + 20}" width="1000" height="1000" style="background:#222">`;
  for (const i of all) s += `<polygon points="${cell[i].map((p) => p.map((v) => (v * S).toFixed(1)).join(',')).join(' ')}" fill="${SEAS[i] ? '#2a4a66' : SIDE[i] ? col[SIDE[i]] : ISLE[i] ? '#c9c07a' : '#555'}" fill-opacity="0.55" stroke="#111"/>`;
  for (const [a, b, , k] of roads) s += `<line x1="${P[a][0] * S}" y1="${P[a][1] * S}" x2="${P[b][0] * S}" y2="${P[b][1] * S}" stroke="${k === 'ship' ? '#6cf' : '#000'}" stroke-dasharray="${k === 'ship' ? '6 4' : ''}" stroke-width="1.5"/>`;
  for (const i of all) s += SEAS[i] ? '' : `<text x="${P[i][0] * S}" y="${P[i][1] * S}" font-size="9" fill="#fff" text-anchor="middle">${i.replace(/_land$/, '').slice(0, 14)} ${LVL(i)}</text>`;
  console.log(s + '</svg>');
  process.exit(0);
}

const sideRow = (s) => s;
console.log(`-- v0.20.3: the round world (world overhaul, stage 5). Generated by scripts/kingdomgen.mjs; do not edit by hand.
--
-- The world becomes a disc. In the middle: the Heartstone Crater (still sealed) and the Free City of Ashcross
-- with its towns Waystone and Lastlight. Around it, six kingdoms and the Thornwild, each a wedge from the
-- neutral middle to the coast. Every kingdom gets a capital and two towns: full cities with the same
-- services as Hearthmoor (without Hearthmoor's own quest givers). Every land keeps its id, monsters, ruler
-- and owner and moves into the wedge that fits its landscape. Hearthmoor and its four low provinces become
-- Hearthmoor Isle in a bay on the south coast; ships sail from Hearthmoor to every capital.
-- regions.side says which kingdom a land lies in (null: the Thornwild, the isle, the sea).
-- region_roads.kind: 'road' or 'ship'. Roads are rebuilt between lands that share a border; a hero who is
-- already on a journey keeps going. Re-runnable.

alter table public.regions add column if not exists side text references public.sides(id);
alter table public.region_roads add column if not exists kind text not null default 'road';
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'region_roads_kind_check') then
    alter table public.region_roads add constraint region_roads_kind_check check (kind in ('road', 'ship'));
  end if;
end $$;

-- ---------------------------------------------------------------- the cities
insert into public.regions (id, name, description, min_level, x, y, entry, open, sort, terrain, owner_kind, owner_name, owner_ref,
                            owner_note, owner_color, contestable, ruler_kind, ruler_name, ruler_ref, ruler_note, ruler_color, side)
select v.id, v.name, v.description, 1, v.x, v.y, null, true, v.sort, v.terrain, 'faction', s.name, s.id,
       case when v.cap then 'The seat of ' || s.name || '.' else 'A town of ' || s.name || '.' end, s.color, false,
       'faction', s.name, s.id, null, s.color, s.id
  from (values
${CITIES.map(([z, name, side, , , cap, desc], i) => `    (${q(cityRegion(z))}, ${q(name)}, ${q(desc)}, ${P[cityRegion(z)][0]}, ${P[cityRegion(z)][1]}, ${q(z)}, ${q(side)}, ${cap}, ${200 + i}, ${q(CITY_TERRAIN(side))})`).join(',\n')}
  ) as v(id, name, description, x, y, zone, side, cap, sort, terrain)
  join public.sides s on s.id = v.side
on conflict (id) do update set name = excluded.name, description = excluded.description, x = excluded.x, y = excluded.y,
  terrain = excluded.terrain, side = excluded.side;

insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region)
values
${CITIES.map(([z, name, , , , , desc], i) => `  (${q(z)}, ${q(name)}, ${q(desc)}, 1, 10, ${900 + i}, true, ${q(cityRegion(z))})`).join(',\n')}
on conflict (id) do update set name = excluded.name, description = excluded.description, city = true, region = excluded.region;
update public.regions r set entry = z.id from public.zones z where z.city and z.region = r.id and r.id like '%\\_land' and r.entry is null;

-- Every new city gets Hearthmoor's services: the gate, shops, auction house, Junk Dealer, apothecary,
-- Enhancement Center, workshops and Herb Garden bench, tavern, guild hall, stables, the class trainers and the
-- Profession Masters. Hearthmoor's own quest givers stay at home.
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select c.zone || substr(s.id, 3), c.zone, s.name,
       case when s.id = 'hm_herbs' then 'craft' else s.kind end,
       case when s.id = 'hm_herbs' then 'herbalist' else s.npc end,
       s.area, s.x, s.y,
       case when s.id = 'hm_herbs' then 'The town''s herb garden and its alchemy bench: salves, draughts, potions, oils and flasks.' else s.blurb end,
       s.sort, s.station
  from public.city_spots s
  cross join (values ${CITIES.map(([z]) => `(${q(z)})`).join(', ')}) as c(zone)
 where s.city = 'hearthmoor' and (s.kind <> 'quests' or s.id = 'hm_herbs')
on conflict (id) do nothing;

-- ---------------------------------------------------------------- the seas
insert into public.regions (id, name, description, min_level, x, y, open, water, sort, terrain, owner_kind)
values
${Object.keys(SEAS).filter((id) => id.startsWith('hearth_sound')).map((id, i) => `  (${q(id)}, 'The Hearth Sound', 'Grey water between Hearthmoor Isle and the mainland. Ships cross it; nothing else should.', 40, ${SEAS[id][0]}, ${SEAS[id][1]}, false, true, ${300 + i}, 'coast', 'none')`).join(',\n')}
on conflict (id) do update set x = excluded.x, y = excluded.y;
update public.regions set name = 'The Hearth Sound', description = 'Grey water between Hearthmoor Isle and the mainland. Ships cross it; nothing else should.'
 where id like 'open_sea_%';

-- ---------------------------------------------------------------- every land moves
update public.regions r set x = v.x, y = v.y, side = v.side
  from (values
${all.filter((id) => !CITIES.some(([z]) => cityRegion(z) === id)).map((id) => `    (${q(id)}, ${P[id][0]}, ${P[id][1]}, ${q(SIDE[id] ?? null)})`).join(',\n')}
  ) as v(id, x, y, side)
 where r.id = v.id;
update public.regions set name = 'Hearthmoor Isle',
       description = 'A green island off the south coast, ringed by the Hearth Sound. Hearthmoor stands on it behind its old walls; from its harbour the ships sail to every kingdom.'
 where id = 'hearthmoor_vale';

-- ---------------------------------------------------------------- roads and ships
delete from public.region_roads;
insert into public.region_roads (a, b, seconds, kind) values
${roads.map(([a, b, s, k]) => `(${q(a)}, ${q(b)}, ${s}, ${q(k)})`).join(',\n')};
`);

function CITY_TERRAIN(side) {
  return { kaldmark: 'ice', duskmere: 'coast', sunreach: 'desert', varnholt: 'volcano', sylvarran: 'fen', valdremar: 'highland', ashcross: 'ash' }[side];
}
