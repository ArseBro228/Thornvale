-- v0.8.1: hireable companions at taverns.
--
-- Every city can have a tavern: Hearthmoor has The Thorn & Tankard, and a guild can build one in
-- its own city (City works). At a tavern you hire companions: sellswords, archers, mages, healers
-- and shield-bearers. A hired companion fights beside you as its own unit, like the Ranger's wolf:
-- its own HP bar, it strikes every turn after you, and the monster sometimes attacks it instead of
-- you. A companion that falls sits out the rest of that fight and is back for the next one.
--
-- * Roster: up to 3 hired companions; 1 of them fights with you (2 from hero level 25).
-- * A companion is hired at your level. Its strength is a share of yours (HP, attack and armor
--   from your stats), times its level factor min(1, (its level + 5) / (your level + 5)), so a
--   companion falls behind as you level. Train it at any tavern to bring it up to your level.
-- * Roles: fighters, archers, mages (a damage type of their own), healers (heal you a little
--   every turn) and guardians (the monster goes for them first when it turns on your companions).
-- * Hire cost = base + per-level x your level; training = per-level x levels gained. No upkeep.
-- * Companions fight in manual, auto, offline and party fights. Not in PvP (yet).
-- All numbers are guesses to tune.

-- ---------------------------------------------------------------------------
-- Data
-- ---------------------------------------------------------------------------

create table if not exists public.mercenaries (
  id          text primary key,
  name        text not null,
  icon        text not null,
  role        text not null check (role in ('fighter', 'archer', 'mage', 'healer', 'guardian')),
  dmg_type    text not null default 'physical',
  verb        text not null,
  hp_share    numeric not null,
  atk_share   numeric not null,
  def_share   numeric not null,
  heal_pct    numeric not null default 0,   -- share of your max HP healed each turn while it stands
  taunt       boolean not null default false,
  min_level   int not null,
  base_cost   int not null,
  level_cost  int not null,
  blurb       text not null,
  sort        int not null
);
alter table public.mercenaries enable row level security;
drop policy if exists "content is public" on public.mercenaries;
create policy "content is public" on public.mercenaries for select using (true);
grant select on public.mercenaries to anon, authenticated;

insert into public.mercenaries (id, name, icon, role, dmg_type, verb, hp_share, atk_share, def_share, heal_pct, taunt, min_level, base_cost, level_cost, blurb, sort) values
  ('sellsword',   'Sellsword',          '⚔', 'fighter',  'physical',  'cuts',     0.55, 0.35, 0.60, 0,    false,  1,  120,  40, 'A cheap blade with a cheaper past. Steady, sturdy, never asks questions.', 1),
  ('hedge_archer','Hedge Archer',       '🏹', 'archer',   'physical',  'shoots',   0.35, 0.45, 0.30, 0,    false,  3,  200,  60, 'Poached the lord''s deer for years. Now poaches for you.', 2),
  ('shieldmaiden','Shieldmaiden',       '🛡', 'guardian', 'physical',  'bashes',   0.90, 0.18, 1.00, 0,    true,   6,  300,  80, 'Plants her shield and dares the beast to try. It usually does.', 3),
  ('ember_adept', 'Ember Adept',        '🔥', 'mage',     'fire',      'scorches', 0.30, 0.50, 0.20, 0,    false,  8,  400, 100, 'Thrown out of the Arcanists for setting the library alight. Twice.', 4),
  ('hedge_witch', 'Hedge Witch',        '🌿', 'healer',   'poison',    'hexes',    0.40, 0.12, 0.30, 0.04, false, 10,  600, 120, 'Mends your cuts between fights and during them. Charges extra for the smell.', 5),
  ('frost_seer',  'Frost Seer',         '❄', 'mage',     'frost',     'freezes',  0.35, 0.55, 0.25, 0,    false, 15,  900, 160, 'From the ice lands. Speaks little, and every word is cold.', 6),
  ('veteran_knight','Veteran Knight',   '♞', 'guardian', 'physical',  'strikes',  1.00, 0.35, 1.10, 0,    true,  20, 1500, 250, 'Rode with the old Watch before the thorns. Still keeps his oath, for a fee.', 7),
  ('shadowblade', 'Shadowblade',        '🗡', 'fighter',  'shadow',    'stabs',    0.40, 0.70, 0.35, 0,    false, 25, 2500, 350, 'You never see her come or go. The monster doesn''t either.', 8),
  ('storm_caller','Storm Caller',       '⚡', 'mage',     'lightning', 'blasts',   0.40, 0.75, 0.30, 0,    false, 30, 4000, 500, 'Learned the sky''s language on the peaks and never shuts up about it.', 9),
  ('thorn_exile', 'Thornwarden Exile',  '🌹', 'guardian', 'physical',  'rends',    1.00, 0.55, 1.00, 0.02, true,  35, 6000, 700, 'Once served the Thornfather. Now hunts what he left behind.', 10)
