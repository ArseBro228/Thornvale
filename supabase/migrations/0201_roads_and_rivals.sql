-- v0.26.9: Roads and rivals. Re-runnable. Needs 0200 (Merchant Embassies).
--
-- * Bandits: a hero hauling trade goods (more than trade_load_limit() units) runs a 25% chance on every long
--   road of bandits (a highwayman, raider or cutthroat near their level) on top of the usual ambush chance.
-- * Beaten on the road while hauling, a fifth of every trade good is plundered (half with an escort).
-- * Escorts: a registered merchant hires guards at any Merchant Embassy, 25 gold x level an hour, 1 to 6 hours.
--   Escorted, the bandit chance and every loss of goods (to bandits or to robbers) are halved.
-- * Robbing caravans (pvp_rob): any hero may attack a hero hauling trade goods anywhere outside cities,
--   villages and other safe places, whatever their sides, but not a guildmate and not one far below their
--   level. Win and you take a quarter of every trade good they carry (an eighth if escorted), as much as your
--   Resource Bag holds. The usual 5% gold drop and 10 minutes of safety still apply.
-- * Robbery in kingdom lands is a crime: the robber is Wanted for 6 hours (adds up, at most 24) and a bounty of
--   50 gold x their level is put on their head. A Wanted hero can be attacked by anyone anywhere outside safe
--   places, and city guards refuse them entry (no road into a city, no walk into one). In the neutral lands
--   (Ashcross's and the continents) robbery is no crime.
-- * Guild caravan tolls: a guild that holds lands sets a toll of 0-10% of the value of the trade goods carried
--   into them by outsiders; it goes to the guild treasury.
-- All numbers are guesses to tune.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;       -- already patched
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

alter table public.characters
  add column if not exists wanted_until timestamptz,
  add column if not exists escort_until timestamptz;
alter table public.pvp_fights add column if not exists rob boolean not null default false;
alter table public.guilds add column if not exists caravan_toll int not null default 0;
do $$ begin
  alter table public.guilds add constraint guilds_caravan_toll_range check (caravan_toll between 0 and 10);
exception when duplicate_object then null; end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Dials
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.bandit_base() returns numeric language sql immutable as $$ select 0.25 $$;
create or replace function public.road_plunder_pct() returns numeric language sql immutable as $$ select 0.20 $$;
create or replace function public.rob_share() returns numeric language sql immutable as $$ select 0.25 $$;
create or replace function public.rob_wanted_hours() returns int language sql immutable as $$ select 6 $$;
create or replace function public.wanted_cap_hours() returns int language sql immutable as $$ select 24 $$;
create or replace function public.rob_bounty(p_level int) returns int language sql immutable as $$ select 50 * greatest(1, p_level) $$;
create or replace function public.escort_cost(p_level int) returns int language sql immutable as $$ select 25 * greatest(1, p_level) $$;
create or replace function public.escort_max_hours() returns int language sql immutable as $$ select 6 $$;

create or replace function public.wanted(cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select wanted_until > now() from public.characters where id = cid), false)
$$;

create or replace function public.escorted(cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select escort_until > now() from public.characters where id = cid), false)
$$;

create or replace function public.bandit_chance(cid uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select public.bandit_base() * case when public.escorted(cid) then 0.5 else 1 end
$$;

-- A highwayman, raider or cutthroat near the hero's level (not from a dungeon, not a boss).
create or replace function public.road_bandit(cid uuid) returns text
language sql volatile security definer set search_path = public as $$
  select m.id from public.monsters m, public.characters c
   where c.id = cid and m.kind <> 'boss' and m.id not like 'dg\_%' and m.id not like 'guard\_%'
     and m.name ~* '(bandit|brigand|highway|robber|outlaw|raider|cutthroat|cutpurse|corsair)'
     and m.name !~* 'ghost'
   order by abs(m.level - c.level) + random() * 3 limit 1
$$;

-- Takes p_frac of every trade good (kind 'cargo') from p_from. With p_to, as much of it as their Resource Bag
-- holds goes to them. Returns {taken, kept}: units taken from p_from, units p_to got.
create or replace function public.cargo_take(p_from uuid, p_to uuid, p_frac numeric) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare g record; n int; give int; taken int := 0; kept int := 0; room int;
begin
  if p_to is not null then room := greatest(0, public.res_cap(p_to) - public.res_used(p_to)); end if;
  for g in select cr.resource_id res, cr.qty from public.character_resources cr join public.resources r on r.id = cr.resource_id
            where cr.character_id = p_from and r.kind = 'cargo' and cr.qty > 0 order by r.value desc, r.id loop
    n := floor(g.qty * p_frac)::int;
    if n <= 0 then continue; end if;
    perform public.res_take(p_from, g.res, n);
    taken := taken + n;
    if p_to is not null and room > 0 then
      give := least(n, room);
      perform public.res_add(p_to, g.res, give);
      room := room - give; kept := kept + give;
    end if;
  end loop;
  return jsonb_build_object('taken', taken, 'kept', kept);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Bandits and plunder on the road
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.journey_leg_untolled(uuid,text,timestamp with time zone)'::regprocedure,
  $a$  if random() < public.road_ambush_chance(cid) then mon := public.road_ambusher(cur, r.id); end if;$a$,
  $b$  if public.trade_loaded(cid) then   /* v0269 bandits */
    if random() < public.bandit_chance(cid) then mon := public.road_bandit(cid); end if;
  end if;
  if mon is null and random() < public.road_ambush_chance(cid) then mon := public.road_ambusher(cur, r.id); end if;$b$);

