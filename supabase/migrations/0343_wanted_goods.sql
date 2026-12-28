-- Wanted goods: buying orders for materials, for everybody.
--
--   1. want_orders: a hero says what they need, how many (up to 999) and the price for one (at least what the Junk Dealer pays). The gold for all of
--      it is set aside at once, together with the fee of 2 %; an order stands seven days, a hero has at most five. Who may see it is chosen as for a
--      lot in the auction house, and auction_can_see() decides both.
--   2. Whoever stands at an auction house or at the board of a village sells into it, in part too. The seller is paid at once out of the gold that
--      was set aside, less the same cut of 5 % as in the market, and the goods go as a parcel to the city of the order.
--      Every piece and every coin is somewhere at every step: the table itself holds `kept` to exactly what the missing pieces cost.
--   3. What runs out or is taken back gives its gold back. A purse that cannot hold it leaves it with the order until there is room.
--   4. The quartermaster of every capital asks for three raw materials a day, for the heroes of that kingdom: those that the material market was offered
--      least of in the last week, one of the lower, the middle and the higher tiers. The crown pays; the goods are used up.
--      The numbers stand in combat_tune (want_*); want_crown_n = 0 switches the quartermasters off.
--
-- want_list() is a question and stands in play_rules; the three that touch another hero's gold and goods never do. It runs in one transaction and may be run again.
create or replace function pg_temp.patch(fn regprocedure, mark text, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(mark in src) > 0 then return; end if;
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val) values
  ('want_max', 5),              -- open orders of one hero
  ('want_days', 7),             -- how long an order stands
  ('want_crown_n', 3),          -- what a quartermaster asks for on one day
  ('want_crown_qty', 200),      -- pieces of each
  ('want_crown_pay', 1.6)       -- for one, in times of what the Junk Dealer pays: 80 % of the price in a shop, which is twice that
on conflict (key) do nothing;

