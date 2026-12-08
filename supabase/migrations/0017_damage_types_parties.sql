-- v0.2.5: damage types, resistances, a stronger Intellect, and parties that fight together.
--
-- 1. Damage types. Every hit is physical, fire, frost, lightning, poison, shadow or arcane.
--    Basic attacks and most weapon skills are physical; spells carry their element.
--    Monsters deal one type of damage and have their own resistances and weaknesses
--    (a fire creature shrugs off fire and hates frost). Negative resistance = weakness.
-- 2. Hero resistances. Armor still softens physical blows. On top of that:
--      magic resistance (fire, frost, lightning, shadow, arcane) comes from Intellect,
--      poison resistance comes from Vitality,
--      gear can add more (bonus keys res_<type> and res_magic, for later item rolls and admin items).
--    Each resistance tops out at 75%.
-- 3. Intellect buff: magic skills +2.5% damage per point (was 1.5%), every other damaging
--    skill +0.5% per point, plus magic resistance.
-- 4. Parties: up to 4 heroes. The leader starts a fight; everyone in the party who is in
--    the same place and free joins. The monster has more HP, hits harder targets less often,
--    and each hero gets full XP and 75% gold. A turn ends when every hero has acted, or
--    after 45 seconds (heroes who did not act fight on instinct).
-- 5. Fix: manual fights never saved mana, shields or damage over time between actions.
--
-- All numbers are first guesses. Admin "cheat" items stay uncapped; resistances use
-- diminishing returns and caps, so huge stats cannot overflow anything.

-- ---------------------------------------------------------------------------
-- Schema
-- ---------------------------------------------------------------------------

create or replace function public.dmg_types() returns text[]
language sql immutable as $$ select array['physical','fire','frost','lightning','poison','shadow','arcane'] $$;

alter table public.monsters
  add column dmg_type text not null default 'physical'
    check (dmg_type in ('physical','fire','frost','lightning','poison','shadow','arcane')),
  add column resist   jsonb not null default '{}';

alter table public.skills
  add column dmg_type text not null default 'physical'
    check (dmg_type in ('physical','fire','frost','lightning','poison','shadow','arcane'));

