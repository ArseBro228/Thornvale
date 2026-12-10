-- 0085 (v0.13.1): auction house filters, and Junk Dealer auctions settled by the server every minute.
-- Re-runnable.

-- Browse with more filters (all optional, in p_filters):
--   rarities: ["rare","epic"]   lvl_min / lvl_max: item level   price_max: gold
--   kind: a weapon type or armor type id   usable: only what my hero can wear now
--   affordable: only what I can pay for   enchanted: only Thornblessed
-- Sort also takes 'rarity' (best first).
drop function if exists public.auction_browse(text, text, text, integer);
create or replace function public.auction_browse(p_search text default null, p_slot text default null, p_sort text default 'new',
                                                 p_page integer default 0, p_filters jsonb default '{}')
returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; f jsonb := coalesce(p_filters, '{}'); rs text[];
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if jsonb_typeof(f -> 'rarities') = 'array' and jsonb_array_length(f -> 'rarities') > 0 then
    select array_agg(x) into rs from jsonb_array_elements_text(f -> 'rarities') x;
  end if;
  return coalesce((select json_agg(public.auction_entry(x.rec) order by x.rn) from (
    select l as rec, row_number() over (order by
        case when p_sort = 'cheap' then l.price end asc,
        case when p_sort = 'dear' then l.price end desc,
        case when p_sort = 'level' then l.min_level end desc,
        case when p_sort = 'rarity' then array_position(array['trash','common','uncommon','rare','epic','legendary','mythical'], l.rarity) end desc nulls last,
        l.id desc) rn
      from public.auction_listings l
      join public.item_templates t on t.id = l.item_id
     where l.status = 'open' and l.expires_at > now()
       and (p_slot is null or p_slot = '' or l.slot = p_slot)
       and (p_search is null or p_search = '' or l.name ilike '%' || replace(replace(p_search, '%', ''), '_', '') || '%')
       and (rs is null or l.rarity = any(rs))
       and (nullif(f ->> 'lvl_min', '') is null or l.min_level >= (f ->> 'lvl_min')::int)
       and (nullif(f ->> 'lvl_max', '') is null or l.min_level <= (f ->> 'lvl_max')::int)
       and (nullif(f ->> 'price_max', '') is null or l.price <= (f ->> 'price_max')::bigint)
       and (nullif(f ->> 'kind', '') is null or t.wtype = f ->> 'kind' or t.armor_type = f ->> 'kind')
       and (not coalesce((f ->> 'usable')::boolean, false) or (l.min_level <= c.level and public.gear_req_error(c.id, t) is null))
       and (not coalesce((f ->> 'affordable')::boolean, false) or l.price <= c.gold)
       and (not coalesce((f ->> 'enchanted')::boolean, false) or coalesce((l.item ->> 'enchanted')::boolean, false))
     order by rn
     offset greatest(0, p_page) * 30 limit 30) x), '[]'::json);
end $$;
revoke all on function public.auction_browse(text, text, text, integer, jsonb) from public, anon;
grant execute on function public.auction_browse(text, text, text, integer, jsonb) to authenticated;

-- Junk Dealer lots close on time even when nobody is online: pg_cron settles them every minute.
-- (Where pg_cron can't be enabled, every player's sync still settles them, as before.)
do $$
begin
  begin
    create extension if not exists pg_cron;
  exception when others then
    raise notice 'pg_cron not available (%); Junk Dealer lots settle on sync only', sqlerrm;
  end;
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    if exists (select 1 from cron.job where jobname = 'tv-junk-settle') then
      perform cron.unschedule('tv-junk-settle');
    end if;
    perform cron.schedule('tv-junk-settle', '* * * * *', 'select public.junk_settle()');
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Player trading (v0.13.1): from the Heroes here list, two heroes standing in the same place open a trade
-- window, each puts in items from the bag and gold, and the swap happens only when both press Accept on the
-- same offer. Any change to an offer clears both Accepts. A trade lapses after 15 minutes.
create table if not exists public.trades (
  id         bigint generated always as identity primary key,
  a          uuid not null references public.characters(id) on delete cascade,
  b          uuid not null references public.characters(id) on delete cascade,
  a_items    bigint[] not null default '{}',
  b_items    bigint[] not null default '{}',
  a_gold     int not null default 0 check (a_gold >= 0),
  b_gold     int not null default 0 check (b_gold >= 0),
  a_ok       boolean not null default false,
  b_ok       boolean not null default false,
  b_joined   boolean not null default false,
  status     text not null default 'open' check (status in ('open', 'done', 'cancelled')),
  location   text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  closed_at  timestamptz
);
create index if not exists trades_open_a on public.trades (a) where status = 'open';
create index if not exists trades_open_b on public.trades (b) where status = 'open';
alter table public.trades enable row level security;

