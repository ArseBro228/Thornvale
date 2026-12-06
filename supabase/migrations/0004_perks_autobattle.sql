-- v0.1.2: subclasses + perk tree, and auto-battle.
--
-- Subclasses: at level 5 every hero picks one of three subclasses for their
-- class. From level 5 on, each level gives 1 perk point (16 at level 20).
-- Each subclass tree has 7 perks in 4 tiers (17 ranks in total), so a level 20
-- hero cannot max everything and has to choose.
--   Tier 1: level 5.   Tier 2: level 10 and 3 points in the tree.
--   Tier 3: level 15 and 6 points.   Tier 4 (capstone): level 20 and 10 points.
-- Resetting perks (and subclass) costs 25 gold per level.
--
-- Auto-battle: unlocked after 50 monster kills. While on, the server starts the
-- next hunt in the chosen zone as soon as one ends, as long as the hero has at
-- least 35% HP; otherwise the game waits for HP to regenerate and continues.
-- It runs while the game is open (no offline progress yet).

alter table public.characters
  add column subclass  text,
  add column auto_zone text references public.zones(id);

create table public.subclasses (
  id          text primary key,
  class       text not null check (class in ('warden','arcanist','ranger')),
  name        text not null,
  description text not null,
  sort        int  not null
);

create table public.perks (
  id          text primary key,
  subclass_id text not null references public.subclasses(id),
  tier        int  not null check (tier between 1 and 4),
  sort        int  not null,
  name        text not null,
  flavor      text,
  effect      text not null check (effect in (
    'atk_pct','def_pct','hp_pct','crit','dodge','crit_dmg','lifesteal','first_strike',
    'double_strike','thorns','weaken','pet','xp_pct','gold_pct','loot_pct','boss_pct','hunt_speed')),
  per_rank    numeric not null,
  max_rank    int not null
);

create table public.character_perks (
  character_id uuid not null references public.characters(id) on delete cascade,
  perk_id      text not null references public.perks(id),
  rank         int  not null check (rank > 0),
  primary key (character_id, perk_id)
);

alter table public.subclasses      enable row level security;
alter table public.perks           enable row level security;
alter table public.character_perks enable row level security;
create policy "content is public" on public.subclasses for select using (true);
create policy "content is public" on public.perks      for select using (true);
create policy "own perks" on public.character_perks for select to authenticated
  using (character_id in (select id from public.characters where user_id = auth.uid()));
grant select on public.subclasses, public.perks to anon, authenticated;
grant select on public.character_perks to authenticated;

-- ---------------------------------------------------------------------------
-- Content
-- ---------------------------------------------------------------------------

insert into public.subclasses (id, class, name, description, sort) values
('bulwark',      'warden',   'Bulwark',      'An unmovable wall. Huge armor and health, outlasts anything.', 1),
('thornguard',   'warden',   'Thornguard',   'Armor grown from briars. Every blow that lands on you hurts the attacker.', 2),
('warbringer',   'warden',   'Warbringer',   'Forget the shield. Heavy strikes, cleaves and a taste for bosses.', 3),
('emberwright',  'arcanist', 'Emberwright',  'Fire and fury. The biggest single hits in the valley.', 1),
('hexweaver',    'arcanist', 'Hexweaver',    'Curses that weaken foes and drain their life into yours.', 2),
('rootcaller',   'arcanist', 'Rootcaller',   'Speaks with the old wood. Living vines fight beside you.', 3),
('sharpshooter', 'ranger',   'Sharpshooter', 'One arrow, one kill. Critical hits of terrifying size.', 1),
('shadowstalker','ranger',   'Shadowstalker','Never where the blow lands. Dodges, double strikes and stolen coin.', 2),
('beastmaster',  'ranger',   'Beastmaster',  'A wolf at your side and the trails in your blood. Faster hunts.', 3);

