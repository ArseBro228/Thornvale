-- v0.36.5 "A Door of Your Own" (Arsen, 2026-12-23: "give a players opportunity to buy a houses inside cities, and upgrade it somehow",
-- "players can just paid an arend tax and have their own masterwork workshops without paid to the city").
-- Every city has a new section, Homes, with two places: Home Street, where a hero buys a house (a chest, a bed, five sizes), and Craftsmen's Row, where workshops are
-- for rent (no fee for the work, five grades). Not on Hearthmoor Isle: nobody comes back there. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Content: the five sizes of a house, the five grades of a workshop
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.home_sizes (
  size int primary key check (size between 1 and 20),
  name text not null,
  blurb text not null,
  gold bigint not null,
  mats jsonb not null default '{}'::jsonb,
  build_secs int not null default 0,
  items int not null,                -- how many items the chest holds
  goods int not null,                -- how many units of materials
  rested numeric not null            -- extra XP after a sleep in it
);
insert into public.home_sizes (size, name, blurb, gold, mats, build_secs, items, goods, rested) values
  (1, 'Cottage', 'One room, one bed, one chest. The door closes, and that is most of what a house is for.', 3000, '{}', 0, 30, 3000, 0.10),
  (2, 'Town house', 'Two floors and a proper stair. The neighbours have stopped counting your boots.', 12000, '{"plank_2": 60, "ingot_2": 30}', 600, 60, 8000, 0.12),
  (3, 'Stone house', 'Thick walls, a cellar door, and a chimney that draws. Rain is something that happens to other people.', 40000, '{"plank_3": 120, "ingot_3": 60, "leather_3": 40}', 1800, 100, 20000, 0.14),
  (4, 'Manor', 'A gate, a hall and more windows than you have looked out of. Letters arrive with your name spelled right.', 120000, '{"plank_5": 150, "ingot_5": 80, "cutgem_5": 20}', 7200, 150, 40000, 0.17),
  (5, 'Great house', 'People give directions by it. Somewhere on the second floor there is a room nobody has found a use for.', 350000, '{"plank_7": 200, "ingot_7": 120, "cutgem_7": 40}', 21600, 220, 80000, 0.20)
on conflict (size) do update set name = excluded.name, blurb = excluded.blurb, gold = excluded.gold, mats = excluded.mats, build_secs = excluded.build_secs,
  items = excluded.items, goods = excluded.goods, rested = excluded.rested;

create table if not exists public.home_shop_grades (
  grade int primary key check (grade between 1 and 20),
  name text not null,
  max_level int not null,            -- patterns up to the tier that opens at this level
  rent int not null,                 -- gold a day
  gold bigint not null,              -- what it costs, once, to make the workshop this good
  mats jsonb not null default '{}'::jsonb,
  quality numeric not null,          -- added to the quality bonus of what is made
  speed numeric not null             -- added to the speed of the work
);
insert into public.home_shop_grades (grade, name, max_level, rent, gold, mats, quality, speed) values
  (1, 'Bare workshop', 10, 90, 0, '{}', 0.04, 0.05),
  (2, 'Good workshop', 20, 180, 4000, '{"plank_3": 30, "ingot_3": 20}', 0.08, 0.10),
  (3, 'Fine workshop', 30, 300, 15000, '{"plank_5": 60, "ingot_5": 40}', 0.12, 0.15),
  (4, 'Great workshop', 50, 600, 50000, '{"plank_7": 80, "ingot_7": 60, "cutgem_6": 10}', 0.16, 0.20),
  (5, 'Masterwork workshop', 100, 900, 150000, '{"plank_9": 120, "ingot_9": 80, "cutgem_8": 20}', 0.20, 0.25)
on conflict (grade) do update set name = excluded.name, max_level = excluded.max_level, rent = excluded.rent, gold = excluded.gold, mats = excluded.mats,
  quality = excluded.quality, speed = excluded.speed;

insert into public.combat_tune (key, val) values
  ('home_next', 2),            -- every further house of a hero costs this many times more than the one before
  ('home_refund', 0.5),        -- the part of the gold that comes back when a house is sold
  ('rested_hours', 12),        -- how long a sleep at home works
  ('shop_home_rent', 0.5),     -- the rent of a workshop for a hero with a house in the same city
  ('shop_ahead_days', 60)      -- how far ahead the rent can be paid
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What heroes own
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.homes (
  id bigint generated always as identity primary key,
  owner_id uuid not null references public.characters (id) on delete cascade,
  city text not null references public.zones (id) on delete cascade,
  size int not null default 1 references public.home_sizes (size),
  ready_at timestamptz,              -- while it is in the future the builders are at work, and the house is still one size smaller
  paid bigint not null default 0,    -- gold put into it so far
  bought_at timestamptz not null default now(),
  unique (owner_id, city)
);
create index if not exists homes_city on public.homes (city);

-- The chest. An item is kept whole, as the auction house keeps one. A migration that rewrites rows of `inventory` must do the same to home_items.item.
create table if not exists public.home_items (
  id bigint primary key,             -- the id the item had, and gets back
  home_id bigint not null references public.homes (id) on delete cascade,
  item jsonb not null,
  stored_at timestamptz not null default now()
);
create index if not exists home_items_home on public.home_items (home_id);

create table if not exists public.home_goods (
  home_id bigint not null references public.homes (id) on delete cascade,
  resource_id text not null references public.resources (id),
  qty int not null check (qty > 0),
  primary key (home_id, resource_id)
);

create table if not exists public.home_shops (
  owner_id uuid not null references public.characters (id) on delete cascade,
  city text not null references public.zones (id) on delete cascade,
  station text not null check (station in ('general', 'melee', 'ranged', 'arcane', 'jewelry', 'alchemy')),
  grade int not null default 1 references public.home_shop_grades (grade),
  paid_until timestamptz not null,
  since timestamptz not null default now(),
  primary key (owner_id, city, station)
);

alter table public.home_sizes enable row level security;
alter table public.home_shop_grades enable row level security;
alter table public.homes enable row level security;
alter table public.home_items enable row level security;
alter table public.home_goods enable row level security;
alter table public.home_shops enable row level security;
revoke all on public.home_sizes, public.home_shop_grades, public.homes, public.home_items, public.home_goods, public.home_shops from public, anon, authenticated;

alter table public.characters add column if not exists rested_since timestamptz;
alter table public.characters add column if not exists rested_until timestamptz;
alter table public.characters add column if not exists rested_pct numeric;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Two new places in every city of the world
-- ---------------------------------------------------------------------------------------------------------------
alter table public.city_spots drop constraint if exists city_spots_kind_check;
alter table public.city_spots add constraint city_spots_kind_check check (kind in ('gate', 'quests', 'apothecary', 'smith', 'auction', 'trainer', 'guild', 'stable', 'shop', 'craft',
  'tavern', 'junk', 'master', 'grocer', 'kitchen', 'court', 'market', 'embassy', 'homes', 'rents'));

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
select z.id || v.suffix, z.id, v.name, v.kind, v.npc, 'town', v.x, v.y, v.blurb, v.sort
  from public.zones z
  cross join (values
    ('_homes', 'Home Street', 'homes', 'petra', -5, 4,
     'A row of doors, and a clerk with a ring of keys. Buy a house here: a chest for what you do not want to carry, and a bed that is yours.', 50),
    ('_rents', 'Craftsmen''s Row', 'rents', 'jory', -5, -5,
     'Six kinds of workshop with the shutters down. Pay the rent and the benches are yours: nobody asks a fee for the work.', 51)
  ) v(suffix, name, kind, npc, x, y, blurb, sort)
 where z.city and z.settlement is null and z.id <> 'hearthmoor'
on conflict (id) do update set name = excluded.name, kind = excluded.kind, npc = excluded.npc, area = excluded.area, x = excluded.x, y = excluded.y,
  blurb = excluded.blurb, sort = excluded.sort;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Helpers (closed to players)
-- ---------------------------------------------------------------------------------------------------------------
-- The size a house has now: while the builders are at work it is still the old one.
create or replace function public.home_size(h public.homes) returns integer language sql stable set search_path to 'public' as $$
  select h.size - (h.ready_at is not null and h.ready_at > now())::int
$$;

-- The hero, standing at a place of this kind with nothing else to do.
create or replace function public.home_require(p_kind text) returns public.characters language plpgsql security definer set search_path to 'public' as $$
declare c public.characters; s public.city_spots; w text;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  perform public.city_settle(c.id);
  select * into c from public.characters where id = c.id for update;
  if c.action = 'walk' then raise exception 'You are still walking' using detail = public.err_ev('e_are_still_walking', '[]'::jsonb); end if;
  if c.action is not null then raise exception 'You are busy' using detail = public.err_ev('e_are_busy', '[]'::jsonb); end if;
  if exists (select 1 from public.battles b where b.character_id = c.id and b.status = 'active') then
    raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb);
  end if;
  select * into s from public.city_spots where id = c.city_spot and city = c.location;
  if s.kind is distinct from p_kind then
    select name into w from public.city_spots where city = c.location and kind = p_kind limit 1;
    if w is null then raise exception 'There are no houses for sale here' using detail = public.err_ev('e_home_no_street', '[]'::jsonb); end if;
    raise exception 'Walk to % first', w using detail = public.err_ev('e_walk_first', jsonb_build_array(w));
  end if;
  return c;
