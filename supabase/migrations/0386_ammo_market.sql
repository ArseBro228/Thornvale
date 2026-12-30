-- v0.45.1: ammunition can be traded and sold (Arsen, 2026-12-30: "Create the ability to trade and sell ammunition.").
-- Until now arrows, bolts and shot never left the hero who owned them.
-- * Trade window: by the piece, with the goods key 'ammo:<item id>'. A hero cannot be handed more than the quiver,
--   bolt pouch or shot bag takes.
-- * Auction house: a listing of ammunition counts hundreds (resource_listings.ammo_id, qty = hundreds, unit_price =
--   the price of one hundred). Buying and taking back need room as buying at the Fletcher does: the last hundred may
--   go over.
-- * Junk Dealer: pays half of what a piece is worth (a sixth of the Fletcher's price), rounded down over the whole
--   sale, so neither bought nor free ammunition is a way to earn gold.
-- * None of it leaves the slot while its owner is in a fight: the shots of a fight are counted when it ends.
-- Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

alter table public.resource_listings add column if not exists ammo_id text references public.item_templates (id) on delete cascade;
alter table public.resource_listings drop constraint if exists resource_listings_one_good;
alter table public.resource_listings add constraint resource_listings_one_good check (num_nonnulls(resource_id, dish_id, ammo_id) = 1);
create index if not exists resource_listings_ammo on public.resource_listings (ammo_id) where ammo_id is not null;

-- ------------------------------------------------------------------------------------------------
-- 1. In and out of the ammunition slot
-- ------------------------------------------------------------------------------------------------
create or replace function public.ammo_take(cid uuid, p_item text, n bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from public.battles where character_id = cid and status = 'active') then
    raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb);
  end if;
  update public.character_arrows set qty = qty - n where character_id = cid and item_id = p_item and qty >= n;
  if not found then raise exception 'You do not have that many' using detail = public.err_ev('e_dish_not_enough', '[]'::jsonb); end if;
end $$;

-- A lot of the auction house is one hundred pieces.
create or replace function public.ammo_give_lots(cid uuid, p_item text, p_lots int) returns int
language plpgsql security definer set search_path = public as $$
begin
  perform public.arrows_add(cid, p_item, least(2000000000, p_lots::bigint * 100)::int);
  return p_lots;
end $$;

-- Raises when p_lots hundreds of this ammunition do not all fit. The last hundred may go over, as a bundle does.
create or replace function public.ammo_lot_room(cid uuid, p_item text, p_lots int) returns void
language plpgsql stable security definer set search_path = public as $$
declare k text; fit bigint;
begin
  perform public.ammo_room_check(cid, p_item, 0);   -- nothing fits: said as the Fletcher says it
  select coalesce(ammo_kind, 'arrow') into k from public.item_templates where id = p_item;
  select ceil((public.ammo_holds(cid, k) - coalesce(sum(a.qty), 0))::numeric / 100) into fit
    from public.character_arrows a join public.item_templates o on o.id = a.item_id
   where a.character_id = cid and coalesce(o.ammo_kind, 'arrow') = k;
  if p_lots > fit then
    raise exception 'There is room for only % more hundreds', greatest(fit, 0) using detail = public.err_ev('e_ammo_room_lots', jsonb_build_array(greatest(fit, 0)));
  end if;
end $$;

-- What the Junk Dealer pays for n pieces, before rounding: half of what they are worth.
create or replace function public.ammo_pay(t public.item_templates, n bigint) returns numeric language sql immutable as $$
  select n::numeric * t.value / greatest(1, t.ammo) / 2
$$;

-- ------------------------------------------------------------------------------------------------
-- 2. The trade window
-- ------------------------------------------------------------------------------------------------
create or replace function public.trade_goods_missing(cid uuid, g jsonb) returns text
language sql stable security definer set search_path = public as $$
  select string_agg(coalesce(d.name, r.name, a.name, e.key), ', ' order by e.key)
    from jsonb_each_text(coalesce(g, '{}'::jsonb)) e
    left join public.dishes d on d.id = case when e.key like 'dish:%' then nullif(substr(e.key, 6), '')::bigint end
    left join public.item_templates a on a.id = case when e.key like 'ammo:%' then substr(e.key, 6) end and a.slot = 'arrows'
    left join public.resources r on e.key not like 'dish:%' and e.key not like 'ammo:%' and r.id = e.key
   where case when e.key like 'dish:%'
              then coalesce((select cd.qty from public.character_dishes cd where cd.character_id = cid and cd.dish_id = d.id), 0) < e.value::int
              when e.key like 'ammo:%'
              then a.id is null or coalesce((select ca.qty from public.character_arrows ca where ca.character_id = cid and ca.item_id = a.id), 0) < e.value::int
              else r.id is null or coalesce((select cr.qty from public.character_resources cr where cr.character_id = cid and cr.resource_id = r.id), 0) < e.value::int end
$$;

-- Resource Bag units in a set of goods (dishes and ammunition take no room there).
create or replace function public.trade_goods_units(g jsonb) returns int language sql immutable as $$
  select coalesce(sum(e.value::int), 0)::int from jsonb_each_text(coalesce(g, '{}'::jsonb)) e
   where e.key not like 'dish:%' and e.key not like 'ammo:%'
$$;