insert into public.perks (id, subclass_id, tier, sort, name, flavor, effect, per_rank, max_rank) values
-- Bulwark
('bw_iron_skin',   'bulwark', 1, 1, 'Iron Skin',     'Scars harden into plate.',               'def_pct',      0.06, 3),
('bw_deep_roots',  'bulwark', 1, 2, 'Deep Roots',    null,                                     'hp_pct',       0.05, 3),
('bw_intimidate',  'bulwark', 2, 1, 'Intimidate',    'They hesitate. They always hesitate.',   'weaken',       0.05, 3),
('bw_second_wind', 'bulwark', 2, 2, 'Second Wind',   null,                                     'lifesteal',    0.03, 3),
('bw_shieldwall',  'bulwark', 3, 1, 'Shieldwall',    null,                                     'def_pct',      0.08, 2),
('bw_oakheart',    'bulwark', 3, 2, 'Oakheart',      null,                                     'hp_pct',       0.08, 2),
('bw_unbreakable', 'bulwark', 4, 1, 'Unbreakable',   'The valley could fall. You would not.',  'def_pct',      0.20, 1),
-- Thornguard
('tg_barbed_mail', 'thornguard', 1, 1, 'Barbed Mail', null,                                    'thorns',       0.15, 3),
('tg_hardened',    'thornguard', 1, 2, 'Hardened',    null,                                    'def_pct',      0.05, 3),
('tg_briar_hide',  'thornguard', 2, 1, 'Briar Hide',  'Your skin bristles with green spines.', 'thorns',       0.15, 3),
('tg_blood_thorns','thornguard', 2, 2, 'Blood Thorns',null,                                    'lifesteal',    0.03, 3),
('tg_rooted',      'thornguard', 3, 1, 'Rooted',      null,                                    'hp_pct',       0.07, 2),
('tg_spite',       'thornguard', 3, 2, 'Spite',       null,                                    'atk_pct',      0.05, 2),
('tg_crown',       'thornguard', 4, 1, 'Crown of Thorns', 'You and the briars are one now.',   'thorns',       0.50, 1),
-- Warbringer
('wb_heavy_blows', 'warbringer', 1, 1, 'Heavy Blows',    null,                                 'atk_pct',      0.04, 3),
('wb_opening',     'warbringer', 1, 2, 'Opening Strike', null,                                 'first_strike', 0.25, 3),
('wb_cleave',      'warbringer', 2, 1, 'Cleave',         null,                                 'double_strike',0.05, 3),
('wb_brutal',      'warbringer', 2, 2, 'Brutal',         null,                                 'crit_dmg',     0.15, 3),
('wb_bloodlust',   'warbringer', 3, 1, 'Bloodlust',      null,                                 'lifesteal',    0.04, 2),
('wb_kingslayer',  'warbringer', 3, 2, 'Kingslayer',     'Crowns break like anything else.',   'boss_pct',     0.10, 2),
('wb_warlord',     'warbringer', 4, 1, 'Warlord',        null,                                 'atk_pct',      0.15, 1),
-- Emberwright
('ew_kindling',    'emberwright', 1, 1, 'Kindling',      null,                                 'atk_pct',      0.04, 3),
('ew_flashfire',   'emberwright', 1, 2, 'Flashfire',     'The first spell is always the loudest.', 'first_strike', 0.30, 3),
('ew_searing',     'emberwright', 2, 1, 'Searing Mind',  null,                                 'crit',         0.02, 3),
('ew_combustion',  'emberwright', 2, 2, 'Combustion',    null,                                 'crit_dmg',     0.15, 3),
('ew_wildfire',    'emberwright', 3, 1, 'Wildfire',      null,                                 'double_strike',0.06, 2),
('ew_ash_shield',  'emberwright', 3, 2, 'Ash Shield',    null,                                 'def_pct',      0.08, 2),
('ew_inferno',     'emberwright', 4, 1, 'Inferno',       'Let it all burn.',                   'atk_pct',      0.18, 1),
-- Hexweaver
('hx_wither',      'hexweaver', 1, 1, 'Withering Curse', null,                                 'weaken',       0.05, 3),
('hx_siphon',      'hexweaver', 1, 2, 'Soul Siphon',     null,                                 'lifesteal',    0.03, 3),
('hx_ill_omen',    'hexweaver', 2, 1, 'Ill Omen',        null,                                 'crit',         0.02, 3),
('hx_plenty',      'hexweaver', 2, 2, 'Hex of Plenty',   'Their purses feel lighter. Yours, heavier.', 'gold_pct', 0.08, 3),
('hx_doom',        'hexweaver', 3, 1, 'Doom',            null,                                 'boss_pct',     0.10, 2),
('hx_sigil',       'hexweaver', 3, 2, 'Warding Sigil',   null,                                 'hp_pct',       0.07, 2),
('hx_malediction', 'hexweaver', 4, 1, 'Grand Malediction', 'Even kings kneel to a good curse.', 'weaken',      0.20, 1),
-- Rootcaller
('rc_barkskin',    'rootcaller', 1, 1, 'Barkskin',       null,                                 'def_pct',      0.06, 3),
('rc_vigor',       'rootcaller', 1, 2, 'Verdant Vigor',  null,                                 'hp_pct',       0.05, 3),
('rc_thornlash',   'rootcaller', 2, 1, 'Thornlash',      'Vines rise from the ground to whip your foes.', 'pet', 0.08, 3),
('rc_forager',     'rootcaller', 2, 2, 'Forager',        null,                                 'loot_pct',     0.10, 3),
('rc_lifebloom',   'rootcaller', 3, 1, 'Lifebloom',      null,                                 'lifesteal',    0.04, 2),
('rc_swift_paths', 'rootcaller', 3, 2, 'Swift Paths',    'The forest opens a way for you.',    'hunt_speed',   0.06, 2),
('rc_grove_heart', 'rootcaller', 4, 1, 'Heart of the Grove', null,                             'pet',          0.30, 1),
-- Sharpshooter
('ss_steady_aim',  'sharpshooter', 1, 1, 'Steady Aim',   null,                                 'crit',         0.02, 3),
('ss_ambush',      'sharpshooter', 1, 2, 'Ambush',       null,                                 'first_strike', 0.30, 3),
('ss_piercing',    'sharpshooter', 2, 1, 'Piercing Shots', null,                               'atk_pct',      0.04, 3),
('ss_deadeye',     'sharpshooter', 2, 2, 'Deadeye',      null,                                 'crit_dmg',     0.15, 3),
('ss_volley',      'sharpshooter', 3, 1, 'Volley',       null,                                 'double_strike',0.06, 2),
('ss_big_game',    'sharpshooter', 3, 2, 'Big Game',     null,                                 'boss_pct',     0.10, 2),
('ss_perfect',     'sharpshooter', 4, 1, 'Perfect Shot', 'Through the eye. Every time.',       'crit_dmg',     0.60, 1),
-- Shadowstalker
('sh_light_feet',  'shadowstalker', 1, 1, 'Light Feet',  null,                                 'dodge',        0.015, 3),
('sh_pickpocket',  'shadowstalker', 1, 2, 'Pickpocket',  null,                                 'gold_pct',     0.08, 3),
('sh_twin_blades', 'shadowstalker', 2, 1, 'Twin Blades', null,                                 'double_strike',0.05, 3),
('sh_vanish',      'shadowstalker', 2, 2, 'Vanish',      null,                                 'dodge',        0.02, 3),
('sh_treasure',    'shadowstalker', 3, 1, 'Treasure Sense', null,                              'loot_pct',     0.12, 2),
('sh_backstab',    'shadowstalker', 3, 2, 'Backstab',    null,                                 'first_strike', 0.40, 2),
('sh_phantom',     'shadowstalker', 4, 1, 'Phantom',     'Two of you? Three? Nobody is sure.', 'double_strike',0.15, 1),
-- Beastmaster
('bm_wolf',        'beastmaster', 1, 1, 'Wolf Companion', 'A grey wolf hunts at your side.',   'pet',          0.08, 3),
('bm_tracker',     'beastmaster', 1, 2, 'Tracker',       null,                                 'hunt_speed',   0.06, 3),
('bm_pack',        'beastmaster', 2, 1, 'Pack Tactics',  null,                                 'atk_pct',      0.04, 3),
('bm_thick_fur',   'beastmaster', 2, 2, 'Thick Fur',     null,                                 'hp_pct',       0.05, 3),
('bm_lore',        'beastmaster', 3, 1, 'Hunting Lore',  null,                                 'xp_pct',       0.08, 2),
('bm_bond',        'beastmaster', 3, 2, 'Savage Bond',   null,                                 'lifesteal',    0.04, 2),
('bm_alpha',       'beastmaster', 4, 1, 'Alpha',         'The whole forest answers your howl.','pet',          0.30, 1);

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

