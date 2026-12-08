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
// Smaller provinces: every main land is split up further. Their monsters come from a pool per
// landscape (so they fit the land), the warlord is their own. Positions are found automatically:
// next to their land, at about the distance from Hearthmoor that their level calls for, and as far
// from every other land as possible.
// [id, name, parent, level, place name, description, warlord id, warlord name, damage, warlord flavor]
const SUB = [
  ['hollin_farm', 'Hollin Farm', 'hearthmoor_vale', 2, 'The Hollin Fields', 'A farm the briars took a field at a time. The family left; the scarecrows stayed.', 'old_hob_hollin', 'Old Hob Hollin', 'physical', 'He would not leave his farm. The thorns would not leave him either.'],
  ['quarry_road', 'The Old Quarry Road', 'hearthmoor_vale', 4, 'The Quarry Cut', 'The road the Vale was built from, cut through grey stone and now through thorn.', 'quarry_boss_gresh', 'Quarry Boss Gresh', 'physical', 'He ran the quarry gangs. Now the gangs run with him.'],
  ['mossdeep', 'Mossdeep', 'gloomwood', 6, 'The Moss Halls', 'Moss a foot deep on every trunk and stone. It swallows sound, and sometimes people.', 'the_moss_mother', 'The Moss Mother', 'poison', 'A green mound that breathes. The moss is her hair.'],
  ['lanternglade', 'Lantern Glade', 'gloomwood', 8, 'The Glowing Glade', 'A clearing lit by glowing fungus, beautiful and full of things that like visitors.', 'the_lanternkeeper', 'The Lanternkeeper', 'arcane', 'He tends the glowing caps and the lost who follow them.'],
  ['blackwater', 'Blackwater', 'lisle_fens', 9, 'The Black Pools', 'Pools so dark you cannot see your hand in them. Something big swims below.', 'old_blackjaw', 'Old Blackjaw', 'physical', 'A pike as long as a boat. It has eaten a few.'],
  ['frogmire', 'Frogmire', 'lisle_fens', 11, 'The Croaking Reeds', 'The croaking never stops here, day or night. Some of the frogs are bigger than you.', 'the_toad_king', 'The Toad King', 'poison', 'He wears a crown he swallowed from a passing lord.'],
  ['seal_rocks', 'Seal Rocks', 'saltreach_coast', 11, 'The Seal Skerries', 'Skerries where the seals sing at night, and the songs sound like names.', 'the_selkie_lord', 'The Selkie Lord', 'frost', 'He takes off his seal skin to walk on land. He does not like it to be touched.'],
  ['lantern_point', 'Lantern Point', 'saltreach_coast', 12, "The Wreckers' Light", 'A headland with a lighthouse that shows the wrong way.', 'mad_keeper_ulla', 'Mad Keeper Ulla', 'lightning', 'She keeps the false light burning, and calls the storms to help.'],
  ['briar_downs', 'The Briar Downs', 'thornspire_heights', 14, 'The Thorn Barrows', 'Rolling downs dotted with old barrows, all of them split open from inside.', 'the_barrow_thane', 'The Barrow Thane', 'shadow', 'An old king who did not like his rest disturbed by thorns.'],
  ['stag_ridge', 'Stag Ridge', 'thornspire_heights', 16, 'The High Heath', 'A long heath ridge where the briar stags rut and fight.', 'the_briar_stag', 'The Briar Stag', 'physical', 'Its antlers are thorn branches, and they keep growing.'],
  ['sulphur_springs', 'Sulphur Springs', 'emberfall_caldera', 16, 'The Yellow Pools', 'Boiling yellow pools and a stink that makes your eyes water.', 'the_sulphur_witch', 'The Sulphur Witch', 'poison', 'She bathes in the boiling pools. Her potions are worse.'],
  ['obsidian_flats', 'The Obsidian Flats', 'emberfall_caldera', 18, 'The Glass Fields', 'Black glass to the horizon, sharp enough to cut through a boot.', 'the_obsidian_knight', 'The Obsidian Knight', 'physical', 'A knight in armour of black glass. He has never been cut.'],
  ['bone_wadi', 'Bone Wadi', 'sunscour_barrens', 19, 'The Dry River', 'A dry riverbed full of the bones of whatever tried to drink there last.', 'the_wadi_ghul', 'The Wadi Ghul', 'shadow', 'It waits for the river to come back, and eats what comes looking.'],
  ['caravan_rest', "Caravan's Rest", 'sunscour_barrens', 20, 'The Dead Caravanserai', 'An inn for caravans, empty, with tables still laid.', 'caravan_master_zeyd', 'Caravan Master Zeyd', 'physical', 'He still waits for his last caravan. He will take yours instead.'],
  ['cinder_fields', 'The Cinder Fields', 'ashen_marches', 21, 'The Burnt Farms', 'Farms the Khan burned, still smouldering under the soot.', 'the_ash_reaper', 'The Ash Reaper', 'fire', 'He brings in the Khan\'s harvest. The harvest is ash.'],
  ['warbanner_hill', 'Warbanner Hill', 'ashen_marches', 23, "The Khan's Camp", 'A hill crowned with burned banners, where the Khan musters his riders.', 'the_banner_champion', 'The Banner Champion', 'physical', 'The Khan\'s chosen fighter. He has never lost a duel.'],
  ['snowveil', 'Snowveil', 'rimefang_reach', 23, 'The White Woods', 'A forest buried in snow, so quiet you can hear the cold.', 'the_snow_maiden', 'The Snow Maiden', 'frost', 'She is lovely and cold, and the cold is catching.'],
  ['iceworm_holes', 'The Iceworm Holes', 'rimefang_reach', 25, 'The Bored Ice', 'A plain of ice pocked with round holes. Each hole is a mouth.', 'the_great_iceworm', 'The Great Iceworm', 'frost', 'It bored every hole on the plain. It is always hungry.'],
  ['glowworm_grotto', 'Glowworm Grotto', 'hollow_deep', 27, 'The Starlit Cave', 'A cave roof covered in glowworms like a night sky. The threads hang down to catch you.', 'the_grotto_mother', 'The Grotto Mother', 'poison', 'The biggest glowworm, and the hungriest.'],
  ['dwarfgate', 'Dwarfgate', 'hollow_deep', 28, 'The Broken Gate', 'The great gate of the dwarf halls, broken open from the inside.', 'the_gatewarden', 'The Gatewarden', 'physical', 'A stone guardian still guarding a gate that no longer closes.'],
  ['ghostfen', 'Ghostfen', 'withered_reach', 30, 'The Pale Mire', 'A dead marsh where pale lights walk at night and lead you in.', 'the_pale_bride', 'The Pale Bride', 'shadow', 'She drowned on her wedding day and is still waiting at the altar.'],
  ['ruined_abbey', 'The Ruined Abbey', 'withered_reach', 31, 'The Thorned Cloister', 'An abbey overgrown with black thorn, its bells still ringing for prayers.', 'the_hollow_abbot', 'The Hollow Abbot', 'shadow', 'He prayed to the Thornfather in the end. The Thornfather answered.'],
  ['gale_pass', 'Gale Pass', 'stormcrag_peaks', 31, 'The Howling Notch', 'A notch in the mountains where the wind never stops and throws men off the cliff.', 'the_gale_lord', 'The Gale Lord', 'lightning', 'A spirit of the wind that thinks the pass is his.'],
  ['raven_eyrie', 'Raven Eyrie', 'stormcrag_peaks', 33, 'The Storm Nests', 'Cliff nests of the storm ravens, high in the cloud.', 'the_storm_roc', 'The Storm Roc', 'lightning', 'A bird big enough to carry off a horse, wreathed in lightning.'],
  ['geode_hollow', 'Geode Hollow', 'crystal_wastes', 35, 'The Open Geode', 'A geode the size of a valley, split open, glittering inside.', 'the_geode_heart', 'The Geode Heart', 'arcane', 'The crystal at the centre of the geode. It is alive, and it does not want to be mined.'],
  ['resonant_vale', 'The Resonant Vale', 'crystal_wastes', 36, 'The Humming Meadow', 'A meadow of crystal grass that hums when the wind blows. The hum gets in your bones.', 'the_cantor', 'The Cantor', 'arcane', 'He leads the Choir\'s song. His voice breaks glass and men.'],
  ['rotting_lake', 'The Rotting Lake', 'blightmarsh', 34, 'The Green Water', 'A lake thick and green with rot. Bubbles rise and burst into spores.', 'the_lake_bloater', 'The Lake Bloater', 'poison', 'A drowned giant, bloated with rot, rising out of the lake.'],
  ['maggot_mounds', 'The Maggot Mounds', 'blightmarsh', 35, 'The Writhing Hills', 'Low hills that move. The hills are maggots.', 'the_grub_prince', 'The Grub Prince', 'poison', 'The Plague Mother\'s favourite son, fat and spoiled.'],
  ['sunken_oasis', 'The Sunken Oasis', 'glass_sea', 36, 'The Glass Spring', 'An oasis turned to glass, water and palms and all.', 'the_oasis_djinn', 'The Oasis Djinn', 'arcane', 'Bound to the spring when it turned to glass. It wants out.'],
  ['sandglass_city', 'Sandglass City', 'glass_sea', 37, 'The Hourglass Streets', 'A city where time runs like sand. You can lose years in an afternoon.', 'the_timekeeper', 'The Timekeeper', 'arcane', 'He keeps the great hourglass. Every grain is a life.'],
  ['frostfang_peaks', 'Frostfang Peaks', 'frozen_crown', 37, 'The Fang Spires', 'Ice spires as sharp as teeth, and the wind howls between them.', 'the_frostfang_yeti', 'The Frostfang Yeti', 'frost', 'The king of the yetis, white and huge.'],
  ['glacier_maw', 'Glacier Maw', 'frozen_crown', 38, 'The Ice Throat', 'A crack in the glacier like an open mouth, breathing cold.', 'the_maw', 'The Maw', 'frost', 'The glacier itself, hungry.'],
  ['ashen_cauldron', 'The Ashen Cauldron', 'ember_deeps', 38, 'The Boiling Pit', 'A crater of boiling stone that bubbles and spits.', 'the_cauldron_fiend', 'The Cauldron Fiend', 'fire', 'Something that lives in the boiling stone and likes to be fed.'],
  ['molten_falls', 'The Molten Falls', 'ember_deeps', 39, 'The Falls of Fire', 'A waterfall of molten rock pouring into the deep.', 'the_falls_titan', 'The Falls Titan', 'fire', 'A giant who stands in the falls and lets the fire run over him.'],
];
// [id, name, damage, archetype] per landscape
const POOL = {
  meadow: [['thorn_rabbit', 'Thorn Rabbit', 'physical', 'glass'], ['field_bogle', 'Field Bogle', 'shadow', 'avg'], ['quarry_mole', 'Quarry Mole', 'physical', 'tank'],
    ['hedge_boar', 'Hedge Boar', 'physical', 'tank'], ['stray_footpad', 'Stray Footpad', 'physical', 'glass'], ['nettle_sprite', 'Nettle Sprite', 'poison', 'avg']],
  fungal: [['puffcap_creeper', 'Puffcap Creeper', 'poison', 'avg'], ['moss_hound', 'Moss Hound', 'poison', 'glass'], ['shelfback_tortoise', 'Shelfback Tortoise', 'physical', 'tank'],
    ['glimmer_moth', 'Glimmer Moth', 'arcane', 'glass'], ['rot_ogre', 'Rot Ogre', 'poison', 'tank'], ['spore_bat', 'Spore Bat', 'poison', 'glass'],
    ['mycelid_scout', 'Mycelid Scout', 'poison', 'avg'], ['inkcap_ghoul', 'Inkcap Ghoul', 'shadow', 'avg'], ['gnarl_treant', 'Gnarl Treant', 'physical', 'tank'],
    ['weaver_spider', 'Weaver Spider', 'poison', 'glass'], ['bloat_slug', 'Bloat Slug', 'poison', 'tank'], ['lumen_wisp', 'Lumen Wisp', 'arcane', 'avg']],
  fen: [['black_pike', 'Black Pike', 'physical', 'glass'], ['leech_swarm', 'Leech Swarm', 'poison', 'avg'], ['bog_turtle', 'Bog Turtle', 'physical', 'tank'],
    ['marsh_wisp', 'Marsh Wisp', 'arcane', 'glass'], ['giant_croaker', 'Giant Croaker', 'poison', 'tank'], ['reed_hag', 'Reed Hag', 'shadow', 'avg']],
  coast: [['selkie', 'Selkie', 'frost', 'avg'], ['bull_seal', 'Bull Seal', 'physical', 'tank'], ['lamp_moth', 'Lamp Moth', 'fire', 'glass'],
    ['wrecker', 'Wrecker', 'physical', 'glass'], ['brine_crab', 'Brine Crab', 'physical', 'tank'], ['storm_petrel', 'Storm Petrel', 'lightning', 'avg']],
  highland: [['barrow_wight', 'Barrow Wight', 'shadow', 'avg'], ['heath_wolf', 'Heath Wolf', 'physical', 'glass'], ['briar_ram', 'Briar Ram', 'physical', 'tank'],
    ['gorse_sprite', 'Gorse Sprite', 'poison', 'glass'], ['walking_stone', 'Walking Stone', 'physical', 'tank'], ['hill_bandit', 'Hill Bandit', 'physical', 'avg']],
  volcano: [['sulphur_toad', 'Sulphur Toad', 'poison', 'tank'], ['fume_imp', 'Fume Imp', 'fire', 'glass'], ['obsidian_beetle', 'Obsidian Beetle', 'physical', 'tank'],
    ['ember_bat', 'Ember Bat', 'fire', 'glass'], ['slag_crawler', 'Slag Crawler', 'fire', 'avg'], ['pyre_cultist', 'Pyre Cultist', 'fire', 'avg'],
    ['basalt_brute', 'Basalt Brute', 'physical', 'tank'], ['flame_serpent', 'Flame Serpent', 'fire', 'glass'], ['cauldron_imp', 'Cauldron Imp', 'fire', 'avg'],
    ['char_hound', 'Char Hound', 'fire', 'glass'], ['magma_slime', 'Magma Slime', 'fire', 'tank'], ['ash_drake', 'Ash Drake', 'fire', 'avg']],
  desert: [['wadi_jackal', 'Wadi Jackal', 'physical', 'glass'], ['dune_ghul', 'Dune Ghul', 'shadow', 'avg'], ['caravan_ghost', 'Caravan Ghost', 'shadow', 'avg'],
    ['sand_wurm', 'Sand Wurm', 'physical', 'tank'], ['sun_beetle', 'Sun Beetle', 'fire', 'tank'], ['mirage_cat', 'Mirage Cat', 'arcane', 'glass'],
    ['hourglass_golem', 'Hourglass Golem', 'arcane', 'tank'], ['dust_wraith', 'Dust Wraith', 'shadow', 'glass'], ['sand_raider', 'Sand Raider', 'physical', 'avg'],
    ['glass_viper', 'Glass Viper', 'poison', 'glass'], ['sun_hawk', 'Sun Hawk', 'fire', 'avg'], ['dune_crawler', 'Dune Crawler', 'poison', 'tank']],
  ash: [['ash_thrall', 'Ash Thrall', 'fire', 'avg'], ['cinder_jackal', 'Cinder Jackal', 'fire', 'glass'], ['banner_guard', 'Banner Guard', 'physical', 'tank'],
    ['burnt_scarecrow', 'Burnt Scarecrow', 'fire', 'avg'], ['khan_war_hound', 'Khan War Hound', 'physical', 'glass'], ['smoke_wight', 'Smoke Wight', 'shadow', 'avg']],
  ice: [['rime_wolf', 'Rime Wolf', 'frost', 'glass'], ['iceworm', 'Iceworm', 'frost', 'tank'], ['snow_wraith', 'Snow Wraith', 'frost', 'avg'],
    ['yeti', 'Yeti', 'physical', 'tank'], ['ice_bear', 'Ice Bear', 'physical', 'tank'], ['frost_sprite', 'Frost Sprite', 'arcane', 'glass'],
    ['tundra_elk', 'Tundra Elk', 'physical', 'avg'], ['glacier_crawler', 'Glacier Crawler', 'frost', 'tank'], ['sleet_harpy', 'Sleet Harpy', 'frost', 'glass'],
    ['frozen_dead', 'Frozen Dead', 'frost', 'avg'], ['hoar_spider', 'Hoar Spider', 'frost', 'glass'], ['icicle_golem', 'Icicle Golem', 'frost', 'tank']],
  cavern: [['glowworm_swarm', 'Glowworm Swarm', 'poison', 'glass'], ['cave_lurker', 'Cave Lurker', 'shadow', 'avg'], ['rock_golem', 'Rock Golem', 'physical', 'tank'],
    ['dwarf_ghost', 'Dwarf Ghost', 'shadow', 'avg'], ['deep_bat', 'Deep Bat', 'physical', 'glass'], ['gate_construct', 'Gate Construct', 'physical', 'tank']],
  wither: [['pale_mourner', 'Pale Mourner', 'shadow', 'avg'], ['ghost_light', 'Ghost Light', 'arcane', 'glass'], ['mire_corpse', 'Mire Corpse', 'shadow', 'tank'],
    ['hollow_monk', 'Hollow Monk', 'shadow', 'avg'], ['thorn_nun', 'Thorn Nun', 'poison', 'glass'], ['bell_gargoyle', 'Bell Gargoyle', 'physical', 'tank']],
  storm: [['gale_spirit', 'Gale Spirit', 'lightning', 'glass'], ['roc_fledgling', 'Roc Fledgling', 'physical', 'avg'], ['thunder_goat', 'Thunder Goat', 'lightning', 'tank'],
    ['storm_raven', 'Storm Raven', 'lightning', 'glass'], ['cloud_giant', 'Cloud Giant', 'lightning', 'tank'], ['static_wisp', 'Static Wisp', 'lightning', 'avg']],
  crystal: [['geode_crab', 'Geode Crab', 'physical', 'tank'], ['humming_moth', 'Humming Moth', 'arcane', 'glass'], ['crystal_wolf', 'Crystal Wolf', 'arcane', 'avg'],
    ['resonant_golem', 'Resonant Golem', 'arcane', 'tank'], ['shard_sprite', 'Shard Sprite', 'arcane', 'glass'], ['prism_snake', 'Prism Snake', 'arcane', 'avg']],
};
const TERRAIN = { hearthmoor_vale: 'meadow', gloomwood: 'fungal', lisle_fens: 'fen', saltreach_coast: 'coast', thornspire_heights: 'highland',
  emberfall_caldera: 'volcano', sunscour_barrens: 'desert', ashen_marches: 'ash', rimefang_reach: 'ice', hollow_deep: 'cavern',
  withered_reach: 'wither', stormcrag_peaks: 'storm', crystal_wastes: 'crystal', blightmarsh: 'fungal', glass_sea: 'desert',
  frozen_crown: 'ice', ember_deeps: 'volcano' };
{
  const used = {};
  for (const [id, name, parent, L, place, desc, bid, bname, bdmg, bflavor] of SUB) {
    const t = TERRAIN[parent];
    const k = (used[t] = (used[t] ?? -1) + 1);
    const mons = [0, 1, 2].map((j) => {
      const [mid, mname, dmg, arch] = POOL[t][(k * 3 + j) % POOL[t].length];
      return [`${mid}_${id}`.slice(0, 60), mname, dmg, arch, null];
    });
    NEW.push({ id, parent, name, L, desc, places: [{ id: id + '_place', name: place, L, desc, mons, boss: [bid, bname, bdmg, bflavor] }] });
  }
}

