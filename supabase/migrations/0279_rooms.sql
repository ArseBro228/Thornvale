-- v0.37.0 "Room by Room" (Arsen, 2026-12-23, chose "Rooms and guests" for the houses of 0275).
-- A house has room for one to six rooms, by its size. Five kinds, three levels each: the Kitchen (better and faster cooking at home), the Garden (plant herbs and
-- vegetables, pick them hours later), the Study (work teaches more while Rested), the Trophy hall (heads of beaten bosses: fights teach more while Rested) and the
-- Cellar (a bigger chest). A house gives comfort and time, never strength in fights. The Guest room comes with the guests. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Content: how many rooms fit, the kinds, their levels, what grows in a garden
-- ---------------------------------------------------------------------------------------------------------------
alter table public.home_sizes add column if not exists rooms int not null default 1;
update public.home_sizes z set rooms = v.n from (values (1, 1), (2, 2), (3, 3), (4, 5), (5, 6)) v(size, n) where v.size = z.size and z.rooms <> v.n;

create table if not exists public.home_room_kinds (
  kind text primary key,
  name text not null,
  blurb text not null,
  sort int not null default 0
);
insert into public.home_room_kinds (kind, name, blurb, sort) values
  ('cellar', 'Cellar', 'Cool, dry and deeper than it looks. The chest goes on down there.', 1),
  ('kitchen', 'Kitchen', 'A stove of your own, and nobody looks into the pot before it is done.', 2),
  ('garden', 'Garden', 'One in, a basketful out, if you remember to come back.', 3),
  ('study', 'Study', 'A desk, a lamp and a shelf of other people''s mistakes.', 4),
  ('trophies', 'Trophy hall', 'Every head on the wall is a story, and you sleep better under it.', 5)
on conflict (kind) do update set name = excluded.name, blurb = excluded.blurb, sort = excluded.sort;

create table if not exists public.home_room_levels (
  kind text not null references public.home_room_kinds (kind),
  level int not null check (level between 1 and 20),
  need_size int not null default 1,   -- the size of the house this level fits into
  gold bigint not null,
  mats jsonb not null default '{}'::jsonb,
  build_secs int not null,
  fx jsonb not null,                  -- what the room does, see home_room()
  primary key (kind, level)
);
insert into public.home_room_levels (kind, level, need_size, gold, mats, build_secs, fx) values
  ('cellar',   1, 1,  2000, '{"plank_2": 50, "ingot_2": 15}',               600, '{"items": 20, "goods": 5000}'),
  ('cellar',   2, 2, 10000, '{"plank_4": 90, "ingot_4": 30}',              3600, '{"items": 50, "goods": 15000}'),
  ('cellar',   3, 4, 45000, '{"plank_7": 120, "ingot_7": 50}',            14400, '{"items": 100, "goods": 40000}'),
  ('kitchen',  1, 1,  2000, '{"plank_2": 30, "ingot_2": 30}',               600, '{"q": 0.08, "burn": 0.30, "speed": 0.15}'),
  ('kitchen',  2, 2, 12000, '{"plank_4": 50, "ingot_4": 60}',              3600, '{"q": 0.15, "burn": 0.55, "speed": 0.30}'),
  ('kitchen',  3, 4, 50000, '{"plank_7": 70, "ingot_7": 90}',             14400, '{"q": 0.25, "burn": 0.80, "speed": 0.50}'),
  ('garden',   1, 1,  1500, '{"plank_2": 40, "leather_2": 10}',             600, '{"beds": 2, "tier": 3, "units": 8}'),
  ('garden',   2, 2,  9000, '{"plank_4": 80, "leather_4": 20}',            3600, '{"beds": 4, "tier": 7, "units": 10}'),
  ('garden',   3, 4, 40000, '{"plank_7": 120, "leather_7": 30}',          14400, '{"beds": 6, "tier": 15, "units": 12}'),
  ('study',    1, 1,  2500, '{"plank_2": 40, "leather_2": 20}',             600, '{"work": 0.10}'),
  ('study',    2, 2, 14000, '{"plank_4": 80, "leather_4": 40}',            3600, '{"work": 0.20}'),
  ('study',    3, 4, 60000, '{"plank_7": 100, "leather_7": 60}',          14400, '{"work": 0.30}'),
  ('trophies', 1, 1,  2500, '{"plank_2": 40, "ingot_2": 20}',               600, '{"places": 3}'),
  ('trophies', 2, 2, 14000, '{"plank_4": 80, "ingot_4": 40}',              3600, '{"places": 6}'),
  ('trophies', 3, 4, 60000, '{"plank_7": 110, "ingot_7": 60}',            14400, '{"places": 12}')
on conflict (kind, level) do update set need_size = excluded.need_size, gold = excluded.gold, mats = excluded.mats, build_secs = excluded.build_secs, fx = excluded.fx;

-- What can be planted: the herbs up to hero level 70 and everything of the kitchen that grows in the ground. Not what a cow, a hen or a mill gives, and not the herbs
-- of the lands beyond level 70 (tiers 16 to 18): those take a party to find, and one of them must not become a basketful at home.
create table if not exists public.home_plants (resource_id text primary key references public.resources (id) on delete cascade);
insert into public.home_plants (resource_id)
select r.id from public.resources r left join public.ingredients i on i.id = r.id
 where (r.kind = 'herb' or i.source = 'herbs') and r.tier <= 15
    or r.id in ('ing_barley', 'ing_turnips', 'ing_oats', 'ing_onions', 'ing_cabbage', 'ing_carrots', 'ing_leeks', 'ing_rye', 'ing_pumpkin', 'ing_red_beans', 'ing_bog_potatoes',
                'ing_millet', 'ing_cradle_beans', 'ing_thorn_wheat')
on conflict do nothing;

