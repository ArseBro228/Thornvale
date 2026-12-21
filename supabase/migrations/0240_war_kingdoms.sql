-- v0.33.2: kingdoms and the battle for the land, stage 5 (server part) of the war and diplomacy design (Arsen,
-- 2026-12-21). Re-runnable.
--
-- * Front pushes: a land a guild of one kingdom takes from a guild of another in a siege pushes the kingdom front
--   between the two kingdoms 10 points toward the winners (applied at the next 6-hourly front tick).
-- * More war score: a settlement of the enemy plundered +3 (at most 5 a day per side); a war contract or supply
--   contract done on a front against the kingdom of a guild you are at war with +2 (at most 10 a day per side).
-- * Bullying costs Standing: declaring war on a side with under half your heroes costs 5 Standing, 10 under a third,
--   15 under a quarter.
-- * Underdog bonus: when the attackers' heroes on the field outnumber the defenders' by more than 1.5 to 1, the
--   defenders get +10% health and damage for every further 0.5 of the ratio, up to +30%.
-- * Reinforcements: a hero of either side who reaches the land after the battle began joins at the start of every
--   10th round (rounds 11, 21, 31 and on).
-- * A siege may be declared from the land itself or from a land next to it by road.
-- * Crown soldiers: a kingdom guild defending a land against a guild of another kingdom (or an independent guild)
--   may hire up to 30 crown soldiers for that one siege, at the garrison price each. They fight as one company.
-- Player RPCs: siege_crown_hire(p_siege, p_soldiers).
-- Helpers: war_raid_score, war_contract_score, siege_boost, siege_underdog, siege_reinforce, siege_crown_ok.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('war_land_front_push', 10, 'wars: front points toward the winners when a guild takes a land from a guild of the other kingdom'),
  ('war_pts_raid', 3, 'war score: an enemy settlement plundered'),
  ('war_raid_cap', 5, 'war score: most plunders a side scores in a day'),
  ('war_pts_contract', 2, 'war score: a front contract done against the enemy''s kingdom'),
  ('war_contract_cap', 10, 'war score: most front contracts a side scores in a day'),
  ('war_bully_ratio', 2, 'wars: hero ratio above which declaring costs Standing'),
  ('war_bully_step', 5, 'wars: Standing lost per step of the ratio above war_bully_ratio'),
  ('war_bully_max', 15, 'wars: most Standing lost for a war on a much smaller side'),
  ('siege_underdog_ratio', 1.5, 'battle for the land: attacker/defender heroes above which the defenders get the underdog bonus'),
  ('siege_underdog_step', 0.1, 'battle for the land: underdog bonus per 0.5 of ratio above siege_underdog_ratio'),
  ('siege_underdog_max', 0.3, 'battle for the land: most underdog bonus'),
  ('siege_reinforce_every', 10, 'battle for the land: late heroes join at the start of every this many rounds'),
  ('crown_soldiers_max', 30, 'sieges: most crown soldiers a kingdom guild may hire for one siege'),
  ('crown_soldier_x', 1, 'sieges: crown soldier price, times the garrison price')
on conflict (key) do nothing;

alter table public.sieges add column if not exists crown_soldiers int not null default 0;

-- ---------------------------------------------------------------------------------------------------------------
-- War score from plunder and front contracts; land taken pushes the front
-- ---------------------------------------------------------------------------------------------------------------
-- The open war in which guild g fights guild t on the other side, and g's side.
create or replace function public.war_between(p_g uuid, p_t uuid) returns table (war_id bigint, side text)
language sql stable security definer set search_path = public as $$
  select w.id, x.side from public.guild_wars w
    join public.war_sides x on x.war_id = w.id and x.guild_id = p_g and x.joined_at is not null
    join public.war_sides y on y.war_id = w.id and y.guild_id = p_t and y.joined_at is not null and y.side <> x.side
   where w.status = 'open' order by w.id limit 1
$$;

-- Scores a kind of event for a side unless the side has reached its daily cap for it.
create or replace function public.war_score_capped(p_war bigint, p_side text, p_kind text, p_pts int, p_cap int, p_data jsonb) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from public.war_events where war_id = p_war and side = p_side and kind = p_kind
         and at >= date_trunc('day', now())) >= p_cap then return false; end if;
  perform public.war_score_add(p_war, p_side, p_kind, p_pts, p_data);
  return true;
end $$;