-- Sum of one perk effect for a hero (0 if none).
create or replace function public.perk_bonus(cid uuid, eff text) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce(sum(cp.rank * p.per_rank), 0)
    from public.character_perks cp join public.perks p on p.id = cp.perk_id
   where cp.character_id = cid and p.effect = eff
$$;

create or replace function public.perk_points_total(lvl int) returns int
language sql immutable as $$ select greatest(0, lvl - 4) $$;

-- Derived stats now include percentage perks.
create or replace function public.char_stats(cid uuid)
returns table (str int, agi int, intellect int, vit int, atk int, def int,
               max_hp int, crit numeric, dodge numeric)
language plpgsql stable security definer set search_path = public as $$
declare
  c public.characters;
  g record;
  primary_stat int;
begin
  select * into c from public.characters where id = cid;
  select coalesce(sum(t.atk),0) atk, coalesce(sum(t.def),0) def,
         coalesce(sum(t.str),0) str, coalesce(sum(t.agi),0) agi,
         coalesce(sum(t.intellect),0) intellect, coalesce(sum(t.vit),0) vit
    into g
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = cid and i.equipped;

  str := c.str + g.str; agi := c.agi + g.agi;
  intellect := c.intellect + g.intellect; vit := c.vit + g.vit;
  primary_stat := case c.class when 'warden' then str when 'arcanist' then intellect else agi end;

  atk := g.atk + primary_stat * 2 + c.level
         + case c.class when 'arcanist' then (intellect * 0.4)::int else 0 end;
  def := g.def + vit / 2 + case c.class when 'warden' then str / 3 else 0 end;
  max_hp := 40 + vit * 8 + c.level * 5 + case c.class when 'warden' then 20 else 0 end;
  crit := 0.03 + agi * 0.005 + case c.class when 'ranger' then 0.05 else 0 end;
  dodge := agi * 0.003;

  atk    := round(atk    * (1 + public.perk_bonus(cid, 'atk_pct')));
  def    := round(def    * (1 + public.perk_bonus(cid, 'def_pct')));
  max_hp := round(max_hp * (1 + public.perk_bonus(cid, 'hp_pct')));
  crit   := least(0.50, crit  + public.perk_bonus(cid, 'crit'));
  dodge  := least(0.35, dodge + public.perk_bonus(cid, 'dodge'));
  return next;
