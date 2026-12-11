-- 0103 (v0.15.4): materials on the auction house.
-- A hero lists a stack of one material from the Resource Bag at a price per unit. Buyers take any
-- part of the stack, so one listing can sell to many heroes. Same fees as items: 2% of the whole
-- stack's price when listing (at least 1 gold, kept even if nothing sells) and a 5% cut of every sale.
-- Listings last 48 hours; what is left goes back to the seller's Resource Bag when they collect it.
-- Material listings have their own limit (10), apart from the 10 item listings.
-- Re-runnable. Adds a table and six functions; changes nothing that exists.

create table if not exists public.resource_listings (
  id          bigint generated always as identity primary key,
  seller_id   uuid not null references public.characters(id) on delete cascade,
  seller_name text not null,
  resource_id text not null references public.resources(id),
  qty         int  not null check (qty >= 0),            -- still for sale
  qty_start   int  not null check (qty_start > 0),
  unit_price  int  not null check (unit_price between 1 and 10000000),
  earned      bigint not null default 0,                 -- paid out to the seller so far (after the cut)
  status      text not null default 'open' check (status in ('open','sold','returned')),
  created_at  timestamptz not null default now(),
  expires_at  timestamptz not null,
  closed_at   timestamptz
);
create index if not exists resource_listings_open on public.resource_listings (status, resource_id, unit_price);
create index if not exists resource_listings_seller on public.resource_listings (seller_id, status);
alter table public.resource_listings enable row level security;   -- no policies: functions only

create or replace function public.auction_max_material_listings() returns int language sql immutable as $$ select 10 $$;

-- One listing in the shape the client shows.
create or replace function public.resource_listing_json(l public.resource_listings, cid uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', l.id, 'resource_id', l.resource_id, 'name', r.name, 'kind', r.kind, 'tier', r.tier, 'value', r.value,
    'qty', l.qty, 'qty_start', l.qty_start, 'unit_price', l.unit_price, 'earned', case when l.seller_id = cid then l.earned else 0 end,
    'seller', l.seller_name, 'mine', l.seller_id = cid, 'status', l.status,
    'created_at', l.created_at, 'expires_at', l.expires_at, 'closed_at', l.closed_at,
    'expired', l.status = 'open' and l.expires_at <= now())
  from public.resources r where r.id = l.resource_id
$$;

-- List p_qty of a material at p_unit_price gold each.
create or replace function public.auction_list_resource(p_res text, p_qty int, p_unit_price int) returns bigint
language plpgsql security definer set search_path = public as $$
declare c public.characters; r public.resources; n int := coalesce(p_qty, 0); total bigint; fee int; lid bigint;
begin
  c := public.city_require('auction');
  if c.level < public.auction_level() then raise exception 'The auction house opens to you at level %', public.auction_level(); end if;
  select * into r from public.resources where id = p_res;
  if r.id is null then raise exception 'Unknown material'; end if;
  if n < 1 then raise exception 'List at least 1'; end if;
  if p_unit_price is null or p_unit_price < 1 or p_unit_price > 10000000 then
    raise exception 'Set a price from 1 to 10,000,000 gold each';
  end if;
  total := p_unit_price::bigint * n;
  if total > 2000000000 then raise exception 'That stack would cost more than 2,000,000,000 gold. List fewer, or ask less'; end if;
  if (select count(*) from public.resource_listings where seller_id = c.id and status = 'open') >= public.auction_max_material_listings() then
    raise exception 'You can have at most % material listings up (collect expired ones too)', public.auction_max_material_listings();
  end if;
  fee := public.auction_fee(total::int);
  if c.gold < fee then raise exception 'The listing fee is % gold', fee; end if;
  perform public.res_take(c.id, r.id, n);
  update public.characters set gold = gold - fee where id = c.id;
  insert into public.resource_listings (seller_id, seller_name, resource_id, qty, qty_start, unit_price, expires_at)
  values (c.id, c.name, r.id, n, n, p_unit_price, now() + public.auction_duration())
  returning id into lid;
  perform public.write_log(c.id, 'info', format('You put %s × %s up for auction at %s gold each (fee %s).', n, r.name, p_unit_price, fee));
  return lid;
end $$;

-- Buy p_qty units of a listing (any part of the stack). Returns the gold spent.
create or replace function public.auction_buy_resource_untaxed(p_listing bigint, p_qty int) returns bigint
language plpgsql security definer set search_path = public as $$
declare c public.characters; l public.resource_listings; r public.resources; n int := coalesce(p_qty, 0);
        cost bigint; cut bigint; room int; got int;
