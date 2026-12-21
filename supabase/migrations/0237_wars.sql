-- v0.32.9: guild wars, stage 2 of the war and diplomacy design (Arsen, 2026-12-21). Re-runnable.
--
-- A land held by another guild can now be besieged only during an open war with that guild, and only if the war
-- claims that land. Lands held by no one, by a world ruler or by a kingdom's crown need no war (as before).
-- * Declaring: the guild leader names a guild that holds land, 1 to 3 of its lands (claims) and when the war opens:
--   3 to 48 hours ahead (Arsen: "Declaring war should be required at least 3 hours before hostilities begin").
--   Cost from the guild treasury: 2,000 + 1,000 x each claim's tier (1-5 by level band), x the outnumber ratio when
--   your side has over 1.5 times their heroes, x1.5 at Standing below 30, x0.5 when your kingdoms fight on a front.
--   Upkeep 300 a day while the war is open; a treasury that cannot pay ends the war.
-- * Not allowed: against your own kingdom (no civil wars, Arsen 17:29 UTC), an ally, a guild in truce with you, a
--   landless guild, a guild that took its first land under 48 hours ago, a guild you already fight; more than 2 wars
--   you declared at once. A pact can be broken by declaring anyway: Standing -25 and Oathbreaker for 7 days.
-- * Mobilisation: allies of both sides get a call to arms and must accept before the war opens to fight in it.
--   The attacker can call the war off (half the cost back, Standing -5).
-- * Open war: members of the two sides may fight each other anywhere outside cities and the isle, whatever their
--   kingdoms; the attacking side may besiege the claimed lands.
-- * Ending: always an offer the other side accepts (Arsen 17:35 UTC: "declares the end must not be as fact of the
--   end, it must be an offer"), or the 7 day limit (17:34 UTC). Peace made before the war opens gives the attacker
--   half the cost back. Every ending brings a 72 hour truce between the two sides.
-- * Leaving an alliance while it fights a war on your side is betrayal: Standing -20, no new alliance for 48 hours.
-- Player RPCs: war_state(), war_quote(p_guild), war_declare(p_guild, p_claims, p_hours, p_break_pact),
-- war_join(p_war, p_accept), war_peace(p_war), war_peace_answer(p_war, p_accept), war_call_off(p_war).
-- Helpers: war_foes(a, b), war_can_siege(guild, region), war_settle(), war_end(war, result), war_tier(level).

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('war_base', 2000, 'wars: gold to declare a war'),
  ('war_claim_tier', 1000, 'wars: gold per claimed land, times its tier (1-5)'),
  ('war_upkeep', 300, 'wars: gold a day from the attacker''s treasury while the war is open'),
  ('war_days', 7, 'wars: days an open war lasts at most'),
  ('war_min_hours', 3, 'wars: fewest hours between declaring and the war opening'),
  ('war_max_hours', 48, 'wars: most hours between declaring and the war opening'),
  ('war_max_declared', 2, 'wars: most wars one guild may have declared at once'),
  ('war_max_claims', 3, 'wars: most lands one war may claim'),
  ('war_truce_hours', 72, 'wars: truce after any war ends'),
  ('war_new_land_hours', 48, 'wars: a guild that took its first land this recently cannot be declared on'),
  ('war_outnumber', 1.5, 'wars: hero ratio above which the cost is multiplied by the ratio'),
  ('war_low_standing', 30, 'wars: Standing below which a war costs more'),
  ('war_low_standing_x', 1.5, 'wars: cost multiplier at low Standing'),
  ('war_front_x', 0.5, 'wars: cost multiplier when the two kingdoms fight on a front'),
  ('standing_pact_broken', 25, 'diplomacy: Standing lost for declaring war on a pact partner'),
  ('oathbreaker_days', 7, 'diplomacy: days a pact breaker is marked Oathbreaker'),
  ('standing_betrayal', 20, 'diplomacy: Standing lost for leaving an alliance during a shared war'),
  ('alliance_ban_hours', 48, 'diplomacy: hours a betrayer cannot join an alliance'),
  ('standing_call_off', 5, 'wars: Standing lost for calling a war off')
on conflict (key) do nothing;

alter table public.guilds add column if not exists alliance_ban_until timestamptz;

create table if not exists public.guild_wars (
  id bigserial primary key,
  attacker uuid not null references public.guilds(id) on delete cascade,
  defender uuid not null references public.guilds(id) on delete cascade,
  claims text[] not null,
  declared_by uuid references public.characters(id) on delete set null,
  declared_at timestamptz not null default now(),
  opens_at timestamptz not null,
  ends_at timestamptz not null,
  status text not null default 'mobilising' check (status in ('mobilising', 'open', 'ended')),
  result text,
  ended_at timestamptz,
  cost bigint not null default 0,
  upkeep_days int not null default 0,
  peace_from uuid,
  peace_at timestamptz
);
create index if not exists guild_wars_live on public.guild_wars (status) where status <> 'ended';
create index if not exists guild_wars_attacker on public.guild_wars (attacker);
create index if not exists guild_wars_defender on public.guild_wars (defender);

-- Who fights: the two guilds (joined at once) and allies called to arms (joined once they accept).
create table if not exists public.war_sides (
  war_id bigint not null references public.guild_wars(id) on delete cascade,
  guild_id uuid not null references public.guilds(id) on delete cascade,
  side text not null check (side in ('a', 'd')),
  called_at timestamptz not null default now(),
  joined_at timestamptz,
  primary key (war_id, guild_id)
);
create index if not exists war_sides_guild on public.war_sides (guild_id);

create table if not exists public.guild_truces (
  a uuid not null references public.guilds(id) on delete cascade,
  b uuid not null references public.guilds(id) on delete cascade,
  until timestamptz not null,
  check (a < b),
  primary key (a, b)
);

alter table public.guild_wars enable row level security;
alter table public.war_sides enable row level security;
alter table public.guild_truces enable row level security;
revoke all on public.guild_wars, public.war_sides, public.guild_truces from anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------------------------
-- A land's tier, 1 to 5, by its level.
create or replace function public.war_tier(p_level int) returns int
language plpgsql immutable as $$
begin
  return least(5, greatest(1, ceil(coalesce(p_level, 1) / 14.0)::int));
end $$;

-- Heroes on a guild's side: its own members and those of its alliance.
create or replace function public.war_side_heroes(p_guild uuid) returns int
language plpgsql stable security definer set search_path = public as $$
declare aid bigint := public.guild_alliance(p_guild);
begin
  return (select count(*) from public.guild_members gm
           where gm.guild_id = p_guild
              or (aid is not null and gm.guild_id in (select guild_id from public.alliance_members where alliance_id = aid)));
end $$;

-- True when the two heroes' guilds stand on opposite sides of an open war.
create or replace function public.war_foes(p_a uuid, p_b uuid) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare ga uuid; gb uuid;
begin
  if not exists (select 1 from public.guild_wars where status = 'open') then return false; end if;
  select guild_id into ga from public.guild_members where character_id = p_a;
  if ga is null then return false; end if;
  select guild_id into gb from public.guild_members where character_id = p_b;
  if gb is null or ga = gb then return false; end if;
  return exists (select 1 from public.guild_wars w
                   join public.war_sides x on x.war_id = w.id and x.guild_id = ga and x.joined_at is not null
                   join public.war_sides y on y.war_id = w.id and y.guild_id = gb and y.joined_at is not null
                  where w.status = 'open' and x.side <> y.side);
end $$;

-- True when the guild may besiege the land: an open war on the land's holder in which the guild attacks and the
-- war claims the land.
create or replace function public.war_can_siege(p_guild uuid, p_region text) returns boolean
language plpgsql stable security definer set search_path = public as $$
begin
  return exists (select 1 from public.guild_wars w
                   join public.war_sides s on s.war_id = w.id and s.guild_id = p_guild and s.side = 'a' and s.joined_at is not null
                   join public.regions r on r.id = p_region and r.owner_kind = 'guild' and r.owner_ref = w.defender::text
                  where w.status = 'open' and p_region = any (w.claims));
end $$;

-- Ends a war: the two sides get a truce, everyone is told.
create or replace function public.war_end(p_war bigint, p_result text) returns void
language plpgsql security definer set search_path = public as $$
declare w public.guild_wars; ga public.guilds; gd public.guilds; h int := public.ct('war_truce_hours')::int; msg text;
begin
  update public.guild_wars set status = 'ended', result = p_result, ended_at = now(), peace_from = null, peace_at = null
   where id = p_war and status <> 'ended' returning * into w;
  if w.id is null then return; end if;
  select * into ga from public.guilds where id = w.attacker;
  select * into gd from public.guilds where id = w.defender;
  insert into public.guild_truces (a, b, until)
    select least(x.guild_id, y.guild_id), greatest(x.guild_id, y.guild_id), now() + make_interval(hours => h)
      from public.war_sides x join public.war_sides y on y.war_id = x.war_id and y.side <> x.side
     where x.war_id = w.id and x.side = 'a' and x.joined_at is not null and y.joined_at is not null
  on conflict (a, b) do update set until = greatest(public.guild_truces.until, excluded.until);
  msg := case p_result
    when 'peace' then format('The war between %s [%s] and %s [%s] has ended in peace. A truce of %s hours begins.', ga.name, ga.tag, gd.name, gd.tag, h)
    when 'time' then format('The war between %s [%s] and %s [%s] has run its 7 days and ended. A truce of %s hours begins.', ga.name, ga.tag, gd.name, gd.tag, h)
    when 'called_off' then format('%s [%s] has called off its war on %s [%s]. A truce of %s hours begins.', ga.name, ga.tag, gd.name, gd.tag, h)
    else format('%s [%s] could not pay for its war on %s [%s], and the war has ended. A truce of %s hours begins.', ga.name, ga.tag, gd.name, gd.tag, h) end;
  perform public.guild_note(s.guild_id, msg) from public.war_sides s where s.war_id = w.id and s.joined_at is not null;
  perform public.system_chat(msg);
  delete from public.war_sides where war_id = w.id and joined_at is null;
end $$;

-- Opens wars whose mobilisation is over, takes upkeep, ends wars past their time, drops old truces.
create or replace function public.war_settle() returns void
language plpgsql security definer set search_path = public as $$
declare w public.guild_wars; ga public.guilds; gd public.guilds; due int; up bigint := public.ct('war_upkeep')::bigint;
begin
  if not exists (select 1 from public.guild_wars where status <> 'ended') then
    delete from public.guild_truces where until <= now();
    return;
  end if;
  for w in select * from public.guild_wars where status = 'mobilising' and opens_at <= now() for update skip locked loop
    update public.guild_wars set status = 'open' where id = w.id;
    delete from public.war_sides where war_id = w.id and joined_at is null;
    select * into ga from public.guilds where id = w.attacker;
    select * into gd from public.guilds where id = w.defender;
    perform public.guild_note(s.guild_id, format('The war between %s [%s] and %s [%s] is open! Their heroes may be fought anywhere outside the cities.',
              ga.name, ga.tag, gd.name, gd.tag))
       from public.war_sides s where s.war_id = w.id;
    perform public.system_chat(format('War! %s [%s] and %s [%s] are now at war.', ga.name, ga.tag, gd.name, gd.tag));
  end loop;
  for w in select * from public.guild_wars where status = 'open' for update skip locked loop
    if w.ends_at <= now() then
      perform public.war_end(w.id, 'time');
      continue;
    end if;
    due := least(public.ct('war_days')::int - 1, floor(extract(epoch from now() - w.opens_at) / 86400)::int);
    while w.upkeep_days < due loop
      update public.guilds set treasury = treasury - up where id = w.attacker and treasury >= up;
      if not found then
        perform public.war_end(w.id, 'unpaid');
        exit;
      end if;
      w.upkeep_days := w.upkeep_days + 1;
      update public.guild_wars set upkeep_days = w.upkeep_days where id = w.id;
      perform public.guild_note(w.attacker, format('War upkeep paid: %s gold from the treasury.', up));
    end loop;
  end loop;
  delete from public.guild_truces where until <= now();
end $$;

-- Raises the error that stops guild g from declaring war on guild t now; pacts are left to the caller.
create or replace function public.war_check(g public.guilds, t public.guilds) returns void
language plpgsql stable security definer set search_path = public as $$
declare first_land timestamptz; rel text;
begin
  if t.id is null then raise exception 'That guild does not exist' using detail = public.err_ev('e_diplo_no_guild', '[]'::jsonb); end if;
  if t.id = g.id then raise exception 'That is your own guild' using detail = public.err_ev('e_diplo_self', '[]'::jsonb); end if;
  if not g.independent and not t.independent and g.side is not null and g.side = t.side then
    raise exception 'Guilds of one kingdom cannot go to war with each other' using detail = public.err_ev('e_war_civil', '[]'::jsonb);
  end if;
  rel := public.guild_relation(g.id, t.id);
  if rel = 'allied' then raise exception 'You cannot declare war on an ally' using detail = public.err_ev('e_war_ally', '[]'::jsonb); end if;
  if rel = 'war' then raise exception 'You are already at war with them' using detail = public.err_ev('e_war_already', '[]'::jsonb); end if;
  if rel = 'truce' then
    raise exception 'You are in a truce with them until %', to_char((select until from public.guild_truces where a = least(g.id, t.id) and b = greatest(g.id, t.id)), 'DD Mon HH24:MI "UTC"')
      using detail = public.err_ev('e_war_truce', jsonb_build_array(to_char((select until from public.guild_truces where a = least(g.id, t.id) and b = greatest(g.id, t.id)), 'DD Mon HH24:MI "UTC"')));
  end if;
  select min(owner_since) into first_land from public.regions where owner_kind = 'guild' and owner_ref = t.id::text;
  if first_land is null then
    raise exception 'A guild that holds no land cannot be declared on' using detail = public.err_ev('e_war_landless', '[]'::jsonb);
  end if;
  if first_land > now() - make_interval(hours => public.ct('war_new_land_hours')::int) then
    raise exception 'They took their first land less than % hours ago', public.ct('war_new_land_hours')::int
      using detail = public.err_ev('e_war_new_land', jsonb_build_array(public.ct('war_new_land_hours')::int));
  end if;
  if (select count(*) from public.guild_wars where attacker = g.id and status <> 'ended') >= public.ct('war_max_declared') then
    raise exception 'Your guild already leads % wars', public.ct('war_max_declared')::int
      using detail = public.err_ev('e_war_too_many', jsonb_build_array(public.ct('war_max_declared')::int));
  end if;
end $$;

-- The cost multiplier for guild g declaring on guild t, with its parts.
create or replace function public.war_mult(g public.guilds, t public.guilds) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare ah int := public.war_side_heroes(g.id); dh int := public.war_side_heroes(t.id); ratio numeric; ox numeric := 1;
  sx numeric := 1; fx numeric := 1;
begin
  ratio := round(ah::numeric / greatest(dh, 1), 2);
  if ratio > public.ct('war_outnumber') then ox := ratio; end if;
  if g.standing < public.ct('war_low_standing') then sx := public.ct('war_low_standing_x'); end if;
  if public.diplo_front_clash(g.id, t.id) then fx := public.ct('war_front_x'); end if;
  return jsonb_build_object('a_heroes', ah, 'd_heroes', dh, 'outnumber_x', ox, 'standing_x', sx, 'front_x', fx,
                            'mult', round(ox * sx * fx, 2));
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Relations now know wars and truces
-- ---------------------------------------------------------------------------------------------------------------
-- 'self', 'war', 'allied', 'pact', 'truce' or 'neutral'. 'war' covers a war still mobilising.
create or replace function public.guild_relation(p_a uuid, p_b uuid) returns text
language sql stable security definer set search_path = public as $$
  select case
    when p_a = p_b then 'self'
    when exists (select 1 from public.guild_wars w
                   join public.war_sides x on x.war_id = w.id and x.guild_id = p_a and x.joined_at is not null
                   join public.war_sides y on y.war_id = w.id and y.guild_id = p_b and y.joined_at is not null
                  where w.status <> 'ended' and x.side <> y.side) then 'war'
    when exists (select 1 from public.alliance_members x join public.alliance_members y using (alliance_id)
                  where x.guild_id = p_a and y.guild_id = p_b) then 'allied'
    when exists (select 1 from public.guild_pacts p where p.a = least(p_a, p_b) and p.b = greatest(p_a, p_b)
                  and p.ends_at > now()) then 'pact'
    when exists (select 1 from public.guild_truces t where t.a = least(p_a, p_b) and t.b = greatest(p_a, p_b)
                  and t.until > now()) then 'truce'
    else 'neutral' end
$$;

-- No pact or alliance with a guild you are at war with; betrayers wait out their ban.
select pg_temp.patch('public.diplo_offer(uuid,text,integer)'::regprocedure,
  $a$  if p_kind not in ('alliance', 'pact') then$a$,
  $b$  if public.guild_relation(g.id, t.id) = 'war' then   /* v0237 */
    raise exception 'You are at war with them: offer peace on the war page' using detail = public.err_ev('e_diplo_at_war', '[]'::jsonb);
  end if;
  if p_kind not in ('alliance', 'pact') then$b$);

select pg_temp.patch('public.diplo_alliance_check(uuid,uuid)'::regprocedure,
  $a$  if fa is not null and fb is not null then$a$,
  $b$  if exists (select 1 from public.guilds where id in (p_a, p_b) and alliance_ban_until > now()) then   /* v0237 */
    raise exception 'A guild that betrayed its allies cannot join an alliance until %',
      to_char((select max(alliance_ban_until) from public.guilds where id in (p_a, p_b)), 'DD Mon HH24:MI "UTC"')
      using detail = public.err_ev('e_diplo_banned', jsonb_build_array(to_char((select max(alliance_ban_until) from public.guilds where id in (p_a, p_b)), 'DD Mon HH24:MI "UTC"')));
  end if;
  if fa is not null and fb is not null then$b$);

-- Leaving the alliance while it fights a war on your side is betrayal.
select pg_temp.patch('public.alliance_leave(boolean)'::regprocedure,
  $a$  update public.alliance_members set leaving_at = now() + make_interval(hours => h) where guild_id = g.id$a$,
  $b$  if exists (select 1 from public.guild_wars w   /* v0237 betrayal */
                join public.war_sides me on me.war_id = w.id and me.guild_id = g.id and me.joined_at is not null
                join public.war_sides al on al.war_id = w.id and al.guild_id <> g.id and al.side = me.side and al.joined_at is not null
                join public.alliance_members x on x.guild_id = al.guild_id and x.alliance_id = am.alliance_id
               where w.status <> 'ended') then
    update public.guilds set standing = greatest(0, standing - public.ct('standing_betrayal')::int),
           alliance_ban_until = now() + make_interval(hours => public.ct('alliance_ban_hours')::int)
     where id = g.id;
    perform public.system_chat(format('%s [%s] is leaving the %s in the middle of a war. Standing -%s.', g.name, g.tag, aname, public.ct('standing_betrayal')::int));
  end if;
  update public.alliance_members set leaving_at = now() + make_interval(hours => h) where guild_id = g.id$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- What the war page shows
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.war_json(w public.guild_wars, me uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', w.id, 'status', w.status, 'result', w.result,
    'declared_at', w.declared_at, 'opens_at', w.opens_at, 'ends_at', w.ends_at, 'ended_at', w.ended_at, 'cost', w.cost,
    'attacker', w.attacker, 'defender', w.defender, 'peace_from', w.peace_from, 'peace_at', w.peace_at,
    'my_side', (select s.side from public.war_sides s where s.war_id = w.id and s.guild_id = me),
    'my_joined', (select s.joined_at is not null from public.war_sides s where s.war_id = w.id and s.guild_id = me),
    'sides', (select coalesce(jsonb_agg(jsonb_build_object('guild', x.id, 'name', x.name, 'tag', x.tag, 'color', x.color,
                'side', s.side, 'joined', s.joined_at is not null, 'standing', x.standing,
                'members', (select count(*) from public.guild_members gm where gm.guild_id = x.id))
               order by s.side, s.called_at), '[]'::jsonb)
                from public.war_sides s join public.guilds x on x.id = s.guild_id where s.war_id = w.id),
    'claims', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'name', r.name, 'min_level', r.min_level,
                 'tier', public.war_tier(r.min_level), 'held', r.owner_kind = 'guild' and r.owner_ref = w.defender::text,
                 'owner', r.owner_name) order by r.name), '[]'::jsonb)
                 from public.regions r where r.id = any (w.claims)))
