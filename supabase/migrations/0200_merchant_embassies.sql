-- v0.26.8: Merchant Embassies. Re-runnable.
--
-- * A Merchant Embassy stands in the market square of the 7 capitals and the 3 continent ports. A hero of level 10
--   or more registers there as an independent merchant for 2,000 gold, once.
-- * Merchant ranks come from the gold a merchant has traded at trade posts (bought plus sold) and from contracts:
--   Peddler, Trader (25,000), Merchant (150,000), Master Merchant (750,000), Merchant Prince (4,000,000).
--   Each rank takes one point off the posts' 12% spread for that merchant (a Merchant Prince trades at 7%).
-- * Pack mounts, sold only at an Embassy and ridden only by merchants of their rank: Pack Mule, Ox Cart, Covered
--   Wagon and Merchant Caravan. They go in the Mount slot and add 4,000 to 60,000 units to the Resource Bag, but
--   every walk and road takes 15% to 60% longer.
-- * Hauling: a hero carrying more than 200 units of trade goods (the 16 bulk cargo goods) is loaded: no Auto-Battle,
--   no Group Auto-Battle, no dungeons, and 20% less XP until the load is down to 200.
-- * Contracts: each day an Embassy offers every merchant three deliveries (a load of one trade good to a named post,
--   within 48 hours). Delivering pays about 1.3 times the post's own price, and counts towards the merchant's rank.
--   One contract at a time, three a day.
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
-- Tables
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.merchants (
  character_id  uuid primary key references public.characters(id) on delete cascade,
  embassy       text not null,                -- the city where the hero registered
  volume        bigint not null default 0,    -- gold traded at posts + contract pay
  contracts     int not null default 0,       -- contracts delivered
  registered_at timestamptz not null default now()
);
alter table public.merchants enable row level security;
drop policy if exists "own merchant row" on public.merchants;
create policy "own merchant row" on public.merchants for select
  using (character_id in (select id from public.characters where user_id = auth.uid()));
grant select on public.merchants to authenticated;

create table if not exists public.merchant_ranks (
  rank    int primary key,
  name    text not null,
  volume  bigint not null,
  blurb   text not null
);
alter table public.merchant_ranks enable row level security;
drop policy if exists "content is public" on public.merchant_ranks;
create policy "content is public" on public.merchant_ranks for select using (true);
grant select on public.merchant_ranks to anon, authenticated;

insert into public.merchant_ranks (rank, name, volume, blurb) values
  (1, 'Peddler',         0,       'A pack, a mule and a licence from the Embassy.'),
  (2, 'Trader',          25000,   'Known at the posts along a few roads.'),
  (3, 'Merchant',        150000,  'Your wagons are expected in every market town.'),
  (4, 'Master Merchant', 750000,  'Factors in three kingdoms keep your books.'),
  (5, 'Merchant Prince', 4000000, 'Crowns borrow from you.')
on conflict (rank) do update set name = excluded.name, volume = excluded.volume, blurb = excluded.blurb;

-- Pack mounts: worn in the Mount slot like a horse, sold only at an Embassy.
create table if not exists public.pack_mounts (
  id         text primary key references public.item_templates(id) on delete cascade,
  rank       int not null,          -- merchant rank needed to ride it
  price      int not null,
  drag       numeric not null,      -- every walk and road takes this many times as long
  sort       int not null default 0
);
alter table public.pack_mounts enable row level security;
drop policy if exists "content is public" on public.pack_mounts;
create policy "content is public" on public.pack_mounts for select using (true);
grant select on public.pack_mounts to anon, authenticated;

create table if not exists public.merchant_contracts (
  id            bigserial primary key,
  character_id  uuid not null references public.characters(id) on delete cascade,
  offer         int not null,          -- which of the day's three offers (1..3)
  day           date not null,
  zone          text not null references public.zones(id) on delete cascade,
  res           text not null references public.resources(id) on delete cascade,
  qty           int not null,
  reward        int not null,
  taken_at      timestamptz not null default now(),
  expires_at    timestamptz not null,
  done_at       timestamptz,
  dropped       boolean not null default false,
  unique (character_id, day, offer)
);
create index if not exists merchant_contracts_open on public.merchant_contracts (character_id) where done_at is null and not dropped;
alter table public.merchant_contracts enable row level security;
drop policy if exists "own contracts" on public.merchant_contracts;
create policy "own contracts" on public.merchant_contracts for select
  using (character_id in (select id from public.characters where user_id = auth.uid()));
grant select on public.merchant_contracts to authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- Pack mounts (item templates copied from the Vale Cob, then set)
-- ---------------------------------------------------------------------------------------------------------------
insert into public.item_templates
select (x).* from (
  select jsonb_populate_record(t, jsonb_build_object(
           'id', p.id, 'name', p.name, 'rarity', p.rarity, 'min_level', p.lv, 'value', p.price / 4, 'flavor', p.flavor,
           'mount_speed', 0, 'capacity', p.slots, 'res_capacity', p.units)) x
    from public.item_templates t,
         (values ('pack_mule',   'Pack Mule',        'uncommon',  10, 4000,   6,  4000,  'Stubborn, sure-footed and happy to carry more than you would believe. Slow on every road.'),
                 ('ox_cart',     'Ox Cart',          'rare',      15, 30000,  8,  10000, 'Two patient oxen and a cart that creaks under a village''s harvest.'),
                 ('cov_wagon',   'Covered Wagon',    'epic',      25, 160000, 10, 25000, 'A tarred canvas roof over a whole shop''s worth of crates.'),
                 ('caravan',     'Merchant Caravan', 'legendary', 35, 900000, 12, 60000, 'Four wagons, eight beasts and two drovers who know every ford between the kingdoms.')
         ) p(id, name, rarity, lv, price, slots, units, flavor)
   where t.id = 'vale_cob'
) s
on conflict (id) do update set name = excluded.name, rarity = excluded.rarity, min_level = excluded.min_level, value = excluded.value,
  flavor = excluded.flavor, mount_speed = 0, capacity = excluded.capacity, res_capacity = excluded.res_capacity;

insert into public.pack_mounts (id, rank, price, drag, sort) values
  ('pack_mule', 1, 4000,   1.15, 1),
  ('ox_cart',   2, 30000,  1.25, 2),
  ('cov_wagon', 3, 160000, 1.40, 3),
  ('caravan',   4, 900000, 1.60, 4)
on conflict (id) do update set rank = excluded.rank, price = excluded.price, drag = excluded.drag, sort = excluded.sort;

