// v0.14.2: generates the data half of supabase/migrations/0096_more_specializations.sql.
// Usage: node scripts/specs3.mjs perks.json subs.json skillnames.txt mastnames.txt > /tmp/data.sql
//   perks.json   = select json_agg(json_build_object('id', id, 'cls', class, 'sub', subclass_id, 'branch', branch,
//                  'sort', sort, 'kind', kind, 'links', links)) from perks where class <> 'wanderer'
//   subs.json    = select json_agg(json_build_object('id', id, 'cls', class, 'role', role, 'sort', sort)) from subclasses
//   skillnames / mastnames = one existing name per line (to refuse duplicates)
//
// 25 new specializations, so that each of the 10 subclasses offers 5. Each has 8 skills (levels 20..40),
// a 10-node branch in the class tree with a capstone and an apex, and 2 masteries.
// The class trees grow from 10 spokes to 15, so every node gets a new place on a wider wheel.
// Every number here is a first guess to tune.
import { readFileSync } from 'node:fs';

const [perksFile, subsFile, skillNamesFile, mastNamesFile] = process.argv.slice(2);
const OLD_PERKS = JSON.parse(readFileSync(perksFile, 'utf8'));
const OLD_SUBS = JSON.parse(readFileSync(subsFile, 'utf8'));
const lines = (f) => readFileSync(f, 'utf8').split('\n').map((s) => s.trim()).filter(Boolean);

