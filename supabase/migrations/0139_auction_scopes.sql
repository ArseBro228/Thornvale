-- v0.20.2: auction scopes (world overhaul, stage 4b).
--
-- A seller chooses who may buy each listing:
--   guild   - only members of the seller's guild:       half the listing fee;
--   kingdom - only heroes of the seller's side:          the normal listing fee;
--   global  - everyone:                                   one and a half times the fee.
-- Side perks (Kaldmark, Sunreach) apply first, then the scope. Listings from before this update stay
-- global. A listing's scope is fixed when it is listed (a seller who later leaves the guild or the side
-- keeps the listing as it was). Re-runnable.

alter table public.auction_listings add column if not exists scope text not null default 'global';
alter table public.auction_listings add column if not exists scope_ref text;
alter table public.resource_listings add column if not exists scope text not null default 'global';
alter table public.resource_listings add column if not exists scope_ref text;
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'auction_listings_scope_check') then
    alter table public.auction_listings add constraint auction_listings_scope_check check (scope in ('guild', 'kingdom', 'global'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'resource_listings_scope_check') then
    alter table public.resource_listings add constraint resource_listings_scope_check check (scope in ('guild', 'kingdom', 'global'));
  end if;
end $$;

create or replace function public.auction_scope_mult(p_scope text) returns numeric language sql immutable as $$
  select case p_scope when 'guild' then 0.5 when 'kingdom' then 1.0 else 1.5 end
$$;

-- Who a listing is for: its scope and the guild or side it belongs to. Errors when the seller can't use it.
create or replace function public.auction_scope_ref(cid uuid, p_scope text) returns text
language plpgsql stable security definer set search_path = public as $$
declare r text;
begin
  if p_scope is null or p_scope = 'global' then return null; end if;
  if p_scope = 'guild' then
    select guild_id::text into r from public.guild_members where character_id = cid;
    if r is null then raise exception 'Join a guild to sell only to your guild' using detail = public.err_ev('e_auction_scope_no_guild', '[]'::jsonb); end if;
    return r;
  end if;
  if p_scope = 'kingdom' then
    select side into r from public.characters where id = cid;
    if r is null then raise exception 'Choose your side to sell only to your kingdom' using detail = public.err_ev('e_auction_scope_no_side', '[]'::jsonb); end if;
    return r;
  end if;
  raise exception 'Pick who may buy: guild, kingdom or everyone' using detail = public.err_ev('e_auction_scope_unknown', '[]'::jsonb);
end $$;

-- May this hero see and buy a listing with this scope?
create or replace function public.auction_can_see(cid uuid, p_scope text, p_ref text) returns boolean
language sql stable security definer set search_path = public as $$
  select case coalesce(p_scope, 'global')
    when 'global' then true
    when 'kingdom' then exists (select 1 from public.characters where id = cid and side = p_ref)
    when 'guild' then exists (select 1 from public.guild_members where character_id = cid and guild_id::text = p_ref)
    else false end
$$;

-- What the scope adds to (or takes off) the fee the core function already charged.
create or replace function public.auction_scope_settle(cid uuid, p_price int, p_scope text) returns void
language plpgsql security definer set search_path = public as $$
declare base int := public.side_auction_fee(cid, p_price); d int; g bigint;
begin
  d := greatest(1, ceil(base * public.auction_scope_mult(p_scope)))::int - base;
  if d = 0 then return; end if;
  select gold into g from public.characters where id = cid for update;
  if d > 0 and g < d then
    raise exception 'Selling to everyone costs % gold more in fees', d using detail = public.err_ev('e_auction_scope_fee', jsonb_build_array(d));
  end if;
  update public.characters set gold = gold - d where id = cid;
end $$;

-- ------------------------------------------------------------------ listing
drop function if exists public.auction_list(bigint, integer);
create or replace function public.auction_list(p_inventory_id bigint, p_price integer, p_scope text default 'global') returns bigint
language plpgsql security definer set search_path = public as $$
declare c public.characters; lid bigint; ref text; sc text := coalesce(nullif(p_scope, ''), 'global');
begin
  c := public.city_require('auction');
  ref := public.auction_scope_ref(c.id, sc);
  lid := public.auction_list_core(p_inventory_id, p_price);
  perform public.auction_scope_settle(c.id, p_price, sc);
  update public.auction_listings set scope = sc, scope_ref = ref where id = lid;
  return lid;
end $$;

do $$
begin
  if to_regprocedure('public.auction_list_resource_core(text,integer,integer)') is null then
    alter function public.auction_list_resource(text, integer, integer) rename to auction_list_resource_core;
  end if;
end $$;
drop function if exists public.auction_list_resource(text, integer, integer);
create or replace function public.auction_list_resource(p_res text, p_qty integer, p_unit_price integer, p_scope text default 'global') returns bigint
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); lid bigint; ref text; sc text := coalesce(nullif(p_scope, ''), 'global');
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  ref := public.auction_scope_ref(c.id, sc);
  lid := public.auction_list_resource_core(p_res, p_qty, p_unit_price);
  perform public.auction_scope_settle(c.id, least(2000000000, p_unit_price::bigint * p_qty)::int, sc);
  update public.resource_listings set scope = sc, scope_ref = ref where id = lid;
  return lid;
