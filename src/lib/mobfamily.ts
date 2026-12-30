// Which painted portrait and which fight figure a monster has, by its ENGLISH name. Used by mobArt and mobCut in areas.ts.
//   1. a picture of its own: assets/art/mob-<name slug>.webp (with assets/stage/<name slug>.webp), by the name with or without its dungeon prefix
//   2. NAMED: the odd ones, by the whole name or by the name without its dungeon prefix
//   3. the hand lists of the far lands (whaleart, sunart, endart)
//   4. RULES in this order, on the name without its dungeon prefix; the first that fits wins
//   5. what is not painted yet shows the picture of its STAND_IN, so rules and pictures can ship on different days
// tests/unit/mobfamily.test.ts holds names of every family. No look-behinds here: old Safari cannot read them.
import { END_ART } from './endart.ts';
import { slugOf } from './i18n/english.ts';
import { SUN_ART } from './sunart.ts';
import { WHALE_ART } from './whaleart.ts';

/** Dungeon kin carry their home in front of the name; the picture goes by the creature itself. The same list as in monster_kin() on the server. */
export const DUNGEON = /^(Brass-Bound|Sealed|Sump|Lode-Mad|Gravebound|Tunnel|Heart-Brood|Burrow|Bone-Pale|Imperial|Larder|Vault|Deep-Bred|Crypt-Fed|Oathsworn|Deathless|Ore-Scaled|Tallow-Eyed|Pale|Tide|Spore-Ridden|Fathom|Brood|Lampless|Shrouded|Dust-Blind|Barnacled|Mouldering|Cistern|Kelp-Hung|Root-Fed|Soot-Blind|Cinder|Furnace-Born|Dust-Wrapped|Blackwater|Crucible|Rime|Wreck|Magma|Icicle|Crevasse|Cast-Iron|Brine-Soaked|Winterheart|Lake-Frozen|Stormbound|Forgebound) /;

