-- v0.22.26: companion rarities and companion skill trees.
--
-- * Every hired companion has a rarity: Common, Uncommon, Rare, Epic, Legendary or Mythical. Rarity sets the
--   highest level it can reach (20 / 30 / 40 / 50 / 60 / 70), a bonus to its base stats and how big its tree is.
--   A companion can never be higher level than its hero.
-- * Each companion has its own tree and its own points (1 per level after the first). The tree's shape comes
--   from the rarity and the companion's class: every companion has one of the 8 hero classes (Warden,
--   Arcanist, Ranger, Priest, Monk, Necromancer, Druid, Bard) and two class branches of its own (Warden:
--   Bulwark and Warlord, Arcanist: Elementalist and Occultist...). Common: first class branch + Guard;
--   Uncommon + Might; Rare + Bond (helps the hero); Epic + second class branch; Legendary + Instinct;
--   Mythical + Ascendant. 5 new mercenaries bring the Priest, Monk, Necromancer, Druid and Bard classes. Deeper rarities reach
--   notables (depth 4), companion skills (depth 6) and keystones (depth 7). Points go in anywhere; a reset
--   costs gold at a tavern.
-- * Companions earn XP from won fights: the hero's XP if they stood to the end, half if they fell. Auto-Battle
--   and time away count. Gold training at a tavern still works, up to the hero's level and the rarity cap.
-- * Hiring: the tavern shows a board of 4 recruits with rolled rarities (Common 55%, Uncommon 27%, Rare 12%,
--   Epic 5%, Legendary 1%), new every 6 hours or for a fee. Rarer recruits cost more.
-- * Ascension: a companion at its rarity's top level can climb one rarity at a tavern, for gold and
--   Oath materials that drop only in dungeons (5 kinds, by dungeon level; guardians drop more).
-- * Existing companions get the lowest rarity whose cap fits their level, with all points free.
-- All numbers are guesses to tune. Re-runnable. Needs 0177.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Data: rarities, tree nodes, Oath materials
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.companion_rarities (
  id        text primary key,
  name      text not null,
  sort      int not null,
  cap       int not null,          -- highest companion level
  mult      numeric not null,      -- base stat multiplier
  branches  text[] not null,       -- tree branches open at this rarity
  depth     int not null,          -- nodes per branch
  hire_mult numeric not null,      -- hiring price multiplier
  odds      numeric not null,      -- chance on the recruit board
  asc_gold  bigint,                -- gold to ascend INTO this rarity
  asc_mats  jsonb                  -- materials to ascend INTO this rarity
);
alter table public.companion_rarities enable row level security;
drop policy if exists "content is public" on public.companion_rarities;
create policy "content is public" on public.companion_rarities for select using (true);
grant select on public.companion_rarities to anon, authenticated;

insert into public.companion_rarities (id, name, sort, cap, mult, branches, depth, hire_mult, odds, asc_gold, asc_mats) values
  ('common',    'Common',    1, 20, 1.00, '{class,guard}',                                     3, 1,   0.55, null,   null),
  ('uncommon',  'Uncommon',  2, 30, 1.08, '{class,guard,might}',                               4, 1.5, 0.27, 2000,   '{"oath_1": 3}'),
  ('rare',      'Rare',      3, 40, 1.16, '{class,guard,might,bond}',                          5, 2.5, 0.12, 8000,   '{"oath_2": 4, "oath_1": 6}'),
  ('epic',      'Epic',      4, 50, 1.25, '{class,guard,might,bond,class2}',                   6, 4,   0.05, 25000,  '{"oath_3": 5, "oath_2": 6}'),
  ('legendary', 'Legendary', 5, 60, 1.35, '{class,guard,might,bond,class2,instinct}',          7, 7,   0.01, 80000,  '{"oath_4": 6, "oath_3": 6}'),
  ('mythical',  'Mythical',  6, 70, 1.50, '{class,guard,might,bond,class2,instinct,ascendant}', 7, 12, 0,    250000, '{"oath_5": 8, "oath_4": 8}')
on conflict (id) do update set name = excluded.name, sort = excluded.sort, cap = excluded.cap, mult = excluded.mult,
  branches = excluded.branches, depth = excluded.depth, hire_mult = excluded.hire_mult, odds = excluded.odds,
  asc_gold = excluded.asc_gold, asc_mats = excluded.asc_mats;

create table if not exists public.companion_nodes (
  id       text primary key,
  branch   text not null,          -- class, class2, guard, might, bond, instinct, ascendant
  cls      text,                   -- for the class branches: warden, arcanist, ranger, priest, monk, necromancer, druid, bard
  depth    int not null,           -- 0 = first node of the branch
  name     text not null,
  descr    text not null,
  max_rank int not null,
  kind     text not null check (kind in ('minor', 'notable', 'skill', 'key')),
  fx       jsonb not null          -- effect per rank
);
alter table public.companion_nodes enable row level security;
drop policy if exists "content is public" on public.companion_nodes;
create policy "content is public" on public.companion_nodes for select using (true);
grant select on public.companion_nodes to anon, authenticated;

