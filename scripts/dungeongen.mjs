#!/usr/bin/env node
// v0.22.10: dungeons scattered over the world, each a stair of floors going down.
//
//   TEST_DB_URL=postgres://postgres:postgres@127.0.0.1:54329/postgres node scripts/dungeongen.mjs <migration file>
//
// Rewrites the data block of the dungeons migration (between "-- @@data start" and "-- @@data end"); the
// rest of that file is written by hand. Reads the lands from a database that has every migration before
// it (KEEP_DB=1 npm run test:db leaves one running). This script only decides WHERE the dungeons are and
// what everything in them is called. Monsters, their strength and the loot are worked out by the migration
// itself from the monsters that already live at each floor's level, so a later rebalance of the world is
// easy to follow. Re-running the script gives the same file (choices hash on the ids).
import pg from 'pg';
import { readFileSync, writeFileSync } from 'node:fs';

const file = process.argv[2];
if (!file) throw new Error('usage: node scripts/dungeongen.mjs supabase/migrations/NNNN_dungeons.sql');
const url = process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres';
const db = new pg.Client({ connectionString: url });
await db.connect();
const ISLE = ['hearthmoor_vale', 'hollin_farm', 'quarry_road', 'millbrook', 'eastmarch'];
const lands = (await db.query(`
  select r.id, r.name, r.min_level, r.terrain, r.x::float8 x, r.y::float8 y, r.continent, r.side
    from regions r
   where r.open and not r.water and r.min_level >= 3
     and exists (select 1 from zones z where z.region = r.id and not z.city and z.gather is null and z.settlement is null
                    and z.id not like 'dg\\_%'
                    and exists (select 1 from monsters m where m.zone_id = z.id and m.kind = 'normal'))
   order by r.min_level, r.id`)).rows;
await db.end();

function hash(s) {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619);
  return h >>> 0;
}
const sq = (s) => `'${String(s).replace(/'/g, "''")}'`;
const arr = (a) => `array[${a.map(sq).join(', ')}]`;

