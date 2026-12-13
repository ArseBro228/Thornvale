// Item themes shared by scripts/lootgen.mjs (v0.18.3) and scripts/landgen.mjs (v0.20.4).
export function hash(s) {
  let h = 2166136261;
  for (const ch of s) h = Math.imul(h ^ ch.charCodeAt(0), 16777619);
  return h >>> 0;
}

// slot, type (weapon type or armor type, '' for jewelry and shields), noun, seed weights
export const S = (slot, type, noun, seed) => ({ slot, type, noun, seed });
export const BEAST = [
    S('chest', 'light', 'Pelt Jerkin', { agi: 2, dex: 1, vit: 1 }), S('shoulders', 'light', 'Hide Mantle', { agi: 2, vit: 1 }),
    S('weapon', 'pierce1', 'Fang Knife', { dex: 3, agi: 1 }), S('necklace', '', 'Claw Necklace', { agi: 2, str: 2 }),
    S('head', 'light', 'Skull Cap', { vit: 2, agi: 1 }), S('legs', 'light', 'Hide Leggings', { agi: 2, vit: 1 }),
    S('hands', 'light', 'Paw Gloves', { dex: 2, agi: 1 }), S('feet', 'light', 'Pelt Boots', { agi: 2, vit: 1 })];
// Themes: the first whose pattern matches the monster's name wins. `own` = the name takes "'s".
export const THEMES = [
  { id: 'knight', own: true, re: /(knight|templar|soldier|huskarl|squire|executioner|draugr|captain|guard\b|sentry|banner|warden|huscarl|reaver|rider)s?\b/i, opts: [
    S('chest', 'heavy', 'Hauberk', { str: 2, vit: 2, resolve: 1 }), S('head', 'heavy', 'Helm', { str: 1, vit: 2, resolve: 2 }),
    S('weapon', 'slash2', 'Greatsword', { str: 3, vit: 1 }), S('shield', '', 'Kite Shield', { vit: 2, resolve: 2 }),
    S('weapon', 'pole2', 'Halberd', { str: 3, resolve: 1 }), S('shoulders', 'heavy', 'Pauldrons', { str: 2, vit: 1, resolve: 1 }),
    S('hands', 'heavy', 'Gauntlets', { str: 2, resolve: 1 }), S('legs', 'heavy', 'Legplates', { vit: 2, str: 1 }) ] },
  { id: 'rogue', own: true, re: /(bandit|cutpurse|footpad|raider|smuggler|robber|wrecker|nomad|highwayman|thief|deckhand|fisher|miner|gang|chief|townsman|lackey|scavenger|delver)s?\b/i, opts: [
    S('weapon', 'pierce1', 'Dirk', { dex: 3, agi: 1 }), S('chest', 'medium', 'Brigandine', { dex: 1, vit: 2, str: 1 }),
    S('hands', 'light', 'Gloves', { dex: 2, agi: 1 }), S('feet', 'light', 'Boots', { agi: 2, dex: 1 }),
    S('weapon', 'slash1', 'Cutlass', { str: 2, dex: 1 }), S('weapon', 'bow', 'Shortbow', { dex: 3, agi: 1 }),
    S('ring', '', 'Signet', { dex: 2, agi: 1, str: 1 }), S('head', 'medium', 'Hood', { dex: 2, vit: 1 }) ] },
  { id: 'caster', own: true, re: /(cultist|priest|shaman|witch|hag|acolyte|seer|monk|nun|hermit|caller|mourner|weaver(?! spider)|harper|tidecaller|stormcaller|martyr|siren|selkie|herald|bellringer|revenant|djinn)s?\b/i, opts: [
    S('chest', 'robe', 'Vestments', { intellect: 2, spirit: 2 }), S('weapon', 'staff', 'Staff', { intellect: 3, spirit: 1 }),
    S('weapon', 'grimoire', 'Prayer Book', { intellect: 2, spirit: 2 }), S('head', 'robe', 'Cowl', { intellect: 2, spirit: 1 }),
    S('necklace', '', 'Rosary', { spirit: 2, intellect: 1, resolve: 1 }), S('weapon', 'totem', 'Fetish', { intellect: 2, spirit: 2 }),
    S('hands', 'robe', 'Wraps', { intellect: 2, resolve: 1 }), S('weapon', 'wand', 'Wand', { intellect: 3, spirit: 1 }) ] },
  { id: 'dead', own: false, re: /(dead|mummy|ghoul|corpse|husk|zombie|skeleton|bone|barrow|wight|crypt|tomb|gibbet|hanged|gallows|frozen dead|rope)s?\b/i, opts: [
    S('necklace', '', 'Finger-bone Necklace', { spirit: 2, resolve: 2 }), S('weapon', 'scythe', 'Grave Scythe', { intellect: 3, resolve: 1 }),
    S('shoulders', 'heavy', 'Grave Pauldrons', { vit: 2, resolve: 1 }), S('ring', '', 'Burial Ring', { spirit: 2, intellect: 1 }),
    S('legs', 'robe', 'Shroud Leggings', { spirit: 2, resolve: 1 }), S('head', 'medium', 'Death Mask', { resolve: 2, vit: 1 }),
    S('weapon', 'blunt1', 'Bone Club', { str: 3, resolve: 1 }), S('artifact', '', 'Grave Lantern', { spirit: 2, intellect: 2 }) ] },
  { id: 'beast', own: false, re: /(wolf|hound|jackal|lynx|cat|bear|boar|hog|vole|rabbit|rat|mole|howler|hunter|stalker|elk|stag|mammoth|yeti|walrus|seal|bull|alpha|matriarch|packmother|ravager|creeper|ram|goat|cub|beast|thornbeast|burrower)s?\b/i, opts: BEAST },
  { id: 'spirit', own: false, re: /(wisp|sprite|spirit|elemental|shade|wraith|ghost|spectre|specter|light\b|phantom|shadow|reflection|mirror self|echo|bolt|thunderbolt|lumen|static)s?\b/i, opts: [
    S('artifact', '', 'Essence', { intellect: 3, spirit: 1 }), S('ring', '', 'Glimmer Ring', { intellect: 2, agi: 1 }),
    S('weapon', 'wand', 'Wisp Wand', { intellect: 3, spirit: 1 }), S('necklace', '', 'Glow Pendant', { spirit: 2, intellect: 2 }),
    S('head', 'robe', 'Veil', { intellect: 2, spirit: 2 }), S('shoulders', 'robe', 'Mantle', { spirit: 2, resolve: 1 }) ] },
  { id: 'stone', own: false, re: /(golem|construct|sentinel|guardian|colossus|titan|giant|gargoyle|walking stone|stone imp|statue|leviathan)s?\b/i, opts: [
    S('chest', 'heavy', 'Stoneplate', { vit: 3, resolve: 1 }), S('weapon', 'blunt2', 'Maul', { str: 3, vit: 1 }),
    S('shield', '', 'Slab Shield', { vit: 2, resolve: 2 }), S('ring', '', 'Core Ring', { vit: 2, resolve: 2 }),
    S('legs', 'heavy', 'Legguards', { vit: 2, str: 1 }), S('hands', 'heavy', 'Fists', { str: 2, vit: 1 }), S('artifact', '', 'Heartstone', { vit: 2, resolve: 1, str: 1 }) ] },
  { id: 'brute', own: false, re: /(troll|ogre|brute|yeti|hulk|bellower|horror|beast|thing|bloat)s?\b/i, opts: [
    S('weapon', 'blunt2', 'Club', { str: 3, vit: 1 }), S('chest', 'medium', 'Hide Coat', { vit: 2, str: 2 }),
    S('weapon', 'blunt1', 'Knuckle Bone', { str: 3, vit: 1 }), S('necklace', '', 'Tooth Necklace', { str: 2, vit: 2 }),
    S('shoulders', 'medium', 'Shoulder Hide', { vit: 2, str: 1 }), S('feet', 'medium', 'Foot Wraps', { vit: 2, str: 1 }) ] },
  { id: 'scale', own: false, re: /(drake|wyrm|wyvern|serpent|viper|(?<![a-z])asp|snake|eel|salamander|skink|lizard|wurm|worm|crocodile|pike|shark)s?\b/i, opts: [
    S('chest', 'medium', 'Scale Coat', { vit: 2, dex: 1, str: 1 }), S('weapon', 'pierce1', 'Fang Dagger', { dex: 3, agi: 1 }),
    S('shoulders', 'medium', 'Scale Spaulders', { vit: 2, resolve: 1 }), S('hands', 'medium', 'Scale Gloves', { dex: 2, vit: 1 }),
    S('necklace', '', 'Fang Pendant', { agi: 2, dex: 2 }), S('shield', '', 'Scale Shield', { vit: 2, resolve: 1, str: 1 }),
    S('weapon', 'pierce2', 'Tooth Spear', { str: 3, dex: 1 }), S('feet', 'light', 'Scale Boots', { agi: 2, vit: 1 }) ] },
  { id: 'shell', own: false, re: /(beetle|crab|tortoise|turtle|snapper|scarab|scuttler|shell|barnacle|walrus|seal\b)s?\b/i, opts: [
    S('shield', '', 'Shell Shield', { vit: 2, resolve: 2 }), S('chest', 'heavy', 'Carapace', { vit: 3, resolve: 1 }),
    S('shoulders', 'heavy', 'Shell Pauldrons', { vit: 2, resolve: 1 }), S('head', 'heavy', 'Shell Helm', { vit: 2, str: 1 }),
    S('ring', '', 'Shell Ring', { resolve: 2, vit: 2 }), S('hands', 'medium', 'Claw Gloves', { str: 2, vit: 1 }) ] },
  { id: 'silk', own: false, re: /(spider|widow|weaver|webspinner|silk|webcap|cocoon|crawler|scorpion|wasp|moth)s?\b/i, opts: [
    S('chest', 'robe', 'Silk Robe', { intellect: 2, spirit: 1, agi: 1 }), S('hands', 'light', 'Silk Gloves', { dex: 2, agi: 1 }),
    S('legs', 'light', 'Silk Leggings', { agi: 2, dex: 1 }), S('weapon', 'pierce1', 'Stinger', { dex: 3, agi: 1 }),
    S('ring', '', 'Venom Ring', { dex: 2, agi: 2 }), S('head', 'robe', 'Silk Hood', { intellect: 2, spirit: 1 }) ] },
  { id: 'wing', own: false, re: /(harpy|raven|crow|gull|hawk|roc\b|roc |gryphon|petrel|vulture|magpie|bat\b|harrier|eagle|owl|fledgling|flock)s?\b/i, opts: [
    S('head', 'light', 'Feather Cap', { agi: 2, dex: 1 }), S('shoulders', 'light', 'Feather Mantle', { agi: 2, vit: 1 }),
    S('weapon', 'bow', 'Feather Bow', { dex: 3, agi: 1 }), S('artifact', '', 'Talon', { agi: 2, dex: 2 }),
    S('feet', 'light', 'Swift Boots', { agi: 2, dex: 1 }), S('necklace', '', 'Plume Charm', { agi: 2, spirit: 1 }) ] },
  { id: 'wood', own: false, re: /(treant|thornling|rootling|root|bark|briar|thorn|bramble|dryad|gorse|nettle|bloom|reed|willow|orchard|apple|scarecrow|strangler|gnarl|heartwood|elk|stag|ram\b|goat)s?\b/i, opts: [
    S('weapon', 'totem', 'Root Totem', { spirit: 2, intellect: 2 }), S('weapon', 'qstaff', 'Staff', { dex: 3, vit: 1 }),
    S('shield', '', 'Bark Shield', { vit: 2, resolve: 2 }), S('chest', 'medium', 'Barkmail', { vit: 2, resolve: 1, str: 1 }),
    S('legs', 'medium', 'Thorned Greaves', { str: 1, vit: 2 }), S('necklace', '', 'Seed Charm', { spirit: 2, vit: 2 }),
    S('weapon', 'pole1', 'Thorn Spear', { str: 2, dex: 2 }), S('head', 'medium', 'Antler Crown', { vit: 2, spirit: 1 }) ] },
  { id: 'fungus', own: false, re: /(mycelid|sporeling|spore|fungal|puffball|cap\b|myconid|mould|mold|mushroom|inkcap|maggot)s?\b/i, opts: [
    S('chest', 'robe', 'Spore Robe', { intellect: 2, spirit: 2 }), S('artifact', '', 'Spore Sac', { intellect: 2, vit: 1 }),
    S('head', 'robe', 'Cap Hood', { spirit: 2, intellect: 1 }), S('ring', '', 'Mycel Ring', { spirit: 2, vit: 2 }),
    S('hands', 'robe', 'Gill Gloves', { intellect: 2, spirit: 1 }), S('weapon', 'staff', 'Stalk Staff', { intellect: 3, spirit: 1 }) ] },
  { id: 'fire', own: false, re: /(imp\b|fiend|fire|ember|cinder|magma|lava|flame|forge|ash|brimstone|sulphur|pyre|smoke|scorch|char\b|sun|eruption|slag|obsidian|basalt|cauldron)s?\b/i, opts: [
    S('weapon', 'wand', 'Ember Wand', { intellect: 3, spirit: 1 }), S('ring', '', 'Cinder Ring', { intellect: 2, str: 1 }),
    S('artifact', '', 'Coal Heart', { intellect: 2, vit: 2 }), S('hands', 'heavy', 'Forge Gauntlets', { str: 2, vit: 1 }),
    S('weapon', 'slash1', 'Ember Blade', { str: 3, vit: 1 }), S('chest', 'robe', 'Ash Robe', { intellect: 2, resolve: 2 }) ] },
  { id: 'ice', own: false, re: /(ice|frost|rime|snow|glacier|glacial|hoar|sleet|blizzard|icicle|tundra|crownfrost|mammoth)s?\b/i, opts: [
    S('chest', 'medium', 'Frost Furs', { vit: 2, resolve: 2 }), S('weapon', 'pierce2', 'Ice Pike', { str: 3, vit: 1 }),
    S('necklace', '', 'Rime Pendant', { resolve: 2, spirit: 1 }), S('head', 'light', 'Fur Hood', { vit: 2, agi: 1 }),
    S('feet', 'medium', 'Snow Boots', { vit: 2, dex: 1 }), S('weapon', 'staff', 'Frost Staff', { intellect: 3, resolve: 1 }) ] },
  { id: 'storm', own: false, re: /(storm|thunder|lightning|spark|gale|tempest|wind|whirlwind|cloud|dust devil|sky)s?\b/i, opts: [
    S('weapon', 'staff', 'Storm Staff', { intellect: 3, spirit: 1 }), S('ring', '', 'Spark Ring', { agi: 2, intellect: 1 }),
    S('artifact', '', 'Bottled Gale', { agi: 2, intellect: 2 }), S('feet', 'light', 'Gale Boots', { agi: 2, dex: 1 }),
    S('weapon', 'pole1', 'Bolt Spear', { dex: 2, str: 2 }), S('shoulders', 'light', 'Storm Mantle', { agi: 2, vit: 1 }) ] },
  { id: 'crystal', own: false, re: /(crystal|glass|shard|prism|quartz|geode|gem|mirror|resonant|hourglass|starfall|voidglass|mind)s?\b/i, opts: [
    S('artifact', '', 'Prism', { intellect: 3, spirit: 1 }), S('ring', '', 'Crystal Ring', { intellect: 2, spirit: 2 }),
    S('weapon', 'wand', 'Shard Wand', { intellect: 3, agi: 1 }), S('shield', '', 'Glass Shield', { resolve: 2, vit: 2 }),
    S('head', 'robe', 'Crystal Circlet', { intellect: 2, spirit: 1 }), S('weapon', 'pierce1', 'Glass Knife', { dex: 3, agi: 1 }) ] },
  { id: 'slime', own: false, re: /(slime|ooze|toad|croaker|leech|slug|bog|mire|rot|blight|plague|gnat|swarm|hive|lurk|mimic|bell eel)s?\b/i, opts: [
    S('ring', '', 'Slick Ring', { vit: 2, spirit: 1 }), S('necklace', '', 'Toad Stone', { vit: 2, resolve: 1, spirit: 1 }),
    S('hands', 'light', 'Slick Gloves', { dex: 2, agi: 1 }), S('feet', 'light', 'Bog Boots', { vit: 1, agi: 2 }),
    S('artifact', '', 'Venom Gland', { dex: 2, intellect: 2 }), S('weapon', 'pierce1', 'Barbed Knife', { dex: 3, agi: 1 }) ] },
  { id: 'any', own: false, re: /.*/, opts: BEAST },
];

