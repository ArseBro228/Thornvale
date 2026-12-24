-- v0.40.6: firm guilds. Orders, ranks, land taxes, sieges and the lists of lands and sieges. Safe to run again.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. GLD-01: the gold set aside for the orders of a member who leaves comes back once
-- ------------------------------------------------------------------------------------------------

-- Order of locks: the hero, then the orders.
create or replace function public.guild_orders_on_leave() returns trigger language plpgsql security definer set search_path to 'public' as $f$
declare back bigint;
begin
  perform public.heroes_lock(array[old.character_id]);
  perform 1 from public.guild_orders where poster = old.character_id and guild_id = old.guild_id and status = 'open' order by id for update;
  select sum(gold - paid) into back from public.guild_orders where poster = old.character_id and guild_id = old.guild_id and status = 'open';
  update public.guild_orders set status = 'cancelled', closed_at = now() where poster = old.character_id and guild_id = old.guild_id and status = 'open';
  if back > 0 then update public.characters set gold = least(2000000000, gold::bigint + back)::int where id = old.character_id; end if;
  return old;
end $f$;

-- ------------------------------------------------------------------------------------------------
-- 2. GLD-02: a guild with members always has a leader
-- ------------------------------------------------------------------------------------------------

-- Ranks change and members go one after another. Whoever takes a hero out locks that hero first (as orders and sides do).
create or replace function public.guild_rolls(p_guild uuid) returns void language plpgsql security definer set search_path to 'public' as $f$
begin
  perform 1 from public.guild_members where guild_id = p_guild order by character_id for update;
end $f$;
revoke all on function public.guild_rolls(uuid) from public, anon, authenticated;

-- Until when this guild stands in a siege that has begun, or null.
create or replace function public.guild_siege_until(p_guild uuid) returns timestamptz language sql stable security definer set search_path to 'public' as $f$
  select max(greatest(s.ends_at, s.battle_at)) from public.sieges s
   where s.status = 'pending' and s.starts_at <= now() and (s.attacker = p_guild or (s.defender_kind = 'guild' and s.defender_ref = p_guild::text))
$f$;
revoke all on function public.guild_siege_until(uuid) from public, anon, authenticated;

select pg_temp.patch('public.guild_set_rank(uuid, text)',
$a$  select * into t from public.guild_members where character_id = p_char and guild_id = m.guild_id;$a$,
$b$  perform public.guild_rolls(m.guild_id); m := public.guild_require('leader');  /* v0406 */
  select * into t from public.guild_members where character_id = p_char and guild_id = m.guild_id;$b$);

select pg_temp.patch('public.guild_kick(uuid)',
$a$  select * into t from public.guild_members where character_id = p_char and guild_id = m.guild_id;$a$,
$b$  if exists (select 1 from public.guild_members where character_id = p_char and guild_id = m.guild_id) then perform public.heroes_lock(array[p_char]); end if;
  perform public.guild_rolls(m.guild_id); m := public.guild_require('officer');  /* v0406 */
  select * into t from public.guild_members where character_id = p_char and guild_id = m.guild_id;$b$);

-- GLD-07 stands here too: the last member stays until the end of a siege.
select pg_temp.patch('public.guild_leave()',
$a$who text; n int;
begin
  select count(*) into n from public.guild_members where guild_id = m.guild_id;$a$,
$b$who text; n int; ends timestamptz;
begin
  perform public.heroes_lock(array[m.character_id]);
  perform public.guild_rolls(m.guild_id); m := public.guild_require('member');  /* v0406 */
  select count(*) into n from public.guild_members where guild_id = m.guild_id;
  if n = 1 then   -- somebody may be joining at this moment
    perform 1 from public.guilds where id = m.guild_id for update;
    select count(*) into n from public.guild_members where guild_id = m.guild_id;
  end if;
  ends := case when n = 1 then public.guild_siege_until(m.guild_id) end;
  if ends is not null then
    raise exception 'You are the last of your guild, and it stands in a siege until % (UTC). Wait for its end', to_char(ends at time zone 'utc', 'YYYY-MM-DD HH24:MI')
      using detail = public.err_ev('e_leave_siege', jsonb_build_array(to_char(ends at time zone 'utc', 'YYYY-MM-DD HH24:MI')));
  end if;$b$);

select pg_temp.patch('public.change_side(text)',
$a$  if m.character_id is not null then
    select * into g$a$,
$b$  if m.character_id is not null then
    perform public.guild_rolls(m.guild_id);  /* v0406 */
    select gm.* into m from public.guild_members gm where gm.character_id = c.id;
  end if;
  if m.character_id is not null then
    select * into g$b$);

-- Guilds that lost their leader get one again, the way an account that is deleted hands on its guild.
do $$
declare g record; h record;
begin
  for g in select id from public.guilds x where exists (select 1 from public.guild_members where guild_id = x.id)
             and not exists (select 1 from public.guild_members where guild_id = x.id and rank = 'leader') loop
    select o.character_id, c.name into h from public.guild_members o join public.characters c on c.id = o.character_id
     where o.guild_id = g.id order by coalesce(c.banned_until > now(), false), o.rank = 'officer' desc, o.joined_at, o.character_id limit 1;
    update public.guild_members set rank = 'leader' where character_id = h.character_id;
    perform public.guild_note(g.id, format('%s now leads the guild.', h.name));
  end loop;
end $$;

-- ------------------------------------------------------------------------------------------------
-- 3. GLD-03: a land pays the same taxes however often it is worked out
-- ------------------------------------------------------------------------------------------------

-- What was less than one gold, by building.
alter table public.land_economy add column if not exists tax_rest jsonb not null default '{}'::jsonb;

select pg_temp.patch('public.economy_tick(text)', $a$made_total numeric := 0; pk text; picks text[];$a$,
$b$made_total numeric := 0; pk text; picks text[]; rest jsonb := '{}'::jsonb; rate numeric; raw numeric;  /* v0406 */$b$);
select pg_temp.patch('public.economy_tick(text)',
$a$      per_house := floor(taxes * (public.stl_numbers(s) ->> 'housing')::numeric / housing);
      if per_house > 0 then
        update public.settlements set stash = public.settlement_stash(settlements) + per_house, stash_at = now() where id = s.id;
      end if;
    end loop;
  end if;
  e.food := round(e.food, 2); e.population := round(e.population, 2); e.stability := round(e.stability, 2);$a$,
$b$      -- v0406: the part below one gold waits for the next time, and so does that of the building's own income.
      per_house := taxes * (public.stl_numbers(s) ->> 'housing')::numeric / housing + coalesce((e.tax_rest ->> s.id::text)::numeric, 0);
      rest := rest || jsonb_build_object(s.id::text, trunc(per_house - floor(per_house), 6));
      per_house := floor(per_house);
      if per_house > 0 then
        select * into s from public.settlements where id = s.id for update;
        continue when not found;
        rate := public.settlement_gold_hour(s);
        raw := rate * greatest(0, extract(epoch from now() - greatest(s.stash_at, coalesce(s.rest_until, s.stash_at)))) / 3600.0;
        update public.settlements set stash = public.settlement_stash(s) + per_house,
               stash_at = case when raw > 0 and s.stash + raw < public.settlement_stash_cap(s)
                               then now() - make_interval(secs => ((raw - floor(raw)) / rate * 3600)::float8) else now() end
         where id = s.id;
      end if;
    end loop;
    e.tax_rest := rest;
  end if;
  e.food := round(e.food, 6); e.population := round(e.population, 6); e.stability := round(e.stability, 6);$b$);