export const RULES: [string, RegExp][] = [
  // ---- v0.45.4: the lords of the lands along the rivers ----
  ['giant', / tunnelking$| of the pits$| rusttooth$/i], ['soldier', / of the toll$/i], ['ghoul', /^miller /i], ['drowned', /^ferryman |weir-drowner$| undertow$|^old nokk /i], ['ice', /^thawmother /i], ['fire', /^boiler-(king|queen) /i],
  ['feylady', /^fey queen /i], ['caster', /^flood-caller /i], ['corsair', / halfhand$/i], ['jackal', / laughing-jaw$/i], ['dryad', / stagheart$/i], ['crab', / of the tides$/i], ['siren', /^rusalka /i], ['kobold', /^trapmaster /i],
  // ---- who stands in a garrison is a soldier, whatever its place is called ----
  ['soldier', / garrison$|^settlement guards$/i],
  // ---- lords whose title, not their trade, says what they are ----
  ['king', /^the hollow (king|lord) |^grave-lord|of the fallen court$|the last mayor$|, thorn-crowned$|^the (barrow|crownless|tunnel) king$|^old king |\blich\b|twice-buried$|blackdamp queen|grey mayor/i],
  ['wyvern', /, old wing$|. venomtail$|^broodmother |wyvern/i],
  ['wurm', /the wurm below$|stonejaw$|^the blind king |\bworm|wurm|iceworm|(rockfall|bog|sand) wyrm|sandwyrm|grub|gem eater/i],
  ['storm', /. skyrender$|, storm-caller$|^the thunder-lord/i],
  ['gryphon', /gryphon|griffon|hippogriff|cloudclaw$|^storm-rider/i],
  ['mummy', /mummy|embalm|pharaoh|of the buried throne$|, sand-king$|undying satrap$|^tomb-king|wrapped dead|sun priest|sun-eaten|jackal-headed/i],
  ['legion', /^(legate|tribune) |^legion revenant|centurion|the unburied$|ninth standard|quaestor|unrelieved$/i],
  ['treant', /treant|^oakfather|the root-king$|^winter-root|, the frost-briar$|rimeheart$|rotfather|\boak$|lord of the glade$/i],
  ['thornknight', /^briar knight|^huntsman |hookhand$|^blighted warden|thorn-herald$|briarbound|thornbound|thorned|thorn (knight|archer|herald)|thorn-struck|thornwarden|briarsworn|castellan briar|hollow king's knight|rootbound|hedge sentry|hunt rider|thornspawn brute|^farmer thorne/i],
  ['dryad', /dryad|^thorn-druid|the undying$|reedmother$|gardener|thorn nun|thornmother's|withered matron|moss mother|mother bramble|the fallen$/i],
  ['plant', /the first hunter$|^elder-beast|thorn ?-?(beast|hulk|golem)|briar (stalker|elemental)|thorn-tyrant$|^the briar-lord|seedbearer$|briarwing$/i],
  ['reptile', /croak|\bsinks$|^marsh-king|^mire-mother|toad|\bfrog\b/i],
  ['sphinx', /sphinx|the sun-eyed$|^high priest|temple lion/i],
  ['feylady', /^the mist-queen|of the veil$|the trickster$|^thistle-lord|^(aurelix|brannon|fausta|livora)$/i],
  ['jotun', /, giant-king$|stone-stacker$|earthshaker$|\bjotun\b|mountain-breaker$|crag tyrant|falls titan|(hill|crag|frost|cloud|storm|glacier|wading|net-casting) giant|giant shaman/i],
  ['giant', /stonebelly$|of the crags$|troll|ogre|blackthorn brute|marta of the pits/i],
  ['nomad', /wellkeeper$|, khan of ashes$|^warlock-chief|^sheikh|^raider-prince|tollmaster|banner (champion|guard)|of the red sands$|caravan master|(sand|ash|dune) raider|dune archer|camel rider|desert assassin|nomad|water thief|steppe reaver|ash rider|war-drum|slag brute/i],
  ['corsair', /of no nation$|blackflag$|corsair|\bcove\b|wrecker$|wreck hoarder|\bbosun\b|^captain (?!aldra|eleven|saltbones)|one-eyed morrow|boarding brute|crow-nest|powder monkey|the lamplighter$|brandy runner|cave lookout|fuse lighter|quartermaster/i],
  ['reaver', /berserker|oathless|bloodaxe|fjord reaver|^sea-king|shield maiden|harpoon (thrower|widow)|raider archer|drake-rider$|wyrmbane$|ice-hut matron/i],
  ['fire', /^forgemaster (?!ilsa)|the unchained$|the bound flame$|(fire|forge|sun|sunfire|magma) elemental|^elemental$|forge(fire)? spirit|flame wraith|slag titan|(ash|stair)-?warden|auntie herself|eruption spawn|master caster|ash thrall/i],
  ['ghost', /^lantern-bearer|the unseen$|the mist-walker$|^the fog(walker|-mother)|(mist|fog) stalker|\bshade\b|wraith|ghast|phantom|lost soul|shadow$|vigil|lamplighter|caravan ghost|choir ghost|dwarf ghost|robber's ghost|corrupted spirit|gale spirit|\bmourner\b/i],
  ['crystal', /heart-warden$|of the red vein$|starborn$|shard-touched$|the resonance$|thousand facets$|^prism-lord|^the crystal seer|mirror choir|choir eternal|^the keeper vesper/i],
  // ---- fire, ice, storm: before the shapes, or a colossus of ice is a troll ----
  ['storm', /(storm|spark|lightning) elemental|thunderbolt|ball lightning|strider|thunder drummer|gale lord|storm (herald|that)|anvil cloud|old grumble|finger of the sky/i],
  ['ice', /frozen titan|(glacial|frost|ice) golem|glacier hulk|icicle warden|snow sentinel|(blizzard|whiteout) spirit|frostmaw|white silence/i],
  ['djinn', /djinn|efreet|seven fires$|smoke dancer/i],
  ['wisp', /wisp|ghost light|lamp ghost|cold lantern/i],
  ['banshee', /banshee|(weeping|pale) (bride|widow)|snow maiden|sister veil/i],
  // ---- the dead ----
  ['draugr', /draugr|frozen (dead|husk|husc|deckhand)|frostbound|ice-locked|icebound|barrow thane|(ice|rime|winter) jarl|third expedition|wyrmguard|captain eleven|^the lantern bearer/i],
  ['drowned', /drowned|^(barnacled )?brute$|marooned|fen wight|flooded miner|snuffed keeper|saltbones|admiral dust|(keelhauled|salted) sailor|sand-filled|(noose|brine) walker|evaporated|without a boat|kelp shepherd|anchor swinger|sunken bell$|tide warden|lonely pim|judge on the rope|last match|keeper upstairs|marrable|mother dust/i],
  ['fungus', /fungal|fungus|mushroom|mycel|myconid|spore(?! bat)|puffcap|puffball|glowcap|webcap|lantern cap|rot-mother|rot warden|plague mother/i],
  ['ghoul', /ghoul|ghul|corpse$|mound dweller|nameless dead|cocooned dead|(orchard|smoke|willow|mill) wight|returned miner|wither husk/i],
  ['cultist', /cultist|acolyte|abbot|\bmonk\b|\bnun\b|\bpriest\b|abyss-priest|black saint$|heresiarch|warlock|flagellant|whisperer|exiled mage|archivist|cantor$|clerk$|novice|sister ninefold|corpse-collector|plague doctor|timekeeper|\bidol\b|wears the moon/i],
  // ---- beasts, the rare shapes first ----
  ['scarecrow', /scarecrow/i],
  ['scorpion', /scorpion|goldtail$|venom-mother$|venomtail$|brood tyrant/i],
  ['spider', /spider|weaver|\bweb|widow|threads|tarantula|silk crawler|crystal crawler|cocoon horror|she who moults|(brood|hatch) mother|crawling queen/i],
  ['crab', /geode crawler/i],
  ['crystal', /shardback/i],
  ['centipede', /centipede|crawler/i],
  ['turtle', /turtle|tortoise|snapper|mirror shell/i],
  ['crystal', /crystal (basilisk|colossus|stalker|rose|elemental)|prism (beast|orchid)|shard(ling)? swarm|shard warden|prismatic warden/i],
  ['lizard', /lizard|salamander|skink|crocodile|iguana|basilisk/i],
  ['eel', /\beel\b|lamprey|leviathan|tide mother|hydra/i],
  ['snake', /\bviper|\basp\b|\bsnake|serpent|constrictor|green uncle/i],
  ['wyvern', /^skyrender$|tempest drake/i],
  ['serpent', /dragon|drake|wyrm|heartkeeper|goldscale|brood queen/i],
  ['hound', /hound(?!s )|mastiff|lurcher/i],
  ['jackal', /jackal|hyena|packlord|the scavenger$/i],
  ['wolf', /wolf|howler|\balpha\b|packmother|litter|greyhide$|fenrik/i],
  ['ram', /\bram\b|\bgoat\b/i],
  ['seal', /\bseal\b|walrus|tusked floe|mother blubber|grandfather harpoon|^the speaker$/i],
  ['mammoth', /mammoth/i],
  ['mole', /\bmole\b|burrower|umber hulk|ore-eater/i],
  ['kobold', /kobold|thousand burrows/i],
  ['yeti', /yeti|\bape\b/i],
  ['owlbear', /owlbear/i],
  ['rat', /rat\b|rats\b|\bvole\b|old gnaw/i],
  ['boar', /\bboar\b|\bhog\b|rootfang|tusker/i],
  ['bear', /\bbear\b/i],
  ['stag', /stag\b|\belk\b|\bdeer\b|\bhart\b/i],
  ['cat', /lynx|\bcat\b|panther|\blion\b/i],
  ['harpy', /harpy/i],
  ['gull', /gull\b|razorgull|stormgull|petrel|cormorant|\bskua|albatross|fulmar/i],
  ['hawk', /hawk|harrier|\broc\b|thunderbird|thunderbeak|thunderwing|gale swift|falcon|\beagle/i],
  ['bird', /parrot|bird that says|\bcrow\b|\braven\b|crowmother|magpie|vulture|\bowl\b|heron|reed stalker/i],
  ['bat', /\bbat\b/i],
  ['leech', /leech|bloat slug|fluke/i],
  ['beetle', /beetle|scarab|weevil|\btick\b|louse|\bmite\b|\bflea\b/i],
  ['swarm', /swarm|wasp|hive|drone|grotto mother|chitter/i],
  ['moth', /\bmoth\b/i],
  ['crab', /crab|barnaclebeard$|clawmother$|idwal of the tides|coin queen|scuttler|old crust|ship-cracker|reef stalker|saltmaw/i],
  ['siren', /siren|selkie|reef caller|lady of the pan/i],
  ['kraken', /voice of the deep$|kraken|(ink|kelp|sump) horror|(tidepool|weed|bilge|cistern) lurker|pool dweller|pearl eater|of the lowtide|lake sleeper|tide that|knocks from below|long breath|hollow howl$|ship-eater|^the tongue$|under-ice/i],
  ['fish', /\bfish|shark|\bpike\b|blackjaw|lantern lure/i],
  ['ooze', /ooze|slime|bloat|spitter|jelly/i],
  // ---- plants ----
  ['treant', /bark golem|heartwood sentinel|rotroot|briar titan|moss colossus|figurehead/i],
  ['thornling', /thornling|rootling|seedling|strangler|creeper|reed lurk|rot bloom|dread root|the bloom$|rootmother|root coil|rootmaw|bloomstalker|thornheart/i],
  // ---- stone and spirits ----
  ['dwarf', /\bdwarf\b|mine lord|forgemaster ilsa|rune-warden|last forgemaster|old knocker|shift boss|deep foreman|goldblind$|foreman brask|deep revenant/i],
  ['construct', /golem|construct|sentinel|gargoyle|(stone|sandstone) guardian|automaton|walking stone|standing stone|menhir|runestone|gatewarden|warden-engine|brass (proctor|magistrate)|pebblekin|fell over|stone that remembers|stone saint|twice-struck|thrall|watcher|crucible|hoist|unquenched|slagfather|bellows|vault that thinks/i],
  ['elemental', /elemental|devil|whirlwind|(bog|mire) hulk/i],
  ['bogle', /bogle/i],
  ['fae', /sprite|pixie|\bfae\b/i],
  ['demon', /\bimp\b|demon|fiend|redcap/i],
  ['caster', /\bhag\b|witch|\bhag-|bog-hag|hexer|shaman|granny|hermit/i],
  // ---- people ----
  ['bandit', /hedge brute|gresh$|mask hunter|blowpipe|painted champion/i],
  ['beast', /\bbull\b|behemoth|\bbeast\b|moor-beast|blackmane$|hulk\b|mauler|brute/i],
  ['soldier', /the pretender$|^free captain|^sellsword|the unbowed$|last charge$|(deserter|renegade|obsidian) knight|throne guard|templar|squire|deserter|mercenary|crossbow|exile$|oath|hollow guard|vault keeper|mouth guard/i],
  ['bandit', /bandit|brigand|cutpurse|highway|footpad|robber|bruiser|poacher|outlaw|greenhood$|cellar bravo|threepence|gallows pick|coiner|scavenger|thief/i],
  // ---- what is left goes by the words of its place ----
  ['undead', /skeleton|bone|dead\b|knight|wight|revenant|husk|cavalier|courtier|buried|bell ?-?ring|sexton|pallbearer|gravewright|last shift|long sleep|hanging judge|hangman|lych|barrow/i],
  ['horror', /horror|lurker|stalker|hunter|\bmaw\b|deep one|lightless|lanternjaw|the unlit|rot sovereign|larder|delver's bane|howl/i],
  ['giant', /giant|colossus|titan|ravager|weight of the mountain/i],
  ['fire', /ember|flame|fire|\bash\b|cinder|magma|lava|scorched|charred|molten|burnt|ever-burning|candle|tallow|false sun/i],
  ['crystal', /crystal|glass|shard|prism|quartz|\bgem|geode|mirror|refractor|heartstone|resonance|seam|lode/i],
  ['storm', /storm|thunder|lightning|spark|gale/i],
  ['ice', /\bice\b|frost|frozen|snow|rime|winter/i],
  ['plant', /thorn|briar|bramble|vine|\broot|reed|bloom|bark/i],
  ['ghost', /ghost|spirit/i],
];

/** The odd ones out, picked from their lore. By the whole name, or by the name without its dungeon prefix. */
export const NAMED: Record<string, string> = {
  'Quarry Colossus': 'construct', 'The Lanternkeeper': 'fungus', 'Mad Keeper Ulla': 'caster', 'The Candle Mother': 'caster', 'The Salt King': 'king', 'The Mirage Queen': 'feylady', 'The Steppe Burner': 'nomad',
  'Floe Hunter': 'bear', 'The Head Gardener': 'the-head-gardener', 'Under-Gardener': 'the-head-gardener',
  'Old Hob Hollin': 'scarecrow', 'The Thornfather': 'king', 'Mother Brine': 'caster', 'The Admiral': 'yeti', 'Skyrender': 'wyvern', 'Queen Venomtail': 'scorpion',
  'Broodmother Asvald': 'reaver', 'Broodmother Solveig': 'reaver', 'Hrothgar the Unburied': 'draugr', 'Ketil the Unburied': 'draugr', 'Torgil the Unburied': 'draugr',
  'Ossric the Unburied': 'undead', 'Rennick the Drowned': 'reptile', 'Master of Hounds Grizel': 'thornknight', 'Brood Guard': 'serpent',
  'The Thunderhead': 'jotun', 'Rock Skipper': 'jotun', 'Gudrun Big-Net': 'jotun', 'Hob Wetfoot': 'jotun', 'Sweeper Ulf': 'jotun', 'The Sky Matron': 'gryphon',
  'Cinder Colossus': 'fire', 'Rime Colossus': 'ice', 'Icicle Golem': 'ice', 'Wreck Picker': 'corsair', 'The Slag Brute': 'beast',
  // v0.45.4: the lands along the rivers
  'Dragonfly Swarm': 'swarm', 'Reed Cobra': 'snake', 'Cave Newt': 'lizard', 'Old Sobek-Tooth': 'lizard', 'Old Hundred-Teeth': 'lizard', 'Salt Hare': 'thorn-rabbit', 'Moor Adder': 'snake', 'Mud Hippo': 'beast', 'Tusked Otter': 'seal', 'Mother Quag': 'reptile', 'Lod Halfear': 'wolf', 'Old Rustgill': 'fire',
  'Willow Nixie': 'siren', 'Two-Moons-in-the-Water': 'siren', 'Old Man Alderroot': 'treant', 'Old Man Sedge': 'treant', 'Dagna the Unsleeping': 'dwarf', 'Keeper Aldous': 'ghost', 'Tower Sentry': 'soldier', 'Excise Turncoat': 'bandit',
  'Water Raider': 'bandit', 'Master of Hounds Brisa': 'thornknight',
  'Fat Lucinda Oyl': 'corsair', 'Nightcap Ned': 'corsair', 'Madame Quarter': 'corsair', 'The Polite Correspondent': 'corsair', 'Nine-Hundred-Ships Hesper': 'corsair', 'The Water Seller': 'corsair',
};

/** What stands in for a family, or for the portrait of one boss, until that picture is in assets/art (mob-<key>.webp), best first: `wurm: ['serpent']`.
 *  v0.42.4: everything is painted. A line for a new kind of creature goes again when its picture comes (tests/unit/mobfamily.test.ts says so). */
export const STAND_IN: Record<string, string[]> = {};

const bareOf = (name: string): string => name.replace(DUNGEON, '');
export const monsterFamily = (name: string): string | null => {
  const bare = bareOf(name);
  return NAMED[name] ?? WHALE_ART[name] ?? SUN_ART[name] ?? END_ART[name] ?? NAMED[bare] ?? RULES.find(([, re]) => re.test(bare))?.[0] ?? null;
};

const FAMILY = new Set(RULES.map(([f]) => f)), known = new Map<string, string[]>();
/** Every picture key that would do for this monster (its English name), best first: its own (dungeon kin share it), what stands in for that, its family's, the stand-ins. */
export function mobKeys(name: string): string[] {
  let keys = known.get(name);
  if (!keys) {
    // a creature that is called like a family ("Pale Serpent") has no picture of its own: mob-serpent is the family's
    const own = [...new Set([slugOf(name), slugOf(bareOf(name))])].filter((k) => !FAMILY.has(k)), f = monsterFamily(name);
    known.set(name, (keys = [...own, ...own.flatMap((k) => STAND_IN[k] ?? []), ...(f ? [f, ...(STAND_IN[f] ?? [])] : [])]));
  }
  return keys;
}
