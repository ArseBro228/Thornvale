import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { test } from 'node:test';
import { DUNGEON, mobKeys, monsterFamily, RULES, STAND_IN } from '../../src/lib/mobfamily.ts';

// What each of these 792 monsters is, read from its name and its description by eye. A new land adds its names here before its rules.
const IS: Record<string, string> = {
  bandit: 'Quarry Boss Gresh|Hedge Brute|Mask Hunter|Blowpipe Scout|Painted Champion|Highway Cutpurse|Stray Footpad|Bandit Bruiser|Poacher|Toll Gang Bruiser|Gallows Robber|Towel Thief',
  banshee: 'Banshee|The Snow Maiden|Weeping Widow|The Pale Bride|Sister Veil|Cave Banshee|Widow Without a Window',
  bat: 'Spore Bat|Ember Bat|Gloomshriek Bat|Shiver Bat|Deep Bat|Blight Bat|His Leather Majesty|Flue Bat',
  bear: 'Floe Hunter|Black Bear|Old Root Bear|Hugo the Great Bear|Ice Bear|Bramble Bear|Floe Bear|The Fattest|The Gatebear|The Thirteenth Sign',
  beast: 'Aveline Blackmane|Osric Blackmane|Gisela Blackmane|Bone-Pale Wild Bull|Bog Bull|Moor-Beast Matilde|The Slag Brute',
  beetle: 'Bone Flea|Sea Louse Swarm|Fin Mite|Wick Weevil|Shaft Louse|Gravel Tick|Silk-Coffin Grub|The Crumb Collector|The Nibbler|The Picker|The Whetstone',
  bird: "Reed Stalker|Bone Vulture|Loudwing Parrot|Magma Ashen Vulture|Thieving Magpie|Paupers' Crow|Button Jackdaw|Lammergeier Queen|Rope Tit|Edge Swift|Gleam-Thief|The Keeper's Bird|Parliament of Rooks|Lodestone Crane|The Fisher at the World's End",
  boar: 'Old Rootfang|The Tipsy Tusker|Cinder Hog|Briarback Boar|Hedge Boar|Orchard Boar|Pebble Sow',
  bogle: 'Field Bogle',
  caster: 'The Candle Mother|Mad Keeper Ulla|Mother Brine|Barnacled Sea Hag Lackey|Bog Witch|Morwen the Fen Hag|Reed Hag|Hag-Sister Grell|Briar Witch|Lullaby Storm|The Mistress of the Eleven Thousandth',
  cat: 'Silent Lynx|Snow Lynx|Forest Lynx|Pine Lynx|Mirage Cat|Vine Panther|Court Panther',
  centipede: 'Quarry Crawler|Sand Crawler|Slag Crawler|Crypt Crawler|Blind Crawler|Shaft Crawler',
  construct: 'Quarry Colossus|Bone Charm Golem|The Brass Proctor|Stone Guardian|Sandstone Guardian|The Bellows Keeper|The Gatewarden|Gastrolith|Vertebra Colossus|The Upper Stone|The Doorstop|Halfway|The Milestone|The Stone That Moved|Marble Gargoyle|Clinker Golem',
  corsair: 'Wrecker|Bosun Brute|Captain Butterknife|Powder Monkey|Captain Tamsin|The Wreck Hoarder|Fat Lucinda Oyl|Nightcap Ned|Madame Quarter|The Polite Correspondent|Nine-Hundred-Ships Hesper|The Water Seller|Wreck Picker',
  crab: "Gethin Clawmother|Reef Stalker|Old Idwal of the Tides|Crystal Scuttler|The Coin Queen|Geode Crawler|Old Crust|Anchor-Claw|Goose Barnacle Cluster|Keelhaul Lobster|The Landlady|Old Four-Ships|The Ship's Carpenter|Spark Shrimp",
  crystal: 'Prism Beast|Shardback Crawler|Shardback Lizard|Shard Swarm|Crystal Colossus|Crystal Stalker|The Prismatic Warden|Ilsabet Starborn|Vaun Starborn|The Mirror Choir|The Choir Eternal|Shardling Swarm|Barrow, Heart-Warden|Morrow, Heart-Warden|Spore-Ridden Living Heartstone|The Thing in the Lode|Eclipse Stone',
  cultist: 'Tidecaller Cultist|Ash Cultist|Pyre Cultist|The Archivist|Black Acolyte|Masked Cultist|Rust Chaplain|Swallowed Pilgrim|Baleen Harper|Brother Halfway|The Bishop of Barnacles|The Perfumer|The Under-Gardener|Pale Gardener',
  demon: 'Redcap|Bone-Pale Cinder Imp|Terrace Imp|Stone Imp|Fire Imp|Fume Imp|Doorknocker|Hungry Inn',
  djinn: 'Mirage Djinn|Efreet Guard|Fire Djinn|Djinn-Lord Aurea|Djinn-Lord Drusa|Djinn-Lord Livia',
  draugr: 'Frozen Dead Shepherd|The Barrow Thane|Frozen Huscarl|Draugr|Torgil the Unburied|Frozen Huskarl|Ice Draugr|Ketil the Unburied|Hrothgar the Unburied|Draugr Butcher',
  drowned: 'Drowned Shipwright|Flooded Miner|The Tide Warden|Drowned Acolyte|Drowned Deckhand|Drowned Knight|Captain Ahearn, Late|Flensing Widow|Long-Boat Crew|Mother Flense|The Boat That Came Back|The Foreman of the Cut|The Knot|The Seventh Widow|The Line That Held|Drowned Docker',
  dryad: 'Old Mother Bramble|The Moss Mother|Mirel Reedmother|Dryad|Orendel Reedmother|Thorn-Druid Ithil|Off-Key Dryad',
  dwarf: 'The Shift Boss|The Deep Foreman|Rune-Warden Marta|Forgemaster Ilsa|Deep Revenant|Grey Dwarf|Link-Smith|Bellows Wife|The Foreman|Riveter|The Apprentice|The Ring-Driver|The Foundling Hammer|Lost Dwarf Sweep',
  eel: 'Mud Eel|Bell Eel|Deepwater Eel|The Tide Mother|Mirror Eel|Leviathan Spawn|The Harbour That Is Not|The Pen|Hawser Eel',
  elemental: "Bog Hulk|Mire Hulk|Brine Elemental|Dust Devil|Flats Whirlwind|Wind Elemental|The Doorkeeper's Pulse|The Blow That Landed|The Miller's Red Son|The Bellringer in Red|The Third Door|Fallen Star|Noon-Eater|Steam Elemental",
  fae: 'Mischief Sprite|Garden Sprite|Nettle Sprite|Thorn Sprite|Gorse Sprite|Frost Sprite',
  feylady: 'Galan the Trickster|Elowen the Trickster|Thistle-Lord Aelith|The Mirage Queen|Draven of the Veil|Quill of the Veil|The Mist-Queen Quill',
  fire: 'The Master Caster|Fire Elemental|Forge Spirit|The Slag Titan|The Ash Warden|Eruption Spawn|Sun Elemental|Cinder Colossus|Cast-Iron Cinder Colossus|Spore-Ridden Ember Heart|The Ash Doorman|The Cinder Lord|The Emberwright|The Molten Matriarch|Try-Pot Tender|The Pot That Walks|Clinker Imp|Chimney Stalker',
  fish: 'Lantern Lure|Black Pike|Old Blackjaw|Brine Shark|Pilot Shark|The Other Whale|The Faithful Pilot|Shore Angler|The Friendly Light|Uncle Lantern|The Smile|Upstream Pike',
  fungus: 'Puffcap Creeper|Webcap Bloom|Fungal Husk|Mushroom Knight|Myconid Shaman|The Lanternkeeper|The Rot Warden',
  ghost: "Fog Stalker|Brannoch the Mist-Walker|The Fog-Mother Caddoc|The Fog-Mother Nesta|Rhoswen the Mist-Walker|Tamsin the Mist-Walker|The Collar's Keeper|The Draught|Dream of Deep Water|Fin Reaper|The Breath That Stayed|The Glance|The Face Behind the Glass|The Mirror|Quay Wraith|Hired Mourner",
  ghoul: 'Road Ghoul|Cocooned Dead|Nameless Dead|The Mill Wight|Willow Wight|Bloated Corpse',
  giant: 'Old Marta of the Pits|Grandmother Hallgerd of the Crags|Hrothgar Stonebelly|Sigrun Stonebelly|Blackthorn Brute|Solveig Stonebelly|Spireborn Ravager|The Weight of the Mountain|Stepmaker|Clotted Colossus|The Landlord of the Ladder|The Knuckle|The Smallest Giant|Tallow Giant|The Foreman of the Dark Shift|The Man on the Rope',
  gryphon: 'Wild Griffon|Storm Hippogriff|Storm-Rider Elspeth|Storm-Rider Rowena|Storm-Rider Aveline|Elspeth Cloudclaw|The Sky Matron|Clipped Gryphon',
  gull: 'Razorgull|Storm Petrel|The Gull King|Gull Swarm|Stormgull Flock|Gull Thief|Her Ladyship of Eggs|The Duke of Spit|Old Down|The Queen Above|The Dropper|The Thunder on the Brow|The Edge',
  harpy: 'Gull Harpy|Thunder Harpy|Wind Harpy|Storm Harpy|Sleet Harpy|Ledge Harpy',
  hawk: 'Moor Hawk|Glare Hawk|Thunderbird|Thunder Roc|Roc Fledgling|The Storm Roc',
  horror: "The Larder Keeper|Delver's Bane|Bone-Pale First Hunter|Hollow Hunter|Fen Lurker|Gloom Stalker|Grandmother Suet|Marrow Mother|The Thing in the Well|Throat Warden|She Who Is Always Due|The Sluice-Keeper's Voice|What the Owl Is Afraid Of",
  hound: 'Briar Hound|Moss Hound|Wild Hound|Stray Hound|Frostfang Hound|Bramble Hound',
  ice: 'The Snow Sentinel|The Icicle Warden|Glacial Golem|Blizzard Spirit|Frozen Titan|Glacier Hulk|Vault Rime Colossus|Rime Colossus|Crevasse Icicle Golem|Icicle Golem|The Shiver|The Echo of the Slap|The One Who Chose Both|The Wave That Stopped|The Icicle That Yawned|The Wave That Stayed|Cellar Ice Golem',
  jackal: 'Well Jackal|Desert Jackal|Striped Hyena|Packlord Tiberon|Cyrus the Scavenger|Dune Jackal',
  jotun: 'Frost Giant|Storm Giant|Hallgerd the Mountain-Breaker|Jotun Halvard|Cloud Giant|The Thunderhead|Crag Giant|Rock Skipper|Hob Wetfoot|Gudrun Big-Net|Sweeper Ulf|Toothwright|The House|The Gatekeeper with Gums|Jawbreaker|The Honest Trader|Chain Titan|The Widower',
  king: 'The Crownless King|The Salt King|Grave-Lord Isolde|Grave-Lord Elspeth|Grave-Lord Godwin|The Barrow King|Corbin of the Fallen Court|The Thornfather',
  kobold: 'Kobold Brute|Kobold Sapper|Kobold Trapper|Kobold-Chief Brakka|Kobold-Chief Dagna|King of a Thousand Burrows',
  kraken: 'Bilge Lurker|Tidepool Lurker|Kelp Horror|The Pool Dweller|The Tide That Stayed|The Lake Sleeper',
  leech: 'Leech Swarm|Marsh Leech|Mind Leech|Bloat Slug|Gut Fluke|Clot Leech',
  legion: 'Proctor Varian the Unrelieved|The Ninth Standard|Ghost Centurion|Legion Revenant|Legate Aurelix|Legate Draven',
  lizard: 'Lava Skink|Ash Salamander|Oasis Crocodile|Salamander|Ash Iguana|Scar Salamander|Soot Salamander',
  mammoth: 'Charred Mammoth|Mammoth Bull|The Salt Matron|The Matriarch Below|The Mammoth of the West Fluke|Barnacled Mammoth',
  mole: 'Quarry Mole|Blind Mole|Clay Burrower|Umber Hulk|The Ore-Eater|Mole King|Lightless Digger',
  moth: 'Gloom Moth|Glimmer Moth|Lamp Moth|Wick Moth|Grave Moth|Humming Moth|Lamp-Eater|Candle Hawkmoth|Dustwing Matron|Old Four-Hundred|The Grey Aunt|The White Emperor|The Dust That Got Up|Hymn Moth',
  mummy: 'Dried Mummy|Salt Mummy|Wrapped Dead|Jackal-Headed Guard|Sun Priest Revenant|Embalmed Priest|Perfumed Mummy',
  nomad: 'Water Thief|Sand Raider|Camel Rider|Desert Assassin|Dune Archer|Octavian of the Red Sands|The Steppe Burner',
  ooze: 'Quarry Slime|Drain Slime|Echo Ooze|Deep Ooze|Blight Spitter|Bilge Slime|Blood Tide|The Cushion|The Red Tide|The Scab|The Clot|The Last Drop|Drip Hound',
  owlbear: 'Owlbear Cub',
  plant: 'Thorn Golem|Briar Elemental|Briar Stalker|Elder Thorn Beast|Elder-Beast Nettlecrown|Elder-Beast Thessaly|Thorn Rabbit|Briar Seraph|Topiary Thorn-Hulk',
  ram: 'Heath Ram|Briar Ram|Thunderhorn Ram|Storm Ram|Thunder Goat|Thunder Ram',
  rat: 'Giant Meadow Vole|Old Gnaw|Thornrat|Mill Rat Pack|Slipway Rat|Barrel Rat',
  reaver: 'Berserker|Fjord Reaver|Oathless Huskarl|Raider Archer|Shield Maiden Outcast|Starkad the Oathless|Broodmother Solveig|Broodmother Asvald',
  reptile: 'Giant Croaker|Grandmother Croak|Rennick, Lord of the Sinks|Rennick the Drowned|Septima, Lord of the Sinks|Livora, Lord of the Sinks|Varro, Lord of the Sinks',
  scarecrow: 'Old Hob Hollin|Rotting Scarecrow|Scarecrow Thing|Burnt Scarecrow',
  scorpion: 'Giant Scorpion|Aurelian the Venom-Mother|Cassia Goldtail|Glass Scorpion|Prism Scorpion|Well Scorpion|Queen Venomtail',
  seal: 'Bull Seal|Fjord Walrus|Boulder Seal|Tusked Floe Bull|Grandfather Harpoon|The Speaker',
  serpent: 'Korrin Goldscale|The Heartkeeper|Brood Guard|Bone-Pale Icethorn Wyrm|Bone-Pale Briar Dragon|Briar Drake|Lava Wyrmling|The Bend Itself|The Knot That Breathes|The End of the Ball|The Loop Itself|The Cork',
  siren: 'Selkie|Siren|The Selkie Lord|Reef Caller|The Lady of the Pan',
  snake: 'Gravel Serpent|Sand Viper|Tomb Asp|Shard Serpent|Sky Serpent|Moss Constrictor|Tile Asp',
  soldier: 'Wolf Pinewood Garrison|Glass Wells Garrison|Hvit Snowfields Garrison|Brackenshade Garrison|Tyr Snowfields Garrison|Renegade Knight|Yew Reedbeds Garrison|Lord Edmund the Pretender|Lord Gisela the Pretender|Lord Godwin the Pretender|Lord Rowena the Pretender|The Obsidian Knight|Barnacle Knight|Limpet Bannerman|Sir Osric Still-Here|The Grey Marshal|Constellation Hunter',
  sphinx: 'Temple Lion|Lesser Sphinx|Sphinx Tiberon|High Priest Aurelian|Cyrus the Sun-Eyed|High Priest Octavian',
  spider: "Silk Crawler|Cocoon Horror|Crystal Crawler|Palm Tarantula|Bobbin Spider|Webspinner|The Spinner of Nerves|Grandmother Bobbin|Loom Mother|The Knot-Tier|The Ropemaker's Wife|Thread-Cutter|The Seamstress|Bale Spider",
  stag: 'Kelp-Hung Pale Hart|Birch Stag|Moss Stag|Antlered Stag|The Briar Stag|Rot Stag',
  storm: 'Lightning Elemental|Spark Elemental|Storm Elemental|Rashid Skyrender|Samira, Storm-Caller|Layla Skyrender|Samira Skyrender|Qadir Skyrender|Rashid, Storm-Caller|Anvil Cloud|The Finger of the Sky|Old Grumble|Nerve Spark|The Order Never Given|Weathercock King|The Slap',
  swarm: 'The Chitter Choir|Bone-Pale Thorn Wasp|Blight Gnat Swarm|Glasswing Swarm|Sun Wasp|Glowworm Swarm|The Nurse|Cinder Gnat',
  'the-head-gardener': 'Under-Gardener|The Head Gardener',
  thornknight: 'The Briarsworn Assassin|Farmer Thorne|Hedge Sentry|Thorn Archer|Thorn Knight|Castellan Briar|Master of Hounds Grizel|Thornbound Gamekeeper',
  thornling: "Thornling|The Root Coil|Reed Lurk|Reed Strangler|Root Strangler|Rootling Horde|Creeping Bulb|The Root of It|Moonless Rose|Nightlily Choir|Mandrake Bailey|The Sleeper under the Quilt|The Judge in the Hedge|The Undertaker's Flower|Strangler Vine",
  treant: "Grafted Treant|The Rotfather|Caelum, Lord of the Glade|Heartwood Treant|Bark Golem|Thalia the Root-King|Treant|Briar Titan|Heartwood Sentinel|Rotroot Shambler|Moss Colossus|Walking Figurehead|Holding Tree|The Rope That Grew|Grandfather Knot|The Bride and Groom|The Apple Tree on One Root|The Gardener's Grave|Lullaby Treant",
  turtle: 'Brook Snapper|Shelfback Tortoise|Fen Snapper|Bog Turtle|Slag Tortoise|Mirror Shell',
  undead: 'The Lych Warden|Barrow Wight|The Bellringer|Ossric the Unburied|Skeleton Soldier|Barrow Guard|Dead Cavalier|Unlit Child|The Guest of Honour|Unlit Watchman|Blind Bailiff|The Gatekeeper in the Dark|The Girl with One Match|The Lamplighter of the West|Skeleton Valet|Gilded Revenant',
  wisp: "Hollow Wisp|Will-o'-Wisp|Marsh Wisp|Lamp Ghost|Frost Wisp|Prism Wisp|Stray Spark",
  wolf: "Briar Packmother|Torgil Greyhide|Hallgerd Greyhide|Bramble Wolf|Hollow Howler|Lean Fold Wolf|The Shepherd's Mistake|Ham-Fed Wolf",
  wurm: 'Rockfall Wyrm|Sand Wurm|Sand Wyrm|Iceworm|Avalanche Wurm|Gem Eater|Bone Borer|The Slow Drill|The Miller Beneath|The Root-Gnawer|The Hookworm',
  wyvern: 'Frost Wyvern|Tempest Drake|Glare Wyvern|Skyrender|Cliff Wyvern|Wyvern Broodling|Broodmother Corvina|Fausta Venomtail|Edge Drake|Cloud-Swallower|Thunderneck|The Cloud with Teeth|The Gargoyle|The One Eye Open|The Shadow Over the Gap|The Dragon on the Thread',
  yeti: 'Yeti|Drumming Ape|The Frostfang Yeti|The Admiral|Cold-Store Yeti',
};