// ---------------------------------------------------------------------------
// The whole layout is spread a little (×SCALE) to make room for the smaller provinces.
const SCALE = 1.25;
const PLACED = {};
for (const [id, [a, r]] of Object.entries(LAYOUT)) {
  const t = (a * Math.PI) / 180;
  PLACED[id] = [Math.round(r * SCALE * Math.cos(t) * 100) / 100, Math.round(-r * SCALE * Math.sin(t) * 100) / 100];
}
// Which realm each existing land starts in (its own id for a main land).
const REALM = { millbrook: 'hearthmoor_vale', eastmarch: 'hearthmoor_vale', southwatch_keep: 'hearthmoor_vale', webhollow: 'gloomwood',
  rotmire: 'gloomwood', deepshade: 'gloomwood', witchwood: 'gloomwood', sedgemoor: 'lisle_fens', gull_isles: 'saltreach_coast',
  drowned_bay: 'saltreach_coast', smugglers_cove: 'saltreach_coast', hedgekeep: 'thornspire_heights', ashfall_ridge: 'emberfall_caldera',
  cinder_plain: 'emberfall_caldera', mirage_oasis: 'sunscour_barrens', scorpion_flats: 'sunscour_barrens', salt_pans: 'sunscour_barrens',
  khans_road: 'ashen_marches', burned_steppe: 'ashen_marches', frostwolf_pass: 'rimefang_reach', hoarfrost_fjord: 'rimefang_reach',
  deepdelve: 'hollow_deep', gallows_moor: 'withered_reach', black_orchard: 'withered_reach', prism_fields: 'crystal_wastes',
  shardmere: 'crystal_wastes', skyreach: 'stormcrag_peaks', thunder_crag: 'stormcrag_peaks', sporefall: 'blightmarsh',
  mirror_dunes: 'glass_sea', rimeheart: 'frozen_crown', wyrmscar: 'ember_deeps' };
