-- v0.22.11: resource sites (Arsen's ask). Numbers are guesses to tune. Safe to run again.
--
-- Every gathering place (mine, timberwood, herb glade, fishing spot) is now a RESOURCE SITE in one of four states:
--
--   wild        the default in every land that can be conquered. Monsters lair there: the land's ordinary monsters
--               roam the site and can be hunted there like anywhere else (Fight, Auto-Battle, party fights), and
--               while you gather something attacks about once every 10 minutes of work (less often when the
--               monsters are far below your level, never under level 3). Gathering by hand: the run stops and you
--               fight it yourself. Auto-Gather: the hero fights on instinct (your Auto-Battle settings) and goes
--               back to work after a win; a defeat ends the run. Untouched ground pays: every find has a 25%
--               chance of one more unit.
--   safe        kept by a town: no monsters, no ambushes, no bonus. The four sites of Hearthmoor Isle, and new
--               town works (a mine, a timber yard, herb beds, and a wharf where there is water) beside each of
--               the 24 other cities.
--   cleared     a member of the guild that holds the land beat the lair's brood (site_clear, a hard solo fight
--               against the land's garrison monster x1.5 HP). No monsters for 24 hours; then they come back,
--               unless the guild founds works there.
--   enterprise  an officer founded the works that fit the site (site_found): mine -> Mine, timberwood -> Sawmill,
--               herb glade -> Garden, fishing spot -> Fishing Hut. It is an ordinary guild building (levels,
--               improvements, garrison, raids, Collect) that stands ON the site instead of on its own plot.
--               The site is safe for everyone. Guild members keep the 25% bonus; outsiders may gather too, but a
--               fifth of their ore, logs or herbs goes into the works' storage for the guild.
--               If the building is torn down, or the land falls back to its old ruler, the monsters return.
--
-- Mines, sawmills, gardens and fishing huts can no longer be raised on a free plot: they need a site.
-- Buildings that already stand stay as they are.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Schema
-- ---------------------------------------------------------------------------------------------------------------
alter table public.zones add column if not exists site text check (site in ('wild', 'safe'));
alter table public.zones add column if not exists roam text references public.zones(id) on delete set null;
comment on column public.zones.site is 'v0.22.11: a gathering place is a resource site: wild (monsters lair there) or safe (kept by a town)';
comment on column public.zones.roam is 'v0.22.11: the hunting place whose ordinary monsters also roam this wild site';

alter table public.settlements add column if not exists site text references public.zones(id);
create unique index if not exists settlements_site on public.settlements (site) where site is not null;
alter table public.battles add column if not exists site text;

create table if not exists public.site_clears (
  zone       text primary key references public.zones(id) on delete cascade,
  guild_id   uuid not null references public.guilds(id) on delete cascade,
  cleared_by uuid references public.characters(id) on delete set null,
  cleared_at timestamptz not null default now(),
  until      timestamptz not null
);
alter table public.site_clears enable row level security;
drop policy if exists "site clears are public" on public.site_clears;
create policy "site clears are public" on public.site_clears for select using (true);
grant select on public.site_clears to anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- The dials
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.site_ambush_secs() returns numeric language sql immutable as $$ select 600::numeric $$;   -- one ambush per this much work
create or replace function public.site_rich_chance() returns numeric language sql immutable as $$ select 0.25::numeric $$;  -- one more unit a find
create or replace function public.site_tithe_pct()   returns numeric language sql immutable as $$ select 0.20::numeric $$;  -- outsiders at a guild's works
create or replace function public.site_clear_time()  returns interval language sql immutable as $$ select interval '24 hours' $$;
create or replace function public.site_lair_hp()     returns numeric language sql immutable as $$ select 1.5::numeric $$;   -- x the land's garrison monster
create or replace function public.site_fight_secs()  returns int language sql immutable as $$ select 30 $$;                 -- work lost to one ambush on Auto-Gather
create or replace function public.site_enterprise(p_gather text) returns text language sql immutable as $$
  select case p_gather when 'mine' then 'mine' when 'forest' then 'sawmill' when 'herbs' then 'garden' when 'water' then 'fishery' end
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- Which sites are wild, and what roams them
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.site_roam_pick(p_zone text, p_region text) returns text
language sql stable security definer set search_path = public as $$
  select h.id from public.zones h
   where h.region = p_region and not coalesce(h.city, false) and h.gather is null and h.settlement is null and h.dungeon is null
     and exists (select 1 from public.monsters m where m.zone_id = h.id and m.kind = 'normal')
   order by abs(hashtext(p_zone || h.id)), h.id limit 1
$$;

-- Safe works beside every city that has none (Hearthmoor already has its four sites).
create temp table tv_town on commit drop as
select r.id region, regexp_replace(r.name, '^The ', '') nm, r.min_level, public.level_tier(r.min_level) tier, r.entry,
       case r.terrain when 'coast' then 'sea' when 'fen' then 'marsh' when 'ice' then 'ice' when 'highland' then 'river' end water,
       row_number() over (order by r.min_level, r.id) n
  from public.regions r
 where r.open and r.entry is not null and not r.contestable
   and exists (select 1 from public.zones z where z.region = r.id and z.city)
   and not exists (select 1 from public.zones z where z.region = r.id and z.gather is not null);

insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier, water, site)
select 'g_' || k.kind || '_' || t.region, t.nm || k.suffix, k.blurb, t.min_level, 60, 4400 + t.n * 4 + k.o, false, t.region, k.kind, t.tier,
       case when k.kind = 'water' then t.water end, 'safe'
  from tv_town t
  join (values
    ('mine', ' Town Mine', 1, 'Shored-up galleries worked by the town''s miners, with the watch at the gate. Bring a pickaxe. Nothing lairs here.'),
    ('forest', ' Timber Yard', 2, 'A managed wood behind a palisade, felled and replanted by the town. Bring a woodaxe. Nothing lairs here.'),
    ('herbs', ' Herb Beds', 3, 'Walled beds and a drying shed, tended by the town''s herbwives. Bring a sickle. Nothing lairs here.'),
    ('water', ' Wharf', 4, 'A plank wharf with mooring posts, watched from the town wall. Bring a fishing rod. Nothing lairs here.')
  ) k(kind, suffix, o, blurb) on k.kind <> 'water' or t.water is not null