$$;

create or replace function public.war_state() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; gid uuid;
begin
  perform public.war_settle();
  c := public.my_character();
  if c.id is null then return null; end if;
  select guild_id into gid from public.guild_members where character_id = c.id;
  if gid is null then return jsonb_build_object('wars', '[]'::jsonb); end if;
  return jsonb_build_object(
    'min_hours', public.ct('war_min_hours')::int, 'max_hours', public.ct('war_max_hours')::int,
    'max_claims', public.ct('war_max_claims')::int, 'max_declared', public.ct('war_max_declared')::int,
    'days', public.ct('war_days')::int, 'upkeep', public.ct('war_upkeep')::int, 'truce_hours', public.ct('war_truce_hours')::int,
    'oathbreaker_until', (select oathbreaker_until from public.guilds where id = gid and oathbreaker_until > now()),
    'alliance_ban_until', (select alliance_ban_until from public.guilds where id = gid and alliance_ban_until > now()),
    'wars', (select coalesce(jsonb_agg(public.war_json(w, gid) order by w.status = 'ended', w.declared_at desc), '[]'::jsonb)
               from public.guild_wars w
              where exists (select 1 from public.war_sides s where s.war_id = w.id and s.guild_id = gid)
                and (w.status <> 'ended' or w.ended_at > now() - interval '3 days')),
    'truces', (select coalesce(jsonb_agg(jsonb_build_object('guild', x.id, 'name', x.name, 'tag', x.tag, 'until', t.until) order by t.until), '[]'::jsonb)
                 from public.guild_truces t join public.guilds x on x.id = case when t.a = gid then t.b else t.a end
                where (t.a = gid or t.b = gid) and t.until > now()));
