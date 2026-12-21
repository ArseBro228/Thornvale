-- v0.33.6: living player kingdoms, stage 6c of the war and diplomacy design (Arsen, 2026-12-21). Re-runnable.
--
-- * Citizens: any hero may join a player kingdom, at the harbour of Hearthmoor or by changing sides, up to 15 per
--   crown land. From the isle only when the capital's land is not far above the hero's level.
-- * Vassals: before the crowning, independent guilds of the founders' alliance may pledge their banners; their lands
--   count toward the realm, and at the crowning they become vassals. Later an independent guild with land asks, and
--   the Monarch (the royal guild's leader) accepts. Members' heroes switch for free. A vassal leaves by declaring
--   independence; the royal guild cannot, it can only give up the crown.
-- * Crown lands: every land held by the kingdom's guilds. Its political side is the crown's while they hold it, and
--   the old side comes back when they lose it (crown_lands remembers it).
-- * Crown treasury: a 0-10% tax on the gold the kingdom's guilds collect from their settlements (the takings of guild
--   cities' shops included), and deposits. The Monarch grants gold to the kingdom's guilds. Upkeep is 500 gold a day
--   per crown land. From the third unpaid day the outermost land leaves the crown, one a day: its guild keeps it, but
--   it no longer counts. Each paid day brings one back.
-- * Fronts: 14 days after the crowning up to two bordering old kingdoms open a front. Lands held by guilds never flip,
--   so a full meter means tribute: to the crown treasury, or out of it. A crown that cannot pay loses its outermost land.
-- * War of the crown: the capital may be claimed and besieged only while the kingdom has 4 crown lands or fewer. That
--   battle comes 3 hours after the siege is declared, behind thicker walls, with 30 crown soldiers, and the heroes of
--   all vassal guilds in the land defend it. The capital can never be handed over by peace terms.
-- * The fall: when the capital is taken, or the royal guild is gone, or the Monarch gives up the crown. Heroes become
--   free citizens of Ashcross and choose a new side once for free; guilds become independent and keep their lands; the
--   conqueror takes the city, the crown treasury and 20 Glory. The old royal guild waits 30 days for another crown.
-- Player RPCs: kingdom_pledge, kingdom_unpledge, kingdom_vassal, kingdom_tax, kingdom_deposit, kingdom_grant,
--   kingdom_abdicate; kingdom_state now also shows the crown.
-- Also fixed: the "at most 2 player kingdoms" refusal shared its code with the one about crown soldiers, so in
--   Ukrainian it showed the wrong text.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('crown_citizens', 15, 'kingdoms: heroes a player kingdom takes per crown land'),
  ('crown_upkeep', 500, 'kingdoms: gold a day per crown land from the crown treasury'),
  ('crown_unpaid', 3, 'kingdoms: unpaid days before the outermost land leaves the crown'),
  ('crown_tax_max', 10, 'kingdoms: highest crown tax, percent'),
  ('crown_front_days', 14, 'kingdoms: days after the crowning before the old kingdoms open fronts'),
  ('crown_fronts', 2, 'kingdoms: most fronts the old kingdoms open on one player kingdom'),
  ('crown_tribute', 5000, 'kingdoms: gold won or lost when the meter of a front with a player kingdom is full'),
  ('crown_fall_lands', 4, 'kingdoms: the capital can be claimed and besieged only at this many crown lands or fewer'),
  ('crown_siege_min', 180, 'kingdoms: minutes from the siege of a capital to its battle'),
  ('crown_siege_wall_x', 6, 'kingdoms: the walls of a capital, times those of another land'),
  ('crown_glory', 20, 'kingdoms: Glory for taking a capital'),
  ('crown_wait_days', 30, 'kingdoms: days a guild whose kingdom ended waits before founding another'),
  ('crown_level_gap', 5, 'kingdoms: from the isle, levels the capital''s land may be above the hero')
on conflict (key) do nothing;

alter table public.sides drop constraint if exists sides_kind_check;
alter table public.sides add constraint sides_kind_check check (kind = any (array['kingdom', 'neutral', 'crown', 'fallen']));

-- What changes daily stays out of `sides`, which clients keep on the device.
create table if not exists public.crowns (
  side_id text primary key references public.sides(id) on delete cascade,
  royal uuid,
  treasury bigint not null default 0 check (treasury >= 0),
  tax int not null default 5,
  upkeep_at timestamptz not null default now() + interval '1 day',
  unpaid int not null default 0,
  fronts_at timestamptz not null,
  founded_at timestamptz not null default now(),
  fell_at timestamptz,
  fell_why text
);
alter table public.crowns enable row level security;

create table if not exists public.crown_lands (
  region text primary key references public.regions(id) on delete cascade,
  side_id text not null references public.sides(id) on delete cascade,
  old_side text,
  since timestamptz not null default now(),
  lapsed_at timestamptz
);
create index if not exists crown_lands_side on public.crown_lands (side_id);
alter table public.crown_lands enable row level security;

create table if not exists public.kingdom_pledges (
  guild_id uuid primary key references public.guilds(id) on delete cascade,
  founder uuid not null references public.guilds(id) on delete cascade,
  at timestamptz not null default now()
);
alter table public.kingdom_pledges enable row level security;

-- Heroes of a fallen kingdom: one free choice of a new side.
create table if not exists public.crown_exiles (
  character_id uuid primary key references public.characters(id) on delete cascade,
  at timestamptz not null default now()
);
alter table public.crown_exiles enable row level security;

-- Kingdoms crowned before this version.
insert into public.crowns (side_id, royal, fronts_at, founded_at)
select id, royal_guild, coalesce(founded_at, now()) + interval '14 days', coalesce(founded_at, now()) from public.sides where kind = 'crown'
on conflict (side_id) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------------------------
-- The zone of a side's capital: the old capitals by name, a player kingdom's by its settlement.
create or replace function public.side_capital_zone(p_side text) returns text
language plpgsql stable security definer set search_path = public as $$
declare s public.sides; out text;
begin
  select * into s from public.sides where id = p_side;
  if s.kind = 'crown' then
    select zone into out from public.settlements where id = s.capital_settlement;
  elsif s.kind in ('kingdom', 'neutral') then
    select id into out from public.zones where name = s.capital and city order by (settlement is not null), id limit 1;
  end if;
  return out;
end $$;

-- The player kingdom whose capital stands in this land, or null.
create or replace function public.crown_capital_side(p_region text) returns text
language plpgsql stable security definer set search_path = public as $$
begin
  return (select s.id from public.sides s join public.settlements x on x.id = s.capital_settlement
           where s.kind = 'crown' and x.region = p_region limit 1);
end $$;

-- Crown lands that count (lapsed ones do not).
create or replace function public.crown_size(p_side text) returns int
language plpgsql stable security definer set search_path = public as $$
begin
  return (select count(*)::int from public.crown_lands where side_id = p_side and lapsed_at is null);
end $$;

-- The crown land farthest from the capital by road (lands without a crown road first); never the capital.
create or replace function public.crown_outermost(p_side text) returns text
language plpgsql stable security definer set search_path = public as $$
declare cap text; out text;
begin
  select x.region into cap from public.sides s join public.settlements x on x.id = s.capital_settlement where s.id = p_side;
  with recursive walk(id, d) as (
    select cap, 0
    union
    select l.region, walk.d + 1
      from walk join public.region_roads rr on rr.kind = 'road' and (rr.a = walk.id or rr.b = walk.id)
      join public.crown_lands l on l.region = case when rr.a = walk.id then rr.b else rr.a end
                               and l.side_id = p_side and l.lapsed_at is null
     where walk.d < 40
  )
  select l.region into out from public.crown_lands l
    left join (select id, min(d) as d from walk group by id) w on w.id = l.region
   where l.side_id = p_side and l.lapsed_at is null and l.region is distinct from cap
   order by w.d desc nulls first, l.since desc, l.region limit 1;
  return out;
end $$;

-- The realm of a coming kingdom: the guild's lands and those of the allies pledged to it, joined by roads.
create or replace function public.realm_lands(p_guild uuid, p_region text) returns text[]
language plpgsql stable security definer set search_path = public as $$
declare out text[]; who text[];
begin
  select array_agg(x.g) into who from (
    select p_guild::text as g
    union all
    select p.guild_id::text from public.kingdom_pledges p join public.guilds v on v.id = p.guild_id
     where p.founder = p_guild and v.independent and public.guild_alliance(p.guild_id) = public.guild_alliance(p_guild)) x;
  with recursive held as (
    select id from public.regions where owner_kind = 'guild' and owner_ref = any (who)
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

-- Brings the crown lands up to date with what the kingdom's guilds hold.
create or replace function public.crown_sync(p_side text) returns boolean
language plpgsql security definer set search_path = public as $$
declare l record; changed boolean := false;
begin
  for l in select k.* from public.crown_lands k join public.regions r on r.id = k.region
            where k.side_id = p_side
              and not exists (select 1 from public.guilds g where r.owner_kind = 'guild' and g.id::text = r.owner_ref
                                                             and g.side = p_side and not g.independent) loop
    update public.regions set side = l.old_side where id = l.region and side = p_side;
    delete from public.crown_lands where region = l.region;
    changed := true;
  end loop;
  for l in select r.id, r.side from public.regions r join public.guilds g on r.owner_kind = 'guild' and g.id::text = r.owner_ref
            where g.side = p_side and not g.independent and not exists (select 1 from public.crown_lands k where k.region = r.id) loop
    insert into public.crown_lands (region, side_id, old_side) values (l.id, p_side, l.side);
    update public.regions set side = p_side where id = l.id;
    changed := true;
  end loop;
  if changed then perform public.war_refresh_lands(); end if;
  return changed;
end $$;

-- The outermost land leaves the crown. Its guild keeps it.
create or replace function public.crown_lapse(p_side text, p_why text) returns text
language plpgsql security definer set search_path = public as $$
declare rid text := public.crown_outermost(p_side); l public.crown_lands; nm text; holder text;
begin
  if rid is null then return null; end if;
  update public.crown_lands set lapsed_at = now() where region = rid returning * into l;
  update public.regions set side = l.old_side where id = rid and side = p_side returning name, owner_name into nm, holder;
  perform public.war_refresh_lands();
  perform public.system_chat(format('%s slips from the grasp of %s: %s. %s still holds the land.', nm,
    (select name from public.sides where id = p_side), p_why, coalesce(holder, '?')));
  return rid;
end $$;

-- May this hero become a citizen of a player kingdom?
create or replace function public.crown_join_check(s public.sides, c public.characters) returns void
language plpgsql stable security definer set search_path = public as $$
declare mx int; lvl int;
begin
  if s.kind = 'fallen' then
    raise exception 'The Kingdom of % has fallen', s.name using detail = public.err_ev('e_side_fallen', jsonb_build_array(s.name));
  end if;
  if s.kind is distinct from 'crown' then return; end if;
  mx := public.crown_size(s.id) * public.ct('crown_citizens')::int;
  if (select count(*) from public.characters where side = s.id) >= mx then
    raise exception '% has room for % heroes and is full. It takes more when it holds more lands', s.name, mx
      using detail = public.err_ev('e_crown_full', jsonb_build_array(s.name, mx));
  end if;
  if public.on_isle((select region from public.zones where id = c.location)) then
    select r.min_level into lvl from public.settlements x join public.regions r on r.id = x.region where x.id = s.capital_settlement;
    if lvl > c.level + public.ct('crown_level_gap') then
      raise exception 'The lands of % are too dangerous for a newcomer: come back at level %', s.name, lvl - public.ct('crown_level_gap')::int
        using detail = public.err_ev('e_crown_too_wild', jsonb_build_array(s.name, lvl - public.ct('crown_level_gap')::int));
    end if;
  end if;
end $$;

-- A guild enters the kingdom, its heroes with it.
create or replace function public.crown_vassal_join(p_guild uuid, p_side text) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.guilds set side = p_side, independent = false, side_changed_at = now(), free_independence_until = null where id = p_guild;
  update public.characters set side = p_side, side_since = now()
   where id in (select character_id from public.guild_members where guild_id = p_guild) and side is distinct from p_side;
  delete from public.kingdom_pledges where guild_id = p_guild;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Crowning, fall and the daily life of a kingdom
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.kingdom_crown(f public.kingdom_foundings) returns text
language plpgsql security definer set search_path = public as $$
declare g public.guilds; e public.kingdom_edicts; cap public.settlements; sid text := 'crown_' || f.id; towns text; v record;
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
  insert into public.crowns (side_id, royal, fronts_at)
  values (sid, g.id, now() + make_interval(days => public.ct('crown_front_days')::int))
  on conflict (side_id) do nothing;
  update public.kingdom_foundings set status = 'crowned', ended_at = now(), side_id = sid where id = f.id;
  perform public.crown_vassal_join(g.id, sid);
  for v in select p.guild_id, x.name, x.tag from public.kingdom_pledges p join public.guilds x on x.id = p.guild_id
            where p.founder = g.id and x.independent and public.guild_alliance(p.guild_id) = public.guild_alliance(g.id) loop
    perform public.crown_vassal_join(v.guild_id, sid);
    perform public.guild_note(v.guild_id, format('We are now vassals of %s, and every hero of the guild is its citizen.', f.name));
    perform public.guild_note(g.id, format('%s [%s] is now a vassal of our crown.', v.name, v.tag));
  end loop;
  delete from public.kingdom_pledges where founder = g.id;
  if cap.zone is not null then   -- the Royal Court of the capital
    insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
    select 'c' || cap.id || '_court', cap.zone, 'Royal Court', 'court', sid, 'town', 50, 40,
           coalesce((select blurb from public.city_spots where kind = 'court' and npc = 'kaldmark' limit 1), ''), 5
    on conflict (id) do update set npc = excluded.npc;
  end if;
  perform public.crown_sync(sid);
  perform public.guild_note(g.id, format('The Kingdom of %s is crowned! %s is its capital, and every hero of the guild is now its citizen.', f.name, cap.name));
  perform public.system_chat(format('Long live the Kingdom of %s! %s [%s] is crowned, with %s as its capital.', f.name, g.name, g.tag, cap.name));
  return sid;
end $$;

-- The end of a kingdom. p_to takes the crown treasury: the conqueror, or the royal guild that gave the crown up.
create or replace function public.kingdom_fall(p_side text, p_why text, p_to uuid, p_conquered boolean default false) returns void
language plpgsql security definer set search_path = public as $$
declare s public.sides; k public.crowns; spot text;
begin
  select * into s from public.sides where id = p_side and kind = 'crown' for update;
  if s.id is null then return; end if;
  select * into k from public.crowns where side_id = s.id for update;
  update public.regions r set side = l.old_side from public.crown_lands l where l.region = r.id and l.side_id = s.id and r.side = s.id;
  delete from public.crown_lands where side_id = s.id;
  update public.regions set side = null where side = s.id;
  delete from public.war_fronts where a = s.id or b = s.id;
  for spot in select id from public.city_spots where kind = 'court' and npc = s.id loop
    update public.characters set city_spot = null where city_spot = spot;
    update public.characters set walk_to = null where walk_to = spot;
    delete from public.city_spots where id = spot;
  end loop;
  insert into public.crown_exiles (character_id) select id from public.characters where side = s.id on conflict do nothing;
  update public.guilds set independent = true, side = 'ashcross', side_changed_at = null where side = s.id;
  update public.characters set side = 'ashcross', side_since = null where side = s.id;
  if p_to is not null and k.treasury > 0 then update public.guilds set treasury = treasury + k.treasury where id = p_to; end if;
  delete from public.kingdom_pledges where founder = k.royal;
  update public.crowns set treasury = 0, fell_at = now(), fell_why = p_why where side_id = s.id;
  update public.sides set kind = 'fallen', royal_guild = null, capital_settlement = null where id = s.id;
  perform public.war_refresh_lands();
  if k.royal is not null and exists (select 1 from public.guilds where id = k.royal) then
    perform public.guild_note(k.royal, format('The Kingdom of %s is no more: %s. Our lands stay ours, and no crown binds us.', s.name, p_why));
  end if;
  if p_conquered and p_to is not null then
    perform public.guild_note(p_to, format('We took the capital of %s, and %s gold of its crown treasury.', s.name, k.treasury));
    perform public.glory_add(p_to, public.ct('crown_glory'), (select id from public.guilds where id = k.royal));
  end if;
  perform public.system_chat(format('The Kingdom of %s has fallen: %s. Its heroes may choose a new side once for free.', s.name, p_why));
end $$;

-- One day of upkeep.
create or replace function public.crown_upkeep(p_side text) returns void
language plpgsql security definer set search_path = public as $$
declare k public.crowns; cost bigint; back text; nm text;
begin
  select * into k from public.crowns where side_id = p_side for update;
  if k.side_id is null or k.upkeep_at > now() then return; end if;
  cost := public.crown_size(p_side) * public.ct('crown_upkeep')::bigint;
  if k.treasury >= cost then
    update public.crowns set treasury = treasury - cost, unpaid = 0 where side_id = p_side;
    select region into back from public.crown_lands where side_id = p_side and lapsed_at is not null order by lapsed_at desc, region limit 1;
    if back is not null then
      update public.crown_lands set lapsed_at = null where region = back;
      update public.regions set side = p_side where id = back returning name into nm;
      perform public.war_refresh_lands();
      perform public.system_chat(format('%s returns to the crown of %s.', nm, (select name from public.sides where id = p_side)));
    end if;
  else
    update public.crowns set unpaid = unpaid + 1 where side_id = p_side returning * into k;
    perform public.guild_note(k.royal, format('The crown treasury cannot pay the upkeep of %s gold. Unpaid days: %s.', cost, k.unpaid));
    if k.unpaid >= public.ct('crown_unpaid') then perform public.crown_lapse(p_side, 'its crown could not pay the upkeep'); end if;
  end if;
  update public.crowns set upkeep_at = greatest(upkeep_at + interval '1 day', now() + interval '1 hour') where side_id = p_side;
end $$;

-- The old kingdoms open fronts on their borders with a player kingdom, and close them when the border is gone.
create or replace function public.crown_fronts(p_side text) returns void
language plpgsql security definer set search_path = public as $$
declare o record; n int; changed boolean := false; s public.sides;
begin
  if (select fronts_at from public.crowns where side_id = p_side) > now() then return; end if;
  select * into s from public.sides where id = p_side;
  delete from public.war_fronts f where f.a = p_side and not exists (
    select 1 from public.crown_lands l join public.region_roads rr on rr.kind = 'road' and l.region in (rr.a, rr.b)
      join public.regions y on y.id = case when rr.a = l.region then rr.b else rr.a end
     where l.side_id = p_side and l.lapsed_at is null and y.side = f.b);
  changed := found;
  select count(*) into n from public.war_fronts where a = p_side;
  for o in select x.id, x.name, count(*) as roads
             from public.crown_lands l join public.region_roads rr on rr.kind = 'road' and l.region in (rr.a, rr.b)
             join public.regions y on y.id = case when rr.a = l.region then rr.b else rr.a end
             join public.sides x on x.id = y.side and x.kind = 'kingdom'
            where l.side_id = p_side and l.lapsed_at is null and not exists (select 1 from public.war_fronts f where f.a = p_side and f.b = x.id)
            group by x.id, x.name order by count(*) desc, x.id loop
    exit when n >= public.ct('crown_fronts');
    insert into public.war_fronts (id, a, b, name, why, sort)
    values (p_side || '__' || o.id, p_side, o.id, format('%s against %s', s.name, o.name),
            'An old crown does not suffer a new one on its border.', 100 + n);
    n := n + 1;
    changed := true;
    perform public.system_chat(format('%s does not suffer a new crown on its border: a front opens between %s and %s.', o.name, s.name, o.name));
  end loop;
  if changed then perform public.war_refresh_lands(); end if;
end $$;

-- A full meter on a front with a player kingdom: tribute, because lands held by guilds never flip.
create or replace function public.crown_front_full(f public.war_fronts, p_won boolean) returns void
language plpgsql security definer set search_path = public as $$
declare gold bigint := public.ct('crown_tribute')::bigint; paid bigint; a text := public.war_side_name(f.a); b text := public.war_side_name(f.b);
begin
  update public.war_fronts set meter = 0, pending = 0, flipped_at = now() where id = f.id;
  if p_won then
    update public.crowns set treasury = treasury + gold where side_id = f.a;
    perform public.system_chat(format('War news: %s has beaten %s on their border and takes %s gold in tribute.', a, b, gold));
  else
    select least(treasury, gold) into paid from public.crowns where side_id = f.a for update;
    paid := coalesce(paid, 0);
    update public.crowns set treasury = treasury - paid where side_id = f.a;
    perform public.system_chat(format('War news: %s has beaten %s on their border and takes %s gold in tribute.', b, a, paid));
    if paid < gold then perform public.crown_lapse(f.a, 'its crown could not pay the tribute'); end if;
  end if;
end $$;

-- Checks every kingdom once a minute: does it still stand, what does it hold, is upkeep due?
create or replace function public.crown_settle() returns void
language plpgsql security definer set search_path = public as $$
declare s public.sides; cap public.settlements; o uuid;
begin
  for s in select * from public.sides where kind = 'crown' order by sort for update skip locked loop
    select * into cap from public.settlements where id = s.capital_settlement;
    if s.royal_guild is null then
      perform public.kingdom_fall(s.id, 'its royal guild is gone', null);
      continue;
    elsif cap.id is null then
      perform public.kingdom_fall(s.id, 'its capital is gone', s.royal_guild);
      continue;
    end if;
    select g.id into o from public.regions r join public.guilds g on g.id::text = r.owner_ref where r.id = cap.region and r.owner_kind = 'guild';
    if o is distinct from s.royal_guild then
      perform public.kingdom_fall(s.id, 'its capital was taken', o, o is not null);
      continue;
    end if;
    perform public.crown_sync(s.id);
    perform public.crown_upkeep(s.id);
    perform public.crown_fronts(s.id);
  end loop;
end $$;

create or replace function public.kingdom_settle() returns void
language plpgsql security definer set search_path = public as $$
declare f public.kingdom_foundings; realm text[];
begin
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
  begin   -- a broken kingdom must not stop the wars this runs with
    perform public.crown_settle();
  exception when others then raise warning 'crown_settle: %', sqlerrm;
  end;
end $$;

select pg_temp.patch('public.war_tick()'::regprocedure,
  $a$    if abs(m) >= 100 then
      win :=$a$,
  $b$    if abs(m) >= 100 and left(f.a, 6) = 'crown_' then   /* v0244 tribute */
      perform public.crown_front_full(f, m > 0);
      continue;
    end if;
    if abs(m) >= 100 then
      win :=$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Citizens
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.choose_side(text)'::regprocedure,
  $a$  if s.kind = 'crown' then   /* v0243 */
    raise exception 'Heroes join a player kingdom through its royal guild' using detail = public.err_ev('e_side_crown', '[]'::jsonb);
  end if;$a$,
  $b$  perform public.crown_join_check(s, c);   /* v0244 citizens */$b$);
select pg_temp.patch('public.choose_side(text)'::regprocedure,
  $a$where z.name = s.capital and z.city and characters.id = c.id;$a$,
  $b$where z.id = public.side_capital_zone(s.id) and characters.id = c.id;$b$);
select pg_temp.patch('public.change_side(text)'::regprocedure,
  $a$  if s.kind = 'crown' then   /* v0243 */
    raise exception 'Heroes join a player kingdom through its royal guild' using detail = public.err_ev('e_side_crown', '[]'::jsonb);
  end if;
$a$,
  $b$  if s.kind = 'crown' or s.kind = 'fallen' then perform public.crown_join_check(s, c); end if;   /* v0244 citizens */
$b$);
select pg_temp.patch('public.change_side(text)'::regprocedure,
  $a$  cost := public.side_change_cost(c.level);$a$,
  $b$  cost := case when exists (select 1 from public.crown_exiles where character_id = c.id) then 0 else public.side_change_cost(c.level) end;   /* v0244 */$b$);
select pg_temp.patch('public.change_side(text)'::regprocedure,
  $a$  perform public.side_set(c, s.id);$a$,
  $b$  delete from public.crown_exiles where character_id = c.id;   /* v0244 */
  perform public.side_set(c, s.id);$b$);

-- The royal guild cannot walk out of its own kingdom.
select pg_temp.patch('public.guild_declare_independence()'::regprocedure,
  $a$  cost := case when g.free_independence_until$a$,
  $b$  if exists (select 1 from public.sides where royal_guild = g.id) then   /* v0244 */
    raise exception 'The royal guild cannot break away from its own crown. The Monarch can only give the crown up' using detail = public.err_ev('e_crown_royal_leave', '[]'::jsonb);
  end if;
  cost := case when g.free_independence_until$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Vassals
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.kingdom_pledge_check(g public.guilds, t public.guilds) returns void
language plpgsql stable security definer set search_path = public as $$
declare sid text;
begin
  if t.id is null or t.id = g.id then raise exception 'That guild does not exist' using detail = public.err_ev('e_diplo_no_guild', '[]'::jsonb); end if;
  if not g.independent then
    raise exception 'Only an independent guild can pledge itself to a crown' using detail = public.err_ev('e_pledge_independent', '[]'::jsonb);
  end if;
  if exists (select 1 from public.kingdom_foundings where guild_id = g.id and status = 'coronation') then
    raise exception 'Your guild''s coronation is already under way' using detail = public.err_ev('e_crown_busy', '[]'::jsonb);
  end if;
  select id into sid from public.sides where royal_guild = t.id and kind = 'crown';
  if sid is null then
    if not t.independent or not public.guild_upgrade_on(t.id, 'royal_charter') then
      raise exception '% has no crown and no Royal charter', t.name using detail = public.err_ev('e_pledge_no_crown', jsonb_build_array(t.name));
    end if;
    if public.guild_alliance(g.id) is null or public.guild_alliance(g.id) is distinct from public.guild_alliance(t.id) then
      raise exception 'Before a crowning only allies of the founders can pledge themselves' using detail = public.err_ev('e_pledge_ally', '[]'::jsonb);
    end if;
  else
    if not exists (select 1 from public.regions where owner_kind = 'guild' and owner_ref = g.id::text) then
      raise exception 'A vassal brings at least one land of its own' using detail = public.err_ev('e_pledge_land', '[]'::jsonb);
    end if;
    if exists (select 1 from public.guilds x where x.side = sid and not x.independent and public.guild_relation(g.id, x.id) = 'war') then
      raise exception 'Your guild is at war with a guild of that kingdom' using detail = public.err_ev('e_pledge_war', '[]'::jsonb);
    end if;
  end if;
end $$;

create or replace function public.kingdom_pledge(p_guild uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('leader'); g public.guilds; t public.guilds;
begin
  select * into g from public.guilds where id = m.guild_id for update;
  select * into t from public.guilds where id = p_guild;
  perform public.kingdom_pledge_check(g, t);
  insert into public.kingdom_pledges (guild_id, founder) values (g.id, t.id)
  on conflict (guild_id) do update set founder = excluded.founder, at = now();
  perform public.guild_note(g.id, format('We pledged our banners to the crown of %s [%s].', t.name, t.tag));
  perform public.guild_note(t.id, format('%s [%s] pledged its banners to our crown.', g.name, g.tag));
  return public.kingdom_state();
end $$;

create or replace function public.kingdom_unpledge() returns jsonb
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('leader'); t uuid;
begin
  delete from public.kingdom_pledges where guild_id = m.guild_id returning founder into t;
  if t is not null then
    perform public.guild_note(t, format('%s took back its pledge to our crown.', (select name from public.guilds where id = m.guild_id)));
  end if;
  return public.kingdom_state();
end $$;

-- The hero's kingdom when the hero is its Monarch.
create or replace function public.crown_monarch() returns text
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('leader'); sid text;
begin
  select id into sid from public.sides where royal_guild = m.guild_id and kind = 'crown';
  if sid is null then raise exception 'Only a Monarch can do that' using detail = public.err_ev('e_crown_monarch', '[]'::jsonb); end if;
  return sid;
end $$;

create or replace function public.kingdom_vassal(p_guild uuid, p_accept boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('leader'); g public.guilds; t public.guilds; sid text;
begin
  select * into t from public.guilds where id = m.guild_id;
  select x.* into g from public.kingdom_pledges p join public.guilds x on x.id = p.guild_id where p.guild_id = p_guild and p.founder = t.id;
  if g.id is null then raise exception 'That guild has not pledged itself to you' using detail = public.err_ev('e_pledge_none', '[]'::jsonb); end if;
  if not coalesce(p_accept, false) then
    delete from public.kingdom_pledges where guild_id = g.id;
    perform public.guild_note(g.id, format('%s [%s] turned our pledge down.', t.name, t.tag));
    return public.kingdom_state();
  end if;
  sid := public.crown_monarch();
  perform public.kingdom_pledge_check(g, t);
  perform public.crown_vassal_join(g.id, sid);
  perform public.crown_sync(sid);
  perform public.guild_note(g.id, format('We are now vassals of %s, and every hero of the guild is its citizen.', (select name from public.sides where id = sid)));
  perform public.guild_note(t.id, format('%s [%s] is now a vassal of our crown.', g.name, g.tag));
  perform public.system_chat(format('%s [%s] swore its banners to %s.', g.name, g.tag, (select name from public.sides where id = sid)));
  return public.kingdom_state();
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- The crown treasury
-- ---------------------------------------------------------------------------------------------------------------
-- Takes the crown's share of gold a guild collects; returns the share.
create or replace function public.crown_tax(p_guild uuid, p_gold bigint) returns bigint
language plpgsql security definer set search_path = public as $$
declare t bigint;
begin
  if coalesce(p_gold, 0) <= 0 then return 0; end if;
  select floor(p_gold * k.tax / 100.0)::bigint into t
    from public.guilds g join public.sides s on s.id = g.side and s.kind = 'crown' join public.crowns k on k.side_id = s.id
   where g.id = p_guild and not g.independent;
  if coalesce(t, 0) <= 0 then return 0; end if;
  update public.crowns k set treasury = k.treasury + t from public.guilds g where g.id = p_guild and k.side_id = g.side;
  return t;
end $$;
select pg_temp.patch('public.settlement_collect(bigint)'::regprocedure, 'goods int := 0; gov uuid;', 'goods int := 0; gov uuid; crown bigint := 0;');
select pg_temp.patch('public.settlement_collect(bigint)'::regprocedure,
  $a$  if amt - share > 0 then update public.guilds set treasury = treasury + (amt - share) where id = s.guild_id; end if;$a$,
  $b$  crown := public.crown_tax(s.guild_id, amt - share);   /* v0244 crown tax */
  if amt - share - crown > 0 then update public.guilds set treasury = treasury + (amt - share - crown) where id = s.guild_id; end if;$b$);

create or replace function public.kingdom_tax(p_pct int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare sid text := public.crown_monarch();
begin
  if p_pct is null or p_pct < 0 or p_pct > public.ct('crown_tax_max') then
    raise exception 'The crown tax is 0 to % percent', public.ct('crown_tax_max')::int
      using detail = public.err_ev('e_crown_tax', jsonb_build_array(public.ct('crown_tax_max')::int));
  end if;
  update public.crowns set tax = p_pct where side_id = sid and tax <> p_pct;
  if found then
    perform public.guild_note(id, format('The Monarch set the crown tax to %s%%.', p_pct)) from public.guilds where side = sid and not independent;
  end if;
  return public.kingdom_state();
end $$;

-- Gold for the crown: from the hero's purse, or from the treasury of the hero's guild (its leader).
create or replace function public.kingdom_deposit(p_gold bigint, p_guild boolean default false) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); m public.guild_members; sid text;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if p_gold is null or p_gold < 1 then raise exception 'Give at least 1 gold' using detail = public.err_ev('e_crown_give', '[]'::jsonb); end if;
  if coalesce(p_guild, false) then
    m := public.guild_require('leader');
    select s.id into sid from public.guilds g join public.sides s on s.id = g.side and s.kind = 'crown' where g.id = m.guild_id and not g.independent;
  else
    select id into sid from public.sides where id = c.side and kind = 'crown';
  end if;
  if sid is null then raise exception 'You serve no player kingdom' using detail = public.err_ev('e_crown_not_citizen', '[]'::jsonb); end if;
  if coalesce(p_guild, false) then
    update public.guilds set treasury = treasury - p_gold where id = m.guild_id and treasury >= p_gold;
    if not found then raise exception 'The guild treasury does not hold that much' using detail = public.err_ev('e_crown_guild_gold', '[]'::jsonb); end if;
    perform public.guild_note(m.guild_id, format('%s gave %s gold from our treasury to the crown.', c.name, p_gold));
  else
    update public.characters set gold = gold - p_gold::int where id = c.id and gold >= p_gold;
    if not found then raise exception 'You do not have that much gold' using detail = public.err_ev('e_crown_purse', '[]'::jsonb); end if;
    perform public.write_log(c.id, 'info', format('You gave %s gold to the crown treasury.', p_gold));
  end if;
  update public.crowns set treasury = treasury + p_gold where side_id = sid;
  return public.kingdom_state();
end $$;

-- The Monarch grants gold to a guild of the kingdom.
create or replace function public.kingdom_grant(p_guild uuid, p_gold bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare sid text := public.crown_monarch(); g public.guilds;
begin
  if p_gold is null or p_gold < 1 then raise exception 'Give at least 1 gold' using detail = public.err_ev('e_crown_give', '[]'::jsonb); end if;
  select * into g from public.guilds where id = p_guild and side = sid and not independent for update;
  if g.id is null then raise exception 'That guild does not serve your crown' using detail = public.err_ev('e_crown_not_vassal', '[]'::jsonb); end if;
  update public.crowns set treasury = treasury - p_gold where side_id = sid and treasury >= p_gold;
  if not found then raise exception 'The crown treasury does not hold that much' using detail = public.err_ev('e_crown_treasury', '[]'::jsonb); end if;
  update public.guilds set treasury = treasury + p_gold where id = g.id;
  perform public.guild_note(x.id, format('The Monarch granted %s gold from the crown treasury to %s [%s].', p_gold, g.name, g.tag))
     from public.guilds x where x.side = sid and not x.independent;
  return public.kingdom_state();
end $$;

create or replace function public.kingdom_abdicate() returns jsonb
language plpgsql security definer set search_path = public as $$
declare sid text := public.crown_monarch(); s public.sides;
begin
  select * into s from public.sides where id = sid;
  if exists (select 1 from public.sieges x join public.settlements t on t.region = x.region where t.id = s.capital_settlement and x.status = 'pending') then
    raise exception 'The crown cannot be given up while the capital is besieged' using detail = public.err_ev('e_crown_besieged', '[]'::jsonb);
  end if;
  perform public.kingdom_fall(sid, 'its Monarch gave up the crown', s.royal_guild);
  return public.kingdom_state();
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- The War of the crown
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.crown_capital_check(p_region text) returns void
language plpgsql stable security definer set search_path = public as $$
declare cs text := public.crown_capital_side(p_region); n int;
begin
  if cs is null then return; end if;
  n := public.crown_size(cs);
  if n > public.ct('crown_fall_lands') then
    raise exception '% is the capital of a kingdom with % crown lands. It can be claimed only when % or fewer are left',
      (select name from public.regions where id = p_region), n, public.ct('crown_fall_lands')::int
      using detail = public.err_ev('e_crown_capital', jsonb_build_array((select name from public.regions where id = p_region), n, public.ct('crown_fall_lands')::int));
  end if;
end $$;

select pg_temp.patch('public.war_declare(uuid,text[],integer,boolean)'::regprocedure,
  $a$    total := total + public.ct('war_claim_tier') * public.war_tier(r.min_level);$a$,
  $b$    perform public.crown_capital_check(r.id);   /* v0244 */
    total := total + public.ct('war_claim_tier') * public.war_tier(r.min_level);$b$);

select pg_temp.patch('public.siege_declare(text)'::regprocedure,
  $a$  last_end timestamptz; hp bigint;$a$,
  $b$  last_end timestamptz; hp bigint; crown text; win interval := public.siege_window();   /* v0244 */$b$);
select pg_temp.patch('public.siege_declare(text)'::regprocedure,
  $a$  if (select count(*) from public.guild_members where guild_id = g.id) < public.siege_min_members() then$a$,
  $b$  crown := public.crown_capital_side(r.id);   /* v0244 the War of the crown */
  if crown is not null then
    perform public.crown_capital_check(r.id);
    win := make_interval(mins => public.ct('crown_siege_min')::int);
  end if;
  if (select count(*) from public.guild_members where guild_id = g.id) < public.siege_min_members() then$b$);
select pg_temp.patch('public.siege_declare(text)'::regprocedure,
  'public.siege_quiet(now() + public.siege_window())', 'public.siege_quiet(now() + win)');
select pg_temp.patch('public.siege_declare(text)'::regprocedure,
  'now() + public.siege_warning() + public.siege_window(), hp, hp)', 'now() + public.siege_warning() + win, hp, hp)');
select pg_temp.patch('public.siege_declare(text)'::regprocedure,
  $a$ * public.ct('siege_wall_x')))::bigint;$a$,
  $b$ * public.ct('siege_wall_x') * case when crown is null then 1 else public.ct('crown_siege_wall_x') end))::bigint;$b$);
select pg_temp.patch('public.siege_declare(text)'::regprocedure,
  $a$  returning id into sid;$a$,
  $b$  returning id into sid;
  if crown is not null then   /* v0244 */
    update public.sieges set crown_soldiers = public.ct('crown_soldiers_max')::int where id = sid;
    perform public.system_chat(format('The War of the crown! The capital of %s is under siege.', (select name from public.sides where id = crown)));
  end if;$b$);
select pg_temp.patch('public.siege_declare(text)'::regprocedure,
  $a$public.ct('siege_notice_min')::int$a$, $b$(extract(epoch from win) / 60)::int$b$);
select pg_temp.patch('public.siege_declare(text)'::regprocedure,
  $a$The battle begins in 30 minutes.',
    g.name, g.tag, r.name, coalesce(r.owner_name, 'no one')));$a$,
  $b$The battle begins in %s minutes.',
    g.name, g.tag, r.name, coalesce(r.owner_name, 'no one'), (extract(epoch from win) / 60)::int));$b$);