on conflict (id) do update set name = excluded.name, icon = excluded.icon, role = excluded.role, dmg_type = excluded.dmg_type,
  verb = excluded.verb, hp_share = excluded.hp_share, atk_share = excluded.atk_share, def_share = excluded.def_share,
  heal_pct = excluded.heal_pct, taunt = excluded.taunt, min_level = excluded.min_level, base_cost = excluded.base_cost,
  level_cost = excluded.level_cost, blurb = excluded.blurb, sort = excluded.sort;

create table if not exists public.character_companions (
  id           bigint generated always as identity primary key,
  character_id uuid not null references public.characters(id) on delete cascade,
  merc_id      text not null references public.mercenaries(id),
  name         text not null,
  level        int not null check (level >= 1),
  active       boolean not null default false,
  wins         int not null default 0,
  hired_at     timestamptz not null default now()
);
create index if not exists character_companions_char on public.character_companions (character_id);
alter table public.character_companions enable row level security;
drop policy if exists "own companions" on public.character_companions;
create policy "own companions" on public.character_companions for select
  using (character_id in (select id from public.characters where user_id = auth.uid()));
grant select on public.character_companions to authenticated;

-- ---------------------------------------------------------------------------
-- Taverns
-- ---------------------------------------------------------------------------

alter table public.city_spots drop constraint if exists city_spots_kind_check;
alter table public.city_spots add constraint city_spots_kind_check check (kind in
  ('gate','quests','apothecary','smith','auction','trainer','guild','stable','shop','craft','tavern'));

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
values ('hm_tavern', 'hearthmoor', 'The Thorn & Tankard', 'tavern', 'marda', 'town', 6, 10,
        'Ale, stew and swords for hire. Marda knows who is looking for work.', 20)
on conflict (id) do nothing;

insert into public.city_facilities (id, name, kind, npc, area, x, y, blurb, leader, cost, res, inv_pop, inv_stab, sort) values
  ('tavern', 'Tavern', 'tavern', 'marda', 'town', 64, 82, 'Ale, stew and companions for hire.',
     false, 4000, '{"plank_1": 40}', null, null, 23)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Numbers
-- ---------------------------------------------------------------------------

create or replace function public.companion_roster_max() returns int language sql immutable as $$ select 3 $$;
create or replace function public.companion_active_max(p_level int) returns int language sql immutable as $$
  select case when p_level >= 25 then 2 else 1 end
$$;
create or replace function public.companion_hire_cost(m public.mercenaries, p_level int) returns bigint
language sql immutable as $$ select (m.base_cost + m.level_cost::bigint * greatest(1, p_level))::bigint $$;
create or replace function public.companion_train_cost(m public.mercenaries, p_from int, p_to int) returns bigint
language sql immutable as $$ select (m.level_cost::bigint * greatest(0, p_to - p_from))::bigint $$;

-- "Your Young Wolf" for your own creatures, "Bran the Sellsword" for a hired companion.
create or replace function public.pet_label(p jsonb, p_cap boolean default true) returns text
language sql immutable as $$
  select case when coalesce((p ->> 'hired')::boolean, false) then p ->> 'name'
              when p_cap then 'Your ' || (p ->> 'name') else 'your ' || (p ->> 'name') end
$$;