create table public.parties (
  id         bigint generated always as identity primary key,
  leader_id  uuid not null unique references public.characters(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table public.party_members (
  character_id uuid primary key references public.characters(id) on delete cascade,
  party_id     bigint not null references public.parties(id) on delete cascade,
  joined_at    timestamptz not null default now()
);
create index party_members_party on public.party_members (party_id);

create table public.party_invites (
  party_id     bigint not null references public.parties(id) on delete cascade,
  character_id uuid not null references public.characters(id) on delete cascade,
  invited_by   uuid not null references public.characters(id) on delete cascade,
  created_at   timestamptz not null default now(),
  primary key (party_id, character_id)
);

-- Shared monster state of one party fight. Each hero still has an ordinary battles row.
create table public.party_fights (
  id             bigint generated always as identity primary key,
  party_id       bigint references public.parties(id) on delete set null,
  monster_id     text not null references public.monsters(id),
  monster_name   text not null,
  monster_level  int  not null,
  kind           text not null default 'normal',
  monster_hp     int  not null,
  monster_max_hp int  not null,
  monster_heavy  int,
  m_dmg_type     text not null default 'physical',
  m_res          jsonb not null default '{}',
  strikes        int  not null default 1,
  stunned        boolean not null default false,
  m_weak_turns   int  not null default 0,
  m_weak_pct     numeric not null default 0,
  dot_dmg        int  not null default 0,
  dot_turns      int  not null default 0,
  dot_type       text not null default 'physical',
  turn           int  not null default 1,
  status         text not null default 'active' check (status in ('active','won','lost','fled')),
  turn_ends_at   timestamptz not null default now() + interval '45 seconds',
  log            jsonb not null default '[]',
  created_at     timestamptz not null default now(),
  ended_at       timestamptz
);

alter table public.battles
  add column group_id   bigint references public.party_fights(id) on delete set null,
  add column m_dmg_type text not null default 'physical',
  add column m_res      jsonb not null default '{}',
  add column dot_type   text not null default 'physical',
  add column xp_share   numeric not null default 1,
  add column gold_share numeric not null default 1;
create index battles_group on public.battles (group_id) where group_id is not null;

-- Everything party-related goes through the functions below.
alter table public.parties       enable row level security;
alter table public.party_members enable row level security;
alter table public.party_invites enable row level security;
alter table public.party_fights  enable row level security;

-- ---------------------------------------------------------------------------
-- Content: damage types of skills and monsters
-- ---------------------------------------------------------------------------

update public.skills set dmg_type = 'fire'
 where id in ('firebolt','immolate','cataclysm','fireball','inferno','meteor');
update public.skills set dmg_type = 'frost'     where id in ('frostward');
update public.skills set dmg_type = 'lightning' where id in ('chain_lightning');
update public.skills set dmg_type = 'arcane'    where id in ('barrage','starfall');
update public.skills set dmg_type = 'shadow'    where id in ('soul_drain','withering','soul_harvest','doom');
update public.skills set dmg_type = 'poison'
 where id in ('poison_arrow','poison_blade','grasping_roots','wild_growth','ancient_wrath');

update public.monsters set dmg_type = 'fire' where id in
  ('cinder_hound','ash_wraith','ember_crow','scorched_stalker','the_charred_khan','ash_cultist','briar_drake','stone_imp');
update public.monsters set dmg_type = 'frost' where id in
  ('drowned_knight','drowned_acolyte','tide_priest','sunken_templar','mirror_eel','glass_golem','shard_serpent',
   'the_glass_widow','flooded_miner');
update public.monsters set dmg_type = 'lightning' where id in
  ('storm_harpy','hollow_wisp','throne_wyrm','chapel_gargoyle');
update public.monsters set dmg_type = 'poison' where id in
  ('leech_swarm','mire_toad','fen_lurker','quarry_crawler','crypt_crawler','blight_spitter','wither_beast',
   'wither_drake','the_rot_sovereign','pale_weaver','bloomstalker','crimson_dryad','rootling_horde','mire_horror',
   'reed_strangler','glass_strangler','rootmother','dread_root');
update public.monsters set dmg_type = 'shadow' where id in
  ('whispering_shade','road_ghoul','millers_ghast','bell_wraith','tolling_shadow','hanged_shade','the_hanging_judge',
   'rope_fiend','grave_moth','bone_harper','the_barrow_king','tomb_lurker','morwen','bog_witch','mire_hag',
   'briar_witch','husk_warden','rootborn_horror');
update public.monsters set dmg_type = 'arcane' where id in
  ('drowned_seer','briar_seraph','thorn_herald','mischief_sprite','the_thornfather');

-- Adds v to resistance k (fractions; negative = weakness).
create or replace function public.res_add(j jsonb, k text, v numeric) returns jsonb
language sql immutable as $$
  select j || jsonb_build_object(k, round(coalesce((j ->> k)::numeric, 0) + v, 2))
$$;

-- Their own element barely hurts them.
update public.monsters set resist = public.res_add(resist, dmg_type, 0.4) where dmg_type <> 'physical';
-- Fire creatures fear frost; water creatures fear fire and lightning.
update public.monsters set resist = public.res_add(resist, 'frost', -0.25) where dmg_type = 'fire';
update public.monsters set resist = public.res_add(public.res_add(resist, 'fire', -0.25), 'lightning', -0.25)
 where dmg_type = 'frost';
-- Plants and briar things burn.
update public.monsters set resist = public.res_add(public.res_add(resist, 'fire', -0.3), 'poison', 0.3)
 where id ~ '(thorn|briar|bramble|root|treant|dryad|heartwood|scarecrow|bloom|reed|strangler|moss)';
-- The dead do not fear poison, but arcane light unravels them.
update public.monsters set resist = public.res_add(public.res_add(resist, 'poison', 0.5), 'arcane', -0.25)
 where id ~ '(ghoul|ghast|wraith|shade|shadow|barrow|bone|crypt|tomb|hollow_knight|drowned|hanged|husk|grave|judge|rope|sunken)';
-- Stone and steel turn blades but conduct lightning.
update public.monsters set resist = public.res_add(public.res_add(resist, 'physical', 0.2), 'lightning', -0.2)
 where id ~ '(golem|guard|knight|titan|brute|colossus|gargoyle|sentinel|troll|templar|executioner|stone)';
-- Spirits are hard to hit with steel.
update public.monsters set resist = public.res_add(resist, 'physical', 0.25)
 where id ~ '(wisp|sprite|shade|wraith|ghast|shadow|seraph)';

-- ---------------------------------------------------------------------------
-- Hero stats: stronger Intellect, resistances
-- ---------------------------------------------------------------------------

-- Magic skills: +2.5% per Intellect (was 1.5%). Tops out at x100 so hits stay inside an int.
create or replace function public.magic_power(intellect int) returns numeric
language sql immutable as $$ select least(100, round(1 + greatest(0, intellect) * 0.025, 3)) $$;

-- Every other damaging skill: +0.5% per Intellect, up to x20.
create or replace function public.skill_power(intellect int) returns numeric
language sql immutable as $$ select least(20, round(1 + greatest(0, intellect) * 0.005, 3)) $$;

-- Resistance from a stat, with diminishing returns: 30 points = 20%, 75 = 33%, 150 = 50%, max 60%.
create or replace function public.res_from(rating numeric) returns numeric
language sql immutable as $$
  select least(0.60, round(greatest(0, rating) / (greatest(0, rating) + 150), 4))
$$;

drop function public.char_stats(uuid);
create function public.char_stats(cid uuid)
returns table (str int, agi int, intellect int, vit int, atk int, def int,
               max_hp int, crit numeric, dodge numeric, speed numeric, double numeric,
               gear_lifesteal numeric, res jsonb)
language plpgsql stable security definer set search_path = public as $$
declare
  c public.characters;
  g record;
  gres jsonb;
  primary_stat numeric; n_str numeric; n_agi numeric; n_int numeric; n_vit numeric;
  n_atk numeric; n_def numeric; n_hp numeric; r numeric; t text;
begin
  select * into c from public.characters where id = cid;
  -- Broken gear (durability 0) gives nothing.
  select coalesce(sum(round(tp.atk * i.quality_mult) + coalesce((i.bonus->>'atk')::numeric, 0)), 0) atk,
         coalesce(sum(round(tp.def * i.quality_mult) + coalesce((i.bonus->>'def')::numeric, 0)), 0) def,
         coalesce(sum(round(tp.str * i.quality_mult) + coalesce((i.bonus->>'str')::numeric, 0)), 0) str,
         coalesce(sum(round(tp.agi * i.quality_mult) + coalesce((i.bonus->>'agi')::numeric, 0)), 0) agi,
         coalesce(sum(round(tp.intellect * i.quality_mult) + coalesce((i.bonus->>'intellect')::numeric, 0)), 0) intellect,
         coalesce(sum(round(tp.vit * i.quality_mult) + coalesce((i.bonus->>'vit')::numeric, 0)), 0) vit,
         coalesce(sum(tp.speed + coalesce((i.bonus->>'speed')::numeric, 0)), 0) speed,
         coalesce(sum(coalesce((i.bonus->>'hp_pct')::numeric, 0)), 0) hp_pct,
         coalesce(sum(coalesce((i.bonus->>'crit')::numeric, 0)), 0) crit,
         coalesce(sum(coalesce((i.bonus->>'dodge')::numeric, 0)), 0) dodge,
         coalesce(sum(coalesce((i.bonus->>'double')::numeric, 0)), 0) dbl,
         coalesce(sum(coalesce((i.bonus->>'lifesteal')::numeric, 0)), 0) lifesteal,
         coalesce(sum(coalesce((i.bonus->>'res_magic')::numeric, 0)), 0) res_magic
    into g
    from public.inventory i join public.item_templates tp on tp.id = i.item_id
   where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0;

  -- Gear resistances per type (res_fire, res_poison, ...).
  select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) into gres from (
    select substr(e.key, 5) k, sum(e.value::numeric) v
      from public.inventory i, jsonb_each_text(i.bonus) e
     where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0
       and jsonb_typeof(i.bonus) = 'object' and e.key like 'res\_%' and e.key <> 'res_magic'
     group by 1) s;

  -- Worked out in numeric and clamped, so admin test gear of any size cannot overflow an int
  -- here or in battle math later (monsters have at most ~25k HP, so the caps never matter in play).
  n_str := least(10000000, c.str + g.str);  n_agi := least(10000000, c.agi + g.agi);
  n_int := least(10000000, c.intellect + g.intellect);  n_vit := least(10000000, c.vit + g.vit);
  str := n_str; agi := n_agi; intellect := n_int; vit := n_vit;
  primary_stat := case c.class when 'warden' then n_str when 'arcanist' then n_int else n_agi end;

  n_atk := g.atk + primary_stat * 2 + c.level
           + case c.class when 'arcanist' then trunc(n_int * 0.4) else 0 end;
  n_def := g.def + trunc(n_vit / 2) + case c.class when 'warden' then trunc(n_str / 3) else 0 end;
  n_hp  := 40 + n_vit * 8 + c.level * 5 + case c.class when 'warden' then 20 + c.level * 6 else 0 end;
  crit := 0.03 + least(1, agi * 0.005) + case c.class when 'ranger' then 0.05 else 0 end + least(1, g.crit);
  dodge := least(1, agi * 0.003) + least(1, g.dodge);

  atk    := greatest(0, least(100000,     round(n_atk * (1 + public.perk_bonus(cid, 'atk_pct')))));
  def    := greatest(0, least(100000,     round(n_def * (1 + public.perk_bonus(cid, 'def_pct')))));
  max_hp := greatest(1, least(1000000000, round(n_hp  * greatest(0, 1 + public.perk_bonus(cid, 'hp_pct') + g.hp_pct))));
  crit   := least(0.50, crit  + public.perk_bonus(cid, 'crit'));
  dodge  := least(0.35, dodge + public.perk_bonus(cid, 'dodge'));
  speed  := least(3.0, round(1 + least(10, agi * 0.02) + least(10, g.speed)
                       + least(0.50, public.perk_bonus(cid, 'double_strike')), 2));
  -- Chance that a basic attack lands twice: 2% + 0.25% per Agility + gear, max 35%.
  double := least(0.35, round(0.02 + least(1, agi * 0.0025) + least(1, g.dbl), 4));
  gear_lifesteal := least(1, g.lifesteal);

  -- Resistances (fractions, max 75%). Armor handles physical blows on top of this.
  res := '{}'::jsonb;
  foreach t in array public.dmg_types() loop
    r := least(10, greatest(-10, coalesce((gres ->> t)::numeric, 0)));
    if t = 'poison' then
      r := r + public.res_from(n_vit);
    elsif t <> 'physical' then
      r := r + public.res_from(n_int) + least(10, greatest(-10, g.res_magic));
    end if;
    res := res || jsonb_build_object(t, round(least(0.75, greatest(-1, r)), 3));
  end loop;
  return next;
end $$;

-- ---------------------------------------------------------------------------
-- Combat engine
-- ---------------------------------------------------------------------------

-- Monster's resistance to a damage type in this battle (weakness = negative), clamped.
create or replace function public.m_res(b public.battles, dtype text) returns numeric
language sql immutable as $$
  select least(0.9, greatest(-1, coalesce((b.m_res ->> coalesce(dtype, 'physical'))::numeric, 0)))
$$;

-- Hero's resistance to a damage type in this battle.
create or replace function public.h_res(b public.battles, dtype text) returns numeric
language sql immutable as $$
  select least(0.75, greatest(-1, coalesce((b.hero -> 'res' ->> coalesce(dtype, 'physical'))::numeric, 0)))
$$;

-- How a resistance shows up in the log.
create or replace function public.res_note(r numeric) returns text
language sql immutable as $$
  select case when r < 0 then ' (weak spot!)' when r >= 0.3 then ' (resisted)' else '' end
$$;

create or replace function public.dmg_word(dtype text) returns text
language sql immutable as $$ select case when coalesce(dtype, 'physical') = 'physical' then '' else ' ' || dtype end $$;

create or replace function public.battle_save(b public.battles) returns void
language sql security definer set search_path = public as $$
  update public.battles set
    status = b.status, turn = b.turn, hero_hp = b.hero_hp, monster_hp = b.monster_hp,
    monster_max_hp = b.monster_max_hp,
    swings_left = b.swings_left, swings_total = b.swings_total, speed_meter = b.speed_meter,
    skill_cd = b.skill_cd, skill_cds = b.skill_cds, bandages = b.bandages, guarding = b.guarding,
    stunned = b.stunned, m_weak_turns = b.m_weak_turns, m_weak_pct = b.m_weak_pct,
    mana = b.mana, shield = b.shield, dot_dmg = b.dot_dmg, dot_turns = b.dot_turns, dot_type = b.dot_type,
    log = b.log, hits = b.hits, crits = b.crits, dmg_dealt = b.dmg_dealt, dmg_taken = b.dmg_taken,
    best_hit = b.best_hit, xp = b.xp, gold = b.gold, loot_item = b.loot_item, ended_at = b.ended_at
  where id = b.id
$$;

-- One hit on the monster. Damage type decides which monster resistance applies.
drop function public.battle_hit(public.battles, numeric, boolean, text);
create function public.battle_hit(b public.battles, mult numeric, force_crit boolean, label text,
                                  dtype text default 'physical')
returns public.battles
language plpgsql security definer set search_path = public as $$
declare dmg int; crit boolean; heal int; txt text; r numeric;
begin
  r := public.m_res(b, dtype);
  dmg := greatest(1, round(least(1e9, public.hn(b, 'atk') * mult * (0.85 + random() * 0.3) * (1 - r))))::int;
  if b.hits = 0 and public.hn(b, 'first_strike') > 0 then
    dmg := round(least(1e9, dmg * (1 + public.hn(b, 'first_strike'))))::int;
  end if;
  crit := force_crit or random() < public.hn(b, 'crit');
  if crit then
    dmg := round(least(1e9, dmg * (2 + public.hn(b, 'crit_dmg'))))::int;
    b.crits := b.crits + 1;
  end if;
  b.hits := b.hits + 1;
  b.best_hit := greatest(b.best_hit, dmg);
  b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + least(dmg, b.monster_hp))::int;
  b.monster_hp := greatest(0, b.monster_hp - dmg);
  txt := format('%s for %s%s%s%s.', label, dmg, public.dmg_word(dtype),
                case when crit then ' (critical!)' else '' end, public.res_note(r));
  heal := least(b.hero_max_hp - b.hero_hp, floor(dmg * public.hn(b, 'lifesteal'))::int);
  if heal > 0 then
    b.hero_hp := b.hero_hp + heal;
    txt := txt || format(' You drain %s HP.', heal);
  end if;
  b.log := b.log || public.log_entry(b.turn, 'hero', txt);
  if b.monster_hp <= 0 then
    b.status := 'won';
    b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
  end if;
  return b;