-- Heroes of the vassal guilds in the land defend their capital, unless their guild is in another alliance.
create or replace function public.siege_side_heroes(p_region text, p_guild uuid) returns uuid[]
language plpgsql stable security definer set search_path = public as $$
declare aid bigint := public.guild_alliance(p_guild); out uuid[] := public.siege_callable(p_region, p_guild); g uuid; crown text;
begin
  if aid is not null then
    for g in select guild_id from public.alliance_members where alliance_id = aid and guild_id <> p_guild order by joined_at loop
      out := out || public.siege_callable(p_region, g);
    end loop;
  end if;
  crown := public.crown_capital_side(p_region);   /* v0244 */
  if crown is not null and exists (select 1 from public.sides where id = crown and royal_guild = p_guild) then
    for g in select id from public.guilds where side = crown and not independent and id <> p_guild and public.guild_alliance(id) is null order by id loop
      out := out || public.siege_callable(p_region, g);
    end loop;
  end if;
  return out;
end $$;

-- The capital never changes hands by terms.
select pg_temp.patch('public.war_terms(public.guild_wars,jsonb)'::regprocedure,
  $a$        using detail = public.err_ev('e_war_terms_land', '[]'::jsonb);
    end if;
$a$,
  $b$        using detail = public.err_ev('e_war_terms_land', '[]'::jsonb);
    end if;
    if public.crown_capital_side(land) is not null then   /* v0244 */
      raise exception 'A capital cannot be handed over by terms, only taken in a battle' using detail = public.err_ev('e_crown_terms', '[]'::jsonb);
    end if;
$b$);
select pg_temp.patch('public.war_enforce(bigint,text)'::regprocedure,
  $a$    if not (p_land = any (w.claims))$a$,
  $b$    if public.crown_capital_side(p_land) is not null then   /* v0244 */
      raise exception 'A capital cannot be handed over by terms, only taken in a battle' using detail = public.err_ev('e_crown_terms', '[]'::jsonb);
    end if;
    if not (p_land = any (w.claims))$b$);