const r2 = (v) => Math.round(v * 100) / 100;
const slug = (s) => s.toLowerCase().replace(/'/g, '').replace(/[^a-z]+/g, '_').replace(/^_|_$/g, '');
const q = (s) => (s === null || s === undefined ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
const P = 'physical', M = 'magic', S = 'support';
// level, mana, cooldown, needs a tome
const SLOTS = [[20, 15, 4, false], [22, 25, 5, false], [24, 25, 5, false], [27, 40, 7, true], [30, 40, 6, false], [33, 45, 7, false], [36, 55, 8, true], [40, 70, 9, true]];
const skillCost = (lvl) => Math.round(15 * Math.pow(lvl, 1.6));
const ROLE_ORDER = { warden: ['guardian', 'warlord'], arcanist: ['elementalist', 'occultist'], ranger: ['marksman', 'stalker'],
  priest: ['shepherd', 'purifier'], monk: ['sage', 'striker'] };

// ---------------------------------------------------------------------------
// The new specializations.
// skills: [name, kind, dmg_type, description, fields, opts]
//   fields: mult, hits, crit, stun, heal, mana, weak, wturns, exec, emult, dot, dturns, guard, drain, shield, summon, party, buff [k, add, turns]
// tree: 10 x [name, effect, per rank, flavor?] = stem 1, stem 2, fork a, fork b, notable a, notable b, CAPSTONE, wing a, wing b, APEX
// masteries: 2 x [name, effects]
// ---------------------------------------------------------------------------
const NEW = [
  // ----------------------------------------------------------------- Warden / Guardian
  { id: 'sentinel', cls: 'warden', role: 'guardian', name: 'Sentinel',
    desc: 'Spear and halberd skills: hold the foe at the length of your weapon, make it pay for every step toward you, and always strike first.',
    skills: [
      ['Spear Thrust', P, 'physical', 'A straight thrust from behind your guard.', { mult: 1.4 }],
      ['Set the Spear', S, 'physical', 'Plant the butt of your weapon: you defend this turn and the foe hits 25% softer for 2 turns.', { guard: true, weak: 0.25, wturns: 2 }],
      ['Hooking Sweep', P, 'physical', 'Hook its legs from under it: the foe misses its next attack.', { mult: 1.3, stun: true }],
      ['Impale', P, 'physical', 'Drive the point in deep. It bleeds for 3 turns.', { mult: 2.2, dot: 0.5, dturns: 3 }],
      ['Phalanx', S, 'physical', 'Close the line: a shield of 40% of your max HP, and you hit 15% harder for 3 turns.', { shield: 0.4, buff: ['atk', 0.15, 3] }],
      ['Skewer', P, 'physical', 'Three thrusts into the same wound.', { mult: 0.9, hits: 3 }],
      ["Gatekeeper's Stand", S, 'physical', 'Nothing passes: you defend this turn, heal 20% of your max HP, raise a 50% shield, and the foe hits 30% softer for 3 turns.', { guard: true, heal: 0.2, shield: 0.5, weak: 0.3, wturns: 3 }],
      ['Wall of a Thousand Points', P, 'physical', 'Eight thrusts, faster than it can count them.', { mult: 0.75, hits: 8 }],
    ],
    tree: [['Long Reach', 'first_strike', 0.15], ['Braced', 'def_pct', 0.035], ['Spearpoint', 'pen', 0.01], ['Watch Duty', 'block', 0.01],
      ["Pikeman's Drill", 'atk_pct', 0.05], ['Unyielding Line', 'tenacity', 0.03], ['Wall of Points', 'first_strike', 0.6, 'Nothing reaches you without paying for it.'],
      ['Long Watches', 'hp_pct', 0.03], ['Sharp Eyes', 'acc', 0.015], ['Gatekeeper', 'atk_pct', 0.15, 'The pass is narrow, and you are standing in it.']],
    masteries: [['Pikewall', { first_strike: 0.5, def_pct: 0.15 }], ['Vanguard', { atk_pct: 0.2, pen: 0.05 }]] },
  { id: 'runewarden', cls: 'warden', role: 'guardian', name: 'Runewarden',
    desc: 'Rune skills: wards cut into your armor that turn spells aside, blows that land as raw arcane force, and protection for your whole party.',
    skills: [
      ['Rune Strike', P, 'arcane', 'The rune on your weapon flares as it lands.', { mult: 1.4 }],
      ['Ward Rune', S, 'arcane', 'You and your party get a 20% shield and +15% to every resistance for 3 turns.', { shield: 0.2, buff: ['ward', 0.15, 3], party: true }],
      ['Sigil Burst', P, 'arcane', 'Three sigils go off one after another.', { mult: 0.9, hits: 3 }],
      ['Rune of Binding', P, 'arcane', 'A binding rune: the foe misses its next attack and hits 20% softer for 2 turns.', { mult: 1.6, stun: true, weak: 0.2, wturns: 2 }],
      ['Runic Aegis', S, 'arcane', 'You and your party get a shield of 35% of max HP.', { shield: 0.35, party: true }],
      ['Glyph of Ruin', P, 'arcane', 'Carve a glyph into the foe. It burns for 3 turns.', { mult: 1.2, dot: 0.7, dturns: 3 }],
      ['Null Field', S, 'arcane', 'Magic thins around you: you and your party heal 15% and get +25% to every resistance for 4 turns.', { heal: 0.15, buff: ['ward', 0.25, 4], party: true }],
      ['Worldrune', P, 'arcane', 'The oldest rune there is, twice.', { mult: 3.0, hits: 2 }],
    ],
    tree: [['Carved Plate', 'res_all', 0.025], ['Rune Lore', 'skill_pct', 0.035], ['Steady Chisel', 'def_pct', 0.035], ['Spellbreaker', 'tenacity', 0.03],
      ['Deep Carving', 'res_all', 0.04], ['Runic Might', 'atk_pct', 0.05], ['Living Rune', 'res_all', 0.12, 'The runes stopped being ink a long time ago.'],
      ['Stone Memory', 'hp_pct', 0.03], ['Warding Hand', 'block', 0.01], ['Runelord', 'skill_pct', 0.2, 'You do not carve them any more. You say them.']],
    masteries: [['Spellwall', { res_all: 0.15, tenacity: 0.1 }], ['Runeforged', { skill_pct: 0.25, def_pct: 0.1 }]] },
  { id: 'oathkeeper', cls: 'warden', role: 'guardian', name: 'Oathkeeper',
    desc: 'Oath skills: stand between your party and harm. Heals, shared shields and vows that make everyone beside you harder to kill.',
    skills: [
      ['Oathblade', P, 'physical', 'A blow struck for someone else: you heal 8% of your max HP.', { mult: 1.3, heal: 0.08 }],
      ['Vow of Protection', S, 'physical', 'You and your party get a shield of 25% of max HP.', { shield: 0.25, party: true }],
      ['Call to Arms', S, 'physical', 'You and your party heal 10% and hit 15% harder for 3 turns.', { heal: 0.1, buff: ['atk', 0.15, 3], party: true }],
      ['Intercede', S, 'physical', 'Step into the blow: you defend this turn, you and your party get a 35% shield, and the foe hits 30% softer for 2 turns.', { guard: true, shield: 0.35, weak: 0.3, wturns: 2, party: true }],
      ['Avenging Blow', P, 'physical', 'Answer for every hit your friends took. You drain 30% of the damage as HP.', { mult: 1.8, drain: 0.3 }],
      ['Lay on Hands', S, 'physical', 'You and your party heal 30% of max HP.', { heal: 0.3, party: true }],
      ['Banner of the Vale', S, 'physical', 'Raise the banner: you and your party get a 30% shield and hit 25% harder for 4 turns.', { shield: 0.3, buff: ['atk', 0.25, 4], party: true }],
      ['Unbroken Oath', S, 'physical', 'You said you would hold: you and your party heal 35%, get a 50% shield and +15% to every resistance for 4 turns.', { heal: 0.35, shield: 0.5, buff: ['ward', 0.15, 4], party: true }],
    ],
    tree: [['Sworn', 'hp_pct', 0.035], ['Field Medic', 'heal_power', 0.04], ['Shoulder to Shoulder', 'def_pct', 0.035], ['Camp Rest', 'regen', 0.002],
      ['Steadfast Heart', 'heal_power', 0.06], ['Banner Bearer', 'hp_pct', 0.05], ['Oath Unbroken', 'heal_power', 0.25, 'You said you would hold. So you hold.'],
      ['Hearth Blessing', 'res_all', 0.02], ['Stout Arm', 'block', 0.01], ['Shield of the Vale', 'hp_pct', 0.2, 'They sleep because you do not.']],
    masteries: [['Lifeward', { heal_power: 0.4, hp_pct: 0.1 }], ['Standard Bearer', { def_pct: 0.15, atk_pct: 0.1, res_all: 0.05 }]] },
  // ----------------------------------------------------------------- Warden / Warlord
  { id: 'blademaster', cls: 'warden', role: 'warlord', name: 'Blademaster',
    desc: 'Sword skills: quick, exact cuts, ripostes behind a parry, and critical hits you set up instead of hoping for.',
    skills: [
      ['Quick Draw', P, 'physical', 'Two cuts before the scabbard stops moving.', { mult: 0.75, hits: 2 }, { mana: 10, cd: 3 }],
      ['Riposte', P, 'physical', 'Turn its blade and answer: you also raise a shield of 15% of your max HP.', { mult: 1.4, shield: 0.15 }],
      ['Measured Cut', P, 'physical', 'One cut, placed exactly: always a critical hit.', { mult: 1.4, crit: true }],
      ['Blade Dance', P, 'physical', 'Five cuts in one turn of the heel.', { mult: 0.6, hits: 5 }],
      ['Read the Foe', S, 'physical', 'Watch how it moves: +25% critical hit chance for 3 turns, and it hits 20% softer for 2 turns.', { buff: ['crit', 0.25, 3], weak: 0.2, wturns: 2 }],
      ['Crosscut', P, 'physical', 'Two crossing cuts that bleed for 3 turns.', { mult: 1.1, hits: 2, dot: 0.4, dturns: 3 }],
      ['Storm of Steel', P, 'physical', 'Nine cuts. It only sees the first.', { mult: 0.5, hits: 9 }],
      ['One True Cut', P, 'physical', 'Everything you know about a sword, once: enormous damage, always a critical hit.', { mult: 2.9, crit: true }],
    ],
    tree: [['Whetted Edge', 'crit', 0.012], ["Fencer's Step", 'dodge', 0.01], ['Quick Wrist', 'double_strike', 0.035], ['Exact', 'pen', 0.01],
      ["Duelist's Eye", 'crit_dmg', 0.12], ['Flowing Steel', 'atk_pct', 0.05], ["Master's Edge", 'crit', 0.06, 'The cut was finished before it began.'],
      ['True Aim', 'acc', 0.015], ['Poise', 'tenacity', 0.02], ['Sword Saint', 'crit_dmg', 0.4, 'People travel a long way to lose to you.']],
    masteries: [['Edge of the Master', { crit: 0.08, crit_dmg: 0.3 }], ['Perfect Riposte', { dodge: 0.06, double_strike: 0.1, first_strike: 0.3 }]] },
  { id: 'giantslayer', cls: 'warden', role: 'warlord', name: 'Giantslayer',
    desc: 'Big game skills: blows made for the largest things in the valley. Break armor, stagger giants, and hit bosses harder than anyone.',
    skills: [
      ['Kneecap', P, 'physical', 'Start with the legs: the foe hits 20% softer for 2 turns.', { mult: 1.3, weak: 0.2, wturns: 2 }],
      ['Armor Breaker', P, 'physical', 'One blow where the plates meet.', { mult: 2.0 }],
      ['Stagger', P, 'physical', 'Hit it off balance: the foe misses its next attack.', { mult: 1.3, stun: true }],
      ['Climb and Stab', P, 'physical', 'Up its back, three stabs, and wounds that bleed for 3 turns.', { mult: 1.0, hits: 3, dot: 0.4, dturns: 3 }],
      ['Bring It Down', P, 'physical', 'Twice as strong on a foe under 40% HP.', { mult: 1.6, exec: 0.4, emult: 3.2 }],
      ['Sundering Blow', P, 'physical', 'Split its guard open: the foe hits 35% softer for 3 turns.', { mult: 2.2, weak: 0.35, wturns: 3 }],
      ['Titanfall', P, 'physical', 'It falls. The ground shakes. The foe misses its next attack.', { mult: 3.4, stun: true }],
      ["Slayer's Verdict", P, 'physical', 'The last blow of a long hunt: seven times your power on a foe under 35% HP.', { mult: 3.2, exec: 0.35, emult: 7.0 }],
    ],
    tree: [['Big Game', 'boss_pct', 0.05], ['Heavy Swing', 'atk_pct', 0.03], ['Sunder', 'pen', 0.012], ['Thick Hide', 'def_pct', 0.03],
      ['Trophy Taker', 'boss_pct', 0.08], ['Soft Spots', 'crit_dmg', 0.12], ["Giant's Bane", 'boss_pct', 0.25, 'The bigger they are, the more of them there is to hit.'],
      ["Hunter's Purse", 'gold_pct', 0.05], ['Relentless', 'tenacity', 0.02], ['Kingkiller', 'atk_pct', 0.15, 'Crowns come off the same way heads do.']],
    masteries: [['Slayer of Kings', { boss_pct: 0.35, atk_pct: 0.1 }], ['Armor Piercer', { pen: 0.08, crit_dmg: 0.25 }]] },
  // ----------------------------------------------------------------- Arcanist / Elementalist
  { id: 'starcaller', cls: 'arcanist', role: 'elementalist', name: 'Starcaller',
    desc: 'Arcane spells: pure force that few hides resist, missiles by the handful and falling stars. Hungry for mana, and able to pull it back out of the sky.',
    skills: [
      ['Arcane Dart', M, 'arcane', 'Two darts of force, cheap and quick.', { mult: 0.8, hits: 2 }, { mana: 10, cd: 3 }],
      ['Star Lance', M, 'arcane', 'A lance of cold starlight.', { mult: 2.7 }],
      ['Missile Storm', M, 'arcane', 'Four missiles that never miss their mark.', { mult: 0.7, hits: 4 }],
      ['Gravity Well', M, 'arcane', 'The ground pulls at it: the foe misses its next attack and hits 20% softer for 2 turns.', { mult: 1.8, stun: true, weak: 0.2, wturns: 2 }],
      ['Attunement', S, 'arcane', 'Open yourself to the sky: recover 40% of your mana and raise a 20% shield. Costs no mana.', { mana: 0.4, shield: 0.2 }, { mana: 0 }],
      ['Comet', M, 'arcane', 'One comet, called down by name.', { mult: 3.6 }],
      ['Constellation', M, 'arcane', 'Six stars, one after another.', { mult: 0.8, hits: 6 }],
      ['Heavens Descend', M, 'arcane', 'The sky comes down three times.', { mult: 2.1, hits: 3 }],
    ],
    tree: [['Star Chart', 'spell_pct', 0.035], ['Deep Well', 'mregen', 0.003], ['Focus Lens', 'crit', 0.012], ['Piercing Light', 'spen', 0.012],
      ['Astral Might', 'spell_pct', 0.06], ['Night Sky', 'crit_dmg', 0.12], ['Falling Star', 'spell_pct', 0.15, 'Make a wish. It will not help.'],
      ['Stargazer', 'xp_pct', 0.04], ['Quiet Mind', 'mregen', 0.003], ["Heaven's Fall", 'crit_dmg', 0.4, 'There are more of them up there than anyone has counted.']],
    masteries: [['Astronomer', { spell_pct: 0.25, mregen: 0.02 }], ['Void Lens', { spen: 0.08, crit: 0.06 }]] },
  { id: 'prismatist', cls: 'arcanist', role: 'elementalist', name: 'Prismatist',
    desc: 'Every element in one book: fire, frost, lightning and arcane, so there is always a spell for the monster\'s weak spot and never a hide that stops you.',
    skills: [
      ['Flame Jet', M, 'fire', 'A short, hot jet of fire.', { mult: 1.5 }],
      ['Ice Shard', M, 'frost', 'A shard of ice that numbs: the foe hits 15% softer for 2 turns.', { mult: 2.0, weak: 0.15, wturns: 2 }],
      ['Spark Fan', M, 'lightning', 'Three sparks from spread fingers.', { mult: 0.85, hits: 3 }],
      ['Prism Ray', M, 'arcane', 'White light through a prism, all of it on one point.', { mult: 3.0 }],
      ['Thermal Shock', M, 'fire', 'Heat it after the cold: it keeps burning for 3 turns.', { mult: 1.2, dot: 0.5, dturns: 3 }],
      ['Ice Pillar', M, 'frost', 'A spike of ice from below: the foe misses its next attack.', { mult: 2.2, stun: true }],
      ['Chain Storm', M, 'lightning', 'Five bolts, each jumping from the last.', { mult: 0.9, hits: 5 }],
      ['Spectrum', M, 'arcane', 'Every colour at once: four blasts of pure force.', { mult: 1.55, hits: 4 }],
    ],
    tree: [['Broad Study', 'spell_pct', 0.03], ['Kindling Spark', 'crit', 0.012], ['Rime Coat', 'res_all', 0.025], ['Conductor', 'double_strike', 0.03],
      ['Refraction', 'spen', 0.015], ['Elemental Mastery', 'spell_pct', 0.06], ['Full Spectrum', 'spen', 0.08, 'There is no colour it cannot cut with.'],
      ["Scholar's Notes", 'xp_pct', 0.04], ['Tempered Mind', 'tenacity', 0.02], ['White Light', 'spell_pct', 0.18, 'All of them together look like nothing at all.']],
    masteries: [['Master of Elements', { spell_pct: 0.2, spen: 0.06 }], ['Adaptive Ward', { res_all: 0.12, hp_pct: 0.1 }]] },
  // ----------------------------------------------------------------- Arcanist / Occultist
  { id: 'bonecaller', cls: 'arcanist', role: 'occultist', name: 'Bonecaller',
    desc: 'Grave spells: raise the dead to fight beside you, drink the life of the living, and finish what is already dying.',
    skills: [
      ['Bone Spear', M, 'shadow', 'A spear of sharpened bone.', { mult: 1.5 }],
      ['Raise Skeleton', S, 'shadow', 'A skeleton climbs out of the ground and strikes for 50% of your spell attack every turn for 4 turns.', { dot: 0.5, dturns: 4, summon: 'Skeleton' }],
      ['Grave Chill', M, 'frost', 'The cold of the barrow: the foe hits 25% softer for 2 turns.', { mult: 1.2, weak: 0.25, wturns: 2 }],
      ['Soul Drink', M, 'shadow', 'Pull at its soul. You drain 40% of the damage as HP.', { mult: 2.0, drain: 0.4 }],
      ['Bone Armor', S, 'shadow', 'Ribs close around you: a shield of 40% of your max HP and +10% to every resistance for 3 turns.', { shield: 0.4, buff: ['ward', 0.1, 3] }],
      ['Corpse Lance', M, 'shadow', 'Four and a half times your power on a foe under 35% HP.', { mult: 1.8, exec: 0.35, emult: 4.5 }],
      ['Raise Wight', S, 'shadow', 'A barrow wight answers: it strikes for 90% of your spell attack every turn for 5 turns, and you heal 10%.', { dot: 0.9, dturns: 5, heal: 0.1, summon: 'Barrow Wight' }],
      ['Army of the Barrow', M, 'shadow', 'Eight dead hands reach up at once.', { mult: 0.75, hits: 8 }],
    ],
    tree: [['Grave Dust', 'spell_pct', 0.035], ['Cold Hands', 'weaken', 0.03], ['Marrow', 'hp_pct', 0.035], ['Bone Servant', 'pet', 0.05],
      ["Death's Door", 'crit_dmg', 0.12], ['Leeching', 'lifesteal', 0.03], ['Lord of Bones', 'pet', 0.3, 'They were only resting.'],
      ['Grave Goods', 'gold_pct', 0.05], ['Deathless', 'regen', 0.002], ['Barrow King', 'spell_pct', 0.18, 'Every grave in the valley knows your step.']],
    masteries: [['Lord of the Barrow', { pet: 0.4, spell_pct: 0.1 }], ["Death's Embrace", { lifesteal: 0.08, hp_pct: 0.1 }]] },
  { id: 'chronomancer', cls: 'arcanist', role: 'occultist', name: 'Chronomancer',
    desc: 'Time spells: stop the foe mid-step, wind your own wounds back, and take back the mana you spent. Little damage, total control.',
    skills: [
      ['Stutter', M, 'arcane', 'Its moment skips: the foe misses its next attack.', { mult: 1.0, stun: true }, { cd: 5 }],
      ['Rewind', S, 'arcane', 'Wind the last few seconds back: heal 25% of your max HP.', { heal: 0.25 }],
      ['Slow', M, 'arcane', 'Time thickens around it: the foe hits 30% softer for 3 turns.', { mult: 1.4, weak: 0.3, wturns: 3 }],
      ['Borrowed Time', S, 'arcane', 'Borrow from later: recover 50% of your mana and raise a 25% shield. Costs no mana.', { mana: 0.5, shield: 0.25 }, { mana: 0 }],
      ['Echo', M, 'arcane', 'The same spell lands twice.', { mult: 1.2, hits: 2 }],
      ['Stasis', M, 'arcane', 'Freeze it between two heartbeats: the foe misses its next attack and hits 20% softer for 2 turns.', { mult: 1.5, stun: true, weak: 0.2, wturns: 2 }],
      ['Hasten', S, 'arcane', 'Your own time runs fast: you hit 30% harder for 4 turns and heal 15%.', { buff: ['atk', 0.3, 4], heal: 0.15 }],
      ['Paradox', M, 'arcane', 'It was hit three times before you cast this. The foe misses its next attack.', { mult: 1.7, hits: 3, stun: true }],
    ],
    tree: [['Quick Study', 'mregen', 0.003], ['Foresight', 'dodge', 0.01], ['Borrowed Seconds', 'double_strike', 0.035], ['Long View', 'tenacity', 0.03],
      ['Slow Hours', 'weaken', 0.04], ['Second Chances', 'regen', 0.002], ['Out of Time', 'dodge', 0.06, 'The blow arrives where you were.'],
      ['Hourglass', 'first_strike', 0.15], ['Old Soul', 'xp_pct', 0.04], ['Master of Hours', 'double_strike', 0.12, 'You have all the time there is.']],
    masteries: [['Clockwork Mind', { mregen: 0.03, dodge: 0.06 }], ['Stolen Hours', { double_strike: 0.12, first_strike: 0.4 }]] },
  { id: 'mirrorweaver', cls: 'arcanist', role: 'occultist', name: 'Mirrorweaver',
    desc: 'Illusion spells: mirror images that take the blows meant for you, phantoms that fight on their own, and nightmares that hurt because it believes them.',
    skills: [
      ['Phantom Blade', M, 'shadow', 'A blade that is not there, until it is.', { mult: 1.4 }],
      ['Mirror Image', S, 'arcane', 'A copy of you steps out: a shield of 35% of your max HP.', { shield: 0.35 }],
      ['Bewilder', M, 'arcane', 'It no longer knows which of you is real: the foe hits 30% softer for 2 turns.', { mult: 1.2, weak: 0.3, wturns: 2 }],
      ['Nightmare', M, 'shadow', 'A bad dream that follows it for 4 turns.', { mult: 1.4, dot: 0.8, dturns: 4 }],
      ['Vanishing Act', S, 'arcane', 'Gone: you defend this turn, heal 15% of your max HP and raise a 30% shield.', { guard: true, heal: 0.15, shield: 0.3 }],
      ['Phantasm', S, 'arcane', 'A phantasm fights for you: it strikes for 80% of your spell attack every turn for 4 turns.', { dot: 0.8, dturns: 4, summon: 'Phantasm' }],
      ['Hall of Mirrors', M, 'arcane', 'Five of you strike at once, and you keep a 25% shield.', { mult: 0.8, hits: 5, shield: 0.25 }],
      ['Waking Dream', M, 'shadow', 'It cannot wake up: heavy damage, the foe misses its next attack, and the dream burns for 3 turns.', { mult: 3.6, stun: true, dot: 1.0, dturns: 3 }],
    ],
    tree: [['Sleight', 'dodge', 0.01], ['Glamour', 'weaken', 0.03], ['Smoke and Glass', 'def_pct', 0.035], ['Second Self', 'hp_pct', 0.035],
      ['Misdirection', 'dodge', 0.015], ['Dream Lore', 'spell_pct', 0.05], ['Never There', 'dodge', 0.07, 'It has been fighting an empty robe for a while now.'],
      ['Stage Tricks', 'gold_pct', 0.05], ['Veil', 'res_all', 0.02], ['Grand Illusion', 'spell_pct', 0.18, 'The best trick is the one it still believes.']],
    masteries: [['Mirror Master', { dodge: 0.08, heal_power: 0.25 }], ['Dreamweaver', { weaken: 0.15, spell_pct: 0.15 }]] },
  // ----------------------------------------------------------------- Ranger / Marksman
  { id: 'trapper', cls: 'ranger', role: 'marksman', name: 'Trapper',
    desc: 'Trap skills: snares that hold, spikes that bleed and pits that cripple. The fight is won before the monster reaches you.',
    skills: [
      ['Caltrops', P, 'physical', 'Iron points underfoot: it bleeds for 3 turns.', { mult: 0.9, dot: 0.3, dturns: 3 }],
      ['Snare', P, 'physical', 'A loop closes on its leg: the foe misses its next attack.', { mult: 1.2, stun: true }],
      ['Spike Trap', P, 'physical', 'Sharpened stakes under leaves. It bleeds for 3 turns.', { mult: 1.5, dot: 0.4, dturns: 3 }],
      ['Net and Bolt', P, 'physical', 'A weighted net, then a bolt: the foe hits 35% softer for 3 turns.', { mult: 1.6, weak: 0.35, wturns: 3 }],
      ['Tripwire', P, 'physical', 'It goes down hard: the foe misses its next attack and hits 20% softer for 2 turns.', { mult: 1.3, stun: true, weak: 0.2, wturns: 2 }],
      ['Bear Trap', P, 'physical', 'Jaws of iron. It bleeds for 3 turns.', { mult: 2.4, dot: 0.6, dturns: 3 }],
      ['Pitfall', P, 'physical', 'The ground was never there: heavy damage and the foe misses its next attack.', { mult: 3.0, stun: true }],
      ['Deadfall', P, 'physical', 'A felled tree on a trigger: enormous damage and wounds that bleed for 4 turns.', { mult: 4.0, dot: 1.2, dturns: 4 }],
    ],
    tree: [['Sharp Stakes', 'skill_pct', 0.035], ['Patient Wait', 'first_strike', 0.15], ['Barbs', 'weaken', 0.03], ['Camouflage', 'dodge', 0.01],
      ['Cruel Teeth', 'skill_pct', 0.05], ["Hunter's Ground", 'def_pct', 0.05], ['Master Trapper', 'weaken', 0.12, 'It walked exactly where you wanted.'],
      ['Pelts', 'gold_pct', 0.05], ['Skinning Knife', 'loot_pct', 0.06], ['Killing Field', 'skill_pct', 0.2, 'You know every step it will take. You dug most of them.']],
    masteries: [['Snaremaster', { weaken: 0.15, skill_pct: 0.15 }], ['Prepared Ground', { first_strike: 0.5, def_pct: 0.15 }]] },
  { id: 'ironshot', cls: 'ranger', role: 'marksman', name: 'Ironshot',
    desc: 'Heavy draw skills: slow, armor-piercing shots that hit like a ram. Few arrows, and each one is a problem.',
    skills: [
      ['Heavy Draw', P, 'physical', 'Draw to the ear and hold. One heavy arrow.', { mult: 1.7 }, { cd: 5 }],
      ['Punch Through', P, 'physical', 'A bodkin point through plate.', { mult: 2.6 }],
      ['Nail Down', P, 'physical', 'Nail its foot to the ground: the foe misses its next attack.', { mult: 1.4, stun: true }],
      ['Breach', P, 'physical', 'Open a hole in its guard: the foe hits 30% softer for 3 turns.', { mult: 2.6, weak: 0.3, wturns: 3 }],
      ['Brace and Loose', P, 'physical', 'Feet set, breath out, one arrow.', { mult: 3.4 }],
      ['Staggering Shot', P, 'physical', 'It rocks back on its heels: the foe misses its next attack.', { mult: 2.4, stun: true }],
      ["Ram's Head", P, 'physical', 'An arrow as thick as a thumb.', { mult: 4.8 }],
      ['Wallbreaker', P, 'physical', 'Made for gates: seven times your power on a foe under 30% HP.', { mult: 4.4, exec: 0.3, emult: 7.0 }],
    ],
    tree: [['Strong Arm', 'atk_pct', 0.03], ['Bodkin Points', 'pen', 0.012], ['Steady Breath', 'acc', 0.015], ['Draw Weight', 'crit_dmg', 0.1],
      ['Heavy Arrows', 'atk_pct', 0.05], ['Siege Lore', 'boss_pct', 0.06], ['Through and Through', 'pen', 0.1, 'Armor is a suggestion.'],
      ['Broad Shoulders', 'hp_pct', 0.03], ['Arrow Recovery', 'gold_pct', 0.05], ['One Shot', 'crit_dmg', 0.4, 'You only brought the one. You only needed the one.']],
    masteries: [['Siege Archer', { pen: 0.08, boss_pct: 0.2 }], ['Heavy Hand', { atk_pct: 0.2, crit_dmg: 0.2 }]] },
  { id: 'spellfletcher', cls: 'ranger', role: 'marksman', name: 'Spellfletcher',
    desc: 'Enchanted arrows: fire, frost and lightning heads for whatever the monster fears most. An archer\'s answer to tough hides.',
    skills: [
      ['Fire Arrow', P, 'fire', 'A burning arrow: the fire stays for 3 turns.', { mult: 1.3, dot: 0.2, dturns: 3 }],
      ['Frost Arrow', P, 'frost', 'An arrow rimed with ice: the foe hits 20% softer for 2 turns.', { mult: 1.8, weak: 0.2, wturns: 2 }],
      ['Shock Arrow', P, 'lightning', 'One arrow, three jolts.', { mult: 0.9, hits: 3 }],
      ['Bursting Arrow', P, 'fire', 'It bursts inside the wound and burns for 3 turns.', { mult: 2.0, dot: 0.6, dturns: 3 }],
      ['Glacier Arrow', P, 'frost', 'Ice spreads from the wound: the foe misses its next attack.', { mult: 1.6, stun: true }],
      ['Forked Arrow', P, 'lightning', 'The arrow forks like lightning: five hits.', { mult: 0.8, hits: 5 }],
      ['Arcane Arrow', P, 'arcane', 'An arrow of pure force that no hide was made for.', { mult: 4.4 }],
      ['Rainbow Volley', P, 'arcane', 'Four arrows, every colour in each.', { mult: 1.5, hits: 4 }],
    ],
    tree: [["Fletcher's Craft", 'skill_pct', 0.035], ['Hot Coals', 'crit', 0.012], ['Cold Iron', 'weaken', 0.03], ['Quick Nock', 'double_strike', 0.035],
      ['Runed Heads', 'skill_pct', 0.06], ['Insulated', 'res_all', 0.03], ['Elemental Quiver', 'skill_pct', 0.15, 'One for every kind of trouble.'],
      ['Salvaged Shafts', 'loot_pct', 0.06], ['Level Sight', 'acc', 0.015], ['Storm of Colours', 'crit', 0.06, 'It is beautiful, from where you are standing.']],
    masteries: [['Runed Quiver', { skill_pct: 0.3, res_all: 0.05 }], ['Elemental Eye', { crit: 0.06, acc: 0.06, crit_dmg: 0.15 }]] },
  // ----------------------------------------------------------------- Ranger / Stalker
  { id: 'headhunter', cls: 'ranger', role: 'stalker', name: 'Headhunter',
    desc: 'Bounty skills: mark a target, wear it down, collect. Extra damage to bosses, and more gold and loot from everything you kill.',
    skills: [
      ['Mark Prey', P, 'physical', 'Mark it for the kill: the foe hits 20% softer for 3 turns.', { mult: 1.1, weak: 0.2, wturns: 3 }],
      ['Throwing Axe', P, 'physical', 'A hatchet, end over end.', { mult: 2.2 }],
      ['Bolas', P, 'physical', 'Weighted cords around its legs: the foe misses its next attack.', { mult: 1.2, stun: true }],
      ['Cut the Purse', P, 'physical', 'Three quick cuts. You drain 20% of the damage as HP.', { mult: 1.0, hits: 3, drain: 0.2 }],
      ['Track Down', S, 'physical', 'You know where it will be: +25% critical hit chance for 3 turns, and you heal 15%.', { buff: ['crit', 0.25, 3], heal: 0.15 }],
      ['Bleed Out', P, 'physical', 'A cut that will not close: it bleeds for 4 turns.', { mult: 1.4, dot: 0.8, dturns: 4 }],
      ['Dead or Alive', P, 'physical', 'Four and a half times your power on a foe under 40% HP.', { mult: 2.6, exec: 0.4, emult: 4.5 }],
      ['Collect the Bounty', P, 'physical', 'The contract is closed: eight times your power on a foe under 35% HP.', { mult: 3.4, exec: 0.35, emult: 8.0 }],
    ],
    tree: [['Wanted Posters', 'boss_pct', 0.05], ['Sharp Knives', 'crit', 0.012], ['Bloodhound', 'hunt_speed', 0.03], ['Purse Cutter', 'gold_pct', 0.06],
      ['Big Contracts', 'boss_pct', 0.08], ['Trophy Room', 'loot_pct', 0.08], ['Price on Its Head', 'boss_pct', 0.25, 'Somebody is paying well for this one.'],
      ['Quick Feet', 'dodge', 0.01], ['Lean Muscle', 'atk_pct', 0.03], ['Legend of the Guild', 'crit_dmg', 0.35, 'The posters come down when you ride into town.']],
    masteries: [['Bounty Board', { boss_pct: 0.3, gold_pct: 0.25 }], ['Manhunter', { crit: 0.06, first_strike: 0.4, hunt_speed: 0.1 }]] },
  { id: 'wildheart', cls: 'ranger', role: 'stalker', name: 'Wildheart',
    desc: 'Feral skills: fight like the things you hunt. Rages that make you hit harder, bites that heal you, and a hide that only gets thicker.',
    skills: [
      ['Claw', P, 'physical', 'Two raking swipes.', { mult: 0.7, hits: 2 }, { mana: 10, cd: 3 }],
      ['Savage Bite', P, 'physical', 'Teeth first. You drain 30% of the damage as HP.', { mult: 1.6, drain: 0.3 }],
      ['Bristle', S, 'physical', 'Hackles up: you hit 20% harder for 3 turns and raise a 20% shield.', { buff: ['atk', 0.2, 3], shield: 0.2 }],
      ['Pounce', P, 'physical', 'Land on it with your whole weight: the foe misses its next attack.', { mult: 2.2, stun: true }],
      ['Blood Scent', S, 'physical', 'You can smell that it is hurt: +20% critical hit chance for 3 turns, and you heal 20%.', { buff: ['crit', 0.2, 3], heal: 0.2 }],
      ['Rending Claws', P, 'physical', 'Four swipes that leave it bleeding for 3 turns.', { mult: 0.8, hits: 4, dot: 0.4, dturns: 3 }],
      ['Feeding Frenzy', P, 'physical', 'Five bites. You drain 30% of the damage as HP.', { mult: 0.8, hits: 5, drain: 0.3 }],
      ['Apex Predator', P, 'physical', 'Nothing in the valley hunts you: two huge blows, 30% drained as HP.', { mult: 2.6, hits: 2, drain: 0.3 }],
    ],
    tree: [['Thick Pelt', 'hp_pct', 0.035], ['Fangs', 'lifesteal', 0.02], ['Loping Stride', 'double_strike', 0.035], ['Keen Nose', 'crit', 0.012],
      ['Rage', 'atk_pct', 0.05], ['Scar Tissue', 'def_pct', 0.05], ['Heart of the Wild', 'lifesteal', 0.05, 'You stopped cooking your food some time ago.'],
      ['Forager', 'loot_pct', 0.06], ['Night Eyes', 'dodge', 0.01], ['Top of the Chain', 'atk_pct', 0.15, 'The wolves make room for you.']],
    masteries: [['Predator', { atk_pct: 0.2, lifesteal: 0.05 }], ['Winter Coat', { hp_pct: 0.2, regen: 0.01 }]] },
  // ----------------------------------------------------------------- Priest / Shepherd
  { id: 'hymnist', cls: 'priest', role: 'shepherd', name: 'Hymnist',
    desc: 'Sacred song: hymns that make your whole party hit harder, strike truer and shrug off spells. Less healing than a Lightbringer, more victories.',
    skills: [
      ['Marching Psalm', S, 'arcane', 'You and your party hit 15% harder for 3 turns.', { buff: ['atk', 0.15, 3], party: true }],
      ['Sharp Note', M, 'arcane', 'One note, high enough to cut.', { mult: 2.2 }],
      ['Canticle of Aim', S, 'arcane', 'You and your party heal 10% and get +15% critical hit chance for 3 turns.', { heal: 0.1, buff: ['crit', 0.15, 3], party: true }],
      ['Dirge', M, 'shadow', 'A song for its funeral, sung early: the foe hits 35% softer for 3 turns.', { mult: 1.6, weak: 0.35, wturns: 3 }],
      ['Hymn of Warding', S, 'arcane', 'You and your party get a 20% shield and +20% to every resistance for 4 turns.', { shield: 0.2, buff: ['ward', 0.2, 4], party: true }],
      ['Rising Chorus', M, 'arcane', 'Four verses, each louder. You and your party heal 10%.', { mult: 0.8, hits: 4, heal: 0.1, party: true }],
      ['Battle Anthem', S, 'arcane', 'You and your party hit 30% harder for 4 turns and recover 20% of mana.', { buff: ['atk', 0.3, 4], mana: 0.2, party: true }],
      ['Song of the Vale', S, 'arcane', 'The whole valley sings with you: you and your party heal 30%, get a 30% shield and +30% critical hit chance for 4 turns.', { heal: 0.3, shield: 0.3, buff: ['crit', 0.3, 4], party: true }],
    ],
    tree: [['Strong Lungs', 'hp_pct', 0.035], ['Harmony', 'spell_pct', 0.035], ['Descant', 'crit', 0.012], ['Refrain', 'mregen', 0.003],
      ['Choir Master', 'atk_pct', 0.05], ['Resonance', 'res_all', 0.04], ['Voice of the Vale', 'atk_pct', 0.12, 'They can hear you from the far side of the hill.'],
      ['Travelling Singer', 'gold_pct', 0.05], ['Lullaby', 'weaken', 0.03], ['Thunderous Chorus', 'crit_dmg', 0.35, 'Everyone knows the words by the second verse.']],
    masteries: [['Cantor', { atk_pct: 0.15, crit: 0.05, mregen: 0.02 }], ['Requiem', { weaken: 0.15, spell_pct: 0.15 }]] },
  { id: 'lifebinder', cls: 'priest', role: 'shepherd', name: 'Lifebinder',
    desc: 'Bound lives: take health from the foe and pour it into your party. Every wound you deal closes one of theirs.',
    skills: [
      ['Life Tap', M, 'arcane', 'Open a thread between you. You drain 30% of the damage as HP.', { mult: 1.3, drain: 0.3 }],
      ['Shared Breath', S, 'arcane', 'You and your party heal 18% of max HP.', { heal: 0.18, party: true }],
      ['Thorn of Mercy', M, 'arcane', 'It hurts the foe and mends your friends: you and your party heal 10%.', { mult: 1.5, heal: 0.1, party: true }],
      ['Transfusion', M, 'arcane', 'Take what it has. You drain half of the damage as HP.', { mult: 2.0, drain: 0.5 }],
      ['Bond of Lives', S, 'arcane', 'You and your party heal 12% and get a shield of 30% of max HP.', { heal: 0.12, shield: 0.3, party: true }],
      ['Reaping Light', M, 'arcane', 'Three sweeps of light. You drain 30% of the damage as HP.', { mult: 1.0, hits: 3, drain: 0.3 }],
      ['Wellspring', S, 'arcane', 'You and your party heal 35% of max HP and recover 15% of mana.', { heal: 0.35, mana: 0.15, party: true }],
      ['Tide of Life', M, 'arcane', 'Everything it had left flows to you: half the damage drained as HP, and you and your party heal 25%.', { mult: 3.0, drain: 0.5, heal: 0.25, party: true }],
    ],
    tree: [['Open Veins', 'lifesteal', 0.02], ['Gentle Touch', 'heal_power', 0.04], ['Long Roots', 'hp_pct', 0.035], ['Flow', 'mregen', 0.003],
      ['Bound Lives', 'heal_power', 0.06], ['Lifeblood', 'lifesteal', 0.03], ['One Pulse', 'heal_power', 0.2, 'When one of you bleeds, all of you mend.'],
      ['Herb Lore', 'regen', 0.002], ['Kind Word', 'res_all', 0.02], ['Fountain', 'hp_pct', 0.2, 'There is always more where that came from.']],
    masteries: [['Bloodgift', { lifesteal: 0.06, heal_power: 0.3 }], ['Evergreen', { hp_pct: 0.2, regen: 0.01 }]] },
  { id: 'spiritcaller', cls: 'priest', role: 'shepherd', name: 'Spiritcaller',
    desc: 'Ancestor spirits: guardians that fight beside you, ghosts that chill the foe, and blessings from those who held this valley before.',
    skills: [
      ['Ghost Light', M, 'frost', 'A cold, pale light.', { mult: 1.4 }],
      ['Guardian Ancestor', S, 'arcane', 'An ancestor stands with you: it strikes for 50% of your spell attack every turn for 4 turns, and you raise a 15% shield.', { dot: 0.5, dturns: 4, shield: 0.15, summon: 'Guardian Ancestor' }],
      ['Chill of the Grave', M, 'frost', 'The dead breathe on it: the foe hits 25% softer for 3 turns.', { mult: 1.3, weak: 0.25, wturns: 3 }],
      ['Spirit Ward', S, 'arcane', 'The old ones close ranks: you and your party get a 35% shield and +10% to every resistance for 3 turns.', { shield: 0.35, buff: ['ward', 0.1, 3], party: true }],
      ['Whispering Host', M, 'shadow', 'Four voices, each with a knife.', { mult: 0.7, hits: 4 }],
      ['Ancestral Blessing', S, 'arcane', 'You and your party heal 22% and hit 15% harder for 3 turns.', { heal: 0.22, buff: ['atk', 0.15, 3], party: true }],
      ['Call the Old King', S, 'arcane', 'The first king of the vale rides again: he strikes for 100% of your spell attack every turn for 5 turns, and you and your party heal 15%.', { dot: 1.0, dturns: 5, heal: 0.15, party: true, summon: 'The Old King' }],
      ['Procession of Souls', M, 'arcane', 'Eight spirits pass through the foe, and you and your party get a 20% shield.', { mult: 0.7, hits: 8, shield: 0.2, party: true }],
    ],
    tree: [['Listening', 'spell_pct', 0.03], ['Old Friends', 'pet', 0.05], ['Cold Comfort', 'res_all', 0.025], ['Night Vigil', 'hp_pct', 0.035],
      ['Many Voices', 'pet', 0.08], ['Elder Blessing', 'heal_power', 0.05], ['Never Alone', 'pet', 0.3, 'Somebody is always standing just behind you.'],
      ['Offerings', 'gold_pct', 0.05], ['Calm', 'tenacity', 0.02], ['Host of Ancestors', 'spell_pct', 0.15, 'A hundred generations, and every one of them is on your side.']],
    masteries: [['Ancestral Host', { pet: 0.4, heal_power: 0.15 }], ["Elder's Favor", { res_all: 0.1, hp_pct: 0.15 }]] },
  // ----------------------------------------------------------------- Priest / Purifier
  { id: 'exorcist', cls: 'priest', role: 'purifier', name: 'Exorcist',
    desc: 'Banishing rites: words that stop a monster where it stands, seals that strip its strength, and a final rite written for bosses.',
    skills: [
      ['Stern Word', M, 'arcane', 'One hard word.', { mult: 1.5 }],
      ['Binding Word', M, 'arcane', 'Speak its binding: the foe misses its next attack.', { mult: 1.2, stun: true }],
      ['Seal of Weakness', M, 'arcane', 'A seal drawn on its hide: the foe hits 30% softer for 3 turns.', { mult: 1.3, weak: 0.3, wturns: 3 }],
      ['Cast Out', M, 'arcane', 'Throw out whatever is driving it.', { mult: 3.0 }],
      ['Circle of Salt', S, 'arcane', 'Nothing unclean crosses: a shield of 35% of your max HP and +15% to every resistance for 3 turns.', { shield: 0.35, buff: ['ward', 0.15, 3] }],
      ['Litany of Names', M, 'arcane', 'Four of its names, read aloud: the foe hits 20% softer for 2 turns.', { mult: 0.8, hits: 4, weak: 0.2, wturns: 2 }],
      ['Greater Seal', M, 'arcane', 'The seal closes: the foe misses its next attack and hits 30% softer for 3 turns.', { mult: 2.6, stun: true, weak: 0.3, wturns: 3 }],
      ['Rite of Banishment', M, 'arcane', 'The full rite: seven and a half times your power on a foe under 35% HP.', { mult: 3.4, exec: 0.35, emult: 7.5 }],
    ],
    tree: [['Book and Bell', 'spell_pct', 0.035], ['True Names', 'boss_pct', 0.05], ['Salt Line', 'res_all', 0.025], ['Iron Will', 'tenacity', 0.03],
      ['Old Rites', 'boss_pct', 0.08], ['Piercing Word', 'spen', 0.015], ['Name of the Thing', 'boss_pct', 0.25, 'Once you know what it is called, it is half gone.'],
      ['Parish Dues', 'gold_pct', 0.05], ['Candlelight', 'mregen', 0.003], ['Final Rite', 'spell_pct', 0.18, 'You close the book. It is over.']],
    masteries: [['Banisher', { boss_pct: 0.3, spen: 0.06 }], ['Unshaken', { tenacity: 0.12, res_all: 0.1 }]] },
  { id: 'penitent', cls: 'priest', role: 'purifier', name: 'Penitent',
    desc: 'Penance: wear the thorns, take the blow, and give it back. What you suffer the foe suffers too, and your wounds close as its wounds open.',
    skills: [
      ['Lash', M, 'fire', 'A lash of flame. You drain 25% of the damage as HP.', { mult: 1.3, drain: 0.25 }],
      ['Hair Shirt', S, 'fire', 'Welcome the pain: a shield of 30% of your max HP, and you hit 15% harder for 3 turns.', { shield: 0.3, buff: ['atk', 0.15, 3] }],
      ['Flail of Embers', M, 'fire', 'Three strokes that burn for 3 turns.', { mult: 0.8, hits: 3, dot: 0.3, dturns: 3 }],
      ['Bear the Wound', S, 'fire', 'Take it gladly: you defend this turn, heal 30% of your max HP, and the foe hits 30% softer for 3 turns.', { guard: true, heal: 0.3, weak: 0.3, wturns: 3 }],
      ['Blood Price', M, 'shadow', 'Paid in full. You drain 40% of the damage as HP.', { mult: 2.4, drain: 0.4 }],
      ['Mortify', M, 'fire', 'The fire goes inward and burns for 3 turns.', { mult: 1.2, dot: 1.0, dturns: 3 }],
      ["Martyr's Fire", M, 'fire', 'Burn with it. You drain 30% of the damage as HP.', { mult: 3.6, drain: 0.3 }],
      ['Absolution in Flame', M, 'fire', 'Three pillars of fire, and you heal 20% of your max HP.', { mult: 2.0, hits: 3, heal: 0.2 }],
    ],
    tree: [['Thorned Belt', 'thorns', 0.1], ['Long Fast', 'hp_pct', 0.035], ['Ardor', 'spell_pct', 0.035], ['Old Scars', 'lifesteal', 0.02],
      ['Barbed Vow', 'thorns', 0.12], ['Endurance', 'def_pct', 0.05], ['Crown of Penance', 'thorns', 0.35, 'It hurts. That is the point.'],
      ['Humility', 'tenacity', 0.02], ['Ashes', 'res_all', 0.02], ['Suffering Made Fire', 'spell_pct', 0.18, 'Every wound you carry is a candle.']],
    masteries: [['Flagellant', { thorns: 0.3, lifesteal: 0.05 }], ['Iron Penance', { hp_pct: 0.2, def_pct: 0.15 }]] },
  // ----------------------------------------------------------------- Monk / Sage
  { id: 'stone_hermit', cls: 'monk', role: 'sage', name: 'Stone Hermit',
    desc: 'The mountain way: stand still, take the blow on a body like rock, and answer once, hard. Shields, stuns and slow, heavy palms.',
    skills: [
      ['Stone Palm', P, 'physical', 'A palm with the weight of a boulder behind it.', { mult: 1.5 }],
      ['Rooted', S, 'physical', 'Grow roots: you defend this turn and raise a shield of 35% of your max HP.', { guard: true, shield: 0.35 }],
      ['Mountain Shoulder', P, 'physical', 'Walk through it: the foe misses its next attack.', { mult: 1.3, stun: true }],
      ['Avalanche', P, 'physical', 'Four blows, each heavier than the last.', { mult: 0.8, hits: 4 }],
      ['Granite Skin', S, 'physical', 'A shield of 40% of your max HP and +15% to every resistance for 3 turns.', { shield: 0.4, buff: ['ward', 0.15, 3] }],
      ['Boulder Fist', P, 'physical', 'It will feel that tomorrow: the foe hits 30% softer for 3 turns.', { mult: 2.4, weak: 0.3, wturns: 3 }],
      ["Hermit's Patience", S, 'physical', 'You have waited longer than this: heal 30%, raise a 30% shield and hit 25% harder for 3 turns.', { heal: 0.3, shield: 0.3, buff: ['atk', 0.25, 3] }],
      ['The Mountain Falls', P, 'physical', 'All of it, at once: enormous damage and the foe misses its next attack.', { mult: 4.4, stun: true }],
    ],
    tree: [['Bedrock', 'def_pct', 0.04], ['Long Sitting', 'hp_pct', 0.035], ['Slow Breath', 'regen', 0.002], ['Unmoved', 'tenacity', 0.03],
      ['Cliff Face', 'def_pct', 0.06], ['Stone Heart', 'hp_pct', 0.05], ['Mountain Body', 'def_pct', 0.14, 'The storm wears itself out on you.'],
      ['Pebble Toss', 'first_strike', 0.15], ['Cave Dweller', 'res_all', 0.02], ['The Peak', 'hp_pct', 0.2, 'From up here every fight looks small.']],
    masteries: [['Mountain Root', { def_pct: 0.25, tenacity: 0.1 }], ['Granite Hide', { hp_pct: 0.2, res_all: 0.08 }]] },
  { id: 'cloud_dancer', cls: 'monk', role: 'sage', name: 'Cloud Dancer',
    desc: 'The wind way: never be where the blow lands. Light steps, shields of moving air and kicks that arrive from nowhere.',
    skills: [
      ['Gust Kick', P, 'physical', 'Two kicks on one breath of wind.', { mult: 0.75, hits: 2 }, { mana: 10, cd: 3 }],
      ['Sidestep', S, 'physical', 'Be somewhere else: a shield of 20% of your max HP and +20% critical hit chance for 2 turns.', { shield: 0.2, buff: ['crit', 0.2, 2] }],
      ['Thunderclap Palm', P, 'lightning', 'Air cracks between your hands: the foe misses its next attack.', { mult: 1.3, stun: true }],
      ['Whirlwind Step', P, 'physical', 'Five kicks from five sides.', { mult: 0.7, hits: 5 }],
      ['Cloud Walk', S, 'physical', 'Step up onto the air: heal 20%, raise a 30% shield and recover 15% of your mana.', { heal: 0.2, shield: 0.3, mana: 0.15 }],
      ['Falling Leaf', P, 'physical', 'Drop out of the sky, heel first.', { mult: 2.6 }],
      ['Cyclone Kick', P, 'lightning', 'Five turns of a spinning kick.', { mult: 0.9, hits: 5 }],
      ['Storm Above the Peaks', P, 'lightning', 'Ten kicks before your feet touch the ground again.', { mult: 0.62, hits: 10 }],
    ],
    tree: [['Light Feet', 'dodge', 0.01], ['Fair Wind', 'double_strike', 0.035], ['Reading the Air', 'first_strike', 0.15], ['Soft Landing', 'hp_pct', 0.03],
      ['Untouchable', 'dodge', 0.015], ['Static', 'crit', 0.015], ["Wind's Child", 'dodge', 0.07, 'You were never there to hit.'],
      ['Kite Maker', 'hunt_speed', 0.03], ['Thin Air', 'mregen', 0.003], ['Thunderhead', 'double_strike', 0.15, 'The storm is just you, moving quickly.']],
    masteries: [['Feather Step', { dodge: 0.1, double_strike: 0.08 }], ['Storm Legs', { skill_pct: 0.2, crit: 0.05 }]] },
  { id: 'tide_disciple', cls: 'monk', role: 'sage', name: 'Tide Disciple',
    desc: 'The water way: yield, then return. Cold palms that sap the foe\'s strength, and waves that heal you and your whole party.',
    skills: [
      ['Cold Current', P, 'frost', 'A palm like river water in spring: the foe hits 15% softer for 2 turns.', { mult: 1.3, weak: 0.15, wturns: 2 }],
      ['Healing Rain', S, 'frost', 'You and your party heal 18% of max HP.', { heal: 0.18, party: true }],
      ['Undertow', P, 'frost', 'Pull its feet from under it: the foe misses its next attack.', { mult: 1.2, stun: true }],
      ['Riptide', P, 'frost', 'Three pulls of the current: the foe hits 30% softer for 3 turns.', { mult: 0.9, hits: 3, weak: 0.3, wturns: 3 }],
      ['Still Pool', S, 'frost', 'You and your party heal 15% and get a shield of 25% of max HP.', { heal: 0.15, shield: 0.25, party: true }],
      ['Breaking Wave', P, 'frost', 'The whole wave, on one point.', { mult: 2.6 }],
      ['Spring Thaw', S, 'frost', 'You and your party heal 35% and get +15% to every resistance for 4 turns.', { heal: 0.35, buff: ['ward', 0.15, 4], party: true }],
      ['Tsunami', P, 'frost', 'Five waves, and you and your party heal 15%.', { mult: 1.1, hits: 5, heal: 0.15, party: true }],
    ],
    tree: [['Yielding', 'dodge', 0.01], ['Cool Hands', 'weaken', 0.03], ['Flowing Chi', 'heal_power', 0.04], ['Deep Water', 'hp_pct', 0.035],
      ['Ebb and Flow', 'heal_power', 0.06], ['Cold Depths', 'weaken', 0.04], ['Tidecaller', 'heal_power', 0.2, 'It always comes back in.'],
      ['River Stones', 'def_pct', 0.03], ['Pearl Diver', 'loot_pct', 0.06], ['Ocean Mind', 'weaken', 0.12, 'You cannot punch the sea.']],
    masteries: [['Tidal Mercy', { heal_power: 0.35, weaken: 0.1 }], ['Deep Current', { res_all: 0.1, hp_pct: 0.15 }]] },
  // ----------------------------------------------------------------- Monk / Striker
  { id: 'tiger_claw', cls: 'monk', role: 'striker', name: 'Tiger Claw',
    desc: 'Claws and open wounds: rakes that bleed, leaps that pin, and a kill the moment the prey weakens. Made for knuckles and spiked gauntlets.',
    skills: [
      ['Tiger Rake', P, 'physical', 'Two rakes that bleed for 3 turns.', { mult: 0.7, hits: 2, dot: 0.2, dturns: 3 }],
      ['Leaping Tiger', P, 'physical', 'Land on its chest: the foe misses its next attack.', { mult: 1.5, stun: true }],
      ['Open Vein', P, 'physical', 'Find the vein. It bleeds for 3 turns.', { mult: 1.2, dot: 0.5, dturns: 3 }],
      ["Tiger's Fury", S, 'physical', 'Let the tiger out: +25% critical hit chance for 3 turns, and you heal 10%.', { buff: ['crit', 0.25, 3], heal: 0.1 }],
      ['Shred', P, 'physical', 'Six strokes of the claws.', { mult: 0.6, hits: 6 }],
      ['Throat Bite', P, 'physical', 'Four and a half times your power on a foe under 35% HP.', { mult: 1.8, exec: 0.35, emult: 4.5 }],
      ['Red Stripes', P, 'physical', 'Stripes it will keep: a heavy bleed for 4 turns.', { mult: 1.5, dot: 1.3, dturns: 4 }],
      ['King of the Mountain', P, 'physical', 'Eight times your power on a foe under 35% HP, and it bleeds for 3 turns.', { mult: 3.0, exec: 0.35, emult: 8.0, dot: 0.6, dturns: 3 }],
    ],
    tree: [['Sharpened Claws', 'crit', 0.012], ['Stalk', 'first_strike', 0.15], ['Sinew', 'atk_pct', 0.03], ["Cat's Balance", 'dodge', 0.01],
      ['Rending', 'crit_dmg', 0.12], ['Blood Trail', 'skill_pct', 0.05], ['Man-Eater', 'crit_dmg', 0.4, 'The village stopped sending hunters after the third.'],
      ['Pelt Trade', 'gold_pct', 0.05], ['Nine Lives', 'hp_pct', 0.03], ['Tiger King', 'atk_pct', 0.15, 'The mountain has one.']],
    masteries: [['Bloodletter', { skill_pct: 0.25, crit_dmg: 0.2 }], ['Ambusher', { first_strike: 0.6, crit: 0.05 }]] },
  { id: 'thunder_leg', cls: 'monk', role: 'striker', name: 'Thunder Leg',
    desc: 'Kicks only: long chains of lightning-fast kicks that end in a thunderclap. More hits than any other monk, and a stun at the end of the chain.',
    skills: [
      ['Snap Kick', P, 'lightning', 'Three kicks before it blinks.', { mult: 0.5, hits: 3 }, { mana: 10, cd: 3 }],
      ['Heel Drop', P, 'lightning', 'A heel from straight above.', { mult: 2.2 }],
      ['Spinning Kicks', P, 'lightning', 'Four kicks on one spin.', { mult: 0.7, hits: 4 }],
      ['Thunder Knee', P, 'lightning', 'A knee that sounds like thunder: the foe misses its next attack.', { mult: 1.8, stun: true }],
      ['Hundred Kicks', P, 'lightning', 'Eight kicks. It felt like a hundred.', { mult: 0.5, hits: 8 }],
      ['Charged Stance', S, 'lightning', 'Gather the storm: you hit 25% harder for 3 turns and recover 25% of your mana. Costs no mana.', { buff: ['atk', 0.25, 3], mana: 0.25 }, { mana: 0 }],
      ['Lightning Chain', P, 'lightning', 'Six kicks, each landing where the last one left.', { mult: 0.8, hits: 6 }],
      ["Thunder God's Leg", P, 'lightning', 'Ten kicks and one thunderclap: the foe misses its next attack.', { mult: 0.5, hits: 10, stun: true }],
    ],
    tree: [['Stretching', 'double_strike', 0.035], ['Shin Conditioning', 'def_pct', 0.035], ['Spark', 'crit', 0.012], ['Follow Through', 'skill_pct', 0.035],
      ['Storm Step', 'double_strike', 0.05], ['Grounded', 'res_all', 0.03], ['Rolling Thunder', 'skill_pct', 0.15, 'You hear it a moment after it lands.'],
      ['Road Runner', 'hunt_speed', 0.03], ['Deep Lungs', 'mregen', 0.003], ['Thunder God', 'double_strike', 0.15, 'Nobody has seen you stand on both feet in years.']],
    masteries: [['Endless Chain', { double_strike: 0.12, skill_pct: 0.15 }], ['Static Charge', { crit: 0.06, crit_dmg: 0.25 }]] },
];

// ---------------------------------------------------------------------------
// Checks on the data
// ---------------------------------------------------------------------------
const oldSkillIds = new Set(lines(skillNamesFile).map(slug));
const oldMastIds = new Set(lines(mastNamesFile).map(slug));
const oldPerkIds = new Set(OLD_PERKS.map((p) => p.id));
const EFFECTS = new Set(['atk_pct', 'def_pct', 'hp_pct', 'crit', 'dodge', 'crit_dmg', 'lifesteal', 'first_strike', 'double_strike', 'thorns', 'weaken', 'pet',
  'xp_pct', 'gold_pct', 'loot_pct', 'boss_pct', 'hunt_speed', 'skill_pct', 'spell_pct', 'res_all', 'heal_power', 'unarmed', 'staff',
  'block', 'tenacity', 'acc', 'pen', 'spen', 'regen', 'mregen']);
for (const s of NEW) {
  if (s.skills.length !== 8 || s.tree.length !== 10 || s.masteries.length !== 2) throw new Error(`shape of ${s.id}`);
  if (!ROLE_ORDER[s.cls].includes(s.role)) throw new Error(`role of ${s.id}`);
  for (const t of s.tree) if (!EFFECTS.has(t[1])) throw new Error(`effect ${t[1]} in ${s.id}`);
  for (const m of s.masteries) for (const k of Object.keys(m[1])) if (!EFFECTS.has(k)) throw new Error(`effect ${k} in ${s.id}`);
}
const perRole = {};
for (const s of [...OLD_SUBS, ...NEW]) perRole[s.role] = (perRole[s.role] ?? 0) + 1;
for (const [role, n] of Object.entries(perRole)) if (n < 5) throw new Error(`${role} has only ${n}`);

// ---------------------------------------------------------------------------
// Skills
// ---------------------------------------------------------------------------
const skillRows = [];
const dups = [];
const seen = new Set();
for (const s of NEW) {
  s.skills.forEach((sk, i) => {
    const [name, kind, dt, desc, f, o = {}] = sk;
    const [lvl, mana0, cd0, tome] = SLOTS[i];
    const id = slug(name);
    if (seen.has(id) || oldSkillIds.has(id)) dups.push(`skill ${id}`);
    seen.add(id);
    const b = f.buff ?? [null, 0, 0];
    skillRows.push(`(${q(id)}, null, ${q(name)}, ${q(desc)}, ${lvl}, ${o.cd ?? cd0}, ${100 + lvl}, 'subclass', ${q(s.id)}, ${q(kind)}, ${o.mana ?? mana0}, ${skillCost(lvl)}, ${tome}, `
      + `${f.mult ?? 0}, ${f.hits ?? 1}, ${!!f.crit}, ${!!f.stun}, ${f.heal ?? 0}, ${f.mana ?? 0}, ${f.weak ?? 0}, ${f.wturns ?? 0}, ${f.exec ?? 0}, ${f.emult ?? 0}, `
      + `${f.dot ?? 0}, ${f.dturns ?? 0}, ${!!f.guard}, ${f.drain ?? 0}, ${f.shield ?? 0}, ${tome ? 2 : 1}, ${q(dt)}, ${q(f.summon ?? null)}, `
      + `${!!f.party}, ${q(b[0])}, ${b[1]}, ${b[2]})`);
  });
}

// ---------------------------------------------------------------------------
// Trees: a wheel of 15 spokes per class (10 specializations grouped by subclass, 5 general branches).
// Circular order: A1 g A2 A3 g A4 A5 g B1 B2 g B3 B4 g B5, 24 degrees apart, starting at the top.
// ---------------------------------------------------------------------------
function at(angle, r, side) {
  const a = (angle * Math.PI) / 180;
  const ux = Math.cos(a), uy = Math.sin(a), vx = -uy, vy = ux;
  return [r2(ux * r + vx * side), r2(uy * r + vy * side)];
}
// [radius, side] for each place in a branch
const SPEC_AT = [[2.3, 0], [3.3, 0], [4.3, -0.5], [4.3, 0.5], [5.3, -0.7], [5.3, 0.7], [6.3, 0], [6.5, -0.98], [6.5, 0.98], [7.45, 0]];
const GEN_AT = [[2.3, 0], [3.35, 0], [4.3, -0.4], [4.3, 0.4], [5.25, 0], [6.2, 0]];
const PATTERN = ['A', 'g', 'A', 'A', 'g', 'A', 'A', 'g', 'B', 'B', 'g', 'B', 'B', 'g', 'B'];

const newPerks = [];   // rows to insert
const place = [];      // [id, x, y] for every node of the five class trees
const relink = [];     // [id, links[]] for existing ring nodes whose neighbours changed
const specOrder = {};  // class -> specialization ids in wheel order (also their new sort)
for (const cls of Object.keys(ROLE_ORDER)) {
  const p = cls.slice(0, 2);
  const old = OLD_PERKS.filter((n) => n.cls === cls).sort((a, b) => a.sort - b.sort);
  const root = old.find((n) => n.kind === 'root');
  const byRole = ROLE_ORDER[cls].map((role) => [
    ...OLD_SUBS.filter((s) => s.cls === cls && s.role === role).sort((a, b) => a.sort - b.sort).map((s) => s.id),
    ...NEW.filter((s) => s.cls === cls && s.role === role).map((s) => s.id)]);
  if (byRole.some((l) => l.length !== 5)) throw new Error(`${cls}: a subclass does not have exactly 5`);
  const generals = [...new Set(old.filter((n) => n.branch && !n.sub).map((n) => n.branch))];
  if (generals.length !== 5) throw new Error(`${cls}: ${generals.length} general branches`);
  specOrder[cls] = [...byRole[0], ...byRole[1]];
  let sort = Math.max(...old.map((n) => n.sort)) + 1;
  const cnt = { A: 0, B: 0, g: 0 };
  const spokes = PATTERN.map((t, i) => {
    const angle = -90 + 24 * i;
    if (t === 'g') return { kind: 'g', angle, key: generals[cnt.g++] };
    return { kind: 's', angle, key: byRole[t === 'A' ? 0 : 1][cnt[t]++] };
  });
  // ids of each spoke's nodes, in branch order
  for (const sp of spokes) {
    if (sp.kind === 'g') {
      sp.ids = old.filter((n) => n.branch === sp.key && !n.sub).map((n) => n.id);
      if (sp.ids.length !== 6) throw new Error(`${cls}/${sp.key}: ${sp.ids.length} nodes`);
    } else if (old.some((n) => n.sub === sp.key)) {
      sp.ids = old.filter((n) => n.sub === sp.key).map((n) => n.id);
      if (sp.ids.length !== 10) throw new Error(`${cls}/${sp.key}: ${sp.ids.length} nodes`);
    } else {
      const d = NEW.find((s) => s.id === sp.key);
      sp.fresh = true;
      sp.ids = d.tree.map(([name]) => `${p}_${slug(name)}`);
      for (const id of sp.ids) { if (oldPerkIds.has(id)) dups.push(`perk ${id}`); oldPerkIds.add(id); }
    }
  }
  spokes.forEach((sp, i) => {
    const prev = spokes[(i + 14) % 15], next = spokes[(i + 1) % 15];
    const pos = sp.kind === 'g' ? GEN_AT : SPEC_AT;
    sp.ids.forEach((id, k) => place.push([id, ...at(sp.angle, pos[k][0], pos[k][1])]));
    if (sp.kind === 'g') {
      // the second node of a general branch joins the two specialization branches beside it
      relink.push([sp.ids[1], [sp.ids[0], prev.ids[1], next.ids[1]]]);
    } else {
      // two specialization branches side by side are joined at their second nodes
      const ring = prev.kind === 's' ? [prev.ids[1]] : [];
      const links2 = [sp.ids[0], ...ring];
      if (sp.fresh) {
        const d = NEW.find((s) => s.id === sp.key);
        const I = sp.ids;
        const L = [[root.id], links2, [I[1]], [I[1]], [I[2]], [I[3]], [I[4], I[5]], [I[4]], [I[5]], [I[6]]];
        const KIND = ['minor', 'minor', 'minor', 'minor', 'notable', 'notable', 'keystone', 'minor', 'minor', 'keystone'];
        const TIER = [1, 1, 2, 2, 3, 3, 4, 4, 4, 5], MAX = [3, 3, 3, 3, 2, 2, 1, 2, 2, 1];
        d.tree.forEach(([name, effect, per, flavor], k) => newPerks.push({ id: I[k], cls, sub: sp.key, tier: TIER[k], sort: sort++, kind: KIND[k], name,
          flavor: flavor ?? null, effect, per, max: MAX[k], links: L[k], reqSub: k === 6 || k === 9 ? sp.key : null, reqLvl: k === 6 ? 20 : k === 9 ? 35 : 1 }));
      } else {
        relink.push([sp.ids[1], links2]);
      }
    }
  });
  // nothing may sit on top of anything else
  const pts = place.filter(([id]) => id.startsWith(`${p}_`));
  for (let i = 0; i < pts.length; i++) for (let j = i + 1; j < pts.length; j++) {
    const d = Math.hypot(pts[i][1] - pts[j][1], pts[i][2] - pts[j][2]);
    if (d < 0.72) throw new Error(`nodes too close: ${pts[i][0]} ${pts[j][0]} ${d.toFixed(2)}`);
  }
  place.push([root.id, 0, 0]);
}

// ---------------------------------------------------------------------------
// Output
// ---------------------------------------------------------------------------
const out = [];
out.push('-- specializations');
out.push('insert into public.subclasses (id, class, name, description, sort, role) values');
out.push(NEW.map((s) => `(${q(s.id)}, ${q(s.cls)}, ${q(s.name)}, ${q(s.desc)}, ${specOrder[s.cls].indexOf(s.id) + 1}, ${q(s.role)})`).join(',\n')
  + '\non conflict (id) do update set name = excluded.name, description = excluded.description, role = excluded.role;');
out.push('-- wheel order: the five of one subclass, then the five of the other');
out.push('update public.subclasses s set sort = v.sort from (values\n'
  + Object.values(specOrder).flatMap((l) => l.map((id, i) => `(${q(id)}, ${i + 1})`)).join(', ')
  + '\n) v(id, sort) where s.id = v.id and s.sort is distinct from v.sort;');

out.push('\n-- skills');
out.push('insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, '
  + 'mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon, '
  + 'party, buff_k, buff_add, buff_turns) values');
out.push(skillRows.join(',\n') + '\non conflict (id) do nothing;');

out.push('\n-- new branches of the passive trees');
out.push('insert into public.perks (id, class, subclass_id, branch, tier, sort, kind, name, flavor, effect, per_rank, max_rank, x, y, links, req_subclass, req_level, rule) values');
out.push(newPerks.map((r) =>
  `(${q(r.id)}, ${q(r.cls)}, ${q(r.sub)}, null, ${r.tier}, ${r.sort}, ${q(r.kind)}, ${q(r.name)}, ${q(r.flavor)}, ${q(r.effect)}, ${r.per}, ${r.max}, 0, 0, '{${r.links.join(',')}}', ${q(r.reqSub)}, ${r.reqLvl}, null)`,
).join(',\n') + '\non conflict (id) do nothing;');

out.push('\n-- every node of the five class trees moves to its place on the wider wheel');
out.push('update public.perks p set x = v.x, y = v.y from (values\n'
  + place.map(([id, x, y]) => `(${q(id)}, ${x}, ${y})`).join(', ')
  + '\n) v(id, x, y) where p.id = v.id and (p.x, p.y) is distinct from (v.x::numeric, v.y::numeric);');
out.push('-- the ring that joins neighbouring branches follows the new order');
out.push('update public.perks p set links = v.links::text[] from (values\n'
  + relink.map(([id, l]) => `(${q(id)}, '{${l.join(',')}}')`).join(', ')
  + '\n) v(id, links) where p.id = v.id and p.links is distinct from v.links::text[];');

out.push('\n-- masteries');
const mRows = [];
const mSeen = new Set();
const mSort = {};
for (const s of NEW) for (const [name, eff] of s.masteries) {
  const id = slug(name);
  if (mSeen.has(id) || oldMastIds.has(id)) dups.push(`mastery ${id}`);
  mSeen.add(id);
  mSort[s.cls] = (mSort[s.cls] ?? 20) + 1;
  mRows.push(`(${q(`m_${id}`)}, ${q(s.cls)}, ${q(s.id)}, ${q(name)}, null, '${JSON.stringify(eff)}', ${mSort[s.cls]})`);
}
out.push('insert into public.masteries (id, class, subclass, name, flavor, effects, sort) values');
out.push(mRows.join(',\n') + '\non conflict (id) do nothing;');
if (dups.length) throw new Error(`duplicate names: ${dups.join(', ')}`);
console.log(out.join('\n'));
console.error(`${NEW.length} specializations, ${skillRows.length} skills, ${newPerks.length} new nodes, ${place.length} places, ${relink.length} relinks, ${mRows.length} masteries`);