end $$;

-- Takes gold and materials for a building work: from the bag first, then from the chest of the hero's house in this city.
create or replace function public.home_pay(c public.characters, p_gold bigint, p_mats jsonb) returns void language plpgsql security definer set search_path to 'public' as $$
declare k text; need int; bag int; box int; hid bigint := (select id from public.homes where owner_id = c.id and city = c.location);
begin
  if c.gold < p_gold then
    raise exception 'You need % gold for this. You have %', p_gold, c.gold using detail = public.err_ev('e_home_gold', jsonb_build_array(p_gold, c.gold));
  end if;
  for k, need in select key, value::int from jsonb_each_text(coalesce(p_mats, '{}'::jsonb)) loop
    bag := coalesce((select qty from public.character_resources where character_id = c.id and resource_id = k), 0);
    box := coalesce((select qty from public.home_goods where home_id = hid and resource_id = k), 0);
    if bag + box < need then
      raise exception 'You need % × % (you have %)', need, (select name from public.resources where id = k), bag + box
        using detail = public.err_ev('e_need_have', jsonb_build_array(need, (select name from public.resources where id = k), bag + box));
    end if;
    if bag > 0 then perform public.res_take(c.id, k, least(bag, need)); end if;
    if need > bag then
      delete from public.home_goods where home_id = hid and resource_id = k and qty = need - bag;
      if not found then update public.home_goods set qty = qty - (need - bag) where home_id = hid and resource_id = k; end if;
    end if;
  end loop;
  update public.characters set gold = gold - p_gold where id = c.id;
end $$;

-- What a house costs this hero now: every further one is dearer than the one before.
create or replace function public.home_price(cid uuid) returns bigint language sql stable security definer set search_path to 'public' as $$
  select round((select gold from public.home_sizes where size = 1) * power(public.ct('home_next'), (select count(*) from public.homes where owner_id = cid)))::bigint
$$;

-- What the last sleep at home still adds to XP at a moment (1 = nothing).
create or replace function public.rested_x(cid uuid, t timestamptz) returns numeric language sql stable security definer set search_path to 'public' as $$
  select 1 + coalesce((select c.rested_pct from public.characters c where c.id = cid and c.rested_since <= t and c.rested_until > t), 0)
$$;

-- The best tier a workshop of this grade can work with.
create or replace function public.shop_tier(p_grade int) returns integer language sql stable security definer set search_path to 'public' as $$
  select coalesce(max(r.tier), 1) from (select distinct tier from public.recipes) r
   where public.tier_level(r.tier) <= (select g.max_level from public.home_shop_grades g where g.grade = p_grade)
$$;

-- Rent in gold for so many days. A week costs six days, a month 24; half for a hero with a house in the same city.
create or replace function public.shop_rent_cost(cid uuid, p_city text, p_grade int, p_days int) returns bigint language sql stable security definer set search_path to 'public' as $$
  select ceil((select rent from public.home_shop_grades where grade = p_grade)
              * case when exists (select 1 from public.homes where owner_id = cid and city = p_city) then public.ct('shop_home_rent') else 1 end
              * case p_days when 7 then 6 when 30 then 24 else p_days end)::bigint
$$;

-- What it costs to raise the grade of a workshop while its rent is paid ahead: the difference for the days left.
create or replace function public.shop_up_rent(s public.home_shops) returns bigint language sql stable security definer set search_path to 'public' as $$
  select case when s.paid_until <= now() then 0 else
    ceil(extract(epoch from s.paid_until - now()) / 86400.0 * (public.shop_rent_cost(s.owner_id, s.city, s.grade + 1, 1) - public.shop_rent_cost(s.owner_id, s.city, s.grade, 1)))::bigint end
$$;

-- The grade of the hero's own workshop where they stand, 0 without one. A job that was begun while the rent was paid may end after it.
create or replace function public.own_shop_grade(cid uuid, p_station text) returns integer language plpgsql stable security definer set search_path to 'public' as $$
declare j text := nullif(current_setting('tv.shop_job', true), '');
begin
  return coalesce((select case when j is not null then j::int else s.grade end
                     from public.characters c
                     join public.city_spots p on p.id = c.city_spot and p.city = c.location and p.kind = 'rents'
                     join public.home_shops s on s.owner_id = c.id and s.city = c.location and s.station = p_station
                    where c.id = cid and (j is not null or s.paid_until > now())), 0);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 5. The house
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.homes_state() returns json language plpgsql stable security definer set search_path to 'public' as $$
declare c public.characters; h public.homes; sz int; half boolean; kind text;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  select * into h from public.homes where owner_id = c.id and city = c.location;
  half := h.id is not null;
  if half then sz := public.home_size(h); end if;
  select s.kind into kind from public.city_spots s where s.id = c.city_spot and s.city = c.location;
  return json_build_object(
    'city', c.location,
    'sold_here', exists (select 1 from public.city_spots s where s.city = c.location and s.kind = 'homes'),
    'at', case when c.action is null and kind in ('homes', 'rents') then kind end,
    'price', public.home_price(c.id),
    'refund', public.ct('home_refund'),
    'rested_hours', public.ct('rested_hours'),
    'sizes', (select json_agg(json_build_object('size', z.size, 'name', z.name, 'blurb', z.blurb, 'gold', z.gold, 'mats', z.mats, 'secs', z.build_secs,
                                                'items', z.items, 'goods', z.goods, 'rested', z.rested) order by z.size) from public.home_sizes z),
    'home', case when half then json_build_object('id', h.id, 'size', sz, 'ready_at', case when h.ready_at > now() then h.ready_at end, 'paid', h.paid, 'bought_at', h.bought_at,
      'items', coalesce((select json_agg((public.trade_item_json(r.i)::jsonb || jsonb_build_object('locked', (r.i).locked)) order by r.at desc, (r.i).id)
                           from (select jsonb_populate_record(null::public.inventory, x.item) as i, x.stored_at as at from public.home_items x where x.home_id = h.id) r), '[]'::json),
      'goods', coalesce((select json_object_agg(g.resource_id, g.qty) from public.home_goods g where g.home_id = h.id), '{}'::json)) end,
    'homes', coalesce((select json_agg(json_build_object('city', o.city, 'size', public.home_size(o), 'items', (select count(*) from public.home_items x where x.home_id = o.id),
                                         'goods', (select coalesce(sum(g.qty), 0) from public.home_goods g where g.home_id = o.id)) order by o.bought_at)
                         from public.homes o where o.owner_id = c.id and o.city <> c.location), '[]'::json),
    'half', half,
    'grades', (select json_agg(json_build_object('grade', g.grade, 'name', g.name, 'tier', public.shop_tier(g.grade), 'gold', g.gold, 'mats', g.mats,
                                                 'quality', g.quality, 'speed', g.speed, 'rent', public.shop_rent_cost(c.id, c.location, g.grade, 1),
                                                 'week', public.shop_rent_cost(c.id, c.location, g.grade, 7), 'month', public.shop_rent_cost(c.id, c.location, g.grade, 30)) order by g.grade)
                 from public.home_shop_grades g),
    'shops', coalesce((select json_agg(json_build_object('station', s.station, 'grade', s.grade, 'paid_until', s.paid_until, 'open', s.paid_until > now(), 'up_rent', public.shop_up_rent(s)))
                         from public.home_shops s where s.owner_id = c.id and s.city = c.location), '[]'::json),
    'elsewhere', coalesce((select json_agg(json_build_object('city', s.city, 'station', s.station, 'grade', s.grade, 'paid_until', s.paid_until, 'open', s.paid_until > now()) order by s.paid_until desc)
                             from public.home_shops s where s.owner_id = c.id and s.city <> c.location), '[]'::json));
end $$;

create or replace function public.home_buy() returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('homes'); p bigint;
begin
  if exists (select 1 from public.homes where owner_id = c.id and city = c.location) then
    raise exception 'You already have a house here' using detail = public.err_ev('e_home_have', '[]'::jsonb);
  end if;
  p := public.home_price(c.id);
  perform public.home_pay(c, p, '{}'::jsonb);
  insert into public.homes (owner_id, city, paid) values (c.id, c.location, p);
  perform public.write_log(c.id, 'info', format('You buy a house in %s for %s gold. The key is yours.', (select name from public.zones where id = c.location), p));
end $$;

create or replace function public.home_mine(c public.characters) returns public.homes language plpgsql security definer set search_path to 'public' as $$
declare h public.homes;
begin
  select * into h from public.homes where owner_id = c.id and city = c.location for update;
  if h.id is null then raise exception 'You have no house here' using detail = public.err_ev('e_home_none', '[]'::jsonb); end if;
  return h;
end $$;

create or replace function public.home_upgrade() returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('homes'); h public.homes := public.home_mine(c); z public.home_sizes;
begin
  if h.ready_at > now() then raise exception 'The builders are still at work' using detail = public.err_ev('e_home_building', '[]'::jsonb); end if;
  select * into z from public.home_sizes where size = h.size + 1;
  if z.size is null then raise exception 'A house does not get bigger than this' using detail = public.err_ev('e_home_biggest', '[]'::jsonb); end if;
  perform public.home_pay(c, z.gold, z.mats);
  update public.homes set size = z.size, ready_at = now() + make_interval(secs => z.build_secs), paid = paid + z.gold where id = h.id;
  perform public.write_log(c.id, 'info', format('The builders start on your house in %s. It is going to be a %s.', (select name from public.zones where id = c.location), lower(z.name)));
