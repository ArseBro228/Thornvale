-- 0084 (v0.13.0): Auto-Battle sessions and their summary.
-- A session runs from the moment a hero turns auto-combat on until it stops (by hand, after a defeat, or by
-- switching monster). Every auto fight in it adds to its totals: fights, wins, losses, XP, gold won and lost,
-- each item dropped (and whether auto-dismantle took it apart) and every material, essence and dismantle
-- yield that went into the Resource Bag during those fights.
-- Re-runnable.

create table if not exists public.auto_sessions (
  id           bigint generated always as identity primary key,
  character_id uuid not null references public.characters(id) on delete cascade,
  monster_id   text not null references public.monsters(id),
  monster_name text not null,
  started_at   timestamptz not null default now(),
  ended_at     timestamptz,
  end_reason   text,
  fights       int not null default 0,
  won          int not null default 0,
  lost         int not null default 0,
  fled         int not null default 0,
  ambushes     int not null default 0,
  xp           bigint not null default 0,
  gold         bigint not null default 0,
  gold_lost    bigint not null default 0,
  items        jsonb not null default '[]',
  res          jsonb not null default '{}'
);
create index if not exists auto_sessions_char on public.auto_sessions (character_id, id desc);
alter table public.auto_sessions enable row level security;
drop policy if exists auto_sessions_own on public.auto_sessions;
create policy auto_sessions_own on public.auto_sessions for select to authenticated
  using (character_id in (select id from public.characters where user_id = auth.uid()));
grant select on public.auto_sessions to authenticated;

-- Open and close sessions whenever auto_monster changes, whatever changed it.
create or replace function public.auto_session_track() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.auto_monster is not distinct from new.auto_monster then return new; end if;
  if old.auto_monster is not null then
    update public.auto_sessions set ended_at = now(),
           end_reason = case when new.auto_monster is not null then 'switched'
                             when (select b.status from public.battles b where b.character_id = new.id and b.mode = 'auto'
                                    order by b.id desc limit 1) = 'lost' then 'defeat'
                             else 'stopped' end
     where character_id = new.id and ended_at is null;
  end if;
  if new.auto_monster is not null then
    insert into public.auto_sessions (character_id, monster_id, monster_name)
    values (new.id, new.auto_monster, coalesce((select name from public.monsters where id = new.auto_monster), new.auto_monster));
  end if;
  return new;
end $$;
drop trigger if exists auto_session_track on public.characters;
create trigger auto_session_track after update of auto_monster on public.characters
  for each row execute function public.auto_session_track();

-- While an auto fight ends, remember its session so the Resource Bag can credit it.
create or replace function public.auto_session_mark() returns trigger
language plpgsql security definer set search_path = public as $$
declare sid bigint;
begin
  if new.mode = 'auto' and old.status = 'active' and new.status <> 'active' then
    select id into sid from public.auto_sessions where character_id = new.character_id and ended_at is null order by id desc limit 1;
    perform set_config('tv.auto_session', coalesce(sid::text || ':' || new.character_id::text, ''), true);
  end if;
  return new;
end $$;
drop trigger if exists aaa_auto_session_mark on public.battles;
create trigger aaa_auto_session_mark before update of status on public.battles
  for each row execute function public.auto_session_mark();

-- Last after-trigger (names fire in order): add the fight to the session, then stop crediting.
create or replace function public.auto_session_fight() returns trigger
language plpgsql security definer set search_path = public as $$
declare sid bigint; i public.inventory; t public.item_templates; it jsonb;
begin
  if new.mode <> 'auto' or old.status <> 'active' or new.status = 'active' then return null; end if;
  perform set_config('tv.auto_session', '', true);
  select id into sid from public.auto_sessions where character_id = new.character_id and ended_at is null order by id desc limit 1;
  if sid is null then return null; end if;
  if new.loot_item is not null then
    select * into t from public.item_templates where id = new.loot_item;
    select * into i from public.inventory
     where character_id = new.character_id and item_id = new.loot_item and acquired_at = now() and not equipped
     order by id desc limit 1;
    it := jsonb_build_object('id', new.loot_item, 'name', case when i.id is null then t.name else public.inv_name(i, t) end,
                             'rarity', i.rarity, 'slot', t.slot, 'salvaged', i.id is null, 'monster', new.monster_name);
  end if;
  update public.auto_sessions set
    fights = fights + 1,
    won = won + (new.status = 'won')::int,
    lost = lost + (new.status = 'lost')::int,
    fled = fled + (new.status = 'fled')::int,
    ambushes = ambushes + new.ambush::int,
    xp = xp + greatest(coalesce(new.xp, 0), 0),
    gold = gold + greatest(coalesce(new.gold, 0), 0),
    gold_lost = gold_lost + greatest(-coalesce(new.gold, 0), 0),
    items = case when it is null then items when jsonb_array_length(items) >= 300 then items else items || jsonb_build_array(it) end
  where id = sid;
  return null;
end $$;
drop trigger if exists zzz_auto_session_fight on public.battles;
create trigger zzz_auto_session_fight after update of status on public.battles
  for each row execute function public.auto_session_fight();

-- The Resource Bag credits the running auto session (materials, essence, dismantle yields).
do $$ begin
  if not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'res_add_v0129') then
    alter function public.res_add(uuid, text, integer) rename to res_add_v0129;
  end if;
end $$;
create or replace function public.res_add(cid uuid, p_res text, p_qty integer) returns integer
language plpgsql security definer set search_path = public as $$
declare n int; tag text; sid bigint;
begin
  n := public.res_add_v0129(cid, p_res, p_qty);
  tag := current_setting('tv.auto_session', true);
  if n > 0 and coalesce(tag, '') <> '' and split_part(tag, ':', 2) = cid::text then
    sid := split_part(tag, ':', 1)::bigint;
    update public.auto_sessions set res = jsonb_set(res, array[p_res], to_jsonb(coalesce((res ->> p_res)::int, 0) + n))
     where id = sid;
  end if;
  return n;
end $$;

-- My running session and the last few finished ones.
create or replace function public.auto_sessions_mine(p_limit int default 5) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(s) order by s.id desc), '[]'::jsonb) from (
    select a.* from public.auto_sessions a
     where a.character_id = (public.my_character()).id
     order by a.id desc limit least(greatest(p_limit, 1), 20)
  ) s
$$;

-- A hero already on auto when this ships gets a session from now on.
insert into public.auto_sessions (character_id, monster_id, monster_name)
select c.id, c.auto_monster, coalesce(m.name, c.auto_monster)
  from public.characters c left join public.monsters m on m.id = c.auto_monster
 where c.auto_monster is not null
   and not exists (select 1 from public.auto_sessions a where a.character_id = c.id and a.ended_at is null);

revoke all on function public.auto_session_track() from public, anon, authenticated;
revoke all on function public.auto_session_mark() from public, anon, authenticated;
revoke all on function public.auto_session_fight() from public, anon, authenticated;
revoke all on function public.res_add(uuid, text, integer) from public, anon, authenticated;
revoke all on function public.res_add_v0129(uuid, text, integer) from public, anon, authenticated;
revoke all on function public.auto_sessions_mine(int) from public, anon;
grant execute on function public.auto_sessions_mine(int) to authenticated;