-- Would this hero be handed more of a kind of ammunition than they can carry? What they give away makes room.
create or replace function public.trade_ammo_over(cid uuid, g_out jsonb, g_in jsonb) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from (
      select coalesce(t.ammo_kind, 'arrow') kind, sum(x.q) net
        from (select substr(e.key, 6) id, e.value::bigint q from jsonb_each_text(coalesce(g_in, '{}'::jsonb)) e where e.key like 'ammo:%'
              union all
              select substr(e.key, 6), -e.value::bigint from jsonb_each_text(coalesce(g_out, '{}'::jsonb)) e where e.key like 'ammo:%') x
        join public.item_templates t on t.id = x.id
       group by 1) n
     where n.net > 0
       and n.net + coalesce((select sum(a.qty) from public.character_arrows a join public.item_templates o on o.id = a.item_id
                              where a.character_id = cid and coalesce(o.ammo_kind, 'arrow') = n.kind), 0) > public.ammo_holds(cid, n.kind))
$$;

create or replace function public.trade_goods_swap(t public.trades) returns void
language plpgsql security definer set search_path = public as $$
declare e record; na text; nb text;
begin
  if t.a_goods = '{}'::jsonb and t.b_goods = '{}'::jsonb then return; end if;
  if public.trade_goods_missing(t.a, t.a_goods) is not null or public.trade_goods_missing(t.b, t.b_goods) is not null then
    update public.trades set a_ok = false, b_ok = false where id = t.id;
    raise exception 'Some goods changed (used, sold or gone). Check the offer again.' using detail = public.err_ev('e_trade_goods_changed', '[]'::jsonb);
  end if;
  select name into na from public.characters where id = t.a;
  select name into nb from public.characters where id = t.b;
  if public.res_used(t.a) - public.trade_goods_units(t.a_goods) + public.trade_goods_units(t.b_goods) > public.res_cap(t.a) then
    raise exception '%''s Resource Bag is too full', na using detail = public.err_ev('e_trade_res_full', jsonb_build_array(na));
  end if;
  if public.res_used(t.b) - public.trade_goods_units(t.b_goods) + public.trade_goods_units(t.a_goods) > public.res_cap(t.b) then
    raise exception '%''s Resource Bag is too full', nb using detail = public.err_ev('e_trade_res_full', jsonb_build_array(nb));
  end if;
  -- ammunition: nobody in a fight gives any, and nobody is handed more than they can carry
  for e in select x.name, x.cid, x.g_out, x.g_in from (values (na, t.a, t.a_goods, t.b_goods), (nb, t.b, t.b_goods, t.a_goods)) x(name, cid, g_out, g_in) loop
    if exists (select 1 from jsonb_object_keys(e.g_out) k where k like 'ammo:%')
       and exists (select 1 from public.battles where character_id = e.cid and status = 'active') then
      raise exception '% is in a fight: ammunition cannot change hands until it ends', e.name using detail = public.err_ev('e_trade_ammo_fight', jsonb_build_array(e.name));
    end if;
    if public.trade_ammo_over(e.cid, e.g_out, e.g_in) then
      raise exception '% cannot carry that much ammunition', e.name using detail = public.err_ev('e_trade_ammo_full', jsonb_build_array(e.name));
    end if;
  end loop;
  -- take everything first, then give
  for e in select x.key, x.value::int q, t.a giver, t.b taker from jsonb_each_text(t.a_goods) x
           union all select x.key, x.value::int, t.b, t.a from jsonb_each_text(t.b_goods) x loop
    if e.key like 'dish:%' then perform public.dish_take(e.giver, substr(e.key, 6)::bigint, e.q);
    elsif e.key like 'ammo:%' then perform public.ammo_take(e.giver, substr(e.key, 6), e.q);
    else perform public.res_take(e.giver, e.key, e.q); end if;
  end loop;
  for e in select x.key, x.value::int q, t.b taker from jsonb_each_text(t.a_goods) x
           union all select x.key, x.value::int, t.a from jsonb_each_text(t.b_goods) x loop
    if e.key like 'dish:%' then perform public.dish_give(e.taker, substr(e.key, 6)::bigint, e.q);
    elsif e.key like 'ammo:%' then perform public.arrows_add(e.taker, substr(e.key, 6), e.q);
    else perform public.res_add(e.taker, e.key, e.q); end if;
  end loop;
end $$;

create or replace function public.trade_goods_json(g jsonb) returns json
language sql stable security definer set search_path = public as $$
  select coalesce(json_agg(x.j order by x.kind, x.name), '[]'::json) from (
    select 0 kind, r.name, json_build_object('key', e.key, 'kind', 'res', 'id', r.id, 'name', r.name, 'tier', r.tier, 'rkind', r.kind,
                                             'qty', e.value::int, 'value', r.value) j
      from jsonb_each_text(coalesce(g, '{}'::jsonb)) e join public.resources r on r.id = e.key
    union all
    select 1, d.name, json_build_object('key', e.key, 'kind', 'dish', 'id', d.id, 'name', d.name, 'name_parts', d.name_parts,
                                        'tier', d.tier, 'drink', d.drink, 'quality', d.quality, 'qty', e.value::int)
      from jsonb_each_text(coalesce(g, '{}'::jsonb)) e
      join public.dishes d on d.id = case when e.key like 'dish:%' then nullif(substr(e.key, 6), '')::bigint end
    union all
    select 2, t.name, json_build_object('key', e.key, 'kind', 'ammo', 'id', t.id, 'name', t.name, 'tier', public.tpl_tier(t), 'qty', e.value::int)
      from jsonb_each_text(coalesce(g, '{}'::jsonb)) e
      join public.item_templates t on e.key like 'ammo:%' and t.id = substr(e.key, 6)
  ) x
$$;