end $$;

create or replace function public.home_sell() returns bigint language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('homes'); h public.homes := public.home_mine(c); back bigint;
begin
  if h.ready_at > now() then raise exception 'The builders are still at work' using detail = public.err_ev('e_home_building', '[]'::jsonb); end if;
  if exists (select 1 from public.home_items where home_id = h.id) or exists (select 1 from public.home_goods where home_id = h.id) then
    raise exception 'Empty the chest first' using detail = public.err_ev('e_home_not_empty', '[]'::jsonb);
  end if;
  back := floor(h.paid * public.ct('home_refund'))::bigint;
  delete from public.homes where id = h.id;
  update public.characters set gold = least(2000000000, gold::bigint + back)::int where id = c.id;
  perform public.write_log(c.id, 'info', format('You sell your house in %s and get %s gold back.', (select name from public.zones where id = c.location), back));
  return back;
end $$;

-- Into the chest: items by id, materials as {"id": how many}. Materials go in as far as there is room.
create or replace function public.home_store(p_items bigint[] default '{}', p_goods jsonb default '{}'::jsonb) returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('homes'); h public.homes := public.home_mine(c); z public.home_sizes;
  ids bigint[] := coalesce((select array_agg(distinct x) from unnest(coalesce(p_items, '{}')) x), '{}'); bad text; free int; k text; q int; moved int := 0; asked boolean := false;
begin
  select * into z from public.home_sizes where size = public.home_size(h);
  if cardinality(ids) > 0 then
    select string_agg(coalesce(t.name, x::text), ', ') into bad
      from unnest(ids) x left join public.inventory i on i.id = x and i.character_id = c.id left join public.item_templates t on t.id = i.item_id
     where i.id is null or i.equipped or exists (select 1 from public.character_runes cr where cr.socketed_in = i.id);
    if bad is not null then
      raise exception 'These cannot go into the chest (worn, holding runes or gone): %', bad using detail = public.err_ev('e_home_bad_items', jsonb_build_array(bad));
    end if;
    if (select count(*) from public.home_items where home_id = h.id) + cardinality(ids) > z.items then
      raise exception 'The chest holds % items. A bigger house has a bigger chest', z.items using detail = public.err_ev('e_home_chest_items', jsonb_build_array(z.items));
    end if;
    insert into public.home_items (id, home_id, item) select i.id, h.id, to_jsonb(i) from public.inventory i where i.id = any(ids);
    delete from public.inventory where id = any(ids);
  end if;
  free := z.goods - coalesce((select sum(qty) from public.home_goods where home_id = h.id), 0);
  for k, q in select r.id, least((e.value #>> '{}')::numeric, cr.qty)::int
                from jsonb_each(case when jsonb_typeof(p_goods) = 'object' then p_goods else '{}'::jsonb end) e
                join public.resources r on r.id = e.key and r.kind <> 'cargo'
                join public.character_resources cr on cr.character_id = c.id and cr.resource_id = r.id
               where jsonb_typeof(e.value) = 'number' and (e.value #>> '{}')::numeric >= 1
               order by r.sort, r.id loop
    asked := true;
    q := least(q, free);
    continue when q <= 0;
    perform public.res_take(c.id, k, q);
    insert into public.home_goods (home_id, resource_id, qty) values (h.id, k, q)
    on conflict (home_id, resource_id) do update set qty = home_goods.qty + excluded.qty;
    free := free - q; moved := moved + q;
  end loop;
  if asked and moved = 0 then
    raise exception 'The chest holds % units of materials, and it is full', z.goods using detail = public.err_ev('e_home_chest_goods', jsonb_build_array(z.goods));
  end if;
  return json_build_object('items', cardinality(ids), 'goods', moved);
end $$;

-- Out of the chest, into the bag and the Resource Bag, as far as there is room.
create or replace function public.home_take(p_items bigint[] default '{}', p_goods jsonb default '{}'::jsonb) returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('homes'); h public.homes := public.home_mine(c); x public.home_items; cols text; j jsonb;
  free int; k text; q int; moved int := 0; n int := 0; asked boolean := false;
begin
  -- What is put back is not a find: no new spikes on a shield, no Alchemy XP for the herbs.
  perform set_config('tv.restore', 'on', true);
  if cardinality(coalesce(p_items, '{}')) > 0 then
    free := public.bag_capacity(c.id) - public.bag_used(c.id);
    for x in select * from public.home_items where home_id = h.id and id = any(p_items) order by array_position(p_items, id) loop
      asked := true;
      exit when n >= free;
      j := x.item || jsonb_build_object('character_id', c.id, 'equipped', false, 'equip_slot', null);
      -- Only the columns the item was stored with: one that a later update added gets its default.
      select string_agg(quote_ident(a.attname), ', ' order by a.attnum) into cols
        from pg_attribute a where a.attrelid = 'public.inventory'::regclass and a.attnum > 0 and not a.attisdropped and j ? a.attname::text;
      execute format('insert into public.inventory (%1$s) overriding system value select %1$s from jsonb_populate_record(null::public.inventory, $1)', cols) using j;
      delete from public.home_items where id = x.id;
      n := n + 1;
    end loop;
    if asked and n = 0 then raise exception 'Your bag is full' using detail = public.err_ev('e_bag_full', '[]'::jsonb); end if;
  end if;
  asked := false;
  free := public.res_cap(c.id) - public.res_used(c.id);
  for k, q in select g.resource_id, least((e.value #>> '{}')::numeric, g.qty)::int
                from jsonb_each(case when jsonb_typeof(p_goods) = 'object' then p_goods else '{}'::jsonb end) e
                join public.home_goods g on g.home_id = h.id and g.resource_id = e.key
                join public.resources r on r.id = g.resource_id
               where jsonb_typeof(e.value) = 'number' and (e.value #>> '{}')::numeric >= 1
               order by r.sort, r.id loop
    asked := true;
    q := least(q, free);
    continue when q <= 0;
    delete from public.home_goods where home_id = h.id and resource_id = k and qty = q;
    if not found then update public.home_goods set qty = qty - q where home_id = h.id and resource_id = k; end if;
    perform public.res_add(c.id, k, q);
    free := free - q; moved := moved + q;
  end loop;
  perform set_config('tv.restore', '', true);
  if asked and moved = 0 then raise exception 'Your Resource Bag is full' using detail = public.err_ev('e_resource_bag_full', '[]'::jsonb); end if;
  return json_build_object('items', n, 'goods', moved);
end $$;

-- A sleep in your own bed: full health and mana at once, and more XP for a while.
create or replace function public.home_sleep() returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('homes'); h public.homes := public.home_mine(c); pct numeric; st record;
begin
  select rested into pct from public.home_sizes where size = public.home_size(h);
  select cs.max_hp, cs.max_mana into st from public.char_stats(c.id) cs;
  update public.characters set hp = st.max_hp, hp_updated_at = now(), mana = st.max_mana, mana_updated_at = now(),
         rested_since = now(), rested_until = now() + make_interval(hours => public.ct('rested_hours')::int), rested_pct = pct
   where id = c.id;
  perform public.write_log(c.id, 'info', format('You sleep in your own bed. For %s hours you learn %s%% more from fights and work.', public.ct('rested_hours')::int, round(pct * 100)));
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 6. Workshops for rent
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.station_name(p_station text) returns text language sql immutable as $$
  select case p_station when 'general' then 'General Workshop' when 'melee' then 'Melee Workshop' when 'ranged' then 'Ranged Workshop' when 'arcane' then 'Arcane Workshop'
                        when 'jewelry' then 'Jewelry Workshop' when 'alchemy' then 'Alchemy Workshop' end
$$;

create or replace function public.shop_rent(p_station text, p_days int default 1) returns timestamptz language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('rents'); s public.home_shops; cost bigint; ends timestamptz;
begin
  if public.station_name(p_station) is null or p_days is null or p_days not in (1, 7, 30) then
    raise exception 'No such workshop' using detail = public.err_ev('e_shop_unknown', '[]'::jsonb);
  end if;
  select * into s from public.home_shops where owner_id = c.id and city = c.location and station = p_station for update;
  ends := greatest(now(), coalesce(s.paid_until, now())) + make_interval(days => p_days);
  if ends > now() + make_interval(days => public.ct('shop_ahead_days')::int) then
    raise exception 'The rent can be paid % days ahead at most', public.ct('shop_ahead_days')::int using detail = public.err_ev('e_shop_ahead', jsonb_build_array(public.ct('shop_ahead_days')::int));
  end if;
  cost := public.shop_rent_cost(c.id, c.location, coalesce(s.grade, 1), p_days);
  perform public.home_pay(c, cost, '{}'::jsonb);
  insert into public.home_shops (owner_id, city, station, paid_until) values (c.id, c.location, p_station, ends)
  on conflict (owner_id, city, station) do update set paid_until = excluded.paid_until;
  perform public.write_log(c.id, 'info', format('You pay %s gold of rent for your %s in %s (days: %s).', cost, public.station_name(p_station), (select name from public.zones where id = c.location), p_days));
  return ends;
end $$;

create or replace function public.shop_upgrade(p_station text) returns integer language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('rents'); s public.home_shops; g public.home_shop_grades;
begin
  select * into s from public.home_shops where owner_id = c.id and city = c.location and station = p_station for update;
  if s.owner_id is null or s.paid_until <= now() then
    raise exception 'Pay the rent of this workshop first' using detail = public.err_ev('e_shop_closed', '[]'::jsonb);
  end if;
  select * into g from public.home_shop_grades where grade = s.grade + 1;
  if g.grade is null then raise exception 'This workshop is as good as they get' using detail = public.err_ev('e_shop_best', '[]'::jsonb); end if;
  perform public.home_pay(c, g.gold + public.shop_up_rent(s), g.mats);
  update public.home_shops set grade = g.grade where owner_id = c.id and city = c.location and station = p_station;
  perform public.write_log(c.id, 'info', format('Your %s in %s is a %s now.', public.station_name(p_station), (select name from public.zones where id = c.location), lower(g.name)));
  return g.grade;
end $$;

-- The bench of a rented workshop does everything the city's does: no fee, a bonus to quality and speed, patterns up to its grade.
select pg_temp.patch('public.craft_require(text)'::regprocedure,
  $a$  if s.id is null or s.city <> c.location or s.station is distinct from p_station then$a$,
  $b$  if s.kind = 'rents' then  /* v0365 */
    if public.own_shop_grade(c.id, p_station) = 0 then raise exception 'Pay the rent of this workshop first' using detail = public.err_ev('e_shop_closed', '[]'::jsonb); end if;
    return c;
  end if;
  if s.id is null or s.city <> c.location or s.station is distinct from p_station then$b$);

select pg_temp.patch('public.craft(text, integer)'::regprocedure,
  $a$p_times, 1))); secs numeric;$a$,
  $b$p_times, 1))); secs numeric; shop int;  /* v0365 */$b$);