create or replace function public.trade_ttl() returns interval language sql immutable as $$ select interval '15 minutes' $$;

-- Lapse old trades.
create or replace function public.trade_expire() returns void
language sql security definer set search_path = public as $$
  update public.trades set status = 'cancelled', closed_at = now()
   where status = 'open' and updated_at < now() - public.trade_ttl()
$$;

create or replace function public.trade_item_json(i public.inventory) returns json
language sql stable security definer set search_path = public as $$
  select json_build_object(
    'id', i.id, 'equipped', false, 'item', row_to_json(t), 'name', public.inv_name(i, t),
    'quality', i.quality, 'quality_mult', i.quality_mult, 'rarity', coalesce(i.rarity, t.rarity),
    'bonus', i.bonus, 'durability', i.durability, 'max_durability', i.max_durability,
    'enchanted', i.enchanted, 'locked', false, 'upgrade', i.upgrade, 'acquired_at', i.acquired_at,
    'value', public.inv_value(i, t))
  from public.item_templates t where t.id = i.item_id
$$;

create or replace function public.trade_json(t public.trades, me uuid) returns json
language sql stable security definer set search_path = public as $$
  select json_build_object(
    'id', t.id, 'status', t.status, 'mine_is_a', t.a = me, 'joined', t.b_joined,
    'other', (select json_build_object('id', ch.id, 'name', ch.name, 'level', ch.level, 'class', ch.class)
                from public.characters ch where ch.id = case when t.a = me then t.b else t.a end),
    'my_gold', case when t.a = me then t.a_gold else t.b_gold end,
    'their_gold', case when t.a = me then t.b_gold else t.a_gold end,
    'my_ok', case when t.a = me then t.a_ok else t.b_ok end,
    'their_ok', case when t.a = me then t.b_ok else t.a_ok end,
    'my_items', coalesce((select json_agg(public.trade_item_json(i) order by i.id) from public.inventory i
                            where i.id = any(case when t.a = me then t.a_items else t.b_items end)), '[]'::json),
    'their_items', coalesce((select json_agg(public.trade_item_json(i) order by i.id) from public.inventory i
                               where i.id = any(case when t.a = me then t.b_items else t.a_items end)), '[]'::json),
    'updated_at', t.updated_at, 'expires_at', t.updated_at + public.trade_ttl())
$$;

-- My open trade (one at a time) and trades offered to me.
create or replace function public.trade_state() returns json
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; t public.trades;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  perform public.trade_expire();
  select * into t from public.trades where status = 'open' and (a = c.id or (b = c.id and b_joined)) order by id desc limit 1;
  return json_build_object(
    'trade', case when t.id is null then null else public.trade_json(t, c.id) end,
    'offers', coalesce((select json_agg(json_build_object('id', x.id, 'from', ch.name, 'level', ch.level, 'created_at', x.created_at) order by x.id desc)
                          from public.trades x join public.characters ch on ch.id = x.a
                         where x.status = 'open' and x.b = c.id and not x.b_joined), '[]'::json),
    'recent', (select json_build_object('id', x.id, 'status', x.status, 'closed_at', x.closed_at,
                                        'other', (select name from public.characters where id = case when x.a = c.id then x.b else x.a end))
                 from public.trades x where (x.a = c.id or x.b = c.id) and x.status <> 'open' and x.closed_at > now() - interval '1 minute'
                order by x.id desc limit 1));
