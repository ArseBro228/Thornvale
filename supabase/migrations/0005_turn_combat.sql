-- v0.1.3: turn-based combat, battle logs, per-monster auto-combat.
--
-- Fights are no longer resolved in one go. You pick a monster and fight it
-- turn by turn: each turn you get as many attacks as your attack speed allows
-- (speed 1.0 = 1 attack per turn, 1.5 = an extra attack every other turn),
-- then the monster strikes back. Besides Attack you can use your class skill,
-- Guard, Bandage or Flee. Every fight is stored (with its full log and a
-- snapshot of your stats) in `battles`, and lifetime numbers per monster in
-- `monster_records`.
--
-- Auto-combat is now unlocked per monster (20 kills of that monster) and each
-- monster has its own style: use the skill or not, bandage below X% HP, flee
-- below X% HP, rest until X% HP before the next fight. An auto fight runs on the
-- same rules as a manual one, after the zone's search timer.

-- ---------------------------------------------------------------------------
-- Schema
-- ---------------------------------------------------------------------------

alter table public.item_templates add column speed numeric not null default 0;
update public.item_templates set speed = v.s from (values
  ('hunting_bow', 0.10), ('rat_tooth_charm', 0.05), ('cutpurse_dagger', 0.20),
  ('toadskin_gloves', 0.10), ('fen_spear', 0.10), ('longbow_of_reeds', 0.15),
  ('kingsthorn_blade', 0.10)) as v(id, s)
 where item_templates.id = v.id;

-- Stop any old-style hunts and auto-battles.
update public.characters set action = null, action_zone = null, action_ends_at = null;
alter table public.characters drop constraint characters_action_check;
alter table public.characters add constraint characters_action_check check (action in ('hunt', 'fight'));
alter table public.characters drop column auto_zone;
alter table public.characters add column auto_monster text references public.monsters(id);

create table public.battles (
  id              bigint generated always as identity primary key,
  character_id    uuid not null references public.characters(id) on delete cascade,
  monster_id      text not null references public.monsters(id),
  monster_name    text not null,
  monster_level   int  not null,
  monster_atk     numeric not null,
  mode            text not null check (mode in ('manual', 'auto')),
  status          text not null default 'active' check (status in ('active', 'won', 'lost', 'fled')),
  turn            int  not null default 0,
  hero_hp         int  not null,
  hero_max_hp     int  not null,
  monster_hp      int  not null,
  monster_max_hp  int  not null,
  swings_left     int  not null default 0,
  swings_total    int  not null default 0,
  speed_meter     numeric not null default 0,
  skill_cd        int  not null default 0,
  bandages        int  not null default 2,
  guarding        boolean not null default false,
  stunned         boolean not null default false,
  hero            jsonb not null,           -- stat snapshot at the start of the fight
  log             jsonb not null default '[]',
  hits            int  not null default 0,
  crits           int  not null default 0,
  dmg_dealt       int  not null default 0,
  dmg_taken       int  not null default 0,
  best_hit        int  not null default 0,
  xp              int  not null default 0,
  gold            int  not null default 0,
  loot_item       text references public.item_templates(id),
  started_at      timestamptz not null default now(),
  ended_at        timestamptz
);
create unique index battles_one_active on public.battles (character_id) where status = 'active';
create index battles_character on public.battles (character_id, id desc);

create table public.monster_records (
  character_id  uuid not null references public.characters(id) on delete cascade,
  monster_id    text not null references public.monsters(id),
  fights        int  not null default 0,
  kills         int  not null default 0,
  deaths        int  not null default 0,
  fled          int  not null default 0,
  dmg_dealt     bigint not null default 0,
  dmg_taken     bigint not null default 0,
  crits         int  not null default 0,
  best_hit      int  not null default 0,
  auto_style    jsonb,
  primary key (character_id, monster_id)
);

alter table public.battles         enable row level security;
alter table public.monster_records enable row level security;
create policy "own battles" on public.battles for select to authenticated
  using (character_id in (select id from public.characters where user_id = auth.uid()));
