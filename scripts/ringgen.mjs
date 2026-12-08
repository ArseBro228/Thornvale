// Generates supabase/migrations/0034_rings.sql (v0.5.0): the world map laid out in rings around
// Hearthmoor, so danger grows the further you go in EVERY direction, plus new lands and provinces
// for the directions that had no hard lands. Roads are rebuilt between neighbouring lands.
//
//   node scripts/ringgen.mjs > supabase/migrations/0034_rings.sql
//   node scripts/ringgen.mjs --check     (prints lands that sit too close and the road list)
//
// Positions are given as an angle (degrees, 0 = east, 90 = north) and a distance from Hearthmoor in
// map steps. Rule of thumb: distance ≈ 1 + level / 6.

const NORMAL = {1:[141,13],2:[171,25],3:[209,30],4:[319,36],5:[313,50],6:[460,48],7:[555,56],8:[511,69],9:[652,71],10:[857,81],11:[854,78],12:[782,104],13:[1144,88],14:[1155,100],15:[1219,112],16:[1232,110],17:[1681,110],18:[2023,102],19:[1431,143],20:[2060,121],21:[1813,136],22:[3040,102],23:[2734,129],24:[2502,158],25:[3702,124],26:[3306,154],27:[3007,188],28:[4423,146],29:[3928,181],30:[3554,219],31:[5203,170],32:[4600,210],33:[4144,254],34:[6041,196],35:[5574,240],36:[5307,264],37:[4442,315],38:[7252,232],39:[6664,285],40:[6318,325]};
const BOSS = {5:[870,39],9:[1830,66],12:[2790,86],13:[3149,94],18:[5312,125],21:[6874,146],26:[10915,185],29:[12968,217],32:[15185,252],35:[17568,289],38:[20114,328],42:[23764,384]};
function lerp(table, lvl) {
  const ks = Object.keys(table).map(Number).sort((a, b) => a - b);
  let i = ks.findIndex((k) => k >= lvl);
  if (i === -1) i = ks.length - 1;
  if (i === 0) i = 1;
  const [a, b] = [ks[i - 1], ks[i]];
  const t = (lvl - a) / (b - a);
  return table[a].map((v, j) => v + (table[b][j] - v) * t);
}
function normal(lvl) {
  const l = Math.min(lvl, 40);
  const pts = [l - 1, l, l + 1].filter((x) => NORMAL[x]).map((x) => NORMAL[x]);
  const base = [0, 1].map((j) => pts.reduce((a, p) => a + p[j], 0) / pts.length);
  // Beyond 40, keep growing ~6% a level.
  return lvl > 40 ? base.map((v) => v * Math.pow(1.06, lvl - 40)) : base;
}
const ARCH = { tank: [1.3, 0.82], glass: [0.78, 1.22], avg: [1, 1] };
const RES = {
  poison: { poison: 0.4, fire: -0.25 }, shadow: { shadow: 0.4, arcane: -0.25 }, fire: { fire: 0.4, frost: -0.3 },
  frost: { frost: 0.45, fire: -0.3 }, lightning: { lightning: 0.45, poison: -0.2 }, arcane: { arcane: 0.4, physical: -0.15 },
  physical: { physical: 0.15, lightning: -0.2 },
};

// Where every existing land goes: [angle, distance].
const LAYOUT = {
  hearthmoor_vale: [0, 0],
  millbrook: [258, 1.6], eastmarch: [305, 2.0], gloomwood: [195, 1.9], webhollow: [228, 2.4], rotmire: [168, 2.6],
  deepshade: [210, 3.3], lisle_fens: [40, 2.3], sedgemoor: [65, 2.9], thornspire_heights: [100, 3.0], hedgekeep: [125, 2.9],
  saltreach_coast: [335, 2.6], gull_isles: [316, 3.6], drowned_bay: [292, 3.4],
  emberfall_caldera: [150, 3.9], ashfall_ridge: [132, 4.3], cinder_plain: [168, 4.0],
  sunscour_barrens: [10, 4.0], salt_pans: [350, 3.9], mirage_oasis: [25, 4.5], scorpion_flats: [8, 5.3],
  hollow_deep: [50, 4.9], deepdelve: [37, 5.7],
  ashen_marches: [92, 4.4], khans_road: [76, 4.9], burned_steppe: [110, 5.1],
  rimefang_reach: [192, 4.9], frostwolf_pass: [176, 5.3], hoarfrost_fjord: [208, 5.3],
  withered_reach: [90, 6.2], gallows_moor: [104, 6.7], black_orchard: [76, 6.8],
  crystal_wastes: [52, 6.8], prism_fields: [38, 7.2], shardmere: [63, 7.5],
  stormcrag_peaks: [140, 6.3], skyreach: [152, 6.9], thunder_crag: [126, 6.8],
  beyond_throne: [90, 8.0], southern_pass: [282, 7.0],
  // new (below)
  witchwood: [242, 4.0], southwatch_keep: [268, 4.4], smugglers_cove: [298, 4.6],
  abyssal_trench: [312, 6.4], leviathans_rest: [327, 7.0],
  blightmarsh: [225, 6.6], sporefall: [240, 7.3],
  glass_sea: [355, 6.9], mirror_dunes: [14, 7.3],
  frozen_crown: [185, 7.0], rimeheart: [198, 7.6],
  ember_deeps: [254, 7.0], wyrmscar: [267, 7.6],
};