// Two per place, themed on the land: [uncommon piece, rare keepsake].
export const LAND = {
  meadow: [[S('chest', 'medium', 'Farmguard Coat', { vit: 2, str: 1 }), S('weapon', 'pole1', 'Pitchfork', { str: 2, dex: 2 }), S('head', 'light', 'Straw Hat', { agi: 2, vit: 1 }), S('weapon', 'slash1', 'Sickle-blade', { str: 2, dex: 1 })],
           [S('necklace', '', 'Hearth Locket', { vit: 2, spirit: 2 }), S('ring', '', 'Harvest Ring', { str: 2, vit: 2 }), S('artifact', '', 'Lucky Horseshoe', { agi: 2, dex: 1, vit: 1 })]],
  fungal: [[S('chest', 'robe', 'Mycel Robe', { intellect: 2, spirit: 2 }), S('weapon', 'totem', 'Mushroom Totem', { spirit: 2, intellect: 2 }), S('legs', 'light', 'Mossy Leggings', { agi: 2, vit: 1 }), S('hands', 'robe', 'Spore Mitts', { intellect: 2, spirit: 1 })],
           [S('artifact', '', 'Glowcap Lantern', { intellect: 2, spirit: 2 }), S('ring', '', 'Fairy Ring', { spirit: 2, agi: 1 }), S('necklace', '', 'Spore Locket', { intellect: 2, vit: 1 })]],
  fen:    [[S('feet', 'light', 'Wading Boots', { agi: 2, vit: 1 }), S('weapon', 'pole1', 'Eel Gig', { dex: 2, str: 2 }), S('chest', 'medium', 'Reedmail', { vit: 2, dex: 1 }), S('head', 'light', 'Reed Hood', { agi: 2, vit: 1 })],
           [S('necklace', '', 'Bog Amber', { spirit: 2, resolve: 2 }), S('artifact', '', 'Marsh Lantern', { intellect: 2, spirit: 1 }), S('ring', '', 'Peat Ring', { vit: 2, resolve: 1 })]],
  coast:  [[S('weapon', 'slash1', 'Sea Cutlass', { str: 2, dex: 1 }), S('chest', 'light', 'Oilskin Coat', { agi: 2, vit: 1 }), S('weapon', 'pole1', 'Harpoon', { str: 2, dex: 2 }), S('hands', 'medium', 'Rope Gloves', { str: 1, dex: 2 })],
           [S('necklace', '', 'Pearl Necklace', { spirit: 2, intellect: 2 }), S('ring', '', 'Coral Ring', { vit: 2, spirit: 1 }), S('artifact', '', 'Sailor\'s Compass', { agi: 2, dex: 2 })]],
  highland: [[S('chest', 'heavy', 'Hillfort Mail', { str: 2, vit: 2 }), S('shield', '', 'Heather Shield', { vit: 2, resolve: 2 }), S('weapon', 'slash2', 'Claymore', { str: 3, vit: 1 }), S('feet', 'medium', 'Hill Boots', { vit: 2, dex: 1 })],
             [S('necklace', '', 'Barrow Torc', { str: 2, resolve: 2 }), S('ring', '', 'Heath Ring', { vit: 2, str: 1 }), S('artifact', '', 'Standing Stone Chip', { resolve: 2, spirit: 2 })]],
  volcano: [[S('hands', 'heavy', 'Lava Gauntlets', { str: 2, vit: 1 }), S('weapon', 'blunt1', 'Basalt Mace', { str: 3, vit: 1 }), S('chest', 'robe', 'Cinder Robe', { intellect: 2, resolve: 2 }), S('weapon', 'wand', 'Magma Wand', { intellect: 3, spirit: 1 })],
             [S('ring', '', 'Obsidian Ring', { intellect: 2, str: 2 }), S('artifact', '', 'Ember Heart', { intellect: 3, vit: 1 }), S('necklace', '', 'Sulphur Amulet', { resolve: 2, vit: 2 })]],
  desert: [[S('head', 'light', 'Sand Veil', { agi: 2, dex: 1 }), S('weapon', 'slash1', 'Scimitar', { dex: 2, str: 2 }), S('chest', 'light', 'Desert Wraps', { agi: 2, vit: 1 }), S('weapon', 'bow', 'Recurve Bow', { dex: 3, agi: 1 })],
           [S('artifact', '', 'Sun Idol', { intellect: 2, spirit: 2 }), S('ring', '', 'Scarab Ring', { agi: 2, intellect: 1 }), S('necklace', '', 'Sand-glass Pendant', { agi: 2, spirit: 2 })]],
  ash:    [[S('chest', 'medium', 'Steppe Lamellar', { str: 1, vit: 2, dex: 1 }), S('weapon', 'bow', 'Horse Bow', { dex: 3, agi: 1 }), S('head', 'medium', 'Spiked Helm', { vit: 2, str: 1 }), S('weapon', 'slash1', 'Sabre', { str: 2, dex: 2 })],
           [S('necklace', '', 'Khan\'s Token', { str: 2, resolve: 2 }), S('ring', '', 'Ashen Ring', { resolve: 2, vit: 1 }), S('artifact', '', 'War Drum Charm', { str: 2, vit: 2 })]],
  ice:    [[S('chest', 'medium', 'Bearskin', { vit: 3, str: 1 }), S('weapon', 'slash2', 'Ice Axe', { str: 3, vit: 1 }), S('hands', 'light', 'Fur Mittens', { dex: 2, vit: 1 }), S('feet', 'heavy', 'Spiked Boots', { vit: 2, str: 1 })],
           [S('necklace', '', 'Frozen Tear', { spirit: 2, intellect: 2 }), S('ring', '', 'Rime Ring', { resolve: 2, intellect: 1 }), S('artifact', '', 'Everfrost Shard', { intellect: 2, resolve: 2 })]],
  cavern: [[S('head', 'heavy', 'Miner\'s Helm', { vit: 2, str: 1 }), S('weapon', 'pierce2', 'Pickaxe', { str: 3, vit: 1 }), S('hands', 'medium', 'Delver Gloves', { str: 1, dex: 2 }), S('chest', 'heavy', 'Dwarf-forged Plate', { str: 2, vit: 2 })],
           [S('ring', '', 'Deep Gem Ring', { intellect: 2, vit: 2 }), S('artifact', '', 'Glowworm Jar', { spirit: 2, intellect: 1 }), S('necklace', '', 'Rune Stone', { resolve: 2, intellect: 2 })]],
  wither: [[S('weapon', 'scythe', 'Reaper\'s Scythe', { intellect: 3, resolve: 1 }), S('chest', 'robe', 'Mourning Robe', { spirit: 2, resolve: 2 }), S('head', 'heavy', 'Gallows Helm', { vit: 2, resolve: 1 }), S('weapon', 'blunt2', 'Gibbet Hammer', { str: 3, resolve: 1 })],
           [S('necklace', '', 'Noose Charm', { resolve: 2, spirit: 2 }), S('ring', '', 'Withered Ring', { intellect: 2, resolve: 1 }), S('artifact', '', 'Black Apple', { spirit: 2, vit: 2 })]],
  storm:  [[S('shoulders', 'light', 'Windcloak', { agi: 2, vit: 1 }), S('weapon', 'pole2', 'Lightning Glaive', { str: 3, dex: 1 }), S('feet', 'light', 'Cloudstriders', { agi: 2, dex: 1 }), S('weapon', 'staff', 'Thunder Rod', { intellect: 3, spirit: 1 })],
           [S('ring', '', 'Static Ring', { agi: 2, intellect: 2 }), S('artifact', '', 'Thunder Egg', { intellect: 2, agi: 2 }), S('necklace', '', 'Storm Feather', { agi: 2, spirit: 1 })]],
  crystal: [[S('chest', 'robe', 'Prism Robe', { intellect: 2, spirit: 2 }), S('shield', '', 'Crystal Aegis', { resolve: 2, vit: 2 }), S('weapon', 'wand', 'Prism Wand', { intellect: 3, spirit: 1 }), S('head', 'robe', 'Glass Diadem', { intellect: 2, spirit: 1 })],
            [S('ring', '', 'Singing Ring', { spirit: 2, intellect: 2 }), S('artifact', '', 'Resonant Geode', { intellect: 3, resolve: 1 }), S('necklace', '', 'Rainbow Shard', { agi: 2, intellect: 2 })]],
};
LAND.mountain = LAND.highland; LAND.fog = LAND.fen;
