-- 0345: what the big changes left behind.
--   1. The Briar King of ordinary days has the health for what heroes really do: about forty strikes of a hero alone, whatever the level, and about as many of each when they are ten.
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
