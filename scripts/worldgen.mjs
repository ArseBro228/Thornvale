// Generates supabase/migrations/0032_big_world.sql: eight new lands for the world map, each with two
// places, themed monsters (the monsters match the land: fire beasts in the volcano, frost in the ice),
// a boss per place with its own item, settlement guards, roads and a new layout for every land.
//
//   node scripts/worldgen.mjs > supabase/migrations/0032_big_world.sql
//
// Monster stats follow the average of the existing monsters of the same level and kind
// (taken from the live content at v0.4.6), with a small tilt per archetype.

// Average normal / aggressive / boss HP and attack by level, from the content as of v0.4.6.
const NORMAL = {1:[141,13],2:[171,25],3:[209,30],4:[319,36],5:[313,50],6:[460,48],7:[555,56],8:[511,69],9:[652,71],10:[857,81],11:[854,78],12:[782,104],13:[1144,88],14:[1155,100],15:[1219,112],16:[1232,110],17:[1681,110],18:[2023,102],19:[1431,143],20:[2060,121],21:[1813,136],22:[3040,102],23:[2734,129],24:[2502,158],25:[3702,124],26:[3306,154],27:[3007,188],28:[4423,146],29:[3928,181],30:[3554,219],31:[5203,170],32:[4600,210],33:[4144,254],34:[6041,196],35:[5574,240],36:[5307,264],37:[4442,315],38:[7252,232],39:[6664,285],40:[6318,325]};
const AGGR = {4:[408,47],6:[626,62],8:[860,78],11:[1255,101],12:[1394,108],15:[1824,126],17:[2113,138],20:[2516,155],25:[3999,175],28:[4776,206],31:[5619,240],34:[6525,276],37:[7495,315],41:[8888,369]};
const BOSS = {5:[870,39],9:[1830,66],12:[2790,86],13:[3149,94],18:[5312,125],21:[6874,146],26:[10915,185],29:[12968,217],32:[15185,252],35:[17568,289],38:[20114,328],42:[23764,384]};

/** Linear interpolation in a level table; extrapolates from the last two points. */
function lerp(table, lvl) {
  const ks = Object.keys(table).map(Number).sort((a, b) => a - b);
  let i = ks.findIndex((k) => k >= lvl);
  if (i === -1) i = ks.length - 1;
  if (i === 0) i = 1;
  const [a, b] = [ks[i - 1], ks[i]];
  const t = (lvl - a) / (b - a);
  return table[a].map((v, j) => v + (table[b][j] - v) * t);
}
// Smooth the noisy normal table a little: average with neighbours.
function normal(lvl) {
  const pts = [lvl - 1, lvl, lvl + 1].filter((l) => NORMAL[l]).map((l) => NORMAL[l]);
  return [0, 1].map((j) => pts.reduce((a, p) => a + p[j], 0) / pts.length);
}
const ARCH = { tank: [1.3, 0.82], glass: [0.78, 1.22], avg: [1, 1] };

// Resistances per damage type of a theme: what the monsters shrug off and what hurts them.
const RES = {
  poison: { poison: 0.4, fire: -0.25 },
  shadow: { shadow: 0.4, arcane: -0.25 },
  fire: { fire: 0.4, frost: -0.3 },
  frost: { frost: 0.45, fire: -0.3 },
  lightning: { lightning: 0.45, poison: -0.2 },
  arcane: { arcane: 0.4, physical: -0.15 },
  physical: { physical: 0.15, lightning: -0.2 },
};

