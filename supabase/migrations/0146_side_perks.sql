-- v0.20.9: the last side perks that waited for the new map, open PvP and the wars (world overhaul, stage 9).
-- Re-runnable.
--   Valdremar  own_road_pct     : roads between two Valdremar lands are 10% faster.
--   Ashcross   neutral_xp_pct / neutral_gold_pct : +10% XP and gold from monsters in the neutral lands.
--   Ashcross   war contracts    : the Ashcross war board offers a contract on any front, for neutrals only
--                                 (gold only: a neutral's kills never move a meter).
--   Sunreach   garrison_pct     : the garrison walls of Sunreach crown lands are 15% weaker in a siege.
-- The "starts later" notes on the side cards are cleared: every perk is live now.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- Ashcross: a side perk that only counts while the hero stands in the neutral lands (Ashcross's own lands).
create or replace function public.neutral_bonus(cid uuid, p_key text) returns numeric
language sql stable security definer set search_path = public as $$
  select case when rg.side = 'ashcross' then public.side_fx(cid, p_key) else 0 end
    from public.characters c join public.zones z on z.id = c.location join public.regions rg on rg.id = z.region
   where c.id = cid
$$;
revoke all on function public.neutral_bonus(uuid, text) from public, anon, authenticated;

select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  $a$* (1 + public.hn(b, 'xp_pct'))$a$,
  $b$* (1 + public.hn(b, 'xp_pct') + coalesce(public.neutral_bonus(c.id, 'neutral_xp_pct'), 0))$b$);
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  $a$* (1 + public.hn(b, 'gold_pct')) * coalesce(b.gold_share, 1));$a$,
  $b$* (1 + public.hn(b, 'gold_pct') + coalesce(public.neutral_bonus(c.id, 'neutral_gold_pct'), 0)) * coalesce(b.gold_share, 1));$b$);

-- Valdremar: faster on roads that start and end in its own lands.
select pg_temp.patch('public.journey_leg_untolled(uuid,text,timestamp with time zone)'::regprocedure,
  $a$greatest(0.5, 1 + public.side_fx(cid, 'road_pct')));  /* v0200 side */$a$,
  $b$greatest(0.5, 1 + public.side_fx(cid, 'road_pct')
           + case when c.side is not null and r.side = c.side and (select rf.side from public.regions rf where rf.id = cur) = c.side
                  then public.side_fx(cid, 'own_road_pct') else 0 end));  /* v0200 side, v0208 own roads */$b$);

-- Sunreach: weaker walls on its crown lands (guild-held lands keep their own walls).
do $$ begin
  if not exists (select 1 from pg_proc where proname = 'siege_garrison_v0208' and pronamespace = 'public'::regnamespace) then
    alter function public.siege_garrison(text, boolean) rename to siege_garrison_v0208;
  end if;
end $$;
create or replace function public.siege_garrison(p_region text, p_guild_held boolean) returns bigint
language sql stable security definer set search_path = public as $$
  select greatest(1000, round(public.siege_garrison_v0208(p_region, p_guild_held)
         * case when p_guild_held then 1
                else 1 + greatest(-0.5, coalesce((select (s.fx ->> 'garrison_pct')::numeric
                                                    from public.regions rg join public.sides s on s.id = rg.side
                                                   where rg.id = p_region), 0)) end))::bigint
$$;
revoke all on function public.siege_garrison(text, boolean) from public, anon, authenticated;
revoke all on function public.siege_garrison_v0208(text, boolean) from public, anon, authenticated;

-- Ashcross war contracts: any front, taken at the Ashcross board, paid in gold, no push.
create or replace function public.war_can_take(p_side text, f public.war_fronts) returns boolean
language sql immutable as $$ select p_side is not null and (p_side in (f.a, f.b) or p_side = 'ashcross') $$;

create or replace function public.war_take(p_front text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); f public.war_fronts; cap text;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into f from public.war_fronts where id = p_front;
  if f.id is null or not public.war_can_take(c.side, f) then
    raise exception 'Your side does not fight on that front' using detail = public.err_ev('e_war_not_your_front', '[]'::jsonb);
  end if;
  select z.id into cap from public.sides s join public.zones z on z.name = s.capital and z.city where s.id = c.side;
  if cap is null or c.location is distinct from cap then
    raise exception 'War contracts are taken at the war board in your capital' using detail = public.err_ev('e_war_at_capital', '[]'::jsonb);
  end if;
  delete from public.war_contracts where character_id = c.id and expires_at <= now();
  if exists (select 1 from public.war_contracts where character_id = c.id) then
    raise exception 'You already have a war contract' using detail = public.err_ev('e_war_have_contract', '[]'::jsonb);
  end if;
  insert into public.war_contracts (character_id, front, need, reward, expires_at)
    values (c.id, f.id, public.war_contract_need(), 20 * greatest(1, c.level), now() + interval '24 hours');
end $$;
revoke all on function public.war_take(text) from public, anon;
grant execute on function public.war_take(text) to authenticated;

create or replace function public.war_kill(cid uuid, p_zone text) returns void
language plpgsql security definer set search_path = public as $$
declare s text; f record; k public.war_contracts;
begin
  select side into s from public.characters where id = cid;
  if s is null then return; end if;
  for f in select fr.* from public.zones z join public.war_front_lands l on l.region = z.region join public.war_fronts fr on fr.id = l.front
            where z.id = p_zone and (s in (fr.a, fr.b) or s = 'ashcross') loop
    if s <> 'ashcross' then
      update public.war_fronts set pending = pending + case when f.a = s then public.war_kill_push() else -public.war_kill_push() end where id = f.id;
    end if;
    update public.war_contracts set done = done + 1 where character_id = cid and front = f.id and expires_at > now() and done < need
      returning * into k;
    if k.character_id is not null and k.done >= k.need then
      update public.characters set gold = least(2000000000, gold::bigint + k.reward)::int where id = cid;
      delete from public.war_contracts where character_id = cid;
      if s = 'ashcross' then
        perform public.write_log(cid, 'info', format('Contract done on %s: Ashcross pays you %s gold.', f.name, k.reward));
      else
        update public.war_fronts set pending = pending + case when f.a = s then public.war_contract_push() else -public.war_contract_push() end where id = f.id;
        perform public.write_log(cid, 'info', format('War contract done on %s: the crown pays you %s gold.', f.name, k.reward));
      end if;
    end if;
  end loop;
end $$;
revoke all on function public.war_kill(uuid, text) from public, anon, authenticated;

select pg_temp.patch('public.war_board()'::regprocedure,
  $a$'mine', c.side in (f.a, f.b),$a$,
  $b$'mine', c.side in (f.a, f.b), 'can_take', public.war_can_take(c.side, f),$b$);

-- The side cards: every perk is live, and Ashcross says what its board offers.
update public.sides set later = '' where later is distinct from '';
update public.sides
   set advantage = 'Free trade and rich lands: +10% XP and gold from monsters in the neutral lands, no crown tax, and the Ashcross war board offers contracts on every front, for neutrals only. Guilds are independent from day one.'
 where id = 'ashcross';
