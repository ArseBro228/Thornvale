-- v0.26.7: prices that move. Re-runnable.
--
-- * Kingdom prices drift. Every 6 hours each crown's price level for each goods group (trade_nation) takes a small
--   random step, pulled back towards its usual level, and stays between 0.75 and 1.35.
-- * World events. Droughts, floods, plague, mine collapses, wolves at the farms, a noble wedding, a garrison
--   marching in, a royal tax on luxuries... 45 kinds. Each one strikes one trade post, one land (every post in it)
--   or one whole kingdom, for some hours to a few days, and makes some goods groups dearer or cheaper there.
--   Effects stack, but a good's event factor stays between 0.4 and 3.
-- * One hourly job (tv-trade-tick) keeps about 22 events alive, clears old ones and moves kingdom prices. Kingdom
--   events and some land events are announced in the System channel. Prices are still worked out only when someone
--   looks, so nothing else runs on a timer.
-- * trade_news(): what is happening, for the World news board and the map marks.
--
-- All numbers are first guesses.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Kingdom prices: the usual level is kept, the live level drifts around it
-- ---------------------------------------------------------------------------------------------------------------
alter table public.trade_nation add column if not exists base numeric;
alter table public.trade_nation add column if not exists moved_at timestamptz;
update public.trade_nation set base = mult where base is null;

-- ---------------------------------------------------------------------------------------------------------------
-- World events
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.trade_event_kinds (
  id         text primary key,
  name       text not null,
  icon       text not null,
  scope      text not null check (scope in ('post', 'land', 'nation')),
  effects    jsonb not null,            -- {goods group: price factor at full strength}
  hours_min  int not null,
  hours_max  int not null,
  weight     numeric not null default 1,
  terrains   text[],                    -- null = any land
  nature     boolean not null default true,
  blurb      text not null,
  sort       int not null default 0
);
alter table public.trade_event_kinds enable row level security;
drop policy if exists "content is public" on public.trade_event_kinds;
create policy "content is public" on public.trade_event_kinds for select using (true);
grant select on public.trade_event_kinds to anon, authenticated;

create table if not exists public.trade_events (
  id         bigserial primary key,
  kind       text not null references public.trade_event_kinds(id) on delete cascade,
  zone       text references public.zones(id) on delete cascade,      -- scope post
  region     text references public.regions(id) on delete cascade,    -- scope land
  side       text,                                                     -- scope nation ('free' = lands under no crown)
  power      numeric not null default 1,                               -- 0.8..1.2: how hard it strikes
  starts_at  timestamptz not null default now(),
  ends_at    timestamptz not null
);
create index if not exists trade_events_ends on public.trade_events (ends_at);
alter table public.trade_events enable row level security;
drop policy if exists "news is public" on public.trade_events;
create policy "news is public" on public.trade_events for select using (true);
grant select on public.trade_events to anon, authenticated;