end $$;

-- ------------------------------------------------------------------ seeing and buying
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.auction_browse(text,text,text,integer,jsonb)'::regprocedure,
$a$     where l.status = 'open' and l.expires_at > now()
       and (p_slot is null$a$,
$b$     where l.status = 'open' and l.expires_at > now()
       and (l.seller_id = c.id or public.auction_can_see(c.id, l.scope, l.scope_ref))  /* v0202 scopes */
       and (nullif(f ->> 'scope', '') is null or l.scope = f ->> 'scope')
       and (p_slot is null$b$);

select pg_temp.patch('public.auction_browse_resources(text,text,integer,text,integer)'::regprocedure,
$a$     where l.status = 'open' and l.expires_at > now() and l.qty > 0$a$,
$b$     where l.status = 'open' and l.expires_at > now() and l.qty > 0
       and (l.seller_id = c.id or public.auction_can_see(c.id, l.scope, l.scope_ref))  /* v0202 scopes */$b$);

select pg_temp.patch('public.auction_buy_core(bigint)'::regprocedure,
$a$  if l.seller_id = c.id then raise exception 'That is your own listing'$a$,
$b$  if not public.auction_can_see(c.id, l.scope, l.scope_ref) then  /* v0202 scopes */
    raise exception 'That item is no longer for sale' using detail = public.err_ev('e_that_item_no_longer', '[]'::jsonb);
  end if;
  if l.seller_id = c.id then raise exception 'That is your own listing'$b$);

select pg_temp.patch('public.auction_buy_resource_untaxed(bigint,integer)'::regprocedure,
$a$  if l.seller_id = c.id then raise exception 'That is your own listing'$a$,
$b$  if not public.auction_can_see(c.id, l.scope, l.scope_ref) then  /* v0202 scopes */
    raise exception 'That listing is no longer for sale' using detail = public.err_ev('e_that_listing_no_longer', '[]'::jsonb);
  end if;
  if l.seller_id = c.id then raise exception 'That is your own listing'$b$);

-- Entries say their scope.
select pg_temp.patch('public.auction_entry(public.auction_listings)'::regprocedure,
$a$'expired', l.status = 'open' and l.expires_at <= now(),
    'entry',$a$,
$b$'expired', l.status = 'open' and l.expires_at <= now(), 'scope', l.scope,
    'entry',$b$);
select pg_temp.patch('public.resource_listing_json(public.resource_listings,uuid)'::regprocedure,
$a$'expired', l.status = 'open' and l.expires_at <= now())$a$,
$b$'expired', l.status = 'open' and l.expires_at <= now(), 'scope', l.scope)$b$);

revoke execute on function public.auction_scope_mult(text), public.auction_scope_ref(uuid, text), public.auction_can_see(uuid, text, text),
  public.auction_scope_settle(uuid, integer, text), public.auction_list_resource_core(text, integer, integer) from public, anon, authenticated;
revoke execute on function public.auction_list(bigint, integer, text), public.auction_list_resource(text, integer, integer, text) from public, anon;
grant execute on function public.auction_list(bigint, integer, text), public.auction_list_resource(text, integer, integer, text) to authenticated;
