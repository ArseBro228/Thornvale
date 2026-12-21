-- v0.33.5: founding a kingdom, stage 6b of the war and diplomacy design (Arsen, 2026-12-21: "can someone create own
-- Kingdom and Capital in it?", "let's flesh it out", and "we mustn't destroy all cities of the guild, we just must
-- choose which of them will be a capital of the new kingdom"). Re-runnable.
--
-- The road to a crown:
-- * Royal charter: the guild is independent and its Royal charter (Guild Hall tier 5) is switched on.
-- * The realm: the guild holds at least 8 lands joined by roads, one of them with a guild city of its own. The
--   leader picks which of the guild's cities becomes the capital; its other cities stay as they are (towns of
--   the kingdom).
-- * Proclamation: the leader pays 100,000 gold from the treasury and the Crown regalia (rare materials, from the
--   storehouse first, then the leader's bag), names the kingdom and picks one royal edict (an advantage paired with
--   a drawback, as the six kingdoms have). The whole server is told.
-- * Coronation, 7 days: the realm must hold. Meanwhile any guild may declare war on the founders without the new-land
--   shield and without the outnumber surcharge. If the realm drops below 8 joined lands or loses the capital's land,
--   the coronation fails and half the gold is lost. The leader may also give it up (half back).
-- * Crowning on day 7: the kingdom is born as a new side (kind 'crown'). The royal guild swears to it and its
--   members' heroes become its citizens for free. At most 2 player kingdoms (crowned or being crowned) at a time.
-- Later (stage 6c): other heroes joining through the Harbourmaster, vassals, crown treasury and upkeep, fronts with
-- the old kingdoms, the War of the crown and the fall of a kingdom. Until then a crown kingdom cannot be picked by
-- other heroes.
-- Player RPCs: kingdom_state(), kingdom_proclaim(p_name, p_capital, p_edict), kingdom_abandon().
-- Helpers: realm_lands(guild, region), kingdom_settle(), kingdom_crown(founding), kingdom_fail(founding, why).

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('crown_lands_min', 8, 'kingdoms: lands joined by roads a guild must hold to found a kingdom'),
  ('crown_gold', 100000, 'kingdoms: gold to proclaim a kingdom'),
  ('crown_days', 7, 'kingdoms: days of coronation before the crowning'),
  ('crown_max', 2, 'kingdoms: most player kingdoms (crowned or being crowned) at a time'),
  ('crown_refund', 0.5, 'kingdoms: share of the gold given back when a coronation fails or is given up')
on conflict (key) do nothing;

-- The Crown regalia: materials, first guesses.
create table if not exists public.kingdom_regalia (
  resource_id text primary key references public.resources(id),
  qty bigint not null
);
alter table public.kingdom_regalia enable row level security;
drop policy if exists kingdom_regalia_read on public.kingdom_regalia;
create policy kingdom_regalia_read on public.kingdom_regalia for select using (true);
insert into public.kingdom_regalia (resource_id, qty) values ('ingot_10', 30), ('plank_10', 30), ('ingot_5', 60)
on conflict (resource_id) do nothing;

-- Royal edicts: one advantage and its drawback, a little milder than the old kingdoms'.
create table if not exists public.kingdom_edicts (
  id text primary key,
  name text not null,
  advantage text not null,
  drawback text not null,
  fx jsonb not null,
  sort int not null default 0
);
alter table public.kingdom_edicts enable row level security;
drop policy if exists kingdom_edicts_read on public.kingdom_edicts;
create policy kingdom_edicts_read on public.kingdom_edicts for select using (true);
insert into public.kingdom_edicts (id, name, advantage, drawback, fx, sort) values
  ('forge', 'Edict of the Forge', 'Crafting about 10% faster.', 'Travel on roads between lands 10% slower.',
   '{"craft_speed": 0.10, "road_pct": 0.10}', 1),
  ('harvest', 'Edict of the Harvest', 'Gathering yields 10% more.', '5% less gold from monsters.',
   '{"gather_pct": 0.10, "gold_pct": -0.05}', 2),
  ('market', 'Edict of the Market', 'Shop prices -5% and auction listing fees a quarter lower.', '-5% HP in open-world PvP and sieges.',
   '{"shop_pct": -0.05, "auction_fee_mult": 0.75, "pvp_hp_pct": -0.05}', 3),
  ('shield', 'Edict of the Shield', '+3% damage and HP in open-world PvP and siege battles.', 'Shop prices +10%.',
   '{"pvp_pct": 0.03, "shop_pct": 0.10}', 4),
  ('roads', 'Edict of the Roads', 'Travel 10% faster on the kingdom''s own roads.', 'Smith upgrades 10% dearer.',
   '{"own_road_pct": -0.10, "smith_pct": 0.10}', 5),
  ('mercy', 'Edict of Mercy', 'Healing power +8%.', '5% less gold from monsters.',
   '{"heal_pow": 0.08, "gold_pct": -0.05}', 6)
on conflict (id) do nothing;

alter table public.sides drop constraint if exists sides_kind_check;
alter table public.sides add constraint sides_kind_check check (kind = any (array['kingdom', 'neutral', 'crown']));
alter table public.sides add column if not exists royal_guild uuid references public.guilds(id) on delete set null;
alter table public.sides add column if not exists founded_at timestamptz;
alter table public.sides add column if not exists capital_settlement bigint;
alter table public.sides add column if not exists edict text;