insert into public.trade_event_kinds (id, name, icon, scope, effects, hours_min, hours_max, weight, terrains, nature, blurb, sort) values
  -- The land and the weather
  ('drought',        'Drought',               '☀', 'land', '{"farm": 1.8, "drink": 1.3}', 24, 60, 3, array['meadow','desert','highland','ash','volcano'], true,
   'No rain for weeks. Wells run low and the fields crack; grain and ale are dear.', 1),
  ('blight',         'Crop blight',           '🥀', 'land', '{"farm": 2.0}', 24, 60, 2, array['meadow','fen','highland','fog','wither'], true,
   'A grey rot spreads through the fields. Whatever grain was saved sells for double.', 2),
  ('bumper_harvest', 'Bumper harvest',        '🌾', 'land', '{"farm": 0.55, "drink": 0.85}', 24, 48, 2, array['meadow','highland','fen','crystal'], true,
   'The barns cannot hold it all. Farm goods are cheap and the brewers are busy.', 3),
  ('locusts',        'Locust swarm',          '🦗', 'land', '{"farm": 2.2, "herbal": 1.3}', 18, 40, 1, array['desert','meadow','ash','highland'], true,
   'A cloud of locusts strips the fields bare in an afternoon.', 4),
  ('flood',          'Floods',                '🌊', 'land', '{"farm": 1.6, "timber": 1.3, "craft": 1.2}', 18, 48, 2, array['fen','coast','meadow','storm'], true,
   'The rivers burst their banks. Fields and workshops stand under water.', 5),
  ('sea_storms',     'Storms at sea',         '⛈', 'land', '{"sea": 1.9}', 12, 36, 2, array['coast','storm','ice'], true,
   'No boat has left harbour for days. Fish and salt are hard to find.', 6),
  ('rich_catch',     'Rich catch',            '🐟', 'land', '{"sea": 0.55}', 12, 36, 2, array['coast','storm','fen','ice'], true,
   'The shoals came close to shore. Nets come up full and fish is cheap.', 7),
  ('wildfire',       'Wildfire',              '🔥', 'land', '{"timber": 1.9, "herbal": 1.5, "beast": 1.3}', 18, 48, 2, array['highland','wither','fungal','storm','ash'], true,
   'Fire runs through the woods. Timber and wild herbs are scarce.', 8),
  ('hard_frost',     'Hard frost',            '❄', 'land', '{"farm": 1.5, "fuel": 1.8}', 24, 60, 2, array['ice','highland','mountain','crystal'], true,
   'An early frost. Every hearth burns day and night and the late crops are lost.', 9),
  ('plague',         'Plague',                '☠', 'land', '{"herbal": 2.5, "farm": 1.3, "beast": 0.8, "luxury": 0.7}', 36, 96, 1, null, true,
   'Sickness spreads from house to house. Healers'' goods sell at any price; nobody buys finery.', 10),
  ('murrain',        'Cattle murrain',        '🐄', 'land', '{"beast": 2.0}', 24, 60, 1, array['meadow','highland','fen','desert'], true,
   'The herds are dying of a wasting sickness. Meat, hides and wool are dear.', 11),
  ('landslide',      'Landslide',             '⛰', 'land', '{"mine": 1.5, "timber": 1.3, "craft": 1.2}', 18, 48, 1, array['mountain','highland','crystal'], true,
   'Half a hillside came down on the road. Carts go the long way round.', 12),
  ('earthquake',     'Earthquake',            '🌋', 'land', '{"mine": 1.6, "craft": 1.6, "timber": 1.4}', 18, 48, 1, array['volcano','cavern','mountain','crystal'], true,
   'The ground shook for a night. Workshops are rebuilding and the deep shafts are shut.', 13),
  ('ashfall',        'Ashfall',               '🌫', 'land', '{"farm": 1.7, "fuel": 0.7}', 18, 48, 1, array['volcano','ash'], true,
   'The mountain woke and grey ash covers the fields. Sulphur and coal are lying everywhere.', 14),
  ('sandstorm',      'Sandstorm',             '🏜', 'land', '{"luxury": 1.5, "drink": 1.4}', 12, 36, 2, array['desert'], true,
   'A wall of sand closed the desert roads. Caravans wait it out.', 15),
  ('fen_fever',      'Fen fever',             '🤒', 'land', '{"herbal": 2.0}', 24, 60, 1, array['fen','fog','fungal'], true,
   'A marsh fever lays the villages low. Every herb and remedy is in demand.', 16),
  ('heatwave',       'Heatwave',              '🥵', 'land', '{"drink": 1.7, "farm": 1.3}', 18, 48, 2, array['desert','meadow','volcano','ash'], true,
   'A blazing summer week. Everyone wants something to drink.', 17),
  ('herb_bloom',     'Herb bloom',            '🌿', 'land', '{"herbal": 0.55}', 18, 48, 2, array['fen','fungal','meadow','highland','fog'], true,
   'The hills are thick with flowering herbs. Herbalists can barely carry it all.', 18),
  ('spore_bloom',    'Spore bloom',           '🍄', 'land', '{"herbal": 0.6, "farm": 1.4}', 18, 48, 1, array['fungal','cavern','fog'], true,
   'The great caps released their spores. Fungi everywhere; the crops are choked.', 19),
  ('beast_migration','Beasts on the move',    '🦌', 'land', '{"beast": 0.6}', 18, 48, 1, array['highland','ice','storm','wither','meadow'], true,
   'Great herds are crossing the land. Hunters bring in more meat and hides than they can sell.', 20),
  ('new_vein',       'New vein struck',       '⛏', 'post', '{"mine": 0.55}', 18, 48, 2, array['mountain','cavern','crystal','volcano','highland'], true,
   'Miners struck a rich new vein. Ore and metal are cheap here.', 21),
  ('mine_collapse',  'Mine collapse',         '🪨', 'post', '{"mine": 2.2, "fuel": 1.4}', 18, 48, 2, array['mountain','cavern','crystal','volcano','highland','ash'], true,
   'The main shaft caved in. Rescue work goes on and nothing comes up.', 22),
  ('avalanche',      'Avalanche',             '🏔', 'post', '{"timber": 1.6, "fuel": 1.6}', 12, 36, 1, array['ice','mountain','crystal'], true,
   'Snow buried the road to the woodlots. Firewood is running short.', 23),
  ('wolves',         'Wolves at the farms',   '🐺', 'post', '{"beast": 1.7, "farm": 1.2}', 12, 36, 2, null, true,
   'Wolves come down at night and take the sheep. Farmers stay in after dark.', 24),
  ('bear_raids',     'Bears in the orchards', '🐻', 'post', '{"farm": 1.6}', 12, 36, 1, array['highland','wither','fungal','mountain','storm'], true,
   'Bears are raiding the orchards and the beehives. The harvest is half what it was.', 25),
  ('rats',           'Rats in the granary',   '🐀', 'post', '{"farm": 1.7}', 12, 36, 2, null, true,
   'Rats got into the granary. What was not eaten was spoiled.', 26),
  -- People
  ('bandits',        'Bandits on the roads',  '🗡', 'land', '{"craft": 1.4, "luxury": 1.6, "drink": 1.3}', 18, 48, 2, null, false,
   'Robbers hold the roads. Few carts get through, and they charge for the danger.', 30),
  ('smugglers',      'Smugglers'' glut',      '🏴', 'land', '{"luxury": 0.6, "drink": 0.7}', 18, 48, 1, array['coast','fog','storm','fen','desert'], false,
   'Smuggled wine and silks flood the back rooms. Nobody asks where they came from.', 31),
  ('shipyard',       'Shipyard orders',       '⚓', 'land', '{"timber": 1.7, "craft": 1.3}', 24, 72, 1, array['coast','storm'], false,
   'The shipwrights are laying down new hulls and buy every beam they can find.', 32),
  ('festival',       'Harvest festival',      '🎉', 'post', '{"drink": 2.0, "farm": 1.3, "luxury": 1.3}', 12, 36, 2, null, false,
   'Lanterns, music and dancing in the square. The taverns cannot pour fast enough.', 33),
  ('wedding',        'A noble wedding',       '💍', 'post', '{"luxury": 2.2, "drink": 1.6}', 12, 36, 1, null, false,
   'A lord''s daughter is to be married here. Silk, spice and wine are wanted by the cartload.', 34),
  ('pilgrims',       'Pilgrims pass through', '🕯', 'post', '{"farm": 1.4, "herbal": 1.4, "drink": 1.3}', 12, 36, 1, null, false,
   'A long column of pilgrims stops for the night. They need bread, beds and remedies.', 35),
  ('garrison',       'Garrison marches in',   '🛡', 'post', '{"farm": 1.5, "beast": 1.5, "craft": 1.5}', 18, 48, 1, null, false,
   'Soldiers are quartered here. The quartermaster buys food, leather and tools.', 36),
  ('strike',         'Craftsmen strike',      '✊', 'post', '{"craft": 1.8}', 12, 36, 1, null, false,
   'The smiths and potters have downed tools over unpaid wages.', 37),
  ('caravan_in',     'A great caravan',       '🐫', 'post', '{"luxury": 0.6, "craft": 0.75}', 12, 30, 2, null, false,
   'A long merchant caravan just arrived and is selling off its loads cheap.', 38),
  ('warehouse_fire', 'Warehouse fire',        '🧯', 'post', '{"craft": 1.6, "timber": 1.5}', 12, 36, 1, null, false,
   'The big warehouse burned down with everything in it.', 39),
  ('sour_batch',     'Sour brew',             '🍺', 'post', '{"drink": 1.8}', 12, 36, 1, null, false,
   'The whole season''s brew went sour. The taverns are begging for ale.', 40),
  ('tannery',        'A new tannery',         '🧵', 'post', '{"beast": 1.4, "craft": 0.8}', 24, 60, 1, null, false,
   'A tannery opened outside the walls. It buys hides and turns out cheap wares.', 41),
  ('haunting',       'The dead walk',         '👻', 'post', '{"farm": 1.4, "herbal": 1.6}', 12, 36, 1, array['wither','fog','ash','fen'], false,
   'Something walks the fields at night. Nobody will go out to work, and holy herbs are in demand.', 42),
  ('dragon',         'Dragon sighted',        '🐉', 'land', '{"beast": 1.5, "farm": 1.3, "luxury": 1.2}', 12, 36, 1, array['volcano','mountain','ash','highland','crystal'], false,
   'A dragon was seen over the hills. Herdsmen keep their beasts indoors.', 43),
  -- Crowns
  ('royal_feast',    'Royal feast days',      '👑', 'nation', '{"luxury": 1.4, "drink": 1.3}', 36, 72, 1, null, false,
   'The crown declares feast days across the realm. Everyone wants wine and finery.', 50),
  ('war_levy',       'War levy',              '⚔', 'nation', '{"beast": 1.3, "mine": 1.3, "farm": 1.2}', 48, 96, 1, null, false,
   'The crown is gathering supplies for the front: meat, leather, iron and grain.', 51),
  ('luxury_tax',     'Tax on luxuries',       '📜', 'nation', '{"luxury": 1.35}', 48, 96, 1, null, false,
   'A new royal tax on silk, spice, dyes and glass.', 52),
  ('embargo',        'Border tolls raised',   '🚧', 'nation', '{"sea": 1.3, "luxury": 1.3, "craft": 1.2}', 48, 96, 1, null, false,
   'The crown raised its border tolls. Foreign goods cost more everywhere.', 53),
  ('good_year',      'A year of plenty',      '🍀', 'nation', '{"farm": 0.85, "craft": 0.9, "drink": 0.9}', 48, 96, 1, null, false,
   'Peace on the roads and full barns. Prices ease all over the realm.', 54),
  ('coin_scare',     'Clipped coin scare',    '🪙', 'nation', '{"mine": 1.25, "luxury": 0.8}', 36, 72, 1, null, false,
   'Clipped coins are going round. People trust metal more than gold and stop buying finery.', 55)