-- Companions of a hero as battle pets, from the battle's hero snapshot.
create or replace function public.hired_pets(cid uuid, h jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare lvl int; mhp numeric; atk numeric; df numeric; out jsonb := '[]'::jsonb; r record; lf numeric; hp int;
begin
  select level into lvl from public.characters where id = cid;
  if lvl is null then return out; end if;
  mhp := greatest(1, coalesce((h ->> 'max_hp')::numeric, 1));
  atk := greatest(1, coalesce((h ->> 'atk')::numeric, 1));
  df := greatest(0, coalesce((h ->> 'def')::numeric, 0));
  for r in select cc.id, cc.name, cc.level, m.* from public.character_companions cc
             join public.mercenaries m on m.id = cc.merc_id
            where cc.character_id = cid and cc.active order by cc.id loop
    lf := least(1, (r.level + 5)::numeric / (lvl + 5));
    hp := greatest(1, least(1000000000, round(mhp * r.hp_share * lf)))::int;
    out := out || jsonb_build_array(jsonb_build_object(
      'id', 'hired_' || r.id, 'name', r.name, 'icon', r.icon, 'verb', r.verb, 'kind', 'companion', 'hired', true,
      'role', r.role, 'hp', hp, 'max_hp', hp, 'power', round(r.atk_share * lf, 3),
      'atk', least(1e9, round(atk * r.atk_share * lf)), 'def', least(100000, round(df * r.def_share * lf))::int,
      'dtype', r.dmg_type, 'heal', r.heal_pct, 'taunt', r.taunt));
  end loop;
  return out;
end $$;
revoke execute on function public.hired_pets(uuid, jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Combat
-- ---------------------------------------------------------------------------

create or replace function public.battle_pets_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.pets is null or new.pets = '[]'::jsonb then
    new.pets := public.hero_pets(new.hero) || public.hired_pets(new.character_id, new.hero);
  end if;
  return new;
end $$;

-- First living companion (or, with no id, the one the monster goes for: guardians first, else a
-- random one). Now volatile because of the random pick.
create or replace function public.pet_alive(b public.battles, p_id text default null) returns int
language sql volatile as $$
  select (e.i - 1)::int from jsonb_array_elements(coalesce(b.pets, '[]'::jsonb)) with ordinality e(p, i)
   where e.p ? 'hp' and jsonb_typeof(e.p -> 'hp') = 'number' and (e.p ->> 'hp')::numeric > 0
     and (p_id is null or e.p ->> 'id' = p_id)
   order by case when p_id is null then (case when (e.p ->> 'taunt')::boolean then 0 else 1 end) else 0 end,
            case when p_id is null then random() else e.i end
   limit 1
$$;

-- Same as 0019 except: a pet with its own 'atk' hits with that (hired companions), and a pet with
-- 'heal' mends the hero each turn while it stands.
create or replace function public.battle_pets_act(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare p jsonb; kept jsonb := '[]'::jsonb; gone text[] := '{}'; nm text; dmg int; r numeric; dt text; n int;
        base numeric; heal int;
begin
  n := jsonb_array_length(coalesce(b.pets, '[]'::jsonb));
  for i in 0 .. n - 1 loop
    p := b.pets -> i;
    if b.status = 'active' and (coalesce((p ->> 'power')::numeric, 0) > 0 or coalesce((p ->> 'atk')::numeric, 0) > 0)
       and (jsonb_typeof(p -> 'hp') is distinct from 'number' or (p ->> 'hp')::numeric > 0) then
      dt := coalesce(p ->> 'dtype', 'physical');
      r := public.m_res(b, dt);
      base := coalesce((p ->> 'atk')::numeric, public.hn(b, 'atk') * (p ->> 'power')::numeric);
      dmg := greatest(1, round(least(1e9, base * (0.85 + random() * 0.3) * (1 - r))))::int;
      b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + least(dmg, b.monster_hp))::int;
      b.monster_hp := greatest(0, b.monster_hp - dmg);
      b.log := b.log || public.log_entry(b.turn, 'pet', format('%s %s it for %s%s%s.',
        public.pet_label(p), coalesce(p ->> 'verb', 'strikes'), dmg, public.dmg_word(dt), public.res_note(r)));
      if b.monster_hp <= 0 then
        b.status := 'won';
        b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
      end if;
      if b.status = 'active' and coalesce((p ->> 'heal')::numeric, 0) > 0 and b.hero_hp > 0 and b.hero_hp < b.hero_max_hp then
        heal := least(b.hero_max_hp - b.hero_hp, greatest(1, round(b.hero_max_hp * (p ->> 'heal')::numeric))::int);
        b.hero_hp := b.hero_hp + heal;
        b.log := b.log || public.log_entry(b.turn, 'pet', format('%s mends you (+%s HP).', public.pet_label(p), heal));
      end if;
    end if;
    if p ? 'turns' then
      p := jsonb_set(p, '{turns}', to_jsonb((p ->> 'turns')::int - 1));
      if (p ->> 'turns')::int <= 0 then
        gone := gone || (p ->> 'name');
        continue;
      end if;
    end if;
    kept := kept || jsonb_build_array(p);
  end loop;
  b.pets := kept;
  if b.status = 'active' then
    foreach nm in array gone loop
      b.log := b.log || public.log_entry(b.turn, 'pet', format('Your %s fade away.', nm));
    end loop;
  end if;
  return b;
end $$;

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;
select pg_temp.patch('public.battle_monster_strike(public.battles)',
  $a$format('%s turns on your %s and hits it for %s%s.',
      public.mthe(b), p ->> 'name',$a$,
  $b$format('%s turns on %s and hits it for %s%s.',
      public.mthe(b), public.pet_label(p, false),$b$);
select pg_temp.patch('public.battle_monster_strike(public.battles)',
  $a$format('Your %s falls. It will be back for the next fight.', p ->> 'name')$a$,
  $b$format('%s falls. %s', public.pet_label(p), case when coalesce((p ->> 'hired')::boolean, false)
      then 'They will be back on their feet for the next fight.' else 'It will be back for the next fight.' end)$b$);

-- Companions who stood to the end of a won fight count a win.
create or replace function public.companion_wins_on_end() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'won' and old.status is distinct from 'won' then
    update public.character_companions cc set wins = wins + 1
     where cc.character_id = new.character_id and cc.active
       and exists (select 1 from jsonb_array_elements(coalesce(new.pets, '[]'::jsonb)) p
                    where p ->> 'id' = 'hired_' || cc.id and coalesce((p ->> 'hp')::numeric, 0) > 0);
  end if;
  return new;
end $$;
drop trigger if exists companion_wins_on_end on public.battles;
create trigger companion_wins_on_end after update of status on public.battles
  for each row execute function public.companion_wins_on_end();

-- ---------------------------------------------------------------------------
-- RPCs
-- ---------------------------------------------------------------------------

create or replace function public.companion_names() returns text[] language sql immutable as $$
  select array['Bran','Edda','Tobin','Ysolde','Garrick','Mirela','Osric','Nell','Corwin','Hilde','Jory','Brisa',
               'Aldous','Wenna','Rook','Sabine','Fenn','Liesl','Doran','Isolde','Pell','Marit','Quill','Tamsin']
$$;

-- Mercenaries for hire, your roster and limits. Readable anywhere.
create or replace function public.tavern_state() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then raise exception 'No hero'; end if;
  return jsonb_build_object(
    'roster_max', public.companion_roster_max(),
    'active_max', public.companion_active_max(c.level),
    'mercs', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'name', m.name, 'icon', m.icon, 'role', m.role,
        'dmg_type', m.dmg_type, 'hp_share', m.hp_share, 'atk_share', m.atk_share, 'def_share', m.def_share,
        'heal_pct', m.heal_pct, 'taunt', m.taunt, 'min_level', m.min_level, 'blurb', m.blurb,
        'cost', public.companion_hire_cost(m, c.level)) order by m.sort) from public.mercenaries m), '[]'),
    'mine', coalesce((select jsonb_agg(jsonb_build_object('id', cc.id, 'merc_id', cc.merc_id, 'name', cc.name,
        'level', cc.level, 'active', cc.active, 'wins', cc.wins, 'icon', m.icon, 'role', m.role, 'title', m.name,
        'dmg_type', m.dmg_type, 'factor', round(least(1, (cc.level + 5)::numeric / (c.level + 5)), 3),
        'hp_share', m.hp_share, 'atk_share', m.atk_share, 'def_share', m.def_share, 'heal_pct', m.heal_pct, 'taunt', m.taunt,
        'train_cost', public.companion_train_cost(m, cc.level, c.level)) order by cc.id)
      from public.character_companions cc join public.mercenaries m on m.id = cc.merc_id where cc.character_id = c.id), '[]')
  );