create table if not exists public.kingdom_foundings (
  id bigint generated always as identity primary key,
  guild_id uuid not null references public.guilds(id) on delete cascade,
  name text not null,
  capital bigint not null,
  capital_region text not null,
  edict text not null references public.kingdom_edicts(id),
  gold bigint not null,
  started_at timestamptz not null default now(),
  ends_at timestamptz not null,
  status text not null default 'coronation' check (status in ('coronation', 'crowned', 'failed', 'abandoned')),
  ended_at timestamptz,
  reason text,
  side_id text
);
create unique index if not exists kingdom_foundings_one on public.kingdom_foundings (guild_id) where status = 'coronation';
alter table public.kingdom_foundings enable row level security;
drop policy if exists kingdom_foundings_read on public.kingdom_foundings;
create policy kingdom_foundings_read on public.kingdom_foundings for select using (true);

-- ---------------------------------------------------------------------------------------------------------------
-- The realm
-- ---------------------------------------------------------------------------------------------------------------
-- The guild's lands joined by roads to this land (itself included), or empty when the guild does not hold it.
create or replace function public.realm_lands(p_guild uuid, p_region text) returns text[]
language plpgsql stable security definer set search_path = public as $$
declare out text[];
begin
  with recursive held as (
    select id from public.regions where owner_kind = 'guild' and owner_ref = p_guild::text
  ), comp(id) as (
    select p_region where p_region in (select id from held)
    union
    select case when rr.a = comp.id then rr.b else rr.a end
      from comp join public.region_roads rr on rr.kind = 'road' and (rr.a = comp.id or rr.b = comp.id)
     where (case when rr.a = comp.id then rr.b else rr.a end) in (select id from held)
  )
  select coalesce(array_agg(id order by id), '{}') into out from comp;
  return out;
end $$;

-- How far the guild is on the road to a crown, for the panel and the proclamation.
create or replace function public.kingdom_reqs(g public.guilds, p_capital bigint, c public.characters) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cap public.settlements; realm text[] := '{}'; n_crowns int; k record; short jsonb := '[]'::jsonb; have bigint;
begin
  select * into cap from public.settlements where id = p_capital and guild_id = g.id and type = 'city';
  if cap.id is null then
    select * into cap from public.settlements s where s.guild_id = g.id and s.type = 'city'
     order by cardinality(public.realm_lands(g.id, s.region)) desc, s.id limit 1;
  end if;
  if cap.id is not null then realm := public.realm_lands(g.id, cap.region); end if;
  select count(*) into n_crowns from (
    select id from public.sides where kind = 'crown'
    union all select id::text from public.kingdom_foundings where status = 'coronation') x;
  for k in select r.resource_id, r.qty, x.name from public.kingdom_regalia r join public.resources x on x.id = r.resource_id loop
    have := coalesce((select qty from public.guild_resources where guild_id = g.id and resource_id = k.resource_id), 0)
          + coalesce((select qty from public.character_resources where character_id = c.id and resource_id = k.resource_id), 0);
    short := short || jsonb_build_array(jsonb_build_object('id', k.resource_id, 'name', k.name, 'qty', k.qty, 'have', have));
  end loop;
  return jsonb_build_object(
    'independent', coalesce(g.independent, false),
    'charter', public.guild_upgrade_on(g.id, 'royal_charter'),
    'capital', cap.id, 'capital_name', cap.name, 'capital_region', cap.region,
    'realm', cardinality(realm), 'realm_lands', to_jsonb(realm), 'lands_min', public.ct('crown_lands_min')::int,
    'gold', public.ct('crown_gold')::bigint, 'treasury', g.treasury,
    'regalia', short,
    'crowns', n_crowns, 'crowns_max', public.ct('crown_max')::int,
    'royal', exists (select 1 from public.sides where royal_guild = g.id),
    'busy', exists (select 1 from public.kingdom_foundings where guild_id = g.id and status = 'coronation'));
end $$;

