-- v0.25.2 "The Royal Court" (stage 1 of the profession Specialist Charters, Arsen's design of 2026-12-15).
-- Re-runnable.
--
-- * Every kingdom capital (and the Free City of Ashcross) gets a Royal Court, a new place in town. Its Herald hands
--   out tasks for the crown to heroes of that side only: 3 daily tasks, 1 hard daily task and 2 weekly tasks, picked
--   for each hero from a pool by level. Days turn at midnight Kyiv time, weeks on Monday.
-- * A task is taken at the Court, counts what you do anywhere (wins in your kingdom's lands, dungeon guardians,
--   gathering, crafting, cooking...) and is handed in at the Court. Unfinished tasks run out with their day or week.
-- * Rewards: gold and XP by your level, Royal Reputation (10 / 25 / 100), sometimes an item (always on weekly tasks),
--   and the new charter relics on hard and weekly tasks.
-- * Royal Reputation is a new currency, kept per side: you earn it with the side you serve. Stage 2 spends it on
--   Specialist Charters (with gold: 200,000 for the first, +400,000 for each further one).
-- * Charter relics, a new kind of resource: Guild Cipher, Master's Seal, Founders' Codex. Besides the Court they drop
--   from dungeon guardians (Cipher from dungeons of level 10+, Seal on floor 4 and deeper of level 25+, Codex from the
--   last guardian of level 40+), and rarely a Cipher from ordinary dungeon monsters. Auto-Battle fast-forward too.
--
-- All numbers are first guesses to tune.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Charter relics
-- ---------------------------------------------------------------------------------------------------------------
alter table public.resources drop constraint if exists resources_kind_check;
alter table public.resources add constraint resources_kind_check check (kind = any (array['ore', 'gem', 'wood', 'herb', 'hide',
  'ingot', 'cutgem', 'plank', 'leather', 'essence', 'food', 'oath', 'charter']));
insert into public.resources (id, name, kind, tier, value, sort) values
  ('charter_1', 'Guild Cipher',     'charter', 3, 300,  911),
  ('charter_2', 'Master''s Seal',   'charter', 6, 1500, 912),
  ('charter_3', 'Founders'' Codex', 'charter', 9, 6000, 913)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, tier = excluded.tier, value = excluded.value, sort = excluded.sort;

create or replace function public.charter_drop_many(cid uuid, p_monster text, n int) returns int
language plpgsql security definer set search_path = public as $$
declare m record; c1 int := 0; c2 int := 0; c3 int := 0;
begin
  if n <= 0 then return 0; end if;
  select mo.level, mo.kind, coalesce(z.floor, 1) as floor, d.floors into m
    from public.monsters mo join public.zones z on z.id = mo.zone_id join public.dungeons d on d.id = z.dungeon
   where mo.id = p_monster;
  if m.level is null or m.level < 10 then return 0; end if;
  if m.kind = 'boss' then
    select count(*) filter (where random() < 0.30 + 0 * g) into c1 from generate_series(1, n) g;
    if m.level >= 25 and m.floor >= 4 then
      select count(*) filter (where random() < 0.15 + 0 * g) into c2 from generate_series(1, n) g;
    end if;
    if m.level >= 40 and m.floor >= m.floors then
      select count(*) filter (where random() < 0.20 + 0 * g) into c3 from generate_series(1, n) g;
    end if;
  else
    select count(*) filter (where random() < 0.01 + 0 * g) into c1 from generate_series(1, n) g;
  end if;
  if c1 > 0 then c1 := public.res_add(cid, 'charter_1', c1); end if;
  if c2 > 0 then c2 := public.res_add(cid, 'charter_2', c2); end if;
  if c3 > 0 then c3 := public.res_add(cid, 'charter_3', c3); end if;
  return c1 + c2 + c3;
end $$;
revoke execute on function public.charter_drop_many(uuid, text, int) from public, anon, authenticated;

create or replace function public.battle_charter_drop() returns trigger
language plpgsql security definer set search_path = public as $$
declare before jsonb; got int; names text;
begin
  if old.status <> 'active' or new.status <> 'won' or new.settlement_id is not null then return new; end if;
  select coalesce(jsonb_object_agg(resource_id, qty), '{}') into before from public.character_resources
   where character_id = new.character_id and resource_id like 'charter\_%';
  got := public.charter_drop_many(new.character_id, new.monster_id, 1);
  if got > 0 and new.mode <> 'auto' then
    select string_agg(r.name, ', ' order by r.sort) into names from public.character_resources cr join public.resources r on r.id = cr.resource_id
     where cr.character_id = new.character_id and cr.resource_id like 'charter\_%' and cr.qty > coalesce((before ->> cr.resource_id)::int, 0);
    perform public.write_log(new.character_id, 'loot', format('You find a charter relic in the dungeon: %s.', names));
  end if;
  return new;
end $$;
revoke execute on function public.battle_charter_drop() from public, anon, authenticated;
drop trigger if exists battle_charter_drop on public.battles;
create trigger battle_charter_drop after update of status on public.battles
  for each row execute function public.battle_charter_drop();

select pg_temp.patch('public.auto_ff(uuid,timestamp with time zone)',
  $a$      perform public.oath_drop_many(cid, r.m, r.won);   /* v02226 */$a$,
  $b$      perform public.oath_drop_many(cid, r.m, r.won);   /* v02226 */
      perform public.charter_drop_many(cid, r.m, r.won);   /* v0252 */$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 2. The Royal Court: a place in every capital
-- ---------------------------------------------------------------------------------------------------------------
do $$
declare cn text;
begin
  select conname into cn from pg_constraint where conrelid = 'public.city_spots'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%kind%';
  if cn is not null then execute format('alter table public.city_spots drop constraint %I', cn); end if;
end $$;
alter table public.city_spots add constraint city_spots_kind_check check (kind = any (array['gate', 'quests', 'apothecary', 'smith', 'auction',
  'trainer', 'guild', 'stable', 'shop', 'craft', 'tavern', 'junk', 'master', 'grocer', 'kitchen', 'court']));

-- The Court stands beside the Steward's hall. Its npc is the side it serves.
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select z.id || '_court', z.id, case when s.kind = 'neutral' or s.id = 'ashcross' then 'Free Council' else 'Royal Court' end, 'court', s.id, 'town',
       st.x - 4, st.y - 2,
       case when s.id = 'ashcross'
            then 'The council of the Free City meets under a roof of old banners from every side. Its Herald pays well for work no kingdom will admit it needs.'
            else 'Banners, guards in the crown''s colours and a long table of petitioners. The Herald of the crown keeps the ledger of who has served the realm.' end,
       5, null
  from public.sides s
  join public.zones z on z.name = s.capital and z.city
  join public.city_spots st on st.id = z.id || '_steward'
on conflict (id) do update set name = excluded.name, kind = excluded.kind, npc = excluded.npc, blurb = excluded.blurb;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Tasks, reputation
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.court_tasks (
  id        text primary key,
  period    text not null check (period in ('daily', 'hard', 'weekly')),
  title     text not null,
  intro     text not null,
  act       text not null,          -- what counts: hunt_home, guardian, boss, dungeon_bottom, gather, craft, cook, dismantle, bounty, duel
  need      int  not null check (need > 0),
  min_level int  not null default 1,
  weight    numeric not null,       -- gold and XP, in fights' worth at the hero's level
  rep       int  not null,
  sort      int  not null default 0
);
alter table public.court_tasks enable row level security;
drop policy if exists "content is public" on public.court_tasks;
create policy "content is public" on public.court_tasks for select using (true);
grant select on public.court_tasks to anon, authenticated;

insert into public.court_tasks (id, period, title, intro, act, need, min_level, weight, rep, sort) values
 ('d_roads', 'daily', 'Clear the king''s roads',
  'Travellers are robbed within sight of the walls. Win 15 fights in your kingdom''s lands against monsters no more than 5 levels below you.',
  'hunt_home', 15, 1, 4, 10, 1),
 ('d_stores', 'daily', 'Stock the royal stores',
  'The quartermaster''s shelves are bare. Gather 12 times anywhere: ore, timber, herbs, hides or fish.',
  'gather', 12, 1, 4, 10, 2),
 ('d_workshop', 'daily', 'Work for the crown',
  'The crown buys honest work. Start 3 crafting jobs at any workshop.',
  'craft', 3, 1, 4, 10, 3),
 ('d_garrison', 'daily', 'Feed the garrison',
  'Soldiers march on their stomachs. Cook 2 dishes in any kitchen or over a campfire.',
  'cook', 2, 1, 4, 10, 4),
 ('d_scrap', 'daily', 'Scrap for the forges',
  'The royal forges need metal. Dismantle 5 pieces of gear you will never wear.',
  'dismantle', 5, 1, 4, 10, 5),
 ('d_board', 'daily', 'Answer the board',
  'The Watch is short of blades. Hand in 1 bounty from any Bounty Board.',
  'bounty', 1, 1, 4, 10, 6),
 ('h_guardians', 'hard', 'Below the realm',
  'Something stirs under the kingdom. Beat 2 dungeon floor guardians, in any dungeon.',
  'guardian', 2, 5, 12, 25, 11),
 ('h_ruler', 'hard', 'A head for the gate',
  'The crown wants a lesson taught. Beat 1 land ruler or other boss out in the world, no more than 8 levels below you.',
  'boss', 1, 5, 12, 25, 12),
 ('h_purge', 'hard', 'Purge the marches',
  'The border lands are overrun. Win 40 fights in your kingdom''s lands against monsters no more than 5 levels below you.',
  'hunt_home', 40, 1, 12, 25, 13),
 ('w_depths', 'weekly', 'To the bottom',
  'The crown''s scholars want a map of the deep. Reach the bottom of any dungeon and beat its last guardian.',
  'dungeon_bottom', 1, 6, 40, 100, 21),
 ('w_guardians', 'weekly', 'Wardens of the deep',
  'Seal the stairs before something climbs them. Beat 10 dungeon floor guardians this week.',
  'guardian', 10, 8, 40, 100, 22),
 ('w_campaign', 'weekly', 'The king''s campaign',
  'A summer of war in one week. Win 200 fights in your kingdom''s lands against monsters no more than 5 levels below you.',
  'hunt_home', 200, 1, 40, 100, 23),
 ('w_harvest', 'weekly', 'The royal harvest',
  'The granaries must be full before the next siege. Gather 150 times this week.',
  'gather', 150, 1, 40, 100, 24),
 ('w_commission', 'weekly', 'A royal commission',
  'The crown orders arms for a new company. Start 25 crafting jobs this week.',
  'craft', 25, 1, 40, 100, 25)
on conflict (id) do update set period = excluded.period, title = excluded.title, intro = excluded.intro, act = excluded.act,
  need = excluded.need, min_level = excluded.min_level, weight = excluded.weight, rep = excluded.rep, sort = excluded.sort;

create table if not exists public.character_court (
  character_id uuid not null references public.characters(id) on delete cascade,
  task_id      text not null references public.court_tasks(id) on delete cascade,
  pkey         date not null,       -- the day (daily, hard) or the Monday (weekly) the task belongs to
  side         text not null,
  status       text not null check (status in ('active', 'ready', 'claimed')),
  progress     int  not null default 0,
  need         int  not null,
  taken_at     timestamptz not null default now(),
  claimed_at   timestamptz,
  primary key (character_id, task_id, pkey)
);
create index if not exists character_court_open on public.character_court (character_id) where status = 'active';
alter table public.character_court enable row level security;
revoke all on public.character_court from public, anon, authenticated;

create table if not exists public.character_reputation (
  character_id uuid not null references public.characters(id) on delete cascade,
  side         text not null references public.sides(id),
  rep          int  not null default 0 check (rep >= 0),
  earned       int  not null default 0,
  primary key (character_id, side)
);
alter table public.character_reputation enable row level security;
revoke all on public.character_reputation from public, anon, authenticated;

-- How many tasks of each kind the Herald offers a hero.
create or replace function public.court_offer_count(p_period text) returns int language plpgsql immutable as $$
begin
  return case p_period when 'daily' then 3 when 'hard' then 1 when 'weekly' then 2 else 0 end;
end $$;

-- The day turns at midnight Kyiv time; the week on Monday.
create or replace function public.court_day() returns date language plpgsql stable as $$
begin
  return (now() at time zone 'Europe/Kyiv')::date;
end $$;
create or replace function public.court_key(p_period text) returns date language plpgsql stable as $$
begin
  return case when p_period = 'weekly' then date_trunc('week', public.court_day())::date else public.court_day() end;
end $$;
create or replace function public.court_ends(p_period text) returns timestamptz language plpgsql stable as $$
begin
  return ((public.court_key(p_period) + case when p_period = 'weekly' then 7 else 1 end)::timestamp) at time zone 'Europe/Kyiv';
end $$;

create or replace function public.court_rep(cid uuid, p_side text) returns int
language plpgsql stable security definer set search_path = public as $$
begin
  return coalesce((select rep from public.character_reputation where character_id = cid and side = p_side), 0);
end $$;
revoke execute on function public.court_rep(uuid, text) from public, anon;
grant execute on function public.court_rep(uuid, text) to authenticated;

create or replace function public.court_rep_add(cid uuid, p_side text, n int) returns int
language plpgsql security definer set search_path = public as $$
begin
  if p_side is null or n = 0 then return public.court_rep(cid, p_side); end if;
  insert into public.character_reputation as cr (character_id, side, rep, earned)
  values (cid, p_side, greatest(0, n), greatest(0, n))
  on conflict (character_id, side) do update set rep = greatest(0, cr.rep + n), earned = cr.earned + greatest(0, n);
  return public.court_rep(cid, p_side);
end $$;
revoke execute on function public.court_rep_add(uuid, text, int) from public, anon, authenticated;

-- The tasks the Herald offers this hero now: picked from the pool by level, the same all day (or week).
create or replace function public.court_offers(cid uuid) returns setof public.court_tasks
language plpgsql stable security definer set search_path = public as $$
declare lvl int := coalesce((select level from public.characters where id = cid), 1);
begin
  return query
  select (t).* from (
    select t, row_number() over (partition by t.period order by md5(cid::text || public.court_key(t.period)::text || t.id)) as n
      from public.court_tasks t where t.min_level <= lvl
  ) x where x.n <= public.court_offer_count((x.t).period)
  order by (x.t).sort;
end $$;
revoke execute on function public.court_offers(uuid) from public, anon, authenticated;

-- What a task pays a hero of this level. Relics: hard = a Guild Cipher; weekly = a Master's Seal (two Ciphers below
-- level 25) and from level 40 a 25% chance of a Founders' Codex.
create or replace function public.court_reward(t public.court_tasks, p_level int) returns jsonb
language plpgsql immutable as $$
declare j jsonb;
begin
  j := jsonb_build_object('gold', round(public.fight_income(p_level) * t.weight)::int,
                          'xp', round((p_level * 12 + 6) * t.weight)::int,
                          'rep', t.rep,
                          'item', case t.period when 'weekly' then 1 when 'hard' then 0.2 else 0.1 end);
  if t.period = 'hard' then j := j || '{"relics": {"charter_1": 1}}';
  elsif t.period = 'weekly' then
    j := j || case when p_level >= 25 then '{"relics": {"charter_2": 1}}'::jsonb else '{"relics": {"charter_1": 2}}'::jsonb end;
    if p_level >= 40 then j := j || '{"codex": 0.25}'; end if;
  end if;
  return j;
end $$;

-- Counting. acts are the deeds just done (the same names as quest 'do' goals, plus the kill kinds below).
create or replace function public.court_do(cid uuid, acts text[], n int default 1) returns void
language plpgsql security definer set search_path = public as $$
begin
  if n <= 0 or not exists (select 1 from public.character_court where character_id = cid and status = 'active') then return; end if;
  update public.character_court cc
     set progress = least(cc.need, cc.progress + n),
         status = case when cc.progress + n >= cc.need then 'ready' else 'active' end
    from public.court_tasks t
   where t.id = cc.task_id and cc.character_id = cid and cc.status = 'active' and t.act = any(acts)
     and cc.pkey = public.court_key(t.period);
end $$;
revoke execute on function public.court_do(uuid, text[], int) from public, anon, authenticated;

-- Kills (from kill_credit, so fights, packs, helpers, Auto-Battle and its fast-forward all count):
-- hunt_home = monsters in your side's lands no more than 5 levels below you; guardian = dungeon floor guardians;
-- dungeon_bottom = the last guardian of a dungeon; boss = other bosses no more than 8 levels below you.
create or replace function public.court_kills(cid uuid, ks jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; k record;
begin
  if ks is null or ks = '{}'::jsonb
     or not exists (select 1 from public.character_court where character_id = cid and status = 'active') then return; end if;
  select * into c from public.characters where id = cid;
  select coalesce(sum(e.value::int) filter (where r.side = c.side and m.level >= c.level - 5), 0)::int as home,
         coalesce(sum(e.value::int) filter (where m.kind = 'boss' and z.dungeon is not null), 0)::int as guardian,
         coalesce(sum(e.value::int) filter (where m.kind = 'boss' and z.dungeon is not null and z.floor >= d.floors), 0)::int as bottom,
         coalesce(sum(e.value::int) filter (where m.kind = 'boss' and z.dungeon is null and m.level >= c.level - 8), 0)::int as boss
    into k
    from jsonb_each_text(ks) e
    join public.monsters m on m.id = e.key
    join public.zones z on z.id = m.zone_id
    join public.regions r on r.id = z.region
    left join public.dungeons d on d.id = z.dungeon
   where e.value::int > 0;
  if k.home > 0 then perform public.court_do(cid, array['hunt_home'], k.home); end if;
  if k.guardian > 0 then perform public.court_do(cid, array['guardian'], k.guardian); end if;
  if k.bottom > 0 then perform public.court_do(cid, array['dungeon_bottom'], k.bottom); end if;
  if k.boss > 0 then perform public.court_do(cid, array['boss'], k.boss); end if;
end $$;
revoke execute on function public.court_kills(uuid, jsonb) from public, anon, authenticated;

select pg_temp.patch('public.kill_credit(uuid,jsonb,text)',
  $a$  update public.characters set kills = kills + tot where id = cid;$a$,
  $b$  perform public.court_kills(cid, ks);   /* v0252 royal court */
  update public.characters set kills = kills + tot where id = cid;$b$);
select pg_temp.patch('public.quest_do(uuid,text,integer)',
  $a$and q.kind = 'do' and q.target = any(acts);
end$a$,
  $b$and q.kind = 'do' and q.target = any(acts);
  perform public.court_do(cid, acts, n);   /* v0252 royal court */
end$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Player calls
-- ---------------------------------------------------------------------------------------------------------------
-- Standing at the Court of the side you serve.
create or replace function public.court_require() returns public.characters
language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.city_spots;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if c.side is null then
    raise exception 'Only heroes sworn to a side serve its Court' using detail = public.err_ev('e_court_no_side', '[]'::jsonb);
  end if;
  select * into s from public.city_spots where kind = 'court' and npc = c.side limit 1;
  if s.id is null then
    raise exception 'Your side has no Court yet' using detail = public.err_ev('e_court_none', '[]'::jsonb);
  end if;
  if c.city_spot is distinct from s.id or c.location is distinct from s.city then
    if exists (select 1 from public.city_spots x where x.id = c.city_spot and x.kind = 'court') then
      raise exception 'This Court serves another side. Yours is in %', (select name from public.zones where id = s.city)
        using detail = public.err_ev('e_court_other_side', jsonb_build_array((select name from public.zones where id = s.city)));
    end if;
  end if;
  return public.city_require('court', c.side);
end $$;
revoke execute on function public.court_require() from public, anon, authenticated;

create or replace function public.court_state() returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.city_spots; tasks json;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  select * into s from public.city_spots where kind = 'court' and npc = c.side limit 1;
  select coalesce(json_agg(x order by x.sort), '[]') into tasks from (
    select t.id, t.period, t.title, t.intro, t.act, t.sort, coalesce(cc.need, t.need) as need, coalesce(cc.progress, 0) as progress,
           cc.status, public.court_reward(t, c.level) as reward
      from public.court_offers(c.id) t
      left join public.character_court cc on cc.character_id = c.id and cc.task_id = t.id and cc.pkey = public.court_key(t.period)
     where c.side is not null
  ) x;
  return json_build_object(
    'side', c.side,
    'court', s.id, 'city', s.city, 'city_name', (select name from public.zones where id = s.city),
    'here', s.id is not null and c.city_spot = s.id and c.location = s.city,
    'rep', public.court_rep(c.id, c.side),
    'reps', coalesce((select json_object_agg(side, rep) from public.character_reputation where character_id = c.id), '{}'),
    'day_ends', public.court_ends('daily'), 'week_ends', public.court_ends('weekly'),
    'tasks', tasks,
    'relics', coalesce((select json_object_agg(resource_id, qty) from public.character_resources
                         where character_id = c.id and resource_id like 'charter\_%' and qty > 0), '{}'));
end $$;
revoke execute on function public.court_state() from public, anon;
grant execute on function public.court_state() to authenticated;

create or replace function public.court_take(p_task text) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; t public.court_tasks; cc public.character_court;
begin
  c := public.court_require();
  select * into t from public.court_offers(c.id) o where o.id = p_task;
  if t.id is null then
    raise exception 'The Herald has no such task for you today' using detail = public.err_ev('e_court_no_task', '[]'::jsonb);
  end if;
  select * into cc from public.character_court where character_id = c.id and task_id = t.id and pkey = public.court_key(t.period);
  if cc.status = 'claimed' then
    raise exception 'You have already done that task. New ones come with the next day or week' using detail = public.err_ev('e_court_done', '[]'::jsonb);
  end if;
  if cc.status is not null then
    raise exception 'You already have that task' using detail = public.err_ev('e_court_have', '[]'::jsonb);
  end if;
  -- Old tasks of past days and weeks are gone.
  delete from public.character_court x using public.court_tasks y
   where x.character_id = c.id and y.id = x.task_id and x.pkey < public.court_key(y.period);
  insert into public.character_court (character_id, task_id, pkey, side, status, progress, need)
  values (c.id, t.id, public.court_key(t.period), c.side, 'active', 0, t.need);
  return public.court_state();
end $$;
revoke execute on function public.court_take(text) from public, anon;
grant execute on function public.court_take(text) to authenticated;

create or replace function public.court_drop(p_task text) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  delete from public.character_court x using public.court_tasks t
   where x.character_id = c.id and x.task_id = p_task and t.id = x.task_id and x.status <> 'claimed';
  return public.court_state();
end $$;
revoke execute on function public.court_drop(text) from public, anon;
grant execute on function public.court_drop(text) to authenticated;

-- A good item for the hero's level from the loot of the world's hunting places.
create or replace function public.court_item(cid uuid, p_level int) returns text
language plpgsql security definer set search_path = public as $$
begin
  return (select zl.item_id from public.zone_loot zl join public.zones z on z.id = zl.zone_id
            join public.item_templates i on i.id = zl.item_id
           where z.dungeon is null and not z.city and z.min_level between p_level - 6 and p_level
             and i.min_level <= p_level
           order by random() limit 1);
end $$;
revoke execute on function public.court_item(uuid, int) from public, anon, authenticated;

create or replace function public.court_claim(p_task text) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; t public.court_tasks; cc public.character_court; rw jsonb; r record; bits text[] := '{}';
        got int; item text; inv_id bigint; inv public.inventory; tpl public.item_templates; rep int;
begin
  c := public.court_require();
  select * into t from public.court_tasks where id = p_task;
  select * into cc from public.character_court
   where character_id = c.id and task_id = p_task and pkey = public.court_key(t.period) for update;
  if cc.status is distinct from 'ready' then
    raise exception 'That quest is not finished yet' using detail = public.err_ev('e_that_quest_not_finished', '[]'::jsonb);
  end if;
  rw := public.court_reward(t, c.level);
  update public.character_court set status = 'claimed', claimed_at = now()
   where character_id = c.id and task_id = p_task and pkey = cc.pkey;
  update public.characters set gold = least(2000000000, gold::bigint + (rw ->> 'gold')::int)::int where id = c.id;
  bits := bits || format('%s gold', rw ->> 'gold') || format('%s XP', rw ->> 'xp');
  rep := public.court_rep_add(c.id, c.side, (rw ->> 'rep')::int);
  bits := bits || format('%s Royal Reputation', rw ->> 'rep');
  for r in select e.key, e.value::int as n from jsonb_each_text(coalesce(rw -> 'relics', '{}')) e loop
    got := public.res_add(c.id, r.key, r.n);
    if got > 0 then bits := bits || format('%s %s', got, (select name from public.resources where id = r.key)); end if;
    if got < r.n then bits := array_append(bits, 'no room in your Resource Bag for the rest'); end if;
  end loop;
  if random() < coalesce((rw ->> 'codex')::numeric, 0) then
    got := public.res_add(c.id, 'charter_3', 1);
    if got > 0 then bits := bits || format('%s %s', got, (select name from public.resources where id = 'charter_3')); end if;
  end if;
  if random() < coalesce((rw ->> 'item')::numeric, 0) then
    item := public.court_item(c.id, c.level);
    if item is not null and public.bag_used(c.id) < public.bag_capacity(c.id) then
      inv_id := public.roll_item(c.id, item);
      select * into inv from public.inventory where id = inv_id;
      select * into tpl from public.item_templates where id = item;
      bits := bits || public.inv_name(inv, tpl);
    elsif item is not null then
      bits := array_append(bits, 'your bag was too full for the item');
    end if;
  end if;
  perform public.write_log(c.id, 'level', format('Royal task done: %s. Reward: %s.', t.title, array_to_string(bits, ', ')));
  perform public.give_xp(c.id, (rw ->> 'xp')::int);
  return public.court_state();
end $$;
revoke execute on function public.court_claim(text) from public, anon;
grant execute on function public.court_claim(text) to authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Localization: tasks are content.
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.tr_content_rows()',
  $a$    union all select 'NPCs & quests', blurb, 'Tavern companion: ' || name from public.mercenaries$a$,
  $b$    union all select 'NPCs & quests', blurb, 'Tavern companion: ' || name from public.mercenaries
    union all select 'NPCs & quests', title, 'Royal Court task: ' || id from public.court_tasks
    union all select 'NPCs & quests', intro, 'Royal Court task: ' || title from public.court_tasks$b$);

-- ---- Ukrainian (written by scripts/l10n0184/gen.mjs) ----
-- Interface, patch notes and journal lines (56)
with t(k, uk, src) as (values
  ('The Speaker of the Council', 'Речник Ради', 'The Speaker of the Council'),
  ('The Herald of the Crown', 'Герольд Корони', 'The Herald of the Crown'),
  ('👑 The Royal Court', '👑 Королівський двір', '👑 The Royal Court'),
  ('Every capital has a <strong>Royal Court</strong> beside the Steward''s hall (in Ashcross the <strong>Free Council</strong>). Its Herald gives tasks only to heroes of that side.', 'У кожній столиці поруч із залою Управителя є <strong>Королівський двір</strong> (в Ешкросі — <strong>Вільна Рада</strong>). Його Герольд дає завдання лише героям своєї сторони.', 'Every capital has a <strong>Royal Court</strong> beside the Steward''s hall (in Ashcross the <strong>Free Council</strong>). Its Herald gives tasks only to heroes of that side.'),
  ('Each day you are offered <strong>3 daily tasks</strong> and <strong>1 hard task</strong>, and each week <strong>2 weekly tasks</strong>, picked for your level. Days turn at midnight Kyiv time, weeks on Monday. Tasks you took and did not finish run out with their day or week.', 'Щодня тобі пропонують <strong>3 щоденні завдання</strong> й <strong>1 складне завдання</strong>, а щотижня — <strong>2 тижневі завдання</strong>, підібрані під твій рівень. День змінюється опівночі за київським часом, тиждень — у понеділок. Узяті й не завершені завдання згорають разом зі своїм днем чи тижнем.', 'Each day you are offered <strong>3 daily tasks</strong> and <strong>1 hard task</strong>, and each week <strong>2 weekly tasks</strong>, picked for your level. Days turn at midnight Kyiv time, weeks on Monday. Tasks you took and did not finish run out with their day or week.'),
  ('Take a task at the Court, do it anywhere, and hand it in at the Court. Kill tasks count monsters in your own kingdom''s lands no more than 5 levels below you; Auto-Battle and the fast-forward for time away count too. Other tasks count dungeon guardians, land rulers, gathering, crafting jobs, cooking, dismantling or bounties.', 'Візьми завдання при Дворі, виконай будь-де й здай при Дворі. Завдання на вбивства рахують монстрів у землях твого королівства, не більш ніж на 5 рівнів нижчих за тебе; автобій і перемотування часу, поки тебе не було, теж рахуються. Інші завдання рахують вартових підземель, володарів земель, збирання, ремісничі роботи, готування, розбирання чи нагороди за голови.', 'Take a task at the Court, do it anywhere, and hand it in at the Court. Kill tasks count monsters in your own kingdom''s lands no more than 5 levels below you; Auto-Battle and the fast-forward for time away count too. Other tasks count dungeon guardians, land rulers, gathering, crafting jobs, cooking, dismantling or bounties.'),
  ('<strong>Rewards</strong> grow with your level: gold, XP, <strong>Royal Reputation</strong> (10 for a daily task, 25 for the hard one, 100 for a weekly one) and sometimes an item for your level (always for weekly tasks).', '<strong>Нагороди</strong> ростуть із твоїм рівнем: золото, досвід, <strong>Королівська репутація</strong> (10 за щоденне завдання, 25 за складне, 100 за тижневе) і часом предмет твого рівня (за тижневі — завжди).', '<strong>Rewards</strong> grow with your level: gold, XP, <strong>Royal Reputation</strong> (10 for a daily task, 25 for the hard one, 100 for a weekly one) and sometimes an item for your level (always for weekly tasks).'),
  ('The hard task pays a <strong>Guild Cipher</strong>. A weekly task pays a <strong>Master''s Seal</strong> (two Guild Ciphers below level 25), and from level 40 has a 25% chance of a <strong>Founders'' Codex</strong>.', 'Складне завдання дає <strong>Цеховий шифр</strong>. Тижневе завдання дає <strong>Печатку майстра</strong> (два Цехові шифри до 25-го рівня), а з 40-го рівня має 25% шансу на <strong>Кодекс засновників</strong>.', 'The hard task pays a <strong>Guild Cipher</strong>. A weekly task pays a <strong>Master''s Seal</strong> (two Guild Ciphers below level 25), and from level 40 has a 25% chance of a <strong>Founders'' Codex</strong>.'),
  ('<strong>Royal Reputation</strong> is a currency kept per side: you earn it with the side you serve. It will open the profession <strong>Specialist Charters</strong>, together with gold.', '<strong>Королівська репутація</strong> — валюта окремо для кожної сторони: ти заробляєш її в тієї сторони, якій служиш. Разом із золотом вона відкриватиме <strong>Хартії фахівця</strong> професій.', '<strong>Royal Reputation</strong> is a currency kept per side: you earn it with the side you serve. It will open the profession <strong>Specialist Charters</strong>, together with gold.'),
  ('<strong>Charter relics</strong> (Guild Cipher, Master''s Seal, Founders'' Codex) also come from dungeons: a floor guardian of a dungeon of level 10 and up leaves a Guild Cipher 30% of the time, a guardian on floor 4 or deeper of level 25 and up a Master''s Seal 15% of the time, and the last guardian of a dungeon of level 40 and up a Founders'' Codex 20% of the time. They go in your Resource Bag and can be sold on the auction''s Materials side.', '<strong>Реліквії хартій</strong> (Цеховий шифр, Печатка майстра, Кодекс засновників) також трапляються в підземеллях: вартовий поверху в підземеллі від 10-го рівня лишає Цеховий шифр у 30% випадків, вартовий на 4-му поверсі чи глибше в підземеллі від 25-го рівня — Печатку майстра в 15%, а останній вартовий підземелля від 40-го рівня — Кодекс засновників у 20%. Вони лягають у Сумку ресурсів і продаються на аукціоні в розділі матеріалів.', '<strong>Charter relics</strong> (Guild Cipher, Master''s Seal, Founders'' Codex) also come from dungeons: a floor guardian of a dungeon of level 10 and up leaves a Guild Cipher 30% of the time, a guardian on floor 4 or deeper of level 25 and up a Master''s Seal 15% of the time, and the last guardian of a dungeon of level 40 and up a Founders'' Codex 20% of the time. They go in your Resource Bag and can be sold on the auction''s Materials side.'),
  ('👑 Royal Court tasks', '👑 Завдання Королівського двору', '👑 Royal Court tasks'),
  ('Free Council', 'Вільна Рада', 'Free Council'),
  ('Royal Court', 'Королівський двір', 'Royal Court'),
  ('Hand them in at the {0} in {1}. Unfinished tasks run out with their day or week.', 'Здай їх у місці «{0}» у місті {1}. Незавершені завдання згорають разом зі своїм днем чи тижнем.', 'Hand them in at the {0} in {1}. Unfinished tasks run out with their day or week.'),
  ('The Herald serves the heroes sworn to a side. Choose your side first.', 'Герольд служить героям, що присягнули стороні. Спершу обери свою сторону.', 'The Herald serves the heroes sworn to a side. Choose your side first.'),
  ('Royal Reputation', 'Королівська репутація', 'Royal Reputation'),
  ('with {0} {1}', 'у {0} {1}', 'with {0} {1}'),
  ('The Herald keeps the ledger of who has served the realm. Take a task here, do it anywhere, and hand it in here. Kills count in your kingdom''s lands against monsters no more than 5 levels below you. Royal Reputation is earned with the side you serve, and will open the profession Specialist Charters.', 'Герольд веде книгу тих, хто служив державі. Візьми завдання тут, виконай будь-де й здай тут. Убивства рахуються в землях твого королівства проти монстрів, не більш ніж на 5 рівнів нижчих за тебе. Королівську репутацію заробляєш у сторони, якій служиш, і вона відкриватиме Хартії фахівця професій.', 'The Herald keeps the ledger of who has served the realm. Take a task here, do it anywhere, and hand it in here. Kills count in your kingdom''s lands against monsters no more than 5 levels below you. Royal Reputation is earned with the side you serve, and will open the profession Specialist Charters.'),
  ('Your Court is in {0}. You can see your tasks from anywhere, but take and hand them in there.', 'Твій Двір — у місті {0}. Бачити завдання можна звідусіль, але брати й здавати — лише там.', 'Your Court is in {0}. You can see your tasks from anywhere, but take and hand them in there.'),
  ('Your side has no Court yet.', 'У твоєї сторони ще немає Двору.', 'Your side has no Court yet.'),
  ('new in {0}', 'нові через {0}', 'new in {0}'),
  ('Nothing for your level yet.', 'Для твого рівня поки нічого немає.', 'Nothing for your level yet.'),
  ('Done ✓', 'Виконано ✓', 'Done ✓'),
  ('Take the task', 'Узяти завдання', 'Take the task'),
  ('{0} reputation', '{0} репутації', '{0} reputation'),
  ('{0} chance of {1}', '{0} шансу на {1}', '{0} chance of {1}'),
  ('an item for your level', 'предмет твого рівня', 'an item for your level'),
  ('{0} chance of an item', '{0} шансу на предмет', '{0} chance of an item'),
  ('Daily tasks', 'Щоденні завдання', 'Daily tasks'),
  ('Hard task of the day', 'Складне завдання дня', 'Hard task of the day'),
  ('Weekly tasks', 'Тижневі завдання', 'Weekly tasks'),
  ('Task taken. Hand it in here at the Court when it is done.', 'Завдання взято. Коли виконаєш, здай його тут, при Дворі.', 'Task taken. Hand it in here at the Court when it is done.'),
  ('The Herald enters your service in the ledger. Rewards are in your journal.', 'Герольд вписує твою службу до книги. Нагороди — у твоєму журналі.', 'The Herald enters your service in the ledger. Rewards are in your journal.'),
  ('a floor guardian in a dungeon of level 10 and up (30%), now and then any dungeon monster there (1%)', 'вартового поверху в підземеллі від 10-го рівня (30%), зрідка будь-якого монстра там (1%)', 'a floor guardian in a dungeon of level 10 and up (30%), now and then any dungeon monster there (1%)'),
  ('a guardian on floor 4 or deeper of a dungeon of level 25 and up (15%)', 'вартового на 4-му поверсі чи глибше в підземеллі від 25-го рівня (15%)', 'a guardian on floor 4 or deeper of a dungeon of level 25 and up (15%)'),
  ('the last guardian of a dungeon of level 40 and up (20%)', 'останнього вартового підземелля від 40-го рівня (20%)', 'the last guardian of a dungeon of level 40 and up (20%)'),
  ('dungeon guardians', 'вартових підземель', 'dungeon guardians'),
  ('From {0}.', 'Від {0}.', 'From {0}.'),
  ('The reward for a hard daily task, and for weekly tasks below level 25.', 'Нагорода за складне щоденне завдання, а до 25-го рівня — і за тижневі.', 'The reward for a hard daily task, and for weekly tasks below level 25.'),
  ('The reward for a weekly task from level 25.', 'Нагорода за тижневе завдання з 25-го рівня.', 'The reward for a weekly task from level 25.'),
  ('A 25% chance on a weekly task from level 40.', '25% шансу за тижневе завдання з 40-го рівня.', 'A 25% chance on a weekly task from level 40.'),
  ('Specialist Charters', 'Хартії фахівця', 'Specialist Charters'),
  ('Coming next: ranks in the profession Specialist Charters, unlocked at the Royal Court.', 'Невдовзі: ранги в Хартіях фахівця професій, які відкриваються при Королівському дворі.', 'Coming next: ranks in the profession Specialist Charters, unlocked at the Royal Court.'),
  ('The Royal Court', 'Королівський двір', 'The Royal Court'),
  ('Every capital has a new place: the Royal Court, beside the Steward''s hall (in Ashcross the Free Council). Its Herald gives tasks for the crown only to heroes of that side.', 'У кожній столиці з''явилося нове місце — Королівський двір, поруч із залою Управителя (в Ешкросі — Вільна Рада). Його Герольд дає завдання корони лише героям своєї сторони.', 'Every capital has a new place: the Royal Court, beside the Steward''s hall (in Ashcross the Free Council). Its Herald gives tasks for the crown only to heroes of that side.'),
  ('Each day the Herald offers you 3 daily tasks and 1 hard task, and each week 2 weekly tasks, picked for your level: clear your kingdom''s roads, stock the royal stores, work for the crown, beat dungeon guardians or a land ruler, reach the bottom of a dungeon and more. Days turn at midnight Kyiv time, weeks on Monday.', 'Щодня Герольд пропонує 3 щоденні завдання й 1 складне, а щотижня — 2 тижневі, підібрані під твій рівень: очистити дороги королівства, поповнити королівські склади, попрацювати на корону, здолати вартових підземель чи володаря землі, дійти до дна підземелля тощо. День змінюється опівночі за київським часом, тиждень — у понеділок.', 'Each day the Herald offers you 3 daily tasks and 1 hard task, and each week 2 weekly tasks, picked for your level: clear your kingdom''s roads, stock the royal stores, work for the crown, beat dungeon guardians or a land ruler, reach the bottom of a dungeon and more. Days turn at midnight Kyiv time, weeks on Monday.'),
  ('Take a task at the Court, do it anywhere, and hand it in there. Kill tasks count monsters in your own kingdom''s lands no more than 5 levels below you, Auto-Battle and the fast-forward for time away included. Your open tasks are also listed on the Quests tab.', 'Візьми завдання при Дворі, виконай будь-де й здай там. Завдання на вбивства рахують монстрів у землях твого королівства, не більш ніж на 5 рівнів нижчих за тебе, разом з автобоєм і перемотуванням часу, поки тебе не було. Відкриті завдання видно й на вкладці «Завдання».', 'Take a task at the Court, do it anywhere, and hand it in there. Kill tasks count monsters in your own kingdom''s lands no more than 5 levels below you, Auto-Battle and the fast-forward for time away included. Your open tasks are also listed on the Quests tab.'),
  ('Tasks pay gold and XP by your level, sometimes an item (always for weekly tasks) and a new currency, Royal Reputation: 10 for a daily task, 25 for the hard one, 100 for a weekly one. Reputation is kept per side and will open the profession Specialist Charters.', 'Завдання дають золото й досвід за твоїм рівнем, часом предмет (за тижневі — завжди) і нову валюту, Королівську репутацію: 10 за щоденне завдання, 25 за складне, 100 за тижневе. Репутація ведеться окремо для кожної сторони й відкриватиме Хартії фахівця професій.', 'Tasks pay gold and XP by your level, sometimes an item (always for weekly tasks) and a new currency, Royal Reputation: 10 for a daily task, 25 for the hard one, 100 for a weekly one. Reputation is kept per side and will open the profession Specialist Charters.'),
  ('New charter relics: Guild Cipher, Master''s Seal and Founders'' Codex. The hard task pays a Guild Cipher and weekly tasks a Master''s Seal (two Ciphers below level 25), with a chance of a Founders'' Codex from level 40. Dungeon guardians drop them too, deeper and harder dungeons the rarer ones.', 'Нові реліквії хартій: Цеховий шифр, Печатка майстра й Кодекс засновників. Складне завдання дає Цеховий шифр, тижневі — Печатку майстра (два шифри до 25-го рівня) і з 40-го рівня шанс на Кодекс засновників. Їх лишають і вартові підземель: що глибше й важче підземелля, то рідкісніші реліквії.', 'New charter relics: Guild Cipher, Master''s Seal and Founders'' Codex. The hard task pays a Guild Cipher and weekly tasks a Master''s Seal (two Ciphers below level 25), with a chance of a Founders'' Codex from level 40. Dungeon guardians drop them too, deeper and harder dungeons the rarer ones.'),
  ('The guide has a new section on the Royal Court (Kingdoms tab), and the item database says where charter relics come from.', 'У довіднику є новий розділ про Королівський двір (вкладка «Королівства»), а база предметів підказує, звідки беруться реліквії хартій.', 'The guide has a new section on the Royal Court (Kingdoms tab), and the item database says where charter relics come from.'),
  ('Charter relics', 'Реліквії хартій', 'Charter relics'),
  ('{0} Royal Reputation', '{0} Королівської репутації', '{0} Royal Reputation'),
  ('no room in your Resource Bag for the rest', 'для решти немає місця в Сумці ресурсів', 'no room in your Resource Bag for the rest'),
  ('Royal task done: {0}. Reward: {1}.', 'Королівське завдання виконано: {0}. Нагорода: {1}.', 'Royal task done: {0}. Reward: {1}.'),
  ('You find a charter relic in the dungeon: {0}.', 'Ти знаходиш у підземеллі реліквію хартії: {0}.', 'You find a charter relic in the dungeon: {0}.'),
  ('your bag was too full for the item', 'для предмета в сумці забракло місця', 'your bag was too full for the item')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.25.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (6)
with t(k, uk, src) as (values
  ('e_court_done', 'Ти вже виконав це завдання. Нові прийдуть із наступним днем чи тижнем', 'You have already done that task. New ones come with the next day or week'),
  ('e_court_have', 'У тебе вже є це завдання', 'You already have that task'),
  ('e_court_no_side', 'Двору служать лише герої, що присягнули стороні', 'Only heroes sworn to a side serve its Court'),
  ('e_court_no_task', 'Сьогодні Герольд не має для тебе такого завдання', 'The Herald has no such task for you today'),
  ('e_court_none', 'У твоєї сторони ще немає Двору', 'Your side has no Court yet'),
  ('e_court_other_side', 'Цей Двір служить іншій стороні. Твій — у місті {0}', 'This Court serves another side. Yours is in {0}')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.25.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (35)
with t(k, uk, src) as (values
  ('Guild Cipher', 'Цеховий шифр', 'Guild Cipher'),
  ('Master''s Seal', 'Печатка майстра', 'Master''s Seal'),
  ('Founders'' Codex', 'Кодекс засновників', 'Founders'' Codex'),
  ('Royal Court', 'Королівський двір', 'Royal Court'),
  ('Free Council', 'Вільна Рада', 'Free Council'),
  ('The council of the Free City meets under a roof of old banners from every side. Its Herald pays well for work no kingdom will admit it needs.', 'Рада Вільного міста засідає під дахом зі старих стягів усіх сторін. Її Герольд щедро платить за роботу, потребу в якій не визнає жодне королівство.', 'The council of the Free City meets under a roof of old banners from every side. Its Herald pays well for work no kingdom will admit it needs.'),
  ('Banners, guards in the crown''s colours and a long table of petitioners. The Herald of the crown keeps the ledger of who has served the realm.', 'Стяги, варта в кольорах корони й довгий стіл прохачів. Герольд корони веде книгу тих, хто служив державі.', 'Banners, guards in the crown''s colours and a long table of petitioners. The Herald of the crown keeps the ledger of who has served the realm.'),
  ('Clear the king''s roads', 'Очисти королівські дороги', 'Clear the king''s roads'),
  ('Travellers are robbed within sight of the walls. Win 15 fights in your kingdom''s lands against monsters no more than 5 levels below you.', 'Подорожніх грабують просто на очах у варти. Виграй 15 боїв у землях свого королівства проти монстрів, не більш ніж на 5 рівнів нижчих за тебе.', 'Travellers are robbed within sight of the walls. Win 15 fights in your kingdom''s lands against monsters no more than 5 levels below you.'),
  ('Stock the royal stores', 'Поповни королівські склади', 'Stock the royal stores'),
  ('The quartermaster''s shelves are bare. Gather 12 times anywhere: ore, timber, herbs, hides or fish.', 'Полиці інтенданта порожні. Збери ресурси 12 разів будь-де: руду, деревину, трави, шкури чи рибу.', 'The quartermaster''s shelves are bare. Gather 12 times anywhere: ore, timber, herbs, hides or fish.'),
  ('Work for the crown', 'Попрацюй на корону', 'Work for the crown'),
  ('The crown buys honest work. Start 3 crafting jobs at any workshop.', 'Корона купує чесну роботу. Почни 3 ремісничі роботи в будь-якій майстерні.', 'The crown buys honest work. Start 3 crafting jobs at any workshop.'),
  ('Feed the garrison', 'Нагодуй гарнізон', 'Feed the garrison'),
  ('Soldiers march on their stomachs. Cook 2 dishes in any kitchen or over a campfire.', 'Голодний солдат не вояк. Приготуй 2 страви на будь-якій кухні чи над багаттям.', 'Soldiers march on their stomachs. Cook 2 dishes in any kitchen or over a campfire.'),
  ('Scrap for the forges', 'Брухт для кузень', 'Scrap for the forges'),
  ('The royal forges need metal. Dismantle 5 pieces of gear you will never wear.', 'Королівським кузням потрібен метал. Розбери 5 речей спорядження, які ти ніколи не вдягнеш.', 'The royal forges need metal. Dismantle 5 pieces of gear you will never wear.'),
  ('Answer the board', 'Відгукнися на дошку', 'Answer the board'),
  ('The Watch is short of blades. Hand in 1 bounty from any Bounty Board.', 'Варті бракує мечів. Здай 1 нагороду за голову з будь-якої дошки оголошень.', 'The Watch is short of blades. Hand in 1 bounty from any Bounty Board.'),
  ('Below the realm', 'Під державою', 'Below the realm'),
  ('Something stirs under the kingdom. Beat 2 dungeon floor guardians, in any dungeon.', 'Щось ворушиться під королівством. Здолай 2 вартових поверхів у будь-якому підземеллі.', 'Something stirs under the kingdom. Beat 2 dungeon floor guardians, in any dungeon.'),
  ('A head for the gate', 'Голова над брамою', 'A head for the gate'),
  ('The crown wants a lesson taught. Beat 1 land ruler or other boss out in the world, no more than 8 levels below you.', 'Корона хоче дати урок. Здолай 1 володаря землі чи іншого боса у світі, не більш ніж на 8 рівнів нижчого за тебе.', 'The crown wants a lesson taught. Beat 1 land ruler or other boss out in the world, no more than 8 levels below you.'),
  ('Purge the marches', 'Очисти прикордоння', 'Purge the marches'),
  ('The border lands are overrun. Win 40 fights in your kingdom''s lands against monsters no more than 5 levels below you.', 'Прикордонні землі кишать нечистю. Виграй 40 боїв у землях свого королівства проти монстрів, не більш ніж на 5 рівнів нижчих за тебе.', 'The border lands are overrun. Win 40 fights in your kingdom''s lands against monsters no more than 5 levels below you.'),
  ('To the bottom', 'До самого дна', 'To the bottom'),
  ('The crown''s scholars want a map of the deep. Reach the bottom of any dungeon and beat its last guardian.', 'Учені корони хочуть мапу глибин. Дійди до дна будь-якого підземелля й здолай його останнього вартового.', 'The crown''s scholars want a map of the deep. Reach the bottom of any dungeon and beat its last guardian.'),
  ('Wardens of the deep', 'Сторожі глибин', 'Wardens of the deep'),
  ('Seal the stairs before something climbs them. Beat 10 dungeon floor guardians this week.', 'Запечатай сходи, доки ними щось не піднялося. Здолай 10 вартових поверхів підземель цього тижня.', 'Seal the stairs before something climbs them. Beat 10 dungeon floor guardians this week.'),
  ('The king''s campaign', 'Королівський похід', 'The king''s campaign'),
  ('A summer of war in one week. Win 200 fights in your kingdom''s lands against monsters no more than 5 levels below you.', 'Ціле літо війни за один тиждень. Виграй 200 боїв у землях свого королівства проти монстрів, не більш ніж на 5 рівнів нижчих за тебе.', 'A summer of war in one week. Win 200 fights in your kingdom''s lands against monsters no more than 5 levels below you.'),
  ('The royal harvest', 'Королівські жнива', 'The royal harvest'),
  ('The granaries must be full before the next siege. Gather 150 times this week.', 'Комори мають бути повні до наступної облоги. Збери ресурси 150 разів цього тижня.', 'The granaries must be full before the next siege. Gather 150 times this week.'),
  ('A royal commission', 'Королівське замовлення', 'A royal commission'),
  ('The crown orders arms for a new company. Start 25 crafting jobs this week.', 'Корона замовляє зброю для нової роти. Почни 25 ремісничих робіт цього тижня.', 'The crown orders arms for a new company. Start 25 crafting jobs this week.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.25.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
