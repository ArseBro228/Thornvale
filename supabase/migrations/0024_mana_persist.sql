-- v0.4.0: mana carries over between fights.
--
-- Until now every fight started with full mana. Now the hero keeps the mana they end a fight with,
-- like HP. Outside fights mana trickles back slowly (empty to full in mana_regen_secs(), 5 minutes;
-- HP takes 2). Inside fights it still recovers 5% a turn, and Focus, Meditation and belt tonics
-- still restore it. Leveling up refills mana, like HP.
--
-- Stored on the hero like HP: characters.mana at characters.mana_updated_at. NULL means "full"
-- (every hero starts that way when this runs).
--
-- Done with triggers so battle_new/battle_conclude are not redefined:
--   * before insert on battles: the fight starts with mana_at(hero, started_at) instead of full.
--     Offline auto replay passes the replayed moment as started_at, so regen between replayed
--     fights is counted at replay time, not real time.
--   * after update of ended_at on battles: when a fight ends, its mana is written to the hero.
-- get_my_state() gains a top-level 'mana' (old body renamed get_my_state_core).

alter table public.characters
  add column mana int,                                        -- null = full
  add column mana_updated_at timestamptz not null default now();

-- Seconds for mana to refill from empty outside fights.
create or replace function public.mana_regen_secs() returns int language sql immutable as $$ select 300 $$;

-- Mana at a given moment (regen since the last stored value, capped at max mana).
create or replace function public.mana_at(cid uuid, t timestamptz) returns int
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; st record; m int; secs numeric := public.mana_regen_secs();
begin
  select * into c from public.characters where id = cid;
  if c.id is null then return 0; end if;
  select * into st from public.char_stats(cid);
  m := public.max_mana(st.intellect, c.level, c.class);
  if c.mana is null then return m; end if;
  return least(m::numeric, greatest(0, c.mana)
         + floor(least(secs, greatest(0, extract(epoch from t - c.mana_updated_at))) * m::numeric / secs))::int;
end $$;

create or replace function public.current_mana(cid uuid) returns int
language sql stable security definer set search_path = public as $$ select public.mana_at(cid, now()) $$;

-- A new fight starts with the hero's current mana (at the fight's own start time).
create or replace function public.battle_mana_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.mana := greatest(0, least(coalesce(new.max_mana, 0),
                                public.mana_at(new.character_id, coalesce(new.started_at, now()))));
  return new;
end $$;

drop trigger if exists battle_mana_on_insert on public.battles;
create trigger battle_mana_on_insert before insert on public.battles
  for each row execute function public.battle_mana_on_insert();

-- When a fight ends, the hero keeps the mana it ended with. Auto fights are replayed at
-- started_at (sync() moves ended_at there too), so regen counts from that moment.
-- If the fight leveled the hero up, mana is refilled instead (like HP).
create or replace function public.battle_mana_on_end() returns trigger
language plpgsql security definer set search_path = public as $$
declare lvl int;
begin
  select level into lvl from public.characters where id = new.character_id;
  if lvl > coalesce((new.hero ->> 'level')::int, lvl) then
    update public.characters set mana = null, mana_updated_at = now() where id = new.character_id;
  else
    update public.characters
       set mana = greatest(0, coalesce(new.mana, 0)),
           mana_updated_at = case when new.mode = 'auto' then least(now(), new.started_at) else now() end
     where id = new.character_id;
  end if;
  return new;
end $$;

drop trigger if exists battle_mana_on_end on public.battles;
create trigger battle_mana_on_end after update of ended_at on public.battles
  for each row when (old.ended_at is null and new.ended_at is not null)
  execute function public.battle_mana_on_end();

-- get_my_state(): same as before plus 'mana' (current mana with regen) and 'mana_regen_secs'.
alter function public.get_my_state() rename to get_my_state_core;
create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; s json;
begin
  s := public.get_my_state_core();
  if s is null then return null; end if;
  c := public.my_character();
  return (s::jsonb || jsonb_build_object('mana', public.current_mana(c.id),
                                         'mana_regen_secs', public.mana_regen_secs()))::json;
end $$;

-- Permissions
revoke execute on function public.get_my_state_core(), public.mana_at(uuid, timestamptz),
  public.current_mana(uuid), public.battle_mana_on_insert(), public.battle_mana_on_end()
  from public, anon, authenticated;
grant execute on function public.get_my_state() to anon, authenticated;
