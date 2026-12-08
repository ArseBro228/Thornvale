// Newest first. Add an entry for every release and bump "version" in package.json.
// The in-game "What's new" window shows any entries newer than the last one a
// player has seen. Keep CHANGELOG.md in sync (copy the same text).
export interface PatchNote {
  version: string;
  date: string;
  title: string;
  changes: string[];
}

export const PATCH_NOTES: PatchNote[] = [
  {
    version: '0.3.2',
    date: '2026-12-08',
    title: 'Not alone',
    changes: [
      'Companions are real now. Every Ranger has a Young Wolf from level 1, Beastmasters raise a stronger Grey Wolf (Alpha Wolf with the Alpha capstone), and Rootcaller Arcanists fight beside a Thornling made of living vines.',
      "You can see them: companions stand under your health bar in every fight with their own HP bar, and on each hero's card in party fights.",
      'Companions attack after you every turn, in fights by hand, auto-combat, offline auto and party fights. The monster now goes for your companion about 30% of the time (never with a crushing blow). A fallen companion sits out the rest of the fight and is back for the next one.',
      'Companion nodes in the skill tree (Wolf Companion, Alpha, Thornlash, Heart of the Grove) now make your companion hit harder instead of adding an invisible extra hit.',
      'Wild Growth now summons Thorny Vines that lash the monster for 4 turns, shown with a turn counter. They no longer use up the lingering-damage slot, so they stack with poisons and curses.',
      "Beastmaster skills (Maul, Pack Hunt, Alpha's Call) are now done by your wolf while it stands.",
      'Guide: new section on companions and summons.',
    ],
  },
  {
    version: '0.3.1',
    date: '2026-12-08',
    title: 'Buckle up',
    changes: [
      'The belt is now real gear: a new belt slot on the Hero tab. Belts drop as loot with their own quality, rarity and bonus attributes, can be sold or put on the auction house, and the Smith upgrades them +1 to +5.',
      'Your belt decides how many consumables you can use in one fight and how many of each you can carry. Better belts drop in later zones: from the Worn Belt (3 per fight, carries 30) up to the King\'s Baldric (7 per fight, carries 200).',
      'Rarer and better-quality belts carry more. Each Smith upgrade adds 4 to what you carry, and +2 and +4 each add one more use per fight. Legendary and mythical belts give one more use too.',
      'Every hero has been given a Worn Belt, already worn, so you still get 3 uses per fight. With no belt at all you get 1 use and carry 20.',
      'Nothing in your pouch was taken away. If you carry more than your belt holds, you keep it all, but you can\'t buy or earn more of that kind until you are under the limit.',
      'Guide updated: the Gear section explains belts.',
    ],
  },
  {
    version: '0.3.0',
    date: '2026-12-08',
    title: 'Heart and mind',
    changes: [
      'One bar for health and mana: the bar at the top of the screen now shows HP on the left half and mana on the right half. Lost HP empties from the left edge toward the middle, and spent mana empties from the right edge toward the middle.',
      'The same bar is used in fights and on every hero\'s card in party fights, with the damage trail, floating numbers, shields and low-HP glow from the last update. Heroes with no mana get a plain HP bar.',
      'On phones the health and mana bar now gets the full width at the top.',
      'Guide updated for today\'s features: a section on the new bar, plus notes on smith upgrades, auction listings (up to 10 at once) and party fight cards.',
      'Behind the scenes: checked that today\'s five updates (rarity tiers, skill tree, Hearthmoor, damage types and parties, the HP fix) all work together, on the live server too.',
      'Fixed: in the admin panel, older items in a hero\'s bag showed no rarity colour.',
    ],
  },
  {
    version: '0.2.9',
    date: '2026-12-08',
    title: 'Fire, frost and friends',
    changes: [
      'Parties: invite up to 3 other heroes from the new Party panel on the Adventure tab. The leader picks a monster with Fight together, and everyone in the party who is there and free joins the fight.',
      'Party fights: everyone acts each turn, then the monster strikes. It has +75% HP per extra hero, strikes twice a turn against 3 or more, and goes for Wardens and defenders more often. Every hero gets full XP, 75% of the gold and their own loot roll.',
      'Damage types: every hit is now physical, fire, frost, lightning, poison, shadow or arcane. Spells and poisons carry their element.',
      'Monsters now deal their own type of damage and have resistances and weak spots, shown under their names (fire creatures fear frost, briars burn, the dead ignore poison, spirits shrug off steel). Hitting a weak spot deals more damage.',
      'Hero resistances: Intellect now gives resistance to fire, frost, lightning, shadow and arcane, and Vitality gives poison resistance. See them on the Hero tab.',
      'Intellect is stronger: magic skills now get +2.5% damage per point (was 1.5%), and every other damaging skill gets +0.5% per point.',
      'New health and mana bars: smoother, easier to read, with a trail that shows how much a hit took, floating numbers, shields shown on the bar, and a warning glow when HP is low.',
      'Auto-combat and the Skills shortcut now prefer skills that hit a monster\'s weak spot.',
      'Fixed: in fights you play by hand, mana, shields and lingering damage were not kept between turns (mana was always full).',
    ],
  },
  {
    version: '0.2.8',
    date: '2026-12-08',
    title: 'Hearthmoor, the Starting City',
    changes: [
      'New City tab: Hearthmoor, the last walls before the thorns.',
      'Quests: Captain Brannoc, Old Mag and Sister Wren each give a chain of quests with gold, XP, gear and potions as rewards. A bounty board posts repeatable bounties near your level every 20 hours.',
      'New belt slot for consumables. Bandages are no longer free in every fight: they come from your belt, up to 3 per fight, and every hero gets 20 to start. Buy more, and stronger potions (some restore mana), at the Apothecary.',
      'The Smith repairs gear and upgrades it from +1 to +5. Each level adds 8% to the item\'s base stats.',
      'Auction house from level 5: sell your finds to other players at your own price and buy theirs. 2% listing fee, 5% cut on sale, listings last 48 hours.',
    ],
  },
  {
    version: '0.2.6',
    date: '2026-12-08',
    title: 'The skill tree',
    changes: [
      'The old perk lists are now one branching passive skill tree for each class, on the Skills tab. Start in the centre and grow outward in any direction.',
      'You get a passive point every level again (40 by level 40). Everyone\'s passive points were refunded, and your path stays chosen.',
      'Each tree has 34 nodes in six branches: one for each of your three paths and three general ones (Might, Grit, Focus, Ward, Edge, Wilds and Spoils). You can reach into any branch; only a path\'s capstone needs that path and level 20.',
      'Path perks give 70% of their old values, because you now get more than twice as many points.',
      'New: skill points. You get 1 every 2 levels, and learning a skill now costs skill points as well as gold (1 point, or 2 for skills that need an Ancient Tome). Skills you already know stay learned.',
    ],
  },
  {
    version: '0.2.5',
    date: '2026-12-08',
    title: 'Trash to Mythical',
    changes: [
      'Seven rarity tiers: Trash, Common, Uncommon, Rare, Epic, and the new Legendary (orange) and Mythical (red).',
      'Some common and uncommon drops now come out as Trash: 25% weaker, no bonus attributes, made for selling.',
      "Each rarity tier above an item's usual one adds 10% to its stats. Items you already own that rolled above their usual rarity get this boost too.",
      'Epic drops turn Legendary 2% of the time, and one in ten of those becomes Mythical. Legendary items get 3 bonus attributes (25% stronger) and Mythical 4 (50% stronger). Both are announced to the whole valley.',
      'Thornblessed stays a blessing on top of rarity and now also lifts the item one tier.',
      'Bulk sell has new quick picks: All trash, Trash + common, Up to uncommon.',
    ],
  },
  {
    version: '0.2.4',
    date: '2026-12-08',
    title: 'A clearer guide',
    changes: [
      'The How to play guide now explains Intellect fully: +2.4 attack per point for Arcanists, and for every class +4 max mana and 1.5% stronger magic skills per point.',
      'The guide now explains mana (how much you have and how it recovers) and how skill damage is worked out.',
      'The guide\'s Stats table now lists every effect: Strength adds bag slots, Agility adds double strike chance, and every level adds 1 attack.',
      'Fixed the guide saying there are eight places. There are fourteen.',
    ],
  },
  {
    version: '0.2.3',
    date: '2026-12-08',
    title: 'Fixes',
    changes: [
      'Fixed heroes with very strong gear failing to load with "integer out of range".',
      'Hero stats are now worked out safely for any gear size, so admin test items can be as strong as needed without breaking a hero.',
    ],
  },
  {
    version: '0.2.2',
    date: '2026-12-07',
    title: 'The road to forty',
    changes: [
      'Every hero starts again at level 1 with their name and first weapon. The valley is bigger and much harder now.',
      'The level cap is now 40. Leveling is much slower: level 10 takes about 100 wins and the last levels several hundred each, so every level is an achievement.',
      'Every monster is much stronger. Monsters in the old places have about 70% more HP and hit 50% harder. Bosses have 60% more HP and hit 30% harder.',
      'Wardens now get 6 extra max HP per level, so they can hold the line against the new monsters.',
      'Monsters far below your level give much less XP: 15% less for each level past 2 below you, down to 10%. Monsters above your level give up to 40% more.',
      'Six new places past the Heart of the Briars: the Ashen Steppe, Hollowcrown Barrow, Glasswater Mire, the Witherdeep, Gallows Peak and the Briar Throne.',
      '42 new monsters up to level 42, including six new bosses. The last one is the Thornfather.',
      '28 new rare and epic items for levels 22, 28, 34 and 40, dropped in the new places and by their bosses.',
      '18 new skills: late universal skills (Whirlwind, Meditation, Sunder, Vampiric Strike, Stoneskin, Doom), a level 32 capstone for every path, and a level 38 capstone for every class.',
      'Perk points now come every 2 levels (18 by level 40). Perk tiers need 2, 4 and 7 points spent.',
    ],
  },
  {
    version: '0.2.1',
    date: '2026-12-07',
    title: 'Skills and mana',
    changes: [
      'New Skills tab. Skills come in three kinds: universal skills anyone can learn, skills for your class, and skills for your path. There are 43 in all.',
      'Learn a skill with gold once you reach its level, then equip it. Only equipped skills can be used in fights and auto-combat.',
      'Skill slots are limited: 2 to start, plus 1 every 5 levels, up to 8.',
      'The strongest skills also need an Ancient Tome. Every boss can drop one.',
      'Mana: most skills cost mana. It is full at the start of every fight and recovers 5% each turn.',
      'Intellect now gives more mana, and every point makes magic skills hit 1.5% harder.',
      'New skill effects: shields, poison and burning, life drain, and skills that restore mana.',
      'Your class\'s starting skill, plus any class skills your level already unlocked, are learned and equipped for free.',
    ],
  },
  {
    version: '0.2.0',
    date: '2026-12-07',
    title: 'Room in the pack',
    changes: [
      'Your bag now has a size: 20 slots, plus 1 for every 5 Strength. Equipped gear does not count. When the bag is full, new loot is left behind.',
      'New equipment slot: backpacks. Four of them drop in the wild, adding 4 to 16 bag slots.',
      'Sort your bag by newest, rarity, value, slot, level or name.',
      'Quick sell: tick items, or pick all common, all crude or low-level items in one tap, and sell them together.',
      'Lock items you want to keep. Locked items can never be sold.',
    ],
  },
  {
    version: '0.1.6',
    date: '2026-12-07',
    title: 'Keepers of Thornvale',
    changes: [
      'New admin panel for the game\'s keepers: they can look up heroes and grant XP, gold, stat points and items, heal heroes, and fix problems. Players see what was given in their log.',
    ],
  },
  {
    version: '0.1.5',
    date: '2026-12-07',
    title: 'Sharper thorns',
    changes: [
      'Monsters are much tougher: a fight against a monster of your level now takes 4 to 6 turns. XP and gold from fights went up by half to match.',
      'New Skills menu: every class now has 3 skills (learned at levels 1, 5 and 10), and you pick which one to use.',
      'Guard is now Defend, and there is a new Skip turn button.',
      'Double strike: every Attack has a chance to hit twice, from Agility and gear.',
      'No two drops are the same: items roll quality, sometimes higher rarity, and random bonus attributes. Extremely rarely an item drops Thornblessed.',
      'Weapons and armor now have durability. Broken gear gives nothing until you repair it on the Hero tab.',
      'Thornguards now reflect damage before armor reduces it.',
    ],
  },
  {
    version: '0.1.4',
    date: '2026-12-07',
    title: 'Paths into the thorns',
    changes: [
      'The valley is hidden: you only see the places you have been and the paths out of where you are. Travel between places takes 1 to 3 minutes.',
      'Four new places: Whisperwood, the Sunken Quarry, the Drowned Chapel and the Heart of the Briars, for eight in total.',
      'Many more monsters: 54 in all, 5 to choose from in every place.',
      'Bosses in six places. Every 3rd turn they wind up a crushing blow (Guard!), they always drop an item from their own loot, and they return 30 minutes after a defeat.',
      'Ambushers: rare monsters that attack you first. The weaker and more wounded you are, the more likely they come. Heroes below level 3 are safe.',
      'Auto-combat keeps going while the game is closed, for up to 12 hours. The Journal sums up what happened while you were away.',
      'New auto-combat option: keep going after a defeat (off by default).',
      '28 new items, including two drops for every boss.',
    ],
  },
  {
    version: '0.1.3',
    date: '2026-12-07',
    title: 'Blade in hand',
    changes: [
      'Turn-based fights: pick a monster and fight it yourself. Press Attack on your turn; with enough attack speed you strike more than once per turn.',
      'New stat: attack speed. Agility, some weapons and trinkets, and the old double strike perks now raise it.',
      'Every class has a skill (Shield Bash, Firebolt, Aimed Shot), and every fight has Guard, Bandage and Flee.',
      'Battle history: the full turn-by-turn log of your last 30 fights, with a snapshot of your stats.',
      'Combat record: wins, losses, damage and best hit for every monster and in total.',
      'Auto-combat now unlocks per monster after 20 wins against it, and each monster gets its own style: skill use, when to bandage, when to flee and how long to rest.',
      'Hunting a whole zone is gone: you choose your monster. Hunts in progress and auto-battles from v0.1.2 were stopped, and kills before this update do not count toward per-monster unlocks.',
    ],
  },
  {
    version: '0.1.2',
    date: '2026-12-07',
    title: 'Paths of the valley',
    changes: [
      'Paths: at level 5 choose one of three subclasses for your class (9 in total).',
      'Perk trees: earn 1 perk point per level from level 5 and spend it on 7 perks in 4 tiers, capstone at level 20.',
      'New perk effects: lifesteal, double strikes, reflected damage, curses, companions, faster hunts and more.',
      'Auto-battle: after 50 kills, hunt a zone on repeat. You rest automatically when wounded.',
      'The guide explains paths, perks and auto-battle.',
    ],
  },
  {
    version: '0.1.1',
    date: '2026-12-07',
    title: 'A guide for new heroes',
    changes: [
      'New "? Guide" button at the top of the screen: how hunting, stats, builds, gear and the world boss work.',
      'Fixed the game not loading data on the live site.',
    ],
  },
  {
    version: '0.1.0',
    date: '2026-12-07',
    title: 'The thorns awaken',
    changes: [
      'Create a hero: Warden, Arcanist or Ranger.',
      'Hunt in four zones, from Mossy Hollow to the Thornspire Ruins.',
      'Find and equip weapons, armor and trinkets. Sell what you do not need.',
      'Spend 5 stat points per level to shape your build.',
      'World chat and a list of who is online.',
      'The Briar King: a world boss every player fights together. Everyone who hits it shares the reward.',
    ],
  },
];