// New lands. A main land (no parent) is ruled by the boss of its last place; a province copies its
// parent's ruler. Each place: three monsters (level L..L+2) and a warlord boss (L+4).
// mons: [id, name, damage, archetype, flavor]; boss: [id, name, damage, flavor, item?]
// item: [id, name, template to copy and scale, flavor]
const NEW = [
  { id: 'abyssal_trench', name: 'The Abyssal Trench', terrain: 'coast', L: 31, color: '#2f6f8f',
    desc: 'Where the coast drops away into a trench no line has found the bottom of. Things come up from it at night.',
    note: 'The Drowned God sleeps at the bottom of the trench. The tides are its breathing.',
    places: [
      { id: 'kelp_abyss', name: 'The Kelp Abyss', L: 31, desc: 'A forest of black kelp over a drop into nothing.',
        mons: [['abyss_angler', 'Abyss Angler', 'shadow', 'glass', 'Its lure looks like a lantern on a friendly shore.'],
               ['trench_crab', 'Trench Crab', 'physical', 'tank', 'A crab the size of a cart, white and blind.'],
               ['kelp_strangler', 'Kelp Strangler', 'frost', 'avg', 'The weed wraps your legs and pulls.']],
        boss: ['the_deep_herald', 'The Deep Herald', 'frost', 'It rises first, to announce what follows.'] },
      { id: 'sunken_throne', name: 'The Sunken Throne', L: 33, desc: 'A drowned palace on the trench lip, its throne still occupied.',
        mons: [['throne_drowned', 'Throne Guard Drowned', 'frost', 'tank', 'They stand to attention under forty fathoms.'],
               ['pressure_wraith', 'Pressure Wraith', 'shadow', 'glass', 'It squeezes. That is all it does.'],
               ['abyssal_eel', 'Abyssal Eel', 'lightning', 'avg', 'Long as a road and full of lightning.']],
        boss: ['the_drowned_god', 'The Drowned God', 'frost', 'Barnacled, vast and patient. It has waited for the sea to rise.',
          ['tidecaller_trident', 'Tidecaller Trident', 'sword_28', 'The sea goes quiet when you raise it.']] },
    ] },
  { id: 'leviathans_rest', parent: 'abyssal_trench', name: "Leviathan's Rest", L: 33,
    desc: 'The bones of something enormous form an island here. The birds will not land on it.',
    places: [{ id: 'leviathans_rest_place', name: 'The Bone Island', L: 33, desc: 'Ribs like a cathedral, and the sea booming inside them.',
      mons: [['bone_gull', 'Bone Gull', 'physical', 'glass', 'It nests in the ribs and hunts in the marrow.'],
             ['marrow_worm', 'Marrow Worm', 'poison', 'tank', 'It has been eating the leviathan for a hundred years.'],
             ['tide_shade', 'Tide Shade', 'shadow', 'avg', 'The drowned who came to pick the bones.']],
      boss: ['leviathan_heart', "The Leviathan's Heart", 'frost', 'It still beats. Something still lives in it.'] }] },
  { id: 'blightmarsh', name: 'The Blightmarsh', terrain: 'fungal', L: 33, color: '#7a8a3a',
    desc: 'A swamp where the fungus has won. The air is thick with spores and everything is soft.',
    note: 'The Plague Mother breeds her rot here and sends it out on the wind.',
    places: [
      { id: 'sporefens', name: 'The Sporefens', L: 33, desc: 'Yellow fog, sinking ground and mushrooms as tall as houses.',
        mons: [['spore_hulk', 'Spore Hulk', 'poison', 'tank', 'A giant gone to mould, still walking.'],
               ['blight_bat', 'Blight Bat', 'poison', 'glass', 'Spores trail from its wings.'],
               ['fen_puffball', 'Fen Puffball', 'poison', 'avg', 'Do not hit it. Do not breathe near it.']],
        boss: ['the_rot_warden', 'The Rot Warden', 'poison', 'He guards the marsh for the Mother. He is mostly fungus now.'] },
      { id: 'weeping_hive', name: 'The Weeping Hive', L: 35, desc: 'A hive of grey flesh in the heart of the marsh. It drips.',
        mons: [['hive_drone', 'Hive Drone', 'poison', 'avg', 'It carries spores from the Mother to the world.'],
               ['weeping_horror', 'Weeping Horror', 'shadow', 'tank', 'It cries rot.'],
               ['plague_wasp', 'Plague Wasp', 'poison', 'glass', 'A wasp the size of a dog.']],
        boss: ['the_plague_mother', 'The Plague Mother', 'poison', 'She is the hive. Every spore is her child.',
          ['plague_mask', "Plague Mother's Mask", 'plate_28', 'Nothing can make you sick while you wear it. Almost nothing.']] },
    ] },
  { id: 'sporefall', parent: 'blightmarsh', name: 'Sporefall', L: 35,
    desc: 'A ruined town under a constant snow of grey spores. The townsfolk are still there, after a fashion.',
    places: [{ id: 'sporefall_place', name: 'The Grey Town', L: 35, desc: 'Streets drifted deep in spores, and figures standing in the doorways.',
      mons: [['spore_townsman', 'Spore Townsman', 'poison', 'avg', 'He waves. It is not a greeting.'],
             ['mould_hound', 'Mould Hound', 'poison', 'glass', 'A dog of grey fur and soft teeth.'],
             ['fungal_bellower', 'Fungal Bellower', 'physical', 'tank', 'It bellows clouds of spores.']],
      boss: ['the_grey_mayor', 'The Grey Mayor', 'poison', 'Still holding office. The town still obeys.'] }] },
  { id: 'glass_sea', name: 'The Glass Sea', terrain: 'desert', L: 35, color: '#e0b860',
    desc: 'A desert melted to glass by some ancient fire. It shines so bright it burns.',
    note: 'The Glass Pharaoh rules from his necropolis, and the sun obeys him.',
    places: [
      { id: 'shattered_dunes', name: 'The Shattered Dunes', L: 35, desc: 'Dunes of broken glass that cut your boots to ribbons.',
        mons: [['glass_scorpion', 'Glass Scorpion', 'poison', 'glass', 'You can see its venom through its body.'],
               ['sunfire_elemental', 'Sunfire Elemental', 'fire', 'avg', 'The glare given legs.'],
               ['dune_golem', 'Glass Dune Golem', 'physical', 'tank', 'A heap of fused sand that rises when you pass.']],
        boss: ['the_sun_sphinx', 'The Sun Sphinx', 'arcane', 'It asks one riddle. Nobody has ever been allowed to answer.'] },
      { id: 'pharaohs_necropolis', name: "The Pharaoh's Necropolis", L: 37, desc: 'Tombs of glass, and the dead inside them looking out.',
        mons: [['glass_mummy', 'Glass Mummy', 'shadow', 'tank', 'Wrapped in glass instead of linen.'],
               ['tomb_scarab_swarm', 'Tomb Scarab Swarm', 'poison', 'glass', 'Golden, clicking, and very hungry.'],
               ['glass_priest', 'Glass Priest', 'fire', 'avg', 'He still says the rites. The sun still listens.']],
        boss: ['the_glass_pharaoh', 'The Glass Pharaoh', 'fire', 'He turned his whole kingdom to glass so it would last forever. It did.',
          ['pharaohs_sunblade', "Pharaoh's Sunblade", 'sword_28', 'It is always noon on its edge.']] },
    ] },
  { id: 'mirror_dunes', parent: 'glass_sea', name: 'The Mirror Dunes', L: 36,
    desc: 'Glass dunes polished smooth as mirrors. Your reflections walk on without you.',
    places: [{ id: 'mirror_dunes_place', name: 'The Mirror Flats', L: 36, desc: 'Every step shows you a hundred of yourself.',
      mons: [['reflection_stalker', 'Reflection Stalker', 'arcane', 'glass', 'It steps out of the glass behind you.'],
             ['glare_wyvern', 'Glare Wyvern', 'fire', 'avg', 'Bright as the sun and as hot.'],
             ['mirror_shell', 'Mirror Shell', 'physical', 'tank', 'A tortoise of polished glass. Blows bounce off.']],
      boss: ['the_false_sun', 'The False Sun', 'fire', 'A second sun in the sky over the dunes. It comes down to hunt.'] }] },
  { id: 'frozen_crown', name: 'The Frozen Crown', terrain: 'ice', L: 36, color: '#a8d0e8',
    desc: 'A ring of ice mountains at the edge of the world. In the middle, something coils.',
    note: 'Vorhal the Frost Wyrm made the winter. The White Silence is only her herald.',
    places: [
      { id: 'wyrmglacier', name: 'The Wyrmglacier', L: 36, desc: 'A glacier scored with claw marks as wide as roads.',
        mons: [['frost_drake', 'Frost Drake', 'frost', 'glass', 'A young wyrm. Young is not small.'],
               ['glacier_giant', 'Glacier Giant', 'physical', 'tank', 'It was frozen into the glacier. It got out.'],
               ['blizzard_spirit', 'Blizzard Spirit', 'frost', 'avg', 'A storm with a face.']],
        boss: ['the_wyrmguard', 'The Wyrmguard', 'frost', 'A knight who swore to guard the wyrm and was frozen to his oath.'] },
      { id: 'crown_of_ice', name: 'The Crown of Ice', L: 38, desc: 'The ring of peaks around the wyrm, sharp as a crown.',
        mons: [['ice_wyrmling', 'Ice Wyrmling', 'frost', 'avg', 'It breathes sleet.'],
               ['frozen_titan', 'Frozen Titan', 'physical', 'tank', 'Older than the mountains around it.'],
               ['rime_harpy', 'Rime Harpy', 'frost', 'glass', 'Her scream freezes the air.']],
        boss: ['vorhal_frost_wyrm', 'Vorhal the Frost Wyrm', 'frost', 'The mother of winter. Her breath is the north wind.',
          ['wyrmscale_mail', 'Wyrmscale Mail', 'plate_28', 'Cold to the touch forever. Nothing cuts it easily.']] },
    ] },
  { id: 'rimeheart', parent: 'frozen_crown', name: 'Rimeheart', L: 38,
    desc: 'A cave of blue ice where the wyrm keeps her heart in a block of frozen light.',
    places: [{ id: 'rimeheart_place', name: 'The Heart Cave', L: 38, desc: 'Blue light, and a heartbeat in the ice.',
      mons: [['heart_sentinel', 'Heart Sentinel', 'frost', 'tank', 'Carved from the cave wall to guard the heart.'],
             ['frostlight_wisp', 'Frostlight Wisp', 'arcane', 'glass', 'A piece of the heart wandering loose.'],
             ['ice_widow', 'Ice Widow', 'frost', 'avg', 'A spider of clear ice.']],
      boss: ['the_heartkeeper', 'The Heartkeeper', 'frost', 'The wyrm’s eldest. She would die for the heart.'] }] },
  { id: 'ember_deeps', name: 'The Ember Deeps', terrain: 'volcano', L: 37, color: '#b8401f',
    desc: 'Far to the south, the ground splits open onto a sea of fire. The heat reaches you a day before the land does.',
    note: 'Ignaroth the Cinder Wyrm sleeps on a hoard of molten gold. The Molten Matriarch was her brood.',
    places: [
      { id: 'burning_stair', name: 'The Burning Stair', L: 37, desc: 'A stair of black rock down into fire.',
        mons: [['lavapaw_hound', 'Lavapaw Hound', 'fire', 'glass', 'Its paws leave pools of lava.'],
               ['cinder_colossus', 'Cinder Colossus', 'physical', 'tank', 'A giant of cooling rock, still glowing inside.'],
               ['flame_wraith', 'Flame Wraith', 'fire', 'avg', 'A ghost that burns.']],
        boss: ['the_stairwarden', 'The Stairwarden', 'fire', 'He has guarded the stair for a thousand years and he is still on fire.'] },
      { id: 'wyrms_forge', name: "The Wyrm's Forge", L: 39, desc: 'A cavern of molten gold, and on it, the wyrm.',
        mons: [['gold_drake', 'Gold Drake', 'fire', 'avg', 'Its scales are coins melted together.'],
               ['forge_elemental', 'Forge Elemental', 'fire', 'tank', 'An anvil, a hammer and a fire, walking.'],
               ['ash_harrier', 'Ash Harrier', 'physical', 'glass', 'It dives out of the smoke.']],
        boss: ['ignaroth_cinder_wyrm', 'Ignaroth the Cinder Wyrm', 'fire', 'The oldest fire in the world, with wings.',
          ['wyrmfire_bow', 'Wyrmfire Bow', 'bow_34', 'Its arrows leave a trail of flame.']] },
    ] },
  { id: 'wyrmscar', parent: 'ember_deeps', name: 'Wyrmscar', L: 38,
    desc: 'A burned scar across the land where the wyrm once flew low. Nothing has grown back.',
    places: [{ id: 'wyrmscar_place', name: 'The Scorched Furrow', L: 38, desc: 'A furrow of glassed earth miles long, still smoking.',
      mons: [['scar_salamander', 'Scar Salamander', 'fire', 'glass', 'It swims through the hot ground.'],
             ['brood_guard', 'Brood Guard', 'physical', 'tank', 'A drake that never left the nest.'],
             ['smoke_cultist', 'Smoke Cultist', 'fire', 'avg', 'He worships the wyrm and wants you to meet her.']],
      boss: ['the_brood_queen', 'The Brood Queen', 'fire', 'She lays the wyrm’s eggs in the hot ground.'] }] },
  { id: 'witchwood', parent: 'gloomwood', name: 'Witchwood', L: 15,
    desc: 'The southern Gloomwood, where the trees are hung with charms and bones.',
    places: [{ id: 'witchwood_place', name: 'The Charm Trees', L: 15, desc: 'Bones and feathers on every branch, turning in no wind.',
      mons: [['hex_raven', 'Hex Raven', 'shadow', 'glass', 'It steals your luck along with your bread.'],
             ['bone_charm_golem', 'Bone Charm Golem', 'physical', 'tank', 'Built of bones and string by someone patient.'],
             ['hedge_witch', 'Hedge Witch', 'poison', 'avg', 'She speaks to the thorns. They listen.']],
      boss: ['granny_hollow', 'Granny Hollow', 'shadow', 'Every witch in the wood learned from her. Most of them are dead.'] }] },
  { id: 'southwatch_keep', parent: 'hearthmoor_vale', name: 'Southwatch Keep', L: 18,
    desc: 'The Watch’s last fort on the south road, under siege by thorns for a generation. It still flies the banner.',
    places: [{ id: 'southwatch_keep_place', name: 'The Keep Walls', L: 18, desc: 'A grey keep with briars up to the battlements.',
      mons: [['thornbound_soldier', 'Thornbound Soldier', 'physical', 'tank', 'A Watchman the briars took. He still salutes.'],
             ['wall_creeper', 'Wall Creeper', 'poison', 'glass', 'A briar that climbs, and grabs.'],
             ['siege_crow', 'Siege Crow', 'physical', 'avg', 'They have been waiting for the walls to fall.']],
      boss: ['captain_aldra', 'Captain Aldra, Thornbound', 'poison', 'She held the keep for twenty years. Then the thorns held her.'] }] },
  { id: 'smugglers_cove', parent: 'saltreach_coast', name: "Smugglers' Cove", L: 16,
    desc: 'A hidden cove where the wreckers hide their loot. They do not like visitors.',
    places: [{ id: 'smugglers_cove_place', name: 'The Hidden Cove', L: 16, desc: 'A cave mouth on a beach, and barrels under the sand.',
      mons: [['cove_smuggler', 'Cove Smuggler', 'physical', 'glass', 'Knife in one hand, lantern in the other.'],
             ['powder_keg_crab', 'Powder Keg Crab', 'fire', 'tank', 'It lives in a barrel of black powder.'],
             ['sea_hag_lackey', 'Sea Hag Lackey', 'frost', 'avg', 'She owes the Tide Mother, and pays in sailors.']],
      boss: ['one_eyed_morrow', 'One-Eyed Morrow', 'physical', 'King of the smugglers. He takes a cut of everything, including you.'] }] },
];