insert into public.companion_nodes (id, branch, cls, depth, name, descr, max_rank, kind, fx) values
  ('might_0', 'might', null, 0, 'Sharpened Edge', '+4% attack per rank.', 3, 'minor', '{"atk_pct":0.04}'),
  ('might_1', 'might', null, 1, 'Keen Eye', '+3% critical chance per rank.', 3, 'minor', '{"crit":0.03}'),
  ('might_2', 'might', null, 2, 'Follow-Through', '+6% damage to foes under half HP, per rank.', 3, 'minor', '{"low_dmg":0.06}'),
  ('might_3', 'might', null, 3, 'Heavy Hand', 'Every 4th hit deals 60% more.', 1, 'notable', '{"every4":0.6}'),
  ('might_4', 'might', null, 4, 'Bloodied Fury', '+3% damage for every 10% of its HP it has lost, per rank.', 2, 'minor', '{"bloodied":0.03}'),
  ('might_5', 'might', null, 5, 'Battle Cry', 'Skill, every 4 turns: a mighty blow for 180% damage.', 1, 'skill', '{"sk_battle_cry":1}'),
  ('might_6', 'might', null, 6, 'Executioner', 'Keystone: +40% damage to foes under 30% HP, but 15% less HP.', 1, 'key', '{"exec":0.4,"hp_pct":-0.15}'),
  ('guard_0', 'guard', null, 0, 'Thick Hide', '+5% HP per rank.', 3, 'minor', '{"hp_pct":0.05}'),
  ('guard_1', 'guard', null, 1, 'Braced', '+5% armor per rank.', 3, 'minor', '{"def_pct":0.05}'),
  ('guard_2', 'guard', null, 2, 'Shrug Off', 'Takes 3% less damage per rank.', 3, 'minor', '{"dr":0.03}'),
  ('guard_3', 'guard', null, 3, 'Last Stand', 'Once per fight it stays up at 1 HP instead of falling.', 1, 'notable', '{"last_stand":1}'),
  ('guard_4', 'guard', null, 4, 'Iron Will', 'Takes 6% less magic damage per rank.', 2, 'minor', '{"res":0.06}'),
  ('guard_5', 'guard', null, 5, 'Shield Wall', 'Skill, every 5 turns: mends 25% of its HP and takes the foe''s next blow.', 1, 'skill', '{"sk_shield_wall":1}'),
  ('guard_6', 'guard', null, 6, 'Bulwark Oath', 'Keystone: +40% HP, but 20% less attack.', 1, 'key', '{"hp_pct":0.4,"atk_pct":-0.2}'),
  ('bond_0', 'bond', null, 0, 'Shoulder to Shoulder', '+2% to your attack and spell power per rank while it fights beside you.', 3, 'minor', '{"h_atk_pct":0.02}'),
  ('bond_1', 'bond', null, 1, 'Watchful', '+3% to your armor per rank while it fights beside you.', 3, 'minor', '{"h_def_pct":0.03}'),
  ('bond_2', 'bond', null, 2, 'Shared Breath', 'Heals you 0.5% of your max HP every turn, per rank.', 3, 'minor', '{"heal":0.005}'),
  ('bond_3', 'bond', null, 3, 'Rally', 'While you are under 35% HP it deals 30% more damage.', 1, 'notable', '{"rally":0.3}'),
  ('bond_4', 'bond', null, 4, 'Kinship', '+1% to your critical chance per rank while it fights beside you.', 2, 'minor', '{"h_crit":0.01}'),
  ('bond_5', 'bond', null, 5, 'Oathbond', 'Skill, every 6 turns: takes the foe''s next blow for you and heals you 5%.', 1, 'skill', '{"sk_oathbond":1}'),
  ('bond_6', 'bond', null, 6, 'Soulbound', 'Keystone: 20% of the damage it deals heals you, but it takes 15% more damage.', 1, 'key', '{"leech":0.2,"dr":-0.15}'),
  ('instinct_0', 'instinct', null, 0, 'Quick Feet', '+3% chance to dodge a blow, per rank.', 3, 'minor', '{"dodge":0.03}'),
  ('instinct_1', 'instinct', null, 1, 'Opportunist', '+4% chance to strike twice, per rank.', 3, 'minor', '{"dbl":0.04}'),
  ('instinct_2', 'instinct', null, 2, 'Second Wind', 'Mends 1% of its HP every turn, per rank.', 3, 'minor', '{"regen":0.01}'),
  ('instinct_3', 'instinct', null, 3, 'Ambush', 'Its first hit in a fight deals double.', 1, 'notable', '{"ambush":1}'),
  ('instinct_4', 'instinct', null, 4, 'Flow', '+5% damage while above 70% HP, per rank.', 2, 'minor', '{"flow":0.05}'),
  ('instinct_5', 'instinct', null, 5, 'Blur', 'Skill, every 5 turns: dodges the next 2 blows aimed at it.', 1, 'skill', '{"sk_blur":1}'),
  ('instinct_6', 'instinct', null, 6, 'Frenzy', 'Keystone: each hit adds 4% damage for the rest of the fight, but it loses 2% HP every turn.', 1, 'key', '{"frenzy":0.04}'),
  ('ascendant_0', 'ascendant', null, 0, 'Legend''s Mantle', '+4% to all its stats per rank.', 3, 'minor', '{"all_pct":0.04}'),
  ('ascendant_1', 'ascendant', null, 1, 'Starforged', '+5% damage per rank.', 3, 'minor', '{"dmg_pct":0.05}'),
  ('ascendant_2', 'ascendant', null, 2, 'Undying', '+5% HP per rank.', 3, 'minor', '{"hp_pct":0.05}'),
  ('ascendant_3', 'ascendant', null, 3, 'Mythic Presence', '+10% armor for you and for it.', 1, 'notable', '{"h_def_pct":0.1,"def_pct":0.1}'),
  ('ascendant_4', 'ascendant', null, 4, 'Echo', '+8% chance to strike twice, per rank.', 2, 'minor', '{"dbl":0.08}'),
  ('ascendant_5', 'ascendant', null, 5, 'Avatar', 'Skill: the first time it drops under half HP, it deals double damage for 3 turns.', 1, 'skill', '{"sk_avatar":1}'),
  ('ascendant_6', 'ascendant', null, 6, 'Living Legend', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}'),
  ('cls_warden_a_0', 'class', 'warden', 0, 'Shield Arm', '+4% chance to block half of a blow, per rank.', 3, 'minor', '{"block":0.04}'),
  ('cls_warden_a_1', 'class', 'warden', 1, 'Provoke', 'Foes go for it 50% more often, per rank.', 3, 'minor', '{"taunt_w":0.5}'),
  ('cls_warden_a_2', 'class', 'warden', 2, 'Stonefoot', '+6% HP per rank.', 3, 'minor', '{"hp_pct":0.06}'),
  ('cls_warden_a_3', 'class', 'warden', 3, 'Intercept', 'While you are under 25% HP it takes the foe''s blows for you.', 1, 'notable', '{"intercept":1}'),
  ('cls_warden_a_4', 'class', 'warden', 4, 'Spiked Shield', 'Reflects 3% of the damage it takes, per rank.', 2, 'minor', '{"thorns":0.03}'),
  ('cls_warden_a_5', 'class', 'warden', 5, 'Taunting Shout', 'Skill, every 5 turns: strikes for 120% and takes the foe''s next blow.', 1, 'skill', '{"sk_warden_a":1}'),
  ('cls_warden_a_6', 'class', 'warden', 6, 'Living Wall', 'Keystone: foes always strike it first, but it deals 30% less damage.', 1, 'key', '{"wall":1,"dmg_pct":-0.3}'),
  ('cls_warden_b_0', 'class2', 'warden', 0, 'Weapon Drill', '+4% attack per rank.', 3, 'minor', '{"atk_pct":0.04}'),
  ('cls_warden_b_1', 'class2', 'warden', 1, 'Wide Swings', '+4% chance to strike twice, per rank.', 3, 'minor', '{"dbl":0.04}'),
  ('cls_warden_b_2', 'class2', 'warden', 2, 'Rend', '+10% critical damage per rank.', 3, 'minor', '{"crit_dmg":0.1}'),
  ('cls_warden_b_3', 'class2', 'warden', 3, 'Whirlwind', 'Its second strikes hit as hard as the first.', 1, 'notable', '{"whirl":1}'),
  ('cls_warden_b_4', 'class2', 'warden', 4, 'Relentless', '+5% chance to strike twice, per rank.', 2, 'minor', '{"dbl":0.05}'),
  ('cls_warden_b_5', 'class2', 'warden', 5, 'Cleave', 'Skill, every 4 turns: a sweeping blow for 170% damage.', 1, 'skill', '{"sk_warden_b":1}'),
  ('cls_warden_b_6', 'class2', 'warden', 6, 'Duelist', 'Keystone: 40% more damage to bosses and ambushers, 15% less to everything else.', 1, 'key', '{"duelist":1}'),
  ('cls_arcanist_a_0', 'class', 'arcanist', 0, 'Attunement', '+5% damage per rank.', 3, 'minor', '{"dmg_pct":0.05}'),
  ('cls_arcanist_a_1', 'class', 'arcanist', 1, 'Pierce Ward', 'Ignores 4% of the foe''s resistance per rank.', 3, 'minor', '{"pen":0.04}'),
  ('cls_arcanist_a_2', 'class', 'arcanist', 2, 'Spark', '+3% critical chance per rank.', 3, 'minor', '{"crit":0.03}'),
  ('cls_arcanist_a_3', 'class', 'arcanist', 3, 'Overload', 'Every 5th spell deals double.', 1, 'notable', '{"every5":1}'),
  ('cls_arcanist_a_4', 'class', 'arcanist', 4, 'Focus', '+6% damage to bosses per rank.', 2, 'minor', '{"boss":0.06}'),
  ('cls_arcanist_a_5', 'class', 'arcanist', 5, 'Firestorm', 'Skill, every 5 turns: a storm for 220% damage.', 1, 'skill', '{"sk_arcanist_a":1}'),
  ('cls_arcanist_a_6', 'class', 'arcanist', 6, 'Glass Cannon', 'Keystone: +45% damage, but 30% less HP.', 1, 'key', '{"dmg_pct":0.45,"hp_pct":-0.3}'),
  ('cls_arcanist_b_0', 'class2', 'arcanist', 0, 'Dark Insight', '+4% critical chance per rank.', 3, 'minor', '{"crit":0.04}'),
  ('cls_arcanist_b_1', 'class2', 'arcanist', 1, 'Mana Shield', 'Takes 6% less magic damage per rank.', 3, 'minor', '{"res":0.06}'),
  ('cls_arcanist_b_2', 'class2', 'arcanist', 2, 'Curse Lore', '+6% damage to foes under half HP, per rank.', 3, 'minor', '{"low_dmg":0.06}'),
  ('cls_arcanist_b_3', 'class2', 'arcanist', 3, 'Doom', '+40% damage to foes under 30% HP.', 1, 'notable', '{"exec":0.4}'),
  ('cls_arcanist_b_4', 'class2', 'arcanist', 4, 'Blink', '+4% chance to dodge a blow, per rank.', 2, 'minor', '{"dodge":0.04}'),
  ('cls_arcanist_b_5', 'class2', 'arcanist', 5, 'Hex Bolt', 'Skill, every 4 turns: two hexes for 90% each.', 1, 'skill', '{"sk_arcanist_b":1}'),
  ('cls_arcanist_b_6', 'class2', 'arcanist', 6, 'Pact of Ash', 'Keystone: 15% of its damage heals you, but it has 20% less HP.', 1, 'key', '{"leech":0.15,"hp_pct":-0.2}'),
  ('cls_ranger_a_0', 'class', 'ranger', 0, 'Steady Aim', '+4% critical chance per rank.', 3, 'minor', '{"crit":0.04}'),
  ('cls_ranger_a_1', 'class', 'ranger', 1, 'Barbed Arrows', '+10% critical damage per rank.', 3, 'minor', '{"crit_dmg":0.1}'),
  ('cls_ranger_a_2', 'class', 'ranger', 2, 'Volley', '+4% chance to loose a second arrow, per rank.', 3, 'minor', '{"dbl":0.04}'),
  ('cls_ranger_a_3', 'class', 'ranger', 3, 'Pin Down', 'Its critical hits deal 50% more.', 1, 'notable', '{"crit_dmg":0.5}'),
  ('cls_ranger_a_4', 'class', 'ranger', 4, 'Big Game', '+6% damage to bosses per rank.', 2, 'minor', '{"boss":0.06}'),
  ('cls_ranger_a_5', 'class', 'ranger', 5, 'Rain of Arrows', 'Skill, every 4 turns: three arrows for 70% each.', 1, 'skill', '{"sk_ranger_a":1}'),
  ('cls_ranger_a_6', 'class', 'ranger', 6, 'Sniper', 'Keystone: its first shot in a fight deals 150% more, but its other shots 10% less.', 1, 'key', '{"sniper":1}'),
  ('cls_ranger_b_0', 'class2', 'ranger', 0, 'Light Step', '+3% chance to dodge a blow, per rank.', 3, 'minor', '{"dodge":0.03}'),
  ('cls_ranger_b_1', 'class2', 'ranger', 1, 'Hunter', '+4% attack per rank.', 3, 'minor', '{"atk_pct":0.04}'),
  ('cls_ranger_b_2', 'class2', 'ranger', 2, 'Cut Deep', '+6% damage to foes under half HP, per rank.', 3, 'minor', '{"low_dmg":0.06}'),
  ('cls_ranger_b_3', 'class2', 'ranger', 3, 'From the Shadows', 'Its first hit in a fight deals double.', 1, 'notable', '{"ambush":1}'),
  ('cls_ranger_b_4', 'class2', 'ranger', 4, 'Twin Blades', '+5% chance to strike twice, per rank.', 2, 'minor', '{"dbl":0.05}'),
  ('cls_ranger_b_5', 'class2', 'ranger', 5, 'Ambush Strike', 'Skill, every 4 turns: a hidden strike for 170% damage.', 1, 'skill', '{"sk_ranger_b":1}'),
  ('cls_ranger_b_6', 'class2', 'ranger', 6, 'Predator', 'Keystone: +40% damage to foes under 30% HP, but 10% less HP.', 1, 'key', '{"exec":0.4,"hp_pct":-0.1}'),
  ('cls_priest_a_0', 'class', 'priest', 0, 'Soothing Hands', 'Heals you 0.4% of your max HP more every turn, per rank.', 3, 'minor', '{"heal":0.004}'),
  ('cls_priest_a_1', 'class', 'priest', 1, 'Blessed Lore', 'Its healing is 10% stronger per rank.', 3, 'minor', '{"heal_mult":0.1}'),
  ('cls_priest_a_2', 'class', 'priest', 2, 'Sanctuary', '+3% to your armor per rank while it fights beside you.', 3, 'minor', '{"h_def_pct":0.03}'),
  ('cls_priest_a_3', 'class', 'priest', 3, 'Second Breath', 'Once per fight, when you drop under 30% HP, it heals you 20%.', 1, 'notable', '{"second_breath":0.2}'),
  ('cls_priest_a_4', 'class', 'priest', 4, 'Grace', 'Mends 1% of its own HP every turn, per rank.', 2, 'minor', '{"regen":0.01}'),
  ('cls_priest_a_5', 'class', 'priest', 5, 'Mass Mend', 'Skill, every 5 turns: heals you 12% of your max HP.', 1, 'skill', '{"sk_priest_a":1}'),
  ('cls_priest_a_6', 'class', 'priest', 6, 'Martyr', 'Keystone: once per fight, when you drop under 25% HP, it heals you 35% and falls itself.', 1, 'key', '{"martyr":0.35}'),
  ('cls_priest_b_0', 'class2', 'priest', 0, 'Holy Fire', '+5% damage per rank.', 3, 'minor', '{"dmg_pct":0.05}'),
  ('cls_priest_b_1', 'class2', 'priest', 1, 'Judgement', '+6% damage to bosses per rank.', 3, 'minor', '{"boss":0.06}'),
  ('cls_priest_b_2', 'class2', 'priest', 2, 'Zeal', '+3% critical chance per rank.', 3, 'minor', '{"crit":0.03}'),
  ('cls_priest_b_3', 'class2', 'priest', 3, 'Wrath', 'Every 4th hit deals 60% more.', 1, 'notable', '{"every4":0.6}'),
  ('cls_priest_b_4', 'class2', 'priest', 4, 'Blessed Armor', 'Takes 6% less magic damage per rank.', 2, 'minor', '{"res":0.06}'),
  ('cls_priest_b_5', 'class2', 'priest', 5, 'Smite', 'Skill, every 4 turns: holy light for 180% damage.', 1, 'skill', '{"sk_priest_b":1}'),
  ('cls_priest_b_6', 'class2', 'priest', 6, 'Crusade', 'Keystone: +35% damage, but its healing is halved.', 1, 'key', '{"dmg_pct":0.35,"heal_mult":-0.5}'),
  ('cls_monk_a_0', 'class', 'monk', 0, 'Still Mind', '+3% chance to dodge a blow, per rank.', 3, 'minor', '{"dodge":0.03}'),
  ('cls_monk_a_1', 'class', 'monk', 1, 'Breathwork', 'Mends 1% of its HP every turn, per rank.', 3, 'minor', '{"regen":0.01}'),
  ('cls_monk_a_2', 'class', 'monk', 2, 'Iron Skin', 'Takes 3% less damage per rank.', 3, 'minor', '{"dr":0.03}'),
  ('cls_monk_a_3', 'class', 'monk', 3, 'Unbroken', 'Once per fight it stays up at 1 HP instead of falling.', 1, 'notable', '{"last_stand":1}'),
  ('cls_monk_a_4', 'class', 'monk', 4, 'Centered', '+5% damage while above 70% HP, per rank.', 2, 'minor', '{"flow":0.05}'),
  ('cls_monk_a_5', 'class', 'monk', 5, 'Inner Calm', 'Skill, every 5 turns: dodges the next 2 blows aimed at it.', 1, 'skill', '{"sk_monk_a":1}'),
  ('cls_monk_a_6', 'class', 'monk', 6, 'Empty Hand', 'Keystone: +15% chance to dodge, but 15% less HP.', 1, 'key', '{"dodge":0.15,"hp_pct":-0.15}'),
  ('cls_monk_b_0', 'class2', 'monk', 0, 'Swift Fists', '+4% chance to strike twice, per rank.', 3, 'minor', '{"dbl":0.04}'),
  ('cls_monk_b_1', 'class2', 'monk', 1, 'Pressure Points', '+3% critical chance per rank.', 3, 'minor', '{"crit":0.03}'),
  ('cls_monk_b_2', 'class2', 'monk', 2, 'Momentum', '+4% attack per rank.', 3, 'minor', '{"atk_pct":0.04}'),
  ('cls_monk_b_3', 'class2', 'monk', 3, 'Flurry', 'Its second strikes hit as hard as the first.', 1, 'notable', '{"whirl":1}'),
  ('cls_monk_b_4', 'class2', 'monk', 4, 'Tiger Stance', '+10% critical damage per rank.', 2, 'minor', '{"crit_dmg":0.1}'),
  ('cls_monk_b_5', 'class2', 'monk', 5, 'Hundred Fists', 'Skill, every 4 turns: five quick blows for 40% each.', 1, 'skill', '{"sk_monk_b":1}'),
  ('cls_monk_b_6', 'class2', 'monk', 6, 'Storm of Blows', 'Keystone: each hit adds 4% damage for the rest of the fight, but it loses 2% HP every turn.', 1, 'key', '{"frenzy":0.04}'),
  ('cls_necromancer_a_0', 'class', 'necromancer', 0, 'Grave Chill', '+5% damage per rank.', 3, 'minor', '{"dmg_pct":0.05}'),
  ('cls_necromancer_a_1', 'class', 'necromancer', 1, 'Bone Armor', '+5% armor per rank.', 3, 'minor', '{"def_pct":0.05}'),
  ('cls_necromancer_a_2', 'class', 'necromancer', 2, 'Life Tap', '3% of its damage heals you, per rank.', 3, 'minor', '{"leech":0.03}'),
  ('cls_necromancer_a_3', 'class', 'necromancer', 3, 'Deathless', 'Once per fight it stays up at 1 HP instead of falling.', 1, 'notable', '{"last_stand":1}'),
  ('cls_necromancer_a_4', 'class', 'necromancer', 4, 'Ghoulish Vigor', 'Mends 1% of its HP every turn, per rank.', 2, 'minor', '{"regen":0.01}'),
  ('cls_necromancer_a_5', 'class', 'necromancer', 5, 'Soul Drain', 'Skill, every 5 turns: drains the foe for 150% damage and heals you 5%.', 1, 'skill', '{"sk_necromancer_a":1}'),
  ('cls_necromancer_a_6', 'class', 'necromancer', 6, 'Lich Pact', 'Keystone: 20% of the damage it deals heals you, but it takes 15% more damage.', 1, 'key', '{"leech":0.2,"dr":-0.15}'),
  ('cls_necromancer_b_0', 'class2', 'necromancer', 0, 'Rot', '+6% damage to foes under half HP, per rank.', 3, 'minor', '{"low_dmg":0.06}'),
  ('cls_necromancer_b_1', 'class2', 'necromancer', 1, 'Blight', 'Ignores 4% of the foe''s resistance per rank.', 3, 'minor', '{"pen":0.04}'),
  ('cls_necromancer_b_2', 'class2', 'necromancer', 2, 'Contagion', '+3% critical chance per rank.', 3, 'minor', '{"crit":0.03}'),
  ('cls_necromancer_b_3', 'class2', 'necromancer', 3, 'Death Mark', '+40% damage to foes under 30% HP.', 1, 'notable', '{"exec":0.4}'),
  ('cls_necromancer_b_4', 'class2', 'necromancer', 4, 'Carrion', '+6% damage to bosses per rank.', 2, 'minor', '{"boss":0.06}'),
  ('cls_necromancer_b_5', 'class2', 'necromancer', 5, 'Plague Burst', 'Skill, every 5 turns: a burst of plague for 200% damage.', 1, 'skill', '{"sk_necromancer_b":1}'),
  ('cls_necromancer_b_6', 'class2', 'necromancer', 6, 'Pestilence', 'Keystone: +45% damage, but 30% less HP.', 1, 'key', '{"dmg_pct":0.45,"hp_pct":-0.3}'),
  ('cls_druid_a_0', 'class', 'druid', 0, 'Oak Skin', '+5% HP per rank.', 3, 'minor', '{"hp_pct":0.05}'),
  ('cls_druid_a_1', 'class', 'druid', 1, 'Verdant Touch', 'Heals you 0.4% of your max HP every turn, per rank.', 3, 'minor', '{"heal":0.004}'),
  ('cls_druid_a_2', 'class', 'druid', 2, 'Regrowth', 'Mends 1% of its HP every turn, per rank.', 3, 'minor', '{"regen":0.01}'),
  ('cls_druid_a_3', 'class', 'druid', 3, 'Lifebloom', 'Once per fight, when you drop under 30% HP, it heals you 20%.', 1, 'notable', '{"second_breath":0.2}'),
  ('cls_druid_a_4', 'class', 'druid', 4, 'Bark Ward', '+3% to your armor per rank while it fights beside you.', 2, 'minor', '{"h_def_pct":0.03}'),
  ('cls_druid_a_5', 'class', 'druid', 5, 'Rejuvenate', 'Skill, every 5 turns: heals you 10% and itself 15%.', 1, 'skill', '{"sk_druid_a":1}'),
  ('cls_druid_a_6', 'class', 'druid', 6, 'Heart of the Grove', 'Keystone: its healing is 50% stronger, but it deals 25% less damage.', 1, 'key', '{"heal_mult":0.5,"dmg_pct":-0.25}'),
  ('cls_druid_b_0', 'class2', 'druid', 0, 'Thorn Hide', 'Reflects 3% of the damage it takes, per rank.', 3, 'minor', '{"thorns":0.03}'),
  ('cls_druid_b_1', 'class2', 'druid', 1, 'Wild Growth', '+4% attack per rank.', 3, 'minor', '{"atk_pct":0.04}'),
  ('cls_druid_b_2', 'class2', 'druid', 2, 'Briar Patch', 'Takes 3% less damage per rank.', 3, 'minor', '{"dr":0.03}'),
  ('cls_druid_b_3', 'class2', 'druid', 3, 'Feral Rage', 'While you are under 35% HP it deals 30% more damage.', 1, 'notable', '{"rally":0.3}'),
  ('cls_druid_b_4', 'class2', 'druid', 4, 'Venom Barbs', '+3% critical chance per rank.', 2, 'minor', '{"crit":0.03}'),
  ('cls_druid_b_5', 'class2', 'druid', 5, 'Bramble Lash', 'Skill, every 4 turns: two lashes for 100% each.', 1, 'skill', '{"sk_druid_b":1}'),
  ('cls_druid_b_6', 'class2', 'druid', 6, 'Thornwall', 'Keystone: reflects 20% more damage and foes go for it more, but 20% less attack.', 1, 'key', '{"thorns":0.2,"taunt_w":1,"atk_pct":-0.2}'),
  ('cls_bard_a_0', 'class', 'bard', 0, 'Inspiring Tune', '+2% to your attack and spell power per rank while it fights beside you.', 3, 'minor', '{"h_atk_pct":0.02}'),
  ('cls_bard_a_1', 'class', 'bard', 1, 'Ballad of Steel', '+3% to your armor per rank while it fights beside you.', 3, 'minor', '{"h_def_pct":0.03}'),
  ('cls_bard_a_2', 'class', 'bard', 2, 'Lucky Verse', '+1% to your critical chance per rank while it fights beside you.', 3, 'minor', '{"h_crit":0.01}'),
  ('cls_bard_a_3', 'class', 'bard', 3, 'Encore', 'While you are under 35% HP it deals 30% more damage.', 1, 'notable', '{"rally":0.3}'),
  ('cls_bard_a_4', 'class', 'bard', 4, 'Soothing Song', 'Heals you 0.4% of your max HP every turn, per rank.', 2, 'minor', '{"heal":0.004}'),
  ('cls_bard_a_5', 'class', 'bard', 5, 'Rousing Ballad', 'Skill, every 5 turns: heals you 6% and lifts your spirit.', 1, 'skill', '{"sk_bard_a":1}'),
  ('cls_bard_a_6', 'class', 'bard', 6, 'Anthem', 'Keystone: doubles what its Troubadour songs give you, but it deals 30% less damage.', 1, 'key', '{"anthem":1,"dmg_pct":-0.3}'),
  ('cls_bard_b_0', 'class2', 'bard', 0, 'Sharp Tongue', '+4% attack per rank.', 3, 'minor', '{"atk_pct":0.04}'),
  ('cls_bard_b_1', 'class2', 'bard', 1, 'Mocking Verse', '+3% critical chance per rank.', 3, 'minor', '{"crit":0.03}'),
  ('cls_bard_b_2', 'class2', 'bard', 2, 'Drumbeat', '+4% chance to strike twice, per rank.', 3, 'minor', '{"dbl":0.04}'),
  ('cls_bard_b_3', 'class2', 'bard', 3, 'Crescendo', 'Every 4th hit deals 60% more.', 1, 'notable', '{"every4":0.6}'),
  ('cls_bard_b_4', 'class2', 'bard', 4, 'Dissonance', 'Ignores 4% of the foe''s resistance per rank.', 2, 'minor', '{"pen":0.04}'),
  ('cls_bard_b_5', 'class2', 'bard', 5, 'Cutting Verse', 'Skill, every 4 turns: a cruel verse for 170% damage.', 1, 'skill', '{"sk_bard_b":1}'),
  ('cls_bard_b_6', 'class2', 'bard', 6, 'Saga of Heroes', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}')
on conflict (id) do update set branch = excluded.branch, cls = excluded.cls, depth = excluded.depth, name = excluded.name,
  descr = excluded.descr, max_rank = excluded.max_rank, kind = excluded.kind, fx = excluded.fx;

create table if not exists public.companion_branches (
  cls    text not null,
  branch text not null,
  title  text not null,
  primary key (cls, branch)
);
alter table public.companion_branches enable row level security;
drop policy if exists "content is public" on public.companion_branches;
create policy "content is public" on public.companion_branches for select using (true);
grant select on public.companion_branches to anon, authenticated;
insert into public.companion_branches (cls, branch, title) values
('warden', 'class', 'Bulwark'),
  ('warden', 'class2', 'Warlord'),
  ('arcanist', 'class', 'Elementalist'),
  ('arcanist', 'class2', 'Occultist'),
  ('ranger', 'class', 'Marksman'),
  ('ranger', 'class2', 'Stalker'),
  ('priest', 'class', 'Shepherd'),
  ('priest', 'class2', 'Purifier'),
  ('monk', 'class', 'Sage'),
  ('monk', 'class2', 'Striker'),
  ('necromancer', 'class', 'Bonecaller'),
  ('necromancer', 'class2', 'Plaguebringer'),
  ('druid', 'class', 'Wildheart'),
  ('druid', 'class2', 'Thornspeaker'),
  ('bard', 'class', 'Troubadour'),
  ('bard', 'class2', 'Skald')
on conflict (cls, branch) do update set title = excluded.title;

-- Every mercenary has a class; 5 new ones bring the classes the tavern lacked.
alter table public.mercenaries add column if not exists cls text;
insert into public.mercenaries (id, name, icon, role, dmg_type, verb, hp_share, atk_share, def_share, heal_pct, taunt, min_level, base_cost, level_cost, blurb, sort) values
  ('temple_acolyte', 'Temple Acolyte', '✚', 'healer',  'arcane',   'smites',  0.40, 0.20, 0.30, 0.035, false,  4, 1000, 280, 'Sworn to the Dawn Chapel. Prays loudly, mends quietly.', 11),
  ('wandering_bard', 'Wandering Bard', '🎻', 'archer',  'physical', 'mocks',   0.40, 0.40, 0.30, 0.01,  false,  5, 1200, 320, 'Sings of your deeds, mostly true. The foes hate the chorus.', 12),
  ('wandering_monk', 'Wandering Monk', '👊', 'fighter', 'physical', 'strikes', 0.50, 0.45, 0.40, 0,     false,  7, 1400, 360, 'Walked here barefoot from the mountain monasteries. Hits like a falling bell.', 13),
  ('grave_scholar',  'Grave Scholar',  '💀', 'mage',    'shadow',   'withers', 0.35, 0.55, 0.25, 0,     false, 12, 2800, 520, 'Reads the dead like books. The books read back.', 14),
  ('grove_keeper',   'Grove Keeper',   '🌳', 'healer',  'poison',   'lashes',  0.55, 0.35, 0.45, 0.03,  false, 18, 4800, 800, 'Speaks for the old woods and brings a little of them into every fight.', 15)