end $$;

-- What a war on this guild would cost, and what stops it (as an error code), for the Declare war sheet.
create or replace function public.war_quote(p_guild uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; g public.guilds; t public.guilds; blocked jsonb; d text;
begin
  c := public.my_character();
  select gg.* into g from public.guilds gg join public.guild_members gm on gm.guild_id = gg.id where gm.character_id = c.id;
  if g.id is null then raise exception 'You are not in a guild' using detail = public.err_ev('e_are_not_in_guild', '[]'::jsonb); end if;
  select * into t from public.guilds where id = p_guild;
  begin
    perform public.war_check(g, t);
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    blocked := case when d like '{%' then d::jsonb else jsonb_build_object('k', null, 'x', sqlerrm) end;
  end;
  return jsonb_build_object('blocked', blocked, 'treasury', g.treasury, 'base', public.ct('war_base')::int,
    'pact', public.guild_relation(g.id, t.id) = 'pact',
    'lands', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'name', r.name, 'min_level', r.min_level,
                'tier', public.war_tier(r.min_level), 'cost', public.ct('war_claim_tier')::int * public.war_tier(r.min_level))
               order by r.min_level desc, r.name), '[]'::jsonb)
                from public.regions r where r.owner_kind = 'guild' and r.owner_ref = t.id::text and r.contestable))
    || case when t.id is null then '{}'::jsonb else public.war_mult(g, t) end;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Declaring, joining, peace
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.war_declare(p_guild uuid, p_claims text[], p_hours int, p_break_pact boolean default false) returns bigint
language plpgsql security definer set search_path = public as $$
declare m public.guild_members; g public.guilds; t public.guilds; cl text[]; r record; total numeric; mult jsonb;
  wid bigint; names text; opens timestamptz; aa bigint; ad bigint;
