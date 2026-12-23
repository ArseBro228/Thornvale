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
  $a$      perform set_config('tv.craft_aim', '', true);
$a$,
  $b$      perform set_config('tv.craft_aim', '', true); perform set_config('tv.shop_job', '', true);  /* v0365 */
$b$);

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

notify pgrst, 'reload schema';