insert into public.combat_tune (key, val) values
  ('garden_hours', 4),         -- a plant takes this many hours,
  ('garden_hours_tier', 1),    -- and this many more for every tier (on the old scale of ten, see tier_pow())
  ('garden_xp', 0.5),          -- Herbalism for a plant from one's own bed, as a part of what a wild one teaches
  ('trophy_xp', 0.01)          -- XP from fights while Rested, for every trophy on the wall
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What heroes own
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.home_rooms (
  home_id bigint not null references public.homes (id) on delete cascade,
  kind text not null references public.home_room_kinds (kind),
  level int not null default 1,
  ready_at timestamptz,               -- while it is in the future the builders are at work, and the room is still one level lower
  paid bigint not null default 0,     -- gold put into it so far; it is in homes.paid too
  primary key (home_id, kind)
);
create table if not exists public.home_beds (
  home_id bigint not null references public.homes (id) on delete cascade,
  bed int not null,
  resource_id text not null references public.resources (id),
  qty int not null check (qty > 0),   -- what is on it, or still on it
  planted_at timestamptz not null default now(),
  ready_at timestamptz not null,
  primary key (home_id, bed)
);
create table if not exists public.home_trophies (
  home_id bigint not null references public.homes (id) on delete cascade,
  monster_id text not null references public.monsters (id) on delete cascade,
  hung_at timestamptz not null default now(),
  primary key (home_id, monster_id)
);
alter table public.home_room_kinds enable row level security;
alter table public.home_room_levels enable row level security;
alter table public.home_plants enable row level security;
alter table public.home_rooms enable row level security;
alter table public.home_beds enable row level security;
alter table public.home_trophies enable row level security;
revoke all on public.home_room_kinds, public.home_room_levels, public.home_plants, public.home_rooms, public.home_beds, public.home_trophies from public, anon, authenticated;

alter table public.characters add column if not exists rested_work numeric;    -- more XP from work than rested_pct alone (a Study)
alter table public.characters add column if not exists rested_fight numeric;   -- more XP from fights than rested_pct alone (trophies)

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Helpers (closed to players)
-- ---------------------------------------------------------------------------------------------------------------
-- What a room of a house does now; null without one. While the builders are at work it is still the old one.
create or replace function public.home_room(p_home bigint, p_kind text) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select l.fx from public.home_rooms r join public.home_room_levels l on l.kind = r.kind and l.level = r.level - (r.ready_at is not null and r.ready_at > now())::int
   where r.home_id = p_home and r.kind = p_kind
$$;

-- One pair of hands for a house: they work on the house or on one of its rooms.
create or replace function public.home_builders(h public.homes) returns boolean language sql stable security definer set search_path to 'public' as $$
  select coalesce(h.ready_at > now(), false) or exists (select 1 from public.home_rooms where home_id = h.id and ready_at > now())
$$;

-- What the chest holds, with the Cellar.
create or replace function public.home_space(h public.homes) returns public.home_sizes language plpgsql stable security definer set search_path to 'public' as $$
declare z public.home_sizes; fx jsonb := public.home_room(h.id, 'cellar');
begin
  select * into z from public.home_sizes where size = public.home_size(h);
  z.items := z.items + coalesce((fx ->> 'items')::int, 0);
  z.goods := z.goods + coalesce((fx ->> 'goods')::int, 0);
  return z;
end $$;

-- What the hero's own Kitchen adds while they stand at home in Home Street (0 anywhere else).
create or replace function public.home_kitchen(cid uuid, k text) returns numeric language sql stable security definer set search_path to 'public' as $$
  select coalesce((select (public.home_room(h.id, 'kitchen') ->> k)::numeric
                     from public.characters c
                     join public.city_spots s on s.id = c.city_spot and s.city = c.location and s.kind = 'homes'
                     join public.homes h on h.owner_id = c.id and h.city = c.location
                    where c.id = cid), 0)
$$;

create or replace function public.rested_work_x(cid uuid, t timestamptz) returns numeric language sql stable security definer set search_path to 'public' as $$
  select 1 + coalesce((select c.rested_pct + coalesce(c.rested_work, 0) from public.characters c where c.id = cid and c.rested_since <= t and c.rested_until > t), 0)
$$;
create or replace function public.rested_fight_x(cid uuid, t timestamptz) returns numeric language sql stable security definer set search_path to 'public' as $$
  select 1 + coalesce((select c.rested_pct + coalesce(c.rested_fight, 0) from public.characters c where c.id = cid and c.rested_since <= t and c.rested_until > t), 0)
$$;

create or replace function public.home_grow_secs(p_tier int) returns integer language sql stable security definer set search_path to 'public' as $$
  select round(3600 * (public.ct('garden_hours') + public.ct('garden_hours_tier') * public.tier_pow(p_tier)))::int
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Building and tearing down
-- ---------------------------------------------------------------------------------------------------------------
-- A new room, or the next level of one that is there.
create or replace function public.home_room_build(p_kind text) returns integer language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('homes'); h public.homes := public.home_mine(c); r public.home_rooms; l public.home_room_levels; k public.home_room_kinds; room int;
begin
  select * into k from public.home_room_kinds where kind = p_kind;
  if k.kind is null then raise exception 'No such room' using detail = public.err_ev('e_room_unknown', '[]'::jsonb); end if;
  if public.home_builders(h) then raise exception 'The builders are still at work' using detail = public.err_ev('e_home_building', '[]'::jsonb); end if;
  select * into r from public.home_rooms where home_id = h.id and kind = p_kind;
  select * into l from public.home_room_levels where kind = p_kind and level = coalesce(r.level, 0) + 1;
  if l.kind is null then raise exception 'This room does not get better than this' using detail = public.err_ev('e_room_best', '[]'::jsonb); end if;
  if l.need_size > h.size then
    raise exception 'This needs a bigger house: %', (select name from public.home_sizes where size = l.need_size)
      using detail = public.err_ev('e_room_house', jsonb_build_array((select name from public.home_sizes where size = l.need_size)));
  end if;
  if r.kind is null then
    select rooms into room from public.home_sizes where size = h.size;
    if (select count(*) from public.home_rooms where home_id = h.id) >= room then
      raise exception 'There is no space for another room in this house' using detail = public.err_ev('e_room_full', '[]'::jsonb);
    end if;
  end if;
  perform public.home_pay(c, l.gold, l.mats);
  insert into public.home_rooms (home_id, kind, level, ready_at, paid) values (h.id, p_kind, l.level, now() + make_interval(secs => l.build_secs), l.gold)
  on conflict (home_id, kind) do update set level = excluded.level, ready_at = excluded.ready_at, paid = home_rooms.paid + excluded.paid;
  update public.homes set paid = paid + l.gold where id = h.id;
  perform public.write_log(c.id, 'info', format('The builders start in your house in %s: %s, level %s.', (select name from public.zones where id = c.location), k.name, l.level));
  return l.level;