-- A hero plundered a settlement of guild p_guild.
create or replace function public.war_raid_score(p_hero uuid, p_guild uuid, p_place text) returns void
language plpgsql security definer set search_path = public as $$
declare g uuid; w record;
begin
  select guild_id into g from public.guild_members where character_id = p_hero;
  if g is null or p_guild is null or g = p_guild then return; end if;
  select * into w from public.war_between(g, p_guild);
  if w.war_id is null then return; end if;
  perform public.war_score_capped(w.war_id, w.side, 'raid', public.ct('war_pts_raid')::int, public.ct('war_raid_cap')::int,
    jsonb_build_object('hero', (select name from public.characters where id = p_hero), 'place', p_place));
end $$;

-- A hero finished a war or supply contract on a front: a point for every open war their guild fights against a
-- guild of the other kingdom of that front.
create or replace function public.war_contract_score(p_hero uuid, p_front text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; g uuid; f public.war_fronts; foe text; w record;
begin
  select * into c from public.characters where id = p_hero;
  select guild_id into g from public.guild_members where character_id = p_hero;
  select * into f from public.war_fronts where id = p_front;
  if g is null or f.id is null or c.side is null or c.side not in (f.a, f.b) then return; end if;
  foe := case when c.side = f.a then f.b else f.a end;
  for w in select ww.id as war_id, x.side from public.guild_wars ww
             join public.war_sides x on x.war_id = ww.id and x.guild_id = g and x.joined_at is not null
            where ww.status = 'open'
              and exists (select 1 from public.war_sides y join public.guilds gy on gy.id = y.guild_id
                           where y.war_id = ww.id and y.side <> x.side and y.joined_at is not null
                             and not gy.independent and gy.side = foe) loop
    perform public.war_score_capped(w.war_id, w.side, 'contract', public.ct('war_pts_contract')::int, public.ct('war_contract_cap')::int,
      jsonb_build_object('hero', c.name, 'front', f.name));
  end loop;
end $$;

-- A land taken from a guild of another kingdom pushes the front between the two kingdoms.
select pg_temp.patch('public.war_siege_done(bigint,boolean)'::regprocedure,
  $a$      perform public.glory_add(s.attacker, public.ct('glory_siege'), d);$a$,
  $b$      perform public.glory_add(s.attacker, public.ct('glory_siege'), d);
      perform public.war_push_sides(ga.side, gd.side, public.ct('war_land_front_push'))   /* v0240 fronts */
         from public.guilds ga, public.guilds gd
        where ga.id = s.attacker and gd.id = d and not ga.independent and not gd.independent
          and ga.side is not null and gd.side is not null and ga.side <> gd.side;$b$);

select pg_temp.patch('public.battle_raid_result()'::regprocedure,
  $a$    if t.kind = 'strategic' then$a$,
  $b$    perform public.war_raid_score(new.character_id, s.guild_id, s.name);   /* v0240 war score */
    if t.kind = 'strategic' then$b$);

select pg_temp.patch('public.war_kill(uuid,text)'::regprocedure,
  $a$        perform public.write_log(cid, 'info', format('War contract done on %s: the crown pays you %s gold.', f.name, k.reward));$a$,
  $b$        perform public.write_log(cid, 'info', format('War contract done on %s: the crown pays you %s gold.', f.name, k.reward));
        perform public.war_contract_score(cid, f.id);   /* v0240 war score */$b$);
select pg_temp.patch((select oid::regprocedure from pg_proc where proname = 'war_kills' and pronamespace = 'public'::regnamespace),
  $a$        perform public.write_log(cid, 'info', format('War contract done on %s: the crown pays you %s gold.', f.name, k.reward));$a$,
  $b$        perform public.write_log(cid, 'info', format('War contract done on %s: the crown pays you %s gold.', f.name, k.reward));
        perform public.war_contract_score(cid, f.id);   /* v0240 war score */$b$);
select pg_temp.patch((select oid::regprocedure from pg_proc where proname = 'food_deliver' and pronamespace = 'public'::regnamespace),
  $a$        perform public.write_log(c.id, 'info', format('Supply contract done on %s: the crown pays you %s gold.', f.name, k.reward));$a$,
  $b$        perform public.write_log(c.id, 'info', format('Supply contract done on %s: the crown pays you %s gold.', f.name, k.reward));
        perform public.war_contract_score(c.id, f.id);   /* v0240 war score */$b$);

-- Declaring war on a much smaller side costs Standing.
select pg_temp.patch('public.war_declare(uuid,text[],integer,boolean)'::regprocedure,
  $a$  update public.guilds set treasury = treasury - total::bigint where id = g.id;$a$,
  $b$  declare br numeric := (mult ->> 'a_heroes')::numeric / greatest((mult ->> 'd_heroes')::numeric, 1); lost int;   /* v0240 bullying */
  begin
    if br > public.ct('war_bully_ratio') then
      lost := least(public.ct('war_bully_max')::int, public.ct('war_bully_step')::int * (ceil(br)::int - public.ct('war_bully_ratio')::int));
      update public.guilds set standing = greatest(0, standing - lost) where id = g.id;
      perform public.guild_note(g.id, format('A war on a side with far fewer heroes than ours: Standing -%s.', lost));
    end if;
  end;
  update public.guilds set treasury = treasury - total::bigint where id = g.id;$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- The battle for the land: underdog bonus, reinforcements, crown soldiers
-- ---------------------------------------------------------------------------------------------------------------
-- A fighter made stronger by k (0.1 = +10% health and damage).
create or replace function public.siege_boost(fx jsonb, k numeric) returns jsonb
language plpgsql immutable as $$
begin
  if coalesce(k, 0) <= 0 then return fx; end if;
  fx := fx || jsonb_build_object('hp', round(coalesce((fx ->> 'hp')::numeric, 0) * (1 + k)), 'max', round(coalesce((fx ->> 'max')::numeric, 0) * (1 + k)),
                                 'atk', round(coalesce((fx ->> 'atk')::numeric, 0) * (1 + k), 2), 'magic', round(coalesce((fx ->> 'magic')::numeric, 0) * (1 + k), 2));
  if fx ? 'shp' then
    fx := fx || jsonb_build_object('shp', round((fx ->> 'shp')::numeric * (1 + k)), 'sa', round(coalesce((fx ->> 'sa')::numeric, 0) * (1 + k), 2));
  end if;
  return fx;
end $$;

-- The defenders' bonus when the attackers' heroes outnumber theirs by more than 1.5 to 1.
create or replace function public.siege_underdog(p_a int, p_d int) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare r numeric := coalesce(p_a, 0)::numeric / greatest(coalesce(p_d, 0), 1);
begin
  if r <= public.ct('siege_underdog_ratio') then return 0; end if;
  return least(public.ct('siege_underdog_max'), ceil((r - public.ct('siege_underdog_ratio')) / 0.5) * public.ct('siege_underdog_step'));
end $$;

-- True when the defending guild may hire crown soldiers for this siege: a kingdom guild against a guild of another
-- kingdom or an independent guild, before the battle starts.
create or replace function public.siege_crown_ok(s public.sieges) returns boolean
language sql stable security definer set search_path = public as $$
  select s.status = 'pending' and s.battle is null and s.defender_kind = 'guild'
     and exists (select 1 from public.guilds d, public.guilds a
                  where d.id::text = s.defender_ref and a.id = s.attacker and not d.independent and d.side is not null
                    and (a.independent or a.side is distinct from d.side))
$$;

-- Late heroes join the battle at the start of every 10th round.
create or replace function public.siege_reinforce(p public.pvp_fights) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare s public.sieges; sd text; g uuid; u uuid; fx jsonb; n int; names text[] := '{}'; ud numeric;
  wl numeric;
begin
  select * into s from public.sieges where id = p.siege_id;
  if s.id is null then return p; end if;
  ud := coalesce((p.state ->> 'ud')::numeric, 0);
  wl := case when s.garrison_max > 0 then greatest(0, least(1, s.garrison_hp::numeric / s.garrison_max)) else 0 end;
  foreach sd in array array['a', 'b'] loop
    g := case sd when 'a' then s.attacker else case when s.defender_kind = 'guild' then s.defender_ref::uuid end end;
    continue when g is null;
    foreach u in array public.siege_side_heroes(s.region, g) loop
      continue when exists (select 1 from jsonb_array_elements(p.state -> 'f') e where e ->> 'id' = u::text);
      continue when public.current_hp(u) < 1;
      update public.characters set auto_monster = null, gather_auto = false, gather_left = 0 where id = u;
      fx := public.pvp_fighter_live(u, sd);
      if (select seen_at from public.characters where id = u) < now() - public.siege_away_after() then
        fx := fx || jsonb_build_object('ai', true, 'away', true);
      end if;
      fx := public.lb_fx(fx, u);
      if sd = 'b' then
        if wl > 0 then fx := fx || jsonb_build_object('def', round(coalesce((fx ->> 'def')::numeric, 0) * (1 + public.ct('siege_wall_armor') * wl), 2)); end if;
        fx := public.siege_boost(fx, ud);
      end if;
      n := jsonb_array_length(p.state -> 'f');
      p.state := jsonb_set(p.state, '{f}', (p.state -> 'f') || jsonb_build_array(fx));
      p.state := jsonb_set(p.state, '{order}', (p.state -> 'order') || to_jsonb(n));
      if sd = 'a' then p.side_a := p.side_a || u; else p.side_b := p.side_b || u; end if;
      names := names || (fx ->> 'name');
      update public.pvp_fights set status = 'cancelled', ended_at = now()
       where status = 'pending' and (challenger = u or target = u);
      update public.characters set action = 'pvp', action_zone = location, action_ends_at = null, action_started_at = now() where id = u;
      insert into public.adventure_log (character_id, kind, body)
        values (u, 'info', 'You join the battle for the land as a reinforcement: it is your turn when your name glows.');
    end loop;
  end loop;
  if cardinality(names) > 0 then
    update public.pvp_fights set side_a = p.side_a, side_b = p.side_b where id = p.id;
    p := public.pvp_say(p, 'info', format('Reinforcements reach the field: %s.', array_to_string(names, ', ')));
  end if;
  return p;
end $$;

select pg_temp.patch('public.siege_round(public.pvp_fights)'::regprocedure,
  $a$  nf := jsonb_array_length(p.state -> 'f');$a$,
  $b$  if (p.state ->> 'round')::int > 1 and ((p.state ->> 'round')::int - 1) % greatest(1, public.ct('siege_reinforce_every')::int) = 0 then   /* v0240 */
    p := public.siege_reinforce(p);
  end if;
  nf := jsonb_array_length(p.state -> 'f');$b$);

-- The turn loop picks up fighters who joined at the start of the round.
select pg_temp.patch('public.pvp_begin(public.pvp_fights,timestamp with time zone)'::regprocedure,
  $a$      if p.siege_id is not null then p := public.siege_round(p); end if;  /* v0255 */$a$,
  $b$      if p.siege_id is not null then p := public.siege_round(p); n := jsonb_array_length(p.state -> 'order'); end if;  /* v0255, v0240 */$b$);

select pg_temp.patch('public.siege_battle(bigint)'::regprocedure,
  $a$  p public.pvp_fights; sold_n int := 0; fx jsonb; rid bigint; wl numeric; bi int;   /* v0238 */$a$,
  $b$  p public.pvp_fights; sold_n int := 0; fx jsonb; rid bigint; wl numeric; bi int;   /* v0238 */
  ud numeric := 0;   /* v0240 */$b$);
select pg_temp.patch('public.siege_battle(bigint)'::regprocedure,
  $a$  select coalesce(sum((x ->> 'soldiers')::int), 0) into sold_n from jsonb_array_elements(comps) x;$a$,
  $b$  select coalesce(sum((x ->> 'soldiers')::int), 0) into sold_n from jsonb_array_elements(comps) x;
  sold_n := sold_n + coalesce(s.crown_soldiers, 0);   /* v0240 crown soldiers */$b$);
select pg_temp.patch('public.siege_battle(bigint)'::regprocedure,
  $a$  f := f || public.siege_engines_field(s, sold_hp, sold_atk, coalesce(g.level, 1));  /* v0255 ballistae and beasts */$a$,
  $b$  if coalesce(s.crown_soldiers, 0) > 0 then   /* v0240 crown soldiers */
    f := f || jsonb_build_array(public.siege_company_fighter(jsonb_build_object('id', 0, 'name', 'the crown', 'icon', '👑', 'soldiers', s.crown_soldiers),
                                                             sold_hp, sold_atk, coalesce(g.level, 1))
                                || jsonb_build_object('id', 'crown', 'name', 'Crown soldiers'));
  end if;
  f := f || public.siege_engines_field(s, sold_hp, sold_atk, coalesce(g.level, 1));  /* v0255 ballistae and beasts */$b$);
select pg_temp.patch('public.siege_battle(bigint)'::regprocedure,
  $a$  -- The quicker move first, every round.$a$,
  $b$  -- v0240: outnumbered defenders fight harder.
  ud := public.siege_underdog(cardinality(a), cardinality(b));
  if ud > 0 then
    select jsonb_agg(case when x ->> 'side' = 'b' then public.siege_boost(x, ud) else x end order by o)
      into f from jsonb_array_elements(f) with ordinality e(x, o);
  end if;
  -- The quicker move first, every round.$b$);
select pg_temp.patch('public.siege_battle(bigint)'::regprocedure,
  $a$jsonb_build_object('f', f, 'order', ord, 'pos', 0, 'round', 1, 'dist', 0, 'actor', null)$a$,
  $b$jsonb_build_object('f', f, 'order', ord, 'pos', 0, 'round', 1, 'dist', 0, 'actor', null, 'ud', ud)$b$);
select pg_temp.patch('public.siege_battle(bigint)'::regprocedure,
  $a$  p := public.pvp_say(p, 'info', format('%s moves first.', f -> (ord ->> 0)::int ->> 'name'));$a$,
  $b$  if ud > 0 then   /* v0240 */
    p := public.pvp_say(p, 'info', format('Outnumbered, the defenders fight harder: +%s%% health and damage.', round(ud * 100)));
  end if;
  if coalesce(s.crown_soldiers, 0) > 0 then
    p := public.pvp_say(p, 'info', format('%s crown soldiers stand with the defenders.', s.crown_soldiers));
  end if;
  p := public.pvp_say(p, 'info', format('%s moves first.', f -> (ord ->> 0)::int ->> 'name'));$b$);

-- Hires crown soldiers for one siege of our land.
create or replace function public.siege_crown_hire(p_siege bigint, p_soldiers int) returns int
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); s public.sieges; mx int := public.ct('crown_soldiers_max')::int;
  extra int; cost bigint; who text;
begin
  select * into s from public.sieges where id = p_siege for update;
  if s.id is null or s.defender_kind <> 'guild' or s.defender_ref is distinct from m.guild_id::text then
    raise exception 'That siege is not against your guild' using detail = public.err_ev('e_crown_not_yours', '[]'::jsonb);
  end if;
  if not public.siege_crown_ok(s) then
    raise exception 'The crown sends soldiers only to a kingdom guild fighting another kingdom''s guild, before the battle'
      using detail = public.err_ev('e_crown_no', '[]'::jsonb);
  end if;
  if p_soldiers is null or p_soldiers <= s.crown_soldiers or p_soldiers > mx then
    raise exception 'You can have up to % crown soldiers for one siege', mx using detail = public.err_ev('e_crown_max', jsonb_build_array(mx));
  end if;
  extra := p_soldiers - s.crown_soldiers;
  cost := ceil(extra * public.soldier_upkeep() * public.ct('crown_soldier_x'))::bigint;
  update public.guilds set treasury = treasury - cost where id = m.guild_id and treasury >= cost;
  if not found then
    raise exception 'Hiring % crown soldiers costs % gold from the treasury', extra, cost
      using detail = public.err_ev('e_crown_cost', jsonb_build_array(extra, cost));
  end if;
  update public.sieges set crown_soldiers = p_soldiers where id = s.id;
  select name into who from public.characters where id = m.character_id;
  perform public.guild_note(m.guild_id, format('%s hired %s crown soldiers for the siege of %s, for %s gold.', who, extra,
    (select name from public.regions where id = s.region), cost));
  return p_soldiers;
end $$;

select pg_temp.patch('public.siege_state()'::regprocedure,
  $a$        'breached_at', s.breached_at, 'sfx', s.sfx,$a$,
  $b$        'breached_at', s.breached_at, 'sfx', s.sfx, 'crown_soldiers', s.crown_soldiers, 'crown_ok', public.siege_crown_ok(s),$b$);
select pg_temp.patch('public.siege_state()'::regprocedure,
  $a$    'quiet_now', public.siege_quiet(now() + public.siege_window()),$a$,
  $b$    'quiet_now', public.siege_quiet(now() + public.siege_window()),
    'crown_max', public.ct('crown_soldiers_max')::int, 'crown_price', ceil(public.soldier_upkeep() * public.ct('crown_soldier_x'))::int,$b$);

-- A siege may be declared from the land or from a land next to it by road.
select pg_temp.patch('public.siege_declare(text)'::regprocedure,
  $a$  if here is distinct from r.id then raise exception 'You must be in % to declare a siege on it', r.name using detail = public.err_ev('e_must_be_in_declare', jsonb_build_array(r.name)); end if;$a$,
  $b$  if here is distinct from r.id and not exists (select 1 from public.region_roads rr   /* v0240 from next door */
                                                 where rr.kind = 'road' and ((rr.a = here and rr.b = r.id) or (rr.b = here and rr.a = r.id))) then
    raise exception 'You must be in % or a land next to it by road to declare a siege on it', r.name
      using detail = public.err_ev('e_siege_near', jsonb_build_array(r.name));
  end if;$b$);

revoke all on function public.war_between(uuid, uuid), public.war_score_capped(bigint, text, text, int, int, jsonb),
  public.war_raid_score(uuid, uuid, text), public.war_contract_score(uuid, text), public.siege_boost(jsonb, numeric),
  public.siege_underdog(int, int), public.siege_crown_ok(public.sieges), public.siege_reinforce(public.pvp_fights)
  from public, anon, authenticated;
revoke all on function public.siege_crown_hire(bigint, int) from public, anon;
grant execute on function public.siege_crown_hire(bigint, int) to authenticated;

-- ---- Ukrainian (written by scripts/l10n0240/gen.mjs) ----
-- Interface, patch notes and journal lines (30)
with t(k, uk, src) as (values
  ('<strong>More war score:</strong> plundering an enemy settlement <strong>+3</strong> (at most 5 a day per side); a war or supply contract done on a front against the kingdom of a guild you are at war with <strong>+2</strong> (at most 10 a day per side).', '<strong>Більше очок війни:</strong> пограбоване вороже поселення <strong>+3</strong> (щонайбільше 5 на добу для сторони); воєнний чи постачальний контракт, виконаний на фронті проти королівства гільдії, з якою ви воюєте, <strong>+2</strong> (щонайбільше 10 на добу для сторони).', '<strong>More war score:</strong> plundering an enemy settlement <strong>+3</strong> (at most 5 a day per side); a war or supply contract done on a front against the kingdom of a guild you are at war with <strong>+2</strong> (at most 10 a day per side).'),
  ('<strong>Kingdom fronts:</strong> a land a guild takes in a siege from a guild of another kingdom pushes the front between the two kingdoms <strong>10 points</strong> toward the winners.', '<strong>Фронти королівств:</strong> земля, яку гільдія бере в облозі в гільдії іншого королівства, зсуває фронт між цими королівствами на <strong>10 очок</strong> у бік переможців.', '<strong>Kingdom fronts:</strong> a land a guild takes in a siege from a guild of another kingdom pushes the front between the two kingdoms <strong>10 points</strong> toward the winners.'),
  ('<strong>No bullying:</strong> declaring war on a side with under half your heroes costs 5 Standing, 10 under a third and 15 under a quarter.', '<strong>Без знущань:</strong> оголошення війни стороні, що має менше половини ваших героїв, коштує 5 Репутації, менше третини — 10, менше чверті — 15.', '<strong>No bullying:</strong> declaring war on a side with under half your heroes costs 5 Standing, 10 under a third and 15 under a quarter.'),
  ('<strong>Where to declare:</strong> standing in the land itself or in a land next to it by road.', '<strong>Де оголошувати:</strong> стоячи на самій землі або на сусідній землі, з’єднаній дорогою.', '<strong>Where to declare:</strong> standing in the land itself or in a land next to it by road.'),
  ('<strong>Underdog bonus:</strong> when the attackers'' heroes on the field outnumber the defenders'' by more than 1.5 to 1, the defenders get <strong>+10% health and damage</strong> for every further 0.5 of the ratio, up to +30%.', '<strong>Бонус слабшого:</strong> коли героїв-нападників на полі більше, ніж оборонців, понад 1,5 до 1, оборонці отримують <strong>+10% здоров’я й шкоди</strong> за кожні наступні 0,5 співвідношення, до +30%.', '<strong>Underdog bonus:</strong> when the attackers'' heroes on the field outnumber the defenders'' by more than 1.5 to 1, the defenders get <strong>+10% health and damage</strong> for every further 0.5 of the ratio, up to +30%.'),
  ('<strong>Reinforcements:</strong> a hero of either side who reaches the land after the battle began joins it at the start of every <strong>10th round</strong> (rounds 11, 21, 31 and on).', '<strong>Підкріплення:</strong> герой будь-якої сторони, що дістався землі після початку битви, приєднується до неї на початку кожного <strong>10-го раунду</strong> (раунди 11, 21, 31 і далі).', '<strong>Reinforcements:</strong> a hero of either side who reaches the land after the battle began joins it at the start of every <strong>10th round</strong> (rounds 11, 21, 31 and on).'),
  ('<strong>👑 Crown soldiers:</strong> a kingdom guild defending its land against a guild of another kingdom, or an independent guild, can hire up to <strong>30 crown soldiers</strong> for that one siege, at the garrison price each, until the battle begins. They fight beside the defenders as one company.', '<strong>👑 Королівські солдати:</strong> гільдія королівства, що захищає свою землю від гільдії іншого королівства чи незалежної гільдії, може найняти до <strong>30 королівських солдатів</strong> на цю одну облогу, за ціною гарнізону кожен, доки не почалася битва. Вони б’ються поруч з оборонцями як одна рота.', '<strong>👑 Crown soldiers:</strong> a kingdom guild defending its land against a guild of another kingdom, or an independent guild, can hire up to <strong>30 crown soldiers</strong> for that one siege, at the garrison price each, until the battle begins. They fight beside the defenders as one company.'),
  ('👑 Crown soldiers:', '👑 Королівські солдати:', '👑 Crown soldiers:'),
  ('👑 The crown sends soldiers to a kingdom guild fighting another kingdom''s guild: up to {0} for this siege, {1} gold each from the treasury.', '👑 Корона надсилає солдатів гільдії королівства, що б’ється з гільдією іншого королівства: до {0} на цю облогу, по {1} золота зі скарбниці за кожного.', '👑 The crown sends soldiers to a kingdom guild fighting another kingdom''s guild: up to {0} for this siege, {1} gold each from the treasury.'),
  ('Hire {0} ({1}g)', 'Найняти {0} ({1} з.)', 'Hire {0} ({1}g)'),
  ('Stand in {0} or a land next to it by road to declare a siege on it', 'Станьте на землі {0} або на сусідній землі, з’єднаній дорогою, щоб оголосити облогу', 'Stand in {0} or a land next to it by road to declare a siege on it'),
  ('{0} plundered {1}.', '{0} пограбував {1}.', '{0} plundered {1}.'),
  ('{0} finished a contract on {1}.', '{0} виконав контракт на фронті «{1}».', '{0} finished a contract on {1}.'),
  ('Kingdoms and the battle for the land', 'Королівства й битва за землю', 'Kingdoms and the battle for the land'),
  ('Kingdoms and the battle for the land, the fifth part of the new war system. A land a guild takes in a siege from a guild of another kingdom now pushes the kingdom front between the two kingdoms 10 points toward the winners.', 'Королівства й битва за землю — п’ята частина нової системи війн. Земля, яку гільдія бере в облозі в гільдії іншого королівства, тепер зсуває фронт між цими королівствами на 10 очок у бік переможців.', 'Kingdoms and the battle for the land, the fifth part of the new war system. A land a guild takes in a siege from a guild of another kingdom now pushes the kingdom front between the two kingdoms 10 points toward the winners.'),
  ('More war score: plundering a settlement of the enemy gives +3 (at most 5 a day per side), and a war or supply contract done on a front against the kingdom of a guild you are at war with gives +2 (at most 10 a day per side).', 'Більше очок війни: пограбоване поселення ворога дає +3 (щонайбільше 5 на добу для сторони), а воєнний чи постачальний контракт, виконаний на фронті проти королівства гільдії, з якою ви воюєте, дає +2 (щонайбільше 10 на добу для сторони).', 'More war score: plundering a settlement of the enemy gives +3 (at most 5 a day per side), and a war or supply contract done on a front against the kingdom of a guild you are at war with gives +2 (at most 10 a day per side).'),
  ('No glory in bullying: declaring war on a side with under half your heroes costs 5 Standing, 10 under a third and 15 under a quarter.', 'Немає слави в знущанні: оголошення війни стороні, що має менше половини ваших героїв, коштує 5 Репутації, менше третини — 10, менше чверті — 15.', 'No glory in bullying: declaring war on a side with under half your heroes costs 5 Standing, 10 under a third and 15 under a quarter.'),
  ('Underdog bonus: when the attackers'' heroes on the field outnumber the defenders'' by more than 1.5 to 1, the defenders get +10% health and damage for every further 0.5 of the ratio, up to +30%.', 'Бонус слабшого: коли героїв-нападників на полі більше, ніж оборонців, понад 1,5 до 1, оборонці отримують +10% здоров’я й шкоди за кожні наступні 0,5 співвідношення, до +30%.', 'Underdog bonus: when the attackers'' heroes on the field outnumber the defenders'' by more than 1.5 to 1, the defenders get +10% health and damage for every further 0.5 of the ratio, up to +30%.'),
  ('Reinforcements: a hero of either side who reaches the land after the battle for it began joins the battle at the start of every 10th round (rounds 11, 21, 31 and on).', 'Підкріплення: герой будь-якої сторони, що дістався землі після початку битви за неї, приєднується до битви на початку кожного 10-го раунду (раунди 11, 21, 31 і далі).', 'Reinforcements: a hero of either side who reaches the land after the battle for it began joins the battle at the start of every 10th round (rounds 11, 21, 31 and on).'),
  ('A siege can now be declared from the land itself or from a land next to it by road.', 'Облогу тепер можна оголосити з самої землі або з сусідньої землі, з’єднаної дорогою.', 'A siege can now be declared from the land itself or from a land next to it by road.'),
  ('Crown soldiers: a kingdom guild defending its land against a guild of another kingdom, or an independent guild, can hire up to 30 crown soldiers for that one siege, at the garrison price each, until the battle begins. They fight beside the defenders as one company.', 'Королівські солдати: гільдія королівства, що захищає свою землю від гільдії іншого королівства чи незалежної гільдії, може найняти до 30 королівських солдатів на цю одну облогу, за ціною гарнізону кожен, доки не почалася битва. Вони б’ються поруч з оборонцями як одна рота.', 'Crown soldiers: a kingdom guild defending its land against a guild of another kingdom, or an independent guild, can hire up to 30 crown soldiers for that one siege, at the garrison price each, until the battle begins. They fight beside the defenders as one company.'),
  ('Crown soldiers hired.', 'Королівських солдатів найнято.', 'Crown soldiers hired.'),
  ('{0} crown soldiers stand with the defenders.', 'Королівських солдатів з оборонцями: {0}.', '{0} crown soldiers stand with the defenders.'),
  ('{0} hired {1} crown soldiers for the siege of {2}, for {3} gold.', '{0} найняв королівських солдатів ({1}) для облоги {2} за {3} золота.', '{0} hired {1} crown soldiers for the siege of {2}, for {3} gold.'),
  ('A war on a side with far fewer heroes than ours: Standing -{0}.', 'Війна зі стороною, що має набагато менше героїв, ніж ми: Репутація -{0}.', 'A war on a side with far fewer heroes than ours: Standing -{0}.'),
  ('Crown soldiers', 'Королівські солдати', 'Crown soldiers'),
  ('Outnumbered, the defenders fight harder: +{0}% health and damage.', 'У меншості оборонці б’ються запекліше: +{0}% здоров’я й шкоди.', 'Outnumbered, the defenders fight harder: +{0}% health and damage.'),
  ('Reinforcements reach the field: {0}.', 'На поле прибуває підкріплення: {0}.', 'Reinforcements reach the field: {0}.'),
  ('the crown', 'корона', 'the crown'),
  ('You join the battle for the land as a reinforcement: it is your turn when your name glows.', 'Ви приєднуєтеся до битви за землю як підкріплення: ваш хід, коли ваше ім’я світиться.', 'You join the battle for the land as a reinforcement: it is your turn when your name glows.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.33.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (5)
with t(k, uk, src) as (values
  ('e_crown_cost', 'Найм королівських солдатів ({0}) коштує {1} золота зі скарбниці', 'Hiring {0} crown soldiers costs {1} gold from the treasury'),
  ('e_crown_max', 'На одну облогу можна мати до {0} королівських солдатів', 'You can have up to {0} crown soldiers for one siege'),
  ('e_crown_no', 'Корона надсилає солдатів лише гільдії королівства, що б’ється з гільдією іншого королівства, до початку битви', 'The crown sends soldiers only to a kingdom guild fighting another kingdom''s guild, before the battle'),
  ('e_crown_not_yours', 'Ця облога не проти вашої гільдії', 'That siege is not against your guild'),
  ('e_siege_near', 'Щоб оголосити облогу {0}, треба бути там або на сусідній землі, з’єднаній дорогою', 'You must be in {0} or a land next to it by road to declare a siege on it')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.33.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