end $$;

create or replace function public.tavern_hire(p_merc text) returns text
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.city_require('tavern'); m public.mercenaries; cost bigint; nm text; act boolean;
begin
  select * into m from public.mercenaries where id = p_merc;
  if m.id is null then raise exception 'No one by that trade here'; end if;
  if c.level < m.min_level then raise exception 'A % only follows heroes of level % or more', lower(m.name), m.min_level; end if;
  if (select count(*) from public.character_companions where character_id = c.id) >= public.companion_roster_max() then
    raise exception 'You already have % companions. Dismiss one first', public.companion_roster_max();
  end if;
  cost := public.companion_hire_cost(m, c.level);
  if c.gold < cost then raise exception 'Hiring a % costs % gold', lower(m.name), cost; end if;
  update public.characters set gold = gold - cost where id = c.id;
  nm := (public.companion_names())[1 + floor(random() * array_length(public.companion_names(), 1))::int];
  act := (select count(*) from public.character_companions where character_id = c.id and active) < public.companion_active_max(c.level);
  insert into public.character_companions (character_id, merc_id, name, level, active)
    values (c.id, m.id, nm || ' the ' || m.name, c.level, act);
  perform public.write_log(c.id, 'info', format('You hired %s the %s for %s gold.%s', nm, m.name, cost,
    case when act then ' They will fight at your side.' else ' They wait at the tavern until you call them.' end));
  return nm || ' the ' || m.name;