begin
  perform public.diplo_settle();
  perform public.war_settle();
  m := public.guild_require('leader');
  select * into g from public.guilds where id = m.guild_id for update;
  select * into t from public.guilds where id = p_guild for update;
  perform public.war_check(g, t);
  if public.guild_relation(g.id, t.id) = 'pact' and not coalesce(p_break_pact, false) then
    raise exception 'You have a pact with them' using detail = public.err_ev('e_war_pact', '[]'::jsonb);
  end if;
  select array_agg(distinct u.c) into cl from unnest(coalesce(p_claims, '{}'::text[])) u(c) where u.c is not null;
  if cl is null or cardinality(cl) < 1 or cardinality(cl) > public.ct('war_max_claims') then
    raise exception 'A war claims 1 to % of their lands', public.ct('war_max_claims')::int
      using detail = public.err_ev('e_war_claims', jsonb_build_array(public.ct('war_max_claims')::int));
  end if;
  if p_hours is null or p_hours < public.ct('war_min_hours') or p_hours > public.ct('war_max_hours') then
    raise exception 'A war opens % to % hours after it is declared', public.ct('war_min_hours')::int, public.ct('war_max_hours')::int
      using detail = public.err_ev('e_war_hours', jsonb_build_array(public.ct('war_min_hours')::int, public.ct('war_max_hours')::int));
  end if;
  total := public.ct('war_base');
  for r in select u.want, reg.id, reg.name, reg.min_level, reg.owner_kind, reg.owner_ref, reg.contestable
             from unnest(cl) u(want) left join public.regions reg on reg.id = u.want loop
    if r.id is null or r.owner_kind is distinct from 'guild' or r.owner_ref is distinct from t.id::text or not r.contestable then
      raise exception '% is not one of their lands', coalesce(r.name, r.want)
        using detail = public.err_ev('e_war_claim_not_theirs', jsonb_build_array(coalesce(r.name, r.want)));
    end if;
    total := total + public.ct('war_claim_tier') * public.war_tier(r.min_level);
  end loop;
  mult := public.war_mult(g, t);
  total := round(total * (mult ->> 'mult')::numeric);
  if g.treasury < total then
    raise exception 'This war costs % gold from the guild treasury', total::bigint
      using detail = public.err_ev('e_war_cost', jsonb_build_array(total::bigint));
  end if;
  -- Breaking a pact.
  if public.guild_relation(g.id, t.id) = 'pact' then
    delete from public.guild_pacts where a = least(g.id, t.id) and b = greatest(g.id, t.id);
    update public.guilds set standing = greatest(0, standing - public.ct('standing_pact_broken')::int),
           oathbreaker_until = now() + make_interval(days => public.ct('oathbreaker_days')::int)
     where id = g.id;
    perform public.system_chat(format('%s [%s] has broken its pact with %s [%s]! Oathbreaker. Standing -%s.', g.name, g.tag, t.name, t.tag,
                                      public.ct('standing_pact_broken')::int));
  end if;
  update public.guilds set treasury = treasury - total::bigint where id = g.id;
  opens := now() + make_interval(hours => p_hours);
  insert into public.guild_wars (attacker, defender, claims, declared_by, opens_at, ends_at, cost)
  values (g.id, t.id, cl, m.character_id, opens, opens + make_interval(days => public.ct('war_days')::int), total::bigint)
  returning id into wid;
  insert into public.war_sides (war_id, guild_id, side, joined_at) values (wid, g.id, 'a', now()), (wid, t.id, 'd', now());
  -- Call to arms: allies of each side (an ally of both stays out).
  aa := public.guild_alliance(g.id);
  ad := public.guild_alliance(t.id);
  insert into public.war_sides (war_id, guild_id, side)
    select wid, x.guild_id, case when x.alliance_id = aa then 'a' else 'd' end
      from public.alliance_members x
     where x.alliance_id in (aa, ad) and x.guild_id not in (g.id, t.id)
  on conflict do nothing;
  select string_agg(name, ', ' order by name) into names from public.regions where id = any (cl);
  perform public.guild_note(g.id, format('We declared war on %s [%s] for %s gold, claiming %s. The war opens in %s hours.',
                                         t.name, t.tag, total::bigint, names, p_hours));
  perform public.guild_note(t.id, format('%s [%s] has declared war on us, claiming %s! The war opens in %s hours.',
                                         g.name, g.tag, names, p_hours));
  perform public.guild_note(s.guild_id, format('Call to arms: our ally %s [%s] is going to war with %s [%s]. Our leader can join on the Diplomacy page before the war opens.',
              case when s.side = 'a' then g.name else t.name end, case when s.side = 'a' then g.tag else t.tag end,
              case when s.side = 'a' then t.name else g.name end, case when s.side = 'a' then t.tag else g.tag end))
     from public.war_sides s where s.war_id = wid and s.joined_at is null;
  perform public.system_chat(format('%s [%s] has declared war on %s [%s], claiming %s. The war opens in %s hours.',
                                    g.name, g.tag, t.name, t.tag, names, p_hours));
  return wid;
end $$;

-- An ally answers its call to arms; only before the war opens.
create or replace function public.war_join(p_war bigint, p_accept boolean) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members; s public.war_sides; w public.guild_wars; g public.guilds; bad text;
begin
  perform public.war_settle();
  m := public.guild_require('leader');
  select * into s from public.war_sides where war_id = p_war and guild_id = m.guild_id for update;
  select * into w from public.guild_wars where id = p_war;
  if s.war_id is null or s.joined_at is not null or w.status <> 'mobilising' then
    raise exception 'That call to arms is over' using detail = public.err_ev('e_war_call_gone', '[]'::jsonb);
  end if;
  select * into g from public.guilds where id = m.guild_id;
  if not p_accept then
    delete from public.war_sides where war_id = p_war and guild_id = g.id;
    perform public.guild_note(case when s.side = 'a' then w.attacker else w.defender end,
                              format('%s [%s] will not join our war.', g.name, g.tag));
    return;
  end if;
  -- No civil war, no pact or truce broken by joining.
  select x.name into bad from public.war_sides o join public.guilds x on x.id = o.guild_id
   where o.war_id = p_war and o.side <> s.side and o.joined_at is not null
     and (public.guild_relation(g.id, x.id) in ('pact', 'truce', 'allied')
          or (not g.independent and not x.independent and g.side is not null and g.side = x.side))
   limit 1;
  if bad is not null then
    raise exception 'You cannot fight %: same kingdom, a pact or a truce', bad using detail = public.err_ev('e_war_join_blocked', jsonb_build_array(bad));
  end if;
  update public.war_sides set joined_at = now() where war_id = p_war and guild_id = g.id;
  perform public.guild_note(o.guild_id, format('%s [%s] has joined the war on our side.', g.name, g.tag))
     from public.war_sides o where o.war_id = p_war and o.side = s.side and o.guild_id <> g.id and o.joined_at is not null;
  perform public.guild_note(o.guild_id, format('%s [%s] has joined the war against us.', g.name, g.tag))
     from public.war_sides o where o.war_id = p_war and o.side <> s.side and o.joined_at is not null;
end $$;