on conflict (id) do update set name = excluded.name, icon = excluded.icon, scope = excluded.scope, effects = excluded.effects,
  hours_min = excluded.hours_min, hours_max = excluded.hours_max, weight = excluded.weight, terrains = excluded.terrains,
  nature = excluded.nature, blurb = excluded.blurb, sort = excluded.sort;

-- ---------------------------------------------------------------------------------------------------------------
-- The dials
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.trade_events_target() returns int language sql immutable as $$ select 22 $$;
create or replace function public.trade_nation_range(out lo numeric, out hi numeric) language sql immutable as $$ select 0.75::numeric, 1.35::numeric $$;

-- The event factor for one goods group at one post: every live event on the post, its land or its crown.
create or replace function public.trade_event_mult(p_zone text, p_grp text) returns numeric
language sql stable security definer set search_path = public as $$
  select greatest(0.4, least(3, coalesce(exp(sum(ln(greatest(0.05, 1 + ((k.effects ->> p_grp)::numeric - 1) * e.power)))), 1)))::numeric
    from public.trade_events e
    join public.trade_event_kinds k on k.id = e.kind
    cross join (select z.region, coalesce(g.side, 'free') side from public.zones z join public.regions g on g.id = z.region where z.id = p_zone) w
   where e.ends_at > now() and e.starts_at <= now() and k.effects ? p_grp
     and (e.zone = p_zone or e.region = w.region or e.side = w.side)
$$;

-- The place an event strikes, by name.
create or replace function public.trade_event_place(e public.trade_events) returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select name from public.zones where id = e.zone), (select name from public.regions where id = e.region),
                  (select name from public.sides where id = e.side), case when e.side = 'free' then 'the free lands' end, '?')
$$;

-- Start up to p_n new events. Quiet = no announcements, and they start part way through (the first fill).
create or replace function public.trade_spawn(p_n int, p_quiet boolean default false) returns int
language plpgsql volatile security definer set search_path = public as $$
declare k public.trade_event_kinds; e public.trade_events; made int := 0; i int; v_zone text; v_region text; v_side text; hrs numeric; off interval;
begin
  for i in 1 .. greatest(0, coalesce(p_n, 0)) loop
    select * into k from public.trade_event_kinds order by -ln(1 - random()) / weight limit 1;
    v_zone := null; v_region := null; v_side := null;
    if k.scope = 'post' then
      select tp.zone, z.region into v_zone, v_region
        from public.trade_posts tp join public.zones z on z.id = tp.zone join public.regions g on g.id = z.region
       where (k.terrains is null or g.terrain = any (k.terrains))
         and (select count(*) from public.trade_events x where x.ends_at > now() and (x.zone = tp.zone or x.region = z.region)) < 2
       order by random() limit 1;
      v_region := null;
    elsif k.scope = 'land' then
      select g.id into v_region
        from public.regions g
       where exists (select 1 from public.trade_posts tp join public.zones z on z.id = tp.zone where z.region = g.id)
         and (k.terrains is null or g.terrain = any (k.terrains))
         and (select count(*) from public.trade_events x left join public.zones xz on xz.id = x.zone
               where x.ends_at > now() and (x.region = g.id or xz.region = g.id)) < 2
       order by random() limit 1;
    else
      select s.id into v_side
        from (select id from public.sides union all select 'free') s
       where not exists (select 1 from public.trade_events x where x.ends_at > now() and x.side = s.id)
       order by random() limit 1;
    end if;
    continue when v_zone is null and v_region is null and v_side is null;
    hrs := k.hours_min + random() * (k.hours_max - k.hours_min);
    off := case when p_quiet then make_interval(secs => hrs * 3600 * random() * 0.6) else interval '0' end;
    insert into public.trade_events (kind, zone, region, side, power, starts_at, ends_at)
    values (k.id, v_zone, v_region, v_side, round((0.8 + random() * 0.4)::numeric, 2), now() - off, now() - off + make_interval(secs => hrs * 3600))
    returning * into e;
    made := made + 1;
    if not p_quiet and (k.scope = 'nation' or (k.scope = 'land' and random() < 0.4)) then
      perform public.system_chat(format('Trade news from %s: %s.', public.trade_event_place(e), k.name));
    end if;
  end loop;
  return made;