create policy "own records" on public.monster_records for select to authenticated
  using (character_id in (select id from public.characters where user_id = auth.uid()));
grant select on public.battles, public.monster_records to authenticated;

-- ---------------------------------------------------------------------------
-- Stats: attack speed
-- ---------------------------------------------------------------------------

create or replace function public.auto_unlock_kills() returns int
language sql immutable as $$ select 20 $$;

-- Return type changes (new speed column), so drop and recreate.
drop function public.char_stats(uuid);
create function public.char_stats(cid uuid)
returns table (str int, agi int, intellect int, vit int, atk int, def int,
               max_hp int, crit numeric, dodge numeric, speed numeric)
language plpgsql stable security definer set search_path = public as $$
declare
  c public.characters;
  g record;
  primary_stat int;
begin
  select * into c from public.characters where id = cid;
  select coalesce(sum(t.atk),0) atk, coalesce(sum(t.def),0) def,
         coalesce(sum(t.str),0) str, coalesce(sum(t.agi),0) agi,
         coalesce(sum(t.intellect),0) intellect, coalesce(sum(t.vit),0) vit,
         coalesce(sum(t.speed),0) speed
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
  -- 1 attack per turn, +0.02 per agility, + gear, + "double strike" perks.
  speed  := least(3.0, round(1 + agi * 0.02 + g.speed
                       + least(0.50, public.perk_bonus(cid, 'double_strike')), 2));
  return next;
end $$;

-- ---------------------------------------------------------------------------
-- Combat engine (internal). A battle row is passed through these functions
-- and saved by the caller.
-- ---------------------------------------------------------------------------

create or replace function public.log_entry(t int, who text, txt text) returns jsonb
language sql immutable as $$ select jsonb_build_object('t', t, 'w', who, 'x', txt) $$;

create or replace function public.hn(b public.battles, k text) returns numeric
language sql immutable as $$ select coalesce((b.hero ->> k)::numeric, 0) $$;

