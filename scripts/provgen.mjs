// Generates supabase/migrations/0033_provinces.sql (v0.4.9): 25 smaller lands ("provinces") around
// the big ones. Each province has one place with three monsters and a warlord, belongs to the realm
// of the land next to it (same ruler, so the map draws them inside one realm border) and can be
// besieged on its own, so guilds have many more points to fight over.
//
//   node scripts/provgen.mjs > supabase/migrations/0033_provinces.sql
//
// Stat tables are the same as in scripts/worldgen.mjs (averages of the content as of v0.4.6).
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
  const pts = [lvl - 1, lvl, lvl + 1].filter((l) => NORMAL[l]).map((l) => NORMAL[l]);
  return [0, 1].map((j) => pts.reduce((a, p) => a + p[j], 0) / pts.length);
}
const ARCH = { tank: [1.3, 0.82], glass: [0.78, 1.22], avg: [1, 1] };
const RES = {
  poison: { poison: 0.4, fire: -0.25 }, shadow: { shadow: 0.4, arcane: -0.25 }, fire: { fire: 0.4, frost: -0.3 },
  frost: { frost: 0.45, fire: -0.3 }, lightning: { lightning: 0.45, poison: -0.2 }, arcane: { arcane: 0.4, physical: -0.15 },
  physical: { physical: 0.15, lightning: -0.2 },
};