on conflict (id) do nothing;
update public.mercenaries set cls = case id
  when 'sellsword' then 'warden' when 'shieldmaiden' then 'warden' when 'veteran_knight' then 'warden' when 'thorn_exile' then 'warden'
  when 'hedge_archer' then 'ranger' when 'shadowblade' then 'ranger'
  when 'ember_adept' then 'arcanist' when 'frost_seer' then 'arcanist' when 'storm_caller' then 'arcanist'
  when 'hedge_witch' then 'druid' when 'grove_keeper' then 'druid'
  when 'temple_acolyte' then 'priest' when 'wandering_monk' then 'monk' when 'grave_scholar' then 'necromancer'
  when 'wandering_bard' then 'bard' else coalesce(cls, 'warden') end;

-- Oath materials: only in dungeons. A guardian drops 1-2 of its band and maybe one of the band below.
alter table public.resources drop constraint if exists resources_kind_check;
alter table public.resources add constraint resources_kind_check check (kind = any (array['ore', 'gem', 'wood', 'herb', 'hide',
  'ingot', 'cutgem', 'plank', 'leather', 'essence', 'food', 'oath']));
insert into public.resources (id, name, kind, tier, value, sort) values
  ('oath_1', 'Fealty Shard',        'oath', 1, 40,   901),
  ('oath_2', 'Oathstone',           'oath', 4, 150,  902),
  ('oath_3', 'Heartbound Ember',    'oath', 7, 500,  903),
  ('oath_4', 'Kingsworn Seal',      'oath', 8, 1500, 904),
  ('oath_5', 'Thornfather''s Tear', 'oath', 9, 5000, 905)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, tier = excluded.tier, value = excluded.value, sort = excluded.sort;

-- The Oath band of a dungeon monster (by its level), 0 outside dungeons.
create or replace function public.oath_band(p_level int) returns int language sql immutable as $$
  select case when p_level >= 55 then 5 when p_level >= 42 then 4 when p_level >= 30 then 3 when p_level >= 15 then 2 else 1 end
$$;
create or replace function public.oath_drop_many(cid uuid, p_monster text, n int) returns int
language plpgsql security definer set search_path = public as $$
declare m record; band int; got1 int := 0; got0 int := 0; fl int;
begin
  if n <= 0 then return 0; end if;
  select mo.level, mo.kind, z.floor into m
    from public.monsters mo join public.zones z on z.id = mo.zone_id
   where mo.id = p_monster and z.dungeon is not null;
  if m.level is null then return 0; end if;
  band := public.oath_band(m.level);
  fl := coalesce(m.floor, 1);
  if m.kind = 'boss' then
    select count(*) + count(*) filter (where random() < 0.5 + 0 * g) into got1 from generate_series(1, n) g;
    if band > 1 then select count(*) filter (where random() < 0.4 + 0 * g) into got0 from generate_series(1, n) g; end if;
  else
    select count(*) filter (where random() < 0.05 + 0.01 * fl + 0 * g) into got1 from generate_series(1, n) g;
  end if;
  if got1 > 0 then got1 := public.res_add(cid, 'oath_' || band, got1); end if;
  if got0 > 0 then got0 := public.res_add(cid, 'oath_' || (band - 1), got0); end if;
  return got1 + got0;
end $$;

create or replace function public.battle_oath_drop() returns trigger
language plpgsql security definer set search_path = public as $$
declare got int; band int;
begin
  if old.status <> 'active' or new.status <> 'won' or new.settlement_id is not null then return new; end if;
  got := public.oath_drop_many(new.character_id, new.monster_id, 1);
  if got > 0 and new.mode <> 'auto' then
    band := public.oath_band(coalesce(new.monster_level, 1));
    perform public.write_log(new.character_id, 'loot', format('You find an Oath material in the dungeon: %s.',
      (select name from public.resources where id = 'oath_' || band)));
  end if;
  return new;
end $$;
drop trigger if exists battle_oath_drop on public.battles;
create trigger battle_oath_drop after update of status on public.battles
  for each row execute function public.battle_oath_drop();

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Companion rows
-- ---------------------------------------------------------------------------------------------------------------
alter table public.character_companions add column if not exists rarity text not null default 'common' references public.companion_rarities(id);
alter table public.character_companions add column if not exists xp bigint not null default 0;
alter table public.character_companions add column if not exists tree jsonb not null default '{}'::jsonb;

-- Existing companions: the lowest rarity whose cap fits their level (run once: only rows still at default).
update public.character_companions cc set rarity = (select r.id from public.companion_rarities r where r.cap >= cc.level order by r.sort limit 1)
 where cc.rarity = 'common' and cc.level > 20;

create table if not exists public.tavern_boards (
  character_id uuid primary key references public.characters(id) on delete cascade,
  rolled_at    timestamptz not null default now(),
  recruits     jsonb not null default '[]'::jsonb   -- [{merc, rarity, name, taken}]
);
alter table public.tavern_boards enable row level security;
drop policy if exists "own board" on public.tavern_boards;
create policy "own board" on public.tavern_boards for select
  using (character_id in (select id from public.characters where user_id = auth.uid()));
grant select on public.tavern_boards to authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Numbers
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.fxn(fx jsonb, k text) returns numeric language sql immutable as $$
  select coalesce((fx ->> k)::numeric, 0)
$$;
create or replace function public.companion_board_hours() returns numeric language sql immutable as $$ select 6::numeric $$;
create or replace function public.companion_reroll_cost(p_level int) returns bigint language sql immutable as $$
  select (25 * greatest(1, p_level))::bigint
$$;
create or replace function public.companion_reset_cost(p_level int) returns bigint language sql immutable as $$
  select (10 * greatest(1, p_level))::bigint
$$;
create or replace function public.companion_spent(p_tree jsonb) returns int language sql immutable as $$
  select coalesce(sum(v::int), 0)::int from jsonb_each_text(coalesce(p_tree, '{}'::jsonb)) t(k, v)
$$;

-- Summed effects of a companion's tree: {effect: value}.
create or replace function public.companion_fx(p_tree jsonb) returns jsonb
language plpgsql stable set search_path = public as $$
declare out jsonb;
begin
  select coalesce(jsonb_object_agg(q.k, q.v), '{}'::jsonb) into out
    from (select e.key as k, sum(e.value::numeric * t.v::int) as v
            from jsonb_each_text(coalesce(p_tree, '{}'::jsonb)) t(id, v)
            join public.companion_nodes n on n.id = t.id
            cross join lateral jsonb_each_text(n.fx) e
           group by e.key) q;
  return out;
end $$;

-- Companion XP: the same curve as heroes, never past the rarity's cap or the hero's level.
create or replace function public.companion_give_xp(p_id bigint, amount bigint) returns int
language plpgsql security definer set search_path = public as $$
declare cc public.character_companions; top int; gained int := 0;
begin
  if amount is null or amount <= 0 then return 0; end if;
  select * into cc from public.character_companions where id = p_id for update;
  if cc.id is null then return 0; end if;
  top := least((select cap from public.companion_rarities where id = cc.rarity),
               (select level from public.characters where id = cc.character_id));
  cc.xp := cc.xp + amount;
  while cc.level < top and cc.xp >= public.xp_to_next(cc.level) loop
    cc.xp := cc.xp - public.xp_to_next(cc.level);
    cc.level := cc.level + 1;
    gained := gained + 1;
  end loop;
  if cc.level >= top then cc.xp := least(cc.xp, public.xp_to_next(cc.level)); end if;
  update public.character_companions set xp = cc.xp, level = cc.level where id = cc.id;
  if gained > 0 then
    perform public.write_log(cc.character_id, 'level', format('%s reached level %s.', cc.name, cc.level));
  end if;
  return gained;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Companions in battle
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.hired_pets(cid uuid, h jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare lvl int; mhp numeric; atk numeric; df numeric; out jsonb := '[]'::jsonb; r record; lf numeric; hp int; fx jsonb; mu numeric;
begin
  select level into lvl from public.characters where id = cid;
  if lvl is null then return out; end if;
  mhp := greatest(1, coalesce((h ->> 'max_hp')::numeric, 1));
  atk := greatest(1, coalesce((h ->> 'atk')::numeric, 1));
  df := greatest(0, coalesce((h ->> 'def')::numeric, 0));
  for r in select cc.id as cid2, cc.name as cname, cc.level as clevel, cc.rarity, cc.tree, cr.mult as rmult, m.*
             from public.character_companions cc
             join public.mercenaries m on m.id = cc.merc_id
             join public.companion_rarities cr on cr.id = cc.rarity
            where cc.character_id = cid and cc.active order by cc.id loop
    fx := public.companion_fx(r.tree);
    lf := least(1, (r.clevel + 5)::numeric / (lvl + 5));
    mu := r.rmult * (1 + public.fxn(fx, 'all_pct'));
    hp := greatest(1, least(1000000000, round(mhp * r.hp_share * lf * mu * greatest(0.1, 1 + public.fxn(fx, 'hp_pct')))))::int;
    out := out || jsonb_build_array(jsonb_build_object(
      'id', 'hired_' || r.cid2, 'name', r.cname, 'icon', r.icon, 'verb', r.verb, 'kind', 'companion', 'hired', true,
      'role', r.role, 'cls', r.cls, 'rarity', r.rarity, 'hp', hp, 'max_hp', hp, 'power', round(r.atk_share * lf * mu, 3),
      'atk', least(1e9, round(atk * r.atk_share * lf * mu * greatest(0, 1 + public.fxn(fx, 'atk_pct')))),
      'def', least(100000, round(df * r.def_share * lf * mu * greatest(0, 1 + public.fxn(fx, 'def_pct'))))::int,
      'dtype', r.dmg_type,
      'heal', round(r.heal_pct * (1 + public.fxn(fx, 'heal_mult')) + public.fxn(fx, 'heal') * (1 + public.fxn(fx, 'heal_mult')), 4),
      'taunt', r.taunt or public.fxn(fx, 'wall') > 0,
      'leech', nullif(public.fxn(fx, 'leech'), 0),
      'fx', fx));
  end loop;
  return out;
end $$;
revoke execute on function public.hired_pets(uuid, jsonb) from public, anon, authenticated;

-- Bond nodes lift the hero while the companion fights beside them.
create or replace function public.battle_pets_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare ha numeric; hd numeric; hc numeric;
begin
  if new.pets is null or new.pets = '[]'::jsonb then
    new.pets := public.hero_pets(new.hero) || public.hired_pets(new.character_id, new.hero);
    if (coalesce((new.hero ->> 'ally_dmg')::numeric, 0) > 0 or coalesce((new.hero ->> 'ally_hp')::numeric, 0) > 0)
       and jsonb_array_length(new.pets) > 0 then
      new.pets := (select jsonb_agg(public.pet_boost(p, new.hero) order by i) from jsonb_array_elements(new.pets) with ordinality e(p, i));
    end if;
    select coalesce(sum(public.fxn(e.p -> 'fx', 'h_atk_pct') * (1 + public.fxn(e.p -> 'fx', 'anthem'))), 0),
           coalesce(sum(public.fxn(e.p -> 'fx', 'h_def_pct') * (1 + public.fxn(e.p -> 'fx', 'anthem'))), 0),
           coalesce(sum(public.fxn(e.p -> 'fx', 'h_crit') * (1 + public.fxn(e.p -> 'fx', 'anthem'))), 0)
      into ha, hd, hc
      from jsonb_array_elements(coalesce(new.pets, '[]'::jsonb)) e(p) where e.p ? 'fx';
    if ha > 0 or hd > 0 or hc > 0 then
      new.hero := new.hero || jsonb_strip_nulls(jsonb_build_object(
        'atk', case when ha > 0 and new.hero ? 'atk' then round((new.hero ->> 'atk')::numeric * (1 + ha)) end,
        'matk', case when ha > 0 and new.hero ? 'matk' then round((new.hero ->> 'matk')::numeric * (1 + ha)) end,
        'def', case when hd > 0 and new.hero ? 'def' then round((new.hero ->> 'def')::numeric * (1 + hd)) end,
        'crit', case when hc > 0 then round(coalesce((new.hero ->> 'crit')::numeric, 0) + hc, 4) end));
    end if;
  end if;
  return new;
end $$;

-- Companion skills: {every, kind, mult, n, pct, name}. kind: blow (n blows of mult), challenge (blow + takes the
-- next blow), wall (mends itself 25% + takes the next blow), guard (takes the next blow + heals the hero pct),
-- mend (heals the hero pct, itself self_pct), drain (blow + heals the hero pct), blur, avatar.
create table if not exists public.companion_skills (
  id text primary key, every int not null, kind text not null, mult numeric, n int, pct numeric, self_pct numeric, name text not null
);
alter table public.companion_skills enable row level security;
drop policy if exists "content is public" on public.companion_skills;
create policy "content is public" on public.companion_skills for select using (true);
grant select on public.companion_skills to anon, authenticated;
insert into public.companion_skills (id, every, kind, mult, n, pct, self_pct, name) values
    ('battle_cry', 4, 'blow', 1.8, 1, null, null, 'Battle Cry'),
    ('shield_wall', 5, 'wall', null, null, null, null, 'Shield Wall'),
    ('oathbond', 6, 'guard', null, null, 0.05, null, 'Oathbond'),
    ('blur', 5, 'blur', null, null, null, null, 'Blur'),
    ('avatar', 0, 'avatar', null, null, null, null, 'Avatar'),
    ('warden_a', 5, 'challenge', 1.2, 1, null, null, 'Taunting Shout'),
    ('warden_b', 4, 'blow', 1.7, 1, null, null, 'Cleave'),
    ('arcanist_a', 5, 'blow', 2.2, 1, null, null, 'Firestorm'),
    ('arcanist_b', 4, 'blow', 0.9, 2, null, null, 'Hex Bolt'),
    ('ranger_a', 4, 'blow', 0.7, 3, null, null, 'Rain of Arrows'),
    ('ranger_b', 4, 'blow', 1.7, 1, null, null, 'Ambush Strike'),
    ('priest_a', 5, 'mend', null, null, 0.12, null, 'Mass Mend'),
    ('priest_b', 4, 'blow', 1.8, 1, null, null, 'Smite'),
    ('monk_a', 5, 'blur', null, null, null, null, 'Inner Calm'),
    ('monk_b', 4, 'blow', 0.4, 5, null, null, 'Hundred Fists'),
    ('necromancer_a', 5, 'drain', 1.5, 1, 0.05, null, 'Soul Drain'),
    ('necromancer_b', 5, 'blow', 2.0, 1, null, null, 'Plague Burst'),
    ('druid_a', 5, 'mend', null, null, 0.1, 0.15, 'Rejuvenate'),
    ('druid_b', 4, 'blow', 1.0, 2, null, null, 'Bramble Lash'),
    ('bard_a', 5, 'mend', null, null, 0.06, null, 'Rousing Ballad'),
    ('bard_b', 4, 'blow', 1.7, 1, null, null, 'Cutting Verse')
on conflict (id) do update set every = excluded.every, kind = excluded.kind, mult = excluded.mult, n = excluded.n,
  pct = excluded.pct, self_pct = excluded.self_pct, name = excluded.name;
create or replace function public.companion_skill(sk text) returns jsonb
language plpgsql stable set search_path = public as $$
begin
  return coalesce((select to_jsonb(cs) from public.companion_skills cs where cs.id = sk),
                  jsonb_build_object('every', 5, 'kind', 'blow', 'mult', 1.5, 'n', 1, 'name', sk));
end $$;

-- One blow from a companion: damage with its tree's multipliers. Kills go through battle_m_down.
create or replace function public.companion_blow(inout b public.battles, inout p jsonb, mult numeric, first_hit boolean)
language plpgsql security definer set search_path = public as $$
declare fx jsonb := coalesce(p -> 'fx', '{}'::jsonb); dt text := coalesce(p ->> 'dtype', 'physical'); r numeric; m numeric := mult;
        mx numeric := greatest(1, coalesce((p ->> 'max_hp')::numeric, 1)); hp numeric := coalesce((p ->> 'hp')::numeric, 0);
        hc int; crit boolean; dmg int; lch int; lbl text := public.pet_label(p);
begin
  if b.status <> 'active' or b.monster_hp <= 0 then return; end if;
  r := public.m_res(b, dt);
  if r > 0 then r := greatest(0, r - public.fxn(fx, 'pen')); end if;
  m := m * greatest(0.1, 1 + public.fxn(fx, 'dmg_pct'));
  if b.kind = 'boss' then m := m * (1 + public.fxn(fx, 'boss')); end if;
  if public.fxn(fx, 'duelist') > 0 then m := m * case when b.kind in ('boss', 'aggressive') then 1.4 else 0.85 end; end if;
  if b.monster_hp < b.monster_max_hp * 0.5 then m := m * (1 + public.fxn(fx, 'low_dmg')); end if;
  if b.monster_hp < b.monster_max_hp * 0.3 then m := m * (1 + public.fxn(fx, 'exec')); end if;
  m := m * (1 + public.fxn(fx, 'bloodied') * floor(10 * (1 - hp / mx)));
  if hp > mx * 0.7 then m := m * (1 + public.fxn(fx, 'flow')); end if;
  if b.hero_hp < b.hero_max_hp * 0.35 then m := m * (1 + public.fxn(fx, 'rally')); end if;
  if coalesce((p ->> 'av')::int, 0) > 0 then m := m * 2; end if;
  if first_hit then
    hc := coalesce((p ->> 'hc')::int, 0) + 1;
    p := p || jsonb_build_object('hc', hc);
    if hc = 1 then
      m := m * (1 + public.fxn(fx, 'ambush')) * case when public.fxn(fx, 'sniper') > 0 then 2.5 else 1 end;
    elsif public.fxn(fx, 'sniper') > 0 then
      m := m * 0.9;
    end if;
    if hc % 4 = 0 then m := m * (1 + public.fxn(fx, 'every4')); end if;
    if hc % 5 = 0 then m := m * (1 + public.fxn(fx, 'every5')); end if;
    m := m * (1 + public.fxn(fx, 'frenzy') * least(25, hc - 1));
  end if;
  crit := random() < least(0.75, public.fxn(fx, 'crit'));
  if crit then m := m * (1.5 + public.fxn(fx, 'crit_dmg')); end if;
  dmg := greatest(1, round(least(1e9, coalesce((p ->> 'atk')::numeric, 1) * m * (0.85 + random() * 0.3) * (1 - r))))::int;
  b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + least(dmg, b.monster_hp))::int;
  b.monster_hp := greatest(0, b.monster_hp - dmg);
  if crit then
    b.log := b.log || public.log_ev(b.turn, 'pet', 'l_cmp_crit', jsonb_build_array(lbl, coalesce(p ->> 'verb', 'strikes'), dmg, public.dmg_word(dt), public.res_note(r)),
      format('%s %s it for %s%s%s (critical).', lbl, coalesce(p ->> 'verb', 'strikes'), dmg, public.dmg_word(dt), public.res_note(r)));
  else
    b.log := b.log || public.log_ev(b.turn, 'pet', 'l_for_2', jsonb_build_array(lbl, coalesce(p ->> 'verb', 'strikes'), dmg, public.dmg_word(dt), public.res_note(r)),
      format('%s %s it for %s%s%s.', lbl, coalesce(p ->> 'verb', 'strikes'), dmg, public.dmg_word(dt), public.res_note(r)));
  end if;
  if coalesce((p ->> 'leech')::numeric, 0) > 0 and b.hero_hp > 0 and b.hero_hp < b.hero_max_hp then
    lch := least(b.hero_max_hp - b.hero_hp, greatest(1, round(dmg * (p ->> 'leech')::numeric))::int);
    b.hero_hp := b.hero_hp + lch;
  end if;
  if b.monster_hp <= 0 then b := public.battle_m_down(b); end if;