-- ------------------------------------------------------------------------------------------------
-- 3. The auction house: ammunition stands with the materials, by the hundred
-- ------------------------------------------------------------------------------------------------
create or replace function public.resource_listing_json(l public.resource_listings, cid uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r public.resources; d public.dishes; t public.item_templates; o jsonb;
begin
  o := jsonb_build_object(
    'id', l.id, 'resource_id', l.resource_id,
    'qty', l.qty, 'qty_start', l.qty_start, 'unit_price', l.unit_price, 'earned', case when l.seller_id = cid then l.earned else 0 end,
    'seller', l.seller_name, 'mine', l.seller_id = cid, 'status', l.status,
    'created_at', l.created_at, 'expires_at', l.expires_at, 'closed_at', l.closed_at,
    'expired', l.status = 'open' and l.expires_at <= now(), 'scope', l.scope);
  if l.dish_id is not null then
    select * into d from public.dishes where id = l.dish_id;
    return o || jsonb_build_object('dish_id', d.id, 'name', d.name, 'name_parts', d.name_parts, 'kind', 'dish',
      'tier', greatest(1, round(d.tier))::int, 'value', 0, 'quality', d.quality, 'drink', d.drink, 'minutes', d.minutes,
      'bonus', public.dish_bonus(d), 'discovered_name', d.discovered_name);
  end if;
  if l.ammo_id is not null then
    select * into t from public.item_templates where id = l.ammo_id;
    return o || jsonb_build_object('ammo_id', t.id, 'name', t.name, 'kind', 'ammo', 'tier', public.tpl_tier(t),
      'value', floor(public.ammo_pay(t, 100))::int);
  end if;
  select * into r from public.resources where id = l.resource_id;
  return o || jsonb_build_object('name', r.name, 'kind', r.kind, 'tier', r.tier, 'value', r.value);
end $$;

select pg_temp.patch('public.auction_browse_resources(text,text,integer,text,integer)',
  'left join public.dishes d on d.id = l.dish_id',
  'left join public.dishes d on d.id = l.dish_id
      left join public.item_templates a on a.id = l.ammo_id');
select pg_temp.patch('public.auction_browse_resources(text,text,integer,text,integer)',
  'then coalesce(r.tier, round(d.tier)) end desc',
  'then coalesce(r.tier, round(d.tier), public.tpl_tier(a)) end desc');
select pg_temp.patch('public.auction_browse_resources(text,text,integer,text,integer)',
  'coalesce(r.sort, 0) asc', 'coalesce(r.sort, a.min_level, 0) asc');
select pg_temp.patch('public.auction_browse_resources(text,text,integer,text,integer)',
  '(p_kind = ''dish'' and l.dish_id is not null) or',
  '(p_kind = ''dish'' and l.dish_id is not null) or (p_kind = ''ammo'' and l.ammo_id is not null) or');
select pg_temp.patch('public.auction_browse_resources(text,text,integer,text,integer)',
  'coalesce(r.tier, greatest(1, round(d.tier))) = p_tier',
  'coalesce(r.tier, case when l.dish_id is not null then greatest(1, round(d.tier)) end, public.tpl_tier(a)) = p_tier');
select pg_temp.patch('public.auction_browse_resources(text,text,integer,text,integer)',
  'coalesce(r.name, d.name) ilike', 'coalesce(r.name, d.name, a.name) ilike');

select pg_temp.patch('public.auction_buy_resource_untaxed(bigint,integer)',
  '  cost := l.unit_price::bigint * n;',
  '  if l.ammo_id is not null then r.name := (select name from public.item_templates where id = l.ammo_id); end if;   /* v0451 ammo */
  cost := l.unit_price::bigint * n;');
select pg_temp.patch('public.auction_buy_resource_untaxed(bigint,integer)',
  'room := case when l.dish_id is not null then n else public.res_cap(c.id) - public.res_used(c.id) end;',
  'if l.ammo_id is not null then perform public.ammo_lot_room(c.id, l.ammo_id, n); end if;   /* v0451 */
  room := case when l.dish_id is not null or l.ammo_id is not null then n else public.res_cap(c.id) - public.res_used(c.id) end;');
select pg_temp.patch('public.auction_buy_resource_untaxed(bigint,integer)',
  'got := case when l.dish_id is not null then',
  'got := case when l.ammo_id is not null then public.ammo_give_lots(c.id, l.ammo_id, n) when l.dish_id is not null then');
-- the journal counts pieces
select pg_temp.patch('public.auction_buy_resource_untaxed(bigint,integer)',
  'n, r.name, l.seller_name, cost));',
  'case when l.ammo_id is null then n else n * 100 end, r.name, l.seller_name, cost));');
select pg_temp.patch('public.auction_buy_resource_untaxed(bigint,integer)',
  'c.name, n, r.name, cost - cut, cut));',
  'c.name, case when l.ammo_id is null then n else n * 100 end, r.name, cost - cut, cut));');

select pg_temp.patch('public.auction_cancel_resource(bigint)',
  'room := case when l.dish_id is not null then l.qty else public.res_cap(c.id) - public.res_used(c.id) end;',
  'if l.ammo_id is not null then perform public.ammo_room_check(c.id, l.ammo_id, 0); end if;   /* v0451: taken back while there is room at all */
  room := case when l.dish_id is not null or l.ammo_id is not null then l.qty else public.res_cap(c.id) - public.res_used(c.id) end;');
select pg_temp.patch('public.auction_cancel_resource(bigint)',
  'got := case when l.dish_id is not null then',
  'got := case when l.ammo_id is not null then public.ammo_give_lots(c.id, l.ammo_id, l.qty) when l.dish_id is not null then');

-- Putting ammunition up: p_qty counts hundreds, p_unit_price is the price of one hundred.
create or replace function public.auction_list_ammo(p_item text, p_qty integer, p_unit_price integer, p_scope text default 'global') returns bigint
language plpgsql security definer set search_path = public as $$
declare c public.characters; t public.item_templates; n int := coalesce(p_qty, 0); total bigint; fee int; lid bigint;
  sc text := coalesce(nullif(p_scope, ''), 'global'); ref text;
begin
  c := public.city_require('auction');
  if c.level < public.auction_level() then raise exception 'The auction house opens to you at level %', public.auction_level() using detail = public.err_ev('e_auction_house_opens_at', jsonb_build_array(public.auction_level())); end if;
  select * into t from public.item_templates where id = p_item and slot = 'arrows';
  if t.id is null then raise exception 'Those are not arrows' using detail = public.err_ev('e_those_are_not_arrows', '[]'::jsonb); end if;
  if n < 1 then raise exception 'List at least 1' using detail = public.err_ev('e_list_at_least_1', '[]'::jsonb); end if;
  if p_unit_price is null or p_unit_price < 1 or p_unit_price > 10000000 then
    raise exception 'Set a price from 1 to 10,000,000 gold each' using detail = public.err_ev('e_set_price_from_1_2', '[]'::jsonb);
  end if;
  total := p_unit_price::bigint * n;
  if total > 2000000000 then raise exception 'That stack would cost more than 2,000,000,000 gold. List fewer, or ask less' using detail = public.err_ev('e_that_stack_would_cost', '[]'::jsonb); end if;
  if (select count(*) from public.resource_listings where seller_id = c.id and status = 'open') >= public.auction_max_material_listings() then
    raise exception 'You can have at most % material listings up (collect expired ones too)', public.auction_max_material_listings() using detail = public.err_ev('e_can_have_at_most_2', jsonb_build_array(public.auction_max_material_listings()));
  end if;
  ref := public.auction_scope_ref(c.id, sc);
  fee := public.side_auction_fee(c.id, total::int);
  if c.gold < fee then raise exception 'The listing fee is % gold', fee using detail = public.err_ev('e_listing_fee_gold', jsonb_build_array(fee)); end if;
  perform public.ammo_take(c.id, t.id, n::bigint * 100);
  update public.characters set gold = gold - fee where id = c.id;
  insert into public.resource_listings (seller_id, seller_name, ammo_id, qty, qty_start, unit_price, expires_at)
  values (c.id, c.name, t.id, n, n, p_unit_price, now() + public.auction_duration())
  returning id into lid;
  perform public.auction_scope_settle(c.id, least(2000000000, total)::int, sc);
  update public.resource_listings set scope = sc, scope_ref = ref where id = lid;
  perform public.write_log(c.id, 'info', format('You put %s × %s up for auction at %s gold a hundred (fee %s).', n::bigint * 100, t.name, p_unit_price, fee));
  perform public.quest_do(c.id, 'auction');
  return lid;
end $$;

-- ------------------------------------------------------------------------------------------------
-- 4. The Junk Dealer buys it, with the rest of a sale or alone
-- ------------------------------------------------------------------------------------------------
drop function if exists public.junk_sell_bulk(bigint[], jsonb, jsonb);
create or replace function public.junk_sell_bulk(p_items bigint[] default '{}', p_res jsonb default '{}', p_cons jsonb default '{}', p_ammo jsonb default '{}')
returns json language plpgsql security definer set search_path = public as $$
declare c public.characters; cid uuid := (select id from public.my_character()); res json; t public.item_templates;
  k text; q bigint; n bigint := 0; worth numeric := 0; g bigint := 0;
begin
  if jsonb_typeof(coalesce(p_ammo, '{}'::jsonb)) <> 'object' then
    raise exception 'Bad sale' using detail = public.err_ev('e_bad_sale', '[]'::jsonb);
  end if;
  if coalesce(p_ammo, '{}'::jsonb) <> '{}'::jsonb then
    c := public.city_require('junk');
    for k, q in select key, least(2000000000, greatest(0, floor(value::numeric)))::bigint from jsonb_each_text(p_ammo) loop
      continue when q <= 0;
      select * into t from public.item_templates where id = k and slot = 'arrows';
      if t.id is null then raise exception 'Those are not arrows' using detail = public.err_ev('e_those_are_not_arrows', '[]'::jsonb); end if;
      perform public.ammo_take(c.id, t.id, q);
      n := n + q; worth := worth + public.ammo_pay(t, q);
    end loop;
    g := floor(worth + 0.000001);   -- thirds of a coin that add up to a whole one stay whole
  end if;
  if n = 0 or coalesce(array_length(p_items, 1), 0) > 0 or coalesce(p_res, '{}'::jsonb) <> '{}'::jsonb or coalesce(p_cons, '{}'::jsonb) <> '{}'::jsonb then
    res := public.junk_sell_bulk_v0206(p_items, p_res, p_cons);
  else
    res := json_build_object('items', 0, 'materials', 0, 'consumables', 0, 'gold', 0);
  end if;
  if n > 0 then
    update public.characters set gold = least(2000000000, gold::bigint + g) where id = cid;
    perform public.write_log(cid, 'info', format('Sold ammunition to the Junk Dealer: %s for %s gold.', n, g));
  end if;
  perform public.quest_do(cid, 'sell');
  perform public.quest_state_check(cid);
  return (res::jsonb || jsonb_build_object('ammo', n, 'gold', (res ->> 'gold')::bigint + g))::json;
end $$;

-- ------------------------------------------------------------------------------------------------
-- 5. Taking ammunition apart
-- ------------------------------------------------------------------------------------------------
-- By the bundle the bench makes at once. Arrows and bolts give back logs, shot gives back ore, of their own tier and worth
-- about a quarter of what making the bundle takes (at least one): a few materials for hundreds of pieces, and less than
-- they cost to buy or to make. Null when no workshop makes it. src/lib/ammo.ts mirrors it.
create or replace function public.ammo_yield(t public.item_templates, p_bundles int) returns jsonb
language sql stable set search_path = public as $$
  with r as (select inputs, out_qty from public.recipes where out_id = t.id order by id limit 1),
  m as (select sum(res.value * e.value::int)::numeric / max(r.out_qty) as worth,
               max(substring(e.key from '^(?:ore|wood|ingot|plank)_([0-9]+)$')::int) as no
          from r, jsonb_each_text(r.inputs) e join public.resources res on res.id = e.key)
  select jsonb_build_object(x.id, p_bundles * greatest(1, floor(m.worth / (4.0 * x.value)))::int)
    from m join public.resources x on x.id = case t.ammo_kind when 'shot' then 'ore_' else 'wood_' end || m.no
$$;

create or replace function public.ammo_dismantle(p_item text, p_bundles int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_hero(); t public.item_templates; y jsonb; k text; v int; n bigint;
begin
  select * into t from public.item_templates where id = p_item and slot = 'arrows';
  if t.id is null or coalesce(p_bundles, 0) < 1 then
    raise exception 'You do not have that many' using detail = public.err_ev('e_dish_not_enough', '[]'::jsonb);
  end if;
  if public.ammo_yield(t, 1) is null then
    raise exception '% cannot be dismantled', t.name using detail = public.err_ev('e_cannot_be_dismantled', jsonb_build_array(t.name));
  end if;
  n := p_bundles::bigint * t.ammo;
  perform public.ammo_take(c.id, t.id, n);   -- refuses in a fight, and more than is there
  y := public.ammo_yield(t, p_bundles);
  if public.res_used(c.id) + (select sum(value::int) from jsonb_each_text(y)) > public.res_cap(c.id) then
    raise exception 'Your Resource Bag is full' using detail = public.err_ev('e_resource_bag_full', '[]'::jsonb);
  end if;
  for k, v in select key, value::int from jsonb_each_text(y) loop perform public.res_add(c.id, k, v); end loop;
  perform public.write_log(c.id, 'info', format('You take %s × %s apart: %s.', n, t.name, public.res_text(y)));
  return y;
end $$;
insert into public.play_rules (fn, kind) values ('ammo_dismantle', 'act') on conflict (fn) do update set kind = excluded.kind;

-- ------------------------------------------------------------------------------------------------
-- 6. Rights
-- ------------------------------------------------------------------------------------------------
revoke all on function public.ammo_take(uuid, text, bigint), public.ammo_give_lots(uuid, text, int), public.ammo_lot_room(uuid, text, int),
  public.ammo_pay(public.item_templates, bigint), public.trade_ammo_over(uuid, jsonb, jsonb),
  public.ammo_yield(public.item_templates, int) from public, anon, authenticated;
revoke all on function public.auction_list_ammo(text, integer, integer, text), public.junk_sell_bulk(bigint[], jsonb, jsonb, jsonb),
  public.ammo_dismantle(text, int) from public, anon;
grant execute on function public.auction_list_ammo(text, integer, integer, text), public.junk_sell_bulk(bigint[], jsonb, jsonb, jsonb),
  public.ammo_dismantle(text, int) to authenticated;

-- ---- Ukrainian (written by npm run l10n -- 0386) ----
drop function if exists pg_temp.names(text, text);
create function pg_temp.names(p_lang text, t text) returns text language plpgsql as $$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(t, '\{\{([^}]+)\}\}', 'g') x loop
    t := replace(t, '{{' || m || '}}', coalesce((select tr.text from public.translations tr
           where tr.lang = p_lang and tr.section = 'content' and tr.key = m and tr.text <> ''), m));
  end loop;
  return t;
end $$;
-- Twenty texts and more by one hand within a second came with a file (Localization tab): they are corrected like those of a migration.
drop table if exists pg_temp.came_in_bulk;
create temp table came_in_bulk as
  select lang, updated_by as who, date_trunc('second', updated_at) as at from public.translations where updated_by is null or updated_by not like '%migration'
   group by 1, 2, 3 having count(*) >= 20;

-- Interface, patch notes and journal lines (47)
with t(k, uk, src) as (values
  ('Ammunition can go to another player in the trade window or on the auction house, and the Junk Dealer buys it for little. Take apart turns it into a few logs or ore, a bundle at a time.', 'Боєприпаси можна передати іншому гравцеві у вікні обміну чи продати на аукціоні, а Лахмітник купує їх за безцінь. «Розібрати» повертає з них трохи колод чи руди, по одному пучку за раз.', 'Ammunition can go to another player in the trade window or on the auction house, and the Junk Dealer buys it for little. Take apart turns it into a few logs or ore, a bundle at a time.'),
  ('Take apart', 'Розібрати', 'Take apart'),
  ('This cannot be taken apart.', 'Це не розбирається.', 'This cannot be taken apart.'),
  ('It comes apart by the bundle: you need {0} of them.', 'Розбирається пучками: треба {0} шт.', 'It comes apart by the bundle: you need {0} of them.'),
  ('Bundles of {0}', 'Пучків по {0}', 'Bundles of {0}'),
  ('You get {0}.', 'Отримаєш: {0}.', 'You get {0}.'),
  ('Take {0} apart', 'Розібрати: {0}', 'Take {0} apart'),
  ('Ore, wood, herbs, hides, gems, ingots, planks, leather and essence from the Resource Bag, dishes and drinks from the Larder, and arrows, bolts and shot from the ammunition slot.', 'Руда, деревина, трави, шкури, самоцвіти, злитки, дошки, шкіра й есенції з Сумки ресурсів, страви й напої з Комори страв, а також стріли, болти й кулі з комірки боєприпасів.', 'Ore, wood, herbs, hides, gems, ingots, planks, leather and essence from the Resource Bag, dishes and drinks from the Larder, and arrows, bolts and shot from the ammunition slot.'),
  ('Materials and ammunition', 'Матеріали й боєприпаси', 'Materials and ammunition'),
  ('<strong>🤝 Trade</strong>: swap items, materials, dishes, ammunition and gold with a hero standing in the same place. They get a request in the corner of the screen and press <strong>Open trade</strong>. Each side puts in up to 12 items from the bag (not worn or locked ones) and some gold, then presses <strong>Update offer</strong>. Under <strong>Add materials, dishes and ammunition</strong> each side can also put in up to 12 kinds of goods by count, from the Resource Bag, the Larder and the ammunition slot, and press <strong>Update goods</strong>. Nobody can be handed more ammunition than they can carry, and it does not change hands while either of you is in a fight. The other side sees your items with their requirements and can compare each with what they wear. When both press <strong>Accept</strong> on the same offer, the swap happens at once; any change clears both accepts, so nobody can be tricked by a last-second swap. Both of you must still be in the same place, have the gold and the goods, and have room in the bag and the Resource Bag (dishes go to the Larder and need no room). A trade with no changes for 15 minutes closes by itself, and <strong>Call it off</strong> closes it any time.', '<strong>🤝 Обмін</strong>: обмінюйся речами, матеріалами, стравами, боєприпасами й золотом із героєм, що стоїть у тому самому місці. Він отримує запит у кутку екрана й натискає <strong>Відкрити обмін</strong>. Кожна сторона кладе до 12 речей із сумки (не вдягнених і не замкнених) та трохи золота, а тоді натискає <strong>Оновити пропозицію</strong>. У розділі <strong>Додати матеріали, страви й боєприпаси</strong> кожна сторона може також покласти до 12 видів товарів за кількістю з Сумки ресурсів, Комори страв і комірки боєприпасів і натиснути <strong>Оновити товари</strong>. Ніхто не отримає більше боєприпасів, ніж може понести, а доки хтось із вас у бою, вони не переходять з рук у руки. Інша сторона бачить твої речі з їхніми вимогами й може порівняти кожну з тим, що носить. Коли обидва натискають <strong>Прийняти</strong> на ту саму пропозицію, обмін стається одразу; будь-яка зміна скасовує обидва прийняття, тож нікого не ошукають підміною в останню мить. Ви обидва й далі маєте бути в тому самому місці, мати золото й товари та місце в сумці й Сумці ресурсів (страви йдуть до Комори й місця не потребують). Обмін без змін 15 хвилин закривається сам, а <strong>Скасувати</strong> закриває його будь-коли.', '<strong>🤝 Trade</strong>: swap items, materials, dishes, ammunition and gold with a hero standing in the same place. They get a request in the corner of the screen and press <strong>Open trade</strong>. Each side puts in up to 12 items from the bag (not worn or locked ones) and some gold, then presses <strong>Update offer</strong>. Under <strong>Add materials, dishes and ammunition</strong> each side can also put in up to 12 kinds of goods by count, from the Resource Bag, the Larder and the ammunition slot, and press <strong>Update goods</strong>. Nobody can be handed more ammunition than they can carry, and it does not change hands while either of you is in a fight. The other side sees your items with their requirements and can compare each with what they wear. When both press <strong>Accept</strong> on the same offer, the swap happens at once; any change clears both accepts, so nobody can be tricked by a last-second swap. Both of you must still be in the same place, have the gold and the goods, and have room in the bag and the Resource Bag (dishes go to the Larder and need no room). A trade with no changes for 15 minutes closes by itself, and <strong>Call it off</strong> closes it any time.'),
  ('<strong>Ammunition</strong> has a slot of its own on the Hero tab, so it never takes bag space. Bows shoot <strong>arrows</strong>, crossbows <strong>bolts</strong>, pistols, muskets and blunderbusses <strong>shot</strong>. The Fletcher sells all three, and the Ranged Workshop makes them for less: arrows and bolts with Woodworking, shot with Smithing. Players can trade it and sell it to each other, and the Junk Dealer buys it for little. Pick which to shoot, or let the game use your strongest. Each hit uses one; the fight screen shows how many are left. The attack of the ammunition adds to the weapon, and a better made weapon gets more out of it. With none left the weapon hits for 60%.', '<strong>Боєприпаси</strong> мають власну комірку на вкладці «Герой», тож ніколи не займають місця в сумці. Луки стріляють <strong>стрілами</strong>, арбалети <strong>болтами</strong>, пістолі, мушкети й мушкетони <strong>кулями</strong>. Стрілороб продає всі три види, а в Стрілецькій майстерні зробити їх дешевше: стріли й болти Обробкою деревини, кулі Ковальством. Гравці можуть обмінюватися ними й продавати їх одне одному, а Лахмітник купує їх за безцінь. Обери, чим стріляти, або хай гра бере найсильніші. Кожне влучання витрачає одну штуку; на екрані бою видно, скільки лишилося. Атака боєприпасів додається до зброї, і що краще зроблена зброя, то більше вона з них бере. Коли запас скінчився, зброя б’є на 60%.', '<strong>Ammunition</strong> has a slot of its own on the Hero tab, so it never takes bag space. Bows shoot <strong>arrows</strong>, crossbows <strong>bolts</strong>, pistols, muskets and blunderbusses <strong>shot</strong>. The Fletcher sells all three, and the Ranged Workshop makes them for less: arrows and bolts with Woodworking, shot with Smithing. Players can trade it and sell it to each other, and the Junk Dealer buys it for little. Pick which to shoot, or let the game use your strongest. Each hit uses one; the fight screen shows how many are left. The attack of the ammunition adds to the weapon, and a better made weapon gets more out of it. With none left the weapon hits for 60%.'),
  ('<strong>Taking ammunition apart</strong>: in the ammunition slot on the Hero tab, press <strong>Take apart</strong>. It goes by the bundle (400, or 300 for some elemental ones). Arrows and bolts give back logs and shot gives back ore, of their own tier and worth about a quarter of what making them takes.', '<strong>Розбирання боєприпасів</strong>: у комірці боєприпасів на вкладці «Герой» натисни <strong>Розібрати</strong>. Розбирається пучками (по 400, а деякі стихійні по 300). Стріли й болти повертають колоди, а кулі руду свого рівня, вартістю приблизно в чверть того, що йде на виготовлення.', '<strong>Taking ammunition apart</strong>: in the ammunition slot on the Hero tab, press <strong>Take apart</strong>. It goes by the bundle (400, or 300 for some elemental ones). Arrows and bolts give back logs and shot gives back ore, of their own tier and worth about a quarter of what making them takes.'),
  ('<strong>Selling ammunition</strong>: the Junk Dealer buys arrows, bolts and shot from your ammunition slot for a sixth of what the Fletcher asks, counted over the whole sale.', '<strong>Продаж боєприпасів</strong>: Лахмітник купує стріли, болти й кулі з твоєї комірки боєприпасів за шосту частину ціни Стрілороба, порахованої з усього продажу разом.', '<strong>Selling ammunition</strong>: the Junk Dealer buys arrows, bolts and shot from your ammunition slot for a sixth of what the Fletcher asks, counted over the whole sale.'),
  ('<strong>Ammunition at the auction house</strong>: arrows, bolts and shot are on the Materials side too, sold by the hundred from your ammunition slot, and you set the price for 100. A buyer takes any number of hundreds, up to what they can carry. Take back returns what is left to the slot.', '<strong>Боєприпаси на аукціоні</strong>: стріли, болти й кулі теж стоять на боці матеріалів, їх продають сотнями з комірки боєприпасів, а ціну ти ставиш за 100 штук. Покупець бере скільки завгодно сотень, але не більше, ніж може понести. Що не продалося, можна забрати назад у комірку.', '<strong>Ammunition at the auction house</strong>: arrows, bolts and shot are on the Materials side too, sold by the hundred from your ammunition slot, and you set the price for 100. A buyer takes any number of hundreds, up to what they can carry. Take back returns what is left to the slot.'),
  ('He buys items, materials, spare consumables and ammunition.', 'Він скуповує речі, матеріали, зайві витратні матеріали й боєприпаси.', 'He buys items, materials, spare consumables and ammunition.'),
  ('{0} ammunition', 'боєприпасів: {0}', '{0} ammunition'),
  ('{0}, he pays a sixth of the Fletcher price', '{0}, він платить шосту частину ціни Стрілороба', '{0}, he pays a sixth of the Fletcher price'),
  ('{0} gold for all of them', '{0} золота за все', '{0} gold for all of them'),
  ('Ammunition is sold by the hundred: its price is for 100 pieces, and it goes to your ammunition slot.', 'Боєприпаси продають сотнями: ціна за 100 штук, і вони йдуть у твою комірку боєприпасів.', 'Ammunition is sold by the hundred: its price is for 100 pieces, and it goes to your ammunition slot.'),
  ('+{0} attack ·', '+{0} до атаки ·', '+{0} attack ·'),
  ('How many hundreds: {0}', 'Скільки сотень: {0}', 'How many hundreds: {0}'),
  ('Price for 100', 'Ціна за 100', 'Price for 100'),
  ('List {0} for {1} gold a hundred', 'Виставити {0} по {1} золота за сотню', 'List {0} for {1} gold a hundred'),
  ('Pick a material from your Resource Bag, a dish from your Larder or ammunition from your ammunition slot, then say how many and the price for one (ammunition goes by the hundred). Buyers can take any part of the stack. The fee ({0}% of the whole stack, at least 1 gold; half for your guild only, one and a half times for everyone) is kept even if nothing sells; each sale pays you the price minus a 5% cut. You can have {1} material listings up, apart from your item listings.', 'Вибери матеріал із Сумки ресурсів, страву з Комори страв або боєприпаси з комірки боєприпасів, тоді вкажи кількість і ціну за одиницю (боєприпаси йдуть сотнями). Покупці можуть узяти будь-яку частину стосу. Внесок ({0}% від усього стосу, щонайменше 1 золото; половина, якщо лише для твоєї гільдії, у півтора раза більше, якщо для всіх) не повертається, навіть якщо нічого не продасться. Кожен продаж приносить тобі ціну мінус 5% комісії. Стосів матеріалів можна виставити водночас: {1}, окремо від предметів.', 'Pick a material from your Resource Bag, a dish from your Larder or ammunition from your ammunition slot, then say how many and the price for one (ammunition goes by the hundred). Buyers can take any part of the stack. The fee ({0}% of the whole stack, at least 1 gold; half for your guild only, one and a half times for everyone) is kept even if nothing sells; each sale pays you the price minus a 5% cut. You can have {1} material listings up, apart from your item listings.'),
  ('From your ammunition slot', 'З комірки боєприпасів', 'From your ammunition slot'),
  ('price for 100', 'ціна за 100', 'price for 100'),
  ('The Fletcher asks about {0} gold for 100 of them.', 'Стрілороб бере за 100 таких приблизно {0} золота.', 'The Fletcher asks about {0} gold for 100 of them.'),
  ('Listed by the hundred', 'Виставляються сотнями', 'Listed by the hundred'),
  ('The rest is back in your ammunition slot', 'Решта повернулася в комірку боєприпасів', 'The rest is back in your ammunition slot'),
  ('You have no materials, dishes or ammunition.', 'У тебе немає ні матеріалів, ні страв, ні боєприпасів.', 'You have no materials, dishes or ammunition.'),
  ('Put in items, materials, dishes, ammunition and gold, then press Accept. You trade when both of you have accepted the same offer: any change takes both acceptances back.', 'Клади речі, матеріали, страви, боєприпаси й золото, а тоді натисни «Прийняти». Обмін відбувається, коли обоє прийняли ту саму пропозицію: будь-яка зміна знімає обидві згоди.', 'Put in items, materials, dishes, ammunition and gold, then press Accept. You trade when both of you have accepted the same offer: any change takes both acceptances back.'),
  ('Add materials, dishes and ammunition', 'Додати матеріали, страви й боєприпаси', 'Add materials, dishes and ammunition'),
  ('You cannot carry that much ammunition.', 'Стільки боєприпасів тобі не понести.', 'You cannot carry that much ammunition.'),
  ('You have room for {0} more of that kind.', 'Місця для цього виду лишилося на {0} шт.', 'You have room for {0} more of that kind.'),
  ('Bought. It is in your ammunition slot.', 'Куплено. Це у твоїй комірці боєприпасів.', 'Bought. It is in your ammunition slot.'),
  ('Back in your ammunition slot.', 'Знову в комірці боєприпасів.', 'Back in your ammunition slot.'),
  ('Taken apart: {0}.', 'Розібрано: {0}.', 'Taken apart: {0}.'),
  ('Sold ammunition to the Junk Dealer: {0} for {1} gold.', 'Продано боєприпаси Лахмітнику: {0} шт. за {1} золота.', 'Sold ammunition to the Junk Dealer: {0} for {1} gold.'),
  ('You put {0} × {1} up for auction at {2} gold a hundred (fee {3}).', 'Ти виставляєш на аукціон {0} × {1} по {2} золота за сотню (внесок {3}).', 'You put {0} × {1} up for auction at {2} gold a hundred (fee {3}).'),
  ('You take {0} × {1} apart: {2}.', 'Ти розбираєш {0} × {1}: {2}.', 'You take {0} × {1} apart: {2}.'),
  ('How many hundreds', 'Скільки сотень', 'How many hundreds'),
  ('Powder for Sale', 'Порох на продаж', 'Powder for Sale'),
  ('Ammunition can change hands. Put arrows, bolts or shot from your ammunition slot into a trade with another hero, by the piece.', 'Боєприпаси тепер переходять з рук у руки. Клади стріли, болти чи кулі з комірки боєприпасів в обмін з іншим героєм, поштучно.', 'Ammunition can change hands. Put arrows, bolts or shot from your ammunition slot into a trade with another hero, by the piece.'),
  ('The auction house sells ammunition too, on the Materials and ammunition side. You list it by the hundred and set the price for 100.', 'Боєприпаси продають і на аукціоні, на боці «Матеріали й боєприпаси». Виставляєш їх сотнями, а ціну ставиш за 100 штук.', 'The auction house sells ammunition too, on the Materials and ammunition side. You list it by the hundred and set the price for 100.'),
  ('The Junk Dealer now buys ammunition, for a sixth of what the Fletcher asks.', 'Лахмітник тепер купує боєприпаси, за шосту частину ціни Стрілороба.', 'The Junk Dealer now buys ammunition, for a sixth of what the Fletcher asks.'),
  ('Ammunition can be taken apart. In the ammunition slot, a bundle of arrows or bolts gives back logs of its tier and a bundle of shot gives back ore.', 'Боєприпаси можна розібрати. У комірці боєприпасів пучок стріл чи болтів повертає колоди свого рівня, а пучок куль руду.', 'Ammunition can be taken apart. In the ammunition slot, a bundle of arrows or bolts gives back logs of its tier and a bundle of shot gives back ore.'),
  ('Nobody can be handed or buy more ammunition than they can carry (the last hundred you buy may go a little over), and ammunition does not change hands in the middle of a fight.', 'Ніхто не отримає й не купить більше боєприпасів, ніж може понести (остання куплена сотня може трохи перевищити межу), а посеред бою боєприпаси не переходять з рук у руки.', 'Nobody can be handed or buy more ammunition than they can carry (the last hundred you buy may go a little over), and ammunition does not change hands in the middle of a fight.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0386 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (3)
with t(k, uk, src) as (values
  ('e_ammo_room_lots', 'Місця вистачить лише ще на стільки сотень: {0}', 'There is room for only {0} more hundreds'),
  ('e_trade_ammo_fight', '{0} зараз у бою: боєприпаси не переходять з рук у руки, доки бій не скінчиться', '{0} is in a fight: ammunition cannot change hands until it ends'),
  ('e_trade_ammo_full', '{0} не понесе стільки боєприпасів', '{0} cannot carry that much ammunition')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, pg_temp.names(l.code, t.uk), t.src, '0386 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

drop table if exists pg_temp.came_in_bulk;
notify pgrst, 'reload schema';