end $$;

-- Kingdom prices take a small random step, pulled back towards their usual level.
create or replace function public.trade_drift() returns void
language sql volatile security definer set search_path = public as $$
  update public.trade_nation n
     set mult = round(greatest(r.lo, least(r.hi, n.mult + 0.25 * (coalesce(n.base, 1) - n.mult) + (random()::numeric - 0.5) * 0.12)), 2),
         moved_at = now()
    from public.trade_nation_range() r
$$;

-- The hourly job: old events go, new ones start, and every 6 hours kingdom prices move.
create or replace function public.trade_tick() returns void
language plpgsql volatile security definer set search_path = public as $$
declare live int;
begin
  delete from public.trade_events where ends_at < now() - interval '3 days';
  select count(*) into live from public.trade_events where ends_at > now();
  if live < public.trade_events_target() then
    perform public.trade_spawn(least(3, public.trade_events_target() - live) - case when random() < 0.3 then 1 else 0 end);
  end if;
  if extract(hour from now() at time zone 'utc')::int % 6 = 0 then perform public.trade_drift(); end if;
end $$;

-- One event as the client sees it (effects at this event's strength).
create or replace function public.trade_event_json(e public.trade_events) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', e.id, 'kind', k.id, 'name', k.name, 'icon', k.icon, 'blurb', k.blurb, 'scope', k.scope,
           'natural', k.nature, 'zone', e.zone, 'region', coalesce(e.region, z.region), 'side', e.side,
           'place', public.trade_event_place(e),
           'effects', (select jsonb_object_agg(f.key, round(1 + (f.value::numeric - 1) * e.power, 2)) from jsonb_each_text(k.effects) f),
           'starts_at', e.starts_at, 'ends_at', e.ends_at)
    from public.trade_event_kinds k left join public.zones z on z.id = e.zone
   where k.id = e.kind
$$;

-- The World news board: what is going on now, what just ended, and every crown's price levels.
create or replace function public.trade_news() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'now', now(),
    'events', coalesce((select jsonb_agg(public.trade_event_json(e) order by e.starts_at desc)
                          from public.trade_events e where e.ends_at > now() and e.starts_at <= now()), '[]'::jsonb),
    'past', coalesce((select jsonb_agg(x.j order by x.ends_at desc) from (
                        select public.trade_event_json(e) j, e.ends_at from public.trade_events e
                         where e.ends_at <= now() and e.ends_at > now() - interval '2 days' order by e.ends_at desc limit 12) x), '[]'::jsonb),
    'nation', coalesce((select jsonb_agg(jsonb_build_object('side', n.side, 'grp', n.grp, 'mult', n.mult, 'base', n.base) order by n.side, n.grp)
                          from public.trade_nation n), '[]'::jsonb),
    'moved_at', (select max(moved_at) from public.trade_nation))
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- The post's board shows the events on it, and each good's kingdom and event factors
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.trade_post() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; zid text; tp public.trade_posts; z public.zones; g public.regions; goods jsonb; seen jsonb; evs jsonb;
begin
  zid := public.trade_here(false);
  select * into c from public.characters where id = (public.my_character()).id;
  select * into tp from public.trade_posts where zone = zid;
  select * into z from public.zones where id = zid;
  select * into g from public.regions where id = z.region;
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', r.id, 'name', r.name, 'kind', r.kind, 'tier', r.tier, 'grp', x.grp, 'rel', x.rel, 'value', r.value,
           'ask', q.ask, 'bid', q.bid,
           'stock', round(greatest(0.5, least(2, power(2, -public.trade_pressure(zid, r.id)
                     / public.trade_appetite(tp.size, x.rel, public.level_tier(z.min_level))))), 2),
           'nat', round(coalesce((select n.mult from public.trade_nation n where n.side = coalesce(g.side, 'free') and n.grp = x.grp), 1), 2),
           'ev', round(public.trade_event_mult(zid, x.grp), 2),
           'have', coalesce((select cr.qty from public.character_resources cr where cr.character_id = c.id and cr.resource_id = r.id), 0)
         ) order by case x.rel when 'makes' then 0 when 'needs' then 1 else 2 end, r.trade_grp, r.tier, r.sort), '[]'::jsonb),
         coalesce(jsonb_object_agg(r.id, jsonb_build_array(q.ask, q.bid)), '{}'::jsonb)
    into goods, seen
    from public.trade_goods(zid) x
    join public.resources r on r.id = x.res
    cross join lateral public.trade_quote(zid, r.id, 1) q;
  select coalesce(jsonb_agg(public.trade_event_json(e) order by e.starts_at desc), '[]'::jsonb) into evs
    from public.trade_events e
   where e.ends_at > now() and e.starts_at <= now()
     and (e.zone = zid or e.region = z.region or e.side = coalesce(g.side, 'free'));
  insert into public.trade_ledger (character_id, zone, prices, seen_at) values (c.id, zid, seen, now())
  on conflict (character_id, zone) do update set prices = excluded.prices, seen_at = now();
  return jsonb_build_object('zone', zid, 'name', z.name, 'size', tp.size, 'land', g.name, 'side', coalesce(g.side, 'free'),
    'makes', to_jsonb(tp.makes), 'needs', to_jsonb(tp.needs),
    'free', greatest(0, public.res_cap(c.id) - public.res_used(c.id)), 'spread', public.trade_spread(),
    'goods', goods, 'events', evs);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Localization: event names and stories are content
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.tr_content_rows()',
  $a$    union all select 'Professions', blurb, 'Charter perk: ' || name from public.charter_nodes$a$,
  $b$    union all select 'Professions', blurb, 'Charter perk: ' || name from public.charter_nodes
    union all select 'Places', name, 'World event: ' || id from public.trade_event_kinds
    union all select 'Places', blurb, 'World event: ' || name from public.trade_event_kinds$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Grants, the hourly job and the first events