create table if not exists public.want_orders (
  id bigint generated always as identity primary key,
  buyer_id uuid references public.characters(id) on delete cascade,     -- the hero who asks; an order goes with its hero
  buyer_name text not null,
  crown text references public.sides(id) on delete cascade,             -- or the side whose quartermaster asks
  resource_id text not null references public.resources(id),
  qty int not null check (qty between 1 and 999),
  filled int not null default 0,
  unit_price int not null check (unit_price between 1 and 10000000),
  kept bigint not null check (kept >= 0),                                -- the buyer's gold that lies with the order
  city text not null,                                                    -- the post the goods go to
  scope text not null default 'global' check (scope in ('guild', 'kingdom', 'global')),
  scope_ref text,
  parcel bigint,                                                         -- the parcel on the road that takes more of the same
  status text not null default 'open' check (status in ('open', 'done', 'cancelled', 'expired')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  closed_at timestamptz,
  constraint want_orders_who check (num_nonnulls(buyer_id, crown) = 1),
  constraint want_orders_filled check (filled between 0 and qty),
  -- The gold of an open order is exactly the price of what is still missing. One that ran out has all of it, or gave all of it back.
  constraint want_orders_kept check (case when crown is not null or status in ('done', 'cancelled') then kept = 0
                                          when status = 'open' then kept = (qty - filled)::bigint * unit_price
                                          else kept in (0, (qty - filled)::bigint * unit_price) end)
);
alter table public.want_orders enable row level security;
create index if not exists want_orders_open on public.want_orders (resource_id, unit_price desc) where status = 'open';
create index if not exists want_orders_ends on public.want_orders (expires_at) where status = 'open';
create index if not exists want_orders_buyer on public.want_orders (buyer_id, status) where buyer_id is not null;
create index if not exists want_orders_crown on public.want_orders (crown, expires_at) where crown is not null;

/** The hero, at an auction house of a city or at the board of a village: the two places where goods are handed in. */
create or replace function public.want_place() returns public.characters
language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_hero();
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if exists (select 1 from public.zones z where z.id = c.location and not z.city and z.trade is not null) then
    if c.action is not null then raise exception '%', public.busy_why(c); end if;
  else
    c := public.city_require('auction');
  end if;
  if c.level < public.auction_level() then
    raise exception 'The auction house opens to you at level %', public.auction_level() using detail = public.err_ev('e_auction_house_opens_at', jsonb_build_array(public.auction_level()));
  end if;
  return c;
end $$;

create or replace function public.want_json(o public.want_orders, cid uuid) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare r public.resources;
begin
  select * into r from public.resources where id = o.resource_id;
  return jsonb_build_object('id', o.id, 'resource_id', r.id, 'name', r.name, 'kind', r.kind, 'tier', r.tier, 'value', r.value,
    'qty', o.qty, 'filled', o.filled, 'left', o.qty - o.filled, 'price', o.unit_price, 'kept', case when o.buyer_id = cid then o.kept else 0 end,
    'buyer', case when o.crown is null then o.buyer_name end, 'crown', o.crown, 'mine', coalesce(o.buyer_id = cid, false),
    'city', o.city, 'city_name', (select z.name from public.zones z where z.id = o.city), 'scope', o.scope,
    'status', case when o.status = 'open' and o.expires_at <= now() then 'expired' else o.status end, 'expires_at', o.expires_at, 'closed_at', o.closed_at);
end $$;

/**
 * What is wanted, thirty on a page, and the hero's own orders. p_sort: 'have' = what the hero carries first (then the best pay against the Junk Dealer),
 * 'dear' = most gold for one, 'new', 'tier'. p_res = only this material (the Item database).
 */
create or replace function public.want_list(p_search text default null, p_kind text default null, p_tier integer default null, p_sort text default 'have', p_page integer default 0, p_res text default null)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); q text := lower(coalesce(p_search, ''));
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  return jsonb_build_object(
    'max', public.ct('want_max')::int, 'days', public.ct('want_days')::int,
    'orders', coalesce((select jsonb_agg(public.want_json(x.rec, c.id) order by x.rn) from (
      select o as rec, row_number() over (order by
          case when p_sort = 'have' then coalesce(h.qty, 0) = 0 end,
          case when p_sort = 'dear' then o.unit_price end desc,
          case when p_sort = 'new' then o.id end desc,
          case when p_sort = 'tier' then r.tier end desc,
          o.unit_price::numeric / greatest(1, r.value) desc, o.unit_price desc, o.id) rn
        from public.want_orders o
        join public.resources r on r.id = o.resource_id
        left join public.character_resources h on h.character_id = c.id and h.resource_id = o.resource_id
       where o.status = 'open' and o.expires_at > now() and o.buyer_id is distinct from c.id
         and public.auction_can_see(c.id, o.scope, o.scope_ref)
         and (p_res is null or o.resource_id = p_res)
         and (coalesce(p_kind, '') = '' or r.kind = p_kind)
         and (coalesce(p_tier, 0) = 0 or r.tier = p_tier)
         and (q = '' or position(q in lower(r.name)) > 0)
       order by rn offset greatest(0, coalesce(p_page, 0)) * 30 limit 30) x), '[]'::jsonb),
    'mine', case when p_res is null then coalesce((select jsonb_agg(public.want_json(o, c.id) order by o.id desc) from public.want_orders o
       where o.buyer_id = c.id and (o.status = 'open' or o.kept > 0 or o.closed_at > now() - interval '3 days')), '[]'::jsonb) end);
end $$;

