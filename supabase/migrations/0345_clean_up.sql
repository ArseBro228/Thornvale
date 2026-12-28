-- 0345: what the big changes left behind.
--   1. The Briar King of ordinary days has the health for what heroes really do: about forty strikes of a hero alone from level 7 on (some more below), and about as many of each when they are ten.
--   2. The tools of the administrators refuse an empty field in the words of the game, and the cart of the Junk Dealer can be filled again as often as wanted.
--   3. Ten functions of things that are gone are dropped.
--   4. The minute brings the lands up to date one by one and saves each, as it does with the sieges.
-- One transaction, may be run again, no row of a player is touched.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. The king of ordinary days
-- ------------------------------------------------------------------------------------------------

insert into public.combat_tune (key, val, note) values
  ('boss_strikes', 40, 'The Briar King on ordinary days: so many strikes of everybody who struck him in the last three days (40 = twenty minutes for a hero alone).')
on conflict (key) do nothing;

-- What one strike of a hero of this level counts at least, whatever they struck with. Measured in the gear of the shops, with the skills as they come back: 36 to 228 for every level.
create or replace function public.boss_strike(p_level int) returns numeric
 language sql immutable
as $f$ select 35.0 * greatest(1, coalesce(p_level, 1)) $f$;
revoke all on function public.boss_strike(int) from public, anon, authenticated;

-- How many strikes a hero alone needs for a fall. His gold is the same for everybody up to level 35, so the lowest levels need more of them (78, 62, 52 and 44 at level 3, 4, 5 and 6): two strikes
-- a minute never bring more gold than a fight a minute. The tenth on top is the piece of gear he leaves.
create or replace function public.boss_strikes(p_level int) returns numeric
 language plpgsql stable set search_path to 'public'
as $f$
begin
  return greatest(public.ct('boss_strikes'), 2 * 1.1 * (select p.gold from public.boss_pay(p_level, 1) p) / public.fight_income(p_level));
end $f$;
revoke all on function public.boss_strikes(int) from public, anon, authenticated;

-- The health he wakes with: boss_strikes(level) strikes of everybody who struck him in the last three days, or as many as they really struck. At least as many as the strongest of them needs alone, and
-- never less than the 6,000 of his first day. What one strike of a hero does is what theirs did on average; five strikes of the least their level counts weigh in with it, so that one lucky blow says
-- little and forty say much. Every strike counts in the average, the weak ones too: however a hero mixes them, a fall takes them as many strikes in the long run.
-- What was struck in a King's Night stays out.
create or replace function public.boss_health() returns bigint
 language plpgsql stable security definer set search_path to 'public'
as $f$
begin
  return (
    select greatest(6000, coalesce(max(h.one * h.need), 0), coalesce(sum(h.one * least(h.need, h.hits)), 0))::bigint
      from (select greatest(l.least, (sum(d.damage) + 5 * l.least) / (sum(d.hits) + 5)) as one, l.need, sum(d.hits - d.night) as hits
              from public.boss_damage d join public.characters c on c.id = d.character_id
             cross join lateral (select public.boss_strike(c.level) as least, public.boss_strikes(c.level) as need) l
             where d.last_at > now() - interval '3 days' and d.hits > d.night group by c.id, l.least, l.need) h);
end $f$;
revoke all on function public.boss_health() from public, anon, authenticated;

-- The one who stands there now was made by the old measure: he is fitted at once, wounds and all (what was done to him counts as it did). A King's Night has a measure of its own.
do $$
begin
  if (public.king_tonight()).day is null then
    update public.world_boss set fitted_at = now() - interval '2 days' where id = 1;
    perform public.boss_refit();
  end if;
end $$;

-- ------------------------------------------------------------------------------------------------
-- 2. The tools of the administrators (tests/db/admin_tools.test.mjs tries every one of them)
-- ------------------------------------------------------------------------------------------------

-- An empty field is refused in the words of the game.
select pg_temp.patch('public.admin_give_item(uuid,text,int,boolean,text,text,boolean,jsonb)'::regprocedure,
  'if p_quality not in (', 'if p_quality is null or p_quality not in (');
select pg_temp.patch('public.admin_train_mount(uuid,bigint,int,int,int)'::regprocedure,
  'if least(p_gait, p_bags, p_barding) < 0', 'if num_nulls(p_gait, p_bags, p_barding) > 0 or least(p_gait, p_bags, p_barding) < 0');