-- Offers peace to the other side, or accepts theirs when they already offered.
create or replace function public.war_peace(p_war bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m public.guild_members; w public.guild_wars; g public.guilds; other uuid; o public.guilds;
begin
  perform public.war_settle();
  m := public.guild_require('leader');
  select * into w from public.guild_wars where id = p_war and m.guild_id in (attacker, defender) and status <> 'ended' for update;
  if w.id is null then raise exception 'That war is over' using detail = public.err_ev('e_war_gone', '[]'::jsonb); end if;
  other := case when w.attacker = m.guild_id then w.defender else w.attacker end;
  if w.peace_from = other then
    perform public.war_peace_answer(p_war, true);
    return jsonb_build_object('ended', true);
  end if;
  if w.peace_from = m.guild_id then return jsonb_build_object('offered', true); end if;
  update public.guild_wars set peace_from = m.guild_id, peace_at = now() where id = w.id;
  select * into g from public.guilds where id = m.guild_id;
  select * into o from public.guilds where id = other;
  perform public.guild_note(other, format('%s [%s] offers peace. Our leader can accept it on the Diplomacy page.', g.name, g.tag));
  perform public.guild_note(g.id, format('We offered peace to %s [%s].', o.name, o.tag));
  return jsonb_build_object('offered', true);
end $$;

-- Accepts or turns down the peace the other side offered. Peace before the war opens gives the attacker half back.
create or replace function public.war_peace_answer(p_war bigint, p_accept boolean) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members; w public.guild_wars; g public.guilds; back bigint;
begin
  m := public.guild_require('leader');
  select * into w from public.guild_wars where id = p_war and m.guild_id in (attacker, defender) and status <> 'ended' for update;
  if w.id is null or w.peace_from is null or w.peace_from = m.guild_id then
    raise exception 'There is no peace offer to answer' using detail = public.err_ev('e_war_no_peace', '[]'::jsonb);
  end if;
  select * into g from public.guilds where id = m.guild_id;
  if not p_accept then
    update public.guild_wars set peace_from = null, peace_at = null where id = w.id;
    perform public.guild_note(w.peace_from, format('%s [%s] turned down our peace offer.', g.name, g.tag));
    return;
  end if;
  if w.status = 'mobilising' then
    back := w.cost / 2;
    update public.guilds set treasury = treasury + back where id = w.attacker;
    perform public.guild_note(w.attacker, format('Peace before the war opened: %s gold back to the treasury.', back));
  end if;
  perform public.war_end(w.id, 'peace');
end $$;

-- The attacker calls the war off before it opens: half the cost back, Standing -5.
create or replace function public.war_call_off(p_war bigint) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members; w public.guild_wars; back bigint;
begin
  perform public.war_settle();
  m := public.guild_require('leader');
  select * into w from public.guild_wars where id = p_war and attacker = m.guild_id for update;
  if w.id is null or w.status <> 'mobilising' then
    raise exception 'Only a war that has not opened yet can be called off' using detail = public.err_ev('e_war_call_off', '[]'::jsonb);
  end if;
  back := w.cost / 2;
  update public.guilds set treasury = treasury + back, standing = greatest(0, standing - public.ct('standing_call_off')::int) where id = w.attacker;
  perform public.guild_note(w.attacker, format('War called off: %s gold back to the treasury. Standing -%s.', back, public.ct('standing_call_off')::int));
  perform public.war_end(w.id, 'called_off');
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Sieges, PvP, the minute tick
-- ---------------------------------------------------------------------------------------------------------------
-- A land held by a guild needs an open war that claims it.
select pg_temp.patch('public.siege_declare(text)'::regprocedure,
  $a$  if (select count(*) from public.guild_members where guild_id = g.id) < public.siege_min_members() then$a$,
  $b$  if r.owner_kind = 'guild' and exists (select 1 from public.guilds where id::text = r.owner_ref)   /* v0237 wars */
     and not public.war_can_siege(g.id, r.id) then
    raise exception '% belongs to a guild: you need an open war that claims it', r.name
      using detail = public.err_ev('e_war_needed', jsonb_build_array(r.name));
  end if;
  if (select count(*) from public.guild_members where guild_id = g.id) < public.siege_min_members() then$b$);

-- Heroes of warring guilds fight by the war's rules, not their kingdoms'.
select pg_temp.patch('public.pvp_attack_check(public.characters,public.characters)'::regprocedure,
  $a$  if t.wanted_until > now() then area := 'open'; end if;          /* v0269 wanted */$a$,
  $b$  if t.wanted_until > now() then area := 'open'; end if;          /* v0269 wanted */
  if area = 'kingdom' and public.war_foes(c.id, t.id) then area := 'open'; end if;   /* v0237 war */$b$);

select pg_temp.patch('public.nearby()'::regprocedure,
  $a$'wanted', coalesce(o.wanted_until > now(), false), 'loaded',$a$,
  $b$'wanted', coalesce(o.wanted_until > now(), false), 'war', public.war_foes(c.id, o.id), 'loaded',$b$);

select pg_temp.patch('public.minute_tick()'::regprocedure,
  $a$  begin perform public.siege_tick(); exception when others then raise warning 'minute_tick siege_tick: %', sqlerrm; end;$a$,
  $b$  begin perform public.siege_tick(); exception when others then raise warning 'minute_tick siege_tick: %', sqlerrm; end;
  begin perform public.war_settle(); exception when others then raise warning 'minute_tick war_settle: %', sqlerrm; end;$b$);

revoke all on function public.war_tier(int), public.war_side_heroes(uuid), public.war_foes(uuid, uuid),
  public.war_can_siege(uuid, text), public.war_end(bigint, text), public.war_settle(),
  public.war_check(public.guilds, public.guilds), public.war_mult(public.guilds, public.guilds),
  public.war_json(public.guild_wars, uuid), public.guild_relation(uuid, uuid)
  from public, anon, authenticated;
revoke all on function public.war_state(), public.war_quote(uuid), public.war_declare(uuid, text[], int, boolean),
  public.war_join(bigint, boolean), public.war_peace(bigint), public.war_peace_answer(bigint, boolean),
  public.war_call_off(bigint) from public, anon;
grant execute on function public.war_state(), public.war_quote(uuid), public.war_declare(uuid, text[], int, boolean),
  public.war_join(bigint, boolean), public.war_peace(bigint), public.war_peace_answer(bigint, boolean),
  public.war_call_off(bigint) to authenticated;
-- ---- Ukrainian (written by scripts/l10n0237/gen.mjs) ----
-- Interface, patch notes and journal lines (96)
with t(k, uk, src) as (values
  ('Every guild is your ally, under a pact with you, neutral, at war with you or in a truce. Allies stand together; a pact means no war between you while it lasts. A guild''s lands can only be besieged in a war that claims them. Only the guild leader makes or answers offers; offers last a day.', 'Кожна гільдія — ваш союзник, у пакті з вами, нейтральна, у війні з вами або в перемир’ї. Союзники стоять разом; пакт означає, що поки він діє, війни між вами немає. Землі гільдії можна взяти в облогу лише у війні, яка на них претендує. Лише ватажок гільдії робить пропозиції й відповідає на них; пропозиція діє добу.', 'Every guild is your ally, under a pact with you, neutral, at war with you or in a truce. Allies stand together; a pact means no war between you while it lasts. A guild''s lands can only be besieged in a war that claims them. Only the guild leader makes or answers offers; offers last a day.'),
  ('⚠ Oathbreaker until {0}: we broke a pact.', '⚠ Клятвопорушник до {0}: ми порушили пакт.', '⚠ Oathbreaker until {0}: we broke a pact.'),
  ('⚠ We left our allies mid-war: no alliance until {0}.', '⚠ Ми покинули союзників посеред війни: жодного союзу до {0}.', '⚠ We left our allies mid-war: no alliance until {0}.'),
  ('⚔ Wars', '⚔ Війни', '⚔ Wars'),
  ('Mobilising · opens in {0}', 'Мобілізація · почнеться через {0}', 'Mobilising · opens in {0}'),
  ('Open · ends in {0}', 'Триває · закінчиться через {0}', 'Open · ends in {0}'),
  ('Claims:', 'Претензії:', 'Claims:'),
  (' · taken', ' · захоплено', ' · taken'),
  ('{0} (tier {1}){2}', '{0} (ступінь {1}){2}', '{0} (tier {1}){2}'),
  (' (called)', ' (покликано)', ' (called)'),
  ('Attackers: {0} · Defenders: {1}', 'Нападники: {0} · Захисники: {1}', 'Attackers: {0} · Defenders: {1}'),
  ('Call to arms: our ally asks us to join its attack. Answer before the war opens.', 'Заклик до зброї: союзник просить нас приєднатися до його наступу. Дайте відповідь до початку війни.', 'Call to arms: our ally asks us to join its attack. Answer before the war opens.'),
  ('Call to arms: our ally asks us to help defend it. Answer before the war opens.', 'Заклик до зброї: союзник просить нас допомогти йому оборонятися. Дайте відповідь до початку війни.', 'Call to arms: our ally asks us to help defend it. Answer before the war opens.'),
  ('We offered peace; waiting for their answer.', 'Ми запропонували мир; чекаємо на їхню відповідь.', 'We offered peace; waiting for their answer.'),
  ('They offer peace.', 'Вони пропонують мир.', 'They offer peace.'),
  ('Join the war', 'Вступити у війну', 'Join the war'),
  ('Stay out', 'Лишитися осторонь', 'Stay out'),
  ('Accept peace', 'Прийняти мир', 'Accept peace'),
  ('🕊 Offer peace', '🕊 Запропонувати мир', '🕊 Offer peace'),
  ('🏳 Truce with [{0}] {1}: {2} left', '🏳 Перемир’я з [{0}] {1}: лишилося {2}', '🏳 Truce with [{0}] {1}: {2} left'),
  ('⚔ War', '⚔ Війна', '⚔ War'),
  ('You cannot declare war on them now', 'Зараз ви не можете оголосити їм війну', 'You cannot declare war on them now'),
  ('Claim 1 to {0} of their lands. Only claimed lands can be besieged in this war.', 'Заявіть претензію на 1–{0} їхніх земель. У цій війні можна облягати лише землі з претензією.', 'Claim 1 to {0} of their lands. Only claimed lands can be besieged in this war.'),
  ('· level {0} · tier {1} · {2} gold', '· рівень {0} · ступінь {1} · {2} золота', '· level {0} · tier {1} · {2} gold'),
  ('Opens in', 'Почнеться через', 'Opens in'),
  ('hours', 'год', 'hours'),
  ('({0} to {1})', '(від {0} до {1})', '({0} to {1})'),
  ('{0} gold to declare + claims', '{0} золота за оголошення + претензії', '{0} gold to declare + claims'),
  ('· ×{0} you outnumber them ({1} heroes to {2})', '· ×{0} вас більше ({1} героїв проти {2})', '· ×{0} you outnumber them ({1} heroes to {2})'),
  ('· ×{0} low Standing', '· ×{0} низька репутація', '· ×{0} low Standing'),
  ('· ×{0} your kingdoms fight on a front', '· ×{0} ваші королівства воюють на фронті', '· ×{0} your kingdoms fight on a front'),
  ('· upkeep {0} gold a day · lasts at most {1} days', '· утримання {0} золота на день · триває щонайбільше {1} дн.', '· upkeep {0} gold a day · lasts at most {1} days'),
  ('Break our pact with them (Standing -25, Oathbreaker)', 'Порушити наш пакт із ними (репутація −25, Клятвопорушник)', 'Break our pact with them (Standing -25, Oathbreaker)'),
  ('Cost: {0} gold', 'Ціна: {0} золота', 'Cost: {0} gold'),
  ('· treasury {0}', '· скарбниця {0}', '· treasury {0}'),
  ('Declare war', 'Оголосити війну', 'Declare war'),
  ('At war', 'У війні', 'At war'),
  ('Truce', 'Перемир’я', 'Truce'),
  ('ended in peace', 'закінчилася миром', 'ended in peace'),
  ('ran its 7 days', 'тривала всі 7 днів', 'ran its 7 days'),
  ('was called off', 'була скасована', 'was called off'),
  ('ended: the attacker could not pay', 'закінчилася: нападнику забракло грошей', 'ended: the attacker could not pay'),
  ('Offer peace? The war ends only if the other side accepts.', 'Запропонувати мир? Війна закінчиться, лише якщо інша сторона погодиться.', 'Offer peace? The war ends only if the other side accepts.'),
  ('Call the war off? Half the cost ({0} gold) comes back, and your Standing drops by 5.', 'Скасувати війну? Половина ціни ({0} золота) повернеться, а репутація впаде на 5.', 'Call the war off? Half the cost ({0} gold) comes back, and your Standing drops by 5.'),
  ('Declare war on {0} [{1}]? It costs {2} gold from the treasury and opens in {3} hours.', 'Оголосити війну {0} [{1}]? Це коштує {2} золота зі скарбниці, війна почнеться через {3} год.', 'Declare war on {0} [{1}]? It costs {2} gold from the treasury and opens in {3} hours.'),
  (' This breaks your pact: Standing -25 and you are marked Oathbreaker.', ' Це порушить ваш пакт: репутація −25 і клеймо Клятвопорушника.', ' This breaks your pact: Standing -25 and you are marked Oathbreaker.'),
  ('<strong>Pacts</strong> last <strong>3 or 7 days</strong>. Guilds under a pact cannot declare war on each other, unless one breaks the pact (Standing -25 and the Oathbreaker mark for 7 days).', '<strong>Пакти</strong> тривають <strong>3 або 7 днів</strong>. Гільдії в пакті не можуть оголосити одна одній війну, хіба що одна порушить пакт (репутація −25 і клеймо Клятвопорушника на 7 днів).', '<strong>Pacts</strong> last <strong>3 or 7 days</strong>. Guilds under a pact cannot declare war on each other, unless one breaks the pact (Standing -25 and the Oathbreaker mark for 7 days).'),
  ('⚔ Guild wars', '⚔ Війни гільдій', '⚔ Guild wars'),
  ('A land held by a guild can be besieged only during an <strong>open war</strong> with that guild, and only if the war <strong>claims</strong> that land. Lands held by no one, by a world ruler or by a crown need no war.', 'Землю гільдії можна взяти в облогу лише під час <strong>відкритої війни</strong> з цією гільдією і лише якщо війна має <strong>претензію</strong> на цю землю. Для нічийних земель, земель світових володарів і корони війна не потрібна.', 'A land held by a guild can be besieged only during an <strong>open war</strong> with that guild, and only if the war <strong>claims</strong> that land. Lands held by no one, by a world ruler or by a crown need no war.'),
  ('<strong>Declaring:</strong> the guild leader presses <strong>⚔ War</strong> beside a guild on the Diplomacy part of the Guild tab, ticks 1 to 3 of its lands and picks when the war opens: <strong>3 to 48 hours</strong> ahead. Both guilds, their allies and the whole server are told at once.', '<strong>Оголошення:</strong> ватажок гільдії натискає <strong>⚔ Війна</strong> біля гільдії в розділі «Дипломатія» вкладки «Гільдія», позначає 1–3 її землі й обирає, коли почнеться війна: через <strong>3–48 годин</strong>. Обидві гільдії, їхні союзники й увесь сервер дізнаються одразу.', '<strong>Declaring:</strong> the guild leader presses <strong>⚔ War</strong> beside a guild on the Diplomacy part of the Guild tab, ticks 1 to 3 of its lands and picks when the war opens: <strong>3 to 48 hours</strong> ahead. Both guilds, their allies and the whole server are told at once.'),
  ('<strong>Cost</strong> (guild treasury): 2,000 gold plus 1,000 × each claimed land''s tier (1 to 5 by level). Times your hero ratio if your side outnumbers theirs by over 1.5; ×1.5 at Standing below 30; half if your two kingdoms fight on a front. An open war costs 300 gold a day, and a treasury that cannot pay ends it.', '<strong>Ціна</strong> (скарбниця гільдії): 2 000 золота плюс 1 000 × ступінь кожної землі з претензією (від 1 до 5 за рівнем). Множиться на співвідношення героїв, якщо вас більше ніж у 1,5 раза; ×1,5 за репутації нижче 30; половина, якщо ваші королівства воюють на фронті. Відкрита війна коштує 300 золота на день, і якщо скарбниця не може платити, війна закінчується.', '<strong>Cost</strong> (guild treasury): 2,000 gold plus 1,000 × each claimed land''s tier (1 to 5 by level). Times your hero ratio if your side outnumbers theirs by over 1.5; ×1.5 at Standing below 30; half if your two kingdoms fight on a front. An open war costs 300 gold a day, and a treasury that cannot pay ends it.'),
  ('<strong>Not allowed:</strong> wars inside one kingdom (independent guilds may fight anyone), on an ally, during a truce, on a guild with no land or whose first land is under 48 hours old, or more than 2 wars your guild declared at once.', '<strong>Заборонено:</strong> війни всередині одного королівства (незалежні гільдії можуть воювати з будь-ким), проти союзника, під час перемир’я, проти гільдії без земель або з першою землею молодшою за 48 годин, а також понад 2 оголошені вашою гільдією війни одночасно.', '<strong>Not allowed:</strong> wars inside one kingdom (independent guilds may fight anyone), on an ally, during a truce, on a guild with no land or whose first land is under 48 hours old, or more than 2 wars your guild declared at once.'),
  ('<strong>Mobilisation:</strong> until the war opens, allies of both guilds get a <strong>call to arms</strong> and must accept to fight. The attacker can call the war off before it opens: half the cost back, Standing -5.', '<strong>Мобілізація:</strong> до початку війни союзники обох гільдій отримують <strong>заклик до зброї</strong> і мають погодитися, щоб воювати. Нападник може скасувати війну до її початку: половина ціни повертається, репутація −5.', '<strong>Mobilisation:</strong> until the war opens, allies of both guilds get a <strong>call to arms</strong> and must accept to fight. The attacker can call the war off before it opens: half the cost back, Standing -5.'),
  ('<strong>Open war:</strong> heroes of the two sides can attack each other anywhere outside cities and the isle, whatever their kingdoms (⚔ At war beside their name). The attacking side can besiege the claimed lands.', '<strong>Відкрита війна:</strong> герої двох сторін можуть нападати одне на одного будь-де поза містами й островом, хоч би з яких королівств вони були (⚔ У війні біля імені). Нападники можуть облягати землі з претензією.', '<strong>Open war:</strong> heroes of the two sides can attack each other anywhere outside cities and the isle, whatever their kingdoms (⚔ At war beside their name). The attacking side can besiege the claimed lands.'),
  ('<strong>Peace</strong> is always an offer the other side must accept; peace before the war opens gives the attacker half the cost back. A war ends by itself after <strong>7 days</strong>. Every ending brings a <strong>72 hour truce</strong>.', '<strong>Мир</strong> — це завжди пропозиція, яку інша сторона має прийняти; мир до початку війни повертає нападнику половину ціни. Війна закінчується сама через <strong>7 днів</strong>. Після будь-якого завершення настає <strong>перемир’я на 72 години</strong>.', '<strong>Peace</strong> is always an offer the other side must accept; peace before the war opens gives the attacker half the cost back. A war ends by itself after <strong>7 days</strong>. Every ending brings a <strong>72 hour truce</strong>.'),
  ('Leaving an alliance while it fights a war on your side is <strong>betrayal</strong>: Standing -20 and no alliance for 48 hours.', 'Вихід із союзу, поки він воює на вашому боці, — це <strong>зрада</strong>: репутація −20 і жодного союзу 48 годин.', 'Leaving an alliance while it fights a war on your side is <strong>betrayal</strong>: Standing -20 and no alliance for 48 hours.'),
  ('<strong>Sieges:</strong> any guild, even a guild of one, can take a land from its ruler, or from another guild during a war that claims it. An officer or the leader, standing in that land, declares a siege from the World map (1,000 gold, paid by them). Every land and province can be besieged except Hearthmoor Vale, so a guild can grow its realm one province at a time.', '<strong>Облоги:</strong> будь-яка гільдія, навіть з одного героя, може забрати землю в її володаря або в іншої гільдії під час війни з претензією на неї. Офіцер чи ватажок, стоячи на цій землі, оголошує облогу з мапи світу (1 000 золота, платить він сам). Облягати можна кожну землю й провінцію, крім долини Гартмур, тож гільдія може розширювати володіння провінція за провінцією.', '<strong>Sieges:</strong> any guild, even a guild of one, can take a land from its ruler, or from another guild during a war that claims it. An officer or the leader, standing in that land, declares a siege from the World map (1,000 gold, paid by them). Every land and province can be besieged except Hearthmoor Vale, so a guild can grow its realm one province at a time.'),
  ('Your guilds are at war: you may fight anywhere outside the cities', 'Ваші гільдії воюють: можна битися будь-де поза містами', 'Your guilds are at war: you may fight anywhere outside the cities'),
  ('⚔ At war', '⚔ У війні', '⚔ At war'),
  ('War declared.', 'Війну оголошено.', 'War declared.'),
  ('You joined the war.', 'Ви вступили у війну.', 'You joined the war.'),
  ('Call to arms refused.', 'Заклик до зброї відхилено.', 'Call to arms refused.'),
  ('Peace offered.', 'Мир запропоновано.', 'Peace offered.'),
  ('Peace made.', 'Мир укладено.', 'Peace made.'),
  ('Peace refused.', 'Мир відхилено.', 'Peace refused.'),
  ('War called off.', 'Війну скасовано.', 'War called off.'),
  ('Guild wars', 'Війни гільдій', 'Guild wars'),
  ('Guild wars, the second part of the new war system. A guild''s land can now be besieged only during an open war with that guild, and only if the war claims that land. Lands held by no one, by a world ruler or by a kingdom''s crown can still be besieged without a war.', 'Війни гільдій — друга частина нової системи війни. Землю гільдії тепер можна взяти в облогу лише під час відкритої війни з цією гільдією і лише якщо війна має претензію на цю землю. Нічийні землі, землі світових володарів і корони королівства, як і раніше, можна облягати без війни.', 'Guild wars, the second part of the new war system. A guild''s land can now be besieged only during an open war with that guild, and only if the war claims that land. Lands held by no one, by a world ruler or by a kingdom''s crown can still be besieged without a war.'),
  ('Declaring: the guild leader picks a guild that holds land, claims 1 to 3 of its lands and chooses when the war opens: 3 to 48 hours ahead. Both guilds, their allies and the whole server are told at once.', 'Оголошення: ватажок гільдії обирає гільдію із землями, заявляє претензію на 1–3 її землі й вирішує, коли почнеться війна: через 3–48 годин. Обидві гільдії, їхні союзники й увесь сервер дізнаються одразу.', 'Declaring: the guild leader picks a guild that holds land, claims 1 to 3 of its lands and chooses when the war opens: 3 to 48 hours ahead. Both guilds, their allies and the whole server are told at once.'),
  ('Cost, from the guild treasury: 2,000 gold plus 1,000 for each claimed land''s tier (1 to 5 by its level). It costs more if your side has over 1.5 times their heroes (times that ratio) or if your Standing is below 30 (×1.5), and half if your two kingdoms fight on a front. An open war takes 300 gold a day; a treasury that cannot pay ends the war.', 'Ціна зі скарбниці гільдії: 2 000 золота плюс 1 000 за кожен ступінь землі з претензією (від 1 до 5 за рівнем). Дорожче, якщо у вашої сторони понад у 1,5 раза більше героїв (множиться на це співвідношення) або репутація нижче 30 (×1,5), і вдвічі дешевше, якщо ваші королівства воюють на фронті. Відкрита війна забирає 300 золота на день; якщо скарбниця не може платити, війна закінчується.', 'Cost, from the guild treasury: 2,000 gold plus 1,000 for each claimed land''s tier (1 to 5 by its level). It costs more if your side has over 1.5 times their heroes (times that ratio) or if your Standing is below 30 (×1.5), and half if your two kingdoms fight on a front. An open war takes 300 gold a day; a treasury that cannot pay ends the war.'),
  ('Not allowed: a war within one kingdom (independent guilds may fight anyone), on an ally, during a truce, on a guild with no land or whose first land is under 48 hours old, or more than 2 wars your guild declared at once. A pact can be broken by declaring anyway: Standing -25 and the Oathbreaker mark for 7 days.', 'Заборонено: війна всередині одного королівства (незалежні гільдії можуть воювати з будь-ким), проти союзника, під час перемир’я, проти гільдії без земель або з першою землею молодшою за 48 годин, а також понад 2 оголошені вашою гільдією війни одночасно. Пакт можна порушити, оголосивши війну попри нього: репутація −25 і клеймо Клятвопорушника на 7 днів.', 'Not allowed: a war within one kingdom (independent guilds may fight anyone), on an ally, during a truce, on a guild with no land or whose first land is under 48 hours old, or more than 2 wars your guild declared at once. A pact can be broken by declaring anyway: Standing -25 and the Oathbreaker mark for 7 days.'),
  ('Mobilisation: until the war opens, the allies of both guilds get a call to arms and must accept to fight in it. The attacker can call the war off before it opens: half the cost back, Standing -5.', 'Мобілізація: до початку війни союзники обох гільдій отримують заклик до зброї і мають погодитися, щоб у ній воювати. Нападник може скасувати війну до її початку: половина ціни повертається, репутація −5.', 'Mobilisation: until the war opens, the allies of both guilds get a call to arms and must accept to fight in it. The attacker can call the war off before it opens: half the cost back, Standing -5.'),
  ('Open war: heroes of the two sides can attack each other anywhere outside cities and the isle, whatever their kingdoms (shown as ⚔ At war beside their name). The attacking side can besiege the claimed lands.', 'Відкрита війна: герої двох сторін можуть нападати одне на одного будь-де поза містами й островом, хоч би з яких королівств вони були (позначка ⚔ У війні біля імені). Нападники можуть облягати землі з претензією.', 'Open war: heroes of the two sides can attack each other anywhere outside cities and the isle, whatever their kingdoms (shown as ⚔ At war beside their name). The attacking side can besiege the claimed lands.'),
  ('Ending: a war ends when one side offers peace and the other accepts (peace before it opens gives the attacker half the cost back), or after 7 days. Every war ends in a 72 hour truce. Leaving an alliance while it fights a war on your side is betrayal: Standing -20 and no alliance for 48 hours.', 'Завершення: війна закінчується, коли одна сторона пропонує мир, а інша погоджується (мир до початку війни повертає нападнику половину ціни), або через 7 днів. Після кожної війни настає перемир’я на 72 години. Вихід із союзу, поки він воює на вашому боці, — це зрада: репутація −20 і жодного союзу 48 годин.', 'Ending: a war ends when one side offers peace and the other accepts (peace before it opens gives the attacker half the cost back), or after 7 days. Every war ends in a 72 hour truce. Leaving an alliance while it fights a war on your side is betrayal: Standing -20 and no alliance for 48 hours.'),
  ('All of this lives on the Diplomacy part of the Guild tab: a ⚔ War button beside each guild opens the declaration with the cost worked out, and each war shows its claims, sides, countdown and peace buttons.', 'Усе це — у розділі «Дипломатія» вкладки «Гільдія»: кнопка ⚔ Війна біля кожної гільдії відкриває оголошення з розрахованою ціною, а кожна війна показує претензії, сторони, відлік часу й кнопки миру.', 'All of this lives on the Diplomacy part of the Guild tab: a ⚔ War button beside each guild opens the declaration with the cost worked out, and each war shows its claims, sides, countdown and peace buttons.'),
  ('{0} [{1}] could not pay for its war on {2} [{3}], and the war has ended. A truce of {4} hours begins.', '{0} [{1}] не змогла оплатити війну з {2} [{3}], і війна закінчилася. Починається перемир’я на {4} год.', '{0} [{1}] could not pay for its war on {2} [{3}], and the war has ended. A truce of {4} hours begins.'),
  ('{0} [{1}] has broken its pact with {2} [{3}]! Oathbreaker. Standing -{4}.', '{0} [{1}] порушила пакт із {2} [{3}]! Клятвопорушник. Репутація −{4}.', '{0} [{1}] has broken its pact with {2} [{3}]! Oathbreaker. Standing -{4}.'),
  ('{0} [{1}] has called off its war on {2} [{3}]. A truce of {4} hours begins.', '{0} [{1}] скасувала війну з {2} [{3}]. Починається перемир’я на {4} год.', '{0} [{1}] has called off its war on {2} [{3}]. A truce of {4} hours begins.'),
  ('{0} [{1}] has declared war on {2} [{3}], claiming {4}. The war opens in {5} hours.', '{0} [{1}] оголосила війну {2} [{3}] з претензією на {4}. Війна почнеться через {5} год.', '{0} [{1}] has declared war on {2} [{3}], claiming {4}. The war opens in {5} hours.'),
  ('{0} [{1}] has declared war on us, claiming {2}! The war opens in {3} hours.', '{0} [{1}] оголосила нам війну з претензією на {2}! Війна почнеться через {3} год.', '{0} [{1}] has declared war on us, claiming {2}! The war opens in {3} hours.'),
  ('{0} [{1}] has joined the war against us.', '{0} [{1}] вступила у війну проти нас.', '{0} [{1}] has joined the war against us.'),
  ('{0} [{1}] has joined the war on our side.', '{0} [{1}] вступила у війну на нашому боці.', '{0} [{1}] has joined the war on our side.'),
  ('{0} [{1}] is leaving the {2} in the middle of a war. Standing -{3}.', '{0} [{1}] виходить із союзу «{2}» посеред війни. Репутація −{3}.', '{0} [{1}] is leaving the {2} in the middle of a war. Standing -{3}.'),
  ('{0} [{1}] offers peace. Our leader can accept it on the Diplomacy page.', '{0} [{1}] пропонує мир. Наш ватажок може прийняти його на сторінці «Дипломатія».', '{0} [{1}] offers peace. Our leader can accept it on the Diplomacy page.'),
  ('{0} [{1}] turned down our peace offer.', '{0} [{1}] відхилила нашу пропозицію миру.', '{0} [{1}] turned down our peace offer.'),
  ('{0} [{1}] will not join our war.', '{0} [{1}] не вступить у нашу війну.', '{0} [{1}] will not join our war.'),
  ('Call to arms: our ally {0} [{1}] is going to war with {2} [{3}]. Our leader can join on the Diplomacy page before the war opens.', 'Заклик до зброї: наш союзник {0} [{1}] іде на війну з {2} [{3}]. Наш ватажок може приєднатися на сторінці «Дипломатія» до початку війни.', 'Call to arms: our ally {0} [{1}] is going to war with {2} [{3}]. Our leader can join on the Diplomacy page before the war opens.'),
  ('Peace before the war opened: {0} gold back to the treasury.', 'Мир до початку війни: {0} золота повернуто до скарбниці.', 'Peace before the war opened: {0} gold back to the treasury.'),
  ('The war between {0} [{1}] and {2} [{3}] has ended in peace. A truce of {4} hours begins.', 'Війна між {0} [{1}] і {2} [{3}] закінчилася миром. Починається перемир’я на {4} год.', 'The war between {0} [{1}] and {2} [{3}] has ended in peace. A truce of {4} hours begins.'),
  ('The war between {0} [{1}] and {2} [{3}] has run its 7 days and ended. A truce of {4} hours begins.', 'Війна між {0} [{1}] і {2} [{3}] тривала всі 7 днів і закінчилася. Починається перемир’я на {4} год.', 'The war between {0} [{1}] and {2} [{3}] has run its 7 days and ended. A truce of {4} hours begins.'),
  ('The war between {0} [{1}] and {2} [{3}] is open! Their heroes may be fought anywhere outside the cities.', 'Війна між {0} [{1}] і {2} [{3}] почалася! Їхніх героїв можна атакувати будь-де поза містами.', 'The war between {0} [{1}] and {2} [{3}] is open! Their heroes may be fought anywhere outside the cities.'),
  ('War called off: {0} gold back to the treasury. Standing -{1}.', 'Війну скасовано: {0} золота повернуто до скарбниці. Репутація −{1}.', 'War called off: {0} gold back to the treasury. Standing -{1}.'),
  ('War upkeep paid: {0} gold from the treasury.', 'Утримання війни сплачено: {0} золота зі скарбниці.', 'War upkeep paid: {0} gold from the treasury.'),
  ('War! {0} [{1}] and {2} [{3}] are now at war.', 'Війна! {0} [{1}] і {2} [{3}] тепер воюють.', 'War! {0} [{1}] and {2} [{3}] are now at war.'),
  ('We declared war on {0} [{1}] for {2} gold, claiming {3}. The war opens in {4} hours.', 'Ми оголосили війну {0} [{1}] за {2} золота з претензією на {3}. Війна почнеться через {4} год.', 'We declared war on {0} [{1}] for {2} gold, claiming {3}. The war opens in {4} hours.'),
  ('We offered peace to {0} [{1}].', 'Ми запропонували мир {0} [{1}].', 'We offered peace to {0} [{1}].')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.32.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (20)
with t(k, uk, src) as (values
  ('e_diplo_at_war', 'Ви воюєте з ними: запропонуйте мир на сторінці війни', 'You are at war with them: offer peace on the war page'),
  ('e_diplo_banned', 'Гільдія, що зрадила союзників, не може вступити в союз до {0}', 'A guild that betrayed its allies cannot join an alliance until {0}'),
  ('e_war_ally', 'Не можна оголосити війну союзнику', 'You cannot declare war on an ally'),
  ('e_war_already', 'Ви вже воюєте з ними', 'You are already at war with them'),
  ('e_war_call_gone', 'Цей заклик до зброї вже неактуальний', 'That call to arms is over'),
  ('e_war_call_off', 'Скасувати можна лише війну, яка ще не почалася', 'Only a war that has not opened yet can be called off'),
  ('e_war_civil', 'Гільдії одного королівства не можуть воювати між собою', 'Guilds of one kingdom cannot go to war with each other'),
  ('e_war_claim_not_theirs', '{0} — не їхня земля', '{0} is not one of their lands'),
  ('e_war_claims', 'Війна має претензію на 1–{0} їхніх земель', 'A war claims 1 to {0} of their lands'),
  ('e_war_cost', 'Ця війна коштує {0} золота зі скарбниці гільдії', 'This war costs {0} gold from the guild treasury'),
  ('e_war_gone', 'Ця війна вже закінчилася', 'That war is over'),
  ('e_war_hours', 'Війна починається через {0}–{1} год після оголошення', 'A war opens {0} to {1} hours after it is declared'),
  ('e_war_join_blocked', 'Ви не можете воювати з {0}: те саме королівство, пакт або перемир’я', 'You cannot fight {0}: same kingdom, a pact or a truce'),
  ('e_war_landless', 'Гільдії без земель не можна оголосити війну', 'A guild that holds no land cannot be declared on'),
  ('e_war_needed', '{0} належить гільдії: потрібна відкрита війна з претензією на неї', '{0} belongs to a guild: you need an open war that claims it'),
  ('e_war_new_land', 'Вони захопили першу землю менш ніж {0} год тому', 'They took their first land less than {0} hours ago'),
  ('e_war_no_peace', 'Немає пропозиції миру, на яку можна відповісти', 'There is no peace offer to answer'),
  ('e_war_pact', 'У вас із ними пакт', 'You have a pact with them'),
  ('e_war_too_many', 'Ваша гільдія вже веде {0} війни', 'Your guild already leads {0} wars'),
  ('e_war_truce', 'У вас із ними перемир’я до {0}', 'You are in a truce with them until {0}')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.32.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