// ---------------------------------------------------------------------------------------------------------
// What a dungeon of each kind is like. `floors`, `guards` and `pre` have seven entries: a dungeon with
// fewer floors takes an even spread of them and always ends on the last one.
const KINDS = {
  crypt: {
    terrains: ['meadow', 'fen', 'wither', 'fog', 'highland'],
    blurb: 'Stairs worn hollow by mourners, then by nobody. The dead here were buried deep for a reason.',
    names: ['The Hollow Stair', 'Barrow of the Nine Lamps', 'The Quiet Vaults', 'Saint Odran\'s Undercroft', 'The Weeping Catacombs', 'Lychfield Barrow',
      'The Candleless Crypt', 'Vaults of the Last Vigil', 'The Mourners\' Descent', 'Greywick Ossuary', 'The Unsung Tombs', 'Barrow of Cold Hands'],
    floors: ['The Lych Gate', 'The Upper Vaults', 'The Ossuary', 'The Hall of Candles', 'The Drowned Crypt', 'The Kings\' Row', 'The Sealed Tomb'],
    guards: ['The Lych Warden', 'The Vault Keeper', 'The Bone Warden', 'The Candle Mother', 'The Drowned Abbot', 'The Crownless King'],
    pre: ['Gravebound', 'Mouldering', 'Bone-Pale', 'Tallow-Eyed', 'Shrouded', 'Crypt-Fed', 'Deathless'],
    bosses: ['Ossric the Unburied', 'Lady Maren of the Long Sleep', 'The Pale Sexton', 'Abbot Thessaly the Hollow', 'The Mourner Without a Face', 'Old King Halwyn',
      'Sister Veil', 'The Gravewright', 'Lord Edrec the Twice-Buried', 'The Vigil That Never Ended', 'Mother Tallow', 'The Last Pallbearer'],
    relics: ['Signet of the Unburied', 'Pall-Thread Amulet', 'The Sexton\'s Key', 'Reliquary of the Long Sleep', 'Mourner\'s Black Band', 'Crown-Shard Pendant',
      'Veil Pin of the Quiet Sister', 'Gravewright\'s Thimble', 'Twice-Buried Seal', 'Lamp of the Last Vigil', 'Tallow Saint\'s Token', 'Pallbearer\'s Knot'],
  },
  mine: {
    terrains: ['highland', 'mountain', 'cavern', 'crystal'],
    blurb: 'The miners dug until something answered. The lamps are still hanging where they dropped them.',
    names: ['Deepvein Delve', 'The Forsaken Lode', 'Blackdamp Workings', 'The Singing Shafts', 'Hammerfall Deeps', 'The Lampless Galleries',
      'Greed\'s End Mine', 'The Sundered Seam', 'Korrin\'s Folly', 'The Silent Hoist', 'Underpick Warrens', 'The Glimmer Pits'],
    floors: ['The Adit', 'The Upper Galleries', 'The Flooded Level', 'The Great Hoist', 'The Crystal Seam', 'The Deep Workings', 'The Lode Heart'],
    guards: ['The Shift Boss', 'The Gallery Stalker', 'The Sump Horror', 'The Hoist Breaker', 'The Seam Mother', 'The Deep Foreman'],
    pre: ['Tunnel', 'Dust-Blind', 'Sump', 'Lampless', 'Ore-Scaled', 'Deep-Bred', 'Lode-Mad'],
    bosses: ['The Thing in the Lode', 'Foreman Brask the Buried', 'The Ore-Eater', 'Old Knocker', 'The Blackdamp Queen', 'Korrin Goldblind',
      'The Tunnel King', 'The Weight of the Mountain', 'Gallows Pick Yorn', 'The Glimmer Maw', 'The Last Shift', 'Mother of Seams'],
    relics: ['Lodeheart Ring', 'Knocker\'s Lucky Nugget', 'Foreman\'s Whistle', 'Ore-Eater\'s Tooth', 'Blackdamp Canary Charm', 'Goldblind\'s Loupe',
      'Tunnel King\'s Torc', 'Mountainweight Band', 'Yorn\'s Tally Stone', 'Glimmer Maw Shard', 'Last Shift Lamp', 'Seam Mother\'s Geode'],
  },
  ruin: {
    terrains: ['desert', 'ash', 'storm', 'crystal', 'fog'],
    blurb: 'Vael built downward as proudly as it built up. The Empire is gone. Its cellars did not notice.',
    names: ['The Buried Archive', 'Vault of the Ninth Legion', 'The Sunken Colonnade', 'Halls of the Brass Oath', 'The Imperial Undercourt', 'Cistern of a Thousand Steps',
      'The Shuttered Treasury', 'Wardens\' Deep', 'The Hall of Tally', 'The Lost Mint', 'Proctor\'s Descent', 'The Oathbound Cellars'],
    floors: ['The Broken Gate', 'The Colonnade', 'The Archive', 'The Brass Halls', 'The Cistern', 'The Oath Chamber', 'The Sealed Vault'],
    guards: ['The Gate Sentinel', 'The Colonnade Watcher', 'The Archivist', 'The Brass Proctor', 'The Cistern Lurker', 'The Oathkeeper'],
    pre: ['Vault', 'Dust-Wrapped', 'Brass-Bound', 'Oathsworn', 'Cistern', 'Imperial', 'Sealed'],
    bosses: ['Proctor Varian the Unrelieved', 'The Ninth Standard', 'Archivist Sel', 'The Brass Magistrate', 'Tallymaster Ghoul', 'The Emperor\'s Last Clerk',
      'Legate Corvane', 'The Vault That Thinks', 'Warden-Engine Seven', 'The Coiner', 'Quaestor Imhal', 'The Oath Unbroken'],
    relics: ['Proctor\'s Seal Ring', 'Ninth Legion Phalera', 'The Archivist\'s Lens', 'Brass Oath Token', 'Tallymaster\'s Abacus Bead', 'Imperial Clerk\'s Signet',
      'Legate\'s Laurel Pin', 'Thinking Vault Key', 'Warden-Engine Cog', 'First Strike Coin', 'Quaestor\'s Chain', 'Band of the Unbroken Oath'],
  },
  sunken: {
    terrains: ['coast', 'fen'],
    blurb: 'Half of it belongs to the tide. The other half belongs to what the tide brought in.',
    names: ['The Drowned Stair', 'Gullet of the Tide', 'The Brine Vaults', 'Wreckers\' Grotto', 'The Sea King\'s Cellar', 'Saltmaw Caves',
      'The Kelp Cathedral', 'Smugglers\' Deep', 'The Bell Under Water', 'Lowtide Labyrinth', 'The Pearl Sump', 'Fathom Hollow'],
    floors: ['The Tide Door', 'The Wet Stair', 'The Brine Gallery', 'The Wreck Hall', 'The Kelp Nave', 'The Black Pools', 'The Fathom Chamber'],
    guards: ['The Tide Warden', 'The Stair Eel', 'The Brine Hag', 'The Wreck Hoarder', 'The Kelp Shepherd', 'The Pool Dweller'],
    pre: ['Tide', 'Brine-Soaked', 'Barnacled', 'Wreck', 'Kelp-Hung', 'Blackwater', 'Fathom'],
    bosses: ['The Drowned Captain', 'Mother Brine', 'The Tide That Stayed', 'Old Saltmaw', 'The Bell Ringer Below', 'Queen of the Lowtide',
      'The Pearl Eater', 'Wrecker Jask the Swollen', 'The Kelp Bishop', 'The Fathom Thing', 'Harbourmaster of the Deep', 'The Sea King\'s Butler'],
    relics: ['Drowned Captain\'s Ring', 'Mother Brine\'s Pearl', 'Tide-Stayed Charm', 'Saltmaw Tooth Pendant', 'Clapper of the Sunken Bell', 'Lowtide Crown Shard',
      'The Uneaten Pearl', 'Wrecker\'s Lantern Glass', 'Kelp Bishop\'s Ring', 'Fathom Eye', 'Deep Harbour Seal', 'Sea King\'s Cellar Key'],
  },
  warren: {
    terrains: ['fungal', 'meadow', 'wither', 'cavern'],
    blurb: 'Nobody built this. It was chewed, clawed and grown, and it is still getting bigger.',
    names: ['The Gnawed Deep', 'Rootmaw Warren', 'The Thousand Burrows', 'Sporefall Hollows', 'The Brood Tunnels', 'Mother\'s Larder',
      'The Crawling Dark', 'Thornroot Warren', 'The Mycelial Stair', 'The Chittering Pits', 'Burrowdeep', 'The Moult Halls'],
    floors: ['The Mouth', 'The Upper Runs', 'The Larder', 'The Spore Galleries', 'The Hatchery', 'The Root Vault', 'The Brood Heart'],
    guards: ['The Mouth Guard', 'The Run Stalker', 'The Larder Keeper', 'The Spore Tender', 'The Hatch Mother', 'The Root Coil'],
    pre: ['Burrow', 'Root-Fed', 'Larder', 'Spore-Ridden', 'Brood', 'Pale', 'Heart-Brood'],
    bosses: ['The Brood Mother', 'Old Gnaw', 'The Rootmaw', 'King of a Thousand Burrows', 'The Sporefather', 'She Who Moults',
      'The Larder Lord', 'The Crawling Queen', 'Grandfather Mycel', 'The Chitter Choir', 'The First of the Litter', 'The Thornroot Heart'],
    relics: ['Brood Mother\'s Fang Ring', 'Old Gnaw\'s Incisor', 'Rootmaw Seed', 'Burrow King\'s Collar', 'Sporefather\'s Cap', 'Moult-Shell Amulet',
      'Larder Lord\'s Hook', 'Crawling Queen\'s Jelly Stone', 'Mycel Thread Band', 'Choir Husk Charm', 'First Litter Tooth', 'Thornroot Heartwood Knot'],
  },
  forge: {
    terrains: ['volcano', 'ash'],
    blurb: 'Somebody lit these fires on purpose, a long time ago. Nobody has been able to put them out.',
    names: ['The Cinder Stair', 'Ashmaw Foundry', 'The Slag Deeps', 'Emberwright\'s Descent', 'The Smoking Vaults', 'Furnace of the Old Oath',
      'The Molten Galleries', 'Sootfall Works', 'The Bellows Deep', 'Charhold', 'The Clinker Pits', 'The Unquenched Forge'],
    floors: ['The Ash Door', 'The Slag Halls', 'The Bellows Room', 'The Casting Floor', 'The Magma Walk', 'The Crucible', 'The Heart Furnace'],
    guards: ['The Ash Doorman', 'The Slag Brute', 'The Bellows Keeper', 'The Master Caster', 'The Magma Walker', 'The Crucible Tender'],
    pre: ['Cinder', 'Slag', 'Soot-Blind', 'Cast-Iron', 'Magma', 'Crucible', 'Furnace-Born'],
    bosses: ['The Emberwright', 'Slagfather Dorn', 'The Unquenched', 'Mistress of Bellows', 'The Molten Smith', 'Old Clinker',
      'The Ashmaw', 'Forgemaster Hale the Burning', 'The Last Casting', 'Char Queen Ysold', 'The Hammer That Walks', 'The Heart of the Furnace'],
    relics: ['Emberwright\'s Signet', 'Slagfather\'s Bead', 'The Unquenched Coal', 'Bellows Mistress\' Ring', 'Molten Smith\'s Rivet', 'Clinker Charm',
      'Ashmaw Cinder Eye', 'Burning Forgemaster\'s Band', 'Seal of the Last Casting', 'Char Queen\'s Ember', 'Walking Hammer Pin', 'Furnace Heart Shard'],
  },
  ice: {
    terrains: ['ice'],
    blurb: 'The cold goes down further than the stairs do. What froze here did not die of it.',
    names: ['The Rime Stair', 'Glacier\'s Gullet', 'The Frozen Halls', 'Hoarfrost Deep', 'The Blue Vaults', 'Winter\'s Cellar',
      'The Icebound Barrow', 'Frostmaw Caverns', 'The Silent Crevasse', 'Whitegrave', 'The Shivering Deeps', 'The Long Cold'],
    floors: ['The Snow Door', 'The Rime Halls', 'The Icicle Gallery', 'The Frozen Lake', 'The Blue Deep', 'The Crevasse', 'The Heart of Winter'],
    guards: ['The Snow Sentinel', 'The Rime Stalker', 'The Icicle Warden', 'The Lake Sleeper', 'The Blue Watcher', 'The Crevasse Horror'],
    pre: ['Rime', 'Hoarfrost', 'Icicle', 'Lake-Frozen', 'Blue-Ice', 'Crevasse', 'Winterheart'],
    bosses: ['The Winter Jarl', 'Old Frostmaw', 'The Sleeper in Blue Ice', 'Hoarfrost Mother', 'The White Grave Warden', 'The Long Cold Itself',
      'Jarl Skadi the Unthawed', 'The Glacier\'s Tooth', 'The Shiver King', 'Rime Witch Halla', 'The Frozen Huntsman', 'The Last Winter'],
    relics: ['Winter Jarl\'s Arm Ring', 'Frostmaw Fang', 'Blue Ice Eye', 'Hoarfrost Mother\'s Tear', 'White Grave Seal', 'Shard of the Long Cold',
      'Unthawed Jarl\'s Brooch', 'Glacier Tooth Pendant', 'Shiver King\'s Band', 'Rime Witch\'s Knot', 'Huntsman\'s Frozen Horn', 'Token of the Last Winter'],
  },
};
// What a relic gives: one of four leanings, so every kind of hero finds some dungeon worth its last floor.
const SEEDS = [
  { str: 3, vit: 2 }, { dex: 3, agi: 2 }, { intellect: 3, spirit: 2 }, { vit: 2, resolve: 2, spirit: 1 },
];
// A relic is worn where its name says: rings and bands on a finger, pendants and torcs at the neck, the rest as an artifact.
const slotOf = (name) =>
  /\b(Ring|Band|Signet)\b/.test(name) ? 'ring' : /\b(Amulet|Pendant|Torc|Chain|Collar|Brooch|Pin|Tear|Pearl|Necklace|Phalera|Knot|Bead|Charm)\b/.test(name) ? 'necklace' : 'artifact';