-- ---------------------------------------------------------------------------------------------------------------
-- The Embassies: 7 capitals and the 3 continent ports, beside the Market
-- ---------------------------------------------------------------------------------------------------------------
alter table public.city_spots drop constraint if exists city_spots_kind_check;
alter table public.city_spots add constraint city_spots_kind_check check (kind = any (array['gate', 'quests', 'apothecary', 'smith', 'auction',
  'trainer', 'guild', 'stable', 'shop', 'craft', 'tavern', 'junk', 'master', 'grocer', 'kitchen', 'court', 'market', 'embassy']));
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select s.city || '_embassy', s.city, 'Merchant Embassy', 'embassy', 'envoy', s.area, s.x + 3, s.y - 3,
       'A tall house with the scales of the merchants'' league over the door. Register here as an independent merchant, buy pack beasts and take delivery contracts.', 21, null
  from public.city_spots s
 where s.kind = 'market'
   and (s.city in (select z.id from public.zones z join public.sides d on lower(d.capital) = lower(z.name) where z.city)
        or s.city in ('varrow_landing', 'dustwater', 'last_wharf'))
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- The dials
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.merchant_fee() returns int language sql immutable as $$ select 2000 $$;
create or replace function public.merchant_min_level() returns int language sql immutable as $$ select 10 $$;
create or replace function public.trade_load_limit() returns int language sql immutable as $$ select 200 $$;
create or replace function public.contract_hours() returns int language sql immutable as $$ select 48 $$;

-- A merchant's rank (0 = not a merchant).
create or replace function public.merchant_rank(cid uuid) returns int
language sql stable security definer set search_path = public as $$
  select coalesce((select max(r.rank) from public.merchants m join public.merchant_ranks r on r.volume <= m.volume
                    where m.character_id = cid), 0)
$$;