select pg_temp.patch('public.craft(text, integer)'::regprocedure,
  $a$  c := public.craft_require(r.station);
$a$,
  $b$  c := public.craft_require(r.station);
  shop := public.own_shop_grade(c.id, r.station);  /* v0365 */
$b$);
select pg_temp.patch('public.craft(text, integer)'::regprocedure,
  $a$+ public.side_fx(c.id, 'craft_speed') +$a$,
  $b$+ coalesce((select g.speed from public.home_shop_grades g where g.grade = shop), 0) /* v0365 */ + public.side_fx(c.id, 'craft_speed') +$b$);
select pg_temp.patch('public.craft(text, integer)'::regprocedure,
  $a$'prof', r.prof, 'spot', c.city_spot)$a$,
  $b$'prof', r.prof, 'spot', c.city_spot) || case when shop > 0 then jsonb_build_object('shop', shop) else '{}'::jsonb end /* v0365 */$b$);

select pg_temp.patch('public.craft_finish(uuid, boolean)'::regprocedure,
  $a$      perform set_config('tv.craft_aim', coalesce(j ->> 'aim', ''), true);   -- v0162
$a$,
  $b$      perform set_config('tv.craft_aim', coalesce(j ->> 'aim', ''), true);   -- v0162
      perform set_config('tv.shop_job', coalesce(j ->> 'shop', ''), true);   -- v0365: begun while the rent was paid
$b$);
select pg_temp.patch('public.craft_finish(uuid, boolean)'::regprocedure,
  $a$perform set_config('tv.craft_aim', '', true);$a$,
  $b$perform set_config('tv.craft_aim', '', true); perform set_config('tv.shop_job', '', true);$b$);  -- v0365

select pg_temp.patch('public.craft_untaxed(text, integer)'::regprocedure,
  $a$gm boolean := false; fee numeric := 0;$a$,
  $b$gm boolean := false; shop public.home_shop_grades; /* v0365 */ fee numeric := 0;$b$);
select pg_temp.patch('public.craft_untaxed(text, integer)'::regprocedure,
  $a$  c := public.craft_require(r.station);
$a$,
  $b$  c := public.craft_require(r.station);
  select * into shop from public.home_shop_grades where grade = public.own_shop_grade(c.id, r.station);  /* v0365: a rented workshop */
  if shop.grade is not null and public.tier_level(r.tier) > shop.max_level then
    raise exception 'Your workshop is not good enough for this pattern yet' using detail = public.err_ev('e_shop_grade', '[]'::jsonb);
  end if;
$b$);
select pg_temp.patch('public.craft_untaxed(text, integer)'::regprocedure,
  $a$gold1 := ceil(r.gold * cm * (1 - fee))::bigint;$a$,
  $b$gold1 := case when shop.grade is null then ceil(r.gold * cm * (1 - fee))::bigint else 0 end;  /* v0365 */$b$);
select pg_temp.patch('public.craft_untaxed(text, integer)'::regprocedure,
  $a$then public.craft_quality_bonus(c.id, r.prof, r.prof_level)::text$a$,
  $b$then (public.craft_quality_bonus(c.id, r.prof, r.prof_level) + coalesce(shop.quality, 0) /* v0365 */)::text$b$);

-- The tool gives back a part of the fee; where no fee is paid, nothing.
select pg_temp.patch('public.craft_now(text, integer)'::regprocedure,
  $a$    back := floor(r.gold::bigint * n * 0.04 * tier * pw);$a$,
  $b$    back := case when public.own_shop_grade(c.id, r.station) > 0 then 0 else floor(r.gold::bigint * n * 0.04 * tier * pw) end;  /* v0365 */$b$);
select pg_temp.patch('public.craft_now(text, integer)'::regprocedure,
  $a$    if tier > 0 then
      perform$a$,
  $b$    if tier > 0 and (back > 0 or extra > 0) then  /* v0365 */
      perform$b$);

-- Tempering a finished piece (0273) has a fee of its own: none in the hero's workshop, but the workshop must be good enough for the piece.
select pg_temp.patch('public.temper_item(bigint, text, text)'::regprocedure,
  $a$n int; have bigint; fee int; rn text;$a$,
  $b$n int; have bigint; fee int; rn text; shop public.home_shop_grades;  /* v0365 */$b$);
select pg_temp.patch('public.temper_item(bigint, text, text)'::regprocedure,
  $a$  n := public.temper_units(t); fee := public.temper_fee(t);
$a$,
  $b$  n := public.temper_units(t); fee := public.temper_fee(t);
  select * into shop from public.home_shop_grades where grade = public.own_shop_grade(c.id, p_station);  /* v0365: a rented workshop */
  if shop.grade is not null then
    if greatest(1, t.min_level) > shop.max_level then
      raise exception 'Your workshop is not good enough for this pattern yet' using detail = public.err_ev('e_shop_grade', '[]'::jsonb);
    end if;
    fee := 0;
  end if;
$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 7. Rested: more XP from fights, gathering and crafting
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  $a$* public.clime_xp(b) /* v0271 */$a$,
  $b$* public.clime_xp(b) /* v0271 */ * public.rested_x(c.id, coalesce(b.started_at, now())) /* v0365 */$b$);
select pg_temp.patch('public.auto_sample_add(uuid, public.battles, timestamptz, timestamptz, jsonb)'::regprocedure,
  $a$cm.since <= t and cm.until > t) /* v0361 */,$a$,
  $b$cm.since <= t and cm.until > t) /* v0361 */, public.rested_x(cid, t) /* v0365 */,$b$);
-- Work done in one go while the hero is away stops at the moment a meal or a rest begins or ends.
create or replace function public.meal_edge(cid uuid, t timestamptz) returns timestamptz language sql stable security definer set search_path to 'public' as $$
  select min(x.e) from (
    select v.e from public.character_meals m cross join lateral (values (m.since), (m.until)) v(e) where m.character_id = cid
    union all
    select v.e from public.characters c cross join lateral (values (c.rested_since), (c.rested_until)) v(e) where c.id = cid) x
   where x.e > t
$$;
select pg_temp.patch('public.prof_gain(uuid, text, integer)'::regprocedure,
  $a$  select xp into before from public.character_proficiencies$a$,
  $b$  if public.rested_x(cid, public.play_now()) > 1 then p_xp := floor(p_xp * public.rested_x(cid, public.play_now()) + public.rnd())::int; end if;  /* v0365: small numbers round by chance, so the bonus is never lost */
  select xp into before from public.character_proficiencies$b$);
-- Herbs that come out of a chest teach nothing.
select pg_temp.patch('public.herb_alchemy_xp()'::regprocedure,
  $a$  if new.qty <= coalesce(old.qty, 0) then return new; end if;$a$,
  $b$  if new.qty <= coalesce(old.qty, 0) or current_setting('tv.restore', true) = 'on' /* v0365 */ then return new; end if;$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 8. Texts for the Localization tab, rights
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.tr_content_rows()'::regprocedure,
  $a$    union all select 'Places', name, 'City building' from public.city_facilities$a$,
  $b$    union all select 'Places', name, 'House: size ' || size from public.home_sizes   /* v0365 */
    union all select 'Places', blurb, 'House: ' || name from public.home_sizes
    union all select 'Places', name, 'Workshop for rent: grade ' || grade from public.home_shop_grades
    union all select 'Places', public.station_name(x), 'Workshop for rent' from unnest(array['general', 'melee', 'ranged', 'arcane', 'jewelry', 'alchemy']) x
    union all select 'Places', name, 'City building' from public.city_facilities$b$);