// Each province: [id, name, parent land, level, x, y, description, place name, place description,
//   three monsters [id, name, damage, archetype, flavor], warlord [id, name, damage, flavor]]
// The place's monsters are level L..L+2 and the warlord L+4 (a boss). Positions are map steps.
const P = [
  ['millbrook', 'Millbrook', 'hearthmoor_vale', 3, -1.4, 1.9,
    'Water-meadows and a mill that grinds at night when nobody turns it. The Watch keeps a post here, mostly.',
    'Millbrook Meadows', 'Long grass, a slow brook and a mill wheel that creaks with no wind.',
    [['meadow_vole', 'Giant Meadow Vole', 'physical', 'glass', 'The size of a dog and twice as bold.'],
     ['millrat_pack', 'Mill Rat Pack', 'poison', 'avg', 'They have eaten the flour and now they want more.'],
     ['brook_snapper', 'Brook Snapper', 'physical', 'tank', 'An old turtle with a grudge and a beak like shears.']],
    ['the_mill_wight', 'The Mill Wight', 'shadow', 'The miller never stopped working. He never stopped being hungry either.']],
  ['eastmarch', 'Eastmarch Farms', 'hearthmoor_vale', 6, 1.5, 1.2,
    'Farms on the road to the sea, half of them empty. The briars came through the fences first.',
    'The Empty Farmsteads', 'Barns with the doors open and fields gone to thorn.',
    [['scarecrow_thing', 'Scarecrow Thing', 'physical', 'avg', 'It was on a pole yesterday.'],
     ['briar_hound', 'Briar Hound', 'poison', 'glass', 'A farm dog the thorns got into.'],
     ['plough_horror', 'Plough Horror', 'physical', 'tank', 'Rusted iron, roots for reins, and nothing pulling it.']],
    ['farmer_thorne', 'Farmer Thorne', 'poison', 'He planted the first briar on purpose. He says it told him to.']],
  ['webhollow', 'Webhollow', 'gloomwood', 6, -4.4, 1.6,
    'A valley the spiders have roofed over with silk. It is always dusk under the web.',
    'Under the Web', 'Silk overhead like a grey sky, and things moving along it.',
    [['silk_crawler', 'Silk Crawler', 'poison', 'glass', 'It drops on a thread and goes back up with something.'],
     ['cocooned_dead', 'Cocooned Dead', 'shadow', 'tank', 'Wrapped, hung, and still twitching.'],
     ['webcap_bloom', 'Webcap Bloom', 'poison', 'avg', 'A fungus that grows on old webs and spits spores.']],
    ['mother_of_threads', 'Mother of Threads', 'poison', 'Every strand in the hollow leads back to her.']],
  ['rotmire', 'Rotmire', 'gloomwood', 8, -4.6, -0.2,
    'Where the Gloomwood rots into bog. The fungus here grows on everything, including the living.',
    'The Rotting Mire', 'Soft ground, softer trees, and a smell you will keep for days.',
    [['rot_toad', 'Rot Toad', 'poison', 'tank', 'Its warts are mushrooms. Its tongue is worse.'],
     ['mire_mycelid', 'Mire Mycelid', 'poison', 'avg', 'A man-shaped bundle of grey threads.'],
     ['blight_gnat_swarm', 'Blight Gnat Swarm', 'poison', 'glass', 'A cloud that bites from every side.']],
    ['the_rotfather', 'The Rotfather', 'poison', 'A fallen giant of a tree, still walking, full of things that eat.']],
  ['deepshade', 'Deepshade', 'gloomwood', 10, -2.8, 2.6,
    'The oldest part of the wood, where no light has reached the ground in a hundred years.',
    'The Deepshade Grove', 'Black trunks and pale glowing caps. Your own lantern looks dim here.',
    [['shade_stalker', 'Shade Stalker', 'shadow', 'glass', 'You only see it when it blinks.'],
     ['lantern_cap', 'Lantern Cap', 'arcane', 'avg', 'Its glow draws you in. Its spores keep you there.'],
     ['old_root_bear', 'Old Root Bear', 'physical', 'tank', 'Moss for fur and roots through its bones.']],
    ['the_unlit', 'The Unlit', 'shadow', 'Something that lives where the light gave up. The Queen fears it a little.']],
  ['gull_isles', 'The Gull Isles', 'saltreach_coast', 11, 5.0, 2.4,
    'A string of rocky islands joined by causeways at low tide. The birds are not the worst of it.',
    'The Causeway Isles', 'Slick stone, crying gulls and the tide coming back faster than it should.',
    [['razorgull', 'Razorgull', 'physical', 'glass', 'It goes for the eyes, then the purse.'],
     ['causeway_crab', 'Causeway Crab', 'physical', 'tank', 'A shell like a shield wall.'],
     ['tidepool_lurker', 'Tidepool Lurker', 'frost', 'avg', 'All arms, waiting in every pool.']],
    ['the_gull_king', 'The Gull King', 'lightning', 'A storm-bird the size of a boat. The gulls do what it says.']],
  ['drowned_bay', 'The Drowned Bay', 'saltreach_coast', 13, 3.6, 3.2,
    'A fishing town that slid into the sea in one night. Its bell still rings under the water.',
    'The Sunken Town', 'Rooftops in the shallows and doors that open onto the sea floor.',
    [['drowned_fisher', 'Drowned Fisher', 'frost', 'avg', 'Still mending nets. Still wants company.'],
     ['bell_eel', 'Bell Eel', 'lightning', 'glass', 'It rings when it strikes.'],
     ['barnacled_brute', 'Barnacled Brute', 'physical', 'tank', 'A drowned smith grown over with shells.']],
    ['the_bellringer', 'The Bellringer', 'frost', 'The town priest. He rang the bell to warn them. He is still ringing it.']],
  ['sedgemoor', 'Sedgemoor', 'lisle_fens', 10, 1.6, -3.4,
    'Reed beds and willow stumps between the Fens and the Heights. Morwen sends her errands through here.',
    'The Sedge Beds', 'Reeds over your head and paths that move overnight.',
    [['reed_lurk', 'Reed Lurk', 'poison', 'glass', 'A thin grey thing that looks like more reeds.'],
     ['willow_wight', 'Willow Wight', 'shadow', 'avg', 'A hanged man the willow kept.'],
     ['bog_bull', 'Bog Bull', 'physical', 'tank', 'Black, mud-caked and always angry.']],
    ['hag_sister_grell', 'Hag-Sister Grell', 'shadow', "Morwen's younger sister. She says she is the clever one."]],
  ['hedgekeep', 'Hedgekeep', 'thornspire_heights', 14, -1.2, -1.4,
    'A ruined fort on the road up to the Heights, swallowed whole by a hedge that walks.',
    'The Overgrown Fort', 'Walls of stone inside walls of thorn. The gate is a mouth.',
    [['hedge_sentry', 'Hedge Sentry', 'physical', 'tank', 'A soldier of woven briar, still on watch.'],
     ['thorn_archer', 'Thorn Archer', 'poison', 'glass', 'It shoots thorns, and the thorns grow.'],
     ['bramble_hound', 'Bramble Hound', 'poison', 'avg', 'Barks like branches snapping.']],
    ['castellan_briar', 'Castellan Briar', 'physical', 'The last commander of the fort, grown into its walls. He still gives orders.']],
  ['ashfall_ridge', 'Ashfall Ridge', 'emberfall_caldera', 17, -1.6, -3.0,
    'A ridge downwind of the Caldera where grey ash falls like snow, all year round.',
    'The Grey Ridge', 'Ash to the knee, warm underfoot, and nothing grows.',
    [['ashfall_shade', 'Ashfall Shade', 'fire', 'glass', 'A shape of drifting ash that burns where it touches.'],
     ['cinder_hog', 'Cinder Hog', 'fire', 'tank', 'Its bristles smoulder.'],
     ['ashen_vulture', 'Ashen Vulture', 'physical', 'avg', 'It follows anything that is about to fall.']],
    ['the_ash_warden', 'The Ash Warden', 'fire', 'A giant of cooled slag, keeping the ridge for its mother.']],
  ['cinder_plain', 'The Cinder Plain', 'emberfall_caldera', 16, -4.6, -1.6,
    'Old lava fields gone black and cracked, still breathing heat through the cracks.',
    'The Black Fields', 'Cracked glass ground and red light in every crack.',
    [['lava_skink', 'Lava Skink', 'fire', 'glass', 'Quick, bright and very hot.'],
     ['cinder_golem', 'Cinder Golem', 'physical', 'tank', 'A walking heap of black glass. Its edges are sharp.'],
     ['fire_imp', 'Fire Imp', 'fire', 'avg', 'It laughs while it burns you.']],
    ['the_cinder_lord', 'The Cinder Lord', 'fire', 'He crowned himself king of the plain. Nothing else lives here to argue.']],
  ['mirage_oasis', 'The Mirage Oasis', 'sunscour_barrens', 19, 6.8, 0.6,
    'Palm trees and blue water at the edge of the sand. Some of it is real.',
    'The False Spring', 'Water that is there in the morning and gone by noon.',
    [['mirage_djinn', 'Mirage Djinn', 'arcane', 'glass', 'It looks like whoever you miss most.'],
     ['oasis_croc', 'Oasis Crocodile', 'physical', 'tank', 'It waits where the water is real.'],
     ['sand_viper', 'Sand Viper', 'poison', 'avg', 'Small, quick and always under you.']],
    ['the_mirage_queen', 'The Mirage Queen', 'arcane', 'Ruler of the oasis, or a dream of one. Her blade is real.']],
  ['scorpion_flats', 'The Scorpion Flats', 'sunscour_barrens', 21, 6.8, -2.2,
    'Baked clay flats, split into plates. Under every plate, a nest.',
    'The Cracked Flats', 'Heat shimmer, clicking under the ground, and no shade.',
    [['flats_scorpion', 'Flats Scorpion', 'poison', 'avg', 'The size of a shield.'],
     ['clay_burrower', 'Clay Burrower', 'physical', 'tank', 'A beetle that comes up through the ground.'],
     ['flats_whirlwind', 'Flats Whirlwind', 'lightning', 'glass', 'A spinning wind of sand and sparks.']],
    ['the_brood_tyrant', 'The Brood Tyrant', 'poison', 'Mother of half the scorpions in the Barrens, and proud of it.']],
  ['salt_pans', 'The Salt Pans', 'sunscour_barrens', 19, 4.6, 0.4,
    'White salt flats between the sea and the sand. The glare blinds, and the salt keeps the dead.',
    'The White Flats', 'Blinding white ground, and salt-crusted shapes that used to be people.',
    [['salt_mummy', 'Salt Mummy', 'shadow', 'tank', 'Preserved perfectly. Moving perfectly.'],
     ['brine_elemental', 'Brine Elemental', 'frost', 'avg', 'A pillar of salt water that walks.'],
     ['glare_hawk', 'Glare Hawk', 'physical', 'glass', 'It dives out of the sun.']],
    ['the_salt_king', 'The Salt King', 'shadow', 'He traded salt for gold for forty years, and the salt took him in the end.']],
  ['khans_road', "The Khan's Road", 'ashen_marches', 22, -1.0, -4.4,
    'A burned road lined with spears, where the Khan collects his tolls.',
    'The Toll of Spears', 'Every hundred paces, a spear in the ground with something on it.',
    [['ash_rider', 'Ash Rider', 'physical', 'glass', 'Horse and man both burned black.'],
     ['tollkeeper_ghoul', 'Tollkeeper Ghoul', 'shadow', 'avg', 'It wants a coin, or a finger.'],
     ['war_drum_brute', 'War-Drum Brute', 'physical', 'tank', 'He beats the drum. Then he beats you.']],
    ['khans_tollmaster', "The Khan's Tollmaster", 'fire', "Nobody passes without paying. The price goes up when he's bored."]],
  ['burned_steppe', 'The Burned Steppe', 'ashen_marches', 24, -3.2, -5.8,
    'Endless black grass, burned so often it has forgotten how to be green.',
    'The Black Grass', 'Grass that crumbles to soot under your boots.',
    [['steppe_ashwolf', 'Steppe Ashwolf', 'fire', 'glass', 'It hunts with the smoke.'],
     ['charred_mammoth', 'Charred Mammoth', 'physical', 'tank', 'Its tusks are black and its eyes still burn.'],
     ['ember_shaman', 'Ember Shaman', 'fire', 'avg', 'She reads the smoke and sends the fire.']],
    ['the_steppe_burner', 'The Steppe Burner', 'fire', "The Khan's oldest captain. He sets the grass alight every spring for fun."]],
  ['frostwolf_pass', 'Frostwolf Pass', 'rimefang_reach', 23, -6.6, -1.8,
    'A high pass under snow, between the Caldera and the ice. The wolves own it.',
    'The Snow Pass', 'Wind like knives and tracks everywhere, none of them human.',
    [['frostwolf', 'Frostwolf', 'frost', 'glass', 'White fur, blue eyes, and a bite that numbs.'],
     ['snow_troll', 'Snow Troll', 'physical', 'tank', 'It hides under the snow and stands up beside you.'],
     ['rime_hawk', 'Rime Hawk', 'frost', 'avg', 'Its wings throw ice.']],
    ['fenrik_the_white', 'Fenrik the White', 'frost', 'The great wolf of the pass. The White Silence lets him hunt here.']],
  ['hoarfrost_fjord', 'Hoarfrost Fjord', 'rimefang_reach', 25, -6.6, -4.6,
    'A frozen fjord where the old jarls kept their ships. The ships are still there, under the ice.',
    'The Frozen Fjord', 'Masts sticking out of the ice like dead trees.',
    [['ice_draugr', 'Ice Draugr', 'frost', 'avg', 'A drowned sailor frozen into armour.'],
     ['fjord_walrus', 'Fjord Walrus', 'physical', 'tank', 'Huge, slow and furious.'],
     ['frost_wisp', 'Frost Wisp', 'arcane', 'glass', 'A cold light that leads you onto thin ice.']],
    ['the_ice_jarl', 'The Ice Jarl', 'frost', 'He sailed out to meet the winter and it kept him.']],
  ['deepdelve', 'Deepdelve', 'hollow_deep', 27, 4.4, -2.6,
    'Mine shafts that go down further than any map. The miners left in a hurry.',
    'The Abandoned Shafts', 'Rails into the dark, carts left full, lamps left burning.',
    [['shaft_crawler', 'Shaft Crawler', 'poison', 'glass', 'Too many legs, all of them quiet.'],
     ['tunnel_ogre', 'Tunnel Ogre', 'physical', 'tank', 'It fills the tunnel wall to wall.'],
     ['gem_eater', 'Gem Eater', 'arcane', 'avg', 'A worm that eats crystal and spits it back hot.']],
    ['the_mine_lord', 'The Mine Lord', 'physical', 'The dwarf who dug too deep. Something down there made him its foreman.']],
  ['gallows_moor', 'Gallows Moor', 'withered_reach', 30, -0.8, -7.0,
    'A moor of gibbets in rows. The Thornfather hangs his enemies here, and they do not stay still.',
    'The Gibbet Rows', 'Creaking chains and crows that will not leave.',
    [['gibbet_ghoul', 'Gibbet Ghoul', 'shadow', 'avg', 'It climbed down by itself.'],
     ['crow_swarm', 'Carrion Crow Swarm', 'physical', 'glass', 'A black cloud with a thousand beaks.'],
     ['rope_horror', 'Rope Horror', 'shadow', 'tank', 'A knot of hangman ropes in the shape of a man.']],
    ['the_hangman', 'The Hangman', 'shadow', 'He serves the Thornfather. He has a rope with your name on it.']],
  ['black_orchard', 'The Black Orchard', 'withered_reach', 32, 1.8, -6.6,
    'An orchard of dead black trees that still bear fruit. Do not eat the fruit.',
    'The Dead Orchard', 'Black apples, black leaves, and the sound of something chewing.',
    [['orchard_wight', 'Orchard Wight', 'shadow', 'avg', 'The orchard keeper. He still minds the trees.'],
     ['rot_apple_swarm', 'Rotten Apple Swarm', 'poison', 'glass', 'The fruit fell and got up again.'],
     ['blackbark_treant', 'Blackbark Treant', 'physical', 'tank', 'The oldest tree, and the angriest.']],
    ['the_withered_matron', 'The Withered Matron', 'poison', 'She planted the orchard. She feeds it with travellers.']],
  ['skyreach', 'Skyreach', 'stormcrag_peaks', 32, -6.4, -6.4,
    'The highest summit in the world, above the clouds and right inside the lightning.',
    'The Summit Path', 'Thin air, black rock and lightning close enough to touch.',
    [['sky_serpent', 'Sky Serpent', 'lightning', 'glass', 'It swims in the clouds and strikes from them.'],
     ['crag_golem', 'Crag Golem', 'physical', 'tank', 'A mountain that got up.'],
     ['wind_harpy', 'Wind Harpy', 'lightning', 'avg', 'She screams and the wind obeys.']],
    ['the_storm_herald', 'The Storm Herald', 'lightning', "Skyrender's voice. When he shouts, the storm comes."]],
  ['thunder_crag', 'Thunder Crag', 'stormcrag_peaks', 33, -3.0, -7.6,
    'A broken peak struck so often it glows at night. The rock hums with stored lightning.',
    'The Humming Rock', 'Your hair stands up and your sword sparks.',
    [['spark_elemental', 'Spark Elemental', 'lightning', 'glass', 'Pure lightning, barely held together.'],
     ['thunder_ram', 'Thunder Ram', 'physical', 'tank', 'When it charges, the sky charges with it.'],
     ['storm_cultist', 'Storm Cultist', 'lightning', 'avg', 'He prays for the bolt, and it comes.']],
    ['the_crag_tyrant', 'The Crag Tyrant', 'lightning', 'A giant who wears a crown of iron to catch the lightning.']],
  ['prism_fields', 'The Prism Fields', 'crystal_wastes', 35, 6.6, -4.4,
    'Plains of glassy crystal that split the light into colours. The colours bite.',
    'The Rainbow Glass', 'Every step throws light in your eyes, and the light moves on its own.',
    [['prism_beast', 'Prism Beast', 'arcane', 'avg', 'A crystal animal made of broken light.'],
     ['shard_swarm', 'Shard Swarm', 'physical', 'glass', 'A cloud of flying glass.'],
     ['crystal_colossus', 'Crystal Colossus', 'arcane', 'tank', 'A slow giant that rings when struck.']],
    ['the_refractor', 'The Refractor', 'arcane', 'A being of pure light. It splits itself and attacks from every side.']],
  ['shardmere', 'Shardmere', 'crystal_wastes', 37, 4.2, -7.4,
    'A lake of liquid crystal, still as a mirror. What it reflects is not quite you.',
    'The Mirror Lake', 'A still lake that shows a sky with different stars.',
    [['mirror_self', 'Mirror Self', 'arcane', 'avg', 'It looks like you, and fights like you, only meaner.'],
     ['quartz_leviathan', 'Quartz Leviathan', 'physical', 'tank', 'It rises out of the lake in a spray of shards.'],
     ['echo_wisp', 'Echo Wisp', 'arcane', 'glass', 'A singing light that hurts to hear.']],
    ['the_mirror_choir', 'The Mirror Choir', 'arcane', 'The Choir Eternal sings in the lake, and the lake sings back.']],
];