end $$;

-- Makes space for another room. Half of the gold comes back, as for a whole house.
create or replace function public.home_room_remove(p_kind text) returns bigint language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('homes'); h public.homes := public.home_mine(c); r public.home_rooms; z public.home_sizes; back bigint;
begin
  if public.home_builders(h) then raise exception 'The builders are still at work' using detail = public.err_ev('e_home_building', '[]'::jsonb); end if;
  select * into r from public.home_rooms where home_id = h.id and kind = p_kind;
  if r.kind is null then raise exception 'There is no such room in this house' using detail = public.err_ev('e_room_none', '[]'::jsonb); end if;
  if p_kind = 'cellar' then
    select * into z from public.home_sizes where size = h.size;
    if (select count(*) from public.home_items where home_id = h.id) > z.items or coalesce((select sum(qty) from public.home_goods where home_id = h.id), 0) > z.goods then
      raise exception 'Without the cellar the chest holds only % items and % units of materials. Take some out first', z.items, z.goods
        using detail = public.err_ev('e_room_cellar_full', jsonb_build_array(z.items, z.goods));
    end if;
  elsif p_kind = 'garden' then
    delete from public.home_beds where home_id = h.id;
  elsif p_kind = 'trophies' then
    delete from public.home_trophies where home_id = h.id;
  end if;
  back := floor(r.paid * public.ct('home_refund'))::bigint;
  delete from public.home_rooms where home_id = h.id and kind = p_kind;
  update public.homes set paid = paid - r.paid where id = h.id;
  update public.characters set gold = least(2000000000, gold::bigint + back)::int where id = c.id;
  perform public.write_log(c.id, 'info', format('The %s of your house in %s is gone. You get %s gold back.', (select name from public.home_room_kinds where kind = p_kind),
                           (select name from public.zones where id = c.location), back));
  return back;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 5. The Garden
-- ---------------------------------------------------------------------------------------------------------------
-- Plants up to `p_beds` free beds with one kind. Each bed takes one of the plant, from the bag or the chest.
create or replace function public.home_plant(p_plant text, p_beds int default 1) returns integer language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('homes'); h public.homes := public.home_mine(c); fx jsonb := public.home_room(h.id, 'garden'); r public.resources; free int[]; n int; need int;
begin
  if fx is null then raise exception 'There is no such room in this house' using detail = public.err_ev('e_room_none', '[]'::jsonb); end if;
  select x.* into r from public.resources x join public.home_plants p on p.resource_id = x.id where x.id = p_plant;
  if r.id is null then raise exception 'This does not grow in a garden' using detail = public.err_ev('e_garden_plant', '[]'::jsonb); end if;
  if r.tier > (fx ->> 'tier')::int then raise exception 'This needs a better garden' using detail = public.err_ev('e_garden_tier', '[]'::jsonb); end if;
  need := public.prof_need(r.tier);
  if public.prof_level(c.id, 'herbalism') < need then
    raise exception 'You need Herbalism % to grow this', need using detail = public.err_ev('e_garden_skill', jsonb_build_array(need));
  end if;
  select array_agg(b order by b) into free from generate_series(1, (fx ->> 'beds')::int) b where not exists (select 1 from public.home_beds x where x.home_id = h.id and x.bed = b);
  if free is null then raise exception 'Something grows on every bed' using detail = public.err_ev('e_garden_full', '[]'::jsonb); end if;
  n := public.home_spend(c, r.id, least(cardinality(free), greatest(1, coalesce(p_beds, 1))));
  if n = 0 then raise exception 'You need % × %', 1, r.name using detail = public.err_ev('e_need', jsonb_build_array(1, r.name)); end if;
  insert into public.home_beds (home_id, bed, resource_id, qty, ready_at)
  select h.id, free[i], r.id, (fx ->> 'units')::int, now() + make_interval(secs => public.home_grow_secs(r.tier)) from generate_series(1, n) i;
  return n;
end $$;

-- Picks everything that is ripe: into the Resource Bag, the rest into the chest, and what finds no room stays on the bed. With `p_again` one of each bed goes
-- back into the ground.
create or replace function public.home_harvest(p_again boolean default false) returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('homes'); h public.homes := public.home_mine(c); fx jsonb := public.home_room(h.id, 'garden'); z public.home_sizes := public.home_space(h);
  b record; got int; box int; keep int; lvl int := public.prof_level(c.id, 'herbalism'); xp numeric := 0; got_all jsonb := '{}'::jsonb; total int := 0; again int := 0; ripe boolean := false; k text; q int;
begin
  if fx is null then raise exception 'There is no such room in this house' using detail = public.err_ev('e_room_none', '[]'::jsonb); end if;
  for b in select x.*, r.tier, r.name from public.home_beds x join public.resources r on r.id = x.resource_id where x.home_id = h.id and x.ready_at <= now() order by x.bed loop
    ripe := true;
    keep := case when p_again and b.qty > 1 then 1 else 0 end;   -- the one that goes back into the ground
    got := least(b.qty - keep, greatest(0, public.res_cap(c.id) - public.res_used(c.id)));
    if got > 0 then perform public.res_add(c.id, b.resource_id, got); end if;
    box := least(b.qty - keep - got, greatest(0, z.goods - coalesce((select sum(g.qty) from public.home_goods g where g.home_id = h.id), 0)::int));
    if box > 0 then
      insert into public.home_goods (home_id, resource_id, qty) values (h.id, b.resource_id, box) on conflict (home_id, resource_id) do update set qty = home_goods.qty + excluded.qty;
    end if;
    got := got + box;
    continue when got = 0;
    total := total + got;
    got_all := got_all || jsonb_build_object(b.resource_id, coalesce((got_all ->> b.resource_id)::int, 0) + got);
    xp := xp + got * public.gather_xp(b.tier, lvl) * public.ct('garden_xp');
    if got < b.qty - keep then
      update public.home_beds set qty = b.qty - got where home_id = h.id and bed = b.bed;
    elsif keep = 1 then
      update public.home_beds set qty = (fx ->> 'units')::int, planted_at = now(), ready_at = now() + make_interval(secs => public.home_grow_secs(b.tier)) where home_id = h.id and bed = b.bed;
      again := again + 1;
    else
      delete from public.home_beds where home_id = h.id and bed = b.bed;
    end if;
  end loop;
  if not ripe then raise exception 'Nothing is ripe yet' using detail = public.err_ev('e_garden_unripe', '[]'::jsonb); end if;
  if total = 0 then raise exception 'Your Resource Bag is full' using detail = public.err_ev('e_resource_bag_full', '[]'::jsonb); end if;
  for k, q in select key, value::int from jsonb_each_text(got_all) loop
    perform public.write_log(c.id, 'loot', format('You pick %s × %s in your garden.', q, (select name from public.resources where id = k)));
  end loop;
  perform public.prof_gain(c.id, 'herbalism', greatest(1, round(xp))::int);
  return json_build_object('got', got_all, 'total', total, 'again', again, 'left', (select count(*) from public.home_beds where home_id = h.id and ready_at <= now()));
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 6. The Trophy hall
-- ---------------------------------------------------------------------------------------------------------------
-- The bosses this hero has beaten.
create or replace function public.home_bosses() returns json language sql stable security definer set search_path to 'public' as $$
  select coalesce(json_agg(json_build_object('id', m.id, 'name', m.name, 'level', m.level, 'kills', r.kills) order by m.level desc, m.name), '[]'::json)
    from public.my_character() c join public.monster_records r on r.character_id = c.id and r.kills > 0 join public.monsters m on m.id = r.monster_id and m.kind = 'boss'