end $$;

-- Uses one skill. Damage is mult x attack per hit, x magic power for magic skills or
-- x skill power (Intellect) for the rest, then the monster's resistance to the skill's type.
create or replace function public.battle_use_skill(b public.battles, sk public.skills) returns public.battles
language plpgsql security definer set search_path = public as $$
declare pw numeric; m numeric; before int; heal int; got int; bits text[] := '{}'; dt text;
begin
  if b.mana < sk.mana then raise exception '% needs % mana (you have %)', sk.name, sk.mana, b.mana; end if;
  b.mana := b.mana - sk.mana;
  dt := coalesce(sk.dmg_type, 'physical');
  pw := case when sk.kind = 'magic' then coalesce((b.hero ->> 'magic')::numeric, 1)
             else coalesce((b.hero ->> 'skill_power')::numeric, 1) end;
  m := sk.mult;
  if sk.exec_below > 0 and b.monster_hp < b.monster_max_hp * sk.exec_below then m := sk.exec_mult; end if;
  before := b.dmg_dealt;
  if m > 0 then
    for i in 1 .. greatest(1, sk.hits) loop
      exit when b.status <> 'active';
      b := public.battle_hit(b, m * pw, sk.crit, case when i = 1 then sk.name || ' hits' else sk.name || ' hits again' end, dt);
    end loop;
  else
    b.log := b.log || public.log_entry(b.turn, 'hero', sk.name || '!');
  end if;
  if sk.drain_pct > 0 then
    heal := least(b.hero_max_hp - b.hero_hp, round((b.dmg_dealt - before) * sk.drain_pct)::int);
    if heal > 0 then b.hero_hp := b.hero_hp + heal; bits := bits || format('you drain %s HP', heal); end if;
  end if;
  if sk.heal_pct > 0 then
    heal := least(b.hero_max_hp - b.hero_hp, round(b.hero_max_hp * sk.heal_pct)::int);
    b.hero_hp := b.hero_hp + heal;
    bits := bits || format('you recover %s HP', heal);
  end if;
  if sk.mana_pct > 0 then
    got := least(b.max_mana - b.mana, round(b.max_mana * sk.mana_pct)::int);
    b.mana := b.mana + got;
    bits := bits || format('you recover %s mana', got);
  end if;
  if sk.shield_pct > 0 then
    b.shield := least(1000000000, b.shield::bigint + round(b.hero_max_hp::numeric * sk.shield_pct))::int;
    bits := bits || format('a shield of %s rises around you', b.shield);
  end if;
  if b.status = 'active' then
    if sk.stun then b.stunned := true; bits := bits || 'it will miss its next attack'::text; end if;
    if sk.weak_turns > 0 then
      b.m_weak_turns := greatest(b.m_weak_turns, sk.weak_turns);
      b.m_weak_pct := greatest(case when b.m_weak_turns > 0 then b.m_weak_pct else 0 end, sk.weak_pct);
      bits := bits || format('it is %s%% weaker for %s turns', round(sk.weak_pct * 100), sk.weak_turns);
    end if;
    if sk.dot_turns > 0 then
      b.dot_dmg := greatest(1, round(least(1e9, public.hn(b, 'atk') * sk.dot_pct * pw)))::int;
      b.dot_turns := sk.dot_turns;
      b.dot_type := dt;
      bits := bits || format('it takes %s%s every turn for %s turns', b.dot_dmg, public.dmg_word(dt), sk.dot_turns);
    end if;
  end if;
  if sk.guard then
    b.guarding := true;
    b.swings_left := 0;
    bits := bits || 'you defend'::text;
  end if;
  if array_length(bits, 1) > 0 then
    b.log := b.log || public.log_entry(b.turn, 'hero', initcap(left(array_to_string(bits, ', '), 1))
                                       || substr(array_to_string(bits, ', '), 2) || '.');
  end if;
  b.skill_cds := b.skill_cds || jsonb_build_object(sk.id, sk.cooldown);
  b.swings_left := b.swings_left - 1;
  return b;
end $$;

-- Same as before, except that in a party fight the monster does not answer each hero:
-- the party fight moves on once everyone has acted (see party_after_action).
-- Includes the Starting City's belt-based bandage branch (0016), so both work together.
create or replace function public.battle_act(b public.battles, act text) returns public.battles
language plpgsql security definer set search_path = public as $$
declare heal int; mana_gain int; chance numeric; sk public.skills; sid text;
begin
  if b.status <> 'active' then raise exception 'This fight is over'; end if;
  if b.group_id is not null and b.swings_left <= 0 then raise exception 'Wait for your party to finish the turn'; end if;
  if act = 'defend' then act := 'guard'; end if;
  if act = 'skill' then
    sid := public.pick_skill(b);
    if sid is null then raise exception 'No skill is ready (or not enough mana)'; end if;
    act := 'skill:' || sid;
  end if;

  if act = 'attack' then
    b := public.battle_hit(b, 1, false, 'You strike');
    if b.status = 'active' and random() < public.hn(b, 'double') then
      b := public.battle_hit(b, 1, false, 'Double strike! You hit again');
    end if;
    b.swings_left := b.swings_left - 1;

  elsif act like 'skill:%' then
    sid := substr(act, 7);
    select * into sk from public.battle_skills(b) s where s.id = sid;
    if sk.id is null then raise exception 'That skill is not equipped'; end if;
    if coalesce((b.skill_cds ->> sid)::int, 0) > 0 then
      raise exception '% is ready in % turns', sk.name, (b.skill_cds ->> sid)::int;
    end if;
    b := public.battle_use_skill(b, sk);

  elsif act = 'guard' then
    b.guarding := true;
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero', 'You defend.');
  elsif act = 'skip' then
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero', 'You wait.');
  elsif act = 'bandage' then
    -- Same as the Starting City's 0016: heal (and mana) come from the belt item, 30% HP by default.
    if b.bandages < 1 then raise exception 'Nothing left on your belt for this fight'; end if;
    heal := least(b.hero_max_hp - b.hero_hp,
                  round(b.hero_max_hp * coalesce((b.hero ->> 'belt_heal')::numeric, 0.3))::int);
    mana_gain := least(b.max_mana - b.mana,
                       round(b.max_mana * coalesce((b.hero ->> 'belt_mana')::numeric, 0))::int);
    b.hero_hp := b.hero_hp + heal;
    b.mana := b.mana + greatest(0, mana_gain);
    b.bandages := b.bandages - 1;
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero',
      case when coalesce(b.hero ->> 'belt_id', 'bandage') = 'bandage'
           then format('You bind your wounds (+%s HP).', heal)
           else format('You use a %s (+%s HP%s).', b.hero ->> 'belt_name', heal,
                       case when mana_gain > 0 then format(', +%s mana', mana_gain) else '' end) end);
  elsif act = 'flee' then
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
  end if;

  if b.status = 'active' and b.swings_left <= 0 and b.group_id is null then
    b := public.battle_monster_turn(b);
  end if;
  return b;
end $$;