end $$;

-- Ask a hero standing here to trade.
create or replace function public.trade_open(p_char uuid) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; o public.characters; t public.trades;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  perform public.trade_expire();
  select * into o from public.characters where id = p_char;
  if o.id is null or o.id = c.id then raise exception 'Pick another hero'; end if;
  if o.location is distinct from c.location then raise exception '% is not here', o.name; end if;
  -- They already asked me: join their trade.
  select * into t from public.trades where status = 'open' and a = o.id and b = c.id order by id desc limit 1;
  if t.id is not null then
    update public.trades set b_joined = true, updated_at = now() where id = t.id returning * into t;
    update public.trades set status = 'cancelled', closed_at = now() where status = 'open' and id <> t.id and (a = c.id or b = c.id);
    return public.trade_json(t, c.id);
  end if;
  update public.trades set status = 'cancelled', closed_at = now() where status = 'open' and a = c.id;
  insert into public.trades (a, b, location) values (c.id, o.id, c.location) returning * into t;
  perform public.write_log(o.id, 'info', format('%s wants to trade with you (Heroes here).', c.name));
  return public.trade_json(t, c.id);
end $$;

-- Accept or refuse a trade offered to me.
create or replace function public.trade_answer(p_trade bigint, p_yes boolean) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; t public.trades;
begin
  c := public.my_character();
  select * into t from public.trades where id = p_trade and b = c.id and status = 'open' for update;
  if t.id is null then raise exception 'That trade is gone'; end if;
  if not p_yes then
    update public.trades set status = 'cancelled', closed_at = now() where id = t.id;
    return null;
  end if;
  if (select location from public.characters where id = t.a) is distinct from c.location then raise exception 'They are not here any more'; end if;
  update public.trades set status = 'cancelled', closed_at = now() where status = 'open' and id <> t.id and (a = c.id or b = c.id);
  update public.trades set b_joined = true, updated_at = now() where id = t.id returning * into t;
  return public.trade_json(t, c.id);
end $$;

-- Put items and gold on my side of the table. Any change clears both Accepts.
create or replace function public.trade_set(p_trade bigint, p_items bigint[], p_gold int) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; t public.trades; ids bigint[]; bad text;
begin
  c := public.my_character();
  select * into t from public.trades where id = p_trade and status = 'open' and (a = c.id or b = c.id) for update;
  if t.id is null then raise exception 'That trade is gone'; end if;
  if not t.b_joined then raise exception 'Wait for them to join the trade'; end if;
  ids := coalesce((select array_agg(distinct x) from unnest(coalesce(p_items, '{}')) x), '{}');
  if cardinality(ids) > 12 then raise exception 'At most 12 items per side'; end if;
  select string_agg(coalesce(tt.name, i.id::text), ', ') into bad
    from unnest(ids) x left join public.inventory i on i.id = x left join public.item_templates tt on tt.id = i.item_id
   where i.id is null or i.character_id <> c.id or i.equipped or i.locked;
  if bad is not null then raise exception 'You can''t trade these (worn, locked or gone): %', bad; end if;
  if coalesce(p_gold, 0) < 0 or coalesce(p_gold, 0) > c.gold then raise exception 'You don''t have that much gold'; end if;
  if t.a = c.id then
    update public.trades set a_items = ids, a_gold = coalesce(p_gold, 0), a_ok = false, b_ok = false, updated_at = now() where id = t.id returning * into t;
  else
    update public.trades set b_items = ids, b_gold = coalesce(p_gold, 0), a_ok = false, b_ok = false, updated_at = now() where id = t.id returning * into t;
  end if;
  return public.trade_json(t, c.id);
end $$;