-- The spread a hero trades at: 12%, one point less per merchant rank.
create or replace function public.trade_my_spread(cid uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select greatest(0.02, public.trade_spread() - 0.01 * public.merchant_rank(cid))
$$;

create or replace function public.trade_cargo_units(cid uuid) returns int
language sql stable security definer set search_path = public as $$
  select coalesce(sum(cr.qty), 0)::int from public.character_resources cr join public.resources r on r.id = cr.resource_id
   where cr.character_id = cid and r.kind = 'cargo'
$$;

create or replace function public.trade_loaded(cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.trade_cargo_units(cid) > public.trade_load_limit()
$$;

-- How much longer every walk and road takes on the pack mount the hero rides (1 = none).
create or replace function public.pack_drag(cid uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce((select pm.drag from public.inventory i join public.pack_mounts pm on pm.id = i.item_id
                    where i.character_id = cid and i.equipped limit 1), 1)
$$;

create or replace function public.merchant_credit(cid uuid, p_gold bigint) returns void
language sql volatile security definer set search_path = public as $$
  update public.merchants set volume = volume + greatest(0, p_gold) where character_id = cid
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- Prices at a merchant's own spread
-- ---------------------------------------------------------------------------------------------------------------
drop function if exists public.trade_quote(text, text, int);
create or replace function public.trade_quote(p_zone text, p_res text, p_qty int default 1, p_spread numeric default null, out ask int, out bid int)
language plpgsql stable security definer set search_path = public as $$
declare r public.resources; tp public.trade_posts; n numeric := greatest(1, coalesce(p_qty, 1)); sp numeric := coalesce(p_spread, public.trade_spread());
begin
  select * into r from public.resources where id = p_res;
  select * into tp from public.trade_posts where zone = p_zone;
  if r.id is null or tp.zone is null then return; end if;
  ask := ceil(greatest(public.trade_mid(p_zone, p_res, -(n - 1) / 2.0) * (1 + sp), r.value * 1.1))::int;
  bid := greatest(1, floor(public.trade_mid(p_zone, p_res, (n - 1) / 2.0) * (1 - sp)))::int;
  -- In a city the Grocer sells farm food at 2x its value: the market never pays near that.
  if tp.size = 'city' and exists (select 1 from public.ingredients g where g.id = p_res and g.source = 'farm') then
    bid := least(bid, floor(r.value * 1.8)::int);
  end if;
  bid := least(bid, ask - 1);
end $$;
revoke all on function public.trade_quote(text, text, int, numeric) from public, anon, authenticated;

-- The active contract as the client sees it.
create or replace function public.contract_json(k public.merchant_contracts) returns jsonb
language sql stable security definer set search_path = public as $$
  select case when k.id is null then null else jsonb_build_object('id', k.id, 'offer', k.offer, 'zone', k.zone, 'zone_name', z.name, 'region', z.region,
           'land', g.name, 'res', k.res, 'res_name', r.name, 'qty', k.qty, 'reward', k.reward, 'expires_at', k.expires_at) end
    from public.zones z join public.regions g on g.id = z.region, public.resources r
   where z.id = k.zone and r.id = k.res
$$;

create or replace function public.contract_open(cid uuid) returns public.merchant_contracts
language sql stable security definer set search_path = public as $$
  select * from public.merchant_contracts where character_id = cid and done_at is null and not dropped and expires_at > now()
   order by id desc limit 1
$$;

-- The post's board, at the hero's own spread, with the contract and the load.
create or replace function public.trade_post() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; zid text; tp public.trade_posts; z public.zones; g public.regions; goods jsonb; seen jsonb; evs jsonb; sp numeric;
begin
  zid := public.trade_here(false);
  select * into c from public.characters where id = (public.my_character()).id;
  sp := public.trade_my_spread(c.id);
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
    cross join lateral public.trade_quote(zid, r.id, 1, sp) q;
  select coalesce(jsonb_agg(public.trade_event_json(e) order by e.starts_at desc), '[]'::jsonb) into evs
    from public.trade_events e
   where e.ends_at > now() and e.starts_at <= now()
     and (e.zone = zid or e.region = z.region or e.side = coalesce(g.side, 'free'));
  insert into public.trade_ledger (character_id, zone, prices, seen_at) values (c.id, zid, seen, now())
  on conflict (character_id, zone) do update set prices = excluded.prices, seen_at = now();
  return jsonb_build_object('zone', zid, 'name', z.name, 'size', tp.size, 'land', g.name, 'side', coalesce(g.side, 'free'),
    'makes', to_jsonb(tp.makes), 'needs', to_jsonb(tp.needs),
    'free', greatest(0, public.res_cap(c.id) - public.res_used(c.id)), 'spread', sp,
    'goods', goods, 'events', evs,
    'rank', public.merchant_rank(c.id), 'cargo', public.trade_cargo_units(c.id), 'load_limit', public.trade_load_limit(),
    'contract', public.contract_json(public.contract_open(c.id)));
end $$;

-- Buy p_qty of a good from the post where the hero stands. Returns the gold paid.
create or replace function public.trade_buy(p_res text, p_qty int) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; zid text; r public.resources; n int := least(greatest(coalesce(p_qty, 0), 0), 1000); q record; cost bigint;
begin
  zid := public.trade_here(true);
  select * into c from public.characters where id = (public.my_character()).id;
  select * into r from public.resources where id = p_res;
  if r.id is null or not exists (select 1 from public.trade_goods(zid) x where x.res = p_res) then
    raise exception 'This post does not deal in that' using detail = public.err_ev('e_trade_not_here', '[]'::jsonb);
  end if;
  n := least(n, greatest(0, public.res_cap(c.id) - public.res_used(c.id)));
  if n <= 0 then raise exception 'Your Resource Bag is full' using detail = public.err_ev('e_resource_bag_full', '[]'::jsonb); end if;
  select * into q from public.trade_quote(zid, p_res, n, public.trade_my_spread(c.id));
  cost := q.ask::bigint * n;
  if c.gold < cost then raise exception 'It costs % gold', cost using detail = public.err_ev('e_costs_gold', jsonb_build_array(cost)); end if;
  update public.characters set gold = gold - cost where id = c.id;
  perform public.res_add(c.id, p_res, n);
  insert into public.trade_stock (zone, res, pressure, at) values (zid, p_res, -n, now())
  on conflict (zone, res) do update set pressure = public.trade_pressure(zid, p_res) - n, at = now();
  if (select city from public.zones where id = zid) then perform public.city_tax(c.id, cost, 'shop_tax'); end if;
  perform public.merchant_credit(c.id, cost);
  perform public.write_log(c.id, 'info', format('You buy %s × %s for %s gold.', n, r.name, cost));
  return cost;
end $$;

-- Sell p_qty of a good to the post where the hero stands. Returns the gold received.
create or replace function public.trade_sell(p_res text, p_qty int) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; zid text; r public.resources; n int := least(greatest(coalesce(p_qty, 0), 0), 1000); have int; q record; got bigint;
begin
  zid := public.trade_here(true);
  select * into c from public.characters where id = (public.my_character()).id;
  select * into r from public.resources where id = p_res;
  if r.id is null or not exists (select 1 from public.trade_goods(zid) x where x.res = p_res) then
    raise exception 'This post does not deal in that' using detail = public.err_ev('e_trade_not_here', '[]'::jsonb);
  end if;
  select qty into have from public.character_resources where character_id = c.id and resource_id = p_res;
  n := least(n, coalesce(have, 0));
  if n <= 0 then raise exception 'You have none to sell' using detail = public.err_ev('e_trade_none', '[]'::jsonb); end if;
  select * into q from public.trade_quote(zid, p_res, n, public.trade_my_spread(c.id));
  got := q.bid::bigint * n;
  perform public.res_take(c.id, p_res, n);
  update public.characters set gold = gold + got where id = c.id;
  insert into public.trade_stock (zone, res, pressure, at) values (zid, p_res, n, now())
  on conflict (zone, res) do update set pressure = public.trade_pressure(zid, p_res) + n, at = now();
  perform public.merchant_credit(c.id, got);
  perform public.write_log(c.id, 'info', format('You sell %s × %s for %s gold.', n, r.name, got));
  return got;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- The Embassy
-- ---------------------------------------------------------------------------------------------------------------
-- Today's three contract offers for a merchant: a load of one trade good to a post near the hero's level.
create or replace function public.contract_offers(cid uuid) returns table (offer int, zone text, res text, qty int, reward int)
language sql stable security definer set search_path = public as $$
  with h as (
    select c.id, c.level, public.merchant_rank(c.id) rk, (now() at time zone 'Europe/Kyiv')::date d
      from public.characters c where c.id = cid
  ), dests as (
    select tp.zone, row_number() over (order by abs(hashtext(h.id::text || h.d::text || tp.zone)), tp.zone) n
      from public.trade_posts tp join public.zones z on z.id = tp.zone, h
     where z.min_level between h.level - 12 and h.level + 4 and tp.size <> 'city'
  )
  select o.n::int, d.zone, g.res,
         (20 + 15 * h.rk + abs(hashtext(h.id::text || h.d::text || o.n)) % 30)::int,
         ceil(public.trade_mid(d.zone, g.res, 0) * 1.3 * (20 + 15 * h.rk + abs(hashtext(h.id::text || h.d::text || o.n)) % 30))::int
    from h cross join generate_series(1, 3) o(n)
    join dests d on d.n = o.n
    cross join lateral (
      select x.res from public.trade_goods(d.zone) x join public.resources r on r.id = x.res
       where r.kind = 'cargo' order by (x.rel = 'needs') desc, abs(hashtext(x.res || h.d::text)) limit 1) g
$$;

create or replace function public.embassy_state() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; m public.merchants; rk int; v_day date := (now() at time zone 'Europe/Kyiv')::date;
begin
  c := public.city_require('embassy', 'envoy');
  select * into m from public.merchants where character_id = c.id;
  rk := public.merchant_rank(c.id);
  return jsonb_build_object(
    'merchant', m.character_id is not null, 'fee', public.merchant_fee(), 'min_level', public.merchant_min_level(),
    'rank', rk, 'volume', coalesce(m.volume, 0), 'contracts_done', coalesce(m.contracts, 0),
    'embassy', (select name from public.zones where id = m.embassy),
    'spread', public.trade_my_spread(c.id), 'load_limit', public.trade_load_limit(), 'cargo', public.trade_cargo_units(c.id),
    'ranks', (select jsonb_agg(jsonb_build_object('rank', r.rank, 'name', r.name, 'volume', r.volume, 'blurb', r.blurb) order by r.rank) from public.merchant_ranks r),
    'mounts', (select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'flavor', t.flavor, 'min_level', t.min_level, 'rank', p.rank,
                 'price', p.price, 'drag', p.drag, 'units', t.res_capacity, 'slots', t.capacity,
                 'owned', exists (select 1 from public.inventory i where i.character_id = c.id and i.item_id = t.id)) order by p.sort)
                 from public.pack_mounts p join public.item_templates t on t.id = p.id),
    'offers', case when m.character_id is null then '[]'::jsonb else coalesce((
                 select jsonb_agg(jsonb_build_object('offer', o.offer, 'zone', o.zone, 'zone_name', z.name, 'region', z.region, 'land', g.name,
                          'res', o.res, 'res_name', r.name, 'qty', o.qty, 'reward', o.reward,
                          'taken', exists (select 1 from public.merchant_contracts k where k.character_id = c.id and k.day = v_day and k.offer = o.offer))
                          order by o.offer)
                   from public.contract_offers(c.id) o join public.zones z on z.id = o.zone join public.regions g on g.id = z.region
                   join public.resources r on r.id = o.res), '[]'::jsonb) end,
    'contract', public.contract_json(public.contract_open(c.id)),
    'hours', public.contract_hours());
end $$;

create or replace function public.embassy_register() returns void
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.city_require('embassy', 'envoy');
  if exists (select 1 from public.merchants where character_id = c.id) then
    raise exception 'You are already a registered merchant' using detail = public.err_ev('e_merchant_already', '[]'::jsonb);
  end if;
  if c.level < public.merchant_min_level() then
    raise exception 'You need level % to register as a merchant', public.merchant_min_level()
      using detail = public.err_ev('e_merchant_level', jsonb_build_array(public.merchant_min_level()));
  end if;
  if c.gold < public.merchant_fee() then
    raise exception 'It costs % gold', public.merchant_fee() using detail = public.err_ev('e_costs_gold', jsonb_build_array(public.merchant_fee()));
  end if;
  update public.characters set gold = gold - public.merchant_fee() where id = c.id;
  insert into public.merchants (character_id, embassy) values (c.id, c.location);
  perform public.write_log(c.id, 'info', format('You sign the Embassy''s ledger and pay %s gold. You are now a Peddler of the merchants'' league.', public.merchant_fee()));
end $$;

create or replace function public.embassy_buy_mount(p_id text) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; p public.pack_mounts; t public.item_templates; worn boolean; inv_id bigint;
begin
  c := public.city_require('embassy', 'envoy');
  select * into p from public.pack_mounts where id = p_id;
  select * into t from public.item_templates where id = p_id;
  if p.id is null then raise exception 'There is no such pack beast' using detail = public.err_ev('e_merchant_no_mount', '[]'::jsonb); end if;
  if public.merchant_rank(c.id) < p.rank then
    raise exception 'Only a merchant of rank % may drive the %', (select name from public.merchant_ranks where rank = p.rank), t.name
      using detail = public.err_ev('e_merchant_rank', jsonb_build_array((select name from public.merchant_ranks where rank = p.rank), t.name));
  end if;
  if c.level < t.min_level then raise exception 'You need level % to ride the %', t.min_level, t.name using detail = public.err_ev('e_need_level_ride', jsonb_build_array(t.min_level, t.name)); end if;
  if c.gold < p.price then raise exception 'It costs % gold', p.price using detail = public.err_ev('e_costs_gold', jsonb_build_array(p.price)); end if;
  worn := exists (select 1 from public.inventory i join public.item_templates it on it.id = i.item_id
                   where i.character_id = c.id and i.equipped and it.slot = 'mount');
  if worn and public.bag_used(c.id) >= public.bag_capacity(c.id) then
    raise exception 'Your bag is full. Make room for the % first, or take off your horse', t.name using detail = public.err_ev('e_bag_full_make_room', jsonb_build_array(t.name));
  end if;
  update public.characters set gold = gold - p.price where id = c.id;
  insert into public.inventory (character_id, item_id, equipped) values (c.id, t.id, not worn) returning id into inv_id;
  perform public.write_log(c.id, 'info', case when worn
    then format('You bought the %s for %s gold. It waits in your bag: equip it in your Mount slot on the Hero tab.', t.name, p.price)
    else format('You bought the %s for %s gold and harnessed it. Your Resource Bag holds %s more units, but every road takes longer.', t.name, p.price, t.res_capacity) end);
  return inv_id;
end $$;

create or replace function public.contract_take(p_offer int) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; o record; v_day date := (now() at time zone 'Europe/Kyiv')::date; k public.merchant_contracts;
begin
  c := public.city_require('embassy', 'envoy');
  if not exists (select 1 from public.merchants where character_id = c.id) then
    raise exception 'Register as a merchant first' using detail = public.err_ev('e_merchant_not', '[]'::jsonb);
  end if;
  if (public.contract_open(c.id)).id is not null then
    raise exception 'Finish or give up your contract first' using detail = public.err_ev('e_contract_open', '[]'::jsonb);
  end if;
  select * into o from public.contract_offers(c.id) x where x.offer = p_offer;
  if o.zone is null or exists (select 1 from public.merchant_contracts x where x.character_id = c.id and x.day = v_day and x.offer = p_offer) then
    raise exception 'That contract is no longer on offer' using detail = public.err_ev('e_contract_gone', '[]'::jsonb);
  end if;
  insert into public.merchant_contracts (character_id, offer, day, zone, res, qty, reward, expires_at)
  values (c.id, p_offer, v_day, o.zone, o.res, o.qty, o.reward, now() + make_interval(hours => public.contract_hours()))
  returning * into k;
  return public.contract_json(k);
end $$;

create or replace function public.contract_drop() returns void
language plpgsql volatile security definer set search_path = public as $$
declare cid uuid := (select id from public.my_character());
begin
  update public.merchant_contracts set dropped = true where id = (public.contract_open(cid)).id;
end $$;

-- Hand the contract's load over at its post (anywhere in the village, or the city's Market).
create or replace function public.contract_deliver() returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; zid text; k public.merchant_contracts; have int;
begin
  zid := public.trade_here(true);
  select * into c from public.characters where id = (public.my_character()).id;
  k := public.contract_open(c.id);
  if k.id is null then raise exception 'You have no open contract' using detail = public.err_ev('e_contract_none', '[]'::jsonb); end if;
  if k.zone <> zid then
    raise exception 'This load is wanted at %', (select name from public.zones where id = k.zone)
      using detail = public.err_ev('e_contract_not_here', jsonb_build_array((select name from public.zones where id = k.zone)));
  end if;
  select qty into have from public.character_resources where character_id = c.id and resource_id = k.res;
  if coalesce(have, 0) < k.qty then
    raise exception 'You carry % of the % asked', coalesce(have, 0), k.qty
      using detail = public.err_ev('e_contract_short', jsonb_build_array(coalesce(have, 0), k.qty));
  end if;
  perform public.res_take(c.id, k.res, k.qty);
  update public.characters set gold = gold + k.reward where id = c.id;
  update public.merchant_contracts set done_at = now() where id = k.id;
  update public.merchants set volume = volume + k.reward, contracts = contracts + 1 where character_id = c.id;
  perform public.write_log(c.id, 'info', format('Contract delivered: %s × %s at %s. You are paid %s gold.',
    k.qty, (select name from public.resources where id = k.res), (select name from public.zones where id = zid), k.reward));
  return k.reward;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Hooks: slow pack beasts, the load, and who may ride what
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.mount_speed(uuid)',
  $a$select 1 - 1 / (1 + public.mount_bonus(cid))$a$,
  $b$select case when public.pack_drag(cid) > 1 then 1 - public.pack_drag(cid) else 1 - 1 / (1 + public.mount_bonus(cid)) end$b$);