/** A hero asks for a material. The gold for all of it leaves the purse now, and the fee with it. */
create or replace function public.want_post(p_res text, p_qty integer, p_price integer, p_scope text default 'global') returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare c public.characters; r public.resources; sc text := coalesce(nullif(p_scope, ''), 'global'); ref text; total bigint; fee int; tax bigint; days int := public.ct('want_days')::int; o public.want_orders;
begin
  c := public.city_require('auction');
  if c.level < public.auction_level() then
    raise exception 'The auction house opens to you at level %', public.auction_level() using detail = public.err_ev('e_auction_house_opens_at', jsonb_build_array(public.auction_level()));
  end if;
  perform public.city_gate_check(c.id);
  select * into r from public.resources where id = p_res;
  if r.id is null then raise exception 'Unknown material' using detail = public.err_ev('e_unknown_material', '[]'::jsonb); end if;
  if coalesce(p_qty, 0) not between 1 and 999 then
    raise exception 'Ask for 1 to % pieces', 999 using detail = public.err_ev('e_want_qty', jsonb_build_array(999));
  end if;
  if p_price is null or p_price < greatest(1, r.value) or p_price > 10000000 then
    raise exception 'Offer at least % gold for one, as the Junk Dealer does', greatest(1, r.value) using detail = public.err_ev('e_want_price', jsonb_build_array(greatest(1, r.value)));
  end if;
  total := p_price::bigint * p_qty;
  if total > 2000000000 then raise exception 'An order can be worth 2,000,000,000 gold at most. Ask for fewer' using detail = public.err_ev('e_want_total', '[]'::jsonb); end if;
  if (select count(*) from public.want_orders where buyer_id = c.id and (status = 'open' or kept > 0)) >= public.ct('want_max')::int then
    raise exception 'You can have % orders at a time', public.ct('want_max')::int using detail = public.err_ev('e_want_max', jsonb_build_array(public.ct('want_max')::int));
  end if;
  ref := public.auction_scope_ref(c.id, sc);
  fee := public.side_auction_fee(c.id, total::int);
  if c.gold < total + fee then
    raise exception 'That takes % gold: % for the goods and a fee of %', total + fee, total, fee using detail = public.err_ev('e_want_gold', jsonb_build_array(total + fee, total, fee));
  end if;
  update public.characters set gold = gold - (total + fee)::int where id = c.id;
  tax := public.city_tax(c.id, total + fee, 'auction_tax');
  insert into public.want_orders (buyer_id, buyer_name, resource_id, qty, unit_price, kept, city, scope, scope_ref, expires_at)
  values (c.id, c.name, r.id, p_qty, p_price, total, c.location, sc, ref, now() + make_interval(days => days)) returning * into o;
  perform public.write_log(c.id, 'trade', format('You ask for %s × %s at %s gold each. Set aside: %s gold (fee %s).', p_qty, r.name, p_price, total, fee));
  perform public.ember_do(c.id, 'auction');
  return public.want_json(o, c.id) || jsonb_build_object('fee', fee, 'tax', tax);
end $$;

/** A hero sells into an order: as many as asked for, or as many as are still missing. Two at the same moment: the second finds what the first has left. */
create or replace function public.want_sell(p_order bigint, p_qty integer) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare me uuid := (public.my_character()).id; c public.characters; o public.want_orders; r public.resources; n int; cost bigint; pay bigint; secs int; pid bigint;
begin
  if me is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into o from public.want_orders where id = p_order for update;      -- the order first, then both heroes
  perform public.heroes_lock(array[me, o.buyer_id]);
  c := public.want_place();
  if o.id is null or o.status <> 'open' or o.expires_at <= now() or not public.auction_can_see(c.id, o.scope, o.scope_ref) then
    raise exception 'Nobody asks for that any more' using detail = public.err_ev('e_want_gone', '[]'::jsonb);
  end if;
  if o.buyer_id = c.id then raise exception 'That is your own order' using detail = public.err_ev('e_want_own', '[]'::jsonb); end if;
  perform public.city_gate_check(c.id);
  if coalesce(p_qty, 0) < 1 then raise exception 'Sell at least 1' using detail = public.err_ev('e_want_sell_one', '[]'::jsonb); end if;
  n := least(p_qty, o.qty - o.filled);
  cost := o.unit_price::bigint * n;
  pay := cost - public.auction_cut(cost::int);
  if c.gold::bigint + pay > 2000000000 then
    raise exception 'Your purse cannot hold % more gold', pay using detail = public.err_ev('e_want_purse', jsonb_build_array(pay));
  end if;
  select * into r from public.resources where id = o.resource_id;
  perform public.res_take(c.id, r.id, n);
  update public.characters set gold = gold + pay::int where id = c.id;
  if o.crown is null then
    -- The goods: into the parcel of this order that is still on the road, or into a new one. It comes from the auction house, so there is nobody it could go back to.
    secs := public.mail_parcel_secs(c.location, o.city);
    update public.mail m set res = jsonb_build_object(r.id, (m.res ->> r.id)::int + n), subject = left(format('Order: %s × %s', (m.res ->> r.id)::int + n, r.name), 60),
           arrives_at = greatest(m.arrives_at, now() + make_interval(secs => secs))
     where m.id = o.parcel and m.to_id = o.buyer_id and m.post = o.city and m.arrives_at > now() and m.collected_at is null returning m.id into pid;
    if pid is null then
      insert into public.mail (from_id, from_name, to_id, subject, body, gold, res, post, from_post, arrives_at)
      values (null, 'Auction house', o.buyer_id, left(format('Order: %s × %s', n, r.name), 60), '', 0, jsonb_build_object(r.id, n), o.city, c.location, now() + make_interval(secs => secs))
      returning id into pid;
    end if;
  end if;
  update public.want_orders set filled = filled + n, kept = case when crown is null then kept - cost else 0 end, parcel = pid,
         status = case when filled + n = qty then 'done' else 'open' end, closed_at = case when filled + n = qty then now() end
   where id = o.id returning * into o;
  perform public.write_log(c.id, 'trade', format('Sold %s × %s for %s gold.', n, r.name, pay));
  if o.crown is null then
    if o.status = 'done' then
      perform public.write_log(o.buyer_id, 'trade', format('Your order is filled: the last %s of %s × %s are on their way to %s.', n, o.qty, r.name, (select name from public.zones where id = o.city)));
    else
      perform public.write_log(o.buyer_id, 'trade', format('Your order: %s × %s are on their way to %s, %s are still missing.', n, r.name, (select name from public.zones where id = o.city), o.qty - o.filled));
    end if;
  end if;
  perform public.ember_do(c.id, 'auction');
  return public.want_json(o, c.id) || jsonb_build_object('sold', n, 'paid', pay);
