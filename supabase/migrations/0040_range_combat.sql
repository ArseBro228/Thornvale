-- v0.5.8: range-based combat (Arsen's ask, stage 4 of the big overhaul). All numbers are guesses.
--
-- * Every solo fight has a distance in steps between you and the monster (battles.distance).
--   Normal fights start 3 steps apart, bosses 4, ambushes 0. Party fights start at 0 (unchanged).
-- * Reach: your weapon's reach (weapon_types.reach: melee 1, spears/quarterstaves 2, halberds 3,
--   wands/staves 4, bows 6) and the monster's reach (monsters.reach: 1, casters and archers 4,
--   breathing beasts 3).
-- * Attack when the monster is out of your reach = Advance: you close by your move (1 step,
--   2 with 40+ Agility, 3 with 120+; heavy armor on 4+ pieces costs a step, never below 1).
--   Fall back (new action) opens one step.
-- * On its turn a monster out of its reach comes closer by its move (1, or 2 for quick beasts)
--   instead of attacking. So bows and wands get free shots while a melee monster closes in, and
--   melee heroes must walk up to casters.
-- * Physical skills need your weapon reach; magic skills reach 5; support skills work at any range.

alter table public.monsters add column reach int not null default 1, add column move int not null default 1;
alter table public.battles
  add column distance int not null default 0,
  add column m_reach int not null default 1,
  add column m_move int not null default 1,
  add column h_move int not null default 1;

update public.monsters set reach = 4
 where name ~* '(archer|bowman|slinger|spitter|cultist|hag|witch|shaman|sprite|wisp|imp\M|mage|seer|maiden|cantor|caster|lich|sorcer|oracle|wraith|shade|priest|druid|mother|judge|eye|lamp|moth)';
update public.monsters set reach = 3
 where reach = 1 and name ~* '(drake|wyrm|dragon|serpent|basilisk|naga|eel|gull)';
update public.monsters set move = 2
 where name ~* '(wolf|hound|jackal|bat\M|wasp|moth|gull|rabbit|hare|stag|cat\M|panther|raptor|drake|eel|asp\M|scorpion|cutpurse|imp\M|sprite|wisp|fox|lynx|hawk|harpy|raven|crow|spider|rat\M|dog)';

create or replace function public.hero_reach(b public.battles) returns int
language sql immutable as $$
  select greatest(1, coalesce((b.hero -> 'gear' ->> 'reach')::int, 1))
$$;

create or replace function public.skill_in_reach(b public.battles, p_kind text) returns boolean
language sql immutable as $$
  select case when p_kind = 'support' then true
              when p_kind = 'magic' then b.distance <= 5
              else b.distance <= public.hero_reach(b) end
$$;

-- Distance, reach and moves are set when a fight starts.
create or replace function public.battle_range_init() returns trigger
language plpgsql security definer set search_path = public as $$
declare m public.monsters; agi numeric; heavy int;
begin
  select * into m from public.monsters where id = new.monster_id;
  new.m_reach := coalesce(m.reach, 1);
  new.m_move := coalesce(m.move, 1);
  agi := coalesce((new.hero ->> 'agi')::numeric, 0);
  heavy := coalesce((new.hero -> 'gear' -> 'armor' ->> 'heavy')::int, 0);
  new.h_move := greatest(1, 1 + (agi >= 40)::int + (agi >= 120)::int - (heavy >= 4)::int);
  new.distance := case when new.group_id is not null or new.ambush then 0
                       when new.kind = 'boss' then 4 else 3 end;
  return new;
end $$;
create trigger battle_range_init before insert on public.battles
  for each row execute function public.battle_range_init();

-- The monster closes in when it cannot reach you.
create or replace function public.battle_monster_advance(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare step int;
begin
  if b.stunned then
    b.stunned := false;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s is stunned and cannot move.', public.mthe(b)));
    return b;
  end if;
  step := least(b.m_move, b.distance - b.m_reach);
  b.distance := greatest(0, b.distance - greatest(1, step));
  b.log := b.log || public.log_entry(b.turn, 'monster',
    case when b.distance <= b.m_reach then format('%s closes in. It can reach you now.', public.mthe(b))
         else format('%s comes closer (%s %s away).', public.mthe(b), b.distance, case when b.distance = 1 then 'step' else 'steps' end) end);
  return b;
end $$;

-- ---------------------------------------------------------------------------
-- Patches
-- ---------------------------------------------------------------------------
create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.battle_save_core(public.battles)'::regprocedure,
  $a$pets = coalesce(b.pets, '[]'::jsonb)$a$, $b$pets = coalesce(b.pets, '[]'::jsonb), distance = b.distance$b$);

select pg_temp.patch('public.battle_monster_turn(public.battles)'::regprocedure,
  $a$  b := public.battle_monster_strike(b);$a$,
  $b$  if b.group_id is null and b.distance > b.m_reach then
    b := public.battle_monster_advance(b);
  else
    b := public.battle_monster_strike(b);
  end if;$b$);

-- Attack out of reach = Advance. Fall back opens a step. Skills need range.
select pg_temp.patch('public.battle_act_core(public.battles, text)'::regprocedure,
  $a$  elsif act = 'attack' then$a$,
  $b$  elsif (act = 'attack' or act = 'advance') and b.group_id is null and b.distance > public.hero_reach(b) then
    b.distance := greatest(1, b.distance - b.h_move);
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero',
      case when b.distance <= public.hero_reach(b) then format('You close in on %s.', public.mthe(b))
           else format('You advance (%s %s to go).', b.distance - public.hero_reach(b),
                       case when b.distance - public.hero_reach(b) = 1 then 'step' else 'steps' end) end);
  elsif act = 'advance' then
    raise exception 'You are already in reach';
  elsif act = 'retreat' then
    if b.group_id is not null then raise exception 'Your party holds the line together'; end if;
    b.distance := least(8, b.distance + 1);
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero', format('You fall back (%s %s apart).', b.distance,
                                       case when b.distance = 1 then 'step' else 'steps' end));
  elsif act = 'attack' then$b$);
select pg_temp.patch('public.battle_act_core(public.battles, text)'::regprocedure,
  $a$if sk.id is null then raise exception 'That skill is not equipped'; end if;$a$,
  $b$if sk.id is null then raise exception 'That skill is not equipped'; end if;
    if b.group_id is null and not public.skill_in_reach(b, sk.kind) then
      raise exception '% is out of reach. Advance first', sk.name;
    end if;$b$);

-- Auto-combat only picks skills that can reach (else it attacks, which advances).
select pg_temp.patch('public.pick_skill(public.battles)'::regprocedure,
  $a$where coalesce((b.skill_cds ->> s.id)::int, 0) = 0$a$,
  $b$where coalesce((b.skill_cds ->> s.id)::int, 0) = 0
     and (b.group_id is not null or public.skill_in_reach(b, s.kind))$b$);

revoke execute on function public.battle_range_init(), public.battle_monster_advance(public.battles) from public, anon, authenticated;