-- Start of the hero's turn: gain attacks from attack speed.
create or replace function public.battle_begin_turn(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
begin
  b.turn := b.turn + 1;
  if b.turn > 40 then
    b.status := 'fled';
    b.log := b.log || public.log_entry(b.turn, 'info', format('The %s loses interest and slinks away.', b.monster_name));
    return b;
  end if;
  b.guarding := false;
  b.skill_cd := greatest(0, b.skill_cd - 1);
  b.speed_meter := b.speed_meter + public.hn(b, 'speed');
  b.swings_left := greatest(1, floor(b.speed_meter)::int);
  b.speed_meter := greatest(0, b.speed_meter - b.swings_left);
  b.swings_total := b.swings_left;
  return b;
end $$;

-- One hit from the hero.
create or replace function public.battle_hit(b public.battles, mult numeric, force_crit boolean, label text)
returns public.battles
language plpgsql security definer set search_path = public as $$
declare dmg int; crit boolean; heal int; txt text;
begin
  dmg := greatest(1, round(public.hn(b, 'atk') * mult * (0.85 + random() * 0.3)))::int;
  if b.hits = 0 and public.hn(b, 'first_strike') > 0 then
    dmg := round(dmg * (1 + public.hn(b, 'first_strike')))::int;
  end if;
  crit := force_crit or random() < public.hn(b, 'crit');
  if crit then
    dmg := round(dmg * (2 + public.hn(b, 'crit_dmg')))::int;
    b.crits := b.crits + 1;
  end if;
  b.hits := b.hits + 1;
  b.best_hit := greatest(b.best_hit, dmg);
  b.dmg_dealt := b.dmg_dealt + least(dmg, b.monster_hp);
  b.monster_hp := greatest(0, b.monster_hp - dmg);
  txt := format('%s for %s%s.', label, dmg, case when crit then ' (critical!)' else '' end);
  heal := least(b.hero_max_hp - b.hero_hp, floor(dmg * public.hn(b, 'lifesteal'))::int);
  if heal > 0 then
    b.hero_hp := b.hero_hp + heal;
    txt := txt || format(' You drain %s HP.', heal);
  end if;
  b.log := b.log || public.log_entry(b.turn, 'hero', txt);
  if b.monster_hp <= 0 then
    b.status := 'won';
    b.log := b.log || public.log_entry(b.turn, 'info', format('The %s falls.', b.monster_name));
  end if;
  return b;
end $$;

-- After the hero's turn: companion, then the monster strikes, then a new turn.
create or replace function public.battle_monster_turn(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare dmg int; taken int; refl int;
begin
  if b.status <> 'active' then return b; end if;
  if public.hn(b, 'pet') > 0 then
    dmg := greatest(1, round(public.hn(b, 'atk') * public.hn(b, 'pet')))::int;
    b.dmg_dealt := b.dmg_dealt + least(dmg, b.monster_hp);
    b.monster_hp := greatest(0, b.monster_hp - dmg);
    b.log := b.log || public.log_entry(b.turn, 'pet', format('Your companion strikes for %s.', dmg));
    if b.monster_hp <= 0 then
      b.status := 'won';
      b.log := b.log || public.log_entry(b.turn, 'info', format('The %s falls.', b.monster_name));
      return b;
    end if;
  end if;

  if b.stunned then
    b.stunned := false;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('The %s is stunned and cannot strike.', b.monster_name));
  elsif random() < public.hn(b, 'dodge') then
    b.log := b.log || public.log_entry(b.turn, 'monster', format('The %s attacks. You dodge.', b.monster_name));
  else
    taken := greatest(1, round((b.monster_atk - public.hn(b, 'def') / 2.0) * (0.85 + random() * 0.3)))::int;
    if b.guarding then taken := greatest(1, round(taken * 0.5))::int; end if;
    b.hero_hp := greatest(0, b.hero_hp - taken);
    b.dmg_taken := b.dmg_taken + taken;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('The %s hits you for %s%s.',
      b.monster_name, taken, case when b.guarding then ' (blocked half)' else '' end));
    if b.hero_hp <= 0 then
      b.status := 'lost';
      b.log := b.log || public.log_entry(b.turn, 'info', 'You fall.');
      return b;
    end if;
    refl := round(taken * public.hn(b, 'thorns'))::int;
    if refl > 0 then
      b.dmg_dealt := b.dmg_dealt + least(refl, b.monster_hp);
      b.monster_hp := greatest(0, b.monster_hp - refl);
      b.log := b.log || public.log_entry(b.turn, 'pet', format('Your thorns tear it for %s.', refl));
      if b.monster_hp <= 0 then
        b.status := 'won';
        b.log := b.log || public.log_entry(b.turn, 'info', format('The %s falls.', b.monster_name));
        return b;
      end if;
    end if;
  end if;
  return public.battle_begin_turn(b);
end $$;

