-- v0.16.7: Group Auto-Battle (Arsen's ask, 2026-12-11). Safe to run twice.
-- All numbers are guesses to tune.
--
-- A party leader starts a run against a regular monster. Every party member standing there and
-- free joins (unless they switched "join" off). From then on the group fights that monster again
-- and again with the REAL party fight rules (shared monster, +75% HP per extra hero, a second
-- strike from 3 heroes, full XP each, 75% gold each, own loot roll each), with every hero played
-- by their own group strategy:
--   * role 'damage'  : hits as hard as it can (the usual Auto-Battle skill choice)
--   * role 'support' : when anyone is under "heal allies below" casts a party heal, then a party
--                      shield; keeps party blessings up; otherwise fights
--   * role 'tank'    : defends on the monster's heavy turns and whenever an ally is under
--                      "protect allies below" (a defending hero draws the strikes), otherwise fights
--   * every role     : own bandage threshold, own mana potion switch
-- Between fights the group rests until EVERYONE is back at the leader's "rest until" percentage,
-- and walks at the pace of its slowest member.
-- The run goes on with everyone offline (pg_cron, every minute) until: the leader stops it, fewer
-- than two members are left, the group is beaten (unless "keep going"), or nobody of the group
-- has opened the game for offline_cap() (12 h).
-- Each member gets their own Auto-Battle summary (auto_sessions), so drops and rewards show as usual.

-- ---------------------------------------------------------------------------------------------
-- 1. Tables and columns
-- ---------------------------------------------------------------------------------------------
alter table public.characters add column if not exists group_style jsonb not null default '{}'::jsonb;
alter table public.characters add column if not exists group_auto bigint;
alter table public.auto_sessions add column if not exists group_run bigint;

create table if not exists public.party_autos (
  id bigint generated always as identity primary key,
  party_id bigint not null,
  leader_id uuid not null references public.characters(id) on delete cascade,
  monster_id text not null references public.monsters(id),
  monster_name text not null,
  zone_id text not null references public.zones(id),
  status text not null default 'active' check (status in ('active', 'ended')),
  end_reason text,
  keep_going boolean not null default false,
  rest_at int not null default 60,
  next_at timestamptz not null default now(),
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  fights int not null default 0,
  won int not null default 0,
  lost int not null default 0,
  last_fight bigint
);
create index if not exists party_autos_active on public.party_autos (next_at) where status = 'active';
create index if not exists party_autos_party on public.party_autos (party_id, id desc);
create index if not exists characters_group_auto on public.characters (group_auto) where group_auto is not null;
alter table public.party_autos enable row level security;   -- no policies: read through the RPCs only

alter table public.characters drop constraint if exists characters_action_check;
alter table public.characters add constraint characters_action_check
  check (action = any (array['hunt', 'fight', 'travel', 'walk', 'gather', 'pvp', 'craft', 'group']));

create or replace function public.busy_why(c public.characters) returns text
language sql immutable set search_path = public as $$
  select case c.action
    when 'fight' then 'You are in a fight. Finish it first'
    when 'pvp' then 'You are in the ring. Finish the fight first'
    when 'travel' then 'You are on the road. You can do that when you arrive'
    when 'walk' then 'You are walking across town. You can do that in a moment'
    when 'gather' then 'You are gathering. Stop gathering first'
    when 'craft' then 'You are working at the bench. Wait for it or stop the work first'
    when 'hunt' then 'You are on Auto-Battle. Stop it first'
    when 'group' then 'You are on Group Auto-Battle. Leave it first'
    else 'You are busy' end
$$;

-- ---------------------------------------------------------------------------------------------
-- 2. Strategy
-- ---------------------------------------------------------------------------------------------
create or replace function public.default_group_style() returns jsonb language sql immutable as $$
  select '{"role": "damage", "heal_ally_below": 60, "guard_ally_below": 40, "bandage_below": 40, "potions": true, "join": true}'::jsonb
$$;

create or replace function public.group_style(cid uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select public.default_group_style() || coalesce((select group_style from public.characters where id = cid), '{}'::jsonb)
$$;

create or replace function public.set_group_style(p_style jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters; s jsonb; k text;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  s := public.group_style(c.id);
  if p_style ? 'role' then
    if not (p_style ->> 'role' in ('damage', 'support', 'tank')) then raise exception 'Unknown role'; end if;
    s := s || jsonb_build_object('role', p_style ->> 'role');
  end if;
  foreach k in array array['heal_ally_below', 'guard_ally_below', 'bandage_below'] loop
    if p_style ? k then
      s := s || jsonb_build_object(k, greatest(0, least(100, (p_style ->> k)::int)));
    end if;
  end loop;
  foreach k in array array['potions', 'join'] loop
    if p_style ? k then s := s || jsonb_build_object(k, (p_style ->> k)::boolean); end if;
  end loop;
  update public.characters set group_style = s where id = c.id;
  return s;
end $$;

-- What this hero does with one action of a group fight.
create or replace function public.party_auto_pick(b public.battles, g public.party_fights, s jsonb) returns text
language plpgsql stable security definer set search_path = public as $$
declare
  role text := coalesce(s ->> 'role', 'damage');
  me numeric := b.hero_hp * 100.0 / greatest(1, b.hero_max_hp);
  ally numeric; low numeric; bare boolean; sealed boolean; sid text;
begin
  if public.hs_n(b, 'daze') > 0 then return 'guard'; end if;
  sealed := public.hs_n(b, 'silence') > 0;
  select min(a.hero_hp * 100.0 / greatest(1, a.hero_max_hp)), bool_or(a.shield = 0)
    into ally, bare
    from public.battles a where a.group_id = g.id and a.status = 'active' and a.id <> b.id;
  low := least(me, coalesce(ally, 100));

  if (s ->> 'bandage_below')::int > 0 and me < (s ->> 'bandage_below')::int and b.bandages > 0 then
    return 'bandage';
  end if;
  if coalesce((s ->> 'potions')::boolean, true) and b.potions > 0 and b.max_mana > 0
     and b.mana * 100.0 / b.max_mana < 30 then
    return 'potion';
  end if;

  if role = 'support' and not sealed then
    -- 1. someone is hurt: the strongest party heal that is ready
    if low < (s ->> 'heal_ally_below')::int then
      select k.id into sid from public.battle_skills(b) k
       where k.party and k.heal_pct > 0 and coalesce((b.skill_cds ->> k.id)::int, 0) = 0 and k.mana <= b.mana
       order by k.heal_pct desc limit 1;
      if sid is not null then return 'skill:' || sid; end if;
      -- 2. no heal ready: a party shield over the one who is hurt
      select k.id into sid from public.battle_skills(b) k
       where k.party and k.shield_pct > 0 and coalesce((b.skill_cds ->> k.id)::int, 0) = 0 and k.mana <= b.mana
       order by k.shield_pct desc limit 1;
      if sid is not null and (coalesce(bare, false) or b.shield = 0) then return 'skill:' || sid; end if;
    end if;
    -- 3. a heavy strike is coming: shield the party first
    if public.m_heavy_now(b) and coalesce(bare, false) then
      select k.id into sid from public.battle_skills(b) k
       where k.party and k.shield_pct > 0 and coalesce((b.skill_cds ->> k.id)::int, 0) = 0 and k.mana <= b.mana
       order by k.shield_pct desc limit 1;
      if sid is not null then return 'skill:' || sid; end if;
    end if;
    -- 4. blessings that reach the party, whenever they are ready
    select k.id into sid from public.battle_skills(b) k
     where k.party and k.buff_k is not null and k.heal_pct = 0 and k.shield_pct = 0 and k.mult = 0
       and coalesce((b.skill_cds ->> k.id)::int, 0) = 0 and k.mana <= b.mana
       and not exists (select 1 from jsonb_array_elements(coalesce(b.hero -> 'buffs', '[]'::jsonb)) e
                        where e ->> 'k' = k.buff_k)
     order by k.min_level desc limit 1;
    if sid is not null then return 'skill:' || sid; end if;
  end if;

  if role = 'tank' then
    if public.m_heavy_now(b) or coalesce(ally, 100) < (s ->> 'guard_ally_below')::int then
      if not sealed then
        select k.id into sid from public.battle_skills(b) k
         where k.guard and coalesce((b.skill_cds ->> k.id)::int, 0) = 0 and k.mana <= b.mana
         order by k.shield_pct desc, k.min_level desc limit 1;
        if sid is not null then return 'skill:' || sid; end if;
      end if;
      if not b.guarding then return 'guard'; end if;
    end if;
  end if;

  if not sealed then
    sid := public.pick_skill(b);
    if sid is not null then return 'skill:' || sid; end if;
  end if;
  return 'attack';
end $$;

-- ---------------------------------------------------------------------------------------------
-- 2b. Party fights end in ONE save (fix, also for hand-played party fights)
-- ---------------------------------------------------------------------------------------------
-- Until now a party fight wrote "won" on a hero's fight first and worked out XP, gold and the drop
-- after. Everything that watches a fight end (auto-dismantle rules, the Auto-Battle summary) saw a
-- win with no rewards. Now the end and its rewards are saved together, as in a solo fight.
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn); n int;
begin
  if position(b in src) > 0 then return; end if;          -- already patched
  n := (length(src) - length(replace(src, a, ''))) / length(a);
  if n <> 1 then raise exception 'patch: % contains the anchor % times: %', fn, n, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.party_finish(public.party_fights, text)'::regprocedure,
'    b.log := g.log;
    perform public.battle_save(b);
    perform public.battle_conclude(b);',
'    b.log := g.log;
    b := public.battle_conclude(b);   /* v0167: one save */');

select pg_temp.patch('public.party_hero_act(public.party_fights, public.battles, text)'::regprocedure,
'  perform public.battle_save(b);
  if b.status = ''won'' then
    return public.party_finish(g, ''won'');',
'  if b.status = ''won'' then   /* v0167: the win is written by party_finish, with its rewards */
    b.status := ''active''; perform public.battle_save(b);
    return public.party_finish(g, ''won'');
  end if;
  perform public.battle_save(b);
  if false then
    return g;');

select pg_temp.patch('public.party_monster_turn(public.party_fights)'::regprocedure,
'    g := public.party_push(g, b);
    perform public.battle_save(b);
    if b.status = ''won'' then',
'    g := public.party_push(g, b);
    if b.status = ''won'' then   /* v0167 pets */
      b.status := ''active''; perform public.battle_save(b);
      return public.party_finish(g, ''won'');
    end if;
    perform public.battle_save(b);
    if false then');

select pg_temp.patch('public.party_monster_turn(public.party_fights)'::regprocedure,
'weak := 0; end if;
    perform public.battle_save(b);
    if b.status = ''won'' then
      return public.party_finish(g, ''won'');',
'weak := 0; end if;
    if b.status = ''won'' then   /* v0167 strike */
      b.status := ''active''; perform public.battle_save(b);
      return public.party_finish(g, ''won'');
    elsif b.status = ''lost'' then
      perform public.battle_conclude(b); continue;
    end if;
    perform public.battle_save(b);
    if false then
      return g;');

select pg_temp.patch('public.party_monster_turn(public.party_fights)'::regprocedure,
'    perform public.battle_save(b);
    if b.status = ''lost'' then perform public.battle_conclude(b); end if;',
'    if b.status = ''lost'' then perform public.battle_conclude(b); else perform public.battle_save(b); end if;   /* v0167 */');

-- ---------------------------------------------------------------------------------------------
-- 3. The run
-- ---------------------------------------------------------------------------------------------
-- When the next fight starts: everyone rested to rest_at%, then the walk of the slowest member.
create or replace function public.party_auto_schedule(r public.party_autos, t0 timestamptz) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare m record; st record; z public.zones; hp int; need int; rest numeric := 0; walk numeric := 3; ends timestamptz;
begin
  select * into z from public.zones where id = r.zone_id;
  for m in select id from public.characters where group_auto = r.id loop
    select * into st from public.char_stats(m.id);
    hp := public.hp_at(m.id, t0);
    need := greatest(1, ceil(st.max_hp * r.rest_at / 100.0));
    if hp < need then rest := greatest(rest, ceil((need - hp) * 120.0 / st.max_hp)); end if;
    walk := greatest(walk, z.hunt_seconds * (1 - least(0.40, public.perk_bonus(m.id, 'hunt_speed'))));
  end loop;
  ends := t0 + make_interval(secs => rest + walk);
  update public.party_autos set next_at = ends where id = r.id;
  update public.characters
     set action = 'group', action_zone = r.zone_id, action_started_at = t0, action_ends_at = ends
   where group_auto = r.id;
  return ends;
end $$;

-- One hero out of the run (the run itself is not touched).
create or replace function public.party_auto_release(cid uuid, rid bigint, why text) returns void
language plpgsql security definer set search_path = public as $$
declare a public.auto_sessions;
begin
  update public.characters
     set group_auto = null,
         action = case when action = 'group' then null else action end,
         action_zone = case when action = 'group' then null else action_zone end,
         action_ends_at = case when action = 'group' then null else action_ends_at end,
         action_started_at = case when action = 'group' then null else action_started_at end
   where id = cid and group_auto = rid;
  if not found then return; end if;
  update public.auto_sessions set ended_at = now(), end_reason = why
   where character_id = cid and group_run = rid and ended_at is null
   returning * into a;
  if a.id is not null then
    perform public.write_log(cid, case when why = 'defeat' then 'loss' else 'info' end,
      format('Group Auto-Battle is over (%s): %s %s, %s won. +%s XP, +%s gold for you.',
        case why when 'defeat' then 'the group was beaten' when 'stopped' then 'stopped by the leader'
                 when 'left' then 'you left' when 'alone' then 'too few members left'
                 when 'offline' then 'nobody came back for too long' else why end,
        a.fights, case when a.fights = 1 then 'fight' else 'fights' end, a.won, a.xp, a.gold));
  end if;
end $$;

create or replace function public.party_auto_end(rid bigint, why text) returns void
language plpgsql security definer set search_path = public as $$
declare m record;
begin
  update public.party_autos set status = 'ended', ended_at = now(), end_reason = why
   where id = rid and status = 'active';
  if not found then return; end if;
  for m in select id from public.characters where group_auto = rid loop
    perform public.party_auto_release(m.id, rid, why);
  end loop;
end $$;

-- One whole group fight at game time t, played to the end. Returns 'won' / 'lost' / 'fled'.
create or replace function public.party_auto_fight(r public.party_autos, t timestamptz) returns text
language plpgsql security definer set search_path = public as $$
declare
  m public.monsters; g public.party_fights; b public.battles; ids uuid[]; n int; hp int; mid uuid;
  styles jsonb := '{}'; act text; steps int; rounds int := 0; names text;
begin
  select * into m from public.monsters where id = r.monster_id;
  select array_agg(c.id order by c.id = r.leader_id desc, c.name), string_agg(c.name, ', ' order by c.id = r.leader_id desc, c.name)
    into ids, names
    from public.characters c where c.group_auto = r.id and public.hp_at(c.id, t) >= 1;
  n := coalesce(array_length(ids, 1), 0);
  if n < 1 then return 'fled'; end if;

  hp := least(2000000000, round(m.hp * (1 + 0.75 * (n - 1))))::int;
  insert into public.party_fights (party_id, monster_id, monster_name, monster_level, kind, monster_hp, monster_max_hp,
                                   monster_heavy, m_dmg_type, m_res, strikes, turn, turn_ends_at, zone_id, log)
  values (r.party_id, m.id, m.name, m.level, m.kind, hp, hp, m.heavy_every, m.dmg_type, m.resist,
          case when n >= 3 then 2 else 1 end, 1, now() + interval '1 hour', r.zone_id,
          jsonb_build_array(public.log_entry(1, 'info', format('Group Auto-Battle: %s face %s%s (lv %s).', names,
            case when m.name like 'The %' then '' else 'a ' end, m.name, m.level))))
  returning * into g;

  foreach mid in array ids loop
    b := public.battle_new(mid, m.id, 'auto', t, false);
    update public.battles set group_id = g.id, monster_hp = g.monster_hp, monster_max_hp = g.monster_max_hp,
                              xp_share = 1, gold_share = 0.75, log = g.log
     where id = b.id;
    styles := styles || jsonb_build_object(mid::text, public.group_style(mid));
  end loop;

  while g.status = 'active' and rounds < 400 loop
    rounds := rounds + 1;
    -- Tanks move first (so they stand in front before the strike), supports last (so they see the damage).
    for b in select x.* from public.battles x
              where x.group_id = g.id and x.status = 'active' and x.swings_left > 0
              order by case styles -> x.character_id::text ->> 'role' when 'tank' then 0 when 'support' then 2 else 1 end, x.id
              for update loop
      steps := 0;
      loop
        steps := steps + 1;
        select * into b from public.battles where id = b.id;
        exit when b.status <> 'active' or b.swings_left <= 0;
        b := public.party_pull(b, g);
        act := public.party_auto_pick(b, g, styles -> b.character_id::text);
        g := public.party_hero_act(g, b, act);
        exit when g.status <> 'active' or steps >= 10;
      end loop;
      exit when g.status <> 'active';
    end loop;
    perform public.party_fight_save(g);
    g := public.party_after_action(g);
    perform public.party_fight_save(g);
  end loop;
  if g.status = 'active' then
    g := public.party_finish(g, 'fled');
  end if;

  update public.battles set started_at = t, ended_at = t where group_id = g.id;
  update public.party_fights set created_at = t, ended_at = t where id = g.id;
  update public.characters set hp_updated_at = least(now(), t) where id = any(ids);
  update public.party_autos
     set fights = fights + 1, won = won + (g.status = 'won')::int, lost = lost + (g.status = 'lost')::int, last_fight = g.id
   where id = r.id;
  return g.status;
end $$;

-- Plays every fight that is due. p_wait false: skip a run somebody else is working on.
create or replace function public.party_auto_run(rid bigint, p_wait boolean default false) returns void
language plpgsql security definer set search_path = public as $$
declare r public.party_autos; t timestamptz; res text; t0 timestamptz := clock_timestamp(); i int := 0;
begin
  if p_wait then
    select * into r from public.party_autos where id = rid for update;
  else
    select * into r from public.party_autos where id = rid for update skip locked;
  end if;
  if r.id is null or r.status <> 'active' then return; end if;

  loop
    i := i + 1;
    select * into r from public.party_autos where id = rid;
    exit when r.status <> 'active' or r.next_at > now() or i > 300;
    exit when i > 1 and clock_timestamp() - t0 > interval '2.5 seconds';
    if (select count(*) from public.characters where group_auto = rid) < 2 then
      perform public.party_auto_end(rid, 'alone'); exit;
    end if;
    if not exists (select 1 from public.characters where group_auto = rid and seen_at > now() - public.offline_cap()) then
      perform public.party_auto_end(rid, 'offline'); exit;
    end if;
    if i % 10 = 1 then
      perform set_config('tv.cs_on', '1', true);
      perform public.stats_forget();
    end if;
    t := greatest(r.next_at, now() - public.offline_cap());
    res := public.party_auto_fight(r, t);
    if res = 'lost' and not r.keep_going then
      perform public.party_auto_end(rid, 'defeat'); exit;
    end if;
    perform public.party_auto_schedule(r, t);
  end loop;
  perform set_config('tv.cs_on', '0', true);
  perform public.stats_forget();
end $$;

create or replace function public.party_auto_tick() returns int
language plpgsql security definer set search_path = public as $$
declare x record; n int := 0; t0 timestamptz := clock_timestamp();
begin
  for x in select id from public.party_autos where status = 'active' and next_at <= now() order by next_at loop
    exit when clock_timestamp() - t0 > interval '40 seconds';
    perform public.party_auto_run(x.id, false);
    n := n + 1;
  end loop;
  return n;
end $$;

-- ---------------------------------------------------------------------------------------------
-- 4. What players call
-- ---------------------------------------------------------------------------------------------
create or replace function public.party_auto_start(p_monster text, p_opts jsonb default '{}'::jsonb) returns json
language plpgsql security definer set search_path = public as $$
declare
  c public.characters; m public.monsters; z public.zones; pid bigint; r public.party_autos; ids uuid[]; mid uuid;
  k int; left_out text;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  pid := public.party_of(c.id);
  if pid is null then raise exception 'You are not in a party'; end if;
  perform 1 from public.parties where id = pid for update;
  if (select leader_id from public.parties where id = pid) <> c.id then
    raise exception 'Only the party leader can start Group Auto-Battle';
  end if;
  if c.auto_monster is not null then raise exception 'Stop your own Auto-Battle first'; end if;
  if c.action is not null then raise exception '%', public.busy_why(c); end if;
  select * into m from public.monsters where id = p_monster;
  if m.id is null then raise exception 'Unknown monster'; end if;
  if m.kind <> 'normal' then raise exception 'Group Auto-Battle works on regular monsters only'; end if;
  if m.zone_id <> c.location then raise exception 'That monster is not here'; end if;
  select * into z from public.zones where id = m.zone_id;
  select kills into k from public.monster_records where character_id = c.id and monster_id = m.id;
  if coalesce(k, 0) < public.auto_unlock_kills() then
    raise exception 'Win % fights against the % to unlock auto-combat (% so far)', public.auto_unlock_kills(), m.name, coalesce(k, 0);
  end if;
  if public.current_hp(c.id) < 1 then raise exception 'You are too wounded. Rest a moment.'; end if;

  select array_agg(ch.id order by ch.id = c.id desc, pm.joined_at) into ids
    from public.party_members pm join public.characters ch on ch.id = pm.character_id
   where pm.party_id = pid and ch.location = m.zone_id and ch.action is null and ch.auto_monster is null
     and ch.group_auto is null and ch.level >= z.min_level and public.current_hp(ch.id) >= 1
     and (ch.id = c.id or coalesce((public.group_style(ch.id) ->> 'join')::boolean, true));
  if coalesce(array_length(ids, 1), 0) < 2 then
    raise exception 'Nobody else in your party is here, free and willing. Use Auto-Battle to go alone.';
  end if;
  select string_agg(ch.name, ', ') into left_out
    from public.party_members pm join public.characters ch on ch.id = pm.character_id
   where pm.party_id = pid and not (ch.id = any(ids));

  insert into public.party_autos (party_id, leader_id, monster_id, monster_name, zone_id, keep_going, rest_at)
  values (pid, c.id, m.id, m.name, z.id, coalesce((p_opts ->> 'keep_going')::boolean, false),
          greatest(10, least(100, coalesce((p_opts ->> 'rest_at')::int, 60))))
  returning * into r;
  foreach mid in array ids loop
    update public.characters set group_auto = r.id where id = mid;
    insert into public.auto_sessions (character_id, monster_id, monster_name, group_run)
    values (mid, m.id, m.name, r.id);
    if mid <> c.id then
      perform public.write_log(mid, 'info', format('%s starts Group Auto-Battle against %s. You fight as %s.', c.name, m.name,
        case public.group_style(mid) ->> 'role' when 'support' then 'support' when 'tank' then 'defender' else 'damage dealer' end));
    end if;
  end loop;
  perform public.party_note(pid, format('Group Auto-Battle started against %s%s.', m.name,
    case when left_out is not null then format(' (not here, busy or not willing: %s)', left_out) else '' end));
  perform public.party_auto_schedule(r, now());
  return public.party_auto_json(pid, c.id);
end $$;

-- The leader stops the run for everyone; anyone else leaves it alone.
create or replace function public.party_auto_stop() returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; r public.party_autos;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.group_auto is null then raise exception 'You are not on Group Auto-Battle'; end if;
  select * into r from public.party_autos where id = c.group_auto for update;
  if r.leader_id = c.id then
    perform public.party_auto_end(r.id, 'stopped');
  else
    perform public.party_auto_release(c.id, r.id, 'left');
    if (select count(*) from public.characters where group_auto = r.id) < 2 then
      perform public.party_auto_end(r.id, 'alone');
    else
      perform public.party_note(r.party_id, format('%s leaves the Group Auto-Battle.', c.name));
    end if;
  end if;
  return public.party_auto_json(r.party_id, c.id);
end $$;

create or replace function public.party_auto_json(pid bigint, cid uuid) returns json
language sql stable security definer set search_path = public as $$
  select json_build_object(
    'style', public.group_style(cid),
    'run', (select json_build_object(
        'id', r.id, 'leader_id', r.leader_id, 'monster_id', r.monster_id, 'monster_name', r.monster_name,
        'zone_id', r.zone_id, 'status', r.status, 'end_reason', r.end_reason, 'keep_going', r.keep_going,
        'rest_at', r.rest_at, 'next_at', r.next_at, 'started_at', r.started_at, 'ended_at', r.ended_at,
        'fights', r.fights, 'won', r.won, 'lost', r.lost,
        'members', coalesce((select json_agg(json_build_object(
            'id', ch.id, 'name', ch.name, 'class', ch.class, 'level', ch.level,
            'role', public.group_style(ch.id) ->> 'role', 'active', ch.group_auto = r.id,
            'hp', public.current_hp(ch.id), 'max_hp', (select s.max_hp from public.char_stats(ch.id) s),
            'fights', a.fights, 'won', a.won, 'xp', a.xp, 'gold', a.gold, 'items', jsonb_array_length(a.items),
            'end_reason', a.end_reason) order by ch.id = r.leader_id desc, ch.name)
          from public.auto_sessions a join public.characters ch on ch.id = a.character_id
         where a.group_run = r.id), '[]'::json),
        'last_log', (select g.log from public.party_fights g where g.id = r.last_fight),
        'last_status', (select g.status from public.party_fights g where g.id = r.last_fight))
      from public.party_autos r
     where r.party_id = pid and (r.status = 'active' or r.ended_at > now() - interval '15 minutes')
       and exists (select 1 from public.auto_sessions a where a.group_run = r.id and a.character_id = cid)
     order by r.id desc limit 1),
    'server_time', now())
$$;

create or replace function public.party_auto_state() returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; pid bigint;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  if c.group_auto is not null then
    perform public.party_auto_run(c.group_auto, false);
    select * into c from public.characters where id = c.id;
  end if;
  pid := coalesce(public.party_of(c.id),
                  (select r.party_id from public.party_autos r join public.auto_sessions a on a.group_run = r.id
                    where a.character_id = c.id order by r.id desc limit 1));
  return public.party_auto_json(pid, c.id);
end $$;

-- Leaving the party (leave, kick, disband) takes the hero out of the run.
create or replace function public.party_auto_on_leave() returns trigger
language plpgsql security definer set search_path = public as $$
declare rid bigint;
begin
  select group_auto into rid from public.characters where id = old.character_id;
  if rid is null then return old; end if;
  if exists (select 1 from public.party_autos where id = rid and leader_id = old.character_id) then
    perform public.party_auto_end(rid, 'stopped');
  else
    perform public.party_auto_release(old.character_id, rid, 'left');
    if (select count(*) from public.characters where group_auto = rid) < 2 then
      perform public.party_auto_end(rid, 'alone');
    end if;
  end if;
  return old;
end $$;
drop trigger if exists party_auto_on_leave on public.party_members;
create trigger party_auto_on_leave before delete on public.party_members
  for each row execute function public.party_auto_on_leave();

-- ---------------------------------------------------------------------------------------------
-- 5. Hooks into what exists
-- ---------------------------------------------------------------------------------------------
-- A member opening the game moves the run along at once (the cron job does it when nobody is on).
do $$
begin
  if not exists (select 1 from pg_proc where proname = 'sync_core_v0166' and pronamespace = 'public'::regnamespace) then
    alter function public.sync_core() rename to sync_core_v0166;
  end if;
end $$;

create or replace function public.sync_core() returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.my_character();
  if c.id is not null and c.group_auto is not null then
    perform public.party_auto_run(c.group_auto, false);
  end if;
  return public.sync_core_v0166();
end $$;

-- The party screen: group fights of a run are not "your party fight" (no fight window pops up),
-- members show whether they are on the run, and the run comes along.
do $$
begin
  if not exists (select 1 from pg_proc where proname = 'party_state_v0166' and pronamespace = 'public'::regnamespace) then
    alter function public.party_state() rename to party_state_v0166;
  end if;
end $$;

create or replace function public.party_state() returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; j jsonb; pid bigint;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  j := public.party_state_v0166()::jsonb;
  if j is null then return null; end if;
  if j -> 'fight' ->> 'id' is not null and exists (
       select 1 from public.battles b where b.group_id = (j -> 'fight' ->> 'id')::bigint and b.mode = 'auto') then
    j := j || jsonb_build_object('fight', null);
  end if;
  pid := coalesce(public.party_of(c.id),
                  (select r.party_id from public.party_autos r join public.auto_sessions a on a.group_run = r.id
                    where a.character_id = c.id and r.ended_at > now() - interval '15 minutes' order by r.id desc limit 1));
  j := j || jsonb_build_object('auto', public.party_auto_json(pid, c.id)::jsonb);
  return j::json;
end $$;

-- Solo Auto-Battle cannot start under a run (start_auto already refuses on any action).

-- ---------------------------------------------------------------------------------------------
-- 6. Rights, timer, news
-- ---------------------------------------------------------------------------------------------
revoke all on function public.party_auto_pick(public.battles, public.party_fights, jsonb) from public, anon, authenticated;
revoke all on function public.party_auto_schedule(public.party_autos, timestamptz) from public, anon, authenticated;
revoke all on function public.party_auto_release(uuid, bigint, text) from public, anon, authenticated;
revoke all on function public.party_auto_end(bigint, text) from public, anon, authenticated;
revoke all on function public.party_auto_fight(public.party_autos, timestamptz) from public, anon, authenticated;
revoke all on function public.party_auto_run(bigint, boolean) from public, anon, authenticated;
revoke all on function public.party_auto_tick() from public, anon, authenticated;
revoke all on function public.party_auto_json(bigint, uuid) from public, anon, authenticated;
revoke all on function public.party_auto_on_leave() from public, anon, authenticated;
revoke all on function public.group_style(uuid) from public, anon, authenticated;
revoke all on function public.sync_core_v0166() from public, anon, authenticated;
revoke all on function public.party_state_v0166() from public, anon, authenticated;
revoke all on function public.set_group_style(jsonb) from public, anon;
revoke all on function public.party_auto_start(text, jsonb) from public, anon;
revoke all on function public.party_auto_stop() from public, anon;
revoke all on function public.party_auto_state() from public, anon;
revoke all on function public.sync_core() from public, anon, authenticated;
revoke all on function public.party_state() from public, anon;
grant execute on function public.set_group_style(jsonb) to authenticated;
grant execute on function public.party_auto_start(text, jsonb) to authenticated;
grant execute on function public.party_auto_stop() to authenticated;
grant execute on function public.party_auto_state() to authenticated;
grant execute on function public.party_state() to authenticated;
grant execute on function public.default_group_style() to authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'tv-group-auto';
    perform cron.schedule('tv-group-auto', '* * * * *', 'select public.party_auto_tick()');
  end if;
end $$;

insert into public.migration_flags (id) values ('v0167_group_auto') on conflict do nothing;