end $$;

create or replace function public.companion_heal_hero(inout b public.battles, p jsonb, pct numeric, code text)
language plpgsql security definer set search_path = public as $$
declare heal int;
begin
  if b.hero_hp <= 0 or b.hero_hp >= b.hero_max_hp or pct <= 0 then return; end if;
  heal := least(b.hero_max_hp - b.hero_hp, greatest(1, round(b.hero_max_hp * pct))::int);
  b.hero_hp := b.hero_hp + heal;
  if code = 'breath' then
    b.log := b.log || public.log_ev(b.turn, 'pet', 'l_cmp_breath', jsonb_build_array(public.pet_label(p), heal),
      format('%s gives you a second breath (+%s HP).', public.pet_label(p), heal));
  elsif code = 'martyr' then
    b.log := b.log || public.log_ev(b.turn, 'pet', 'l_cmp_martyr', jsonb_build_array(public.pet_label(p), heal),
      format('%s pulls you back from the brink (+%s HP) and falls.', public.pet_label(p), heal));
  else
    b.log := b.log || public.log_ev(b.turn, 'pet', 'l_mends_hp', jsonb_build_array(public.pet_label(p), heal),
      format('%s mends you (+%s HP).', public.pet_label(p), heal));
  end if;
end $$;

-- A companion's turn: support effects, skills, then its strike (and a second one if it is lucky).
create or replace function public.companion_act(inout b public.battles, inout p jsonb, idx int)
language plpgsql security definer set search_path = public as $$
declare fx jsonb := coalesce(p -> 'fx', '{}'::jsonb); mx int := greatest(1, coalesce((p ->> 'max_hp')::int, 1)); hp int;
        sk text; lbl text := public.pet_label(p); hold boolean := false; sd jsonb; res record;
begin
  hp := coalesce((p ->> 'hp')::int, 0);
  -- Martyr: saves the hero and falls.
  if public.fxn(fx, 'martyr') > 0 and not coalesce((p ->> 'mu')::boolean, false) and b.hero_hp > 0 and b.hero_hp < b.hero_max_hp * 0.25 then
    p := p || jsonb_build_object('mu', true, 'hp', 0);
    b := public.companion_heal_hero(b, p, public.fxn(fx, 'martyr'), 'martyr');
    return;
  end if;
  if public.fxn(fx, 'second_breath') > 0 and not coalesce((p ->> 'sb')::boolean, false) and b.hero_hp > 0 and b.hero_hp < b.hero_max_hp * 0.30 then
    p := p || jsonb_build_object('sb', true);
    b := public.companion_heal_hero(b, p, public.fxn(fx, 'second_breath'), 'breath');
  end if;
  if coalesce((p ->> 'av')::int, 0) > 0 then p := p || jsonb_build_object('av', (p ->> 'av')::int - 1); end if;
  -- Skills on their turn.
  for sk in select substr(e.key, 4) from jsonb_each_text(fx) e where e.key like 'sk\_%' and e.value::numeric > 0 order by e.key loop
    exit when b.status <> 'active';
    sd := public.companion_skill(sk);
    if sd ->> 'kind' = 'avatar' then
      if hp < mx / 2 and not coalesce((p ->> 'avu')::boolean, false) then
        p := p || jsonb_build_object('avu', true, 'av', 3);
        b.log := b.log || public.log_ev(b.turn, 'pet', 'l_cmp_avatar', jsonb_build_array(lbl), format('%s rises like a legend: double damage for 3 turns!', lbl));
      end if;
      continue;
    end if;
    continue when b.turn <= 0 or b.turn % (sd ->> 'every')::int <> 0;
    b.log := b.log || public.log_ev(b.turn, 'pet', 'l_cmp_skill', jsonb_build_array(lbl, sd ->> 'name'),
      format('%s uses %s!', lbl, sd ->> 'name'));
    if sd ->> 'kind' in ('blow', 'challenge', 'drain') then
      for i in 1 .. coalesce((sd ->> 'n')::int, 1) loop
        res := public.companion_blow(b, p, (sd ->> 'mult')::numeric, false); b := res.b; p := res.p;
      end loop;
    end if;
    if sd ->> 'kind' in ('challenge', 'wall', 'guard') then hold := true; end if;
    if sd ->> 'kind' = 'wall' then
      hp := least(mx, coalesce((p ->> 'hp')::int, hp) + greatest(1, round(mx * 0.25))::int); p := p || jsonb_build_object('hp', hp);
    end if;
    if sd ->> 'kind' in ('guard', 'mend', 'drain') then
      b := public.companion_heal_hero(b, p, (sd ->> 'pct')::numeric * (1 + public.fxn(fx, 'heal_mult')), null);
    end if;
    if (sd ->> 'self_pct') is not null then
      hp := least(mx, coalesce((p ->> 'hp')::int, hp) + greatest(1, round(mx * (sd ->> 'self_pct')::numeric))::int); p := p || jsonb_build_object('hp', hp);
    end if;
    if sd ->> 'kind' = 'blur' then p := p || jsonb_build_object('blur', 2); end if;
  end loop;
  -- The strike.
  if b.status = 'active' then
    res := public.companion_blow(b, p, 1, true); b := res.b; p := res.p;
    if b.status = 'active' and random() < least(0.6, public.fxn(fx, 'dbl')) then
      res := public.companion_blow(b, p, case when public.fxn(fx, 'whirl') > 0 then 1 else 0.6 end, false); b := res.b; p := res.p;
    end if;
  end if;
  -- Healing, regeneration, frenzy's price.
  if b.status = 'active' and coalesce((p ->> 'heal')::numeric, 0) > 0 then
    b := public.companion_heal_hero(b, p, (p ->> 'heal')::numeric, null);
  end if;
  hp := coalesce((p ->> 'hp')::int, hp);
  if public.fxn(fx, 'regen') > 0 and hp < mx then hp := least(mx, hp + greatest(1, round(mx * public.fxn(fx, 'regen')))::int); end if;
  if public.fxn(fx, 'frenzy') > 0 then hp := greatest(1, hp - greatest(1, round(mx * 0.02))::int); end if;
  p := p || jsonb_build_object('hp', hp);
  -- Guarding the hero.
  if public.fxn(fx, 'wall') > 0 or (public.fxn(fx, 'intercept') > 0 and b.hero_hp < b.hero_max_hp * 0.25) then hold := true; end if;
  if hold and b.status = 'active' then
    b.m_state := coalesce(b.m_state, '{}'::jsonb) || jsonb_build_object('hold', idx);
  end if;
end $$;

select pg_temp.patch('public.battle_pets_act(public.battles)',
  $a$base numeric; heal int; lch int;$a$,
  $b$base numeric; heal int; lch int; cr record;$b$);
select pg_temp.patch('public.battle_pets_act(public.battles)',
  $a$      else
        dt := coalesce(p ->> 'dtype', 'physical');$a$,
  $b$      elsif p ? 'fx' then   /* v02226 companion tree */
        select * into cr from public.companion_act(b, p, i);
        b := cr.b; p := cr.p;
      else
        dt := coalesce(p ->> 'dtype', 'physical');$b$);

-- A blow at a companion with a tree: dodges, blocks, damage cuts, Last Stand, thorns.
create or replace function public.companion_hit_by(b public.battles, tgt int, atk numeric, heavy boolean, mv text, dt text, nm text)
returns public.battles language plpgsql security definer set search_path = public as $$
declare p jsonb := b.pets -> tgt; fx jsonb := coalesce(p -> 'fx', '{}'::jsonb); raw numeric; taken numeric; php int; refl int;
        lbl text := public.pet_label(p, false);
begin
  if coalesce((p ->> 'blur')::int, 0) > 0 or random() < least(0.5, public.fxn(fx, 'dodge')) then
    if coalesce((p ->> 'blur')::int, 0) > 0 then
      b.pets := jsonb_set(b.pets, array[tgt::text, 'blur'], to_jsonb((p ->> 'blur')::int - 1));
    end if;
    b.log := b.log || public.log_ev(b.turn, 'monster', 'l_cmp_dodge', jsonb_build_array(nm, lbl), format('%s turns on %s, but it dodges.', nm, lbl));
    return b;
  end if;
  raw := atk * (0.85 + random() * 0.3) * case when heavy then 2 when mv = 'flurry' then 1.5 else 1 end;
  taken := raw - coalesce((p ->> 'def')::numeric, 0) / case when dt = 'physical' then 2.0 else 4.0 end;
  taken := taken * (1 - least(0.6, public.fxn(fx, 'dr') + case when dt <> 'physical' then public.fxn(fx, 'res') else 0 end));
  if random() < least(0.5, public.fxn(fx, 'block')) then taken := taken / 2; end if;
  taken := greatest(1, round(least(1e9, taken)));
  php := greatest(0, (p ->> 'hp')::numeric - taken)::int;
  b.log := b.log || public.log_ev(b.turn, 'monster', 'l_turns_on_hits_for', jsonb_build_array(nm, lbl, taken::int, public.dmg_word(dt)),
    format('%s turns on %s and hits it for %s%s.', nm, lbl, taken::int, public.dmg_word(dt)));
  if php <= 0 and public.fxn(fx, 'last_stand') > 0 and not coalesce((p ->> 'ls')::boolean, false) then
    php := 1;
    b.pets := jsonb_set(b.pets, array[tgt::text, 'ls'], 'true'::jsonb);
    b.log := b.log || public.log_ev(b.turn, 'pet', 'l_cmp_last_stand', jsonb_build_array(public.pet_label(p)), format('%s refuses to fall!', public.pet_label(p)));
  end if;
  b.pets := jsonb_set(b.pets, array[tgt::text, 'hp'], to_jsonb(php));
  if php <= 0 then
    b.log := b.log || public.log_ev(b.turn, 'pet', 'l_falls_2', jsonb_build_array(public.pet_label(p), 'They will be back on their feet for the next fight.'),
      format('%s falls. %s', public.pet_label(p), 'They will be back on their feet for the next fight.'));
  end if;
  if public.fxn(fx, 'thorns') > 0 and b.monster_hp > 1 then
    refl := least(b.monster_hp - 1, greatest(1, round(taken * public.fxn(fx, 'thorns'))))::int;
    b.monster_hp := b.monster_hp - refl;
    b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + refl)::int;
    b.log := b.log || public.log_ev(b.turn, 'pet', 'l_cmp_thorns', jsonb_build_array(public.pet_label(p), refl), format('Thorns on %s tear the foe for %s.', public.pet_label(p), refl));
  end if;
  return b;
end $$;

select pg_temp.patch('public.battle_monster_strike_v0170(public.battles)',
  $a$    if tgt is not null then
      p := b.pets -> tgt;$a$,
  $b$    if tgt is not null and (b.pets -> tgt) ? 'fx' then   /* v02226 companion tree */
      b := public.companion_hit_by(b, tgt, atk, heavy, mv, dt, nm);
    elsif tgt is not null then
      p := b.pets -> tgt;$b$);

select pg_temp.patch('public.pet_pick(public.battles,text,boolean)',
  $a$               * (case when coalesce((e.p ->> 'taunt')::boolean, false) then 2.5 else 1 end)$a$,
  $b$               * (case when coalesce((e.p ->> 'taunt')::boolean, false) then 2.5 else 1 end)
               * (1 + coalesce((e.p -> 'fx' ->> 'taunt_w')::numeric, 0))$b$);

-- Wins, XP for companions after a won fight.
create or replace function public.companion_wins_on_end() returns trigger
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  if new.status = 'won' and old.status is distinct from 'won' then
    for r in select cc.id, coalesce((p ->> 'hp')::numeric, 0) > 0 as stood
               from public.character_companions cc
               join lateral jsonb_array_elements(coalesce(new.pets, '[]'::jsonb)) p on p ->> 'id' = 'hired_' || cc.id
              where cc.character_id = new.character_id and cc.active loop
      if r.stood then update public.character_companions set wins = wins + 1 where id = r.id; end if;
      perform public.companion_give_xp(r.id, case when r.stood then greatest(new.xp, 0) else greatest(new.xp, 0) / 2 end);
    end loop;
  end if;
  return new;
end $$;

-- Auto-Battle fast-forward: sampled fights remember fallen companions too; companion XP and Oath drops per block.
select pg_temp.patch('public.auto_sample_add(uuid,public.battles,timestamp with time zone,timestamp with time zone,jsonb)',
  $a$                             where p ->> 'id' = 'hired_' || cc.id and coalesce((p ->> 'hp')::numeric, 0) > 0)) end));$a$,
  $b$                             where p ->> 'id' = 'hired_' || cc.id and coalesce((p ->> 'hp')::numeric, 0) > 0)) end,
    'cf', case when b.status = 'won' then   /* v02226 fallen companions get half XP */
            (select jsonb_agg(cc.id) from public.character_companions cc
              where cc.character_id = cid and cc.active
                and exists (select 1 from jsonb_array_elements(coalesce(b.pets, '[]'::jsonb)) p
                             where p ->> 'id' = 'hired_' || cc.id and coalesce((p ->> 'hp')::numeric, 0) <= 0)) end));$b$);
select pg_temp.patch('public.auto_sample_add(uuid,public.battles,timestamp with time zone,timestamp with time zone,jsonb)',
  $a$(select string_agg(cc.id::text, ',' order by cc.id) from public.character_companions cc where cc.character_id = cid and cc.active)$a$,
  $b$(select string_agg(cc.id::text || ':' || cc.rarity || ':' || cc.level || ':' || md5(cc.tree::text), ',' order by cc.id) from public.character_companions cc where cc.character_id = cid and cc.active)$b$);
select pg_temp.patch('public.auto_ff(uuid,timestamp with time zone)',
  $a$      perform public.auto_ff_wins(cid, s.id, r.m, r.won, (1 + coalesce((s.sample_ctx ->> 'loot_pct')::numeric, 0)) * r.loot - 1);$a$,
  $b$      perform public.auto_ff_wins(cid, s.id, r.m, r.won, (1 + coalesce((s.sample_ctx ->> 'loot_pct')::numeric, 0)) * r.loot - 1);
      perform public.oath_drop_many(cid, r.m, r.won);   /* v02226 */$b$);