select pg_temp.patch('public.war_pay(public.guild_wars,text,bigint,text)'::regprocedure,
  $a$  if p_land is not null and exists$a$,
  $b$  if p_land is not null and public.crown_capital_side(p_land) is null /* v0244 */ and exists$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- The capital serves its citizens like the old ones
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.war_board()'::regprocedure,
  $a$  select z.id into cap from public.sides s join public.zones z on z.name = s.capital and z.city where s.id = c.side;$a$,
  $b$  cap := public.side_capital_zone(c.side);   /* v0244 */$b$);
select pg_temp.patch('public.war_take(text,text)'::regprocedure,
  $a$  select z.id into cap from public.sides s join public.zones z on z.name = s.capital and z.city where s.id = c.side;$a$,
  $b$  cap := public.side_capital_zone(c.side);   /* v0244 */$b$);
select pg_temp.patch('public.guild_hall_here(public.characters)'::regprocedure,
  $a$  if not exists (select 1 from public.sides x where lower(replace(x.capital, ' ', '_')) = sp.city) then return null; end if;$a$,
  $b$  if not exists (select 1 from public.sides x where lower(replace(x.capital, ' ', '_')) = sp.city)
     and not exists (select 1 from public.sides x where x.kind = 'crown' and public.side_capital_zone(x.id) = sp.city) then   /* v0244 */
    return null;
  end if;$b$);