revoke all on function public.home_size(public.homes), public.home_require(text), public.home_pay(public.characters, bigint, jsonb), public.home_price(uuid),
  public.rested_x(uuid, timestamptz), public.shop_tier(int), public.shop_rent_cost(uuid, text, int, int), public.shop_up_rent(public.home_shops),
  public.own_shop_grade(uuid, text), public.home_mine(public.characters), public.meal_edge(uuid, timestamptz), public.station_name(text) from public, anon, authenticated;
revoke all on function public.homes_state(), public.home_buy(), public.home_upgrade(), public.home_sell(), public.home_store(bigint[], jsonb), public.home_take(bigint[], jsonb),
  public.home_sleep(), public.shop_rent(text, int), public.shop_upgrade(text) from public, anon;
grant execute on function public.homes_state(), public.home_buy(), public.home_upgrade(), public.home_sell(), public.home_store(bigint[], jsonb), public.home_take(bigint[], jsonb),
  public.home_sleep(), public.shop_rent(text, int), public.shop_upgrade(text) to authenticated;

insert into public.play_rules (fn, kind) values
  ('homes_state', 'read'), ('home_buy', 'act'), ('home_upgrade', 'act'), ('home_sell', 'act'), ('home_store', 'act'), ('home_take', 'act'), ('home_sleep', 'act'),
  ('shop_rent', 'act'), ('shop_upgrade', 'act')
on conflict (fn) do update set kind = excluded.kind;

