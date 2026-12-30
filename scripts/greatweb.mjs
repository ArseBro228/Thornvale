#!/usr/bin/env node
// "The great web": the shared skill tree grows from 1,200 to about 4,000 nodes, and no node asks for a hero level any more.
//
//   TEST_DB_URL=postgres://postgres:postgres@127.0.0.1:54329/postgres node scripts/greatweb.mjs --into supabase/migrations/0387_great_web.sql
//   node scripts/greatweb.mjs --from perks.json --json      the old web from a file, the new one as JSON
//
// Reads the web of 0257-0384 from a database. Its heart (the middle, the ring of crests, the lands around them, bridges, forks
// and gates) keeps every node and every road; its places move apart at the end (APART). What stood behind it (one of a kind nodes, keystones, the far ring) moves outward,
// and seven new belts of circles lie between. How strong a node is follows from how many points the road to it costs, not from a level.
//
// Every one of the sixteen lands has the same roads (so no class has a shorter way than another), with its own circles on them.
// Slots of a land, from its crest outward: A- A+ | B0, wheel (old keystone) | C- C+, fork | D- D0 D+ | E- E+, great wheel | X F0 Y | G- G+, bridge | rim.
import { readFileSync, writeFileSync } from 'node:fs';

const arg = (k) => { const i = process.argv.indexOf(k); return i > 0 ? process.argv[i + 1] : null; };
let rows;
if (arg('--from')) rows = JSON.parse(readFileSync(arg('--from'), 'utf8')).filter((r) => r.class === 'web');
else {
  const { default: pg } = await import('pg');
  const db = new pg.Client({ connectionString: process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres' });
  await db.connect();
  rows = (await db.query(`select * from public.perks where class = 'web' order by sort, id`)).rows;
  await db.end();
}
const OLD = Object.fromEntries(rows.map((r) => [r.id, { ...r, x: Number(r.x), y: Number(r.y) }]));
if (Object.keys(OLD).some((id) => id.startsWith('w2_'))) throw new Error('run on a database without the great web');

const r3 = (v) => Math.round(v * 1000) / 1000;
const slug = (s) => s.toLowerCase().replace(/['’]/g, '').replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '');
const pol = (a, r, x = 0, y = 0) => { const t = (a * Math.PI) / 180; return [x + Math.cos(t) * r, y + Math.sin(t) * r]; };
const ang = (s) => s * 22.5 - 90;

// ------------------------------------------------------------------ what things are worth
/** How much of an effect counts as one unit: about what a small node gives. */
export const UNIT = {
  melee_pct: 0.04, ranged_pct: 0.04, spell_pct: 0.04, skill_pct: 0.035, summon_dmg: 0.06, summon_hp: 0.08, heal_power: 0.045, hp_pct: 0.04, def_pct: 0.06, dodge: 0.015, block: 0.025,
  res_all: 0.03, regen: 0.002, mana_pct: 0.05, mregen: 0.005, crit: 0.015, crit_dmg: 0.08, gold_pct: 0.04, loot_pct: 0.03, xp_pct: 0.03, hunt_speed: 0.02, double_strike: 0.02, first_strike: 0.08,
  boss_pct: 0.035, acc: 0.015, pen: 0.015, lifesteal: 0.008, thorns: 0.07, weaken: 0.02, ally_dmg: 0.03, ally_hp: 0.03, tenacity: 0.05,
  dmg_physical: 0.05, dmg_fire: 0.05, dmg_frost: 0.05, dmg_lightning: 0.05, dmg_poison: 0.05, dmg_shadow: 0.05, dmg_arcane: 0.05,
};
const TAG = { Me: 'Melee', Ra: 'Ranged', Sp: 'Spell', Su: 'Summon', So: 'Song', Ph: 'Physical', Fi: 'Fire', Fr: 'Frost', Ln: 'Lightning', Po: 'Poison', Sh: 'Shadow', Ac: 'Arcane',
  Lf: 'Life', Am: 'Armor', Do: 'Dodge', Bl: 'Block', Re: 'Resist', Rc: 'Recovery', Ma: 'Mana', Cr: 'Crit', Pa: 'Party', We: 'Wealth' };
const MINOR = {
  Melee: { melee_pct: 0.04 }, Ranged: { ranged_pct: 0.04 }, Spell: { spell_pct: 0.04 }, Summon: { summon_dmg: 0.06 }, Song: { skill_pct: 0.03, heal_power: 0.03 },
  Physical: { dmg_physical: 0.05 }, Fire: { dmg_fire: 0.05 }, Frost: { dmg_frost: 0.05 }, Lightning: { dmg_lightning: 0.05 }, Poison: { dmg_poison: 0.05 }, Shadow: { dmg_shadow: 0.05 }, Arcane: { dmg_arcane: 0.05 },
  Life: { hp_pct: 0.04 }, Armor: { def_pct: 0.06 }, Dodge: { dodge: 0.015 }, Block: { block: 0.02 }, Resist: { res_all: 0.03 }, Recovery: { regen: 0.002 }, Mana: { mana_pct: 0.05 }, Crit: { crit: 0.015 },
  Party: { heal_power: 0.04 }, Wealth: { gold_pct: 0.04 },
};
const WEALTH = [{ gold_pct: 0.04 }, { xp_pct: 0.03 }, { loot_pct: 0.03 }];
/** What a named node of a tag gives: several ways, so that two circles of a kind are not twins. Shares of its units. */
const WAYS = {
  Melee: [['melee_pct'], ['melee_pct', 'double_strike']], Ranged: [['ranged_pct'], ['ranged_pct', 'first_strike'], ['ranged_pct', 'acc']], Spell: [['spell_pct'], ['skill_pct']],
  Summon: [['summon_dmg', 'summon_hp']], Song: [['skill_pct', 'heal_power'], ['skill_pct', 'ally_dmg']], Physical: [['dmg_physical'], ['pen', 'dmg_physical'], ['boss_pct', 'dmg_physical']],
  Fire: [['dmg_fire']], Frost: [['dmg_frost'], ['dmg_frost', 'weaken']], Lightning: [['dmg_lightning']], Poison: [['dmg_poison']], Shadow: [['dmg_shadow'], ['dmg_shadow', 'lifesteal']], Arcane: [['dmg_arcane']],
  Life: [['hp_pct']], Armor: [['def_pct']], Dodge: [['dodge']], Block: [['block'], ['block', 'thorns']], Resist: [['res_all'], ['res_all', 'tenacity']], Recovery: [['heal_power'], ['regen'], ['heal_power', 'regen']],
  Mana: [['mana_pct', 'mregen'], ['mana_pct'], ['mregen']], Crit: [['crit'], ['crit_dmg'], ['crit', 'crit_dmg']], Party: [['ally_dmg', 'heal_power'], ['ally_hp', 'ally_dmg'], ['heal_power']],
  Wealth: [['gold_pct', 'loot_pct'], ['xp_pct', 'gold_pct'], ['loot_pct', 'hunt_speed']],
};
const step = (u) => (u < 0.01 ? 0.001 : u < 0.03 ? 0.005 : 0.01);
const put = (o, k, units) => { const s = step(UNIT[k]); o[k] = r3((o[k] ?? 0) + Math.max(s, Math.round((units * UNIT[k]) / s) * s)); };

/** The belts, from the ring of crests outward: units of a named node, strength of the small ones, attribute points of a road node. */
const BELT = { 1: [3.4, 1.1, 5], 2: [3.9, 1.15, 5], 3: [4.5, 1.25, 5], 4: [5.3, 1.35, 6], 5: [5.9, 1.45, 6], 6: [6.5, 1.5, 7], 7: [7.2, 1.6, 8] };
const ATTR = { str: ['a_str', 'Strength'], agi: ['a_agi', 'Agility'], int: ['a_int', 'Intellect'], vit: ['a_vit', 'Vitality'], dex: ['a_dex', 'Dexterity'], spi: ['a_spi', 'Spirit'], res: ['a_res', 'Resolve'] };

// ------------------------------------------------------------------ the sixteen lands
// [class, attributes, middle circle at the back of the home land, X and Y (the old far circles), the old far keystone]
const LANDS = [
  ['warden', 'str vit', 'w_heavy_hand', 'w_o_bastion_eternal w_o_giants_reach', 'w_o_key_last_bastion'],
  ['mimic', 'agi int', 'w_echo_chamber', 'w_o_thousand_faces w_o_stolen_thunder', 'w_o_key_nobody'],
  ['druid', 'int vit', 'w_wild_shapes', 'w_o_elder_grove w_o_primal_fury', 'w_o_key_heart_of_the_wild'],
  ['twinsoul', 'str spi', 'w_dusk_and_dawn', 'w_o_high_noon w_o_deep_midnight', 'w_o_key_eclipse'],
  ['necromancer', 'int res', 'w_grave_legion', 'w_o_legion_unending w_o_plague_lord', 'w_o_key_lichs_bargain'],
  ['artificer', 'dex int', 'w_brass_works', 'w_o_siege_bolts w_o_steam_lord', 'w_o_key_grand_engine'],
  ['arcanist', 'int spi', 'w_ember_lore', 'w_o_archmages_well w_o_elemental_lord', 'w_o_key_singularity'],
  ['augur', 'spi int', 'w_marked_deck', 'w_o_fates_hand w_o_second_sight', 'w_o_key_written_fate'],
  ['priest', 'spi int', 'w_chapel_light', 'w_o_saints_halo w_o_wrath_of_heaven', 'w_o_key_martyrs_vow'],
  ['hourkeeper', 'spi res', 'w_turning_glass', 'w_o_stopped_clock w_o_sands_of_ages', 'w_o_key_no_tomorrow'],
  ['bard', 'dex spi', 'w_war_songs', 'w_o_legendary_ballad w_o_golden_tongue', 'w_o_key_swan_song'],
  [null, 'agi res', ['Empty Field', 'We,Lf'], [['Winding Stair', 'Do,Cr'], ['Wild Harvest', 'Lf,Rc']], ['Nameless', { hp_pct: 0.12, dodge: 0.06, xp_pct: 0.12, skill_pct: -0.12 }, 'Nobody wrote you down, so nobody can cross you out.']],
  ['ranger', 'dex agi', 'w_longbow', 'w_o_apex_hunter w_o_ghost_of_the_wilds', 'w_o_key_one_arrow'],
  ['oathsworn', 'str res', 'w_kept_promise', 'w_o_living_wall w_o_judges_hand', 'w_o_key_final_oath'],
  ['monk', 'agi dex', 'w_empty_hand', 'w_o_diamond_body w_o_thousand_hands', 'w_o_key_perfect_emptiness'],
  ['marshal', 'str spi', 'w_battle_standard', 'w_o_war_council w_o_iron_column', 'w_o_key_crown_of_banners'],
];
const SLOTS = ['A-', 'A+', 'B0', 'C-', 'C+', 'D-', 'D0', 'D*', 'D+', 'E-', 'E+', 'F0', 'G-', 'G+'];   // D* = the second named node on the circle of D0
const NAMES = [
  'Old Garrison:Am,Lf|Gatebreaker:Me,Ph|Long Watch:Bl,Re|Shield Kin:Bl,Pa|Cracked Helm:Me,Cr|Siege Winter:Am,Re|Mountain Oath:Lf,Am|Unmoved:Bl,Am|Butcher\'s Due:Ph,Me|Thousand Shields:Bl,Am|Red Harvest:Me,Lf|Titan Blood:Lf,Ph|The Last Gate:Am,Bl|World Splitter:Me,Ph',
  'Borrowed Steel:Me,Bl|Wet Clay:Lf,Do|Mirror Trick:Cr,Me|Second Skin:Am,Do|Beast Voice:Me,Lf|Stolen Stance:Me,Bl|Hall of Faces:Me,Sh|Familiar Stranger:Do,Sh|Moulted Shell:Am,Lf|Twin Strike:Me,Cr|Wrong Shadow:Sh,Do|No Reflection:Cr,Do|Every Weapon:Me,Ph|Nightmare Shape:Sh,Me',
  'Fox Path:Do,Lf|Rain Caller:Ln,Sp|Old Roots:Lf,Rc|Claw and Bark:Me,Am|Moon Well:Ma,Rc|Antler Crown:Me,Lf|First Forest:Rc,Lf|Green Thunder:Ln,Sp|Thunderhead:Ln,Cr|Great Bear:Lf,Me|Storm Tree:Ln,Sp|Living Earth:Rc,Am|Wild Hunt:Me,Cr|Sky\'s Anger:Ln,Sp',
  'Morning Dew:Rc,Lf|Evening Star:Ac,Cr|Shared Breath:Lf,Rc|Sunlit Edge:Me,Fi|Grey Hour:Sh,Ac|Warm Blood:Lf,Me|Turning Sky:Ac,Me|One Heartbeat:Rc,Cr|Cold Twin:Sh,Cr|Solar Flare:Fi,Me|Moonless:Sh,Me|Two as One:Me,Ac|Daybreaker:Fi,Cr|Starless Deep:Sh,Cr',
  'Grave Soil:Su,Lf|Slow Poison:Po,Sp|Pale Procession:Su,Sh|Soul Candle:Sh,Ma|Corpse Gas:Po,Fi|Black Shroud:Sh,Re|City of Bones:Su,Sh|Marrow Feast:Su,Rc|Plague Cart:Po,Su|Harvest Moon:Sh,Me|Weeping Sores:Po,Sp|Endless Ranks:Su,Am|Death\'s Ledger:Sh,Sp|Last Fever:Po,Cr',
  'Copper Nerves:Re,Cr|Slow Fuse:Fi,Ra|Gear Train:Ra,Ph|Scrap Heart:Am,Su|Boiler Room:Fi,Ma|Rivet Storm:Ra,Ph|Great Workshop:Ra,Fi|Master Key:Cr,We|Arc Welder:Ln,Fi|Walking Fortress:Am,Re|Powder Keg:Fi,Cr|Clockwork Eye:Ra,Cr|Iron Rain:Ra,Ph|Sun Engine:Fi,Sp',
  'Blue Flame:Fi,Sp|Winter Page:Fr,Sp|Ink and Ether:Ma,Sp|Burning Index:Fi,Cr|Snowblind:Fr,Re|Chain Spark:Ln,Cr|High Library:Sp,Ma|Open Circuit:Ln,Sp|Glass Winter:Fr,Sp|Meteor Rites:Fi,Sp|Still Lightning:Ln,Ac|Ninth Circle:Sp,Cr|World on Fire:Fi,Cr|Absolute Zero:Fr,Sp',
  'Tea Leaves:Cr,Ma|White Raven:Pa,Rc|Lines of the Hand:Ac,Sp|Bad Moon:Sh,Sp|Soft Warning:Re,Pa|Star Chart:Ac,Cr|House of Cards:Cr,Sp|The High Card:Cr,We|Quiet Prophet:Ac,Rc|Thirteenth Hour:Sh,Cr|Clear Water:Rc,Ac|Threads of Fate:Ac,Sp|The Tower:Sh,Sp|The Sun Card:Ac,Pa',
  'Candle March:Ac,Pa|Evening Prayer:Rc,Ma|Kind Hands:Rc,Pa|Bright Lance:Ac,Sp|Confession:Sh,Rc|Choir Loft:Pa,So|White Cathedral:Rc,Ac|Open Door:Pa,Re|Black Vestment:Sh,Sp|Burning Halo:Ac,Fi|Holy Silence:Re,Ma|Bread and Light:Rc,Lf|Judgement Bell:Ac,Cr|Night Mass:Sh,Sp',
  'Long Minute:Re,Rc|Second Hand:Cr,Sp|Sand Garden:Ma,Lf|Old Calendar:Ac,Re|Quick March:Do,So|Noon Shadow:Ac,Sp|Hall of Clocks:Sp,Ac|Spare Hour:Ma,Rc|Dust Devil:Ph,Do|Frozen Moment:Fr,Re|Ticking Blade:Ph,Cr|Deep Time:Ac,Ma|End of Days:Ac,Sp|Desert King:Ph,Lf',
  'Slow Waltz:So,Rc|Loaded Sleeve:Cr,We|Full House:Pa,We|War Drum:So,Pa|Quick Exit:Do,Cr|Old Ballad:So,Sp|Great Stage:So,Pa|Standing Ovation:So,Cr|Cutpurse:We,Do|Thunder Verse:So,Ln|Sharp Tongue:Cr,Ra|Last Round:Pa,Lf|Song of Swords:So,Me|King\'s Fool:Do,We',
  'Crooked Mile:Do,We|Berry Thicket:Lf,Rc|Lost and Found:We,Cr|Fox Fire:Fi,Do|Tall Grass:Do,Ra|Hermit\'s Stew:Lf,Rc|Nobody\'s Camp:Lf,We|Lucky Stone:Cr,We|Snare Line:Ph,Cr|Stray Dogs:Su,Me|Cold Trail:Fr,Ra|Old Wilderness:Lf,Do|Buried Treasure:We,Cr|Edge of the Map:We,Do',
  'Green Cloak:Do,Rc|Steady Hand:Ra,Cr|Long Shot:Ra,Ph|Viper Pit:Po,Do|Falcon Eye:Ra,Cr|Wolf Song:Su,Ra|Hunter\'s Moon:Ra,Cr|First Blood:Cr,Ph|Barbed Rain:Ra,Po|Silent Step:Do,Cr|Heartseeker:Ra,Cr|Leader of the Pack:Su,Lf|Black Venom:Po,Ra|Storm of Arrows:Ra,Ph',
  'Plain Truth:Bl,Lf|Hard Promise:Me,Ph|Stone Tablet:Am,Re|Kneeling Knight:Bl,Rc|Debt in Red:Me,Lf|Unbent:Am,Bl|Hall of Vows:Me,Am|Never Again:Cr,Ph|Weight of Years:Ph,Me|Iron Penance:Re,Lf|Executioner:Me,Cr|Old Law:Bl,Me|Wall of Names:Am,Lf|Final Verdict:Me,Ph',
  'Cold River:Rc,Ma|Open Hand:Me,Do|Thousand Steps:Me,Do|Breathing Stone:Am,Rc|Falling Leaf:Do,Cr|Empty Cup:Ma,Re|Mountain Temple:Me,Ph|Tiger\'s Patience:Cr,Me|Broken Bricks:Ph,Me|River Stance:Me,Do|Storm Kick:Me,Ln|Golden Body:Am,Lf|Silent Thunder:Ln,Me|Eighty-One Palms:Me,Cr',
  'Marching Boots:Lf,Do|Shield Drill:Bl,Am|Camp Fires:Pa,Rc|Flanking Party:Me,Cr|Strong Supply:Lf,Pa|Cavalry Charge:Me,Ph|War Room:Pa,Me|Veteran Sergeant:Bl,Lf|Locked Shields:Bl,Pa|Victory Horn:So,Pa|Stand Fast:Am,Bl|Hundred Banners:Pa,Ph|Conqueror:Me,Cr|Grand Army:Pa,Am',
].map((l) => Object.fromEntries(l.split('|').map((x, i) => { const [n, t] = x.split(':'); return [SLOTS[i], [n, t]]; })));
/** What each land adds to its deeper circles: effects that need a moment, about one unit each. */
const SPICE = [
  [['start:shield', 0.05], ['near:dmg', 0.04], ['hurt:taken', -0.08]], [['combo:dmg', 0.07], ['evade:dmg', 0.10], ['crit:mana', 0.01]], [['pet:dmg', 0.04], ['state:dmg', 0.06], ['turn:shield', 0.008]],
  [['night:dmg', 0.06], ['day:dmg', 0.06], ['lo:dmg', 0.10]], [['kill:heal', 0.04], ['dot:dmg', 0.05], ['weak:dmg', 0.06]], [['broke:dmg', 0.12], ['combo:dmg', 0.07], ['start:shield', 0.05]],
  [['early:dmg', 0.10], ['state:dmg', 0.06], ['combo:mana', 0.03]], [['state:dmg', 0.06], ['hi:dmg', 0.10], ['weak:dmg', 0.06]], [['full:taken', -0.08], ['shield:dmg', 0.06], ['kill:mana', 0.04]],
  [['late:dmg', 0.10], ['ramp:dmg', 0.008], ['early:dmg', 0.10]], [['song:dmg', 0.05], ['combo:dmg', 0.07], ['ally:dmg', 0.02]], [['solo:dmg', 0.04], ['kill:heal', 0.04], ['hi:dmg', 0.10]],
  [['far:dmg', 0.06], ['hi:dmg', 0.10], ['dot:dmg', 0.05]], [['solo:taken', -0.04], ['hurt:dmg', 0.15], ['lo:dmg', 0.10]], [['near:dmg', 0.04], ['evade:heal', 0.01], ['swing:dmg', 0.06]], [['ally:dmg', 0.02], ['near:dmg', 0.04], ['start:shield', 0.05]],
];
const SPICED = { D0: 0, 'E-': 1, 'E+': 2, F0: 0, 'G-': 1, 'G+': 2 };

// ------------------------------------------------------------------ between two lands (index i = between place i and i + 1)
const SPECIAL = ['w_grow_old_scars', 'w_curse_glass_oath', 'w_combo_quick_wits', 'w_curse_moon_debt', 'w_grow_night_walker', 'w_combo_second_guard', 'w_grow_hundred_echoes', 'w_curse_blood_pact', 'w_combo_second_spark',
  'w_grow_giant_slayer', 'w_combo_marked_prey', 'w_curse_restless_grave', 'w_grow_long_road', 'w_curse_hollow_crown', 'w_combo_spoils_of_the_broken', 'w_grow_shield_brother'];
const KEYS = ['w_key_iron_oath', 'w_key_stone_vow', 'w_key_blight_bloom', 'w_key_twin_fates', 'w_key_blood_price', 'w_key_overpressure', 'w_key_glass_lantern', 'w_key_loaded_dice', 'w_key_one_voice', 'w_key_last_hour',
  'w_key_thousand_cuts', 'w_key_lost_road', 'w_key_last_ember', 'w_key_held_breath', 'w_key_unbroken', 'w_titans_grip'];
const FORKS = [
  ['Stand or Strike', ['Stand', { 'any:taken': -0.05 }, 'You were here first.'], ['Strike', { 'any:dmg': 0.05 }, 'They were here last.']],
  ['Hide or Claw', ['Thick Hide', { hp_pct: 0.12 }, 'It has turned worse teeth than these.'], ['Long Claw', { crit_dmg: 0.28 }, 'You only need to reach them once.']],
  ['Rain or Shine', ['Child of Rain', { dmg_lightning: 0.12, dmg_frost: 0.12 }, 'You smell it an hour before the others.'], ['Child of Sun', { dmg_fire: 0.12, dmg_poison: 0.12 }, 'Everything grows in it, weeds too.']],
  ['Dusk or Dawn', ['Dusk Cloak', { 'night:taken': -0.12 }, 'The dark closes behind you like a door.'], ['Dawn Spear', { 'day:dmg': 0.12 }, 'The first light always has a point.']],
  ['Raise or Bury', ['Raise Them', { summon_dmg: 0.16, summon_hp: 0.12 }, 'Up. All of you.'], ['Bury Them', { dmg_shadow: 0.18 }, 'Down. All of you.']],
  ['Fuse or Spark', ['Long Fuse', { 'combo:dmg': 0.18 }, 'The waiting is half of the bang.'], ['Quick Spark', { 'plain:dmg': 0.09 }, 'No plan. Just sparks.']],
  ['One or Many', ['Single Syllable', { 'single:dmg': 0.12 }, 'Say it once, and say it well.'], ['Many Words', { 'multi:dmg': 0.14 }, 'Some of them will find a way in.']],
  ['Eye or Hand', ['Open Eye', { crit: 0.045 }, 'There. The gap under the arm.'], ['Raised Palm', { 'ans:pow': 0.40 }, 'Try that again.']],
  ['Grace or Wrath', ['Grace', { heal_power: 0.20 }, 'Enough for everybody at the table.'], ['Wrath', { boss_pct: 0.16 }, 'It was patience, once.']],
  ['Now or Later', ['Right Now', { 'early:dmg': 0.24 }, 'Before they have their boots on.'], ['Soon Enough', { 'late:dmg': 0.22 }, 'You have packed a lunch.']],
  ['Purse or Song', ['Clinking Purse', { gold_pct: 0.16, loot_pct: 0.10 }, 'The only music that pays the innkeeper.'], ['Free Song', { skill_pct: 0.10 }, 'Nobody pays for the best ones.']],
  ['Path or Camp', ['New Path', { hunt_speed: 0.06, xp_pct: 0.07 }, 'There is always another hill.'], ['Warm Camp', { regen: 0.006 }, 'Sit. The hill will still be there.']],
  ['Far or Near', ['Far Away', { 'far:dmg': 0.16 }, 'They never saw who it was.'], ['Close By', { 'near:dmg': 0.10 }, 'They see very well who it is.']],
  ['Word or Blade', ['Given Word', { res_all: 0.07 }, 'It holds where steel does not.'], ['Drawn Blade', { atk_pct: 0.08 }, 'It needs no translation.']],
  ['Palm or Fist', ['Soft Palm', { dodge: 0.05 }, 'The blow goes where you ask it to.'], ['Hard Fist', { double_strike: 0.08 }, 'Once for them, once for luck.']],
  ['Rank or Courage', ['Closed Ranks', { def_pct: 0.17 }, 'No daylight between the shoulders.'], ['Last Courage', { 'hurt:dmg': 0.38 }, 'It comes when everything else has left.']],
];
/** The middle of a great wheel: [kind, name, fx, flavor, grow?] */
const WHEELS = [
  ['grow', 'Siege Scars', { def_pct: 0.18, hp_pct: 0.06 }, 'Count them. You did not.', { deed: 'blows', goal: 1200, steps: 8 }],
  ['curse', 'Wolf in the Mirror', { dodge: 0.06, crit: 0.05, hp_pct: -0.12 }, 'It smiles a moment before you do.'],
  ['combo', 'Storm Season', { 'state:dmg': 0.16 }, 'Everything is a little bit charged.'],
  ['curse', 'Black Sun', { 'night:dmg': 0.28, 'day:taken': 0.10 }, 'It rose once. The sundials never forgave it.'],
  ['grow', 'Field of Graves', { 'kill:heal': 0.08, lifesteal: 0.02 }, 'Every spring it is a little bigger.', { deed: 'wins', goal: 1000, steps: 10 }],
  ['combo', 'Chain Reaction', { 'combo:dmg': 0.15, 'combo:mana': 0.03 }, 'You only lit the first one.'],
  ['curse', 'Forbidden Page', { spell_pct: 0.26, res_all: -0.08 }, 'It was torn out for a reason, and you have read the reason too.'],
  ['grow', 'Clear Sight', { crit: 0.05, crit_dmg: 0.16 }, 'The world has edges now.', { deed: 'crits', goal: 900, steps: 9 }],
  ['combo', 'Raised Hand', { 'ans:pow': 0.45, 'shield:taken': -0.05 }, 'Not a greeting.'],
  ['grow', 'Old Patience', { 'late:dmg': 0.26 }, 'You have outlived faster people.', { deed: 'long', goal: 60, steps: 6 }],
  ['curse', 'Stolen Purse', { gold_pct: 0.32, loot_pct: 0.24, 'any:taken': 0.06 }, 'Its owner is still looking for it. And for you.'],
  ['grow', 'Far Traveller', { xp_pct: 0.10, hunt_speed: 0.08, dodge: 0.03 }, 'Home is where the boots come off.', { deed: 'wins', goal: 1500, steps: 10 }],
  ['combo', 'Open Season', { 'broke:dmg': 0.32 }, 'The horn has sounded. They heard it too.'],
  ['curse', 'Unkept Promise', { boss_pct: 0.30, heal_power: -0.25 }, 'You said you would let this one go.'],
  ['combo', 'Flowing Water', { 'evade:mana': 0.03, 'evade:dmg': 0.18 }, 'It has never lost a fight with a stone.'],
  ['grow', 'Brothers in Arms', { ally_dmg: 0.12, ally_hp: 0.08, hp_pct: 0.05 }, 'You would know their footsteps anywhere.', { deed: 'party', goal: 120, steps: 6 }],
];
/** The last keystones, on the rim between two lands: the longest roads of the tree lead there. */
const ELDER = [
  ['Empty Armour', { def_pct: 0.30, dodge: 0.08, atk_pct: -0.12 }, 'They have been hitting it for an hour. There is nobody inside.'],
  ['Skinwalker', { double_strike: 0.14, hp_pct: 0.14, res_all: -0.08 }, 'The village still leaves a plate out for whoever it is tonight.'],
  ['Midsummer', { 'day:dmg': 0.34, 'day:taken': -0.10, 'night:dmg': -0.12 }, 'The longest day of the year, and you mean to use all of it.'],
  ['Last Light', { 'lo:dmg': 0.60, 'hi:dmg': -0.12, 'kill:heal': 0.08 }, 'It is kind to them, in its way. It is quick.'],
  ['Perpetual Dead', { summon_dmg: 0.36, summon_hp: 0.36, hp_pct: -0.12 }, 'You wind them up in the evening. They have never stopped by morning.'],
  ['Unstable Core', { skill_pct: 0.24, 'combo:dmg': 0.24, def_pct: -0.25 }, 'Do not drop it. Do not tilt it. Do not look at it.'],
  ['Foretold Fire', { crit_dmg: 0.55, spell_pct: 0.18, mana_pct: -0.25 }, 'You saw where it would burn. You only had to bring the match.'],
  ['Open Heavens', { heal_power: 0.30, dmg_arcane: 0.32, def_pct: -0.18 }, 'It was never a ceiling. It was a lid.'],
  ['Eternal Vigil', { 'any:taken': -0.12, 'late:dmg': 0.28, 'early:dmg': -0.20 }, 'The candle has burned down nine times. You are still on your knees.'],
  ['Endless Encore', { 'ramp:dmg': 0.045, hp_pct: -0.12 }, 'They are shouting for one more, and you know so many.'],
  ['Thief of Songs', { skill_pct: 0.26, gold_pct: 0.25, loot_pct: 0.20, hp_pct: -0.14 }, 'Every tune you play belongs to somebody else, and so does the purse.'],
  ['No Man\'s Land', { 'solo:dmg': 0.22, 'solo:taken': -0.10, heal_power: -0.25 }, 'Nobody comes here. That is what you like about it.'],
  ['Sworn Arrow', { ranged_pct: 0.24, boss_pct: 0.20, dodge: -0.08 }, 'It has a name cut into the shaft, and it has not been drawn yet.'],
  ['Iron Silence', { block: 0.14, melee_pct: 0.18, crit: -0.08 }, 'You have said everything that you wanted to say. Now you hit things.'],
  ['Storm of Blows', { double_strike: 0.18, melee_pct: 0.10, def_pct: -0.20 }, 'The drum stops. The hands do not.'],
  ['King of the Hill', { 'near:dmg': 0.22, def_pct: 0.18, dodge: -0.12 }, 'Come up. There is room for one.'],
];
const FARBRIDGE = ['w_o_wildwall', ['Shed Skins', 'Lf,Do'], ['Solstice', 'Ln,Fi'], 'w_o_grave_garden', ['Bone Engine', 'Su,Am'], 'w_o_forbidden_script', ['Burning Stars', 'Fi,Ac'], 'w_o_cathedral_runes', ['Vesper Sands', 'Rc,Ac'],
  'w_o_choir_of_ages', ['Thieves\' Market', 'We,Cr'], 'w_o_storm_fletching', 'w_o_shadow_dance', ['Stone Brothers', 'Am,Me'], ['Drums of War', 'So,Me'], 'w_o_iron_discipline'];

// ------------------------------------------------------------------ the heart stays
const MOVED = new Set([...SPECIAL, ...KEYS, ...Object.keys(OLD).filter((id) => id.startsWith('w_o_'))]);
const WANDER = ['w_wd_lone_wolf', 'w_wd_patchwork_armor', 'w_wd_beggars_fortune', 'w_wd_wild_card'];
const N = [], at = {};
function node(o) { if (at[o.id]) throw new Error('twice: ' + o.id); o.links ??= []; o.tags ??= []; o.fx ??= {}; N.push(o); at[o.id] = o; return o; }
const KEEP = ['id', 'kind', 'name', 'branch', 'flavor', 'rule', 'rule_key', 'tags', 'fx', 'sigil', 'req_start', 'start_class', 'ring', 'ring_fx', 'ring_n', 'fork', 'gate', 'grow'];
const keep = (id, x, y, more = {}) => { const o = OLD[id]; if (!o) throw new Error('no old node ' + id); return node({ ...Object.fromEntries(KEEP.map((k) => [k, o[k]])), x, y, links: [], ...more }); };
{
  const near = {};
  for (const o of Object.values(OLD)) for (const l of o.links) { (near[o.id] ??= []).push(l); (near[l] ??= []).push(o.id); }
  // The beads of a road go with what the road led to.
  const gone = new Set(MOVED);
  for (let more = true; more;) { more = false; for (const o of Object.values(OLD)) if (o.kind === 'travel' && !gone.has(o.id) && near[o.id].some((l) => gone.has(l))) { gone.add(o.id); more = true; } }
  for (const id of WANDER) gone.add(id);
  for (const o of Object.values(OLD)) if (!gone.has(o.id)) keep(o.id, o.x, o.y, { links: o.links.filter((l) => !gone.has(l)) });
}
const HEART = N.length;

function link(a, b) { if (a === b || a.links.includes(b.id) || b.links.includes(a.id)) return; b.links.push(a.id); }
let steps = 0, seed = 7;
const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
/** A road of attribute nodes from a to b, bent a little like a vine. The bends are the same in all lands. */
function chain(a, b, attrs, { n, d = 4, bend = 0, dir = 0 } = {}) {
  const len = Math.hypot(b.x - a.x, b.y - a.y);
  n ??= Math.max(1, Math.round(len / 122) - 1);
  const cx = (a.x + b.x) / 2 - (b.y - a.y) * bend, cy = (a.y + b.y) / 2 + (b.x - a.x) * bend;
  const on = (t, u, v, w) => (1 - t) ** 2 * u + 2 * t * (1 - t) * v + t * t * w;
  let p = a;
  for (let i = 1; i <= n; i++) {
    const t = i / (n + 1), [k, nm] = ATTR[attrs[(i + dir) % attrs.length]];
    const m = node({ id: `w2_p${++steps}`, kind: 'travel', x: on(t, a.x, cx, b.x), y: on(t, a.y, cy, b.y), name: nm, fx: { [k]: d }, branch: 'Travel' });
    link(p, m); p = m;
  }
  link(p, b);
}
/** The circle of an old named node as it stands in the tree. */
function circle(mid) {
  const no = at[mid], ring = N.filter((o) => o.ring === mid);
  return { x: no.x, y: no.y, no, ring };
}
const gem = (c) => c.ring.filter((m) => m.kind === 'minor' || m.kind === 'sigil');
const near = (c, x, y) => (c.ring ? gem(c).reduce((b, m) => ((m.x - x) ** 2 + (m.y - y) ** 2 < (b.x - x) ** 2 + (b.y - y) ** 2 ? m : b)) : c);
const road = (a, b, attrs, o) => chain(near(a, b.x, b.y), near(b, a.x, a.y), attrs, o);

let wealth = 0, turn = 0;
const minorOf = (tag, belt) => Object.fromEntries(Object.entries(tag === 'Wealth' ? WEALTH[wealth++ % 3] : MINOR[tag]).map(([k, v]) => [k, r3(v * BELT[belt][1])]));
/** What a named node gives: three fifths from its first tag, two from its second, and for the deeper ones something that needs a moment. */
function gift(tags, units, spice) {
  const fx = {}, t = turn++;
  if (spice) units -= 1;
  tags.forEach((tag, i) => { const way = WAYS[tag][(t + i) % WAYS[tag].length], u = units * (i ? 0.4 : 0.6); way.forEach((k) => put(fx, k, u / way.length)); });
  if (spice) fx[spice[0]] = spice[1];
  return fx;
}
/** A ring of small nodes around a named one. `def` is the id of an old one, or [name, tags]. */
function cluster(a, r, def, belt, { size = 6, R = size > 6 ? 84 : 72, second, spice, middle } = {}) {
  const [x, y] = pol(a, r), old = typeof def === 'string';
  let no, tags, ids = null;
  if (middle) { no = middle(x, y); tags = def[1].split(',').map((t) => TAG[t]); }
  else if (old) {
    no = keep(def, x, y); tags = no.tags;
    const mates = Object.values(OLD).filter((o) => o.ring === def), base = (id) => +(id.match(/_(\d+)$/)?.[1] ?? 99);
    ids = mates.sort((p, q) => base(p.id) - base(q.id)).map((o) => o.id); size = ids.length;
  } else {
    tags = def[1].split(',').map((t) => TAG[t]);
    no = node({ id: 'w2_' + slug(def[0]), kind: 'notable', x, y, name: def[0], tags, branch: def[0], fx: gift(tags, BELT[belt][0], spice) });
  }
  const c = { x, y, no, ring: [] };
  for (let i = 0; i < size; i++) {
    const [mx, my] = pol((i / size) * 360 + a, R, x, y);
    let m;
    if (ids) m = keep(ids[i], mx, my);
    else if (second && i === size / 2 + 1) { const t2 = second[1].split(',').map((t) => TAG[t]); m = node({ id: 'w2_' + slug(second[0]), kind: 'notable', x: mx, y: my, name: second[0], tags: t2, branch: no.name, fx: gift(t2, BELT[belt][0] - 0.6) }); }
    else { const tg = tags[i % tags.length]; m = node({ id: `w2_${slug(no.name)}_${i + 1}`, kind: 'minor', x: mx, y: my, name: tg, tags: [tg], branch: no.name, fx: minorOf(tg, belt) }); }
    m.ring = no.id; c.ring.push(m);
  }
  for (let i = 0; i < size; i++) link(c.ring[i], c.ring[(i + 1) % size]);
  link(no, c.ring[0]); link(no, c.ring[Math.floor(size / 2)]);
  no.ring_n = size;
  if (!old || !no.ring_fx || !Object.keys(no.ring_fx).length) {
    if (middle) { no.ring_fx = {}; tags.forEach((t) => put(no.ring_fx, WAYS[t][0][0], BELT[belt][0] / 4)); }
    else if (second) no.ring_fx = { [spice[0]]: r3(spice[1] * 1.5) };
    else no.ring_fx = Object.fromEntries(Object.entries(no.fx).filter(([k, v]) => v > 0 && !k.includes(':')).map(([k, v]) => [k, Math.max(0.001, r3(v / 2))]));
  }
  return c;
}

// ------------------------------------------------------------------ the belts
const land = LANDS.map(([cls, at2, mid, far, key], s) => {
  const a = ang(s), attrs = at2.split(' '), nm = NAMES[s], L = { s, a, cls, attrs };
  const slot = (k) => nm[k], spice = (k) => (k in SPICED ? SPICE[s][SPICED[k]] : null);
  const make = (k, da, r, belt, o = {}) => (L[k] = cluster(a + da, r, slot(k), belt, { spice: spice(k), ...o }));
  if (cls) L.M = circle(mid);
  else { L.M = cluster(a, 1740, mid, 1, { size: 8 }); road(circle('w_wild_hollow'), L.M, attrs, { n: 2 }); }
  make('A-', -5.7, 2200, 1); make('A+', 5.7, 2160, 1);
  make('B0', 0, 2590, 2);
  make('C-', -5.5, 3050, 3); make('C+', 5.5, 3010, 3);
  make('D-', -7.3, 3500, 4); make('D0', 0, 3470, 4, { size: 8, second: slot('D*') }); make('D+', 7.3, 3440, 4);
  make('E-', -3.9, 3920, 5); make('E+', 3.7, 3880, 5);
  const [x, y] = typeof far === 'string' ? far.split(' ') : far;
  L.X = cluster(a - 7.2, 4370, x, 6); make('F0', 0, 4330, 6); L.Y = cluster(a + 7.2, 4310, y, 6);
  make('G-', -3.8, 4790, 7); make('G+', 3.8, 4750, 7);
  const [kx, ky] = pol(a, 5230);
  L.K = typeof key === 'string' ? keep(key, kx, ky) : node({ id: 'w2_key_' + slug(key[0]), kind: 'keystone', x: kx, y: ky, name: key[0], fx: key[1], flavor: key[2], branch: 'Keystone' });
  return L;
});
const edge = Array.from({ length: 16 }, (_, i) => {
  const a = ang(i + 0.5), A = land[i], B = land[(i + 1) % 16], mix = [A.attrs[0], B.attrs[0]], E = { mix };
  const tags = [A.M.no.tags[0], B.M.no.tags[0]].map((t) => Object.keys(TAG).find((k) => TAG[k] === t)).join(',');
  const place = (r) => pol(a, r);
  E.S = keep(SPECIAL[i], ...place(1800));
  E.W = cluster(a, 2650, [null, tags], 2, { size: 8, R: 104, middle: (x, y) => keep(KEYS[i], x, y, { kind: 'keystone', branch: 'Keystone' }) });
  const [pair, l, r] = FORKS[i], [fx, fy] = place(3080), side = pol(a + 90, 29);
  E.F = [l, r].map(([nm, f, flavor], k) => node({ id: 'w2_fork_' + slug(nm), kind: 'fork', x: fx + (k ? 1 : -1) * side[0], y: fy + (k ? 1 : -1) * side[1], name: nm, fx: f, flavor, branch: pair, fork: slug(pair) }));
  const [kind, name, wfx, flavor, grow] = WHEELS[i];
  E.G = cluster(a, 3950, [null, `${NAMES[i].F0[1].split(',')[0]},${NAMES[(i + 1) % 16].F0[1].split(',')[0]}`], 5, { size: 10, R: 122,
    middle: (x, y) => node({ id: `w2_${kind}_${slug(name)}`, kind, x, y, name, fx: wfx, flavor, branch: { grow: 'Growing', curse: 'Cursed', combo: 'Combo and answer' }[kind], grow }) });
  E.B = cluster(a, 4800, FARBRIDGE[i], 7);
  const [ex, ey] = place(5270), e = ELDER[i];
  E.K = node({ id: 'w2_elder_' + slug(e[0]), kind: 'keystone', x: ex, y: ey, name: e[0], fx: e[1], flavor: e[2], branch: 'Keystone' });
  return E;
});

// ------------------------------------------------------------------ the roads: the same in every land
const D = (belt, bend = 0) => ({ d: BELT[belt][2], bend });
const BRIDGES = ['w_bearhide', 'w_beast_masks', 'w_green_shade', 'w_cycle_of_rot', 'w_bone_clockwork', 'w_hexcraft', 'w_written_stars', 'w_runed_ward', 'w_evening_bell', 'w_hymn_and_choir', 'w_old_rope', 'w_quick_fingers', 'w_hunters_word',
  'w_hunters_reflex', 'w_drill_yard', 'w_brawler'];
for (let i = 0; i < 16; i++) {
  const L = land[i], R = land[(i + 1) % 16], E = edge[i], at3 = L.attrs, mix = E.mix;
  road(L.M, L['A-'], at3, D(1, 0.08)); road(L.M, L['A+'], at3, D(1, -0.08));
  road(circle(BRIDGES[i]), E.S, mix, { n: 3, d: 4, bend: 0.06 });
  chain(E.S, near(L['A+'], E.S.x, E.S.y), mix, D(1, 0.1)); chain(E.S, near(R['A-'], E.S.x, E.S.y), mix, D(1, -0.1));
  road(L['A-'], L.B0, at3, D(2, 0.06)); road(L['A+'], L.B0, at3, D(2, -0.06));
  road(L['A+'], E.W, mix, D(2, 0.05)); road(R['A-'], E.W, mix, D(2, -0.05));
  road(L.B0, L['C-'], at3, D(3, 0.06));
  // Over the wheel stands a fork; whichever half you own, the road goes on through it.
  const [f, g] = E.F, mid = { x: (f.x + g.x) / 2, y: (f.y + g.y) / 2 };
  chain(near(E.W, mid.x, mid.y), f, mix, { n: 2, d: 4 });
  chain(f, near(L['C+'], mid.x, mid.y), mix, D(3, 0.05)); chain(f, near(R['C-'], mid.x, mid.y), mix, D(3, -0.05));
  for (const n of N) if (n.links.includes(f.id) && n !== g) n.links.push(g.id);
  g.links = [...f.links];
  road(L['C-'], L['D-'], at3, D(4, 0.05)); road(L['C+'], L['D+'], at3, D(4, -0.05));
  road(L['D-'], L.D0, at3, D(4, 0.08)); road(L['D+'], L.D0, at3, D(4, -0.08));
  road(L['D+'], E.G, mix, D(5, 0.05)); road(R['D-'], E.G, mix, D(5, -0.05));
  road(L.D0, L['E-'], at3, D(5, 0.05)); road(L.D0, L['E+'], at3, D(5, -0.05));
  road(L['E-'], L.F0, at3, D(6, 0.05)); road(L['E+'], L.F0, at3, D(6, -0.05));
  road(E.G, L.Y, mix, D(6, 0.05)); road(E.G, R.X, mix, D(6, -0.05));
  road(L.X, L.F0, at3, D(6, 0.08)); road(L.Y, L.F0, at3, D(6, -0.08));
  road(L.X, L['G-'], at3, D(7, 0.05)); road(L.Y, L['G+'], at3, D(7, -0.05));
  road(L['G+'], E.B, mix, D(7, 0.06)); road(R['G-'], E.B, mix, D(7, -0.06));
  chain(near(L['G-'], L.K.x, L.K.y), L.K, at3, D(7, 0.08)); chain(near(L['G+'], L.K.x, L.K.y), L.K, at3, D(7, -0.08));
  chain(near(E.B, E.K.x, E.K.y), E.K, mix, D(7));
}
// The Wanderer's own four stand between the middle and the first circles, at the end of the road and not at its beginning.
['w_earthen_might', 'w_frost_grave', 'w_storm_chorus', 'w_shadow_step'].forEach((id, j) => {
  const c = circle(id), [x, y] = pol(ang(j * 4 + 1), 478);
  link(near(c, x, y), keep(WANDER[j], x, y));
});

// ------------------------------------------------------------------ room between the class starts
/** How many times as far from each other the crests stand as in the old web. The roads get longer to look at, not in points: no node comes or goes here. */
const APART = 2;
{
  // The crests stand at 1300. The lands move out as they are; inside their first circles (1010) the middle stretches evenly.
  const D = 1300 * (APART - 1), FIRST = 1010;
  const out = (r) => (r >= FIRST ? r + D : (r * (FIRST + D)) / FIRST);
  const was = Object.fromEntries(N.map((n) => [n.id, { x: n.x, y: n.y }])), nb = {};
  for (const n of N) for (const l of n.links) { (nb[n.id] ??= []).push(l); (nb[l] ??= []).push(n.id); }
  const move = ({ x, y }) => { const r = Math.hypot(x, y), k = r ? out(r) / r : 1; return { x: x * k, y: y * k }; };
  const bead = (n) => n.kind === 'travel' && nb[n.id]?.length === 2;
  for (const n of N) {
    if (bead(n)) continue;
    // A circle moves as one piece, and so do the two halves of a fork.
    const two = n.fork ? N.filter((o) => o.fork === n.fork) : null;
    const c = n.ring ? was[n.ring] : two ? { x: (was[two[0].id].x + was[two[1].id].x) / 2, y: (was[two[0].id].y + was[two[1].id].y) / 2 } : was[n.id], to = move(c);
    n.x = to.x + was[n.id].x - c.x; n.y = to.y + was[n.id].y - c.y;
  }
  // The beads of a road follow its two ends: the same bow, turned and stretched.
  const done = new Set();
  for (const n of N) {
    if (!bead(n) || done.has(n.id)) continue;
    const walk = (from, q) => { const way = [q]; while (bead(at[q])) { const next = nb[q].find((x) => x !== from); if (next === n.id || way.includes(next)) break; from = q; way.push((q = next)); } return way; };
    const [l, r] = nb[n.id], way = [...walk(n.id, l).reverse(), n.id, ...walk(n.id, r)], a0 = was[way[0]], b0 = was[way[way.length - 1]], A = at[way[0]], B = at[way[way.length - 1]];
    const dx = b0.x - a0.x, dy = b0.y - a0.y, d2 = dx * dx + dy * dy;
    for (const id of way.slice(1, -1)) {
      done.add(id);
      if (!d2) throw new Error('a road that ends where it begins: ' + id);
      const q = was[id], u = ((q.x - a0.x) * dx + (q.y - a0.y) * dy) / d2, v = ((q.y - a0.y) * dx - (q.x - a0.x) * dy) / d2;
      at[id].x = A.x + (B.x - A.x) * u - (B.y - A.y) * v; at[id].y = A.y + (B.y - A.y) * u + (B.x - A.x) * v;
    }
  }
  // The one bead that would now lie where two roads cross.
  at.w_p86.x *= 0.62; at.w_p86.y *= 0.62;
}

// ------------------------------------------------------------------ checks, and the rows
for (const o of Object.values(OLD)) if (o.kind !== 'travel' && !at[o.id]) throw new Error('lost: ' + o.id);
for (const n of N) for (const l of n.links) if (!at[l]) throw new Error(`${n.id} links to nothing: ${l}`);
const names = {}; for (const n of N) if (!['travel', 'minor'].includes(n.kind) && n.kind !== 'gate') { if (names[n.name]) throw new Error(`two nodes are called ${n.name}`); names[n.name] = 1; }
const row = (n, i) => {
  const o = { id: n.id, sort: i + 1, kind: n.kind, name: n.name, branch: n.branch, x: Math.round(n.x), y: Math.round(n.y) };
  if (n.links.length) o.links = n.links;
  if (Object.keys(n.fx).length) o.fx = n.fx;
  if (n.tags.length) o.tags = n.tags;
  if (n.ring_fx && Object.keys(n.ring_fx).length) o.ring_fx = n.ring_fx;
  for (const k of ['flavor', 'rule', 'rule_key', 'start_class', 'sigil', 'req_start', 'ring', 'ring_n', 'fork', 'gate', 'grow']) if (n[k] !== null && n[k] !== undefined) o[k] = n[k];
  return JSON.stringify(o);
};
if (process.argv.includes('--json')) console.log(`[${N.map(row).join(',\n')}]`);
else {
  const sql = `-- ${N.length} nodes (${HEART} of them the old heart), written by scripts/greatweb.mjs. Fields that are missing are empty.\ninsert into web_new select * from jsonb_populate_recordset(null::web_new, $web$[\n${N.map(row).join(',\n')}\n]$web$);`;
  const into = arg('--into');
  if (!into) console.log(sql);
  else {
    const old = readFileSync(into, 'utf8'), [a, b] = ['-- >>> the web\n', '-- <<< the web\n'].map((m) => old.indexOf(m));
    if (a < 0 || b < a) throw new Error(`${into} has no place for the web`);
    writeFileSync(into, `${old.slice(0, a)}-- >>> the web\n${sql}\n${old.slice(b)}`);
    console.log(`${N.length} nodes written into ${into}`);
  }
}