select pg_temp.patch('public.guild_hall_state()'::regprocedure,
  $a$(select jsonb_agg(capital order by sort) from public.sides)$a$,
  $b$(select jsonb_agg(capital order by sort) from public.sides where kind <> 'fallen')$b$);
select pg_temp.patch('public.pvp_ranked_at(text)'::regprocedure,
  $a$on s.capital = z.name where$a$, $b$on s.capital = z.name and s.kind <> 'fallen' where$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- The panel
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.crown_wait_until(p_guild uuid) returns timestamptz
language plpgsql stable security definer set search_path = public as $$
declare t timestamptz;
begin
  select max(fell_at) + make_interval(days => public.ct('crown_wait_days')::int) into t from public.crowns where royal = p_guild and fell_at is not null;
  return case when t > now() then t end;
end $$;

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
    'wait_until', public.crown_wait_until(g.id),
    'royal', exists (select 1 from public.sides where royal_guild = g.id),
    'busy', exists (select 1 from public.kingdom_foundings where guild_id = g.id and status = 'coronation'));
end $$;

select pg_temp.patch('public.kingdom_proclaim(text,bigint,text)'::regprocedure, $a$'e_crown_max'$a$, $b$'e_crown_kingdoms_max'$b$);
select pg_temp.patch('public.kingdom_proclaim(text,bigint,text)'::regprocedure,
  $a$  if not (r ->> 'independent')::boolean then$a$,
  $b$  if r ->> 'wait_until' is not null then   /* v0244 */
    raise exception 'A guild whose kingdom ended waits % days before founding another', public.ct('crown_wait_days')::int
      using detail = public.err_ev('e_crown_wait', jsonb_build_array(public.ct('crown_wait_days')::int));
  end if;
  if not (r ->> 'independent')::boolean then$b$);