on conflict (id) do nothing;
insert into public.zone_paths (a, b, seconds)
select t.entry, z.id, 75 from tv_town t join public.zones z on z.region = t.region and z.gather is not null
 where not exists (select 1 from public.zone_paths p where (p.a = t.entry and p.b = z.id) or (p.b = t.entry and p.a = z.id));

update public.zones z set site = case when r.contestable then 'wild' else 'safe' end
  from public.regions r where r.id = z.region and z.gather is not null and z.site is null;
update public.zones g set roam = public.site_roam_pick(g.id, g.region) where g.site = 'wild' and g.roam is null;

-- A gathering place added later is a site at once.
create or replace function public.zone_site_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.gather is null then return new; end if;
  if new.site is null then
    new.site := case when (select contestable from public.regions where id = new.region) then 'wild' else 'safe' end;
  end if;
  if new.site = 'wild' and new.roam is null then new.roam := public.site_roam_pick(new.id, new.region); end if;
  return new;
end $$;
drop trigger if exists zone_site_on_insert on public.zones;
create trigger zone_site_on_insert before insert on public.zones for each row execute function public.zone_site_on_insert();

-- ---------------------------------------------------------------------------------------------------------------
-- State of a site
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.site_state(p_zone text) returns text
language sql stable security definer set search_path = public as $$
  select case when z.gather is null then null
              when exists (select 1 from public.settlements s where s.site = z.id) then 'enterprise'
              when coalesce(z.site, 'safe') = 'safe' then 'safe'
              when exists (select 1 from public.site_clears k where k.zone = z.id and k.until > now()) then 'cleared'
              else 'wild' end
    from public.zones z where z.id = p_zone