select pg_temp.patch('public.auto_ff(uuid,timestamp with time zone)',
  $a$     where cc.id = q.id and cc.character_id = cid;$a$,
  $b$     where cc.id = q.id and cc.character_id = cid;
    -- v02226: companion XP, full for those that stood, half for those that fell.
    perform public.companion_give_xp(q.id, q.xp::bigint)
       from (select (e.v)::bigint as id, sum(coalesce((s.sample -> u.i ->> 'xp')::bigint, 0) / case when e.f then 1 else 2 end) as xp
               from unnest(idx) u(i)
               cross join lateral (select v, true as f from jsonb_array_elements_text(coalesce(s.sample -> u.i -> 'cw', '[]'::jsonb)) v
                                   union all
                                   select v, false from jsonb_array_elements_text(coalesce(s.sample -> u.i -> 'cf', '[]'::jsonb)) v) e
              group by 1) q
      where exists (select 1 from public.character_companions cc where cc.id = q.id and cc.character_id = cid);$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Tavern: recruit board, hiring, training, trees, Ascension
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.companion_roll_rarity() returns text
language plpgsql volatile set search_path = public as $$
declare x numeric := random(); acc numeric := 0; r record;
begin
  for r in select id, odds from public.companion_rarities where odds > 0 order by sort loop
    acc := acc + r.odds;
    if x < acc then return r.id; end if;
  end loop;
  return 'common';
end $$;

-- Makes sure the hero has a fresh board (new every few hours, or when forced).
create or replace function public.tavern_board_get(cid uuid, p_force boolean default false) returns public.tavern_boards
language plpgsql security definer set search_path = public as $$
declare tb public.tavern_boards; lvl int; recs jsonb := '[]'::jsonb; m record;
begin
  select * into tb from public.tavern_boards where character_id = cid for update;
  if tb.character_id is not null and not p_force
     and tb.rolled_at > now() - make_interval(secs => (public.companion_board_hours() * 3600)::int) then
    return tb;
  end if;
  select level into lvl from public.characters where id = cid;
  for i in 1 .. 4 loop
    select * into m from public.mercenaries where min_level <= greatest(1, lvl) order by random() limit 1;
    recs := recs || jsonb_build_array(jsonb_build_object('merc', m.id, 'rarity', public.companion_roll_rarity(),
      'name', (public.companion_names())[1 + floor(random() * array_length(public.companion_names(), 1))::int], 'taken', false));
  end loop;
  insert into public.tavern_boards (character_id, rolled_at, recruits) values (cid, now(), recs)
  on conflict (character_id) do update set rolled_at = excluded.rolled_at, recruits = excluded.recruits
  returning * into tb;
  return tb;
end $$;

create or replace function public.tavern_reroll() returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.city_require('tavern'); cost bigint := public.companion_reroll_cost(c.level);
begin
  if c.gold < cost then raise exception 'New recruits cost % gold', cost using detail = public.err_ev('e_cmp_reroll_gold', jsonb_build_array(cost)); end if;
  update public.characters set gold = gold - cost where id = c.id;
  perform public.tavern_board_get(c.id, true);
end $$;

create or replace function public.tavern_hire_recruit(p_slot int) returns text
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.city_require('tavern'); tb public.tavern_boards; rec jsonb; m public.mercenaries;
        cr public.companion_rarities; cost bigint; act boolean; nm text;
begin
  tb := public.tavern_board_get(c.id);
  rec := tb.recruits -> (p_slot - 1);
  if rec is null or coalesce((rec ->> 'taken')::boolean, false) then
    raise exception 'That recruit is no longer here' using detail = public.err_ev('e_cmp_recruit_gone', '[]'::jsonb);
  end if;
  select * into m from public.mercenaries where id = rec ->> 'merc';
  select * into cr from public.companion_rarities where id = rec ->> 'rarity';
  if (select count(*) from public.character_companions where character_id = c.id) >= public.companion_roster_max() then
    raise exception 'You already have % companions. Dismiss one first', public.companion_roster_max() using detail = public.err_ev('e_already_have_companions_dismiss', jsonb_build_array(public.companion_roster_max()));
  end if;
  cost := round(public.companion_hire_cost(m, c.level) * cr.hire_mult)::bigint;
  if c.gold < cost then raise exception 'Hiring a % costs % gold', lower(m.name), cost using detail = public.err_ev('e_hiring_costs_gold', jsonb_build_array(lower(m.name), cost)); end if;
  update public.characters set gold = gold - cost where id = c.id;
  act := (select count(*) from public.character_companions where character_id = c.id and active) < public.companion_active_max(c.level);
  nm := (rec ->> 'name') || ' the ' || m.name;
  insert into public.character_companions (character_id, merc_id, name, level, active, rarity)
    values (c.id, m.id, nm, least(c.level, cr.cap), act, cr.id);
  update public.tavern_boards set recruits = jsonb_set(recruits, array[(p_slot - 1)::text, 'taken'], 'true'::jsonb) where character_id = c.id;
  perform public.write_log(c.id, 'info', case when act then format('You hired %s (%s) for %s gold. They will fight at your side.', nm, cr.name, cost)
         else format('You hired %s (%s) for %s gold. They wait at the tavern until you call them.', nm, cr.name, cost) end);
  perform public.quest_do(c.id, 'companion'); perform public.quest_do(c.id, 'envoy');
  perform public.quest_state_check(c.id);
  return nm;
end $$;

-- Training with gold: up to your level, never past the rarity's cap.
create or replace function public.companion_train(p_id bigint) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.city_require('tavern'); cc public.character_companions; m public.mercenaries; cost bigint; top int;
begin
  select * into cc from public.character_companions where id = p_id and character_id = c.id for update;
  if cc.id is null then raise exception 'Not your companion' using detail = public.err_ev('e_not_companion', '[]'::jsonb); end if;
  top := least(c.level, (select cap from public.companion_rarities where id = cc.rarity));
  if cc.level >= c.level then raise exception '% is already as strong as you', cc.name using detail = public.err_ev('e_already_as_strong_as', jsonb_build_array(cc.name)); end if;
  if cc.level >= top then raise exception '% is at the top of their rarity. Ascend them first', cc.name using detail = public.err_ev('e_cmp_at_cap', jsonb_build_array(cc.name)); end if;
  select * into m from public.mercenaries where id = cc.merc_id;
  cost := public.companion_train_cost(m, cc.level, top);
  if c.gold < cost then raise exception 'Training % costs % gold', cc.name, cost using detail = public.err_ev('e_training_costs_gold', jsonb_build_array(cc.name, cost)); end if;
  update public.characters set gold = gold - cost where id = c.id;
  update public.character_companions set level = top, xp = 0 where id = cc.id;
  perform public.write_log(c.id, 'info', format('%s trained up to level %s for %s gold.', cc.name, top, cost));
  return top;
end $$;

-- Spend a point in a companion's tree. Anywhere, not mid-fight.
create or replace function public.companion_learn(p_id bigint, p_node text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); cc public.character_companions; n public.companion_nodes; cr public.companion_rarities;
        m public.mercenaries; prev text; have int;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then
    raise exception 'Not in the middle of a fight' using detail = public.err_ev('e_not_middle_fight', '[]'::jsonb);
  end if;
  select * into cc from public.character_companions where id = p_id and character_id = c.id for update;
  if cc.id is null then raise exception 'Not your companion' using detail = public.err_ev('e_not_companion', '[]'::jsonb); end if;
  select * into n from public.companion_nodes where id = p_node;
  select * into cr from public.companion_rarities where id = cc.rarity;
  select * into m from public.mercenaries where id = cc.merc_id;
  if n.id is null or not (n.branch = any(cr.branches)) or n.depth >= cr.depth or (n.cls is not null and n.cls <> m.cls) then
    raise exception 'That is not in % tree', cc.name using detail = public.err_ev('e_cmp_not_in_tree', jsonb_build_array(cc.name));
  end if;
  have := coalesce((cc.tree ->> n.id)::int, 0);
  if have >= n.max_rank then raise exception 'Already mastered' using detail = public.err_ev('e_cmp_mastered', '[]'::jsonb); end if;
  if n.depth > 0 then
    select id into prev from public.companion_nodes where branch = n.branch and cls is not distinct from n.cls and depth = n.depth - 1;
    if coalesce((cc.tree ->> prev)::int, 0) < 1 then
      raise exception 'Learn the node before it first' using detail = public.err_ev('e_cmp_need_prev', '[]'::jsonb);
    end if;
  end if;
  if public.companion_spent(cc.tree) >= cc.level - 1 then
    raise exception '% has no points left. Points come with levels', cc.name using detail = public.err_ev('e_cmp_no_points', jsonb_build_array(cc.name));
  end if;
  update public.character_companions set tree = tree || jsonb_build_object(n.id, have + 1) where id = cc.id
  returning tree into cc.tree;
  return cc.tree;
end $$;

create or replace function public.companion_tree_reset(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.city_require('tavern'); cc public.character_companions; cost bigint;
begin
  select * into cc from public.character_companions where id = p_id and character_id = c.id for update;
  if cc.id is null then raise exception 'Not your companion' using detail = public.err_ev('e_not_companion', '[]'::jsonb); end if;
  if public.companion_spent(cc.tree) = 0 then return; end if;
  cost := public.companion_reset_cost(cc.level);
  if c.gold < cost then raise exception 'A reset costs % gold', cost using detail = public.err_ev('e_cmp_reset_gold', jsonb_build_array(cost)); end if;
  update public.characters set gold = gold - cost where id = c.id;
  update public.character_companions set tree = '{}'::jsonb where id = cc.id;
  perform public.write_log(c.id, 'info', format('%s forgets their training for %s gold. All points are free again.', cc.name, cost));
end $$;

create or replace function public.companion_ascend(p_id bigint) returns text
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.city_require('tavern'); cc public.character_companions; cur public.companion_rarities;
        nx public.companion_rarities; e record;
begin
  select * into cc from public.character_companions where id = p_id and character_id = c.id for update;
  if cc.id is null then raise exception 'Not your companion' using detail = public.err_ev('e_not_companion', '[]'::jsonb); end if;
  select * into cur from public.companion_rarities where id = cc.rarity;
  select * into nx from public.companion_rarities where sort = cur.sort + 1;
  if nx.id is null then raise exception '% is already Mythical', cc.name using detail = public.err_ev('e_cmp_top_rarity', jsonb_build_array(cc.name)); end if;
  if cc.level < cur.cap then
    raise exception '% must reach level % to ascend', cc.name, cur.cap using detail = public.err_ev('e_cmp_ascend_level', jsonb_build_array(cc.name, cur.cap));
  end if;
  if c.gold < nx.asc_gold then
    raise exception 'Ascension costs % gold', nx.asc_gold using detail = public.err_ev('e_cmp_ascend_gold', jsonb_build_array(nx.asc_gold));
  end if;
  for e in select key, value::int as q from jsonb_each_text(nx.asc_mats) loop
    perform public.res_take(c.id, e.key, e.q);
  end loop;
  update public.characters set gold = gold - nx.asc_gold where id = c.id;
  update public.character_companions set rarity = nx.id where id = cc.id;
  perform public.write_log(c.id, 'info', format('%s ascends to %s! Their tree grows and they can reach level %s.', cc.name, nx.name, nx.cap));
  return nx.id;
end $$;

-- Tavern state with rarities, trees and the recruit board.
create or replace function public.tavern_state() returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); tb public.tavern_boards;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  tb := public.tavern_board_get(c.id);
  return jsonb_build_object(
    'roster_max', public.companion_roster_max(),
    'active_max', public.companion_active_max(c.level),
    'reroll_cost', public.companion_reroll_cost(c.level),
    'board_next', tb.rolled_at + make_interval(secs => (public.companion_board_hours() * 3600)::int),
    'mats', coalesce((select jsonb_object_agg(cr2.resource_id, cr2.qty) from public.character_resources cr2
                       where cr2.character_id = c.id and cr2.resource_id like 'oath\_%'), '{}'),
    'board', coalesce((select jsonb_agg(jsonb_build_object('slot', e.i, 'merc_id', m.id, 'name', (e.r ->> 'name') || ' the ' || m.name,
        'title', m.name, 'icon', m.icon, 'role', m.role, 'cls', m.cls, 'dmg_type', m.dmg_type, 'rarity', cr.id, 'cap', cr.cap, 'mult', cr.mult,
        'hp_share', m.hp_share, 'atk_share', m.atk_share, 'def_share', m.def_share, 'heal_pct', m.heal_pct, 'taunt', m.taunt,
        'blurb', m.blurb, 'level', least(c.level, cr.cap), 'taken', coalesce((e.r ->> 'taken')::boolean, false),
        'cost', round(public.companion_hire_cost(m, c.level) * cr.hire_mult)::bigint) order by e.i)
      from jsonb_array_elements(tb.recruits) with ordinality e(r, i)
      join public.mercenaries m on m.id = e.r ->> 'merc'
      join public.companion_rarities cr on cr.id = e.r ->> 'rarity'), '[]'),
    'mercs', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'name', m.name, 'icon', m.icon, 'role', m.role, 'cls', m.cls,
        'dmg_type', m.dmg_type, 'hp_share', m.hp_share, 'atk_share', m.atk_share, 'def_share', m.def_share,
        'heal_pct', m.heal_pct, 'taunt', m.taunt, 'min_level', m.min_level, 'blurb', m.blurb,
        'cost', public.companion_hire_cost(m, c.level)) order by m.sort) from public.mercenaries m), '[]'),
    'mine', coalesce((select jsonb_agg(jsonb_build_object('id', cc.id, 'merc_id', cc.merc_id, 'name', cc.name,
        'level', cc.level, 'active', cc.active, 'wins', cc.wins, 'icon', m.icon, 'role', m.role, 'cls', m.cls, 'title', m.name,
        'dmg_type', m.dmg_type, 'factor', round(least(1, (cc.level + 5)::numeric / (c.level + 5)), 3),
        'hp_share', m.hp_share, 'atk_share', m.atk_share, 'def_share', m.def_share, 'heal_pct', m.heal_pct, 'taunt', m.taunt,
        'rarity', cc.rarity, 'cap', cr.cap, 'mult', cr.mult, 'xp', cc.xp, 'xp_next', public.xp_to_next(cc.level),
        'tree', cc.tree, 'points', greatest(0, cc.level - 1 - public.companion_spent(cc.tree)),
        'reset_cost', public.companion_reset_cost(cc.level),
        'train_cost', case when cc.level < least(c.level, cr.cap) then public.companion_train_cost(m, cc.level, least(c.level, cr.cap)) else 0 end,
        'train_to', least(c.level, cr.cap)) order by cc.id)
      from public.character_companions cc join public.mercenaries m on m.id = cc.merc_id
      join public.companion_rarities cr on cr.id = cc.rarity where cc.character_id = c.id), '[]')
  );
end $$;

revoke execute on function public.companion_give_xp(bigint, bigint), public.companion_act(public.battles, jsonb, int),
  public.companion_blow(public.battles, jsonb, numeric, boolean), public.companion_heal_hero(public.battles, jsonb, numeric, text),
  public.companion_hit_by(public.battles, int, numeric, boolean, text, text, text), public.oath_drop_many(uuid, text, int),
  public.tavern_board_get(uuid, boolean), public.battle_oath_drop()
  from public, anon, authenticated;
revoke execute on function public.tavern_state(), public.tavern_reroll(), public.tavern_hire_recruit(int), public.companion_train(bigint),
  public.companion_learn(bigint, text), public.companion_tree_reset(bigint), public.companion_ascend(bigint) from public, anon;
grant execute on function public.tavern_state(), public.tavern_reroll(), public.tavern_hire_recruit(int), public.companion_train(bigint),
  public.companion_learn(bigint, text), public.companion_tree_reset(bigint), public.companion_ascend(bigint) to authenticated;