select pg_temp.patch('public.economy_tick(text)', $a$stability = e.stability, updated_at = now()$a$, $b$stability = e.stability, tax_rest = e.tax_rest, updated_at = now()$b$);

-- ------------------------------------------------------------------------------------------------
-- 4. GLD-04, 07, 12: sieges
-- ------------------------------------------------------------------------------------------------

-- Who of a guild stands where the battle will be. A list of names: whether a hero can fight is asked when the battle is called.
create or replace function public.siege_heroes(p_region text, p_guild uuid) returns setof uuid language plpgsql stable security definer set search_path to 'public' as $f$
declare sea boolean := public.guild_fx(p_guild, 'landing') > 0;
begin
  return query select c.id
    from public.guild_members gm join public.characters c on c.id = gm.character_id join public.zones z on z.id = c.location
   where gm.guild_id = p_guild
     and (z.region = p_region
          or (sea and exists (select 1 from public.region_roads rr
                               where rr.kind = 'ship' and ((rr.a = z.region and rr.b = p_region) or (rr.b = z.region and rr.a = p_region)))))
   order by c.level desc, c.name;
end $f$;

-- Those who are free to fight. Health last: it costs a whole stat sheet for each.
create or replace function public.siege_callable(p_region text, p_guild uuid) returns uuid[] language plpgsql stable security definer set search_path to 'public' as $f$
begin
  return (with near as materialized (
      select c.id, c.level, c.name from public.siege_heroes(p_region, p_guild) h join public.characters c on c.id = h
       where coalesce(c.action, '') not in ('fight', 'pvp', 'travel', 'craft', 'walk')
         and not exists (select 1 from public.battles b where b.character_id = c.id and b.ended_at is null))
    select coalesce(array_agg(n.id order by n.level desc, n.name), '{}') from near n where public.current_hp(n.id) >= 1);
end $f$;

-- Names of the field only for whom they concern: the land one stands in, and the sieges of one's own side.
select pg_temp.patch('public.siege_state()', $a$c public.characters; m public.guild_members;$a$, $b$c public.characters; m public.guild_members; here text;  /* v0406 */$b$);
select pg_temp.patch('public.siege_state()',
$a$  perform public.siege_tick();
  c := public.my_character();$a$,
$b$  c := public.my_character();
  select z.region into here from public.zones z where z.id = c.location;
  perform public.siege_tick_here(here);  /* v0406 */$b$);
select pg_temp.patch('public.siege_state()',
$a$'field', case when s.status = 'pending' then public.siege_field(s) end,$a$,
$b$'field', case when s.status = 'pending' and (s.region is not distinct from here or public.siege_side_of(s, m.guild_id) is not null) then public.siege_field(s) end,$b$);

-- One siege whose time has come is moved on: the battle begins, or the siege ends. Somebody else at it: nothing to do.
create or replace function public.siege_settle(p_id bigint) returns void language plpgsql security definer set search_path to 'public' as $f$
declare s public.sieges;
begin
  select * into s from public.sieges where id = p_id and status = 'pending' for update skip locked;
  if s.id is null then return; end if;
  if s.breached_at is not null then
    if s.battle_at <= now() and s.battle is null then perform public.siege_battle(s.id); end if;
    return;
  end if;
  if s.ends_at > now() then return; end if;
  if s.defender_kind = 'guild' and exists (select 1 from public.guilds where id::text = s.defender_ref) then   /* v0238 */
    update public.sieges set breached_at = now(), battle_at = now() where id = s.id;
    perform public.siege_battle(s.id);
  elsif s.defender_kind = 'guild' then
    perform public.siege_won(s.id, 'Nobody was left to defend the land.');   -- the guild that held it is gone
  else
    perform public.siege_lost(s.id, 'The garrison held.');
  end if;
end $f$;
revoke all on function public.siege_settle(bigint) from public, anon, authenticated;

-- The sieges whose time has come, the longest waiting first.
create or replace function public.siege_due() returns bigint[] language sql stable security definer set search_path to 'public' as $f$
  select coalesce(array_agg(s.id order by coalesce(s.battle_at, s.ends_at), s.id), '{}') from public.sieges s
   where s.status = 'pending' and s.battle is null and coalesce(case when s.breached_at is not null then s.battle_at end, s.ends_at) <= now()
     and (s.breached_at is null or s.battle_at <= now())
$f$;
revoke all on function public.siege_due() from public, anon, authenticated;

-- All of them at once: for tests and by hand. The minute gives each a commit of its own (minute_run).
create or replace function public.siege_tick() returns void language plpgsql security definer set search_path to 'public' as $f$
declare x bigint;
begin
  foreach x in array public.siege_due() loop
    begin   /* v0246 */
      perform public.siege_settle(x);
    exception when others then perform public.tick_fail('siege ' || x, sqlerrm); end;
  end loop;
end $f$;

-- What a player's own call moves on: the siege of one land.
create or replace function public.siege_tick_here(p_region text) returns void language plpgsql security definer set search_path to 'public' as $f$
declare x bigint;
begin
  for x in select s.id from public.sieges s where s.region = p_region and s.id = any (public.siege_due()) loop
    begin
      perform public.siege_settle(x);
    exception when lock_not_available or deadlock_detected then null;   -- somebody is at it: the next minute
      when others then perform public.tick_fail('siege ' || x, sqlerrm); end;
  end loop;
end $f$;
revoke all on function public.siege_tick_here(text) from public, anon, authenticated;

select pg_temp.patch('public.siege_declare(text)', $a$  perform public.siege_tick();$a$, $b$  perform public.siege_tick_here(p_region);$b$);
select pg_temp.patch('public.siege_trebuchet(text)', $a$  perform public.siege_tick();$a$, $b$  perform public.siege_tick_here(p_region);$b$);
select pg_temp.patch('public.siege_strike()',
$a$  perform public.siege_tick();
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select z.region into here from public.zones z where z.id = c.location;$a$,
$b$  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select z.region into here from public.zones z where z.id = c.location;
  perform public.siege_tick_here(here);  /* v0406 */$b$);

-- The minute: every battle for a land is saved by itself, so its heroes do not wait for the others.
select pg_temp.patch('public.minute_run()'::regprocedure,
$a$    perform public.tick_part(p[1], p[2]);
    commit;$a$,
$b$    if p[1] = 'siege' then   /* v0406 */
      t := clock_timestamp(); bad := null; seen := public.siege_due();
      foreach rid in array seen loop
        exit when clock_timestamp() - t > interval '25 seconds';
        e := public.tick_try(format('select public.siege_settle(%s)', rid));
        bad := coalesce(bad, 'siege ' || rid || ': ' || e);
        commit;
      end loop;
      perform public.tick_note('siege', t, bad);
      seen := '{}'; bad := null;
    else
      perform public.tick_part(p[1], p[2]);
    end if;
    commit;$b$);