test('every kind of monster gets the family it belongs to', () => {
  const wrong: string[] = [];
  for (const [family, names] of Object.entries(IS)) for (const n of names.split('|')) if (monsterFamily(n) !== family) wrong.push(`${n}: ${monsterFamily(n)}, not ${family}`);
  assert.deepEqual(wrong, []);
});

test('every family has a picture, or a stand-in that has one', () => {
  const has = (k: string) => existsSync(new URL(`../../src/assets/art/mob-${k}.webp`, import.meta.url));
  const all = new Set([...RULES.map(([f]) => f), ...Object.keys(IS), ...Object.keys(STAND_IN)]);
  assert.deepEqual([...all].filter((f) => ![f, ...(STAND_IN[f] ?? [])].some(has)), []);
  assert.deepEqual(Object.keys(STAND_IN).filter(has), [], 'painted by now: its line in STAND_IN can go');
});

test('its own picture goes first, dungeon kin share it, and the picture of a family belongs to nobody alone', () => {
  assert.equal('Brass-Bound Cave Spider'.replace(DUNGEON, ''), 'Cave Spider');
  assert.equal(monsterFamily('Brass-Bound Cave Spider'), 'spider');
  assert.deepEqual(mobKeys('Burrow Thorn Rabbit').slice(0, 3), ['burrow-thorn-rabbit', 'thorn-rabbit', 'plant']);
  assert.deepEqual(mobKeys('Old Mother Bramble'), ['old-mother-bramble', 'dryad']);
  assert.deepEqual(mobKeys('Pale Serpent'), ['pale-serpent', 'snake']);
});