end $$;

-- All combat-relevant perk values in one row.
create or replace function public.perk_set(cid uuid)
returns table (crit_dmg numeric, lifesteal numeric, first_strike numeric, double_strike numeric,
               thorns numeric, weaken numeric, pet numeric, xp_pct numeric, gold_pct numeric,
               loot_pct numeric, boss_pct numeric, hunt_speed numeric)
language sql stable security definer set search_path = public as $$
  select public.perk_bonus(cid,'crit_dmg'), least(0.30, public.perk_bonus(cid,'lifesteal')),
         public.perk_bonus(cid,'first_strike'), least(0.50, public.perk_bonus(cid,'double_strike')),
         public.perk_bonus(cid,'thorns'), least(0.50, public.perk_bonus(cid,'weaken')),
         public.perk_bonus(cid,'pet'), public.perk_bonus(cid,'xp_pct'), public.perk_bonus(cid,'gold_pct'),
         public.perk_bonus(cid,'loot_pct'), public.perk_bonus(cid,'boss_pct'),
         least(0.40, public.perk_bonus(cid,'hunt_speed'))
$$;

-- ---------------------------------------------------------------------------
-- Player actions
-- ---------------------------------------------------------------------------

create or replace function public.choose_subclass(p_subclass text)
returns void language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.subclasses;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.level < 5 then raise exception 'Subclasses unlock at level 5'; end if;
  if c.subclass is not null then raise exception 'You already follow a path. Reset your perks to change it.'; end if;
  select * into s from public.subclasses where id = p_subclass;
  if s.id is null or s.class <> c.class then raise exception 'That path is not for your class'; end if;
  update public.characters set subclass = s.id where id = c.id;
  perform public.write_log(c.id, 'level', format('You chose the path of the %s.', s.name));
end $$;