-- News of a strike carries the new walls, so that nobody has to ask for all sieges; the shape of a building's stores is no news.
create or replace function public.rt_lands_trg() returns trigger language plpgsql security definer set search_path to 'public' as $f$
begin
  if tg_op = 'UPDATE' then   /* v0406 */
    if tg_table_name = 'sieges' then
      if to_jsonb(new) - '{garrison_hp,sfx}'::text[] = to_jsonb(old) - '{garrison_hp,sfx}'::text[] then
        perform public.rt_send('tv:sieges', 'wall', jsonb_build_object('id', new.id, 'hp', new.garrison_hp, 'sfx', new.sfx));
        return null;
      end if;
    elsif to_jsonb(new) - '{stash,stash_at,res_stash,upkeep_at}'::text[] = to_jsonb(old) - '{stash,stash_at,res_stash,upkeep_at}'::text[] then
      return null;
    end if;
  end if;
  if tg_table_name = 'sieges' then
    if coalesce(current_setting('tv.told_sieges', true), '') = '1' then return null; end if;
    perform set_config('tv.told_sieges', '1', true);
  else
    if coalesce(current_setting('tv.told_settlements', true), '') = '1' then return null; end if;
    perform set_config('tv.told_settlements', '1', true);
  end if;
  perform public.rt_send('tv:' || tg_table_name, 'news', '{}'::jsonb);
  return null;
exception when others then return null;   -- news must never stop what it tells of
end $f$;

-- GLD-07: who holds or besieges a land stays until it is decided (the last member: see guild_leave above).
select pg_temp.patch('public.guild_disband()',
$a$g public.guilds;
begin$a$,
$b$g public.guilds; ends timestamptz := public.guild_siege_until(m.guild_id);  /* v0406 */
begin
  if ends is not null then
    raise exception 'Your guild stands in a siege until % (UTC). Wait for its end', to_char(ends at time zone 'utc', 'YYYY-MM-DD HH24:MI')
      using detail = public.err_ev('e_disband_siege', jsonb_build_array(to_char(ends at time zone 'utc', 'YYYY-MM-DD HH24:MI')));
  end if;$b$);
