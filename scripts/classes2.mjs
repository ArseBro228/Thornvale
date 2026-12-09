// v0.9.4: generates the data half of supabase/migrations/0063_priest_monk.sql.
// Usage: node scripts/classes2.mjs > /tmp/data.sql   (then paste between the GENERATED markers)
//
// Two new classes built the same way as the v0.8.8 classes (scripts/skilltree2.mjs):
//   * 5 specializations each, 8 specialist skills per specialization (levels 5..38).
//   * 7 class skills each (levels 1, 5, 10, 15, 22, 30, 38).
//   * An 81-node passive tree per class: 5 specialization branches + 5 general branches.
//   * 14 masteries per class.
// New skill fields (0063): party (heals, shields, mana and buffs also reach your party),
// buff_k / buff_add / buff_turns (atk = +x% attack, crit = +x crit chance, ward = +x to every resistance).
// New perk effects: heal_power (+x% healing and shields from skills), unarmed (+x% attack with no weapon),
// staff (+x% attack with a quarterstaff). Every number here is a first guess to tune.

const r2 = (v) => Math.round(v * 100) / 100;
const slug = (s) => s.toLowerCase().replace(/'/g, '').replace(/[^a-z]+/g, '_').replace(/^_|_$/g, '');
const q = (s) => (s === null || s === undefined ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
const CLASSES = ['priest', 'monk'];

// ---------------------------------------------------------------------------
// Specializations
// ---------------------------------------------------------------------------
const SPECS = {
  priest: [
    ['lightbringer', 'Lightbringer', 'Healing and protection: prayers that mend, shield and bless your whole party. The healer every group wants.'],
    ['inquisitor', 'Inquisitor', 'Holy fire: brands that burn, verdicts that stun, and judgments that finish the wicked.'],
    ['shadowpriest', 'Shadowpriest', 'The other side of faith: shadow words that rot, mind flays that drain, and the hunger of the void.'],
    ['oracle', 'Oracle', 'Foresight: visions that guide your party\'s blows, curses of ill fate, and lightning that strikes where you knew it would.'],
    ['zealot', 'Zealot', 'A priest with a mace: holy blows in the thick of the fight that heal you and your allies as you strike.'],
  ],
  monk: [
    ['lotus_sage', 'Lotus Sage', 'The support monk: healing mists, chi wards and mantras that make the whole party stronger.'],
    ['iron_fist', 'Iron Fist', 'Unarmed martial arts: fists, knees and palms. Strongest with no weapon in hand at all.'],
    ['staffmaster', 'Staffmaster', 'The fighting staff: sweeps, spins and crushing blows. Strongest with a quarterstaff in hand.'],
    ['shadow_palm', 'Shadow Palm', 'Pressure points: touches that paralyse, poison the blood and end a fight long after the blow lands.'],
    ['ember_ascetic', 'Ember Ascetic', 'The inner fire: burning kicks, palms that drink life, and a body that will not stay down.'],
  ],
};

// ---------------------------------------------------------------------------
// Skills: [lvl, name, kind, dmg_type, description, fields, opts]
// fields: mult, hits, crit, stun, heal, mana, weak, wturns, exec, emult, dot, dturns, guard, drain, shield, summon,
//         party, buff: [k, add, turns]
// ---------------------------------------------------------------------------
const P = 'physical', M = 'magic', S = 'support';
const LEVELS = [5, 8, 12, 18, 24, 28, 32, 38];
const BASE = { 1: [12, 4], 5: [15, 4], 8: [20, 4], 10: [25, 6], 12: [25, 5], 15: [30, 5], 18: [40, 7], 22: [35, 6],
  24: [40, 6], 28: [45, 7], 30: [55, 8], 32: [55, 8], 38: [70, 9] };
const skillCost = (lvl) => (lvl <= 1 ? 0 : Math.round(15 * Math.pow(lvl, 1.6)));

const CLASS_SKILLS = {
  priest: [
    [1, 'Smite', M, 'arcane', 'Call down a lance of light on the foe.', { mult: 1.9 }],
    [5, 'Mend', S, 'arcane', 'A short prayer: you and your party heal 15% of max HP.', { heal: 0.15, party: true }],
    [10, 'Holy Fire', M, 'fire', 'Sacred flame that keeps burning for 3 turns.', { mult: 1.3, dot: 0.4, dturns: 3 }],
    [15, 'Blessing of Courage', S, 'arcane', 'Bless your allies: you and your party hit 15% harder for 3 turns.', { buff: ['atk', 0.15, 3], party: true }],
    [22, 'Penance', M, 'arcane', 'Three beams of judgment. You drain a fifth of the damage as HP.', { mult: 0.8, hits: 3, drain: 0.2 }],
    [30, 'Sanctuary', S, 'arcane', 'Holy ground: you and your party get a 25% shield and +10% to every resistance for 3 turns.', { shield: 0.25, buff: ['ward', 0.1, 3], party: true }],
    [38, 'Judgment', M, 'arcane', 'Two blinding strikes of light, six times as strong on a foe under 30% HP.', { mult: 2.0, hits: 2, exec: 0.3, emult: 6.0 }],
  ],
  monk: [
    [1, 'Palm Strike', P, 'physical', 'A straight palm to the chest.', { mult: 1.7 }],
    [5, 'Inner Calm', S, 'physical', 'Breathe: heal 15% of your max HP and recover 15% of your mana. Costs no mana.', { heal: 0.15, mana: 0.15 }, { mana: 0 }],
    [10, 'Flurry', P, 'physical', 'Four quick blows.', { mult: 0.55, hits: 4 }],
    [15, 'Sweeping Kick', P, 'physical', 'Kick the legs out from under the foe: it misses its next attack.', { mult: 1.3, stun: true }],
    [22, 'Iron Body', S, 'physical', 'Harden the body: a shield of 30% of your max HP and +10% to every resistance for 3 turns.', { shield: 0.3, buff: ['ward', 0.1, 3] }],
    [30, 'Hundred Fists', P, 'physical', 'Eight blows faster than the eye can follow.', { mult: 0.45, hits: 8 }],
    [38, 'Ascension Strike', P, 'physical', 'Everything you have learned in one blow: always a critical hit.', { mult: 3.5, crit: true }],
  ],
};

const SKILLS = {
  lightbringer: [
    [5, 'Healing Light', S, 'arcane', 'Warm light: you and your party heal 22% of max HP.', { heal: 0.22, party: true }],
    [8, 'Word of Shielding', S, 'arcane', 'A single holy word: you and your party get a shield of 25% of max HP.', { shield: 0.25, party: true }],
    [12, 'Renewing Prayer', S, 'arcane', 'You and your party heal 12% of max HP and recover 10% of mana.', { heal: 0.12, mana: 0.1, party: true }],
    [18, 'Aura of Devotion', S, 'arcane', 'You and your party heal 10% and get +15% to every resistance for 4 turns.', { heal: 0.1, buff: ['ward', 0.15, 4], party: true }],
    [24, 'Radiant Burst', M, 'arcane', 'A burst of light that burns the foe and heals you and your party 15%.', { mult: 1.4, heal: 0.15, party: true }],
    [28, 'Guardian Spirit', S, 'arcane', 'A spirit stands over you all: you and your party get a shield of 45% of max HP.', { shield: 0.45, party: true }],
    [32, 'Prayer of Healing', S, 'arcane', 'The great prayer: you and your party heal 40% of max HP.', { heal: 0.4, party: true }],
    [38, 'Divine Hymn', S, 'arcane', 'A hymn the valley has not heard in a hundred years: you and your party heal 35%, get a 35% shield and hit 20% harder for 4 turns.', { heal: 0.35, shield: 0.35, buff: ['atk', 0.2, 4], party: true }],
  ],
  inquisitor: [
    [5, 'Brand of Heresy', M, 'fire', 'Brand the foe with holy fire. It burns for 3 turns.', { mult: 1.2, dot: 0.3, dturns: 3 }],
    [8, 'Purge', M, 'arcane', 'Burn the corruption out: heavy damage, and the foe hits 20% softer for 2 turns.', { mult: 1.8, weak: 0.2, wturns: 2 }],
    [12, 'Condemn', M, 'arcane', 'Pronounce the sentence: the foe misses its next attack.', { mult: 1.6, stun: true }],
    [18, 'Pyre', M, 'fire', 'Raise a pyre under the foe: it burns hard for 4 turns.', { mult: 1.0, dot: 0.8, dturns: 4 }],
    [24, 'Verdict', M, 'arcane', 'Guilty: five times your power on a foe under 30% HP.', { mult: 2.0, exec: 0.3, emult: 5.0 }],
    [28, 'Hammer of Light', M, 'arcane', 'Three hammers of light fall on the foe.', { mult: 0.9, hits: 3 }],
    [32, 'Zealous Fire', M, 'fire', 'Holy fire, and the zeal behind it: +15% critical hit chance for 3 turns.', { mult: 1.6, buff: ['crit', 0.15, 3] }],
    [38, 'Final Judgment', M, 'arcane', 'The last word: enormous damage, nine times your power on a foe under 35% HP.', { mult: 4.5, exec: 0.35, emult: 9.0 }],
  ],
  shadowpriest: [
    [5, 'Shadow Word', M, 'shadow', 'A word that rots: shadow damage for 3 turns.', { mult: 1.1, dot: 0.35, dturns: 3 }],
    [8, 'Mind Flay', M, 'shadow', 'Three lashes at the mind. You drain 30% of the damage as HP.', { mult: 0.6, hits: 3, drain: 0.3 }],
    [12, 'Dread Whisper', M, 'shadow', 'Whisper its fears to it: the foe hits 35% softer for 3 turns.', { mult: 0.8, weak: 0.35, wturns: 3 }],
    [18, 'Void Bolt', M, 'shadow', 'A bolt of pure nothing.', { mult: 2.4 }],
    [24, 'Devouring Plague', M, 'shadow', 'A hungry plague: heavy shadow damage for 4 turns, and you drain a fifth of the first hit.', { mult: 1.0, dot: 1.0, dturns: 4, drain: 0.2 }],
    [28, 'Dispersion', S, 'shadow', 'Become shadow: a 40% shield, heal 15% and recover 20% mana. Costs no mana.', { shield: 0.4, heal: 0.15, mana: 0.2 }, { mana: 0 }],
    [32, 'Void Eruption', M, 'shadow', 'The void bursts out of you: five hits, a quarter drained as HP.', { mult: 0.8, hits: 5, drain: 0.25 }],
    [38, 'Embrace of the Void', M, 'shadow', 'Let the void swallow it: enormous damage, half drained as HP, and it keeps eating for 3 turns.', { mult: 3.5, drain: 0.5, dot: 1.0, dturns: 3 }],
  ],
  oracle: [
    [5, 'Glimpse', S, 'arcane', 'Show your party where to strike: you and your party get +10% critical hit chance for 3 turns.', { buff: ['crit', 0.1, 3], party: true }],
    [8, 'Foretold Blow', M, 'lightning', 'You saw this bolt land yesterday: always a critical hit.', { mult: 1.5, crit: true }],
    [12, 'Twist of Fate', M, 'arcane', 'Bend its luck: the foe misses its next attack and hits 20% softer for 2 turns.', { mult: 1.0, stun: true, weak: 0.2, wturns: 2 }],
    [18, 'Prophecy', S, 'arcane', 'A prophecy of victory: you and your party hit 20% harder for 3 turns and recover 20% mana.', { buff: ['atk', 0.2, 3], mana: 0.2, party: true }],
    [24, 'Starlit Omen', M, 'arcane', 'Four falling stars, as foretold.', { mult: 0.7, hits: 4 }],
    [28, 'Unseen Hand', S, 'arcane', 'You turn the blow before it comes: you and your party get a 30% shield, and the foe hits 30% softer for 3 turns.', { shield: 0.3, weak: 0.3, wturns: 3, party: true }],
    [32, 'Thousand Futures', S, 'arcane', 'In every future you win: you and your party heal 10% and get +20% critical hit chance for 4 turns.', { heal: 0.1, buff: ['crit', 0.2, 4], party: true }],
    [38, 'Doom Foreseen', M, 'lightning', 'Two bolts of foreseen doom, both critical hits. The foe misses its next attack.', { mult: 2.5, hits: 2, crit: true, stun: true }],
  ],
  zealot: [
    [5, 'Crusader Strike', P, 'physical', 'A blessed blow. You drain 15% of the damage as HP.', { mult: 1.4, drain: 0.15 }],
    [8, 'Consecrated Blow', P, 'arcane', 'A blow wreathed in light that raises a shield of 15% of your max HP.', { mult: 1.5, shield: 0.15 }],
    [12, 'Righteous Fury', S, 'arcane', 'Holy anger: you hit 25% harder for 3 turns and heal 10%.', { buff: ['atk', 0.25, 3], heal: 0.1 }],
    [18, 'Divine Storm', P, 'arcane', 'Four sweeping holy blows that heal you and your party 10%.', { mult: 0.7, hits: 4, heal: 0.1, party: true }],
    [24, 'Hammer of Faith', P, 'physical', 'A crushing blow of faith: the foe misses its next attack.', { mult: 2.2, stun: true }],
    [28, 'Avenging Wrath', S, 'arcane', 'Wings of light: +20% critical hit chance for 4 turns and a 25% shield.', { buff: ['crit', 0.2, 4], shield: 0.25 }],
    [32, 'Templar\'s Verdict', P, 'arcane', 'Three blows of judgment. You drain 30% of the damage as HP.', { mult: 1.0, hits: 3, drain: 0.3 }],
    [38, 'Wrath of the Saint', P, 'arcane', 'The saint strikes through you: enormous damage, and you and your party heal 20%.', { mult: 4.0, heal: 0.2, party: true }],
  ],
  lotus_sage: [
    [5, 'Healing Mist', S, 'physical', 'A cool mist of chi: you and your party heal 20% of max HP.', { heal: 0.2, party: true }],
    [8, 'Chi Ward', S, 'physical', 'You and your party get a 20% shield and +8% to every resistance for 3 turns.', { shield: 0.2, buff: ['ward', 0.08, 3], party: true }],
    [12, 'Lotus Breath', S, 'physical', 'Breathe as one: you and your party heal 12% and recover 15% mana.', { heal: 0.12, mana: 0.15, party: true }],
    [18, 'Mantra of Strength', S, 'physical', 'A chant of power: you and your party hit 25% harder for 4 turns.', { buff: ['atk', 0.25, 4], party: true }],
    [24, 'Soothing Palm', P, 'physical', 'A palm that strikes the foe and sends healing chi to you and your party (20%).', { mult: 1.2, heal: 0.2, party: true }],
    [28, 'Mantra of Focus', S, 'physical', 'You and your party get +15% critical hit chance for 4 turns and recover 15% mana.', { buff: ['crit', 0.15, 4], mana: 0.15, party: true }],
    [32, 'Revival Bloom', S, 'physical', 'A lotus opens over the party: you all heal 35% and get a 20% shield.', { heal: 0.35, shield: 0.2, party: true }],
    [38, 'Thousand Petals', S, 'physical', 'A storm of petals: you and your party heal 30% and hit 30% harder for 4 turns.', { heal: 0.3, buff: ['atk', 0.3, 4], party: true }],
  ],
  iron_fist: [
    [5, 'Jab and Cross', P, 'physical', 'Two fast punches.', { mult: 0.8, hits: 2 }, { mana: 8, cd: 2 }],
    [8, 'Knee Strike', P, 'physical', 'A knee to the gut: the foe misses its next attack.', { mult: 1.5, stun: true }],
    [12, 'Rising Dragon', P, 'physical', 'An uppercut that leaves the ground: always a critical hit.', { mult: 2.0, crit: true }],
    [18, 'Iron Palm', P, 'physical', 'A palm like a falling anvil. The foe hits 20% softer for 2 turns.', { mult: 2.4, weak: 0.2, wturns: 2 }],
    [24, 'Seven Fists', P, 'physical', 'Seven blows in a heartbeat.', { mult: 0.55, hits: 7 }],
    [28, 'Bone Breaker', P, 'physical', 'Break something important: it misses its next attack and hits 35% softer for 3 turns.', { mult: 1.8, stun: true, weak: 0.35, wturns: 3 }],
    [32, 'Dragon\'s Roar', P, 'physical', 'A shout and a blow: you hit 30% harder for 3 turns.', { mult: 1.5, buff: ['atk', 0.3, 3] }],
    [38, 'Fist of Heaven', P, 'physical', 'Ten blows, each one a lesson.', { mult: 0.6, hits: 10 }],
  ],
  staffmaster: [
    [5, 'Staff Sweep', P, 'physical', 'Sweep the legs: the foe misses its next attack.', { mult: 1.2, stun: true }],
    [8, 'Twin Ends', P, 'physical', 'Both ends of the staff, one after the other.', { mult: 0.9, hits: 2 }],
    [12, 'Spinning Guard', S, 'physical', 'Spin the staff into a wall: a 30% shield, and you defend this turn.', { shield: 0.3, guard: true }],
    [18, 'Vaulting Strike', P, 'physical', 'Vault on the staff and come down on the foe.', { mult: 2.4 }],
    [24, 'Whirling Staff', P, 'physical', 'Five spinning blows and a 15% shield.', { mult: 0.6, hits: 5, shield: 0.15 }],
    [28, 'Shatter Stance', P, 'physical', 'Crack the foe\'s guard: it hits 30% softer for 3 turns.', { mult: 1.6, weak: 0.3, wturns: 3 }],
    [32, 'Thunder Staff', P, 'lightning', 'Three blows that crack like thunder. The foe misses its next attack.', { mult: 1.0, hits: 3, stun: true }],
    [38, 'Mountain Splitter', P, 'physical', 'A blow to split a mountain: seven times your power on a foe under 30% HP.', { mult: 4.2, exec: 0.3, emult: 7.0 }],
  ],
  shadow_palm: [
    [5, 'Nerve Strike', P, 'poison', 'Strike a nerve: the pain keeps burning for 3 turns.', { mult: 1.0, dot: 0.3, dturns: 3 }],
    [8, 'Paralysing Touch', P, 'physical', 'A touch at the right spot: the foe misses its next attack.', { mult: 1.0, stun: true }],
    [12, 'Vein Cut', P, 'poison', 'Two fingers into the veins: poison for 3 turns.', { mult: 0.8, hits: 2, dot: 0.4, dturns: 3 }],
    [18, 'Silent Palm', P, 'shadow', 'A palm nobody sees coming: always a critical hit.', { mult: 2.2, crit: true }],
    [24, 'Touch of Ending', P, 'shadow', 'Five times your power on a foe under 30% HP.', { mult: 1.5, exec: 0.3, emult: 5.0 }],
    [28, 'Hundred Needles', P, 'poison', 'Six needle-sharp strikes, then poison for 3 turns.', { mult: 0.5, hits: 6, dot: 0.5, dturns: 3 }],
    [32, 'Five-Point Palm', P, 'shadow', 'Five points, one breath: the foe misses its next attack and its blood turns for 5 turns.', { mult: 1.2, stun: true, dot: 1.5, dturns: 5 }],
    [38, 'Quivering Palm', P, 'shadow', 'It already happened: enormous damage, nine times your power on a foe under 35% HP.', { mult: 4.0, exec: 0.35, emult: 9.0 }],
  ],
  ember_ascetic: [
    [5, 'Ember Kick', P, 'fire', 'A kick that leaves a burn for 3 turns.', { mult: 1.3, dot: 0.2, dturns: 3 }],
    [8, 'Burning Soul', S, 'fire', 'Light the fire inside: you hit 20% harder for 3 turns and heal 10%.', { buff: ['atk', 0.2, 3], heal: 0.1 }],
    [12, 'Phoenix Palm', P, 'fire', 'A palm of fire. You drain 30% of the damage as HP.', { mult: 1.5, drain: 0.3 }],
    [18, 'Firewalk', P, 'fire', 'Four burning steps through the foe.', { mult: 0.7, hits: 4 }],
    [24, 'Inner Furnace', S, 'fire', 'Stoke the furnace: heal 25% of your max HP and raise a 25% shield.', { heal: 0.25, shield: 0.25 }],
    [28, 'Cinder Storm', P, 'fire', 'Five blows trailing cinders, then a burn for 3 turns.', { mult: 0.6, hits: 5, dot: 0.4, dturns: 3 }],
    [32, 'Sun Strike', P, 'fire', 'The sun in your fist: always a critical hit.', { mult: 2.8, crit: true }],
    [38, 'Phoenix Rising', P, 'fire', 'Rise from your own ashes: enormous damage, half drained as HP, and heal 20%.', { mult: 3.0, drain: 0.5, heal: 0.2 }],
  ],
};

// ---------------------------------------------------------------------------
// Passive trees
// ---------------------------------------------------------------------------
const ROOTS = {
  priest: ['Vow of Light', 'heal_power', 0.05, 'Every priest begins by kneeling. Most of them get up again.'],
  monk: ['First Breath', 'dodge', 0.01, 'In, and out. Everything else comes later.'],
};
const SPEC_TREE = {
  lightbringer: [['Gentle Hands', 'heal_power', 0.04], ['Faithful', 'hp_pct', 0.035], ['Calm Mind', 'spell_pct', 0.03], ['Benediction', 'heal_power', 0.05], ['Light Ward', 'res_all', 0.04], ['Mercy', 'heal_power', 0.08], ["Saint's Grace", 'heal_power', 0.25, 'Your hands remember every wound they closed.'], ['Halo', 'def_pct', 0.03], ['Devotion', 'hp_pct', 0.03], ['Avatar of Light', 'heal_power', 0.4, 'Where you stand, nobody falls.']],
  inquisitor: [['Zeal', 'spell_pct', 0.035], ['Brand', 'crit', 0.012], ['Pyre Lore', 'skill_pct', 0.035], ['Witch Hunter', 'boss_pct', 0.05], ['Searing Truth', 'crit_dmg', 0.12], ['Inquisition', 'spell_pct', 0.06], ['Hammer of Heretics', 'crit_dmg', 0.4, 'Confess, or burn. Usually both.'], ['Iron Faith', 'def_pct', 0.03], ['Fervor', 'first_strike', 0.15], ['Avatar of Judgment', 'spell_pct', 0.28, 'The verdict was written before you were born.']],
  shadowpriest: [['Whispers', 'spell_pct', 0.035], ['Shadow Feed', 'lifesteal', 0.02], ['Dread', 'weaken', 0.03], ['Dark Pact', 'hp_pct', 0.035], ['Void Touched', 'spell_pct', 0.06], ['Leech', 'lifesteal', 0.03], ['Voidform', 'spell_pct', 0.15, 'Some prayers are answered from below.'], ['Veil', 'res_all', 0.03], ['Madness', 'crit', 0.012], ['Herald of the Void', 'lifesteal', 0.12, 'The void speaks, and it uses your voice.']],
  oracle: [['Foresight', 'dodge', 0.01], ['Insight', 'crit', 0.012], ['Omen', 'weaken', 0.03], ['Clairvoyance', 'first_strike', 0.18], ["Fate's Edge", 'crit_dmg', 0.12], ['Starlore', 'spell_pct', 0.05], ['Seer of Ages', 'crit', 0.06, 'You have read this fight to the end. You win.'], ['Third Eye', 'dodge', 0.012], ['Prescience', 'xp_pct', 0.05], ['Weaver of Fate', 'crit', 0.1, 'Threads of fate run through your fingers.']],
  zealot: [['Holy Strength', 'atk_pct', 0.03], ['Plate of Faith', 'def_pct', 0.035], ['Fervent Blows', 'double_strike', 0.035], ['Crusade', 'lifesteal', 0.02], ['Righteous', 'atk_pct', 0.05], ['Bastion of Faith', 'hp_pct', 0.05], ['Sword of the Saint', 'atk_pct', 0.12, 'Faith with an edge on it.'], ['Penitence', 'res_all', 0.03], ['Holy Wrath', 'skill_pct', 0.04], ['Living Saint', 'atk_pct', 0.2, 'They will build a chapel where you fell. You will not fall.']],
  lotus_sage: [['Still Water', 'heal_power', 0.04], ['Lotus Skin', 'hp_pct', 0.035], ['Open Palm', 'res_all', 0.025], ['Kind Hands', 'heal_power', 0.05], ['Harmony', 'def_pct', 0.05], ['Serenity', 'heal_power', 0.08], ['Enlightened', 'heal_power', 0.25, 'The breath of one becomes the breath of all.'], ['Breath Control', 'dodge', 0.01], ['Clear Mind', 'skill_pct', 0.03], ['Bodhi Lotus', 'heal_power', 0.4, 'A lotus blooms wherever you walk.']],
  iron_fist: [['Calloused Knuckles', 'unarmed', 0.05], ['Quick Hands', 'double_strike', 0.035], ['Iron Forearms', 'def_pct', 0.035], ['Combo', 'crit', 0.012], ['Bare Fury', 'unarmed', 0.08], ['Stone Fist', 'crit_dmg', 0.12], ['Fist of Iron', 'unarmed', 0.25, 'Why carry a sword when you are one?'], ['Footwork', 'dodge', 0.01], ['Ki Focus', 'skill_pct', 0.04], ['Hand of Heaven', 'unarmed', 0.4, 'Your fists have broken gates.']],
  staffmaster: [['Long Grip', 'staff', 0.05], ['Sweep', 'first_strike', 0.15], ['Spinning Block', 'def_pct', 0.04], ['Pivot', 'dodge', 0.01], ['Staff Forms', 'staff', 0.08], ['Rooted Stance', 'hp_pct', 0.05], ['Master of the Staff', 'staff', 0.25, 'A stick, in the right hands, is the best weapon there is.'], ['Reach', 'crit', 0.012], ['Momentum', 'double_strike', 0.035], ['Endless Staff', 'staff', 0.4, 'The staff never stops moving. Neither do you.']],
  shadow_palm: [['Pressure Points', 'crit', 0.012], ['Numbing', 'weaken', 0.03], ['Silent Step', 'dodge', 0.01], ['Hidden Hand', 'first_strike', 0.18], ['Vital Strike', 'crit_dmg', 0.12], ['Lingering Touch', 'skill_pct', 0.05], ['Death Lore', 'crit_dmg', 0.4, 'You know every place where life hides.'], ['Shadow Breath', 'res_all', 0.03], ['Patience', 'boss_pct', 0.04], ['Master of Endings', 'skill_pct', 0.25, 'One touch. Then you walk away.']],
  ember_ascetic: [['Inner Fire', 'atk_pct', 0.03], ['Ember Blood', 'lifesteal', 0.02], ['Ash Skin', 'res_all', 0.03], ['Fasting', 'hp_pct', 0.035], ['Kindled Soul', 'skill_pct', 0.05], ['Burning Will', 'lifesteal', 0.03], ['Heart of the Sun', 'atk_pct', 0.12, 'The fire inside you has never gone out.'], ['Firewalker', 'dodge', 0.01], ['Pyre Discipline', 'crit', 0.012], ['Phoenix Soul', 'lifesteal', 0.12, 'Burn down, rise up, again and again.']],
};
const SPOILS = ['Spoils', [['Scavenger', 'gold_pct', 0.05], ['Scholar', 'xp_pct', 0.04], ['Trophy Hunter', 'loot_pct', 0.06], ['Wayfinder', 'hunt_speed', 0.03], ['Treasure Hound', 'loot_pct', 0.08], ['Bounty Lore', 'boss_pct', 0.06]]];
const GENERAL = {
  priest: [
    ['Faith', [['Prayer', 'heal_power', 0.03], ['Piety', 'hp_pct', 0.03], ['Psalm', 'res_all', 0.02], ['Litany', 'heal_power', 0.04], ['Sacred Vow', 'hp_pct', 0.05], ['Miracle', 'heal_power', 0.06]]],
    ['Radiance', [['Glow', 'spell_pct', 0.03], ['Sunlit', 'crit', 0.01], ['Burning Faith', 'crit_dmg', 0.08], ['Swift Prayer', 'double_strike', 0.03], ['Brilliance', 'spell_pct', 0.05], ['Dawnbreak', 'skill_pct', 0.05]]],
    SPOILS,
    ['Vigil', [['Watchful', 'dodge', 0.008], ['Steadfast', 'def_pct', 0.03], ['Ward of Hours', 'res_all', 0.02], ['Unsleeping', 'hp_pct', 0.03], ['Long Vigil', 'def_pct', 0.05], ['Last Light', 'first_strike', 0.2]]],
    ['Mercy', [['Alms', 'gold_pct', 0.05], ['Pilgrim', 'hunt_speed', 0.03], ['Kindness', 'heal_power', 0.03], ['Shepherd', 'lifesteal', 0.01], ['Patron Saint', 'loot_pct', 0.07], ['Absolution', 'heal_power', 0.05]]],
  ],
  monk: [
    ['Body', [['Toughened', 'hp_pct', 0.03], ['Iron Shins', 'def_pct', 0.03], ['Light Step', 'dodge', 0.008], ['Second Wind', 'lifesteal', 0.01], ['Diamond Body', 'res_all', 0.04], ['Unbroken', 'hp_pct', 0.05]]],
    ['Mind', [['Focus', 'crit', 0.01], ['Meditation', 'skill_pct', 0.03], ['Clarity', 'crit_dmg', 0.08], ['Quickening', 'double_strike', 0.03], ['Empty Mind', 'first_strike', 0.2], ['Awakened', 'skill_pct', 0.05]]],
    SPOILS,
    ['Spirit', [['Chi Flow', 'heal_power', 0.03], ['Gentle Way', 'hp_pct', 0.03], ['Balance', 'res_all', 0.02], ['Kindred', 'heal_power', 0.04], ['Spirit Shield', 'def_pct', 0.05], ['Oneness', 'heal_power', 0.06]]],
    ['Pilgrim', [["Wanderer's Feet", 'hunt_speed', 0.03], ['Alms Bowl', 'gold_pct', 0.05], ['Monastery Lore', 'xp_pct', 0.04], ['Humble Fortune', 'loot_pct', 0.06], ['Long Road', 'hunt_speed', 0.04], ['Temple Treasures', 'loot_pct', 0.08]]],
  ],
};

function at(angle, r, side) {
  const a = (angle * Math.PI) / 180;
  const ux = Math.cos(a), uy = Math.sin(a), vx = -uy, vy = ux;
  return [r2(ux * r + vx * side), r2(uy * r + vy * side)];
}

const rows = [];
function add(n) { rows.push(n); return n.id; }

for (const cls of CLASSES) {
  const p = cls.slice(0, 2);
  let sort = 0;
  const mkId = (name) => `${p}_${slug(name)}`;
  const rt = ROOTS[cls];
  const root = add({ id: `${p}_root`, cls, sub: null, branch: null, tier: 1, sort: sort++, kind: 'root', name: rt[0], flavor: rt[3],
    effect: rt[1], per: rt[2], max: 1, x: 0, y: 0, links: [], reqSub: null, reqLvl: 1 });
  const specS2 = [];
  SPECS[cls].forEach(([sub], i) => {
    const ang = -90 + 72 * i;
    const d = SPEC_TREE[sub];
    const mk = (k, tier, r, side, links, kind, max, reqSub = null, reqLvl = 1) => {
      const [name, effect, per, flavor] = d[k];
      return add({ id: mkId(name), cls, sub, branch: null, tier, sort: sort++, kind, name, flavor: flavor ?? null, effect, per, max,
        x: at(ang, r, side)[0], y: at(ang, r, side)[1], links, reqSub, reqLvl });
    };
    const s1 = mk(0, 1, 1.3, 0, [root], 'minor', 3);
    const s2 = mk(1, 1, 2.3, 0, [s1], 'minor', 3);
    const s3a = mk(2, 2, 3.3, -0.62, [s2], 'minor', 3);
    const s3b = mk(3, 2, 3.3, 0.62, [s2], 'minor', 3);
    const s4a = mk(4, 3, 4.3, -1.0, [s3a], 'notable', 2);
    const s4b = mk(5, 3, 4.3, 1.0, [s3b], 'notable', 2);
    const s5 = mk(6, 4, 5.3, 0, [s4a, s4b], 'keystone', 1, sub, 20);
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
    const g2 = mk(1, 2, 2.4, 0, [g1, specS2[i], specS2[(i + 1) % 5]], 'minor', 3);
    const g3a = mk(2, 3, 3.35, -0.5, [g2], 'minor', 3);
    const g3b = mk(3, 3, 3.35, 0.5, [g2], 'minor', 3);
    const g4 = mk(4, 4, 4.3, 0, [g3a, g3b], 'notable', 2);
    mk(5, 5, 5.25, 0, [g4], 'notable', 2, 25);
  });
}

const ids = new Set();
for (const r of rows) { if (ids.has(r.id)) throw new Error(`duplicate perk id ${r.id}`); ids.add(r.id); }
for (const r of rows) for (const l of r.links) if (!ids.has(l)) throw new Error(`bad link ${r.id} -> ${l}`);
for (const cls of CLASSES) {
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
  priest: {
    _: [
      ['High Priest', { spell_pct: 0.25, heal_power: 0.2 }, 'The chapel bell rings when you walk past.'],
      ["Martyr's Vow", { hp_pct: 0.25, res_all: 0.08, atk_pct: -0.05 }, 'You will suffer so that others need not.'],
      ['Choir of Angels', { heal_power: 0.35, def_pct: 0.1 }, 'Some say they can hear singing when you pray.'],
      ['Relic Keeper', { xp_pct: 0.2, loot_pct: 0.2, gold_pct: 0.2 }, 'Every fight leaves something worth keeping.'],
    ],
    lightbringer: [['Beacon of Light', { heal_power: 0.5, hp_pct: 0.1 }], ['Aegis of Faith', { def_pct: 0.25, res_all: 0.1 }]],
    inquisitor: [['Witchfinder', { spell_pct: 0.3, boss_pct: 0.15 }], ['Pyre Lord', { crit: 0.08, crit_dmg: 0.4 }]],
    shadowpriest: [['Voidheart', { lifesteal: 0.12, spell_pct: 0.15 }], ['Mindbreaker', { weaken: 0.2, spell_pct: 0.1 }]],
    oracle: [['All-Seeing Eye', { crit: 0.1, first_strike: 0.5 }], ['Fateweaver', { dodge: 0.08, weaken: 0.12 }]],
    zealot: [['Holy Avenger', { atk_pct: 0.25, lifesteal: 0.06 }], ["Crusader's Oath", { def_pct: 0.2, hp_pct: 0.15, double_strike: 0.08 }]],
  },
  monk: {
    _: [
      ['Grandmaster', { atk_pct: 0.2, dodge: 0.05 }, 'Old masters bow to you now.'],
      ['Diamond Soul', { res_all: 0.12, hp_pct: 0.15 }, 'Nothing reaches the centre of you.'],
      ['Way of the Tiger', { crit: 0.08, crit_dmg: 0.35, def_pct: -0.1 }, 'All claws, no guard.'],
      ['Begging Bowl', { gold_pct: 0.25, loot_pct: 0.25, xp_pct: 0.1 }, 'The road fills it, every day.'],
    ],
    lotus_sage: [['Thousand-Armed Mercy', { heal_power: 0.5, res_all: 0.06 }], ['Lotus Throne', { hp_pct: 0.2, def_pct: 0.2 }]],
    iron_fist: [['Fists of Fury', { unarmed: 0.5, double_strike: 0.1 }], ['Steel Skin', { def_pct: 0.25, unarmed: 0.2 }]],
    staffmaster: [['Living Staff', { staff: 0.5, dodge: 0.05 }], ['Whirlwind Stance', { staff: 0.2, double_strike: 0.15 }]],
    shadow_palm: [['Hand of Ending', { skill_pct: 0.3, crit: 0.05 }], ['Silent Master', { dodge: 0.1, first_strike: 0.6 }]],
    ember_ascetic: [['Phoenix Vow', { lifesteal: 0.15, atk_pct: 0.15, hp_pct: -0.1 }], ['Sun Within', { skill_pct: 0.25, res_all: 0.08 }]],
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

const skillRows = [];
const seen = new Set();
function skillRow(s, scope, cls, sub, sort) {
  const [lvl, name, kind, dt, desc, f, o = {}] = s;
  const [mana0, cd0] = BASE[lvl];
  const tome = lvl >= 30 || (scope === 'subclass' && lvl === 18);
  const id = slug(name);
  if (seen.has(id)) throw new Error(`duplicate skill ${id}`);
  seen.add(id);
  const b = f.buff ?? [null, 0, 0];
  skillRows.push(`(${q(id)}, ${q(cls)}, ${q(name)}, ${q(desc)}, ${lvl}, ${o.cd ?? cd0}, ${sort + lvl}, ${q(scope)}, ${q(sub)}, ${q(kind)}, ${o.mana ?? mana0}, ${skillCost(lvl)}, ${tome}, `
    + `${f.mult ?? 0}, ${f.hits ?? 1}, ${!!f.crit}, ${!!f.stun}, ${f.heal ?? 0}, ${f.mana ?? 0}, ${f.weak ?? 0}, ${f.wturns ?? 0}, ${f.exec ?? 0}, ${f.emult ?? 0}, `
    + `${f.dot ?? 0}, ${f.dturns ?? 0}, ${!!f.guard}, ${f.drain ?? 0}, ${f.shield ?? 0}, ${lvl <= 1 ? 0 : tome ? 2 : 1}, ${q(dt)}, null, `
    + `${!!f.party}, ${q(b[0])}, ${b[1]}, ${b[2]})`);
}
for (const cls of CLASSES) for (const s of CLASS_SKILLS[cls]) skillRow(s, 'class', cls, null, 0);
for (const [sub, list] of Object.entries(SKILLS)) {
  const l = list.map((s) => s[0]).join(',');
  if (l !== LEVELS.join(',')) throw new Error(`levels of ${sub}: ${l}`);
  for (const s of list) skillRow(s, 'subclass', null, sub, 100);
}
out.push('\n-- skills');
out.push('insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, '
  + 'mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon, '
  + 'party, buff_k, buff_add, buff_turns) values');
out.push(skillRows.join(',\n') + '\non conflict (id) do nothing;');

out.push('\n-- passive trees');
out.push('insert into public.perks (id, class, subclass_id, branch, tier, sort, kind, name, flavor, effect, per_rank, max_rank, x, y, links, req_subclass, req_level, rule) values');
out.push(rows.map((r) =>
  `(${q(r.id)}, ${q(r.cls)}, ${q(r.sub)}, ${q(r.branch)}, ${r.tier}, ${r.sort}, ${q(r.kind)}, ${q(r.name)}, ${q(r.flavor)}, ${q(r.effect)}, ${r.per}, ${r.max}, ${r.x}, ${r.y}, '{${r.links.join(',')}}', ${q(r.reqSub)}, ${r.reqLvl}, null)`,
).join(',\n') + '\non conflict (id) do nothing;');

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
out.push(mRows.join(',\n') + '\non conflict (id) do nothing;');
console.log(out.join('\n'));
console.error(`${rows.length} nodes (${rows.length / 2} per class), ${rows.reduce((a, r) => a + r.max, 0) / 2} ranks per class, ${skillRows.length} skills, ${mRows.length} masteries`);