select pg_temp.patch('public.mount_road_speed(uuid)',
  $a$select 1 - 1 / (1 + public.mount_road_mult() * public.mount_bonus(cid))$a$,
  $b$select case when public.pack_drag(cid) > 1 then 1 - public.pack_drag(cid) else 1 - 1 / (1 + public.mount_road_mult() * public.mount_bonus(cid)) end$b$);

select pg_temp.patch('public.start_auto(text)',
  $a$res := public.start_auto_v0215(p_monster);$a$,
  $b$if public.trade_loaded(cid) then  /* v0268 hauling */
          raise exception 'You are hauling trade goods. Sell or drop the load to % units first', public.trade_load_limit()
            using detail = public.err_ev('e_trade_loaded', jsonb_build_array(public.trade_load_limit()));
        end if;
        res := public.start_auto_v0215(p_monster);$b$);
select pg_temp.patch('public.party_auto_start(text,jsonb)',
  $a$res := public.party_auto_start_v0215(p_monster, p_opts);$a$,
  $b$if public.trade_loaded(cid) then  /* v0268 hauling */
          raise exception 'You are hauling trade goods. Sell or drop the load to % units first', public.trade_load_limit()
            using detail = public.err_ev('e_trade_loaded', jsonb_build_array(public.trade_load_limit()));
        end if;
        res := public.party_auto_start_v0215(p_monster, p_opts);$b$);