end $$;

/** Ends an order and gives the gold back that is still with it. False: the purse has no room for it, so it stays with the order. Order and hero are locked by whoever calls. */
create or replace function public.want_close(p_order bigint, p_status text) returns boolean
language plpgsql security definer set search_path to 'public' as $$
declare o public.want_orders; what text; fits boolean;
begin
  select * into o from public.want_orders where id = p_order for update;
  if o.id is null or (o.status <> 'open' and o.kept = 0) then return true; end if;
  if o.kept > 0 then
    update public.characters set gold = gold + o.kept::int where id = o.buyer_id and gold::bigint + o.kept <= 2000000000;
    fits := found;
  else fits := true; end if;
  if not fits and p_status = 'cancelled' then return false; end if;
  update public.want_orders set status = p_status, kept = case when fits then 0 else kept end, closed_at = coalesce(closed_at, now()) where id = o.id;
  if o.crown is null and p_status = 'expired' and o.status = 'open' then
    what := (select name from public.resources where id = o.resource_id);
    perform public.write_log(o.buyer_id, 'trade', case when fits then format('Your order for %s has run out: %s of %s came. %s gold is back in your purse.', what, o.filled, o.qty, o.kept)
      else format('Your order for %s has run out: %s of %s came. %s gold waits for you in the auction house.', what, o.filled, o.qty, o.kept) end);
  end if;
  return fits;
end $$;

create or replace function public.want_cancel(p_order bigint) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare me uuid := (public.my_character()).id; o public.want_orders;
begin
  if me is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into o from public.want_orders where id = p_order and buyer_id = me for update;
  if o.id is null or (o.status <> 'open' and o.kept = 0) then
    raise exception 'That order is closed' using detail = public.err_ev('e_want_closed', '[]'::jsonb);
  end if;
  perform public.my_hero();
  if not public.want_close(o.id, 'cancelled') then
    raise exception 'Your purse cannot hold % more gold', o.kept using detail = public.err_ev('e_want_purse', jsonb_build_array(o.kept));
  end if;
  return jsonb_build_object('id', o.id, 'back', o.kept);
end $$;

