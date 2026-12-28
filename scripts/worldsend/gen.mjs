#!/usr/bin/env node
// Worldsend, the land for levels 91 to 100 (step 6, the last one, of the ships and the bigger map).
//
//   TEST_DB_URL=... npx tsx scripts/worldsend/gen.mjs > supabase/migrations/0296_worldsend.sql        (--check: what stands where, no SQL)
//
// fauna.mjs and items.mjs hold the names, written by hand; scripts/lib/farland.mjs works out who lives where, the roads, the chains and the landings; engine.sql has the rules of the chains and the
// two new tricks, galleon.sql the ship of a guild, leviathan.sql the beast of the Maw, body.sql turns the rows into the land. Run it on a database without the migration.
// Where the places stand inside their lands: npx tsx scripts/placegen.ts --shore --rows > scripts/worldsend/spots.txt, on a database with the migration, then this again.
// The Ukrainian at its end stays; that of a new land is a word list: `npm run l10n -- <number>`.
import { readFileSync } from 'node:fs';
import { farland, PATCH } from '../lib/farland.mjs';
import { CHAINS, DISTRICTS, FAMS, PORT, VILLAGES } from './fauna.mjs';
import { ITEMS } from './items.mjs';

const ALL = ['grip', 'blow', 'sweep', 'snuff', 'stare', 'chain', 'ledge'];
const DIG = {
  mine: [['Bare Seam', 'Chain Pit', 'Bolt Hole'], 'The ground is open here, and you can see how the world is fastened. That grey, warm stuff between the stones is Worldsteel. Take what is loose, and leave what is holding something. Bring a pickaxe.'],
  forest: [['Lastwood', 'Last Trees', 'Holdfast Wood'], 'Lastwood: small, crooked, and harder than anything, because it has had the wind in its face for nine thousand years. Bring a woodaxe.'],
  herbs: [['Last Roses', 'Rose Bank', 'Rose Hedge'], 'Last Roses grow here, right at the edge, where nobody picks them. Lie down flat, and reach over. Bring a sickle.'],
  sea: [['Tipping Water', 'Quick Water', 'Last Shallows'], 'The water is in a hurry here. What swims in it is strong, or it would not be here any more. Bring a fishing rod.'],
  ice: [['Ice Holes', 'Grey Ice', 'Rim Ice'], 'Holes in grey ice. Bring a fishing rod and warm gloves.'],
  lake: [['Tilted Pond', 'Crooked Pool', 'Leaning Tarn'], 'A pool that stands higher on one side than on the other. The fish are used to it. Bring a fishing rod.'],
};
const f = await farland({
  id: 'worldsend', region: 'we_', place: 'ep_', cap: 100, last: 'end', more: ['maw'], vermin: (l) => 78 + Math.ceil((l - 90) / 2.5),
  // A lord has its own tricks and what goes with them, three in all, four from level 97 on; the Last Titan has everything that a giant can do.
  lordTricks: (l, own, k) => (l === 100 ? ALL : [...new Set([...own, 'chain', 'ledge', ...['blow', 'grip', 'sweep'].map((_, i, a) => a[(i + k) % 3])])].slice(0, l >= 97 ? 4 : 3).sort((a, b) => ALL.indexOf(a) - ALL.indexOf(b))),
  FAMS, DISTRICTS, PORT: { ...PORT, makes: ['craft', 'sea', 'mine'], needs: ['farm', 'herbal', 'drink'] }, VILLAGES, ITEMS, DIG,
  KIN: { titan: 'folk', drake: 'beast', eater: 'beast', fall: 'beast', lost: 'undead', smith: 'folk', gale: 'spirit', root: 'plant', under: 'horror', bird: 'beast', house: 'spirit' },
  OWN_KIN: { 'Stone-Eater': 'stone', 'Drowned Bell-Ringer': 'undead', 'Cartographer of the Drop': 'folk', 'Weathercock King': 'spirit', 'Star from Below': 'spirit', 'Hollow Pillar': 'stone', 'Clinker Imp': 'spirit', 'Root Rat': 'beast', 'Gravel Tick': 'beast', 'Rust Mite': 'beast', 'Crack Louse': 'beast' },
  herbs: ['meadow', 'fen', 'wither', 'fog', 'cavern', 'coast'],
  chains: { max: 3, gaps: CHAINS },
  // A boat can be pulled up on the near side; on the far side there is no water to come from.
  LANDINGS: [0, 54, 61, 70, 79, 87, 95, 103, 111, 18, 1, 112, 123, 122, 128, 126, 9, 17],
  spots: new URL('./spots.txt', import.meta.url),
});
const read = (x) => readFileSync(new URL(x, import.meta.url), 'utf8').trim();
console.log(`-- v0.38.8 "Worldsend" (step 6, the last one, of the plan Arsen approved on 2026-12-23: "monsters up to 100 lvl, which can be defeated almost just in parties", "we can make our map much bigger", "your own ships, sea battles").
-- Written by scripts/worldsend/gen.mjs from engine.sql, galleon.sql, leviathan.sql, body.sql, fauna.mjs and items.mjs; do not edit by hand. Re-runnable.
--
-- ${f.lands.length} lands in ${DISTRICTS.length} pieces, ${f.mons.filter((m) => m.tricks.length).length} giants of ${f.kinds} kinds and ${f.lands.length} lords, one harbour, ${f.roads.filter((r) => r[3] != null).length} chains, the Galleon of a guild and the Leviathan. Rules in docs/DEVELOPMENT.md "Worldsend".

${PATCH}

${read('./engine.sql')}

${read('./galleon.sql')}

${read('./leviathan.sql')}

create temp table tv_we_land (n int, id text primary key, name text, description text, lvl int, x numeric, y numeric, terrain text, part text, place text, place_name text, place_desc text, boss text) on commit drop;
create temp table tv_we_mon (id text primary key, zone text, name text, lvl int, kind text, hpf numeric, atkf numeric, dmg text, resist jsonb, flavor text, rage text, traits text[], moves text[], tricks text[], kin text, part text) on commit drop;
create temp table tv_we_item (id text primary key, name text, slot text, typ text, rarity text, seed jsonb, flavor text, kind text) on commit drop;
create temp table tv_we_road (a text, b text, seconds int, chain int) on commit drop;
create temp table tv_we_rim (id text primary key, rim int) on commit drop;
create temp table tv_we_water (id int primary key, shore text[]) on commit drop;
create temp table tv_we_dig (land text, kind text, name text, description text, water text) on commit drop;
create temp table tv_we_home (id text primary key, name text, region text, size text, makes text[], needs text[], description text) on commit drop;

insert into tv_we_land values
${f.landRows};
insert into tv_we_mon values
${f.monRows};
insert into tv_we_item values
${f.itemRows};
insert into tv_we_road values
${f.roadRows};
insert into tv_we_rim values
${f.rimRows};
insert into tv_we_water values
${f.waterRows};
insert into tv_we_dig values
${f.digRows};
insert into tv_we_home values
${f.homeRows};

${read('./body.sql').replace('-- @placegen', () => `-- Where everything stands inside its land (from scripts/placegen.ts)\n${f.spots}`)}`);
