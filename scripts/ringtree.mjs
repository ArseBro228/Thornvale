#!/usr/bin/env node
// v0.34.7 "The wide web": lays the Thornweb out again on a ring with sixteen places.
//
//   TEST_DB_URL=postgres://postgres:postgres@127.0.0.1:54329/postgres node scripts/ringtree.mjs > /tmp/ring.sql
//
// Reads the web of 0127-0256 from a database (every named node keeps its id, numbers, rule and texts, only its place
// changes) and adds: seven new lands between the old eight, a wild hollow in the sixteenth place, four pairs of gates,
// eight forks, growing, cursed and combo nodes, eight more rule keystones and a bonus for every full ring.
// Prints the rows for the temporary table web_new of supabase/migrations/0257_wide_web.sql.
//
// Places: slot s sits at s x 22.5 degrees, Warden (0) at the top, then clockwise. The old classes keep their direction.
import pg from 'pg';

const db = new pg.Client({ connectionString: process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres' });
await db.connect();
const OLD = {};
for (const r of (await db.query(`select id, name, kind, branch, flavor, rule, rule_key, tags, fx, sigil, req_level, req_start, start_class from public.perks where class = 'web'`)).rows) OLD[r.id] = r;
await db.end();
if (OLD.w_start_mimic) throw new Error('run on a database without 0257');

const r3 = (v) => Math.round(v * 1000) / 1000;
const slug = (s) => s.toLowerCase().replace(/['’]/g, '').replace(/[^a-z]+/g, '_').replace(/^_|_$/g, '');
const pol = (a, r, x = 0, y = 0) => { const t = (a * Math.PI) / 180; return [x + Math.cos(t) * r, y + Math.sin(t) * r]; };

const MINOR = {
  Melee: { melee_pct: 0.04 }, Ranged: { ranged_pct: 0.04 }, Spell: { spell_pct: 0.04 }, Summon: { summon_dmg: 0.06 },
  Song: { skill_pct: 0.03, heal_power: 0.03 },
  Physical: { dmg_physical: 0.05 }, Fire: { dmg_fire: 0.05 }, Frost: { dmg_frost: 0.05 }, Lightning: { dmg_lightning: 0.05 },
  Poison: { dmg_poison: 0.05 }, Shadow: { dmg_shadow: 0.05 }, Arcane: { dmg_arcane: 0.05 },
  Life: { hp_pct: 0.04 }, Armor: { def_pct: 0.06 }, Dodge: { dodge: 0.015 }, Block: { block: 0.02 }, Resist: { res_all: 0.03 },
  Recovery: { regen: 0.002 }, Mana: { mana_pct: 0.05 }, Crit: { crit: 0.015 }, Party: { heal_power: 0.04 }, Wealth: { gold_pct: 0.04 },
};
const WEALTH = [{ gold_pct: 0.04 }, { xp_pct: 0.03 }, { loot_pct: 0.03 }];
const OUTER = 1.25;   // the far ring's minors are a quarter stronger
const ATTR = { str: ['a_str', 'Strength'], agi: ['a_agi', 'Agility'], int: ['a_int', 'Intellect'], vit: ['a_vit', 'Vitality'], dex: ['a_dex', 'Dexterity'], spi: ['a_spi', 'Spirit'], res: ['a_res', 'Resolve'] };

// ---- the sixteen places. An entry is the id of an old cluster, or a new one: [name, tags, fx, flavor, second?: [name, fx, flavor]].
// home = [towards the centre, left, far, right]; ring = what the full inner circle gives on top ("condition:effect" keys, see 0257).
const LANDS = [
  { id: 'warden', attr: ['str', 'vit'], home: ['w_iron_hide', 'w_shield_wall', 'w_heavy_hand', 'w_hold_the_gate'], ring: { 'start:shield': 0.10 },
    asc: ['w_o_bastion_eternal', 'w_o_giants_reach'], key: 'w_o_key_last_bastion' },
  { id: 'mimic', attr: ['agi', 'int'], ring: { 'combo:mana': 0.03 }, home: [
    ['Stolen Hide', ['Armor', 'Life'], { def_pct: 0.10, hp_pct: 0.05 }, 'It fits better than it should.'],
    ['False Face', ['Shadow', 'Dodge'], { dmg_shadow: 0.08, dodge: 0.02 }, 'They were looking at the wrong one.'],
    ['Echo Chamber', ['Melee', 'Crit'], { melee_pct: 0.06, double_strike: 0.05 }, 'Everything you do comes back once more.', ['Perfect Copy', { skill_pct: 0.05, crit: 0.02 }, 'Even the scar is in the right place.']],
    ['Quick Study', ['Crit', 'Spell'], { skill_pct: 0.06, xp_pct: 0.04 }, 'Seen once, learned for good.']],
    asc: [['Thousand Faces', ['Shadow', 'Dodge'], { dmg_shadow: 0.14, dodge: 0.03 }, 'None of them is yours, and all of them are.'],
          ['Stolen Thunder', ['Melee', 'Crit'], { melee_pct: 0.14, double_strike: 0.05 }, 'You liked their finishing blow. Now it is your finishing blow.']],
    key: ['Nobody', { skill_pct: 0.25, double_strike: 0.10, def_pct: -0.25 }, 'Who hit you? Nobody. Nobody at all.'] },
  { id: 'druid', attr: ['int', 'vit'], home: ['w_green_mend', 'w_bark_skin', 'w_wild_shapes', 'w_storm_root'], ring: { 'hurt:taken': -0.10 },
    asc: ['w_o_elder_grove', 'w_o_primal_fury'], key: 'w_o_key_heart_of_the_wild' },
  { id: 'twinsoul', attr: ['str', 'spi'], ring: { 'night:dmg': 0.05, 'day:taken': -0.05 }, home: [
    ['Two Hearts', ['Life', 'Recovery'], { hp_pct: 0.10, heal_power: 0.05 }, 'When one of them stops, the other counts the beats.'],
    ['Noon Blade', ['Melee', 'Fire'], { melee_pct: 0.06, dmg_fire: 0.08 }, 'Forged under a sun with no shadows.'],
    ['Dusk and Dawn', ['Arcane', 'Melee'], { dmg_arcane: 0.08, melee_pct: 0.05 }, 'Twice a day the two of them agree.', ['Between Lights', { crit: 0.02, res_all: 0.04 }, 'Neither day nor night has a claim on you.']],
    ['Long Shadow', ['Shadow', 'Crit'], { dmg_shadow: 0.08, crit: 0.02 }, 'It arrives a step before you do.']],
    asc: [['High Noon', ['Melee', 'Fire'], { melee_pct: 0.12, dmg_fire: 0.12 }, 'The light leaves them nowhere to stand.'],
          ['Deep Midnight', ['Shadow', 'Crit'], { dmg_shadow: 0.14, crit: 0.03 }, 'The hour when even wolves go home.']],
    key: ['Eclipse', { hp_pct: -0.20 }, 'For one long minute, both of you were awake.', { 'night:dmg': 0.45, 'day:dmg': 0.15 }] },
  { id: 'necromancer', attr: ['int', 'res'], home: ['w_reapers_edge', 'w_blood_rite', 'w_grave_legion', 'w_rot_and_ruin'], ring: { 'kill:heal': 0.06 },
    asc: ['w_o_legion_unending', 'w_o_plague_lord'], key: 'w_o_key_lichs_bargain' },
  { id: 'artificer', attr: ['dex', 'int'], ring: { 'broke:dmg': 0.12 }, home: [
    ['Spare Parts', ['Armor', 'Resist'], { def_pct: 0.10, res_all: 0.04 }, 'Half of the coat is pockets, half of the pockets are armour.'],
    ['Black Powder', ['Fire', 'Ranged'], { dmg_fire: 0.10, ranged_pct: 0.04 }, 'Keep it dry. Keep it far from the forge. Keep it close.'],
    ['Brass Works', ['Ranged', 'Physical'], { ranged_pct: 0.08, dmg_physical: 0.06 }, 'Every bolt weighed, every string tuned.', ['Full Steam', { skill_pct: 0.05, crit_dmg: 0.15 }, 'The needle is in the red. Good.']],
    ['Pressure Valve', ['Crit', 'Mana'], { crit: 0.02, mregen: 0.01 }, 'It has to go somewhere.']],
    asc: [['Siege Bolts', ['Ranged', 'Physical'], { ranged_pct: 0.14, pen: 0.04 }, 'Made for gates. They work on everything else too.'],
          ['Steam Lord', ['Fire', 'Armor'], { dmg_fire: 0.14, def_pct: 0.08 }, 'A furnace on two legs.']],
    key: ['Grand Engine', { skill_pct: 0.30, mana_pct: -0.20, dodge: -0.10 }, 'It cannot be stopped. It also cannot turn.'] },
  { id: 'arcanist', attr: ['int', 'spi'], home: ['w_deep_well', 'w_frost_script', 'w_ember_lore', 'w_arc_lightning'], ring: { 'early:dmg': 0.15 },
    asc: ['w_o_archmages_well', 'w_o_elemental_lord'], key: 'w_o_key_singularity' },
  { id: 'augur', attr: ['spi', 'int'], ring: { 'state:dmg': 0.06 }, home: [
    ['Third Eye', ['Arcane', 'Spell'], { dmg_arcane: 0.10, spell_pct: 0.04 }, 'The other two only show you what is there.'],
    ['Fair Omen', ['Party', 'Recovery'], { heal_power: 0.12, ally_hp: 0.04 }, 'Three white birds, flying left to right.'],
    ['Marked Deck', ['Crit', 'Spell'], { crit: 0.03, spell_pct: 0.05 }, 'Fate shuffles. You cut.', ['Stacked Deck', { crit_dmg: 0.20, loot_pct: 0.04 }, 'Luck is a card you put there yourself.']],
    ['Ill Omen', ['Shadow', 'Spell'], { weaken: 0.05, dmg_shadow: 0.06 }, 'You did not bring the bad news. You are the bad news.']],
    asc: [['Fate\'s Hand', ['Crit', 'Spell'], { crit: 0.04, spell_pct: 0.10 }, 'Five cards, and all of them say the same thing.'],
          ['Second Sight', ['Arcane', 'Resist'], { dmg_arcane: 0.12, res_all: 0.05 }, 'You flinch a heartbeat before the blow is thrown.']],
    key: ['Written Fate', { crit: 0.15, crit_dmg: 0.30, hp_pct: -0.18 }, 'It was always going to end like this. You read ahead.'] },
  { id: 'priest', attr: ['spi', 'int'], home: ['w_shepherds_ward', 'w_holy_wrath', 'w_chapel_light', 'w_shadow_rites'], ring: { 'full:taken': -0.12 },
    asc: ['w_o_saints_halo', 'w_o_wrath_of_heaven'], key: 'w_o_key_martyrs_vow' },
  { id: 'hourkeeper', attr: ['spi', 'res'], ring: { 'late:dmg': 0.12 }, home: [
    ['Slow Hour', ['Resist', 'Life'], { res_all: 0.06, hp_pct: 0.04 }, 'The blow is still on its way. You have had lunch.'],
    ['Borrowed Time', ['Mana', 'Recovery'], { mana_pct: 0.10, mregen: 0.01 }, 'You will give it back. Later.'],
    ['Turning Glass', ['Arcane', 'Spell'], { spell_pct: 0.08, dmg_arcane: 0.06 }, 'Turn it over and begin again.', ['Lost Minute', { first_strike: 0.20, acc: 0.02 }, 'Nobody remembers it. You used it well.']],
    ['Sandstorm', ['Physical', 'Dodge'], { dmg_physical: 0.08, dodge: 0.02 }, 'A thousand years of sand, all in one place.']],
    asc: [['Stopped Clock', ['Resist', 'Life'], { res_all: 0.06, hp_pct: 0.08 }, 'Right twice a day, and unbeaten the rest of it.'],
          ['Sands of Ages', ['Arcane', 'Mana'], { dmg_arcane: 0.12, mana_pct: 0.12 }, 'Each grain used to be a king.']],
    key: ['No Tomorrow', { hp_pct: 0.10 }, 'There is only this hour, and it is running out for them.', { 'late:dmg': 0.50, 'early:dmg': -0.20 }] },
  { id: 'bard', attr: ['dex', 'spi'], home: ['w_tavern_tales', 'w_crescendo', 'w_war_songs', 'w_dirty_tricks'], ring: { 'combo:dmg': 0.08 },
    asc: ['w_o_legendary_ballad', 'w_o_golden_tongue'], key: 'w_o_key_swan_song' },
  null,
  { id: 'ranger', attr: ['dex', 'agi'], home: ['w_fleet_foot', 'w_venom_barbs', 'w_longbow', 'w_hunters_pack'], ring: { 'far:dmg': 0.08 },
    asc: ['w_o_apex_hunter', 'w_o_ghost_of_the_wilds'], key: 'w_o_key_one_arrow' },
  { id: 'oathsworn', attr: ['str', 'res'], ring: { 'solo:taken': -0.08 }, home: [
    ['First Vow', ['Block', 'Armor'], { block: 0.06, def_pct: 0.06 }, 'Spoken at seven, to a dog. Kept ever since.'],
    ['Iron Word', ['Armor', 'Resist'], { def_pct: 0.10, res_all: 0.04 }, 'You said you would stand here. So you stand here.'],
    ['Kept Promise', ['Melee', 'Physical'], { melee_pct: 0.10, boss_pct: 0.05 }, 'You told them you would be back.', ['Sworn Enemy', { crit_dmg: 0.20, boss_pct: 0.05 }, 'There is a name on the blade. It is not yours.']],
    ['Heavy Heart', ['Life', 'Recovery'], { hp_pct: 0.10, regen: 0.002 }, 'Promises weigh something. So do you.']],
    asc: [['Living Wall', ['Block', 'Armor'], { block: 0.06, def_pct: 0.14 }, 'You swore nobody would pass.'],
          ['Judge\'s Hand', ['Melee', 'Physical'], { melee_pct: 0.14, boss_pct: 0.08 }, 'The sentence was read out years ago.']],
    key: ['Final Oath', { boss_pct: 0.30, melee_pct: 0.15, dodge: -0.15 }, 'One of you will not walk away. You swore it.'] },
  { id: 'monk', attr: ['agi', 'dex'], home: ['w_iron_body', 'w_still_mind', 'w_empty_hand', 'w_wind_step'], ring: { 'near:dmg': 0.07 },
    asc: ['w_o_diamond_body', 'w_o_thousand_hands'], key: 'w_o_key_perfect_emptiness' },
  { id: 'marshal', attr: ['str', 'spi'], ring: { 'ally:dmg': 0.03 }, home: [
    ['Field Orders', ['Party', 'Song'], { ally_dmg: 0.08, ally_hp: 0.06 }, 'Three words, and the line moves.'],
    ['Drilled Ranks', ['Block', 'Armor'], { block: 0.05, def_pct: 0.08 }, 'Step, shield, step, shield.'],
    ['Battle Standard', ['Melee', 'Party'], { melee_pct: 0.08, ally_dmg: 0.05 }, 'While it stands, so do they.', ['Rally', { heal_power: 0.06, hp_pct: 0.05 }, 'The horn sounds once more.']],
    ['Vanguard', ['Physical', 'Crit'], { first_strike: 0.20, dmg_physical: 0.05 }, 'First through the gate, every time.']],
    asc: [['War Council', ['Party', 'Recovery'], { ally_dmg: 0.12, ally_hp: 0.10 }, 'Everyone at this table came back.'],
          ['Iron Column', ['Melee', 'Block'], { melee_pct: 0.12, block: 0.05 }, 'It only goes forward.']],
    key: ['Crown of Banners', { ally_dmg: 0.30, heal_power: 0.15, atk_pct: -0.10 }, 'Forty flags behind you, and one voice in front.'] },
];
// ---- between two neighbours (index i = between place i and i + 1)
const BRIDGE = [
  'w_bearhide',
  ['Beast Masks', ['Melee', 'Life'], { melee_pct: 0.06, hp_pct: 0.05 }, 'Wear the bear, and the bear wears you.'],
  ['Green Shade', ['Recovery', 'Dodge'], { regen: 0.002, dodge: 0.02 }, 'Out of the light, out of the arrow.'],
  'w_cycle_of_rot',
  ['Bone Clockwork', ['Summon', 'Armor'], { summon_dmg: 0.06, summon_hp: 0.06, def_pct: 0.04 }, 'It ticks when it walks.'],
  'w_hexcraft',
  ['Written Stars', ['Arcane', 'Crit'], { dmg_arcane: 0.06, crit: 0.02 }, 'Read them slowly. They are long dead.'],
  'w_runed_ward',
  ['Evening Bell', ['Party', 'Resist'], { heal_power: 0.06, res_all: 0.04 }, 'It rings for whoever is still outside.'],
  'w_hymn_and_choir',
  ['Old Rope', ['Crit', 'Wealth'], { crit: 0.02, loot_pct: 0.05 }, 'Every trick begins with an old rope.'],
  'w_quick_fingers',
  ['Hunter\'s Word', ['Ranged', 'Block'], { ranged_pct: 0.05, block: 0.03 }, 'You never leave a wounded animal in the woods.'],
  'w_hunters_reflex',
  ['Drill Yard', ['Melee', 'Physical'], { melee_pct: 0.06, acc: 0.03 }, 'Again. Again. Again.'],
  'w_brawler',
];
const INNER = ['w_earthen_might', 'w_venom_lore', 'w_frost_grave', 'w_arcane_font', 'w_storm_chorus', 'w_fire_arrows', 'w_shadow_step', 'w_endurance'];
const HUB = ['w_vigor', 'w_warding', 'w_kingslayer', 'w_deep_breath', 'w_scholar', 'w_fortune', 'w_wayfarer', 'w_precision'];
const GATES = ['Ash Gate', 'Moss Gate', 'Moon Gate', 'Rune Gate'];
// ---- forks: [name of the pair, [half, fx, when, flavor], [other half, ...]]
const FORKS = [
  ['Opener or Closer', ['Opener', {}, { 'hi:dmg': 0.15 }, 'Hit them while they are still smiling.'], ['Closer', {}, { 'lo:dmg': 0.20 }, 'You never leave a job half done.']],
  ['Night or Day', ['Child of Night', {}, { 'night:dmg': 0.12 }, 'The dark was always kinder to you.'], ['Child of Day', {}, { 'day:taken': -0.10 }, 'Nothing bad happens at noon.']],
  ['Long or Loud', ['Long Shadow Play', {}, { 'state:turns': 1 }, 'Let it burn a little longer.'], ['Loud Finish', {}, { 'combo:dmg': 0.15 }, 'If you end it, end it loudly.']],
  ['Shield or Spur', ['Ready Shield', {}, { 'ans:rest': 1 }, 'Up again before the echo dies.'], ['Sharp Spur', {}, { 'ans:pow': 0.35 }, 'They will think twice. They will not get a third.']],
  ['Lone or Pack', ['Lone Hunter', {}, { 'solo:dmg': 0.10 }, 'Nobody to wait for, nobody to bury.'], ['Pack Hunter', {}, { 'ally:dmg': 0.05 }, 'Everything is easier with teeth on both sides.']],
  ['Coin or Luck', ['Heavy Purse', { gold_pct: 0.18 }, {}, 'It hits the table with a good sound.'], ['Lucky Find', { loot_pct: 0.12 }, {}, 'You only looked under the leaves.']],
  ['Stone or Reed', ['Stone', { def_pct: 0.14 }, {}, 'The storm breaks on it.'], ['Reed', { dodge: 0.045 }, {}, 'The storm passes over it.']],
  ['Break or Bury', ['Breaker', {}, { 'combo:crack': 1 }, 'Every stance has a loose stone in it.'], ['Gravedigger', {}, { 'broke:turns': 1 }, 'They are down. See that they stay down.']],
];
// ---- one of a kind, past every bridge: [kind, name, fx, when, flavor, level, grow?]. A keystone lies behind each of them, so
// the curses stand only before new keystones (odd places): nobody has to take a curse to keep an old one.
const SPECIAL = [
  ['grow', 'Old Scars', { hp_pct: 0.10 }, {}, 'Every one of them has a story, and you are in all of them.', 12, { deed: 'blows', goal: 400, steps: 8 }],
  ['curse', 'Glass Oath', {}, { 'any:dmg': 0.18, 'any:taken': 0.12 }, 'You promised to shine. You did not promise to last.', 18],
  ['combo', 'Quick Wits', {}, { 'combo:mana': 0.05 }, 'The next idea is already on its way.', 12],
  ['curse', 'Moon Debt', {}, { 'night:dmg': 0.25, 'day:dmg': -0.10 }, 'She lends by night and collects by day.', 18],
  ['grow', 'Night Walker', {}, { 'night:dmg': 0.12 }, 'The road knows your step in the dark.', 12, { deed: 'night', goal: 60, steps: 6 }],
  ['combo', 'Second Guard', {}, { 'ans:two': 1 }, 'One hand answers. The other was waiting too.', 24],
  ['grow', 'Hundred Echoes', {}, { 'combo:dmg': 0.14 }, 'The hundredth sounds nothing like the first.', 12, { deed: 'combos', goal: 100, steps: 10 }],
  ['curse', 'Blood Pact', { spell_pct: 0.24 }, { 'skill:hp': 0.02 }, 'The ink is warm. It is always warm.', 18],
  ['combo', 'Second Spark', {}, { 'combo:keep': 1 }, 'The first fire of the day never goes out at once.', 20],
  ['grow', 'Giant Slayer', { boss_pct: 0.14 }, {}, 'The bigger they are, the longer the song about it.', 15, { deed: 'boss', goal: 40, steps: 8 }],
  ['combo', 'Marked Prey', {}, { 'start:mark': 1 }, 'You chose it before it saw you.', 15],
  ['curse', 'Restless Grave', { heal_power: -0.25 }, { 'kill:heal': 0.10, 'kill:mana': 0.06 }, 'You buried it. It did not stay buried, and neither do you.', 18],
  ['grow', 'Long Road', { xp_pct: 0.06, hunt_speed: 0.05, gold_pct: 0.06 }, {}, 'A thousand miles, and the boots still fit.', 10, { deed: 'wins', goal: 500, steps: 10 }],
  ['curse', 'Hollow Crown', { hp_pct: 0.24, heal_power: -0.40 }, {}, 'It makes you bigger. There is just less of you inside.', 18],
  ['combo', 'Spoils of the Broken', {}, { 'broke:heal': 0.08, 'broke:mana': 0.08 }, 'When a stance falls, everything in its pockets falls too.', 15],
  ['grow', 'Shield Brother', { ally_dmg: 0.10, heal_power: 0.08, ally_hp: 0.06 }, {}, 'You have stopped counting who saved whom.', 12, { deed: 'party', goal: 60, steps: 6 }],
];
// ---- keystones past them: the id of an old one, or [name, rule fx, when, flavor]
const KEYS = [
  'w_key_iron_oath', ['Stone Vow', {}, { 'start:shield': 0.12, 'shield:taken': -0.30, 'any:dmg': -0.08 }, 'You will not move first, and you will not move at all.'],
  'w_key_blight_bloom', ['Twin Fates', {}, { 'night:dmg': 0.35, 'day:taken': -0.25, 'day:dmg': -0.10 }, 'One of you wins, whatever the hour.'],
  'w_key_blood_price', ['Overpressure', {}, { 'combo:dmg': 0.50, 'plain:dmg': -0.35 }, 'Hold it. Hold it. Now.'],
  'w_key_glass_lantern', ['Loaded Dice', { crit: 0.30, crit_dmg: -0.40 }, {}, 'They always land well. They never land big.'],
  'w_key_one_voice', ['Last Hour', {}, { 'late:dmg': 0.65, 'early:dmg': -0.25 }, 'Let them tire. Then let them learn.'],
  'w_key_thousand_cuts', ['Lost Road', { gold_pct: 0.30, loot_pct: 0.25, xp_pct: 0.10 }, { 'any:dmg': -0.12 }, 'The best things were never on the map.'],
  'w_key_last_ember', ['Held Breath', {}, { 'early:dmg': 0.60, 'any:taken': 0.08 }, 'One breath in. Everything goes out with it.'],
  'w_key_unbroken', 'w_titans_grip',
];
const FARBRIDGE = { 0: 'w_o_wildwall', 3: 'w_o_grave_garden', 5: 'w_o_forbidden_script', 7: 'w_o_cathedral_runes', 9: 'w_o_choir_of_ages', 12: 'w_o_shadow_dance', 15: 'w_o_iron_discipline' };
const FAR11 = 'w_o_storm_fletching';   // over the wild hollow, from the Bard to the Ranger
const HOLLOW = ['Wild Hollow', ['Wealth', 'Dodge', 'Crit', 'Life'], { xp_pct: 0.05, gold_pct: 0.05, loot_pct: 0.05 }, 'Nobody ever put a crest here. Nobody ever said why.'];

// ---------------------------------------------------------------------------------------------------------------
const N = [], at = {};
function node({ wh, ...o }) { if (at[o.id]) throw new Error('twice: ' + o.id); o.links = []; o.tags ??= []; o.fx = { ...o.fx, ...wh }; N.push(o); at[o.id] = o; return o; }
function keep(id, x, y, more = {}) {
  const o = OLD[id]; if (!o) throw new Error('no old node ' + id);
  return node({ id, x, y, kind: o.kind, name: o.name, branch: o.branch, flavor: o.flavor, rule: o.rule, rule_key: o.rule_key, tags: o.tags, fx: o.fx ?? {}, sigil: o.sigil,
    req_level: o.req_level, req_start: o.req_start, start_class: o.start_class, ...more });
}
function link(a, b) { if (a === b || a.links.includes(b.id) || b.links.includes(a.id)) return; b.links.push(a.id); }
let steps = 0, seed = 11;
const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
/** A road of travel nodes from a to b, about one node every 118 units, bent a little (k) like a vine. */
function chain(a, b, attrs, { n, lv = 1, d = 4, k: bend = (rnd() - 0.5) * 0.34 } = {}) {
  const len = Math.hypot(b.x - a.x, b.y - a.y);
  n ??= Math.max(0, Math.round(len / 118) - 1);
  const cx = (a.x + b.x) / 2 - (b.y - a.y) * bend, cy = (a.y + b.y) / 2 + (b.x - a.x) * bend;
  const on = (t, u, v, w) => (1 - t) ** 2 * u + 2 * t * (1 - t) * v + t * t * w;
  let p = a;
  for (let i = 1; i <= n; i++) {
    const t = i / (n + 1), [k, nm] = ATTR[attrs[i % attrs.length]];
    const m = node({ id: `w_p${++steps}`, kind: 'travel', x: on(t, a.x, cx, b.x), y: on(t, a.y, cy, b.y), name: nm, fx: { [k]: d }, branch: 'Travel', req_level: lv });
    link(p, m); p = m;
  }
  link(p, b);
}
let wr = 0;
/** A ring of small nodes around a named one. Old clusters keep their ids, new ones are built from their tags. */
function cluster(a, r, def, size, { R, lv = 1, nlv, ring, far } = {}) {
  const [x, y] = pol(a, r), rad = R ?? (size > 6 ? 84 : size > 4 ? 72 : 58), old = typeof def === 'string';
  const base = old ? def : (far ? 'w_o_' : 'w_') + slug(def[0]);
  const no = old ? keep(def, x, y) : node({ id: base, kind: 'notable', x, y, name: def[0], fx: def[2], tags: def[1], flavor: def[3], branch: def[0], req_level: nlv ?? lv });
  const ids = old ? Object.values(OLD).filter((o) => o.branch === no.branch && o.id !== def).map((o) => o.id) : null;
  if (old) {   // in their old order around the ring: base_1 .. base_n, the second notable or the Sigil in the free place
    const num = (id) => { const m = id.match(/_(\d+)$/); return m && id.startsWith(base + '_') ? +m[1] : null; };
    const total = ids.length, seat = Array(total).fill(null), rest = [];
    for (const id of ids) { const k = num(id); if (k && k <= total && !seat[k - 1]) seat[k - 1] = id; else rest.push(id); }
    for (let i = 0; i < total; i++) if (!seat[i]) seat[i] = rest.shift();
    size = total; ids.splice(0, ids.length, ...seat);
  }
  const c = { x, y, no, ring: [] }, tags = old ? null : def[1], second = old ? null : def[4];
  for (let i = 0; i < size; i++) {
    const [mx, my] = pol((i / size) * 360 + a, rad, x, y);
    let m;
    if (old) m = keep(ids[i], mx, my);
    else if (second && i === Math.floor(size / 2)) m = node({ id: 'w_' + slug(second[0]), kind: 'notable', x: mx, y: my, name: second[0], fx: second[1], tags, flavor: second[2], branch: def[0], req_level: lv });
    else {
      const tg = tags[i % tags.length], fx = tg === 'Wealth' ? WEALTH[wr++ % 3] : MINOR[tg];
      m = node({ id: `${base}_${i + 1}`, kind: 'minor', x: mx, y: my, name: tg, tags: [tg], branch: def[0], req_level: lv,
        fx: far ? Object.fromEntries(Object.entries(fx).map(([k, v]) => [k, r3(v * OUTER)])) : fx });
    }
    m.ring = no.id; c.ring.push(m);
  }
  for (let i = 0; i < size; i++) link(c.ring[i], c.ring[(i + 1) % size]);
  link(no, c.ring[0]); link(no, c.ring[Math.floor(size / 2)]);
  no.ring_n = size;
  // The full circle: half of the named node's power again, or something of its own.
  if (ring) no.ring_fx = ring;
  else no.ring_fx = Object.fromEntries(Object.entries(no.fx).filter(([, v]) => v > 0).map(([k, v]) => [k, Math.max(0.001, r3(v / 2))]));
  c.near = (px, py) => c.ring.filter((m) => m.kind === 'minor' || m.kind === 'sigil').reduce((b, m) => ((m.x - px) ** 2 + (m.y - py) ** 2 < (b.x - px) ** 2 + (b.y - py) ** 2 ? m : b));
  return c;
}
const join = (a, b, attrs, o) => chain(a.near ? a.near(b.x, b.y) : a, b.near ? b.near(a.x, a.y) : b, attrs, o);

const R0 = 1300, ang = (s) => s * 22.5 - 90;
const cen = keep('w_start_wanderer', 0, 0);
const hub = HUB.map((id, j) => cluster(ang(j * 2), 350, id, 4));
const inn = INNER.map((id, j) => cluster(ang(j * 2 + 1), 690, id, 6));
const land = LANDS.map((L, s) => {
  if (!L) return null;
  const a = ang(s), [x, y] = pol(a, R0), id = 'w_start_' + L.id;
  const st = OLD[id] ? keep(id, x, y) : node({ id, kind: 'start', x, y, name: L.id[0].toUpperCase() + L.id.slice(1), start_class: L.id, branch: 'Start' });
  const I = cluster(a, R0 - 290, L.home[0], 5, { ring: L.ring }), F = cluster(a - 6.3, R0 + 205, L.home[1], 6), M = cluster(a, R0 + 440, L.home[2], 8), G = cluster(a + 6.3, R0 + 205, L.home[3], 6);
  for (const c of [I, F, G]) chain(st, c.near(x, y), L.attr);
  join(F, M, L.attr); join(G, M, L.attr);
  if (s % 2 === 0) join(I, hub[s / 2], L.attr, { k: 0.06 }); else join(I, inn[(s - 1) / 2], L.attr, { k: 0.06 });
  return { L, a, s, st, I, F, M, G };
});
const attrOf = (s) => land[s]?.L.attr ?? ['agi', 'res'];
hub.forEach((h, j) => { join(h, hub[(j + 1) % 8], [attrOf(j * 2)[0], attrOf((j * 2 + 2) % 16)[0]], { k: 0.12 }); chain(cen, h.near(0, 0), ['vit', 'res'], { k: 0 }); });
inn.forEach((h, j) => { for (const s of [j * 2, (j * 2 + 2) % 16]) join(land[s].I, h, attrOf(s), { k: 0.05 }); });
const wild = cluster(ang(11), R0 - 60, HOLLOW, 8, { R: 110 });
join(wild, inn[5], ['agi', 'res'], { k: 0.1 });
['w_wd_lone_wolf', 'w_wd_patchwork_armor', 'w_wd_beggars_fortune', 'w_wd_wild_card'].forEach((id, i) => { const [x, y] = pol(i * 90 - 22.5, 150); link(cen, keep(id, x, y)); });

for (let i = 0; i < 16; i++) {
  const a = ang(i + 0.5), A = land[i], B = land[(i + 1) % 16], mix = [attrOf(i)[0], attrOf((i + 1) % 16)[0]];
  const br = cluster(a, R0 + 10, BRIDGE[i], 6);
  if (A) join(A.G, br, A.L.attr); else join(wild, br, mix);
  if (B) join(B.F, br, B.L.attr); else join(wild, br, mix);
  // inside: a gate or a fork
  const [gx, gy] = pol(a, R0 - 190), way = (g) => { link(br.near(gx, gy), g); if (A) join(A.I, g, A.L.attr, { k: 0.1 }); if (B) join(B.I, g, B.L.attr, { k: -0.1 }); };
  if (i % 2 === 0) {
    const g = i / 2;
    way(node({ id: 'w_gate_' + g, kind: 'gate', x: gx, y: gy, name: GATES[g % 4], branch: 'Gates', gate: 'w_gate_' + ((g + 4) % 8), req_level: 15,
      flavor: 'Two stones that remember each other.' }));
  } else {
    const [pair, l, r] = FORKS[(i - 1) / 2];
    const h = [l, r].map(([nm, fx, wh, flavor], k) => node({ id: 'w_fork_' + slug(nm), kind: 'fork', x: gx + (k ? 1 : -1) * 29, y: gy, name: nm, fx, wh, flavor, branch: pair, fork: slug(pair), req_level: 10 }));
    // Both halves stand on the same crossing: whichever you own, the road goes on through it.
    way(h[0]);
    for (const n of N) if (n.links.includes(h[0].id) && n !== h[1]) n.links.push(h[1].id);
    h[1].links = [...h[0].links];
  }
  // outside: one of a kind, then the keystone
  const [kind, nm, fx, wh, flavor, lv, grow] = SPECIAL[i], [sx, sy] = pol(a, R0 + 300);
  const sp = node({ id: 'w_' + (kind === 'curse' ? 'curse' : kind) + '_' + slug(nm), kind, x: sx, y: sy, name: nm, fx, wh, flavor, branch: { grow: 'Growing', curse: 'Cursed', combo: 'Combo and answer' }[kind], req_level: lv, grow });
  link(br.near(sx, sy), sp);
  const K = KEYS[i], [kx, ky] = pol(a, R0 + 545);
  const k = typeof K === 'string' ? keep(K, kx, ky, { kind: 'keystone', branch: 'Keystone' })
    : node({ id: 'w_key_' + slug(K[0]), kind: 'keystone', x: kx, y: ky, name: K[0], fx: K[1], wh: K[2], flavor: K[3], branch: 'Keystone', req_level: 20 });
  chain(sp, k, mix, { n: 1, k: 0.05 });
}
for (let g = 0; g < 4; g++) link(at['w_gate_' + g], at['w_gate_' + (g + 4)]);
// the far ring, for levels 41 and up
const FAR = { lv: 41, d: 6 };
for (const o of land) {
  if (!o) continue;
  const { L, a, M } = o;
  o.X = cluster(a - 4.8, 2010, L.asc[0], 6, { lv: 41, nlv: 50, far: true }); o.Y = cluster(a + 4.8, 2010, L.asc[1], 6, { lv: 41, nlv: 50, far: true });
  join(M, o.X, L.attr, FAR); join(M, o.Y, L.attr, FAR);
  const [kx, ky] = pol(a, 2290), K = L.key;
  const k = typeof K === 'string' ? keep(K, kx, ky) : node({ id: 'w_o_key_' + slug(K[0]), kind: 'keystone', x: kx, y: ky, name: K[0], fx: K[1], flavor: K[2], wh: K[3], branch: 'Keystone', req_level: 60 });
  join(o.X, k, L.attr, FAR); join(o.Y, k, L.attr, FAR);
}
for (const [i, id] of Object.entries(FARBRIDGE)) {
  const A = land[+i], B = land[(+i + 1) % 16], c = cluster(ang(+i + 0.5), 2170, id, 6);
  join(A.Y, c, A.L.attr, FAR); join(B.X, c, B.L.attr, FAR);
}
{ const c = cluster(ang(11), 2090, FAR11, 6); join(land[10].Y, c, land[10].L.attr, FAR); join(land[12].X, c, land[12].L.attr, FAR); }

// ---------------------------------------------------------------------------------------------------------------
const lost = Object.values(OLD).filter((o) => o.kind !== 'travel' && !at[o.id]);
if (lost.length) throw new Error('lost: ' + lost.map((o) => o.id).join(', '));
for (const n of N) for (const l of n.links) if (!at[l]) throw new Error(`${n.id} links to nothing: ${l}`);
const row = (n, sort) => {
  const o = { id: n.id, sort, kind: n.kind, name: n.name, branch: n.branch, x: Math.round(n.x), y: Math.round(n.y) };
  if (n.links.length) o.links = n.links;
  if ((n.req_level ?? 1) > 1) o.req_level = n.req_level;
  if (Object.keys(n.fx).length) o.fx = Object.fromEntries(Object.entries(n.fx).map(([k, v]) => [k, r3(v)]));
  if (n.tags.length) o.tags = n.tags;
  if (n.ring_fx) o.ring_fx = Object.fromEntries(Object.entries(n.ring_fx).map(([k, v]) => [k, r3(v)]));
  for (const k of ['flavor', 'rule', 'rule_key', 'start_class', 'sigil', 'req_start', 'ring', 'ring_n', 'fork', 'gate', 'grow']) if (n[k] !== null && n[k] !== undefined) o[k] = n[k];
  return JSON.stringify(o);
};
if (process.argv.includes('--json')) console.log(`[${N.map(row).join(',\n')}]`);
else {
  console.log(`-- ${N.length} nodes, written by scripts/ringtree.mjs. Fields that are missing are empty.`);
  console.log('insert into web_new select * from jsonb_populate_recordset(null::web_new, $web$[');
  console.log(N.map(row).join(',\n') + '\n]$web$);');
}