$$;

-- Is this monster where the hero stands? Its own place, or a wild site it roams (bosses keep to their lairs).
create or replace function public.monster_here(p_monster text, p_loc text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.monsters m
     where m.id = p_monster
       and (m.zone_id = p_loc
            or (m.kind in ('normal', 'aggressive') and exists (
                  select 1 from public.zones z where z.id = p_loc and z.roam = m.zone_id and public.site_state(z.id) = 'wild'))))
$$;

select pg_temp.patch(f::regprocedure, 'if m.zone_id <> c.location then', 'if not public.monster_here(m.id, c.location) /* v02211 sites */ then')
  from unnest(array['public.start_fight(text)', 'public.start_auto(text)', 'public.party_start_fight(text)']) f;
select pg_temp.patch(p.oid::regprocedure, 'if m.zone_id <> c.location then', 'if not public.monster_here(m.id, c.location) /* v02211 sites */ then')
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'party_auto_start';
-- Party members are counted where the leader stands (the same thing at a hunting place).
select pg_temp.patch(p.oid::regprocedure, 'ch.location = m.zone_id and', 'ch.location = c.location /* v02211 sites */ and')
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('party_start_fight', 'party_auto_start');

-- Who jumps a gatherer: something that roams the site, the fiercest first. Null when it does not bother.
create or replace function public.site_ambusher(cid uuid, p_zone text) returns text
language plpgsql security definer set search_path = public as $$
declare lv int; m public.monsters;
begin
  select level into lv from public.characters where id = cid;
  if lv < 3 then return null; end if;   -- new heroes are left alone, as on the roads
  select mo.* into m from public.monsters mo join public.zones z on z.roam = mo.zone_id
   where z.id = p_zone and mo.kind in ('normal', 'aggressive')
   order by (mo.kind = 'aggressive' and random() < 0.5) desc, random() limit 1;
  if m.id is null then return null; end if;
  if random() < greatest(0.2, least(1, 1 + (m.level - lv) * 0.35)) then return m.id; end if;
  return null;
end $$;

-- Does this hero get the "untouched ground" bonus here?
create or replace function public.site_rich(cid uuid, p_zone text, p_state text) returns boolean
language sql stable security definer set search_path = public as $$
  select case p_state when 'wild' then true when 'cleared' then true
         when 'enterprise' then exists (select 1 from public.settlements s join public.guild_members gm on gm.guild_id = s.guild_id
                                         where s.site = p_zone and gm.character_id = cid)
         else false end
$$;

-- An outsider's share for the works: taken from the haul, put in the building's storage. Returns what was taken.
create or replace function public.site_tithe(cid uuid, p_zone text, p_res text, p_qty int) returns int
language plpgsql security definer set search_path = public as $$
declare s public.settlements; n int; cap numeric; have numeric;
begin
  select * into s from public.settlements where site = p_zone for update;
  if s.id is null or exists (select 1 from public.guild_members where character_id = cid and guild_id = s.guild_id) then return 0; end if;
  n := floor(p_qty * public.site_tithe_pct())::int;
  if n < 1 then return 0; end if;
  cap := coalesce((public.stl_numbers(s) ->> 'res_cap')::numeric, 0);
  have := coalesce((s.res_stash ->> p_res)::numeric, 0);
  update public.settlements set res_stash = res_stash || jsonb_build_object(p_res, greatest(have, least(cap, have + n))) where id = s.id;
  return n;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Gathering at a site
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $a$  run jsonb; res jsonb; got int;
begin$a$,
  $b$  run jsonb; res jsonb; got int; st text; rich boolean; amb text; tithe int := 0;  /* v02211 sites */