// ---------------------------------------------------------------------------
// The lands. Levels: place 1 has monsters L..L+3, an ambusher at L+4 and a boss at L+5;
// place 2 starts at L+3. Positions are world map steps (the Vale is at 0,0; north is up).
// ---------------------------------------------------------------------------
const LANDS = [
  {
    id: 'gloomwood', name: 'The Gloomwood', terrain: 'fungal', L: 5, x: -2.6, y: 0.8, color: '#7a9a5a',
    desc: 'A forest that never lets the sun all the way down. Fungus glows where the light should be, and webs hang between the trunks like curtains.',
    note: 'The Mycelian Queen grows under every root. The whole wood is one of her thoughts.',
    places: [
      { id: 'gloomwood_edge', name: 'Gloomwood Edge', desc: 'The first trees, where the hedges of the Vale give up and the web begins.',
        mons: [
          ['webspinner', 'Webspinner', 'poison', 'glass', 'Eight eyes, all of them on you.'],
          ['glowcap_shambler', 'Glowcap Shambler', 'poison', 'tank', 'A walking mound of mushrooms. It glows when it is angry.'],
          ['gloom_moth', 'Gloom Moth', 'shadow', 'glass', 'Its wings drink the light around it.'],
          ['barkskin_boar', 'Barkskin Boar', 'physical', 'tank', 'Moss grows on its back, and it does not notice.'],
        ],
        aggr: ['silkwidow', 'Silkwidow', 'poison', 'She waits above the path and drops on the slow.'],
        boss: ['old_rootfang', 'Old Rootfang', 'physical', 'The boar the hunters of the Vale stopped talking about.',
          { id: 'rootfang_tusk', name: 'Rootfang Tusk', from: 'ghastly_millstone', flavor: 'Still warm, somehow.' }] },
      { id: 'spore_hollows', name: 'The Spore Hollows', desc: 'Sunken glades thick with spore-fog. Breathe shallow.',
        mons: [
          ['sporeling', 'Sporeling', 'poison', 'avg', 'Small, round, and full of something you should not breathe.'],
          ['fungal_husk', 'Fungal Husk', 'poison', 'tank', 'Once a woodcutter. Now mostly mushroom.'],
          ['myconid_shaman', 'Myconid Shaman', 'shadow', 'glass', 'It chants in puffs of coloured dust.'],
          ['pale_crawler', 'Pale Crawler', 'shadow', 'avg', 'It has never seen daylight and does not want to.'],
        ],
        aggr: ['rot_lurker', 'Rot Lurker', 'poison', 'It sleeps in the leaf-litter until something warm steps on it.'],
        boss: ['mycelian_queen', 'The Mycelian Queen', 'poison', 'She is the forest floor, and the forest floor is hungry.',
          { id: 'spore_crown', name: "Queen's Spore Crown", from: 'cauldron_charm', flavor: 'It whispers to the roots when you walk.' }] },
    ],
  },
  {
    id: 'saltreach_coast', name: 'The Saltreach Coast', terrain: 'coast', L: 10, x: 3.2, y: 1.4, color: '#5f93b0',
    desc: 'Where the valley runs down to the grey sea. Wrecks line the strand, and the tide brings in more than driftwood.',
    note: 'The Tide Mother calls the drowned up the beach at every high water, and they answer.',
    places: [
      { id: 'wreckers_strand', name: "Wreckers' Strand", desc: 'A beach of broken hulls and lantern posts. Somebody lit false lights here once.',
        mons: [
          ['shell_crab', 'Shellback Crab', 'physical', 'tank', 'The size of a cart and twice as stubborn.'],
          ['drowned_deckhand', 'Drowned Deckhand', 'frost', 'avg', 'Still coiling a rope that is not there.'],
          ['gull_harpy', 'Gull Harpy', 'physical', 'glass', 'Half bird, half fishwife, all screaming.'],
          ['tide_cultist', 'Tidecaller Cultist', 'frost', 'glass', 'He sings to the sea, and the sea sings back cold.'],
        ],
        aggr: ['brine_shark', 'Brine Shark', 'physical', 'It comes up the wet sand faster than a shark should.'],
        boss: ['captain_saltbones', 'Captain Saltbones', 'physical', 'He lit the false lights. The sea kept him for it.',
          { id: 'saltbones_cutlass', name: "Saltbones' Cutlass", from: 'pale_cleaver', flavor: 'Crusted with salt that never washes off.' }] },
      { id: 'siren_rocks', name: 'The Siren Rocks', desc: 'Black rocks off the point, and a song that carries over the water at dusk.',
        mons: [
          ['siren', 'Siren', 'arcane', 'glass', 'Her song is the last thing most sailors heard.'],
          ['kelp_horror', 'Kelp Horror', 'poison', 'tank', 'A knot of weed that learned to grab.'],
          ['reef_stalker', 'Reef Stalker', 'physical', 'avg', 'Coral-armoured and patient as the tide.'],
          ['stormgull_flock', 'Stormgull Flock', 'lightning', 'glass', 'Where they wheel, lightning follows.'],
        ],
        aggr: ['deepwater_eel', 'Deepwater Eel', 'lightning', 'It lights up the rock pools a heartbeat before it bites.'],
        boss: ['tide_mother', 'The Tide Mother', 'frost', 'Older than the coast. She remembers when the valley was sea.',
          { id: 'tide_pearl', name: 'Pearl of the Tide Mother', from: 'cauldron_charm', flavor: 'You can hear the sea in it. The sea can hear you.' }] },
    ],
  },
  {
    id: 'emberfall_caldera', name: 'The Emberfall Caldera', terrain: 'volcano', L: 15, x: -2.8, y: -1.8, color: '#d0583a',
    desc: 'A broken mountain that still burns inside. Rivers of slag run down its flanks, and the air tastes of brimstone.',
    note: 'The Molten Matriarch lies in the lava lake at the heart of the mountain. The fire-beasts are her brood.',
    places: [
      { id: 'cinder_slopes', name: 'The Cinder Slopes', desc: 'Black glass and grey ash, and vents that breathe fire without warning.',
        mons: [
          ['magma_hound', 'Magma Hound', 'fire', 'avg', 'Its paw prints smoke for an hour.'],
          ['cinder_imp', 'Cinder Imp', 'fire', 'glass', 'Small, quick, and laughing as it burns you.'],
          ['obsidian_beetle', 'Obsidian Beetle', 'physical', 'tank', 'A shell of volcanic glass. Swords skid off it.'],
          ['ash_salamander', 'Ash Salamander', 'fire', 'avg', 'It swims through hot ash like water.'],
        ],
        aggr: ['lava_wyrmling', 'Lava Wyrmling', 'fire', 'It bursts out of the slag where you least expect.'],
        boss: ['slag_titan', 'The Slag Titan', 'fire', 'A giant of cooling rock with a furnace for a heart.',
          { id: 'slagplate', name: 'Slagplate', from: 'wardenbriar_plate', flavor: 'Cooled lava, hammered thin. It is still warm.' }] },
      { id: 'molten_heart', name: 'The Molten Heart', desc: 'The caldera floor: a lake of fire under a sky of smoke.',
        mons: [
          ['fire_elemental', 'Fire Elemental', 'fire', 'avg', 'A flame that decided to walk.'],
          ['brimstone_fiend', 'Brimstone Fiend', 'fire', 'glass', 'It smells of rotten eggs and burning hair.'],
          ['obsidian_golem', 'Obsidian Golem', 'physical', 'tank', 'Black glass, shaped like a man by something that had only heard of men.'],
          ['flamewing_drake', 'Flamewing Drake', 'fire', 'avg', 'Wings of fire, and a temper to match.'],
        ],
        aggr: ['eruption_spawn', 'Eruption Spawn', 'fire', 'Born when the mountain coughs. It hates everything cooler than itself.'],
        boss: ['molten_matriarch', 'The Molten Matriarch', 'fire', 'Mother of every fire-beast on the mountain.',
          { id: 'ember_staff', name: "Matriarch's Ember Staff", from: 'hagthorn_wand', flavor: 'A coal at its tip that never goes out.' }] },
    ],
  },
  {
    id: 'sunscour_barrens', name: 'The Sunscour Barrens', terrain: 'desert', L: 18, x: 5.4, y: -0.8, color: '#d2a24c',
    desc: 'Dunes past the eastern hills, under a sun that does not care. A temple lies buried somewhere beneath the sand.',
    note: 'The Sun-Eaten Prince rules from under the sand. His tomb was sealed from the inside.',
    places: [
      { id: 'dune_sea', name: 'The Dune Sea', desc: 'Sand to the horizon, shifting every night. The bones of caravans poke through.',
        mons: [
          ['sand_scorpion', 'Sand Scorpion', 'poison', 'avg', 'You hear it only when it is too late to move your foot.'],
          ['dune_jackal', 'Dune Jackal', 'physical', 'glass', 'Thin, fast, and always in threes.'],
          ['sunscour_nomad', 'Sunscour Nomad', 'physical', 'avg', 'He knows where the water is, and he will not share.'],
          ['dust_devil', 'Dust Devil', 'lightning', 'glass', 'A whirlwind with a mind and static in its teeth.'],
        ],
        aggr: ['sand_wyrm', 'Sand Wyrm', 'physical', 'The dunes move against the wind. Then they open.'],
        boss: ['queen_venomtail', 'Queen Venomtail', 'poison', 'A scorpion the size of a house, and she guards her brood.',
          { id: 'venomtail_stinger', name: 'Venomtail Stinger', from: 'wardens_oath', flavor: 'Still wet with something you should not touch.' }] },
      { id: 'buried_temple', name: 'The Buried Temple', desc: 'Pillars rising out of the sand, and stairs that go down into cool dark.',
        mons: [
          ['wrapped_dead', 'Wrapped Dead', 'shadow', 'tank', 'Bound in linen and old prayers. Neither holds.'],
          ['sun_priest', 'Sun Priest Revenant', 'fire', 'glass', 'He still says the morning prayers, and they still burn.'],
          ['tomb_asp', 'Tomb Asp', 'poison', 'glass', 'Gold-scaled and quick as a lie.'],
          ['sandstone_guardian', 'Sandstone Guardian', 'physical', 'tank', 'A statue that was told to guard the door, and never told to stop.'],
        ],
        aggr: ['robbers_ghost', "Tomb Robber's Ghost", 'shadow', 'He never found the way out. He hopes you will show him.'],
        boss: ['sun_eaten_prince', 'The Sun-Eaten Prince', 'arcane', 'He asked the sun for eternal life. The sun answered.',
          { id: 'sun_diadem', name: 'Sun-Eaten Diadem', from: 'crown_of_roots', flavor: 'Gold that is warm even in the dark.' }] },
    ],
  },
  {
    id: 'rimefang_reach', name: 'The Rimefang Reach', terrain: 'ice', L: 22, x: -5.2, y: -3.2, color: '#7fb6d6',
    desc: 'The frozen west, where the mountains keep their winter all year. Wolves howl on the ice shelf, and old jarls sleep in the glacier.',
    note: 'The White Silence came with the long winter, and the long winter never left.',
    places: [
      { id: 'frostmere_shelf', name: 'The Frostmere Shelf', desc: 'A frozen lake as wide as the Vale. Something moves under the ice.',
        mons: [
          ['frost_wolf', 'Frost Wolf', 'frost', 'avg', 'White fur, blue eyes, and breath like a blizzard.'],
          ['ice_troll', 'Ice Troll', 'frost', 'tank', 'It heals as fast as you can cut, as long as it stays cold.'],
          ['rime_wraith', 'Rime Wraith', 'frost', 'glass', 'A ghost of someone who froze on the ice, still looking for the shore.'],
          ['snowdrift_ogre', 'Snowdrift Ogre', 'physical', 'tank', 'It sits so still in the snow that you walk right up to it.'],
        ],
        aggr: ['icefang_alpha', 'Icefang Alpha', 'frost', 'The leader of the pack. It hunts what the pack leaves behind.'],
        boss: ['hrimgar', 'Hrimgar the Rime Jarl', 'frost', 'A jarl who swore to hold the ice until spring. Spring never came.',
          { id: 'jarls_frostbrand', name: "Jarl's Frostbrand", from: 'sword_22', flavor: 'Frost creeps up the blade in a warm room.' }] },
      { id: 'glacier_tombs', name: 'The Glacier Tombs', desc: 'Halls cut into the blue ice, where the old jarls lie with their swords.',
        mons: [
          ['frozen_huskarl', 'Frozen Huskarl', 'frost', 'avg', 'Still in his mail, still loyal, still frozen to the bone.'],
          ['ice_witch', 'Ice Witch', 'frost', 'glass', 'She breathes on you, and you stop feeling your hands.'],
          ['glacial_golem', 'Glacial Golem', 'physical', 'tank', 'A mountain of blue ice that walks.'],
          ['shiver_bat', 'Shiver Bat', 'shadow', 'glass', 'It hangs in the ice halls by the thousand.'],
        ],
        aggr: ['avalanche_wurm', 'Avalanche Wurm', 'frost', 'You hear the rumble. Then the snow opens its mouth.'],
        boss: ['white_silence', 'The White Silence', 'frost', 'Not a beast, not a ghost. The cold itself, given a shape.',
          { id: 'silence_mantle', name: 'Mantle of the White Silence', from: 'plate_28', flavor: 'Wearing it, you cannot hear your own heart.' }] },
    ],
  },
  {
    id: 'hollow_deep', name: 'The Hollow Deep', terrain: 'cavern', L: 26, x: 3.0, y: -3.8, color: '#8a7a6a',
    desc: 'Caves that run under half the valley. The dwarves who dug the lowest halls left in a hurry, and something moved in.',
    note: 'The Last Forgemaster still works the forge below. Nobody knows what he is making.',
    places: [
      { id: 'echo_caves', name: 'The Echo Caves', desc: 'Every sound comes back to you three times. The third time it is not your voice.',
        mons: [
          ['blind_crawler', 'Blind Crawler', 'physical', 'avg', 'No eyes, and it does not need any.'],
          ['hollow_troll', 'Hollow Troll', 'physical', 'tank', 'It has lived in the dark so long it forgot the word for sun.'],
          ['gloomshriek_bat', 'Gloomshriek Bat', 'shadow', 'glass', 'Its scream puts out torches.'],
          ['deep_ooze', 'Deep Ooze', 'poison', 'tank', 'It eats what falls down the shafts. Sometimes it climbs.'],
        ],
        aggr: ['stalactite_lurker', 'Stalactite Lurker', 'physical', 'It looks exactly like a stalactite. Until it drops.'],
        boss: ['grubmother', 'The Grubmother', 'poison', 'Pale, swollen, and surrounded by her children.',
          { id: 'grub_carapace', name: "Grubmother's Carapace", from: 'plate_28', flavor: 'Light as bark, hard as iron, and it smells.' }] },
      { id: 'underforge', name: 'The Lost Underforge', desc: 'Dwarf halls far below, where the forges still glow with no one to tend them.',
        mons: [
          ['deep_revenant', 'Deep Revenant', 'shadow', 'avg', 'A dwarf who would not leave his post, even after death.'],
          ['rune_construct', 'Rune Construct', 'arcane', 'tank', 'Iron and old runes. One of them still says "obey".'],
          ['forgefire_spirit', 'Forgefire Spirit', 'fire', 'glass', 'The forge fire, still burning, still hungry for work.'],
          ['ironbound_sentinel', 'Ironbound Sentinel', 'physical', 'tank', 'It has stood at the door for three hundred years.'],
        ],
        aggr: ['delvers_bane', "Delver's Bane", 'shadow', 'What the dwarves dug too deep and found.'],
        boss: ['last_forgemaster', 'The Last Forgemaster', 'fire', 'He is still making something. It is almost finished.',
          { id: 'forgemaster_hammer', name: "Forgemaster's Hammer", from: 'sword_28', flavor: 'It rings like a bell when it hits.' }] },
    ],
  },
  {
    id: 'stormcrag_peaks', name: 'The Stormcrag Peaks', terrain: 'storm', L: 30, x: -4.4, y: -6.6, color: '#7c7fb8',
    desc: 'The highest peaks in the north-west, wrapped in cloud. Lightning strikes the same rock a hundred times a night.',
    note: 'Skyrender nests at the top of the storm. The storm is her breath.',
    places: [
      { id: 'thunder_steps', name: 'The Thunder Steps', desc: 'A stair of broken rock up into the cloud, struck black by lightning.',
        mons: [
          ['thunder_harpy', 'Thunder Harpy', 'lightning', 'glass', 'Her feathers crackle. So does her laugh.'],
          ['thunderhorn_ram', 'Thunderhorn Ram', 'physical', 'tank', 'When it charges, it sounds like thunder. Then it hits like it too.'],
          ['spark_wisp', 'Spark Wisp', 'lightning', 'glass', 'A little ball of lightning that follows climbers.'],
          ['cliff_gryphon', 'Cliff Gryphon', 'physical', 'avg', 'It drops its prey from a great height, then lands to eat.'],
        ],
        aggr: ['stormbound_roc', 'Stormbound Roc', 'lightning', 'A bird so big its shadow feels like night.'],
        boss: ['the_thunderhead', 'The Thunderhead', 'lightning', 'A giant made of cloud and fury, standing on the peak.',
          { id: 'thunderhead_talisman', name: 'Thunderhead Talisman', from: 'ring_28', flavor: 'Your hair stands up when you hold it.' }] },
      { id: 'eye_of_storm', name: 'The Eye of the Storm', desc: 'The peak, in the still heart of the storm. Everything else is lightning.',
        mons: [
          ['lightning_elemental', 'Lightning Elemental', 'lightning', 'avg', 'A bolt that did not stop.'],
          ['stormcaller', 'Stormcaller Hermit', 'lightning', 'glass', 'He climbed up here to be alone with the storm. It listens to him.'],
          ['tempest_drake', 'Tempest Drake', 'lightning', 'avg', 'It rides the wind like a ship rides the waves.'],
          ['crag_giant', 'Crag Giant', 'physical', 'tank', 'It throws boulders the way you throw pebbles.'],
        ],
        aggr: ['living_thunderbolt', 'Living Thunderbolt', 'lightning', 'You see the flash. You never hear the bang.'],
        boss: ['skyrender', 'Skyrender', 'lightning', 'The storm dragon. When she opens her wings, the sky tears.',
          { id: 'skyrender_bow', name: "Skyrender's Bow", from: 'bow_34', flavor: 'Strung with a thread of lightning.' }] },
    ],
  },
  {
    id: 'crystal_wastes', name: 'The Crystal Wastes', terrain: 'crystal', L: 34, x: 5.0, y: -5.8, color: '#b07cd8',
    desc: 'A plain of singing crystal in the far north-east, where the old magic of the valley leaked out of the ground and set hard.',
    note: 'The Choir Eternal sings in the spires. If the song stops, nobody knows what happens.',
    places: [
      { id: 'shard_fields', name: 'The Shard Fields', desc: 'Crystals as tall as trees, humming in the wind. Every one is sharp.',
        mons: [
          ['crystal_scuttler', 'Crystal Scuttler', 'physical', 'tank', 'A crab of living crystal. It chimes when it walks.'],
          ['prism_wisp', 'Prism Wisp', 'arcane', 'glass', 'It splits the light into colours that hurt.'],
          ['shardback_lizard', 'Shardback Lizard', 'physical', 'avg', 'Crystals grow along its spine like teeth.'],
          ['resonant_shade', 'Resonant Shade', 'arcane', 'avg', 'A shadow that hums in tune with the crystals.'],
        ],
        aggr: ['crystal_stalker', 'Crystal Stalker', 'arcane', 'Clear as glass. You see it only when it moves.'],
        boss: ['prismatic_warden', 'The Prismatic Warden', 'arcane', 'A knight of crystal, guarding the way to the spires.',
          { id: 'prism_lens', name: 'Prism Lens', from: 'ring_34', flavor: 'Look through it and you see magic.' }] },
      { id: 'singing_spires', name: 'The Singing Spires', desc: 'Towers of crystal that sing a single endless note.',
        mons: [
          ['arcane_sentinel', 'Arcane Sentinel', 'arcane', 'tank', 'It was built to keep the song going. It does not like interruptions.'],
          ['voidglass_wraith', 'Voidglass Wraith', 'shadow', 'glass', 'A hole in the world, shaped like a person.'],
          ['spire_weaver', 'Spire Weaver', 'arcane', 'avg', 'It spins threads of light between the towers.'],
          ['starfall_golem', 'Starfall Golem', 'arcane', 'tank', 'Made from a falling star. It still glows.'],
        ],
        aggr: ['mind_shard', 'Mind Shard', 'arcane', 'A crystal that thinks. It thinks you look fragile.'],
        boss: ['choir_eternal', 'The Choir Eternal', 'arcane', 'A hundred voices in a single crystal throat.',
          { id: 'chorus_robe', name: 'Chorus Robe', from: 'leather_40', flavor: 'It hums when you move, in harmony with something far away.' }] },
    ],
  },
];