$$;

-- Hangs the heads of beaten bosses on the wall; without a list the strongest ones that fit.
create or replace function public.home_hang(p_monsters text[] default null) returns integer language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('homes'); h public.homes := public.home_mine(c); fx jsonb := public.home_room(h.id, 'trophies'); free int; n int;
begin
  if fx is null then raise exception 'There is no such room in this house' using detail = public.err_ev('e_room_none', '[]'::jsonb); end if;
  free := (fx ->> 'places')::int - (select count(*) from public.home_trophies where home_id = h.id);
  if free <= 0 then raise exception 'Every hook on the wall is taken' using detail = public.err_ev('e_trophy_full', '[]'::jsonb); end if;
  insert into public.home_trophies (home_id, monster_id)
  select h.id, m.id from public.monster_records r join public.monsters m on m.id = r.monster_id and m.kind = 'boss'
   where r.character_id = c.id and r.kills > 0 and (p_monsters is null or m.id = any(p_monsters))
     and not exists (select 1 from public.home_trophies t where t.home_id = h.id and t.monster_id = m.id)
   order by m.level desc, m.name limit free;
  get diagnostics n = row_count;
  if n = 0 then raise exception 'You have no other boss to hang here' using detail = public.err_ev('e_trophy_none', '[]'::jsonb); end if;
  return n;
end $$;
create or replace function public.home_unhang(p_monster text) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('homes'); h public.homes := public.home_mine(c);
begin
  delete from public.home_trophies where home_id = h.id and monster_id = p_monster;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 7. The rooms at work in what 0275 and the kitchen already do
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.home_upgrade()'::regprocedure, $a$if h.ready_at > now() then$a$, $b$if public.home_builders(h) then$b$);
select pg_temp.patch('public.home_sell()'::regprocedure, $a$if h.ready_at > now() then$a$, $b$if public.home_builders(h) then$b$);
select pg_temp.patch('public.home_store(bigint[], jsonb)'::regprocedure,
  $a$  select * into z from public.home_sizes where size = public.home_size(h);$a$, $b$  z := public.home_space(h);  /* v0370: with the Cellar */$b$);

-- A sleep remembers what the Study and the trophies add.
select pg_temp.patch('public.home_sleep()'::regprocedure, $a$pct numeric; st record;$a$, $b$pct numeric; st record; w numeric; f numeric;  /* v0370 */$b$);
select pg_temp.patch('public.home_sleep()'::regprocedure,
  $a$  select cs.max_hp, cs.max_mana into st$a$,
  $b$  w := coalesce((public.home_room(h.id, 'study') ->> 'work')::numeric, 0);
  f := case when public.home_room(h.id, 'trophies') is null then 0 else (select count(*) from public.home_trophies where home_id = h.id) * public.ct('trophy_xp') end;
  select cs.max_hp, cs.max_mana into st$b$);
select pg_temp.patch('public.home_sleep()'::regprocedure, $a$rested_pct = pct
$a$, $b$rested_pct = pct, rested_work = w, rested_fight = f
$b$);
select pg_temp.patch('public.home_sleep()'::regprocedure,
  $a$  perform public.write_log(c.id, 'info', format('You sleep in your own bed. For %s hours you learn %s%% more from fights and work.', public.ct('rested_hours')::int, round(pct * 100)));$a$,
  $b$  if w + f = 0 then
    perform public.write_log(c.id, 'info', format('You sleep in your own bed. For %s hours you learn %s%% more from fights and work.', public.ct('rested_hours')::int, round(pct * 100)));
  else
    perform public.write_log(c.id, 'info', format('You sleep in your own bed. For %s hours you learn %s%% more from fights and %s%% more from work.', public.ct('rested_hours')::int, round((pct + f) * 100), round((pct + w) * 100)));
  end if;$b$);
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure, 'public.rested_x(', 'public.rested_fight_x(');
select pg_temp.patch('public.auto_sample_add(uuid, public.battles, timestamptz, timestamptz, jsonb)'::regprocedure, 'public.rested_x(', 'public.rested_fight_x(');
select pg_temp.patch('public.prof_gain(uuid, text, integer)'::regprocedure, 'public.rested_x(', 'public.rested_work_x(');

-- Cooking at home.
select pg_temp.patch('public.cook_q_base(uuid, numeric, boolean)'::regprocedure,
  $a$then public.ct('cook_kitchen_q') else 0 end$a$, $b$then public.ct('cook_kitchen_q') + public.home_kitchen(cid, 'q') /* v0370 */ else 0 end$b$);
select pg_temp.patch('public.cook_burn_at(uuid, numeric, boolean)'::regprocedure,
  $a$then public.ct('cook_kitchen_burn') else 1 end$a$, $b$then public.ct('cook_kitchen_burn') * (1 - public.home_kitchen(cid, 'burn')) /* v0370 */ else 1 end$b$);