create or replace function public.battle_monster_turn(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare dmg int; r numeric;
begin
  if b.status <> 'active' then return b; end if;
  if b.dot_turns > 0 then
    r := public.m_res(b, b.dot_type);
    dmg := least(greatest(1, round(b.dot_dmg * (1 - r)))::int, b.monster_hp);
    b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + dmg)::int;
    b.monster_hp := b.monster_hp - dmg;
    b.dot_turns := b.dot_turns - 1;
    b.log := b.log || public.log_entry(b.turn, 'pet', format('It suffers %s%s from your lingering spell%s.',
                                       dmg, public.dmg_word(b.dot_type), public.res_note(r)));
    if b.monster_hp <= 0 then
      b.status := 'won';
      b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
      return b;
    end if;
  end if;
  if public.hn(b, 'pet') > 0 then
    dmg := greatest(1, round(least(1e9, public.hn(b, 'atk') * public.hn(b, 'pet') * (1 - public.m_res(b, 'physical')))))::int;
    b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + least(dmg, b.monster_hp))::int;
    b.monster_hp := greatest(0, b.monster_hp - dmg);
    b.log := b.log || public.log_entry(b.turn, 'pet', format('Your companion strikes for %s.', dmg));
    if b.monster_hp <= 0 then
      b.status := 'won';
      b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
      return b;
    end if;
  end if;
  b := public.battle_monster_strike(b);
  if b.status <> 'active' then return b; end if;
  return public.battle_begin_turn(b);
end $$;

-- The monster strikes the hero. Physical blows are softened by armor (half of it) and
-- physical resistance; elemental ones by the matching resistance and a quarter of armor.
create or replace function public.battle_monster_strike(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare raw numeric; taken int; refl int; heavy boolean; absorbed int := 0; r numeric; dt text;
begin
  heavy := b.monster_heavy is not null and b.turn > 0 and b.turn % b.monster_heavy = 0;
  dt := coalesce(b.m_dmg_type, 'physical');
  if b.stunned then
    b.stunned := false;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s is stunned and cannot strike.', public.mthe(b)));
  elsif random() < public.hn(b, 'dodge') then
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s attacks. You dodge.', public.mthe(b)));
  else
    raw := b.monster_atk * (0.85 + random() * 0.3) * case when heavy then 2 else 1 end;
    if b.m_weak_turns > 0 then raw := raw * (1 - b.m_weak_pct); end if;
    r := public.h_res(b, dt);
    if dt = 'physical' then
      taken := greatest(1, round((raw - public.hn(b, 'def') / 2.0) * (1 - r)))::int;
    else
      taken := greatest(1, round(raw * (1 - r) - public.hn(b, 'def') / 4.0))::int;
    end if;
    if b.guarding then taken := greatest(1, round(taken * 0.5))::int; end if;
    if b.shield > 0 then
      absorbed := least(b.shield, taken);
      b.shield := b.shield - absorbed;
      taken := taken - absorbed;
    end if;
    b.hero_hp := greatest(0, b.hero_hp - taken);
    b.dmg_taken := least(2000000000, b.dmg_taken::bigint + taken)::int;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s %s you for %s%s%s%s%s.',
      public.mthe(b), case when heavy then 'crushes' else 'hits' end, taken, public.dmg_word(dt),
      case when b.guarding then ' (defended, half)' else '' end,
      case when absorbed > 0 then format(', your shield absorbs %s', absorbed) else '' end,
      case when dt <> 'physical' and r >= 0.3 then ', you resist much of it' else '' end));
    if b.hero_hp <= 0 then
      b.status := 'lost';
      b.log := b.log || public.log_entry(b.turn, 'info', 'You fall.');
      return b;
    end if;
    refl := round(least(1e9, case when b.hero ->> 'subclass' = 'thornguard' then raw else taken end
                   * public.hn(b, 'thorns') * (1 - public.m_res(b, 'physical'))))::int;
    if refl > 0 then
      b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + least(refl, b.monster_hp))::int;
      b.monster_hp := greatest(0, b.monster_hp - refl);
      b.log := b.log || public.log_entry(b.turn, 'pet', format('Your thorns tear it for %s.', refl));
      if b.monster_hp <= 0 then
        b.status := 'won';
        b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
      end if;
    end if;
  end if;
  if b.m_weak_turns > 0 then b.m_weak_turns := b.m_weak_turns - 1; end if;
  return b;
end $$;

create or replace function public.battle_new(cid uuid, mid text, p_mode text, p_at timestamptz default now(),
                                  p_ambush boolean default false) returns public.battles
language plpgsql security definer set search_path = public as $$
declare c public.characters; m public.monsters; st record; pk record; snap jsonb; b public.battles;
begin
  select * into c from public.characters where id = cid;
  select * into m from public.monsters where id = mid;
  select * into st from public.char_stats(cid);
  select * into pk from public.perk_set(cid);
  snap := to_jsonb(st) || to_jsonb(pk)
          || jsonb_build_object('class', c.class, 'level', c.level, 'subclass', c.subclass, 'name', c.name,
                                'lifesteal', least(0.40, pk.lifesteal + st.gear_lifesteal),
                                'magic', public.magic_power(st.intellect),
                                'skill_power', public.skill_power(st.intellect),
                                'max_mana', public.max_mana(st.intellect, c.level, c.class));
  insert into public.battles (character_id, monster_id, monster_name, monster_level, monster_atk, mode, kind,
                              ambush, monster_heavy, hero_hp, hero_max_hp, monster_hp, monster_max_hp, hero, log,
                              started_at, mana, max_mana, m_dmg_type, m_res)
  values (cid, m.id, m.name, m.level, round(m.atk * (1 - pk.weaken), 2), p_mode, m.kind,
          p_ambush, m.heavy_every, public.hp_at(cid, p_at), st.max_hp, m.hp, m.hp, snap,
          jsonb_build_array(public.log_entry(case when p_ambush then 0 else 1 end, 'info',
            case when p_ambush then format('Ambush! %s%s (lv %s) leaps at you.',
                                           case when m.name like 'The %' then '' else 'A ' end, m.name, m.level)
                 when m.kind = 'boss' then format('%s (lv %s) rises before you.', m.name, m.level)
                 else format('%s%s (lv %s) blocks your path.',
                             case when m.name like 'The %' then '' else 'A ' end, m.name, m.level) end)),
          p_at, public.max_mana(st.intellect, c.level, c.class), public.max_mana(st.intellect, c.level, c.class),
          m.dmg_type, m.resist)
  returning * into b;
  if p_ambush then
    b := public.battle_monster_strike(b);
  end if;
  if b.status = 'active' then
    b := public.battle_begin_turn(b);
  end if;
  perform public.battle_save(b);
  if b.status <> 'active' then
    b := public.battle_conclude(b);
  end if;
  return b;
end $$;

-- The best ready skill right now (Skills shortcut and auto-combat). Now also weighs the
-- monster's resistance to each skill's damage type.
create or replace function public.pick_skill(b public.battles) returns text
language sql stable security definer set search_path = public as $$
  select s.id from public.battle_skills(b) s
   where coalesce((b.skill_cds ->> s.id)::int, 0) = 0
     and s.mana <= b.mana
     and (s.heal_pct = 0 or s.mult > 0 or b.hero_hp < b.hero_max_hp * 0.5)
     and (s.mana_pct = 0 or b.mana < b.max_mana * 0.4)
     and (s.weak_turns = 0 or s.mult > 0 or b.m_weak_turns = 0)
     and (s.shield_pct = 0 or s.mult > 0 or (b.shield = 0 and b.hero_hp < b.hero_max_hp * 0.8))
     and (s.dot_turns = 0 or s.mult > 0 or b.dot_turns = 0)
     and (not s.guard or (b.monster_heavy is not null and b.turn % b.monster_heavy = 0)
                       or b.hero_hp < b.hero_max_hp * 0.35)
   order by
     case when s.heal_pct > 0 and b.hero_hp < b.hero_max_hp * 0.5 then 100
          when s.guard and b.monster_heavy is not null and b.turn % b.monster_heavy = 0 then 95
          when s.exec_below > 0 and b.monster_hp < b.monster_max_hp * s.exec_below then 90
          when s.mana_pct > 0 then 80
          else 0 end desc,
     (s.mult * s.hits * case when s.kind = 'magic' then coalesce((b.hero ->> 'magic')::numeric, 1)
                             else coalesce((b.hero ->> 'skill_power')::numeric, 1) end
       * case when s.crit then 2 else 1 end
       + case when s.stun then 0.4 else 0 end + s.weak_pct + s.dot_pct * s.dot_turns * 0.5)
       * (1 - public.m_res(b, s.dmg_type)) desc
   limit 1
$$;

