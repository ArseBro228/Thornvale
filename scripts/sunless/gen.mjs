#!/usr/bin/env node
// The Sunless Coast, the land for levels 81 to 90 (step 5 of the ships and the bigger map).
//
//   TEST_DB_URL=... npx tsx scripts/sunless/gen.mjs > supabase/migrations/0294_sunless_coast.sql        (--check: what stands where, no SQL)
//
// fauna.mjs and items.mjs hold the names, written by hand; scripts/lib/farland.mjs works out who lives where, the roads and the landings; engine.sql has the rules of the lamps and the two
// new tricks, body.sql turns the rows into the land. Run it on a database without the migration.
// Where the places stand inside their lands: npx tsx scripts/placegen.ts --shore --rows > scripts/sunless/spots.txt, on a database with the migration, then this again.
// The Ukrainian at its end stays; that of a new land is a word list: `npm run l10n -- <number>`.
import { readFileSync } from 'node:fs';
import { farland, PATCH } from '../lib/farland.mjs';
import { DISTRICTS, FAMS, PORT, VILLAGES } from './fauna.mjs';
import { ITEMS } from './items.mjs';

const ALL = ['grip', 'blow', 'sweep', 'snuff', 'stare'];
const DIG = {
  mine: [['Dark Vein', 'Black Shaft', 'Gloom Cut'], 'A shaft with a black shine in its walls. That is Gloomsilver: hold up the lamp, and the vein is where the light is missing. Sometimes an Eclipse Stone lies in it. Bring a pickaxe.'],
  forest: [['Lanternwood', 'Glowing Wood', 'Amber Grove'], 'Lanternwood: old trees with light in their grain, gold and slow, like honey. They grew here before it was dark. Bring a woodaxe.'],
  herbs: [['Nightlilies', 'Pale Beds', 'Lily Field'], 'Nightlilies, white and wide open. They shut when you hold a light to them, so pick them by feel. Bring a sickle.'],
  sea: [['Black Surf', 'Dark Shallows', 'Night Shore'], 'Black water on black stones. What swims here has never seen a hook, or anything else. Bring a fishing rod.'],
  ice: [['Ice Holes', 'Black Ice', 'Dark Holes'], 'Holes in black ice. Bring a fishing rod and warm gloves.'],
  lake: [['Black Pool', 'Blind Pool', 'Ink Pool'], 'A pool without a reflection. The fish in it have no eyes and very good manners. Bring a fishing rod.'],
};
const f = await farland({
  id: 'sunless', region: 'sl_', place: 'sp_', cap: 90, last: 'sun', vermin: (l) => 74 + Math.ceil((l - 80) / 2.5),
  // A lord has its own tricks and what goes with them, three in all, four from level 87 on; She Who Ate the Sun has everything.
  lordTricks: (l, own, k) => (l === 90 ? ALL : [...new Set([...own, 'snuff', 'stare', ...['blow', 'grip', 'sweep'].map((_, i, a) => a[(i + k) % 3])])].slice(0, l >= 87 ? 4 : 3).sort((a, b) => ALL.indexOf(a) - ALL.indexOf(b))),
  FAMS, DISTRICTS, PORT: { ...PORT, makes: ['sea', 'fuel', 'craft'], needs: ['farm', 'timber', 'drink'] }, VILLAGES, ITEMS, DIG,
  KIN: { moth: 'beast', weaver: 'beast', crow: 'beast', unlit: 'undead', wick: 'spirit', lure: 'beast', star: 'stone', bloom: 'plant', owl: 'beast', miner: 'stone', sunsick: 'folk' },
  OWN_KIN: { 'Chandler of Small Hours': 'folk', 'Wax Bride': 'undead', 'Constellation Hunter': 'spirit', 'Night-Sky Bear': 'spirit', 'Comet Hag': 'folk', 'Stray Spark': 'spirit', 'Pale Gardener': 'folk', 'Lightless Digger': 'folk', 'Shaft Louse': 'beast', 'Blind Bailiff': 'folk',
    'Burnt Shadow': 'spirit', 'Noon-Eater': 'horror', 'Daybreak Bull': 'beast', 'Cinder Gnat': 'beast' },
  herbs: ['fungal', 'fen', 'meadow', 'wither', 'fog', 'cavern'],
  // A boat can be pulled up in the bay, on the horns and in a few places of the outer shore.
  LANDINGS: [0, 25, 26, 5, 6, 1, 9, 2, 8, 32, 47, 64, 78, 79, 91, 92, 93],
  spots: new URL('./spots.txt', import.meta.url),
});
const read = (x) => readFileSync(new URL(x, import.meta.url), 'utf8').trim();
console.log(`-- v0.38.6 "The Sunless Coast" (step 5 of the plan Arsen approved on 2026-12-23: "monsters up to 100 lvl, which can be defeated almost just in parties", "we can make our map much bigger").
-- Written by scripts/sunless/gen.mjs from engine.sql, body.sql, fauna.mjs and items.mjs; do not edit by hand. Re-runnable.
--
-- ${f.lands.length} lands without a sun, ${f.mons.filter((m) => m.tricks.length).length} giants of ${f.kinds} kinds and ${f.lands.length} lords, one harbour, a lamp in every land, and the Frigate. Rules in docs/DEVELOPMENT.md "The Sunless Coast".

${PATCH}

${read('./engine.sql')}

create temp table tv_sl_land (n int, id text primary key, name text, description text, lvl int, x numeric, y numeric, terrain text, part text, place text, place_name text, place_desc text, boss text) on commit drop;
create temp table tv_sl_mon (id text primary key, zone text, name text, lvl int, kind text, hpf numeric, atkf numeric, dmg text, resist jsonb, flavor text, rage text, traits text[], moves text[], tricks text[], kin text, part text) on commit drop;
create temp table tv_sl_item (id text primary key, name text, slot text, typ text, rarity text, seed jsonb, flavor text, kind text) on commit drop;
create temp table tv_sl_road (a text, b text, seconds int) on commit drop;
create temp table tv_sl_water (id int primary key, shore text[]) on commit drop;
create temp table tv_sl_dig (land text, kind text, name text, description text, water text) on commit drop;
create temp table tv_sl_home (id text primary key, name text, region text, size text, makes text[], needs text[], description text) on commit drop;

insert into tv_sl_land values
${f.landRows};
insert into tv_sl_mon values
${f.monRows};
insert into tv_sl_item values
${f.itemRows};
insert into tv_sl_road values
${f.roadRows};
insert into tv_sl_water values
${f.waterRows};
insert into tv_sl_dig values
${f.digRows};
insert into tv_sl_home values
${f.homeRows};

${read('./body.sql').replace('-- @placegen', () => `-- Where everything stands inside its land (from scripts/placegen.ts)\n${f.spots}`)}`);
