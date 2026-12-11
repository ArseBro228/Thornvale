-- v0.14.9: catching up on a long night of Auto-Battle is several times faster.
--
-- sync() replays the fights a hero missed in 3 second steps (v0.11.0). By now a
-- replayed fight costs ~55 ms, and two thirds of that is char_stats(): the full
-- stat sheet (gear, perks, role, proficiencies) was worked out eight times for
-- every single fight, although it only changes when the hero levels up or the
-- worn gear changes. One step replayed just 20-50 fights, so a hero who hunted
-- all night waited minutes at the login screen (Asmodey, Invar, 2026-12-11).
--
-- Fix: while sync_core replays fights, char_stats() and perk_set() remember their
-- answer for the hero. The memory lasts ten fights at most and is dropped at once when the
-- level, the attributes, the class or the worn gear change. Outside the replay
-- nothing is remembered, so every other action works exactly as before.
-- Re-runnable.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;          -- already patched
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- 1. The real work moves to char_stats_calc() and perk_set_calc(); char_stats()
--    and perk_set() become thin fronts that can answer from memory.
do $$
declare f record; cols text;
begin
  for f in select * from (values ('char_stats', 'cs', 'authenticated, service_role'), ('perk_set', 'ps', 'service_role')) v(fn, k, who) loop
    if to_regprocedure(format('public.%s_calc(uuid)', f.fn)) is null then
      execute format('alter function public.%1$s(uuid) rename to %1$s_calc', f.fn);
    end if;
    execute format('drop function if exists public.%s(uuid)', f.fn);
    -- Same result columns as the real function, whatever they are today.
    select string_agg(format('%I %s', a.name, format_type(a.typ, null)), ', ' order by a.ord)
      into cols
      from pg_proc p,
           lateral unnest(p.proargnames, p.proallargtypes, p.proargmodes) with ordinality as a(name, typ, mode, ord)
     where p.oid = format('public.%s_calc(uuid)', f.fn)::regprocedure and a.mode = 't';
    execute format($f$
      create function public.%1$s(cid uuid)
      returns table(%2$s)
      language plpgsql stable security definer set search_path = public as $body$
      declare v text; j jsonb;
      begin
        if current_setting('tv.cs_on', true) = '1' then
          if current_setting('tv.%3$s_id', true) = cid::text then
            v := current_setting('tv.%3$s_val', true);
          end if;
          if v is not null and v <> '' then
            return query select x.* from jsonb_to_record(v::jsonb) as x(%2$s);
            return;
          end if;
          select to_jsonb(s) into j from public.%1$s_calc(cid) s;
          perform set_config('tv.%3$s_id', cid::text, true);
          perform set_config('tv.%3$s_val', j::text, true);
          return query select x.* from jsonb_to_record(j) as x(%2$s);
          return;
        end if;
        return query select * from public.%1$s_calc(cid);
      end $body$;
    $f$, f.fn, cols, f.k);
    -- Same callers as before.
    execute format('revoke all on function public.%1$s(uuid) from public, anon, authenticated', f.fn);
    execute format('grant execute on function public.%1$s(uuid) to %2$s', f.fn, f.who);
    execute format('revoke all on function public.%1$s_calc(uuid) from public, anon, authenticated', f.fn);
    execute format('grant execute on function public.%1$s_calc(uuid) to service_role', f.fn);
  end loop;
end $$;

create or replace function public.stats_forget() returns void
language sql as $$
  select set_config('tv.cs_val', '', true), set_config('tv.ps_val', '', true);
$$;

-- 2. Forget the remembered sheet the moment something it is built from changes.
create or replace function public.char_stats_forget() returns trigger
language plpgsql as $$
begin
  if current_setting('tv.cs_on', true) = '1' then
    perform public.stats_forget();
  end if;
  return null;
end $$;

drop trigger if exists zz_stats_forget on public.characters;
create trigger zz_stats_forget
  after update on public.characters
  for each row
  when ((old.level, old.str, old.agi, old.intellect, old.vit, old.dex, old.spirit, old.resolve,
         old.class, old.role, old.subclass, old.subclass2)
        is distinct from
        (new.level, new.str, new.agi, new.intellect, new.vit, new.dex, new.spirit, new.resolve,
         new.class, new.role, new.subclass, new.subclass2))
  execute function public.char_stats_forget();

create or replace function public.char_stats_forget_gear() returns trigger
language plpgsql as $$
begin
  if current_setting('tv.cs_on', true) = '1' then
    if tg_op <> 'UPDATE' then
      if coalesce(case when tg_op = 'DELETE' then old.equipped else new.equipped end, false) then
        perform public.stats_forget();
      end if;
    elsif (old.equipped or new.equipped)
      -- Wear alone changes nothing until the item breaks (or is repaired).
      and ((to_jsonb(old) - 'durability') is distinct from (to_jsonb(new) - 'durability')
           or (coalesce(old.durability, 1) > 0) is distinct from (coalesce(new.durability, 1) > 0)) then
      perform public.stats_forget();
    end if;
  end if;
  return null;
end $$;

drop trigger if exists zz_stats_forget on public.inventory;
create trigger zz_stats_forget
  after insert or update or delete on public.inventory
  for each row execute function public.char_stats_forget_gear();

-- 3. sync_core: remember during the replay only, look afresh every ten fights, and
--    build the final state from the real numbers.
select pg_temp.patch('public.sync_core()'::regprocedure,
  $a$    select * into c from public.characters where id = c.id;

    if c.action = 'travel' and c.road_ambush_at is not null$a$,
  $b$    select * into c from public.characters where id = c.id;
    -- v0.14.9: the stat sheet is remembered for ten fights at most.
    if i % 10 = 1 then
      perform set_config('tv.cs_on', '1', true);
      perform public.stats_forget();
    end if;

    if c.action = 'travel' and c.road_ambush_at is not null$b$);

select pg_temp.patch('public.sync_core()'::regprocedure,
  $a$  if fights > 0 then
    perform public.write_log(c.id, 'win', format('Auto-combat:$a$,
  $b$  perform set_config('tv.cs_on', '0', true);
  if fights > 0 then
    perform public.write_log(c.id, 'win', format('Auto-combat:$b$);