create or replace function public.learn_perk(p_perk text)
returns void language plpgsql security definer set search_path = public as $$
declare c public.characters; p public.perks; spent int; in_tree int; cur int; need_lvl int; need_pts int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select * into p from public.perks where id = p_perk;
  if p.id is null then raise exception 'Unknown perk'; end if;
  if c.subclass is distinct from p.subclass_id then raise exception 'That perk is not on your path'; end if;
  select coalesce(sum(rank),0) into spent from public.character_perks where character_id = c.id;
  if spent >= public.perk_points_total(c.level) then raise exception 'No perk points left'; end if;
  select coalesce(rank,0) into cur from public.character_perks where character_id = c.id and perk_id = p.id;
  cur := coalesce(cur, 0);
  if cur >= p.max_rank then raise exception 'Already at max rank'; end if;
  need_lvl := case p.tier when 1 then 5 when 2 then 10 when 3 then 15 else 20 end;
  need_pts := case p.tier when 1 then 0 when 2 then 3 when 3 then 6 else 10 end;
  in_tree := spent;  -- every point is in the hero's single tree
  if c.level < need_lvl then raise exception 'Tier % needs level %', p.tier, need_lvl; end if;
  if in_tree < need_pts then raise exception 'Tier % needs % points spent in your tree', p.tier, need_pts; end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  insert into public.character_perks (character_id, perk_id, rank) values (c.id, p.id, 1)
  on conflict (character_id, perk_id) do update set rank = character_perks.rank + 1;
end $$;

create or replace function public.reset_perks()
returns int language plpgsql security definer set search_path = public as $$
declare c public.characters; cost int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.subclass is null then raise exception 'Nothing to reset'; end if;
  cost := c.level * 25;
  if c.gold < cost then raise exception 'Resetting costs % gold', cost; end if;
  delete from public.character_perks where character_id = c.id;
  update public.characters set subclass = null, gold = gold - cost where id = c.id;
  update public.characters set hp = least(hp, (select max_hp from public.char_stats(c.id))) where id = c.id;
  perform public.write_log(c.id, 'info', format('You forget your path (%s gold). Choose again.', cost));
  return cost;
end $$;

create or replace function public.set_auto_battle(p_zone text)
returns void language plpgsql security definer set search_path = public as $$
declare c public.characters; z public.zones;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if p_zone is null then
    update public.characters set auto_zone = null where id = c.id;
    return;
  end if;
  if c.kills < 50 then raise exception 'Auto-battle unlocks after 50 kills (% so far)', c.kills; end if;
  select * into z from public.zones where id = p_zone;
  if z.id is null then raise exception 'Unknown zone'; end if;
  if c.level < z.min_level then raise exception 'You need level % to hunt there', z.min_level; end if;
  update public.characters set auto_zone = z.id where id = c.id;
end $$;

create or replace function public.start_hunt(p_zone text)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare c public.characters; z public.zones; ends timestamptz; speed numeric;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.action is not null then raise exception 'You are already busy'; end if;
  select * into z from public.zones where id = p_zone;
  if z.id is null then raise exception 'Unknown zone'; end if;
  if c.level < z.min_level then raise exception 'You need level % to hunt there', z.min_level; end if;
  if public.current_hp(c.id) < 1 then raise exception 'You are too wounded. Rest a moment.'; end if;
  speed := least(0.40, public.perk_bonus(c.id, 'hunt_speed'));
  ends := now() + make_interval(secs => greatest(3, z.hunt_seconds * (1 - speed)));
  update public.characters set action = 'hunt', action_zone = z.id, action_ends_at = ends where id = c.id;
  return ends;
end $$;

create or replace function public.cancel_hunt() returns void
language sql security definer set search_path = public as $$
  update public.characters set action = null, action_zone = null, action_ends_at = null, auto_zone = null
   where user_id = auth.uid()
$$;

