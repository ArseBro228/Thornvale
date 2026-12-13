-- v0.22.4: the game keeps the world's unchanging data (lands, places, monsters, items, skills...) on the player's
-- device, and asks the server only "has anything changed?". Until now every login downloaded all of it again
-- (about 5.5 MB in 30 requests) from a small database.
-- Re-runnable. Adds nothing a player can change: one log table, triggers that note changes, one read-only function.
--
-- How it works
--   content_changes   one row per statement that really changed a content table (insert/update/delete/truncate).
--                     Rows are only ever added, so two changes never wait for each other (no locks, no deadlocks).
--   content_revs()    { table: number of noted changes, ..., "_w": is the Wanderer's Path open for the caller }.
--                     A table's number goes up with every committed change and never repeats, so a copy kept on a
--                     device is good exactly while the number it was saved with is still the number.
--   An update that leaves every row as it was (a tick that rewrites the same values) is not a change.

create table if not exists public.content_changes (
  id   bigint generated always as identity primary key,
  name text not null,
  n    integer not null default 1,
  at   timestamptz not null default now()
);
create index if not exists content_changes_name on public.content_changes (name);
alter table public.content_changes enable row level security;
revoke all on public.content_changes from anon, authenticated;

create or replace function public.content_note_ins() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from n) then insert into public.content_changes (name) values (tg_table_name); end if;
  return null;
end $$;

create or replace function public.content_note_del() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from o) then insert into public.content_changes (name) values (tg_table_name); end if;
  return null;
end $$;

create or replace function public.content_note_upd() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  -- Compared as JSON, so any column type works; a row rewritten with the same values does not count.
  if exists (select to_jsonb(n.*) from n except select to_jsonb(o.*) from o) then
    insert into public.content_changes (name) values (tg_table_name);
  end if;
  return null;
end $$;

create or replace function public.content_note_trunc() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.content_changes (name) values (tg_table_name);
  return null;
end $$;

revoke all on function public.content_note_ins(), public.content_note_del(), public.content_note_upd(), public.content_note_trunc()
  from public, anon, authenticated;

-- Every table the client reads whole at login. A table missing on an older database is skipped.
do $$
declare t text;
begin
  foreach t in array array[
    'zones', 'zone_paths', 'regions', 'region_roads', 'city_spots', 'monsters', 'monster_traits', 'monster_moves',
    'item_templates', 'weapon_types', 'resources', 'ingredients', 'recipes', 'trainings', 'proficiencies',
    'subclasses', 'class_roles', 'perks', 'skills', 'masteries', 'sigils'
  ] loop
    continue when to_regclass('public.' || t) is null;
    execute format('drop trigger if exists content_note_ins on public.%I', t);
    execute format('drop trigger if exists content_note_upd on public.%I', t);
    execute format('drop trigger if exists content_note_del on public.%I', t);
    execute format('drop trigger if exists content_note_trunc on public.%I', t);
    execute format('create trigger content_note_ins after insert on public.%I referencing new table as n for each statement execute function public.content_note_ins()', t);
    execute format('create trigger content_note_upd after update on public.%I referencing old table as o new table as n for each statement execute function public.content_note_upd()', t);
    execute format('create trigger content_note_del after delete on public.%I referencing old table as o for each statement execute function public.content_note_del()', t);
    execute format('create trigger content_note_trunc after truncate on public.%I for each statement execute function public.content_note_trunc()', t);
    -- Every table starts with one noted change (and gets one more each time this migration is run again,
    -- which only makes devices fetch that table once more).
    insert into public.content_changes (name) values (t);
  end loop;
end $$;

create or replace function public.content_revs() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_object_agg(name, s) from (select name, sum(n) as s from public.content_changes group by name) x), '{}'::jsonb)
         || jsonb_build_object('_w', coalesce(public.wanderer_open(), false))
$$;
revoke all on function public.content_revs() from public;
grant execute on function public.content_revs() to anon, authenticated;

-- Housekeeping, for a later migration or the SQL editor: folds a table's old rows into one that carries their
-- count, so the sums above stay exactly the same while the log stays short. Rows committed meanwhile are untouched.
create or replace function public.content_changes_fold() returns integer
language plpgsql security definer set search_path = public as $$
declare folded integer := 0; r record;
begin
  for r in
    with gone as (delete from public.content_changes where at < now() - interval '1 day' returning name, n)
    select name, sum(n)::integer as s, count(*)::integer as c from gone group by name
  loop
    insert into public.content_changes (name, n, at) values (r.name, r.s, now() - interval '1 day');
    folded := folded + r.c - 1;
  end loop;
  return folded;
end $$;
revoke all on function public.content_changes_fold() from public, anon, authenticated;