const ROADS = [
  ['millbrook', 'hearthmoor_vale'], ['millbrook', 'gloomwood'], ['eastmarch', 'hearthmoor_vale'], ['eastmarch', 'saltreach_coast'],
  ['webhollow', 'gloomwood'], ['webhollow', 'deepshade'], ['deepshade', 'gloomwood'], ['rotmire', 'gloomwood'], ['rotmire', 'cinder_plain'],
  ['gull_isles', 'saltreach_coast'], ['drowned_bay', 'saltreach_coast'], ['drowned_bay', 'gull_isles'],
  ['sedgemoor', 'lisle_fens'], ['sedgemoor', 'thornspire_heights'], ['hedgekeep', 'thornspire_heights'], ['hedgekeep', 'hearthmoor_vale'],
  ['ashfall_ridge', 'emberfall_caldera'], ['ashfall_ridge', 'khans_road'], ['cinder_plain', 'emberfall_caldera'], ['frostwolf_pass', 'cinder_plain'],
  ['mirage_oasis', 'sunscour_barrens'], ['mirage_oasis', 'gull_isles'], ['scorpion_flats', 'sunscour_barrens'], ['scorpion_flats', 'deepdelve'],
  ['salt_pans', 'sunscour_barrens'], ['salt_pans', 'saltreach_coast'],
  ['khans_road', 'ashen_marches'], ['burned_steppe', 'ashen_marches'], ['burned_steppe', 'thunder_crag'],
  ['frostwolf_pass', 'rimefang_reach'], ['hoarfrost_fjord', 'rimefang_reach'], ['hoarfrost_fjord', 'skyreach'],
  ['deepdelve', 'hollow_deep'], ['gallows_moor', 'withered_reach'], ['gallows_moor', 'thunder_crag'],
  ['black_orchard', 'withered_reach'], ['black_orchard', 'shardmere'], ['skyreach', 'stormcrag_peaks'], ['thunder_crag', 'stormcrag_peaks'],
  ['prism_fields', 'crystal_wastes'], ['prism_fields', 'scorpion_flats'], ['shardmere', 'crystal_wastes'],
];