const realmOf = (id) => REALM[id] ?? id;
// Place each smaller province: next to its land, at the distance its level calls for, away from the rest.
for (const [id, , parent, L] of SUB) {
  const [px, py] = PLACED[parent];
  const want = SCALE * (1 + L / 6);
  let best = null, bestScore = -Infinity;
  for (let d = 1.3; d <= 2.3; d += 0.1)
    for (let a = 0; a < 360; a += 6) {
      const x = px + d * Math.cos((a * Math.PI) / 180), y = py - d * Math.sin((a * Math.PI) / 180);
      let near = Infinity, nearId = null;
      for (const [o, [ox, oy]] of Object.entries(PLACED)) {
        const dd = Math.hypot(x - ox, y - oy);
        if (dd < near) [near, nearId] = [dd, o];
      }
      if (near < 1.2) continue;
      const score = Math.min(near, 1.8) - 0.6 * Math.abs(Math.hypot(x, y) - want) - (realmOf(nearId) === parent ? 0 : 0.4);
      if (score > bestScore) [best, bestScore] = [[Math.round(x * 100) / 100, Math.round(y * 100) / 100], score];
    }
  if (!best) throw new Error('no room for ' + id);
  PLACED[id] = best;
  REALM[id] = parent;
}
const pos = (id) => PLACED[id];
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
const ids = Object.keys(PLACED).filter((id) => !SEALED.has(id));
const P = PLACED;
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
const all = Object.keys(PLACED); // sealed lands take part in the borders too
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
${Object.keys(PLACED).map((id) => { const [x, y] = pos(id); return `(${q(id)}, ${x}, ${y})`; }).join(',\n')};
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