-- Same as v0.2.2, plus party shares (xp_share, gold_share) and party wording.
create or replace function public.battle_conclude(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare
  c public.characters; z public.zones; loot public.item_templates; levels int; rec public.monster_records;
  mult numeric := public.reward_mult(b.kind); inv_id bigint; inv public.inventory; w record;
begin
  if b.ended_at is not null then return b; end if;
  select * into c from public.characters where id = b.character_id;
  select z2.* into z from public.zones z2 join public.monsters m on m.zone_id = z2.id where m.id = b.monster_id;
  b.ended_at := now();
  update public.characters set action = null, action_zone = null, action_ends_at = null, action_started_at = null
   where id = c.id;

  if b.status = 'won' then
    b.xp := greatest(1, round((b.monster_level * 12 + 6) * mult * (1 + public.hn(b, 'xp_pct'))
                             * public.xp_gap(c.level, b.monster_level) * coalesce(b.xp_share, 1)));
    b.gold := round((b.monster_level * 3 + floor(random() * (b.monster_level * 3 + 4))) * mult
                    * (1 + public.hn(b, 'gold_pct')) * coalesce(b.gold_share, 1));
    perform public.set_hp(c.id, b.hero_hp);
    update public.characters set gold = gold + b.gold, kills = kills + 1 where id = c.id;
    if b.mode = 'manual' then
      perform public.write_log(c.id, 'win', format('%s defeated %s%s (lv %s) in %s turns. +%s XP, +%s gold.',
        case when b.group_id is not null then 'Your party' else 'You' end,
        case when b.kind = 'boss' or b.monster_name like 'The %' then '' else 'a ' end,
        b.monster_name, b.monster_level, b.turn, b.xp, b.gold));
    end if;
    if b.kind = 'boss' then
      select t.* into loot from public.monster_loot ml join public.item_templates t on t.id = ml.item_id
       where ml.monster_id = b.monster_id order by random() limit 1;
    else
      select t.* into loot from public.zone_loot zl join public.item_templates t on t.id = zl.item_id
       where zl.zone_id = z.id
         and random() < least(0.9, zl.chance * (case when b.kind = 'aggressive' then 3 else 1 end)
                                   * (1 + public.hn(b, 'loot_pct')))
       order by random() limit 1;
    end if;
    if loot.id is not null and public.bag_used(c.id) >= public.bag_capacity(c.id) then
      perform public.write_log(c.id, 'info', format('Your bag is full, so you leave the %s behind.', loot.name));
      loot := null;
    end if;
    if loot.id is not null then
      b.loot_item := loot.id;
      inv_id := public.roll_item(c.id, loot.id);
      select * into inv from public.inventory where id = inv_id;
      perform public.write_log(c.id, 'loot', format('Loot: %s (%s%s).', public.inv_name(inv, loot),
        coalesce(inv.rarity, loot.rarity),
        case when jsonb_typeof(inv.bonus) = 'object' and inv.bonus <> '{}'::jsonb
             then format(', %s bonus', (select count(*) from jsonb_object_keys(inv.bonus))) else '' end));
      if coalesce(inv.rarity, loot.rarity) in ('rare','epic') and not inv.enchanted then
        perform public.system_chat(format('%s found %s (%s) in %s!', c.name, public.inv_name(inv, loot),
          coalesce(inv.rarity, loot.rarity), z.name));
      end if;
    end if;
    if b.kind = 'boss' then
      perform public.system_chat(format('%s defeated %s in %s!', c.name, b.monster_name, z.name));
    end if;
    levels := public.give_xp(c.id, b.xp);
    if levels > 0 and (c.level + levels) / 5 > c.level / 5 then
      perform public.system_chat(format('%s reached level %s!', c.name, (c.level + levels) / 5 * 5));
    end if;
  elsif b.status = 'lost' then
    b.gold := -(c.gold / 10);
    update public.characters set gold = gold + b.gold where id = c.id;
    perform public.set_hp(c.id, 0);
    perform public.write_log(c.id, 'loss', format('%s (lv %s) beat you. You crawl back to safety and drop %s gold.',
      public.mthe(b), b.monster_level, -b.gold));
  else
    perform public.set_hp(c.id, b.hero_hp);
    if b.mode = 'manual' then
      perform public.write_log(c.id, 'info', format('You and %s part ways.',
        case when b.kind = 'boss' or b.monster_name like 'The %' then b.monster_name else 'the ' || b.monster_name end));
    end if;
  end if;

  -- Wear: each equipped weapon and armor has a 10% chance to lose 1 durability per fight.
  for w in
    update public.inventory i set durability = durability - 1
      from public.item_templates t
     where t.id = i.item_id and i.character_id = c.id and i.equipped and i.durability > 0 and random() < 0.10
    returning i.durability, t.name
  loop
    if w.durability = 0 then
      perform public.write_log(c.id, 'loss', format('Your %s broke! It gives nothing until you repair it (Hero tab).', w.name));
    end if;
  end loop;

  insert into public.monster_records as r (character_id, monster_id, fights, kills, deaths, fled,
                                           dmg_dealt, dmg_taken, crits, best_hit, last_win_at)
  values (c.id, b.monster_id, 1, (b.status = 'won')::int, (b.status = 'lost')::int, (b.status = 'fled')::int,
          b.dmg_dealt, b.dmg_taken, b.crits, b.best_hit, case when b.status = 'won' then now() end)
  on conflict (character_id, monster_id) do update set
    fights = r.fights + 1, kills = r.kills + excluded.kills, deaths = r.deaths + excluded.deaths,
    fled = r.fled + excluded.fled, dmg_dealt = r.dmg_dealt + excluded.dmg_dealt,
    dmg_taken = r.dmg_taken + excluded.dmg_taken, crits = r.crits + excluded.crits,
    best_hit = greatest(r.best_hit, excluded.best_hit),
    last_win_at = coalesce(excluded.last_win_at, r.last_win_at)
  returning * into rec;
  if b.status = 'won' and b.kind = 'normal' and rec.kills = public.auto_unlock_kills() then
    perform public.write_log(c.id, 'level', format('Auto-combat unlocked against the %s.', b.monster_name));
  end if;

  perform public.battle_save(b);
  delete from public.battles where character_id = c.id and status <> 'active' and id not in
    (select id from public.battles where character_id = c.id order by id desc limit 30);
  return b;
end $$;

-- ---------------------------------------------------------------------------
-- Parties
-- ---------------------------------------------------------------------------

create or replace function public.party_max() returns int language sql immutable as $$ select 4 $$;
create or replace function public.party_turn_time() returns interval language sql immutable as $$ select interval '45 seconds' $$;
create or replace function public.party_invite_ttl() returns interval language sql immutable as $$ select interval '10 minutes' $$;

create or replace function public.party_of(cid uuid) returns bigint
language sql stable security definer set search_path = public as $$
  select party_id from public.party_members where character_id = cid
$$;

create or replace function public.party_size(pid bigint) returns int
language sql stable security definer set search_path = public as $$
  select count(*)::int from public.party_members where party_id = pid
$$;

-- Writes a line in the adventure log of every party member (except one, if given).
create or replace function public.party_note(pid bigint, msg text, except_id uuid default null) returns void
language sql security definer set search_path = public as $$
  select public.write_log(character_id, 'info', msg) from public.party_members
   where party_id = pid and character_id is distinct from except_id
$$;

-- A party with one hero left falls apart.
create or replace function public.party_tidy(pid bigint) returns void
language plpgsql security definer set search_path = public as $$
declare n int; lead uuid;
begin
  n := public.party_size(pid);
  if n <= 1 then
    perform public.party_note(pid, 'Your party has disbanded.');
    delete from public.parties where id = pid;
  elsif not exists (select 1 from public.party_members m join public.parties p on p.id = m.party_id
                     where p.id = pid and m.character_id = p.leader_id) then
    select character_id into lead from public.party_members where party_id = pid order by joined_at limit 1;
    update public.parties set leader_id = lead where id = pid;
    perform public.party_note(pid, format('%s now leads the party.', (select name from public.characters where id = lead)));
  end if;
end $$;

create or replace function public.party_invite(p_name text) returns bigint
language plpgsql security definer set search_path = public as $$
declare c public.characters; t public.characters; pid bigint; tp bigint;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select * into t from public.characters where lower(name) = lower(trim(p_name));
  if t.id is null then raise exception 'No hero is called %', trim(p_name); end if;
  if t.id = c.id then raise exception 'You are already in your own company'; end if;
  pid := public.party_of(c.id);
  if pid is null then
    insert into public.parties (leader_id) values (c.id) returning id into pid;
    insert into public.party_members (character_id, party_id) values (c.id, pid);
  elsif (select leader_id from public.parties where id = pid) <> c.id then
    raise exception 'Only the party leader can invite';
  end if;
  if public.party_size(pid) >= public.party_max() then
    raise exception 'Your party is full (% heroes)', public.party_max();
  end if;
  tp := public.party_of(t.id);
  if tp = pid then raise exception '% is already in your party', t.name; end if;
  if tp is not null and public.party_size(tp) > 1 then raise exception '% is already in a party', t.name; end if;
  insert into public.party_invites (party_id, character_id, invited_by) values (pid, t.id, c.id)
  on conflict (party_id, character_id) do update set created_at = now(), invited_by = excluded.invited_by;
  perform public.write_log(t.id, 'info', format('%s invites you to their party. Answer in the Party panel on the Adventure tab.', c.name));
  return pid;
end $$;

create or replace function public.party_accept(p_party bigint) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; own bigint;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  perform 1 from public.parties where id = p_party for update;
  if not exists (select 1 from public.party_invites where party_id = p_party and character_id = c.id
                  and created_at > now() - public.party_invite_ttl()) then
    delete from public.party_invites where party_id = p_party and character_id = c.id;
    raise exception 'That invite has expired';
  end if;
  own := public.party_of(c.id);
  if own = p_party then return; end if;
  if own is not null then
    if public.party_size(own) > 1 then raise exception 'Leave your party first'; end if;
    delete from public.parties where id = own;
  end if;
  if public.party_size(p_party) >= public.party_max() then raise exception 'That party is full'; end if;
  insert into public.party_members (character_id, party_id) values (c.id, p_party);
  delete from public.party_invites where character_id = c.id;
  perform public.party_note(p_party, format('%s joins the party.', c.name), c.id);
  perform public.write_log(c.id, 'info', 'You join the party.');
end $$;

create or replace function public.party_decline(p_party bigint) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.my_character();
  delete from public.party_invites where party_id = p_party and character_id = c.id;
end $$;

create or replace function public.party_leave() returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; pid bigint;
begin
  c := public.my_character();
  pid := public.party_of(c.id);
  if pid is null then raise exception 'You are not in a party'; end if;
  perform 1 from public.parties where id = pid for update;
  delete from public.party_members where character_id = c.id;
  perform public.write_log(c.id, 'info', 'You leave the party.');
  perform public.party_note(pid, format('%s leaves the party.', c.name));
  perform public.party_tidy(pid);
end $$;

create or replace function public.party_kick(p_char uuid) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; pid bigint; nm text;
begin
  c := public.my_character();
  pid := public.party_of(c.id);
  if pid is null then raise exception 'You are not in a party'; end if;
  perform 1 from public.parties where id = pid for update;
  if (select leader_id from public.parties where id = pid) <> c.id then raise exception 'Only the party leader can do that'; end if;
  if p_char = c.id then raise exception 'Use Leave instead'; end if;
  select name into nm from public.characters where id = p_char;
  delete from public.party_members where character_id = p_char and party_id = pid;
  if not found then raise exception 'They are not in your party'; end if;
  perform public.write_log(p_char, 'info', format('%s removed you from the party.', c.name));
  perform public.party_note(pid, format('%s was removed from the party.', nm));
  perform public.party_tidy(pid);
end $$;

-- ---------------------------------------------------------------------------
-- Party fights
-- ---------------------------------------------------------------------------

create or replace function public.party_fight_save(g public.party_fights) returns void
language sql security definer set search_path = public as $$
  update public.party_fights set
    monster_hp = g.monster_hp, stunned = g.stunned, m_weak_turns = g.m_weak_turns, m_weak_pct = g.m_weak_pct,
    dot_dmg = g.dot_dmg, dot_turns = g.dot_turns, dot_type = g.dot_type, turn = g.turn, status = g.status,
    turn_ends_at = g.turn_ends_at, log = g.log, ended_at = g.ended_at
  where id = g.id
$$;

-- Shared monster state into a hero's battle ...
create or replace function public.party_pull(b public.battles, g public.party_fights) returns public.battles
language plpgsql immutable as $$
begin
  b.monster_hp := g.monster_hp; b.monster_max_hp := g.monster_max_hp; b.stunned := g.stunned;
  b.m_weak_turns := g.m_weak_turns; b.m_weak_pct := g.m_weak_pct;
  b.dot_dmg := g.dot_dmg; b.dot_turns := g.dot_turns; b.dot_type := g.dot_type;
  return b;
end $$;

-- ... and back.
create or replace function public.party_push(g public.party_fights, b public.battles) returns public.party_fights
language plpgsql immutable as $$
begin
  g.monster_hp := b.monster_hp; g.stunned := b.stunned;
  g.m_weak_turns := b.m_weak_turns; g.m_weak_pct := b.m_weak_pct;
  g.dot_dmg := b.dot_dmg; g.dot_turns := b.dot_turns; g.dot_type := b.dot_type;
  return g;
end $$;

-- Rewrites a hero's own log line ("You strike ...") for the shared party log ("Mira strikes ...").
create or replace function public.party_text(txt text, n text) returns text
language plpgsql immutable as $$
begin
  txt := replace(txt, 'You bind your wounds', n || ' binds their wounds');
  txt := replace(txt, 'You use a', n || ' uses a');
  txt := replace(txt, 'You slip away', n || ' slips away');
  txt := replace(txt, 'You try to run', n || ' tries to run');
  txt := replace(txt, 'cuts you off', 'cuts ' || n || ' off');
  txt := replace(txt, 'You dodge', n || ' dodges');
  txt := replace(txt, 'You fall', n || ' falls');
  txt := replace(txt, 'You strike', n || ' strikes');
  txt := replace(txt, 'You hit again', n || ' hits again');
  txt := replace(txt, 'You defend', n || ' defends');
  txt := replace(txt, 'you defend', n || ' defends');
  txt := replace(txt, 'You wait', n || ' waits');
  txt := replace(txt, 'You drain', n || ' drains');
  txt := replace(txt, 'you drain', n || ' drains');
  txt := replace(txt, 'You recover', n || ' recovers');
  txt := replace(txt, 'you recover', n || ' recovers');
  txt := replace(txt, 'Your companion', n || '''s companion');
  txt := replace(txt, 'Your thorns', n || '''s thorns');
  txt := replace(txt, 'your shield', n || '''s shield');
  txt := replace(txt, 'your lingering', n || '''s lingering');
  txt := replace(txt, 'around you', 'around ' || n);
  txt := replace(txt, 'you resist', n || ' resists');
  txt := replace(txt, ' you for ', ' ' || n || ' for ');
  return txt;
end $$;

-- Copies a hero's new log lines (from index n0) into the shared log.
create or replace function public.party_copy_log(g public.party_fights, b public.battles, n0 int) returns public.party_fights
language plpgsql security definer set search_path = public as $$
declare e jsonb; nm text := coalesce(b.hero ->> 'name', 'A hero');
begin
  for e in select value from jsonb_array_elements(b.log) with ordinality where ordinality > n0 order by ordinality loop
    g.log := g.log || jsonb_build_object('t', g.turn, 'w', e ->> 'w', 'x', public.party_text(e ->> 'x', nm),
                                         'n', b.character_id);
  end loop;
  return g;
end $$;

-- Ends the fight for everyone still in it, and gives every hero the full shared log.
create or replace function public.party_finish(g public.party_fights, st text) returns public.party_fights
language plpgsql security definer set search_path = public as $$
declare b public.battles;
begin
  g.status := st;
  g.ended_at := now();
  if st = 'fled' then
    g.log := g.log || public.log_entry(g.turn, 'info', format('%s loses interest and slinks away.',
      case when g.kind = 'boss' or g.monster_name like 'The %' then g.monster_name else 'The ' || g.monster_name end));
  end if;
  perform public.party_fight_save(g);
  for b in select * from public.battles where group_id = g.id and ended_at is null order by id for update loop
    b := public.party_pull(b, g);
    b.status := case when st = 'won' then 'won' else 'fled' end;
    b.log := g.log;
    perform public.battle_save(b);
    perform public.battle_conclude(b);
  end loop;
  update public.battles set log = g.log where group_id = g.id;
  return g;
end $$;

-- The monster's turn: lingering damage, companions, then one or two strikes at heroes
-- (Wardens and defending heroes draw more attacks), then a new turn for everyone.
create or replace function public.party_monster_turn(g public.party_fights) returns public.party_fights
language plpgsql security definer set search_path = public as $$
declare b public.battles; dmg int; r numeric; n0 int; lg jsonb; weak int;
begin
  if g.status <> 'active' then return g; end if;
  if g.dot_turns > 0 then
    r := least(0.9, greatest(-1, coalesce((g.m_res ->> g.dot_type)::numeric, 0)));
    dmg := least(greatest(1, round(g.dot_dmg * (1 - r)))::int, g.monster_hp);
    g.monster_hp := g.monster_hp - dmg;
    g.dot_turns := g.dot_turns - 1;
    g.log := g.log || public.log_entry(g.turn, 'pet', format('It suffers %s%s from a lingering spell%s.',
                                       dmg, public.dmg_word(g.dot_type), public.res_note(r)));
    if g.monster_hp <= 0 then
      g.log := g.log || public.log_entry(g.turn, 'info', format('%s falls.', g.monster_name));
      return public.party_finish(g, 'won');
    end if;
  end if;

  for b in select * from public.battles where group_id = g.id and status = 'active'
                                          and coalesce((hero ->> 'pet')::numeric, 0) > 0 order by id for update loop
    b := public.party_pull(b, g);
    dmg := greatest(1, round(least(1e9, public.hn(b, 'atk') * public.hn(b, 'pet') * (1 - public.m_res(b, 'physical')))))::int;
    b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + least(dmg, b.monster_hp))::int;
    g.monster_hp := greatest(0, g.monster_hp - dmg);
    g.log := g.log || jsonb_build_object('t', g.turn, 'w', 'pet', 'n', b.character_id,
                                         'x', format('%s''s companion strikes for %s.', b.hero ->> 'name', dmg));
    perform public.battle_save(b);
    if g.monster_hp <= 0 then
      g.log := g.log || public.log_entry(g.turn, 'info', format('%s falls.', g.monster_name));
      return public.party_finish(g, 'won');
    end if;
  end loop;

  weak := g.m_weak_turns;
  for i in 1 .. g.strikes loop
    select * into b from public.battles where group_id = g.id and status = 'active'
     order by -ln(greatest(1e-9, random())) / (1 + case when guarding then 2 else 0 end
                                               + case when hero ->> 'class' = 'warden' then 1 else 0 end)
     limit 1 for update;
    exit when b.id is null;
    b := public.party_pull(b, g);
    b.m_weak_turns := weak;
    n0 := jsonb_array_length(b.log);
    b := public.battle_monster_strike(b);
    g := public.party_copy_log(g, b, n0);
    g.monster_hp := b.monster_hp;
    g.stunned := b.stunned;
    perform public.battle_save(b);
    if b.status = 'won' then
      return public.party_finish(g, 'won');
    elsif b.status = 'lost' then
      perform public.battle_conclude(b);
    end if;
  end loop;
  g.m_weak_turns := greatest(0, weak - 1);

  if not exists (select 1 from public.battles where group_id = g.id and status = 'active') then
    g.log := g.log || public.log_entry(g.turn, 'info', 'The whole party has fallen.');
    return public.party_finish(g, 'lost');
  end if;

  g.turn := g.turn + 1;
  if g.turn > 40 then return public.party_finish(g, 'fled'); end if;
  for b in select * from public.battles where group_id = g.id and status = 'active' order by id for update loop
    b := public.party_pull(b, g);
    lg := b.log;
    b.turn := g.turn - 1;
    b := public.battle_begin_turn(b);
    b.log := lg;
    perform public.battle_save(b);
  end loop;
  if g.monster_heavy is not null and g.turn % g.monster_heavy = 0 then
    g.log := g.log || public.log_entry(g.turn, 'monster',
      format('%s gathers itself for a crushing blow. Defend!',
             case when g.kind = 'boss' or g.monster_name like 'The %' then g.monster_name else 'The ' || g.monster_name end));
  end if;
  g.turn_ends_at := now() + public.party_turn_time();
  return g;
end $$;

-- After someone acts: end the fight if nobody is left, or let the monster act once everyone has.
create or replace function public.party_after_action(g public.party_fights) returns public.party_fights
language plpgsql security definer set search_path = public as $$
begin
  if g.status <> 'active' then return g; end if;
  if not exists (select 1 from public.battles where group_id = g.id and status = 'active') then
    return public.party_finish(g, case when exists (select 1 from public.battles where group_id = g.id and status = 'lost')
                                       then 'lost' else 'fled' end);
  end if;
  if not exists (select 1 from public.battles where group_id = g.id and status = 'active' and swings_left > 0) then
    g := public.party_monster_turn(g);
  end if;
  return g;
end $$;

-- One hero acts in a party fight. Expects the caller to hold the party_fights row lock.
create or replace function public.party_hero_act(g public.party_fights, b public.battles, act text) returns public.party_fights
language plpgsql security definer set search_path = public as $$
declare n0 int;
begin
  b := public.party_pull(b, g);
  n0 := jsonb_array_length(b.log);
  b := public.battle_act(b, act);
  g := public.party_copy_log(g, b, n0);
  g := public.party_push(g, b);
  perform public.battle_save(b);
  if b.status = 'won' then
    return public.party_finish(g, 'won');
  elsif b.status = 'fled' then
    perform public.battle_conclude(b);
    g.log := g.log || jsonb_build_object('t', g.turn, 'w', 'info', 'n', b.character_id,
                                         'x', format('%s leaves the fight.', b.hero ->> 'name'));
  end if;
  return g;
end $$;

-- Heroes who let the turn timer run out fight on instinct (best skill, else attack).
create or replace function public.party_timeout(g public.party_fights) returns public.party_fights
language plpgsql security definer set search_path = public as $$
declare b public.battles; sid text; steps int;
begin
  if g.status <> 'active' or g.turn_ends_at > now() then return g; end if;
  for b in select * from public.battles where group_id = g.id and status = 'active' and swings_left > 0
            order by id for update loop
    g.log := g.log || jsonb_build_object('t', g.turn, 'w', 'info', 'n', b.character_id,
                                         'x', format('%s hesitates, and instinct takes over.', b.hero ->> 'name'));
    steps := 0;
    loop
      steps := steps + 1;
      b := public.party_pull(b, g);
      sid := public.pick_skill(b);
      g := public.party_hero_act(g, b, coalesce('skill:' || sid, 'attack'));
      exit when g.status <> 'active' or steps >= 10;
      select * into b from public.battles where id = b.id;
      exit when b.status <> 'active' or b.swings_left <= 0;
    end loop;
    exit when g.status <> 'active';
  end loop;
  perform public.party_fight_save(g);
  return public.party_after_action(g);
end $$;

-- Shared fight state for the client: the monster, every hero's bars, and the shared log.
create or replace function public.party_fight_json(gid bigint, cid uuid) returns json
language sql stable security definer set search_path = public as $$
  select json_build_object(
    'id', g.id, 'monster_id', g.monster_id, 'monster_name', g.monster_name, 'monster_level', g.monster_level,
    'kind', g.kind, 'monster_hp', g.monster_hp, 'monster_max_hp', g.monster_max_hp, 'monster_heavy', g.monster_heavy,
    'm_dmg_type', g.m_dmg_type, 'm_res', g.m_res, 'strikes', g.strikes, 'stunned', g.stunned,
    'm_weak_turns', g.m_weak_turns, 'dot_dmg', g.dot_dmg, 'dot_turns', g.dot_turns, 'dot_type', g.dot_type,
    'turn', g.turn, 'status', g.status, 'turn_ends_at', g.turn_ends_at, 'log', g.log, 'ended_at', g.ended_at,
    'heroes', coalesce((select json_agg(json_build_object(
        'character_id', b.character_id, 'name', b.hero ->> 'name', 'class', b.hero ->> 'class',
        'subclass', b.hero ->> 'subclass', 'level', (b.hero ->> 'level')::int,
        'hp', b.hero_hp, 'max_hp', b.hero_max_hp, 'mana', b.mana, 'max_mana', b.max_mana, 'shield', b.shield,
        'status', b.status, 'guarding', b.guarding, 'swings_left', b.swings_left, 'swings_total', b.swings_total,
        'done', b.status = 'active' and b.swings_left <= 0) order by b.id)
      from public.battles b where b.group_id = g.id), '[]'::json),
    'mine', (select row_to_json(b) from public.battles b where b.group_id = g.id and b.character_id = cid))
  from public.party_fights g where g.id = gid
$$;

-- The party leader starts a fight. Everyone in the party who is here, free and able joins.
create or replace function public.party_start_fight(p_monster text) returns json
language plpgsql security definer set search_path = public as $$
declare
  c public.characters; m public.monsters; z public.zones; pid bigint; g public.party_fights; b public.battles;
  ids uuid[]; n int; hp int; mid uuid; left_out text;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  pid := public.party_of(c.id);
  if pid is null then raise exception 'You are not in a party'; end if;
  perform 1 from public.parties where id = pid for update;
  if (select leader_id from public.parties where id = pid) <> c.id then
    raise exception 'Only the party leader can start a party fight';
  end if;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first'; end if;
  if c.action is not null then raise exception 'You are busy'; end if;
  select * into m from public.monsters where id = p_monster;
  if m.id is null then raise exception 'Unknown monster'; end if;
  if m.zone_id <> c.location then raise exception 'That monster is not here'; end if;
  if m.kind = 'aggressive' then raise exception 'You cannot find it. It finds you.'; end if;
  select * into z from public.zones where id = m.zone_id;
  if c.level < z.min_level then raise exception 'You need level % to hunt there', z.min_level; end if;
  if public.current_hp(c.id) < 1 then raise exception 'You are too wounded. Rest a moment.'; end if;

  select array_agg(ch.id order by ch.id = c.id desc, pm.joined_at) into ids
    from public.party_members pm join public.characters ch on ch.id = pm.character_id
   where pm.party_id = pid and ch.location = m.zone_id and ch.action is null and ch.auto_monster is null
     and ch.level >= z.min_level and public.current_hp(ch.id) >= 1
     and (m.kind <> 'boss' or not exists (select 1 from public.monster_records r
            where r.character_id = ch.id and r.monster_id = m.id and r.last_win_at > now() - public.boss_cooldown()));
  if not (c.id = any(coalesce(ids, '{}'))) then
    raise exception '% is not back yet', m.name;
  end if;
  n := array_length(ids, 1);
  if n < 2 then
    raise exception 'Nobody else in your party is here and free. Use Fight to go alone.';
  end if;
  select string_agg(ch.name, ', ') into left_out
    from public.party_members pm join public.characters ch on ch.id = pm.character_id
   where pm.party_id = pid and not (ch.id = any(ids));

  -- More heroes, more monster: +75% HP per extra hero, and a second strike each turn from 3 heroes.
  hp := least(2000000000, round(m.hp * (1 + 0.75 * (n - 1))))::int;
  insert into public.party_fights (party_id, monster_id, monster_name, monster_level, kind, monster_hp, monster_max_hp,
                                   monster_heavy, m_dmg_type, m_res, strikes, turn, turn_ends_at, log)
  values (pid, m.id, m.name, m.level, m.kind, hp, hp, m.heavy_every, m.dmg_type, m.resist,
          case when n >= 3 then 2 else 1 end, 1, now() + public.party_turn_time(),
          jsonb_build_array(public.log_entry(1, 'info', format('Your party of %s faces %s%s (lv %s)%s.', n,
            case when m.kind = 'boss' or m.name like 'The %' then '' else 'a ' end, m.name, m.level,
            case when left_out is not null then format('. Not here or busy: %s', left_out) else '' end))))
  returning * into g;

  foreach mid in array ids loop
    update public.characters set action = 'fight', action_zone = z.id, action_ends_at = null where id = mid;
    b := public.battle_new(mid, m.id, 'manual');
    update public.battles set group_id = g.id, monster_hp = hp, monster_max_hp = hp, xp_share = 1, gold_share = 0.75,
                              log = g.log
     where id = b.id;
    if mid <> c.id then
      perform public.write_log(mid, 'info', format('%s leads your party against %s.', c.name, m.name));
    end if;
  end loop;
  return public.party_fight_json(g.id, c.id);
end $$;

-- Party panel state: members, invites for me, and my party fight (also one that just ended).
create or replace function public.party_state() returns json
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; pid bigint; gid bigint; g public.party_fights;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  -- Move a stalled party fight along.
  select group_id into gid from public.battles where character_id = c.id and status = 'active' and group_id is not null;
  if gid is not null then
    select * into g from public.party_fights where id = gid for update;
    if g.status = 'active' and g.turn_ends_at <= now() then
      g := public.party_timeout(g);
      perform public.party_fight_save(g);
    end if;
  else
    select b.group_id into gid from public.battles b where b.character_id = c.id and b.group_id is not null
       and b.ended_at > now() - interval '2 minutes' order by b.id desc limit 1;
  end if;
  pid := public.party_of(c.id);
  return json_build_object(
    'party', case when pid is null then null else json_build_object(
      'id', pid,
      'leader_id', (select leader_id from public.parties where id = pid),
      'members', (select json_agg(json_build_object(
          'id', ch.id, 'name', ch.name, 'class', ch.class, 'subclass', ch.subclass, 'level', ch.level,
          'hp', public.current_hp(ch.id), 'max_hp', (select s.max_hp from public.char_stats(ch.id) s),
          'location', ch.location, 'action', ch.action, 'auto', ch.auto_monster is not null) order by pm.joined_at)
        from public.party_members pm join public.characters ch on ch.id = pm.character_id where pm.party_id = pid),
      'invited', coalesce((select json_agg(ch.name) from public.party_invites i
          join public.characters ch on ch.id = i.character_id
         where i.party_id = pid and i.created_at > now() - public.party_invite_ttl()), '[]'::json)) end,
    'invites', coalesce((select json_agg(json_build_object('party_id', i.party_id, 'from', ch.name,
          'size', public.party_size(i.party_id), 'created_at', i.created_at) order by i.created_at desc)
        from public.party_invites i join public.characters ch on ch.id = i.invited_by
       where i.character_id = c.id and i.created_at > now() - public.party_invite_ttl()), '[]'::json),
    'fight', case when gid is null then null else public.party_fight_json(gid, c.id) end,
    'server_time', now());
end $$;

-- Fight actions now also drive party fights.
create or replace function public.fight_action(p_action text)
returns json language plpgsql security definer set search_path = public as $$
declare c public.characters; b public.battles; amb text; gid bigint; g public.party_fights;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select group_id into gid from public.battles where character_id = c.id and status = 'active';
  if gid is not null then
    -- Lock order for party fights: the shared row first, then hero rows.
    select * into g from public.party_fights where id = gid for update;
    select * into b from public.battles where character_id = c.id and status = 'active' for update;
    if b.id is null or b.group_id is distinct from gid then raise exception 'You are not in a fight'; end if;
    if g.status = 'active' and g.turn_ends_at <= now() then
      g := public.party_timeout(g);
      select * into b from public.battles where id = b.id;
    end if;
    if g.status = 'active' and b.status = 'active' then
      g := public.party_hero_act(g, b, p_action);
      g := public.party_after_action(g);
    end if;
    perform public.party_fight_save(g);
    select * into b from public.battles where id = b.id;
    return public.battle_json(b);
  end if;

  select * into b from public.battles where character_id = c.id and status = 'active' for update;
  if b.id is null then raise exception 'You are not in a fight'; end if;
  b := public.battle_act(b, p_action);
  if b.status = 'active' then
    perform public.battle_save(b);
  else
    b := public.battle_conclude(b);
    -- A fresh kill draws attention.
    if b.status = 'won' and b.kind <> 'boss' and not b.ambush then
      amb := public.ambush_pick(c.id, c.location, b.hero_hp::numeric / b.hero_max_hp);
      if amb is not null then
        update public.characters set action = 'fight', action_zone = c.location where id = c.id;
        perform public.battle_new(c.id, amb, 'manual', now(), true);
      end if;
    end if;
  end if;
  return public.battle_json(b);
end $$;

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------

revoke execute on function
  public.res_add(jsonb, text, numeric), public.char_stats(uuid), public.m_res(public.battles, text),
  public.h_res(public.battles, text), public.battle_save(public.battles),
  public.battle_hit(public.battles, numeric, boolean, text, text),
  public.battle_use_skill(public.battles, public.skills), public.battle_act(public.battles, text),
  public.battle_monster_turn(public.battles), public.battle_monster_strike(public.battles),
  public.battle_new(uuid, text, text, timestamptz, boolean), public.pick_skill(public.battles),
  public.battle_conclude(public.battles),
  public.party_of(uuid), public.party_size(bigint), public.party_note(bigint, text, uuid), public.party_tidy(bigint),
  public.party_fight_save(public.party_fights), public.party_pull(public.battles, public.party_fights),
  public.party_push(public.party_fights, public.battles), public.party_copy_log(public.party_fights, public.battles, int),
  public.party_finish(public.party_fights, text), public.party_monster_turn(public.party_fights),
  public.party_after_action(public.party_fights), public.party_hero_act(public.party_fights, public.battles, text),
  public.party_timeout(public.party_fights), public.party_fight_json(bigint, uuid)
  from public, anon, authenticated;
revoke execute on function
  public.party_invite(text), public.party_accept(bigint), public.party_decline(bigint), public.party_leave(),
  public.party_kick(uuid), public.party_start_fight(text), public.party_state(), public.fight_action(text)
  from public, anon;
grant execute on function
  public.party_invite(text), public.party_accept(bigint), public.party_decline(bigint), public.party_leave(),
  public.party_kick(uuid), public.party_start_fight(text), public.party_state(), public.fight_action(text)
  to authenticated;