-- Accept the offer as it stands. When both have accepted, the swap happens at once.
create or replace function public.trade_accept(p_trade bigint) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; t public.trades; ca public.characters; cb public.characters; n int;
begin
  c := public.my_character();
  select * into t from public.trades where id = p_trade and status = 'open' and (a = c.id or b = c.id) for update;
  if t.id is null then raise exception 'That trade is gone'; end if;
  if not t.b_joined then raise exception 'Wait for them to join the trade'; end if;
  if t.a = c.id then t.a_ok := true; else t.b_ok := true; end if;
  update public.trades set a_ok = t.a_ok, b_ok = t.b_ok, updated_at = now() where id = t.id;
  if not (t.a_ok and t.b_ok) then return public.trade_json(t, c.id); end if;

  -- Both said yes: check everything again, then swap.
  select * into ca from public.characters where id = t.a for update;
  select * into cb from public.characters where id = t.b for update;
  if ca.location is distinct from cb.location then raise exception 'You must stand in the same place to trade'; end if;
  if ca.gold < t.a_gold or cb.gold < t.b_gold then raise exception 'Not enough gold on one side'; end if;
  if (select count(*) from public.inventory where id = any(t.a_items) and character_id = t.a and not equipped and not locked) <> cardinality(t.a_items)
     or (select count(*) from public.inventory where id = any(t.b_items) and character_id = t.b and not equipped and not locked) <> cardinality(t.b_items) then
    update public.trades set a_ok = false, b_ok = false where id = t.id;
    raise exception 'An item changed (worn, locked or gone). Check the offer again.';
  end if;
  n := public.bag_used(t.a) - cardinality(t.a_items) + cardinality(t.b_items);
  if n > public.bag_capacity(t.a) then raise exception '%''s bag is too full', ca.name; end if;
  n := public.bag_used(t.b) - cardinality(t.b_items) + cardinality(t.a_items);
  if n > public.bag_capacity(t.b) then raise exception '%''s bag is too full', cb.name; end if;

  update public.inventory set character_id = t.b where id = any(t.a_items);
  update public.inventory set character_id = t.a where id = any(t.b_items);
  update public.characters set gold = gold - t.a_gold + t.b_gold where id = t.a;
  update public.characters set gold = gold - t.b_gold + t.a_gold where id = t.b;
  update public.trades set status = 'done', closed_at = now() where id = t.id returning * into t;
  perform public.write_log(t.a, 'loot', format('Trade with %s done: you gave %s item(s) and %s gold, got %s item(s) and %s gold.',
    cb.name, cardinality(t.a_items), t.a_gold, cardinality(t.b_items), t.b_gold));
  perform public.write_log(t.b, 'loot', format('Trade with %s done: you gave %s item(s) and %s gold, got %s item(s) and %s gold.',
    ca.name, cardinality(t.b_items), t.b_gold, cardinality(t.a_items), t.a_gold));
  return public.trade_json(t, c.id);
end $$;

create or replace function public.trade_cancel(p_trade bigint) returns void
language sql security definer set search_path = public as $$
  update public.trades set status = 'cancelled', closed_at = now()
   where id = p_trade and status = 'open' and (a = (public.my_character()).id or b = (public.my_character()).id)
$$;

revoke all on function public.trade_expire() from public, anon, authenticated;
revoke all on function public.trade_item_json(public.inventory) from public, anon, authenticated;
revoke all on function public.trade_json(public.trades, uuid) from public, anon, authenticated;
revoke all on function public.trade_state() from public, anon;
revoke all on function public.trade_open(uuid) from public, anon;
revoke all on function public.trade_answer(bigint, boolean) from public, anon;
revoke all on function public.trade_set(bigint, bigint[], int) from public, anon;
revoke all on function public.trade_accept(bigint) from public, anon;
revoke all on function public.trade_cancel(bigint) from public, anon;
grant execute on function public.trade_state() to authenticated;
grant execute on function public.trade_open(uuid) to authenticated;
grant execute on function public.trade_answer(bigint, boolean) to authenticated;
grant execute on function public.trade_set(bigint, bigint[], int) to authenticated;
grant execute on function public.trade_accept(bigint) to authenticated;
grant execute on function public.trade_cancel(bigint) to authenticated;

