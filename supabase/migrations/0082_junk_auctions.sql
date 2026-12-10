-- v0.12.4: the Junk Dealer auctions his goods (Arsen's update 7, point 14). Numbers are guesses. Safe to run again.
-- * Every lot on Magpie Venn's shelf is auctioned. The first bid must meet the starting bid; each new bid
--   must beat the last by 5% (at least 1 gold). When nobody outbids for 5 minutes, the top bidder wins.
-- * Your bid is held: the gold leaves your purse when you bid and comes back (with a log line) if you are
--   outbid. The winner gets the lot even while offline (settled on the next sync or Junk Dealer visit).
-- * More goods each hour (9 lots): 3 oddities, 2 pawned finds (one of them a high-level epic-or-better
--   piece when there is one), 1 crafted piece, 1 tool, 1 bundle of brews, 1 bundle of materials.
-- * Starting bids: the old fixed price x (0.6 + (level/30)^2): low junk opens cheaper, level 30 items at
--   1.6x, level 40 items at about 2.4x.
-- * Unbid lots vanish at the top of the hour as before; a lot with bids stays up until it is won.

alter table public.junk_stock add column if not exists bid int;
alter table public.junk_stock add column if not exists bidder uuid references public.characters (id) on delete set null;
alter table public.junk_stock add column if not exists bid_at timestamptz;
alter table public.junk_stock add column if not exists ends_at timestamptz;
alter table public.junk_stock add column if not exists bids int not null default 0;
alter table public.junk_stock add column if not exists settled boolean not null default false;
create index if not exists junk_stock_open on public.junk_stock (ends_at) where bidder is not null and not settled;

alter table public.junk_stock drop constraint if exists junk_stock_kind_check;
alter table public.junk_stock add constraint junk_stock_kind_check
  check (kind = any (array['oddity', 'find', 'consumable', 'resource', 'crafted', 'tool']));

create or replace function public.junk_start_bid(p_price numeric, p_level int) returns int
language sql immutable set search_path = public as $$
  select least(2000000000, greatest(5, round(p_price * (0.6 + power(greatest(1, p_level) / 30.0, 2)))))::int
$$;

create or replace function public.junk_refresh() returns bigint
language plpgsql security definer set search_path = public as $$
declare h bigint := public.junk_hour(); r record; t public.item_templates; s int := 0; q int; lv int;
begin
  if exists (select 1 from public.junk_stock where hour = h) then return h; end if;
  perform pg_advisory_xact_lock(81726354);
  if exists (select 1 from public.junk_stock where hour = h) then return h; end if;
  -- Old shelves go, but a lot somebody bid on stays until it is won.
  delete from public.junk_stock where hour < h and (bidder is null or settled);
  -- 3 oddities
  for t in select x.* from public.item_templates x where x.id like 'junk\_%' order by random() limit 3 loop
    s := s + 1;
    insert into public.junk_stock (hour, slot, kind, ref, qty, stock, price)
    values (h, s, 'oddity', t.id, 1, 1, public.junk_start_bid(public.junk_item_price('oddity', t), t.min_level));
  end loop;
  -- 2 pawned finds: any uncommon-or-better drop, and one high-end piece (epic+ or level 25+)
  for t in (select x.* from public.item_templates x
             where x.rarity in ('uncommon', 'rare', 'epic', 'legendary') and x.slot not in ('tome', 'tool', 'mount', 'arrows')
               and x.id not like 'junk\_%' and x.id not like 'craft\_%' and x.id not in (select item_id from public.shop_stock)
             order by random() limit 1)
           union all
           (select x.* from public.item_templates x
             where (x.rarity in ('epic', 'legendary', 'mythical') or x.min_level >= 25)
               and x.rarity <> 'trash' and x.slot not in ('tome', 'tool', 'mount', 'arrows')
               and x.id not like 'junk\_%' and x.id not like 'craft\_%' and x.id not in (select item_id from public.shop_stock)
             order by random() limit 1) loop
    s := s + 1;
    insert into public.junk_stock (hour, slot, kind, ref, qty, stock, price)
    values (h, s, 'find', t.id, 1, 1, public.junk_start_bid(public.junk_item_price('find', t), t.min_level));
  end loop;
  -- 1 crafted piece somebody never collected (any Workshop gear, jewelry, backpack)
  for t in select x.* from public.item_templates x
            where x.id in (select out_id from public.recipes where out_kind = 'item' and kind in ('weapon', 'armor', 'gear', 'jewelry'))
            order by random() limit 1 loop
    s := s + 1;
    insert into public.junk_stock (hour, slot, kind, ref, qty, stock, price)
    values (h, s, 'crafted', t.id, 1, 1, public.junk_start_bid(public.junk_item_price('find', t), t.min_level));
  end loop;
  -- 1 tool, tier 2 or better
  for t in select x.* from public.item_templates x where x.slot = 'tool' and coalesce(x.tool_tier, 1) >= 2 order by random() limit 1 loop
    s := s + 1;
    insert into public.junk_stock (hour, slot, kind, ref, qty, stock, price)
    values (h, s, 'tool', t.id, 1, 1, public.junk_start_bid(public.junk_item_price('find', t), t.min_level));
  end loop;
  -- 1 bundle of brews (brews no shop sells are twice as likely)
  for r in select id, price, min_level, brewed_only from public.consumables order by random() * (case when brewed_only then 0.5 else 1 end) limit 1 loop
    s := s + 1; q := 2 + floor(random() * 4)::int;
    insert into public.junk_stock (hour, slot, kind, ref, qty, stock, price)
    values (h, s, 'consumable', r.id, q, 1,
            public.junk_start_bid(r.price * q * 0.9 * (case when r.brewed_only then 1.75 else 1 end), r.min_level));
  end loop;
  -- 1 bundle of materials, any tier
  for r in select id, value, tier from public.resources order by random() limit 1 loop
    s := s + 1; q := 3 + floor(random() * 8)::int;
    insert into public.junk_stock (hour, slot, kind, ref, qty, stock, price)
    values (h, s, 'resource', r.id, q, 1, public.junk_start_bid(r.value * q * 2, (r.tier - 1) * 5));
  end loop;
  return h;
end $$;

create or replace function public.junk_lot_name(s public.junk_stock) returns text
language sql stable set search_path = public as $$
  select case
    when s.kind = 'consumable' then s.qty || ' × ' || (select name from public.consumables where id = s.ref)
    when s.kind = 'resource' then s.qty || ' × ' || (select name from public.resources where id = s.ref)
    else (select name from public.item_templates where id = s.ref) end
$$;

-- Hands every finished lot to its winner. Gold was taken when the bid was made.
create or replace function public.junk_settle() returns int
language plpgsql security definer set search_path = public as $$
declare s public.junk_stock; iid bigint; n int := 0;
begin
  for s in select * from public.junk_stock
            where bidder is not null and not settled and ends_at <= now()
            order by ends_at for update skip locked loop
    if s.kind in ('oddity', 'find', 'crafted', 'tool') then
      iid := public.roll_item(s.bidder, s.ref);
      if iid is not null and s.kind in ('oddity', 'find') and random() < (case when s.kind = 'oddity' then 0.35 else 0.25 end) then
        perform public.curse_item(iid);
      end if;
    elsif s.kind = 'consumable' then
      insert into public.character_consumables (character_id, consumable_id, qty) values (s.bidder, s.ref, s.qty)
      on conflict (character_id, consumable_id) do update set qty = public.character_consumables.qty + excluded.qty;
    else
      -- Room was checked at bid time; whatever no longer fits is lost.
      perform public.res_add(s.bidder, s.ref, s.qty);
    end if;
    update public.junk_stock set settled = true where hour = s.hour and slot = s.slot;
    perform public.write_log(s.bidder, 'loot',
      format('You win %s at the Junk Dealer''s auction for %s gold.', public.junk_lot_name(s), s.bid));
    n := n + 1;
  end loop;
  return n;
end $$;

create or replace function public.junk_min_bid(s public.junk_stock) returns int
language sql immutable as $$
  select case when s.bidder is null then s.price
              else least(2000000000::bigint, s.bid + greatest(1, ceil(s.bid * 0.05)))::int end
$$;

create or replace function public.junk_state() returns jsonb
language plpgsql security definer set search_path = public as $$
declare h bigint := public.junk_refresh(); me uuid := (select id from public.characters where user_id = auth.uid() limit 1);
begin
  perform public.junk_settle();
  return jsonb_build_object(
    'next_at', to_timestamp((h + 1) * 3600),
    'auction', true,
    'stock', coalesce((select jsonb_agg(jsonb_build_object(
        'hour', s.hour, 'slot', s.slot, 'kind', s.kind, 'ref', s.ref, 'qty', s.qty, 'price', s.price,
        'bid', s.bid, 'bids', s.bids, 'ends_at', s.ends_at, 'min_bid', public.junk_min_bid(s),
        'top', (select name from public.characters where id = s.bidder), 'mine', s.bidder = me,
        'name', coalesce(t.name, k.name, r.name),
        'item', case when t.id is not null then to_jsonb(t) end,
        'flavor', coalesce(t.flavor, k.flavor)) order by s.hour, s.slot)
      from public.junk_stock s
      left join public.item_templates t on s.kind in ('oddity', 'find', 'crafted', 'tool') and t.id = s.ref
      left join public.consumables k on s.kind = 'consumable' and k.id = s.ref
      left join public.resources r on s.kind = 'resource' and r.id = s.ref
     where not s.settled and (s.hour = h or (s.bidder is not null and s.ends_at > now()))), '[]'::jsonb));
end $$;

create or replace function public.junk_bid(p_hour bigint, p_slot int, p_amount int) returns text
language plpgsql security definer set search_path = public as $$
declare
  c public.characters := public.city_require('junk');
  h bigint := public.junk_refresh();
  s public.junk_stock;
  need int; nm text;
begin
  perform public.junk_settle();
  select * into s from public.junk_stock where hour = p_hour and slot = p_slot for update;
  if s.slot is null or s.settled then raise exception 'That lot is gone'; end if;
  if s.bidder is null and s.hour <> h then raise exception 'That lot is gone. He gets new junk at the top of the hour'; end if;
  if s.bidder is not null and s.ends_at <= now() then raise exception 'Too late: that lot is sold'; end if;
  if s.bidder = c.id then raise exception 'You already hold the top bid'; end if;
  need := public.junk_min_bid(s);
  if p_amount is null or p_amount < need then raise exception 'The bid must be at least % gold', need; end if;
  if c.gold < p_amount then raise exception 'You have only % gold', c.gold; end if;
  if s.kind in ('oddity', 'find', 'crafted', 'tool') and public.bag_used(c.id) + 1 > public.bag_capacity(c.id) then
    raise exception 'Your bag is full. Make room before you bid';
  end if;
  if s.kind = 'resource' and public.res_used(c.id) + s.qty > public.res_cap() then
    raise exception 'Your Resource Bag has no room for that';
  end if;
  nm := public.junk_lot_name(s);
  if s.bidder is not null then
    update public.characters set gold = least(2147483647, gold::bigint + s.bid)::int where id = s.bidder;
    perform public.write_log(s.bidder, 'loot',
      format('%s outbid you on %s at the Junk Dealer. Your %s gold is back.', c.name, nm, s.bid));
  end if;
  update public.characters set gold = gold - p_amount where id = c.id;
  update public.junk_stock set bid = p_amount, bidder = c.id, bid_at = now(), ends_at = now() + interval '5 minutes', bids = bids + 1
   where hour = s.hour and slot = s.slot;
  perform public.write_log(c.id, 'loot', format('You bid %s gold on %s at the Junk Dealer.', p_amount, nm));
  return nm;
end $$;

-- Old tabs still call junk_buy: everything is auctioned now.
create or replace function public.junk_buy(p_slot integer) returns text
language plpgsql security definer set search_path = public as $$
begin
  raise exception 'The Junk Dealer auctions everything now. Reload the page to bid';
end $$;

-- Winners get their lots on the next sync.
do $$ begin
  if to_regproc('public.sync_v0123') is null then alter function public.sync() rename to sync_v0123; end if;
end $$;
create or replace function public.sync() returns json
language plpgsql security definer set search_path = public as $$
begin
  perform public.junk_settle();
  return public.sync_v0123();
end $$;

grant execute on function public.sync() to authenticated;
revoke execute on function public.sync_v0123() from public, anon, authenticated;
grant execute on function public.junk_bid(bigint, int, int) to authenticated;
revoke execute on function public.junk_bid(bigint, int, int) from public, anon;
revoke execute on function public.junk_settle() from public, anon, authenticated;
