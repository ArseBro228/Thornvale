-- v0.25.5 "Siege engines" (stage 4 of Arsen's profession specialist design of 2026-12-15).
-- Re-runnable. Needs 0186 (Guild service).
--
-- * Every charter perk now works. The 35 perks that waited for this update:
--   - Siege engines in a guild armoury: Woodworking specialists build battering rams (Battering Ram), ballistae
--     (Ballista) and trebuchets (the Trebuchet capstone) at the Woodworking Master; Alchemy specialists brew fire pots
--     (Fire Pots) at the Alchemy Master. Quick Assembly lowers what they cost.
--     A ram adds 3% of the garrison to one assault strike, a fire pot makes one strike 50% stronger (Wildfire: through
--     the wall wards, and the defenders' repairs are halved for a minute). A trebuchet strikes 8% off a garrison from a
--     neighbouring land, once per siege. Up to 3 ballistae of each side join the battle for the land as companies.
--   - The battle for the land: Engine Crews (engine and beast HP), Beast Pit (a caught beast fights for the guild),
--     Second Wind (fallen heroes may get up), Lifeline (once a battle, the fallen get up), Rally (once a battle, the
--     broken companies rally), Field Packs (belt healing), Landing Party (heroes in a land with a ship passage fight too),
--     Bastion Crystal (once per siege the garrison holds at 10% for two minutes), Scouts (a longer muster).
--   - Everywhere: Potent Brews (potions heal more), Bound Essence (cheaper enchanting), Sea Lanes (shorter sea
--     passages), Muster Kits (quicker roads to the guild's sieges), Net Haul (more fish in the guild's lands), Victory
--     Feast (+10% XP and gold for an hour after a won siege or a held land), Raised Overnight (finish a guild city
--     project at once, once a day).
--   - Work Orders (8 crafting charters) and Supply Contracts (5 gathering charters): a guild order board. Members post
--     orders with gold put aside; specialists with the perk fill them by parcel to the post the order names, are paid
--     and get profession XP (+4% per rank).
-- All numbers are first guesses to tune.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. The 35 waiting perks come into force
-- ---------------------------------------------------------------------------------------------------------------
update public.charter_nodes n set stage = 2, effect = v.effect, per_rank = v.per_rank, blurb = v.blurb
  from (values
    ('alchemy_g0', 'g_fire', 0.05, 'Brew fire pots for your guild''s armoury at the Alchemy Master. A fire pot makes one assault strike 50% stronger; each rank +5%.'),
    ('alchemy_g3', 'g_brew', 0.03, 'Each rank: potions and medicine your guild''s heroes use heal 3% more, in every fight.'),
    ('alchemy_k1', 'wildfire', 1, 'Your guild''s fire pots burn through wall wards, and for a minute after each one the defenders'' repairs are halved.'),
    ('cooking_k1', 'feast', 1, 'When your guild takes a land or holds it in a siege, every member who fought or stood in the land gets +10% XP and gold for an hour.'),
    ('enchanting_g3', 'g_ench', 0.03, 'Each rank: your guild''s heroes pay 3% less gold for enchanting.'),
    ('fishing_g2', 'g_sea', 0.03, 'Each rank: your guild''s sea passages are 3% shorter.'),
    ('fishing_g3', 'g_net', 0.03, 'Each rank: your guild''s heroes fishing in lands the guild holds catch 3% more.'),
    ('fishing_k1', 'landing', 1, 'Your guild''s heroes in a land with a ship passage to a besieged land fight its battle for the land too.'),
    ('gemcutting_k1', 'bastion', 1, 'Once per siege of your guild''s land, the garrison cannot drop below 10% for two minutes.'),
    ('herbalism_g1', 'g_second', 0.03, 'Each rank: in the battle for the land, a fallen hero of your guild has a 3% chance to get up with 20% HP when the next round begins.'),
    ('herbalism_k1', 'lifeline', 1, 'Once per battle for the land, when half your guild''s heroes on the field have fallen, they all get up with 25% HP.'),
    ('leatherworking_g0', 'g_muster', 0.03, 'Each rank: your guild''s heroes travel 3% faster to a land the guild besieges or defends.'),
    ('leatherworking_g2', 'g_packs', 0.02, 'Each rank: in the battle for the land, belt potions and medicine heal your guild''s heroes 2% more.'),
    ('leatherworking_g3', 'g_scouts', 1, 'Each rank: the muster before a battle for the land your guild fights lasts 10 seconds longer.'),
    ('skinning_k1', 'beast_pit', 1, 'In every battle for the land your guild fights, a caught beast joins your side as a company.'),
    ('tailoring_k1', 'rally', 1, 'Once per battle for the land, when all of your side''s companies are broken, they rally with 30% of their strength.'),
    ('woodcutting_k1', 'rush', 1, 'Once a day, finish a guild city project at once when a quarter or less of its building time is left.'),
    ('woodworking_g0', 'g_ram', 0.06, 'Build battering rams for your guild''s armoury at the Woodworking Master. A ram adds 3% of the garrison to one assault strike; each rank +6%.'),
    ('woodworking_g1', 'g_ballista', 0.06, 'Build ballistae for your guild''s armoury. Up to 3 join each battle for the land as companies; each rank +6% ballista damage.'),
    ('woodworking_g2', 'g_crews', 0.05, 'Each rank: ballistae and beasts on your guild''s side of a battle for the land have 5% more HP.'),
    ('woodworking_g3', 'g_assembly', 0.06, 'Each rank: siege engines and fire pots built in your guild need 6% fewer materials and less gold.'),
    ('woodworking_k1', 'trebuchet', 1, 'Build trebuchets. From a neighbouring land, a trebuchet strikes 8% off a besieged garrison, once per siege.')
  ) v(id, effect, per_rank, blurb)
 where n.id = v.id;
update public.charter_nodes set stage = 2, effect = 'orders', per_rank = 0.04,
       blurb = 'Fill your guild''s orders for your pieces on the guild order board. Each rank: +4% profession XP on orders.'
 where branch = 'workshop' and name = 'Work Orders';
update public.charter_nodes set stage = 2, effect = 'orders', per_rank = 0.04,
       blurb = 'Fill your guild''s orders for your materials on the guild order board. Each rank: +4% profession XP on contracts.'
 where branch = 'workshop' and name = 'Supply Contracts';

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Guild armoury and siege engines
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.guild_engines (
  guild_id uuid not null references public.guilds(id) on delete cascade,
  kind     text not null check (kind in ('ram', 'ballista', 'trebuchet', 'fire_pot')),
  n        int  not null default 0 check (n >= 0),
  primary key (guild_id, kind)
);
alter table public.guild_engines enable row level security;
revoke all on public.guild_engines from anon, authenticated;

alter table public.sieges add column if not exists sfx jsonb not null default '{}'::jsonb;   -- bastion, burn_until, treb
alter table public.characters add column if not exists feast_until timestamptz;
alter table public.character_charters add column if not exists used jsonb not null default '{}'::jsonb;  -- rush: day

create or replace function public.engine_name(p_kind text) returns text language sql immutable as $$
  select case p_kind when 'ram' then 'Battering Ram' when 'ballista' then 'Ballista' when 'trebuchet' then 'Trebuchet'
                     when 'fire_pot' then 'Fire Pot' else p_kind end
$$;

-- What one engine costs a builder whose guild has Quick Assembly worth p_cut.
create or replace function public.engine_cost(p_kind text, p_cut numeric) returns jsonb language plpgsql immutable as $$
declare m numeric := 1 - public.soft_up(greatest(0, p_cut), 0.5); base jsonb;
begin
  base := case p_kind
    when 'ram'       then '{"prof":"woodworking","need":"g_ram","mats":[["plank",5,40],["ingot",5,10]],"gold":5000}'
    when 'ballista'  then '{"prof":"woodworking","need":"g_ballista","mats":[["plank",6,30],["ingot",6,20]],"gold":8000}'
    when 'trebuchet' then '{"prof":"woodworking","need":"trebuchet","mats":[["plank",8,80],["ingot",8,40]],"relic":"charter_1","relic_n":2,"gold":40000}'
    when 'fire_pot'  then '{"prof":"alchemy","need":"g_fire","mats":[["herb",5,12],["essence",4,4]],"gold":2000}'
  end::jsonb;
  if base is null then return null; end if;
  return base || jsonb_build_object(
    'gold', round((base ->> 'gold')::int * m / 50) * 50,
    'mats', (select jsonb_agg(jsonb_build_array(x ->> 0, (x ->> 1)::int, ceil((x ->> 2)::int * m)::int) order by o)
               from jsonb_array_elements(base -> 'mats') with ordinality e(x, o)));
end $$;

create or replace function public.engine_state() returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; g uuid; arm jsonb; costs jsonb := '{}'::jsonb; k text; e jsonb; m jsonb; mats jsonb;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  g := public.guild_of(c.id);
  select coalesce(jsonb_object_agg(kind, n), '{}'::jsonb) into arm from public.guild_engines where guild_id = g;
  foreach k in array array['ram', 'ballista', 'trebuchet', 'fire_pot'] loop
    e := public.engine_cost(k, public.guild_fx(g, 'g_assembly'));
    mats := '[]'::jsonb;
    for m in select * from jsonb_array_elements(e -> 'mats') loop
      mats := mats || jsonb_build_array(jsonb_build_object('label', public.charter_mats_label(m ->> 0, (m ->> 1)::int),
        'n', (m ->> 2)::int, 'have', public.charter_mats_have(c.id, m ->> 0, (m ->> 1)::int)));
    end loop;
    if e ? 'relic' then
      mats := mats || jsonb_build_array(jsonb_build_object('label', (select name from public.resources where id = e ->> 'relic'),
        'n', (e ->> 'relic_n')::int,
        'have', coalesce((select sum(qty) from public.character_resources where character_id = c.id and resource_id = e ->> 'relic'), 0)));
    end if;
    costs := costs || jsonb_build_object(k, jsonb_build_object('prof', e ->> 'prof', 'gold', (e ->> 'gold')::int, 'mats', mats,
      'can', public.charter_any(c.id, e ->> 'need') > 0));
  end loop;
  return json_build_object('guild', g is not null, 'armoury', arm, 'costs', costs);
end $$;
revoke execute on function public.engine_state() from public, anon;
grant execute on function public.engine_state() to authenticated;

create or replace function public.engine_build(p_kind text, p_n int default 1) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; g uuid; e jsonb; m jsonb; n int := greatest(1, least(coalesce(p_n, 1), 20)); pname text;
begin
  e := public.engine_cost(p_kind, 0);
  if e is null then raise exception 'There is no such engine' using detail = public.err_ev('e_engine_unknown', '[]'::jsonb); end if;
  select name into pname from public.proficiencies where id = e ->> 'prof';
  c := public.city_require('master', e ->> 'prof');
  g := public.guild_of(c.id);
  if g is null then raise exception 'Siege engines go to a guild armoury. Join a guild first' using detail = public.err_ev('e_engine_no_guild', '[]'::jsonb); end if;
  if public.charter_any(c.id, e ->> 'need') <= 0 then
    raise exception 'Building a % needs its perk in your % charter', public.engine_name(p_kind), pname
      using detail = public.err_ev('e_engine_perk', jsonb_build_array(public.engine_name(p_kind), pname));
  end if;
  e := public.engine_cost(p_kind, public.guild_fx(g, 'g_assembly'));
  if c.gold < (e ->> 'gold')::bigint * n then
    raise exception '% × % costs % gold. You have %', n, public.engine_name(p_kind), (e ->> 'gold')::bigint * n, c.gold
      using detail = public.err_ev('e_engine_gold', jsonb_build_array(n, public.engine_name(p_kind), (e ->> 'gold')::bigint * n, c.gold));
  end if;
  if e ? 'relic' and coalesce((select sum(qty) from public.character_resources where character_id = c.id and resource_id = e ->> 'relic'), 0) < (e ->> 'relic_n')::int * n then
    raise exception 'You need % × % (you have %)', (e ->> 'relic_n')::int * n, (select name from public.resources where id = e ->> 'relic'),
      coalesce((select sum(qty) from public.character_resources where character_id = c.id and resource_id = e ->> 'relic'), 0)
      using detail = public.err_ev('e_need_have', jsonb_build_array((e ->> 'relic_n')::int * n, (select name from public.resources where id = e ->> 'relic'),
        coalesce((select sum(qty) from public.character_resources where character_id = c.id and resource_id = e ->> 'relic'), 0)));
  end if;
  for m in select * from jsonb_array_elements(e -> 'mats') loop
    perform public.charter_take_mats(c.id, m ->> 0, (m ->> 1)::int, (m ->> 2)::int * n);
  end loop;
  if e ? 'relic' then perform public.res_take(c.id, e ->> 'relic', (e ->> 'relic_n')::int * n); end if;
  update public.characters set gold = gold - (e ->> 'gold')::bigint * n where id = c.id;
  insert into public.guild_engines (guild_id, kind, n) values (g, p_kind, n)
  on conflict (guild_id, kind) do update set n = guild_engines.n + excluded.n;
  perform public.prof_gain(c.id, e ->> 'prof', 40 * n);
  perform public.write_log(c.id, 'info', format('You build %s × %s for the guild armoury.', n, public.engine_name(p_kind)));
  perform public.guild_note(g, format('%s built %s × %s for the armoury.', c.name, n, public.engine_name(p_kind)));
  return public.engine_state();
end $$;
revoke execute on function public.engine_build(text, int) from public, anon;
grant execute on function public.engine_build(text, int) to authenticated;

-- Takes one engine from a guild's armoury; false when there is none.
create or replace function public.engine_take(p_guild uuid, p_kind text, p_n int default 1) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  update public.guild_engines set n = n - p_n where guild_id = p_guild and kind = p_kind and n >= p_n;
  return found;
end $$;
revoke execute on function public.engine_take(uuid, text, int) from public, anon, authenticated;

-- Bastion Crystal: once per siege, when a blow would take the garrison under 10%, it holds there for two minutes.
create or replace function public.siege_bastion(p_id bigint, amt bigint) returns bigint
language plpgsql security definer set search_path = public as $$
declare s public.sieges; floor_hp bigint; until timestamptz;
begin
  select * into s from public.sieges where id = p_id;
  if s.defender_kind <> 'guild' or s.defender_ref is null or public.guild_fx(s.defender_ref::uuid, 'bastion') <= 0 then return amt; end if;
  floor_hp := ceil(s.garrison_max * 0.10)::bigint;
  if s.garrison_hp - amt >= floor_hp then return amt; end if;
  until := (s.sfx ->> 'bastion')::timestamptz;
  if until is null then
    update public.sieges set sfx = sfx || jsonb_build_object('bastion', now() + interval '2 minutes') where id = s.id;
    perform public.guild_note(s.defender_ref::uuid, 'The Bastion Crystal flares: the garrison holds for two minutes.');
  elsif now() >= until then
    return amt;
  end if;
  return greatest(0, s.garrison_hp - floor_hp);
end $$;
revoke execute on function public.siege_bastion(bigint, bigint) from public, anon, authenticated;

-- Assault strikes with an engine from the guild armoury: 'ram' or 'fire_pot'.
create or replace function public.siege_strike_with(p_with text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r jsonb;
begin
  if p_with not in ('ram', 'fire_pot') then
    raise exception 'There is no such engine' using detail = public.err_ev('e_engine_unknown', '[]'::jsonb);
  end if;
  perform set_config('tv.engine', p_with, true);
  r := public.siege_strike();
  perform set_config('tv.engine', '', true);
  return r;
end $$;
revoke execute on function public.siege_strike_with(text) from public, anon;
grant execute on function public.siege_strike_with(text) to authenticated;

select pg_temp.patch('public.siege_strike()',
  $a$dg uuid; cd interval; fx numeric;  /* v0254 */$a$,
  $b$dg uuid; cd interval; fx numeric;  /* v0254 */ eng text := nullif(current_setting('tv.engine', true), ''); bast boolean := false; a0 bigint;  /* v0255 */$b$);
select pg_temp.patch('public.siege_strike()',
  $a$  if c.action is not null or c.auto_monster is not null then raise exception '%', public.busy_why(c); end if;$a$,
  $b$  if side = 'defend' and eng is not null then  /* v0255 */
    raise exception 'Siege engines are for the besiegers' using detail = public.err_ev('e_engine_attack_only', '[]'::jsonb);
  end if;
  if c.action is not null or c.auto_monster is not null then raise exception '%', public.busy_why(c); end if;$b$);
select pg_temp.patch('public.siege_strike()',
  $a$    if public.charter_any(c.id, 'breaker') > 0 then fx := fx * 2; end if;$a$,
  $b$    if eng is not null then  /* v0255 siege engines */
      if not public.engine_take(s.attacker, eng) then
        raise exception 'Your guild armoury has no % left', public.engine_name(eng)
          using detail = public.err_ev('e_engine_none', jsonb_build_array(public.engine_name(eng)));
      end if;
      if eng = 'fire_pot' then
        if public.guild_fx(s.attacker, 'wildfire') > 0 then
          fx := 1 + public.guild_fx(s.attacker, 'g_assault') * (1 - public.soft_up(public.guild_fx(dg, 'g_counter'), 0.9));
          update public.sieges set sfx = sfx || jsonb_build_object('burn_until', now() + interval '1 minute') where id = s.id;
        end if;
        fx := fx * 1.5 * (1 + public.guild_fx(s.attacker, 'g_fire'));
      end if;
    end if;
    if public.charter_any(c.id, 'breaker') > 0 then fx := fx * 2; end if;$b$);
select pg_temp.patch('public.siege_strike()',
  $a$    if last is null and public.charter_any(c.id, 'collapse') > 0 then amt := amt + round(s.garrison_max * 0.10)::bigint; end if;
    amt := least(amt, s.garrison_hp);$a$,
  $b$    if last is null and public.charter_any(c.id, 'collapse') > 0 then amt := amt + round(s.garrison_max * 0.10)::bigint; end if;
    if eng = 'ram' then amt := amt + round(s.garrison_max * 0.03 * (1 + public.guild_fx(s.attacker, 'g_ram')))::bigint; end if;  /* v0255 */
    amt := least(amt, s.garrison_hp);
    a0 := amt; amt := public.siege_bastion(s.id, amt); bast := amt < a0;  /* v0255 Bastion Crystal */$b$);
select pg_temp.patch('public.siege_strike()',
  $a$    amt := least(amt, s.garrison_max - s.garrison_hp);$a$,
  $b$    if now() < coalesce((s.sfx ->> 'burn_until')::timestamptz, '-infinity'::timestamptz) then amt := amt / 2; end if;  /* v0255 Wildfire */
    amt := least(amt, s.garrison_max - s.garrison_hp);$b$);
select pg_temp.patch('public.siege_strike()',
  $a$'won', won, 'battle', battle);$a$,
  $b$'won', won, 'battle', battle, 'engine', eng, 'bastion', bast);$b$);

-- Trebuchet: from a neighbouring land, once per siege.
create or replace function public.siege_trebuchet(p_region text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.sieges; here text; amt bigint; battle boolean := false; won boolean := false; land text; a0 bigint;
begin
  perform public.siege_tick();
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into s from public.sieges where region = p_region and status = 'pending' for update;
  if s.id is null then raise exception 'There is no siege in this land' using detail = public.err_ev('e_there_no_siege_in', '[]'::jsonb); end if;
  if now() < s.starts_at then raise exception 'The assault has not opened yet' using detail = public.err_ev('e_assault_has_not_opened', '[]'::jsonb); end if;
  if s.breached_at is not null then raise exception 'The walls are down. The battle for the land decides it now' using detail = public.err_ev('e_walls_are_down_battle', '[]'::jsonb); end if;
  if public.guild_of(c.id) is distinct from s.attacker then
    raise exception 'Only the besiegers can use a trebuchet' using detail = public.err_ev('e_treb_attack_only', '[]'::jsonb);
  end if;
  select name into land from public.regions where id = s.region;
  select z.region into here from public.zones z where z.id = c.location;
  if here = s.region or not exists (select 1 from public.region_roads rr where (rr.a = here and rr.b = s.region) or (rr.b = here and rr.a = s.region)) then
    raise exception 'A trebuchet is set up in a land next to %', land using detail = public.err_ev('e_treb_next_land', jsonb_build_array(land));
  end if;
  if c.action is not null or c.auto_monster is not null then raise exception '%', public.busy_why(c); end if;
  if s.sfx ? 'treb' then raise exception 'A trebuchet has already struck in this siege' using detail = public.err_ev('e_treb_used', '[]'::jsonb); end if;
  if not public.engine_take(s.attacker, 'trebuchet') then
    raise exception 'Your guild armoury has no % left', public.engine_name('trebuchet')
      using detail = public.err_ev('e_engine_none', jsonb_build_array(public.engine_name('trebuchet')));
  end if;
  amt := least(s.garrison_hp, round(s.garrison_max * 0.08)::bigint);
  a0 := amt; amt := public.siege_bastion(s.id, amt);
  update public.sieges set garrison_hp = garrison_hp - amt, sfx = sfx || jsonb_build_object('treb', now()) where id = s.id;
  insert into public.siege_actions (siege_id, character_id, name, side, amount, times, last_at)
  values (s.id, c.id, c.name, 'attack', amt, 1, now())
  on conflict (siege_id, character_id) do update set amount = siege_actions.amount + excluded.amount, times = siege_actions.times + 1;
  perform public.guild_note(s.attacker, format('%s''s trebuchet strikes the walls of %s.', c.name, land));
  if s.garrison_hp - amt <= 0 then
    battle := public.siege_breach(s.id, c.name);
    won := not battle;
  end if;
  return jsonb_build_object('side', 'attack', 'amount', amt, 'crit', false, 'taken', 0, 'won', won, 'battle', battle,
                            'engine', 'trebuchet', 'bastion', amt < a0);
end $$;
revoke execute on function public.siege_trebuchet(text) from public, anon;
grant execute on function public.siege_trebuchet(text) to authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The battle for the land
-- ---------------------------------------------------------------------------------------------------------------
-- Ballistae (up to 3 a side, taken from the armoury) and a caught beast (Beast Pit) fight as companies.
create or replace function public.siege_engines_field(s public.sieges, sold_hp numeric, sold_atk numeric, lvl int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare out_f jsonb := '[]'::jsonb; sd text; g uuid; foe uuid; n int; k int; crews numeric; tag text; f jsonb; uid int := 0;
begin
  foreach sd in array array['a', 'b'] loop
    g := case sd when 'a' then s.attacker else case when s.defender_kind = 'guild' then s.defender_ref::uuid end end;
    foe := case sd when 'a' then case when s.defender_kind = 'guild' then s.defender_ref::uuid end else s.attacker end;
    continue when g is null or not exists (select 1 from public.guilds where id = g);
    select coalesce(gl.tag, '') into tag from public.guilds gl where gl.id = g;
    crews := 1 + public.guild_fx(g, 'g_crews');
    select least(3, coalesce((select ge.n from public.guild_engines ge where ge.guild_id = g and ge.kind = 'ballista'), 0)) into n;
    if n > 0 then
      perform public.engine_take(g, 'ballista', n);
      for k in 1 .. n loop
        uid := uid + 1;
        f := public.siege_company_fighter(jsonb_build_object('id', -uid, 'name', '', 'icon', '🏹', 'soldiers', 1),
               sold_hp * 4 * crews, sold_atk * 3 * (1 + public.guild_fx(g, 'g_ballista')), lvl)
             || jsonb_build_object('id', 'eng:' || uid, 'name', format('Ballista of [%s]', tag), 'side', sd, 'engine', 'ballista');
        out_f := out_f || jsonb_build_array(public.lb_company_fx(f, foe));
      end loop;
    end if;
    if public.guild_fx(g, 'beast_pit') > 0 then
      uid := uid + 1;
      f := public.siege_company_fighter(jsonb_build_object('id', -uid, 'name', '', 'icon', '🐗', 'soldiers', 1),
             sold_hp * 6 * crews, sold_atk * 4, lvl)
           || jsonb_build_object('id', 'eng:' || uid, 'name', format('Caught beast of [%s]', tag), 'side', sd, 'engine', 'beast');
      out_f := out_f || jsonb_build_array(public.lb_company_fx(f, foe));
    end if;
  end loop;
  return out_f;
end $$;
revoke execute on function public.siege_engines_field(public.sieges, numeric, numeric, int) from public, anon, authenticated;

select pg_temp.patch('public.siege_battle(bigint)',
  $a$    f := f || jsonb_build_array(public.lb_company_fx(public.siege_company_fighter(co, sold_hp, sold_atk, coalesce(g.level, 1)), s.attacker));
  end loop;$a$,
  $b$    f := f || jsonb_build_array(public.lb_company_fx(public.siege_company_fighter(co, sold_hp, sold_atk, coalesce(g.level, 1)), s.attacker));
  end loop;
  f := f || public.siege_engines_field(s, sold_hp, sold_atk, coalesce(g.level, 1));  /* v0255 ballistae and beasts */$b$);

-- Each new round of a battle for the land: Second Wind, Lifeline, Rally.
create or replace function public.siege_round(p public.pvp_fights) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare s public.sieges; sd text; g uuid; ch numeric; i int; x jsonb; heroes int; down int; comps int; broken int; nf int;
begin
  select * into s from public.sieges where id = p.siege_id;
  if s.id is null then return p; end if;
  nf := jsonb_array_length(p.state -> 'f');
  foreach sd in array array['a', 'b'] loop
    g := case sd when 'a' then s.attacker else case when s.defender_kind = 'guild' then s.defender_ref::uuid end end;
    continue when g is null;
    -- Second Wind: each fallen hero gets one roll.
    ch := public.soft_up(public.guild_fx(g, 'g_second'), 0.5);
    if ch > 0 then
      for i in 0 .. nf - 1 loop
        x := p.state -> 'f' -> i;
        if x ->> 'side' = sd and x ->> 'company' is null and x ->> 'out' = 'ko' and not coalesce((x ->> 'sw')::boolean, false) then
          p := public.pvp_put(p, i, jsonb_build_object('sw', true));
          if random() < ch then
            p := public.pvp_put(p, i, jsonb_build_object('out', null, 'hp', greatest(1, round(public.pvp_fn(x, 'max') * 0.2))));
            p := public.pvp_say(p, 'info', format('%s gets a second wind and stands up again.', x ->> 'name'));
          end if;
        end if;
      end loop;
    end if;
    -- Lifeline: once, when half the side's heroes are down.
    if public.guild_fx(g, 'lifeline') > 0 and not coalesce((p.state ->> ('ll_' || sd))::boolean, false) then
      select count(*) filter (where e ->> 'company' is null), count(*) filter (where e ->> 'company' is null and e ->> 'out' = 'ko')
        into heroes, down from jsonb_array_elements(p.state -> 'f') e where e ->> 'side' = sd;
      if down > 0 and down * 2 >= heroes then
        p.state := p.state || jsonb_build_object('ll_' || sd, true);
        for i in 0 .. nf - 1 loop
          x := p.state -> 'f' -> i;
          if x ->> 'side' = sd and x ->> 'company' is null and x ->> 'out' = 'ko' then
            p := public.pvp_put(p, i, jsonb_build_object('out', null, 'hp', greatest(1, round(public.pvp_fn(x, 'max') * 0.25))));
          end if;
        end loop;
        p := public.pvp_say(p, 'info', format('Lifeline: %s fallen heroes get back up.', down));
      end if;
    end if;
    -- Rally: once, when all the side's companies are broken.
    if public.guild_fx(g, 'rally') > 0 and not coalesce((p.state ->> ('ra_' || sd))::boolean, false) then
      select count(*) filter (where e ->> 'company' is not null), count(*) filter (where e ->> 'company' is not null and e ->> 'out' is not null)
        into comps, broken from jsonb_array_elements(p.state -> 'f') e where e ->> 'side' = sd;
      if comps > 0 and broken = comps then
        p.state := p.state || jsonb_build_object('ra_' || sd, true);
        for i in 0 .. nf - 1 loop
          x := p.state -> 'f' -> i;
          if x ->> 'side' = sd and x ->> 'company' is not null then
            p := public.pvp_put(p, i, jsonb_build_object('out', null, 'hp', greatest(1, round(public.pvp_fn(x, 'max') * 0.3))));
          end if;
        end loop;
        p := public.pvp_say(p, 'info', format('Rally: %s broken companies take the field again.', comps));
      end if;
    end if;
  end loop;
  return p;
end $$;
revoke execute on function public.siege_round(public.pvp_fights) from public, anon, authenticated;

select pg_temp.patch('public.pvp_begin(pvp_fights,timestamp with time zone)',
  $a$      p.state := p.state || jsonb_build_object('pos', 0, 'round', rnd);$a$,
  $b$      p.state := p.state || jsonb_build_object('pos', 0, 'round', rnd);
      if p.siege_id is not null then p := public.siege_round(p); end if;  /* v0255 */$b$);

-- Potent Brews (every fight) and Field Packs (the battle for the land).
create or replace function public.brew_mult(cid uuid, p_siege boolean) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare g uuid := public.guild_of(cid);
begin
  if g is null then return 1; end if;
  return 1 + public.guild_fx(g, 'g_brew') + case when p_siege then public.guild_fx(g, 'g_packs') else 0 end;
end $$;
revoke execute on function public.brew_mult(uuid, boolean) from public, anon, authenticated;
select pg_temp.patch('public.pvp_use_item(pvp_fights,integer,integer,text)',
  $a$    p := public.pvp_heal(p, ai, k.heal_pct);$a$,
  $b$    p := public.pvp_heal(p, ai, k.heal_pct * public.brew_mult((a ->> 'id')::uuid, p.siege_id is not null));  /* v0255 */$b$);
select pg_temp.patch('public.battle_use(battles,text)',
  $a$round(b.hero_max_hp * k.heal_pct)::int$a$,
  $b$round(b.hero_max_hp * k.heal_pct * public.brew_mult(b.character_id, false))::int$b$);

-- Scouts: a longer muster.
select pg_temp.patch('public.siege_breach(bigint,text)',
  $a$battle_at = now() + public.siege_muster() where id = s.id;$a$,
  $b$battle_at = now() + public.siege_muster()
         + make_interval(secs => 10 * greatest(public.guild_fx(s.attacker, 'g_scouts'),
                                               public.guild_fx(case when s.defender_kind = 'guild' then s.defender_ref::uuid end, 'g_scouts')))  /* v0255 */
   where id = s.id;$b$);

-- Landing Party: guild heroes in a land with a ship passage to the besieged land are on its field too.
create or replace function public.siege_heroes(p_region text, p_guild uuid) returns setof uuid
language sql stable security definer set search_path = public as $$
  select c.id
    from public.guild_members gm
    join public.characters c on c.id = gm.character_id
    join public.zones z on z.id = c.location
   where gm.guild_id = p_guild and public.current_hp(c.id) >= 1
     and (z.region = p_region
          or (public.guild_fx(p_guild, 'landing') > 0
              and exists (select 1 from public.region_roads rr
                           where rr.kind = 'ship' and ((rr.a = z.region and rr.b = p_region) or (rr.b = z.region and rr.a = p_region)))))
   order by c.level desc, c.name
$$;

-- Victory Feast.
create or replace function public.siege_feast(p_id bigint, p_guild uuid) returns void
language plpgsql security definer set search_path = public as $$
declare s public.sieges; land text;
begin
  if p_guild is null or public.guild_fx(p_guild, 'feast') <= 0 then return; end if;
  select * into s from public.sieges where id = p_id;
  select name into land from public.regions where id = s.region;
  update public.characters c set feast_until = now() + interval '1 hour'
   where c.id in (select gm.character_id from public.guild_members gm where gm.guild_id = p_guild)
     and (c.id in (select sa.character_id from public.siege_actions sa where sa.siege_id = p_id)
          or exists (select 1 from public.zones z where z.id = c.location and z.region = s.region)
          or (s.battle ? 'units' and exists (select 1 from jsonb_array_elements(s.battle -> 'units') u where u ->> 'name' = c.name)));
  perform public.guild_note(p_guild, format('Victory Feast for %s: +10%% XP and gold for an hour for everyone who fought.', land));
end $$;
revoke execute on function public.siege_feast(bigint, uuid) from public, anon, authenticated;
select pg_temp.patch('public.siege_won(bigint,text)',
  $a$  perform public.land_set_owner(s.region, s.attacker);$a$,
  $b$  perform public.land_set_owner(s.region, s.attacker);
  perform public.siege_feast(s.id, s.attacker);  /* v0255 */$b$);
select pg_temp.patch('public.siege_lost(bigint,text)',
  $a$    perform public.guild_note(s.defender_ref::uuid, format('We held %s against %s. %s', land, s.attacker_name, p_how));$a$,
  $b$    perform public.guild_note(s.defender_ref::uuid, format('We held %s against %s. %s', land, s.attacker_name, p_how));
    perform public.siege_feast(s.id, s.defender_ref::uuid);  /* v0255 */$b$);
create or replace function public.feast_fx(cid uuid) returns numeric
language plpgsql stable security definer set search_path = public as $$
begin
  return case when (select feast_until from public.characters where id = cid) > now() then 0.10 else 0 end;
end $$;
revoke execute on function public.feast_fx(uuid) from public, anon, authenticated;
select pg_temp.patch('public.perk_bonus_calc(uuid,text)',
  $a$then public.food_fx(cid, eff) else 0 end  /* v0218 food */$a$,
  $b$then public.food_fx(cid, eff) else 0 end  /* v0218 food */
       + case when eff in ('xp_pct', 'gold_pct') then public.feast_fx(cid) else 0 end  /* v0255 Victory Feast */$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Roads, fishing, enchanting, city building
-- ---------------------------------------------------------------------------------------------------------------
-- Sea Lanes and Muster Kits.
create or replace function public.charter_road_mult(cid uuid, p_from text, p_to text) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare g uuid := public.guild_of(cid); m numeric := 1;
begin
  if g is null then return 1; end if;
  if exists (select 1 from public.region_roads rr where rr.kind = 'ship' and ((rr.a = p_from and rr.b = p_to) or (rr.b = p_from and rr.a = p_to))) then
    m := m * (1 - public.soft_up(public.guild_fx(g, 'g_sea'), 0.5));
  end if;
  if exists (select 1 from public.sieges s where s.region = p_to and s.status = 'pending'
              and (s.attacker = g or (s.defender_kind = 'guild' and s.defender_ref = g::text))) then
    m := m * (1 - public.soft_up(public.guild_fx(g, 'g_muster'), 0.5));
  end if;
  return m;
end $$;
revoke execute on function public.charter_road_mult(uuid, text, text) from public, anon, authenticated;
select pg_temp.patch('public.journey_leg_untolled(uuid,text,timestamp with time zone)',
  $a$  ends := p_at + make_interval(secs => secs);$a$,
  $b$  secs := greatest(60, secs * public.charter_road_mult(cid, cur, r.id));  /* v0255 Sea Lanes, Muster Kits */
  ends := p_at + make_interval(secs => secs);$b$);

-- Net Haul.
select pg_temp.patch('public.charter_bonus(uuid,text,text)',
  $a$  if eff = 'prof_xp' then$a$,
  $b$  if eff = 'gather_extra' and p_prof = 'fishing' then  /* v0255 Net Haul */
    v := v + coalesce((select public.guild_fx(gm.guild_id, 'g_net')
                         from public.guild_members gm join public.characters c on c.id = gm.character_id
                         join public.zones z on z.id = c.location join public.regions r on r.id = z.region
                        where gm.character_id = cid and r.owner_kind = 'guild' and r.owner_ref = gm.guild_id::text), 0);
  end if;
  if eff = 'prof_xp' then$b$);

-- Bound Essence.
select pg_temp.patch('public.ench_pay(uuid,integer,jsonb)',
  $a$declare g int := (p_cost ->> 'gold')::int;$a$,
  $b$declare g int := round((p_cost ->> 'gold')::int * (1 - public.soft_up(public.guild_fx(public.guild_of(cid), 'g_ench'), 0.5)))::int;  /* v0255 Bound Essence */$b$);

-- Raised Overnight.
create or replace function public.city_build_rush(p_id bigint, p_fac text) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.settlements; f public.city_facilities; b public.city_builds; today date := public.court_day();
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if public.charter_any(c.id, 'rush') <= 0 then
    raise exception 'That needs the Raised Overnight capstone' using detail = public.err_ev('e_rush_capstone', '[]'::jsonb);
  end if;
  select * into s from public.settlements where id = p_id;
  if s.id is null or s.guild_id is distinct from public.guild_of(c.id) then
    raise exception 'That is not your guild''s city' using detail = public.err_ev('e_rush_not_ours', '[]'::jsonb);
  end if;
  select * into b from public.city_builds where settlement_id = p_id and facility = p_fac for update;
  select * into f from public.city_facilities where id = p_fac;
  if b.settlement_id is null or b.ends_at is null or b.ends_at <= now() then
    raise exception 'The builders are not at work on that yet' using detail = public.err_ev('e_rush_not_building', '[]'::jsonb);
  end if;
  if extract(epoch from b.ends_at - now()) > f.build_secs * 0.25 then
    raise exception 'Raised Overnight works when a quarter or less of the building time is left' using detail = public.err_ev('e_rush_too_early', '[]'::jsonb);
  end if;
  if exists (select 1 from public.character_charters where character_id = c.id and (used ->> 'rush')::date = today) then
    raise exception 'You have raised a building overnight today already' using detail = public.err_ev('e_rush_today', '[]'::jsonb);
  end if;
  update public.character_charters set used = used || jsonb_build_object('rush', today) where character_id = c.id and prof = 'woodcutting';
  perform public.city_build_finish(b);
  perform public.write_log(c.id, 'info', format('Your crews raise the %s overnight.', f.name));
  return json_build_object('done', true);
end $$;
revoke execute on function public.city_build_rush(bigint, text) from public, anon;
grant execute on function public.city_build_rush(bigint, text) to authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Work Orders and Supply Contracts: the guild order board
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.guild_orders (
  id          bigint generated always as identity primary key,
  guild_id    uuid not null references public.guilds(id) on delete cascade,
  poster      uuid not null references public.characters(id) on delete cascade,
  poster_name text not null,
  prof        text not null,
  kind        text not null check (kind in ('item', 'resource', 'consumable', 'dish')),
  what        text not null,
  what_name   text not null,
  tier        int  not null default 1,
  qty         int  not null check (qty > 0),
  filled      int  not null default 0,
  gold        bigint not null default 0,    -- for the whole order, put aside when it is posted
  paid        bigint not null default 0,
  post        text not null,                -- where the parcels wait
  status      text not null default 'open' check (status in ('open', 'done', 'cancelled')),
  created_at  timestamptz not null default now(),
  closed_at   timestamptz
);
create index if not exists guild_orders_guild on public.guild_orders (guild_id, status);
alter table public.guild_orders enable row level security;
revoke all on public.guild_orders from anon, authenticated;

-- What can be ordered from a profession: what its recipes make (crafting) or its materials (gathering).
create or replace function public.order_catalog(p_prof text) returns table (kind text, what text, name text, tier int)
language sql stable security definer set search_path = public as $$
  select distinct on (x.what) x.kind, x.what, x.name, x.tier from (
    select case rc.out_kind when 'item' then 'item' when 'consumable' then 'consumable' else 'resource' end kind, rc.out_id what,
           coalesce(it.name, k.name, rs.name, rc.name) name, rc.tier
      from public.recipes rc
      left join public.item_templates it on rc.out_kind = 'item' and it.id = rc.out_id
      left join public.consumables k on rc.out_kind = 'consumable' and k.id = rc.out_id
      left join public.resources rs on rc.out_kind = 'resource' and rs.id = rc.out_id
     where rc.prof = p_prof and rc.out_kind in ('item', 'consumable', 'resource')
    union all
    select 'resource', r.id, r.name, r.tier from public.resources r
     where public.charter_res_prof(r.kind) = p_prof
    union all
    select 'dish', d.id::text, d.name, greatest(1, round(d.tier))::int from public.dishes d
     where p_prof = 'cooking'
  ) x order by x.what, x.tier
$$;
revoke execute on function public.order_catalog(text) from public, anon, authenticated;

create or replace function public.orders_state() returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; g uuid; mine jsonb;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  g := public.guild_of(c.id);
  if g is null then return json_build_object('guild', false); end if;
  select coalesce(jsonb_object_agg(n.prof, cn.rank), '{}'::jsonb) into mine
    from public.character_charter_nodes cn join public.charter_nodes n on n.id = cn.node_id
   where cn.character_id = c.id and n.effect = 'orders' and cn.rank > 0;
  return json_build_object('guild', true, 'me', c.id, 'at_post', public.mail_is_post(c.location), 'can_fill', mine,
    'orders', coalesce((select json_agg(json_build_object('id', o.id, 'poster', o.poster, 'poster_name', o.poster_name, 'prof', o.prof,
        'kind', o.kind, 'what', o.what, 'what_name', o.what_name, 'tier', o.tier, 'qty', o.qty, 'filled', o.filled,
        'gold', o.gold, 'post', o.post, 'post_name', (select z.name from public.zones z where z.id = o.post), 'created_at', o.created_at,
        'have', case when mine ? o.prof then public.order_have(c.id, o) else 0 end) order by o.created_at desc)
      from public.guild_orders o where o.guild_id = g and o.status = 'open'), '[]'::json));
end $$;

-- How many pieces of an order a hero could hand over now.
create or replace function public.order_have(cid uuid, o public.guild_orders) returns int
language sql stable security definer set search_path = public as $$
  select case o.kind
    when 'resource' then coalesce((select sum(qty) from public.character_resources where character_id = cid and resource_id = o.what), 0)::int
    when 'consumable' then coalesce((select qty from public.character_consumables where character_id = cid and consumable_id = o.what), 0)
    when 'dish' then coalesce((select qty from public.character_dishes where character_id = cid and dish_id::text = o.what), 0)
    else (select count(*)::int from public.inventory i
           where i.character_id = cid and i.item_id = o.what and not i.equipped and not i.locked
             and not exists (select 1 from public.character_runes cr where cr.socketed_in = i.id)) end
$$;
revoke execute on function public.order_have(uuid, public.guild_orders) from public, anon, authenticated;
revoke execute on function public.orders_state() from public, anon;
grant execute on function public.orders_state() to authenticated;

create or replace function public.order_catalog_for(p_prof text) returns json
language plpgsql stable security definer set search_path = public as $$
begin
  return coalesce((select json_agg(json_build_object('kind', x.kind, 'what', x.what, 'name', x.name, 'tier', x.tier) order by x.tier, x.name)
                     from public.order_catalog(p_prof) x), '[]'::json);
end $$;
revoke execute on function public.order_catalog_for(text) from public, anon;
grant execute on function public.order_catalog_for(text) to authenticated;

create or replace function public.order_post(p_prof text, p_what text, p_qty int, p_gold bigint) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; g uuid; x record;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  g := public.guild_of(c.id);
  if g is null then raise exception 'Join a guild to use its order board' using detail = public.err_ev('e_order_no_guild', '[]'::jsonb); end if;
  if not public.mail_is_post(c.location) then
    raise exception 'Post orders at a post in a city or village: the parcels wait there' using detail = public.err_ev('e_order_at_post', '[]'::jsonb);
  end if;
  select * into x from public.order_catalog(p_prof) oc where oc.what = p_what limit 1;
  if x.what is null then raise exception 'That cannot be ordered from this profession' using detail = public.err_ev('e_order_what', '[]'::jsonb); end if;
  if coalesce(p_qty, 0) < 1 or p_qty > (case when x.kind = 'item' then 20 else 999 end) then
    raise exception 'Order between 1 and % pieces', case when x.kind = 'item' then 20 else 999 end
      using detail = public.err_ev('e_order_qty', jsonb_build_array(case when x.kind = 'item' then 20 else 999 end));
  end if;
  if coalesce(p_gold, -1) < 0 or p_gold > 10000000 then
    raise exception 'Offer between 0 and 10,000,000 gold' using detail = public.err_ev('e_order_gold', '[]'::jsonb);
  end if;
  if c.gold < p_gold then
    raise exception 'You need % gold to put aside for this order', p_gold using detail = public.err_ev('e_order_need_gold', jsonb_build_array(p_gold));
  end if;
  if (select count(*) from public.guild_orders where poster = c.id and status = 'open') >= 8 then
    raise exception 'You can have at most 8 open orders' using detail = public.err_ev('e_order_max', '[]'::jsonb);
  end if;
  update public.characters set gold = gold - p_gold where id = c.id;
  insert into public.guild_orders (guild_id, poster, poster_name, prof, kind, what, what_name, tier, qty, gold, post)
  values (g, c.id, c.name, p_prof, x.kind, x.what, x.name, x.tier, p_qty, p_gold, c.location);
  perform public.guild_note(g, format('%s posted an order: %s × %s for %s gold.', c.name, p_qty, x.name, p_gold));
  return public.orders_state();
end $$;
revoke execute on function public.order_post(text, text, int, bigint) from public, anon;
grant execute on function public.order_post(text, text, int, bigint) to authenticated;

create or replace function public.order_fill(p_id bigint, p_qty int) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; o public.guild_orders; q int; rank int; pay bigint; ids bigint[]; rows jsonb := '[]'::jsonb;
  rs jsonb := '{}'::jsonb; xp int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into o from public.guild_orders where id = p_id for update;
  if o.id is null or o.status <> 'open' or o.guild_id is distinct from public.guild_of(c.id) then
    raise exception 'That order is gone' using detail = public.err_ev('e_order_gone', '[]'::jsonb);
  end if;
  if o.poster = c.id then raise exception 'You cannot fill your own order' using detail = public.err_ev('e_order_own', '[]'::jsonb); end if;
  select max(cn.rank) into rank from public.character_charter_nodes cn join public.charter_nodes n on n.id = cn.node_id
   where cn.character_id = c.id and n.prof = o.prof and n.effect = 'orders' and cn.rank > 0;
  if rank is null then
    raise exception 'Filling orders needs Work Orders or Supply Contracts in that charter' using detail = public.err_ev('e_order_perk', '[]'::jsonb);
  end if;
  if not public.mail_is_post(c.location) then
    raise exception 'Hand orders in at a post in a city or village' using detail = public.err_ev('e_order_fill_post', '[]'::jsonb);
  end if;
  q := least(coalesce(p_qty, 0), o.qty - o.filled);
  if q < 1 then raise exception 'Order between 1 and % pieces', o.qty - o.filled using detail = public.err_ev('e_order_qty', jsonb_build_array(o.qty - o.filled)); end if;
  if public.order_have(c.id, o) < q then
    raise exception 'You have % of %', public.order_have(c.id, o), o.what_name using detail = public.err_ev('e_order_short', jsonb_build_array(public.order_have(c.id, o), o.what_name));
  end if;
  if o.kind = 'resource' then
    perform public.res_take(c.id, o.what, q);
    rs := jsonb_build_object(o.what, q);
  elsif o.kind = 'consumable' then
    update public.character_consumables set qty = qty - q where character_id = c.id and consumable_id = o.what;
    insert into public.character_consumables (character_id, consumable_id, qty) values (o.poster, o.what, q)
    on conflict (character_id, consumable_id) do update set qty = character_consumables.qty + excluded.qty;
  elsif o.kind = 'dish' then
    update public.character_dishes set qty = qty - q where character_id = c.id and dish_id::text = o.what;
    insert into public.character_dishes (character_id, dish_id, qty) values (o.poster, o.what::bigint, q)
    on conflict (character_id, dish_id) do update set qty = character_dishes.qty + excluded.qty;
  else
    select array_agg(id) into ids from (
      select i.id from public.inventory i
       where i.character_id = c.id and i.item_id = o.what and not i.equipped and not i.locked
         and not exists (select 1 from public.character_runes cr where cr.socketed_in = i.id)
       order by (i.maker_id = c.id) desc, i.quality_mult desc, i.id limit q) t;
    select coalesce(jsonb_agg(to_jsonb(i) order by i.id), '[]'::jsonb) into rows from public.inventory i where i.id = any(ids);
    delete from public.inventory where id = any(ids);
  end if;
  if o.kind in ('item', 'resource') then
    insert into public.mail (from_id, from_name, to_id, subject, body, gold, items, res, post, from_post, arrives_at)
    values (c.id, c.name, o.poster, left(format('Order: %s × %s', q, o.what_name), 60), '', 0, rows, rs, o.post, c.location,
            now() + make_interval(secs => public.mail_parcel_secs(c.location, o.post)));
  end if;
  pay := case when o.filled + q >= o.qty then o.gold - o.paid else floor(o.gold::numeric * q / o.qty)::bigint end;
  update public.guild_orders set filled = filled + q, paid = paid + pay,
         status = case when filled + q >= qty then 'done' else 'open' end,
         closed_at = case when filled + q >= qty then now() end
   where id = o.id;
  update public.characters set gold = least(2000000000, gold::bigint + pay)::int where id = c.id;
  xp := round(q * case when o.kind = 'resource' then greatest(1, o.tier) else 5 * greatest(1, o.tier) end * (1 + 0.04 * rank))::int;
  perform public.prof_gain(c.id, o.prof, xp);
  perform public.write_log(c.id, 'info', format('You fill %s × %s of %s''s order and earn %s gold.', q, o.what_name, o.poster_name, pay));
  perform public.write_log(o.poster, 'info', format('%s filled %s × %s of your order.', c.name, q, o.what_name));
  return public.orders_state();
end $$;
revoke execute on function public.order_fill(bigint, int) from public, anon;
grant execute on function public.order_fill(bigint, int) to authenticated;

create or replace function public.order_cancel(p_id bigint) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; o public.guild_orders;
begin
  c := public.my_character();
  select * into o from public.guild_orders where id = p_id for update;
  if o.id is null or o.status <> 'open' or o.poster is distinct from c.id then
    raise exception 'That order is gone' using detail = public.err_ev('e_order_gone', '[]'::jsonb);
  end if;
  update public.guild_orders set status = 'cancelled', closed_at = now() where id = o.id;
  update public.characters set gold = least(2000000000, gold::bigint + (o.gold - o.paid))::int where id = c.id;
  return public.orders_state();
end $$;
revoke execute on function public.order_cancel(bigint) from public, anon;
grant execute on function public.order_cancel(bigint) to authenticated;

-- Orders of heroes who leave the guild are called off and the gold goes back.
create or replace function public.guild_orders_on_leave() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.characters c set gold = least(2000000000, c.gold::bigint + x.back)::int
    from (select poster, sum(gold - paid) back from public.guild_orders
           where poster = old.character_id and guild_id = old.guild_id and status = 'open' group by poster) x
   where c.id = x.poster;
  update public.guild_orders set status = 'cancelled', closed_at = now()
   where poster = old.character_id and guild_id = old.guild_id and status = 'open';
  return old;
end $$;
drop trigger if exists guild_orders_on_leave on public.guild_members;
create trigger guild_orders_on_leave after delete on public.guild_members for each row execute function public.guild_orders_on_leave();

-- ---- Ukrainian (written by scripts/l10n0187/gen.mjs) ----
-- Interface, patch notes and journal lines (67)
with t(k, uk, src) as (values
  ('🌙 Raise it overnight', '🌙 Звести за ніч', '🌙 Raise it overnight'),
  ('Guild capstones: <strong>Breaker of Gates</strong> (your assault strikes hit twice as hard), <strong>Collapse</strong> (your first assault strike of a siege also tears down 10% of the garrison), <strong>Rune of Thorns</strong> (attackers of your guild''s walls take back 5% of the damage they deal), <strong>Outriders</strong> (your guild''s away heroes fight the battle for the land with +15% HP), <strong>Wildfire</strong>, <strong>Trebuchet</strong>, <strong>Bastion Crystal</strong>, <strong>Lifeline</strong>, <strong>Rally</strong>, <strong>Beast Pit</strong>, <strong>Landing Party</strong>, <strong>Victory Feast</strong> and <strong>Raised Overnight</strong>.', 'Гільдійні вершини: <strong>Трощитель брам</strong> (твої штурмові удари вдвічі сильніші), <strong>Обвал</strong> (твій перший штурмовий удар в облозі ще й знімає 10% гарнізону), <strong>Руна терну</strong> (нападники на мури твоєї гільдії отримують назад 5% завданої шкоди), <strong>Роз’їзди</strong> (відсутні герої твоєї гільдії б’ються в битві за землю з +15% здоров’я), <strong>Дикий вогонь</strong>, <strong>Требушет</strong>, <strong>Кристал бастіону</strong>, <strong>Рятівна нитка</strong>, <strong>Згуртування</strong>, <strong>Звірина яма</strong>, <strong>Десант</strong>, <strong>Бенкет перемоги</strong> і <strong>Зведено за ніч</strong>.', 'Guild capstones: <strong>Breaker of Gates</strong> (your assault strikes hit twice as hard), <strong>Collapse</strong> (your first assault strike of a siege also tears down 10% of the garrison), <strong>Rune of Thorns</strong> (attackers of your guild''s walls take back 5% of the damage they deal), <strong>Outriders</strong> (your guild''s away heroes fight the battle for the land with +15% HP), <strong>Wildfire</strong>, <strong>Trebuchet</strong>, <strong>Bastion Crystal</strong>, <strong>Lifeline</strong>, <strong>Rally</strong>, <strong>Beast Pit</strong>, <strong>Landing Party</strong>, <strong>Victory Feast</strong> and <strong>Raised Overnight</strong>.'),
  ('<strong>Siege engines</strong> go to the guild armoury. Woodworking specialists build battering rams, ballistae and trebuchets at the Woodworking Master; Alchemy specialists brew fire pots at the Alchemy Master. In an assault any member can strike with a ram (adds 3% of the garrison) or throw a fire pot (a 50% stronger strike). A trebuchet strikes 8% off a garrison from a neighbouring land, once per siege. Up to 3 ballistae of each side join the battle for the land as companies.', '<strong>Облогові машини</strong> йдуть до арсеналу гільдії. Фахівці деревообробки будують тарани, балісти й требушети в Майстра деревообробки; фахівці алхімії варять вогняні горщики в Майстра алхімії. Під час штурму будь-хто з гільдії може вдарити тараном (додає 3% гарнізону) або кинути вогняний горщик (удар на 50% сильніший). Требушет знімає 8% гарнізону з сусідньої землі, раз за облогу. До 3 баліст кожної сторони стають ротами в битві за землю.', '<strong>Siege engines</strong> go to the guild armoury. Woodworking specialists build battering rams, ballistae and trebuchets at the Woodworking Master; Alchemy specialists brew fire pots at the Alchemy Master. In an assault any member can strike with a ram (adds 3% of the garrison) or throw a fire pot (a 50% stronger strike). A trebuchet strikes 8% off a garrison from a neighbouring land, once per siege. Up to 3 ballistae of each side join the battle for the land as companies.'),
  ('<strong>Guild orders</strong>: in the Guild tab, members post orders for gear, potions, dishes or materials with the gold put aside. A specialist with Work Orders or Supply Contracts in that profession''s charter fills them by parcel to the post where the order was posted, and is paid for each piece.', '<strong>Замовлення гільдії</strong>: на вкладці Гільдія учасники розміщують замовлення на спорядження, зілля, страви чи матеріали, відкладаючи під них золото. Фахівець із Замовленнями чи Контрактами на постачання в грамоті цієї професії виконує їх посилкою на ту пошту, де розмістили замовлення, і отримує плату за кожну річ.', '<strong>Guild orders</strong>: in the Guild tab, members post orders for gear, potions, dishes or materials with the gold put aside. A specialist with Work Orders or Supply Contracts in that profession''s charter fills them by parcel to the post where the order was posted, and is paid for each piece.'),
  ('📋 Guild orders', '📋 Замовлення гільдії', '📋 Guild orders'),
  ('Post an order', 'Розмістити замовлення', 'Post an order'),
  ('Order gear, potions, dishes or materials from your guild''s specialists. The gold is put aside when you post; a specialist with Work Orders or Supply Contracts in that profession''s charter fills the order by parcel to the post where you posted it, and is paid for each piece.', 'Замовляй спорядження, зілля, страви чи матеріали у фахівців своєї гільдії. Золото відкладається, коли ти розміщуєш замовлення; фахівець із Замовленнями чи Контрактами на постачання в грамоті цієї професії виконує його посилкою на пошту, де ти його розмістив, і отримує плату за кожну річ.', 'Order gear, potions, dishes or materials from your guild''s specialists. The gold is put aside when you post; a specialist with Work Orders or Supply Contracts in that profession''s charter fills the order by parcel to the post where you posted it, and is paid for each piece.'),
  ('Post orders at a post in a city or village: the parcels wait there.', 'Розміщуй замовлення на пошті в місті чи селі: посилки чекатимуть там.', 'Post orders at a post in a city or village: the parcels wait there.'),
  ('Profession', 'Професія', 'Profession'),
  ('Find', 'Пошук', 'Find'),
  ('What to order', 'Що замовити', 'What to order'),
  ('Nothing to order from this profession yet.', 'У цієї професії поки нічого замовити.', 'Nothing to order from this profession yet.'),
  ('Gold for all', 'Золото за все', 'Gold for all'),
  ('Post', 'Розмістити', 'Post'),
  ('No open orders.', 'Відкритих замовлень немає.', 'No open orders.'),
  ('How many to send', 'Скільки надіслати', 'How many to send'),
  ('Fill', 'Виконати', 'Fill'),
  ('Hand orders in at a post in a city or village.', 'Виконуй замовлення на пошті в місті чи селі.', 'Hand orders in at a post in a city or village.'),
  ('name', 'назва', 'name'),
  ('tier {0}', 'ступінь {0}', 'tier {0}'),
  ('You have {0}', 'У тебе {0}', 'You have {0}'),
  ('⚙ Siege engines', '⚙ Облогові машини', '⚙ Siege engines'),
  ('Siege engines go to a guild armoury. Join a guild first.', 'Облогові машини йдуть до арсеналу гільдії. Спершу вступи до гільдії.', 'Siege engines go to a guild armoury. Join a guild first.'),
  ('Engines you build go to your guild''s armoury. Any member can take a ram or a fire pot into an assault; ballistae join the battle for the land by themselves.', 'Збудовані машини йдуть до арсеналу твоєї гільдії. Будь-хто з гільдії може взяти таран чи вогняний горщик на штурм; балісти стають до битви за землю самі.', 'Engines you build go to your guild''s armoury. Any member can take a ram or a fire pot into an assault; ballistae join the battle for the land by themselves.'),
  ('Guild armoury', 'Арсенал гільдії', 'Guild armoury'),
  ('In the armoury', 'В арсеналі', 'In the armoury'),
  ('Needs its perk in your charter.', 'Потрібне відповідне вміння у твоїй грамоті.', 'Needs its perk in your charter.'),
  ('🪵 Strike with a ram ({0})', '🪵 Вдарити тараном ({0})', '🪵 Strike with a ram ({0})'),
  ('🔥 Throw a fire pot ({0})', '🔥 Кинути вогняний горщик ({0})', '🔥 Throw a fire pot ({0})'),
  ('🪨 Trebuchet strike from here ({0})', '🪨 Удар требушетом звідси ({0})', '🪨 Trebuchet strike from here ({0})'),
  ('Once per siege: 8% of the garrison.', 'Раз за облогу: 8% гарнізону.', 'Once per siege: 8% of the garrison.'),
  ('Battering Ram', 'Таран', 'Battering Ram'),
  ('Ballista', 'Баліста', 'Ballista'),
  ('Trebuchet', 'Требушет', 'Trebuchet'),
  ('Fire Pot', 'Вогняний горщик', 'Fire Pot'),
  ('Adds 3% of the garrison to one assault strike.', 'Додає 3% гарнізону до одного штурмового удару.', 'Adds 3% of the garrison to one assault strike.'),
  ('Up to 3 join each battle for the land as companies.', 'До 3 стають ротами в кожній битві за землю.', 'Up to 3 join each battle for the land as companies.'),
  ('Strikes 8% off a garrison from a neighbouring land, once per siege.', 'Знімає 8% гарнізону з сусідньої землі, раз за облогу.', 'Strikes 8% off a garrison from a neighbouring land, once per siege.'),
  ('Makes one assault strike 50% stronger.', 'Робить один штурмовий удар на 50% сильнішим.', 'Makes one assault strike 50% stronger.'),
  ('Built and sent to the guild armoury.', 'Збудовано й відправлено до арсеналу гільдії.', 'Built and sent to the guild armoury.'),
  ('Order posted. The gold is put aside for it.', 'Замовлення розміщено. Золото під нього відкладено.', 'Order posted. The gold is put aside for it.'),
  ('Sent by parcel. You are paid.', 'Надіслано посилкою. Тобі заплатили.', 'Sent by parcel. You are paid.'),
  ('Order called off. The gold left over is back.', 'Замовлення скасовано. Залишок золота повернувся.', 'Order called off. The gold left over is back.'),
  ('Siege engines', 'Облогові машини', 'Siege engines'),
  ('Siege engines: every charter perk now works. Woodworking specialists build battering rams, ballistae and trebuchets at the Woodworking Master, Alchemy specialists brew fire pots at the Alchemy Master. They go to the guild armoury, and Quick Assembly makes them cheaper.', 'Облогові машини: тепер діють усі вміння грамот. Фахівці деревообробки будують тарани, балісти й требушети в Майстра деревообробки, фахівці алхімії варять вогняні горщики в Майстра алхімії. Усе йде до арсеналу гільдії, а Швидке складання їх здешевлює.', 'Siege engines: every charter perk now works. Woodworking specialists build battering rams, ballistae and trebuchets at the Woodworking Master, Alchemy specialists brew fire pots at the Alchemy Master. They go to the guild armoury, and Quick Assembly makes them cheaper.'),
  ('In an assault, any member can strike with a ram (adds 3% of the garrison) or throw a fire pot (a 50% stronger strike). Wildfire pots burn through wall wards and halve the defenders'' repairs for a minute. A trebuchet strikes 8% off a garrison from a neighbouring land, once per siege. Up to 3 ballistae of each side join the battle for the land as companies.', 'Під час штурму будь-хто з гільдії може вдарити тараном (додає 3% гарнізону) або кинути вогняний горщик (удар на 50% сильніший). Горщики Дикого вогню пропалюють обереги мурів і на хвилину вдвічі зменшують ремонти захисників. Требушет знімає 8% гарнізону з сусідньої землі, раз за облогу. До 3 баліст кожної сторони стають ротами в битві за землю.', 'In an assault, any member can strike with a ram (adds 3% of the garrison) or throw a fire pot (a 50% stronger strike). Wildfire pots burn through wall wards and halve the defenders'' repairs for a minute. A trebuchet strikes 8% off a garrison from a neighbouring land, once per siege. Up to 3 ballistae of each side join the battle for the land as companies.'),
  ('The battle for the land: Engine Crews toughen ballistae and beasts, Beast Pit sends a caught beast to fight for the guild, Second Wind may get fallen heroes up, Lifeline gets them all up once, Rally brings the broken companies back once, Field Packs make belt healing stronger, Landing Party calls heroes from lands with a ship passage, Bastion Crystal holds the garrison at a tenth for two minutes once per siege, and Scouts lengthen the muster.', 'Битва за землю: Обслуга машин робить балісти й звірів міцнішими, Звірина яма посилає спійманого звіра битися за гільдію, Друге дихання може підняти полеглих героїв, Рятівна нитка раз піднімає їх усіх, Згуртування раз повертає розбиті роти, Польові торби посилюють лікування з пояса, Десант кличе героїв із земель із морським шляхом, Кристал бастіону раз за облогу дві хвилини тримає гарнізон на десятій частині, а Розвідники подовжують збір.', 'The battle for the land: Engine Crews toughen ballistae and beasts, Beast Pit sends a caught beast to fight for the guild, Second Wind may get fallen heroes up, Lifeline gets them all up once, Rally brings the broken companies back once, Field Packs make belt healing stronger, Landing Party calls heroes from lands with a ship passage, Bastion Crystal holds the garrison at a tenth for two minutes once per siege, and Scouts lengthen the muster.'),
  ('Everywhere: Potent Brews (potions heal more), Bound Essence (cheaper enchanting), Sea Lanes (shorter sea passages), Muster Kits (quicker roads to your guild''s sieges), Net Haul (more fish in your guild''s lands), Victory Feast (+10% XP and gold for an hour after a siege won or a land held) and Raised Overnight (finish a guild city project in its last quarter, once a day).', 'Усюди: Міцні настої (зілля лікують більше), Зв’язана есенція (дешевше зачарування), Морські шляхи (коротші морські переправи), Похідні набори (швидші дороги до облог твоєї гільдії), Улов сітями (більше риби в землях гільдії), Бенкет перемоги (+10% досвіду й золота на годину після виграної облоги чи втриманої землі) і Зведено за ніч (заверши будову міста гільдії в її останній чверті, раз на день).', 'Everywhere: Potent Brews (potions heal more), Bound Essence (cheaper enchanting), Sea Lanes (shorter sea passages), Muster Kits (quicker roads to your guild''s sieges), Net Haul (more fish in your guild''s lands), Victory Feast (+10% XP and gold for an hour after a siege won or a land held) and Raised Overnight (finish a guild city project in its last quarter, once a day).'),
  ('Guild orders: a new order board in the Guild tab. Post an order for gear, potions, dishes or materials with the gold put aside; a specialist with Work Orders or Supply Contracts in that profession''s charter fills it by parcel to your post, is paid for each piece and earns profession XP.', 'Замовлення гільдії: нова дошка замовлень на вкладці Гільдія. Розмісти замовлення на спорядження, зілля, страви чи матеріали з відкладеним золотом; фахівець із Замовленнями чи Контрактами на постачання в грамоті цієї професії виконає його посилкою на твою пошту, отримає плату за кожну річ і досвід професії.', 'Guild orders: a new order board in the Guild tab. Post an order for gear, potions, dishes or materials with the gold put aside; a specialist with Work Orders or Supply Contracts in that profession''s charter fills it by parcel to your post, is paid for each piece and earns profession XP.'),
  ('Raised overnight: the building is open.', 'Зведено за ніч: будівля відкрита.', 'Raised overnight: the building is open.'),
  ('Your trebuchet strikes the garrison for {0}.', 'Твій требушет знімає з гарнізону {0}.', 'Your trebuchet strikes the garrison for {0}.'),
  ('The Bastion Crystal holds the garrison at a tenth.', 'Кристал бастіону тримає гарнізон на десятій частині.', 'The Bastion Crystal holds the garrison at a tenth.'),
  ('{0} built {1} × {2} for the armoury.', '{0} збудував {1} × {2} для арсеналу.', '{0} built {1} × {2} for the armoury.'),
  ('{0} filled {1} × {2} of your order.', '{0} виконав {1} × {2} з твого замовлення.', '{0} filled {1} × {2} of your order.'),
  ('{0} gets a second wind and stands up again.', '{0} отримує друге дихання й знову підводиться.', '{0} gets a second wind and stands up again.'),
  ('{0} posted an order: {1} × {2} for {3} gold.', '{0} розмістив замовлення: {1} × {2} за {3} золота.', '{0} posted an order: {1} × {2} for {3} gold.'),
  ('{0}''s trebuchet strikes the walls of {1}.', 'Требушет {0} б’є по мурах {1}.', '{0}''s trebuchet strikes the walls of {1}.'),
  ('Ballista of [{0}]', 'Баліста [{0}]', 'Ballista of [{0}]'),
  ('Caught beast of [{0}]', 'Спійманий звір [{0}]', 'Caught beast of [{0}]'),
  ('Lifeline: {0} fallen heroes get back up.', 'Рятівна нитка: {0} полеглих героїв знову на ногах.', 'Lifeline: {0} fallen heroes get back up.'),
  ('Order: {0} × {1}', 'Замовлення: {0} × {1}', 'Order: {0} × {1}'),
  ('Rally: {0} broken companies take the field again.', 'Згуртування: {0} розбитих рот знову на полі.', 'Rally: {0} broken companies take the field again.'),
  ('The Bastion Crystal flares: the garrison holds for two minutes.', 'Кристал бастіону спалахує: гарнізон тримається дві хвилини.', 'The Bastion Crystal flares: the garrison holds for two minutes.'),
  ('Victory Feast for {0}: +10% XP and gold for an hour for everyone who fought.', 'Бенкет перемоги за {0}: +10% досвіду й золота на годину для всіх, хто бився.', 'Victory Feast for {0}: +10% XP and gold for an hour for everyone who fought.'),
  ('You build {0} × {1} for the guild armoury.', 'Ти будуєш {0} × {1} для арсеналу гільдії.', 'You build {0} × {1} for the guild armoury.'),
  ('You fill {0} × {1} of {2}''s order and earn {3} gold.', 'Ти виконуєш {0} × {1} із замовлення {2} і заробляєш {3} золота.', 'You fill {0} × {1} of {2}''s order and earn {3} gold.'),
  ('Your crews raise the {0} overnight.', 'Твої бригади зводять {0} за ніч.', 'Your crews raise the {0} overnight.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.25.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (26)
with t(k, uk, src) as (values
  ('e_engine_attack_only', 'Облогові машини — для облягальників', 'Siege engines are for the besiegers'),
  ('e_engine_gold', '{0} × {1} коштує {2} золота. У тебе {3}', '{0} × {1} costs {2} gold. You have {3}'),
  ('e_engine_no_guild', 'Облогові машини йдуть до арсеналу гільдії. Спершу вступи до гільдії', 'Siege engines go to a guild armoury. Join a guild first'),
  ('e_engine_none', 'В арсеналі твоєї гільдії не лишилося: {0}', 'Your guild armoury has no {0} left'),
  ('e_engine_perk', 'Щоб збудувати {0}, потрібне відповідне вміння в грамоті професії {1}', 'Building a {0} needs its perk in your {1} charter'),
  ('e_engine_unknown', 'Такої машини немає', 'There is no such engine'),
  ('e_order_at_post', 'Розміщуй замовлення на пошті в місті чи селі: посилки чекатимуть там', 'Post orders at a post in a city or village: the parcels wait there'),
  ('e_order_fill_post', 'Виконуй замовлення на пошті в місті чи селі', 'Hand orders in at a post in a city or village'),
  ('e_order_gold', 'Пропонуй від 0 до 10 000 000 золота', 'Offer between 0 and 10,000,000 gold'),
  ('e_order_gone', 'Цього замовлення вже немає', 'That order is gone'),
  ('e_order_max', 'Можна мати щонайбільше 8 відкритих замовлень', 'You can have at most 8 open orders'),
  ('e_order_need_gold', 'Щоб відкласти під це замовлення, потрібно {0} золота', 'You need {0} gold to put aside for this order'),
  ('e_order_no_guild', 'Вступи до гільдії, щоб користуватися її дошкою замовлень', 'Join a guild to use its order board'),
  ('e_order_own', 'Не можна виконати власне замовлення', 'You cannot fill your own order'),
  ('e_order_perk', 'Щоб виконувати замовлення, потрібні Замовлення чи Контракти на постачання в цій грамоті', 'Filling orders needs Work Orders or Supply Contracts in that charter'),
  ('e_order_qty', 'Замовляй від 1 до {0} штук', 'Order between 1 and {0} pieces'),
  ('e_order_short', 'У тебе {0} з {1}', 'You have {0} of {1}'),
  ('e_order_what', 'Цього не можна замовити в цієї професії', 'That cannot be ordered from this profession'),
  ('e_rush_capstone', 'Для цього потрібна вершина Зведено за ніч', 'That needs the Raised Overnight capstone'),
  ('e_rush_not_building', 'Будівельники ще не взялися за це', 'The builders are not at work on that yet'),
  ('e_rush_not_ours', 'Це не місто твоєї гільдії', 'That is not your guild''s city'),
  ('e_rush_today', 'Сьогодні ти вже звів будівлю за ніч', 'You have raised a building overnight today already'),
  ('e_rush_too_early', 'Зведено за ніч діє, коли лишилася чверть часу будівництва чи менше', 'Raised Overnight works when a quarter or less of the building time is left'),
  ('e_treb_attack_only', 'Требушетом можуть користуватися лише облягальники', 'Only the besiegers can use a trebuchet'),
  ('e_treb_next_land', 'Требушет ставлять у землі поруч із {0}', 'A trebuchet is set up in a land next to {0}'),
  ('e_treb_used', 'Требушет уже вдарив у цій облозі', 'A trebuchet has already struck in this siege')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.25.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (24)
with t(k, uk, src) as (values
  ('Brew fire pots for your guild''s armoury at the Alchemy Master. A fire pot makes one assault strike 50% stronger; each rank +5%.', 'Вари вогняні горщики для арсеналу гільдії в Майстра алхімії. Вогняний горщик робить один штурмовий удар на 50% сильнішим; кожен ранг +5%.', 'Brew fire pots for your guild''s armoury at the Alchemy Master. A fire pot makes one assault strike 50% stronger; each rank +5%.'),
  ('Each rank: potions and medicine your guild''s heroes use heal 3% more, in every fight.', 'Кожен ранг: зілля й ліки, якими користуються герої твоєї гільдії, лікують на 3% більше, у будь-якому бою.', 'Each rank: potions and medicine your guild''s heroes use heal 3% more, in every fight.'),
  ('Your guild''s fire pots burn through wall wards, and for a minute after each one the defenders'' repairs are halved.', 'Вогняні горщики твоєї гільдії пропалюють обереги мурів, а хвилину після кожного ремонти захисників удвічі слабші.', 'Your guild''s fire pots burn through wall wards, and for a minute after each one the defenders'' repairs are halved.'),
  ('When your guild takes a land or holds it in a siege, every member who fought or stood in the land gets +10% XP and gold for an hour.', 'Коли твоя гільдія захоплює землю чи втримує її в облозі, кожен учасник, що бився чи стояв у цій землі, отримує +10% досвіду й золота на годину.', 'When your guild takes a land or holds it in a siege, every member who fought or stood in the land gets +10% XP and gold for an hour.'),
  ('Each rank: your guild''s heroes pay 3% less gold for enchanting.', 'Кожен ранг: герої твоєї гільдії платять за зачарування на 3% менше золота.', 'Each rank: your guild''s heroes pay 3% less gold for enchanting.'),
  ('Each rank: your guild''s sea passages are 3% shorter.', 'Кожен ранг: морські переправи твоєї гільдії на 3% коротші.', 'Each rank: your guild''s sea passages are 3% shorter.'),
  ('Each rank: your guild''s heroes fishing in lands the guild holds catch 3% more.', 'Кожен ранг: герої твоєї гільдії, що рибалять у землях гільдії, ловлять на 3% більше.', 'Each rank: your guild''s heroes fishing in lands the guild holds catch 3% more.'),
  ('Your guild''s heroes in a land with a ship passage to a besieged land fight its battle for the land too.', 'Герої твоєї гільдії в землі з морським шляхом до обложеної землі теж б’ються в її битві за землю.', 'Your guild''s heroes in a land with a ship passage to a besieged land fight its battle for the land too.'),
  ('Once per siege of your guild''s land, the garrison cannot drop below 10% for two minutes.', 'Раз за облогу землі твоєї гільдії гарнізон дві хвилини не може впасти нижче 10%.', 'Once per siege of your guild''s land, the garrison cannot drop below 10% for two minutes.'),
  ('Each rank: in the battle for the land, a fallen hero of your guild has a 3% chance to get up with 20% HP when the next round begins.', 'Кожен ранг: у битві за землю полеглий герой твоєї гільдії має 3% шансу підвестися з 20% здоров’я на початку наступного раунду.', 'Each rank: in the battle for the land, a fallen hero of your guild has a 3% chance to get up with 20% HP when the next round begins.'),
  ('Once per battle for the land, when half your guild''s heroes on the field have fallen, they all get up with 25% HP.', 'Раз за битву за землю, коли половина героїв твоєї гільдії на полі полягла, усі вони підводяться з 25% здоров’я.', 'Once per battle for the land, when half your guild''s heroes on the field have fallen, they all get up with 25% HP.'),
  ('Each rank: your guild''s heroes travel 3% faster to a land the guild besieges or defends.', 'Кожен ранг: герої твоєї гільдії на 3% швидше дістаються до землі, яку гільдія облягає чи захищає.', 'Each rank: your guild''s heroes travel 3% faster to a land the guild besieges or defends.'),
  ('Each rank: in the battle for the land, belt potions and medicine heal your guild''s heroes 2% more.', 'Кожен ранг: у битві за землю зілля й ліки з пояса лікують героїв твоєї гільдії на 2% більше.', 'Each rank: in the battle for the land, belt potions and medicine heal your guild''s heroes 2% more.'),
  ('Each rank: the muster before a battle for the land your guild fights lasts 10 seconds longer.', 'Кожен ранг: збір перед битвою за землю, у якій б’ється твоя гільдія, триває на 10 секунд довше.', 'Each rank: the muster before a battle for the land your guild fights lasts 10 seconds longer.'),
  ('In every battle for the land your guild fights, a caught beast joins your side as a company.', 'У кожній битві за землю, де б’ється твоя гільдія, спійманий звір стає на твій бік як рота.', 'In every battle for the land your guild fights, a caught beast joins your side as a company.'),
  ('Once per battle for the land, when all of your side''s companies are broken, they rally with 30% of their strength.', 'Раз за битву за землю, коли всі роти твого боку розбиті, вони згуртовуються з 30% своєї сили.', 'Once per battle for the land, when all of your side''s companies are broken, they rally with 30% of their strength.'),
  ('Once a day, finish a guild city project at once when a quarter or less of its building time is left.', 'Раз на день одразу заверши будову міста гільдії, коли лишилася чверть часу будівництва чи менше.', 'Once a day, finish a guild city project at once when a quarter or less of its building time is left.'),
  ('Build battering rams for your guild''s armoury at the Woodworking Master. A ram adds 3% of the garrison to one assault strike; each rank +6%.', 'Будуй тарани для арсеналу гільдії в Майстра деревообробки. Таран додає 3% гарнізону до одного штурмового удару; кожен ранг +6%.', 'Build battering rams for your guild''s armoury at the Woodworking Master. A ram adds 3% of the garrison to one assault strike; each rank +6%.'),
  ('Build ballistae for your guild''s armoury. Up to 3 join each battle for the land as companies; each rank +6% ballista damage.', 'Будуй балісти для арсеналу гільдії. До 3 стають ротами в кожній битві за землю; кожен ранг +6% шкоди баліст.', 'Build ballistae for your guild''s armoury. Up to 3 join each battle for the land as companies; each rank +6% ballista damage.'),
  ('Each rank: ballistae and beasts on your guild''s side of a battle for the land have 5% more HP.', 'Кожен ранг: балісти й звірі на боці твоєї гільдії в битві за землю мають на 5% більше здоров’я.', 'Each rank: ballistae and beasts on your guild''s side of a battle for the land have 5% more HP.'),
  ('Each rank: siege engines and fire pots built in your guild need 6% fewer materials and less gold.', 'Кожен ранг: облогові машини й вогняні горщики, збудовані у твоїй гільдії, потребують на 6% менше матеріалів і менше золота.', 'Each rank: siege engines and fire pots built in your guild need 6% fewer materials and less gold.'),
  ('Build trebuchets. From a neighbouring land, a trebuchet strikes 8% off a besieged garrison, once per siege.', 'Будуй требушети. З сусідньої землі требушет знімає 8% обложеного гарнізону, раз за облогу.', 'Build trebuchets. From a neighbouring land, a trebuchet strikes 8% off a besieged garrison, once per siege.'),
  ('Fill your guild''s orders for your pieces on the guild order board. Each rank: +4% profession XP on orders.', 'Виконуй замовлення своєї гільдії на твої вироби з дошки замовлень гільдії. Кожен ранг: +4% досвіду професії за замовлення.', 'Fill your guild''s orders for your pieces on the guild order board. Each rank: +4% profession XP on orders.'),
  ('Fill your guild''s orders for your materials on the guild order board. Each rank: +4% profession XP on contracts.', 'Виконуй замовлення своєї гільдії на твої матеріали з дошки замовлень гільдії. Кожен ранг: +4% досвіду професії за контракти.', 'Fill your guild''s orders for your materials on the guild order board. Each rank: +4% profession XP on contracts.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.25.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