create or replace function public.finish_hunt()
returns json language plpgsql security definer set search_path = public as $$
declare
  c public.characters; st record; pk record; m public.monsters; z public.zones;
  hp int; mhp int; dmg int; taken int; rounds int := 0; crits int := 0; m_atk numeric;
  won boolean; xp_gain int; gold_gain int; loot public.item_templates;
  levels int; next_ends timestamptz; hp_cap int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.action is distinct from 'hunt' then raise exception 'You are not hunting'; end if;
  if now() < c.action_ends_at then raise exception 'The hunt is not over yet'; end if;

  select * into z from public.zones where id = c.action_zone;
  select * into m from public.monsters where zone_id = z.id order by random() limit 1;
  select * into st from public.char_stats(c.id);
  select * into pk from public.perk_set(c.id);
  hp := public.current_hp(c.id);
  mhp := m.hp;
  m_atk := m.atk * (1 - pk.weaken);

  while hp > 0 and mhp > 0 and rounds < 30 loop
    rounds := rounds + 1;
    -- your strike (and maybe a second one)
    for i in 1 .. case when random() < pk.double_strike then 2 else 1 end loop
      dmg := greatest(1, round(st.atk * (0.85 + random() * 0.3)))::int;
      if rounds = 1 and i = 1 then dmg := round(dmg * (1 + pk.first_strike)); end if;
      if random() < st.crit then dmg := round(dmg * (2 + pk.crit_dmg)); crits := crits + 1; end if;
      mhp := mhp - dmg;
      hp := least(st.max_hp, hp + floor(dmg * pk.lifesteal)::int);
    end loop;
    -- companion / vines
    if pk.pet > 0 then mhp := mhp - greatest(1, round(st.atk * pk.pet))::int; end if;
    exit when mhp <= 0;
    -- monster strikes back
    if random() >= st.dodge then
      taken := greatest(1, round((m_atk - st.def / 2.0) * (0.85 + random() * 0.3)))::int;
      hp := hp - taken;
      if pk.thorns > 0 then mhp := mhp - round(taken * pk.thorns)::int; end if;
    end if;
  end loop;

  won := mhp <= 0 and hp > 0;
  update public.characters set action = null, action_zone = null, action_ends_at = null where id = c.id;

  if won then
    xp_gain := round((m.level * 8 + 4) * (1 + pk.xp_pct));
    gold_gain := round((m.level * 2 + floor(random() * (m.level * 2 + 3))) * (1 + pk.gold_pct));
    perform public.set_hp(c.id, hp);
    update public.characters set gold = gold + gold_gain, kills = kills + 1 where id = c.id;
    perform public.write_log(c.id, 'win', format('You defeated a %s (lv %s) in %s rounds%s. +%s XP, +%s gold.',
      m.name, m.level, rounds, case when crits > 0 then format(', %s critical hits', crits) else '' end,
      xp_gain, gold_gain));
    select t.* into loot from public.zone_loot zl join public.item_templates t on t.id = zl.item_id
     where zl.zone_id = z.id and random() < least(0.9, zl.chance * (1 + pk.loot_pct)) order by random() limit 1;
    if loot.id is not null then
      insert into public.inventory (character_id, item_id) values (c.id, loot.id);
      perform public.write_log(c.id, 'loot', format('Loot: %s (%s).', loot.name, loot.rarity));
      if loot.rarity in ('rare','epic') then
        perform public.system_chat(format('%s found %s (%s) in %s!', c.name, loot.name, loot.rarity, z.name));
      end if;
    end if;
    levels := public.give_xp(c.id, xp_gain);
    if levels > 0 and (c.level + levels) / 5 > c.level / 5 then
      perform public.system_chat(format('%s reached level %s!', c.name, (c.level + levels) / 5 * 5));
    end if;
  else
    gold_gain := -(c.gold / 10);
    update public.characters set gold = gold + gold_gain where id = c.id;
    perform public.set_hp(c.id, 0);
    perform public.write_log(c.id, 'loss', format('A %s (lv %s) beat you. You crawl back to camp and drop %s gold.',
      m.name, m.level, -gold_gain));
  end if;

  -- Auto-battle: chain the next hunt right away if healthy enough.
  if c.auto_zone is not null then
    select cs.max_hp into hp_cap from public.char_stats(c.id) cs;
    if public.current_hp(c.id) >= hp_cap * 0.35 then
      next_ends := public.start_hunt(c.auto_zone);
    end if;
  end if;

  return json_build_object('won', won, 'monster', m.name, 'rounds', rounds,
                           'xp', coalesce(xp_gain, 0), 'gold', gold_gain,
                           'loot', case when loot.id is null then null else row_to_json(loot) end,
                           'next_ends', next_ends);
end $$;