/** The day's orders of the quartermasters, until midnight in Kyiv (the day of the court and the embers). */
create or replace function public.want_crown_day() returns integer
language plpgsql security definer set search_path to 'public' as $$
declare d date := public.court_day(); till timestamptz := ((public.court_day() + 1)::timestamp at time zone public.clime_tz()); made int;
begin
  with offered as (
    select l.resource_id, sum(l.qty_start) n from public.resource_listings l where l.resource_id is not null and l.created_at > now() - interval '7 days' group by l.resource_id
  ), raw as (
    select r.id, r.value, (r.tier - 1) / 5 band, coalesce(f.n, 0) n from public.resources r left join offered f on f.resource_id = r.id
     where r.kind in ('ore', 'wood', 'herb', 'hide', 'rag') and r.tier <= 15
  ), capitals as (
    select s.id side, z.id city, z.name from public.sides s join public.zones z on z.id = public.side_capital_zone(s.id)
     where not exists (select 1 from public.want_orders o where o.crown = s.id and o.expires_at > now())
  ), picked as (
    select c.*, w.id, w.value, row_number() over (partition by c.side, w.band order by w.n, md5(c.side || d || w.id)) rn, w.band from capitals c cross join raw w
  )
  insert into public.want_orders (buyer_name, crown, resource_id, qty, unit_price, kept, city, scope, scope_ref, expires_at)
  select p.name, p.side, p.id, least(999, public.ct('want_crown_qty'))::int, greatest(1, floor(p.value * public.ct('want_crown_pay')))::int, 0, p.city, 'kingdom', p.side, till
    from picked p where p.rn = 1 and p.band < public.ct('want_crown_n') order by p.side, p.band;
  get diagnostics made = row_count;
  return made;
end $$;

/** Once a minute: what has run out is closed, and on a new day the quartermasters write their lists. */
create or replace function public.want_tick() returns void
language plpgsql security definer set search_path to 'public' as $$
declare ids bigint[]; i bigint;
begin
  select array_agg(x.id) into ids from (select o.id from public.want_orders o where o.status = 'open' and o.expires_at <= now() order by o.id limit 200 for update skip locked) x;
  if ids is not null then
    perform public.heroes_lock((select array_agg(o.buyer_id) from public.want_orders o where o.id = any(ids) and o.buyer_id is not null));
    foreach i in array ids loop perform public.want_close(i, 'expired'); end loop;
  end if;
  if public.ct('want_crown_n') > 0 and not exists (select 1 from public.want_orders o where o.crown is not null and o.expires_at > now()) then
    perform public.want_crown_day();
  end if;
end $$;

grant execute on function public.want_list(text, text, integer, text, integer, text), public.want_post(text, integer, integer, text), public.want_sell(bigint, integer), public.want_cancel(bigint) to authenticated;
insert into public.play_rules (fn, kind) values ('want_list', 'read') on conflict (fn) do update set kind = excluded.kind;