// New positions for the lands that already exist (the map is much bigger now).
const MOVE = {
  hearthmoor_vale: [0, 0], lisle_fens: [2.4, -1.4], thornspire_heights: [0, -2.6], ashen_marches: [-2.4, -4.6],
  withered_reach: [0.4, -5.8], southern_pass: [0.2, 2.4], beyond_throne: [2.4, -8.0],
};

const ROADS = [
  ['hearthmoor_vale', 'gloomwood', 240], ['hearthmoor_vale', 'saltreach_coast', 360],
  ['gloomwood', 'emberfall_caldera', 480], ['lisle_fens', 'saltreach_coast', 300], ['lisle_fens', 'hollow_deep', 600],
  ['saltreach_coast', 'sunscour_barrens', 420], ['lisle_fens', 'sunscour_barrens', 480],
  ['thornspire_heights', 'emberfall_caldera', 420], ['emberfall_caldera', 'ashen_marches', 420],
  ['emberfall_caldera', 'rimefang_reach', 540], ['ashen_marches', 'rimefang_reach', 480],
  ['hollow_deep', 'withered_reach', 540], ['sunscour_barrens', 'hollow_deep', 540],
  ['rimefang_reach', 'stormcrag_peaks', 600], ['ashen_marches', 'stormcrag_peaks', 600],
  ['withered_reach', 'crystal_wastes', 660], ['hollow_deep', 'crystal_wastes', 600],
];