select pg_temp.patch('public.cook_secs(uuid, numeric)'::regprocedure,
  $a$public.tool_stat(cid, 'cooking', 'speed'))), 1)$a$, $b$public.tool_stat(cid, 'cooking', 'speed'))) / (1 + public.home_kitchen(cid, 'speed')) /* v0370 */, 1)$b$);
select pg_temp.patch('public.cook_preview(jsonb, text)'::regprocedure,
  $a$'kitchen', kit,$a$, $b$'kitchen', kit, 'home', public.home_kitchen(c.id, 'q') > 0 /* v0370 */,$b$);

-- What the screen needs.
create or replace function public.home_rooms_json(h public.homes) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object(
    'rooms', coalesce((select jsonb_agg(jsonb_build_object('kind', r.kind, 'level', r.level - (r.ready_at is not null and r.ready_at > now())::int, 'ready_at', case when r.ready_at > now() then r.ready_at end, 'paid', r.paid)
                                        order by k.sort) from public.home_rooms r join public.home_room_kinds k using (kind) where r.home_id = h.id), '[]'::jsonb),
    'space', (select jsonb_build_object('items', z.items, 'goods', z.goods) from public.home_space(h) z),
    'beds', coalesce((select jsonb_agg(jsonb_build_object('bed', b.bed, 'id', b.resource_id, 'qty', b.qty, 'planted_at', b.planted_at, 'ready_at', b.ready_at) order by b.bed) from public.home_beds b where b.home_id = h.id), '[]'::jsonb),
    'trophies', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'name', m.name, 'level', m.level, 'kills', (select x.kills from public.monster_records x where x.character_id = h.owner_id and x.monster_id = m.id))
                                          order by m.level desc, m.name) from public.home_trophies t join public.monsters m on m.id = t.monster_id where t.home_id = h.id), '[]'::jsonb),
    'plants', case when public.home_room(h.id, 'garden') is not null then
      (select jsonb_agg(jsonb_build_object('id', p.resource_id, 'secs', public.home_grow_secs(r.tier), 'need', public.prof_need(r.tier)) order by r.tier, r.sort) from public.home_plants p join public.resources r on r.id = p.resource_id) end)
$$;
select pg_temp.patch('public.homes_state()'::regprocedure,
  $a$'rested', z.rested) order by z.size)$a$, $b$'rested', z.rested, 'rooms', z.rooms) order by z.size)$b$);