create or replace function public.road_plunder(cid uuid) returns int
language plpgsql volatile security definer set search_path = public as $$
declare r jsonb;
begin
  if not public.trade_loaded(cid) then return 0; end if;
  r := public.cargo_take(cid, null, public.road_plunder_pct() * case when public.escorted(cid) then 0.5 else 1 end);
  if (r ->> 'taken')::int > 0 then
    perform public.write_log(cid, 'loss', format('While you lie in the dust, your load is plundered: %s units of trade goods are gone.', r ->> 'taken'));
  end if;
  return (r ->> 'taken')::int;
end $$;

select pg_temp.patch('public.sync_core_v0166()'::regprocedure,
  $a$        perform public.write_log(c.id, 'loss', 'Beaten on the road, you limp back the way you came.');$a$,
  $b$        perform public.write_log(c.id, 'loss', 'Beaten on the road, you limp back the way you came.');
        perform public.road_plunder(c.id);   /* v0269 plunder */$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Wanted: city guards refuse entry
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.wanted_check_city(cid uuid, p_zone text) returns void
language plpgsql stable security definer set search_path = public as $$
declare z public.zones;
begin
  select * into z from public.zones where id = p_zone;
  if z.city and public.wanted(cid) then
    raise exception 'The guards of % turn you away: you are Wanted for robbery', z.name
      using detail = public.err_ev('e_wanted_city', jsonb_build_array(z.name));
  end if;
end $$;

select pg_temp.patch('public.journey_leg(uuid,text,timestamp with time zone)'::regprocedure,
  $a$  select z.region into cur from public.characters c join public.zones z on z.id = c.location where c.id = cid;$a$,
  $b$  perform public.wanted_check_city(cid, (select entry from public.regions where id = p_region));   /* v0269 wanted */
  select z.region into cur from public.characters c join public.zones z on z.id = c.location where c.id = cid;$b$);

select pg_temp.patch('public.leg_ok(uuid,text)'::regprocedure,
  $a$  if public.leg_block(cur, p_to) is not null then return false; end if;$a$,
  $b$  if public.leg_block(cur, p_to) is not null then return false; end if;
  if public.wanted(cid) and exists (select 1 from public.regions r join public.zones z on z.id = r.entry where r.id = p_to and z.city) then
    return false;   /* v0269 wanted */
  end if;$b$);

select pg_temp.patch('public.travel(text)'::regprocedure,
  $a$  if z.id is null then raise exception 'Unknown place' using detail = public.err_ev('e_unknown_place', '[]'::jsonb); end if;$a$,
  $b$  if z.id is null then raise exception 'Unknown place' using detail = public.err_ev('e_unknown_place', '[]'::jsonb); end if;
  perform public.wanted_check_city(c.id, z.id);   /* v0269 wanted */$b$);

-- A Wanted hero may be attacked by anyone outside safe places. A robbery (tv.rob) has made its own checks.
select pg_temp.patch('public.pvp_attack_check(characters,characters)'::regprocedure,
  $a$  if area = 'none' then raise exception 'Nobody may fight here: this is a safe place' using detail = public.err_ev('e_pvp_safe_place', '[]'::jsonb); end if;$a$,
  $b$  if area = 'none' then raise exception 'Nobody may fight here: this is a safe place' using detail = public.err_ev('e_pvp_safe_place', '[]'::jsonb); end if;
  if current_setting('tv.rob', true) = '1' then return; end if;   /* v0269 robbery */
  if t.wanted_until > now() then area := 'open'; end if;          /* v0269 wanted */$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Robbing caravans
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.pvp_rob(p_target uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters := public.my_character(); t public.characters; area text; z public.zones;
  gc uuid; gt uuid; r jsonb; crime boolean; hrs int;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into t from public.characters where id = p_target;
  if t.id is null then raise exception 'No such hero' using detail = public.err_ev('e_no_such_hero', '[]'::jsonb); end if;
  if t.id = c.id then raise exception 'You cannot challenge yourself' using detail = public.err_ev('e_cannot_challenge_yourself', '[]'::jsonb); end if;
  if t.location is distinct from c.location or t.seen_at < now() - public.nearby_window() then
    raise exception '% is not here', t.name using detail = public.err_ev('e_not_here', jsonb_build_array(t.name));
  end if;
  area := public.pvp_area(c.location);
  select * into z from public.zones where id = c.location;
  if area = 'none' then raise exception 'Nobody may fight here: this is a safe place' using detail = public.err_ev('e_pvp_safe_place', '[]'::jsonb); end if;
  if z.trade is not null then
    raise exception 'The village watch is looking. Wait until % is out on the road', t.name
      using detail = public.err_ev('e_rob_village', jsonb_build_array(t.name));
  end if;
  if not public.trade_loaded(t.id) then
    raise exception '% carries no load worth robbing', t.name using detail = public.err_ev('e_rob_not_loaded', jsonb_build_array(t.name));
  end if;
  select guild_id into gc from public.guild_members where character_id = c.id;
  select guild_id into gt from public.guild_members where character_id = t.id;
  if gc is not null and gc = gt then raise exception '% is in your guild', t.name using detail = public.err_ev('e_pvp_same_guild', jsonb_build_array(t.name)); end if;
  if t.level <= c.level - public.pvp_level_gap() then
    raise exception '% is too far below your level to rob', t.name using detail = public.err_ev('e_rob_too_low', jsonb_build_array(t.name));
  end if;
  if t.pvp_safe_until > now() then
    raise exception '% was beaten a moment ago and cannot be attacked yet', t.name using detail = public.err_ev('e_pvp_target_safe', jsonb_build_array(t.name));
  end if;
  if exists (select 1 from public.pvp_fights where open and challenger = c.id and target = t.id and created_at > now() - public.pvp_attack_cd()) then
    raise exception 'You attacked % less than 30 minutes ago', t.name using detail = public.err_ev('e_pvp_attack_again', jsonb_build_array(t.name));
  end if;
  crime := area = 'kingdom';

  perform set_config('tv.rob', '1', true);
  r := public.pvp_attack(t.id);
  perform set_config('tv.rob', '', true);
  update public.pvp_fights set rob = true where id = (r ->> 'id')::bigint;

  if crime then
    hrs := public.rob_wanted_hours();
    update public.characters
       set wanted_until = least(now() + make_interval(hours => public.wanted_cap_hours()),
                                greatest(now(), coalesce(wanted_until, now())) + make_interval(hours => hrs)),
           pvp_bounty = least(100000000, pvp_bounty + public.rob_bounty(c.level))
     where id = c.id;
    perform public.write_log(c.id, 'info', format('You fall on %s''s caravan. Robbery in the kingdom lands is a crime: you are Wanted, a bounty of %s gold is on your head, and no city will let you in.', t.name, public.rob_bounty(c.level)));
    perform public.system_chat(format('%s is Wanted for robbing caravans in %s. Bounty: %s gold.', c.name,
      (select g.name from public.regions g where g.id = z.region), (select pvp_bounty from public.characters where id = c.id)));
  else
    perform public.write_log(c.id, 'info', format('You fall on %s''s caravan.', t.name));
  end if;
  perform public.write_log(t.id, 'info', format('%s falls on your caravan to rob it!', c.name));
  return r;
end $$;

-- After a robbery fight: the robber who wins takes a share of the load.
create or replace function public.rob_settle(p public.pvp_fights, w uuid, l uuid) returns public.pvp_fights
language plpgsql volatile security definer set search_path = public as $$
declare r jsonb; wn text; ln text;
begin
  select name into wn from public.characters where id = w;
  select name into ln from public.characters where id = l;
  if w = p.challenger then
    r := public.cargo_take(l, w, public.rob_share() * case when public.escorted(l) then 0.5 else 1 end);
    p := public.pvp_say(p, 'info', format('%s takes %s units of trade goods from %s''s load.', wn, r ->> 'kept', ln));
    if (r ->> 'taken')::int > (r ->> 'kept')::int then
      p := public.pvp_say(p, 'info', format('%s more units are left scattered on the road.', (r ->> 'taken')::int - (r ->> 'kept')::int));
    end if;
    perform public.write_log(l, 'loss', format('%s robbed your caravan: %s units of trade goods are gone.', wn, r ->> 'taken'));
  else
    p := public.pvp_say(p, 'info', format('The robbery fails. %s drives %s off.', wn, ln));
  end if;
  return p;
end $$;

select pg_temp.patch('public.pvp_finish(pvp_fights,text)'::regprocedure,
  $a$  select * into l from public.characters where id = case win when 'a' then p.side_b[1] else p.side_a[1] end for update;$a$,
  $b$  select * into l from public.characters where id = case win when 'a' then p.side_b[1] else p.side_a[1] end for update;
  if p.rob then p := public.rob_settle(p, w.id, l.id); end if;   /* v0269 robbery */$b$);

-- Heroes here: who is Wanted, who hauls a load, who rides with an escort; your own Wanted time.
select pg_temp.patch('public.nearby()'::regprocedure,
  $a$                'hit_again', (select max(f.created_at)$a$,
  $b$                'wanted', coalesce(o.wanted_until > now(), false), 'loaded', public.trade_loaded(o.id),
                'escort', coalesce(o.escort_until > now(), false),
                'hit_again', (select max(f.created_at)$b$);
select pg_temp.patch('public.nearby()'::regprocedure,
  $a$'bounty', c.pvp_bounty,$a$,
  $b$'bounty', c.pvp_bounty, 'wanted_until', case when c.wanted_until > now() then c.wanted_until end,$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Escorts (at the Embassy)
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.escort_hire(p_hours int) returns timestamptz
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; h int := least(greatest(coalesce(p_hours, 1), 1), public.escort_max_hours()); cost bigint; till timestamptz;
begin
  c := public.city_require('embassy', 'envoy');
  if not exists (select 1 from public.merchants where character_id = c.id) then
    raise exception 'Register as a merchant first' using detail = public.err_ev('e_merchant_not', '[]'::jsonb);
  end if;
  cost := public.escort_cost(c.level)::bigint * h;
  if c.gold < cost then raise exception 'It costs % gold', cost using detail = public.err_ev('e_costs_gold', jsonb_build_array(cost)); end if;
  till := least(now() + make_interval(hours => public.escort_max_hours()),
                greatest(now(), coalesce(c.escort_until, now())) + make_interval(hours => h));
  update public.characters set gold = gold - cost, escort_until = till where id = c.id;
  perform public.write_log(c.id, 'info', format('You hire guards for %s gold. They ride with your load for %s hours.', cost, h));
  return till;
end $$;

select pg_temp.patch('public.embassy_state()'::regprocedure,
  $a$    'hours', public.contract_hours());$a$,
  $b$    'hours', public.contract_hours(),
    'escort_until', case when c.escort_until > now() then c.escort_until end, 'escort_cost', public.escort_cost(c.level),
    'escort_max', public.escort_max_hours(), 'wanted_until', case when c.wanted_until > now() then c.wanted_until end);$b$);

-- The trade post tells a hauler about bandits, escort and Wanted.
select pg_temp.patch('public.trade_post()'::regprocedure,
  $a$    'contract', public.contract_json(public.contract_open(c.id)));$a$,
  $b$    'contract', public.contract_json(public.contract_open(c.id)),
    'escort_until', case when c.escort_until > now() then c.escort_until end,
    'wanted_until', case when c.wanted_until > now() then c.wanted_until end);$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Guild caravan tolls
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.caravan_toll_due(cid uuid, p_region text) returns table (guild_id uuid, guild text, pct int, toll bigint)
language sql stable security definer set search_path = public as $$
  select g.id, g.name, g.caravan_toll,
         ceil(coalesce((select sum(cr.qty::numeric * r.value) from public.character_resources cr
                          join public.resources r on r.id = cr.resource_id
                         where cr.character_id = cid and r.kind = 'cargo'), 0) * g.caravan_toll / 100.0)::bigint
    from public.regions rg join public.guilds g on rg.owner_kind = 'guild' and rg.owner_ref = g.id::text
   where rg.id = p_region and g.caravan_toll > 0 and public.trade_loaded(cid)
     and not exists (select 1 from public.guild_members m where m.character_id = cid and m.guild_id = g.id)
$$;

select pg_temp.patch('public.journey_leg(uuid,text,timestamp with time zone)'::regprocedure,
  $a$  return public.journey_leg_v0214(cid, p_region, p_at);$a$,
  $b$  declare t record; paid bigint; begin   /* v0269 caravan toll */
    select * into t from public.caravan_toll_due(cid, p_region);
    if t.toll > 0 then
      select least(t.toll, greatest(0, gold)) into paid from public.characters where id = cid for update;
      if paid > 0 then
        update public.characters set gold = gold - paid where id = cid;
        update public.guilds set treasury = treasury + paid where id = t.guild_id;
        perform public.write_log(cid, 'info', format('%s takes a caravan toll of %s gold (%s%% of your load) on the roads of %s.',
          t.guild, paid, t.pct, (select name from public.regions where id = p_region)));
      end if;
    end if;
  end;
  return public.journey_leg_v0214(cid, p_region, p_at);$b$);

create or replace function public.caravan_toll_state() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character(); m public.guild_members; g public.guilds;
begin
  select * into m from public.guild_members where character_id = c.id;
  if m.guild_id is null then return null; end if;
  select * into g from public.guilds where id = m.guild_id;
  return jsonb_build_object('pct', g.caravan_toll, 'can_set', m.rank in ('leader', 'officer'),
    'lands', (select count(*) from public.regions where owner_kind = 'guild' and owner_ref = g.id::text));
end $$;

create or replace function public.guild_set_caravan_toll(p_pct int) returns int
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters := public.my_character(); m public.guild_members; v int := least(greatest(coalesce(p_pct, 0), 0), 10);
begin
  select * into m from public.guild_members where character_id = c.id;
  if m.guild_id is null or m.rank not in ('leader', 'officer') then
    raise exception 'Only the guild leader and officers can set the caravan toll' using detail = public.err_ev('e_toll_rank', '[]'::jsonb);
  end if;
  update public.guilds set caravan_toll = v where id = m.guild_id;
  return v;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------------------------------------------
revoke all on function public.wanted(uuid), public.escorted(uuid), public.bandit_chance(uuid), public.road_bandit(uuid),
  public.cargo_take(uuid, uuid, numeric), public.road_plunder(uuid), public.wanted_check_city(uuid, text),
  public.rob_settle(public.pvp_fights, uuid, uuid), public.caravan_toll_due(uuid, text) from public, anon, authenticated;
revoke all on function public.pvp_rob(uuid), public.escort_hire(int), public.caravan_toll_state(), public.guild_set_caravan_toll(int) from public, anon;
grant execute on function public.pvp_rob(uuid), public.escort_hire(int), public.caravan_toll_state(), public.guild_set_caravan_toll(int) to authenticated;

-- ---- Ukrainian (written by scripts/l10n0201/gen.mjs) ----
-- Interface, patch notes and journal lines (52)
with t(k, uk, src) as (values
  ('⚠ You are Wanted for robbery until {0}. Anyone may attack you on the roads.', '⚠ Вас розшукують за розбій до {0}. На дорогах на вас може напасти будь-хто.', '⚠ You are Wanted for robbery until {0}. Anyone may attack you on the roads.'),
  ('Escort', 'Охорона', 'Escort'),
  ('Hired guards ride with your load. While they do, bandits find you half as often, and bandits or robbers who beat you carry off half as much. {0} gold an hour, up to {1} hours.', 'Наймана охорона їде з вашим вантажем. Поки вона поруч, розбійники трапляються вдвічі рідше, а розбійники чи грабіжники, що вас здолали, забирають удвічі менше. {0} золота на годину, до {1} годин.', 'Hired guards ride with your load. While they do, bandits find you half as often, and bandits or robbers who beat you carry off half as much. {0} gold an hour, up to {1} hours.'),
  ('🛡 Your guards ride with you until {0}.', '🛡 Ваша охорона їде з вами до {0}.', '🛡 Your guards ride with you until {0}.'),
  ('Hire guards ({0} gold)', 'Найняти охорону ({0} золота)', 'Hire guards ({0} gold)'),
  ('Your guards ride with you.', 'Ваша охорона їде з вами.', 'Your guards ride with you.'),
  ('⚠ You are Wanted for robbery for {0} more: anyone may attack you, and no city will let you in.', '⚠ Вас розшукують за розбій ще {0}: на вас може напасти будь-хто, і жодне місто вас не впустить.', '⚠ You are Wanted for robbery for {0} more: anyone may attack you, and no city will let you in.'),
  ('Wanted for robbery: anyone may attack them, anywhere outside safe places', 'У розшуку за розбій: напасти може будь-хто, будь-де поза безпечними місцями', 'Wanted for robbery: anyone may attack them, anywhere outside safe places'),
  ('⚠ Wanted', '⚠ У розшуку', '⚠ Wanted'),
  ('Hauling trade goods', 'Везе торгові товари', 'Hauling trade goods'),
  (' · 🛡 escort', ' · 🛡 охорона', ' · 🛡 escort'),
  ('🐂 caravan{0}', '🐂 караван{0}', '🐂 caravan{0}'),
  ('Fall on their caravan: win and you take a quarter of their trade goods', 'Напасти на караван: переможете, і заберете чверть їхніх торгових товарів', 'Fall on their caravan: win and you take a quarter of their trade goods'),
  ('💰 Rob caravan', '💰 Пограбувати караван', '💰 Rob caravan'),
  ('Robbery in the kingdom lands is a crime: you will be Wanted for 6 hours, a bounty goes on your head, and no city will let you in.', 'Розбій у землях королівств — злочин: вас розшукуватимуть 6 годин, за вашу голову призначать нагороду, і жодне місто вас не впустить.', 'Robbery in the kingdom lands is a crime: you will be Wanted for 6 hours, a bounty goes on your head, and no city will let you in.'),
  ('In the neutral lands robbery is no crime.', 'У нейтральних землях розбій — не злочин.', 'In the neutral lands robbery is no crime.'),
  (' (an eighth: they ride with an escort)', ' (восьму частину: з ними охорона)', ' (an eighth: they ride with an escort)'),
  ('{0} Win and you take a quarter of each trade good they carry{1}.', '{0} Переможете, і заберете чверть кожного торгового товару, який вони везуть{1}.', '{0} Win and you take a quarter of each trade good they carry{1}.'),
  ('{0} carries no load worth robbing', '{0} не везе нічого, що варто грабувати', '{0} carries no load worth robbing'),
  ('The village watch is looking. Wait until {0} is out on the road', 'Сільська варта дивиться. Зачекайте, доки {0} вийде на дорогу', 'The village watch is looking. Wait until {0} is out on the road'),
  ('{0} is too far below your level to rob', '{0} надто нижче за вас рівнем, щоб грабувати', '{0} is too far below your level to rob'),
  (' 🛡 Your guards ride with you.', ' 🛡 Ваша охорона їде з вами.', ' 🛡 Your guards ride with you.'),
  (' Hire guards at a Merchant Embassy.', ' Найміть охорону в Купецькому посольстві.', ' Hire guards at a Merchant Embassy.'),
  ('🐂 You haul {0} units of trade goods (over {1}): no Auto-Battle, no dungeons, and 20% less XP from fights until you sell down. Bandits watch the roads for caravans, and other heroes may rob you outside cities and villages.{2}', '🐂 Ви везете {0} одиниць торгових товарів (понад {1}): без автобою, без підземель і на 20% менше досвіду з боїв, доки не розпродасте вантаж. Розбійники чатують на караван на дорогах, а інші герої можуть пограбувати вас поза містами й селами.{2}', '🐂 You haul {0} units of trade goods (over {1}): no Auto-Battle, no dungeons, and 20% less XP from fights until you sell down. Bandits watch the roads for caravans, and other heroes may rob you outside cities and villages.{2}'),
  ('🐂 Caravan toll: {0}% of the value of the trade goods outsiders carry into your lands ({1} held). It goes to the treasury.', '🐂 Караванне мито: {0}% вартості торгових товарів, які чужинці ввозять у ваші землі (у вас їх {1}). Воно йде до скарбниці.', '🐂 Caravan toll: {0}% of the value of the trade goods outsiders carry into your lands ({1} held). It goes to the treasury.'),
  ('Caravan toll', 'Караванне мито', 'Caravan toll'),
  ('Set toll', 'Встановити мито', 'Set toll'),
  ('Caravan toll set to {0}%.', 'Караванне мито: {0}%.', 'Caravan toll set to {0}%.'),
  ('<strong>Escorts</strong>: a merchant can hire guards at any Embassy, 25 gold × your level an hour, for up to 6 hours. While they ride with you, bandits find you half as often, and bandits or robbers who beat you carry off half as much.', '<strong>Охорона</strong>: купець може найняти охорону в будь-якому посольстві, 25 золота × ваш рівень за годину, до 6 годин. Поки вона з вами, розбійники трапляються вдвічі рідше, а розбійники чи грабіжники, що вас здолали, забирають удвічі менше.', '<strong>Escorts</strong>: a merchant can hire guards at any Embassy, 25 gold × your level an hour, for up to 6 hours. While they ride with you, bandits find you half as often, and bandits or robbers who beat you carry off half as much.'),
  ('🗡 Roads and rivals', '🗡 Дороги й суперники', '🗡 Roads and rivals'),
  ('<strong>Bandits</strong>: a hero hauling trade goods (more than 200 units) has a 25% chance on every long road of meeting bandits, a highwayman, raider or cutthroat near their level, on top of the usual ambushes.', '<strong>Розбійники</strong>: герой, що везе торгові товари (понад 200 одиниць), на кожній довгій дорозі з імовірністю 25% зустрічає розбійників — грабіжника, налітника чи головоріза близького рівня — на додачу до звичайних засідок.', '<strong>Bandits</strong>: a hero hauling trade goods (more than 200 units) has a 25% chance on every long road of meeting bandits, a highwayman, raider or cutthroat near their level, on top of the usual ambushes.'),
  ('<strong>Plunder</strong>: beaten on the road while hauling, you lose a fifth of every trade good you carry (a tenth with an escort).', '<strong>Пограбування</strong>: якщо вас здолали на дорозі з вантажем, ви втрачаєте п''яту частину кожного торгового товару (десяту з охороною).', '<strong>Plunder</strong>: beaten on the road while hauling, you lose a fifth of every trade good you carry (a tenth with an escort).'),
  ('<strong>Robbing caravans</strong>: any hero may fall on a hero hauling trade goods (🐂 caravan in Heroes here) anywhere outside cities, villages and other safe places, whatever side they serve, but not a guildmate and not a hero far below their own level. Win and you take a quarter of every trade good they carry (an eighth if they ride with an escort), as much as your Resource Bag holds; the rest is left on the road. Lose and you get nothing.', '<strong>Грабунок караванів</strong>: будь-який герой може напасти на героя з торговими товарами (🐂 караван у «Герої тут») будь-де поза містами, селами й іншими безпечними місцями, хоч би якій стороні той служив, але не на гільдійця й не на героя набагато нижчого рівня. Переможете — заберете чверть кожного торгового товару (восьму, якщо з ним охорона), скільки вмістить ваша торба ресурсів; решта лишиться на дорозі. Програєте — не отримаєте нічого.', '<strong>Robbing caravans</strong>: any hero may fall on a hero hauling trade goods (🐂 caravan in Heroes here) anywhere outside cities, villages and other safe places, whatever side they serve, but not a guildmate and not a hero far below their own level. Win and you take a quarter of every trade good they carry (an eighth if they ride with an escort), as much as your Resource Bag holds; the rest is left on the road. Lose and you get nothing.'),
  ('<strong>Wanted</strong>: robbery in the kingdom lands is a crime. The robber is Wanted for 6 hours (more robberies add up, to 24 at most), a bounty of 50 gold × their level goes on their head, and the System channel says so. Anyone may attack a Wanted hero anywhere outside safe places, even on their own side, and beat them to claim the bounty. City guards turn a Wanted hero away: no road or walk leads into a city until the mark runs out. In the neutral lands (Ashcross''s lands and the continents across the sea) robbery is no crime.', '<strong>Розшук</strong>: розбій у землях королівств — злочин. Грабіжника розшукують 6 годин (нові грабунки додаються, але не понад 24), за його голову призначають нагороду 50 золота × його рівень, і про це повідомляє системний канал. Будь-хто може напасти на розшукуваного героя будь-де поза безпечними місцями, навіть зі своєї сторони, і здолати його, щоб забрати нагороду. Міська варта не впускає розшукуваного: жодна дорога чи стежка не веде в місто, доки мітка не мине. У нейтральних землях (землі Ешкроса й континенти за морем) розбій — не злочин.', '<strong>Wanted</strong>: robbery in the kingdom lands is a crime. The robber is Wanted for 6 hours (more robberies add up, to 24 at most), a bounty of 50 gold × their level goes on their head, and the System channel says so. Anyone may attack a Wanted hero anywhere outside safe places, even on their own side, and beat them to claim the bounty. City guards turn a Wanted hero away: no road or walk leads into a city until the mark runs out. In the neutral lands (Ashcross''s lands and the continents across the sea) robbery is no crime.'),
  ('<strong>Caravan tolls</strong>: a guild that holds lands can set a toll of 0 to 10% (Guild tab, Treasury; leader and officers). Heroes from outside the guild who carry trade goods into its lands pay that share of the goods'' value in gold, and it goes to the guild treasury.', '<strong>Караванне мито</strong>: гільдія, що тримає землі, може встановити мито від 0 до 10% (вкладка «Гільдія», скарбниця; голова й офіцери). Герої з-поза гільдії, що ввозять торгові товари в її землі, платять цю частку вартості товарів золотом, і вона йде до скарбниці гільдії.', '<strong>Caravan tolls</strong>: a guild that holds lands can set a toll of 0 to 10% (Guild tab, Treasury; leader and officers). Heroes from outside the guild who carry trade goods into its lands pay that share of the goods'' value in gold, and it goes to the guild treasury.'),
  ('Roads and rivals', 'Дороги й суперники', 'Roads and rivals'),
  ('Bandits watch the trade roads. A hero hauling trade goods meets highwaymen, raiders or cutthroats on one long road in four, and loses a fifth of the load if beaten.', 'Розбійники чатують на торгових дорогах. Герой із торговими товарами зустрічає грабіжників, налітників чи головорізів на кожній четвертій довгій дорозі й утрачає п''яту частину вантажу, якщо його здолають.', 'Bandits watch the trade roads. A hero hauling trade goods meets highwaymen, raiders or cutthroats on one long road in four, and loses a fifth of the load if beaten.'),
  ('Escorts: registered merchants can hire guards at any Merchant Embassy (25 gold × level an hour, up to 6 hours). Escorted, you meet bandits half as often and lose half as much.', 'Охорона: зареєстровані купці можуть найняти охорону в будь-якому Купецькому посольстві (25 золота × рівень за годину, до 6 годин). З охороною розбійники трапляються вдвічі рідше, а втрати вдвічі менші.', 'Escorts: registered merchants can hire guards at any Merchant Embassy (25 gold × level an hour, up to 6 hours). Escorted, you meet bandits half as often and lose half as much.'),
  ('Rob a caravan: any hero may attack a hero hauling trade goods anywhere outside cities and villages, even on their own side. Win and you take a quarter of the load.', 'Пограбуйте караван: будь-який герой може напасти на героя з торговими товарами будь-де поза містами й селами, навіть зі своєї сторони. Переможете — заберете чверть вантажу.', 'Rob a caravan: any hero may attack a hero hauling trade goods anywhere outside cities and villages, even on their own side. Win and you take a quarter of the load.'),
  ('Robbery in the kingdom lands is a crime. The robber is Wanted for 6 hours with a bounty on their head: anyone may attack them, and no city will let them in. In the neutral lands it is no crime.', 'Розбій у землях королівств — злочин. Грабіжника розшукують 6 годин, і за його голову призначено нагороду: напасти на нього може будь-хто, і жодне місто його не впустить. У нейтральних землях це не злочин.', 'Robbery in the kingdom lands is a crime. The robber is Wanted for 6 hours with a bounty on their head: anyone may attack them, and no city will let them in. In the neutral lands it is no crime.'),
  ('Guild caravan tolls: a guild that holds lands can take 0 to 10% of the value of the trade goods that outsiders carry into them, paid into the guild treasury.', 'Караванне мито гільдій: гільдія, що тримає землі, може брати від 0 до 10% вартості торгових товарів, які чужинці ввозять у ці землі, до скарбниці гільдії.', 'Guild caravan tolls: a guild that holds lands can take 0 to 10% of the value of the trade goods that outsiders carry into them, paid into the guild treasury.'),
  ('{0} falls on your caravan to rob it!', '{0} нападає на ваш караван, щоб пограбувати!', '{0} falls on your caravan to rob it!'),
  ('{0} is Wanted for robbing caravans in {1}. Bounty: {2} gold.', '{0} у розшуку за грабунок караванів у землі {1}. Нагорода: {2} золота.', '{0} is Wanted for robbing caravans in {1}. Bounty: {2} gold.'),
  ('{0} more units are left scattered on the road.', 'Ще {0} одиниць лишаються розкиданими на дорозі.', '{0} more units are left scattered on the road.'),
  ('{0} robbed your caravan: {1} units of trade goods are gone.', '{0} пограбував(-ла) ваш караван: зникло {1} одиниць торгових товарів.', '{0} robbed your caravan: {1} units of trade goods are gone.'),
  ('{0} takes {1} units of trade goods from {2}''s load.', '{0} забирає {1} одиниць торгових товарів із вантажу {2}.', '{0} takes {1} units of trade goods from {2}''s load.'),
  ('{0} takes a caravan toll of {1} gold ({2}% of your load) on the roads of {3}.', '{0} бере караванне мито {1} золота ({2}% вантажу) на дорогах землі {3}.', '{0} takes a caravan toll of {1} gold ({2}% of your load) on the roads of {3}.'),
  ('The robbery fails. {0} drives {1} off.', 'Грабунок не вдався. {0} проганяє {1}.', 'The robbery fails. {0} drives {1} off.'),
  ('While you lie in the dust, your load is plundered: {0} units of trade goods are gone.', 'Поки ви лежите в пилюці, ваш вантаж грабують: зникло {0} одиниць торгових товарів.', 'While you lie in the dust, your load is plundered: {0} units of trade goods are gone.'),
  ('You fall on {0}''s caravan.', 'Ви нападаєте на караван {0}.', 'You fall on {0}''s caravan.'),
  ('You fall on {0}''s caravan. Robbery in the kingdom lands is a crime: you are Wanted, a bounty of {1} gold is on your head, and no city will let you in.', 'Ви нападаєте на караван {0}. Розбій у землях королівств — злочин: вас розшукують, за вашу голову призначено {1} золота, і жодне місто вас не впустить.', 'You fall on {0}''s caravan. Robbery in the kingdom lands is a crime: you are Wanted, a bounty of {1} gold is on your head, and no city will let you in.'),
  ('You hire guards for {0} gold. They ride with your load for {1} hours.', 'Ви наймаєте охорону за {0} золота. Вона їхатиме з вашим вантажем {1} год.', 'You hire guards for {0} gold. They ride with your load for {1} hours.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.26.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (5)
with t(k, uk, src) as (values
  ('e_wanted_city', 'Варта міста {0} не пускає вас: вас розшукують за розбій', 'The guards of {0} turn you away: you are Wanted for robbery'),
  ('e_rob_village', 'Сільська варта дивиться. Зачекайте, доки {0} вийде на дорогу', 'The village watch is looking. Wait until {0} is out on the road'),
  ('e_rob_not_loaded', '{0} не везе нічого, що варто грабувати', '{0} carries no load worth robbing'),
  ('e_rob_too_low', '{0} надто нижче за вас рівнем, щоб грабувати', '{0} is too far below your level to rob'),
  ('e_toll_rank', 'Караванне мито можуть встановлювати лише голова гільдії та офіцери', 'Only the guild leader and officers can set the caravan toll')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.26.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