-- One hero action. Attack and skill use one attack; guard, bandage and flee end the turn.
create or replace function public.battle_act(b public.battles, act text) returns public.battles
language plpgsql security definer set search_path = public as $$
declare heal int; chance numeric;
begin
  if b.status <> 'active' then raise exception 'This fight is over'; end if;
  case act
    when 'attack' then
      b := public.battle_hit(b, 1, false, 'You strike');
      b.swings_left := b.swings_left - 1;
    when 'skill' then
      if b.skill_cd > 0 then raise exception 'Your skill is ready in % turns', b.skill_cd; end if;
      case b.hero ->> 'class'
        when 'warden' then
          b := public.battle_hit(b, 1.2, false, 'Shield Bash hits');
          if b.status = 'active' then b.stunned := true; end if;
        when 'arcanist' then
          b := public.battle_hit(b, 2.0, false, 'Firebolt burns');
        else
          b := public.battle_hit(b, 1.0, true, 'Aimed Shot hits');
      end case;
      b.skill_cd := 4;
      b.swings_left := b.swings_left - 1;
    when 'guard' then
      b.guarding := true;
      b.swings_left := 0;
      b.log := b.log || public.log_entry(b.turn, 'hero', 'You raise your guard.');
    when 'bandage' then
      if b.bandages < 1 then raise exception 'No bandages left'; end if;
      heal := least(b.hero_max_hp - b.hero_hp, round(b.hero_max_hp * 0.3)::int);
      b.hero_hp := b.hero_hp + heal;
      b.bandages := b.bandages - 1;
      b.swings_left := 0;
      b.log := b.log || public.log_entry(b.turn, 'hero', format('You bind your wounds (+%s HP).', heal));
    when 'flee' then
      chance := least(0.9, 0.5 + public.hn(b, 'dodge'));
      b.swings_left := 0;
      if random() < chance then
        b.status := 'fled';
        b.log := b.log || public.log_entry(b.turn, 'hero', 'You slip away into the thorns.');
      else
        b.log := b.log || public.log_entry(b.turn, 'hero', 'You try to run, but it cuts you off.');
      end if;
    else
      raise exception 'Unknown action';
  end case;
  if b.status = 'active' and b.swings_left <= 0 then
    b := public.battle_monster_turn(b);
  end if;
  return b;
end $$;

create or replace function public.battle_save(b public.battles) returns void
language sql security definer set search_path = public as $$
  update public.battles set
    status = b.status, turn = b.turn, hero_hp = b.hero_hp, monster_hp = b.monster_hp,
    swings_left = b.swings_left, swings_total = b.swings_total, speed_meter = b.speed_meter,
    skill_cd = b.skill_cd, bandages = b.bandages, guarding = b.guarding, stunned = b.stunned,
    log = b.log, hits = b.hits, crits = b.crits, dmg_dealt = b.dmg_dealt, dmg_taken = b.dmg_taken,
    best_hit = b.best_hit, xp = b.xp, gold = b.gold, loot_item = b.loot_item, ended_at = b.ended_at
  where id = b.id
$$;

-- Creates a battle against a monster with a snapshot of the hero's stats.
create or replace function public.battle_new(cid uuid, mid text, p_mode text) returns public.battles
language plpgsql security definer set search_path = public as $$
declare c public.characters; m public.monsters; st record; pk record; snap jsonb; b public.battles; hp int;
begin
  select * into c from public.characters where id = cid;
  select * into m from public.monsters where id = mid;
  select * into st from public.char_stats(cid);
  select * into pk from public.perk_set(cid);
  snap := to_jsonb(st) || to_jsonb(pk) || jsonb_build_object('class', c.class, 'level', c.level);
  hp := public.current_hp(cid);
  insert into public.battles (character_id, monster_id, monster_name, monster_level, monster_atk, mode,
                              hero_hp, hero_max_hp, monster_hp, monster_max_hp, hero, log)
  values (cid, m.id, m.name, m.level, round(m.atk * (1 - pk.weaken), 2), p_mode,
          hp, st.max_hp, m.hp, m.hp, snap,
          jsonb_build_array(public.log_entry(1, 'info', format('A %s (lv %s) blocks your path.', m.name, m.level))))
  returning * into b;
  b := public.battle_begin_turn(b);
  perform public.battle_save(b);
  return b;
end $$;