// ---------------------------------------------------------------------------
const q = (s) => (s == null ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
const out = [];
const p = (s) => out.push(s);

p(`-- v0.4.8: a much bigger world. Generated by scripts/worldgen.mjs (edit that, not this file).
--
-- Eight new lands, each with its own landscape and monsters that match it: the Gloomwood (fungus and
-- spiders), the Saltreach Coast (the drowned and the sea), the Emberfall Caldera (a volcano and its
-- fire-beasts), the Sunscour Barrens (desert and a buried temple), the Rimefang Reach (ice), the Hollow
-- Deep (caves and a lost dwarf forge), the Stormcrag Peaks (lightning) and the Crystal Wastes (arcane).
-- Each has two places, four monsters, an ambusher and a boss per place, and each boss drops its own item.
-- Every land gets a new spot on a larger map; settlements move with their land.

alter table public.regions drop constraint if exists regions_terrain_check;
alter table public.regions add constraint regions_terrain_check check (terrain in
  ('meadow', 'fen', 'highland', 'ash', 'wither', 'mountain', 'fog',
   'fungal', 'coast', 'volcano', 'desert', 'ice', 'cavern', 'storm', 'crystal'));

-- ---------------------------------------------------------------------------
-- Move the existing lands (and the settlements in them) to their place on the bigger map
-- ---------------------------------------------------------------------------
create temp table tv_move (id text primary key, x numeric, y numeric) on commit drop;
insert into tv_move values
${Object.entries(MOVE).map(([id, [x, y]]) => `(${q(id)}, ${x}, ${y})`).join(',\n')};
update public.settlements s set x = s.x + (m.x - r.x), y = s.y + (m.y - r.y)
  from public.regions r join tv_move m on m.id = r.id where s.region = r.id;
update public.regions r set x = m.x, y = m.y from tv_move m where m.id = r.id;
`);

// Regions first (without entry), then zones, then the entry.
p(`-- ---------------------------------------------------------------------------
-- The new lands
-- ---------------------------------------------------------------------------
insert into public.regions (id, name, description, min_level, x, y, entry, open, sort, terrain,
  owner_kind, owner_name, owner_ref, owner_note, owner_color, owner_since, contestable,
  ruler_kind, ruler_name, ruler_ref, ruler_note, ruler_color) values`);
p(LANDS.map((l, i) => {
  const b = l.places[1].boss;
  return `(${q(l.id)}, ${q(l.name)}, ${q(l.desc)}, ${l.L}, ${l.x}, ${l.y}, null, true, ${10 + i}, ${q(l.terrain)},
 'monster', ${q(b[1])}, ${q(b[0])}, ${q(l.note)}, ${q(l.color)}, now(), true,
 'monster', ${q(b[1])}, ${q(b[0])}, ${q(l.note)}, ${q(l.color)})`;
}).join(',\n') + ';');

p(`
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, region) values`);
p(LANDS.flatMap((l, i) => l.places.map((z, j) => {
  const lvl = l.L + 3 * j;
  return `(${q(z.id)}, ${q(z.name)}, ${q(z.desc)}, ${lvl}, ${Math.round(15 + lvl * 0.7)}, ${20 + i * 2 + j}, ${q(l.id)})`;
})).join(',\n') + ';');
p(`
update public.regions r set entry = v.entry from (values
${LANDS.map((l) => `(${q(l.id)}, ${q(l.places[0].id)})`).join(',\n')}
) as v(id, entry) where r.id = v.id;

insert into public.zone_paths (a, b, seconds) values
${LANDS.map((l) => `(${q(l.places[0].id)}, ${q(l.places[1].id)}, ${90 + l.L * 3})`).join(',\n')};

insert into public.region_roads (a, b, seconds) values
${ROADS.map(([a, b, s]) => `(${q(a)}, ${q(b)}, ${s})`).join(',\n')};
`);

// Monsters
const mons = [];
for (const l of LANDS)
  l.places.forEach((z, j) => {
    const L = l.L + 3 * j;
    z.mons.forEach(([id, name, dmg, arch, flavor], k) => {
      const lvl = L + k;
      const [hp, atk] = normal(lvl);
      const [mh, ma] = ARCH[arch];
      mons.push([id, z.id, name, lvl, Math.round(hp * mh), Math.round(atk * ma), 'normal', null, flavor, dmg]);
    });
    {
      const [id, name, dmg, flavor] = z.aggr;
      const lvl = L + 4;
      const [hp, atk] = lerp(AGGR, lvl);
      mons.push([id, z.id, name, lvl, Math.round(hp), Math.round(atk), 'aggressive', null, flavor, dmg]);
    }
    {
      const [id, name, dmg, flavor] = z.boss;
      const lvl = L + 5;
      const [hp, atk] = lerp(BOSS, lvl);
      mons.push([id, z.id, name, lvl, Math.round(hp), Math.round(atk), 'boss', 3, flavor, dmg]);
    }
  });
p(`-- ${mons.length} monsters
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor, dmg_type, resist) values`);
p(mons.map(([id, z, name, lvl, hp, atk, kind, heavy, flavor, dmg]) =>
  `(${q(id)}, ${q(z)}, ${q(name)}, ${lvl}, ${hp}, ${atk}, '${kind}', ${heavy ?? 'null'}, ${q(flavor)}, '${dmg}', '${JSON.stringify(RES[dmg])}')`,
).join(',\n') + ';');

// Boss items: stats copied from a comparable item and scaled to the boss's level.
p(`
-- Boss items: each copies the stats of a comparable item, scaled to the boss's level, as an epic.
create temp table tv_items (id text, name text, flavor text, src text, lvl int, boss text) on commit drop;
insert into tv_items values`);
const items = [];
for (const l of LANDS)
  l.places.forEach((z, j) => {
    const it = z.boss[4];
    items.push(`(${q(it.id)}, ${q(it.name)}, ${q(it.flavor)}, ${q(it.from)}, ${Math.min(40, l.L + 3 * j + 2)}, ${q(z.boss[0])})`);
  });
p(items.join(',\n') + ';');
p(`
insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, str, agi, intellect, vit, value, flavor, speed, capacity)
select i.id, i.name, t.slot, 'epic', i.lvl,
       round(t.atk * k), round(t.def * k), round(t.str * k), round(t.agi * k), round(t.intellect * k), round(t.vit * k),
       round(t.value * k * 1.2), i.flavor, t.speed, t.capacity
  from tv_items i join public.item_templates t on t.id = i.src,
       lateral (select greatest(1.0, i.lvl::numeric / greatest(1, t.min_level)) as k) s;

-- Each boss drops its own item, or the plain item it was modelled on.
insert into public.monster_loot (monster_id, item_id)
select boss, id from tv_items union select boss, src from tv_items;

-- Settlement guards for every new land, as in 0030.
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor, dmg_type)
select 'guard_' || r.id, r.entry, 'Settlement guards', s.lvl, round(s.hp * 2)::int, round(s.atk * 1.1)::int, 'guard', 4,
       'Hired swords and stubborn settlers. They know the ground better than you.', 'physical'
  from public.regions r
  join (select z.region, max(m.level) lvl, avg(m.hp) hp, avg(m.atk) atk
          from public.monsters m join public.zones z on z.id = m.zone_id where m.kind in ('normal', 'aggressive') group by z.region) s
    on s.region = r.id
 where r.id in (${LANDS.map((l) => q(l.id)).join(', ')});

-- ---------------------------------------------------------------------------
-- Tell everyone
-- ---------------------------------------------------------------------------
insert into public.adventure_log (character_id, kind, body)
select id, 'info', 'The world map has grown: eight new lands lie beyond the old borders, from the Gloomwood and the Saltreach Coast to the Emberfall Caldera and the Crystal Wastes.'
  from public.characters;
select public.system_chat('Eight new lands appear on the world map. Their monsters are as wild as their landscapes.');
`);

console.log(out.join('\n'));