-- ---------------------------------------------------------------------------
-- v0.13.1 admin: one look at what is going on between players right now
-- (trades, Call for help fights, Auto-Battle sessions, Junk auctions), plus
-- calling off a trade and settling ended Junk auctions on demand.
-- ---------------------------------------------------------------------------

create or replace function public.admin_activity() returns json
language plpgsql security definer set search_path = public as $$
begin
  perform public.admin_check();
  perform public.trade_expire();
  return json_build_object(
    'trades', coalesce((select json_agg(r order by r.updated_at desc) from (
      select t.id, t.status, t.updated_at, t.created_at, t.location,
             ca.name as a_name, cb.name as b_name, t.a_gold, t.b_gold,
             coalesce(array_length(t.a_items, 1), 0) as a_n, coalesce(array_length(t.b_items, 1), 0) as b_n,
             t.a_ok, t.b_ok, t.b_joined,
             (select coalesce(json_agg(i.name), '[]') from public.inventory v join public.item_templates i on i.id = v.item_id
               where v.id = any(t.a_items || t.b_items)) as item_names
        from public.trades t
        join public.characters ca on ca.id = t.a
        join public.characters cb on cb.id = t.b
       where t.status = 'open' or t.updated_at > now() - interval '3 days'
       order by t.updated_at desc limit 40) r), '[]'),
    'help', coalesce((select json_agg(r) from (
      select f.id, f.monster_name, f.monster_level, f.monster_hp, f.monster_max_hp, f.turn, f.zone_id, c.name as called_by,
             (select count(*) from public.battles b where b.group_id = f.id) as heroes
        from public.party_fights f left join public.characters c on c.id = f.called_by
       where f.status = 'active' and f.open_help
       order by f.created_at desc limit 30) r), '[]'),
    'auto', coalesce((select json_agg(r) from (
      select s.id, c.name, s.monster_name, s.started_at, s.fights, s.won, s.xp, s.gold, jsonb_array_length(s.items) as items
        from public.auto_sessions s join public.characters c on c.id = s.character_id
       where s.ended_at is null
       order by s.started_at limit 50) r), '[]'),
    'junk', coalesce((select json_agg(r order by r.ends_at) from (
      select j.slot, j.kind, j.ref, j.qty, j.bid, j.bids, j.ends_at, c.name as bidder
        from public.junk_stock j left join public.characters c on c.id = j.bidder
       where j.bidder is not null and not j.settled
       order by j.ends_at limit 30) r), '[]'),
    'cron', (select count(*) from pg_catalog.pg_namespace n where n.nspname = 'cron') > 0
  );
end $$;

create or replace function public.admin_trade_cancel(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); t public.trades; na text; nb text;
begin
  select * into t from public.trades where id = p_id and status = 'open' for update;
  if t.id is null then raise exception 'That trade is not open'; end if;
  update public.trades set status = 'cancelled', closed_at = now() where id = t.id;
  select name into na from public.characters where id = t.a;
  select name into nb from public.characters where id = t.b;
  perform public.write_log(t.a, 'info', format('Your trade with %s was called off by the keepers of Thornvale.', nb));
  perform public.write_log(t.b, 'info', format('Your trade with %s was called off by the keepers of Thornvale.', na));
  perform public.admin_note_world(who, na || ' & ' || nb, 'trade', 'trade cancelled');
end $$;

create or replace function public.admin_junk_settle() returns int
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); n int;
begin
  n := public.junk_settle();
  perform public.admin_note_world(who, 'Junk Dealer', 'junk', format('settled %s ended auctions', n));
  return n;
end $$;

do $$
declare fn text;
begin
  foreach fn in array array['admin_activity()', 'admin_trade_cancel(bigint)', 'admin_junk_settle()'] loop
    execute format('revoke execute on function public.%s from public, anon', fn);
    execute format('grant execute on function public.%s to authenticated', fn);
  end loop;
end $$;