create or replace function public.attack_boss()
returns json language plpgsql security definer set search_path = public as $$
declare
  c public.characters; st record; pk record; b public.world_boss; my_hp int;
  dmg int; crit boolean; taken int := 0; killed boolean := false;
  r record; share numeric; xp_r int; gold_r int; top uuid; drop_item text;
  cooldown constant interval := interval '30 seconds';
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.level < 3 then raise exception 'Reach level 3 before facing the Briar King'; end if;
  if c.last_boss_hit is not null and now() - c.last_boss_hit < cooldown then
    raise exception 'Catch your breath (% s)', ceil(extract(epoch from cooldown - (now() - c.last_boss_hit)));
  end if;
  my_hp := public.current_hp(c.id);
  if my_hp < 1 then raise exception 'You are too wounded. Rest a moment.'; end if;

  select * into b from public.world_boss where id = 1 for update;
  select * into st from public.char_stats(c.id);
  select * into pk from public.perk_set(c.id);
  dmg := greatest(1, round(st.atk * 3 * (1 + pk.boss_pct) * (0.85 + random() * 0.3)))::int;
  crit := random() < st.crit;
  if crit then dmg := round(dmg * (2 + pk.crit_dmg)); end if;
  dmg := least(dmg, b.hp)::int;

  if random() >= st.dodge then
    taken := greatest(1, round((b.level * 4 * (1 - pk.weaken) - st.def / 2.0) * (0.85 + random() * 0.3)))::int;
    taken := least(taken, my_hp - 1);
  end if;
  perform public.set_hp(c.id, my_hp - taken);
  update public.characters set last_boss_hit = now() where id = c.id;

  insert into public.boss_damage (generation, character_id, name, damage, hits)
  values (b.generation, c.id, c.name, dmg, 1)
  on conflict (generation, character_id)
  do update set damage = boss_damage.damage + excluded.damage, hits = boss_damage.hits + 1;

  update public.world_boss w set hp = w.hp - dmg where w.id = 1;

  if b.hp - dmg <= 0 then
    killed := true;
    select character_id into top from public.boss_damage
     where generation = b.generation order by damage desc limit 1;
    for r in select * from public.boss_damage where generation = b.generation loop
      share := r.damage::numeric / b.max_hp;
      xp_r := 40 + round(share * 2000)::int;
      gold_r := 20 + round(share * 800)::int;
      update public.characters set gold = gold + gold_r where id = r.character_id;
      perform public.write_log(r.character_id, 'boss',
        format('The %s has fallen! Your share: %s XP, %s gold.', b.name, xp_r, gold_r));
      perform public.give_xp(r.character_id, xp_r);
      if r.character_id = top or random() < 0.25 then
        select id into drop_item from public.item_templates
         where id in ('briar_crown','kingsthorn_blade','heartwood_charm') order by random() limit 1;
        insert into public.inventory (character_id, item_id) values (r.character_id, drop_item);
        perform public.write_log(r.character_id, 'loot', 'Loot from the Briar King: '
          || (select name from public.item_templates where id = drop_item) || '!');
      end if;
    end loop;
    perform public.system_chat(format('%s landed the final blow on the %s! It will regrow stronger.', c.name, b.name));
    update public.world_boss w
       set generation = w.generation + 1,
           max_hp = round(w.max_hp * 1.15),
           hp = round(w.max_hp * 1.15),
           spawned_at = now()
     where w.id = 1;
  end if;

  return json_build_object('damage', dmg, 'crit', crit, 'taken', taken, 'killed', killed);
end $$;

create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; st record;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  select * into st from public.char_stats(c.id);
  return json_build_object(
    'character', row_to_json(c),
    'stats', row_to_json(st),
    'perk_effects', (select row_to_json(p) from public.perk_set(c.id) p),
    'hp', public.current_hp(c.id),
    'xp_to_next', public.xp_to_next(c.level),
    'perk_points', public.perk_points_total(c.level)
                   - coalesce((select sum(rank) from public.character_perks where character_id = c.id), 0),
    'perks', coalesce((select json_object_agg(perk_id, rank) from public.character_perks
                        where character_id = c.id), '{}'::json),
    'server_time', now(),
    'inventory', coalesce((select json_agg(json_build_object(
        'id', i.id, 'equipped', i.equipped, 'item', row_to_json(t)) order by i.equipped desc, t.slot, i.id)
      from public.inventory i join public.item_templates t on t.id = i.item_id
      where i.character_id = c.id), '[]'::json),
    'log', coalesce((select json_agg(l order by l.id desc) from
      (select id, kind, body, created_at from public.adventure_log
        where character_id = c.id order by id desc limit 30) l), '[]'::json)
  );
end $$;

revoke execute on function public.perk_bonus(uuid, text), public.perk_set(uuid), public.char_stats(uuid)
  from public, anon, authenticated;
revoke execute on function public.choose_subclass(text), public.learn_perk(text), public.reset_perks(),
  public.set_auto_battle(text), public.perk_points_total(int) from public, anon;
grant execute on function public.choose_subclass(text), public.learn_perk(text), public.reset_perks(),
  public.set_auto_battle(text), public.perk_points_total(int) to authenticated;
