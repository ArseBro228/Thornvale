// v0.17.2: generates the data half of supabase/migrations/0118_new_classes.sql: the Necromancer, the Druid and the Bard.
// Usage: node scripts/classes3.mjs /tmp/c3 > /tmp/c3/data.sql
//   /tmp/c3/perks.json     = select json_agg(row_to_json(p) order by sort) from perks p where class = 'monk'   (tree geometry to copy)
//   /tmp/c3/subs.json      = select json_agg(json_build_object('id', id, 'role', role, 'sort', sort) order by sort) from subclasses where class = 'monk'
//   /tmp/c3/skillnames.txt, skillids.txt, perkids.txt, perknames.txt, mast.txt, mastids.txt = existing names / ids (to refuse duplicates)
//
// Each class: 7 class skills (levels 1-38), two subclasses with 4 skills each (10-19), 5 specializations per subclass with
// 8 skills each (20-40), a 131-node tree laid out like the Monk's wheel, 4 class masteries + 2 per specialization.
// Skill descriptions are a line of flavour plus a plain summary built from the numbers, so the two never disagree.
// Every number here is a first guess to tune.
import { readFileSync } from 'node:fs';

const dir = process.argv[2] ?? '/tmp/c3';
const read = (f) => readFileSync(`${dir}/${f}`, 'utf8');
const lines = (f) => read(f).split('\n').map((s) => s.trim()).filter(Boolean);
const MONK = JSON.parse(read('perks.json'));
const MONK_SUBS = JSON.parse(read('subs.json'));
const oldSkillIds = new Set(lines('skillids.txt'));
const oldSkillNames = new Set(lines('skillnames.txt').map((s) => s.toLowerCase()));
const oldPerkIds = new Set(lines('perkids.txt'));
const oldMastIds = new Set(lines('mastids.txt'));
const oldSubIds = new Set(lines('subids.txt'));
const oldMastNames = new Set(lines('mast.txt').map((s) => s.toLowerCase()));