select pg_temp.patch('public.homes_state()'::regprocedure,
  $a$'home', case when h.id is not null then json_build_object('id', h.id,$a$, $b$'home', case when h.id is not null then json_build_object('more', public.home_rooms_json(h) /* v0370 */, 'id', h.id,$b$);
select pg_temp.patch('public.homes_state()'::regprocedure,
  $a$    'grades', (select$a$,
  $b$    'rooms', (select json_agg(json_build_object('kind', k.kind, 'name', k.name, 'blurb', k.blurb,  /* v0370 */
                 'levels', (select json_agg(json_build_object('level', l.level, 'size', l.need_size, 'gold', l.gold, 'mats', l.mats, 'secs', l.build_secs, 'fx', l.fx) order by l.level)
                              from public.home_room_levels l where l.kind = k.kind)) order by k.sort) from public.home_room_kinds k),
    'trophy_xp', public.ct('trophy_xp'),
    'grades', (select$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 8. Texts for the Localization tab, rights
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.tr_content_rows()'::regprocedure,
  $a$    union all select 'Places', name, 'City building' from public.city_facilities$a$,
  $b$    union all select 'Places', name, 'Room of a house' from public.home_room_kinds   /* v0370 */
    union all select 'Places', blurb, 'Room: ' || name from public.home_room_kinds
    union all select 'Places', name, 'City building' from public.city_facilities$b$);

revoke all on function public.home_room(bigint, text), public.home_builders(public.homes), public.home_space(public.homes), public.home_kitchen(uuid, text), public.rested_work_x(uuid, timestamptz),
  public.rested_fight_x(uuid, timestamptz), public.home_grow_secs(int), public.home_rooms_json(public.homes) from public, anon, authenticated;
revoke all on function public.home_room_build(text), public.home_room_remove(text), public.home_plant(text, int), public.home_harvest(boolean), public.home_bosses(), public.home_hang(text[]),
  public.home_unhang(text) from public, anon;
grant execute on function public.home_room_build(text), public.home_room_remove(text), public.home_plant(text, int), public.home_harvest(boolean), public.home_bosses(), public.home_hang(text[]),
  public.home_unhang(text) to authenticated;

insert into public.play_rules (fn, kind) values
  ('home_room_build', 'act'), ('home_room_remove', 'act'), ('home_plant', 'act'), ('home_harvest', 'act'), ('home_bosses', 'read'), ('home_hang', 'act'), ('home_unhang', 'act')
on conflict (fn) do update set kind = excluded.kind;

-- ---- Ukrainian (written by scripts/l10n0279/gen.mjs) ----
-- Interface, patch notes and journal lines (92)
with t(k, uk, src) as (values
  ('Rooms', 'Кімнати', 'Rooms'),
  ('You can sell a house once its chest is empty. Half of the gold you put into the house and its rooms comes back, the materials do not.', 'Дім можна продати, коли його скриня порожня. Половина золота, вкладеного в дім і його кімнати, повертається, матеріали ні.', 'You can sell a house once its chest is empty. Half of the gold you put into the house and its rooms comes back, the materials do not.'),
  ('🚪 The rooms of a house', '🚪 Кімнати дому', '🚪 The rooms of a house'),
  ('A house has space for one to five rooms, by its size. There are five kinds, each with three levels. Level 2 needs a town house, level 3 a manor.', 'У домі є місце для кімнат: від однієї до п''яти, залежно від розміру. Видів кімнат п''ять, і в кожного три рівні. Для рівня 2 потрібен міський дім, для рівня 3 маєток.', 'A house has space for one to five rooms, by its size. There are five kinds, each with three levels. Level 2 needs a town house, level 3 a manor.'),
  ('Room', 'Кімната', 'Room'),
  ('Level 2', 'Рівень 2', 'Level 2'),
  ('Cellar: a bigger chest', 'Льох: більша скриня', 'Cellar: a bigger chest'),
  ('+20 items, +5,000 materials', '+20 предметів, +5 000 матеріалів', '+20 items, +5,000 materials'),
  ('+50 items, +15,000 materials', '+50 предметів, +15 000 матеріалів', '+50 items, +15,000 materials'),
  ('+100 items, +40,000 materials', '+100 предметів, +40 000 матеріалів', '+100 items, +40,000 materials'),
  ('Kitchen: quality bonus, fewer pots burn, faster', 'Кухня: бонус до якості, менше згорілих казанів, швидше', 'Kitchen: quality bonus, fewer pots burn, faster'),
  ('Garden: beds, plants up to, harvest of a bed', 'Город: грядки, ранг рослин, урожай з грядки', 'Garden: beds, plants up to, harvest of a bed'),
  ('2, Silver, 8', '2, «Срібло», 8', '2, Silver, 8'),
  ('4, Thornheart, 10', '4, «Тернове серце», 10', '4, Thornheart, 10'),
  ('6, Vaelsteel, 12', '6, «Ваельська сталь», 12', '6, Vaelsteel, 12'),
  ('Study: XP from gathering and crafting', 'Кабінет: досвід за збирання й ремесло', 'Study: XP from gathering and crafting'),
  ('Trophy hall: hooks on the wall', 'Зала трофеїв: гаки на стіні', 'Trophy hall: hooks on the wall'),
  ('<strong>Garden:</strong> put one herb, vegetable or grain into a bed and come back when it is ripe: 5 hours for Copper, 15 hours for Vaelsteel. Herbs of tiers 16 to 18 do not grow in a garden. You need the same Herbalism skill as for picking the plant in the wild, and the harvest teaches half as much. A ripe plant waits for you as long as it takes.', '<strong>Город:</strong> посадіть на грядку одну травину, овоч чи зерно й поверніться, коли все достигне: 5 годин для рангу «Мідь», 15 годин для рангу «Ваельська сталь». Трави рангів 16-18 на городі не ростуть. Навичка травництва потрібна така сама, як для збирання цієї рослини на волі, а врожай навчає вдвічі менше. Достигла рослина чекатиме на вас скільки завгодно.', '<strong>Garden:</strong> put one herb, vegetable or grain into a bed and come back when it is ripe: 5 hours for Copper, 15 hours for Vaelsteel. Herbs of tiers 16 to 18 do not grow in a garden. You need the same Herbalism skill as for picking the plant in the wild, and the harvest teaches half as much. A ripe plant waits for you as long as it takes.'),
  ('<strong>Kitchen:</strong> its bonus counts for every pot you start on Home Street in that city.', '<strong>Кухня:</strong> її бонус діє на кожен казан, який ви ставите на Вулиці осель у цьому місті.', '<strong>Kitchen:</strong> its bonus counts for every pot you start on Home Street in that city.'),
  ('<strong>Study</strong> and <strong>Trophy hall</strong> add to the bed: what they give counts while you are Rested, from your next sleep on. Every boss you have beaten can hang on the wall, and each one gives 1% more XP from fights.', '<strong>Кабінет</strong> і <strong>Зала трофеїв</strong> доповнюють ліжко: те, що вони дають, діє під час Відпочинку, починаючи з наступного сну. На стіну можна повісити кожного переможеного боса, і кожен дає ще 1% досвіду за бої.', '<strong>Study</strong> and <strong>Trophy hall</strong> add to the bed: what they give counts while you are Rested, from your next sleep on. Every boss you have beaten can hang on the wall, and each one gives 1% more XP from fights.'),
  ('The builders do one thing at a time, the house or one of its rooms. You can take a room out to make space for another one. Half of its gold comes back.', 'Будівельники роблять щось одне: дім або одну з його кімнат. Кімнату можна прибрати, щоб звільнити місце для іншої. Половина її золота повертається.', 'The builders do one thing at a time, the house or one of its rooms. You can take a room out to make space for another one. Half of its gold comes back.'),
  ('🛏 Rested: {0}, {1} left', '🛏 Відпочинок: {0}, ще {1}', '🛏 Rested: {0}, {1} left'),
  ('A bigger house has space for more rooms: {0} from the cottage to the great house.', 'У більшому домі є місце для більшої кількості кімнат: {0}, від хатини до великої садиби.', 'A bigger house has space for more rooms: {0} from the cottage to the great house.'),
  ('The builders do one thing at a time: the house or one of its rooms. A room can be used while it is improved.', 'Будівельники роблять щось одне: дім або одну з його кімнат. Кімнатою можна користуватися, поки її покращують.', 'The builders do one thing at a time: the house or one of its rooms. A room can be used while it is improved.'),
  ('If you take a room out, half of the gold you put into it comes back.', 'Якщо прибрати кімнату, повернеться половина вкладеного в неї золота.', 'If you take a room out, half of the gold you put into it comes back.'),
  ('Level {0} of {1}', 'Рівень {0} з {1}', 'Level {0} of {1}'),
  ('The bonus counts for every pot you start here, on Home Street.', 'Бонус діє на кожен казан, який ви ставите тут, на Вулиці осель.', 'The bonus counts for every pot you start here, on Home Street.'),
  ('ripe: {0}', 'достигло: {0}', 'ripe: {0}'),
  ('empty bed', 'порожня грядка', 'empty bed'),
  ('Pick and plant again', 'Зібрати й посадити знову', 'Pick and plant again'),
  ('Pick', 'Зібрати', 'Pick'),
  ('What to plant', 'Що посадити', 'What to plant'),
  ('To plant a bed you need one of the plant: a herb, or a vegetable or grain from the Grocer. Your Herbalism ({0}) says which ones you can grow.', 'Щоб засадити грядку, потрібна одна така рослина: трава або овоч чи зерно від Бакалійника. Від вашого травництва ({0}) залежить, що ви можете вирощувати.', 'To plant a bed you need one of the plant: a herb, or a vegetable or grain from the Grocer. Your Herbalism ({0}) says which ones you can grow.'),
  ('Every bed takes one plant and gives {0}. The harvest goes into your Resource Bag, then into the chest, and teaches Herbalism.', 'На грядку йде одна рослина, а дає вона {0}. Урожай іде до вашої Торби ресурсів, потім до скрині, і навчає травництва.', 'Every bed takes one plant and gives {0}. The harvest goes into your Resource Bag, then into the chest, and teaches Herbalism.'),
  ('Lv {0} · {1}', 'Рів. {0} · {1}', 'Lv {0} · {1}'),
  ('Take it off the wall', 'Зняти зі стіни', 'Take it off the wall'),
  ('Which boss', 'Який бос', 'Which boss'),
  ('{0}, Lv {1}', '{0}, рів. {1}', '{0}, Lv {1}'),
  ('Hang', 'Повісити', 'Hang'),
  ('Hang the strongest', 'Повісити найсильніших', 'Hang the strongest'),
  ('You have no other boss to hang here. Beat more of them.', 'Більше немає босів, яких можна тут повісити. Переможіть іще когось.', 'You have no other boss to hang here. Beat more of them.'),
  ('You have not beaten a boss yet. Every one you beat can hang here.', 'Ви ще не перемогли жодного боса. Кожного переможеного можна повісити тут.', 'You have not beaten a boss yet. Every one you beat can hang here.'),
  ('{0}. The trophies count from your next sleep.', '{0}. Трофеї діють з вашого наступного сну.', '{0}. The trophies count from your next sleep.'),
  ('It counts from your next sleep in this house.', 'Діє з вашого наступного сну в цьому домі.', 'It counts from your next sleep in this house.'),
  ('The builders are at work: level {0} in {1}.', 'Будівельники працюють: рівень {0} за {1}.', 'The builders are at work: level {0} in {1}.'),
  ('Improve', 'Покращити', 'Improve'),
  ('The builders are busy.', 'Будівельники зайняті.', 'The builders are busy.'),
  ('Take this room out', 'Прибрати цю кімнату', 'Take this room out'),
  ('Take it out for {0} gold', 'Прибрати за {0} золота', 'Take it out for {0} gold'),
  ('Half of the gold you put into it. It makes space for another room.', 'Половина вкладеного в неї золота. Звільняється місце для іншої кімнати.', 'Half of the gold you put into it. It makes space for another room.'),
  ('The chest holds {0} more items and {1} more units of materials', 'Скриня вміщує ще {0} предметів і ще {1} одиниць матеріалів', 'The chest holds {0} more items and {1} more units of materials'),
  ('Cooking at home: +{0} quality bonus', 'Куховарство вдома: +{0} до бонусу якості', 'Cooking at home: +{0} quality bonus'),
  ('{0} fewer pots burn', 'Згорає на {0} менше казанів', '{0} fewer pots burn'),
  ('Plants up to {0}', 'Рослини до рангу «{0}»', 'Plants up to {0}'),
  ('Each bed gives {0}', 'Урожай з грядки: {0}', 'Each bed gives {0}'),
  ('While you are Rested: +{0} XP from gathering and crafting', 'Під час Відпочинку: +{0} досвіду за збирання й ремесло', 'While you are Rested: +{0} XP from gathering and crafting'),
  ('Each trophy: +{0} XP from fights while you are Rested', 'Кожен трофей: +{0} досвіду за бої під час Відпочинку', 'Each trophy: +{0} XP from fights while you are Rested'),
  ('It needs a bigger house: {0}.', 'Потрібен більший дім: {0}.', 'It needs a bigger house: {0}.'),
  ('There is no space for another room. A bigger house has more, or take a room out.', 'Для ще однієї кімнати немає місця. Воно є в більшому домі, або приберіть якусь кімнату.', 'There is no space for another room. A bigger house has more, or take a room out.'),
  ('Take this room out? You get {0} gold back. What grows in the garden is lost.', 'Прибрати цю кімнату? Ви отримаєте назад {0} золота. Те, що росте на городі, пропаде.', 'Take this room out? You get {0} gold back. What grows in the garden is lost.'),
  ('Take this room out? You get {0} gold back.', 'Прибрати цю кімнату? Ви отримаєте назад {0} золота.', 'Take this room out? You get {0} gold back.'),
  ('Picked: {0}.', 'Зібрано: {0}.', 'Picked: {0}.'),
  ('ripe', 'достигло', 'ripe'),
  ('not built', 'не збудовано', 'not built'),
  ('Plant {0} beds', 'Засадити грядок: {0}', 'Plant {0} beds'),
  ('Plant', 'Посадити', 'Plant'),
  ('bed|beds', 'грядка|грядки|грядок', 'bed|beds'),
  ('hook|hooks', 'гак|гаки|гаків', 'hook|hooks'),
  ('win|wins', 'перемога|перемоги|перемог', 'win|wins'),
  ('free hook|free hooks', 'вільний гак|вільні гаки|вільних гаків', 'free hook|free hooks'),
  ('Bed: +{0} XP. {1}', 'Ліжко: +{0} досвіду. {1}', 'Bed: +{0} XP. {1}'),
  ('Rested: {0}, {1} left', 'Відпочинок: {0}, ще {1}', 'Rested: {0}, {1} left'),
  ('Rooms: {0} → {1}', 'Кімнати: {0} → {1}', 'Rooms: {0} → {1}'),
  ('The builders are busy with a room.', 'Будівельники зайняті кімнатою.', 'The builders are busy with a room.'),
  ('Half of the gold you put into it and its rooms.', 'Половина золота, вкладеного в дім і його кімнати.', 'Half of the gold you put into it and its rooms.'),
  ('Sell your house in {0} with all its rooms? You get {1} gold back, half of what you paid for it.', 'Продати ваш дім у місті {0} з усіма кімнатами? Ви отримаєте назад {1} золота, половину того, що заплатили.', 'Sell your house in {0} with all its rooms? You get {1} gold back, half of what you paid for it.'),
  ('room|rooms', 'кімната|кімнати|кімнат', 'room|rooms'),
  ('· bonus of your own Kitchen', '· бонус вашої власної Кухні', '· bonus of your own Kitchen'),
  ('+{0} XP', '+{0} досвіду', '+{0} XP'),
  ('+{0} XP from fights, +{1} from work', '+{0} досвіду за бої, +{1} за роботу', '+{0} XP from fights, +{1} from work'),
  ('Room by Room', 'Кімната за кімнатою', 'Room by Room'),
  ('A house has rooms now. A cottage has space for one, a town house for two, a stone house for three, and a manor or a great house for all five. Each room has three levels.', 'Тепер у домі є кімнати. У хатині є місце для однієї, у міському домі для двох, у кам''яному для трьох, а в маєтку й великій садибі для всіх п''яти. У кожної кімнати три рівні.', 'A house has rooms now. A cottage has space for one, a town house for two, a stone house for three, and a manor or a great house for all five. Each room has three levels.'),
  ('Cellar: the chest holds more, up to 100 more items and 40,000 more units of materials.', 'Льох: скриня вміщує більше, аж до 100 предметів і 40 000 одиниць матеріалів понад звичне.', 'Cellar: the chest holds more, up to 100 more items and 40,000 more units of materials.'),
  ('Kitchen: what you cook at home gets better, burns less often and is done sooner.', 'Кухня: те, що ви готуєте вдома, виходить кращим, рідше згорає і швидше готове.', 'Kitchen: what you cook at home gets better, burns less often and is done sooner.'),
  ('Garden: put one herb, vegetable or grain into a bed, come back hours later and pick up to twelve. It teaches Herbalism, and one button picks everything and plants again.', 'Город: посадіть на грядку одну травину, овоч чи зерно, поверніться за кілька годин і зберіть до дванадцяти. Це навчає травництва, а одна кнопка збирає все й садить знову.', 'Garden: put one herb, vegetable or grain into a bed, come back hours later and pick up to twelve. It teaches Herbalism, and one button picks everything and plants again.'),
  ('Study: while you are Rested you learn up to 30% more from gathering and crafting.', 'Кабінет: під час Відпочинку ви отримуєте до 30% більше досвіду за збирання й ремесло.', 'Study: while you are Rested you learn up to 30% more from gathering and crafting.'),
  ('Trophy hall: hang up the bosses you have beaten. Each one gives 1% more XP from fights while you are Rested.', 'Зала трофеїв: розвісьте переможених босів. Кожен дає ще 1% досвіду за бої під час Відпочинку.', 'Trophy hall: hang up the bosses you have beaten. Each one gives 1% more XP from fights while you are Rested.'),
  ('The guide has a new page under Cities: The rooms of a house.', 'У довіднику є нова сторінка в розділі «Міста»: Кімнати дому.', 'The guide has a new page under Cities: The rooms of a house.'),
  ('The {0} of your house in {1} is gone. You get {2} gold back.', 'Кімнати «{0}» у вашому домі в місті {1} більше немає. Ви отримуєте назад {2} золота.', 'The {0} of your house in {1} is gone. You get {2} gold back.'),
  ('The builders start in your house in {0}: {1}, level {2}.', 'Будівельники беруться до вашого дому в місті {0}: {1}, рівень {2}.', 'The builders start in your house in {0}: {1}, level {2}.'),
  ('You pick {0} × {1} in your garden.', 'Ви зібрали на своєму городі {0} × {1}.', 'You pick {0} × {1} in your garden.'),
  ('You sleep in your own bed. For {0} hours you learn {1}% more from fights and {2}% more from work.', 'Ви спите у власному ліжку. Протягом {0} годин ви отримуєте на {1}% більше досвіду за бої і на {2}% більше за роботу.', 'You sleep in your own bed. For {0} hours you learn {1}% more from fights and {2}% more from work.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.37.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (13)
with t(k, uk, src) as (values
  ('e_garden_full', 'На кожній грядці щось росте', 'Something grows on every bed'),
  ('e_garden_plant', 'Це на городі не росте', 'This does not grow in a garden'),
  ('e_garden_skill', 'Щоб це вирощувати, потрібне травництво {0}', 'You need Herbalism {0} to grow this'),
  ('e_garden_tier', 'Для цього потрібен кращий город', 'This needs a better garden'),
  ('e_garden_unripe', 'Ще нічого не достигло', 'Nothing is ripe yet'),
  ('e_room_best', 'Кращою ця кімната вже не стане', 'This room does not get better than this'),
  ('e_room_cellar_full', 'Без льоху скриня вміщує лише {0} предметів і {1} одиниць матеріалів. Спершу заберіть зайве', 'Without the cellar the chest holds only {0} items and {1} units of materials. Take some out first'),
  ('e_room_full', 'У цьому домі немає місця для ще однієї кімнати', 'There is no space for another room in this house'),
  ('e_room_house', 'Для цього потрібен більший дім: {0}', 'This needs a bigger house: {0}'),
  ('e_room_none', 'У цьому домі немає такої кімнати', 'There is no such room in this house'),
  ('e_room_unknown', 'Такої кімнати немає', 'No such room'),
  ('e_trophy_full', 'Усі гаки на стіні зайняті', 'Every hook on the wall is taken'),
  ('e_trophy_none', 'Більше немає босів, яких можна тут повісити', 'You have no other boss to hang here')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.37.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (10)
with t(k, uk, src) as (values
  ('Cellar', 'Льох', 'Cellar'),
  ('Kitchen', 'Кухня', 'Kitchen'),
  ('Garden', 'Город', 'Garden'),
  ('Study', 'Кабінет', 'Study'),
  ('Trophy hall', 'Зала трофеїв', 'Trophy hall'),
  ('Cool, dry and deeper than it looks. The chest goes on down there.', 'Прохолодно, сухо й глибше, ніж здається. Скриня тут має продовження.', 'Cool, dry and deeper than it looks. The chest goes on down there.'),
  ('A stove of your own, and nobody looks into the pot before it is done.', 'Власна піч, і ніхто не зазирає в казан завчасу.', 'A stove of your own, and nobody looks into the pot before it is done.'),
  ('One in, a basketful out, if you remember to come back.', 'Одну посадив, цілий кошик зібрав, якщо не забув повернутися.', 'One in, a basketful out, if you remember to come back.'),
  ('A desk, a lamp and a shelf of other people''s mistakes.', 'Стіл, лампа й полиця чужих помилок.', 'A desk, a lamp and a shelf of other people''s mistakes.'),
  ('Every head on the wall is a story, and you sleep better under it.', 'Кожна голова на стіні має свою історію, і спиться під ними краще.', 'Every head on the wall is a story, and you sleep better under it.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.37.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