select pg_temp.patch('public.travel(text)',
  $a$  if not public.dungeon_way_open(c.id, z.id) then   /* v02210 dungeons */$a$,
  $b$  if z.dungeon is not null and public.trade_loaded(c.id) then  /* v0268 hauling */
    raise exception 'No cart goes down a dungeon stair. Leave the load (% units at most) first', public.trade_load_limit()
      using detail = public.err_ev('e_trade_loaded_dungeon', jsonb_build_array(public.trade_load_limit()));
  end if;
  if not public.dungeon_way_open(c.id, z.id) then   /* v02210 dungeons */$b$);
select pg_temp.patch('public.plan_walk(text[])',
  $a$    if not public.dungeon_way_open(c.id, nxt) then   /* v02210 dungeons */$a$,
  $b$    if public.trade_loaded(c.id) and exists (select 1 from public.zones dz where dz.id = nxt and dz.dungeon is not null) then  /* v0268 hauling */
      raise exception 'No cart goes down a dungeon stair. Leave the load (% units at most) first', public.trade_load_limit()
        using detail = public.err_ev('e_trade_loaded_dungeon', jsonb_build_array(public.trade_load_limit()));
    end if;
    if not public.dungeon_way_open(c.id, nxt) then   /* v02210 dungeons */$b$);

select pg_temp.patch('public.give_xp(uuid,integer)',
  $a$r := public.give_xp_v0206(cid, amount);$a$,
  $b$r := public.give_xp_v0206(cid, case when amount > 0 and public.trade_loaded(cid) then greatest(1, (amount * 0.8)::int) else amount end);  /* v0268 hauling */$b$);