const q = (s) => (s == null ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
const byId = Object.fromEntries(P.map((p) => [p[0], p]));
const lvlOf = (id) => byId[id]?.[3] ?? 1;
const out = [];
const o = (s) => out.push(s);

o(`-- v0.4.9: ${P.length} provinces. Generated by scripts/provgen.mjs (edit that, not this file).
--
-- Smaller lands around the big ones, so there are many more lands to fight over. Each has one place
-- with three monsters and a warlord (a boss), and starts in the realm of the land next to it: same
-- ruler, so the map draws them inside one realm border. Every province can be besieged on its own.

alter table public.regions add column if not exists parent text references public.regions(id);
comment on column public.regions.parent is 'v0.4.9: a province belongs to this land''s realm in the lore (null for a main land).';

-- Provinces copy their land's lore ruler, so they start in the same realm.
insert into public.regions (id, name, description, min_level, x, y, entry, open, sort, terrain, parent,
  owner_kind, owner_name, owner_ref, owner_note, owner_color, owner_since, contestable,
  ruler_kind, ruler_name, ruler_ref, ruler_note, ruler_color)
select v.id, v.name, v.description, v.lvl, v.x, v.y, null, true, v.sort, p.terrain, p.id,
       p.ruler_kind, p.ruler_name, p.ruler_ref, p.ruler_note, p.ruler_color, now(), true,
       p.ruler_kind, p.ruler_name, p.ruler_ref, p.ruler_note, p.ruler_color
  from (values
${P.map((p, i) => `  (${q(p[0])}, ${q(p[1])}, ${q(p[6])}, ${p[3]}, ${p[4]}, ${p[5]}, ${40 + i}, ${q(p[2])})`).join(',\n')}
  ) as v(id, name, description, lvl, x, y, sort, parent)
  join public.regions p on p.id = v.parent;

insert into public.zones (id, name, description, min_level, hunt_seconds, sort, region) values
${P.map((p, i) => `(${q(p[0] + '_place')}, ${q(p[7])}, ${q(p[8])}, ${p[3]}, ${Math.round(15 + p[3] * 0.7)}, ${60 + i}, ${q(p[0])})`).join(',\n')};

update public.regions r set entry = r.id || '_place' where r.parent is not null and r.entry is null;

insert into public.region_roads (a, b, seconds) values
${ROADS.map(([a, b]) => `(${q(a)}, ${q(b)}, ${150 + 6 * Math.max(lvlOf(a), lvlOf(b))})`).join(',\n')};
`);

const mons = [];
for (const p of P) {
  const L = p[3], z = p[0] + '_place';
  p[9].forEach(([id, name, dmg, arch, flavor], k) => {
    const [hp, atk] = normal(L + k);
    const [mh, ma] = ARCH[arch];
    mons.push(`(${q(id)}, ${q(z)}, ${q(name)}, ${L + k}, ${Math.round(hp * mh)}, ${Math.round(atk * ma)}, 'normal', null, ${q(flavor)}, '${dmg}', '${JSON.stringify(RES[dmg])}')`);
  });
  const [id, name, dmg, flavor] = p[10];
  const [hp, atk] = lerp(BOSS, L + 4);
  mons.push(`(${q(id)}, ${q(z)}, ${q(name)}, ${L + 4}, ${Math.round(hp)}, ${Math.round(atk)}, 'boss', 3, ${q(flavor)}, '${dmg}', '${JSON.stringify(RES[dmg])}')`);
}
o(`-- ${mons.length} monsters: three per province and a warlord
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor, dmg_type, resist) values
${mons.join(',\n')};

-- Warlords drop what the bosses of their land drop.
insert into public.monster_loot (monster_id, item_id)
select distinct w.id, l.item_id
  from (values ${P.map((p) => `(${q(p[10][0])}, ${q(p[2])})`).join(', ')}) as w(id, parent)
  join public.zones z on z.region = w.parent
  join public.monsters m on m.zone_id = z.id and m.kind = 'boss'
  join public.monster_loot l on l.monster_id = m.id
on conflict do nothing;

-- Settlement guards for every province, as in 0030.
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor, dmg_type)
select 'guard_' || r.id, r.entry, 'Settlement guards', s.lvl, round(s.hp * 2)::int, round(s.atk * 1.1)::int, 'guard', 4,
       'Hired swords and stubborn settlers. They know the ground better than you.', 'physical'
  from public.regions r
  join (select z.region, max(m.level) lvl, avg(m.hp) hp, avg(m.atk) atk
          from public.monsters m join public.zones z on z.id = m.zone_id where m.kind = 'normal' group by z.region) s
    on s.region = r.id
 where r.parent is not null;

insert into public.adventure_log (character_id, kind, body)
select id, 'info', '${P.length} provinces have been charted around the great lands. Each belongs to a realm, and each can be taken.'
  from public.characters;
select public.system_chat('${P.length} new provinces appear on the world map. Every one of them can be besieged.');
`);
console.log(out.join('\n'));