// ---------------------------------------------------------------------------
const pos = (id) => {
  const [a, r] = LAYOUT[id];
  const t = (a * Math.PI) / 180;
  return [Math.round(r * Math.cos(t) * 100) / 100, Math.round(-r * Math.sin(t) * 100) / 100];
};
const q = (s) => (s == null ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
const SEALED = new Set(['southern_pass', 'beyond_throne']);
// Levels of the existing lands, for road times (min level as of v0.4.9).
const LVL = { hearthmoor_vale: 1, millbrook: 3, eastmarch: 6, gloomwood: 5, webhollow: 6, rotmire: 8, deepshade: 10, lisle_fens: 8,
  sedgemoor: 10, thornspire_heights: 13, hedgekeep: 14, saltreach_coast: 10, gull_isles: 11, drowned_bay: 13, emberfall_caldera: 15,
  ashfall_ridge: 17, cinder_plain: 16, sunscour_barrens: 18, salt_pans: 19, mirage_oasis: 19, scorpion_flats: 21, hollow_deep: 26,
  deepdelve: 27, ashen_marches: 20, khans_road: 22, burned_steppe: 24, rimefang_reach: 22, frostwolf_pass: 23, hoarfrost_fjord: 25,
  withered_reach: 29, gallows_moor: 30, black_orchard: 32, crystal_wastes: 34, prism_fields: 35, shardmere: 37, stormcrag_peaks: 30,
  skyreach: 32, thunder_crag: 33 };
for (const n of NEW) LVL[n.id] = n.L;

// --- Roads: between lands whose territories share a real border (Voronoi neighbours) ----------
const ids = Object.keys(LAYOUT).filter((id) => !SEALED.has(id));
const P = Object.fromEntries(Object.keys(LAYOUT).map((id) => [id, pos(id)]));
function clip(poly, m, n) {
  const side = (p) => (p[0] - m[0]) * n[0] + (p[1] - m[1]) * n[1];
  const out = [];
  for (let i = 0; i < poly.length; i++) {
    const a = poly[i], b = poly[(i + 1) % poly.length];
    const sa = side(a), sb = side(b);
    if (sa <= 0) out.push(a);
    if ((sa < 0 && sb > 0) || (sa > 0 && sb < 0)) { const t = sa / (sa - sb); out.push([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]); }
  }
  return out;
}
const all = Object.keys(LAYOUT); // sealed lands take part in the borders too
const xs = all.map((i) => P[i][0]), ys = all.map((i) => P[i][1]);
const frame = [[Math.min(...xs) - 1, Math.min(...ys) - 0.6], [Math.max(...xs) + 1, Math.min(...ys) - 0.6], [Math.max(...xs) + 1, Math.max(...ys) + 0.9], [Math.min(...xs) - 1, Math.max(...ys) + 0.9]];
const cell = {};
for (const i of all) {
  let poly = frame;
  for (const j of all) if (i !== j) poly = clip(poly, [(P[i][0] + P[j][0]) / 2, (P[i][1] + P[j][1]) / 2], [P[j][0] - P[i][0], P[j][1] - P[i][1]]);
  cell[i] = poly;
}
function sharedBorder(i, j) {
  // Length of cell i's edges that lie on the bisector of i and j.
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
const roads = [];
for (let x = 0; x < ids.length; x++)
  for (let y = x + 1; y < ids.length; y++) {
    const a = ids[x], b = ids[y];
    const border = sharedBorder(a, b);
    if (border < 0.45) continue; // only real borders, not a corner touch
    const d = Math.hypot(P[a][0] - P[b][0], P[a][1] - P[b][1]);
    const secs = Math.min(720, Math.round((100 + d * 60 + 4 * Math.max(LVL[a], LVL[b])) / 6) * 6);
    roads.push([a, b, secs]);
  }
// Every land must be reachable from Hearthmoor.
{
  const seen = new Set(['hearthmoor_vale']), st = ['hearthmoor_vale'];
  while (st.length) { const c = st.pop(); for (const [a, b] of roads) { const o = a === c ? b : b === c ? a : null; if (o && !seen.has(o)) { seen.add(o); st.push(o); } } }
  const lost = ids.filter((i) => !seen.has(i));
  if (lost.length) throw new Error('unreachable: ' + lost.join(', '));
}

if (process.argv.includes('--check')) {
  for (let x = 0; x < all.length; x++)
    for (let y = x + 1; y < all.length; y++) {
      const d = Math.hypot(P[all[x]][0] - P[all[y]][0], P[all[x]][1] - P[all[y]][1]);
      if (d < 1.3) console.log('close', all[x], all[y], d.toFixed(2));
    }
  console.log(roads.length, 'roads');
  for (const i of ids) console.log(i.padEnd(20), LVL[i], roads.filter((r) => r[0] === i || r[1] === i).map((r) => (r[0] === i ? r[1] : r[0]) + ':' + r[2]).join(' '));
  process.exit(0);
}

// ---------------------------------------------------------------------------
const out = [];
const o = (s) => out.push(s);
const mains = NEW.filter((n) => !n.parent), provs = NEW.filter((n) => n.parent);
o(`-- v0.5.0: the world in rings. Generated by scripts/ringgen.mjs (edit that, not this file).
--
-- Every land moves so that danger grows the further you go from Hearthmoor, in every direction, and
-- the hardest lands lie all around the edge of the map instead of in one corner. ${mains.length} new lands
-- (with two places each) and ${provs.length} new provinces fill the directions that had no hard lands.
-- Roads are rebuilt between every pair of lands that share a border. Settlements move with their land.

-- New lands first (the provinces copy their land's ruler).
insert into public.regions (id, name, description, min_level, x, y, entry, open, sort, terrain, parent,
  owner_kind, owner_name, owner_ref, owner_note, owner_color, owner_since, contestable,
  ruler_kind, ruler_name, ruler_ref, ruler_note, ruler_color) values
${mains.map((n, i) => {
  const b = n.places[n.places.length - 1].boss;
  const [x, y] = pos(n.id);
  return `(${q(n.id)}, ${q(n.name)}, ${q(n.desc)}, ${n.L}, ${x}, ${y}, null, true, ${80 + i}, ${q(n.terrain)}, null,
 'monster', ${q(b[1])}, ${q(b[0])}, ${q(n.note)}, ${q(n.color)}, now(), true,
 'monster', ${q(b[1])}, ${q(b[0])}, ${q(n.note)}, ${q(n.color)})`;
}).join(',\n')};

insert into public.regions (id, name, description, min_level, x, y, entry, open, sort, terrain, parent,
  owner_kind, owner_name, owner_ref, owner_note, owner_color, owner_since, contestable,
  ruler_kind, ruler_name, ruler_ref, ruler_note, ruler_color)
select v.id, v.name, v.description, v.lvl, v.x, v.y, null, true, v.sort, p.terrain, p.id,
       p.ruler_kind, p.ruler_name, p.ruler_ref, p.ruler_note, p.ruler_color, now(), true,
       p.ruler_kind, p.ruler_name, p.ruler_ref, p.ruler_note, p.ruler_color
  from (values
${provs.map((n, i) => { const [x, y] = pos(n.id); return `  (${q(n.id)}, ${q(n.name)}, ${q(n.desc)}, ${n.L}, ${x}, ${y}, ${90 + i}, ${q(n.parent)})`; }).join(',\n')}
  ) as v(id, name, description, lvl, x, y, sort, parent)
  join public.regions p on p.id = v.parent;

insert into public.zones (id, name, description, min_level, hunt_seconds, sort, region) values
${NEW.flatMap((n, i) => n.places.map((z, j) => `(${q(z.id)}, ${q(z.name)}, ${q(z.desc)}, ${z.L}, ${Math.round(15 + z.L * 0.7)}, ${100 + i * 2 + j}, ${q(n.id)})`)).join(',\n')};

update public.regions r set entry = v.entry from (values
${NEW.map((n) => `(${q(n.id)}, ${q(n.places[0].id)})`).join(',\n')}
) as v(id, entry) where r.id = v.id;

insert into public.zone_paths (a, b, seconds) values
${mains.map((n) => `(${q(n.places[0].id)}, ${q(n.places[1].id)}, ${90 + n.L * 3})`).join(',\n')};
`);

const mons = [];
for (const n of NEW)
  for (const z of n.places) {
    z.mons.forEach(([id, name, dmg, arch, flavor], k) => {
      const [hp, atk] = normal(z.L + k);
      const [mh, ma] = ARCH[arch];
      mons.push(`(${q(id)}, ${q(z.id)}, ${q(name)}, ${z.L + k}, ${Math.round(hp * mh)}, ${Math.round(atk * ma)}, 'normal', null, ${q(flavor)}, '${dmg}', '${JSON.stringify(RES[dmg])}')`);
    });
    const [id, name, dmg, flavor] = z.boss;
    const [hp, atk] = lerp(BOSS, z.L + 4);
    mons.push(`(${q(id)}, ${q(z.id)}, ${q(name)}, ${z.L + 4}, ${Math.round(hp)}, ${Math.round(atk)}, 'boss', 3, ${q(flavor)}, '${dmg}', '${JSON.stringify(RES[dmg])}')`);
  }
const bosses = NEW.flatMap((n) => n.places.map((z) => [z.boss[0], z.L + 4]));
const items = NEW.flatMap((n) => n.places.filter((z) => z.boss[4]).map((z) => [z.boss[0], z.L + 2, ...z.boss[4]]));
o(`-- ${mons.length} monsters
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor, dmg_type, resist) values
${mons.join(',\n')};

-- Every new boss drops what the existing bosses of about its level drop.
insert into public.monster_loot (monster_id, item_id)
select distinct b.id, l.item_id
  from (values ${bosses.map(([id, lvl]) => `(${q(id)}, ${lvl})`).join(', ')}) as b(id, lvl)
  join public.monsters m on m.kind = 'boss' and m.level between b.lvl - 6 and b.lvl and m.id not in (${bosses.map(([id]) => q(id)).join(', ')})
  join public.monster_loot l on l.monster_id = m.id
on conflict do nothing;

-- The new rulers drop their own epic item: a comparable item, scaled to their level.
create temp table tv_items (boss text, lvl int, id text, name text, src text, flavor text) on commit drop;
insert into tv_items values
${items.map(([b, lvl, id, name, src, fl]) => `(${q(b)}, ${Math.min(40, lvl)}, ${q(id)}, ${q(name)}, ${q(src)}, ${q(fl)})`).join(',\n')};
insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, str, agi, intellect, vit, value, flavor, speed, capacity)
select i.id, i.name, t.slot, 'epic', i.lvl,
       round(t.atk * k), round(t.def * k), round(t.str * k), round(t.agi * k), round(t.intellect * k), round(t.vit * k),
       round(t.value * k * 1.2), i.flavor, t.speed, t.capacity
  from tv_items i join public.item_templates t on t.id = i.src,
       lateral (select greatest(1.0, i.lvl::numeric / greatest(1, t.min_level)) as k) s;
insert into public.monster_loot (monster_id, item_id) select boss, id from tv_items on conflict do nothing;

-- Settlement guards for every new land, as in 0030.
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor, dmg_type)
select 'guard_' || r.id, r.entry, 'Settlement guards', s.lvl, round(s.hp * 2)::int, round(s.atk * 1.1)::int, 'guard', 4,
       'Hired swords and stubborn settlers. They know the ground better than you.', 'physical'
  from public.regions r
  join (select z.region, max(m.level) lvl, avg(m.hp) hp, avg(m.atk) atk
          from public.monsters m join public.zones z on z.id = m.zone_id where m.kind = 'normal' group by z.region) s
    on s.region = r.id
 where r.id in (${NEW.map((n) => q(n.id)).join(', ')});

-- ---------------------------------------------------------------------------
-- The new layout: every land moves (settlements move with it)
-- ---------------------------------------------------------------------------
create temp table tv_move (id text primary key, x numeric, y numeric) on commit drop;
insert into tv_move values
${Object.keys(LAYOUT).map((id) => { const [x, y] = pos(id); return `(${q(id)}, ${x}, ${y})`; }).join(',\n')};
update public.settlements s set x = s.x + (m.x - r.x), y = s.y + (m.y - r.y)
  from public.regions r join tv_move m on m.id = r.id where s.region = r.id;
update public.regions r set x = m.x, y = m.y from tv_move m where m.id = r.id;

-- Roads between every pair of open lands that share a border. A hero already on the road keeps going.
delete from public.region_roads;
insert into public.region_roads (a, b, seconds) values
${roads.map(([a, b, s]) => `(${q(a)}, ${q(b)}, ${s})`).join(',\n')};

insert into public.adventure_log (character_id, kind, body)
select id, 'info', 'The cartographers have redrawn the world: the further from Hearthmoor, the deadlier, in every direction. ${mains.length} new lands and ${provs.length} new provinces lie at the edges.'
  from public.characters;
select public.system_chat('The world map is redrawn: ${mains.length} new lands and ${provs.length} new provinces, and the hardest lands now ring the whole world.');
`);
console.log(out.join('\n'));