create or replace function public.kingdom_state() returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters; m public.guild_members; g public.guilds;
begin
  perform public.kingdom_settle();
  c := public.my_character();
  if c.id is null then return null; end if;
  select * into m from public.guild_members where character_id = c.id;
  select * into g from public.guilds where id = m.guild_id;
  return jsonb_build_object(
    'guild', g.id, 'rank', m.rank, 'days', public.ct('crown_days')::int, 'refund', public.ct('crown_refund'),
    'reqs', case when g.id is not null then public.kingdom_reqs(g, null, c) end,
    'cities', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'region', s.region,
                 'region_name', r.name, 'realm', cardinality(public.realm_lands(g.id, s.region))) order by s.name), '[]'::jsonb)
                 from public.settlements s join public.regions r on r.id = s.region where s.guild_id = g.id and s.type = 'city'),
    'edicts', (select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'name', e.name, 'advantage', e.advantage, 'drawback', e.drawback)
                 order by e.sort), '[]'::jsonb) from public.kingdom_edicts e),
    'mine', (select to_jsonb(f) || jsonb_build_object('capital_name', s.name,
                      'realm', cardinality(public.realm_lands(f.guild_id, f.capital_region)))
               from public.kingdom_foundings f left join public.settlements s on s.id = f.capital
              where f.guild_id = g.id order by f.id desc limit 1),
    'coronations', (select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'name', f.name, 'guild', x.id, 'guild_name', x.name,
                       'tag', x.tag, 'ends_at', f.ends_at, 'capital_region', f.capital_region) order by f.ends_at), '[]'::jsonb)
                      from public.kingdom_foundings f join public.guilds x on x.id = f.guild_id where f.status = 'coronation'),
    'kingdoms', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'capital', s.capital, 'founded_at', s.founded_at,
                    'guild', x.id, 'guild_name', x.name, 'tag', x.tag, 'advantage', s.advantage, 'drawback', s.drawback) order by s.founded_at), '[]'::jsonb)
                   from public.sides s left join public.guilds x on x.id = s.royal_guild where s.kind = 'crown'));
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Proclamation
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.kingdom_proclaim(p_name text, p_capital bigint, p_edict text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('leader'); c public.characters; g public.guilds; r jsonb;
  nm text := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g')); e public.kingdom_edicts; cap public.settlements;
  k record; have_s bigint; take_s bigint; gold bigint := public.ct('crown_gold')::bigint; fid bigint;
begin
  c := public.my_character();
  select * into g from public.guilds where id = m.guild_id for update;
  r := public.kingdom_reqs(g, p_capital, c);
  if (r ->> 'royal')::boolean then
    raise exception 'Your guild already rules a kingdom' using detail = public.err_ev('e_crown_royal', '[]'::jsonb);
  end if;
  if (r ->> 'busy')::boolean then
    raise exception 'Your guild''s coronation is already under way' using detail = public.err_ev('e_crown_busy', '[]'::jsonb);
  end if;
  if not (r ->> 'independent')::boolean then
    raise exception 'Only an independent guild can found a kingdom' using detail = public.err_ev('e_crown_independent', '[]'::jsonb);
  end if;
  if not (r ->> 'charter')::boolean then
    raise exception 'Your guild needs the Royal charter from a Guild Hall' using detail = public.err_ev('e_crown_charter', '[]'::jsonb);
  end if;
  if (r ->> 'crowns')::int >= (r ->> 'crowns_max')::int then
    raise exception 'There can be at most % player kingdoms at a time', r ->> 'crowns_max'
      using detail = public.err_ev('e_crown_max', jsonb_build_array((r ->> 'crowns_max')::int));
  end if;
  select * into cap from public.settlements where id = p_capital and guild_id = g.id and type = 'city';
  if cap.id is null or not exists (select 1 from public.regions where id = cap.region and owner_kind = 'guild' and owner_ref = g.id::text) then
    raise exception 'Pick one of your guild''s cities, in a land your guild holds, as the capital'
      using detail = public.err_ev('e_crown_city', '[]'::jsonb);
  end if;
  if (r ->> 'realm')::int < (r ->> 'lands_min')::int then
    raise exception 'The realm needs % lands joined by roads to the capital; it has %', r ->> 'lands_min', r ->> 'realm'
      using detail = public.err_ev('e_crown_lands', jsonb_build_array((r ->> 'lands_min')::int, (r ->> 'realm')::int));
  end if;
  if length(nm) < 3 or length(nm) > 30 or nm !~ '^[[:alpha:]][[:alpha:] ''-]*$' then
    raise exception 'A kingdom''s name is 3 to 30 letters' using detail = public.err_ev('e_crown_name', '[]'::jsonb);
  end if;
  if exists (select 1 from public.sides where lower(name) = lower(nm))
     or exists (select 1 from public.kingdom_foundings where lower(name) = lower(nm) and status in ('coronation', 'crowned')) then
    raise exception 'There is already a kingdom called %', nm using detail = public.err_ev('e_crown_name_taken', jsonb_build_array(nm));
  end if;
  select * into e from public.kingdom_edicts where id = p_edict;
  if e.id is null then raise exception 'Pick a royal edict' using detail = public.err_ev('e_crown_edict', '[]'::jsonb); end if;
  if g.treasury < gold then
    raise exception 'Proclaiming a kingdom costs % gold from the guild treasury', gold
      using detail = public.err_ev('e_crown_gold', jsonb_build_array(gold));
  end if;
  for k in select x ->> 'name' as name, (x ->> 'qty')::bigint as qty, (x ->> 'have')::bigint as have from jsonb_array_elements(r -> 'regalia') x loop
    if k.have < k.qty then
      raise exception 'The Crown regalia need % %; the storehouse and your bag hold %', k.qty, k.name, k.have
        using detail = public.err_ev('e_crown_regalia', jsonb_build_array(k.qty, k.name, k.have));
    end if;
  end loop;
  -- Pay: the storehouse first, then the leader's bag.
  for k in select resource_id, qty from public.kingdom_regalia loop
    select coalesce((select qty from public.guild_resources where guild_id = g.id and resource_id = k.resource_id for update), 0) into have_s;
    take_s := least(have_s, k.qty);
    if take_s > 0 then update public.guild_resources set qty = qty - take_s where guild_id = g.id and resource_id = k.resource_id; end if;
    if k.qty - take_s > 0 then perform public.res_take(c.id, k.resource_id, (k.qty - take_s)::int); end if;
  end loop;
  update public.guilds set treasury = treasury - gold where id = g.id;
  insert into public.kingdom_foundings (guild_id, name, capital, capital_region, edict, gold, ends_at)
  values (g.id, nm, cap.id, cap.region, e.id, gold, now() + make_interval(days => public.ct('crown_days')::int))
  returning id into fid;
  perform public.guild_note(g.id, format('%s proclaimed the Kingdom of %s with %s as its capital. The coronation takes %s days: hold %s lands joined by roads to the capital until then.',
    c.name, nm, cap.name, public.ct('crown_days')::int, public.ct('crown_lands_min')::int));
  perform public.system_chat(format('%s [%s] proclaims the Kingdom of %s, with %s as its capital! The crowning is in %s days, if the realm holds. Until then any guild may declare war on them.',
    g.name, g.tag, nm, cap.name, public.ct('crown_days')::int));
  return public.kingdom_state();
end $$;

-- The leader gives the coronation up: half the gold comes back.
create or replace function public.kingdom_abandon() returns jsonb
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('leader'); f public.kingdom_foundings; g public.guilds; back bigint;
begin
  select * into f from public.kingdom_foundings where guild_id = m.guild_id and status = 'coronation' for update;
  if f.id is null then raise exception 'Your guild has no coronation under way' using detail = public.err_ev('e_crown_none', '[]'::jsonb); end if;
  select * into g from public.guilds where id = f.guild_id;
  back := floor(f.gold * public.ct('crown_refund'))::bigint;
  update public.kingdom_foundings set status = 'abandoned', ended_at = now(), reason = 'given up' where id = f.id;
  update public.guilds set treasury = treasury + back where id = g.id;
  perform public.guild_note(g.id, format('We gave up the coronation of %s. %s gold came back to the treasury.', f.name, back));
  perform public.system_chat(format('%s [%s] has given up its claim to a crown. There will be no Kingdom of %s.', g.name, g.tag, f.name));
  return public.kingdom_state();
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Coronation and crowning
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.kingdom_fail(f public.kingdom_foundings, why text) returns void
language plpgsql security definer set search_path = public as $$
declare g public.guilds; back bigint := floor(f.gold * public.ct('crown_refund'))::bigint;
begin
  select * into g from public.guilds where id = f.guild_id;
  update public.kingdom_foundings set status = 'failed', ended_at = now(), reason = why where id = f.id;
  update public.guilds set treasury = treasury + back where id = g.id;
  perform public.guild_note(g.id, format('The coronation of %s has failed: %s. %s gold came back to the treasury.', f.name, why, back));
  perform public.system_chat(format('The coronation of %s has failed: %s. %s [%s] will not wear a crown.', f.name, why, g.name, g.tag));
end $$;

create or replace function public.kingdom_crown(f public.kingdom_foundings) returns text
language plpgsql security definer set search_path = public as $$
declare g public.guilds; e public.kingdom_edicts; cap public.settlements; sid text := 'crown_' || f.id; towns text;
begin
  select * into g from public.guilds where id = f.guild_id for update;
  select * into e from public.kingdom_edicts where id = f.edict;
  select * into cap from public.settlements where id = f.capital;
  select coalesce(string_agg(s.name, ', ' order by s.name), '') into towns
    from public.settlements s where s.guild_id = g.id and s.type = 'city' and s.id <> cap.id;
  insert into public.sides (id, name, kind, dir, capital, towns, home_race, color, crest, blurb, lore, advantage, drawback, later, suits,
                            fx, sort, royal_guild, founded_at, capital_settlement, edict)
  values (sid, f.name, 'crown', 'A player kingdom', cap.name, towns, null, g.color, '♛',
          format('A kingdom founded by %s [%s], crowned in %s.', g.name, g.tag, cap.name), '', e.advantage, e.drawback, '', '',
          e.fx, 100 + f.id::int, g.id, now(), cap.id, e.id)
  on conflict (id) do nothing;
  update public.guilds set side = sid, independent = false, side_changed_at = now() where id = g.id;
  update public.characters set side = sid, side_since = now()
   where id in (select character_id from public.guild_members where guild_id = g.id);
  update public.kingdom_foundings set status = 'crowned', ended_at = now(), side_id = sid where id = f.id;
  perform public.guild_note(g.id, format('The Kingdom of %s is crowned! %s is its capital, and every hero of the guild is now its citizen.', f.name, cap.name));
  perform public.system_chat(format('Long live the Kingdom of %s! %s [%s] is crowned, with %s as its capital.', f.name, g.name, g.tag, cap.name));
  return sid;
end $$;

-- Checks every coronation: the realm must hold, and on its last day the kingdom is born.
create or replace function public.kingdom_settle() returns void
language plpgsql security definer set search_path = public as $$
declare f public.kingdom_foundings; realm text[];
begin
  if not exists (select 1 from public.kingdom_foundings where status = 'coronation') then return; end if;
  for f in select * from public.kingdom_foundings where status = 'coronation' order by id for update skip locked loop
    realm := public.realm_lands(f.guild_id, f.capital_region);
    if not exists (select 1 from public.settlements where id = f.capital and guild_id = f.guild_id) or cardinality(realm) = 0 then
      perform public.kingdom_fail(f, 'the capital was lost');
    elsif cardinality(realm) < public.ct('crown_lands_min') then
      perform public.kingdom_fail(f, format('the realm fell to %s lands', cardinality(realm)));
    elsif f.ends_at <= now() then
      perform public.kingdom_crown(f);
    end if;
  end loop;
end $$;

select pg_temp.patch('public.war_settle()'::regprocedure,
  $a$  days int; held int; mon date := date_trunc('month', now())::date;
begin
$a$,
  $b$  days int; held int; mon date := date_trunc('month', now())::date;
begin
  perform public.kingdom_settle();   /* v0243 coronations */
$b$);

-- During a coronation the founders have no new-land shield and no outnumber surcharge protects them.
select pg_temp.patch('public.war_check(public.guilds,public.guilds)'::regprocedure,
  $a$  if first_land > now() - make_interval(hours => public.ct('war_new_land_hours')::int) then$a$,
  $b$  if first_land > now() - make_interval(hours => public.ct('war_new_land_hours')::int)
     and not exists (select 1 from public.kingdom_foundings where guild_id = t.id and status = 'coronation') then   /* v0243 */$b$);
select pg_temp.patch('public.war_mult(public.guilds,public.guilds)'::regprocedure,
  $a$  if ratio > public.ct('war_outnumber') then ox := ratio; end if;$a$,
  $b$  if ratio > public.ct('war_outnumber') then ox := ratio; end if;
  if exists (select 1 from public.kingdom_foundings where guild_id = t.id and status = 'coronation') then ox := 1; end if;   /* v0243 */$b$);

-- Until stage 6c a player kingdom takes citizens only through its royal guild.
select pg_temp.patch('public.choose_side(text)'::regprocedure,
  $a$  if s.id is null then raise exception 'There is no such side' using detail = public.err_ev('e_unknown_side', '[]'::jsonb); end if;$a$,
  $b$  if s.id is null then raise exception 'There is no such side' using detail = public.err_ev('e_unknown_side', '[]'::jsonb); end if;
  if s.kind = 'crown' then   /* v0243 */
    raise exception 'Heroes join a player kingdom through its royal guild' using detail = public.err_ev('e_side_crown', '[]'::jsonb);
  end if;$b$);
select pg_temp.patch('public.change_side(text)'::regprocedure,
  $a$  select * into s from public.sides where id = p_side;
$a$,
  $b$  select * into s from public.sides where id = p_side;
  if s.kind = 'crown' then   /* v0243 */
    raise exception 'Heroes join a player kingdom through its royal guild' using detail = public.err_ev('e_side_crown', '[]'::jsonb);
  end if;
$b$);

-- Edicts are game content for the Localization tab.
select pg_temp.patch('public.tr_content_rows()'::regprocedure,
  $a$    union all select 'Announcements', body, 'System channel message'$a$,
  $b$    union all select 'Places', name, 'Royal edict: ' || id from public.kingdom_edicts   /* v0243 */
    union all select 'Places', advantage, 'Royal edict: ' || name from public.kingdom_edicts
    union all select 'Places', drawback, 'Royal edict: ' || name from public.kingdom_edicts
    union all select 'Announcements', body, 'System channel message'$b$);

revoke all on function public.realm_lands(uuid, text), public.kingdom_reqs(public.guilds, bigint, public.characters),
  public.kingdom_fail(public.kingdom_foundings, text), public.kingdom_crown(public.kingdom_foundings), public.kingdom_settle()
  from public, anon, authenticated;
revoke all on function public.kingdom_state(), public.kingdom_proclaim(text, bigint, text), public.kingdom_abandon() from public, anon;
grant execute on function public.kingdom_state(), public.kingdom_proclaim(text, bigint, text), public.kingdom_abandon() to authenticated;

-- ---- Ukrainian (written by scripts/l10n0243/gen.mjs) ----
-- Interface, patch notes and journal lines (45)
with t(k, uk, src) as (values
  ('<strong>Founding a kingdom:</strong> an independent guild with the Royal charter that holds 8 lands joined by roads, one with a city of its own, can proclaim a kingdom on the Guild tab for 100,000 gold and the Crown regalia (rare ingots and planks). The leader names it, picks which guild city becomes the capital (the others stay as its towns) and one royal edict, an advantage with a drawback. For 7 days the realm must hold while any guild may declare war on it, with no new-land shield; if it drops below 8 joined lands or loses the capital, the coronation fails and half the gold is lost. On day 7 the kingdom is crowned and every hero of the guild becomes its citizen. At most 2 player kingdoms at a time.', '<strong>Заснування королівства:</strong> незалежна гільдія з королівською грамотою, що тримає 8 земель, поєднаних дорогами, і серед них одну зі своїм містом, може проголосити королівство на вкладці Гільдії за 100 000 золота та королівські регалії (рідкісні злитки й дошки). Лідер дає йому назву, обирає, яке місто гільдії стане столицею (інші лишаються його містами), та один королівський едикт — перевагу з вадою. 7 днів держава мусить вистояти, поки будь-яка гільдія може оголосити їй війну без захисту нових земель; якщо поєднаних земель стане менше 8 або буде втрачено столицю, коронація зривається, і половина золота пропадає. На 7-й день королівство коронують, і кожен герой гільдії стає його громадянином. Одночасно щонайбільше 2 королівства гравців.', '<strong>Founding a kingdom:</strong> an independent guild with the Royal charter that holds 8 lands joined by roads, one with a city of its own, can proclaim a kingdom on the Guild tab for 100,000 gold and the Crown regalia (rare ingots and planks). The leader names it, picks which guild city becomes the capital (the others stay as its towns) and one royal edict, an advantage with a drawback. For 7 days the realm must hold while any guild may declare war on it, with no new-land shield; if it drops below 8 joined lands or loses the capital, the coronation fails and half the gold is lost. On day 7 the kingdom is crowned and every hero of the guild becomes its citizen. At most 2 player kingdoms at a time.'),
  ('♛ Kingdoms', '♛ Королівства', '♛ Kingdoms'),
  ('· capital {0}', '· столиця {0}', '· capital {0}'),
  ('Coronation of', 'Коронація', 'Coronation of'),
  ('· [{0}] {1} · crowned in {2}', '· [{0}] {1} · коронація за {2}', '· [{0}] {1} · crowned in {2}'),
  ('Your guild is being crowned:', 'Вашу гільдію коронують:', 'Your guild is being crowned:'),
  (', capital {0}. Crowning in {1}.', ', столиця {0}. Коронація за {1}.', ', capital {0}. Crowning in {1}.'),
  ('The realm holds {0} of the {1} lands joined by roads it needs. If it falls below that, or the capital''s land is lost, the coronation fails and half the gold is lost. Until the crowning any guild may declare war on you, with no new-land shield.', 'Держава тримає {0} із потрібних {1} земель, поєднаних дорогами. Якщо стане менше або буде втрачено землю столиці, коронація зірветься, і половина золота пропаде. До коронації будь-яка гільдія може оголосити вам війну, без захисту нових земель.', 'The realm holds {0} of the {1} lands joined by roads it needs. If it falls below that, or the capital''s land is lost, the coronation fails and half the gold is lost. Until the crowning any guild may declare war on you, with no new-land shield.'),
  ('Give up the coronation', 'Відмовитися від коронації', 'Give up the coronation'),
  ('Your guild rules a kingdom.', 'Ваша гільдія править королівством.', 'Your guild rules a kingdom.'),
  ('Your guild holds a Royal charter. To found a kingdom it must be independent and hold {0} lands joined by roads, one of them with a city of the guild''s. The chosen city becomes the capital; your other cities stay as towns of the kingdom. Proclaiming costs {1} gold and the Crown regalia. Then the realm must hold for {2} days, open to war, before the crowning.', 'Ваша гільдія має королівську грамоту. Щоб заснувати королівство, вона мусить бути незалежною й тримати {0} земель, поєднаних дорогами, і на одній із них — місто гільдії. Обране місто стане столицею; інші ваші міста лишаться містами королівства. Проголошення коштує {1} золота та королівські регалії. Потім держава мусить вистояти {2} днів, відкрита для війни, до коронації.', 'Your guild holds a Royal charter. To found a kingdom it must be independent and hold {0} lands joined by roads, one of them with a city of the guild''s. The chosen city becomes the capital; your other cities stay as towns of the kingdom. Proclaiming costs {1} gold and the Crown regalia. Then the realm must hold for {2} days, open to war, before the crowning.'),
  ('{0} An independent guild', '{0} Незалежна гільдія', '{0} An independent guild'),
  ('{0} {1} / {2} lands joined by roads to the capital', '{0} {1} / {2} земель, поєднаних дорогами зі столицею', '{0} {1} / {2} lands joined by roads to the capital'),
  ('{0} {1} gold in the treasury ({2})', '{0} {1} золота в скарбниці ({2})', '{0} {1} gold in the treasury ({2})'),
  ('{0} {1} {2} for the Crown regalia ({3})', '{0} {1} × {2} на королівські регалії ({3})', '{0} {1} {2} for the Crown regalia ({3})'),
  ('{0} Player kingdoms: {1} of at most {2}', '{0} Королівств гравців: {1} із щонайбільше {2}', '{0} Player kingdoms: {1} of at most {2}'),
  ('Your guild has no city yet. Build one in a land it holds.', 'У вашої гільдії ще немає міста. Збудуйте його на її землі.', 'Your guild has no city yet. Build one in a land it holds.'),
  ('Name of the kingdom', 'Назва королівства', 'Name of the kingdom'),
  ('Kingdom of…', 'Королівство…', 'Kingdom of…'),
  ('Capital', 'Столиця', 'Capital'),
  ('{0} ({1}, realm of {2} lands)', '{0} ({1}, держава з {2} земель)', '{0} ({1}, realm of {2} lands)'),
  ('Royal edict', 'Королівський едикт', 'Royal edict'),
  ('Proclaim the kingdom', 'Проголосити королівство', 'Proclaim the kingdom'),
  ('Only the guild leader can proclaim a kingdom.', 'Проголосити королівство може лише лідер гільдії.', 'Only the guild leader can proclaim a kingdom.'),
  ('Proclaim the Kingdom of {0} with {1} as its capital, for {2} gold and the Crown regalia? For {3} days any guild may declare war on you.', 'Проголосити королівство {0} зі столицею {1} за {2} золота та королівські регалії? {3} днів будь-яка гільдія зможе оголосити вам війну.', 'Proclaim the Kingdom of {0} with {1} as its capital, for {2} gold and the Crown regalia? For {3} days any guild may declare war on you.'),
  ('Give up the coronation of {0}? Half the gold ({1}) comes back.', 'Відмовитися від коронації {0}? Половина золота ({1}) повернеться.', 'Give up the coronation of {0}? Half the gold ({1}) comes back.'),
  ('The Kingdom of {0} is proclaimed. Hold the realm for {1} days.', 'Королівство {0} проголошено. Утримайте державу {1} днів.', 'The Kingdom of {0} is proclaimed. Hold the realm for {1} days.'),
  ('Founding a kingdom', 'Заснування королівства', 'Founding a kingdom'),
  ('Founding a kingdom: an independent guild with the Royal charter, holding 8 lands joined by roads with a guild city among them, can proclaim a kingdom of its own on the Guild tab, for 100,000 gold and the Crown regalia (30 Heartstone Ingots, 30 Heartwood Planks, 60 Starsilver Ingots). The leader names it, chooses which of the guild''s cities becomes the capital (the others stay as its towns) and picks one of six royal edicts, each an advantage with a drawback.', 'Заснування королівства: незалежна гільдія з королівською грамотою, що тримає 8 земель, поєднаних дорогами, і серед них місто гільдії, може проголосити власне королівство на вкладці Гільдії за 100 000 золота та королівські регалії (30 серцекам’яних злитків, 30 дощок із серцевини, 60 зоряносрібних злитків). Лідер дає йому назву, обирає, яке з міст гільдії стане столицею (інші лишаються його містами), та один із шести королівських едиктів — кожен із перевагою та вадою.', 'Founding a kingdom: an independent guild with the Royal charter, holding 8 lands joined by roads with a guild city among them, can proclaim a kingdom of its own on the Guild tab, for 100,000 gold and the Crown regalia (30 Heartstone Ingots, 30 Heartwood Planks, 60 Starsilver Ingots). The leader names it, chooses which of the guild''s cities becomes the capital (the others stay as its towns) and picks one of six royal edicts, each an advantage with a drawback.'),
  ('The coronation takes 7 days. The whole server is told, and any guild may declare war on the founders, with no new-land shield and no outnumber surcharge. If the realm drops below 8 joined lands or loses its capital, the coronation fails and half the gold is lost; the leader may also give it up for half back.', 'Коронація триває 7 днів. Про неї дізнається весь сервер, і будь-яка гільдія може оголосити засновникам війну без захисту нових земель і без надбавки за чисельну перевагу. Якщо поєднаних земель стане менше 8 або буде втрачено столицю, коронація зривається, і половина золота пропадає; лідер також може відмовитися від неї й отримати половину назад.', 'The coronation takes 7 days. The whole server is told, and any guild may declare war on the founders, with no new-land shield and no outnumber surcharge. If the realm drops below 8 joined lands or loses its capital, the coronation fails and half the gold is lost; the leader may also give it up for half back.'),
  ('On day 7 the kingdom is crowned as a new side: the guild swears to it and all its heroes become its citizens. At most 2 player kingdoms can exist (or be crowned) at a time. Other heroes joining, vassals, a crown treasury, fronts with the old kingdoms and the War of the crown come in a later update.', 'На 7-й день королівство коронують як нову сторону: гільдія присягає йому, і всі її герої стають його громадянами. Одночасно може існувати (або коронуватися) щонайбільше 2 королівства гравців. Вступ інших героїв, васали, королівська скарбниця, фронти зі старими королівствами та Війна за корону з’являться в наступному оновленні.', 'On day 7 the kingdom is crowned as a new side: the guild swears to it and all its heroes become its citizens. At most 2 player kingdoms can exist (or be crowned) at a time. Other heroes joining, vassals, a crown treasury, fronts with the old kingdoms and the War of the crown come in a later update.'),
  ('{0} [{1}] has given up its claim to a crown. There will be no Kingdom of {2}.', '{0} [{1}] відмовляється від претензій на корону. Королівства {2} не буде.', '{0} [{1}] has given up its claim to a crown. There will be no Kingdom of {2}.'),
  ('{0} [{1}] proclaims the Kingdom of {2}, with {3} as its capital! The crowning is in {4} days, if the realm holds. Until then any guild may declare war on them.', '{0} [{1}] проголошує королівство {2} зі столицею {3}! Коронація за {4} днів, якщо держава вистоїть. Доти будь-яка гільдія може оголосити їм війну.', '{0} [{1}] proclaims the Kingdom of {2}, with {3} as its capital! The crowning is in {4} days, if the realm holds. Until then any guild may declare war on them.'),
  ('{0} proclaimed the Kingdom of {1} with {2} as its capital. The coronation takes {3} days: hold {4} lands joined by roads to the capital until then.', '{0} проголошує королівство {1} зі столицею {2}. Коронація триває {3} днів: доти утримуйте {4} земель, поєднаних дорогами зі столицею.', '{0} proclaimed the Kingdom of {1} with {2} as its capital. The coronation takes {3} days: hold {4} lands joined by roads to the capital until then.'),
  ('A kingdom founded by {0} [{1}], crowned in {2}.', 'Королівство, засноване гільдією {0} [{1}] і короноване в місті {2}.', 'A kingdom founded by {0} [{1}], crowned in {2}.'),
  ('A player kingdom', 'Королівство гравців', 'A player kingdom'),
  ('given up', 'відмова', 'given up'),
  ('Long live the Kingdom of {0}! {1} [{2}] is crowned, with {3} as its capital.', 'Хай живе королівство {0}! {1} [{2}] коронується зі столицею {3}.', 'Long live the Kingdom of {0}! {1} [{2}] is crowned, with {3} as its capital.'),
  ('the capital was lost', 'столицю втрачено', 'the capital was lost'),
  ('The coronation of {0} has failed: {1}. {2} [{3}] will not wear a crown.', 'Коронація {0} зірвалася: {1}. {2} [{3}] не носитиме корони.', 'The coronation of {0} has failed: {1}. {2} [{3}] will not wear a crown.'),
  ('The coronation of {0} has failed: {1}. {2} gold came back to the treasury.', 'Коронація {0} зірвалася: {1}. До скарбниці повернулося {2} золота.', 'The coronation of {0} has failed: {1}. {2} gold came back to the treasury.'),
  ('The Kingdom of {0} is crowned! {1} is its capital, and every hero of the guild is now its citizen.', 'Королівство {0} короновано! {1} — його столиця, і кожен герой гільдії тепер його громадянин.', 'The Kingdom of {0} is crowned! {1} is its capital, and every hero of the guild is now its citizen.'),
  ('the realm fell to {0} lands', 'у державі лишилося {0} земель', 'the realm fell to {0} lands'),
  ('There can be at most {0} player kingdoms at a time', 'Одночасно може бути щонайбільше {0} королівств гравців', 'There can be at most {0} player kingdoms at a time'),
  ('We gave up the coronation of {0}. {1} gold came back to the treasury.', 'Ми відмовилися від коронації {0}. До скарбниці повернулося {1} золота.', 'We gave up the coronation of {0}. {1} gold came back to the treasury.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.33.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (13)
with t(k, uk, src) as (values
  ('e_crown_busy', 'Коронація вашої гільдії вже триває', 'Your guild''s coronation is already under way'),
  ('e_crown_charter', 'Вашій гільдії потрібна королівська грамота із залу гільдії', 'Your guild needs the Royal charter from a Guild Hall'),
  ('e_crown_city', 'Оберіть столицею одне з міст вашої гільдії на землі, яку вона тримає', 'Pick one of your guild''s cities, in a land your guild holds, as the capital'),
  ('e_crown_edict', 'Оберіть королівський едикт', 'Pick a royal edict'),
  ('e_crown_gold', 'Проголошення королівства коштує {0} золота зі скарбниці гільдії', 'Proclaiming a kingdom costs {0} gold from the guild treasury'),
  ('e_crown_independent', 'Заснувати королівство може лише незалежна гільдія', 'Only an independent guild can found a kingdom'),
  ('e_crown_lands', 'Державі потрібно {0} земель, поєднаних дорогами зі столицею; має {1}', 'The realm needs {0} lands joined by roads to the capital; it has {1}'),
  ('e_crown_name', 'Назва королівства — від 3 до 30 літер', 'A kingdom''s name is 3 to 30 letters'),
  ('e_crown_name_taken', 'Королівство з назвою {0} уже є', 'There is already a kingdom called {0}'),
  ('e_crown_none', 'У вашої гільдії немає коронації', 'Your guild has no coronation under way'),
  ('e_crown_regalia', 'Для королівських регалій потрібно {0} × {1}; у сховищі та вашій сумці є {2}', 'The Crown regalia need {0} {1}; the storehouse and your bag hold {2}'),
  ('e_crown_royal', 'Ваша гільдія вже править королівством', 'Your guild already rules a kingdom'),
  ('e_side_crown', 'До королівства гравців вступають через його королівську гільдію', 'Heroes join a player kingdom through its royal guild')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.33.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (17)
with t(k, uk, src) as (values
  ('Edict of the Forge', 'Едикт Кузні', 'Edict of the Forge'),
  ('Crafting about 10% faster.', 'Ремесло приблизно на 10% швидше.', 'Crafting about 10% faster.'),
  ('Travel on roads between lands 10% slower.', 'Подорожі дорогами між землями на 10% повільніші.', 'Travel on roads between lands 10% slower.'),
  ('Edict of the Harvest', 'Едикт Жнив', 'Edict of the Harvest'),
  ('Gathering yields 10% more.', 'Збирання дає на 10% більше.', 'Gathering yields 10% more.'),
  ('5% less gold from monsters.', 'На 5% менше золота з чудовиськ.', '5% less gold from monsters.'),
  ('Edict of the Market', 'Едикт Ринку', 'Edict of the Market'),
  ('Shop prices -5% and auction listing fees a quarter lower.', 'Ціни в крамницях -5%, а збір за виставлення на аукціон на чверть нижчий.', 'Shop prices -5% and auction listing fees a quarter lower.'),
  ('-5% HP in open-world PvP and sieges.', '-5% здоров’я у PvP відкритого світу та облогах.', '-5% HP in open-world PvP and sieges.'),
  ('Edict of the Shield', 'Едикт Щита', 'Edict of the Shield'),
  ('+3% damage and HP in open-world PvP and siege battles.', '+3% шкоди та здоров’я у PvP відкритого світу та битвах облог.', '+3% damage and HP in open-world PvP and siege battles.'),
  ('Shop prices +10%.', 'Ціни в крамницях +10%.', 'Shop prices +10%.'),
  ('Edict of the Roads', 'Едикт Доріг', 'Edict of the Roads'),
  ('Travel 10% faster on the kingdom''s own roads.', 'Подорожі власними дорогами королівства на 10% швидші.', 'Travel 10% faster on the kingdom''s own roads.'),
  ('Smith upgrades 10% dearer.', 'Покращення в коваля на 10% дорожчі.', 'Smith upgrades 10% dearer.'),
  ('Edict of Mercy', 'Едикт Милосердя', 'Edict of Mercy'),
  ('Healing power +8%.', 'Сила лікування +8%.', 'Healing power +8%.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.33.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