select pg_temp.patch('public.settlement_demolish(bigint)',
$a$  if exists (select 1 from public.battles where settlement_id = s.id$a$,
$b$  if exists (select 1 from public.sieges where region = s.region and status = 'pending' and starts_at <= now()) then  /* v0406 */
    raise exception 'Not while the land is under assault' using detail = public.err_ev('e_not_while_land_under', '[]'::jsonb);
  end if;
  if exists (select 1 from public.battles where settlement_id = s.id$b$);

-- ------------------------------------------------------------------------------------------------
-- 5. GLD-05: the list of settlements only reads, and adds up a land once
-- ------------------------------------------------------------------------------------------------

-- The formulas of 0135 and later, for a caller who knows the residents already. The old names ask for them first.
create or replace function public.settlement_pop_x(p_residents numeric) returns numeric language plpgsql stable security definer set search_path to 'public' as $f$
begin return round(1 + p_residents / greatest(1, public.ct('settle_pop_per_x')), 2); end $f$;
create or replace function public.settlement_pop_mult(s public.settlements) returns numeric language plpgsql stable security definer set search_path to 'public' as $f$
begin return public.settlement_pop_x(public.settlement_residents(s)); end $f$;

create or replace function public.settlement_gold_hour(s public.settlements, p_pop numeric) returns numeric language plpgsql stable security definer set search_path to 'public' as $f$
begin
  return (select case when t.gold_hour <= 0 or t.id = 'city' then 0 else
      t.gold_hour * public.settlement_mult(s.level) * (1 + public.stl_eff(s, t, 'gold')) * p_pop end
    from public.settlement_types t where t.id = s.type);
end $f$;
create or replace function public.settlement_gold_hour(s public.settlements) returns numeric language plpgsql stable security definer set search_path to 'public' as $f$
begin return public.settlement_gold_hour(s, public.settlement_pop_mult(s)); end $f$;

create or replace function public.settlement_stash_cap(s public.settlements, p_pop numeric) returns bigint language plpgsql stable security definer set search_path to 'public' as $f$
begin
  return (select least(4e18, t.stash_cap * public.settlement_mult(s.level) * p_pop)::bigint from public.settlement_types t where t.id = s.type);
end $f$;
create or replace function public.settlement_stash_cap(s public.settlements) returns bigint language plpgsql stable security definer set search_path to 'public' as $f$
begin return public.settlement_stash_cap(s, public.settlement_pop_mult(s)); end $f$;

create or replace function public.settlement_stash(s public.settlements, p_pop numeric) returns bigint language plpgsql stable security definer set search_path to 'public' as $f$
begin
  return case when s.type = 'city' then s.stash else
    least(greatest(s.stash, public.settlement_stash_cap(s, p_pop)),
          s.stash + floor(public.settlement_gold_hour(s, p_pop) *
           greatest(0, extract(epoch from now() - greatest(s.stash_at, coalesce(s.rest_until, s.stash_at)))) / 3600.0)::bigint) end;
end $f$;
create or replace function public.settlement_stash(s public.settlements) returns bigint language plpgsql stable security definer set search_path to 'public' as $f$
begin return public.settlement_stash(s, case when s.type = 'city' then 1 else public.settlement_pop_mult(s) end); end $f$;

create or replace function public.settlement_soldiers_max(s public.settlements, p_more numeric) returns integer language plpgsql stable security definer set search_path to 'public' as $f$
begin
  return (select floor((t.max_soldiers + floor(t.max_soldiers * 0.5 * (s.level - 1))::int + floor(public.stl_eff(s, t, 'soldiers'))::int) * (1 + p_more))::int
    from public.settlement_types t where t.id = s.type);
end $f$;
create or replace function public.settlement_soldiers_max(s public.settlements) returns integer language plpgsql stable security definer set search_path to 'public' as $f$
begin return public.settlement_soldiers_max(s, public.guild_fx(s.guild_id, 'u_soldiers_max')); end $f$;   /* v0242 Barracks */

revoke all on function public.settlement_pop_x(numeric), public.settlement_gold_hour(public.settlements, numeric), public.settlement_stash_cap(public.settlements, numeric),
  public.settlement_stash(public.settlements, numeric), public.settlement_soldiers_max(public.settlements, numeric) from public, anon, authenticated;

-- The numbers of its buildings are read once; castle, tower and granary are land_castle_mult(), land_tower_mult() and land_granary_cap().
create or replace function public.land_economy_json(p_region text) returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
begin
  return (with b as materialized (
      select public.stl_numbers(s) n, public.stl_active(s) act from public.settlements s where s.region = p_region
    ), a as (
      select coalesce(sum((n ->> 'housing')::numeric), 0) housing, coalesce(sum((n ->> 'workers')::numeric) filter (where act), 0) jobs,
             coalesce(sum((n ->> 'food')::numeric) filter (where act), 0) food, 1 + coalesce(sum((n ->> 'castle')::numeric) filter (where act), 0) castle,
             1 + coalesce(sum((n ->> 'tower')::numeric) filter (where act), 0) tower, coalesce(sum((n ->> 'granary')::numeric), 0) granary from b
    )
    select jsonb_build_object('region', e.region, 'population', floor(e.population), 'food', floor(e.food), 'stability', round(e.stability),
             'housing', a.housing, 'jobs', a.jobs, 'food_hour', a.food, 'eats', round(e.population * 0.5, 1), 'castle', a.castle, 'tower', a.tower,
             'cap', round(500 + a.food * 24 + a.granary), 'state', public.land_food_state(p_region),
             'pay', public.land_food_pay(p_region), 'price', public.land_food_price(p_region), 'garrison', public.land_food_garrison(p_region),
             'granary', (select coalesce(jsonb_agg(jsonb_build_object('id', g.resource_id, 'qty', floor(g.qty)) order by g.qty * i.nourish desc), '[]'::jsonb)
                           from public.land_granary g join public.ingredients i on i.id = g.resource_id
                          where g.region = p_region and g.qty >= 1))
      from public.land_economy e, a where e.region = p_region);
end $f$;

-- A land with buildings has a row from the first one on, and its clock starts with it.
create or replace function public.settlement_economy_on_insert() returns trigger language plpgsql security definer set search_path to 'public' as $f$
begin
  insert into public.land_economy as e (region) values (new.region)
  on conflict (region) do update set updated_at = now()
     where not exists (select 1 from public.settlements s where s.region = new.region and s.id <> new.id);
  return new;
end $f$;
revoke all on function public.settlement_economy_on_insert() from public, anon, authenticated;
drop trigger if exists settlement_economy_on_insert on public.settlements;
create trigger settlement_economy_on_insert after insert on public.settlements for each row execute function public.settlement_economy_on_insert();

-- The minute works out the lands that were not looked at for five minutes, the longest waiting first. A land that somebody
-- is busy with waits for the next time (the short limit lets a player's own call go first).
create or replace function public.lands_tick() returns void language plpgsql security definer set search_path to 'public' set lock_timeout to '500ms' as $f$
declare r text;
begin
  for r in select x.region from (select distinct region from public.settlements) x left join public.land_economy e on e.region = x.region
            where e.updated_at is null or e.updated_at < now() - interval '5 minutes' order by e.updated_at nulls first, x.region limit 80 loop
    begin
      perform public.economy_tick(r);
    exception when lock_not_available or deadlock_detected then null;
      when others then perform public.tick_fail('land ' || r, sqlerrm); end;
  end loop;
end $f$;
revoke all on function public.lands_tick() from public, anon, authenticated;
select pg_temp.patch('public.tick_parts()', $a$['wars', 'select public.war_settle()']$a$,
  $b$['garrisons', 'select public.settlement_upkeep()'], ['lands', 'select public.lands_tick()'], ['wars', 'select public.war_settle()']$b$);

-- The land a hero stands in, for that hero's own look. Nobody waits: whoever is second reads what is there.
create or replace function public.economy_tick_here(p_region text) returns void language plpgsql security definer set search_path to 'public' as $f$
begin
  perform 1 from public.land_economy e where e.region = p_region and e.updated_at < now() - interval '72 seconds'
     and exists (select 1 from public.settlements where region = p_region) for update skip locked;
  if found then perform public.economy_tick(p_region); end if;
end $f$;
revoke all on function public.economy_tick_here(text) from public, anon, authenticated;

create or replace function public.settlement_state() returns jsonb language plpgsql security definer set search_path to 'public' as $f$
declare c public.characters := public.my_character(); m public.guild_members;
begin
  perform public.economy_tick_here((select region from public.zones where id = c.location));   /* v0406: the others by the minute */
  select * into m from public.guild_members where character_id = c.id;
  return jsonb_build_object(
    'server_time', now(), 'max_per_land', public.settlement_max(), 'level_max', public.settlement_level_max(),
    'upkeep', public.soldier_upkeep(), 'soldier_power', public.soldier_power(), 'rest_secs', extract(epoch from public.settlement_rest())::int,
    'site_rules', public.site_rules(),  /* v02211 sites */
    'clears', (select coalesce(jsonb_agg(jsonb_build_object('zone', k.zone, 'guild_id', k.guild_id, 'until', k.until,
                        'by', (select name from public.characters where id = k.cleared_by))), '[]'::jsonb)
                 from public.site_clears k where k.until > now()),
    'treasury', (select treasury from public.guilds where id = m.guild_id),
    'storehouse', (select coalesce(jsonb_object_agg(resource_id, qty), '{}'::jsonb) from public.guild_resources where guild_id = m.guild_id and qty > 0),
    'types', (select jsonb_agg(to_jsonb(t) order by t.sort) from public.settlement_types t),
    'lands', (select coalesce(jsonb_object_agg(r, public.land_economy_json(r)), '{}'::jsonb)
                from (select distinct region r from public.settlements) x),
    'settlements', (
      with b as materialized (   -- each building's numbers once, the housing of its land once, the guild's barracks once
        select s, public.stl_numbers(s) n from public.settlements s
      ), h as materialized (
        select (b.s).region region, sum((b.n ->> 'housing')::numeric) total from b group by 1
      ), g as materialized (
        select gg.id, gg.name, gg.tag, gg.color, public.guild_fx(gg.id, 'u_soldiers_max') more from public.guilds gg
         where gg.id in (select (b.s).guild_id from b)
      ), p as materialized (
        select b.s, b.n, case when h.total <= 0 then 0 else least(coalesce(e.population, 0), h.total) * coalesce((b.n ->> 'housing')::numeric, 0) / h.total end residents
          from b join h on h.region = (b.s).region left join public.land_economy e on e.region = (b.s).region
      ), q as materialized (
        select p.*, public.settlement_pop_x(p.residents) px from p
      )
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', (q.s).id, 'region', (q.s).region, 'guild_id', (q.s).guild_id, 'guild_name', g.name, 'guild_tag', g.tag, 'color', g.color,
        'type', (q.s).type, 'name', (q.s).name, 'x', (q.s).x, 'y', (q.s).y, 'rest_until', (q.s).rest_until, 'raids', (q.s).raids, 'built_at', (q.s).built_at,
        'stash', public.settlement_stash(q.s, q.px), 'soldiers', (q.s).soldiers, 'upkeep_at', (q.s).upkeep_at,
        'raided_now', exists (select 1 from public.battles x where x.settlement_id = (q.s).id and x.status = 'active'),
        'level', (q.s).level, 'zone', (q.s).zone, 'site', (q.s).site, 'max_soldiers', public.settlement_soldiers_max(q.s, g.more), 'guard', public.settlement_guard(q.s),
        'gold_hour', floor(public.settlement_gold_hour(q.s, q.px)),   /* v0300 population */
        'base_gold_hour', floor(t.gold_hour * public.settlement_mult((q.s).level) * (1 + public.stl_eff(q.s, t, 'gold'))),
        'pop_mult', q.px, 'residents', floor(q.residents),
        'stash_cap', case when t.id = 'city' then null else public.settlement_stash_cap(q.s, q.px) end,
        'garrison_pct', (q.n ->> 'castle')::numeric, 'upgrade_cost', public.settlement_upgrade_cost(q.s),
        'numbers', q.n, 'upgrades', (q.s).upgrades,
        'res_stash', (select coalesce(jsonb_object_agg(key, floor(value::numeric)), '{}'::jsonb) from jsonb_each_text((q.s).res_stash)),
        'improve_costs', (select coalesce(jsonb_object_agg(k, public.settlement_improve_cost(q.s, k)), '{}'::jsonb) from jsonb_object_keys(t.tracks) k),
        'policy', case when t.id = 'city' then public.city_policy(q.s) end,
        'governor', (q.s).governor, 'governor_name', (select name from public.characters where id = (q.s).governor)
      ) order by (q.s).region, (q.s).id), '[]'::jsonb)
      from q join g on g.id = (q.s).guild_id join public.settlement_types t on t.id = (q.s).type));