-- ---- Ukrainian (written by scripts/l10n0275/gen.mjs) ----
-- Interface, patch notes and journal lines (160)
with t(k, uk, src) as (values
  ('Petra Lockett, who has all the keys', 'Петра Локетт, у якої всі ключі', 'Petra Lockett, who has all the keys'),
  ('Jory Tenpenny, who keeps the rent book', 'Джорі Тенпенні, що веде книгу оренди', 'Jory Tenpenny, who keeps the rent book'),
  ('Jory looks for the rent book…', 'Джорі шукає книгу оренди…', 'Jory looks for the rent book…'),
  ('Workshops for rent', 'Майстерні в оренду', 'Workshops for rent'),
  ('Pay the rent and the bench is yours: nobody asks a fee for the work, however much you make. The city''s own workshops stay as they are.', 'Платіть оренду, і верстат ваш: ніхто не просить плати за роботу, скільки б ви не робили. Міські майстерні лишаються, як були.', 'Pay the rent and the bench is yours: nobody asks a fee for the work, however much you make. The city''s own workshops stay as they are.'),
  ('If the rent runs out, the workshop closes, but it keeps its grade. Pay again and it opens as you left it. Work that has begun is finished.', 'Коли оренда скінчиться, майстерня зачиниться, але збереже свій клас. Заплатіть знову, і вона відчиниться такою, якою ви її лишили. Почата робота буде закінчена.', 'If the rent runs out, the workshop closes, but it keeps its grade. Pay again and it opens as you left it. Work that has begun is finished.'),
  ('A house in the same city halves the rent. A week costs six days, a month twenty-four.', 'Дім у тому самому місті зменшує оренду вдвічі. Тиждень коштує як шість днів, місяць як двадцять чотири.', 'A house in the same city halves the rent. A week costs six days, a month twenty-four.'),
  ('“Six doors, six benches, no questions. Pay on time and we will be friends.”', '«Шість дверей, шість верстатів, жодних питань. Платіть вчасно, і ми заприятелюємо».', '“Six doors, six benches, no questions. Pay on time and we will be friends.”'),
  ('closed: rent not paid', 'зачинено: оренду не сплачено', 'closed: rent not paid'),
  ('for rent', 'здається', 'for rent'),
  ('Grade {0} of {1}', 'Клас {0} з {1}', 'Grade {0} of {1}'),
  ('Fee for the work:', 'Плата за роботу:', 'Fee for the work:'),
  ('Patterns up to', 'Креслення до рангу', 'Patterns up to'),
  ('Work {0} faster', 'Робота на {0} швидша', 'Work {0} faster'),
  ('1 day · {0}g', '1 день · {0} зол.', '1 day · {0}g'),
  ('7 days · {0}g', '7 днів · {0} зол.', '7 days · {0}g'),
  ('30 days · {0}g', '30 днів · {0} зол.', '30 days · {0}g'),
  ('The door is locked until you pay.', 'Двері замкнені, доки не заплатите.', 'The door is locked until you pay.'),
  ('Half the rent: you have a house in this city.', 'Половина оренди: у вас є дім у цьому місті.', 'Half the rent: you have a house in this city.'),
  ('With a house in this city you would pay half the rent.', 'З домом у цьому місті ви платили б половину оренди.', 'With a house in this city you would pay half the rent.'),
  ('Rent {0} gold a day', 'Оренда {0} золота на день', 'Rent {0} gold a day'),
  ('It includes {0} gold: the higher rent for the days you have already paid.', 'Сюди входить {0} золота: вища оренда за вже оплачені дні.', 'It includes {0} gold: the higher rent for the days you have already paid.'),
  ('The rent must be paid to improve a workshop.', 'Щоб поліпшити майстерню, оренда має бути сплачена.', 'The rent must be paid to improve a workshop.'),
  ('You pay this once. {0} Materials are taken from your Resource Bag first, then from the chest of your house here.', 'Це ви платите один раз. {0} Матеріали беруться спершу з вашої Торби ресурсів, потім зі скрині вашого тутешнього дому.', 'You pay this once. {0} Materials are taken from your Resource Bag first, then from the chest of your house here.'),
  ('Improve', 'Поліпшити', 'Improve'),
  ('Your workshops in other cities', 'Ваші майстерні в інших містах', 'Your workshops in other cities'),
  ('Pay {0} gold and the materials for a better workshop? From now on the rent is {1} gold a day.', 'Заплатити {0} золота й матеріали за кращу майстерню? Відтепер оренда становитиме {1} золота на день.', 'Pay {0} gold and the materials for a better workshop? From now on the rent is {1} gold a day.'),
  ('Pay {0} gold of rent?', 'Заплатити {0} золота оренди?', 'Pay {0} gold of rent?'),
  ('Paid for {0}', 'Сплачено на {0}', 'Paid for {0}'),
  ('Your workshop is not good enough for this pattern yet', 'Ваша майстерня ще не годиться для цього креслення', 'Your workshop is not good enough for this pattern yet'),
  ('A house, a chest, a workshop of your own', 'Дім, скриня, власна майстерня', 'A house, a chest, a workshop of your own'),
  ('Home Street and Craftsmen''s Row, in the Homes section of every city beyond the isle', 'Вулиця осель і Ряд ремісників у кварталі «Оселі» кожного міста за межами острова', 'Home Street and Craftsmen''s Row, in the Homes section of every city beyond the isle'),
  ('<strong>Price</strong>: 2 units of the material for every tier of the piece for a weapon, a shield, chest or legs, 1 unit for the smaller pieces. While you craft it costs no extra gold and only pieces that come out use it. A finished piece also costs a fee: a tenth of what an equal amount of its own tier''s metal is worth. In a workshop that you rent there is no fee.', '<strong>Ціна</strong>: 2 одиниці матеріалу за кожен ранг речі для зброї, щита, нагрудника чи поножів, 1 одиниця для менших речей. Під час виготовлення золота понад плату не треба, і матеріал витрачають лише речі, що вдалися. Гарт готової речі має ще й плату: десяту частину вартості такої самої кількості металу її рангу. У майстерні, яку ви орендуєте, плати немає.', '<strong>Price</strong>: 2 units of the material for every tier of the piece for a weapon, a shield, chest or legs, 1 unit for the smaller pieces. While you craft it costs no extra gold and only pieces that come out use it. A finished piece also costs a fee: a tenth of what an equal amount of its own tier''s metal is worth. In a workshop that you rent there is no fee.'),
  ('<strong>No fee:</strong> rent a workshop of your own on Craftsmen''s Row (see Cities, Your own workshop). It is worth it when you craft a lot.', '<strong>Без плати:</strong> орендуйте власну майстерню в Ряду ремісників (див. «Міста», «Власна майстерня»). Це вигідно, якщо ви багато майструєте.', '<strong>No fee:</strong> rent a workshop of your own on Craftsmen''s Row (see Cities, Your own workshop). It is worth it when you craft a lot.'),
  ('🏠 Your own house', '🏠 Власний дім', '🏠 Your own house'),
  ('Every city of the world has a section called <strong>Homes</strong>. On <strong>Home Street</strong> Petra Lockett sells you a house. Hearthmoor has none (nobody comes back to the isle), and guild cities have none yet.', 'У кожному місті світу є квартал <strong>Оселі</strong>. На <strong>Вулиці осель</strong> Петра Локетт продасть вам дім. У Гартмурі домів немає (на острів ніхто не повертається), у містах гільдій поки що теж.', 'Every city of the world has a section called <strong>Homes</strong>. On <strong>Home Street</strong> Petra Lockett sells you a house. Hearthmoor has none (nobody comes back to the isle), and guild cities have none yet.'),
  ('You can own one house in each city. The first costs <strong>3,000 gold</strong>, and every further one twice as much as the one before. A house has no upkeep and never gets lost.', 'У кожному місті можна мати один дім. Перший коштує <strong>3 000 золота</strong>, кожен наступний удвічі дорожчий за попередній. Дім не потребує утримання й ніколи не зникає.', 'You can own one house in each city. The first costs <strong>3,000 gold</strong>, and every further one twice as much as the one before. A house has no upkeep and never gets lost.'),
  ('<strong>The chest</strong> keeps items and materials. What lies in it takes no room in your bag and cannot be sold or dismantled by mistake. It stays in that city: to use it you have to stand on Home Street there. Worn gear, gear with runes in it and caravan cargo cannot go in.', '<strong>Скриня</strong> зберігає предмети й матеріали. Те, що в ній лежить, не займає місця в сумці, і його не можна випадково продати чи розібрати. Скриня лишається в тому місті: щоб нею скористатися, треба стояти там на Вулиці осель. Одягнене спорядження, спорядження з рунами й караванний вантаж покласти не можна.', '<strong>The chest</strong> keeps items and materials. What lies in it takes no room in your bag and cannot be sold or dismantled by mistake. It stays in that city: to use it you have to stand on Home Street there. Worn gear, gear with runes in it and caravan cargo cannot go in.'),
  ('<strong>The bed</strong> gives you full health and mana at once and makes you <strong>Rested</strong> for 12 hours: more XP from fights (Auto-Battle too), gathering and crafting, wherever you go. You can sleep as often as you like, the 12 hours just begin anew.', '<strong>Ліжко</strong> одразу відновлює все здоров''я й усю ману та дає стан <strong>Відпочинку</strong> на 12 годин: більше досвіду за бої (автобій теж), збирання й ремесло, хоч би де ви були. Спати можна скільки завгодно, 12 годин просто починаються знову.', '<strong>The bed</strong> gives you full health and mana at once and makes you <strong>Rested</strong> for 12 hours: more XP from fights (Auto-Battle too), gathering and crafting, wherever you go. You can sleep as often as you like, the 12 hours just begin anew.'),
  ('A bigger house takes gold, materials and time. You can use the house while the builders are at work.', 'Більший дім коштує золота, матеріалів і часу. Поки будівельники працюють, домом можна користуватися.', 'A bigger house takes gold, materials and time. You can use the house while the builders are at work.'),
  ('House', 'Дім', 'House'),
  ('Rested', 'Відпочинок', 'Rested'),
  ('Cottage', 'Хатина', 'Cottage'),
  ('at once', 'одразу', 'at once'),
  ('+10% XP', '+10% досвіду', '+10% XP'),
  ('Town house', 'Міський дім', 'Town house'),
  ('10 min', '10 хв', '10 min'),
  ('+12% XP', '+12% досвіду', '+12% XP'),
  ('Stone house', 'Кам''яний дім', 'Stone house'),
  ('30 min', '30 хв', '30 min'),
  ('+14% XP', '+14% досвіду', '+14% XP'),
  ('Manor', 'Маєток', 'Manor'),
  ('2 hours', '2 години', '2 hours'),
  ('+17% XP', '+17% досвіду', '+17% XP'),
  ('Great house', 'Велика садиба', 'Great house'),
  ('+20% XP', '+20% досвіду', '+20% XP'),
  ('You can sell a house once its chest is empty. Half of the gold you put into it comes back, the materials do not.', 'Дім можна продати, коли його скриня порожня. Повертається половина вкладеного золота, матеріали не повертаються.', 'You can sell a house once its chest is empty. Half of the gold you put into it comes back, the materials do not.'),
  ('🔑 Your own workshop', '🔑 Власна майстерня', '🔑 Your own workshop'),
  ('On <strong>Craftsmen''s Row</strong>, next to Home Street, Jory Tenpenny rents out six workshops: Melee, Ranged, Arcane, Jewelry, General and Alchemy. While the rent is paid, <strong>you pay no fee for the work</strong> there, tempering included, however much you make. You still need the materials and the skill.', 'У <strong>Ряду ремісників</strong>, поруч із Вулицею осель, Джорі Тенпенні здає в оренду шість майстерень: ближнього бою, стрілецьку, чародійську, ювелірну, загальну й алхімічну. Поки оренда сплачена, <strong>ви не платите за роботу</strong> там, і за гарт теж, скільки б ви не робили. Матеріали й навичка потрібні, як завжди.', 'On <strong>Craftsmen''s Row</strong>, next to Home Street, Jory Tenpenny rents out six workshops: Melee, Ranged, Arcane, Jewelry, General and Alchemy. While the rent is paid, <strong>you pay no fee for the work</strong> there, tempering included, however much you make. You still need the materials and the skill.'),
  ('Pay for a day, a week (the price of 6 days) or 30 days (the price of 24), up to 60 days ahead. With a house in the same city the rent is <strong>half</strong>.', 'Платіть за день, за тиждень (ціна 6 днів) або за 30 днів (ціна 24), щонайбільше на 60 днів наперед. З домом у тому самому місті оренда <strong>вдвічі менша</strong>.', 'Pay for a day, a week (the price of 6 days) or 30 days (the price of 24), up to 60 days ahead. With a house in the same city the rent is <strong>half</strong>.'),
  ('If the rent runs out, the workshop closes. It keeps its grade: pay again and it opens as you left it. Work you have begun is finished in any case.', 'Коли оренда скінчиться, майстерня зачиниться. Свій клас вона збереже: заплатіть знову, і вона відчиниться такою, якою ви її лишили. Почата робота в будь-якому разі буде закінчена.', 'If the rent runs out, the workshop closes. It keeps its grade: pay again and it opens as you left it. Work you have begun is finished in any case.'),
  ('A workshop starts bare. Each grade takes gold and materials once, raises the rent and makes the workshop better:', 'Спершу майстерня порожня. Кожен клас раз коштує золота й матеріалів, підвищує оренду й робить майстерню кращою:', 'A workshop starts bare. Each grade takes gold and materials once, raises the rent and makes the workshop better:'),
  ('Grade', 'Клас', 'Grade'),
  ('Rent a day', 'Оренда на день', 'Rent a day'),
  ('To improve', 'Поліпшення', 'To improve'),
  ('Faster', 'Швидше', 'Faster'),
  ('Bare workshop', 'Порожня майстерня', 'Bare workshop'),
  ('Good workshop', 'Добра майстерня', 'Good workshop'),
  ('Fine workshop', 'Чудова майстерня', 'Fine workshop'),
  ('Great workshop', 'Велика майстерня', 'Great workshop'),
  ('Masterwork workshop', 'Майстерня шедеврів', 'Masterwork workshop'),
  ('The city''s own workshops stay as they are: they make everything, for a fee.', 'Міські майстерні лишаються, як були: там роблять усе, за плату.', 'The city''s own workshops stay as they are: they make everything, for a fee.'),
  ('Hearthmoor and its districts: quests and bounties, shops and services, your own house and workshop, the Junk Dealer and the auction house.', 'Гартмур і його квартали: завдання й нагороди, крамниці й послуги, власний дім і майстерня, Лахмітник і аукціон.', 'Hearthmoor and its districts: quests and bounties, shops and services, your own house and workshop, the Junk Dealer and the auction house.'),
  ('From sleeping in your own bed: more XP from fights, gathering and crafting', 'Від сну у власному ліжку: більше досвіду за бої, збирання й ремесло', 'From sleeping in your own bed: more XP from fights, gathering and crafting'),
  ('🛏 Rested: +{0} XP, {1} left', '🛏 Відпочинок: +{0} досвіду, ще {1}', '🛏 Rested: +{0} XP, {1} left'),
  ('yours', 'ваш', 'yours'),
  ('Chest: {0} items, {1} materials', 'Скриня: предметів {0}, матеріалів {1}', 'Chest: {0} items, {1} materials'),
  ('Bed: +{0} XP', 'Ліжко: +{0} досвіду', 'Bed: +{0} XP'),
  ('Petra looks for the right key…', 'Петра шукає потрібний ключ…', 'Petra looks for the right key…'),
  ('A house of your own', 'Власний дім', 'A house of your own'),
  ('One house in every city, as many cities as you like. Each further house costs twice as much as the one before.', 'Один дім у кожному місті, і міст може бути скільки завгодно. Кожен наступний дім удвічі дорожчий за попередній.', 'One house in every city, as many cities as you like. Each further house costs twice as much as the one before.'),
  ('A house has no upkeep. If you sell it, half of the gold you put into it comes back.', 'Дім не потребує утримання. Якщо ви його продасте, повернеться половина вкладеного золота.', 'A house has no upkeep. If you sell it, half of the gold you put into it comes back.'),
  ('“The roof is tight and the stove draws. Mind the third step.”', '«Дах цілий, піч тягне. Обережно, третя сходинка».', '“The roof is tight and the stove draws. Mind the third step.”'),
  ('A chest for {0} items and {1} materials. It frees your bag and stays in {2}.', 'Скриня на {0} предметів і {1} матеріалів. Вона звільняє сумку й лишається в місті {2}.', 'A chest for {0} items and {1} materials. It frees your bag and stays in {2}.'),
  ('A bed: full health and mana at once, then +{0} XP from fights, gathering and crafting for {1} hours.', 'Ліжко: одразу все здоров''я й уся мана, а потім +{0} досвіду за бої, збирання й ремесло протягом {1} годин.', 'A bed: full health and mana at once, then +{0} XP from fights, gathering and crafting for {1} hours.'),
  ('Half the rent for workshops on Craftsmen''s Row in {0}.', 'Половина оренди за майстерні в Ряду ремісників, місто {0}.', 'Half the rent for workshops on Craftsmen''s Row in {0}.'),
  ('Buy for {0} gold', 'Купити за {0} золота', 'Buy for {0} gold'),
  ('How a house grows', 'Як росте дім', 'How a house grows'),
  ('The builders are at work: {0} in {1}.', 'Будівельники працюють: {0}, ще {1}.', 'The builders are at work: {0} in {1}.'),
  ('🛏 Sleep', '🛏 Спати', '🛏 Sleep'),
  ('Rested: +{0} XP, {1} left', 'Відпочинок: +{0} досвіду, ще {1}', 'Rested: +{0} XP, {1} left'),
  ('Full health and mana, then +{0} XP for {1} hours.', 'Усе здоров''я й уся мана, а потім +{0} досвіду протягом {1} годин.', 'Full health and mana, then +{0} XP for {1} hours.'),
  ('Sleeping takes no time. The bonus counts for fights (Auto-Battle too), gathering and crafting, wherever you go. Sleep again at any time to start the {0} hours anew.', 'Сон не забирає часу. Бонус діє в боях (автобій теж), у збиранні й ремеслі, хоч би де ви були. Засніть знову будь-коли, щоб {0} годин почалися спочатку.', 'Sleeping takes no time. The bonus counts for fights (Auto-Battle too), gathering and crafting, wherever you go. Sleep again at any time to start the {0} hours anew.'),
  ('Your house', 'Ваш дім', 'Your house'),
  ('Chest or bag', 'Скриня або сумка', 'Chest or bag'),
  ('In the chest', 'У скрині', 'In the chest'),
  ('In your bag', 'У сумці', 'In your bag'),
  ('Search the chest', 'Шукати в скрині', 'Search the chest'),
  ('Take all shown ({0})', 'Забрати все показане ({0})', 'Take all shown ({0})'),
  ('Put all shown in ({0})', 'Покласти все показане ({0})', 'Put all shown in ({0})'),
  ('Your bag has room for {0}.', 'У сумці є місце для {0}.', 'Your bag has room for {0}.'),
  ('The chest has room for {0}.', 'У скрині є місце для {0}.', 'The chest has room for {0}.'),
  ('Worn gear and gear with runes in it cannot go into the chest. Locked items stay locked.', 'Одягнене спорядження й спорядження з рунами в скриню не покласти. Замкнені предмети лишаються замкненими.', 'Worn gear and gear with runes in it cannot go into the chest. Locked items stay locked.'),
  ('Put in', 'Покласти', 'Put in'),
  ('No items in the chest yet. Open "In your bag" to put some in.', 'У скрині ще немає предметів. Відкрийте «У сумці», щоб щось покласти.', 'No items in the chest yet. Open "In your bag" to put some in.'),
  ('all of it', 'усе', 'all of it'),
  ('Put all shown in', 'Покласти все показане', 'Put all shown in'),
  ('Take all shown', 'Забрати все показане', 'Take all shown'),
  ('Chest {0}/{1}', 'Скриня {0}/{1}', 'Chest {0}/{1}'),
  ('Resource Bag {0}/{1}', 'Торба ресурсів {0}/{1}', 'Resource Bag {0}/{1}'),
  ('bag', 'торба', 'bag'),
  ('chest', 'скриня', 'chest'),
  ('No materials in the chest or in your Resource Bag.', 'Немає матеріалів ні в скрині, ні в Торбі ресурсів.', 'No materials in the chest or in your Resource Bag.'),
  ('You can plan the next step when the builders are done.', 'Наступний крок можна планувати, коли будівельники закінчать.', 'You can plan the next step when the builders are done.'),
  ('Chest: {0} → {1} items, {2} → {3} materials', 'Скриня: предметів {0} → {1}, матеріалів {2} → {3}', 'Chest: {0} → {1} items, {2} → {3} materials'),
  ('Bed: +{0} → +{1} XP', 'Ліжко: +{0} → +{1} досвіду', 'Bed: +{0} → +{1} XP'),
  ('Building time: {0}. You can use the house meanwhile.', 'Час будівництва: {0}. Домом тим часом можна користуватися.', 'Building time: {0}. You can use the house meanwhile.'),
  ('Materials are taken from your Resource Bag first, then from the chest.', 'Матеріали беруться спершу з Торби ресурсів, потім зі скрині.', 'Materials are taken from your Resource Bag first, then from the chest.'),
  ('There is no bigger house than yours.', 'Більшого дому, ніж ваш, не буває.', 'There is no bigger house than yours.'),
  ('All sizes', 'Усі розміри', 'All sizes'),
  ('Sell this house', 'Продати цей дім', 'Sell this house'),
  ('Sell for {0} gold', 'Продати за {0} золота', 'Sell for {0} gold'),
  ('Not while the builders are at work.', 'Не тоді, коли працюють будівельники.', 'Not while the builders are at work.'),
  ('Half of the gold you put into it.', 'Половина золота, яке ви в нього вклали.', 'Half of the gold you put into it.'),
  ('Empty the chest first.', 'Спершу звільніть скриню.', 'Empty the chest first.'),
  ('Your other houses', 'Інші ваші доми', 'Your other houses'),
  ('{0}, {1} materials', '{0}, матеріалів {1}', '{0}, {1} materials'),
  ('Pay {0} gold and the materials, and let the builders start? It takes {1}.', 'Заплатити {0} золота й матеріали, і нехай будівельники починають? Це триватиме {1}.', 'Pay {0} gold and the materials, and let the builders start? It takes {1}.'),
  ('Buy a house in {0} for {1} gold?', 'Купити дім у місті {0} за {1} золота?', 'Buy a house in {0} for {1} gold?'),
  ('Sell your house in {0}? You get {1} gold back, half of what you paid for it.', 'Продати ваш дім у місті {0}? Ви отримаєте {1} золота, половину того, що за нього заплатили.', 'Sell your house in {0}? You get {1} gold back, half of what you paid for it.'),
  ('Upgrade', 'Розбудова', 'Upgrade'),
  ('size|sizes', 'розмір|розміри|розмірів', 'size|sizes'),
  ('needs a better workshop', 'потрібна краща майстерня', 'needs a better workshop'),
  ('Your own workshop: +{0}. ', 'Ваша власна майстерня: +{0}. ', 'Your own workshop: +{0}. '),
  ('Homes', 'Оселі', 'Homes'),
  ('Home Street, where you can buy a house of your own (a chest and a bed), and Craftsmen''s Row, where workshops are for rent: no fee for the work.', 'Вулиця осель, де можна купити власний дім (скриня й ліжко), і Ряд ремісників, де здаються майстерні: без плати за роботу.', 'Home Street, where you can buy a house of your own (a chest and a bed), and Craftsmen''s Row, where workshops are for rent: no fee for the work.'),
  ('Alchemy Workshop', 'Алхімічна майстерня', 'Alchemy Workshop'),
  ('melee weapons, heavy and medium armor, shields', 'зброя ближнього бою, важкі й середні обладунки, щити', 'melee weapons, heavy and medium armor, shields'),
  ('bows, arrows, light armor', 'луки, стріли, легкі обладунки', 'bows, arrows, light armor'),
  ('staves, wands, robes, essences', 'посохи, жезли, мантії, есенції', 'staves, wands, robes, essences'),
  ('rings, pendants, artifacts', 'персні, підвіски, артефакти', 'rings, pendants, artifacts'),
  ('ingots, planks, leather, tools, bags', 'зливки, дошки, шкіра, інструменти, сумки', 'ingots, planks, leather, tools, bags'),
  ('salves, potions, oils, flasks', 'мазі, зілля, олії, фляги', 'salves, potions, oils, flasks'),
  ('Only {0} of {1} found room.', 'Місце знайшлося лише для {0} з {1}.', 'Only {0} of {1} found room.'),
  ('A Door of Your Own', 'Власні двері', 'A Door of Your Own'),
  ('You can buy a house. Every city of the world has a new section, Homes, and on Home Street Petra Lockett sells you a cottage for 3,000 gold. One house in each city, and every further one costs twice as much as the one before. A house has no upkeep.', 'Ви можете купити дім. У кожному місті світу з''явився новий квартал, Оселі, і на Вулиці осель Петра Локетт продасть вам хатину за 3 000 золота. Один дім у кожному місті, і кожен наступний удвічі дорожчий за попередній. Дім не потребує утримання.', 'You can buy a house. Every city of the world has a new section, Homes, and on Home Street Petra Lockett sells you a cottage for 3,000 gold. One house in each city, and every further one costs twice as much as the one before. A house has no upkeep.'),
  ('Your house has a chest for items and materials. What lies in it takes no room in your bag and cannot be sold or dismantled by mistake. It stays in that city.', 'У вашому домі є скриня для предметів і матеріалів. Те, що в ній лежить, не займає місця в сумці, і його не можна випадково продати чи розібрати. Скриня лишається в тому місті.', 'Your house has a chest for items and materials. What lies in it takes no room in your bag and cannot be sold or dismantled by mistake. It stays in that city.'),
  ('Your house has a bed. Sleep in it and you have full health and mana at once, and for 12 hours you are Rested: 10% to 20% more XP from fights (Auto-Battle too), gathering and crafting.', 'У вашому домі є ліжко. Поспіть у ньому, і ви одразу матимете все здоров''я й усю ману, а на 12 годин ще й Відпочинок: від 10% до 20% більше досвіду за бої (автобій теж), збирання й ремесло.', 'Your house has a bed. Sleep in it and you have full health and mana at once, and for 12 hours you are Rested: 10% to 20% more XP from fights (Auto-Battle too), gathering and crafting.'),
  ('A house grows in five sizes, from the cottage to the great house. A bigger one takes gold, planks, ingots and some time, and gives you a bigger chest and a better bed.', 'Дім росте в п''ять розмірів, від хатини до великої садиби. Більший коштує золота, дощок, зливків і трохи часу, зате дає більшу скриню й краще ліжко.', 'A house grows in five sizes, from the cottage to the great house. A bigger one takes gold, planks, ingots and some time, and gives you a bigger chest and a better bed.'),
  ('You can rent a workshop of your own. On Craftsmen''s Row, next to Home Street, six workshops are for rent by the day, the week or the month. While the rent is paid, you pay no fee for the work there, tempering included, however much you make.', 'Ви можете орендувати власну майстерню. У Ряду ремісників, поруч із Вулицею осель, здаються шість майстерень: на день, на тиждень або на місяць. Поки оренда сплачена, ви не платите за роботу там, і за гарт теж, скільки б ви не робили.', 'You can rent a workshop of your own. On Craftsmen''s Row, next to Home Street, six workshops are for rent by the day, the week or the month. While the rent is paid, you pay no fee for the work there, tempering included, however much you make.'),
  ('Your own workshop has five grades, up to a masterwork workshop. Each grade makes better patterns possible, gives the pieces more quality and lets you work faster. With a house in the same city you pay half the rent.', 'Власна майстерня має п''ять класів, аж до майстерні шедеврів. Кожен клас відкриває кращі креслення, дає виробам більше якості й пришвидшує роботу. З домом у тому самому місті ви платите половину оренди.', 'Your own workshop has five grades, up to a masterwork workshop. Each grade makes better patterns possible, gives the pieces more quality and lets you work faster. With a house in the same city you pay half the rent.'),
  ('If you forget the rent, the workshop closes, but nothing is lost: pay again and it opens as you left it.', 'Якщо забути про оренду, майстерня зачиниться, але нічого не пропаде: заплатіть знову, і вона відчиниться такою, якою ви її лишили.', 'If you forget the rent, the workshop closes, but nothing is lost: pay again and it opens as you left it.'),
  ('The city''s own workshops stay as they are.', 'Міські майстерні лишаються, як були.', 'The city''s own workshops stay as they are.'),
  ('The guide has two new pages under Cities: Your own house, and Your own workshop.', 'У посібнику дві нові сторінки в розділі «Міста»: «Власний дім» і «Власна майстерня».', 'The guide has two new pages under Cities: Your own house, and Your own workshop.'),
  ('The builders start on your house in {0}. It is going to be a {1}.', 'Будівельники беруться за ваш дім у місті {0}. Новий розмір: {1}.', 'The builders start on your house in {0}. It is going to be a {1}.'),
  ('You buy a house in {0} for {1} gold. The key is yours.', 'Ви купуєте дім у місті {0} за {1} золота. Ключ ваш.', 'You buy a house in {0} for {1} gold. The key is yours.'),
  ('You pay {0} gold of rent for your {1} in {2} (days: {3}).', 'Ви платите {0} золота оренди: {1}, місто {2} (днів: {3}).', 'You pay {0} gold of rent for your {1} in {2} (days: {3}).'),
  ('You sell your house in {0} and get {1} gold back.', 'Ви продаєте свій дім у місті {0} й отримуєте {1} золота.', 'You sell your house in {0} and get {1} gold back.'),
  ('You sleep in your own bed. For {0} hours you learn {1}% more from fights and work.', 'Ви спите у власному ліжку. Протягом {0} годин ви вчитеся на {1}% краще в боях і в роботі.', 'You sleep in your own bed. For {0} hours you learn {1}% more from fights and work.'),
  ('Your {0} in {1} is a {2} now.', '{0}, місто {1}: тепер це {2}.', 'Your {0} in {1} is a {2} now.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.36.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (15)
with t(k, uk, src) as (values
  ('e_home_bad_items', 'Це не можна покласти в скриню (одягнене, з рунами або вже немає): {0}', 'These cannot go into the chest (worn, holding runes or gone): {0}'),
  ('e_home_biggest', 'Більшим дім уже не стане', 'A house does not get bigger than this'),
  ('e_home_building', 'Будівельники ще працюють', 'The builders are still at work'),
  ('e_home_chest_goods', 'Скриня вміщує {0} одиниць матеріалів, і вона повна', 'The chest holds {0} units of materials, and it is full'),
  ('e_home_chest_items', 'Скриня вміщує {0} предметів. У більшому домі й скриня більша', 'The chest holds {0} items. A bigger house has a bigger chest'),
  ('e_home_gold', 'Для цього потрібно {0} золота. У вас {1}', 'You need {0} gold for this. You have {1}'),
  ('e_home_have', 'У вас уже є тут дім', 'You already have a house here'),
  ('e_home_no_street', 'Тут немає домів на продаж', 'There are no houses for sale here'),
  ('e_home_none', 'У вас немає тут дому', 'You have no house here'),
  ('e_home_not_empty', 'Спершу звільніть скриню', 'Empty the chest first'),
  ('e_shop_ahead', 'Оренду можна сплатити щонайбільше на {0} днів наперед', 'The rent can be paid {0} days ahead at most'),
  ('e_shop_best', 'Кращої майстерні не буває', 'This workshop is as good as they get'),
  ('e_shop_closed', 'Спершу сплатіть оренду цієї майстерні', 'Pay the rent of this workshop first'),
  ('e_shop_grade', 'Ваша майстерня ще не годиться для цього креслення', 'Your workshop is not good enough for this pattern yet'),
  ('e_shop_unknown', 'Такої майстерні немає', 'No such workshop')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.36.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (19)
with t(k, uk, src) as (values
  ('Cottage', 'Хатина', 'Cottage'),
  ('Town house', 'Міський дім', 'Town house'),
  ('Stone house', 'Кам''яний дім', 'Stone house'),
  ('Manor', 'Маєток', 'Manor'),
  ('Great house', 'Велика садиба', 'Great house'),
  ('One room, one bed, one chest. The door closes, and that is most of what a house is for.', 'Одна кімната, одне ліжко, одна скриня. Двері зачиняються, а більшого від дому майже й не треба.', 'One room, one bed, one chest. The door closes, and that is most of what a house is for.'),
  ('Two floors and a proper stair. The neighbours have stopped counting your boots.', 'Два поверхи й справжні сходи. Сусіди вже не лічать ваших чобіт.', 'Two floors and a proper stair. The neighbours have stopped counting your boots.'),
  ('Thick walls, a cellar door, and a chimney that draws. Rain is something that happens to other people.', 'Товсті стіни, двері до льоху й димар, що тягне. Дощ тепер іде лише в інших.', 'Thick walls, a cellar door, and a chimney that draws. Rain is something that happens to other people.'),
  ('A gate, a hall and more windows than you have looked out of. Letters arrive with your name spelled right.', 'Брама, зала і більше вікон, ніж ви встигли у них визирнути. Листи приходять із вашим ім''ям без помилок.', 'A gate, a hall and more windows than you have looked out of. Letters arrive with your name spelled right.'),
  ('People give directions by it. Somewhere on the second floor there is a room nobody has found a use for.', 'За ним люди пояснюють дорогу. Десь на другому поверсі є кімната, якій ніхто не знайшов ужитку.', 'People give directions by it. Somewhere on the second floor there is a room nobody has found a use for.'),
  ('Bare workshop', 'Порожня майстерня', 'Bare workshop'),
  ('Good workshop', 'Добра майстерня', 'Good workshop'),
  ('Fine workshop', 'Чудова майстерня', 'Fine workshop'),
  ('Great workshop', 'Велика майстерня', 'Great workshop'),
  ('Masterwork workshop', 'Майстерня шедеврів', 'Masterwork workshop'),
  ('Home Street', 'Вулиця осель', 'Home Street'),
  ('Craftsmen''s Row', 'Ряд ремісників', 'Craftsmen''s Row'),
  ('A row of doors, and a clerk with a ring of keys. Buy a house here: a chest for what you do not want to carry, and a bed that is yours.', 'Ряд дверей і писарка з низкою ключів. Тут можна купити дім: скриню для того, чого не хочеться носити, і ліжко, яке ваше.', 'A row of doors, and a clerk with a ring of keys. Buy a house here: a chest for what you do not want to carry, and a bed that is yours.'),
  ('Six kinds of workshop with the shutters down. Pay the rent and the benches are yours: nobody asks a fee for the work.', 'Шість різних майстерень з опущеними віконницями. Платіть оренду, і верстати ваші: плати за роботу ніхто не просить.', 'Six kinds of workshop with the shutters down. Pay the rent and the benches are yours: nobody asks a fee for the work.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.36.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