-- Rewards, penalties and records once a battle is over.
create or replace function public.battle_conclude(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare
  c public.characters; z public.zones; loot public.item_templates; levels int; rec public.monster_records;
begin
  select * into c from public.characters where id = b.character_id;
  select z2.* into z from public.zones z2 join public.monsters m on m.zone_id = z2.id where m.id = b.monster_id;
  b.ended_at := now();
  update public.characters set action = null, action_zone = null, action_ends_at = null where id = c.id;

  if b.status = 'won' then
    b.xp := round((b.monster_level * 8 + 4) * (1 + public.hn(b, 'xp_pct')));
    b.gold := round((b.monster_level * 2 + floor(random() * (b.monster_level * 2 + 3))) * (1 + public.hn(b, 'gold_pct')));
    perform public.set_hp(c.id, b.hero_hp);
    update public.characters set gold = gold + b.gold, kills = kills + 1 where id = c.id;
    perform public.write_log(c.id, 'win', format('You defeated a %s (lv %s) in %s turns. +%s XP, +%s gold.',
      b.monster_name, b.monster_level, b.turn, b.xp, b.gold));
    select t.* into loot from public.zone_loot zl join public.item_templates t on t.id = zl.item_id
     where zl.zone_id = z.id and random() < least(0.9, zl.chance * (1 + public.hn(b, 'loot_pct')))
     order by random() limit 1;
    if loot.id is not null then
      b.loot_item := loot.id;
      insert into public.inventory (character_id, item_id) values (c.id, loot.id);
      perform public.write_log(c.id, 'loot', format('Loot: %s (%s).', loot.name, loot.rarity));
      if loot.rarity in ('rare','epic') then
        perform public.system_chat(format('%s found %s (%s) in %s!', c.name, loot.name, loot.rarity, z.name));
      end if;
    end if;
    levels := public.give_xp(c.id, b.xp);
    if levels > 0 and (c.level + levels) / 5 > c.level / 5 then
      perform public.system_chat(format('%s reached level %s!', c.name, (c.level + levels) / 5 * 5));
    end if;
  elsif b.status = 'lost' then
    b.gold := -(c.gold / 10);
    update public.characters set gold = gold + b.gold where id = c.id;
    perform public.set_hp(c.id, 0);
    perform public.write_log(c.id, 'loss', format('A %s (lv %s) beat you. You crawl back to camp and drop %s gold.',
      b.monster_name, b.monster_level, -b.gold));
  else
    perform public.set_hp(c.id, b.hero_hp);
    perform public.write_log(c.id, 'info', format('You and the %s part ways.', b.monster_name));
  end if;

  insert into public.monster_records as r (character_id, monster_id, fights, kills, deaths, fled,
                                           dmg_dealt, dmg_taken, crits, best_hit)
  values (c.id, b.monster_id, 1, (b.status = 'won')::int, (b.status = 'lost')::int, (b.status = 'fled')::int,
          b.dmg_dealt, b.dmg_taken, b.crits, b.best_hit)
  on conflict (character_id, monster_id) do update set
    fights = r.fights + 1, kills = r.kills + excluded.kills, deaths = r.deaths + excluded.deaths,
    fled = r.fled + excluded.fled, dmg_dealt = r.dmg_dealt + excluded.dmg_dealt,
    dmg_taken = r.dmg_taken + excluded.dmg_taken, crits = r.crits + excluded.crits,
    best_hit = greatest(r.best_hit, excluded.best_hit)
  returning * into rec;
  if b.status = 'won' and rec.kills = public.auto_unlock_kills() then
    perform public.write_log(c.id, 'level', format('Auto-combat unlocked against the %s.', b.monster_name));
  end if;

  perform public.battle_save(b);
  delete from public.battles where character_id = c.id and status <> 'active' and id not in
    (select id from public.battles where character_id = c.id order by id desc limit 30);
  return b;
end $$;

create or replace function public.default_auto_style() returns jsonb
language sql immutable as $$
  select '{"skill": true, "heal_below": 40, "flee_below": 0, "rest_at": 50}'::jsonb
$$;

create or replace function public.auto_style(cid uuid, mid text) returns jsonb
language sql stable security definer set search_path = public as $$
  select public.default_auto_style() || coalesce(
    (select auto_style from public.monster_records where character_id = cid and monster_id = mid), '{}'::jsonb)
$$;

-- ---------------------------------------------------------------------------
-- Player actions
-- ---------------------------------------------------------------------------

create or replace function public.battle_json(b public.battles) returns json
language sql stable security definer set search_path = public as $$
  select row_to_json(b)
$$;

create or replace function public.start_fight(p_monster text)
returns json language plpgsql security definer set search_path = public as $$
declare c public.characters; m public.monsters; z public.zones; b public.battles;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first'; end if;
  if c.action is not null then raise exception 'You are already busy'; end if;
  select * into m from public.monsters where id = p_monster;
  if m.id is null then raise exception 'Unknown monster'; end if;
  select * into z from public.zones where id = m.zone_id;
  if c.level < z.min_level then raise exception 'You need level % to hunt there', z.min_level; end if;
  if public.current_hp(c.id) < 1 then raise exception 'You are too wounded. Rest a moment.'; end if;
  update public.characters set action = 'fight', action_zone = z.id, action_ends_at = null where id = c.id;
  b := public.battle_new(c.id, m.id, 'manual');
  return public.battle_json(b);
end $$;

create or replace function public.fight_action(p_action text)
returns json language plpgsql security definer set search_path = public as $$
declare c public.characters; b public.battles;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select * into b from public.battles where character_id = c.id and status = 'active' for update;
  if b.id is null then raise exception 'You are not in a fight'; end if;
  b := public.battle_act(b, p_action);
  if b.status = 'active' then
    perform public.battle_save(b);
  else
    b := public.battle_conclude(b);
  end if;
  return public.battle_json(b);
end $$;

create or replace function public.set_auto_style(p_monster text, p_style jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare c public.characters; s jsonb;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if not exists (select 1 from public.monsters where id = p_monster) then raise exception 'Unknown monster'; end if;
  s := jsonb_build_object(
    'skill',      coalesce((p_style ->> 'skill')::boolean, true),
    'heal_below', least(90, greatest(0, coalesce((p_style ->> 'heal_below')::int, 40))),
    'flee_below', least(90, greatest(0, coalesce((p_style ->> 'flee_below')::int, 0))),
    'rest_at',    least(100, greatest(10, coalesce((p_style ->> 'rest_at')::int, 50))));
  insert into public.monster_records as r (character_id, monster_id, auto_style)
  values (c.id, p_monster, s)
  on conflict (character_id, monster_id) do update set auto_style = excluded.auto_style;
  return s;
end $$;

-- Starts the search timer for the next auto fight if healthy enough.
create or replace function public.auto_continue()
returns timestamptz language plpgsql security definer set search_path = public as $$
declare c public.characters; z public.zones; st record; ends timestamptz; speed numeric; rest int;
begin
  c := public.my_character();
  if c.id is null or c.auto_monster is null or c.action is not null then return null; end if;
  select z2.* into z from public.zones z2 join public.monsters m on m.zone_id = z2.id where m.id = c.auto_monster;
  select * into st from public.char_stats(c.id);
  rest := (public.auto_style(c.id, c.auto_monster) ->> 'rest_at')::int;
  if public.current_hp(c.id) < greatest(1, ceil(st.max_hp * rest / 100.0)) then return null; end if;
  speed := least(0.40, public.perk_bonus(c.id, 'hunt_speed'));
  ends := now() + make_interval(secs => greatest(3, z.hunt_seconds * (1 - speed)));
  update public.characters set action = 'hunt', action_zone = z.id, action_ends_at = ends where id = c.id;
  return ends;
end $$;

create or replace function public.start_auto(p_monster text)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare c public.characters; m public.monsters; z public.zones; k int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.action is not null then raise exception 'You are already busy'; end if;
  select * into m from public.monsters where id = p_monster;
  if m.id is null then raise exception 'Unknown monster'; end if;
  select * into z from public.zones where id = m.zone_id;
  if c.level < z.min_level then raise exception 'You need level % to hunt there', z.min_level; end if;
  select kills into k from public.monster_records where character_id = c.id and monster_id = m.id;
  if coalesce(k, 0) < public.auto_unlock_kills() then
    raise exception 'Win % fights against the % to unlock auto-combat (% so far)', public.auto_unlock_kills(), m.name, coalesce(k, 0);
  end if;
  update public.characters set auto_monster = m.id where id = c.id;
  return public.auto_continue();
end $$;

create or replace function public.stop_auto() returns void
language sql security definer set search_path = public as $$
  update public.characters
     set auto_monster = null,
         action = case when action = 'hunt' then null else action end,
         action_zone = case when action = 'hunt' then null else action_zone end,
         action_ends_at = case when action = 'hunt' then null else action_ends_at end
   where user_id = auth.uid()
$$;

-- Resolves an auto fight once the search timer is over, using the monster's style.
create or replace function public.finish_hunt()
returns json language plpgsql security definer set search_path = public as $$
declare c public.characters; b public.battles; s jsonb; pct numeric; act text; steps int := 0; next_ends timestamptz;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.action is distinct from 'hunt' then raise exception 'You are not hunting'; end if;
  if now() < c.action_ends_at then raise exception 'The hunt is not over yet'; end if;
  if c.auto_monster is null then
    update public.characters set action = null, action_zone = null, action_ends_at = null where id = c.id;
    return null;
  end if;
  s := public.auto_style(c.id, c.auto_monster);
  b := public.battle_new(c.id, c.auto_monster, 'auto');
  while b.status = 'active' and steps < 300 loop
    steps := steps + 1;
    pct := b.hero_hp * 100.0 / b.hero_max_hp;
    if (s ->> 'flee_below')::int > 0 and pct < (s ->> 'flee_below')::int then act := 'flee';
    elsif (s ->> 'heal_below')::int > 0 and pct < (s ->> 'heal_below')::int and b.bandages > 0 then act := 'bandage';
    elsif (s ->> 'skill')::boolean and b.skill_cd = 0 then act := 'skill';
    else act := 'attack';
    end if;
    b := public.battle_act(b, act);
  end loop;
  b := public.battle_conclude(b);
  next_ends := public.auto_continue();
  return json_build_object('battle', public.battle_json(b), 'next_ends', next_ends);
end $$;

-- Old flow is gone.
drop function if exists public.start_hunt(text);
drop function if exists public.set_auto_battle(text);
drop function if exists public.cancel_hunt();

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
    'battle', (select row_to_json(b) from public.battles b where b.character_id = c.id and b.status = 'active'),
    'records', coalesce((select json_object_agg(r.monster_id, json_build_object(
        'fights', r.fights, 'kills', r.kills, 'deaths', r.deaths, 'fled', r.fled,
        'dmg_dealt', r.dmg_dealt, 'dmg_taken', r.dmg_taken, 'crits', r.crits, 'best_hit', r.best_hit,
        'auto_style', public.default_auto_style() || coalesce(r.auto_style, '{}'::jsonb)))
      from public.monster_records r where r.character_id = c.id), '{}'::json),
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

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------

revoke execute on function public.char_stats(uuid), public.log_entry(int, text, text),
  public.hn(public.battles, text), public.battle_begin_turn(public.battles),
  public.battle_hit(public.battles, numeric, boolean, text), public.battle_monster_turn(public.battles),
  public.battle_act(public.battles, text), public.battle_save(public.battles),
  public.battle_new(uuid, text, text), public.battle_conclude(public.battles),
  public.auto_style(uuid, text), public.battle_json(public.battles)
  from public, anon, authenticated;
revoke execute on function public.start_fight(text), public.fight_action(text),
  public.set_auto_style(text, jsonb), public.auto_continue(), public.start_auto(text), public.stop_auto(),
  public.finish_hunt(), public.get_my_state(), public.auto_unlock_kills(), public.default_auto_style()
  from public, anon;
grant execute on function public.start_fight(text), public.fight_action(text),
  public.set_auto_style(text, jsonb), public.auto_continue(), public.start_auto(text), public.stop_auto(),
  public.finish_hunt(), public.get_my_state(), public.auto_unlock_kills(), public.default_auto_style()
  to authenticated;
