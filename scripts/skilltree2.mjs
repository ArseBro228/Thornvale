// v0.8.8: generates the data half of supabase/migrations/0059_skill_rework.sql.
// Usage: node scripts/skilltree2.mjs > /tmp/data.sql   (then paste between the GENERATED markers)
//
// What it makes:
//   * 6 new specializations (5 per class) and new descriptions for all 15.
//   * 8 specialist skills per specialization (the 27 old ones keep their ids).
//   * One much larger passive tree per class: 5 specialization branches and 5 general
//     branches around the root, woven together (81 nodes, 191 ranks per class).
//   * Masteries: 14 per class, very strong perks; a hero wears up to 3 (slots at 10/25/40).
// Coordinates are in "steps" from the root (y grows downward, like the screen).
// Every number here is a first guess to tune.

const r2 = (v) => Math.round(v * 100) / 100;
const slug = (s) => s.toLowerCase().replace(/'/g, '').replace(/[^a-z]+/g, '_').replace(/^_|_$/g, '');
const q = (s) => (s === null || s === undefined ? 'null' : `'${String(s).replace(/'/g, "''")}'`);

// ---------------------------------------------------------------------------
// Specializations
// ---------------------------------------------------------------------------
const SPECS = {
  warden: [
    ['bulwark', 'Bulwark', 'Shield skills: slams that stun, walls of shields, healing behind your guard. The hardest Warden to kill.'],
    ['thornguard', 'Thornguard', 'Briar skills: lashes that drain life and thorns that bite back whenever you are struck.'],
    ['warbringer', 'Warbringer', 'Heavy weapon skills: cleaves, bleeding blows and executions that finish wounded foes.'],
    ['stormhammer', 'Stormhammer', 'Lightning hammer skills: thunderclaps that stun, chained blows and storms that crash on your foe.'],
    ['bloodsworn', 'Bloodsworn', 'Berserker skills: every wound you deal feeds you. Reckless flurries and blood-drinking strikes.'],
  ],
  arcanist: [
    ['emberwright', 'Emberwright', 'Fire spells: the biggest single hits in the valley, burning that lingers, and fire that heals you.'],
    ['hexweaver', 'Hexweaver', 'Shadow spells: curses that weaken foes, agonies that tick for turns, and spells that drain life.'],
    ['rootcaller', 'Rootcaller', 'Nature spells: poison, healing, and living vines and treants that fight at your side.'],
    ['frostbinder', 'Frostbinder', 'Frost spells: lances and shackles that freeze foes in place, armor of rime, and shattering finishers.'],
    ['stormcaller', 'Stormcaller', 'Lightning spells: fast, cheap sparks, chains of bolts and storms that strike many times.'],
  ],
  ranger: [
    ['sharpshooter', 'Sharpshooter', 'Bow skills: guaranteed critical hits that grow deadlier on wounded prey.'],
    ['shadowstalker', 'Shadowstalker', 'Blade skills: flurries of quick cuts, smoke and shadow, and slipping away unharmed.'],
    ['beastmaster', 'Beastmaster', 'Pack skills: your wolves strike, howl and tear at the enemy while you fight beside them.'],
    ['venomfang', 'Venomfang', 'Poison skills: venom that eats away at foes turn after turn, darts that paralyse, and plague.'],
    ['windrunner', 'Windrunner', 'Wind skills: arrows by the dozen, gusts that shield you, and storm arrows that crackle with lightning.'],
  ],
};
const NEW_SPECS = ['stormhammer', 'bloodsworn', 'frostbinder', 'stormcaller', 'venomfang', 'windrunner'];

// ---------------------------------------------------------------------------
// Specialist skills: 8 per specialization at these levels. Old skills keep their ids
// (marked old: their numbers are not touched).
// ---------------------------------------------------------------------------
const LEVELS = [5, 8, 12, 18, 24, 28, 32, 38];
// Mana and cooldown by level (cooldown as stored: the UI shows cooldown - 1).
const BASE = { 5: [15, 4], 8: [20, 4], 12: [25, 5], 18: [40, 7], 24: [40, 6], 28: [45, 7], 32: [55, 8], 38: [70, 9] };
const skillCost = (lvl) => (lvl <= 1 ? 20 : Math.round(15 * Math.pow(lvl, 1.6)));

// [lvl, name, kind, dmg_type, description, fields, opts]
// fields: mult, hits, crit, stun, heal, mana, weak, wturns, exec, emult, dot, dturns, guard, drain, shield, summon
const P = 'physical', M = 'magic', S = 'support';
const SKILLS = {
  bulwark: [
    [5, 'Shield Slam', P, 'physical', 'Slam your shield into the foe: solid damage and it misses its next attack.', { mult: 1.3, stun: true }],
    [8, 'bastion'], [18, 'fortress'], [32, 'last_bastion'],
    [12, 'Brace for Impact', S, 'physical', 'Brace behind your shield: a shield of 30% of your max HP, and the foe hits 25% softer for 2 turns.', { shield: 0.3, weak: 0.25, wturns: 2 }],
    [24, 'Aegis Strike', P, 'physical', 'Strike with the shield\'s edge for heavy damage and raise a shield of 25% of your max HP.', { mult: 1.6, shield: 0.25 }],
    [28, 'Stand Firm', S, 'physical', 'Plant your feet: heal 20% of your max HP, raise a 40% shield and defend this turn.', { heal: 0.2, shield: 0.4, guard: true }],
    [38, 'Immovable', S, 'physical', 'Become a wall: a shield as big as your max HP, and the foe hits 50% softer for 3 turns.', { shield: 1.0, weak: 0.5, wturns: 3 }],
  ],
  thornguard: [
    [5, 'Barbed Strike', P, 'physical', 'A blow wrapped in thorns that keeps bleeding the foe for 3 turns.', { mult: 1.2, dot: 0.2, dturns: 3 }],
    [8, 'briar_lash'], [18, 'thorn_nova'], [32, 'crown_of_thorns'],
    [12, 'Bramble Guard', S, 'physical', 'Raise a hedge of brambles: a shield of 30% of your max HP, and the foe hits 20% softer for 2 turns.', { shield: 0.3, weak: 0.2, wturns: 2 }],
    [24, 'Thornwhip', P, 'physical', 'Two lashes of a thorned whip. You drain a quarter of the damage as HP.', { mult: 0.8, hits: 2, drain: 0.25 }],
    [28, 'Rose of Blood', P, 'physical', 'A crimson bloom of thorns: heavy damage, half of it drained back as HP.', { mult: 1.8, drain: 0.5 }],
    [38, 'Wall of Briars', P, 'physical', 'Five thrusts of a living wall: drain 20% of the damage and raise a 40% shield.', { mult: 0.6, hits: 5, drain: 0.2, shield: 0.4 }],
  ],
  warbringer: [
    [5, 'Rending Blow', P, 'physical', 'A tearing blow that leaves the foe bleeding for 3 turns.', { mult: 1.4, dot: 0.25, dturns: 3 }],
    [8, 'cleave'], [18, 'decapitate'], [32, 'warlords_fury'],
    [12, 'War Cry', S, 'physical', 'A cry that shakes the foe: it hits 35% softer for 3 turns, and you catch your breath (heal 10%).', { weak: 0.35, wturns: 3, heal: 0.1 }],
    [24, 'Skullsplitter', P, 'physical', 'An overhead blow for huge damage. The foe misses its next attack.', { mult: 2.4, stun: true }],
    [28, 'Rampage', P, 'physical', 'Four wild swings, one after the other.', { mult: 0.9, hits: 4 }],
    [38, 'Worldbreaker', P, 'physical', 'A blow that cracks the ground: enormous damage, and seven times your power on a foe under 30% HP.', { mult: 4.0, exec: 0.3, emult: 7.0 }],
  ],
  stormhammer: [
    [5, 'Thunderclap', P, 'lightning', 'Strike the ground with a crack of thunder. The foe misses its next attack.', { mult: 1.2, stun: true }],
    [8, 'Charged Blow', P, 'lightning', 'A hammer blow charged with lightning.', { mult: 1.8 }],
    [12, 'Static Field', P, 'lightning', 'Lightning crackles around the foe and shocks it every turn for 4 turns.', { mult: 0.6, dot: 0.3, dturns: 4 }],
    [18, 'Chain Hammer', P, 'lightning', 'Three blows chained by lightning.', { mult: 0.8, hits: 3 }],
    [24, 'Stormguard', S, 'lightning', 'Wrap yourself in a storm: a shield of 35% of your max HP, and the foe hits 30% softer for 2 turns.', { shield: 0.35, weak: 0.3, wturns: 2 }],
    [28, 'Thunder Crash', P, 'lightning', 'Bring the hammer down like a thunderbolt: huge damage, and the foe misses its next attack.', { mult: 2.6, stun: true }],
    [32, 'Ride the Lightning', P, 'lightning', 'Five strikes as fast as lightning.', { mult: 0.7, hits: 5 }],
    [38, 'Wrath of the Sky', P, 'lightning', 'Call the sky down three times. The foe misses its next attack.', { mult: 1.6, hits: 3, stun: true }],
  ],
  bloodsworn: [
    [5, 'Bloodletting', P, 'physical', 'Open a wound that bleeds for 3 turns.', { mult: 1.3, dot: 0.2, dturns: 3 }],
    [8, 'Hungry Blade', P, 'physical', 'A strike that drinks: you drain 40% of the damage as HP.', { mult: 1.4, drain: 0.4 }],
    [12, 'Blood Frenzy', P, 'physical', 'Three frenzied cuts, draining 20% of the damage.', { mult: 0.7, hits: 3, drain: 0.2 }],
    [18, 'Crimson Oath', S, 'physical', 'Swear on your own blood: heal 30% of your max HP and recover 20% of your mana.', { heal: 0.3, mana: 0.2 }],
    [24, 'Reaver', P, 'physical', 'A heavy blow that hits four times as hard on a foe under 35% HP.', { mult: 2.0, exec: 0.35, emult: 4.0 }],
    [28, 'Bloodstorm', P, 'physical', 'Five strikes in a red blur, draining 30% of the damage.', { mult: 0.6, hits: 5, drain: 0.3 }],
    [32, 'Sanguine Pact', P, 'physical', 'A terrible blow: you drain 80% of the damage as HP.', { mult: 2.5, drain: 0.8 }],
    [38, 'Red Harvest', P, 'physical', 'Four blows that reap: drain half the damage, and hit twice as hard on a foe under 30% HP.', { mult: 1.2, hits: 4, drain: 0.5, exec: 0.3, emult: 2.4 }],
  ],
  emberwright: [
    [5, 'Scorch', M, 'fire', 'A lick of flame that keeps the foe burning for 3 turns.', { mult: 1.5, dot: 0.3, dturns: 3 }],
    [8, 'fireball'], [18, 'inferno'], [32, 'meteor'],
    [12, 'Flame Wave', M, 'fire', 'Three waves of fire roll over the foe.', { mult: 0.9, hits: 3 }],
    [24, 'Phoenix Flame', M, 'fire', 'Fire that burns the foe and mends you: heal 20% of your max HP.', { mult: 1.5, heal: 0.2 }],
    [28, 'Living Bomb', M, 'fire', 'Plant a bomb of flame in the foe: it burns hard every turn for 3 turns.', { mult: 0.5, dot: 1.0, dturns: 3 }],
    [38, 'Sunfire', M, 'fire', 'Two beams of the sun\'s own fire.', { mult: 3.0, hits: 2 }],
  ],
  hexweaver: [
    [5, 'Hex', M, 'shadow', 'A small curse: some damage, and the foe hits 30% softer for 3 turns.', { mult: 0.8, weak: 0.3, wturns: 3 }],
    [8, 'soul_drain'], [18, 'withering'], [32, 'soul_harvest'],
    [12, 'Shadow Bolt', M, 'shadow', 'A bolt of pure shadow.', { mult: 2.2 }],
    [24, 'Curse of Agony', M, 'shadow', 'An agony that grows in the foe for 5 turns.', { mult: 0.4, dot: 0.9, dturns: 5 }],
    [28, 'Dark Pact', S, 'shadow', 'Trade with the dark: recover half your mana at once.', { mana: 0.5 }, { mana: 0 }],
    [38, 'Oblivion', M, 'shadow', 'Unmake the foe: huge damage, eight times your power on a foe under 30% HP.', { mult: 4.0, exec: 0.3, emult: 8.0 }],
  ],
  rootcaller: [
    [5, 'Thorn Spray', M, 'poison', 'Three sprays of poisoned thorns.', { mult: 0.6, hits: 3 }],
    [8, 'grasping_roots'], [18, 'wild_growth'], [32, 'ancient_wrath'],
    [12, 'Regrowth', S, 'poison', 'Green life knits your wounds: heal 30% of your max HP.', { heal: 0.3 }],
    [24, 'Spore Cloud', M, 'poison', 'A cloud of spores: poison for 5 turns, and the foe hits 25% softer for 3 turns.', { dot: 0.7, dturns: 5, weak: 0.25, wturns: 3 }],
    [28, 'Treant Ally', M, 'poison', 'Wake a young treant that fights for you for 5 turns.', { dot: 0.9, dturns: 5, summon: 'Young Treant' }],
    [38, 'Verdant Cataclysm', M, 'poison', 'The forest rises: four crushing blows, and the foe misses its next attack.', { mult: 1.4, hits: 4, stun: true }],
  ],
  frostbinder: [
    [5, 'Frost Lance', M, 'frost', 'A lance of ice.', { mult: 1.6 }],
    [8, 'Ice Shackles', M, 'frost', 'Bind the foe in ice: it misses its next attack.', { mult: 0.8, stun: true }],
    [12, 'Rime Armor', S, 'frost', 'Armor of rime: a shield of 35% of your max HP, and the foe hits 20% softer for 2 turns.', { shield: 0.35, weak: 0.2, wturns: 2 }],
    [18, 'Glacial Spike', M, 'frost', 'A spike of glacier ice for heavy damage.', { mult: 2.6 }],
    [24, 'Blizzard', M, 'frost', 'Five lashes of a blizzard. The foe hits 20% softer for 2 turns.', { mult: 0.6, hits: 5, weak: 0.2, wturns: 2 }],
    [28, 'Deep Freeze', M, 'frost', 'Freeze the foe to the bone: damage, it misses its next attack and hits 30% softer for 2 turns.', { mult: 1.8, stun: true, weak: 0.3, wturns: 2 }],
    [32, 'Shatter', M, 'frost', 'Shatter frozen flesh: five times your power on a foe under 35% HP.', { mult: 2.0, exec: 0.35, emult: 5.0 }],
    [38, 'Absolute Zero', M, 'frost', 'Four waves of killing cold. The foe misses its next attack.', { mult: 1.5, hits: 4, stun: true }],
  ],
  stormcaller: [
    [5, 'Spark', M, 'lightning', 'Two quick sparks. Cheap and fast.', { mult: 0.6, hits: 2 }, { mana: 8, cd: 2 }],
    [8, 'Lightning Bolt', M, 'lightning', 'A bolt of lightning.', { mult: 2.2 }],
    [12, 'Static Charge', S, 'lightning', 'Gather static: recover 30% of your mana and raise a shield of 15% of your max HP.', { mana: 0.3, shield: 0.15 }, { mana: 0 }],
    [18, 'Ball Lightning', M, 'lightning', 'A ball of lightning that strikes four times.', { mult: 0.7, hits: 4 }],
    [24, 'Thunderstorm', M, 'lightning', 'A storm over the foe: it is struck every turn for 4 turns.', { mult: 0.6, dot: 0.8, dturns: 4 }],
    [28, 'Overload', M, 'lightning', 'Overload a bolt: always a critical hit.', { mult: 2.2, crit: true }],
    [32, 'Tempest', M, 'lightning', 'Seven strokes of a tempest.', { mult: 0.6, hits: 7 }],
    [38, "Storm King's Wrath", M, 'lightning', 'Three great bolts. The foe misses its next attack.', { mult: 2.0, hits: 3, stun: true }],
  ],
  sharpshooter: [
    [5, 'Steady Shot', P, 'physical', 'Breathe out and loose a heavy arrow.', { mult: 1.7 }],
    [8, 'piercing_shot'], [18, 'killshot'], [32, 'heartseeker'],
    [12, 'Pinning Shot', P, 'physical', 'Pin the foe in place: it misses its next attack.', { mult: 1.2, stun: true }],
    [24, 'Twin Arrows', P, 'physical', 'Two arrows at once, both critical hits.', { mult: 1.3, hits: 2, crit: true }],
    [28, "Sniper's Focus", S, 'physical', 'Slow your breathing: recover 40% of your mana and heal 10% of your max HP.', { mana: 0.4, heal: 0.1 }, { mana: 0 }],
    [38, 'Arrow of Ages', P, 'physical', 'The arrow every Ranger dreams of: enormous damage, always a critical hit.', { mult: 5.0, crit: true }],
  ],
  shadowstalker: [
    [5, 'Quick Cut', P, 'physical', 'Three quick cuts.', { mult: 0.5, hits: 3 }],
    [8, 'shadowstep'], [18, 'thousand_cuts'], [32, 'death_lotus'],
    [12, 'Smoke Bomb', S, 'physical', 'Vanish in smoke: a shield of 25% of your max HP, and the foe hits 40% softer for 2 turns.', { shield: 0.25, weak: 0.4, wturns: 2 }],
    [24, 'Ambush Strike', P, 'physical', 'Strike from the shadows: always a critical hit.', { mult: 2.4, crit: true }],
    [28, 'Garrote', P, 'physical', 'A wire around the throat: the foe misses its next attack and chokes for 4 turns.', { mult: 1.0, stun: true, dot: 0.6, dturns: 4 }],
    [38, 'Shadow Dance', P, 'physical', 'Ten cuts from every side, and a 20% shield of shadow.', { mult: 0.55, hits: 10, shield: 0.2 }],
  ],
  beastmaster: [
    [5, "Sic 'Em", P, 'physical', 'Send your wolf at the foe.', { mult: 1.3 }],
    [8, 'maul'], [18, 'pack_hunt'], [32, 'alphas_call'],
    [12, 'Howl', S, 'physical', 'Your pack howls: the foe hits 30% softer for 3 turns, and you heal 10%.', { weak: 0.3, wturns: 3, heal: 0.1 }],
    [24, 'Rend and Tear', P, 'physical', 'Three savage bites that leave the foe bleeding for 3 turns.', { mult: 0.8, hits: 3, dot: 0.3, dturns: 3 }],
    [28, 'Feral Bond', S, 'physical', 'The pack closes around you: heal 25% of your max HP and raise a 20% shield.', { heal: 0.25, shield: 0.2 }],
    [38, 'Stampede', P, 'physical', 'The whole pack charges: seven hits.', { mult: 0.9, hits: 7 }],
  ],
  venomfang: [
    [5, 'Venom Shot', P, 'poison', 'A poisoned arrow that keeps working for 3 turns.', { mult: 1.0, dot: 0.3, dturns: 3 }],
    [8, 'Toxic Cloud', P, 'poison', 'A choking cloud: poison for 4 turns, and the foe hits 20% softer for 2 turns.', { dot: 0.5, dturns: 4, weak: 0.2, wturns: 2 }],
    [12, 'Viper Strike', P, 'poison', 'Three strikes as fast as a viper.', { mult: 0.7, hits: 3 }],
    [18, 'Paralytic Dart', P, 'poison', 'A dart that numbs: the foe misses its next attack.', { mult: 1.2, stun: true }],
    [24, 'Wyrmbane Arrow', P, 'poison', 'An arrow dipped in wyrm venom: 3.5 times your power on a foe under 35% HP.', { mult: 2.2, exec: 0.35, emult: 3.5 }],
    [28, 'Blight Volley', P, 'poison', 'Five blighted arrows, then poison for 3 turns.', { mult: 0.6, hits: 5, dot: 0.4, dturns: 3 }],
    [32, 'Black Mamba', P, 'poison', 'The deadliest venom in the valley: a heavy poison for 5 turns.', { mult: 1.6, dot: 1.2, dturns: 5 }],
    [38, 'Plaguebringer', P, 'poison', 'Four plague arrows: poison for 4 turns, and the foe hits 30% softer for 3 turns.', { mult: 1.2, hits: 4, dot: 1.0, dturns: 4, weak: 0.3, wturns: 3 }],
  ],
  windrunner: [
    [5, 'Gale Shot', P, 'physical', 'Two arrows on a gust of wind.', { mult: 0.6, hits: 2 }, { mana: 8, cd: 2 }],
    [8, 'Tailwind', S, 'physical', 'The wind at your back: a shield of 20% of your max HP and 20% of your mana back.', { shield: 0.2, mana: 0.2 }, { mana: 0 }],
    [12, 'Fleetfoot Volley', P, 'physical', 'Five arrows loosed while running.', { mult: 0.5, hits: 5 }],
    [18, 'Cyclone Arrow', P, 'lightning', 'A whirling arrow that strikes four times.', { mult: 0.8, hits: 4 }],
    [24, 'Eye of the Storm', S, 'physical', 'Find the calm: heal 20% of your max HP and raise a 30% shield.', { heal: 0.2, shield: 0.3 }],
    [28, 'Skyfall Arrows', P, 'physical', 'Arrows rain from the sky: six hits.', { mult: 0.7, hits: 6 }],
    [32, 'Thunder Arrow', P, 'lightning', 'An arrow that ends in a thunderclap. The foe misses its next attack.', { mult: 2.6, stun: true }],
    [38, 'Hurricane', P, 'lightning', 'Ten arrows in a howling storm.', { mult: 0.6, hits: 10 }],
  ],
};

// ---------------------------------------------------------------------------
// Passive trees
// ---------------------------------------------------------------------------
// [name, effect, per_rank] - ranks come from the node's place in the branch.
const ROOTS = {
  warden: ['Oath of the Wall', 'hp_pct', 0.04, 'Every Warden begins with a promise to hold.'],
  arcanist: ['Spark of the Old Wood', 'atk_pct', 0.03, 'The first spell every Arcanist learns is to listen.'],
  ranger: ['Call of the Trail', 'dodge', 0.01, 'The valley is wide. A Ranger knows every path.'],
};
// Specialization branch: s1, s2, s3a, s3b, s4a (notable), s4b (notable), s5 (capstone, lv20),
// s6a, s6b, s7 (apex, lv35). Optional 5th field: flavor.
const SPEC_TREE = {
  bulwark: [['Iron Skin', 'def_pct', 0.04], ['Deep Roots', 'hp_pct', 0.035], ['Intimidate', 'weaken', 0.03], ['Second Wind', 'lifesteal', 0.02], ['Shieldwall', 'def_pct', 0.06], ['Oakheart', 'hp_pct', 0.06], ['Unbreakable', 'def_pct', 0.14, 'The valley could fall. You would not.'], ['Bulwark Stance', 'def_pct', 0.03], ["Guardian's Resolve", 'res_all', 0.03], ['Living Fortress', 'hp_pct', 0.2, 'Arrows break on you like rain on stone.']],
  thornguard: [['Barbed Mail', 'thorns', 0.1], ['Hardened', 'def_pct', 0.035], ['Briar Hide', 'thorns', 0.1, 'Your skin bristles with green spines.'], ['Blood Thorns', 'lifesteal', 0.02], ['Rooted', 'hp_pct', 0.05], ['Spite', 'atk_pct', 0.035], ['Crown of Thorns', 'thorns', 0.35, 'You and the briars are one now.'], ['Bramble Skin', 'res_all', 0.03], ["Thorn Lord's Spite", 'skill_pct', 0.04], ['Heart of Briars', 'thorns', 0.5, 'Whoever strikes you bleeds for it.']],
  warbringer: [['Heavy Blows', 'atk_pct', 0.03], ['Opening Strike', 'first_strike', 0.18], ['Cleave', 'double_strike', 0.035], ['Brutal', 'crit_dmg', 0.1], ['Bloodlust', 'lifesteal', 0.03], ['Kingslayer', 'boss_pct', 0.07, 'Crowns break like anything else.'], ['Warlord', 'atk_pct', 0.1], ['Juggernaut', 'skill_pct', 0.04], ['Battle Trance', 'crit', 0.012], ['Conqueror', 'atk_pct', 0.2, 'Every land you walk is already yours.']],
  stormhammer: [['Charged Strikes', 'atk_pct', 0.03], ['Thunder Step', 'first_strike', 0.18], ['Static Skin', 'res_all', 0.025], ['Shockwave', 'skill_pct', 0.04], ['Conductor', 'skill_pct', 0.06], ['Storm Armor', 'def_pct', 0.05], ['Thunderlord', 'crit_dmg', 0.4, 'The sky answers when you raise your hammer.'], ['Arc Flash', 'crit', 0.012], ['Grounding', 'hp_pct', 0.03], ['Heart of the Storm', 'skill_pct', 0.25, 'Lightning lives in you now.']],
  bloodsworn: [['Blood Hunger', 'lifesteal', 0.02], ['Frenzy', 'double_strike', 0.035], ['Thick Blood', 'hp_pct', 0.035], ['Bloodrage', 'atk_pct', 0.03], ['Sanguine', 'lifesteal', 0.03], ['Berserk', 'atk_pct', 0.05], ['Red Oath', 'lifesteal', 0.1, 'Your oath is written in other people\'s blood.'], ['Pain Tolerance', 'def_pct', 0.03], ['Bloodscent', 'boss_pct', 0.04], ['Crimson Avatar', 'double_strike', 0.2, 'You do not stop. You cannot stop.']],
  emberwright: [['Kindling', 'spell_pct', 0.04], ['Flashfire', 'first_strike', 0.2, 'The first spell is always the loudest.'], ['Searing Mind', 'crit', 0.014], ['Combustion', 'crit_dmg', 0.1], ['Wildfire', 'double_strike', 0.04], ['Ash Shield', 'def_pct', 0.055], ['Inferno', 'spell_pct', 0.15, 'Let it all burn.'], ['Cinder Veil', 'res_all', 0.03], ['Pyromania', 'atk_pct', 0.03], ['Avatar of Flame', 'spell_pct', 0.3, 'You are the fire now.']],
  hexweaver: [['Withering Curse', 'weaken', 0.035], ['Soul Siphon', 'lifesteal', 0.02], ['Ill Omen', 'crit', 0.014], ['Hex of Plenty', 'gold_pct', 0.055, 'Their purses feel lighter. Yours, heavier.'], ['Doom', 'boss_pct', 0.07], ['Warding Sigil', 'hp_pct', 0.05], ['Grand Malediction', 'weaken', 0.14, 'Even kings kneel to a good curse.'], ['Shadow Pact', 'spell_pct', 0.03], ['Dread', 'res_all', 0.025], ['Lord of Curses', 'weaken', 0.2, 'Your name is a curse in every tongue.']],
  rootcaller: [['Barkskin', 'def_pct', 0.04], ['Verdant Vigor', 'hp_pct', 0.035], ['Thornlash', 'pet', 0.055, 'Vines rise from the ground to whip your foes.'], ['Forager', 'loot_pct', 0.07], ['Lifebloom', 'lifesteal', 0.03], ['Swift Paths', 'hunt_speed', 0.04, 'The forest opens a way for you.'], ['Heart of the Grove', 'pet', 0.2], ['Sap Ward', 'res_all', 0.03], ['Wild Magic', 'spell_pct', 0.03], ['Avatar of the Wood', 'pet', 0.35, 'The old wood walks beside you.']],
  frostbinder: [['Chill', 'weaken', 0.03], ['Ice Armor', 'def_pct', 0.04], ['Frostbite', 'spell_pct', 0.035], ['Cold Focus', 'crit', 0.012], ['Glacier', 'def_pct', 0.06], ['Shiver', 'weaken', 0.04], ["Winter's Heart", 'spell_pct', 0.14, 'Your heart beats once a minute, and it is enough.'], ['Frozen Veins', 'res_all', 0.035], ['Icicle', 'crit_dmg', 0.1], ['Eternal Winter', 'spell_pct', 0.25, 'Where you walk, the snow never melts.']],
  stormcaller: [['Static', 'spell_pct', 0.035], ['Quick Charge', 'double_strike', 0.035], ['Sparkle', 'crit', 0.012], ['Thunderclap', 'first_strike', 0.2], ['Overcharge', 'crit_dmg', 0.15], ['Storm Shield', 'res_all', 0.04], ['Tempest Lord', 'double_strike', 0.15, 'You speak, and the thunder repeats you.'], ['Lightning Reflexes', 'dodge', 0.01], ['Conduit', 'skill_pct', 0.04], ['Avatar of Storms', 'spell_pct', 0.25, 'The storm has a face, and it is yours.']],
  sharpshooter: [['Steady Aim', 'crit', 0.014], ['Ambush', 'first_strike', 0.2], ['Piercing Shots', 'atk_pct', 0.028], ['Deadeye', 'crit_dmg', 0.1], ['Volley', 'double_strike', 0.04], ['Big Game', 'boss_pct', 0.07], ['Perfect Shot', 'crit_dmg', 0.4, 'Through the eye. Every time.'], ['Eagle Eye', 'crit', 0.012], ['Long Draw', 'skill_pct', 0.04], ['True Shot', 'crit', 0.1, 'You have never missed. You never will.']],
  shadowstalker: [['Light Feet', 'dodge', 0.01], ['Pickpocket', 'gold_pct', 0.055], ['Twin Blades', 'double_strike', 0.035], ['Vanish', 'dodge', 0.014], ['Treasure Sense', 'loot_pct', 0.08], ['Backstab', 'first_strike', 0.28], ['Phantom', 'double_strike', 0.1, 'Two of you? Three? Nobody is sure.'], ['Cutthroat', 'crit_dmg', 0.1], ['Shadow Veil', 'res_all', 0.03], ["Night's Embrace", 'dodge', 0.1, 'The dark hides you like a cloak.']],
  beastmaster: [['Wolf Companion', 'pet', 0.055, 'A grey wolf hunts at your side.'], ['Tracker', 'hunt_speed', 0.04], ['Pack Tactics', 'atk_pct', 0.028], ['Thick Fur', 'hp_pct', 0.035], ['Hunting Lore', 'xp_pct', 0.055], ['Savage Bond', 'lifesteal', 0.03], ['Alpha', 'pet', 0.2, 'The whole forest answers your howl.'], ['Beast Ward', 'res_all', 0.03], ['Feral Instinct', 'crit', 0.012], ['Lord of Beasts', 'pet', 0.35, 'Every beast of the valley knows your scent.']],
  venomfang: [['Toxic Edge', 'skill_pct', 0.035], ['Venom Sacs', 'weaken', 0.03], ['Antivenom', 'res_all', 0.03], ['Coated Tips', 'atk_pct', 0.028], ['Neurotoxin', 'weaken', 0.04], ['Virulence', 'skill_pct', 0.05], ['Plague Lord', 'skill_pct', 0.15, 'Your poisons have poisons.'], ['Serpent Reflexes', 'dodge', 0.01], ['Corrosion', 'crit_dmg', 0.1], ['Avatar of Venom', 'skill_pct', 0.25, 'Even your shadow is toxic.']],
  windrunner: [['Fleet Arrows', 'double_strike', 0.035], ['Swiftness', 'dodge', 0.01], ['Tailwind Path', 'hunt_speed', 0.04], ['Gust', 'first_strike', 0.2], ['Windwalker', 'dodge', 0.015], ['Storm Arrows', 'skill_pct', 0.05], ['Galeforce', 'double_strike', 0.15, 'Your bowstring never stops singing.'], ['Featherfall', 'hp_pct', 0.035], ['Sky Sight', 'crit', 0.012], ['Avatar of Wind', 'double_strike', 0.2, 'Faster than the wind, and twice as cruel.']],
};
// General branches: g1, g2, g3a, g3b, g4 (notable), g5 (notable, lv 25).
const SPOILS = ['Spoils', [['Scavenger', 'gold_pct', 0.05], ['Scholar', 'xp_pct', 0.04], ['Trophy Hunter', 'loot_pct', 0.06], ['Wayfinder', 'hunt_speed', 0.03], ['Treasure Hound', 'loot_pct', 0.08], ['Bounty Lore', 'boss_pct', 0.06]]];
const GENERAL = {
  warden: [
    ['Might', [['Brawn', 'atk_pct', 0.03], ['Keen Edge', 'crit', 0.01], ['Crushing Blows', 'crit_dmg', 0.08], ['Shield Rush', 'first_strike', 0.15], ['Overpower', 'atk_pct', 0.05], ['Bonebreaker', 'skill_pct', 0.06]]],
    ['Grit', [['Toughness', 'hp_pct', 0.03], ['Steel Nerves', 'def_pct', 0.03], ['Stubborn', 'weaken', 0.025], ['Battle Hardened', 'lifesteal', 0.01], ['Iron Will', 'res_all', 0.03], ['Endless Stamina', 'hp_pct', 0.05]]],
    SPOILS,
    ['Tactics', [['Footwork', 'dodge', 0.008], ['Quick Recovery', 'double_strike', 0.03], ['Battle Focus', 'skill_pct', 0.03], ['Patience', 'first_strike', 0.15], ['Commander', 'weaken', 0.04], ['Veteran', 'crit', 0.02]]],
    ['Oath', [['Vow of Iron', 'def_pct', 0.03], ['Sanctuary', 'res_all', 0.02], ['Holy Grit', 'hp_pct', 0.03], ['Martyr', 'thorns', 0.06], ['Unyielding', 'def_pct', 0.06], ['Lionheart', 'atk_pct', 0.05]]],
  ],
  arcanist: [
    ['Focus', [['Clarity', 'crit', 0.01], ['Arcane Surge', 'crit_dmg', 0.08], ['Overchannel', 'spell_pct', 0.04], ['Quickening', 'double_strike', 0.03], ['Spellweaver', 'spell_pct', 0.06], ['Mind Over Matter', 'skill_pct', 0.05]]],
    ['Ward', [['Mana Shell', 'hp_pct', 0.03], ['Blink', 'dodge', 0.008], ['Glyph Armor', 'def_pct', 0.04], ['Hex Mirror', 'thorns', 0.06], ['Runic Barrier', 'res_all', 0.04], ['Arcane Fortitude', 'hp_pct', 0.05]]],
    SPOILS,
    ['Lore', [['Study', 'xp_pct', 0.04], ['Scrying', 'hunt_speed', 0.03], ['Insight', 'crit', 0.01], ['Alchemy Lore', 'gold_pct', 0.05], ["Archmage's Notes", 'spell_pct', 0.05], ['Eldritch', 'crit_dmg', 0.12]]],
    ['Elements', [['Fire Within', 'atk_pct', 0.03], ['Frostblood', 'def_pct', 0.03], ['Storm Touched', 'first_strike', 0.15], ['Earthbond', 'res_all', 0.02], ['Elemental Fury', 'atk_pct', 0.05], ['Primal Shield', 'res_all', 0.04]]],
  ],
  ranger: [
    ['Edge', [['Honed', 'atk_pct', 0.03], ['Quick Draw', 'first_strike', 0.15], ['Vital Points', 'crit', 0.012], ['Rapid Fire', 'double_strike', 0.03], ['Lethal Aim', 'crit_dmg', 0.12], ['Marksman', 'skill_pct', 0.05]]],
    ['Wilds', [['Trailblazer', 'hunt_speed', 0.03], ['Fleet', 'dodge', 0.008], ['Survivalist', 'hp_pct', 0.04], ['Thick Hide', 'def_pct', 0.04], ['Wild Instinct', 'dodge', 0.015], ["Nature's Ward", 'res_all', 0.04]]],
    SPOILS,
    ['Hunt', [["Tracker's Eye", 'boss_pct', 0.04], ['Field Dressing', 'lifesteal', 0.01], ['Skinner', 'loot_pct', 0.06], ['Bounty', 'gold_pct', 0.05], ['Apex Hunter', 'boss_pct', 0.06], ['Ranger Lore', 'xp_pct', 0.06]]],
    ['Pack', [['Kinship', 'pet', 0.05], ['Pack Leader', 'atk_pct', 0.03], ['Howl of the Wild', 'weaken', 0.025], ['Den Mother', 'hp_pct', 0.03], ['Wolfblood', 'pet', 0.08], ['Shared Hunt', 'double_strike', 0.04]]],
  ],
};
// Old perk ids other code depends on.
const KEEP_ID = { 'warden:Warlord': 'wa_warlord', 'warden:Crown of Thorns': 'wa_crown_of_thorns' };
const RULES = {
  wa_crown_of_thorns: 'Your reflected damage is counted from the full blow, before your armor and Physical Resistance soften it. Without the Crown, thorns only reflect the damage that gets through.',
  wa_warlord: "Titan's Grip: you can wield two two-handed weapons, one in each hand. Together they hit for (first + second) / 2 x 1.35, at 10% slower attacks.",
};

function at(angle, r, side) {
  const a = (angle * Math.PI) / 180;
  const ux = Math.cos(a), uy = Math.sin(a), vx = -uy, vy = ux;
  return [r2(ux * r + vx * side), r2(uy * r + vy * side)];
}

const rows = [];
function add(n) { rows.push(n); return n.id; }

for (const cls of ['warden', 'arcanist', 'ranger']) {
  const p = cls.slice(0, 2);
  let sort = 0;
  const mkId = (name) => KEEP_ID[`${cls}:${name}`] ?? `${p}_${slug(name)}`;
  const rt = ROOTS[cls];
  const root = add({ id: `${p}_root`, cls, sub: null, branch: null, tier: 1, sort: sort++, kind: 'root', name: rt[0], flavor: rt[3],
    effect: rt[1], per: rt[2], max: 1, x: 0, y: 0, links: [], reqSub: null, reqLvl: 1 });
  const specS2 = [];
  SPECS[cls].forEach(([sub], i) => {
    const ang = -90 + 72 * i;
    const d = SPEC_TREE[sub];
    const mk = (k, tier, r, side, links, kind, max, reqSub = null, reqLvl = 1) => {
      const [name, effect, per, flavor] = d[k];
      const id = mkId(name);
      return add({ id, cls, sub, branch: null, tier, sort: sort++, kind, name, flavor: flavor ?? null, effect, per, max,
        x: at(ang, r, side)[0], y: at(ang, r, side)[1], links, reqSub, reqLvl, rule: RULES[id] ?? null });
    };
    const s1 = mk(0, 1, 1.3, 0, [root], 'minor', 3);
    const s2 = mk(1, 1, 2.3, 0, [s1], 'minor', 3);
    const s3a = mk(2, 2, 3.3, -0.62, [s2], 'minor', 3);
    const s3b = mk(3, 2, 3.3, 0.62, [s2], 'minor', 3);
    const s4a = mk(4, 3, 4.3, -1.0, [s3a], 'notable', 2);
    const s4b = mk(5, 3, 4.3, 1.0, [s3b], 'notable', 2);
    // Crown of Thorns stays open to every Warden (v0.3.7).
    const s5 = mk(6, 4, 5.3, 0, [s4a, s4b], 'keystone', 1, sub === 'thornguard' ? null : sub, 20);
    mk(7, 4, 5.3, -1.85, [s4a], 'minor', 2);
    mk(8, 4, 5.3, 1.85, [s4b], 'minor', 2);
    mk(9, 5, 6.45, 0, [s5], 'keystone', 1, sub, 35);
    specS2[i] = s2;
  });
  GENERAL[cls].forEach(([branch, d], i) => {
    const ang = -54 + 72 * i;
    const mk = (k, tier, r, side, links, kind, max, reqLvl = 1) => {
      const [name, effect, per] = d[k];
      return add({ id: mkId(name), cls, sub: null, branch, tier, sort: sort++, kind, name, flavor: null, effect, per, max,
        x: at(ang, r, side)[0], y: at(ang, r, side)[1], links, reqSub: null, reqLvl });
    };
    const g1 = mk(0, 1, 1.3, 0, [root], 'minor', 3);
    // The second node bridges to the specialization branches on either side.
    const g2 = mk(1, 2, 2.4, 0, [g1, specS2[i], specS2[(i + 1) % 5]], 'minor', 3);
    const g3a = mk(2, 3, 3.35, -0.5, [g2], 'minor', 3);
    const g3b = mk(3, 3, 3.35, 0.5, [g2], 'minor', 3);
    const g4 = mk(4, 4, 4.3, 0, [g3a, g3b], 'notable', 2);
    mk(5, 5, 5.25, 0, [g4], 'notable', 2, 25);
  });
}

// Every id must be unique, every link must point at a real node, and nodes must not overlap.
const ids = new Set(rows.map((r) => r.id));
if (ids.size !== rows.length) {
  const seen = new Set();
  for (const r of rows) { if (seen.has(r.id)) throw new Error(`duplicate perk id ${r.id}`); seen.add(r.id); }
}
for (const r of rows) for (const l of r.links) if (!ids.has(l)) throw new Error(`bad link ${r.id} -> ${l}`);
for (const cls of ['warden', 'arcanist', 'ranger']) {
  const t = rows.filter((r) => r.cls === cls);
  for (let i = 0; i < t.length; i++) for (let j = i + 1; j < t.length; j++) {
    const d = Math.hypot(t[i].x - t[j].x, t[i].y - t[j].y);
    if (d < 0.72) throw new Error(`nodes too close: ${t[i].id} ${t[j].id} ${d.toFixed(2)}`);
  }
}

// ---------------------------------------------------------------------------
// Masteries: [name, effects, flavor]
// ---------------------------------------------------------------------------
const MASTERIES = {
  warden: {
    _: [
      ["Titan's Might", { atk_pct: 0.2, hp_pct: 0.1 }, 'Strength enough to lift the gate of Hearthmoor alone.'],
      ['Stone Skin', { def_pct: 0.3, res_all: 0.1, atk_pct: -0.05 }, 'Slow and heavy, and nothing gets through.'],
      ['Last Stand', { lifesteal: 0.12, hp_pct: 0.15 }, 'You fight hardest when you should already be dead.'],
      ["Warlord's Presence", { weaken: 0.15, boss_pct: 0.15 }, 'Even giants hesitate before you.'],
    ],
    bulwark: [['Aegis of Ages', { def_pct: 0.35, thorns: 0.15 }], ['Shield of the Vale', { hp_pct: 0.25, res_all: 0.08 }]],
    thornguard: [["Briar King's Crown", { thorns: 0.6, lifesteal: 0.06 }], ['Living Thorns', { thorns: 0.3, def_pct: 0.15 }]],
    warbringer: [['Executioner', { crit_dmg: 0.6, crit: 0.06 }], ['Bloodied Banner', { atk_pct: 0.25, def_pct: -0.1 }]],
    stormhammer: [['Thunder God', { skill_pct: 0.35, crit: 0.05 }], ['Storm Bulwark', { res_all: 0.12, first_strike: 0.5 }]],
    bloodsworn: [['Blood God', { lifesteal: 0.15, atk_pct: 0.15, hp_pct: -0.1 }], ['Unending Rage', { double_strike: 0.2, lifesteal: 0.06 }]],
  },
  arcanist: {
    _: [
      ['Archmage', { spell_pct: 0.3, crit: 0.03 }, 'You have read every book in the valley twice.'],
      ['Mana Fortress', { hp_pct: 0.2, res_all: 0.1 }, 'Wards upon wards upon wards.'],
      ['Glass Cannon', { spell_pct: 0.45, def_pct: -0.25, hp_pct: -0.1 }, 'Strike first. You will not get a second chance.'],
      ['Scholar of Ages', { xp_pct: 0.25, loot_pct: 0.2, gold_pct: 0.2 }, 'Every fight is a lesson, and lessons pay.'],
    ],
    emberwright: [['Phoenix Heart', { spell_pct: 0.25, lifesteal: 0.06 }], ['Wildfire Soul', { crit: 0.08, crit_dmg: 0.4 }]],
    hexweaver: [['Soul Eater', { lifesteal: 0.12, weaken: 0.1 }], ['Doombringer', { boss_pct: 0.3, spell_pct: 0.15 }]],
    rootcaller: [['Grove Warden', { pet: 0.5, hp_pct: 0.15 }], ['Thornheart', { def_pct: 0.2, thorns: 0.2, pet: 0.2 }]],
    frostbinder: [['Heart of Winter', { weaken: 0.2, def_pct: 0.2 }], ['Shatterpoint', { crit: 0.08, crit_dmg: 0.45 }]],
    stormcaller: [['Living Lightning', { double_strike: 0.25, spell_pct: 0.1 }], ['Eye of the Storm', { first_strike: 0.8, crit: 0.05 }]],
  },
  ranger: {
    _: [
      ['Deadly Precision', { crit: 0.1, crit_dmg: 0.35 }, 'You see the gap in every armor.'],
      ['Ghost of the Trail', { dodge: 0.1, hunt_speed: 0.15 }, 'They never hear you coming, and never catch you leaving.'],
      ['Apex Predator', { atk_pct: 0.2, boss_pct: 0.15 }, 'At the top of every food chain.'],
      ["Fortune's Favor", { gold_pct: 0.25, loot_pct: 0.25, xp_pct: 0.1 }, 'Luck follows you like a hound.'],
    ],
    sharpshooter: [['Hawkeye', { crit: 0.1, skill_pct: 0.2 }], ['One Shot', { first_strike: 0.9, crit_dmg: 0.3 }]],
    shadowstalker: [['Shadow Dancer', { dodge: 0.12, double_strike: 0.12 }], ['Cutthroat Pact', { crit_dmg: 0.5, gold_pct: 0.15 }]],
    beastmaster: [['Pack Alpha', { pet: 0.5, atk_pct: 0.1 }], ['Wild Heart', { lifesteal: 0.08, hp_pct: 0.15, pet: 0.2 }]],
    venomfang: [['Plague Doctor', { skill_pct: 0.3, weaken: 0.08 }], ["Serpent's Patience", { res_all: 0.1, dodge: 0.06, skill_pct: 0.1 }]],
    windrunner: [['Hurricane Soul', { double_strike: 0.25, dodge: 0.05 }], ['Windborne', { hunt_speed: 0.2, first_strike: 0.5, crit: 0.04 }]],
  },
};

// ---------------------------------------------------------------------------
// Output
// ---------------------------------------------------------------------------
const out = [];
out.push('-- specializations');
out.push('insert into public.subclasses (id, class, name, description, sort) values');
out.push(Object.entries(SPECS).flatMap(([cls, list]) => list.map(([id, name, desc], i) =>
  `(${q(id)}, ${q(cls)}, ${q(name)}, ${q(desc)}, ${i + 1})`)).join(',\n')
  + '\non conflict (id) do update set name = excluded.name, description = excluded.description, sort = excluded.sort;');

out.push('\n-- specialist skills');
const skillRows = [];
const levelsCheck = {};
for (const [sub, list] of Object.entries(SKILLS)) {
  let sort = 100;
  levelsCheck[sub] = list.map((s) => s[0]).sort((a, b) => a - b).join(',');
  for (const s of list) {
    if (s.length === 2) continue; // an old skill, kept as it is
    const [lvl, name, kind, dt, desc, f, o = {}] = s;
    const [mana0, cd0] = BASE[lvl];
    const tome = lvl >= 32 || (NEW_SPECS.includes(sub) && lvl === 18);
    const id = slug(name);
    skillRows.push(`(${q(id)}, null, ${q(name)}, ${q(desc)}, ${lvl}, ${o.cd ?? cd0}, ${sort + lvl}, 'subclass', ${q(sub)}, ${q(kind)}, ${o.mana ?? mana0}, ${skillCost(lvl)}, ${tome}, `
      + `${f.mult ?? 0}, ${f.hits ?? 1}, ${!!f.crit}, ${!!f.stun}, ${f.heal ?? 0}, ${f.mana ?? 0}, ${f.weak ?? 0}, ${f.wturns ?? 0}, ${f.exec ?? 0}, ${f.emult ?? 0}, `
      + `${f.dot ?? 0}, ${f.dturns ?? 0}, ${!!f.guard}, ${f.drain ?? 0}, ${f.shield ?? 0}, ${tome ? 2 : 1}, ${q(dt)}, ${q(f.summon ?? null)})`);
  }
}
for (const [sub, l] of Object.entries(levelsCheck)) if (l !== LEVELS.join(',')) throw new Error(`levels of ${sub}: ${l}`);
out.push('insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, '
  + 'mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon) values');
out.push(skillRows.join(',\n') + ';');

out.push('\n-- passive tree');
out.push('insert into public.perks (id, class, subclass_id, branch, tier, sort, kind, name, flavor, effect, per_rank, max_rank, x, y, links, req_subclass, req_level, rule) values');
out.push(rows.map((r) =>
  `(${q(r.id)}, ${q(r.cls)}, ${q(r.sub)}, ${q(r.branch)}, ${r.tier}, ${r.sort}, ${q(r.kind)}, ${q(r.name)}, ${q(r.flavor)}, ${q(r.effect)}, ${r.per}, ${r.max}, ${r.x}, ${r.y}, '{${r.links.join(',')}}', ${q(r.reqSub)}, ${r.reqLvl}, ${q(r.rule ?? null)})`,
).join(',\n') + ';');

out.push('\n-- masteries');
const mRows = [];
for (const [cls, groups] of Object.entries(MASTERIES)) {
  let sort = 0;
  for (const [sub, list] of Object.entries(groups)) {
    for (const [name, eff, flavor] of list) {
      mRows.push(`(${q(`m_${slug(name)}`)}, ${q(cls)}, ${q(sub === '_' ? null : sub)}, ${q(name)}, ${q(flavor ?? null)}, '${JSON.stringify(eff)}', ${sort++})`);
    }
  }
}
out.push('insert into public.masteries (id, class, subclass, name, flavor, effects, sort) values');
out.push(mRows.join(',\n') + ';');
console.log(out.join('\n'));
console.error(`${rows.length} nodes (${rows.length / 3} per class), ${rows.reduce((a, r) => a + r.max, 0) / 3} ranks per class, ${skillRows.length} new skills, ${mRows.length} masteries`);