-- ---------------------------------------------------------------------------------------------------------------
revoke all on function public.trade_spawn(int, boolean), public.trade_drift(), public.trade_tick(),
  public.trade_event_place(public.trade_events), public.trade_event_json(public.trade_events) from public, anon, authenticated;
revoke all on function public.trade_news() from public;
grant execute on function public.trade_news() to anon, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'tv-trade-tick';
    perform cron.schedule('tv-trade-tick', '7 * * * *', 'select public.trade_tick()');
  end if;
end $$;

select public.trade_spawn(18, true) where not exists (select 1 from public.trade_events where ends_at > now());

-- ---- Ukrainian (written by scripts/l10n0199/gen.mjs) ----
-- Interface, patch notes and journal lines (34)
with t(k, uk, src) as (values
  ('World news', 'Світові новини', 'World news'),
  ('📰 World news', '📰 Світові новини', '📰 World news'),
  ('Events', 'Події', 'Events'),
  ('Kingdom prices', 'Ціни королівств', 'Kingdom prices'),
  ('Droughts, plagues, festivals and royal decrees move prices at the trade posts they touch, for some hours or a few days. A trader who hears the news first sells where goods are dear and buys where they are cheap.', 'Посухи, мор, свята й королівські укази змінюють ціни на торгових постах, яких вони торкаються, на кілька годин або днів. Купець, що першим почув новину, продає там, де товар дорогий, і купує там, де він дешевий.', 'Droughts, plagues, festivals and royal decrees move prices at the trade posts they touch, for some hours or a few days. A trader who hears the news first sells where goods are dear and buys where they are cheap.'),
  ('All quiet on the roads.', 'На дорогах усе спокійно.', 'All quiet on the roads.'),
  ('Just over', 'Щойно скінчилися', 'Just over'),
  ('Every crown has its own price level for each kind of goods. It drifts a little every 6 hours and is always pulled back towards the usual. Shown: the dearest and cheapest goods in each realm, against the middle price.', 'Кожна корона має власний рівень цін на кожен вид товарів. Що 6 годин він трохи зсувається і завжди тягнеться назад до звичного. Показано найдорожчі й найдешевші товари кожного королівства відносно середньої ціни.', 'Every crown has its own price level for each kind of goods. It drifts a little every 6 hours and is always pulled back towards the usual. Shown: the dearest and cheapest goods in each realm, against the middle price.'),
  ('dear:', 'дорого:', 'dear:'),
  ('cheap:', 'дешево:', 'cheap:'),
  ('Across a kingdom', 'По всьому королівству', 'Across a kingdom'),
  ('In a land', 'В одній землі', 'In a land'),
  ('At one trade post', 'На одному торговому посту', 'At one trade post'),
  ('🏳 Lands under no crown', '🏳 Землі без корони', '🏳 Lands under no crown'),
  ('less than an hour', 'менше години', 'less than an hour'),
  ('{0} days', '{0} дн.', '{0} days'),
  (' (across the kingdom)', ' (по всьому королівству)', ' (across the kingdom)'),
  (' (across this land)', ' (по всій цій землі)', ' (across this land)'),
  ('{0} Ends in {1}.', '{0} Скінчиться за {1}.', '{0} Ends in {1}.'),
  ('World events here make this dearer', 'Світові події роблять цей товар тут дорожчим', 'World events here make this dearer'),
  ('▲ events', '▲ події', '▲ events'),
  ('World events here make this cheaper', 'Світові події роблять цей товар тут дешевшим', 'World events here make this cheaper'),
  ('▼ events', '▼ події', '▼ events'),
  ('<strong>World events</strong>: droughts, floods, plague, mine collapses, wolves at the farms, storms at sea, festivals, noble weddings, bandits, royal taxes and more (45 kinds). Each strikes one trade post, a whole land or a whole kingdom for some hours to a few days and makes some kinds of goods dearer or cheaper there; several events add up, but never past three times or below 0.4 times the price. About twenty are going on at any time.', '<strong>Світові події</strong>: посухи, повені, мор, обвали шахт, вовки на фермах, шторми на морі, свята, шляхетні весілля, розбійники, королівські податки та інше (45 видів). Кожна вражає один торговий пост, цілу землю або ціле королівство на кілька годин чи днів і робить певні види товарів там дорожчими або дешевшими; кілька подій складаються, але ціна ніколи не стає більшою за втричі чи меншою за 0,4 від звичайної. Водночас триває близько двадцяти подій.', '<strong>World events</strong>: droughts, floods, plague, mine collapses, wolves at the farms, storms at sea, festivals, noble weddings, bandits, royal taxes and more (45 kinds). Each strikes one trade post, a whole land or a whole kingdom for some hours to a few days and makes some kinds of goods dearer or cheaper there; several events add up, but never past three times or below 0.4 times the price. About twenty are going on at any time.'),
  ('<strong>Kingdom prices</strong> drift a little every 6 hours, always pulled back towards each crown''s usual level (from 0.75 to 1.35 times the middle price).', '<strong>Ціни королівств</strong> що 6 годин трохи зсуваються і завжди тягнуться назад до звичного рівня кожної корони (від 0,75 до 1,35 середньої ціни).', '<strong>Kingdom prices</strong> drift a little every 6 hours, always pulled back towards each crown''s usual level (from 0.75 to 1.35 times the middle price).'),
  ('<strong>World news</strong> (📰 on the world map, or a tab of any trade post) lists every event, where it is, how it moves prices and when it ends, and each kingdom''s dearest and cheapest goods. Lands with an event show its sign on the map, and a post marks goods that events made dearer (▲) or cheaper (▼). Kingdom-wide events are also announced in the System channel.', '<strong>Світові новини</strong> (📰 на мапі світу або вкладка будь-якого торгового посту) показують кожну подію, де вона, як змінює ціни і коли скінчиться, а також найдорожчі й найдешевші товари кожного королівства. Землі з подією мають її знак на мапі, а пост позначає товари, які події зробили дорожчими (▲) чи дешевшими (▼). Події на все королівство також оголошуються в системному каналі.', '<strong>World news</strong> (📰 on the world map, or a tab of any trade post) lists every event, where it is, how it moves prices and when it ends, and each kingdom''s dearest and cheapest goods. Lands with an event show its sign on the map, and a post marks goods that events made dearer (▲) or cheaper (▼). Kingdom-wide events are also announced in the System channel.'),
  ('Prices that move', 'Ціни, що рухаються', 'Prices that move'),
  ('Prices now move. Droughts, floods, plague, mine collapses, wolves at the farms, storms at sea, festivals, noble weddings, bandits on the roads, royal taxes and more: 45 kinds of world events strike one trade post, a whole land or a whole kingdom for some hours to a few days, and make some goods dearer or cheaper there.', 'Ціни тепер рухаються. Посухи, повені, мор, обвали шахт, вовки на фермах, шторми на морі, свята, шляхетні весілля, розбійники на дорогах, королівські податки та інше: 45 видів світових подій вражають один торговий пост, цілу землю або ціле королівство на кілька годин чи днів і роблять певні товари там дорожчими або дешевшими.', 'Prices now move. Droughts, floods, plague, mine collapses, wolves at the farms, storms at sea, festivals, noble weddings, bandits on the roads, royal taxes and more: 45 kinds of world events strike one trade post, a whole land or a whole kingdom for some hours to a few days, and make some goods dearer or cheaper there.'),
  ('About twenty events are going on at any time. Kingdom-wide events and some land events are announced in the System channel.', 'Водночас триває близько двадцяти подій. Події на все королівство й частина подій у землях оголошуються в системному каналі.', 'About twenty events are going on at any time. Kingdom-wide events and some land events are announced in the System channel.'),
  ('Each kingdom''s price levels drift a little every 6 hours and are always pulled back towards the usual.', 'Рівні цін кожного королівства що 6 годин трохи зсуваються і завжди тягнуться назад до звичних.', 'Each kingdom''s price levels drift a little every 6 hours and are always pulled back towards the usual.'),
  ('World news (📰 on the world map, and a tab of every trade post) lists what is happening where, how each event moves prices and when it ends, plus each kingdom''s dearest and cheapest goods. Lands with an event show its sign on the map.', 'Світові новини (📰 на мапі світу та вкладка кожного торгового посту) показують, що і де відбувається, як кожна подія змінює ціни і коли скінчиться, а також найдорожчі й найдешевші товари кожного королівства. Землі з подією мають її знак на мапі.', 'World news (📰 on the world map, and a tab of every trade post) lists what is happening where, how each event moves prices and when it ends, plus each kingdom''s dearest and cheapest goods. Lands with an event show its sign on the map.'),
  ('A trade post shows the events that touch it, and marks goods that events made dearer (▲) or cheaper (▼).', 'Торговий пост показує події, що його торкаються, і позначає товари, які події зробили дорожчими (▲) чи дешевшими (▼).', 'A trade post shows the events that touch it, and marks goods that events made dearer (▲) or cheaper (▼).'),
  ('Trade news from {0}: {1}.', 'Торгові новини ({0}): {1}.', 'Trade news from {0}: {1}.'),
  ('the free lands', 'вільні землі', 'the free lands')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.26.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (92)
with t(k, uk, src) as (values
  ('Drought', 'Посуха', 'Drought'),
  ('No rain for weeks. Wells run low and the fields crack; grain and ale are dear.', 'Тижнями без дощу. Колодязі мілішають, поля тріскаються; зерно й ель дорогі.', 'No rain for weeks. Wells run low and the fields crack; grain and ale are dear.'),
  ('Crop blight', 'Хвороба врожаю', 'Crop blight'),
  ('A grey rot spreads through the fields. Whatever grain was saved sells for double.', 'Сіра гниль розповзається полями. Вціліле зерно продають удвічі дорожче.', 'A grey rot spreads through the fields. Whatever grain was saved sells for double.'),
  ('Bumper harvest', 'Рясний урожай', 'Bumper harvest'),
  ('The barns cannot hold it all. Farm goods are cheap and the brewers are busy.', 'Комори не вміщають усього. Фермерські товари дешеві, а пивоварам вистачає роботи.', 'The barns cannot hold it all. Farm goods are cheap and the brewers are busy.'),
  ('Locust swarm', 'Сарана', 'Locust swarm'),
  ('A cloud of locusts strips the fields bare in an afternoon.', 'Хмара сарани за один день оголює поля.', 'A cloud of locusts strips the fields bare in an afternoon.'),
  ('Floods', 'Повені', 'Floods'),
  ('The rivers burst their banks. Fields and workshops stand under water.', 'Річки вийшли з берегів. Поля й майстерні стоять під водою.', 'The rivers burst their banks. Fields and workshops stand under water.'),
  ('Storms at sea', 'Шторми на морі', 'Storms at sea'),
  ('No boat has left harbour for days. Fish and salt are hard to find.', 'Кілька днів жоден човен не виходить із гавані. Рибу й сіль важко знайти.', 'No boat has left harbour for days. Fish and salt are hard to find.'),
  ('Rich catch', 'Багатий улов', 'Rich catch'),
  ('The shoals came close to shore. Nets come up full and fish is cheap.', 'Косяки підійшли до берега. Сіті повні, риба дешева.', 'The shoals came close to shore. Nets come up full and fish is cheap.'),
  ('Wildfire', 'Лісова пожежа', 'Wildfire'),
  ('Fire runs through the woods. Timber and wild herbs are scarce.', 'Вогонь біжить лісами. Деревини й диких трав бракує.', 'Fire runs through the woods. Timber and wild herbs are scarce.'),
  ('Hard frost', 'Лютий мороз', 'Hard frost'),
  ('An early frost. Every hearth burns day and night and the late crops are lost.', 'Ранній мороз. Кожне вогнище горить день і ніч, а пізній урожай загинув.', 'An early frost. Every hearth burns day and night and the late crops are lost.'),
  ('Plague', 'Мор', 'Plague'),
  ('Sickness spreads from house to house. Healers'' goods sell at any price; nobody buys finery.', 'Хвороба ходить від хати до хати. Товари цілителів продаються за будь-яку ціну; розкіш ніхто не купує.', 'Sickness spreads from house to house. Healers'' goods sell at any price; nobody buys finery.'),
  ('Cattle murrain', 'Падіж худоби', 'Cattle murrain'),
  ('The herds are dying of a wasting sickness. Meat, hides and wool are dear.', 'Стада гинуть від виснажливої хвороби. М''ясо, шкури й вовна дорогі.', 'The herds are dying of a wasting sickness. Meat, hides and wool are dear.'),
  ('Landslide', 'Зсув', 'Landslide'),
  ('Half a hillside came down on the road. Carts go the long way round.', 'Пів схилу сповзло на дорогу. Вози їдуть в обхід.', 'Half a hillside came down on the road. Carts go the long way round.'),
  ('Earthquake', 'Землетрус', 'Earthquake'),
  ('The ground shook for a night. Workshops are rebuilding and the deep shafts are shut.', 'Цілу ніч трусило землю. Майстерні відбудовуються, глибокі шахти закриті.', 'The ground shook for a night. Workshops are rebuilding and the deep shafts are shut.'),
  ('Ashfall', 'Попелопад', 'Ashfall'),
  ('The mountain woke and grey ash covers the fields. Sulphur and coal are lying everywhere.', 'Гора прокинулася, і сірий попіл вкрив поля. Сірка й вугілля лежать усюди.', 'The mountain woke and grey ash covers the fields. Sulphur and coal are lying everywhere.'),
  ('Sandstorm', 'Піщана буря', 'Sandstorm'),
  ('A wall of sand closed the desert roads. Caravans wait it out.', 'Стіна піску закрила пустельні дороги. Каравани перечікують.', 'A wall of sand closed the desert roads. Caravans wait it out.'),
  ('Fen fever', 'Болотяна гарячка', 'Fen fever'),
  ('A marsh fever lays the villages low. Every herb and remedy is in demand.', 'Болотяна гарячка валить села з ніг. Кожна трава й ліки в ціні.', 'A marsh fever lays the villages low. Every herb and remedy is in demand.'),
  ('Heatwave', 'Спека', 'Heatwave'),
  ('A blazing summer week. Everyone wants something to drink.', 'Палючий літній тиждень. Усі хочуть пити.', 'A blazing summer week. Everyone wants something to drink.'),
  ('Herb bloom', 'Цвітіння трав', 'Herb bloom'),
  ('The hills are thick with flowering herbs. Herbalists can barely carry it all.', 'Пагорби вкриті квітучими травами. Травники ледве все виносять.', 'The hills are thick with flowering herbs. Herbalists can barely carry it all.'),
  ('Spore bloom', 'Викид спор', 'Spore bloom'),
  ('The great caps released their spores. Fungi everywhere; the crops are choked.', 'Великі шапки викинули спори. Гриби всюди; посіви задушені.', 'The great caps released their spores. Fungi everywhere; the crops are choked.'),
  ('Beasts on the move', 'Звірі в дорозі', 'Beasts on the move'),
  ('Great herds are crossing the land. Hunters bring in more meat and hides than they can sell.', 'Великі стада перетинають землю. Мисливці приносять більше м''яса й шкур, ніж можуть продати.', 'Great herds are crossing the land. Hunters bring in more meat and hides than they can sell.'),
  ('New vein struck', 'Нова жила', 'New vein struck'),
  ('Miners struck a rich new vein. Ore and metal are cheap here.', 'Гірники натрапили на багату нову жилу. Руда й метал тут дешеві.', 'Miners struck a rich new vein. Ore and metal are cheap here.'),
  ('Mine collapse', 'Обвал шахти', 'Mine collapse'),
  ('The main shaft caved in. Rescue work goes on and nothing comes up.', 'Головна шахта обвалилася. Тривають рятувальні роботи, нагору нічого не піднімають.', 'The main shaft caved in. Rescue work goes on and nothing comes up.'),
  ('Avalanche', 'Лавина', 'Avalanche'),
  ('Snow buried the road to the woodlots. Firewood is running short.', 'Сніг засипав дорогу до лісосік. Дров бракує.', 'Snow buried the road to the woodlots. Firewood is running short.'),
  ('Wolves at the farms', 'Вовки на фермах', 'Wolves at the farms'),
  ('Wolves come down at night and take the sheep. Farmers stay in after dark.', 'Вночі спускаються вовки й тягають овець. Після заходу сонця фермери сидять удома.', 'Wolves come down at night and take the sheep. Farmers stay in after dark.'),
  ('Bears in the orchards', 'Ведмеді в садах', 'Bears in the orchards'),
  ('Bears are raiding the orchards and the beehives. The harvest is half what it was.', 'Ведмеді нищать сади й вулики. Урожай удвічі менший, ніж був.', 'Bears are raiding the orchards and the beehives. The harvest is half what it was.'),
  ('Rats in the granary', 'Щури в коморі', 'Rats in the granary'),
  ('Rats got into the granary. What was not eaten was spoiled.', 'Щури пробралися в комору. Що не з''їли, те зіпсували.', 'Rats got into the granary. What was not eaten was spoiled.'),
  ('Bandits on the roads', 'Розбійники на дорогах', 'Bandits on the roads'),
  ('Robbers hold the roads. Few carts get through, and they charge for the danger.', 'Розбійники тримають дороги. Мало який віз проходить, і за ризик правлять дорожче.', 'Robbers hold the roads. Few carts get through, and they charge for the danger.'),
  ('Smugglers'' glut', 'Контрабандний надлишок', 'Smugglers'' glut'),
  ('Smuggled wine and silks flood the back rooms. Nobody asks where they came from.', 'Контрабандне вино й шовк заповнили задні кімнати. Ніхто не питає, звідки вони.', 'Smuggled wine and silks flood the back rooms. Nobody asks where they came from.'),
  ('Shipyard orders', 'Замовлення верфі', 'Shipyard orders'),
  ('The shipwrights are laying down new hulls and buy every beam they can find.', 'Корабели закладають нові корпуси й скуповують кожну балку, яку знайдуть.', 'The shipwrights are laying down new hulls and buy every beam they can find.'),
  ('Harvest festival', 'Свято врожаю', 'Harvest festival'),
  ('Lanterns, music and dancing in the square. The taverns cannot pour fast enough.', 'Ліхтарі, музика й танці на площі. Корчми не встигають наливати.', 'Lanterns, music and dancing in the square. The taverns cannot pour fast enough.'),
  ('A noble wedding', 'Шляхетне весілля', 'A noble wedding'),
  ('A lord''s daughter is to be married here. Silk, spice and wine are wanted by the cartload.', 'Тут видають заміж доньку лорда. Шовк, прянощі й вино потрібні возами.', 'A lord''s daughter is to be married here. Silk, spice and wine are wanted by the cartload.'),
  ('Pilgrims pass through', 'Прочани йдуть повз', 'Pilgrims pass through'),
  ('A long column of pilgrims stops for the night. They need bread, beds and remedies.', 'Довга валка прочан зупиняється на ніч. Їм потрібні хліб, ліжка й ліки.', 'A long column of pilgrims stops for the night. They need bread, beds and remedies.'),
  ('Garrison marches in', 'Прибуває гарнізон', 'Garrison marches in'),
  ('Soldiers are quartered here. The quartermaster buys food, leather and tools.', 'Тут розквартирували солдатів. Інтендант купує їжу, шкіру й інструменти.', 'Soldiers are quartered here. The quartermaster buys food, leather and tools.'),
  ('Craftsmen strike', 'Страйк ремісників', 'Craftsmen strike'),
  ('The smiths and potters have downed tools over unpaid wages.', 'Ковалі й гончарі кинули роботу через невиплачену платню.', 'The smiths and potters have downed tools over unpaid wages.'),
  ('A great caravan', 'Великий караван', 'A great caravan'),
  ('A long merchant caravan just arrived and is selling off its loads cheap.', 'Щойно прибув довгий купецький караван і дешево розпродує вантажі.', 'A long merchant caravan just arrived and is selling off its loads cheap.'),
  ('Warehouse fire', 'Пожежа на складі', 'Warehouse fire'),
  ('The big warehouse burned down with everything in it.', 'Великий склад згорів разом з усім, що в ньому було.', 'The big warehouse burned down with everything in it.'),
  ('Sour brew', 'Скисле пиво', 'Sour brew'),
  ('The whole season''s brew went sour. The taverns are begging for ale.', 'Усе пиво за сезон скисло. Корчми благають про ель.', 'The whole season''s brew went sour. The taverns are begging for ale.'),
  ('A new tannery', 'Нова чинбарня', 'A new tannery'),
  ('A tannery opened outside the walls. It buys hides and turns out cheap wares.', 'За мурами відкрилася чинбарня. Вона скуповує шкури й випускає дешеві вироби.', 'A tannery opened outside the walls. It buys hides and turns out cheap wares.'),
  ('The dead walk', 'Мертві ходять', 'The dead walk'),
  ('Something walks the fields at night. Nobody will go out to work, and holy herbs are in demand.', 'Щось бродить полями вночі. Ніхто не виходить на роботу, а святі трави в ціні.', 'Something walks the fields at night. Nobody will go out to work, and holy herbs are in demand.'),
  ('Dragon sighted', 'Помічено дракона', 'Dragon sighted'),
  ('A dragon was seen over the hills. Herdsmen keep their beasts indoors.', 'Над пагорбами бачили дракона. Пастухи тримають худобу під дахом.', 'A dragon was seen over the hills. Herdsmen keep their beasts indoors.'),
  ('Royal feast days', 'Королівські бенкетні дні', 'Royal feast days'),
  ('The crown declares feast days across the realm. Everyone wants wine and finery.', 'Корона оголошує бенкетні дні по всьому королівству. Усі хочуть вина й розкоші.', 'The crown declares feast days across the realm. Everyone wants wine and finery.'),
  ('War levy', 'Воєнний збір', 'War levy'),
  ('The crown is gathering supplies for the front: meat, leather, iron and grain.', 'Корона збирає припаси для фронту: м''ясо, шкіру, залізо й зерно.', 'The crown is gathering supplies for the front: meat, leather, iron and grain.'),
  ('Tax on luxuries', 'Податок на розкіш', 'Tax on luxuries'),
  ('A new royal tax on silk, spice, dyes and glass.', 'Новий королівський податок на шовк, прянощі, барвники й скло.', 'A new royal tax on silk, spice, dyes and glass.'),
  ('Border tolls raised', 'Підвищено прикордонне мито', 'Border tolls raised'),
  ('The crown raised its border tolls. Foreign goods cost more everywhere.', 'Корона підвищила прикордонне мито. Чужоземні товари всюди дорожчають.', 'The crown raised its border tolls. Foreign goods cost more everywhere.'),
  ('A year of plenty', 'Рік достатку', 'A year of plenty'),
  ('Peace on the roads and full barns. Prices ease all over the realm.', 'Спокій на дорогах і повні комори. Ціни по всьому королівству м''якшають.', 'Peace on the roads and full barns. Prices ease all over the realm.'),
  ('Clipped coin scare', 'Паніка через обрізані монети', 'Clipped coin scare'),
  ('Clipped coins are going round. People trust metal more than gold and stop buying finery.', 'Ходять обрізані монети. Люди довіряють металу більше, ніж золоту, і перестають купувати розкіш.', 'Clipped coins are going round. People trust metal more than gold and stop buying finery.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.26.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