end $f$;

-- ------------------------------------------------------------------------------------------------
-- 6. GLD-06: an invite reaches the hero it is for
-- ------------------------------------------------------------------------------------------------

select pg_temp.patch('public.my_guild()', $a$      'my_requests', (select coalesce(jsonb_agg(jsonb_build_object('guild_id', g2.id,$a$,
$b$      'invites', (select coalesce(jsonb_agg(jsonb_build_object('guild_id', g3.id, 'name', g3.name, 'tag', g3.tag, 'color', g3.color, 'motto', g3.motto,
                    'members', (select count(*) from public.guild_members x where x.guild_id = g3.id),
                    'by', (select name from public.characters where id = i.invited_by), 'at', i.created_at) order by i.created_at desc), '[]'::jsonb)
                   from public.guild_invites i join public.guilds g3 on g3.id = i.guild_id
                  where i.character_id = c.id and i.created_at > now() - interval '1 day'),   /* v0406 */
      'my_requests', (select coalesce(jsonb_agg(jsonb_build_object('guild_id', g2.id,$b$);

select pg_temp.patch('public.guild_invite(uuid)', $a$%s invites you to join %s. Answer under "Heroes here" on the Adventure tab.$a$,
  $b$%s invites you to join %s. Answer on the Guild page, within a day.$b$);

-- A nudge, and a stamp for the heartbeat in case the nudge is lost: invites, and the guild and rank one has.
select pg_temp.patch('public.poke_trg()', $a$  elsif tg_table_name = 'friend_requests' then$a$,
$b$  elsif tg_table_name in ('guild_invites', 'guild_members') then   /* v0406 */
    perform public.poke(coalesce(new.character_id, old.character_id), 'guild');
  elsif tg_table_name = 'friend_requests' then$b$);
drop trigger if exists zz_poke on public.guild_invites;
create trigger zz_poke after insert or update or delete on public.guild_invites for each row execute function public.poke_trg();
drop trigger if exists zz_poke on public.guild_members;
create trigger zz_poke after insert or update or delete on public.guild_members for each row execute function public.poke_trg();
select pg_temp.patch('public.pulse()', $a$    'war', public.war_stamp(c.id),$a$,
$b$    'guild', concat_ws(':', coalesce((select concat_ws('/', gm.guild_id, gm.rank) from public.guild_members gm where gm.character_id = c.id), '-'),
      (select string_agg(concat_ws('/', i.guild_id, floor(extract(epoch from i.created_at))), ',' order by i.guild_id) from public.guild_invites i
        where i.character_id = c.id and i.created_at > now() - interval '1 day')),   /* v0406 */
    'war', public.war_stamp(c.id),$b$);

-- ------------------------------------------------------------------------------------------------
-- 7. GLD-08: what a siege asks for, before it is paid
-- ------------------------------------------------------------------------------------------------

-- The walls as siege_declare() would raise them now.
create or replace function public.siege_walls(p_region text) returns bigint language plpgsql stable security definer set search_path to 'public' as $f$
begin
  return (select greatest(1, round(public.siege_garrison(r.id, r.owner_kind = 'guild') * public.ct('siege_wall_x')
                 * case when public.crown_capital_side(r.id) is null then 1 else public.ct('crown_siege_wall_x') end))::bigint   /* v0238, v0244 */
            from public.regions r where r.id = p_region);
end $f$;
revoke all on function public.siege_walls(text) from public, anon, authenticated;
select pg_temp.patch('public.siege_declare(text)',
$a$  hp := greatest(1, round(public.siege_garrison(r.id, r.owner_kind = 'guild') * public.ct('siege_wall_x') * case when crown is null then 1 else public.ct('crown_siege_wall_x') end))::bigint;   /* v0238 */$a$,
$b$  hp := public.siege_walls(r.id);   /* v0406 */$b$);

-- Walls, what the caller hits for on average (the sum in siege_strike(), without engines), and how long that takes alone.
create or replace function public.siege_quote(p_region text) returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
declare c public.characters := public.my_character(); g uuid := public.guild_of(c.id); r public.regions; st record; dg uuid; hit numeric; walls bigint; cd int; secs int;
begin
  select * into r from public.regions where id = p_region;
  if c.id is null or r.id is null or not r.contestable then return null; end if;
  if r.owner_kind = 'guild' then select id into dg from public.guilds where id::text = r.owner_ref; end if;
  walls := public.siege_walls(r.id);
  select * into st from public.char_stats(c.id);
  hit := greatest(st.atk, st.matk) * 3 * (1 + least(1, greatest(0, st.crit)))
       * (1 + public.guild_fx(g, 'g_assault') * (1 - public.soft_up(public.guild_fx(dg, 'g_counter'), 0.9)))
       * (1 - public.soft_up(public.guild_fx(dg, 'g_ward') * (1 - public.soft_up(public.guild_fx(g, 'g_unbind'), 0.9)), 0.6))
       * case when public.charter_any(c.id, 'breaker') > 0 then 2 else 1 end;
  cd := greatest(5, extract(epoch from public.siege_cooldown()) - public.guild_fx(g, 'g_haste'))::int;
  secs := case when public.crown_capital_side(r.id) is null then extract(epoch from public.siege_window())::int else public.ct('crown_siege_min')::int * 60 end;
  return jsonb_build_object('region', r.id, 'battle', dg is not null, 'walls', walls, 'hit', greatest(1, round(hit))::bigint, 'every', cd, 'secs', secs,
    'strikes', ceil(walls / greatest(1, round(hit)))::bigint, 'most', secs / cd + 1);
end $f$;
revoke all on function public.siege_quote(text) from public, anon, authenticated;
grant execute on function public.siege_quote(text) to authenticated;

-- Against monsters and kingdoms there is no battle: the walls fall in time, or the siege is lost. The guild and the world read that.
select pg_temp.patch('public.siege_declare(text)',
$a$  perform public.guild_note(g.id, format('%s declared a siege on %s. The battle for the land begins in %s minutes: strike the walls until then.', c.name, r.name, (extract(epoch from win) / 60)::int));
  perform public.system_chat(format('%s [%s] has declared a siege on %s, held by %s. The battle begins in %s minutes.',
    g.name, g.tag, r.name, coalesce(r.owner_name, 'no one'), (extract(epoch from win) / 60)::int));$a$,
$b$  if r.owner_kind = 'guild' and exists (select 1 from public.guilds where id::text = r.owner_ref) then   /* v0406 */
    perform public.guild_note(g.id, format('%s declared a siege on %s. The battle for the land begins in %s minutes: strike the walls until then.', c.name, r.name, (extract(epoch from win) / 60)::int));
    perform public.system_chat(format('%s [%s] has declared a siege on %s, held by %s. The battle begins in %s minutes.',
      g.name, g.tag, r.name, coalesce(r.owner_name, 'no one'), (extract(epoch from win) / 60)::int));
  else
    perform public.guild_note(g.id, format('%s declared a siege on %s. Break its walls within %s minutes, or the siege is lost: go there and strike.', c.name, r.name, (extract(epoch from win) / 60)::int));
    perform public.system_chat(format('%s [%s] has declared a siege on %s, held by %s. The walls must fall within %s minutes.',
      g.name, g.tag, r.name, coalesce(r.owner_name, 'no one'), (extract(epoch from win) / 60)::int));
  end if;$b$);

-- GLD-11: a siege begins at once, so it could never be called off.
drop function if exists public.siege_cancel();

-- ------------------------------------------------------------------------------------------------
-- 8. SRV-02, SRV-06, SRV-08
-- ------------------------------------------------------------------------------------------------

-- A place that goes is forgotten by the guilds founded there and by the heroes busy in it.
do $$
begin
  if (select confdeltype from pg_constraint where conname = 'guilds_founded_in_fkey' and conrelid = 'public.guilds'::regclass) is distinct from 'n' then
    alter table public.guilds drop constraint if exists guilds_founded_in_fkey;
    alter table public.guilds add constraint guilds_founded_in_fkey foreign key (founded_in) references public.zones(id) on delete set null;
  end if;
  if (select confdeltype from pg_constraint where conname = 'characters_action_zone_fkey' and conrelid = 'public.characters'::regclass) is distinct from 'n' then
    alter table public.characters drop constraint if exists characters_action_zone_fkey;
    alter table public.characters add constraint characters_action_zone_fkey foreign key (action_zone) references public.zones(id) on delete set null;
  end if;
end $$;

-- What lies in a guild's storehouse is for its members: settlement_state() and city_works() show it to them.
drop policy if exists "guild storehouse is public" on public.guild_resources;
revoke select on public.guild_resources from anon, authenticated;

-- The other guilds: members, lands, alliances and what stands between them and us are read once, not once for each guild.
do $$
declare src text := pg_get_functiondef('public.diplo_state()'::regprocedure); a int; b int;
  head constant text := $q$'guilds', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id$q$; tail constant text := 'from public.guilds x where x.id <> g.id));';
begin
  if position('/* v0406 */' in src) > 0 then return; end if;
  a := position(head in src); b := position(tail in src);
  if a = 0 or b < a then raise exception 'patch: diplo_state'; end if;
  execute left(src, a - 1) || $q$'guilds', (   /* v0406 */
      with mem as materialized (select guild_id, count(*) n from public.guild_members group by 1),
      land as materialized (select r.owner_ref, count(*) n from public.regions r where r.owner_kind = 'guild' group by 1),
      foe as materialized (select distinct y.guild_id from public.guild_wars w join public.war_sides x on x.war_id = w.id and x.guild_id = g.id and x.joined_at is not null
                             join public.war_sides y on y.war_id = w.id and y.joined_at is not null and y.side <> x.side where w.status <> 'ended'),
      pact as materialized (select case when p.a = g.id then p.b else p.a end gid from public.guild_pacts p where (p.a = g.id or p.b = g.id) and p.ends_at > now()),
      truce as materialized (select case when t.a = g.id then t.b else t.a end gid from public.guild_truces t where (t.a = g.id or t.b = g.id) and t.until > now()),
      front as materialized (select case when f.a = g.side then f.b else f.a end side from public.war_fronts f where not g.independent and (f.a = g.side or f.b = g.side))
      select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'tag', x.tag, 'color', x.color,
                 'side', x.side, 'independent', x.independent, 'standing', x.standing,
                 'members', coalesce(mem.n, 0), 'lands', coalesce(land.n, 0), 'alliance', al.name,
                 'relation', case when x.id in (select guild_id from foe) then 'war' when am.alliance_id = aid then 'allied'   -- as guild_relation()
                                  when x.id in (select gid from pact) then 'pact' when x.id in (select gid from truce) then 'truce' else 'neutral' end,
                 'stars', public.guild_stars(x.glory),
                 'same_crown', not g.independent and not x.independent and g.side is not null and g.side = x.side,   /* v0245 */
                 'front_clash', not x.independent and x.side is not null and x.side in (select side from front))   -- as diplo_front_clash()
               order by coalesce(land.n, 0) desc, x.name), '[]'::jsonb)
                 from public.guilds x left join mem on mem.guild_id = x.id left join land on land.owner_ref = x.id::text
                 left join public.alliance_members am on am.guild_id = x.id left join public.alliances al on al.id = am.alliance_id
                where x.id <> g.id));$q$ || substr(src, b + length(tail));
end $$;

-- ------------------------------------------------------------------------------------------------
-- 9. Ukrainian
-- ------------------------------------------------------------------------------------------------
with t(k, uk, src) as (values
  ('🏗 Build in {0}', '🏗 Будувати: {0}', '🏗 Build in {0}'),
  ('🏗 Build there', '🏗 Будувати там', '🏗 Build there'),
  ('Garrison (the walls)', 'Гарнізон (стіни)', 'Garrison (the walls)'),
  ('Lands held:', 'Землі гільдії:', 'Lands held:'),
  ('You are invited', 'Вас запрошують', 'You are invited'),
  ('{0} · from {1}{2}', '{0} · запрошує {1}{2}', '{0} · from {1}{2}'),
  ('soldiers in {0}. In a battle for the land they all fight beside you.', 'солдатів ({0}). У битві за землю всі вони б’ються поруч із вами.', 'soldiers in {0}. In a battle for the land they all fight beside you.'),
  ('member|members', 'учасник|учасники|учасників|учасника', 'member|members'),
  ('An invite stands for a day. You can answer it from anywhere.', 'Запрошення діє добу. Відповісти на нього можна звідусіль.', 'An invite stands for a day. You can answer it from anywhere.'),
  ('🛡 {0} invites you to join {1} [{2}]', '🛡 {0} запрошує вас до гільдії {1} [{2}]', '🛡 {0} invites you to join {1} [{2}]'),
  ('⚑ {0} belongs to your guild now', '⚑ {0}: тепер це земля вашої гільдії', '⚑ {0} belongs to your guild now'),
  ('Give gold to the treasury, then build there: buildings bring gold and goods, and soldiers guard the land.', 'Внесіть золото до скарбниці, а тоді будуйте там: будівлі дають золото й товари, а солдати стережуть землю.', 'Give gold to the treasury, then build there: buildings bring gold and goods, and soldiers guard the land.'),
  ('City till {0} gold ·', 'Міська каса: {0} золота ·', 'City till {0} gold ·'),
  ('The treasury is short. Members give gold on the Guild page, under Treasury.', 'У скарбниці замало золота. Учасники вносять його на сторінці гільдії, у розділі «Скарбниця».', 'The treasury is short. Members give gold on the Guild page, under Treasury.'),
  ('Guilds are companies of adventurers. Members share a guild chat and a storehouse, besiege the lands of the valley, hold them, and raise farms, mines, castles and whole cities in them. An officer who stands where you stand can also invite you: the invite comes to this page, and you can answer it from anywhere.', 'Гільдії — це товариства шукачів пригод. Учасники мають спільний чат і склад, беруть землі долини в облогу, тримають їх і зводять там ферми, шахти, замки й цілі міста. Офіцер, який стоїть там, де й ви, може вас запросити: запрошення з’явиться на цій сторінці, і відповісти на нього можна звідусіль.', 'Guilds are companies of adventurers. Members share a guild chat and a storehouse, besiege the lands of the valley, hold them, and raise farms, mines, castles and whole cities in them. An officer who stands where you stand can also invite you: the invite comes to this page, and you can answer it from anywhere.'),
  ('A guild''s land can be besieged only in a war that claims it. 30 minutes after the siege is declared, the battle for the land begins against its defenders and the soldiers stationed there; strike the walls until then.', 'Землю гільдії можна облягати лише у війні з претензією на неї. Через 30 хвилин після оголошення облоги почнеться битва за землю проти її оборонців і солдатів, що там стоять; доти бийте по стінах.', 'A guild''s land can be besieged only in a war that claims it. 30 minutes after the siege is declared, the battle for the land begins against its defenders and the soldiers stationed there; strike the walls until then.'),
  ('No war is needed for this land, and no battle is fought for it. Declare the siege, go there and strike the walls once a minute. If they fall within 30 minutes, the land and everything in it belong to your guild at once. If they stand, the siege is lost.', 'Для цієї землі не потрібна війна, і битви за неї не буде. Оголосіть облогу, прийдіть туди й раз на хвилину бийте по стінах. Якщо вони впадуть за 30 хвилин, земля з усім, що на ній є, одразу стане вашою. Якщо встоять, облогу програно.', 'No war is needed for this land, and no battle is fought for it. Declare the siege, go there and strike the walls once a minute. If they fall within 30 minutes, the land and everything in it belong to your guild at once. If they stand, the siege is lost.'),
  ('Everyone of both sides standing in {0} when the countdown ends is called to a live, hand-played battle: the more heroes play, the shorter each turn (23 seconds for one, 8 for four). Heroes who are away fight on instinct until they come back. No more soldiers can be hired.', 'Кожного з обох сторін, хто стоїть на землі {0}, коли скінчиться відлік, кличуть до живої битви, яку ведуть вручну: що більше героїв грає, то коротший кожен хід (23 секунди для одного, 8 для чотирьох). Ті, кого немає, б’ються інстинктивно, доки не повернуться. Наймати нових солдатів більше не можна.', 'Everyone of both sides standing in {0} when the countdown ends is called to a live, hand-played battle: the more heroes play, the shorter each turn (23 seconds for one, 8 for four). Heroes who are away fight on instinct until they come back. No more soldiers can be hired.'),
  ('🧱 Walls {0} · your strike about {1}, once in {2} · {3} for it.', '🧱 Стіни: {0} · ваш удар: близько {1}, раз на {2} · часу на це: {3}.', '🧱 Walls {0} · your strike about {1}, once in {2} · {3} for it.'),
  ('What is left of them when the time is up shields the defenders.', 'Те, що від них лишиться, коли вийде час, захищатиме оборонців.', 'What is left of them when the time is up shields the defenders.'),
  ('Alone you do not break them in time: it takes {0} heroes like you, striking from the first minute to the last.', 'Наодинці ви не встигнете їх пробити: потрібно таких героїв, як ви: {0}, і бити треба від першої хвилини до останньої.', 'Alone you do not break them in time: it takes {0} heroes like you, striking from the first minute to the last.'),
  ('Alone you break them in about {0}.', 'Наодинці ви проб’єте їх приблизно за {0}.', 'Alone you break them in about {0}.'),
  ('⚠ You need {0} to get there, longer than the siege lasts. Go there first, then declare it.', '⚠ Дорога туди забере {0}, це довше за саму облогу. Спершу прийдіть туди, а тоді оголошуйте.', '⚠ You need {0} to get there, longer than the siege lasts. Go there first, then declare it.'),
  ('You need {0} to get there, and the time runs from the declaration on.', 'Дорога туди забере {0}, а час спливає від самого оголошення.', 'You need {0} to get there, and the time runs from the declaration on.'),
  ('Siege declared on {0}. Break its walls within {1}.', 'Облогу оголошено: {0}. Пробийте стіни, поки не сплив час: {1}.', 'Siege declared on {0}. Break its walls within {1}.'),
  ('Declare a siege on {0} for {1} gold? {2} will be warned.', 'Оголосити облогу ({0}) за {1} золота? Володаря попередять: {2}.', 'Declare a siege on {0} for {1} gold? {2} will be warned.'),
  ('The battle for the land begins in {0} minutes: until then strike the walls, because what is left of them shields the defenders.', 'Битва за землю почнеться через {0} хв: доти бийте по стінах, бо те, що від них лишиться, захищатиме оборонців.', 'The battle for the land begins in {0} minutes: until then strike the walls, because what is left of them shields the defenders.'),
  ('Its walls must fall within {0} minutes, or the siege is lost and the gold with it.', 'Стіни мають упасти за {0} хв, інакше облогу програно, а золото втрачено.', 'Its walls must fall within {0} minutes, or the siege is lost and the gold with it.'),
  ('They are too strong for you alone: it takes {0} heroes like you.', 'Для вас одного вони заміцні: потрібно таких героїв, як ви: {0}.', 'They are too strong for you alone: it takes {0} heroes like you.'),
  ('Mind the way: you need {0} to get there, longer than the siege lasts.', 'Зважте на дорогу: вона забере {0}, це довше за саму облогу.', 'Mind the way: you need {0} to get there, longer than the siege lasts.'),
  ('Buildings make gold and goods for up to 3 days without a visit. Sieges run on their own clock: 30 minutes from the declaration to the battle for the land, or to the end of a siege of a ruler''s land.', 'Будівлі дають золото й товари до 3 днів без відвідин. Облоги йдуть за власним годинником: 30 хвилин від оголошення до битви за землю або до кінця облоги, якщо земля належить володарю.', 'Buildings make gold and goods for up to 3 days without a visit. Sieges run on their own clock: 30 minutes from the declaration to the battle for the land, or to the end of a siege of a ruler''s land.'),
  ('<strong>Invite to party:</strong> the same invite as typing their name in the Party panel. <strong>Invite to guild:</strong> leaders and officers can invite heroes without a guild. The invite comes up on their screen at once, stands on their Guild page for a day, and they can answer it from anywhere.', '<strong>Запросити до загону:</strong> те саме, що ввести ім’я на панелі загону. <strong>Запросити до гільдії:</strong> ватажок і офіцери можуть запрошувати героїв без гільдії. Запрошення одразу з’являється в них на екрані, добу стоїть на їхній сторінці гільдії, і відповісти на нього можна звідусіль.', '<strong>Invite to party:</strong> the same invite as typing their name in the Party panel. <strong>Invite to guild:</strong> leaders and officers can invite heroes without a guild. The invite comes up on their screen at once, stands on their Guild page for a day, and they can answer it from anywhere.'),
  ('<strong>Sieges:</strong> any guild, even a guild of one, can take a land from its ruler, or from another guild during a war that claims it. An officer or the leader, standing in that land or in one next to it by road, declares a siege from the World map (1,000 gold, paid by them; a siege cannot be called off). Before you pay, the land''s panel shows how strong its walls are, how hard you strike, and how many heroes like you it takes. Every land and province can be besieged except Hearthmoor Vale, so a guild can grow its realm one province at a time.', '<strong>Облоги:</strong> будь-яка гільдія, навіть з одного героя, може забрати землю в її володаря або в іншої гільдії під час війни з претензією на неї. Офіцер чи ватажок, стоячи на цій землі або на сусідній, з’єднаній дорогою, оголошує облогу з мапи світу (1 000 золота, платить він сам; скасувати облогу не можна). Ще до оплати панель землі показує, які міцні її стіни, як сильно ви б’єте і скільки таких героїв, як ви, потрібно. Облягати можна кожну землю й провінцію, крім долини Гартмур, тож гільдія може розширювати володіння провінція за провінцією.', '<strong>Sieges:</strong> any guild, even a guild of one, can take a land from its ruler, or from another guild during a war that claims it. An officer or the leader, standing in that land or in one next to it by road, declares a siege from the World map (1,000 gold, paid by them; a siege cannot be called off). Before you pay, the land''s panel shows how strong its walls are, how hard you strike, and how many heroes like you it takes. Every land and province can be besieged except Hearthmoor Vale, so a guild can grow its realm one province at a time.'),
  ('<strong>A ruler''s land</strong> (or one held by no guild) must have its walls broken inside the 30 minutes: then the land and all its places go to the besieging guild at once; otherwise the siege fails. No battle is fought for it. The time runs from the declaration on, so be there before you declare.', '<strong>Землю володаря</strong> (або землю без гільдії) треба пробити протягом 30 хвилин: тоді земля з усіма її місцями одразу переходить до гільдії-облягача; інакше облога зазнає невдачі. Битви за неї не буває. Час спливає від самого оголошення, тож спершу прийдіть туди, а тоді оголошуйте.', '<strong>A ruler''s land</strong> (or one held by no guild) must have its walls broken inside the 30 minutes: then the land and all its places go to the besieging guild at once; otherwise the siege fails. No battle is fought for it. The time runs from the declaration on, so be there before you declare.'),
  ('If a guild that holds land disbands, the land goes back to its old ruler. While a guild stands in a siege it cannot be disbanded, and its last member cannot leave.', 'Якщо гільдія, що тримає землю, розпускається, земля повертається до колишнього володаря. Поки гільдія в облозі, її не можна розпустити, а останній учасник не може вийти.', 'If a guild that holds land disbands, the land goes back to its old ruler. While a guild stands in a siege it cannot be disbanded, and its last member cannot leave.'),
  ('{0} [{1}] has declared a siege on {2}, held by {3}. The walls must fall within {4} minutes.', '{0} [{1}] оголошує облогу: {2}, володар — {3}. Стіни мають упасти за {4} хв.', '{0} [{1}] has declared a siege on {2}, held by {3}. The walls must fall within {4} minutes.'),
  ('{0} declared a siege on {1}. Break its walls within {2} minutes, or the siege is lost: go there and strike.', '{0} оголошує облогу: {1}. Пробийте стіни за {2} хв, інакше облогу програно: ідіть туди й бийте.', '{0} declared a siege on {1}. Break its walls within {2} minutes, or the siege is lost: go there and strike.'),
  ('{0} invites you to join {1}. Answer on the Guild page, within a day.', '{0} запрошує вас до гільдії {1}. Відповісти можна на сторінці гільдії протягом доби.', '{0} invites you to join {1}. Answer on the Guild page, within a day.'),
  ('Firm Guilds', 'Міцні гільдії', 'Firm Guilds'),
  ('An invite to a guild comes up on your screen at once, wherever you are. For a day you also find it on the Guild page.', 'Запрошення до гільдії одразу з’являється на екрані, де б ви не були. Ще добу воно чекає на сторінці гільдії.', 'An invite to a guild comes up on your screen at once, wherever you are. For a day you also find it on the Guild page.'),
  ('Before you declare a siege, you see how strong the walls are, how hard you strike and how many heroes it takes. You are warned when the way there is longer than the siege.', 'Перш ніж оголосити облогу, ви бачите, які міцні стіни, як сильно ви б’єте і скільки героїв потрібно. Якщо дорога туди довша за облогу, гра попередить.', 'Before you declare a siege, you see how strong the walls are, how hard you strike and how many heroes it takes. You are warned when the way there is longer than the siege.'),
  ('Sieges now say what decides them: for a ruler''s land the walls must fall in time, for a guild''s land a battle is fought.', 'Облоги тепер кажуть, що їх вирішує: на землі володаря стіни мають упасти вчасно, а за землю гільдії йде битва.', 'Sieges now say what decides them: for a ruler''s land the walls must fall in time, for a guild''s land a battle is fought.'),
  ('On a phone the siege card stands at the top of the open panel, with its button right under the name.', 'На телефоні картка облоги стоїть угорі відкритої панелі, а її кнопка — одразу під назвою.', 'On a phone the siege card stands at the top of the open panel, with its button right under the name.'),
  ('When your guild takes a land, a card shows the next steps: the treasury and the list of buildings. The names of your lands on the Guild page open them on the map.', 'Коли гільдія бере землю, картка показує наступні кроки: скарбницю та список будівель. Назви ваших земель на сторінці гільдії відкривають їх на мапі.', 'When your guild takes a land, a card shows the next steps: the treasury and the list of buildings. The names of your lands on the Guild page open them on the map.'),
  ('Buildings of a guild earn every coin they should: nothing is lost in rounding, however often somebody looks.', 'Будівлі гільдії заробляють кожну належну монету: заокруглення більше нічого не з’їдає, хоч би як часто на них дивилися.', 'Buildings of a guild earn every coin they should: nothing is lost in rounding, however often somebody looks.'),
  ('A guild always has a leader. Guilds that had none got one: the highest rank, then the longest in the guild.', 'Гільдія завжди має ватажка. Гільдії, що лишилися без нього, отримали нового: найвищого за рангом, а серед рівних — того, хто в гільдії найдовше.', 'A guild always has a leader. Guilds that had none got one: the highest rank, then the longest in the guild.'),
  ('Lands and sieges load much faster, and you see the walls fall strike by strike.', 'Землі й облоги завантажуються значно швидше, а стіни тануть на очах, удар за ударом.', 'Lands and sieges load much faster, and you see the walls fall strike by strike.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.40.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (1)
with t(k, uk, src) as (values
  ('e_disband_siege', 'Ваша гільдія в облозі до {0} (UTC). Дочекайтеся її кінця', 'Your guild stands in a siege until {0} (UTC). Wait for its end')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.40.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