-- Localization: companion tree nodes are content.
select pg_temp.patch('public.tr_content_rows()',
  $a$    union all select 'NPCs & quests', blurb, 'Tavern companion: ' || name from public.mercenaries$a$,
  $b$    union all select 'NPCs & quests', blurb, 'Tavern companion: ' || name from public.mercenaries
    union all select 'NPCs & quests', name, 'Companion tree node: ' || id from public.companion_nodes
    union all select 'NPCs & quests', descr, 'Companion tree node: ' || name from public.companion_nodes
    union all select 'NPCs & quests', title, 'Companion class branch: ' || cls from public.companion_branches$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 6. Ukrainian
-- ---------------------------------------------------------------------------------------------------------------
with t(k, uk, src) as (values
  ('Lv {0}', 'Рів. {0}', 'Lv {0}'),
  ('{0} / {1} XP', '{0} / {1} досвіду', '{0} / {1} XP'),
  ('top of its rarity: ascend to grow', 'вершина його рідкісності: піднеси, щоб ріс далі', 'top of its rarity: ascend to grow'),
  ('at its peak', 'на піку', 'at its peak'),
  ('level with you', 'нарівні з тобою', 'level with you'),
  (' ({0} points)', ' ({0} очок)', ' ({0} points)'),
  ('Tree{0}', 'Дерево{0}', 'Tree{0}'),
  ('{0} × {1} (you have {2})', '{0} × {1} (у тебе {2})', '{0} × {1} (you have {2})'),
  ('{0} gold, {1}', '{0} золота, {1}', '{0} gold, {1}'),
  ('Ascend to', 'Піднести до', 'Ascend to'),
  ('Ascension: {0} gold,', 'Піднесення: {0} золота,', 'Ascension: {0} gold,'),
  ('. Oath materials drop only in dungeons.', '. Матеріали клятви падають лише в підземеллях.', '. Oath materials drop only in dungeons.'),
  ('Ascend {0} to {1}? Costs {2} gold and {3}.', 'Піднести {0} до рідкісності «{1}»? Коштує {2} золота і {3}.', 'Ascend {0} to {1}? Costs {2} gold and {3}.'),
  ('Points left', 'Лишилося очок', 'Points left'),
  ('Scroll sideways for all {0} branches →', 'Гортай убік, щоб побачити всі гілки ({0}) →', 'Scroll sideways for all {0} branches →'),
  ('· {0} spent · 1 per level', '· витрачено {0} · 1 за рівень', '· {0} spent · 1 per level'),
  ('Reset ({0}g)', 'Скинути ({0} з.)', 'Reset ({0}g)'),
  ('{0} of {1}', '{0} з {1}', '{0} of {1}'),
  ('{0} · rank {1}/{2}', '{0} · ранг {1}/{2}', '{0} · rank {1}/{2}'),
  ('Learn the node above it first.', 'Спершу вивчи вузол над ним.', 'Learn the node above it first.'),
  ('Mastered.', 'Опановано.', 'Mastered.'),
  ('No points left. Points come with levels.', 'Очок не лишилося. Очки приходять із рівнями.', 'No points left. Points come with levels.'),
  ('Pick a node to read it. Square nodes are notables, double rings are companion skills (used on their own every few turns), diamonds are keystones.', 'Обери вузол, щоб прочитати його. Квадратні вузли — визначні, подвійні кільця — уміння супутника (він сам застосовує їх раз на кілька ходів), ромби — ключові вузли.', 'Pick a node to read it. Square nodes are notables, double rings are companion skills (used on their own every few turns), diamonds are keystones.'),
  ('Free all of {0}''s points for {1} gold?', 'Звільнити всі очки {0} за {1} золота?', 'Free all of {0}''s points for {1} gold?'),
  ('<strong>Recruits</strong>: the tavern shows 4 people looking for work, new every 6 hours (or now, for a little gold). Each has a <strong>class</strong> (any of the 8 hero classes), a trade (fighter, archer, mage, healer who mends you every turn, guardian the monster goes for first) and a rolled <strong>rarity</strong>: Common 55%, Uncommon 27%, Rare 12%, Epic 5%, Legendary 1%. Rarer recruits cost more. Mythical companions only come from Ascension.', '<strong>Найманці</strong>: у таверні 4 людини шукають роботу, нові кожні 6 годин (або одразу, за трохи золота). Кожен має <strong>клас</strong> (будь-який із 8 класів героїв), ремесло (боєць, лучник, маг, цілитель, що щоходу тебе лікує, охоронець, на якого монстр нападає першим) і випадкову <strong>рідкісність</strong>: звичайний 55%, незвичайний 27%, рідкісний 12%, епічний 5%, легендарний 1%. Рідкісніші найманці коштують дорожче. Міфічні супутники бувають лише через Піднесення.', '<strong>Recruits</strong>: the tavern shows 4 people looking for work, new every 6 hours (or now, for a little gold). Each has a <strong>class</strong> (any of the 8 hero classes), a trade (fighter, archer, mage, healer who mends you every turn, guardian the monster goes for first) and a rolled <strong>rarity</strong>: Common 55%, Uncommon 27%, Rare 12%, Epic 5%, Legendary 1%. Rarer recruits cost more. Mythical companions only come from Ascension.'),
  ('<strong>Rarity</strong> sets the highest level a companion can reach (Common 20, Uncommon 30, Rare 40, Epic 50, Legendary 60, Mythical 70), a bonus to its base strength (+8% Uncommon up to +50% Mythical) and how big its tree is. A companion is never higher level than you.', '<strong>Рідкісність</strong> визначає найвищий рівень супутника (звичайний 20, незвичайний 30, рідкісний 40, епічний 50, легендарний 60, міфічний 70), бонус до його базової сили (від +8% для незвичайного до +50% для міфічного) і розмір дерева. Супутник ніколи не буває вищого рівня, ніж ти.', '<strong>Rarity</strong> sets the highest level a companion can reach (Common 20, Uncommon 30, Rare 40, Epic 50, Legendary 60, Mythical 70), a bonus to its base strength (+8% Uncommon up to +50% Mythical) and how big its tree is. A companion is never higher level than you.'),
  ('<strong>Companion tree</strong>: every companion has its own tree and its own points, 1 per level after the first (Hero tab › Companions or the tavern › Tree). Branches: the first branch of its class (Warden Bulwark, Arcanist Elementalist, Ranger Marksman, Priest Shepherd, Monk Sage, Necromancer Bonecaller, Druid Wildheart, Bard Troubadour) and Guard for everyone; Might from Uncommon; Bond (bonuses for you while it fights beside you) from Rare; the class''s second branch (Warlord, Occultist, Stalker, Purifier, Striker, Plaguebringer, Thornspeaker, Skald) from Epic; Instinct from Legendary; Ascendant for Mythical. Branches get deeper with rarity: notables at the 4th node (Uncommon), companion skills at the 6th (Epic, used on their own every few turns), keystones at the 7th (Legendary). A node opens once the one above it has a rank. Freeing all points costs 10 gold per companion level at a tavern.', '<strong>Дерево супутника</strong>: кожен супутник має власне дерево і власні очки, 1 за кожен рівень після першого (вкладка Герой › Супутники або таверна › Дерево). Гілки: перша гілка його класу (страж — Оплот, арканіст — Стихійник, слідопит — Стрілець, жрець — Пастир, монах — Мудрець, некромант — Кличник кісток, друїд — Дике серце, бард — Трубадур) і Захист для всіх; Міць із незвичайної; Узи (бонуси для тебе, поки він б’ється поруч) із рідкісної; друга гілка класу (Воєвода, Окультист, Переслідувач, Очисник, Ударник, Носій чуми, Голос терну, Скальд) з епічної; Чуття з легендарної; Піднесений для міфічної. З рідкісністю гілки глибшають: визначні вузли на 4-му вузлі (незвичайна), уміння супутника на 6-му (епічна, він сам застосовує їх раз на кілька ходів), ключові вузли на 7-му (легендарна). Вузол відкривається, коли вузол над ним має ранг. Звільнити всі очки в таверні коштує 10 золота за рівень супутника.', '<strong>Companion tree</strong>: every companion has its own tree and its own points, 1 per level after the first (Hero tab › Companions or the tavern › Tree). Branches: the first branch of its class (Warden Bulwark, Arcanist Elementalist, Ranger Marksman, Priest Shepherd, Monk Sage, Necromancer Bonecaller, Druid Wildheart, Bard Troubadour) and Guard for everyone; Might from Uncommon; Bond (bonuses for you while it fights beside you) from Rare; the class''s second branch (Warlord, Occultist, Stalker, Purifier, Striker, Plaguebringer, Thornspeaker, Skald) from Epic; Instinct from Legendary; Ascendant for Mythical. Branches get deeper with rarity: notables at the 4th node (Uncommon), companion skills at the 6th (Epic, used on their own every few turns), keystones at the 7th (Legendary). A node opens once the one above it has a rank. Freeing all points costs 10 gold per companion level at a tavern.'),
  ('<strong>Levels</strong>: a companion that fights beside you gets the XP you get from every won fight (half if it fell), on Auto-Battle and while you are away too. At a tavern you can also <strong>train</strong> it with gold up to your level, never past its rarity''s cap.', '<strong>Рівні</strong>: супутник, що б’ється поруч, отримує стільки ж досвіду, скільки ти, за кожен виграний бій (половину, якщо впав), також в автобою і поки тебе немає. У таверні його можна ще й <strong>навчити</strong> за золото до твого рівня, але не вище межі його рідкісності.', '<strong>Levels</strong>: a companion that fights beside you gets the XP you get from every won fight (half if it fell), on Auto-Battle and while you are away too. At a tavern you can also <strong>train</strong> it with gold up to your level, never past its rarity''s cap.'),
  ('<strong>Ascension</strong>: a companion at the top level of its rarity ascends one rarity at a tavern for gold and <strong>Oath materials</strong>: Fealty Shard (for Uncommon), Oathstone (Rare), Heartbound Ember (Epic), Kingsworn Seal (Legendary), Thornfather''s Tear (Mythical). They drop only in <strong>dungeons</strong>, by the monsters'' level (1-14, 15-29, 30-41, 42-54, 55+): every floor guardian leaves 1-2 and often one of the band below; other dungeon monsters now and then. Points spent stay, and the new parts of the tree open.', '<strong>Піднесення</strong>: супутник на найвищому рівні своєї рідкісності підноситься в таверні на одну рідкісність за золото й <strong>матеріали клятви</strong>: Уламок вірності (до незвичайної), Камінь клятви (рідкісна), Жарина зв’язаних сердець (епічна), Печатка королівської присяги (легендарна), Сльоза Терноотця (міфічна). Вони падають лише в <strong>підземеллях</strong>, за рівнем монстрів (1-14, 15-29, 30-41, 42-54, 55+): кожен сторож ярусу лишає 1-2 і часто один нижчого ступеня; інші монстри підземель — зрідка. Витрачені очки лишаються, і відкриваються нові частини дерева.', '<strong>Ascension</strong>: a companion at the top level of its rarity ascends one rarity at a tavern for gold and <strong>Oath materials</strong>: Fealty Shard (for Uncommon), Oathstone (Rare), Heartbound Ember (Epic), Kingsworn Seal (Legendary), Thornfather''s Tear (Mythical). They drop only in <strong>dungeons</strong>, by the monsters'' level (1-14, 15-29, 30-41, 42-54, 55+): every floor guardian leaves 1-2 and often one of the band below; other dungeon monsters now and then. Points spent stay, and the new parts of the tree open.'),
  ('A hired companion fights exactly like a wolf: its own HP bar under yours, a strike every turn after you, about 30% of the monster''s ordinary blows, and back on its feet for the next fight if it falls. They join manual, auto, offline and party fights, not PvP. Its strength is a share of <strong>your</strong> stats (HP, attack and armor), times its rarity bonus and its tree; each level it is behind you weakens it a little.', 'Найнятий супутник б’ється так само, як вовк: власна смуга ОЗ під твоєю, удар щоходу після тебе, близько 30% звичайних ударів монстра, а якщо впаде — знову на ногах до наступного бою. Супутники беруть участь у ручних, авто-, офлайн- і групових боях, але не в PvP. Його сила — частка <strong>твоїх</strong> показників (ОЗ, атаки й броні), помножена на бонус рідкісності та його дерево; кожен рівень, на який він відстає від тебе, трохи його послаблює.', 'A hired companion fights exactly like a wolf: its own HP bar under yours, a strike every turn after you, about 30% of the monster''s ordinary blows, and back on its feet for the next fight if it falls. They join manual, auto, offline and party fights, not PvP. Its strength is a share of <strong>your</strong> stats (HP, attack and armor), times its rarity bonus and its tree; each level it is behind you weakens it a little.'),
  ('Companions fight beside you as their own units: their own health, a strike every turn after yours, and the monster sometimes goes for them instead of you. One that falls sits out the rest of the fight and is back for the next one. A companion is as strong as a share of your own stats. Each has a class, a rarity and a tree of its own: rarity sets how high it can level (Common 20 up to Mythical 70) and how big its tree is. Companions learn from the fights they win with you, or train here for gold.', 'Супутники б’ються поруч як окремі бійці: власне здоров’я, удар щоходу після твого, і монстр іноді нападає на них замість тебе. Той, хто впав, пропускає решту бою і повертається до наступного. Супутник сильний настільки, наскільки сильна частка твоїх показників. Кожен має клас, рідкісність і власне дерево: рідкісність визначає, до якого рівня він може вирости (від 20 для звичайного до 70 для міфічного), і розмір дерева. Супутники вчаться в боях, які виграють разом із тобою, або тренуються тут за золото.', 'Companions fight beside you as their own units: their own health, a strike every turn after yours, and the monster sometimes goes for them instead of you. One that falls sits out the rest of the fight and is back for the next one. A companion is as strong as a share of your own stats. Each has a class, a rarity and a tree of its own: rarity sets how high it can level (Common 20 up to Mythical 70) and how big its tree is. Companions learn from the fights they win with you, or train here for gold.'),
  ('Oath materials:', 'Матеріали клятви:', 'Oath materials:'),
  ('Looking for work', 'Шукають роботу', 'Looking for work'),
  ('New faces at {0} ·', 'Нові обличчя о {0} ·', 'New faces at {0} ·'),
  ('Call others now ({0}g)', 'Покликати інших зараз ({0} з.)', 'Call others now ({0}g)'),
  ('{0} · {1}{2} · up to level {3}', '{0} · {1}{2} · до рівня {3}', '{0} · {1}{2} · up to level {3}'),
  ('Hired', 'Найнято', 'Hired'),
  ('Joins at level {0}', 'Приєднається на рівні {0}', 'Joins at level {0}'),
  ('Hire {0} ({1} {2}) for {3} gold? They join at level {4}.', 'Найняти {0} ({1}, {2}) за {3} золота? Приєднається на рівні {4}.', 'Hire {0} ({1} {2}) for {3} gold? They join at level {4}.'),
  ('Call new recruits for {0} gold?', 'Покликати нових найманців за {0} золота?', 'Call new recruits for {0} gold?'),
  ('Only in dungeons, from monsters of level {0}: a floor''s guardian always leaves 1-2 (and often one of the band below), other dungeon monsters now and then (5%, +1% per floor).', 'Лише в підземеллях, від монстрів рівня {0}: сторож ярусу завжди лишає 1-2 (і часто один нижчого ступеня), інші монстри підземель — зрідка (5%, +1% за ярус).', 'Only in dungeons, from monsters of level {0}: a floor''s guardian always leaves 1-2 (and often one of the band below), other dungeon monsters now and then (5%, +1% per floor).'),
  ('Companion Ascension', 'Піднесення супутника', 'Companion Ascension'),
  ('At a tavern, a companion at the top level of its rarity ascends one rarity for gold and Oath materials.', 'У таверні супутник на найвищому рівні своєї рідкісності підноситься на одну рідкісність за золото й матеріали клятви.', 'At a tavern, a companion at the top level of its rarity ascends one rarity for gold and Oath materials.'),
  ('Companions grow: rarities, classes and their own trees', 'Супутники ростуть: рідкісність, класи й власні дерева', 'Companions grow: rarities, classes and their own trees'),
  ('Every hired companion now has a rarity: Common, Uncommon, Rare, Epic, Legendary or Mythical. Rarity sets the highest level it can reach (20, 30, 40, 50, 60, 70), makes it stronger (+8% Uncommon up to +50% Mythical) and decides how big its tree is. A companion is never higher level than you.', 'Кожен найнятий супутник тепер має рідкісність: звичайний, незвичайний, рідкісний, епічний, легендарний або міфічний. Рідкісність визначає найвищий рівень, якого він може досягти (20, 30, 40, 50, 60, 70), робить його сильнішим (від +8% для незвичайного до +50% для міфічного) і задає розмір його дерева. Супутник ніколи не буває вищого рівня, ніж ти.', 'Every hired companion now has a rarity: Common, Uncommon, Rare, Epic, Legendary or Mythical. Rarity sets the highest level it can reach (20, 30, 40, 50, 60, 70), makes it stronger (+8% Uncommon up to +50% Mythical) and decides how big its tree is. A companion is never higher level than you.'),
  ('Companions have the hero classes now. Five new people come to the taverns: the Temple Acolyte (Priest), Wandering Bard (Bard), Wandering Monk (Monk), Grave Scholar (Necromancer) and Grove Keeper (Druid). The old ten are Wardens, Rangers, Arcanists and Druids.', 'Тепер супутники мають класи героїв. До таверн приходять п’ятеро нових: Храмовий служка (жрець), Мандрівний бард (бард), Мандрівний монах (монах), Цвинтарний книжник (некромант) і Хранитель гаю (друїд). Колишні десятеро — стражі, слідопити, арканісти й друїди.', 'Companions have the hero classes now. Five new people come to the taverns: the Temple Acolyte (Priest), Wandering Bard (Bard), Wandering Monk (Monk), Grave Scholar (Necromancer) and Grove Keeper (Druid). The old ten are Wardens, Rangers, Arcanists and Druids.'),
  ('Each companion has its own tree and its own points (1 per level). It holds the two branches of its class (Bulwark and Warlord for Wardens, Elementalist and Occultist for Arcanists, and so on) plus Guard, Might, Bond (bonuses for you), Instinct and Ascendant, opening with rarity. Deeper branches reach notables, companion skills the companion uses on its own every few turns, and keystones. Open it from Hero › Companions or the tavern with the Tree button.', 'Кожен супутник має власне дерево і власні очки (1 за рівень). У ньому дві гілки його класу (Оплот і Воєвода для стражів, Стихійник і Окультист для арканістів тощо), а також Захист, Міць, Узи (бонуси для тебе), Чуття й Піднесений, що відкриваються з рідкісністю. Глибші гілки сягають визначних вузлів, умінь, які супутник сам застосовує раз на кілька ходів, і ключових вузлів. Відкривай його в Герой › Супутники або в таверні кнопкою «Дерево».', 'Each companion has its own tree and its own points (1 per level). It holds the two branches of its class (Bulwark and Warlord for Wardens, Elementalist and Occultist for Arcanists, and so on) plus Guard, Might, Bond (bonuses for you), Instinct and Ascendant, opening with rarity. Deeper branches reach notables, companion skills the companion uses on its own every few turns, and keystones. Open it from Hero › Companions or the tavern with the Tree button.'),
  ('Companions level up with you: they get the XP you get from every won fight (half if they fell), on Auto-Battle and while you are away too. Gold training at a tavern still works, up to your level and the rarity''s cap.', 'Супутники ростуть разом із тобою: отримують стільки ж досвіду, скільки ти, за кожен виграний бій (половину, якщо впали), також в автобою і поки тебе немає. Навчання за золото в таверні лишається, до твого рівня і межі рідкісності.', 'Companions level up with you: they get the XP you get from every won fight (half if they fell), on Auto-Battle and while you are away too. Gold training at a tavern still works, up to your level and the rarity''s cap.'),
  ('The tavern now has a board of 4 recruits with rolled rarities (Common 55%, Uncommon 27%, Rare 12%, Epic 5%, Legendary 1%), new every 6 hours or now for a little gold. Rarer recruits cost more.', 'У таверні тепер є дошка з 4 найманцями випадкової рідкісності (звичайний 55%, незвичайний 27%, рідкісний 12%, епічний 5%, легендарний 1%), нові кожні 6 годин або одразу за трохи золота. Рідкісніші найманці коштують дорожче.', 'The tavern now has a board of 4 recruits with rolled rarities (Common 55%, Uncommon 27%, Rare 12%, Epic 5%, Legendary 1%), new every 6 hours or now for a little gold. Rarer recruits cost more.'),
  ('Ascension: a companion at the top level of its rarity can climb one rarity at a tavern, for gold and Oath materials. The five Oath materials (Fealty Shard, Oathstone, Heartbound Ember, Kingsworn Seal, Thornfather''s Tear) drop only in dungeons: floor guardians always leave some, other dungeon monsters now and then. Mythical companions come only this way.', 'Піднесення: супутник на найвищому рівні своєї рідкісності може в таверні піднятися на одну рідкісність за золото й матеріали клятви. П’ять матеріалів клятви (Уламок вірності, Камінь клятви, Жарина зв’язаних сердець, Печатка королівської присяги, Сльоза Терноотця) падають лише в підземеллях: сторожі ярусів завжди лишають трохи, інші монстри підземель — зрідка. Міфічні супутники бувають лише так.', 'Ascension: a companion at the top level of its rarity can climb one rarity at a tavern, for gold and Oath materials. The five Oath materials (Fealty Shard, Oathstone, Heartbound Ember, Kingsworn Seal, Thornfather''s Tear) drop only in dungeons: floor guardians always leave some, other dungeon monsters now and then. Mythical companions come only this way.'),
  ('Companions you already have keep their level and get the lowest rarity that fits it, with all their points free to spend.', 'Супутники, які в тебе вже є, зберігають рівень і отримують найнижчу рідкісність, що йому відповідає, а всі їхні очки вільні.', 'Companions you already have keep their level and get the lowest rarity that fits it, with all their points free to spend.'),
  ('Guide: companions, rarities, trees, the recruit board, Ascension and Oath materials. The new texts are in Ukrainian too.', 'Довідник: супутники, рідкісність, дерева, дошка найманців, Піднесення і матеріали клятви. Нові тексти є й українською.', 'Guide: companions, rarities, trees, the recruit board, Ascension and Oath materials. The new texts are in Ukrainian too.'),
  ('Might', 'Міць', 'Might'),
  ('Bond', 'Узи', 'Bond'),
  ('Instinct', 'Чуття', 'Instinct'),
  ('Ascendant', 'Піднесений', 'Ascendant'),
  ('Bonus', 'Бонус', 'Bonus'),
  ('Companion skill', 'Уміння супутника', 'Companion skill'),
  ('Keystone', 'Ключовий вузол', 'Keystone'),
  ('New faces at the tavern.', 'У таверні нові обличчя.', 'New faces at the tavern.'),
  ('{0}''s points are free again.', 'Очки {0} знову вільні.', '{0}''s points are free again.'),
  ('{0} ascends!', '{0} підноситься!', '{0} ascends!'),
  ('survival', 'виживання', 'survival'),
  ('helps you', 'допомагає тобі', 'helps you'),
  ('speed and luck', 'швидкість і удача', 'speed and luck'),
  ('mythic', 'міфічна', 'mythic'),
  ('class branch', 'гілка класу', 'class branch'),
  ('second class branch', 'друга гілка класу', 'second class branch'),
  ('Oath materials', 'Матеріали клятви', 'Oath materials'),
  ('{0} ascends to {1}! Their tree grows and they can reach level {2}.', '{0} підноситься до рідкісності «{1}»! Дерево росте, і тепер можна досягти рівня {2}.', '{0} ascends to {1}! Their tree grows and they can reach level {2}.'),
  ('{0} forgets their training for {1} gold. All points are free again.', '{0} забуває вишкіл за {1} золота. Усі очки знову вільні.', '{0} forgets their training for {1} gold. All points are free again.'),
  ('You find an Oath material in the dungeon: {0}.', 'Ти знаходиш у підземеллі матеріал клятви: {0}.', 'You find an Oath material in the dungeon: {0}.'),
  ('You hired {0} ({1}) for {2} gold. They wait at the tavern until you call them.', 'Ти найняв {0} ({1}) за {2} золота. Чекатиме в таверні, доки не покличеш.', 'You hired {0} ({1}) for {2} gold. They wait at the tavern until you call them.'),
  ('You hired {0} ({1}) for {2} gold. They will fight at your side.', 'Ти найняв {0} ({1}) за {2} золота. Битиметься поруч із тобою.', 'You hired {0} ({1}) for {2} gold. They will fight at your side.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.22.26 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

with t(k, uk, src) as (values
  ('e_cmp_ascend_gold', 'Піднесення коштує {0} золота', 'Ascension costs {0} gold'),
  ('e_cmp_ascend_level', '{0} має досягти рівня {1}, щоб піднестися', '{0} must reach level {1} to ascend'),
  ('e_cmp_at_cap', '{0} на вершині своєї рідкісності. Спершу піднеси', '{0} is at the top of their rarity. Ascend them first'),
  ('e_cmp_mastered', 'Уже опановано', 'Already mastered'),
  ('e_cmp_need_prev', 'Спершу вивчи вузол перед ним', 'Learn the node before it first'),
  ('e_cmp_no_points', 'У {0} не лишилося очок. Очки приходять із рівнями', '{0} has no points left. Points come with levels'),
  ('e_cmp_not_in_tree', 'Цього немає в дереві {0}', 'That is not in {0} tree'),
  ('e_cmp_recruit_gone', 'Цього найманця тут уже немає', 'That recruit is no longer here'),
  ('e_cmp_reroll_gold', 'Нові найманці коштують {0} золота', 'New recruits cost {0} gold'),
  ('e_cmp_reset_gold', 'Скидання коштує {0} золота', 'A reset costs {0} gold'),
  ('e_cmp_top_rarity', '{0} вже міфічний', '{0} is already Mythical'),
  ('e_not_middle_fight', 'Не посеред бою', 'Not in the middle of a fight'),
  ('l_cmp_avatar', '{0} постає, наче легенда: подвійна шкода на 3 ходи!', '{0} rises like a legend: double damage for 3 turns!'),
  ('l_cmp_breath', '{0} дає тобі друге дихання (+{1} ОЗ).', '{0} gives you a second breath (+{1} HP).'),
  ('l_cmp_crit', '{0} {1} його на {2}{3}{4} (критичний).', '{0} {1} it for {2}{3}{4} (critical).'),
  ('l_cmp_dodge', '{0} кидається на {1}, але той ухиляється.', '{0} turns on {1}, but it dodges.'),
  ('l_cmp_last_stand', '{0} не здається!', '{0} refuses to fall!'),
  ('l_cmp_martyr', '{0} витягає тебе з краю прірви (+{1} ОЗ) і падає.', '{0} pulls you back from the brink (+{1} HP) and falls.'),
  ('l_cmp_skill', '{0} застосовує {1}!', '{0} uses {1}!'),
  ('l_cmp_thorns', 'Шипи {0} ранять ворога на {1}.', 'Thorns on {0} tear the foe for {1}.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.22.26 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

with t(k, uk, src) as (values
  ('Sharpened Edge', 'Гостре лезо', 'Sharpened Edge'),
  ('+4% attack per rank.', '+4% до атаки за ранг.', '+4% attack per rank.'),
  ('Keen Eye', 'Пильне око', 'Keen Eye'),
  ('+3% critical chance per rank.', '+3% до шансу критичного удару за ранг.', '+3% critical chance per rank.'),
  ('Follow-Through', 'Добивання', 'Follow-Through'),
  ('+6% damage to foes under half HP, per rank.', '+6% шкоди ворогам, у яких менше половини ОЗ, за ранг.', '+6% damage to foes under half HP, per rank.'),
  ('Heavy Hand', 'Важка рука', 'Heavy Hand'),
  ('Every 4th hit deals 60% more.', 'Кожен 4-й удар завдає на 60% більше.', 'Every 4th hit deals 60% more.'),
  ('Bloodied Fury', 'Кривава лють', 'Bloodied Fury'),
  ('+3% damage for every 10% of its HP it has lost, per rank.', '+3% шкоди за кожні 10% втрачених ним ОЗ, за ранг.', '+3% damage for every 10% of its HP it has lost, per rank.'),
  ('Battle Cry', 'Бойовий клич', 'Battle Cry'),
  ('Skill, every 4 turns: a mighty blow for 180% damage.', 'Уміння, кожні 4 ходи: могутній удар на 180% шкоди.', 'Skill, every 4 turns: a mighty blow for 180% damage.'),
  ('Executioner', 'Кат', 'Executioner'),
  ('Keystone: +40% damage to foes under 30% HP, but 15% less HP.', 'Ключовий вузол: +40% шкоди ворогам, у яких менше 30% ОЗ, але на 15% менше ОЗ.', 'Keystone: +40% damage to foes under 30% HP, but 15% less HP.'),
  ('Thick Hide', 'Товста шкура', 'Thick Hide'),
  ('+5% HP per rank.', '+5% ОЗ за ранг.', '+5% HP per rank.'),
  ('Braced', 'Напоготові', 'Braced'),
  ('+5% armor per rank.', '+5% броні за ранг.', '+5% armor per rank.'),
  ('Shrug Off', 'Не зважати', 'Shrug Off'),
  ('Takes 3% less damage per rank.', 'Отримує на 3% менше шкоди за ранг.', 'Takes 3% less damage per rank.'),
  ('Last Stand', 'Останній рубіж', 'Last Stand'),
  ('Once per fight it stays up at 1 HP instead of falling.', 'Раз за бій лишається на ногах з 1 ОЗ замість того, щоб упасти.', 'Once per fight it stays up at 1 HP instead of falling.'),
  ('Iron Will', 'Залізна воля', 'Iron Will'),
  ('Takes 6% less magic damage per rank.', 'Отримує на 6% менше магічної шкоди за ранг.', 'Takes 6% less magic damage per rank.'),
  ('Shield Wall', 'Стіна щитів', 'Shield Wall'),
  ('Skill, every 5 turns: mends 25% of its HP and takes the foe''s next blow.', 'Уміння, кожні 5 ходів: відновлює 25% своїх ОЗ і приймає наступний удар ворога.', 'Skill, every 5 turns: mends 25% of its HP and takes the foe''s next blow.'),
  ('Bulwark Oath', 'Клятва оплоту', 'Bulwark Oath'),
  ('Keystone: +40% HP, but 20% less attack.', 'Ключовий вузол: +40% ОЗ, але на 20% менше атаки.', 'Keystone: +40% HP, but 20% less attack.'),
  ('Shoulder to Shoulder', 'Пліч-о-пліч', 'Shoulder to Shoulder'),
  ('+2% to your attack and spell power per rank while it fights beside you.', '+2% до твоєї атаки й сили чар за ранг, поки він б’ється поруч.', '+2% to your attack and spell power per rank while it fights beside you.'),
  ('Watchful', 'Пильний', 'Watchful'),
  ('+3% to your armor per rank while it fights beside you.', '+3% до твоєї броні за ранг, поки він б’ється поруч.', '+3% to your armor per rank while it fights beside you.'),
  ('Shared Breath', 'Спільний подих', 'Shared Breath'),
  ('Heals you 0.5% of your max HP every turn, per rank.', 'Щоходу лікує тебе на 0,5% твоїх макс. ОЗ, за ранг.', 'Heals you 0.5% of your max HP every turn, per rank.'),
  ('Rally', 'Згуртування', 'Rally'),
  ('While you are under 35% HP it deals 30% more damage.', 'Поки в тебе менше 35% ОЗ, він завдає на 30% більше шкоди.', 'While you are under 35% HP it deals 30% more damage.'),
  ('Kinship', 'Спорідненість', 'Kinship'),
  ('+1% to your critical chance per rank while it fights beside you.', '+1% до твого шансу критичного удару за ранг, поки він б’ється поруч.', '+1% to your critical chance per rank while it fights beside you.'),
  ('Oathbond', 'Узи клятви', 'Oathbond'),
  ('Skill, every 6 turns: takes the foe''s next blow for you and heals you 5%.', 'Уміння, кожні 6 ходів: приймає замість тебе наступний удар ворога і лікує тебе на 5%.', 'Skill, every 6 turns: takes the foe''s next blow for you and heals you 5%.'),
  ('Soulbound', 'Зв’язані душі', 'Soulbound'),
  ('Keystone: 20% of the damage it deals heals you, but it takes 15% more damage.', 'Ключовий вузол: 20% завданої ним шкоди лікує тебе, але він отримує на 15% більше шкоди.', 'Keystone: 20% of the damage it deals heals you, but it takes 15% more damage.'),
  ('Quick Feet', 'Прудкі ноги', 'Quick Feet'),
  ('+3% chance to dodge a blow, per rank.', '+3% до шансу ухилитися від удару, за ранг.', '+3% chance to dodge a blow, per rank.'),
  ('Opportunist', 'Опортуніст', 'Opportunist'),
  ('+4% chance to strike twice, per rank.', '+4% до шансу вдарити двічі, за ранг.', '+4% chance to strike twice, per rank.'),
  ('Second Wind', 'Друге дихання', 'Second Wind'),
  ('Mends 1% of its HP every turn, per rank.', 'Щоходу відновлює 1% своїх ОЗ, за ранг.', 'Mends 1% of its HP every turn, per rank.'),
  ('Ambush', 'Засідка', 'Ambush'),
  ('Its first hit in a fight deals double.', 'Його перший удар у бою завдає подвійної шкоди.', 'Its first hit in a fight deals double.'),
  ('Flow', 'Плинність', 'Flow'),
  ('+5% damage while above 70% HP, per rank.', '+5% шкоди, поки в нього понад 70% ОЗ, за ранг.', '+5% damage while above 70% HP, per rank.'),
  ('Blur', 'Марево', 'Blur'),
  ('Skill, every 5 turns: dodges the next 2 blows aimed at it.', 'Уміння, кожні 5 ходів: ухиляється від 2 наступних ударів по ньому.', 'Skill, every 5 turns: dodges the next 2 blows aimed at it.'),
  ('Frenzy', 'Шал', 'Frenzy'),
  ('Keystone: each hit adds 4% damage for the rest of the fight, but it loses 2% HP every turn.', 'Ключовий вузол: кожен удар додає 4% шкоди до кінця бою, але щоходу він втрачає 2% ОЗ.', 'Keystone: each hit adds 4% damage for the rest of the fight, but it loses 2% HP every turn.'),
  ('Legend''s Mantle', 'Мантія легенди', 'Legend''s Mantle'),
  ('+4% to all its stats per rank.', '+4% до всіх його показників за ранг.', '+4% to all its stats per rank.'),
  ('Starforged', 'Кований зорями', 'Starforged'),
  ('+5% damage per rank.', '+5% шкоди за ранг.', '+5% damage per rank.'),
  ('Undying', 'Невмирущий', 'Undying'),
  ('Mythic Presence', 'Міфічна присутність', 'Mythic Presence'),
  ('+10% armor for you and for it.', '+10% броні тобі й йому.', '+10% armor for you and for it.'),
  ('Echo', 'Відлуння', 'Echo'),
  ('+8% chance to strike twice, per rank.', '+8% до шансу вдарити двічі, за ранг.', '+8% chance to strike twice, per rank.'),
  ('Avatar', 'Аватар', 'Avatar'),
  ('Skill: the first time it drops under half HP, it deals double damage for 3 turns.', 'Уміння: коли його ОЗ уперше падають нижче половини, він 3 ходи завдає подвійної шкоди.', 'Skill: the first time it drops under half HP, it deals double damage for 3 turns.'),
  ('Living Legend', 'Жива легенда', 'Living Legend'),
  ('Keystone: +25% to all its stats.', 'Ключовий вузол: +25% до всіх його показників.', 'Keystone: +25% to all its stats.'),
  ('Shield Arm', 'Рука зі щитом', 'Shield Arm'),
  ('+4% chance to block half of a blow, per rank.', '+4% до шансу заблокувати половину удару, за ранг.', '+4% chance to block half of a blow, per rank.'),
  ('Provoke', 'Провокація', 'Provoke'),
  ('Foes go for it 50% more often, per rank.', 'Вороги нападають на нього на 50% частіше, за ранг.', 'Foes go for it 50% more often, per rank.'),
  ('Stonefoot', 'Кам’яна стопа', 'Stonefoot'),
  ('+6% HP per rank.', '+6% ОЗ за ранг.', '+6% HP per rank.'),
  ('Intercept', 'Перехоплення', 'Intercept'),
  ('While you are under 25% HP it takes the foe''s blows for you.', 'Поки в тебе менше 25% ОЗ, він приймає удари ворога замість тебе.', 'While you are under 25% HP it takes the foe''s blows for you.'),
  ('Spiked Shield', 'Щит із шипами', 'Spiked Shield'),
  ('Reflects 3% of the damage it takes, per rank.', 'Відбиває 3% отриманої шкоди, за ранг.', 'Reflects 3% of the damage it takes, per rank.'),
  ('Taunting Shout', 'Зухвалий окрик', 'Taunting Shout'),
  ('Skill, every 5 turns: strikes for 120% and takes the foe''s next blow.', 'Уміння, кожні 5 ходів: б’є на 120% і приймає наступний удар ворога.', 'Skill, every 5 turns: strikes for 120% and takes the foe''s next blow.'),
  ('Living Wall', 'Жива стіна', 'Living Wall'),
  ('Keystone: foes always strike it first, but it deals 30% less damage.', 'Ключовий вузол: вороги завжди б’ють спершу його, але він завдає на 30% менше шкоди.', 'Keystone: foes always strike it first, but it deals 30% less damage.'),
  ('Weapon Drill', 'Муштра зі зброєю', 'Weapon Drill'),
  ('Wide Swings', 'Широкі замахи', 'Wide Swings'),
  ('Rend', 'Розтин', 'Rend'),
  ('+10% critical damage per rank.', '+10% до критичної шкоди за ранг.', '+10% critical damage per rank.'),
  ('Whirlwind', 'Вихор', 'Whirlwind'),
  ('Its second strikes hit as hard as the first.', 'Його другі удари такі ж сильні, як перші.', 'Its second strikes hit as hard as the first.'),
  ('Relentless', 'Невблаганний', 'Relentless'),
  ('+5% chance to strike twice, per rank.', '+5% до шансу вдарити двічі, за ранг.', '+5% chance to strike twice, per rank.'),
  ('Cleave', 'Розруб', 'Cleave'),
  ('Skill, every 4 turns: a sweeping blow for 170% damage.', 'Уміння, кожні 4 ходи: розмашистий удар на 170% шкоди.', 'Skill, every 4 turns: a sweeping blow for 170% damage.'),
  ('Duelist', 'Дуелянт', 'Duelist'),
  ('Keystone: 40% more damage to bosses and ambushers, 15% less to everything else.', 'Ключовий вузол: на 40% більше шкоди босам і нападникам із засідки, на 15% менше всім іншим.', 'Keystone: 40% more damage to bosses and ambushers, 15% less to everything else.'),
  ('Attunement', 'Співзвучність', 'Attunement'),
  ('Pierce Ward', 'Пробиття захисту', 'Pierce Ward'),
  ('Ignores 4% of the foe''s resistance per rank.', 'Ігнорує 4% опору ворога за ранг.', 'Ignores 4% of the foe''s resistance per rank.'),
  ('Spark', 'Іскра', 'Spark'),
  ('Overload', 'Перевантаження', 'Overload'),
  ('Every 5th spell deals double.', 'Кожне 5-те закляття завдає подвійної шкоди.', 'Every 5th spell deals double.'),
  ('Focus', 'Зосередження', 'Focus'),
  ('+6% damage to bosses per rank.', '+6% шкоди босам за ранг.', '+6% damage to bosses per rank.'),
  ('Firestorm', 'Вогняна буря', 'Firestorm'),
  ('Skill, every 5 turns: a storm for 220% damage.', 'Уміння, кожні 5 ходів: буря на 220% шкоди.', 'Skill, every 5 turns: a storm for 220% damage.'),
  ('Glass Cannon', 'Скляна гармата', 'Glass Cannon'),
  ('Keystone: +45% damage, but 30% less HP.', 'Ключовий вузол: +45% шкоди, але на 30% менше ОЗ.', 'Keystone: +45% damage, but 30% less HP.'),
  ('Dark Insight', 'Темне прозріння', 'Dark Insight'),
  ('+4% critical chance per rank.', '+4% до шансу критичного удару за ранг.', '+4% critical chance per rank.'),
  ('Mana Shield', 'Щит мани', 'Mana Shield'),
  ('Curse Lore', 'Знання прокльонів', 'Curse Lore'),
  ('Doom', 'Приреченість', 'Doom'),
  ('+40% damage to foes under 30% HP.', '+40% шкоди ворогам, у яких менше 30% ОЗ.', '+40% damage to foes under 30% HP.'),
  ('Blink', 'Мить', 'Blink'),
  ('+4% chance to dodge a blow, per rank.', '+4% до шансу ухилитися від удару, за ранг.', '+4% chance to dodge a blow, per rank.'),
  ('Hex Bolt', 'Стріла пристріту', 'Hex Bolt'),
  ('Skill, every 4 turns: two hexes for 90% each.', 'Уміння, кожні 4 ходи: два пристріти по 90% кожен.', 'Skill, every 4 turns: two hexes for 90% each.'),
  ('Pact of Ash', 'Попелиста угода', 'Pact of Ash'),
  ('Keystone: 15% of its damage heals you, but it has 20% less HP.', 'Ключовий вузол: 15% його шкоди лікує тебе, але в нього на 20% менше ОЗ.', 'Keystone: 15% of its damage heals you, but it has 20% less HP.'),
  ('Steady Aim', 'Твердий приціл', 'Steady Aim'),
  ('Barbed Arrows', 'Зазублені стріли', 'Barbed Arrows'),
  ('Volley', 'Залп', 'Volley'),
  ('+4% chance to loose a second arrow, per rank.', '+4% до шансу випустити другу стрілу, за ранг.', '+4% chance to loose a second arrow, per rank.'),
  ('Pin Down', 'Пришпилити', 'Pin Down'),
  ('Its critical hits deal 50% more.', 'Його критичні удари завдають на 50% більше.', 'Its critical hits deal 50% more.'),
  ('Big Game', 'Велика здобич', 'Big Game'),
  ('Rain of Arrows', 'Дощ стріл', 'Rain of Arrows'),
  ('Skill, every 4 turns: three arrows for 70% each.', 'Уміння, кожні 4 ходи: три стріли по 70% кожна.', 'Skill, every 4 turns: three arrows for 70% each.'),
  ('Sniper', 'Снайпер', 'Sniper'),
  ('Keystone: its first shot in a fight deals 150% more, but its other shots 10% less.', 'Ключовий вузол: його перший постріл у бою завдає на 150% більше, але інші постріли на 10% менше.', 'Keystone: its first shot in a fight deals 150% more, but its other shots 10% less.'),
  ('Light Step', 'Легкий крок', 'Light Step'),
  ('Hunter', 'Мисливець', 'Hunter'),
  ('Cut Deep', 'Глибокий поріз', 'Cut Deep'),
  ('From the Shadows', 'З тіні', 'From the Shadows'),
  ('Twin Blades', 'Парні клинки', 'Twin Blades'),
  ('Ambush Strike', 'Удар із засідки', 'Ambush Strike'),
  ('Skill, every 4 turns: a hidden strike for 170% damage.', 'Уміння, кожні 4 ходи: прихований удар на 170% шкоди.', 'Skill, every 4 turns: a hidden strike for 170% damage.'),
  ('Predator', 'Хижак', 'Predator'),
  ('Keystone: +40% damage to foes under 30% HP, but 10% less HP.', 'Ключовий вузол: +40% шкоди ворогам, у яких менше 30% ОЗ, але на 10% менше ОЗ.', 'Keystone: +40% damage to foes under 30% HP, but 10% less HP.'),
  ('Soothing Hands', 'Заспокійливі руки', 'Soothing Hands'),
  ('Heals you 0.4% of your max HP more every turn, per rank.', 'Щоходу лікує тебе ще на 0,4% твоїх макс. ОЗ, за ранг.', 'Heals you 0.4% of your max HP more every turn, per rank.'),
  ('Blessed Lore', 'Благословенне знання', 'Blessed Lore'),
  ('Its healing is 10% stronger per rank.', 'Його лікування на 10% сильніше за ранг.', 'Its healing is 10% stronger per rank.'),
  ('Sanctuary', 'Святилище', 'Sanctuary'),
  ('Second Breath', 'Друге дихання', 'Second Breath'),
  ('Once per fight, when you drop under 30% HP, it heals you 20%.', 'Раз за бій, коли в тебе стає менше 30% ОЗ, він лікує тебе на 20%.', 'Once per fight, when you drop under 30% HP, it heals you 20%.'),
  ('Grace', 'Благодать', 'Grace'),
  ('Mends 1% of its own HP every turn, per rank.', 'Щоходу відновлює 1% власних ОЗ, за ранг.', 'Mends 1% of its own HP every turn, per rank.'),
  ('Mass Mend', 'Загальне зцілення', 'Mass Mend'),
  ('Skill, every 5 turns: heals you 12% of your max HP.', 'Уміння, кожні 5 ходів: лікує тебе на 12% твоїх макс. ОЗ.', 'Skill, every 5 turns: heals you 12% of your max HP.'),
  ('Martyr', 'Мученик', 'Martyr'),
  ('Keystone: once per fight, when you drop under 25% HP, it heals you 35% and falls itself.', 'Ключовий вузол: раз за бій, коли в тебе стає менше 25% ОЗ, він лікує тебе на 35% і сам падає.', 'Keystone: once per fight, when you drop under 25% HP, it heals you 35% and falls itself.'),
  ('Holy Fire', 'Святий вогонь', 'Holy Fire'),
  ('Judgement', 'Суд', 'Judgement'),
  ('Zeal', 'Запал', 'Zeal'),
  ('Wrath', 'Гнів', 'Wrath'),
  ('Blessed Armor', 'Благословенна броня', 'Blessed Armor'),
  ('Smite', 'Кара', 'Smite'),
  ('Skill, every 4 turns: holy light for 180% damage.', 'Уміння, кожні 4 ходи: святе світло на 180% шкоди.', 'Skill, every 4 turns: holy light for 180% damage.'),
  ('Crusade', 'Хрестовий похід', 'Crusade'),
  ('Keystone: +35% damage, but its healing is halved.', 'Ключовий вузол: +35% шкоди, але його лікування вдвічі слабше.', 'Keystone: +35% damage, but its healing is halved.'),
  ('Still Mind', 'Тихий розум', 'Still Mind'),
  ('Breathwork', 'Дихальні вправи', 'Breathwork'),
  ('Iron Skin', 'Залізна шкіра', 'Iron Skin'),
  ('Unbroken', 'Незламний', 'Unbroken'),
  ('Centered', 'Зосереджений', 'Centered'),
  ('Inner Calm', 'Внутрішній спокій', 'Inner Calm'),
  ('Empty Hand', 'Порожня рука', 'Empty Hand'),
  ('Keystone: +15% chance to dodge, but 15% less HP.', 'Ключовий вузол: +15% до шансу ухилитися, але на 15% менше ОЗ.', 'Keystone: +15% chance to dodge, but 15% less HP.'),
  ('Swift Fists', 'Швидкі кулаки', 'Swift Fists'),
  ('Pressure Points', 'Больові точки', 'Pressure Points'),
  ('Momentum', 'Розгін', 'Momentum'),
  ('Flurry', 'Шквал', 'Flurry'),
  ('Tiger Stance', 'Стійка тигра', 'Tiger Stance'),
  ('Hundred Fists', 'Сто кулаків', 'Hundred Fists'),
  ('Skill, every 4 turns: five quick blows for 40% each.', 'Уміння, кожні 4 ходи: п’ять швидких ударів по 40% кожен.', 'Skill, every 4 turns: five quick blows for 40% each.'),
  ('Storm of Blows', 'Буря ударів', 'Storm of Blows'),
  ('Grave Chill', 'Могильний холод', 'Grave Chill'),
  ('Bone Armor', 'Кістяна броня', 'Bone Armor'),
  ('Life Tap', 'Відбір життя', 'Life Tap'),
  ('3% of its damage heals you, per rank.', '3% його шкоди лікує тебе, за ранг.', '3% of its damage heals you, per rank.'),
  ('Deathless', 'Безсмертний', 'Deathless'),
  ('Ghoulish Vigor', 'Упирева міць', 'Ghoulish Vigor'),
  ('Soul Drain', 'Висмоктування душі', 'Soul Drain'),
  ('Skill, every 5 turns: drains the foe for 150% damage and heals you 5%.', 'Уміння, кожні 5 ходів: висмоктує ворога на 150% шкоди і лікує тебе на 5%.', 'Skill, every 5 turns: drains the foe for 150% damage and heals you 5%.'),
  ('Lich Pact', 'Угода ліча', 'Lich Pact'),
  ('Rot', 'Гниль', 'Rot'),
  ('Blight', 'Пошесть', 'Blight'),
  ('Contagion', 'Зараза', 'Contagion'),
  ('Death Mark', 'Мітка смерті', 'Death Mark'),
  ('Carrion', 'Падло', 'Carrion'),
  ('Plague Burst', 'Вибух чуми', 'Plague Burst'),
  ('Skill, every 5 turns: a burst of plague for 200% damage.', 'Уміння, кожні 5 ходів: вибух чуми на 200% шкоди.', 'Skill, every 5 turns: a burst of plague for 200% damage.'),
  ('Pestilence', 'Мор', 'Pestilence'),
  ('Oak Skin', 'Дубова шкіра', 'Oak Skin'),
  ('Verdant Touch', 'Зелений дотик', 'Verdant Touch'),
  ('Heals you 0.4% of your max HP every turn, per rank.', 'Щоходу лікує тебе на 0,4% твоїх макс. ОЗ, за ранг.', 'Heals you 0.4% of your max HP every turn, per rank.'),
  ('Regrowth', 'Відростання', 'Regrowth'),
  ('Lifebloom', 'Цвіт життя', 'Lifebloom'),
  ('Bark Ward', 'Захист кори', 'Bark Ward'),
  ('Rejuvenate', 'Омолодження', 'Rejuvenate'),
  ('Skill, every 5 turns: heals you 10% and itself 15%.', 'Уміння, кожні 5 ходів: лікує тебе на 10%, а себе на 15%.', 'Skill, every 5 turns: heals you 10% and itself 15%.'),
  ('Heart of the Grove', 'Серце гаю', 'Heart of the Grove'),
  ('Keystone: its healing is 50% stronger, but it deals 25% less damage.', 'Ключовий вузол: його лікування на 50% сильніше, але він завдає на 25% менше шкоди.', 'Keystone: its healing is 50% stronger, but it deals 25% less damage.'),
  ('Thorn Hide', 'Колюча шкура', 'Thorn Hide'),
  ('Wild Growth', 'Дикий ріст', 'Wild Growth'),
  ('Briar Patch', 'Ожинові хащі', 'Briar Patch'),
  ('Feral Rage', 'Звіряча лють', 'Feral Rage'),
  ('Venom Barbs', 'Отруйні шипи', 'Venom Barbs'),
  ('Bramble Lash', 'Удар терну', 'Bramble Lash'),
  ('Skill, every 4 turns: two lashes for 100% each.', 'Уміння, кожні 4 ходи: два удари батогом по 100% кожен.', 'Skill, every 4 turns: two lashes for 100% each.'),
  ('Thornwall', 'Тернова стіна', 'Thornwall'),
  ('Keystone: reflects 20% more damage and foes go for it more, but 20% less attack.', 'Ключовий вузол: відбиває на 20% більше шкоди, і вороги частіше нападають на нього, але на 20% менше атаки.', 'Keystone: reflects 20% more damage and foes go for it more, but 20% less attack.'),
  ('Inspiring Tune', 'Надихаючий мотив', 'Inspiring Tune'),
  ('Ballad of Steel', 'Балада сталі', 'Ballad of Steel'),
  ('Lucky Verse', 'Щасливий куплет', 'Lucky Verse'),
  ('Encore', 'Біс', 'Encore'),
  ('Soothing Song', 'Заспокійлива пісня', 'Soothing Song'),
  ('Rousing Ballad', 'Бадьора балада', 'Rousing Ballad'),
  ('Skill, every 5 turns: heals you 6% and lifts your spirit.', 'Уміння, кожні 5 ходів: лікує тебе на 6% і підносить дух.', 'Skill, every 5 turns: heals you 6% and lifts your spirit.'),
  ('Anthem', 'Гімн', 'Anthem'),
  ('Keystone: doubles what its Troubadour songs give you, but it deals 30% less damage.', 'Ключовий вузол: подвоює те, що дають тобі його пісні трубадура, але він завдає на 30% менше шкоди.', 'Keystone: doubles what its Troubadour songs give you, but it deals 30% less damage.'),
  ('Sharp Tongue', 'Гострий язик', 'Sharp Tongue'),
  ('Mocking Verse', 'Глузливий вірш', 'Mocking Verse'),
  ('Drumbeat', 'Барабанний бій', 'Drumbeat'),
  ('Crescendo', 'Крещендо', 'Crescendo'),
  ('Dissonance', 'Дисонанс', 'Dissonance'),
  ('Cutting Verse', 'Різкий вірш', 'Cutting Verse'),
  ('Skill, every 4 turns: a cruel verse for 170% damage.', 'Уміння, кожні 4 ходи: жорстокий вірш на 170% шкоди.', 'Skill, every 4 turns: a cruel verse for 170% damage.'),
  ('Saga of Heroes', 'Сага про героїв', 'Saga of Heroes'),
  ('Bulwark', 'Оплот', 'Bulwark'),
  ('Warlord', 'Воєвода', 'Warlord'),
  ('Elementalist', 'Стихійник', 'Elementalist'),
  ('Occultist', 'Окультист', 'Occultist'),
  ('Marksman', 'Стрілець', 'Marksman'),
  ('Stalker', 'Переслідувач', 'Stalker'),
  ('Shepherd', 'Пастир', 'Shepherd'),
  ('Purifier', 'Очисник', 'Purifier'),
  ('Sage', 'Мудрець', 'Sage'),
  ('Striker', 'Ударник', 'Striker'),
  ('Bonecaller', 'Кличник кісток', 'Bonecaller'),
  ('Plaguebringer', 'Носій чуми', 'Plaguebringer'),
  ('Wildheart', 'Дике серце', 'Wildheart'),
  ('Thornspeaker', 'Голос терну', 'Thornspeaker'),
  ('Troubadour', 'Трубадур', 'Troubadour'),
  ('Skald', 'Скальд', 'Skald'),
  ('Temple Acolyte', 'Храмовий служка', 'Temple Acolyte'),
  ('Sworn to the Dawn Chapel. Prays loudly, mends quietly.', 'Присягнув Каплиці Світанку. Молиться гучно, лікує тихо.', 'Sworn to the Dawn Chapel. Prays loudly, mends quietly.'),
  ('Wandering Bard', 'Мандрівний бард', 'Wandering Bard'),
  ('Sings of your deeds, mostly true. The foes hate the chorus.', 'Співає про твої подвиги, здебільшого правдиво. Вороги ненавидять приспів.', 'Sings of your deeds, mostly true. The foes hate the chorus.'),
  ('Wandering Monk', 'Мандрівний монах', 'Wandering Monk'),
  ('Walked here barefoot from the mountain monasteries. Hits like a falling bell.', 'Прийшов сюди босоніж із гірських монастирів. Б’є, як дзвін, що падає.', 'Walked here barefoot from the mountain monasteries. Hits like a falling bell.'),
  ('Grave Scholar', 'Цвинтарний книжник', 'Grave Scholar'),
  ('Reads the dead like books. The books read back.', 'Читає мерців, як книги. Книги читають його у відповідь.', 'Reads the dead like books. The books read back.'),
  ('Grove Keeper', 'Хранитель гаю', 'Grove Keeper'),
  ('Speaks for the old woods and brings a little of them into every fight.', 'Говорить від імені старих лісів і приносить їх дрібку в кожен бій.', 'Speaks for the old woods and brings a little of them into every fight.'),
  ('Fealty Shard', 'Уламок вірності', 'Fealty Shard'),
  ('Oathstone', 'Камінь клятви', 'Oathstone'),
  ('Heartbound Ember', 'Жарина зв’язаних сердець', 'Heartbound Ember'),
  ('Kingsworn Seal', 'Печатка королівської присяги', 'Kingsworn Seal'),
  ('Thornfather''s Tear', 'Сльоза Терноотця', 'Thornfather''s Tear')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.22.26 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