end $$;

create or replace function public.companion_train(p_id bigint) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.city_require('tavern'); cc public.character_companions; m public.mercenaries; cost bigint;
begin
  select * into cc from public.character_companions where id = p_id and character_id = c.id for update;
  if cc.id is null then raise exception 'Not your companion'; end if;
  if cc.level >= c.level then raise exception '% is already as strong as you', cc.name; end if;
  select * into m from public.mercenaries where id = cc.merc_id;
  cost := public.companion_train_cost(m, cc.level, c.level);
  if c.gold < cost then raise exception 'Training % costs % gold', cc.name, cost; end if;
  update public.characters set gold = gold - cost where id = c.id;
  update public.character_companions set level = c.level where id = cc.id;
  perform public.write_log(c.id, 'info', format('%s trained up to level %s for %s gold.', cc.name, c.level, cost));
  return c.level;
end $$;

-- Call a companion to your side or send them back to the tavern. Works anywhere, not mid-fight.
create or replace function public.companion_set_active(p_id bigint, p_active boolean) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); cc public.character_companions;
begin
  if c.id is null then raise exception 'No hero'; end if;
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then
    raise exception 'Not in the middle of a fight';
  end if;
  select * into cc from public.character_companions where id = p_id and character_id = c.id for update;
  if cc.id is null then raise exception 'Not your companion'; end if;
  if p_active and not cc.active and (select count(*) from public.character_companions where character_id = c.id and active)
       >= public.companion_active_max(c.level) then
    raise exception 'Only % companion% can fight beside you%. Send one back first', public.companion_active_max(c.level),
      case when public.companion_active_max(c.level) = 1 then '' else 's' end,
      case when c.level < 25 then ' (2 from level 25)' else '' end;
  end if;
  update public.character_companions set active = p_active where id = cc.id;
end $$;

create or replace function public.companion_dismiss(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); cc public.character_companions;
begin
  if c.id is null then raise exception 'No hero'; end if;
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then
    raise exception 'Not in the middle of a fight';
  end if;
  select * into cc from public.character_companions where id = p_id and character_id = c.id;
  if cc.id is null then raise exception 'Not your companion'; end if;
  delete from public.character_companions where id = cc.id;
  perform public.write_log(c.id, 'info', format('You parted ways with %s.', cc.name));
end $$;

revoke execute on function public.companion_roster_max(), public.companion_active_max(int),
  public.companion_hire_cost(public.mercenaries, int), public.companion_train_cost(public.mercenaries, int, int),
  public.companion_wins_on_end(), public.battle_pets_act(public.battles), public.pet_alive(public.battles, text)
  from public, anon, authenticated;
revoke execute on function public.tavern_state(), public.tavern_hire(text), public.companion_train(bigint),
  public.companion_set_active(bigint, boolean), public.companion_dismiss(bigint) from public, anon;
grant execute on function public.tavern_state(), public.tavern_hire(text), public.companion_train(bigint),
  public.companion_set_active(bigint, boolean), public.companion_dismiss(bigint) to authenticated;

select public.system_chat('Taverns are open: hire sellswords, archers, mages, healers and shield-bearers at The Thorn & Tankard in Hearthmoor. They fight at your side. Guilds can build a tavern in their own city.');