// ---------------------------------------------------------------------------------------------------------
// Where they are: about one land in nine, spread over each kingdom's and continent's level range.
const groupOf = (r) => r.continent ?? r.side ?? (ISLE.includes(r.id) ? 'isle' : 'neutral');
const groups = new Map();
for (const r of lands) (groups.get(groupOf(r)) ?? groups.set(groupOf(r), []).get(groupOf(r))).push(r);
const picked = [];
for (const [g, list] of [...groups].sort((a, b) => (a[0] < b[0] ? -1 : 1))) {
  if (g === 'isle') {
    // The isle's own dungeon lies under the old quarry: new heroes meet the idea before they sail.
    picked.push(list.find((r) => r.id === 'quarry_road') ?? list[0]);
    continue;
  }
  const n = Math.max(1, Math.round(list.length / 9));
  const far = (r) => picked.every((p) => Math.hypot(p.x - r.x, p.y - r.y) > 1.6);
  for (let i = 0; i < n; i++) {
    const at = Math.min(list.length - 1, Math.floor(((i + 0.5) * list.length) / n));
    // Prefer a land that does not sit right next to another dungeon.
    const cand = [0, 1, -1, 2, -2, 3, -3].map((d) => list[at + d]).filter((r) => r && !picked.includes(r));
    picked.push(cand.find(far) ?? cand[0]);
  }
}
picked.sort((a, b) => a.min_level - b.min_level || (a.id < b.id ? -1 : 1));