-- ------------------------------------------------------------------------------------------------
-- What else knows about it
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.tick_parts()'::regprocedure, 'want_tick', $a$['ladders', 'select public.ladder_week_turn()']$a$, $b$['ladders', 'select public.ladder_week_turn()'], ['wanted', 'select public.want_tick()']$b$);
-- closed orders are kept thirty days, one with gold in it as long as its hero
select pg_temp.patch('public.retention_sweep(integer)'::regprocedure, 'want_orders', $a$    ['king_nights', $q$$a$,
$b$    ['wanted', $q$delete from public.want_orders where id in (select id from public.want_orders where status <> 'open' and kept = 0 and closed_at < now() - interval '30 days' limit $1)$q$],   /* v0343 */
    ['king_nights', $q$$b$);
select pg_temp.patch('public.export_tables()'::regprocedure, 'want_orders', $a$['guild_orders', 'guild_orders', 'poster']$a$, $b$['guild_orders', 'guild_orders', 'poster'], ['wanted', 'want_orders', 'buyer_id']$b$);
-- a hero who leaves: orders before heroes, as everywhere
select pg_temp.patch('public.hero_leaves(uuid)'::regprocedure, 'want_orders', $a$  select * into c from public.characters where id = p_hero for update;
  if c.id is null then return; end if;$a$, $b$  perform 1 from public.want_orders where buyer_id = p_hero order by id for update;   /* v0343 */
  select * into c from public.characters where id = p_hero for update;
  if c.id is null then return; end if;$b$);
-- a post that is torn down hands on what is still to come
select pg_temp.patch('public.mail_post_gone(text,text,text)'::regprocedure, 'want_orders', $a$  update public.mail set from_post = p_to where from_post = p_post and collected_at is null;$a$,
$b$  update public.mail set from_post = p_to where from_post = p_post and collected_at is null;
  update public.want_orders set city = p_to where city = p_post and status = 'open';   /* v0343 */$b$);
-- the gold of the world, day by day: what lies with the orders is somebody's
select pg_temp.patch('public.world_day_note()'::regprocedure, 'want_orders', $a$(select coalesce(sum(gold), 0) from public.mail where collected_at is null)$a$,
$b$(select coalesce(sum(gold), 0) from public.mail where collected_at is null) + (select coalesce(sum(kept), 0) from public.want_orders)$b$);

-- the first lists at once
select public.want_tick();
-- ---- Ukrainian (written by npm run l10n -- 0343) ----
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

-- Interface, patch notes and journal lines (62)
with t(k, uk, src) as (values
  ('Wanted', 'Замовлення', 'Wanted'),
  ('Wanted goods', 'Замовлення на матеріали', 'Wanted goods'),
  ('My own', 'Моє', 'My own'),
  ('{0} of {1} items and {2} of {3} materials listed, {4} of {5} orders', 'Предметів виставлено: {0} з {1}, матеріалів: {2} з {3}, замовлень: {4} з {5}', '{0} of {1} items and {2} of {3} materials listed, {4} of {5} orders'),
  ('No lot fits that. Take a filter away.', 'Такого лота немає. Прибери якийсь фільтр.', 'No lot fits that. Take a filter away.'),
  ('lot of your own is|lots of your own are', 'твій лот|твої лоти|твоїх лотів', 'lot of your own is|lots of your own are'),
  ('{0} not shown here:', '{0} тут не показано:', '{0} not shown here:'),
  ('Buy {0}', 'Купити: {0}', 'Buy {0}'),
  ('Buy {0} × {1}', 'Купити: {0} × {1}', 'Buy {0} × {1}'),
  ('How many: {0}', 'Скільки: {0}', 'How many: {0}'),
  ('From {0}, on sale for another {1}.', 'Продавець: {0}. Ще продається: {1}.', 'From {0}, on sale for another {1}.'),
  ('Only for your guild', 'Лише для твоєї гільдії', 'Only for your guild'),
  ('Only for your kingdom', 'Лише для твого королівства', 'Only for your kingdom'),
  ('Say what you need: the gold waits here, the goods find you.', 'Скажи, що тобі потрібно: золото чекає тут, а товар знайде тебе сам.', 'Say what you need: the gold waits here, the goods find you.'),
  ('Nobody has asked for anything yet. Say what you need: the gold waits here, the goods find you.', 'Ніхто ще нічого не замовив. Скажи, що тобі потрібно: золото чекає тут, а товар знайде тебе сам.', 'Nobody has asked for anything yet. Say what you need: the gold waits here, the goods find you.'),
  ('Nobody asks for that right now.', 'Такого зараз ніхто не замовляє.', 'Nobody asks for that right now.'),
  ('You carry this', 'Це ти маєш із собою', 'You carry this'),
  ('Also wanted', 'Замовляють також', 'Also wanted'),
  ('What you carry', 'Спершу те, що маєш', 'What you carry'),
  ('asked by {0}', 'просить {0}', 'asked by {0}'),
  ('asked by the quartermaster', 'просить інтендант', 'asked by the quartermaster'),
  ('You get {0} gold', 'Ти отримаєш {0} золота', 'You get {0} gold'),
  ('The Junk Dealer pays {0}', 'Лахмітник дає {0}', 'The Junk Dealer pays {0}'),
  ('Sell {0} × {1}', 'Продати: {0} × {1}', 'Sell {0} × {1}'),
  ('Sold {0} × {1} for {2} gold.', 'Продано: {0} × {1} за {2} золота.', 'Sold {0} × {1} for {2} gold.'),
  ('Sold {0} × {1} for {2} gold. It goes by cart to {3}.', 'Продано: {0} × {1} за {2} золота. Товар поїде возом до міста: {3}.', 'Sold {0} × {1} for {2} gold. It goes by cart to {3}.'),
  ('What heroes and the quartermaster of your capital ask for. You are paid at once, less 5%, and a cart takes the goods along. To ask for something yourself, go to an auction house.', 'Що просять герої та інтендант твоєї столиці. Тобі платять одразу, мінус 5 %, а товар забирає віз. Щоб замовити щось самому, завітай на аукціон.', 'What heroes and the quartermaster of your capital ask for. You are paid at once, less 5%, and a cart takes the goods along. To ask for something yourself, go to an auction house.'),
  ('Ask for something', 'Зробити замовлення', 'Ask for something'),
  ('What do you need?', 'Що тобі потрібно?', 'What do you need?'),
  ('The Junk Dealer pays {0}, and nobody sells for less. You have {1} with you.', 'Лахмітник дає {0}, дешевше ніхто не продасть. Із собою в тебе: {1}.', 'The Junk Dealer pays {0}, and nobody sells for less. You have {1} with you.'),
  ('Who may sell to you', 'Хто може тобі продати', 'Who may sell to you'),
  ('Only your guild sees it', 'Бачить лише твоя гільдія', 'Only your guild sees it'),
  ('Only heroes of your kingdom see it', 'Бачать лише герої твого королівства', 'Only heroes of your kingdom see it'),
  ('Every hero sees it', 'Бачать усі герої', 'Every hero sees it'),
  ('Fee (2%), kept in any case', 'Плата (2 %), не повертається', 'Fee (2%), kept in any case'),
  ('Set aside {0} gold', 'Відкласти {0} золота', 'Set aside {0} gold'),
  ('Set aside: {0} gold. The goods will come to you by post.', 'Відкладено золота: {0}. Товар прийде тобі поштою.', 'Set aside: {0} gold. The goods will come to you by post.'),
  ('The gold is set aside at once, with a fee of 2%. An order stands for {0} days, and you can have {1} at a time. Heroes sell into it at any auction house or village board, also in part, and the goods come to this city as a parcel. What nobody brings comes back to you as gold.', 'Золото відкладається одразу, разом із платою 2 %. Замовлення діє стільки днів: {0}. Одночасно їх можна мати: {1}. Герої продають тобі на будь-якому аукціоні чи біля сільської дошки, можна й частинами, а товар приходить посилкою до цього міста. За те, чого ніхто не приніс, золото повернеться до тебе.', 'The gold is set aside at once, with a fee of 2%. An order stands for {0} days, and you can have {1} at a time. Heroes sell into it at any auction house or village board, also in part, and the goods come to this city as a parcel. What nobody brings comes back to you as gold.'),
  ('You have {0} orders already: take one back first.', 'У тебе вже стільки замовлень: {0}. Спершу забери одне назад.', 'You have {0} orders already: take one back first.'),
  ('Ask for 1 to {0} pieces.', 'Замовити можна від 1 до {0} штук.', 'Ask for 1 to {0} pieces.'),
  ('Offer at least {0} gold for one: that is what the Junk Dealer pays.', 'Пропонуй щонайменше {0} золота за одиницю: стільки дає Лахмітник.', 'Offer at least {0} gold for one: that is what the Junk Dealer pays.'),
  ('That is more gold than an order can hold.', 'Стільки золота в одне замовлення не вміститься.', 'That is more gold than an order can hold.'),
  ('{0} paid; you got {1} gold.', 'Покупець: {0}. Ти отримуєш {1} золота.', '{0} paid; you got {1} gold.'),
  ('Sold: {0} of {1}', 'Продано: {0} з {1}', 'Sold: {0} of {1}'),
  ('you got {0} gold', 'ти отримуєш {0} золота', 'you got {0} gold'),
  ('What you asked for', 'Твої замовлення', 'What you asked for'),
  ('You have asked for nothing.', 'Ти ще нічого не замовляєш.', 'You have asked for nothing.'),
  ('Came: {0} of {1}', 'Прибуло: {0} з {1}', 'Came: {0} of {1}'),
  ('{0} gold set aside · to {1} · ends in {2}', 'Відкладено золота: {0} · місто: {1} · завершиться через {2}', '{0} gold set aside · to {1} · ends in {2}'),
  ('All of them came, or are on their way to {0}.', 'Усе прибуло або вже в дорозі. Місто: {0}.', 'All of them came, or are on their way to {0}.'),
  ('It has run out. {0} gold waits for you here.', 'Час минув. Тут на тебе чекає {0} золота.', 'It has run out. {0} gold waits for you here.'),
  ('It has run out. The rest of the gold is back in your purse.', 'Час минув. Решта золота знову у твоєму гаманці.', 'It has run out. The rest of the gold is back in your purse.'),
  ('Take the gold', 'Забрати золото', 'Take the gold'),
  ('{0} gold is back in your purse.', 'Золота знову у твоєму гаманці: {0}.', '{0} gold is back in your purse.'),
  ('Wanted: {0} at {1} gold in {2}.', 'Замовляють: {0} шт. по {1} золота, місто: {2}.', 'Wanted: {0} at {1} gold in {2}.'),
  ('Orders for it: {0}.', 'Усього замовлень: {0}.', 'Orders for it: {0}.'),
  ('Any auction house and any village board takes it.', 'Здати можна на будь-якому аукціоні й біля будь-якої сільської дошки.', 'Any auction house and any village board takes it.'),
  ('You ask for {0} × {1} at {2} gold each. Set aside: {3} gold (fee {4}).', 'Твоє замовлення: {0} × {1} по {2} золота. Відкладено золота: {3} (плата {4}).', 'You ask for {0} × {1} at {2} gold each. Set aside: {3} gold (fee {4}).'),
  ('Your order is filled: the last {0} of {1} × {2} are on their way to {3}.', 'Замовлення виконано: останні {0} із {1} × {2} вже в дорозі. Місто: {3}.', 'Your order is filled: the last {0} of {1} × {2} are on their way to {3}.'),
  ('Your order: {0} × {1} are on their way to {2}, {3} are still missing.', 'Твоє замовлення: {0} × {1} вже в дорозі. Місто: {2}. Ще бракує: {3}.', 'Your order: {0} × {1} are on their way to {2}, {3} are still missing.'),
  ('Your order for {0} has run out: {1} of {2} came. {3} gold is back in your purse.', 'Час твого замовлення минув ({0}). Прибуло: {1} з {2}. Золота знову у твоєму гаманці: {3}.', 'Your order for {0} has run out: {1} of {2} came. {3} gold is back in your purse.'),
  ('Your order for {0} has run out: {1} of {2} came. {3} gold waits for you in the auction house.', 'Час твого замовлення минув ({0}). Прибуло: {1} з {2}. На аукціоні на тебе чекає {3} золота.', 'Your order for {0} has run out: {1} of {2} came. {3} gold waits for you in the auction house.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0343 migration'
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

-- Error codes (10)
with t(k, uk, src) as (values
  ('e_want_closed', 'Це замовлення вже закрите', 'That order is closed'),
  ('e_want_gold', 'Для цього потрібно {0} золота: {1} за товар і {2} плати', 'That takes {0} gold: {1} for the goods and a fee of {2}'),
  ('e_want_gone', 'Такого вже ніхто не замовляє', 'Nobody asks for that any more'),
  ('e_want_max', 'Замовлень одночасно можна мати: {0}', 'You can have {0} orders at a time'),
  ('e_want_own', 'Це твоє власне замовлення', 'That is your own order'),
  ('e_want_price', 'Пропонуй щонайменше {0} золота за одиницю, як Лахмітник', 'Offer at least {0} gold for one, as the Junk Dealer does'),
  ('e_want_purse', 'У твій гаманець більше не вміститься золота: {0}', 'Your purse cannot hold {0} more gold'),
  ('e_want_qty', 'Замовити можна від 1 до {0} штук', 'Ask for 1 to {0} pieces'),
  ('e_want_sell_one', 'Продай хоча б 1', 'Sell at least 1'),
  ('e_want_total', 'Одне замовлення може коштувати щонайбільше 2 000 000 000 золота. Замов менше', 'An order can be worth 2,000,000,000 gold at most. Ask for fewer')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, pg_temp.names(l.code, t.uk), t.src, '0343 migration'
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