begin
  c := public.city_require('auction');
  if c.level < public.auction_level() then raise exception 'The auction house opens to you at level %', public.auction_level(); end if;
  select * into l from public.resource_listings where id = p_listing for update;
  if l.id is null or l.status <> 'open' or l.expires_at <= now() or l.qty < 1 then raise exception 'That listing is no longer for sale'; end if;
  if l.seller_id = c.id then raise exception 'That is your own listing'; end if;
  if n < 1 then raise exception 'Buy at least 1'; end if;
  if n > l.qty then raise exception 'Only % left in that listing', l.qty; end if;
  select * into r from public.resources where id = l.resource_id;
  cost := l.unit_price::bigint * n;
  if c.gold < cost then raise exception 'That costs % gold', cost; end if;
  room := public.res_cap(c.id) - public.res_used(c.id);
  if room < n then raise exception 'Your Resource Bag has room for % more', greatest(room, 0); end if;
  cut := ceil(cost * 0.05);
  got := public.res_add(c.id, l.resource_id, n);
  if got <> n then raise exception 'Your Resource Bag has room for % more', got; end if;
  update public.characters set gold = gold - cost::int where id = c.id;
  update public.characters set gold = least(2147483647, gold::bigint + (cost - cut))::int where id = l.seller_id;
  update public.resource_listings
     set qty = qty - n, earned = earned + (cost - cut),
         status = case when qty - n = 0 then 'sold' else status end,
         closed_at = case when qty - n = 0 then now() else closed_at end
   where id = l.id;
  perform public.write_log(c.id, 'loot', format('You bought %s × %s from %s for %s gold.', n, r.name, l.seller_name, cost));
  perform public.write_log(l.seller_id, 'loot', format('%s bought %s × %s from your listing. You get %s gold (%s auction cut).',
    c.name, n, r.name, cost - cut, cut));
  return cost;
end $$;

-- The public buy: the same city gate and guild-city tax as buying an item.
create or replace function public.auction_buy_resource(p_listing bigint, p_qty int) returns bigint
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); g0 bigint; spent bigint;
begin
  if c.id is null then raise exception 'No hero'; end if;
  perform public.city_gate_check(c.id);
  g0 := c.gold;
  spent := public.auction_buy_resource_untaxed(p_listing, p_qty);
  perform public.city_tax(c.id, g0 - (select gold from public.characters where id = c.id), 'auction_tax');
  return spent;
end $$;

-- Take back what is left of an open listing, or collect one that ran out of time.
create or replace function public.auction_cancel_resource(p_listing bigint) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; l public.resource_listings; room int; got int;
begin
  c := public.city_require('auction');
  select * into l from public.resource_listings where id = p_listing and seller_id = c.id for update;
  if l.id is null or l.status <> 'open' then raise exception 'That listing is closed'; end if;
  room := public.res_cap(c.id) - public.res_used(c.id);
  if room < l.qty then raise exception 'Make room in your Resource Bag first: % must fit, you have room for %', l.qty, greatest(room, 0); end if;
  got := public.res_add(c.id, l.resource_id, l.qty);
  if got <> l.qty then raise exception 'Make room in your Resource Bag first'; end if;
  update public.resource_listings set status = 'returned', closed_at = now() where id = l.id;
  return got;
end $$;

-- Browse open material listings. p_sort: cheap (default), dear, new, tier, amount.
create or replace function public.auction_browse_resources(p_search text default null, p_kind text default null, p_tier int default null,
                                                           p_sort text default 'cheap', p_page int default 0) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then raise exception 'No hero'; end if;
  return coalesce((select jsonb_agg(public.resource_listing_json(x.rec, c.id) order by x.rn) from (
    select l as rec, row_number() over (order by
        case when p_sort = 'dear' then l.unit_price end desc,
        case when p_sort = 'new' then l.id end desc,
        case when p_sort = 'tier' then r.tier end desc,
        case when p_sort = 'amount' then l.qty end desc,
        l.unit_price asc, r.sort asc, l.id asc) rn
      from public.resource_listings l
      join public.resources r on r.id = l.resource_id
     where l.status = 'open' and l.expires_at > now() and l.qty > 0
       and (p_kind is null or p_kind = '' or r.kind = p_kind)
       and (p_tier is null or p_tier = 0 or r.tier = p_tier)
       and (p_search is null or p_search = '' or r.name ilike '%' || replace(replace(p_search, '%', ''), '_', '') || '%')
     order by rn
     offset greatest(0, coalesce(p_page, 0)) * 30 limit 30) x), '[]'::jsonb);
end $$;

-- My material listings: open ones, and those closed in the last 3 days.
create or replace function public.auction_my_resources() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then return jsonb_build_object('max', public.auction_max_material_listings(), 'listings', '[]'::jsonb); end if;
  return jsonb_build_object(
    'max', public.auction_max_material_listings(),
    'listings', coalesce((select jsonb_agg(public.resource_listing_json(l, c.id) order by l.id desc)
      from (select * from public.resource_listings where seller_id = c.id
               and (status = 'open' or closed_at > now() - interval '3 days')
             order by id desc limit 30) l), '[]'::jsonb));
end $$;

revoke all on function public.resource_listing_json(public.resource_listings, uuid) from public, anon, authenticated;
revoke all on function public.auction_buy_resource_untaxed(bigint, int) from public, anon, authenticated;
revoke all on function public.auction_list_resource(text, int, int), public.auction_buy_resource(bigint, int),
  public.auction_cancel_resource(bigint), public.auction_browse_resources(text, text, int, text, int),
  public.auction_my_resources(), public.auction_max_material_listings() from public, anon;
grant execute on function public.auction_list_resource(text, int, int), public.auction_buy_resource(bigint, int),
  public.auction_cancel_resource(bigint), public.auction_browse_resources(text, text, int, text, int),
  public.auction_my_resources(), public.auction_max_material_listings() to authenticated;

notify pgrst, 'reload schema';