const used = Object.fromEntries(Object.keys(KINDS).map((k) => [k, 0]));
const floorsFor = (lvl) => (lvl < 8 ? 3 : lvl < 20 ? 4 : lvl < 40 ? 5 : lvl < 55 ? 6 : 7);
const spread = (list, n) => Array.from({ length: n }, (_, i) => list[n === 1 ? list.length - 1 : Math.round((i * (list.length - 1)) / (n - 1))]);
const rows = [];
for (const r of picked) {
  const fits = Object.keys(KINDS).filter((k) => KINDS[k].terrains.includes(r.terrain) && used[k] < KINDS[k].names.length);
  const any = Object.keys(KINDS).filter((k) => used[k] < KINDS[k].names.length);
  const pool = fits.length ? fits : any;
  // Among the kinds that fit the land, the one used least so far (ties by the land's id).
  const kind = pool.sort((a, b) => used[a] - used[b] || (hash(r.id + a) - hash(r.id + b)))[0];
  const K = KINDS[kind], i = used[kind]++;
  const n = floorsFor(r.min_level);
  const id = K.names[i].toLowerCase().replace(/'/g, '').replace(/^the /, '').replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '');
  const guards = spread(K.guards, n - 1).concat([K.bosses[i]]);
  const h = hash(id);
  const lv70 = r.min_level >= 60;
  rows.push(`  (${[sq(id), sq(K.names[i]), sq(kind), sq(r.id), sq(K.blurb), arr(spread(K.floors, n)), arr(guards), arr(spread(K.pre, n)),
    sq('dg_relic_' + id), sq(K.relics[i]), sq(slotOf(K.relics[i])), sq(lv70 ? 'legendary' : 'epic'), sq(JSON.stringify(SEEDS[(h >>> 3) % 4])) + '::jsonb'].join(', ')})`);
}

const data = `-- ${rows.length} dungeons. Written by scripts/dungeongen.mjs: do not edit by hand.
insert into tv_dungeons (id, name, kind, region, blurb, floor_names, guards, pre, relic, relic_name, relic_slot, relic_rarity, relic_seed) values
${rows.join(',\n')};
`;
const src = readFileSync(file, 'utf8');
const a = src.indexOf('-- @@data start'), b = src.indexOf('-- @@data end');
if (a < 0 || b < 0) throw new Error('data markers not found in ' + file);
writeFileSync(file, src.slice(0, a) + '-- @@data start\n' + data + src.slice(b));
console.log(`${rows.length} dungeons, ${rows.length ? picked.map((r) => floorsFor(r.min_level)).reduce((x, y) => x + y, 0) : 0} floors`);