-- A player kingdom as its citizens see it.
create or replace function public.crown_json(p_side text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare s public.sides; k public.crowns; n int := public.crown_size(p_side);
begin
  select * into s from public.sides where id = p_side and kind = 'crown';
  if s.id is null then return null; end if;
  select * into k from public.crowns where side_id = s.id;
  return jsonb_build_object(
    'id', s.id, 'name', s.name, 'capital', s.capital, 'royal', s.royal_guild, 'founded_at', s.founded_at,
    'monarch', (select c.name from public.guild_members m join public.characters c on c.id = m.character_id
                 where m.guild_id = s.royal_guild and m.rank = 'leader' limit 1),
    'treasury', k.treasury, 'tax', k.tax, 'tax_max', public.ct('crown_tax_max')::int,
    'upkeep', n * public.ct('crown_upkeep')::int, 'upkeep_at', k.upkeep_at, 'unpaid', k.unpaid, 'unpaid_max', public.ct('crown_unpaid')::int,
    'fronts_at', k.fronts_at, 'size', n, 'fall_lands', public.ct('crown_fall_lands')::int,
    'citizens', (select count(*) from public.characters where side = s.id), 'citizens_max', n * public.ct('crown_citizens')::int,
    'lands', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'name', r.name, 'holder', r.owner_name, 'lapsed', l.lapsed_at is not null)
                                        order by l.lapsed_at is not null, r.min_level, r.name), '[]'::jsonb)
                from public.crown_lands l join public.regions r on r.id = l.region where l.side_id = s.id),
    'guilds', (select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name, 'tag', g.tag, 'royal', g.id = s.royal_guild,
                 'leader', (select c.name from public.guild_members m join public.characters c on c.id = m.character_id where m.guild_id = g.id and m.rank = 'leader' limit 1),
                 'members', (select count(*) from public.guild_members m where m.guild_id = g.id),
                 'lands', (select count(*) from public.regions r where r.owner_kind = 'guild' and r.owner_ref = g.id::text))
                 order by g.id = s.royal_guild desc, g.name), '[]'::jsonb)
                from public.guilds g where g.side = s.id and not g.independent));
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
    'crown', public.crown_json(c.side),
    'exile', exists (select 1 from public.crown_exiles where character_id = c.id),
    'pledge', (select jsonb_build_object('id', x.id, 'name', x.name, 'tag', x.tag,
                        'kingdom', (select s.name from public.sides s where s.royal_guild = x.id and s.kind = 'crown'))
                 from public.kingdom_pledges p join public.guilds x on x.id = p.founder where p.guild_id = g.id),
    'pledges', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'tag', x.tag,
                          'members', (select count(*) from public.guild_members y where y.guild_id = x.id),
                          'lands', (select count(*) from public.regions r where r.owner_kind = 'guild' and r.owner_ref = x.id::text)) order by p.at), '[]'::jsonb)
                  from public.kingdom_pledges p join public.guilds x on x.id = p.guild_id where p.founder = g.id),
    -- Crowns an independent guild may pledge itself to: chartered allies, and kingdoms already crowned.
    'pledge_to', case when g.independent and m.rank = 'leader' then (
        select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'tag', x.tag, 'kingdom', x.kingdom) order by x.name), '[]'::jsonb)
          from (select t.id, t.name, t.tag, null::text as kingdom from public.alliance_members a join public.guilds t on t.id = a.guild_id
                 where a.alliance_id = public.guild_alliance(g.id) and t.id <> g.id and t.independent and public.guild_upgrade_on(t.id, 'royal_charter')
                union all
                select t.id, t.name, t.tag, s.name from public.sides s join public.guilds t on t.id = s.royal_guild where s.kind = 'crown') x)
      else '[]'::jsonb end,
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
                    'guild', x.id, 'guild_name', x.name, 'tag', x.tag, 'advantage', s.advantage, 'drawback', s.drawback,
                    'size', public.crown_size(s.id), 'citizens', (select count(*) from public.characters y where y.side = s.id),
                    'citizens_max', public.crown_size(s.id) * public.ct('crown_citizens')::int,
                    'level', (select r.min_level from public.settlements t join public.regions r on r.id = t.region where t.id = s.capital_settlement))
                    order by s.founded_at), '[]'::jsonb)
                   from public.sides s left join public.guilds x on x.id = s.royal_guild where s.kind = 'crown'));
end $$;

revoke all on function public.side_capital_zone(text), public.crown_capital_side(text), public.crown_size(text), public.crown_outermost(text),
  public.crown_sync(text), public.crown_lapse(text, text), public.crown_join_check(public.sides, public.characters),
  public.crown_vassal_join(uuid, text), public.kingdom_fall(text, text, uuid, boolean), public.crown_upkeep(text), public.crown_fronts(text),
  public.crown_front_full(public.war_fronts, boolean), public.crown_settle(), public.kingdom_pledge_check(public.guilds, public.guilds),
  public.crown_monarch(), public.crown_tax(uuid, bigint), public.crown_capital_check(text), public.crown_wait_until(uuid), public.crown_json(text)
  from public, anon, authenticated;
revoke all on function public.kingdom_pledge(uuid), public.kingdom_unpledge(), public.kingdom_vassal(uuid, boolean), public.kingdom_tax(int),
  public.kingdom_deposit(bigint, boolean), public.kingdom_grant(uuid, bigint), public.kingdom_abdicate() from public, anon;
grant execute on function public.kingdom_pledge(uuid), public.kingdom_unpledge(), public.kingdom_vassal(uuid, boolean), public.kingdom_tax(int),
  public.kingdom_deposit(bigint, boolean), public.kingdom_grant(uuid, bigint), public.kingdom_abdicate() to authenticated;