begin$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $a$  tier := z.gather_tier;
$a$,
  $b$  tier := z.gather_tier;
  st := public.site_state(z.id); rich := public.site_rich(cid, z.id, st);  /* v02211 site state */
$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $a$    tries := tries + 1;
$a$,
  $b$    tries := tries + 1;
    if st = 'wild' and random() < least(0.5, secs / public.site_ambush_secs()) then  /* v02211 ambush */
      amb := public.site_ambusher(cid, z.id);
      if amb is not null then why := 'ambush'; exit; end if;
    end if;
$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $a$(random() < public.train_bonus(cid, 'gather_extra', pr))::int;$a$,
  $b$(random() < public.train_bonus(cid, 'gather_extra', pr))::int
             + (rich and random() < public.site_rich_chance())::int;  /* v02211 rich */$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $a$  if main > 0 and z.gather <> 'water' then$a$,
  $b$  if st = 'enterprise' and main > 0 and z.gather <> 'water' then  /* v02211 tithe */
    tithe := public.site_tithe(cid, z.id, rk || '_' || tier, main); main := main - tithe;
  end if;
  if main > 0 and z.gather <> 'water' then$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $a$  if why is null then
    -- still at it$a$,
  $b$  if tithe > 0 then run := run || jsonb_build_object('tithe', coalesce((run ->> 'tithe')::int, 0) + tithe); end if;  /* v02211 */
  if why = 'ambush' then run := run || jsonb_build_object('amb', amb, 'amb_at', at); end if;
  if why is null then
    -- still at it$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $a$  if (run ->> 'tries')::int = 1 and (run ->> 'hits')::int = 0 and why = 'done' then$a$,
  $b$  if why = 'ambush' then null;  /* v02211: gather_finish tells this one */
  elsif (run ->> 'tries')::int = 1 and (run ->> 'hits')::int = 0 and why = 'done' then$b$);

create or replace function public.gather_summary(run jsonb, p_why text) returns text
language plpgsql stable set search_path = public as $$
declare haul text; tries int := coalesce((run ->> 'tries')::int, 0); hits int := coalesce((run ->> 'hits')::int, 0);
  tithe int := coalesce((run ->> 'tithe')::int, 0);
begin
  select string_agg(format('%s × %s', e.value, r.name), ', ' order by r.sort) into haul
    from jsonb_each_text(coalesce(run -> 'res', '{}'::jsonb)) e join public.resources r on r.id = e.key;
  return case p_why when 'full' then 'Your Resource Bag is full. You stop gathering. ' when 'stop' then 'You stop gathering. '
                    when 'ambush' then 'Something comes at you while you work! '
                    when 'beaten' then 'Beaten at your work, you stop gathering. ' else '' end
      || case when haul is null then format('You come away empty-handed. Attempts: %s.', tries)
              else format('You gathered %s. Attempts: %s, with a find: %s.', haul, tries, hits) end
      || case when tithe > 0 then format(' The works kept %s as their share.', tithe) else '' end;
end $$;

-- The line that closes a run with ambushes in it (once).
create or replace function public.gather_fights_note(cid uuid) returns void
language plpgsql security definer set search_path = public as $$
declare run jsonb;
begin
  select gather_run into run from public.characters where id = cid;
  if run is null or not (run ? 'ended') or coalesce((run ->> 'fights')::int, 0) = 0 or (run ? 'told') then return; end if;
  update public.characters set gather_run = run || '{"told": true}'::jsonb where id = cid;
  perform public.write_log(cid, 'info', format('Ambushes while you gathered: %s. Fights won: %s.', run ->> 'fights', coalesce(run ->> 'won', '0')));
end $$;