select pg_temp.patch('public.admin_land_economy(text,numeric,numeric,numeric)'::regprocedure,
  'if least(p_pop, p_food) < 0', 'if num_nulls(p_pop, p_food, p_stab) > 0 or least(p_pop, p_food) < 0');
-- The cart can be filled again more than once in an hour: lots with a bid are put behind all that were put aside before.
select pg_temp.patch('public.admin_junk_restock(text)'::regprocedure,
  'set hour = h - 1, slot = slot + 1000 where',
  'set hour = h - 1, slot = slot + 1000 * (1 + coalesce((select max(o.slot) from public.junk_stock o where o.city = p_city and o.hour = h - 1), 0) / 1000) where');

-- ------------------------------------------------------------------------------------------------
-- 3. Functions of things that are gone: no page, no other function, no trigger and no job of the clock calls them
-- ------------------------------------------------------------------------------------------------

drop function if exists public.choose_second_spec(text);            -- a hero follows one specialization
drop function if exists public.set_mastery(text, boolean);          -- masteries became branches of the skill tree; those a hero has stay, and go with a reset
drop function if exists public.tavern_hire(text);                   -- companions come from the board of the tavern: tavern_hire_recruit()
drop function if exists public.tavern_hire_v0206(text);
drop function if exists public.race_fx_map(uuid);                   -- race_fx_of(race, side)
drop function if exists public.gather_odds(uuid, text, int);        -- gathering is work with a clock
drop function if exists public.work_keys();
drop function if exists public.siege_turn_secs();                   -- siege_turn_secs_of(fight)
drop function if exists public.economy_tick_all();                  -- lands_tick(), a few lands a minute
drop function if exists public.log_tail(jsonb, int);                -- fight_parts() sends the new lines only
delete from public.play_rules where fn in ('choose_second_spec', 'set_mastery', 'tavern_hire');

-- ------------------------------------------------------------------------------------------------
-- 4. The lands of a minute, one by one: whoever acts on a land waits for that land at most, never for all of them
-- ------------------------------------------------------------------------------------------------

-- The lands whose turn it is, the oldest first (0323: every five minutes while somebody of a guild that builds there plays, else every half hour).
create or replace function public.lands_due() returns text[] language sql stable security definer set search_path to 'public' as $$
  select coalesce(array_agg(d.region order by d.at nulls first, d.region), '{}') from (
    select x.region, e.updated_at as at from (select distinct region from public.settlements) x left join public.land_economy e on e.region = x.region
     where e.updated_at is null or e.updated_at < now() - interval '30 minutes'
        or (e.updated_at < now() - interval '5 minutes' and exists (select 1 from public.settlements s join public.guild_members m on m.guild_id = s.guild_id
              join public.characters c on c.id = m.character_id where s.region = x.region and c.seen_at > now() - interval '10 minutes'))
     order by e.updated_at nulls first, x.region limit 80) d
$$;

-- One land. Somebody is busy with it: it stays the oldest and comes first in the next minute.
create or replace function public.land_turn(p_region text) returns void language plpgsql security definer set search_path to 'public' set lock_timeout to '500ms' as $$
begin
  perform public.economy_tick(p_region);
exception when lock_not_available or deadlock_detected then null;
  when others then perform public.tick_fail('land ' || p_region, sqlerrm);
end $$;

-- All of them in one go: for minute_tick(), which tests and people at the desk call.
create or replace function public.lands_tick() returns void language plpgsql security definer set search_path to 'public' as $$
declare r text;
begin
  foreach r in array public.lands_due() loop perform public.land_turn(r); end loop;
end $$;

select pg_temp.patch('public.minute_run()'::regprocedure, 'rid bigint; seen bigint[]', 'rid bigint; land text; seen bigint[]');
select pg_temp.patch('public.minute_run()'::regprocedure, $a$    else
      t := clock_timestamp(); e := public.tick_try(p[2]);
    end if;$a$, $b$    elsif p[1] = 'lands' then   /* v0345 */
      t := clock_timestamp(); bad := null;
      foreach land in array public.lands_due() loop
        exit when clock_timestamp() - t > interval '20 seconds';
        e := public.tick_try(format('select public.land_turn(%L)', land));
        bad := coalesce(bad, e);
        commit;
      end loop;
      e := bad; bad := null;
    else
      t := clock_timestamp(); e := public.tick_try(p[2]);
    end if;$b$);
revoke all on function public.lands_due(), public.land_turn(text), public.lands_tick() from public, anon, authenticated;

notify pgrst, 'reload schema';