-- ---- Ukrainian (written by scripts/l10n0244/gen.mjs) ----
-- Interface, patch notes and journal lines (103)
with t(k, uk, src) as (values
  ('Capital {0} · Monarch {1} · heroes {2}/{3}', 'Столиця {0} · Монарх {1} · героїв {2}/{3}', 'Capital {0} · Monarch {1} · heroes {2}/{3}'),
  ('Crown treasury:', 'Скарбниця корони:', 'Crown treasury:'),
  ('. Upkeep {0} gold a day, next in {1}.', '. Утримання {0} золота на день, наступна сплата за {1}.', '. Upkeep {0} gold a day, next in {1}.'),
  ('The treasury covers {0} more days.{1}', 'Скарбниці вистачить ще на {0} дн.{1}', 'The treasury covers {0} more days.{1}'),
  ('Crown tax {0}%.', 'Податок корони {0}%.', 'Crown tax {0}%.'),
  ('⚠ Unpaid days: {0}. From day {1} on, the outermost land leaves the crown every unpaid day.', '⚠ Несплачених днів: {0}. Починаючи з {1}-го, щодня без сплати найдальша земля покидає корону.', '⚠ Unpaid days: {0}. From day {1} on, the outermost land leaves the crown every unpaid day.'),
  ('⚠ With {0} crown lands or fewer the capital itself can be claimed in a war. If it is taken, the kingdom falls.', '⚠ Коли коронних земель {0} або менше, у війні можна претендувати й на саму столицю. Якщо її візьмуть, королівство впаде.', '⚠ With {0} crown lands or fewer the capital itself can be claimed in a war. If it is taken, the kingdom falls.'),
  ('The old kingdoms open fronts on your borders in {0}.', 'Старі королівства відкриють фронти на ваших кордонах за {0}.', 'The old kingdoms open fronts on your borders in {0}.'),
  ('Crown lands: {0}', 'Коронні землі: {0}', 'Crown lands: {0}'),
  ('· left the crown until the upkeep is paid', '· поза короною, доки не сплачено утримання', '· left the crown until the upkeep is paid'),
  ('Royal Council', 'Королівська рада', 'Royal Council'),
  ('· {0} · heroes {1} · lands {2}', '· {0} · героїв {1} · земель {2}', '· {0} · heroes {1} · lands {2}'),
  ('Give to the crown', 'Дати короні', 'Give to the crown'),
  ('From your purse', 'Зі свого гаманця', 'From your purse'),
  ('From the guild treasury', 'Зі скарбниці гільдії', 'From the guild treasury'),
  ('Crown tax', 'Податок корони', 'Crown tax'),
  ('Set the tax', 'Встановити податок', 'Set the tax'),
  ('Grant', 'Надати', 'Grant'),
  ('Grant from the crown treasury', 'Надати зі скарбниці корони', 'Grant from the crown treasury'),
  ('Give up the crown', 'Зректися корони', 'Give up the crown'),
  ('The tax takes its share of the gold guilds of the kingdom collect from their settlements and cities.', 'Податок бере свою частку золота, яке гільдії королівства збирають зі своїх поселень і міст.', 'The tax takes its share of the gold guilds of the kingdom collect from their settlements and cities.'),
  ('Give up the crown of {0}? The kingdom ends for good, its guilds become independent and its heroes choose a new side. The crown treasury returns to your guild, and your guild must wait 30 days before it can found another kingdom.', 'Зректися корони {0}? Королівство зникне назавжди, його гільдії стануть незалежними, а герої оберуть нову сторону. Скарбниця корони повернеться вашій гільдії, і вона мусить чекати 30 днів, перш ніж заснувати інше королівство.', 'Give up the crown of {0}? The kingdom ends for good, its guilds become independent and its heroes choose a new side. The crown treasury returns to your guild, and your guild must wait 30 days before it can found another kingdom.'),
  ('<strong>Vassals:</strong> an independent guild can pledge itself to a crown on the Guild tab. Before the crowning only the founders'' allies can, and their lands count toward the realm. Afterwards any independent guild that holds land may ask, and the <strong>Monarch</strong> (the leader of the royal guild) accepts. A vassal keeps its lands, treasury and leader, its heroes become citizens for free, and it leaves by declaring independence. The royal guild itself cannot leave.', '<strong>Васали:</strong> незалежна гільдія може присягнути короні на вкладці Гільдії. До коронації це можуть лише союзники засновників, і їхні землі зараховуються до держави. Після неї проситися може будь-яка незалежна гільдія, що тримає землю, а <strong>Монарх</strong> (лідер королівської гільдії) приймає. Васал зберігає свої землі, скарбницю й лідера, його герої стають громадянами безкоштовно, і він може піти, проголосивши незалежність. Сама королівська гільдія піти не може.', '<strong>Vassals:</strong> an independent guild can pledge itself to a crown on the Guild tab. Before the crowning only the founders'' allies can, and their lands count toward the realm. Afterwards any independent guild that holds land may ask, and the <strong>Monarch</strong> (the leader of the royal guild) accepts. A vassal keeps its lands, treasury and leader, its heroes become citizens for free, and it leaves by declaring independence. The royal guild itself cannot leave.'),
  ('<strong>Citizens:</strong> any hero can join a player kingdom like an old one, up to 15 heroes for each crown land. A newcomer from the isle is let in only if the capital''s land is at most 5 levels above them.', '<strong>Громадяни:</strong> будь-який герой може приєднатися до королівства гравців, як і до старого, до 15 героїв на кожну коронну землю. Новачка з острова приймуть, лише якщо земля столиці щонайбільше на 5 рівнів вища за нього.', '<strong>Citizens:</strong> any hero can join a player kingdom like an old one, up to 15 heroes for each crown land. A newcomer from the isle is let in only if the capital''s land is at most 5 levels above them.'),
  ('<strong>Crown treasury:</strong> the Monarch sets a tax of 0 to 10% on the gold guilds of the kingdom collect from their settlements and cities. Citizens can give gold, and the Monarch grants it to guilds of the kingdom. Upkeep is <strong>500 gold a day per crown land</strong>. From the third unpaid day the outermost land leaves the crown, one a day: its guild keeps it, but it no longer counts. Each paid day brings one back.', '<strong>Скарбниця корони:</strong> Монарх встановлює податок від 0 до 10% на золото, яке гільдії королівства збирають зі своїх поселень і міст. Громадяни можуть давати золото, а Монарх надає його гільдіям королівства. Утримання коштує <strong>500 золота на день за кожну коронну землю</strong>. З третього несплаченого дня найдальша земля покидає корону, по одній на день: її гільдія тримає її далі, але вона вже не рахується. Кожен сплачений день повертає одну.', '<strong>Crown treasury:</strong> the Monarch sets a tax of 0 to 10% on the gold guilds of the kingdom collect from their settlements and cities. Citizens can give gold, and the Monarch grants it to guilds of the kingdom. Upkeep is <strong>500 gold a day per crown land</strong>. From the third unpaid day the outermost land leaves the crown, one a day: its guild keeps it, but it no longer counts. Each paid day brings one back.'),
  ('<strong>Fronts of a player kingdom:</strong> 14 days after the crowning up to two bordering kingdoms open a front against it. Lands held by guilds never flip there: a full meter wins 5,000 gold in tribute, and a crown that cannot pay loses its outermost land.', '<strong>Фронти королівства гравців:</strong> через 14 днів після коронації до двох сусідніх королівств відкривають проти нього фронт. Землі гільдій там не переходять із рук у руки: повна шкала дає 5 000 золота данини, а корона, що не може заплатити, втрачає найдальшу землю.', '<strong>Fronts of a player kingdom:</strong> 14 days after the crowning up to two bordering kingdoms open a front against it. Lands held by guilds never flip there: a full meter wins 5,000 gold in tribute, and a crown that cannot pay loses its outermost land.'),
  ('<strong>The War of the crown:</strong> a capital can be claimed and besieged only while its kingdom has <strong>4 crown lands or fewer</strong>, and it never changes hands by peace terms. Its battle comes <strong>3 hours</strong> after the siege is declared, behind walls six times as thick, with 30 crown soldiers, and the heroes of vassal guilds in the land defend it (unless their guild is in another alliance).', '<strong>Війна за корону:</strong> на столицю можна претендувати й облягати її, лише поки в королівства <strong>4 коронні землі або менше</strong>, і вона ніколи не переходить за умовами миру. Битва за неї починається через <strong>3 години</strong> після оголошення облоги, за вшестеро товщими мурами, з 30 королівськими солдатами, і її захищають герої васальних гільдій, що стоять у цій землі (якщо їхня гільдія не в іншому союзі).', '<strong>The War of the crown:</strong> a capital can be claimed and besieged only while its kingdom has <strong>4 crown lands or fewer</strong>, and it never changes hands by peace terms. Its battle comes <strong>3 hours</strong> after the siege is declared, behind walls six times as thick, with 30 crown soldiers, and the heroes of vassal guilds in the land defend it (unless their guild is in another alliance).'),
  ('<strong>The fall of a kingdom:</strong> when the capital is taken, the royal guild is gone or the Monarch gives up the crown. The conqueror takes the city, the crown treasury and 20 Glory. The kingdom''s guilds become independent and keep their other lands; its heroes become free citizens of Ashcross and may choose a new side once for free. The old royal guild waits 30 days before founding another kingdom.', '<strong>Падіння королівства:</strong> коли столицю взято, королівської гільдії більше немає або Монарх зрікається корони. Переможець бере місто, скарбницю корони та 20 Слави. Гільдії королівства стають незалежними й зберігають решту своїх земель; його герої стають вільними громадянами Ешкроса й можуть один раз безкоштовно обрати нову сторону. Колишня королівська гільдія чекає 30 днів, перш ніж заснувати інше королівство.', '<strong>The fall of a kingdom:</strong> when the capital is taken, the royal guild is gone or the Monarch gives up the crown. The conqueror takes the city, the crown treasury and 20 Glory. The kingdom''s guilds become independent and keep their other lands; its heroes become free citizens of Ashcross and may choose a new side once for free. The old royal guild waits 30 days before founding another kingdom.'),
  ('Your guild wears the crown: it cannot break away from its own kingdom.', 'Ваша гільдія носить корону: вона не може відколотися від власного королівства.', 'Your guild wears the crown: it cannot break away from its own kingdom.'),
  ('· lands {0} · heroes {1}/{2}', '· земель {0} · героїв {1}/{2}', '· lands {0} · heroes {1}/{2}'),
  ('Your guild''s kingdom ended. It can found another in {0}.', 'Королівство вашої гільдії скінчилося. Вона зможе заснувати інше за {0}.', 'Your guild''s kingdom ended. It can found another in {0}.'),
  ('Guilds pledged to your crown', 'Гільдії, що присягнули вашій короні', 'Guilds pledged to your crown'),
  ('· heroes {0} · lands {1}', '· героїв {0} · земель {1}', '· heroes {0} · lands {1}'),
  ('Accept as vassal', 'Прийняти васалом', 'Accept as vassal'),
  ('Turn down', 'Відмовити', 'Turn down'),
  ('Their lands count toward your realm while you are allies. At the crowning they become your vassals.', 'Їхні землі зараховуються до вашої держави, поки ви союзники. На коронації вони стануть вашими васалами.', 'Their lands count toward your realm while you are allies. At the crowning they become your vassals.'),
  ('Your guild is pledged to', 'Ваша гільдія присягнула:', 'Your guild is pledged to'),
  ('The Monarch has yet to answer.', 'Монарх ще не відповів.', 'The Monarch has yet to answer.'),
  ('At its crowning you become its vassal.', 'На коронації ви станете васалом.', 'At its crowning you become its vassal.'),
  ('Take the pledge back', 'Забрати присягу', 'Take the pledge back'),
  ('Pledge to a crown', 'Присягнути короні', 'Pledge to a crown'),
  ('An independent guild can become the vassal of a player kingdom. It keeps its lands, its treasury and its leader; its lands join the realm and its heroes become citizens for free. A vassal can leave again by declaring independence.', 'Незалежна гільдія може стати васалом королівства гравців. Вона зберігає свої землі, скарбницю й лідера; її землі приєднуються до держави, а герої стають громадянами безкоштовно. Васал може знову піти, проголосивши незалежність.', 'An independent guild can become the vassal of a player kingdom. It keeps its lands, its treasury and its leader; its lands join the realm and its heroes become citizens for free. A vassal can leave again by declaring independence.'),
  ('· rules {0}', '· править: {0}', '· rules {0}'),
  ('· holds a Royal charter', '· має королівську грамоту', '· holds a Royal charter'),
  ('Pledge', 'Присягнути', 'Pledge'),
  ('Ask to become a vassal of {0}? If its Monarch accepts, your guild is no longer independent and every hero in it becomes a citizen of {1}, for free.', 'Проситися у васали: {0}? Якщо Монарх прийме, ваша гільдія більше не буде незалежною, а кожен її герой безкоштовно стане громадянином: {1}.', 'Ask to become a vassal of {0}? If its Monarch accepts, your guild is no longer independent and every hero in it becomes a citizen of {1}, for free.'),
  ('Pledge your guild to {0} [{1}]? Your lands count toward their realm, and at the crowning your guild becomes their vassal and every hero in it a citizen of the new kingdom.', 'Присягнути гільдії {0} [{1}]? Ваші землі зараховуватимуться до її держави, а на коронації ваша гільдія стане її васалом, і кожен її герой — громадянином нового королівства.', 'Pledge your guild to {0} [{1}]? Your lands count toward their realm, and at the crowning your guild becomes their vassal and every hero in it a citizen of the new kingdom.'),
  ('Your kingdom has fallen, so this change is', 'Ваше королівство впало, тож ця зміна', 'Your kingdom has fallen, so this change is'),
  ('. It works only in a city,', '. Вона можлива лише в місті,', '. It works only in a city,'),
  ('Changing sides costs', 'Зміна сторони коштує', 'Changing sides costs'),
  ('(500 per level), works only in a city,', '(500 за рівень), можлива лише в місті,', '(500 per level), works only in a city,'),
  ('and you must then wait 7 days before changing again. You leave a kingdom guild of another side.', 'а потім треба чекати 7 днів до наступної зміни. Ви залишите королівську гільдію іншої сторони.', 'and you must then wait 7 days before changing again. You leave a kingdom guild of another side.'),
  ('player kingdom', 'королівство гравців', 'player kingdom'),
  ('Ruled by {0} [{1}] · heroes {2}/{3}', 'Править {0} [{1}] · героїв {2}/{3}', 'Ruled by {0} [{1}] · heroes {2}/{3}'),
  ('· full{0}', '· заповнене{0}', '· full{0}'),
  ('· its capital''s land is level {0}', '· земля столиці {0} рівня', '· its capital''s land is level {0}'),
  ('A kingdom of players: it lives as long as its guilds hold their lands. If it falls, its heroes choose a new side once for free.', 'Королівство гравців: воно живе, поки його гільдії тримають свої землі. Якщо воно впаде, його герої один раз безкоштовно оберуть нову сторону.', 'A kingdom of players: it lives as long as its guilds hold their lands. If it falls, its heroes choose a new side once for free.'),
  ('Capital: {0}', 'Столиця: {0}', 'Capital: {0}'),
  ('· towns: {0}', '· міста: {0}', '· towns: {0}'),
  ('Join {0} for free', 'Приєднатися безкоштовно: {0}', 'Join {0} for free'),
  ('An old crown does not suffer a new one on its border. Lands held by guilds do not flip here: a full meter wins 5,000 gold in tribute from the other crown.', 'Стара корона не терпить нової на своєму кордоні. Землі гільдій тут не переходять із рук у руки: повна шкала дає 5 000 золота данини від іншої корони.', 'An old crown does not suffer a new one on its border. Lands held by guilds do not flip here: a full meter wins 5,000 gold in tribute from the other crown.'),
  ('{0} against {1}', '{0} проти {1}', '{0} against {1}'),
  ('Your guild has pledged its banners.', 'Ваша гільдія присягнула.', 'Your guild has pledged its banners.'),
  ('The crown tax is set.', 'Податок корони встановлено.', 'The crown tax is set.'),
  ('The gold is in the crown treasury.', 'Золото у скарбниці корони.', 'The gold is in the crown treasury.'),
  ('The gold is granted.', 'Золото надано.', 'The gold is granted.'),
  ('Living kingdoms', 'Живі королівства', 'Living kingdoms'),
  ('Player kingdoms are alive now. Any hero can join one, from the harbour of Hearthmoor or by changing sides, as long as there is room: 15 heroes for each land the kingdom holds. The side picker shows who rules it and how full it is.', 'Королівства гравців ожили. Будь-який герой може приєднатися до такого королівства — з гавані Гартмура або змінивши сторону, — якщо є місце: 15 героїв на кожну землю, яку воно тримає. Вибір сторони показує, хто ним править і наскільки воно заповнене.', 'Player kingdoms are alive now. Any hero can join one, from the harbour of Hearthmoor or by changing sides, as long as there is room: 15 heroes for each land the kingdom holds. The side picker shows who rules it and how full it is.'),
  ('Vassals: independent guilds in the founders'' alliance can pledge themselves before the crowning, and their lands count toward the 8 the realm needs. Later any independent guild with land may ask, and the Monarch accepts. A vassal keeps its lands, treasury and leader, its heroes become citizens for free, and it can leave by declaring independence.', 'Васали: незалежні гільдії із союзу засновників можуть присягнути ще до коронації, і їхні землі зараховуються до потрібних державі 8. Пізніше проситися може будь-яка незалежна гільдія із землею, а Монарх приймає. Васал зберігає свої землі, скарбницю й лідера, його герої стають громадянами безкоштовно, і він може піти, проголосивши незалежність.', 'Vassals: independent guilds in the founders'' alliance can pledge themselves before the crowning, and their lands count toward the 8 the realm needs. Later any independent guild with land may ask, and the Monarch accepts. A vassal keeps its lands, treasury and leader, its heroes become citizens for free, and it can leave by declaring independence.'),
  ('Crown treasury: the Monarch sets a tax of 0 to 10% on the gold the kingdom''s guilds collect from their settlements and cities. Anyone in the kingdom can give gold, and the Monarch can grant it to the kingdom''s guilds. Upkeep is 500 gold a day per crown land; from the third unpaid day the outermost land leaves the crown, one a day, until the upkeep is paid again.', 'Скарбниця корони: Монарх встановлює податок від 0 до 10% на золото, яке гільдії королівства збирають зі своїх поселень і міст. Кожен у королівстві може дати золото, а Монарх може надати його гільдіям королівства. Утримання коштує 500 золота на день за кожну коронну землю; з третього несплаченого дня найдальша земля покидає корону, по одній на день, доки утримання не сплатять знову.', 'Crown treasury: the Monarch sets a tax of 0 to 10% on the gold the kingdom''s guilds collect from their settlements and cities. Anyone in the kingdom can give gold, and the Monarch can grant it to the kingdom''s guilds. Upkeep is 500 gold a day per crown land; from the third unpaid day the outermost land leaves the crown, one a day, until the upkeep is paid again.'),
  ('Fronts: 14 days after the crowning up to two bordering kingdoms open a front against the new one. A full war meter there wins 5,000 gold in tribute; a crown that cannot pay loses its outermost land. The capital has its own war board, Royal Court and Guild Hall upgrades (once the guild has built a Guild hall there).', 'Фронти: через 14 днів після коронації до двох сусідніх королівств відкривають фронт проти нового. Повна шкала війни там дає 5 000 золота данини; корона, що не може заплатити, втрачає найдальшу землю. Столиця має власну дошку війни, Королівський двір і покращення залу гільдії (коли гільдія збудує там зал гільдії).', 'Fronts: 14 days after the crowning up to two bordering kingdoms open a front against the new one. A full war meter there wins 5,000 gold in tribute; a crown that cannot pay loses its outermost land. The capital has its own war board, Royal Court and Guild Hall upgrades (once the guild has built a Guild hall there).'),
  ('The War of the crown: a capital can be claimed and besieged only while its kingdom has 4 crown lands or fewer. That battle comes 3 hours after the siege is declared, behind walls six times as thick, with 30 crown soldiers and the vassals'' heroes on the defenders'' side. If the capital falls, so does the kingdom: the conqueror takes the city, the crown treasury and 20 Glory, guilds become independent and keep their other lands, and every hero may choose a new side once for free.', 'Війна за корону: на столицю можна претендувати й облягати її, лише поки в її королівства 4 коронні землі або менше. Ця битва починається через 3 години після оголошення облоги, за вшестеро товщими мурами, з 30 королівськими солдатами та героями васалів на боці захисників. Якщо столиця впаде, впаде й королівство: переможець бере місто, скарбницю корони та 20 Слави, гільдії стають незалежними й зберігають решту земель, а кожен герой може один раз безкоштовно обрати нову сторону.', 'The War of the crown: a capital can be claimed and besieged only while its kingdom has 4 crown lands or fewer. That battle comes 3 hours after the siege is declared, behind walls six times as thick, with 30 crown soldiers and the vassals'' heroes on the defenders'' side. If the capital falls, so does the kingdom: the conqueror takes the city, the crown treasury and 20 Glory, guilds become independent and keep their other lands, and every hero may choose a new side once for free.'),
  ('The Monarch can also give up the crown. A guild whose kingdom ended waits 30 days before founding another.', 'Монарх також може зректися корони. Гільдія, чиє королівство скінчилося, чекає 30 днів, перш ніж заснувати інше.', 'The Monarch can also give up the crown. A guild whose kingdom ended waits 30 days before founding another.'),
  ('Fixed: the refusal when there are already 2 player kingdoms showed the wrong text in Ukrainian.', 'Виправлено: відмова, коли вже є 2 королівства гравців, показувала українською не той текст.', 'Fixed: the refusal when there are already 2 player kingdoms showed the wrong text in Ukrainian.'),
  ('Siege declared on {0}. The battle begins in {1}.', 'Облогу оголошено: {0}. Битва почнеться за {1}.', 'Siege declared on {0}. The battle begins in {1}.'),
  ('Siege declared on {0}.', 'Облогу оголошено: {0}.', 'Siege declared on {0}.'),
  ('{0} [{1}] has declared a siege on {2}, held by {3}. The battle begins in {4} minutes.', '{0} [{1}] оголошує облогу: {2}, володар — {3}. Битва почнеться за {4} хв.', '{0} [{1}] has declared a siege on {2}, held by {3}. The battle begins in {4} minutes.'),
  ('{0} [{1}] is now a vassal of our crown.', '{0} [{1}] тепер васал нашої корони.', '{0} [{1}] is now a vassal of our crown.'),
  ('{0} [{1}] pledged its banners to our crown.', '{0} [{1}] присягає нашій короні.', '{0} [{1}] pledged its banners to our crown.'),
  ('{0} [{1}] turned our pledge down.', '{0} [{1}] відхиляє нашу присягу.', '{0} [{1}] turned our pledge down.'),
  ('{0} does not suffer a new crown on its border: a front opens between {1} and {2}.', '{0} не терпить нової корони на своєму кордоні: відкривається фронт між {1} та {2}.', '{0} does not suffer a new crown on its border: a front opens between {1} and {2}.'),
  ('{0} gave {1} gold from our treasury to the crown.', '{0} дає короні {1} золота з нашої скарбниці.', '{0} gave {1} gold from our treasury to the crown.'),
  ('{0} returns to the crown of {1}.', '{0} повертається під корону {1}.', '{0} returns to the crown of {1}.'),
  ('{0} slips from the grasp of {1}: {2}. {3} still holds the land.', '{0} вислизає з-під влади {1}: {2}. Землю й далі тримає {3}.', '{0} slips from the grasp of {1}: {2}. {3} still holds the land.'),
  ('{0} took back its pledge to our crown.', '{0} забирає свою присягу нашій короні.', '{0} took back its pledge to our crown.'),
  ('An old crown does not suffer a new one on its border.', 'Стара корона не терпить нової на своєму кордоні.', 'An old crown does not suffer a new one on its border.'),
  ('its capital is gone', 'столиці більше немає', 'its capital is gone'),
  ('its capital was taken', 'столицю взято', 'its capital was taken'),
  ('its crown could not pay the tribute', 'корона не змогла заплатити данину', 'its crown could not pay the tribute'),
  ('its crown could not pay the upkeep', 'корона не змогла сплатити утримання', 'its crown could not pay the upkeep'),
  ('its Monarch gave up the crown', 'Монарх зрікся корони', 'its Monarch gave up the crown'),
  ('its royal guild is gone', 'королівської гільдії більше немає', 'its royal guild is gone'),
  ('The crown treasury cannot pay the upkeep of {0} gold. Unpaid days: {1}.', 'Скарбниця корони не може сплатити утримання: {0} золота. Несплачених днів: {1}.', 'The crown treasury cannot pay the upkeep of {0} gold. Unpaid days: {1}.'),
  ('The Kingdom of {0} has fallen: {1}. Its heroes may choose a new side once for free.', 'Королівство {0} впало: {1}. Його герої можуть один раз безкоштовно обрати нову сторону.', 'The Kingdom of {0} has fallen: {1}. Its heroes may choose a new side once for free.'),
  ('The Kingdom of {0} is no more: {1}. Our lands stay ours, and no crown binds us.', 'Королівства {0} більше немає: {1}. Наші землі лишаються нашими, і жодна корона нас не зв''язує.', 'The Kingdom of {0} is no more: {1}. Our lands stay ours, and no crown binds us.'),
  ('The Monarch granted {0} gold from the crown treasury to {1} [{2}].', 'Монарх надає {0} золота зі скарбниці корони гільдії {1} [{2}].', 'The Monarch granted {0} gold from the crown treasury to {1} [{2}].'),
  ('The Monarch set the crown tax to {0}%.', 'Монарх встановлює податок корони {0}%.', 'The Monarch set the crown tax to {0}%.'),
  ('The War of the crown! The capital of {0} is under siege.', 'Війна за корону! Столицю королівства {0} обложено.', 'The War of the crown! The capital of {0} is under siege.'),
  ('War news: {0} has beaten {1} on their border and takes {2} gold in tribute.', 'Вісті з війни: {0} перемагає {1} на їхньому кордоні й бере {2} золота данини.', 'War news: {0} has beaten {1} on their border and takes {2} gold in tribute.'),
  ('We are now vassals of {0}, and every hero of the guild is its citizen.', 'Тепер ми васали королівства {0}, і кожен герой гільдії — його громадянин.', 'We are now vassals of {0}, and every hero of the guild is its citizen.'),
  ('We pledged our banners to the crown of {0} [{1}].', 'Ми присягнули короні {0} [{1}].', 'We pledged our banners to the crown of {0} [{1}].'),
  ('We took the capital of {0}, and {1} gold of its crown treasury.', 'Ми взяли столицю королівства {0} і {1} золота з його скарбниці корони.', 'We took the capital of {0}, and {1} gold of its crown treasury.'),
  ('You gave {0} gold to the crown treasury.', 'Ви дали {0} золота до скарбниці корони.', 'You gave {0} gold to the crown treasury.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.33.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (23)
with t(k, uk, src) as (values
  ('e_crown_besieged', 'Корони не можна зректися, поки столицю обложено', 'The crown cannot be given up while the capital is besieged'),
  ('e_crown_capital', '{0} — столиця королівства, що має коронних земель: {1}. Претендувати на неї можна, лише коли їх лишиться {2} або менше', '{0} is the capital of a kingdom with {1} crown lands. It can be claimed only when {2} or fewer are left'),
  ('e_crown_full', '{0} має місце для {1} героїв і вже заповнене. Більше земель — більше місця', '{0} has room for {1} heroes and is full. It takes more when it holds more lands'),
  ('e_crown_give', 'Дайте щонайменше 1 золото', 'Give at least 1 gold'),
  ('e_crown_guild_gold', 'У скарбниці гільдії стільки немає', 'The guild treasury does not hold that much'),
  ('e_crown_kingdoms_max', 'Одночасно може бути щонайбільше {0} королівства гравців', 'There can be at most {0} player kingdoms at a time'),
  ('e_crown_monarch', 'Це може лише Монарх', 'Only a Monarch can do that'),
  ('e_crown_not_citizen', 'Ви не служите жодному королівству гравців', 'You serve no player kingdom'),
  ('e_crown_not_vassal', 'Ця гільдія не служить вашій короні', 'That guild does not serve your crown'),
  ('e_crown_purse', 'У вас немає стільки золота', 'You do not have that much gold'),
  ('e_crown_royal_leave', 'Королівська гільдія не може відколотися від власної корони. Монарх може лише зректися її', 'The royal guild cannot break away from its own crown. The Monarch can only give the crown up'),
  ('e_crown_tax', 'Податок корони — від 0 до {0} відсотків', 'The crown tax is 0 to {0} percent'),
  ('e_crown_terms', 'Столицю не можна передати за умовами миру, лише взяти в битві', 'A capital cannot be handed over by terms, only taken in a battle'),
  ('e_crown_too_wild', 'Землі королівства {0} надто небезпечні для новачка: поверніться на рівні {1}', 'The lands of {0} are too dangerous for a newcomer: come back at level {1}'),
  ('e_crown_treasury', 'У скарбниці корони стільки немає', 'The crown treasury does not hold that much'),
  ('e_crown_wait', 'Гільдія, чиє королівство скінчилося, чекає {0} днів, перш ніж заснувати інше', 'A guild whose kingdom ended waits {0} days before founding another'),
  ('e_pledge_ally', 'До коронації присягнути можуть лише союзники засновників', 'Before a crowning only allies of the founders can pledge themselves'),
  ('e_pledge_independent', 'Присягнути короні може лише незалежна гільдія', 'Only an independent guild can pledge itself to a crown'),
  ('e_pledge_land', 'Васал приносить щонайменше одну власну землю', 'A vassal brings at least one land of its own'),
  ('e_pledge_no_crown', '{0} не має ні корони, ні королівської грамоти', '{0} has no crown and no Royal charter'),
  ('e_pledge_none', 'Ця гільдія вам не присягала', 'That guild has not pledged itself to you'),
  ('e_pledge_war', 'Ваша гільдія воює з гільдією цього королівства', 'Your guild is at war with a guild of that kingdom'),
  ('e_side_fallen', 'Королівство {0} впало', 'The Kingdom of {0} has fallen')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.33.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