-- Works out the run; an ambush at a wild site is fought (by hand, or on instinct while Auto-Gathering) and the
-- work goes on after a win. True when the hero is still gathering.
create or replace function public.gather_finish(cid uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare ok boolean; first boolean; was_auto boolean; c public.characters; run jsonb; amb text; t timestamptz; b public.battles;
begin
  for i in 1 .. 400 loop
    if i % 10 = 0 then perform public.stats_forget(); end if;   -- the stat sheet is remembered for ten fights at most
    select gather_auto into was_auto from public.characters where id = cid;
    ok := public.gather_finish_v0206(cid);
    if i = 1 then first := ok; end if;
    exit when ok;
    select * into c from public.characters where id = cid;
    run := c.gather_run;
    exit when run is null or run ->> 'why' is distinct from 'ambush' or not (run ? 'amb');
    amb := run ->> 'amb'; t := (run ->> 'amb_at')::timestamptz;
    run := (run - 'amb' - 'amb_at') || jsonb_build_object('fights', coalesce((run ->> 'fights')::int, 0) + 1);
    if not coalesce(was_auto, false) or public.hp_at(cid, t) < 1 then
      -- By hand (or too hurt to stand): the run is over and the fight is yours.
      update public.characters set gather_run = run where id = cid;
      perform public.write_log(cid, case when coalesce((run ->> 'hits')::int, 0) > 0 then 'loot' else 'info' end, public.gather_summary(run, 'ambush'));
      if public.hp_at(cid, t) > 0 then
        update public.characters set action = 'fight', action_zone = c.location, action_ends_at = null where id = cid;
        perform public.battle_new(cid, amb, 'manual', t, true);
      end if;
      exit;
    end if;
    update public.characters set gather_run = run where id = cid;
    b := public.battle_new(cid, amb, 'auto', t, true);
    if b.status = 'active' then
      b := public.battle_autoplay(b, public.auto_style(cid, amb));
      b := public.battle_conclude(b);
    end if;
    update public.battles set started_at = t, ended_at = t where id = b.id;
    update public.characters set hp_updated_at = least(now(), t) where id = cid;
    if b.status = 'lost' then
      run := run || jsonb_build_object('why', 'beaten');
      update public.characters set gather_run = run where id = cid;
      perform public.write_log(cid, 'loss', public.gather_summary(run, 'beaten'));
      exit;
    end if;
    -- Back to work.
    run := (run - 'ended' - 'why') || jsonb_build_object('won', coalesce((run ->> 'won')::int, 0) + (b.status = 'won')::int);
    perform public.gather_begin(cid, least(now(), t + make_interval(secs => public.site_fight_secs())));
    update public.characters set gather_auto = true, gather_left = null, gather_run = run where id = cid;
    -- A long night is replayed over several calls, like Auto-Battle.
    if clock_timestamp() - statement_timestamp() > interval '1500 milliseconds' then
      perform set_config('tv.sync_behind', '1', true);
      ok := true;
      exit;
    end if;
  end loop;
  perform public.gather_fights_note(cid);
  if first then perform public.quest_do(cid, 'gather'); end if;
  return coalesce(ok, false) or exists (select 1 from public.characters where id = cid and action = 'gather');
end $$;
revoke all on function public.gather_finish(uuid), public.gather_fights_note(uuid) from public, anon, authenticated;

select pg_temp.patch('public.gather_stop()'::regprocedure,
  $a$      perform public.write_log(c.id, case when (run ->> 'hits')::int > 0 then 'loot' else 'info' end, public.gather_summary(run, 'stop'));
    end if;$a$,
  $b$      perform public.write_log(c.id, case when (run ->> 'hits')::int > 0 then 'loot' else 'info' end, public.gather_summary(run, 'stop'));
    end if;
    perform public.gather_fights_note(c.id);  /* v02211 sites */$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Clearing a lair
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.site_clear() returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; z public.zones; r public.regions; m public.guild_members; st text; b public.battles;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first' using detail = public.err_ev('e_stop_auto_combat_first', '[]'::jsonb); end if;
  if c.action is not null then raise exception '%', public.busy_why(c); end if;
  select * into z from public.zones where id = c.location;
  st := public.site_state(z.id);
  if st is null then raise exception 'There is no lair here' using detail = public.err_ev('e_site_no_lair', '[]'::jsonb); end if;
  if st = 'safe' then raise exception 'Nothing lairs here: the town keeps this place' using detail = public.err_ev('e_site_town_keeps', '[]'::jsonb); end if;
  if st = 'enterprise' then raise exception 'Works already stand here' using detail = public.err_ev('e_site_works_stand', '[]'::jsonb); end if;
  if st = 'cleared' then raise exception 'The lair here was cleared a short while ago' using detail = public.err_ev('e_site_cleared_already', '[]'::jsonb); end if;
  m := public.guild_require('member');
  select * into r from public.regions where id = z.region;
  if r.owner_kind <> 'guild' or r.owner_ref <> m.guild_id::text then
    raise exception 'Your guild must hold this land to clear its lairs' using detail = public.err_ev('e_site_guild_must_hold', '[]'::jsonb);
  end if;
  if exists (select 1 from public.sieges where region = r.id and status = 'pending' and starts_at <= now()) then
    raise exception 'Not while the land is under assault' using detail = public.err_ev('e_not_while_land_under', '[]'::jsonb);
  end if;
  if exists (select 1 from public.battles where site = z.id and status = 'active') then
    raise exception 'Someone is already fighting the brood of %', z.name using detail = public.err_ev('e_site_someone_fighting', jsonb_build_array(z.name));
  end if;
  if not exists (select 1 from public.monsters where id = 'guard_' || r.id) then
    raise exception 'There is no lair here' using detail = public.err_ev('e_site_no_lair', '[]'::jsonb);
  end if;
  if public.current_hp(c.id) < 1 then raise exception 'You are too wounded. Rest a moment.' using detail = public.err_ev('e_are_too_wounded_rest', '[]'::jsonb); end if;
  update public.characters set action = 'fight', action_zone = c.location, action_ends_at = null where id = c.id;
  b := public.battle_new(c.id, 'guard_' || r.id, 'manual');
  update public.battles
     set site = z.id, monster_name = format('Lair brood of %s', z.name),
         monster_hp = round(monster_hp * public.site_lair_hp()), monster_max_hp = round(monster_max_hp * public.site_lair_hp())
   where id = b.id returning * into b;
  perform public.guild_note(m.guild_id, format('%s went in to clear the lair at %s in %s.', c.name, z.name, r.name));
  return public.battle_json(b);
end $$;

create or replace function public.battle_site_result() returns trigger
language plpgsql security definer set search_path = public as $$
declare z public.zones; g uuid; who text;
begin
  if new.site is null or old.status <> 'active' or new.status <> 'won' then return new; end if;
  select * into z from public.zones where id = new.site;
  select guild_id into g from public.guild_members where character_id = new.character_id;
  if z.id is null or g is null or public.site_state(z.id) <> 'wild' then return new; end if;
  select name into who from public.characters where id = new.character_id;
  insert into public.site_clears (zone, guild_id, cleared_by, until) values (z.id, g, new.character_id, now() + public.site_clear_time())
  on conflict (zone) do update set guild_id = excluded.guild_id, cleared_by = excluded.cleared_by, cleared_at = now(), until = excluded.until;
  perform public.write_log(new.character_id, 'win', format('The lair at %s is cleared. Your guild can found works here before the monsters return.', z.name));
  perform public.guild_note(g, format('%s cleared the lair at %s. An officer can found works there within a day.', who, z.name));
  return new;
end $$;
drop trigger if exists battle_site_result on public.battles;
create trigger battle_site_result after update of status on public.battles for each row execute function public.battle_site_result();

-- ---------------------------------------------------------------------------------------------------------------
-- Founding the works
-- ---------------------------------------------------------------------------------------------------------------
-- The works stand on the site itself: no plot of their own.
select pg_temp.patch('public.settlement_make_place(public.settlements)'::regprocedure,
  $a$begin
  select * into r from public.regions where id = s.region;$a$,
  $b$begin
  if s.site is not null then  /* v02211 sites */
    update public.settlements set zone = s.site where id = s.id;
    return s.site;
  end if;
  select * into r from public.regions where id = s.region;$b$);
select pg_temp.patch('public.settlement_place_on_delete()'::regprocedure,
  'if old.zone is null then return old; end if;',
  'if old.zone is null or old.site is not null /* v02211: the site stays */ then return old; end if;');

create or replace function public.site_found(p_name text default null) returns bigint
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); c public.characters; g public.guilds; z public.zones;
  r public.regions; t public.settlement_types; k public.site_clears; st text; nm text := btrim(coalesce(p_name, '')); spot numeric[]; sid bigint; i int;
begin
  select * into c from public.characters where id = m.character_id;
  select * into g from public.guilds where id = m.guild_id for update;
  select * into z from public.zones where id = c.location;
  st := public.site_state(z.id);
  if st is null then raise exception 'There is nothing to work here' using detail = public.err_ev('e_site_nothing_to_work', '[]'::jsonb); end if;
  if st = 'enterprise' then raise exception 'Works already stand here' using detail = public.err_ev('e_site_works_stand', '[]'::jsonb); end if;
  if st = 'safe' then raise exception 'Nothing lairs here: the town keeps this place' using detail = public.err_ev('e_site_town_keeps', '[]'::jsonb); end if;
  select * into k from public.site_clears where zone = z.id and until > now();
  if st = 'wild' or k.guild_id is distinct from g.id then
    raise exception 'Clear the lair here first' using detail = public.err_ev('e_site_clear_first', '[]'::jsonb);
  end if;
  select * into r from public.regions where id = z.region;
  if r.owner_kind <> 'guild' or r.owner_ref <> g.id::text then raise exception 'Your guild must hold this land to build in it' using detail = public.err_ev('e_guild_must_hold_this', '[]'::jsonb); end if;
  if exists (select 1 from public.sieges where region = r.id and status = 'pending' and starts_at <= now()) then
    raise exception 'Not while the land is under assault' using detail = public.err_ev('e_not_while_land_under', '[]'::jsonb);
  end if;
  select * into t from public.settlement_types where id = public.site_enterprise(z.gather);
  if t.id is null then raise exception 'Unknown building' using detail = public.err_ev('e_unknown_building', '[]'::jsonb); end if;
  if g.treasury < t.cost then raise exception 'The treasury needs % gold for a % (it has %)', t.cost, lower(t.name), g.treasury using detail = public.err_ev('e_treasury_needs_gold_for_2', jsonb_build_array(t.cost, lower(t.name), g.treasury)); end if;
  if nm = '' then
    nm := regexp_replace(r.name, '^The ', '') || ' ' || t.name;
    for i in 1..6 loop
      exit when not exists (select 1 from public.settlements where lower(name) = lower(nm)) and not exists (select 1 from public.zones where lower(name) = lower(nm));
      nm := (array['North','South','East','West','Upper','Lower'])[i] || ' ' || regexp_replace(r.name, '^The ', '') || ' ' || t.name;
    end loop;
  end if;
  if nm !~ '^[A-Za-z][A-Za-z '' -]{2,47}$' then raise exception 'Name must be 3-48 letters (spaces, - and '' allowed)' using detail = public.err_ev('e_site_name_letters', '[]'::jsonb); end if;
  if exists (select 1 from public.settlements where lower(name) = lower(nm)) or exists (select 1 from public.zones where lower(name) = lower(nm)) then
    raise exception 'A place called % already exists', nm using detail = public.err_ev('e_place_called_already_exists', jsonb_build_array(nm));
  end if;
  spot := public.settlement_spot(r.id);
  update public.guilds set treasury = treasury - t.cost where id = g.id;
  insert into public.settlements (region, guild_id, type, name, x, y, built_by, site)
  values (r.id, g.id, t.id, nm, spot[1], spot[2], c.id, z.id) returning id into sid;
  delete from public.site_clears where zone = z.id;
  perform public.guild_note(g.id, format('%s founded %s at %s in %s for %s gold from the treasury.', c.name, nm, z.name, r.name, t.cost));
  perform public.system_chat(format('%s [%s] founded a %s at %s in %s.', g.name, g.tag, lower(t.name), z.name, r.name));
  return sid;
end $$;

-- Mines, sawmills, gardens and fishing huts need a site now.
select pg_temp.patch('public.settlement_build(text, text, numeric, numeric)'::regprocedure,
  $a$  select z.region into here from public.zones z where z.id = c.location;$a$,
  $b$  if t.id in ('mine', 'sawmill', 'garden', 'fishery') then  /* v02211 sites */
    raise exception 'A % is founded at a resource site. Clear a wild one in this land and found it there', lower(t.name)
      using detail = public.err_ev('e_site_needed_for', jsonb_build_array(lower(t.name)));
  end if;
  select z.region into here from public.zones z where z.id = c.location;$b$);

update public.settlement_types set blurb = 'Pick and lamp in the hillside. Founded at a cleared mine site: digs ore (and now and then a gem) of the land''s tier for the guild storehouse.' where id = 'mine';
update public.settlement_types set blurb = 'A water wheel and a saw pit. Founded at a cleared timberwood: cuts logs of the land''s tier for the guild storehouse.' where id = 'sawmill';
update public.settlement_types set blurb = 'Herb beds, fruit trees and a fountain. Founded at a cleared herb glade: grows herbs for the storehouse and greens and spices for the granary, and the people like it there (+5 stability).' where id = 'garden';
update public.settlement_types set blurb = 'Boats, nets and a smokehouse on the water. Founded at a cleared fishing spot: fills the land''s granary with the fish of its waters (30 an hour).' where id = 'fishery';

-- ---------------------------------------------------------------------------------------------------------------
-- What the client reads
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.site_rules() returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('ambush_secs', public.site_ambush_secs(), 'rich', public.site_rich_chance(), 'tithe', public.site_tithe_pct(),
    'clear_hours', round(extract(epoch from public.site_clear_time()) / 3600), 'lair_hp', public.site_lair_hp(),
    'types', jsonb_build_object('mine', 'mine', 'forest', 'sawmill', 'herbs', 'garden', 'water', 'fishery'))
$$;
select pg_temp.patch('public.settlement_state()'::regprocedure,
  $a$'level', s.level, 'zone', s.zone,$a$, $b$'level', s.level, 'zone', s.zone, 'site', s.site,$b$);
select pg_temp.patch('public.settlement_state()'::regprocedure,
  $a$    'treasury', (select treasury from public.guilds where id = m.guild_id),$a$,
  $b$    'site_rules', public.site_rules(),  /* v02211 sites */
    'clears', (select coalesce(jsonb_agg(jsonb_build_object('zone', k.zone, 'guild_id', k.guild_id, 'until', k.until,
                        'by', (select name from public.characters where id = k.cleared_by))), '[]'::jsonb)
                 from public.site_clears k where k.until > now()),
    'treasury', (select treasury from public.guilds where id = m.guild_id),$b$);

revoke all on function public.site_roam_pick(text, text), public.site_ambusher(uuid, text), public.site_rich(uuid, text, text),
  public.site_tithe(uuid, text, text, int), public.battle_site_result(), public.zone_site_on_insert() from public, anon, authenticated;
grant execute on function public.site_state(text), public.monster_here(text, text), public.site_rules() to anon, authenticated;
grant execute on function public.site_clear(), public.site_found(text) to authenticated;
revoke all on function public.site_clear(), public.site_found(text) from public, anon;
