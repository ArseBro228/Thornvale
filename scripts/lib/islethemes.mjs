// What the people of the islands leave behind (scripts/islegen.mjs asks here before scripts/lib/lootthemes.mjs, whose last
// answer is always a pelt or a fang). Same shape as THEMES there.
const S = (slot, type, noun, seed) => ({ slot, type, noun, seed });

export const ISLE_THEMES = [
  { own: true, re: /^(copper nun|kite priest|twice-struck saint|kiteless novice|thunder drummer)$/i, opts: [
    S('chest', 'robe', 'Singed Habit', { intellect: 2, spirit: 2 }), S('necklace', '', 'Copper Rosary', { spirit: 2, intellect: 1, resolve: 1 }),
    S('weapon', 'staff', 'Lightning Rod', { intellect: 3, spirit: 1 }), S('head', 'robe', 'Waxed Cowl', { intellect: 2, spirit: 1 }),
    S('hands', 'robe', 'Grounding Gloves', { intellect: 2, resolve: 1 }), S('ring', '', 'Copper Ring', { spirit: 2, intellect: 2 })] },
  { own: true, re: /(floe hunter|harpoon widow|blubber thief|ice-hut matron)$/i, opts: [
    S('weapon', 'pole1', 'Harpoon', { str: 2, dex: 2 }), S('chest', 'medium', 'Sealskin Coat', { vit: 2, resolve: 2 }),
    S('feet', 'medium', 'Fur Boots', { vit: 2, dex: 1 }), S('artifact', '', 'Whalebone Comb', { spirit: 2, resolve: 2 }),
    S('head', 'medium', 'Fur Cap', { vit: 2, resolve: 1 }), S('necklace', '', 'Walrus Tooth', { str: 2, vit: 2 })] },
  { own: true, re: /(mask hunter|blowpipe scout|bone drummer|idol bearer|painted champion|smoke dancer)$/i, opts: [
    S('head', 'light', 'Wooden Mask', { agi: 2, spirit: 1 }), S('shield', '', 'Painted Shield', { vit: 2, resolve: 2 }),
    S('weapon', 'totem', 'Little Idol', { spirit: 2, intellect: 2 }), S('necklace', '', 'Shark-Tooth String', { agi: 2, str: 2 }),
    S('weapon', 'pole1', 'Feathered Spear', { dex: 2, str: 2 }), S('shoulders', 'light', 'Parrot Cloak', { agi: 2, vit: 1 })] },
  { own: true, re: /(sailcloth nomad|wreck picker|anchor swinger|rock skipper|net-casting giantess|wading giant)$/i, opts: [
    S('chest', 'light', 'Sailcloth Coat', { agi: 2, vit: 2 }), S('weapon', 'blunt2', 'Anchor', { str: 3, vit: 1 }),
    S('artifact', '', 'Ship in a Bottle', { intellect: 2, dex: 2 }), S('hands', 'medium', 'Rope Gloves', { str: 2, dex: 1 }),
    S('ring', '', 'Porthole Ring', { resolve: 2, vit: 2 }), S('legs', 'medium', 'Canvas Breeches', { vit: 2, agi: 1 })] },
  { own: true, re: /(corsair|fuse lighter|crow-nest shot|boarding brute|bully|brandy runner|wrecker|lookout|bosun|gull thief)$/i, opts: [
    S('weapon', 'slash1', 'Cutlass', { str: 2, dex: 1 }), S('head', 'medium', 'Bandana', { dex: 2, vit: 1 }),
    S('weapon', 'pierce1', 'Marlinspike', { dex: 3, agi: 1 }), S('ring', '', 'Gold Earring', { dex: 2, agi: 1, str: 1 }),
    S('chest', 'medium', 'Captain\'s Coat', { dex: 1, vit: 2, str: 1 }), S('feet', 'medium', 'Sea Boots', { vit: 2, agi: 1 }),
    S('artifact', '', 'Lucky Coin', { dex: 2, agi: 2 }), S('hands', 'light', 'Fingerless Gloves', { dex: 2, agi: 1 })] },
  { own: true, re: /(keeper|marooned dead|keelhauled sailor|noose walker|sand-filled mate|salted sailor|dry drowned|walking figurehead|bell-watch skeleton|evaporated man|brine walker|explorer|frozen deckhand|reaver|weed lurker|under-ice shape)$/i, opts: [
    S('chest', 'medium', 'Oilskin', { vit: 2, resolve: 2 }), S('artifact', '', 'Cracked Compass', { intellect: 2, spirit: 2 }),
    S('necklace', '', 'Bell Rope', { resolve: 2, spirit: 1 }), S('weapon', 'blunt1', 'Belaying Pin', { str: 3, resolve: 1 }),
    S('head', 'medium', 'Salt-Stiff Cap', { vit: 2, resolve: 1 }), S('ring', '', 'Wedding Ring', { spirit: 2, resolve: 2 }),
    S('legs', 'light', 'Tar Trousers', { vit: 2, agi: 1 }), S('weapon', 'slash1', 'Rusted Cutlass', { str: 3, vit: 1 })] },
  { own: false, re: /(standing stone|pebblekin|menhir|moss colossus|pan golem|rod golem|runestone sentry)$/i, opts: [
    S('chest', 'heavy', 'Stoneplate', { vit: 3, resolve: 1 }), S('weapon', 'blunt2', 'Maul', { str: 3, vit: 1 }), S('shield', '', 'Slab Shield', { vit: 2, resolve: 2 }),
    S('ring', '', 'Pebble Ring', { vit: 2, resolve: 2 }), S('artifact', '', 'Heart', { vit: 2, resolve: 1, str: 1 }), S('hands', 'heavy', 'Fists', { str: 2, vit: 1 })] },
  { own: false, re: /(cold lantern|salt devil|spirit|lamp ghost|rum wraith)$/i, opts: [
    S('artifact', '', 'Essence', { intellect: 3, spirit: 1 }), S('ring', '', 'Glimmer Ring', { intellect: 2, agi: 1 }), S('head', 'robe', 'Veil', { intellect: 2, spirit: 2 }),
    S('weapon', 'wand', 'Wick Wand', { intellect: 3, spirit: 1 }), S('necklace', '', 'Glow Pendant', { spirit: 2, intellect: 2 })] },
  { own: false, re: /(parrot|cormorant|swift)$/i, opts: [
    S('head', 'light', 'Feather Cap', { agi: 2, dex: 1 }), S('shoulders', 'light', 'Feather Mantle', { agi: 2, vit: 1 }), S('artifact', '', 'Tail Feather', { agi: 2, dex: 2 }),
    S('weapon', 'bow', 'Feather Bow', { dex: 3, agi: 1 }), S('necklace', '', 'Plume Charm', { agi: 2, spirit: 1 })] },
  { own: false, re: /(tarantula)$/i, opts: [
    S('chest', 'robe', 'Silk Robe', { intellect: 2, spirit: 1, agi: 1 }), S('hands', 'light', 'Silk Gloves', { dex: 2, agi: 1 }), S('ring', '', 'Venom Ring', { dex: 2, agi: 2 })] },
];