select pg_temp.patch('public.equip_item(bigint,text)',
  $a$perform public.equip_item_v0206(p_inventory_id, p_slot);$a$,
  $b$if exists (select 1 from public.inventory i join public.pack_mounts pm on pm.id = i.item_id  /* v0268 pack mounts */
                    where i.id = p_inventory_id and i.character_id = cid and pm.rank > public.merchant_rank(cid)) then
          raise exception 'Only a merchant of rank % may drive the %',
            (select r.name from public.inventory i join public.pack_mounts pm on pm.id = i.item_id join public.merchant_ranks r on r.rank = pm.rank where i.id = p_inventory_id),
            (select t.name from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = p_inventory_id)
            using detail = public.err_ev('e_merchant_rank', jsonb_build_array(
              (select r.name from public.inventory i join public.pack_mounts pm on pm.id = i.item_id join public.merchant_ranks r on r.rank = pm.rank where i.id = p_inventory_id),
              (select t.name from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = p_inventory_id)));
        end if;
        perform public.equip_item_v0206(p_inventory_id, p_slot);$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Localization: ranks are content
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.tr_content_rows()',
  $a$    union all select 'Places', blurb, 'World event: ' || name from public.trade_event_kinds$a$,
  $b$    union all select 'Places', blurb, 'World event: ' || name from public.trade_event_kinds
    union all select 'Hero & races', name, 'Merchant rank' from public.merchant_ranks
    union all select 'Hero & races', blurb, 'Merchant rank: ' || name from public.merchant_ranks$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------------------------------------------
revoke all on function public.merchant_rank(uuid), public.trade_my_spread(uuid), public.trade_cargo_units(uuid), public.trade_loaded(uuid),
  public.pack_drag(uuid), public.merchant_credit(uuid, bigint), public.contract_json(public.merchant_contracts), public.contract_open(uuid),
  public.contract_offers(uuid) from public, anon, authenticated;
revoke all on function public.embassy_state(), public.embassy_register(), public.embassy_buy_mount(text), public.contract_take(int),
  public.contract_drop(), public.contract_deliver() from public, anon;
grant execute on function public.embassy_state(), public.embassy_register(), public.embassy_buy_mount(text), public.contract_take(int),
  public.contract_drop(), public.contract_deliver() to authenticated;

-- ---- Ukrainian (written by scripts/l10n0200/gen.mjs) ----
-- Interface, patch notes and journal lines (55)
with t(k, uk, src) as (values
  ('the envoy of the merchants'' league', 'посол купецької ліги', 'the envoy of the merchants'' league'),
  ('🏛 Merchant Embassy', '🏛 Купецьке посольство', '🏛 Merchant Embassy'),
  ('The merchants'' league keeps its books here. Registered merchants trade at every post at a narrower margin, rise in rank as their trade grows, may buy pack beasts that carry thousands of units, and take delivery contracts. The price of a pack beast: every road is slower, and with more than {0} units of trade goods in your bag you cannot use Auto-Battle or enter dungeons, and you earn 20% less XP from fights.', 'Тут купецька ліга веде свої книги. Зареєстровані купці торгують на кожному посту з меншою націнкою, ростуть у ранзі разом зі своєю торгівлею, можуть купити в''ючних тварин, що несуть тисячі одиниць, і брати контракти на доставку. Ціна в''ючної тварини: кожна дорога повільніша, а з понад {0} одиницями торгових товарів у торбі ви не можете вмикати автобій чи заходити в підземелля й отримуєте на 20% менше досвіду з боїв.', 'The merchants'' league keeps its books here. Registered merchants trade at every post at a narrower margin, rise in rank as their trade grows, may buy pack beasts that carry thousands of units, and take delivery contracts. The price of a pack beast: every road is slower, and with more than {0} units of trade goods in your bag you cannot use Auto-Battle or enter dungeons, and you earn 20% less XP from fights.'),
  ('Sign the ledger', 'Підписати книгу', 'Sign the ledger'),
  ('Registration costs {0} gold and needs level {1}. You start as a {2} and trade at a {3} margin instead of {4}.', 'Реєстрація коштує {0} золота і потребує рівня {1}. Ви починаєте рангом «{2}» і торгуєте з націнкою {3} замість {4}.', 'Registration costs {0} gold and needs level {1}. You start as a {2} and trade at a {3} margin instead of {4}.'),
  ('Register ({0} gold)', 'Зареєструватися ({0} золота)', 'Register ({0} gold)'),
  ('{0} contracts · margin {1}', 'контрактів: {0} · націнка {1}', '{0} contracts · margin {1}'),
  ('Trade volume: {0} gold', 'Обіг торгівлі: {0} золота', 'Trade volume: {0} gold'),
  ('Next rank: {0} at {1} gold', 'Наступний ранг: {0} при {1} золота', 'Next rank: {0} at {1} gold'),
  ('Every gold you pay or take at a trade post, and every contract you deliver, counts.', 'Зараховується кожна монета, яку ви платите чи отримуєте на торговому посту, і кожен доставлений контракт.', 'Every gold you pay or take at a trade post, and every contract you deliver, counts.'),
  ('Ranks', 'Ранги', 'Ranks'),
  ('{0} gold traded', '{0} золота обігу', '{0} gold traded'),
  ('on registering', 'під час реєстрації', 'on registering'),
  ('{0} · margin {1}', '{0} · націнка {1}', '{0} · margin {1}'),
  ('Delivery contracts', 'Контракти на доставку', 'Delivery contracts'),
  ('Pays {0} gold on delivery', 'Платить {0} золота після доставки', 'Pays {0} gold on delivery'),
  ('Ends in {0}', 'Скінчиться за {0}', 'Ends in {0}'),
  ('Buy the goods at any trade post, carry them there and hand them over at its trade post.', 'Купіть товар на будь-якому торговому посту, довезіть його туди й здайте на тамтешньому торговому посту.', 'Buy the goods at any trade post, carry them there and hand them over at its trade post.'),
  ('Give it up', 'Відмовитися', 'Give it up'),
  ('Three offers a day, one at a time. Each pays well over what the goods would sell for at the post. You have {0} hours to deliver.', 'Три пропозиції на день, по одній за раз. Кожна платить значно більше, ніж за товар дали б на посту. На доставку маєте {0} год.', 'Three offers a day, one at a time. Each pays well over what the goods would sell for at the post. You have {0} hours to deliver.'),
  ('to {0} · {1}', 'до: {0} · {1}', 'to {0} · {1}'),
  ('Pays {0} gold', 'Платить {0} золота', 'Pays {0} gold'),
  ('taken today', 'взято сьогодні', 'taken today'),
  ('No posts near your level to send you to.', 'Немає постів біля вашого рівня, куди можна вас послати.', 'No posts near your level to send you to.'),
  ('Pack beasts', 'В''ючні тварини', 'Pack beasts'),
  ('Worn in the Mount slot instead of a horse. They add to your Resource Bag, not your gear bag.', 'Займають слот верхівця замість коня. Збільшують торбу ресурсів, а не сумку зі спорядженням.', 'Worn in the Mount slot instead of a horse. They add to your Resource Bag, not your gear bag.'),
  ('level {0} · {1}', 'рівень {0} · {1}', 'level {0} · {1}'),
  ('Resource Bag +{0} · roads {1}% slower', 'Торба ресурсів +{0} · дороги на {1}% повільніші', 'Resource Bag +{0} · roads {1}% slower'),
  ('owned', 'є у вас', 'owned'),
  ('You are now a Peddler of the merchants'' league.', 'Тепер ви коробейник купецької ліги.', 'You are now a Peddler of the merchants'' league.'),
  ('You trade here as a registered merchant.', 'Ви торгуєте тут як зареєстрований купець.', 'You trade here as a registered merchant.'),
  ('🐂 You haul {0} units of trade goods (over {1}): no Auto-Battle, no dungeons, and 20% less XP from fights until you sell down.', '🐂 Ви везете {0} одиниць торгових товарів (понад {1}): без автобою, без підземель і на 20% менше досвіду з боїв, доки не розпродасте вантаж.', '🐂 You haul {0} units of trade goods (over {1}): no Auto-Battle, no dungeons, and 20% less XP from fights until you sell down.'),
  ('Contract: {0} × {1} to {2} for {3} gold.', 'Контракт: {0} × {1} до {2} за {3} золота.', 'Contract: {0} × {1} to {2} for {3} gold.'),
  ('You carry {0} of {1}.', 'У вас {0} з {1}.', 'You carry {0} of {1}.'),
  ('Wanted at {0} ({1}).', 'Чекають у {0} ({1}).', 'Wanted at {0} ({1}).'),
  ('Deliver', 'Доставити', 'Deliver'),
  ('Contract delivered. You are paid {0} gold.', 'Контракт виконано. Вам заплатили {0} золота.', 'Contract delivered. You are paid {0} gold.'),
  ('<strong>The spread</strong>: a post sells 12% above its price and buys 12% below it (registered merchants get a narrower margin, see below), so buying and selling in the same place always loses gold. It never sells for less than 1.1 times what the Junk Dealer pays. Profit comes only from carrying goods to where they are wanted.', '<strong>Націнка</strong>: пост продає на 12% дорожче за свою ціну і купує на 12% дешевше (зареєстровані купці мають меншу націнку, див. нижче), тож купівля й продаж в одному місці завжди в збиток. Пост ніколи не продає дешевше, ніж за 1,1 від ціни лахмітника. Прибуток дає лише перевезення товару туди, де він потрібен.', '<strong>The spread</strong>: a post sells 12% above its price and buys 12% below it (registered merchants get a narrower margin, see below), so buying and selling in the same place always loses gold. It never sells for less than 1.1 times what the Junk Dealer pays. Profit comes only from carrying goods to where they are wanted.'),
  ('<strong>World events</strong>: droughts, floods, plague, mine collapses, wolves at the farms, storms at sea, festivals, noble weddings, bandits, royal taxes and more (46 kinds). Each strikes one trade post, a whole land or a whole kingdom for some hours to a few days and makes some kinds of goods dearer or cheaper there; several events add up, but never past three times or below 0.4 times the price. About twenty are going on at any time.', '<strong>Світові події</strong>: посухи, повені, мор, обвали шахт, вовки на фермах, шторми на морі, свята, шляхетні весілля, розбійники, королівські податки та інше (46 видів). Кожна вражає один торговий пост, цілу землю або ціле королівство на кілька годин чи днів і робить певні види товарів там дорожчими або дешевшими; кілька подій складаються, але ціна ніколи не стає більшою за втричі чи меншою за 0,4 від звичайної. Водночас триває близько двадцяти подій.', '<strong>World events</strong>: droughts, floods, plague, mine collapses, wolves at the farms, storms at sea, festivals, noble weddings, bandits, royal taxes and more (46 kinds). Each strikes one trade post, a whole land or a whole kingdom for some hours to a few days and makes some kinds of goods dearer or cheaper there; several events add up, but never past three times or below 0.4 times the price. About twenty are going on at any time.'),
  ('🏛 Merchant Embassies', '🏛 Купецькі посольства', '🏛 Merchant Embassies'),
  ('<strong>Where</strong>: every kingdom''s capital, Ashcross, and the three continent ports (Varrow Landing, Dustwater, Last Wharf) have a Merchant Embassy in the market district.', '<strong>Де</strong>: столиця кожного королівства, Ешкрос і три порти континентів (Варровська Пристань, Пилова Вода, Остання Пристань) мають Купецьке посольство в торговому кварталі.', '<strong>Where</strong>: every kingdom''s capital, Ashcross, and the three continent ports (Varrow Landing, Dustwater, Last Wharf) have a Merchant Embassy in the market district.'),
  ('<strong>Registering</strong> costs 2,000 gold and needs level 10. You become a <strong>Peddler</strong> of the merchants'' league.', '<strong>Реєстрація</strong> коштує 2 000 золота і потребує 10 рівня. Ви стаєте <strong>коробейником</strong> купецької ліги.', '<strong>Registering</strong> costs 2,000 gold and needs level 10. You become a <strong>Peddler</strong> of the merchants'' league.'),
  ('<strong>Ranks</strong> grow with your trade volume: every gold you pay or take at a trade post and every contract you deliver counts. Peddler (on registering), Trader (25,000), Merchant (150,000), Master Merchant (750,000), Merchant Prince (4,000,000). Each rank takes one point off the post''s margin: 11% for a Peddler down to 7% for a Merchant Prince, instead of 12%.', '<strong>Ранги</strong> ростуть разом з обігом: зараховується кожна монета, яку ви платите чи отримуєте на торговому посту, і кожен доставлений контракт. Коробейник (під час реєстрації), Торговець (25 000), Купець (150 000), Майстер-купець (750 000), Купецький князь (4 000 000). Кожен ранг знімає один відсоток з націнки посту: 11% для коробейника і до 7% для купецького князя замість 12%.', '<strong>Ranks</strong> grow with your trade volume: every gold you pay or take at a trade post and every contract you deliver counts. Peddler (on registering), Trader (25,000), Merchant (150,000), Master Merchant (750,000), Merchant Prince (4,000,000). Each rank takes one point off the post''s margin: 11% for a Peddler down to 7% for a Merchant Prince, instead of 12%.'),
  ('<strong>Pack beasts</strong> are sold only at an Embassy and worn in the Mount slot instead of a horse. They add to your Resource Bag but make every road slower: Pack Mule (Peddler, level 10, 4,000 gold) +4,000 units, 15% slower; Ox Cart (Trader, level 15, 30,000) +10,000, 25% slower; Covered Wagon (Merchant, level 25, 160,000) +25,000, 40% slower; Merchant Caravan (Master Merchant, level 35, 900,000) +60,000, 60% slower. Only a merchant of the right rank can harness one.', '<strong>В''ючних тварин</strong> продають лише в посольстві, і вони займають слот верхівця замість коня. Вони збільшують торбу ресурсів, але кожна дорога стає повільнішою: в''ючний мул (коробейник, 10 рівень, 4 000 золота) +4 000 одиниць, на 15% повільніше; воловий віз (торговець, 15 рівень, 30 000) +10 000, на 25% повільніше; критий фургон (купець, 25 рівень, 160 000) +25 000, на 40% повільніше; купецький караван (майстер-купець, 35 рівень, 900 000) +60 000, на 60% повільніше. Запрягти їх може лише купець потрібного рангу.', '<strong>Pack beasts</strong> are sold only at an Embassy and worn in the Mount slot instead of a horse. They add to your Resource Bag but make every road slower: Pack Mule (Peddler, level 10, 4,000 gold) +4,000 units, 15% slower; Ox Cart (Trader, level 15, 30,000) +10,000, 25% slower; Covered Wagon (Merchant, level 25, 160,000) +25,000, 40% slower; Merchant Caravan (Master Merchant, level 35, 900,000) +60,000, 60% slower. Only a merchant of the right rank can harness one.'),
  ('<strong>Hauling</strong>: with more than 200 units of trade goods (the 16 bulk goods) in your Resource Bag you cannot start Auto-Battle or enter a dungeon, and you earn 20% less XP from fights. Sell down to fight freely again.', '<strong>Перевезення</strong>: з понад 200 одиницями торгових товарів (16 оптових товарів) у торбі ресурсів ви не можете вмикати автобій чи заходити в підземелля й отримуєте на 20% менше досвіду з боїв. Розпродайте вантаж, щоб знову битися вільно.', '<strong>Hauling</strong>: with more than 200 units of trade goods (the 16 bulk goods) in your Resource Bag you cannot start Auto-Battle or enter a dungeon, and you earn 20% less XP from fights. Sell down to fight freely again.'),
  ('<strong>Delivery contracts</strong>: each day the Embassy offers a merchant three contracts: a load of one trade good to a village or town near your level. Take one at a time and deliver it within 48 hours at that place''s trade post (press Deliver). A contract pays about 1.3 times the goods'' price there, well over what they would sell for, and counts towards your rank. You can give one up at any time.', '<strong>Контракти на доставку</strong>: щодня посольство пропонує купцеві три контракти: вантаж одного торгового товару до села чи містечка біля вашого рівня. Беріть по одному й доставляйте протягом 48 годин на торговий пост того місця (кнопка «Доставити»). Контракт платить близько 1,3 ціни товару там, значно більше, ніж за нього дали б, і зараховується до вашого рангу. Відмовитися можна будь-коли.', '<strong>Delivery contracts</strong>: each day the Embassy offers a merchant three contracts: a load of one trade good to a village or town near your level. Take one at a time and deliver it within 48 hours at that place''s trade post (press Deliver). A contract pays about 1.3 times the goods'' price there, well over what they would sell for, and counts towards your rank. You can give one up at any time.'),
  ('The merchants'' league', 'Купецька ліга', 'The merchants'' league'),
  ('Merchant Embassies open in every capital, Ashcross and the three continent ports. Register there as a merchant (level 10, 2,000 gold) and you trade at every post at a narrower margin.', 'Купецькі посольства відкрилися в кожній столиці, Ешкросі й трьох портах континентів. Зареєструйтеся там як купець (10 рівень, 2 000 золота), і ви торгуватимете на кожному посту з меншою націнкою.', 'Merchant Embassies open in every capital, Ashcross and the three continent ports. Register there as a merchant (level 10, 2,000 gold) and you trade at every post at a narrower margin.'),
  ('Five merchant ranks, from Peddler to Merchant Prince, rise with your trade volume. Each rank takes one more point off the margin (11% down to 7%).', 'П''ять купецьких рангів, від коробейника до купецького князя, ростуть разом з обігом. Кожен ранг знімає ще один відсоток націнки (від 11% до 7%).', 'Five merchant ranks, from Peddler to Merchant Prince, rise with your trade volume. Each rank takes one more point off the margin (11% down to 7%).'),
  ('Pack beasts, sold only at an Embassy: the Pack Mule, Ox Cart, Covered Wagon and Merchant Caravan add 4,000 to 60,000 units to your Resource Bag, but make every road 15% to 60% slower. Each needs a merchant rank.', 'В''ючні тварини, що продаються лише в посольстві: в''ючний мул, воловий віз, критий фургон і купецький караван додають від 4 000 до 60 000 одиниць до торби ресурсів, але роблять кожну дорогу на 15–60% повільнішою. Кожна потребує купецького рангу.', 'Pack beasts, sold only at an Embassy: the Pack Mule, Ox Cart, Covered Wagon and Merchant Caravan add 4,000 to 60,000 units to your Resource Bag, but make every road 15% to 60% slower. Each needs a merchant rank.'),
  ('Hauling more than 200 units of trade goods means no Auto-Battle, no dungeons and 20% less XP from fights until you sell down.', 'Понад 200 одиниць торгових товарів у торбі означають: без автобою, без підземель і на 20% менше досвіду з боїв, доки не розпродасте вантаж.', 'Hauling more than 200 units of trade goods means no Auto-Battle, no dungeons and 20% less XP from fights until you sell down.'),
  ('Delivery contracts: three offers a day, one at a time, a load of trade goods to a village near your level within 48 hours. They pay well over the goods'' price and count towards your rank. The trade post shows your contract and a Deliver button.', 'Контракти на доставку: три пропозиції на день, по одній за раз, вантаж торгових товарів до села біля вашого рівня протягом 48 годин. Вони платять значно більше за ціну товару й зараховуються до рангу. Торговий пост показує ваш контракт і кнопку «Доставити».', 'Delivery contracts: three offers a day, one at a time, a load of trade goods to a village near your level within 48 hours. They pay well over the goods'' price and count towards your rank. The trade post shows your contract and a Deliver button.'),
  ('Contract delivered: {0} × {1} at {2}. You are paid {3} gold.', 'Контракт виконано: {0} × {1} у {2}. Вам заплатили {3} золота.', 'Contract delivered: {0} × {1} at {2}. You are paid {3} gold.'),
  ('You bought the {0} for {1} gold and harnessed it. Your Resource Bag holds {2} more units, but every road takes longer.', 'Ви купили: {0} за {1} золота і запрягли. Торба ресурсів вміщує на {2} одиниць більше, але кожна дорога триває довше.', 'You bought the {0} for {1} gold and harnessed it. Your Resource Bag holds {2} more units, but every road takes longer.'),
  ('You sign the Embassy''s ledger and pay {0} gold. You are now a Peddler of the merchants'' league.', 'Ви підписуєте книгу посольства і платите {0} золота. Тепер ви коробейник купецької ліги.', 'You sign the Embassy''s ledger and pay {0} gold. You are now a Peddler of the merchants'' league.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.26.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (12)
with t(k, uk, src) as (values
  ('e_merchant_already', 'Ви вже зареєстрований купець', 'You are already a registered merchant'),
  ('e_merchant_level', 'Щоб зареєструватися купцем, потрібен рівень {0}', 'You need level {0} to register as a merchant'),
  ('e_merchant_no_mount', 'Такої в''ючної тварини немає', 'There is no such pack beast'),
  ('e_merchant_rank', 'Лише купець рангу «{0}» може правити: {1}', 'Only a merchant of rank {0} may drive the {1}'),
  ('e_merchant_not', 'Спершу зареєструйтеся купцем', 'Register as a merchant first'),
  ('e_contract_open', 'Спершу виконайте свій контракт або відмовтеся від нього', 'Finish or give up your contract first'),
  ('e_contract_gone', 'Цього контракту вже немає в пропозиціях', 'That contract is no longer on offer'),
  ('e_contract_none', 'У вас немає відкритого контракту', 'You have no open contract'),
  ('e_contract_not_here', 'Цей вантаж чекають у {0}', 'This load is wanted at {0}'),
  ('e_contract_short', 'У вас {0} з {1} потрібних', 'You carry {0} of the {1} asked'),
  ('e_trade_loaded', 'Ви везете торгові товари. Спершу зменште вантаж до {0} одиниць', 'You are hauling trade goods. Sell or drop the load to {0} units first'),
  ('e_trade_loaded_dungeon', 'Жоден віз не спуститься сходами підземелля. Спершу залиште вантаж (не більше {0} одиниць)', 'No cart goes down a dungeon stair. Leave the load ({0} units at most) first')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.26.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (18)
with t(k, uk, src) as (values
  ('Peddler', 'Коробейник', 'Peddler'),
  ('Trader', 'Торговець', 'Trader'),
  ('Merchant', 'Купець', 'Merchant'),
  ('Master Merchant', 'Майстер-купець', 'Master Merchant'),
  ('Merchant Prince', 'Купецький князь', 'Merchant Prince'),
  ('A pack, a mule and a licence from the Embassy.', 'Клунок, мул і грамота від посольства.', 'A pack, a mule and a licence from the Embassy.'),
  ('Known at the posts along a few roads.', 'Вас знають на постах уздовж кількох доріг.', 'Known at the posts along a few roads.'),
  ('Your wagons are expected in every market town.', 'Ваших возів чекають у кожному торговому містечку.', 'Your wagons are expected in every market town.'),
  ('Factors in three kingdoms keep your books.', 'Прикажчики в трьох королівствах ведуть ваші книги.', 'Factors in three kingdoms keep your books.'),
  ('Crowns borrow from you.', 'Корони позичають у вас.', 'Crowns borrow from you.'),
  ('Pack Mule', 'В''ючний мул', 'Pack Mule'),
  ('Ox Cart', 'Воловий віз', 'Ox Cart'),
  ('Covered Wagon', 'Критий фургон', 'Covered Wagon'),
  ('Merchant Caravan', 'Купецький караван', 'Merchant Caravan'),
  ('Stubborn, sure-footed and happy to carry more than you would believe. Slow on every road.', 'Упертий, певний на ногу й радо несе більше, ніж ви повірите. Повільний на кожній дорозі.', 'Stubborn, sure-footed and happy to carry more than you would believe. Slow on every road.'),
  ('Two patient oxen and a cart that creaks under a village''s harvest.', 'Двоє терплячих волів і віз, що рипить під урожаєм цілого села.', 'Two patient oxen and a cart that creaks under a village''s harvest.'),
  ('A tarred canvas roof over a whole shop''s worth of crates.', 'Просмолений полотняний дах над ящиками на цілу крамницю.', 'A tarred canvas roof over a whole shop''s worth of crates.'),
  ('Four wagons, eight beasts and two drovers who know every ford between the kingdoms.', 'Чотири вози, вісім тварин і двоє погоничів, що знають кожен брід між королівствами.', 'Four wagons, eight beasts and two drovers who know every ford between the kingdoms.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.26.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