const slug = (s) => s.toLowerCase().replace(/'/g, '').replace(/[^a-z]+/g, '_').replace(/^_|_$/g, '');
const q = (s) => (s === null || s === undefined ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
const pc = (v) => `${Math.round(v * 100)}%`;
const P = 'physical', M = 'magic', S = 'support';
const skillCost = (lvl) => (lvl <= 1 ? 0 : Math.round(15 * Math.pow(lvl, 1.6)));
// level, mana, cooldown, tome
const CLASS_SLOTS = [[1, 12, 4, false], [5, 15, 5, false], [10, 25, 6, false], [15, 30, 5, false], [22, 35, 6, false], [30, 55, 8, true], [38, 70, 9, true]];
const ROLE_SLOTS = [[10, 20, 6, false], [13, 20, 5, false], [16, 24, 6, false], [19, 26, 8, false]];
const SPEC_SLOTS = [[20, 15, 4, false], [22, 25, 5, false], [24, 25, 5, false], [27, 40, 7, true], [30, 40, 6, false], [33, 45, 7, false], [36, 55, 8, true], [40, 70, 9, true]];

// Standard per-rank values for tree nodes: [minor, notable, capstone, apex]
const STD = {
  atk_pct: [0.03, 0.05, 0.12, 0.15], spell_pct: [0.035, 0.06, 0.15, 0.18], skill_pct: [0.035, 0.05, 0.15, 0.2], hp_pct: [0.035, 0.05, 0.2, 0.2],
  def_pct: [0.035, 0.05, 0.14, 0.15], crit: [0.012, 0.02, 0.06, 0.06], crit_dmg: [0.1, 0.12, 0.35, 0.4], dodge: [0.01, 0.015, 0.06, 0.07],
  double_strike: [0.035, 0.04, 0.12, 0.12], lifesteal: [0.02, 0.03, 0.05, 0.05], pet: [0.05, 0.08, 0.3, 0.3], weaken: [0.03, 0.04, 0.12, 0.15],
  heal_power: [0.04, 0.06, 0.2, 0.25], res_all: [0.025, 0.04, 0.12, 0.12], tenacity: [0.03, 0.03, 0.1, 0.1], regen: [0.002, 0.002, 0.006, 0.006],
  mregen: [0.003, 0.003, 0.01, 0.01], boss_pct: [0.05, 0.08, 0.25, 0.25], pen: [0.012, 0.015, 0.08, 0.1], spen: [0.012, 0.015, 0.08, 0.1],
  block: [0.01, 0.015, 0.05, 0.05], acc: [0.015, 0.02, 0.06, 0.06], first_strike: [0.15, 0.2, 0.6, 0.6], thorns: [0.1, 0.12, 0.35, 0.35],
  gold_pct: [0.05, 0.08, 0.2, 0.2], loot_pct: [0.06, 0.08, 0.2, 0.2], xp_pct: [0.04, 0.05, 0.15, 0.15], hunt_speed: [0.03, 0.04, 0.1, 0.1],
};
const EFFECTS = new Set(Object.keys(STD));

const FORM = { bear: 'Bear form', wolf: 'Wolf form', tree: 'Tree form', human: 'your own shape' };
const PULSE = (p) => {
  const o = [];
  if (p.atk) o.push(`your party hits ${pc(p.atk)} harder`);
  if (p.crit) o.push(`+${pc(p.crit)} critical hit chance for your party`);
  if (p.ward) o.push(`+${pc(p.ward)} to every resistance for your party`);
  if (p.heal) o.push(`your party heals ${pc(p.heal)}`);
  if (p.mana) o.push(`your party recovers ${pc(p.mana)} mana`);
  if (p.shield) o.push(`your party gains a ${pc(p.shield)} shield`);
  if (p.dmg) o.push(`the foe takes ${pc(p.dmg)} of your attack as ${p.dt ?? 'arcane'}`);
  if (p.weak) o.push(`the foe hits ${pc(p.weak)} softer`);
  if (p.charm) o.push(`a ${pc(p.charm)} chance the foe is charmed and misses`);
  return o.join(', ');
};
function describe(flavor, kind, dt, f) {
  const o = [];
  const fx = f.fx ?? {};
  if (fx.hp_cost) o.push(`Costs ${pc(fx.hp_cost)} of your health as well as mana.`);
  if (fx.form) o.push(fx.form === 'human' ? 'Return to your own shape.' : `Shift into ${FORM[fx.form]}.`);
  if (f.mult) {
    const of = dt === 'physical' ? '' : ` ${dt}`;
    o.push(f.hits > 1 ? `${f.hits} hits of ${pc(f.mult)}${of}.` : `${pc(f.mult)}${of} damage.`);
    if (f.exec) o.push(`${f.emult}x on a foe under ${pc(f.exec)} HP.`);
  }
  if (fx.detonate) o.push(`+${pc(fx.detonate)} if you have raised dead; they are torn apart by it.`);
  if (fx.finale) o.push('Finale: ends your song, +30% per Crescendo.' + (typeof fx.finale === 'object' ? ` It also leaves: ${PULSE(fx.finale)}.` : ''));
  if (f.crit) o.push('Always a critical hit.');
  if (f.stun) o.push('The foe misses its next attack.');
  if (f.weak) o.push(`The foe hits ${pc(f.weak)} softer for ${f.wturns} turns.`);
  if (f.dot && f.summon) o.push(`${f.summon} fights for you: ${pc(f.dot)} of your spell attack every turn for ${f.dturns} turns.`);
  else if (f.dot) o.push(`Then ${pc(f.dot)} more every turn for ${f.dturns} turns.`);
  if (fx.blight) o.push(`Adds a stack of Blight (${pc(fx.blight)} of your spell attack per stack every turn, up to 6).`);
  if (f.drain) o.push(`You drain ${pc(f.drain)} of the damage as HP.`);
  if (f.guard) o.push('You defend this turn.');
  const who = f.party ? 'You and your party' : 'You';
  if (f.heal) o.push(`${who} heal ${pc(f.heal)} of max HP.`);
  if (f.shield) o.push(`${who} gain a shield of ${pc(f.shield)} of max HP.`);
  if (f.mana) o.push(`${who} recover ${pc(f.mana)} of mana.`);
  if (fx.hot) o.push(`Regrowth: ${f.party ? 'you and your party heal' : 'heal'} ${pc(fx.hot[0])} at the end of each turn for ${fx.hot[1]} turns.`);
  if (f.buff) {
    const [k, add, t] = f.buff;
    o.push(`${who} ${k === 'atk' ? `hit ${pc(add)} harder` : k === 'crit' ? `get +${pc(add)} critical hit chance` : `get +${pc(add)} to every resistance`} for ${t} turns.`);
  }
  if (fx.song) o.push(`Song: plays every turn until you start another or end it with a Finale; each turn ${PULSE(fx.song)}, 20% stronger per Crescendo (max 5).`);
  return `${flavor} ${o.join(' ')}`.trim();
}

// ===========================================================================
// THE CLASSES
// skills: [name, kind, dmg_type, flavour, fields]
// tree: 10 x [name, effect] (stem, stem, fork, fork, notable, notable, CAPSTONE lv20, wing, wing, APEX lv35)
// ===========================================================================
const CLASSES = [
  // ------------------------------------------------------------------------- NECROMANCER
  { id: 'necromancer', p: 'nc', name: 'Necromancer',
    root: ['Grave Breath', 'spell_pct', 0.01],
    roles: [
      { id: 'bonelord', name: 'Bonelord', role: 'Summoner',
        blurb: 'Master of the raised dead. Up to three undead fight for you at once, and Souls from fallen foes feed them.',
        effects: { pet: 0.15, hp_pct: 0.05, dmg_pct: -0.05 },
        drills: [['Command of the Dead', 'Bonelord only. Your raised dead hit harder.', 'skill_dmg', 0.03]],
        skills: [
          ['Bone Ward', S, 'shadow', 'Splinters of bone close around you.', { shield: 0.3, buff: ['ward', 0.1, 3] }],
          ['Raise Bone Archer', S, 'shadow', 'A skeleton with a bow climbs out of the dirt.', { dot: 0.5, dturns: 5, summon: 'Bone Archer' }],
          ['Soul Rend', M, 'shadow', 'Tear a strip off its soul.', { mult: 1.8, drain: 0.2 }],
          ['Raise Grave Knight', S, 'shadow', 'An old knight in rusted mail answers your call.', { dot: 0.7, dturns: 5, shield: 0.1, summon: 'Grave Knight' }],
        ] },
      { id: 'plaguebringer', name: 'Plaguebringer', role: 'Affliction',
        blurb: 'Spreader of blight and sickness. Stacking Blight rots the foe a little more every turn; blood magic pays for power with your own life.',
        effects: { dmg_pct: 0.08, spen: 0.05, hp_pct: -0.05 },
        drills: [['Contagion', 'Plaguebringer only. Every cooldown is shorter.', 'cdr', 0.02]],
        skills: [
          ['Plague Touch', M, 'poison', 'A fingertip of rot.', { mult: 1.2, fx: { blight: 0.12 } }],
          ['Open the Vein', S, 'shadow', 'Open a vein and let the power in.', { buff: ['atk', 0.2, 3], mana: 0.2, fx: { hp_cost: 0.12 } }],
          ['Miasma', M, 'poison', 'A green fog that clings.', { mult: 1.0, weak: 0.25, wturns: 3, fx: { blight: 0.1 } }],
          ['Rot Burst', M, 'poison', 'Everything soft inside it gives way.', { mult: 1.6, exec: 0.35, emult: 3.0, fx: { blight: 0.1 } }],
        ] },
    ],
    classSkills: [
      ['Grave Bolt', M, 'shadow', 'A bolt of cold grave-light.', { mult: 1.6 }],
      ['Raise Dead', S, 'shadow', 'A corpse sits up and goes to work.', { dot: 0.45, dturns: 5, summon: 'Risen Corpse' }],
      ['Blood Pact', S, 'shadow', 'Pay in blood, be paid in power.', { mana: 0.35, fx: { hp_cost: 0.1 } }],
      ['Withering Touch', M, 'shadow', 'Its strength drains out through your hand.', { mult: 1.3, weak: 0.25, wturns: 2, fx: { blight: 0.1 } }],
      ['Corpse Explosion', M, 'shadow', 'Your own dead, used one last time.', { mult: 2.2, fx: { detonate: 0.6 } }],
      ['Bone Prison', M, 'shadow', 'Ribs burst from the ground around it.', { mult: 1.4, stun: true, shield: 0.2 }],
      ["Death's Embrace", M, 'shadow', 'Hold it close until it stops moving.', { mult: 3.0, drain: 0.5 }],
    ],
    general: [
      ['Marrow', [['Cold Blood', 'hp_pct'], ['Grave Skin', 'def_pct'], ['Bone Plates', 'res_all'], ['Deathly Pallor', 'tenacity'], ['Undying Flesh', 'hp_pct'], ['Tomb Walker', 'def_pct']]],
      ['Lore', [['Black Ink', 'spell_pct'], ['Forbidden Pages', 'spell_pct'], ['Cruel Insight', 'crit_dmg'], ['Quick Rites', 'crit'], ['Dread Scholar', 'spen'], ['Necronomicon', 'spell_pct']]],
      ['Spoils', [['Grave Robber', 'gold_pct'], ['Tomb Lore', 'xp_pct'], ['Burial Goods', 'loot_pct'], ['Night Roads', 'hunt_speed'], ['Crypt Keys', 'loot_pct'], ['Relic Hunter', 'boss_pct']]],
      ['Hunger', [['Leech', 'lifesteal'], ['Black Pulse', 'regen'], ['Soul Siphon', 'mregen'], ['Withering Aura', 'weaken'], ['Feast', 'lifesteal'], ['Eternal Hunger', 'mregen']]],
      ['Legion', [['Servant', 'pet'], ['Grave Call', 'pet'], ['Ossuary', 'hp_pct'], ['Bone Mender', 'heal_power'], ['Death Marshal', 'pet'], ['Host of Graves', 'pet']]],
    ],
    masteries: [['Lord of Death', { spell_pct: 0.2, pet: 0.15 }], ['Phylactery', { hp_pct: 0.15, res_all: 0.1 }],
      ['Black Sacrament', { lifesteal: 0.08, spell_pct: 0.1, hp_pct: -0.1 }], ['Gravedigger', { gold_pct: 0.25, loot_pct: 0.25, xp_pct: 0.1 }]],
    specs: [
      // ----- Bonelord
      { id: 'gravelord', role: 'bonelord', name: 'Gravelord',
        desc: 'A small army of bones: more raised dead, raised faster, and orders that make every one of them hit harder.',
        skills: [
          ['Skeletal Hand', M, 'shadow', 'A hand of bone grabs from below.', { mult: 1.5 }],
          ['Raise Skeleton Warrior', S, 'shadow', 'Sword, shield, and no fear left.', { dot: 0.6, dturns: 5, summon: 'Skeleton Warrior' }],
          ['Rally the Dead', S, 'shadow', 'Your dead stand straighter.', { buff: ['atk', 0.25, 3], shield: 0.15 }],
          ['Raise Bone Giant', S, 'shadow', 'Twenty skeletons, one shape.', { dot: 1.0, dturns: 5, summon: 'Bone Giant' }],
          ['Bone Volley', M, 'shadow', 'A storm of sharpened ribs.', { mult: 0.8, hits: 4 }],
          ['March of Bones', S, 'shadow', 'The dead march, and the ground shakes.', { dot: 0.8, dturns: 6, buff: ['atk', 0.15, 3], summon: 'Bone Phalanx' }],
          ['Grave Tide', M, 'shadow', 'Every grave nearby opens at once.', { mult: 2.6, stun: true, fx: { detonate: 0.4 } }],
          ['Army of the Damned', S, 'shadow', 'Your last order: everything.', { dot: 1.4, dturns: 6, heal: 0.15, summon: 'Damned Host' }],
        ],
        tree: [['Bone Dust', 'pet'], ['Grave Order', 'spell_pct'], ['Drill Sergeant', 'pet'], ['Thick Bones', 'hp_pct'], ['Marching Orders', 'pet'], ['Ossified', 'def_pct'],
          ['Gravelord', 'pet'], ['Shield Wall of Bone', 'res_all'], ['Cold Command', 'spell_pct'], ['Emperor of Bones', 'pet']],
        masteries: [['Skeleton King', { pet: 0.4, hp_pct: 0.05 }], ['Bone Legion', { pet: 0.2, spell_pct: 0.15 }]] },
      { id: 'lichborn', role: 'bonelord', name: 'Lichborn',
        desc: 'Half way to a lich already: frost and shadow spells, a phylactery that keeps you alive, and a cold that slows everything near you.',
        skills: [
          ['Frost Bolt of the Lich', M, 'frost', 'A bolt from a hand that is no longer warm.', { mult: 1.6 }],
          ['Phylactery Ward', S, 'shadow', 'Part of you is kept somewhere safe.', { shield: 0.35, heal: 0.1 }],
          ['Deathchill', M, 'frost', 'Cold that settles into the joints.', { mult: 1.5, weak: 0.3, wturns: 3 }],
          ['Raise Frost Wraith', S, 'frost', 'A wraith of rime and hate.', { dot: 0.8, dturns: 5, summon: 'Frost Wraith' }],
          ['Lich Touch', M, 'shadow', 'A touch that takes the warmth out of it.', { mult: 2.4, drain: 0.3 }],
          ['Glacial Tomb', M, 'frost', 'It freezes where it stands.', { mult: 2.0, stun: true }],
          ['Undeath', S, 'shadow', 'Death is a door you have learned to hold shut.', { heal: 0.3, shield: 0.3, buff: ['ward', 0.2, 3] }],
          ['Remorseless Winter', M, 'frost', 'Winter, all of it, at once.', { mult: 1.6, hits: 3, weak: 0.25, wturns: 2 }],
        ],
        tree: [['Cold Heart', 'spell_pct'], ['Frost Rime', 'res_all'], ['Dead Nerves', 'tenacity'], ['Winter Lore', 'spen'], ['Phylactery', 'hp_pct'], ['Lich Lore', 'spell_pct'],
          ['Lichborn', 'res_all'], ['Hoarfrost', 'weaken'], ['Grave Patience', 'mregen'], ['Eternal Lich', 'spell_pct']],
        masteries: [['Frozen Throne', { spell_pct: 0.2, res_all: 0.08 }], ['Deathless', { hp_pct: 0.2, tenacity: 0.1 }]] },
      { id: 'fleshweaver', role: 'bonelord', name: 'Fleshweaver',
        desc: 'Stitched horrors: big, slow abominations that soak blows for you, and corpses that burst when you are done with them.',
        skills: [
          ['Flesh Hook', M, 'shadow', 'A hook of sinew, thrown and pulled.', { mult: 1.4, weak: 0.15, wturns: 2 }],
          ['Stitch Abomination', S, 'shadow', 'Too many arms, and all of them angry.', { dot: 0.7, dturns: 6, shield: 0.2, summon: 'Abomination' }],
          ['Meat Shield', S, 'shadow', 'Something big stands in front of you.', { guard: true, shield: 0.4 }],
          ['Bile Burst', M, 'poison', 'Your creation splits, on purpose.', { mult: 2.4, fx: { detonate: 0.8 } }],
          ['Flesh Golem', S, 'shadow', 'A golem of meat and iron stitches.', { dot: 1.0, dturns: 6, summon: 'Flesh Golem' }],
          ['Sew Wounds', S, 'shadow', 'Needle and thread, quickly.', { heal: 0.3, shield: 0.15 }],
          ['Gore Storm', M, 'shadow', 'It rains, and it is not water.', { mult: 1.0, hits: 4, fx: { detonate: 0.5 } }],
          ['Masterpiece', S, 'shadow', 'Your finest work stands up.', { dot: 1.6, dturns: 6, shield: 0.3, summon: 'Colossus of Flesh' }],
        ],
        tree: [['Strong Stitches', 'pet'], ['Thick Hide', 'hp_pct'], ['Spare Parts', 'regen'], ['Bulk', 'def_pct'], ['Hulking Servants', 'pet'], ['Graft', 'hp_pct'],
          ['Fleshweaver', 'hp_pct'], ['Bile Sacs', 'spell_pct'], ['Butcher', 'lifesteal'], ['Great Work', 'pet']],
        masteries: [['Abominable', { hp_pct: 0.2, pet: 0.2 }], ['Butcher of the Vale', { spell_pct: 0.15, lifesteal: 0.05 }]] },
      { id: 'wraithbinder', role: 'bonelord', name: 'Wraithbinder',
        desc: 'Bound spirits: wraiths that drink the strength of the foe, wails that freeze it, and a body that half belongs to the other side.',
        skills: [
          ['Wail', M, 'shadow', 'A scream from somewhere else.', { mult: 1.3, weak: 0.2, wturns: 2 }],
          ['Bind Wraith', S, 'shadow', 'A wraith on a short chain.', { dot: 0.6, dturns: 5, summon: 'Bound Wraith' }],
          ['Spirit Leech', M, 'shadow', 'The wraiths drink, and so do you.', { mult: 1.8, drain: 0.4 }],
          ['Phase Out', S, 'shadow', 'Half of you steps out of the world.', { guard: true, heal: 0.15, shield: 0.25 }],
          ['Haunt', M, 'shadow', 'It will not sleep tonight.', { mult: 1.2, dot: 0.8, dturns: 4 }],
          ['Banshee', S, 'shadow', 'Her wail breaks hearts and shields.', { dot: 0.9, dturns: 5, weak: 0.2, wturns: 3, summon: 'Banshee' }],
          ['Soul Cage', M, 'shadow', 'Its soul, in your hand.', { mult: 2.6, stun: true, drain: 0.2 }],
          ['Night of Wraiths', M, 'shadow', 'Every chain breaks at once.', { mult: 0.9, hits: 6, drain: 0.25 }],
        ],
        tree: [['Pale Hand', 'spell_pct'], ['Chains', 'pet'], ['Thin Veil', 'dodge'], ['Cold Whisper', 'weaken'], ['Spirit Thirst', 'lifesteal'], ['Wraith Lord', 'pet'],
          ['Wraithbinder', 'weaken'], ['Ghost Step', 'dodge'], ['Hollow Voice', 'spen'], ['Lord of Wails', 'spell_pct']],
        masteries: [['Wraithlord', { pet: 0.25, weaken: 0.1 }], ['Between Worlds', { dodge: 0.06, lifesteal: 0.06 }]] },
      { id: 'deathknight', role: 'bonelord', name: 'Deathknight',
        desc: 'Scythe in hand, dead at your back: shadow-touched blows at close range that feed on what they cut.',
        skills: [
          ['Reaping Cut', P, 'shadow', 'The scythe, wide and low.', { mult: 1.5, drain: 0.15 }],
          ['Death Grip', P, 'shadow', 'Pulled onto the blade.', { mult: 1.3, stun: true }],
          ['Unholy Armor', S, 'shadow', 'Black plate, colder than iron.', { shield: 0.35, buff: ['atk', 0.15, 3] }],
          ['Raise Death Steed', S, 'shadow', 'A dead horse that does not tire.', { dot: 0.7, dturns: 5, summon: 'Death Steed' }],
          ['Obliterate', P, 'shadow', 'Two cuts, both meant to finish it.', { mult: 1.6, hits: 2, drain: 0.2 }],
          ['Death Strike', P, 'shadow', 'Heal from the wound you open.', { mult: 2.4, drain: 0.45 }],
          ['Army at the Gate', S, 'shadow', 'Your dead ride with you.', { dot: 1.0, dturns: 5, buff: ['atk', 0.2, 3], summon: 'Dead Riders' }],
          ['Final Harvest', P, 'shadow', 'Six times your power on a foe under 35% HP.', { mult: 3.0, exec: 0.35, emult: 6.0, drain: 0.3 }],
        ],
        tree: [['Scythe Drill', 'skill_pct'], ['Black Plate', 'def_pct'], ['Cold Edge', 'crit'], ['Leeching Blade', 'lifesteal'], ['Rider of the Dead', 'pet'], ['Grim Resolve', 'tenacity'],
          ['Deathknight', 'lifesteal'], ['Iron Will', 'hp_pct'], ['Wide Reap', 'double_strike'], ['Herald of Death', 'skill_pct']],
        masteries: [['Unholy Champion', { skill_pct: 0.2, lifesteal: 0.05 }], ['Black Knight', { def_pct: 0.2, hp_pct: 0.1 }]] },
      // ----- Plaguebringer
      { id: 'pestilent', role: 'plaguebringer', name: 'Pestilent',
        desc: 'Pure plague: every spell adds Blight, and a foe with six stacks is already dead, it just has not noticed.',
        skills: [
          ['Infect', M, 'poison', 'A cough in its direction.', { mult: 1.1, fx: { blight: 0.12 } }],
          ['Pox', M, 'poison', 'Boils, then fever.', { mult: 1.0, dot: 0.5, dturns: 3, fx: { blight: 0.12 } }],
          ['Fever Dream', M, 'poison', 'It burns from the inside.', { mult: 1.4, weak: 0.25, wturns: 3, fx: { blight: 0.12 } }],
          ['Epidemic', M, 'poison', 'Everything it touches catches it too.', { mult: 0.7, hits: 4, fx: { blight: 0.15 } }],
          ['Quarantine', S, 'poison', 'Keep your distance from your own work.', { shield: 0.3, heal: 0.1 }],
          ['Black Death', M, 'poison', 'The worst kind.', { mult: 2.2, dot: 0.8, dturns: 4, fx: { blight: 0.15 } }],
          ['Plague Lord', S, 'poison', 'The sickness answers to you.', { buff: ['atk', 0.3, 4], heal: 0.15 }],
          ['End of All Things', M, 'poison', 'Eight times your power on a foe under 30% HP.', { mult: 2.8, exec: 0.3, emult: 8.0, fx: { blight: 0.15 } }],
        ],
        tree: [['Rot', 'spell_pct'], ['Fever', 'weaken'], ['Spores', 'spen'], ['Carrier', 'hp_pct'], ['Virulence', 'spell_pct'], ['Immunity', 'res_all'],
          ['Pestilent', 'spen'], ['Sick Air', 'weaken'], ['Patient Rot', 'mregen'], ['Plague Incarnate', 'spell_pct']],
        masteries: [['Patient Zero', { spell_pct: 0.25, spen: 0.04 }], ['Contagion', { weaken: 0.12, res_all: 0.08 }]] },
      { id: 'sanguinist', role: 'plaguebringer', name: 'Sanguinist',
        desc: 'Blood magic: spells paid for in your own health that hit far harder than mana could buy, and drain it all back.',
        skills: [
          ['Blood Bolt', M, 'shadow', 'A bolt of your own blood, sharpened.', { mult: 2.0, fx: { hp_cost: 0.05 } }],
          ['Hemorrhage', M, 'shadow', 'Every vein it has opens.', { mult: 1.2, dot: 0.7, dturns: 3, drain: 0.2 }],
          ['Crimson Pact', S, 'shadow', 'Blood for strength, at a good rate.', { buff: ['atk', 0.3, 3], mana: 0.25, fx: { hp_cost: 0.1 } }],
          ['Blood Boil', M, 'fire', 'Its blood boils in its veins.', { mult: 2.8, fx: { hp_cost: 0.08 } }],
          ['Transfuse', M, 'shadow', 'Take it back with interest.', { mult: 1.8, drain: 0.6 }],
          ['Exsanguinate', M, 'shadow', 'Drain it dry.', { mult: 1.0, hits: 4, drain: 0.35 }],
          ['Blood Moon', S, 'shadow', 'The moon is red tonight, and so are you.', { heal: 0.25, buff: ['crit', 0.25, 3] }],
          ['Heartburst', M, 'shadow', 'Pay half of what you have. It pays the rest.', { mult: 5.0, drain: 0.3, fx: { hp_cost: 0.15 } }],
        ],
        tree: [['Thin Blood', 'spell_pct'], ['Strong Heart', 'hp_pct'], ['Blood Price', 'lifesteal'], ['Red Rage', 'crit'], ['Sanguine', 'lifesteal'], ['Iron Veins', 'hp_pct'],
          ['Sanguinist', 'lifesteal'], ['Clotting', 'regen'], ['Blood Frenzy', 'crit_dmg'], ['Crimson Lord', 'spell_pct']],
        masteries: [['Bloodbound', { lifesteal: 0.08, hp_pct: 0.1 }], ['Red Tithe', { spell_pct: 0.2, crit_dmg: 0.2, hp_pct: -0.1 }]] },
      { id: 'rotcaller', role: 'plaguebringer', name: 'Rotcaller',
        desc: 'Swarms and rot: flies, rats and worse that chew while Blight spreads. The bodies they leave make more of them.',
        skills: [
          ['Fly Swarm', S, 'poison', 'A black cloud, buzzing.', { dot: 0.45, dturns: 4, summon: 'Fly Swarm', fx: { blight: 0.08 } }],
          ['Rot Bite', M, 'poison', 'Teeth from the dark.', { mult: 1.5, fx: { blight: 0.1 } }],
          ['Plague Rats', S, 'poison', 'Hundreds of them.', { dot: 0.6, dturns: 5, summon: 'Plague Rats', fx: { blight: 0.08 } }],
          ['Carrion Feast', M, 'poison', 'The swarm feeds, and so do you.', { mult: 1.6, drain: 0.3, fx: { detonate: 0.5 } }],
          ['Maggot Mass', S, 'poison', 'Something wriggles under your skin and closes the wound.', { heal: 0.25, shield: 0.15 }],
          ['Locust Cloud', M, 'poison', 'Day turns to night.', { mult: 0.7, hits: 5, fx: { blight: 0.12 } }],
          ['Rot Colossus', S, 'poison', 'The swarm takes one great shape.', { dot: 1.2, dturns: 6, summon: 'Rot Colossus', fx: { blight: 0.1 } }],
          ['Devour', M, 'poison', 'Nothing left but bones.', { mult: 3.2, drain: 0.3, fx: { detonate: 0.6 } }],
        ],
        tree: [['Buzzing', 'pet'], ['Rot Lore', 'spell_pct'], ['Breeding', 'pet'], ['Filth', 'weaken'], ['Swarm Mind', 'pet'], ['Carrion Taste', 'lifesteal'],
          ['Rotcaller', 'pet'], ['Bloated Hide', 'hp_pct'], ['Spoiled Ground', 'spen'], ['Lord of Flies', 'pet']],
        masteries: [['Swarm Lord', { pet: 0.3, spell_pct: 0.05 }], ['Carrion King', { lifesteal: 0.06, hp_pct: 0.1 }]] },
      { id: 'hexdoctor', role: 'plaguebringer', name: 'Hexdoctor',
        desc: 'Curses and fetishes: weaken it, sicken it, stop it in its tracks, and then call in the debt.',
        skills: [
          ['Pin Curse', M, 'shadow', 'A pin through a little doll.', { mult: 1.3, weak: 0.2, wturns: 2 }],
          ['Hex of Brittle Bones', M, 'shadow', 'Its bones go soft.', { mult: 1.0, weak: 0.35, wturns: 3, fx: { blight: 0.1 } }],
          ['Juju Ward', S, 'shadow', 'Feathers, teeth and good luck.', { shield: 0.3, buff: ['ward', 0.15, 3] }],
          ['Paralysing Hex', M, 'shadow', 'It forgets how to move.', { mult: 1.6, stun: true, fx: { blight: 0.1 } }],
          ['Witch Doctor', S, 'shadow', 'Strange medicine, but it works.', { heal: 0.3, mana: 0.15 }],
          ['Call the Debt', M, 'shadow', 'Every curse comes due.', { mult: 2.0, exec: 0.4, emult: 4.0 }],
          ['Grand Hex', M, 'shadow', 'The worst curse you know.', { mult: 2.2, stun: true, weak: 0.35, wturns: 3 }],
          ['Death Sentence', M, 'shadow', 'Signed and sealed: seven times your power on a foe under 35% HP.', { mult: 3.2, exec: 0.35, emult: 7.0, fx: { blight: 0.12 } }],
        ],
        tree: [['Needles', 'weaken'], ['Charms', 'res_all'], ['Bad Luck', 'weaken'], ['Fetish', 'spell_pct'], ['Black Mark', 'crit_dmg'], ['Old Medicine', 'heal_power'],
          ['Hexdoctor', 'weaken'], ['Dolls', 'tenacity'], ['Bone Dice', 'crit'], ['Master of Curses', 'spell_pct']],
        masteries: [['Curse Weaver', { weaken: 0.15, spell_pct: 0.1 }], ['Lucky Bones', { crit: 0.05, crit_dmg: 0.25 }]] },
      { id: 'soulreaver', role: 'plaguebringer', name: 'Soulreaver',
        desc: 'The reaper: scythe sweeps that rot what they cut, and finishing blows that tear the soul out with the life.',
        skills: [
          ['Rotting Sweep', P, 'poison', 'A sweep of the scythe that leaves rot behind.', { mult: 1.4, fx: { blight: 0.1 } }],
          ['Soul Hook', P, 'shadow', 'The blade catches something that is not flesh.', { mult: 1.6, drain: 0.25 }],
          ['Reaper Stance', S, 'shadow', 'Stand like the end of things.', { buff: ['crit', 0.2, 3], shield: 0.2 }],
          ['Harvest', P, 'shadow', 'Three wide cuts.', { mult: 0.9, hits: 3, fx: { blight: 0.1 } }],
          ['Tear the Soul', P, 'shadow', 'Out it comes.', { mult: 2.2, weak: 0.3, wturns: 2, drain: 0.2 }],
          ['Grim Cleave', P, 'shadow', 'Heavy, final, unhurried.', { mult: 2.8 }],
          ['Reaper of Souls', P, 'shadow', 'Five times your power on a foe under 40% HP.', { mult: 2.2, exec: 0.4, emult: 5.0, drain: 0.3 }],
          ['Last Rites', P, 'shadow', 'Four cuts, and the fourth is the last one it feels.', { mult: 1.5, hits: 4, drain: 0.25, fx: { blight: 0.12 } }],
        ],
        tree: [['Long Handle', 'skill_pct'], ['Rotting Edge', 'crit'], ['Reaper', 'crit_dmg'], ['Soul Eater', 'lifesteal'], ['Grim Edge', 'skill_pct'], ['Dark Shroud', 'def_pct'],
          ['Soulreaver', 'crit_dmg'], ['Pale Rider', 'hp_pct'], ['Wide Swing', 'double_strike'], ['Angel of Death', 'skill_pct']],
        masteries: [['Grim Reaper', { crit_dmg: 0.3, skill_pct: 0.1 }], ['Soul Harvest', { lifesteal: 0.06, crit: 0.04 }]] },
    ] },
  // ------------------------------------------------------------------------- DRUID
  { id: 'druid', p: 'dr', name: 'Druid',
    root: ['First Root', 'hp_pct', 0.01],
    roles: [
      { id: 'wildshaper', name: 'Wildshaper', role: 'Shapeshifter',
        blurb: 'Fights in the shape of beasts. Bear form takes the blows, Wolf form tears and crits; spells pull you back into your own shape.',
        effects: { hp_pct: 0.08, dmg_pct: 0.06, mregen: -0.01 },
        drills: [['Second Skin', 'Wildshaper only. More skill damage.', 'skill_dmg', 0.03]],
        skills: [
          ['Feral Charge', P, 'physical', 'You land as a wolf.', { mult: 1.5, stun: true, fx: { form: 'wolf' } }],
          ['Ironhide', S, 'physical', 'Your hide thickens into a bear\'s.', { shield: 0.3, buff: ['ward', 0.15, 3], fx: { form: 'bear' } }],
          ['Deep Rend', P, 'physical', 'Claws, deep.', { mult: 1.2, dot: 0.5, dturns: 3 }],
          ['Primal Roar', S, 'physical', 'Every beast in the wood answers.', { weak: 0.3, wturns: 3, buff: ['atk', 0.15, 3] }],
        ] },
      { id: 'grovewarden', name: 'Grovewarden', role: 'Healer and control',
        blurb: 'Keeper of the grove. Tree form roots you and heals you every turn; healing over time, binding roots and thorns keep the party standing.',
        effects: { heal_pow: 0.25, hp_pct: 0.05, dmg_pct: -0.1 },
        drills: [['Deep Roots', 'Grovewarden only. Every cooldown is shorter.', 'cdr', 0.02]],
        skills: [
          ['Treant Form', S, 'physical', 'Bark closes over your skin.', { shield: 0.2, fx: { form: 'tree', hot: [0.04, 4] } }],
          ['Lifebloom', S, 'arcane', 'A flower opens over every wound.', { heal: 0.08, party: true, fx: { hot: [0.06, 4] } }],
          ['Thorn Barrier', S, 'physical', 'A hedge of thorns grows around your friends.', { shield: 0.25, party: true }],
          ['Strangling Vines', M, 'poison', 'Vines around its throat.', { mult: 1.2, stun: true, dot: 0.3, dturns: 3 }],
        ] },
    ],
    classSkills: [
      ['Thornlash', M, 'poison', 'A whip of living thorn.', { mult: 1.6 }],
      ['Bear Form', S, 'physical', 'You become the bear.', { shield: 0.2, fx: { form: 'bear' } }],
      ['Rejuvenation', S, 'arcane', 'Green light, slow and sure.', { heal: 0.08, fx: { hot: [0.06, 4] } }],
      ['Wolf Form', S, 'physical', 'You become the wolf.', { buff: ['crit', 0.15, 3], fx: { form: 'wolf' } }],
      ['Entangling Roots', M, 'poison', 'The ground holds it.', { mult: 1.3, stun: true, weak: 0.15, wturns: 2 }],
      ['Moonfire', M, 'arcane', 'Silver fire that keeps burning.', { mult: 2.2, dot: 0.6, dturns: 3 }],
      ['Wrath of the Wild', M, 'lightning', 'The sky takes your side.', { mult: 1.4, hits: 3 }],
    ],
    general: [
      ['Bark', [['Thick Bark', 'hp_pct'], ['Hardwood', 'def_pct'], ['Weathered', 'res_all'], ['Old Growth', 'tenacity'], ['Heartwood', 'hp_pct'], ['Ironbark', 'def_pct']]],
      ['Tooth', [['Sharp Teeth', 'skill_pct'], ['Hunting Instinct', 'crit'], ['Pack Sense', 'double_strike'], ['Torn Flesh', 'crit_dmg'], ['Apex Instinct', 'skill_pct'], ['Alpha', 'atk_pct']]],
      ['Forage', [['Foraging', 'loot_pct'], ['Wild Paths', 'hunt_speed'], ['Acorn Hoard', 'gold_pct'], ['Old Trails', 'xp_pct'], ['Bountiful', 'loot_pct'], ['Keeper of Secrets', 'boss_pct']]],
      ['Bloom', [['Green Fingers', 'heal_power'], ['Sap', 'regen'], ['Spring Rain', 'mregen'], ['Pollen', 'heal_power'], ['Wild Growth', 'hp_pct'], ['Evergreen', 'heal_power']]],
      ['Moon', [['Moonlight', 'spell_pct'], ['Starlit', 'spen'], ['Lunar Tide', 'spell_pct'], ['Night Eyes', 'dodge'], ['Full Moon', 'crit_dmg'], ['Balance of Seasons', 'spell_pct']]],
    ],
    masteries: [['Heart of the Forest', { hp_pct: 0.15, heal_power: 0.2 }], ['Shapeless', { skill_pct: 0.15, spell_pct: 0.15 }],
      ['Moonkin', { spell_pct: 0.25, def_pct: -0.1 }], ['Wanderer of the Wild', { hunt_speed: 0.1, loot_pct: 0.25, xp_pct: 0.1 }]],
    specs: [
      // ----- Wildshaper
      { id: 'ursine', role: 'wildshaper', name: 'Ursine',
        desc: 'The great bear: a body that blows bounce off, mauls that stagger, and a roar that makes everything nearby hit softer.',
        skills: [
          ['Bear Maul', P, 'physical', 'Both paws, all the weight.', { mult: 1.6, fx: { form: 'bear' } }],
          ['Thick Fur', S, 'physical', 'Fur like a winter coat of mail.', { guard: true, shield: 0.35, fx: { form: 'bear' } }],
          ['Swipe', P, 'physical', 'A swipe that knocks it sideways.', { mult: 1.4, stun: true }],
          ['Demoralizing Roar', P, 'physical', 'Nothing wants to fight a bear.', { mult: 1.2, weak: 0.35, wturns: 3 }],
          ['Frenzied Regeneration', S, 'physical', 'Wounds close as fast as they open.', { heal: 0.3, fx: { hot: [0.05, 3] } }],
          ['Crushing Hug', P, 'physical', 'Ribs crack.', { mult: 2.4, stun: true }],
          ['Mother Bear', S, 'physical', 'Nothing gets past you to them.', { guard: true, shield: 0.4, party: true }],
          ['Avalanche of Fur', P, 'physical', 'A ton of angry bear.', { mult: 2.0, hits: 2, weak: 0.3, wturns: 2 }],
        ],
        tree: [['Heavy Paws', 'skill_pct'], ['Winter Fat', 'hp_pct'], ['Thick Fur', 'def_pct'], ['Grizzled', 'tenacity'], ['Ursine Might', 'hp_pct'], ['Scarred Hide', 'def_pct'],
          ['Ursine', 'hp_pct'], ['Hibernation', 'regen'], ['Roar', 'weaken'], ['Great Bear', 'def_pct']],
        masteries: [['Cave Bear', { hp_pct: 0.25, def_pct: 0.1 }], ['Ironfur', { def_pct: 0.2, res_all: 0.08 }]] },
      { id: 'packrunner', role: 'wildshaper', name: 'Packrunner',
        desc: 'The wolf: fast bites, bleeding wounds and a howl that brings the pack. Lots of crits, not much armor.',
        skills: [
          ['Snap', P, 'physical', 'Two quick bites.', { mult: 0.8, hits: 2, fx: { form: 'wolf' } }],
          ['Hock Bite', P, 'physical', 'Go for the back of the leg.', { mult: 1.3, weak: 0.25, wturns: 2 }],
          ['Call the Pack', S, 'physical', 'Grey shapes come out of the trees.', { dot: 0.6, dturns: 4, summon: 'Wolf Pack' }],
          ['Lunge', P, 'physical', 'Straight for the throat.', { mult: 2.2, crit: true }],
          ['Blood in the Water', S, 'physical', 'The pack smells it.', { buff: ['crit', 0.25, 3], heal: 0.1 }],
          ['Savage Rend', P, 'physical', 'Four bites that leave it bleeding.', { mult: 0.8, hits: 4, dot: 0.5, dturns: 3 }],
          ['Moon Howl', S, 'physical', 'The whole pack hunts with you.', { buff: ['atk', 0.3, 4], party: true }],
          ['Pack Kill', P, 'physical', 'Six times your power on a foe under 35% HP.', { mult: 2.6, exec: 0.35, emult: 6.0 }],
        ],
        tree: [['Quick Paws', 'double_strike'], ['Keen Nose', 'crit'], ['Bloodlust', 'crit_dmg'], ['Light Feet', 'dodge'], ['Pack Leader', 'skill_pct'], ['Hunger', 'lifesteal'],
          ['Packrunner', 'crit'], ['Long Run', 'hunt_speed'], ['Howl', 'pet'], ['Alpha Wolf', 'crit_dmg']],
        masteries: [['Leader of the Pack', { crit: 0.06, crit_dmg: 0.25 }], ['Swift Hunter', { double_strike: 0.1, dodge: 0.05 }]] },
      { id: 'thunderhoof', role: 'wildshaper', name: 'Thunderhoof',
        desc: 'The storm stag: charges that crack like thunder, antlers wreathed in lightning, and stuns that come one after another.',
        skills: [
          ['Antler Charge', P, 'lightning', 'Head down, straight in.', { mult: 1.5, fx: { form: 'wolf' } }],
          ['Thunder Stomp', P, 'lightning', 'The ground jumps.', { mult: 1.4, stun: true }],
          ['Static Coat', S, 'lightning', 'Your fur crackles.', { shield: 0.25, buff: ['atk', 0.15, 3] }],
          ['Storm Gallop', P, 'lightning', 'Three passes, each one a thunderclap.', { mult: 0.9, hits: 3 }],
          ['Rolling Lightning', M, 'lightning', 'A ball of light that rolls into it.', { mult: 2.4 }],
          ['Stag\'s Thunderclap', P, 'lightning', 'Deafening.', { mult: 2.0, stun: true, weak: 0.2, wturns: 2 }],
          ['Stormborn', S, 'lightning', 'The storm is in your blood.', { heal: 0.2, buff: ['crit', 0.25, 4] }],
          ['Skybreaker', P, 'lightning', 'The sky splits, and you come down with it.', { mult: 4.0, stun: true }],
        ],
        tree: [['Charged', 'skill_pct'], ['Sure Hooves', 'tenacity'], ['Static', 'crit'], ['Thunder Lungs', 'hp_pct'], ['Storm Blood', 'skill_pct'], ['Grounded', 'res_all'],
          ['Thunderhoof', 'skill_pct'], ['Swift Hooves', 'first_strike'], ['Ozone', 'crit_dmg'], ['Living Storm', 'crit']],
        masteries: [['Stormstag', { skill_pct: 0.2, crit: 0.04 }], ['Lightning Rod', { res_all: 0.1, hp_pct: 0.1 }]] },
      { id: 'moonfang', role: 'wildshaper', name: 'Moonfang',
        desc: 'Bear and wolf in turn: shift often and each shape leaves you something for the next. Strongest under a full moon.',
        skills: [
          ['Moonbite', P, 'arcane', 'Teeth that shine silver.', { mult: 1.5, fx: { form: 'wolf' } }],
          ['Lunar Hide', S, 'arcane', 'Silver fur, hard as plate.', { shield: 0.3, heal: 0.1, fx: { form: 'bear' } }],
          ['Silver Claws', P, 'arcane', 'Three silver strokes.', { mult: 0.9, hits: 3 }],
          ['Eclipse', S, 'arcane', 'For a moment, both at once.', { buff: ['atk', 0.25, 3], shield: 0.2 }],
          ['Moonrage', P, 'arcane', 'The moon is full.', { mult: 2.4, drain: 0.25 }],
          ['Tidal Pull', P, 'arcane', 'It staggers like the tide.', { mult: 1.8, stun: true }],
          ['Full Moon', S, 'arcane', 'All of it, silver and wild.', { heal: 0.25, buff: ['crit', 0.3, 4] }],
          ['Lunar Frenzy', P, 'arcane', 'Six silver bites.', { mult: 0.8, hits: 6, drain: 0.2 }],
        ],
        tree: [['Silver', 'skill_pct'], ['Tides', 'regen'], ['Phases', 'double_strike'], ['Moon Hide', 'def_pct'], ['Lunacy', 'crit_dmg'], ['Moonlit Path', 'dodge'],
          ['Moonfang', 'skill_pct'], ['Night Hunter', 'crit'], ['Silver Blood', 'lifesteal'], ['Child of the Moon', 'skill_pct']],
        masteries: [['Werebeast', { skill_pct: 0.2, lifesteal: 0.04 }], ['Silver Moon', { crit: 0.05, def_pct: 0.1 }]] },
      { id: 'feralbond', role: 'wildshaper', name: 'Feralbond',
        desc: 'Beast friend: an animal companion fights beside you, and the two of you hunt as one, in skin or in fur.',
        skills: [
          ['Call Companion', S, 'physical', 'Your old friend comes out of the brush.', { dot: 0.6, dturns: 6, summon: 'Wild Companion' }],
          ['Coordinated Strike', P, 'physical', 'You and your friend, together.', { mult: 1.6 }],
          ['Mend Beast', S, 'physical', 'You tend to each other.', { heal: 0.2, fx: { hot: [0.04, 3] } }],
          ['Call the Boar', S, 'physical', 'A great boar, tusks first.', { dot: 0.8, dturns: 5, summon: 'Great Boar' }],
          ['Feral Leap', P, 'physical', 'Both of you, at once.', { mult: 2.2, stun: true, fx: { form: 'wolf' } }],
          ['Kinship', S, 'physical', 'The wild takes care of its own.', { buff: ['atk', 0.25, 4], shield: 0.2 }],
          ['Call the Great Elk', S, 'physical', 'Antlers like a tree.', { dot: 1.2, dturns: 6, summon: 'Great Elk' }],
          ['Wild Stampede', P, 'physical', 'Every animal in the wood, at a run.', { mult: 1.0, hits: 5, stun: true }],
        ],
        tree: [['Friend of Beasts', 'pet'], ['Shared Scent', 'skill_pct'], ['Loyal', 'pet'], ['Tough Hide', 'hp_pct'], ['Pack Bond', 'pet'], ['Wild Heart', 'regen'],
          ['Feralbond', 'pet'], ['Trail Sense', 'hunt_speed'], ['Fur and Feather', 'res_all'], ['Lord of Beasts', 'pet']],
        masteries: [['Beastmaster of the Wild', { pet: 0.35, hp_pct: 0.05 }], ['One Pack', { pet: 0.15, skill_pct: 0.15 }]] },
      // ----- Grovewarden
      { id: 'ancient', role: 'grovewarden', name: 'Ancient',
        desc: 'The walking tree: Tree form for good, thorny bark that hurts whatever hits it, and a body that heals itself every turn.',
        skills: [
          ['Barkskin', S, 'physical', 'Bark, thick as a shield.', { shield: 0.35, fx: { form: 'tree' } }],
          ['Branch Slam', P, 'physical', 'A branch the size of a beam.', { mult: 1.6 }],
          ['Root Grip', P, 'physical', 'Roots around its legs.', { mult: 1.2, stun: true }],
          ['Sap Flow', S, 'arcane', 'Sap rises and closes the wounds.', { heal: 0.15, fx: { hot: [0.06, 4] } }],
          ['Splinter Burst', P, 'physical', 'A shower of hard splinters.', { mult: 0.8, hits: 4, weak: 0.2, wturns: 2 }],
          ['Thousand Years', S, 'physical', 'You have seen worse than this.', { guard: true, shield: 0.4, buff: ['ward', 0.2, 3] }],
          ['Crushing Roots', P, 'physical', 'The roots squeeze.', { mult: 2.8, stun: true }],
          ['World Tree', S, 'arcane', 'For a moment you are the oldest tree in the world.', { heal: 0.35, shield: 0.35, party: true, fx: { hot: [0.05, 4] } }],
        ],
        tree: [['Rings', 'hp_pct'], ['Bark Plates', 'def_pct'], ['Thorny Bark', 'thorns'], ['Deep Roots', 'tenacity'], ['Ancient Bark', 'def_pct'], ['Slow Heal', 'regen'],
          ['Ancient', 'hp_pct'], ['Thorns', 'thorns'], ['Moss', 'res_all'], ['Eldest', 'def_pct']],
        masteries: [['Oaken Heart', { hp_pct: 0.2, thorns: 0.2 }], ['Petrified Wood', { def_pct: 0.25, res_all: 0.05 }]] },
      { id: 'bloomcaller', role: 'grovewarden', name: 'Bloomcaller',
        desc: 'The healer of the grove: healing over time on the whole party, flowers that shield, and a spring that brings anyone back.',
        skills: [
          ['Overgrowth', S, 'arcane', 'Green spreads over all of you.', { heal: 0.1, party: true, fx: { hot: [0.05, 4] } }],
          ['Pollen Burst', M, 'arcane', 'Golden dust that stings it.', { mult: 1.4, weak: 0.15, wturns: 2 }],
          ['Petal Shield', S, 'arcane', 'Petals harden around your friends.', { shield: 0.3, party: true }],
          ['Swiftmend', S, 'arcane', 'One great breath of spring.', { heal: 0.3, party: true }],
          ['Nectar', S, 'arcane', 'Sweet, and full of mana.', { mana: 0.25, heal: 0.1, party: true }],
          ['Tranquility', S, 'arcane', 'A long, still healing.', { heal: 0.2, party: true, fx: { hot: [0.08, 4] } }],
          ['Thorned Rose', M, 'poison', 'Beautiful, and it bites.', { mult: 2.4, dot: 0.6, dturns: 3 }],
          ['Eternal Spring', S, 'arcane', 'Winter ends.', { heal: 0.4, shield: 0.25, mana: 0.15, party: true }],
        ],
        tree: [['Sprout', 'heal_power'], ['Blossom', 'mregen'], ['Petals', 'heal_power'], ['Honey', 'regen'], ['Full Bloom', 'heal_power'], ['Garden Wall', 'res_all'],
          ['Bloomcaller', 'heal_power'], ['Seeds', 'hp_pct'], ['Rain', 'mregen'], ['Spring Eternal', 'heal_power']],
        masteries: [['Gardener', { heal_power: 0.4, mregen: 0.01 }], ['Rose Wall', { res_all: 0.1, hp_pct: 0.15 }]] },
      { id: 'thornweaver', role: 'grovewarden', name: 'Thornweaver',
        desc: 'Bramble and briar: roots that hold, thorns that bleed it slowly, and a wall of briars between it and you.',
        skills: [
          ['Bramble Lash', M, 'poison', 'Thorns tear and stay in.', { mult: 1.2, dot: 0.4, dturns: 3 }],
          ['Snaring Briars', M, 'poison', 'It is caught.', { mult: 1.2, stun: true }],
          ['Briar Wall', S, 'physical', 'A wall of thorns grows between you.', { guard: true, shield: 0.35 }],
          ['Thorn Volley', M, 'poison', 'Thorns, thrown like darts.', { mult: 0.8, hits: 4 }],
          ['Choking Vines', M, 'poison', 'Vines around its throat, tight.', { mult: 1.6, weak: 0.3, wturns: 3, dot: 0.5, dturns: 3 }],
          ['Thicket', S, 'physical', 'A thicket grows around you.', { shield: 0.3, buff: ['ward', 0.15, 3], party: true }],
          ['Iron Thorns', M, 'poison', 'Thorns as hard as nails.', { mult: 2.6, dot: 0.8, dturns: 3 }],
          ['Briar King', M, 'poison', 'The bramble swallows it.', { mult: 2.4, stun: true, dot: 1.0, dturns: 4 }],
        ],
        tree: [['Briars', 'spell_pct'], ['Thick Hedge', 'def_pct'], ['Barbs', 'thorns'], ['Snare', 'weaken'], ['Bramble', 'spell_pct'], ['Hedge Wall', 'hp_pct'],
          ['Thornweaver', 'weaken'], ['Long Thorns', 'spen'], ['Old Hedge', 'tenacity'], ['Briar Lord', 'spell_pct']],
        masteries: [['Bramble Crown', { spell_pct: 0.2, weaken: 0.06 }], ['Hedge Knight', { thorns: 0.25, def_pct: 0.1 }]] },
      { id: 'stormwarden', role: 'grovewarden', name: 'Stormwarden',
        desc: 'The weather itself: lightning, hail and wind called down from a clear sky. The grove\'s damage dealer.',
        skills: [
          ['Lightning Strike', M, 'lightning', 'Out of a clear sky.', { mult: 1.7 }],
          ['Hail', M, 'frost', 'Hailstones as big as eggs.', { mult: 0.8, hits: 3 }],
          ['Gale', M, 'lightning', 'The wind knocks it flat.', { mult: 1.4, stun: true }],
          ['Calm Before', S, 'arcane', 'The air goes still.', { mana: 0.35, shield: 0.2 }],
          ['Forked Sky', M, 'lightning', 'It jumps, and jumps again.', { mult: 0.9, hits: 4 }],
          ['Tornado', M, 'lightning', 'It is lifted and dropped.', { mult: 2.6, stun: true }],
          ['Still Eye', S, 'arcane', 'Quiet, in the middle of it all.', { heal: 0.2, buff: ['crit', 0.25, 4] }],
          ['Grove Tempest', M, 'lightning', 'The whole storm at once.', { mult: 2.0, hits: 3 }],
        ],
        tree: [['Charged Air', 'spell_pct'], ['Clear Sky', 'mregen'], ['Thunderhead', 'crit'], ['Lightning Rod', 'res_all'], ['Storm Lore', 'spell_pct'], ['High Winds', 'crit_dmg'],
          ['Stormwarden', 'spell_pct'], ['Weather Eye', 'spen'], ['Rain Shield', 'hp_pct'], ['Voice of Thunder', 'crit_dmg']],
        masteries: [['Tempest Lord', { spell_pct: 0.25, crit: 0.03 }], ['Weatherwise', { mregen: 0.02, spen: 0.06 }]] },
      { id: 'sporemother', role: 'grovewarden', name: 'Sporemother',
        desc: 'The fungal deep: mushroom servants, poison spores that weaken, and rot that heals you as it feeds on the foe.',
        skills: [
          ['Grey Spores', M, 'poison', 'A puff of grey spores.', { mult: 1.1, dot: 0.5, dturns: 3 }],
          ['Grow Shroomling', S, 'poison', 'A little mushroom man, with a spear.', { dot: 0.5, dturns: 5, summon: 'Shroomling' }],
          ['Mycelial Mend', S, 'arcane', 'The network under the soil closes your wounds.', { heal: 0.15, fx: { hot: [0.05, 4] } }],
          ['Sleep Spores', M, 'poison', 'It yawns.', { mult: 1.2, stun: true, weak: 0.2, wturns: 2 }],
          ['Fungal Drain', M, 'poison', 'Rot feeds you.', { mult: 1.8, drain: 0.35 }],
          ['Grow Toadstool Giant', S, 'poison', 'A mushroom taller than a house.', { dot: 0.9, dturns: 6, summon: 'Toadstool Giant' }],
          ['Puffball Storm', M, 'poison', 'Pop, pop, pop.', { mult: 0.8, hits: 5, dot: 0.4, dturns: 3 }],
          ['Mother of Mould', M, 'poison', 'Everything rots, and everything grows.', { mult: 2.4, dot: 1.0, dturns: 4, heal: 0.2, party: true }],
        ],
        tree: [['Spores', 'spell_pct'], ['Mycelium', 'pet'], ['Damp', 'regen'], ['Toxic', 'weaken'], ['Shroom Kin', 'pet'], ['Rot Feeder', 'lifesteal'],
          ['Sporemother', 'pet'], ['Deep Network', 'heal_power'], ['Mould', 'spen'], ['Queen of the Deep', 'spell_pct']],
        masteries: [['Fungal Host', { pet: 0.25, spell_pct: 0.1 }], ['Underground', { lifesteal: 0.05, heal_power: 0.2 }]] },
    ] },
  // ------------------------------------------------------------------------- BARD
  { id: 'bard', p: 'bd', name: 'Bard',
    root: ['First Note', 'crit', 0.005],
    roles: [
      { id: 'skald', name: 'Skald', role: 'Battle singer',
        blurb: 'War songs from the front line. Every basic hit adds Crescendo to your song; Finales cash it in for a huge blow.',
        effects: { hp_pct: 0.08, def_pct: 0.06, dmg_pct: 0.04 },
        drills: [['War Drums', 'Skald only. More skill damage.', 'skill_dmg', 0.03]],
        skills: [
          ['War Chant', S, 'physical', 'An old battle song.', { fx: { song: { atk: 0.05 } } }],
          ['Drumbeat', S, 'physical', 'A steady beat that steadies the line.', { fx: { song: { ward: 0.05, shield: 0.02 } } }],
          ['Crashing Chord', P, 'physical', 'The lute comes down on its head.', { mult: 1.8, stun: true }],
          ['Saga\'s End', P, 'arcane', 'The last verse of the saga.', { mult: 2.4, fx: { finale: true } }],
        ] },
      { id: 'trickster', name: 'Trickster', role: 'Control',
        blurb: 'Dissonance, charm and illusion. Your songs charm the foe so it misses; your tricks weaken, confuse and wear it down.',
        effects: { dodge: 0.06, dmg_pct: 0.04, hp_pct: -0.05 },
        drills: [['Sleight of Hand', 'Trickster only. Every cooldown is shorter.', 'cdr', 0.02]],
        skills: [
          ['Jeering Ditty', S, 'arcane', 'A rude little song about the foe.', { fx: { song: { weak: 0.08, charm: 0.04 } } }],
          ['Vicious Mockery', P, 'arcane', 'Words that cut.', { mult: 1.4, weak: 0.25, wturns: 2 }],
          ['Dazzle', P, 'arcane', 'A flash of light and colour.', { mult: 1.2, stun: true }],
          ['Curtain Call', P, 'arcane', 'Take a bow. It falls over.', { mult: 2.2, fx: { finale: { dmg: 0.4, dt: 'arcane', weak: 0.1 } } }],
        ] },
    ],
    classSkills: [
      ['Sharp Chord', P, 'arcane', 'One chord, struck hard.', { mult: 1.6 }],
      ['Ballad of Courage', S, 'physical', 'A song that makes everyone braver.', { fx: { song: { atk: 0.05 } } }],
      ['Discord', P, 'arcane', 'A note that sets its teeth on edge.', { mult: 1.3, weak: 0.2, wturns: 2 }],
      ['Song of Rest', S, 'arcane', 'A soft song between blows.', { heal: 0.05, fx: { song: { heal: 0.03 } } }],
      ['Grand Finale', P, 'arcane', 'The big ending.', { mult: 2.2, fx: { finale: true } }],
      ['Thunderous Chord', P, 'lightning', 'Loud enough to knock it over.', { mult: 1.6, stun: true }],
      ['Encore', P, 'arcane', 'One more time, with feeling.', { mult: 0.9, hits: 3, fx: { finale: { heal: 0.08 } } }],
    ],
    general: [
      ['Voice', [['Strong Lungs', 'hp_pct'], ['Stage Presence', 'def_pct'], ['Thick Skin', 'res_all'], ['Hecklers', 'tenacity'], ['Big Voice', 'hp_pct'], ['Iron Throat', 'def_pct']]],
      ['Tempo', [['Quick Fingers', 'double_strike'], ['Rhythm', 'skill_pct'], ['Sharp Ear', 'crit'], ['Tempo', 'double_strike'], ['Showstopper', 'crit_dmg'], ['Virtuoso', 'skill_pct']]],
      ['Tips', [['Passing Hat', 'gold_pct'], ['Tall Tales', 'xp_pct'], ['Fans', 'loot_pct'], ['Tour', 'hunt_speed'], ['Royal Patron', 'gold_pct'], ['Legend', 'boss_pct']]],
      ['Harmony', [['Soothing Voice', 'heal_power'], ['Breath Control', 'mregen'], ['Warm Up', 'regen'], ['Lullaby', 'weaken'], ['Chorus', 'heal_power'], ['Perfect Pitch', 'mregen']]],
      ['Footwork', [['Light Step', 'dodge'], ['Dance', 'dodge'], ['Stage Fighting', 'atk_pct'], ['Exit Stage Left', 'first_strike'], ['Swagger', 'acc'], ['Dancing Master', 'dodge']]],
    ],
    masteries: [['Headliner', { skill_pct: 0.2, crit: 0.04 }], ['Troubadour', { heal_power: 0.25, hp_pct: 0.1 }],
      ['Rockstar', { crit_dmg: 0.35, def_pct: -0.1 }], ['Wandering Minstrel', { gold_pct: 0.3, hunt_speed: 0.1, xp_pct: 0.1 }]],
    specs: [
      // ----- Skald
      { id: 'warchanter', role: 'skald', name: 'Warchanter',
        desc: 'War songs: the party hits harder every turn you sing, and you hit hardest of all.',
        skills: [
          ['Stomp and Shout', P, 'physical', 'Feet down, voice up.', { mult: 1.5 }],
          ['Song of Blades', S, 'physical', 'Steel rings in time with you.', { fx: { song: { atk: 0.07, crit: 0.02 } } }],
          ['Skald\'s Battle Cry', S, 'physical', 'A shout that carries.', { buff: ['atk', 0.2, 3], party: true }],
          ['Chorus of Steel', P, 'physical', 'Three blows in time with the chorus.', { mult: 0.9, hits: 3 }],
          ['Bloodsong', P, 'physical', 'Your song, and its blood.', { mult: 2.2, drain: 0.25 }],
          ['Anthem of Victory', S, 'physical', 'Everyone knows the words.', { fx: { song: { atk: 0.08, heal: 0.02 } } }],
          ['Last Verse', P, 'physical', 'The verse where the hero wins.', { mult: 2.8, fx: { finale: { atk: 0.15 } } }],
          ['Song of the Slain', P, 'physical', 'Seven times your power on a foe under 30% HP.', { mult: 2.6, exec: 0.3, emult: 7.0, fx: { finale: true } }],
        ],
        tree: [['Loud', 'skill_pct'], ['Broad Chest', 'hp_pct'], ['War Song', 'atk_pct'], ['Battle Rhythm', 'double_strike'], ['Warchant', 'skill_pct'], ['Shoulder to Shoulder', 'def_pct'],
          ['Warchanter', 'atk_pct'], ['Iron Lungs', 'tenacity'], ['Blood Song', 'lifesteal'], ['Voice of War', 'skill_pct']],
        masteries: [['Warsinger', { atk_pct: 0.15, skill_pct: 0.1 }], ['Iron Chorus', { hp_pct: 0.15, def_pct: 0.1 }]] },
      { id: 'battledrummer', role: 'skald', name: 'Battledrummer',
        desc: 'The drum: a beat that stuns, shakes and keeps the party in step. Fewer big hits, far more control.',
        skills: [
          ['Drum Strike', P, 'physical', 'Hit it like a drum.', { mult: 1.4, stun: true }],
          ['March Tempo', S, 'physical', 'Everyone in step.', { fx: { song: { crit: 0.04, shield: 0.02 } } }],
          ['Booming Beat', P, 'physical', 'A beat you feel in your chest.', { mult: 1.6, weak: 0.25, wturns: 2 }],
          ['Thunder Drums', P, 'lightning', 'Four beats, four thunderclaps.', { mult: 0.8, hits: 4 }],
          ['Steady Rhythm', S, 'physical', 'Breathe with the drum.', { heal: 0.15, shield: 0.2, party: true }],
          ['Shatter Beat', P, 'physical', 'The beat that breaks things.', { mult: 2.4, stun: true }],
          ['War Drums', S, 'physical', 'Drums of the old wars.', { fx: { song: { atk: 0.06, ward: 0.06 } } }],
          ['Drumroll', P, 'physical', 'Eight beats, then silence.', { mult: 0.7, hits: 8, fx: { finale: { shield: 0.15 } } }],
        ],
        tree: [['Heavy Sticks', 'skill_pct'], ['Steady Hands', 'acc'], ['Booming', 'weaken'], ['Thick Arms', 'hp_pct'], ['Drummer', 'skill_pct'], ['Cadence', 'double_strike'],
          ['Battledrummer', 'skill_pct'], ['Endurance', 'tenacity'], ['Big Drum', 'def_pct'], ['Heartbeat of War', 'crit_dmg']],
        masteries: [['Drum Major', { skill_pct: 0.2, acc: 0.05 }], ['Marching Line', { def_pct: 0.15, res_all: 0.06 }]] },
      { id: 'lorekeeper', role: 'skald', name: 'Lorekeeper',
        desc: 'The sagas: long songs that build to enormous Finales. Patient, and very hard to stop once the song is going.',
        skills: [
          ['Opening Verse', P, 'arcane', 'Every saga starts somewhere.', { mult: 1.5 }],
          ['Saga of Heroes', S, 'arcane', 'Old heroes walk beside you.', { fx: { song: { atk: 0.05, crit: 0.03, heal: 0.02 } } }],
          ['Story Time', S, 'arcane', 'A short tale, a short rest.', { heal: 0.2, mana: 0.15 }],
          ['Epic Climax', P, 'arcane', 'The best part.', { mult: 2.4, fx: { finale: { dmg: 0.3, dt: 'arcane' } } }],
          ['Legend Retold', S, 'arcane', 'The legend, told well.', { shield: 0.3, buff: ['crit', 0.2, 3], party: true }],
          ['Dragon\'s Tale', P, 'fire', 'The part with the dragon.', { mult: 2.6, dot: 0.6, dturns: 3 }],
          ['Long Saga', S, 'arcane', 'A song for a long night.', { fx: { song: { atk: 0.07, heal: 0.03, mana: 0.02 } } }],
          ['The End', P, 'arcane', 'And that was the end of it.', { mult: 3.6, fx: { finale: { heal: 0.15, atk: 0.1 } } }],
        ],
        tree: [['Old Tales', 'skill_pct'], ['Good Memory', 'mregen'], ['Storyteller', 'crit_dmg'], ['Ink', 'xp_pct'], ['Sagaman', 'skill_pct'], ['Tall Tale', 'heal_power'],
          ['Lorekeeper', 'crit_dmg'], ['Old Scrolls', 'res_all'], ['Long Breath', 'hp_pct'], ['Keeper of Legends', 'skill_pct']],
        masteries: [['Saga Singer', { crit_dmg: 0.3, skill_pct: 0.1 }], ['Living Memory', { heal_power: 0.2, mregen: 0.02 }]] },
      { id: 'bladesinger', role: 'skald', name: 'Bladesinger',
        desc: 'The dancing blade: the lute is also a weapon, and the song keeps your feet moving. Many quick hits, many dodges.',
        skills: [
          ['Singing Edge', P, 'physical', 'Two quick strokes.', { mult: 0.8, hits: 2 }],
          ['Dance of Blades', S, 'physical', 'Feet moving, blade moving.', { fx: { song: { crit: 0.05, atk: 0.03 } } }],
          ['Pirouette', P, 'physical', 'Spin, strike, spin away.', { mult: 1.4, shield: 0.15 }],
          ['Flourish', P, 'physical', 'Five cuts in a flourish.', { mult: 0.7, hits: 5 }],
          ['Graceful Step', S, 'physical', 'You are never where the blow lands.', { guard: true, heal: 0.15, buff: ['crit', 0.2, 3] }],
          ['Crescendo Cut', P, 'physical', 'Faster and faster.', { mult: 1.0, hits: 4, fx: { finale: true } }],
          ['Whirling Song', P, 'physical', 'Six cuts in a spinning song.', { mult: 0.7, hits: 6, drain: 0.2 }],
          ['Final Bow', P, 'physical', 'A bow, and one last cut.', { mult: 3.4, crit: true, fx: { finale: true } }],
        ],
        tree: [['Light Blade', 'double_strike'], ['Nimble', 'dodge'], ['Quick Cut', 'crit'], ['Spinning', 'double_strike'], ['Bladesong', 'skill_pct'], ['Grace', 'dodge'],
          ['Bladesinger', 'double_strike'], ['Showmanship', 'crit_dmg'], ['Footwork', 'dodge'], ['Dancing Death', 'crit_dmg']],
        masteries: [['Blade Dancer', { double_strike: 0.12, dodge: 0.04 }], ['Fencer\'s Song', { crit: 0.05, crit_dmg: 0.25 }]] },
      { id: 'hearthsinger', role: 'skald', name: 'Hearthsinger',
        desc: 'Songs of home: shields, healing and courage for the whole party. A support bard who can still swing a lute.',
        skills: [
          ['Hearth Song', S, 'arcane', 'A song from home.', { fx: { song: { heal: 0.04, shield: 0.02 } } }],
          ['Warm Chord', P, 'arcane', 'A warm chord that still stings.', { mult: 1.4, heal: 0.08, party: true }],
          ['Shield Song', S, 'arcane', 'A song that stands in front of you.', { shield: 0.3, party: true }],
          ['Lullaby of Home', S, 'arcane', 'Rest a moment.', { heal: 0.25, party: true }],
          ['Hymn of the Hearth', S, 'arcane', 'Fire, bread, and friends.', { fx: { song: { heal: 0.04, ward: 0.05, mana: 0.02 } } }],
          ['Homecoming', S, 'arcane', 'You will all get home.', { heal: 0.3, shield: 0.2, party: true }],
          ['Hearthfire', P, 'fire', 'The hearth answers.', { mult: 2.4, fx: { finale: { heal: 0.15, shield: 0.1 } } }],
          ['Song of the Long Road Home', S, 'arcane', 'Everyone sings along.', { heal: 0.35, shield: 0.3, mana: 0.15, party: true }],
        ],
        tree: [['Warm Voice', 'heal_power'], ['Hearth', 'hp_pct'], ['Kindness', 'heal_power'], ['Shelter', 'res_all'], ['Homely', 'heal_power'], ['Hearthstone', 'def_pct'],
          ['Hearthsinger', 'heal_power'], ['Bread and Salt', 'regen'], ['Long Evenings', 'mregen'], ['Heart of Home', 'hp_pct']],
        masteries: [['Hearthkeeper', { heal_power: 0.4, hp_pct: 0.05 }], ['Shelter of Song', { res_all: 0.1, def_pct: 0.15 }]] },
      // ----- Trickster
      { id: 'enchanter', role: 'trickster', name: 'Enchanter',
        desc: 'Charm: a voice it cannot refuse. Songs that make it forget to attack, and commands it is happy to obey.',
        skills: [
          ['Sweet Words', P, 'arcane', 'It almost likes you.', { mult: 1.2, weak: 0.2, wturns: 2 }],
          ['Siren Song', S, 'arcane', 'A song it cannot help listening to.', { fx: { song: { charm: 0.12 } } }],
          ['Beguile', P, 'arcane', 'It stops to listen.', { mult: 1.4, stun: true }],
          ['Enthral', P, 'arcane', 'It hangs on every note.', { mult: 1.8, weak: 0.3, wturns: 3 }],
          ['Fascinate', S, 'arcane', 'Look, over there.', { fx: { song: { charm: 0.15, weak: 0.05 } } }],
          ['Command', P, 'arcane', 'Kneel.', { mult: 2.4, stun: true }],
          ['Heartbreaker', P, 'arcane', 'It never stood a chance.', { mult: 2.6, drain: 0.3, fx: { finale: { weak: 0.15 } } }],
          ['Total Enchantment', P, 'arcane', 'It is yours now.', { mult: 3.0, stun: true, weak: 0.35, wturns: 3, fx: { finale: true } }],
        ],
        tree: [['Charm', 'weaken'], ['Pretty Voice', 'skill_pct'], ['Allure', 'weaken'], ['Smile', 'dodge'], ['Glamour', 'weaken'], ['Persuasion', 'skill_pct'],
          ['Enchanter', 'weaken'], ['Admirers', 'gold_pct'], ['Poise', 'tenacity'], ['Irresistible', 'skill_pct']],
        masteries: [['Charmer', { weaken: 0.15, dodge: 0.04 }], ['Silver Tongue', { skill_pct: 0.2, gold_pct: 0.15 }]] },
      { id: 'dissonant', role: 'trickster', name: 'Dissonant',
        desc: 'Wrong notes on purpose: sound that cuts, screeches that keep cutting, and a crescendo that shatters.',
        skills: [
          ['Screech', P, 'arcane', 'A note nobody wanted.', { mult: 1.3, dot: 0.4, dturns: 3 }],
          ['Cacophony', S, 'arcane', 'Every note wrong, all at once.', { fx: { song: { dmg: 0.25, dt: 'arcane' } } }],
          ['Shatter Note', P, 'arcane', 'High enough to crack stone.', { mult: 2.2 }],
          ['Grating Strings', P, 'arcane', 'Four ugly chords.', { mult: 0.8, hits: 4, weak: 0.15, wturns: 2 }],
          ['Feedback', P, 'lightning', 'It rings, and keeps ringing.', { mult: 1.6, dot: 0.7, dturns: 3 }],
          ['Sonic Boom', P, 'arcane', 'Loud enough to stop it in its tracks.', { mult: 2.4, stun: true }],
          ['Wall of Noise', S, 'arcane', 'Nothing gets through the noise.', { fx: { song: { dmg: 0.3, dt: 'arcane', weak: 0.06 } } }],
          ['Brown Note', P, 'arcane', 'The worst sound there is.', { mult: 3.8, fx: { finale: { dmg: 0.6, dt: 'arcane' } } }],
        ],
        tree: [['Sharp Notes', 'skill_pct'], ['Ringing', 'crit'], ['Shrill', 'spen'], ['Calloused Ears', 'hp_pct'], ['Dissonance', 'skill_pct'], ['Echo', 'crit_dmg'],
          ['Dissonant', 'skill_pct'], ['Tinnitus', 'weaken'], ['Earplugs', 'res_all'], ['Shattering Voice', 'crit_dmg']],
        masteries: [['Noisemaker', { skill_pct: 0.25, crit: 0.03 }], ['Shatterer', { crit_dmg: 0.3, spen: 0.05 }]] },
      { id: 'mummer', role: 'trickster', name: 'Mummer',
        desc: 'Illusions and masks: doubles that take the blow, smoke that hides you, and a show it watches instead of fighting.',
        skills: [
          ['Mask Swap', S, 'arcane', 'Which one is you?', { shield: 0.25, buff: ['crit', 0.15, 2] }],
          ['Phantom Player', S, 'arcane', 'An illusion of you keeps playing.', { dot: 0.5, dturns: 5, summon: 'Phantom Player' }],
          ['Smoke and Mirrors', S, 'arcane', 'Gone in a puff of smoke.', { guard: true, shield: 0.3 }],
          ['Puppet Show', S, 'arcane', 'It watches the puppets, not you.', { fx: { song: { charm: 0.1, shield: 0.02 } } }],
          ['Mirror Strike', P, 'arcane', 'Three of you strike at once.', { mult: 0.9, hits: 3 }],
          ['Troupe', S, 'arcane', 'A whole troupe of illusions.', { dot: 0.9, dturns: 5, shield: 0.15, summon: 'Phantom Troupe' }],
          ['Grand Illusion', P, 'arcane', 'It is not sure what is real any more.', { mult: 2.2, stun: true, shield: 0.2 }],
          ['The Show Must Go On', P, 'arcane', 'And it does, with you safe behind the curtain.', { mult: 2.8, heal: 0.25, shield: 0.25, fx: { finale: true } }],
        ],
        tree: [['Masks', 'dodge'], ['Costumes', 'def_pct'], ['Stagecraft', 'pet'], ['Smoke', 'dodge'], ['Double', 'pet'], ['Quick Change', 'hp_pct'],
          ['Mummer', 'dodge'], ['Trapdoor', 'first_strike'], ['Applause', 'gold_pct'], ['Master of Masks', 'pet']],
        masteries: [['Thousand Faces', { dodge: 0.07, pet: 0.15 }], ['Theatre of Shadows', { pet: 0.25, def_pct: 0.1 }]] },
      { id: 'jester', role: 'trickster', name: 'Jester',
        desc: 'The fool with a knife: dirty tricks, lucky crits and jokes at its expense that end with it on the floor.',
        skills: [
          ['Pratfall', P, 'physical', 'You fall over. It falls harder.', { mult: 1.3, stun: true }],
          ['Juggle Knives', P, 'physical', 'Three knives, and they all come down.', { mult: 0.9, hits: 3 }],
          ['Fool\'s Luck', S, 'physical', 'Nobody is that lucky. You are.', { buff: ['crit', 0.3, 3], heal: 0.1 }],
          ['Pie in the Face', P, 'physical', 'It cannot see.', { mult: 1.4, weak: 0.35, wturns: 2 }],
          ['Backflip Stab', P, 'physical', 'Over its head and into its back.', { mult: 2.2, crit: true }],
          ['Merry Jig', S, 'physical', 'A silly dance that somehow helps.', { fx: { song: { crit: 0.05, charm: 0.06 } } }],
          ['Punchline', P, 'physical', 'It finally gets the joke: six times your power on a foe under 35% HP.', { mult: 2.6, exec: 0.35, emult: 6.0, fx: { finale: true } }],
          ['Last Laugh', P, 'physical', 'Five stabs, all crits.', { mult: 0.9, hits: 5, crit: true }],
        ],
        tree: [['Lucky', 'crit'], ['Tumbling', 'dodge'], ['Knife Tricks', 'crit_dmg'], ['Fool\'s Gold', 'gold_pct'], ['Wild Card', 'crit'], ['Rubber Bones', 'tenacity'],
          ['Jester', 'crit'], ['Slapstick', 'skill_pct'], ['Pockets', 'loot_pct'], ['King of Fools', 'crit_dmg']],
        masteries: [['Lucky Fool', { crit: 0.07, crit_dmg: 0.2 }], ['Court Jester', { dodge: 0.05, gold_pct: 0.2, skill_pct: 0.1 }]] },
      { id: 'siren', role: 'trickster', name: 'Siren',
        desc: 'The song from the rocks: lure it in, drink its life, and drown it in sound. Drains and weakening, little armor.',
        skills: [
          ['Luring Note', P, 'arcane', 'Come closer.', { mult: 1.3, drain: 0.2 }],
          ['Song of the Deep', S, 'frost', 'Cold water and sweet singing.', { fx: { song: { weak: 0.06, heal: 0.03 } } }],
          ['Pull of the Tide', P, 'frost', 'It is pulled under.', { mult: 1.6, stun: true }],
          ['Drowning Chord', P, 'frost', 'It cannot breathe.', { mult: 1.4, dot: 0.6, dturns: 3, drain: 0.2 }],
          ['Tidecall', S, 'frost', 'The sea comes to your side.', { heal: 0.25, shield: 0.2 }],
          ['Wreck', P, 'frost', 'Onto the rocks.', { mult: 2.6, drain: 0.35 }],
          ['Song of the Drowned', S, 'frost', 'All the drowned sing with you.', { fx: { song: { dmg: 0.2, dt: 'frost', weak: 0.08, heal: 0.02 } } }],
          ['Maelstrom', P, 'frost', 'The whole sea turns.', { mult: 1.2, hits: 4, drain: 0.3, fx: { finale: true } }],
        ],
        tree: [['Sweet Voice', 'skill_pct'], ['Deep Water', 'lifesteal'], ['Cold Tide', 'weaken'], ['Sea Skin', 'res_all'], ['Siren Call', 'lifesteal'], ['Salt', 'hp_pct'],
          ['Siren', 'lifesteal'], ['Rocks', 'def_pct'], ['Foam', 'dodge'], ['Queen of the Deep Song', 'skill_pct']],
        masteries: [['Drowner', { lifesteal: 0.07, skill_pct: 0.1 }], ['Sea Witch', { weaken: 0.1, res_all: 0.08 }]] },
    ] },
];

// ===========================================================================
// Build
// ===========================================================================
const out = [];
const dups = [];
const skillIds = new Set(), skillNames = new Set(), perkIds = new Set(), mastIds = new Set();
const sRows = [], rRows = [], subRows = [], pRows = [], mRows = [], tRows = [];

const SONG_SCALE = 1.3;   // after the first sims: Bards fell behind on bosses
function tune(f, specId) {
  const g = { ...f, fx: { ...(f.fx ?? {}) } };
  if (g.fx.song) g.fx.song = Object.fromEntries(Object.entries(g.fx.song).map(([k, v]) => [k, typeof v === 'number' ? Math.round(v * SONG_SCALE * 1000) / 1000 : v]));
  if (specId === 'ancient' && g.mult) g.mult = Math.round(g.mult * 1.25 * 100) / 100;   // Tree form halves too much of an Ancient's damage
  if (!Object.keys(g.fx).length) delete g.fx;
  return g;
}
function skillRow(sk, slot, scope, cls, role, sub, sort) {
  const [name, kind, dt, flavor, f0] = sk;
  const f = tune(f0, sub);
  const [lvl, mana0, cd0, tome] = slot;
  const id = slug(name);
  if (oldSkillIds.has(id) || skillIds.has(id)) dups.push(`skill id ${id}`);
  if (oldSkillNames.has(name.toLowerCase()) || skillNames.has(name.toLowerCase())) dups.push(`skill name ${name}`);
  skillIds.add(id); skillNames.add(name.toLowerCase());
  const b = f.buff ?? [null, 0, 0];
  const fx = f.fx ?? {};
  const mana = kind === S && !f.heal && !f.shield && !f.summon && !fx.song ? Math.round(mana0 * 0.6) : mana0;
  return `(${q(id)}, ${q(cls)}, ${q(name)}, ${q(describe(flavor, kind, dt, f))}, ${lvl}, ${cd0}, ${sort}, ${q(scope)}, ${q(sub)}, ${q(kind)}, ${mana}, ${skillCost(lvl)}, ${tome}, `
    + `${f.mult ?? 0}, ${f.hits ?? 1}, ${!!f.crit}, ${!!f.stun}, ${f.heal ?? 0}, ${f.mana ?? 0}, ${f.weak ?? 0}, ${f.wturns ?? 0}, ${f.exec ?? 0}, ${f.emult ?? 0}, `
    + `${f.dot ?? 0}, ${f.dturns ?? 0}, ${!!f.guard}, ${f.drain ?? 0}, ${f.shield ?? 0}, ${tome ? 2 : 1}, ${q(dt)}, ${q(f.summon ?? null)}, `
    + `${!!f.party}, ${q(b[0])}, ${b[1]}, ${b[2]}, ${q(role)}, '${JSON.stringify(fx)}')`;
}

const monkSpecOrder = MONK_SUBS.map((s) => s.id);          // sage x5 then striker x5
const monkGeneral = ['Body', 'Mind', 'Spoils', 'Spirit', 'Pilgrim'];
let roleSort = 600;
for (const C of CLASSES) {
  // ---- skills
  C.classSkills.forEach((sk, i) => sRows.push(skillRow(sk, CLASS_SLOTS[i], 'class', C.id, null, null, CLASS_SLOTS[i][0])));
  C.roles.forEach((R) => R.skills.forEach((sk, i) => rRows.push(skillRow(sk, ROLE_SLOTS[i], 'role', null, R.id, null, roleSort++))));
  const specs = C.specs;
  if (specs.length !== 10) throw new Error(`${C.id}: ${specs.length} specs`);
  specs.forEach((S_, i) => {
    if (S_.skills.length !== 8 || S_.tree.length !== 10 || S_.masteries.length !== 2) throw new Error(`shape of ${S_.id}`);
    if (S_.role !== C.roles[i < 5 ? 0 : 1].id) throw new Error(`role order of ${S_.id}`);
    if (oldSubIds.has(S_.id)) dups.push(`specialization ${S_.id}`);
    subRows.push(`(${q(S_.id)}, ${q(C.id)}, ${q(S_.name)}, ${q(S_.desc)}, ${i + 1}, ${q(S_.role)})`);
    S_.skills.forEach((sk, k) => sRows.push(skillRow(sk, SPEC_SLOTS[k], 'subclass', null, null, S_.id, 100 + SPEC_SLOTS[k][0])));
  });
  // ---- tree: the Monk's wheel, node for node
  const idMap = {};
  const monkNodes = MONK;
  const specOf = {}; specs.forEach((s, i) => { specOf[monkSpecOrder[i]] = s; });
  const genOf = {}; monkGeneral.forEach((g, i) => { genOf[g] = C.general[i]; });
  const named = [];
  for (const n of monkNodes) {
    let name, effect, per, branch = null, sub = null;
    if (n.kind === 'root') { [name, effect, per] = C.root; }
    else if (n.subclass_id) {
      const s = specOf[n.subclass_id];
      const sibs = monkNodes.filter((x) => x.subclass_id === n.subclass_id).sort((a, b) => a.sort - b.sort);
      const k = sibs.indexOf(n);
      [name, effect] = s.tree[k];
      const tierIdx = k === 9 ? 3 : k === 6 ? 2 : n.kind === 'notable' ? 1 : 0;
      per = STD[effect][tierIdx];
      sub = s.id;
    } else {
      const [bname, nodes] = genOf[n.branch];
      const sibs = monkNodes.filter((x) => x.branch === n.branch && !x.subclass_id).sort((a, b) => a.sort - b.sort);
      const k = sibs.indexOf(n);
      [name, effect] = nodes[k];
      per = STD[effect][n.kind === 'notable' ? 1 : 0];
      branch = bname;
    }
    if (!EFFECTS.has(effect)) throw new Error(`effect ${effect} (${name})`);
    const id = `${C.p}_${slug(name)}`;
    if (oldPerkIds.has(id) || perkIds.has(id)) dups.push(`perk ${id}`);
    perkIds.add(id);
    idMap[n.id] = id;
    named.push({ n, id, name, effect, per, branch, sub });
  }
  for (const { n, id, name, effect, per, branch, sub } of named) {
    const links = (n.links ?? []).map((l) => { if (!idMap[l]) throw new Error(`link ${l}`); return idMap[l]; });
    const reqSub = n.req_subclass ? specOf[n.req_subclass].id : null;
    pRows.push(`(${q(id)}, ${q(C.id)}, ${q(sub)}, ${q(branch)}, ${n.tier}, ${n.sort}, ${q(n.kind)}, ${q(name)}, null, ${q(effect)}, ${per}, ${n.max_rank}, `
      + `${n.x}, ${n.y}, '{${links.join(',')}}', ${q(reqSub)}, ${n.req_level}, ${q(n.rule)})`);
  }
  // ---- masteries
  let ms = 0;
  const addM = (name, eff, sub) => {
    const id = `m_${slug(name)}`;
    if (oldMastIds.has(id) || mastIds.has(id) || oldMastNames.has(name.toLowerCase())) dups.push(`mastery ${name}`);
    mastIds.add(id);
    for (const k of Object.keys(eff)) if (!EFFECTS.has(k)) throw new Error(`mastery effect ${k}`);
    mRows.push(`(${q(id)}, ${q(C.id)}, ${q(sub)}, ${q(name)}, null, '${JSON.stringify(eff)}', ${ms++})`);
  };
  C.masteries.forEach(([n, e]) => addM(n, e, null));
  specs.forEach((s) => s.masteries.forEach(([n, e]) => addM(n, e, s.id)));
  // ---- role drills (the class drills and studies are copied from the Monk's in SQL)
  C.roles.forEach((R, i) => R.drills.forEach(([name, blurb, effect, per]) =>
    tRows.push(`(${q(`${C.id}_role_${R.id}`)}, ${q(C.id)}, 'class', ${q(name)}, ${q(blurb)}, ${q(effect)}, ${per}, 5, 450, 10, 4, ${q(R.id)}, null, ${19 + i})`)));
}

out.push('-- subclasses (roles)');
out.push('insert into public.class_roles (id, class, name, role, blurb, effects, sort) values');
out.push(CLASSES.flatMap((C, ci) => C.roles.map((R, i) => `(${q(R.id)}, ${q(C.id)}, ${q(R.name)}, ${q(R.role)}, ${q(R.blurb)}, '${JSON.stringify(R.effects)}', ${11 + ci * 2 + i})`)).join(',\n')
  + '\non conflict (id) do update set name = excluded.name, role = excluded.role, blurb = excluded.blurb, effects = excluded.effects, sort = excluded.sort;');
out.push('\n-- specializations');
out.push('insert into public.subclasses (id, class, name, description, sort, role) values');
out.push(subRows.join(',\n') + '\non conflict (id) do update set name = excluded.name, description = excluded.description, sort = excluded.sort, role = excluded.role;');
const SKCOLS = '(id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, mult, hits, crit, stun, heal_pct, mana_pct, '
  + 'weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon, party, buff_k, buff_add, buff_turns, role, fx)';
const SKUPD = 'on conflict (id) do update set name = excluded.name, description = excluded.description, min_level = excluded.min_level, cooldown = excluded.cooldown, '
  + 'mana = excluded.mana, mult = excluded.mult, hits = excluded.hits, crit = excluded.crit, stun = excluded.stun, heal_pct = excluded.heal_pct, mana_pct = excluded.mana_pct, '
  + 'weak_pct = excluded.weak_pct, weak_turns = excluded.weak_turns, exec_below = excluded.exec_below, exec_mult = excluded.exec_mult, dot_pct = excluded.dot_pct, '
  + 'dot_turns = excluded.dot_turns, guard = excluded.guard, drain_pct = excluded.drain_pct, shield_pct = excluded.shield_pct, dmg_type = excluded.dmg_type, '
  + 'summon = excluded.summon, party = excluded.party, buff_k = excluded.buff_k, buff_add = excluded.buff_add, buff_turns = excluded.buff_turns, fx = excluded.fx;';
out.push('\n-- class and specialization skills');
out.push(`insert into public.skills ${SKCOLS} values`);
out.push(sRows.join(',\n') + '\n' + SKUPD);
out.push('\n-- subclass skills');
out.push(`insert into public.skills ${SKCOLS} values`);
out.push(rRows.join(',\n') + '\n' + SKUPD);
out.push('\n-- passive trees (the Monk\'s wheel, renamed node for node)');
out.push('insert into public.perks (id, class, subclass_id, branch, tier, sort, kind, name, flavor, effect, per_rank, max_rank, x, y, links, req_subclass, req_level, rule) values');
out.push(pRows.join(',\n') + '\non conflict (id) do update set name = excluded.name, effect = excluded.effect, per_rank = excluded.per_rank, x = excluded.x, y = excluded.y, links = excluded.links;');
out.push('\n-- masteries');
out.push('insert into public.masteries (id, class, subclass, name, flavor, effects, sort) values');
out.push(mRows.join(',\n') + '\non conflict (id) do update set name = excluded.name, effects = excluded.effects, subclass = excluded.subclass;');
out.push('\n-- subclass drills at the Class Master');
out.push('insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort) values');
out.push(tRows.join(',\n') + '\non conflict (id) do nothing;');
if (dups.length) throw new Error(`duplicates: ${dups.join(', ')}`);
console.log(out.join('\n'));
console.error(`${subRows.length} specs, ${sRows.length + rRows.length} skills, ${pRows.length} nodes, ${mRows.length} masteries, ${tRows.length} drills`);
