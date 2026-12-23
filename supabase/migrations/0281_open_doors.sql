-- v0.37.3 "Open Doors" (Arsen, 2026-12-23, chose "Rooms and guests" for the houses of 0275; this is the last part of it).
-- A house can be shown to others: friends, the guild or everybody. Guests see its rooms and trophies, write a line in the guest book and sleep in the Guest room,
-- and every city lists its finest houses. A workshop can be opened too: others work in it at its grade and pay the owner, who sets the price. A guild can build
-- Home Street in its own city. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Content and what heroes own
-- ---------------------------------------------------------------------------------------------------------------
insert into public.home_room_kinds (kind, name, blurb, sort) values
  ('guests', 'Guest room', 'Clean sheets, a jug of water, and a door that closes from the inside.', 6)
on conflict (kind) do update set name = excluded.name, blurb = excluded.blurb, sort = excluded.sort;
insert into public.home_room_levels (kind, level, need_size, gold, mats, build_secs, fx) values
  ('guests', 1, 1,  2000, '{"plank_2": 40, "leather_2": 15}',    600, '{"rest": 0.08, "guests": 2}'),
  ('guests', 2, 2, 12000, '{"plank_4": 80, "leather_4": 30}',   3600, '{"rest": 0.12, "guests": 4}'),
  ('guests', 3, 4, 50000, '{"plank_7": 110, "leather_7": 50}', 14400, '{"rest": 0.16, "guests": 8}')
on conflict (kind, level) do update set need_size = excluded.need_size, gold = excluded.gold, mats = excluded.mats, build_secs = excluded.build_secs, fx = excluded.fx;

insert into public.combat_tune (key, val) values
  ('home_guild_part', 0.2),    -- the part of the gold paid for houses and rooms in a guild's city that goes into the city's stash
  ('guest_hours', 20)          -- a bed in a Guest room is free again after this many hours
on conflict (key) do nothing;

-- Who may come in: nobody, friends, guild (and friends), all.
alter table public.homes add column if not exists door text not null default 'friends' check (door in ('nobody', 'friends', 'guild', 'all'));
alter table public.home_shops add column if not exists open_to text not null default 'nobody' check (open_to in ('nobody', 'friends', 'guild', 'all'));
alter table public.home_shops add column if not exists open_pct numeric not null default 0.5 check (open_pct between 0 and 2);   -- what the owner asks, as a part of the city's fee
alter table public.home_shops add column if not exists till bigint not null default 0 check (till >= 0);                         -- gold of others that waits for the owner
alter table public.home_shops add column if not exists earned bigint not null default 0;                                         -- all of it so far
alter table public.characters add column if not exists shop_host uuid references public.characters (id) on delete set null;      -- in whose workshops the hero is, on Craftsmen's Row

create table if not exists public.home_book (
  id bigint generated always as identity primary key,
  home_id bigint not null references public.homes (id) on delete cascade,
  guest_id uuid not null references public.characters (id) on delete cascade,
  author text not null,
  body text not null,
  created_at timestamptz not null default now(),
  unique (home_id, guest_id)          -- one line for every guest; a new one takes its place
);
create table if not exists public.home_sleeps (
  home_id bigint not null references public.homes (id) on delete cascade,
  guest_id uuid not null references public.characters (id) on delete cascade,
  at timestamptz not null default now(),
  primary key (home_id, guest_id)
);
create index if not exists home_shops_open on public.home_shops (city) where open_to <> 'nobody';
alter table public.home_book enable row level security;
alter table public.home_sleeps enable row level security;
revoke all on public.home_book, public.home_sleeps from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Helpers (closed to players)
-- ---------------------------------------------------------------------------------------------------------------
-- Does this owner's door, set to `p_to`, let the hero in?
create or replace function public.lets_in(p_owner uuid, p_to text, cid uuid) returns boolean language sql stable security definer set search_path to 'public' as $$
  select p_owner = cid or (p_to <> 'nobody'
     and not exists (select 1 from public.hero_blocks where owner = p_owner and blocked = cid)
     and (p_to = 'all' or exists (select 1 from public.friends where owner = p_owner and friend = cid)
          or p_to = 'guild' and exists (select 1 from public.guild_members a join public.guild_members b on b.guild_id = a.guild_id where a.character_id = p_owner and b.character_id = cid)))
$$;

-- What makes a house fine: its size, its rooms, the trophies on the wall, and guests who wrote in the book or slept there within the last month.
create or replace function public.home_renown(h public.homes) returns integer language sql stable security definer set search_path to 'public' as $$
  select (10 * public.home_size(h)
          + 5 * coalesce((select sum(r.level - (r.ready_at is not null and r.ready_at > now())::int) from public.home_rooms r where r.home_id = h.id), 0)
          + (select count(*) from public.home_trophies t where t.home_id = h.id)
          + least(50, 2 * (select count(*) from public.home_book b where b.home_id = h.id))
          + least(30, (select count(*) from public.home_sleeps s where s.home_id = h.id and s.at > now() - interval '30 days')))::int
$$;

-- Whose workshop of this kind the hero works in, its grade, and what part of the city's fee the owner takes. No row: none. While the hero works, it is what was agreed at
-- the start: craft() writes it into the job, and craft_finish() lays it down as tv.shop_job.
create or replace function public.shop_here(cid uuid, p_station text) returns table (owner uuid, city text, grade int, pct numeric) language plpgsql stable security definer set search_path to 'public' as $$
declare j jsonb := nullif(current_setting('tv.shop_job', true), '')::jsonb; c public.characters;
begin
  if j ->> 'cid' = cid::text and j ->> 'station' = p_station then
    return query select (j ->> 'owner')::uuid, j ->> 'city', (j ->> 'grade')::int, (j ->> 'pct')::numeric;
    return;
  end if;
  select x.* into c from public.characters x join public.city_spots p on p.id = x.city_spot and p.city = x.location and p.kind = 'plots' where x.id = cid;
  if c.id is null then return; end if;
  return query
    select s.owner_id, s.city, public.shop_grade(s), case when s.owner_id = c.id then 0 else s.open_pct end
      from public.home_shops s
     where s.owner_id = coalesce(c.shop_host, c.id) and s.city = c.location and s.station = p_station and public.shop_grade(s) > 0
       and public.lets_in(s.owner_id, s.open_to, c.id);
end $$;

-- 0275 asks this for the grade of the workshop a hero stands in. A guest works at the grade of the host's.
create or replace function public.own_shop_grade(cid uuid, p_station text) returns integer language sql stable security definer set search_path to 'public' as $$
  select coalesce((select x.grade from public.shop_here(cid, p_station) x), 0)
$$;

-- The part of the fee that is paid here: all of it at the city's bench, none in one's own workshop, the host's price as a guest.
create or replace function public.shop_pct(cid uuid, p_station text) returns numeric language sql stable security definer set search_path to 'public' as $$
  select coalesce((select x.pct from public.shop_here(cid, p_station) x), 1)
$$;

-- What a guest has paid waits in the owner's till. (Never straight into the owner's purse: two heroes working for each other would wait for each other's rows.)
create or replace function public.shop_earn(cid uuid, p_station text, p_gold bigint) returns void language sql security definer set search_path to 'public' as $$
  update public.home_shops s set till = s.till + p_gold, earned = s.earned + p_gold
    from public.shop_here(cid, p_station) x
   where p_gold > 0 and x.owner <> cid and s.owner_id = x.owner and s.city = x.city and s.station = p_station
$$;

-- Leaving Craftsmen's Row is leaving the host.
create or replace function public.shop_host_leave() returns trigger language plpgsql set search_path to 'public' as $$ begin new.shop_host := null; return new; end $$;
drop trigger if exists shop_host_leave on public.characters;
create trigger shop_host_leave before update of city_spot, location on public.characters for each row
  when (new.shop_host is not null and (new.city_spot is distinct from old.city_spot or new.location is distinct from old.location)) execute function public.shop_host_leave();

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Guests
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.home_door(p_door text) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('homes'); h public.homes := public.home_mine(c);
begin
  if p_door is null or p_door not in ('nobody', 'friends', 'guild', 'all') then raise exception 'Unknown choice' using detail = public.err_ev('e_door_choice', '[]'::jsonb); end if;
  update public.homes set door = p_door where id = h.id;
end $$;

-- The houses in this city that are open to the hero: the ten finest, and those of friends and guild.
create or replace function public.home_street() returns json language plpgsql stable security definer set search_path to 'public' as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then return null; end if;
  return (
    with open as materialized (
      select h.id, x.name as owner, x.level, public.home_size(h) as size, public.home_renown(h) as renown,
             exists (select 1 from public.friends f where f.owner = c.id and f.friend = h.owner_id)
             or exists (select 1 from public.guild_members a join public.guild_members b on b.guild_id = a.guild_id where a.character_id = h.owner_id and b.character_id = c.id) as close,
             h.owner_id = c.id as mine
        from public.homes h join public.characters x on x.id = h.owner_id
       where h.city = c.location and (public.lets_in(h.owner_id, h.door, c.id) and h.door <> 'nobody'))
    select json_build_object('city', c.location,
      'all', (select count(*) from public.homes where city = c.location),
      'finest', coalesce((select json_agg(to_jsonb(t) order by t.renown desc, t.id) from (select * from open order by renown desc, id limit 10) t), '[]'::json),
      'close', coalesce((select json_agg(to_jsonb(t) order by t.owner) from (select * from open where close and not mine order by owner limit 60) t), '[]'::json)));
end $$;

-- The hero looks at a house whose door is open to them, or at their own as guests see it.
create or replace function public.home_look(p_home bigint) returns json language plpgsql stable security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); h public.homes; fx jsonb;
begin
  select * into h from public.homes where id = p_home and city = c.location;
  if h.id is null or not public.lets_in(h.owner_id, h.door, c.id) then raise exception 'This door is closed' using detail = public.err_ev('e_door_closed', '[]'::jsonb); end if;
  fx := public.home_room(h.id, 'guests');
  return json_build_object('id', h.id, 'city', h.city, 'mine', h.owner_id = c.id, 'size', public.home_size(h), 'renown', public.home_renown(h), 'since', h.bought_at,
    'owner', (select json_build_object('id', x.id, 'name', x.name, 'level', x.level, 'class', x.class, 'guild', (select g.name from public.guild_members m join public.guilds g on g.id = m.guild_id where m.character_id = x.id))
                from public.characters x where x.id = h.owner_id),
    'rooms', coalesce((select json_agg(json_build_object('kind', r.kind, 'level', r.level - (r.ready_at is not null and r.ready_at > now())::int) order by k.sort)
                         from public.home_rooms r join public.home_room_kinds k using (kind) where r.home_id = h.id and not (r.level = 1 and coalesce(r.ready_at > now(), false))), '[]'::json),
    'trophies', public.home_rooms_json(h) -> 'trophies',
    'guests', case when fx is not null then json_build_object('rest', fx -> 'rest', 'beds', fx -> 'guests',
      'taken', (select count(*) from public.home_sleeps s where s.home_id = h.id and s.guest_id <> c.id and s.at > now() - make_interval(hours => public.ct('guest_hours')::int)),
      'mine', exists (select 1 from public.home_sleeps s where s.home_id = h.id and s.guest_id = c.id and s.at > now() - make_interval(hours => public.ct('guest_hours')::int))) end,
    'book', public.home_book_json(h.id, c.id));
end $$;
create or replace function public.home_book_json(p_home bigint, cid uuid) returns json language sql stable security definer set search_path to 'public' as $$
  select coalesce(json_agg(json_build_object('id', b.id, 'author', b.author, 'body', b.body, 'at', b.created_at, 'mine', b.guest_id = cid) order by b.id desc), '[]'::json)
    from (select * from public.home_book where home_id = p_home order by id desc limit 50) b
$$;

-- A guest at the door: the house, if it is open to them.
create or replace function public.home_guest(c public.characters, p_home bigint) returns public.homes language plpgsql stable security definer set search_path to 'public' as $$
declare h public.homes;
begin
  select * into h from public.homes where id = p_home and city = c.location;
  if h.id is null or not public.lets_in(h.owner_id, h.door, c.id) then raise exception 'This door is closed' using detail = public.err_ev('e_door_closed', '[]'::jsonb); end if;
  if h.owner_id = c.id then raise exception 'This is your own house' using detail = public.err_ev('e_door_own', '[]'::jsonb); end if;
  return h;
end $$;

-- One line in the guest book. The same manners as in the chats: length, pace, mutes and the word filter.
create or replace function public.home_sign(p_home bigint, p_body text) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('homes'); h public.homes := public.home_guest(c, p_home); b text := btrim(regexp_replace(coalesce(p_body, ''), '\s+', ' ', 'g')); fresh boolean;
begin
  if b = '' or char_length(b) > 140 then raise exception 'A line in the guest book has 1 to 140 characters' using detail = public.err_ev('e_book_length', '[]'::jsonb); end if;
  perform public.chat_gate(c, 'book');
  if c.last_chat_at is not null and now() - c.last_chat_at < interval '2 seconds' then raise exception 'Slow down a little' using detail = public.err_ev('e_slow_down_little', '[]'::jsonb); end if;
  update public.characters set last_chat_at = now() where id = c.id;
  delete from public.home_book where home_id = h.id and guest_id = c.id;
  fresh := not found;
  insert into public.home_book (home_id, guest_id, author, body) values (h.id, c.id, c.name, public.chat_clean(b));
  delete from public.home_book where home_id = h.id and id < coalesce((select id from public.home_book where home_id = h.id order by id desc offset 199 limit 1), 0);
  if fresh then perform public.write_log(h.owner_id, 'info', format('%s left a line in the guest book of your house in %s.', c.name, (select name from public.zones where id = h.city))); end if;
end $$;

-- The owner of the house, or whoever wrote the line, takes it out of the book.
create or replace function public.home_unsign(p_id bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character();
begin
  delete from public.home_book b using public.homes h where b.id = p_id and h.id = b.home_id and (b.guest_id = c.id or h.owner_id = c.id);
  if not found then raise exception 'That message is gone' using detail = public.err_ev('e_report_message_gone', '[]'::jsonb); end if;
end $$;

-- A night in the Guest room: health, mana and Rested, as in a bed of one's own, but with what the Guest room gives.
create or replace function public.home_guest_sleep(p_home bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('homes'); h public.homes := public.home_guest(c, p_home); fx jsonb := public.home_room(h.id, 'guests'); pct numeric; st record; hrs interval := make_interval(hours => public.ct('guest_hours')::int); better boolean;
begin
  if fx is null then raise exception 'There is no such room in this house' using detail = public.err_ev('e_room_none', '[]'::jsonb); end if;
  perform 1 from public.homes where id = h.id for update;
  if (select count(*) from public.home_sleeps s where s.home_id = h.id and s.guest_id <> c.id and s.at > now() - hrs) >= (fx ->> 'guests')::int then
    raise exception 'Every bed in the Guest room is taken today' using detail = public.err_ev('e_guest_full', '[]'::jsonb);
  end if;
  pct := (fx ->> 'rest')::numeric;
  select cs.max_hp, cs.max_mana into st from public.char_stats(c.id) cs;
  update public.characters set hp = st.max_hp, hp_updated_at = now(), mana = st.max_mana, mana_updated_at = now() where id = c.id;
  -- A better rest from one's own bed stays: a night as a guest never makes anything worse.
  better := coalesce(c.rested_until > now() and coalesce(c.rested_pct, 0) + greatest(coalesce(c.rested_work, 0), coalesce(c.rested_fight, 0)) > pct, false);
  if not better then
    update public.characters set rested_since = now(), rested_until = now() + make_interval(hours => public.ct('rested_hours')::int), rested_pct = pct, rested_work = 0, rested_fight = 0 where id = c.id;
  end if;
  if not exists (select 1 from public.home_sleeps s where s.home_id = h.id and s.guest_id = c.id and s.at > now() - hrs) then
    insert into public.home_sleeps (home_id, guest_id) values (h.id, c.id) on conflict (home_id, guest_id) do update set at = now();
    perform public.write_log(h.owner_id, 'info', format('%s slept in the Guest room of your house in %s.', c.name, (select name from public.zones where id = h.city)));
  end if;
  if better then perform public.write_log(c.id, 'info', format('You sleep in the Guest room of %s. You are still better rested from your own bed.', (select name from public.characters where id = h.owner_id)));
  else perform public.write_log(c.id, 'info', format('You sleep in the Guest room of %s. For %s hours you learn %s%% more from fights and work.', (select name from public.characters where id = h.owner_id), public.ct('rested_hours')::int, round(pct * 100)));
  end if;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Workshops open to others
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.shop_open(p_station text, p_to text, p_pct numeric) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('plots');
begin
  if p_to is null or p_to not in ('nobody', 'friends', 'guild', 'all') or p_pct is null or p_pct not between 0 and 2 then raise exception 'Unknown choice' using detail = public.err_ev('e_door_choice', '[]'::jsonb); end if;
  update public.home_shops set open_to = p_to, open_pct = round(p_pct, 2) where owner_id = c.id and city = c.location and station = p_station and grade > 0;
  if not found then raise exception 'You have no workshop of this kind here' using detail = public.err_ev('e_shop_none', '[]'::jsonb); end if;
end $$;

-- Takes the gold that guests have paid in this city.
create or replace function public.shop_till() returns bigint language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('plots'); g bigint;
begin
  with t as (select station, till from public.home_shops where owner_id = c.id and city = c.location and till > 0 for update),
       u as (update public.home_shops s set till = 0 from t where s.owner_id = c.id and s.city = c.location and s.station = t.station)
  select coalesce(sum(till), 0) into g from t;
  if g = 0 then raise exception 'There is no gold in the till' using detail = public.err_ev('e_till_empty', '[]'::jsonb); end if;
  update public.characters set gold = least(2000000000, gold::bigint + g)::int where id = c.id;
  perform public.write_log(c.id, 'loot', format('You take %s gold out of the till of your workshops in %s.', g, (select name from public.zones where id = c.location)));
  return g;
end $$;

-- The workshops of other heroes in this city that are open to the hero, the best first.
create or replace function public.shops_open() returns json language sql stable security definer set search_path to 'public' as $$
  select coalesce(json_agg(json_build_object('owner', t.owner_id, 'name', t.name, 'station', t.station, 'grade', t.g, 'pct', t.open_pct) order by t.g desc, t.open_pct, t.name), '[]'::json)
    from (select s.owner_id, x.name, s.station, public.shop_grade(s) as g, s.open_pct
            from public.my_character() c join public.home_shops s on s.city = c.location and s.open_to <> 'nobody' and s.owner_id <> c.id join public.characters x on x.id = s.owner_id
           where public.shop_grade(s) > 0 and public.lets_in(s.owner_id, s.open_to, c.id)
           order by 4 desc, s.open_pct, x.name limit 120) t
$$;

-- Goes into another hero's workshops, or (null) back out to one's own.
create or replace function public.shop_enter(p_owner uuid) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.home_require('plots');
begin
  if p_owner is not null and p_owner <> c.id and not exists (select 1 from public.home_shops s where s.owner_id = p_owner and s.city = c.location and public.shop_grade(s) > 0 and s.open_to <> 'nobody' and public.lets_in(s.owner_id, s.open_to, c.id)) then
    raise exception 'This door is closed' using detail = public.err_ev('e_door_closed', '[]'::jsonb);
  end if;
  update public.characters set shop_host = nullif(p_owner, c.id) where id = c.id;
end $$;

-- The terms of the work are agreed when it starts.
select pg_temp.patch('public.craft(text, integer)'::regprocedure,
  $a$'prof', r.prof, 'spot', c.city_spot),$a$,
  $b$'prof', r.prof, 'spot', c.city_spot,
           'shop', (select jsonb_build_object('cid', c.id, 'station', r.station, 'owner', x.owner, 'city', x.city, 'grade', x.grade, 'pct', x.pct) from public.shop_here(c.id, r.station) x) /* v0373 */),$b$);
select pg_temp.patch('public.craft_finish(uuid, boolean)'::regprocedure,
  $a$      made := public.craft_now(j ->> 'recipe', done);
$a$,
  $b$      perform set_config('tv.shop_job', coalesce(nullif(j -> 'shop', 'null'::jsonb)::text, ''), true);   -- v0373
      made := public.craft_now(j ->> 'recipe', done);
      perform set_config('tv.shop_job', '', true);
$b$);

-- The price of the host, and into the till with it.
select pg_temp.patch('public.craft_untaxed(text, integer)'::regprocedure,
  $a$gold1 := case when shop.grade is null then ceil(r.gold * cm * (1 - fee))::bigint else 0 end;  /* v0365 */$a$,
  $b$gold1 := ceil(r.gold * cm * (1 - fee) * public.shop_pct(c.id, r.station))::bigint;  /* v0365, v0373: none in one's own workshop, the host's price as a guest */$b$);
select pg_temp.patch('public.craft_untaxed(text, integer)'::regprocedure,
  $a$  update public.characters set gold = gold - gold1 * n where id = c.id;
$a$,
  $b$  update public.characters set gold = gold - gold1 * n where id = c.id;
  perform public.shop_earn(c.id, r.station, gold1 * n);  /* v0373 */
$b$);
select pg_temp.patch('public.temper_item(bigint, text, text)'::regprocedure,
  $a$    fee := 0;
$a$,
  $b$    fee := ceil(fee * public.shop_pct(c.id, p_station))::int;  /* v0373 */
$b$);
select pg_temp.patch('public.temper_item(bigint, text, text)'::regprocedure,
  $a$  update public.characters set gold = gold - fee where id = c.id;
$a$,
  $b$  update public.characters set gold = gold - fee where id = c.id;
  perform public.shop_earn(c.id, p_station, fee);  /* v0373 */
$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Homes in the cities of guilds
-- ---------------------------------------------------------------------------------------------------------------
insert into public.city_facilities (id, name, kind, npc, area, x, y, blurb, leader, cost, res, inv_pop, inv_stab, sort, build_secs, needs)
select 'homes', 'Home Street', 'homes', 'petra', 'town', 12, 40,
       'A row of doors, and a clerk with a ring of keys. Buy a house here: a chest for what you do not want to carry, and a bed that is yours.',
       false, 10000, '{"plank_2": 120, "ingot_2": 40, "leather_2": 20}'::jsonb, null, null, 24, 2700, null
on conflict (id) do update set name = excluded.name, kind = excluded.kind, npc = excluded.npc, area = excluded.area, x = excluded.x, y = excluded.y, blurb = excluded.blurb,
  leader = excluded.leader, cost = excluded.cost, res = excluded.res, sort = excluded.sort, build_secs = excluded.build_secs;

-- Craftsmen's Row comes with Home Street.
create or replace function public.homes_spot_added() returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
  select regexp_replace(new.id, '_homes$', '_plots'), new.city, p.name, p.kind, p.npc, 'town', new.x, new.y + 12, p.blurb, new.sort + 1
    from public.city_spots p where p.kind = 'plots' order by p.id limit 1
  on conflict (id) do nothing;
  return new;
end $$;
drop trigger if exists homes_spot_added on public.city_spots;
create trigger homes_spot_added after insert on public.city_spots for each row when (new.kind = 'homes' and new.id ~ '^c[0-9]+_homes$') execute function public.homes_spot_added();

-- When a guild's city falls or loses its Home Street, nobody loses anything: every house moves, with its chest and its rooms, to the nearest city of the world where its owner
-- has none yet, and so does every workshop.
create or replace function public.homes_spot_gone() returns trigger language plpgsql security definer set search_path to 'public' as $$
declare h record; s record; dest text; here public.regions; was text := (select name from public.zones where id = old.city);
begin
  select r.* into here from public.zones z join public.regions r on r.id = z.region where z.id = old.city;
  if old.kind = 'homes' then
    update public.characters set city_spot = null where city_spot = regexp_replace(old.id, '_homes$', '_plots');
    update public.characters set walk_to = null where walk_to = regexp_replace(old.id, '_homes$', '_plots');
    delete from public.city_spots where id = regexp_replace(old.id, '_homes$', '_plots') and id <> old.id;
    for h in select id, owner_id from public.homes where city = old.city loop
      select z.id into dest from public.zones z join public.regions r on r.id = z.region
       where z.city and z.settlement is null and exists (select 1 from public.city_spots p where p.city = z.id and p.kind = 'homes')
         and not exists (select 1 from public.homes x where x.owner_id = h.owner_id and x.city = z.id)
       order by (r.x - here.x) ^ 2 + (r.y - here.y) ^ 2, z.id limit 1;
      continue when dest is null;
      update public.homes set city = dest where id = h.id;
      perform public.write_log(h.owner_id, 'info', format('There is no Home Street in %s any more. Your house now stands in %s, with everything in it.', was, (select name from public.zones where id = dest)));
    end loop;
  else
    for s in select owner_id, station from public.home_shops where city = old.city loop
      select z.id into dest from public.zones z join public.regions r on r.id = z.region
       where z.city and z.settlement is null and exists (select 1 from public.city_spots p where p.city = z.id and p.kind = 'plots')
         and not exists (select 1 from public.home_shops x where x.owner_id = s.owner_id and x.city = z.id and x.station = s.station)
       order by (r.x - here.x) ^ 2 + (r.y - here.y) ^ 2, z.id limit 1;
      continue when dest is null;
      update public.home_shops set city = dest where owner_id = s.owner_id and city = old.city and station = s.station;
      perform public.write_log(s.owner_id, 'info', format('There is no Craftsmen''s Row in %s any more. Your %s now stands in %s.', was, public.station_name(s.station), (select name from public.zones where id = dest)));
    end loop;
  end if;
  return old;
end $$;
drop trigger if exists homes_spot_gone on public.city_spots;
create trigger homes_spot_gone after delete on public.city_spots for each row when (old.kind in ('homes', 'plots')) execute function public.homes_spot_gone();

-- A part of what heroes pay for houses and rooms in a guild's city goes to the city.
select pg_temp.patch('public.home_pay(public.characters, bigint, jsonb)'::regprocedure,
  $a$  update public.characters set gold = gold - p_gold where id = c.id;
$a$,
  $b$  update public.characters set gold = gold - p_gold where id = c.id;
  update public.settlements set stash = stash + floor(p_gold * public.ct('home_guild_part'))::bigint where zone = c.location and type = 'city' and p_gold > 0;  /* v0373 */
$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 6. Moderation: a line in a guest book can be reported, deleted and purged like a line in a chat
-- ---------------------------------------------------------------------------------------------------------------
alter table public.chat_reports drop constraint if exists chat_reports_channel_check;
alter table public.chat_reports add constraint chat_reports_channel_check check (channel in ('global', 'guild', 'party', 'place', 'book'));
select pg_temp.patch('public.report_chat(text, bigint, text)'::regprocedure,
  $a$     where m.id = p_id and m.zone = c.location;
$a$,
  $b$     where m.id = p_id and m.zone = c.location;
  elsif p_channel = 'book' then  /* v0373 */
    select b.guest_id as character_id, b.author, b.body, b.created_at, 'player'::text as kind into r from public.home_book b join public.homes h on h.id = b.home_id
     where b.id = p_id and h.city = c.location and public.lets_in(h.owner_id, h.door, c.id);
$b$);
select pg_temp.patch('public.chat_drop(text, bigint[])'::regprocedure,
  $a$    delete from public.place_chat where id = any(p_ids);
    get diagnostics n = row_count;
$a$,
  $b$    delete from public.place_chat where id = any(p_ids);
    get diagnostics n = row_count;
  elsif p_channel = 'book' then  /* v0373 */
    delete from public.home_book where id = any(p_ids);
    get diagnostics n = row_count;
$b$);
select pg_temp.patch('public.chat_purge(uuid, integer)'::regprocedure,
  $a$  return n;
$a$,
  $b$  n := n + public.chat_drop('book', array(select id from public.home_book where guest_id = p_char and created_at >= since));  /* v0373 */
  return n;
$b$);
select pg_temp.patch('public.admin_mod_delete(text, bigint)'::regprocedure,
  $a$into r from public.place_chat where id = p_id;
$a$,
  $b$into r from public.place_chat where id = p_id;
  elsif p_channel = 'book' then select guest_id as character_id, author, body into r from public.home_book where id = p_id;  /* v0373 */
$b$);
select pg_temp.patch('public.admin_mod_hero(uuid)'::regprocedure,
  $a$from public.place_chat where character_id = c.id and kind = 'player' order by id desc limit 40)
$a$,
  $b$from public.place_chat where character_id = c.id and kind = 'player' order by id desc limit 40)
        union all
        (select 'book', id, body, created_at from public.home_book where guest_id = c.id order by id desc limit 40)  /* v0373 */
$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 7. What the screen needs, texts, rights
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.homes_state()'::regprocedure,
  $a$'home', case when h.id is not null then json_build_object('more',$a$,
  $b$'home', case when h.id is not null then json_build_object('door', h.door, 'renown', public.home_renown(h), 'book', public.home_book_json(h.id, c.id) /* v0373 */, 'more',$b$);
select pg_temp.patch('public.homes_state()'::regprocedure,
  $a$then s.ready_at end, 'brought', s.brought))$a$,
  $b$then s.ready_at end, 'brought', s.brought, 'open_to', s.open_to, 'pct', s.open_pct, 'till', s.till, 'earned', s.earned /* v0373 */))$b$);
select pg_temp.patch('public.homes_state()'::regprocedure,
  $a$then s.ready_at end) order by s.since)$a$,
  $b$then s.ready_at end, 'till', s.till) order by s.since)$b$);
select pg_temp.patch('public.homes_state()'::regprocedure,
  $a$    'grades', (select$a$,
  $b$    'host', case when c.shop_host is not null and kind = 'plots' then (select json_build_object('id', x.id, 'name', x.name,  /* v0373 */
                 'shops', coalesce((select json_agg(json_build_object('station', s.station, 'grade', public.shop_grade(s), 'pct', s.open_pct) order by s.station)
                                      from public.home_shops s where s.owner_id = x.id and s.city = c.location and public.shop_grade(s) > 0 and s.open_to <> 'nobody' and public.lets_in(s.owner_id, s.open_to, c.id)), '[]'::json))
                 from public.characters x where x.id = c.shop_host) end,
    'grades', (select$b$);

revoke all on function public.lets_in(uuid, text, uuid), public.home_renown(public.homes), public.shop_here(uuid, text), public.own_shop_grade(uuid, text), public.shop_pct(uuid, text),
  public.shop_earn(uuid, text, bigint), public.shop_host_leave(), public.home_book_json(bigint, uuid), public.home_guest(public.characters, bigint), public.homes_spot_added(), public.homes_spot_gone()
  from public, anon, authenticated;
revoke all on function public.home_door(text), public.home_street(), public.home_look(bigint), public.home_sign(bigint, text), public.home_unsign(bigint), public.home_guest_sleep(bigint),
  public.shop_open(text, text, numeric), public.shop_till(), public.shops_open(), public.shop_enter(uuid) from public, anon;
grant execute on function public.home_door(text), public.home_street(), public.home_look(bigint), public.home_sign(bigint, text), public.home_unsign(bigint), public.home_guest_sleep(bigint),
  public.shop_open(text, text, numeric), public.shop_till(), public.shops_open(), public.shop_enter(uuid) to authenticated;

-- ---- Ukrainian (written by scripts/l10n0281/gen.mjs) ----
-- Interface, patch notes and journal lines (95)
with t(k, uk, src) as (values
  ('📍 Location', '📍 Місце', '📍 Location'),
  ('📖 Guest book', '📖 Книга гостей', '📖 Guest book'),
  ('You pay:', 'Ви платите:', 'You pay:'),
  ('The door is closed now.', 'Двері тепер зачинені.', 'The door is closed now.'),
  ('← Leave', '← Вийти', '← Leave'),
  ('The price is fixed when you start the work. The gold goes to {0}.', 'Ціна не змінюється, щойно ви почали роботу. Золото отримує {0}.', 'The price is fixed when you start the work. The gold goes to {0}.'),
  ('Craftsmen''s Row', 'Ряд ремісників', 'Craftsmen''s Row'),
  ('Workshops of other heroes', 'Майстерні інших героїв', 'Workshops of other heroes'),
  ('Here you work at another hero''s bench, with the bonuses of its grade. You bring your own materials and skill, and pay the owner''s price in place of the city''s fee.', 'Тут ви працюєте за верстатом іншого героя, з бонусами його класу. Ви приносите власні матеріали та вміння й платите ціну господаря замість міської плати.', 'Here you work at another hero''s bench, with the bonuses of its grade. You bring your own materials and skill, and pay the owner''s price in place of the city''s fee.'),
  ('You leave by walking away, or with the Leave button.', 'Щоб піти, просто відійдіть або натисніть «Вийти».', 'You leave by walking away, or with the Leave button.'),
  ('Jory looks along the row…', 'Джорі оглядає ряд…', 'Jory looks along the row…'),
  ('No workshop in this city is open to you.', 'Жодна майстерня в цьому місті для вас не відчинена.', 'No workshop in this city is open to you.'),
  ('Go in', 'Увійти', 'Go in'),
  ('In the till:', 'У касі:', 'In the till:'),
  ('Take it', 'Забрати', 'Take it'),
  ('Open to others', 'Відчинено для інших', 'Open to others'),
  ('Who may work here', 'Хто може тут працювати', 'Who may work here'),
  ('Guests bring their own materials and work with the bonuses of your workshop. Their gold goes into your till here, and you can work at the same time.', 'Гості приносять власні матеріали й працюють із бонусами вашої майстерні. Їхнє золото йде до вашої каси тут, і ви можете працювати в той самий час.', 'Guests bring their own materials and work with the bonuses of your workshop. Their gold goes into your till here, and you can work at the same time.'),
  ('Guests have paid {0} gold here so far.', 'Гості вже заплатили тут {0} золота.', 'Guests have paid {0} gold here so far.'),
  ('{0} gold in the till', '{0} золота в касі', '{0} gold in the till'),
  ('The workshops of {0}', 'Майстерні героя {0}', 'The workshops of {0}'),
  ('Your workshops', 'Ваші майстерні', 'Your workshops'),
  ('Gold in the till', 'Золото в касі', 'Gold in the till'),
  ('Of other heroes', 'Інших героїв', 'Of other heroes'),
  ('Take this line out of the book', 'Прибрати цей рядок із книги', 'Take this line out of the book'),
  ('Report this line', 'Поскаржитися на цей рядок', 'Report this line'),
  ('Every city of the world has a section called <strong>Homes</strong>. On <strong>Home Street</strong> Petra Lockett sells you a house. Hearthmoor has none (nobody comes back to the isle). A guild city has it once its guild has built Home Street.', 'У кожному місті світу є квартал <strong>Оселі</strong>. На <strong>Вулиці осель</strong> Петра Локетт продає вам дім. У Гартмурі домів немає (на острів ніхто не повертається). У місті гільдії вони з''являються, коли гільдія збудує Вулицю осель.', 'Every city of the world has a section called <strong>Homes</strong>. On <strong>Home Street</strong> Petra Lockett sells you a house. Hearthmoor has none (nobody comes back to the isle). A guild city has it once its guild has built Home Street.'),
  ('A house has space for one to five rooms, by its size. There are six kinds, each with three levels. Level 2 needs a town house, level 3 a manor.', 'У домі є місце для кімнат: від однієї до п''яти, залежно від розміру. Видів кімнат шість, і в кожного три рівні. Для рівня 2 потрібен міський дім, для рівня 3 маєток.', 'A house has space for one to five rooms, by its size. There are six kinds, each with three levels. Level 2 needs a town house, level 3 a manor.'),
  ('Guest room: guests a day, their XP while Rested', 'Гостьова кімната: гостей на день, їхній досвід у стані «Відпочинок»', 'Guest room: guests a day, their XP while Rested'),
  ('📖 Guests and other houses', '📖 Гості та інші доми', '📖 Guests and other houses'),
  ('You decide who may come into your house: nobody, your friends, your friends and your guild, or everybody (Home Street, Your house, <strong>Guests</strong>). A new house is open to your friends. Heroes you have blocked always stay outside.', 'Ви вирішуєте, хто може зайти до вашого дому: ніхто, друзі, друзі та гільдія чи всі (Вулиця осель, Ваш дім, <strong>Гості</strong>). Новий дім відчинений для друзів. Заблоковані герої завжди лишаються надворі.', 'You decide who may come into your house: nobody, your friends, your friends and your guild, or everybody (Home Street, Your house, <strong>Guests</strong>). A new house is open to your friends. Heroes you have blocked always stay outside.'),
  ('Guests see your rooms, your trophies and your guest book. They never see your chest and cannot take anything.', 'Гості бачать ваші кімнати, трофеї та книгу гостей. Скрині вони не бачать і нічого не можуть забрати.', 'Guests see your rooms, your trophies and your guest book. They never see your chest and cannot take anything.'),
  ('<strong>Other houses</strong> on Home Street lists the houses of your friends and your guild, and the ten finest houses of the city that are open to you. You need no house of your own to visit.', '<strong>Інші доми</strong> на Вулиці осель показують доми друзів і гільдії та десять найкращих домів міста, відчинених для вас. Щоб ходити в гості, власний дім не потрібен.', '<strong>Other houses</strong> on Home Street lists the houses of your friends and your guild, and the ten finest houses of the city that are open to you. You need no house of your own to visit.'),
  ('<strong>The guest book:</strong> every guest can leave one line. The owner can take lines out, and anyone can report a bad one, as in the chats.', '<strong>Книга гостей:</strong> кожен гість може лишити один рядок. Господар може прибирати рядки, а поскаржитися на поганий може будь-хто, як у чатах.', '<strong>The guest book:</strong> every guest can leave one line. The owner can take lines out, and anyone can report a bad one, as in the chats.'),
  ('<strong>The Guest room:</strong> a guest who sleeps there gets full health and mana and is Rested, a little less than in a bed of their own. It takes 2, 4 or 8 guests a day. If you are better rested already, that stays.', '<strong>Гостьова кімната:</strong> гість, який там поспить, має повне здоров''я й ману та «Відпочинок», трохи менший, ніж у власному ліжку. Вона приймає 2, 4 або 8 гостей на день. Якщо ви вже відпочили краще, це лишається.', '<strong>The Guest room:</strong> a guest who sleeps there gets full health and mana and is Rested, a little less than in a bed of their own. It takes 2, 4 or 8 guests a day. If you are better rested already, that stays.'),
  ('<strong>✦ How fine a house is:</strong> 10 for each size, 5 for each level of a room, 1 for each trophy on the wall, 2 for each line in the guest book (up to 50) and 1 for each guest who slept there in the last 30 days (up to 30).', '<strong>✦ Наскільки дім гарний:</strong> 10 за кожен розмір, 5 за кожен рівень кімнати, 1 за кожен трофей на стіні, 2 за кожен рядок у книзі гостей (до 50) і 1 за кожного гостя, який спав там за останні 30 днів (до 30).', '<strong>✦ How fine a house is:</strong> 10 for each size, 5 for each level of a room, 1 for each trophy on the wall, 2 for each line in the guest book (up to 50) and 1 for each guest who slept there in the last 30 days (up to 30).'),
  ('<strong>In a guild city</strong> you can buy a house and build workshops too, once the guild has built Home Street. A fifth of the gold you pay for a house and its rooms there goes to the city. If the city falls, you lose nothing: your house and your workshops move to the nearest city of the world, with everything in them.', '<strong>У місті гільдії</strong> теж можна купити дім і збудувати майстерні, щойно гільдія зведе Вулицю осель. П''ята частина золота, яке ви платите там за дім і кімнати, йде місту. Якщо місто впаде, ви нічого не втратите: дім і майстерні переїдуть до найближчого міста світу з усім, що в них є.', '<strong>In a guild city</strong> you can buy a house and build workshops too, once the guild has built Home Street. A fifth of the gold you pay for a house and its rooms there goes to the city. If the city falls, you lose nothing: your house and your workshops move to the nearest city of the world, with everything in them.'),
  ('<strong>Open to others:</strong> you can let friends, your guild or everybody work in your workshop, for free or for a part of the city''s fee, up to twice as much. Guests bring their own materials and work with the bonuses of your grade. Their gold waits in your till on Craftsmen''s Row. You can work there at the same time.', '<strong>Відчинено для інших:</strong> ви можете дозволити друзям, гільдії або всім працювати у вашій майстерні, безкоштовно чи за частину міської плати, щонайбільше за подвійну. Гості приносять власні матеріали й працюють із бонусами вашого класу. Їхнє золото чекає у вашій касі в Ряду ремісників. Ви можете працювати там у той самий час.', '<strong>Open to others:</strong> you can let friends, your guild or everybody work in your workshop, for free or for a part of the city''s fee, up to twice as much. Guests bring their own materials and work with the bonuses of your grade. Their gold waits in your till on Craftsmen''s Row. You can work there at the same time.'),
  ('<strong>Of other heroes</strong> on Craftsmen''s Row lists the workshops that are open to you, with grade and price. The price is fixed when you start the work.', '<strong>Інших героїв</strong> у Ряду ремісників показує відчинені для вас майстерні з класом і ціною. Ціна не змінюється, щойно ви почали роботу.', '<strong>Of other heroes</strong> on Craftsmen''s Row lists the workshops that are open to you, with grade and price. The price is fixed when you start the work.'),
  ('What things cost: Junk Dealer 1,500 gold + 30 Birch Planks (10 min); Apothecary 3,000 + planks and herbs; Herb Garden 3,000; Toolmaker 3,500; General Workshop 4,000 + planks, copper and leather (20 min); Fletcher 4,000; Tavern 4,000; Weaponsmith and Armorer 5,000; Curio shop 6,000; Guild hall 6,000; Stables 8,000; Home Street with Craftsmen''s Row 10,000 + 120 Oak Planks, 40 Iron Ingots and 20 leather (45 min); Melee and Ranged Workshops 8,000 with Iron materials (30 min); Arcane 9,000; Jewelry 10,000; Enhancement Center 12,000 (45 min); Auction house 15,000 + 120 Oak Planks, 60 Iron Ingots and 20 Cut Quartz (45 min). The panel lists the exact materials.', 'Скільки що коштує: Лахмітник 1,500 золота + 30 березових дощок (10 хв); Аптекар 3,000 + дошки й трави; Трав''яний сад 3,000; Інструментар 3,500; Загальна майстерня 4,000 + дошки, мідь і шкіра (20 хв); Стрілороб 4,000; Таверна 4,000; Зброяр і Броняр 5,000; Крамниця дивовиж 6,000; Зала гільдії 6,000; Стайні 8,000; Вулиця осель із Рядом ремісників 10,000 + 120 дубових дощок, 40 залізних злитків і 20 шкіри (45 хв); Майстерні ближнього й дальнього бою 8,000 із матеріалами рангу «Залізо» (30 хв); Чародійна 9,000; Ювелірна 10,000; Центр покращення 12,000 (45 хв); Аукціон 15,000 + 120 дубових дощок, 60 залізних злитків і 20 огранованого кварцу (45 хв). Точний перелік матеріалів є на панелі.', 'What things cost: Junk Dealer 1,500 gold + 30 Birch Planks (10 min); Apothecary 3,000 + planks and herbs; Herb Garden 3,000; Toolmaker 3,500; General Workshop 4,000 + planks, copper and leather (20 min); Fletcher 4,000; Tavern 4,000; Weaponsmith and Armorer 5,000; Curio shop 6,000; Guild hall 6,000; Stables 8,000; Home Street with Craftsmen''s Row 10,000 + 120 Oak Planks, 40 Iron Ingots and 20 leather (45 min); Melee and Ranged Workshops 8,000 with Iron materials (30 min); Arcane 9,000; Jewelry 10,000; Enhancement Center 12,000 (45 min); Auction house 15,000 + 120 Oak Planks, 60 Iron Ingots and 20 Cut Quartz (45 min). The panel lists the exact materials.'),
  ('Who may come in is set under Guests. Every guest who slept here in the last 30 days makes the house finer.', 'Хто може зайти, вибирають на сторінці «Гості». Кожен гість, який спав тут за останні 30 днів, робить дім гарнішим.', 'Who may come in is set under Guests. Every guest who slept here in the last 30 days makes the house finer.'),
  ('A night here gives them full health and mana, and +{0} XP while Rested', 'Ніч тут дає їм повне здоров''я й ману та +{0} досвіду під час Відпочинку', 'A night here gives them full health and mana, and +{0} XP while Rested'),
  ('guest a day|guests a day', 'гість на день|гості на день|гостей на день', 'guest a day|guests a day'),
  ('Home Street', 'Вулиця осель', 'Home Street'),
  ('How fine the house is', 'Наскільки дім гарний', 'How fine the house is'),
  ('Who may come in', 'Хто може зайти', 'Who may come in'),
  ('Guests see your rooms, your trophies and the guest book, never your chest. Heroes you have blocked stay outside.', 'Гості бачать ваші кімнати, трофеї та книгу гостей, але ніколи не бачать скрині. Заблоковані герої лишаються надворі.', 'Guests see your rooms, your trophies and the guest book, never your chest. Heroes you have blocked stay outside.'),
  ('✦ says how fine a house is: its size, its rooms, the trophies on the wall and the guests. The ten finest open houses of the city are listed under Other houses.', '✦ показує, наскільки дім гарний: його розмір, кімнати, трофеї на стіні та гості. Десять найкращих відчинених домів міста є на сторінці «Інші доми».', '✦ says how fine a house is: its size, its rooms, the trophies on the wall and the guests. The ten finest open houses of the city are listed under Other houses.'),
  ('Nobody has written anything yet.', 'Ще ніхто нічого не написав.', 'Nobody has written anything yet.'),
  ('Buy a house', 'Купити дім', 'Buy a house'),
  ('Other houses', 'Інші доми', 'Other houses'),
  ('The chest', 'Скриня', 'The chest'),
  ('full', 'повно', 'full'),
  ('Guests can sleep in your Guest room.', 'Гості можуть спати у вашій гостьовій кімнаті.', 'Guests can sleep in your Guest room.'),
  ('With a Guest room (under Rooms) guests can sleep here and are Rested afterwards.', 'Із гостьовою кімнатою (сторінка «Кімнати») гості можуть тут спати й потім мають Відпочинок.', 'With a Guest room (under Rooms) guests can sleep here and are Rested afterwards.'),
  ('← Back to the street', '← Назад на вулицю', '← Back to the street'),
  ('One room, a bed and a chest. Nothing else yet.', 'Одна кімната, ліжко і скриня. Поки що більше нічого.', 'One room, a bed and a chest. Nothing else yet.'),
  ('On the wall', 'На стіні', 'On the wall'),
  ('🛏 Sleep in the Guest room', '🛏 Поспати в гостьовій кімнаті', '🛏 Sleep in the Guest room'),
  ('Every bed is taken today.', 'Сьогодні всі ліжка зайняті.', 'Every bed is taken today.'),
  ('There is room for {0}, and each is made once a day. If you are still better rested from your own bed, that stays.', 'Тут є місце на {0}, і кожне стелять раз на день. Якщо ви ще краще відпочили у власному ліжку, це лишається.', 'There is room for {0}, and each is made once a day. If you are still better rested from your own bed, that stays.'),
  ('Every guest has one line in it. If you write again, the new line takes the place of the old one. The owner can take lines out.', 'Кожен гість має в ній один рядок. Якщо написати ще раз, новий рядок замінить старий. Господар може прибирати рядки.', 'Every guest has one line in it. If you write again, the new line takes the place of the old one. The owner can take lines out.'),
  ('Write a line for {0}', 'Напишіть рядок для {0}', 'Write a line for {0}'),
  ('Your line in the guest book', 'Ваш рядок у книзі гостей', 'Your line in the guest book'),
  ('You walk along the doors…', 'Ви йдете вздовж дверей…', 'You walk along the doors…'),
  ('Friends and guild', 'Друзі та гільдія', 'Friends and guild'),
  ('The finest houses', 'Найкращі доми', 'The finest houses'),
  ('✦ says how fine a house is. It counts 10 for each size, 5 for each level of a room, 1 for each trophy on the wall, 2 for each guest who wrote in the book (up to 50) and 1 for each guest who slept there in the last 30 days (up to 30).', '✦ показує, наскільки дім гарний. Це 10 за кожен розмір, 5 за кожен рівень кімнати, 1 за кожен трофей на стіні, 2 за кожного гостя, який написав у книзі (до 50), і 1 за кожного гостя, який спав там за останні 30 днів (до 30).', '✦ says how fine a house is. It counts 10 for each size, 5 for each level of a room, 1 for each trophy on the wall, 2 for each guest who wrote in the book (up to 50) and 1 for each guest who slept there in the last 30 days (up to 30).'),
  ('Only houses with a door that is open to you are in this list.', 'У цьому списку лише ті доми, чиї двері для вас відчинені.', 'Only houses with a door that is open to you are in this list.'),
  ('No door is open to you here yet.', 'Тут для вас ще не відчинені жодні двері.', 'No door is open to you here yet.'),
  ('{0} in this city.', 'У цьому місті {0}.', '{0} in this city.'),
  ('Your house, as guests see it', 'Ваш дім очима гостей', 'Your house, as guests see it'),
  ('The house of {0}', 'Дім героя {0}', 'The house of {0}'),
  ('guest bed|guest beds', 'гостьове ліжко|гостьові ліжка|гостьових ліжок', 'guest bed|guest beds'),
  ('house|houses', 'дім|доми|домів', 'house|houses'),
  ('The workshop of {0}: +{1}. ', 'Майстерня героя {0}: +{1}. ', 'The workshop of {0}: +{1}. '),
  ('Nobody', 'Ніхто', 'Nobody'),
  ('{0} of the city''s fee', '{0} міської плати', '{0} of the city''s fee'),
  ('Open Doors', 'Відчинені двері', 'Open Doors'),
  ('Your house can have guests. You decide who may come in: nobody, your friends, your guild or everybody. Guests see your rooms, your trophies and the guest book, never your chest.', 'До вашого дому можуть приходити гості. Ви вирішуєте, хто може зайти: ніхто, друзі, гільдія чи всі. Гості бачать ваші кімнати, трофеї та книгу гостей, але ніколи не бачать скрині.', 'Your house can have guests. You decide who may come in: nobody, your friends, your guild or everybody. Guests see your rooms, your trophies and the guest book, never your chest.'),
  ('Every guest can leave one line in the guest book.', 'Кожен гість може лишити один рядок у книзі гостей.', 'Every guest can leave one line in the guest book.'),
  ('Guest room, the sixth kind of room: a guest who sleeps there gets full health and mana and learns up to 16% more for 12 hours. It takes up to 8 guests a day.', 'Гостьова кімната, шостий вид кімнат: гість, який там поспить, має повне здоров''я й ману і 12 годин отримує до 16% більше досвіду. Вона приймає до 8 гостей на день.', 'Guest room, the sixth kind of room: a guest who sleeps there gets full health and mana and learns up to 16% more for 12 hours. It takes up to 8 guests a day.'),
  ('Home Street has a second page, Other houses: the houses of your friends and your guild, and the ten finest houses of the city. Size, rooms, trophies and guests make a house fine.', 'На Вулиці осель є друга сторінка, «Інші доми»: доми ваших друзів і гільдії та десять найкращих домів міста. Дім роблять гарним розмір, кімнати, трофеї та гості.', 'Home Street has a second page, Other houses: the houses of your friends and your guild, and the ten finest houses of the city. Size, rooms, trophies and guests make a house fine.'),
  ('Your workshop can be open to others, for free or for a part of the city''s fee. They bring their own materials and work with the bonuses of your workshop, and the gold waits in your till.', 'Вашу майстерню можна відчинити для інших, безкоштовно або за частину міської плати. Вони приносять власні матеріали й працюють із бонусами вашої майстерні, а золото чекає у вашій касі.', 'Your workshop can be open to others, for free or for a part of the city''s fee. They bring their own materials and work with the bonuses of your workshop, and the gold waits in your till.'),
  ('Craftsmen''s Row shows which workshops of other heroes are open to you, with grade and price. A masterwork workshop can now serve a whole guild.', 'Ряд ремісників показує, які майстерні інших героїв відчинені для вас, з класом і ціною. Майстерня шедеврів тепер може служити цілій гільдії.', 'Craftsmen''s Row shows which workshops of other heroes are open to you, with grade and price. A masterwork workshop can now serve a whole guild.'),
  ('Guilds can build Home Street in their own cities. A fifth of the gold paid for houses and rooms there goes to the city. If the city falls, houses and workshops move to the nearest city of the world and nobody loses anything.', 'Гільдії можуть будувати Вулицю осель у власних містах. П''ята частина золота, заплаченого там за доми й кімнати, йде місту. Якщо місто впаде, доми й майстерні переїдуть до найближчого міста світу, і ніхто нічого не втратить.', 'Guilds can build Home Street in their own cities. A fifth of the gold paid for houses and rooms there goes to the city. If the city falls, houses and workshops move to the nearest city of the world and nobody loses anything.'),
  ('Your items and materials are together under The chest now.', 'Ваші предмети й матеріали тепер разом, на сторінці «Скриня».', 'Your items and materials are together under The chest now.'),
  ('The guide has a new page under Cities: Guests and other houses.', 'У довіднику є нова сторінка в розділі «Міста»: Гості та інші доми.', 'The guide has a new page under Cities: Guests and other houses.'),
  ('{0} left a line in the guest book of your house in {1}.', '{0} лишає рядок у книзі гостей вашого дому. Місто: {1}.', '{0} left a line in the guest book of your house in {1}.'),
  ('{0} slept in the Guest room of your house in {1}.', '{0} ночує в гостьовій кімнаті вашого дому. Місто: {1}.', '{0} slept in the Guest room of your house in {1}.'),
  ('There is no Craftsmen''s Row in {0} any more. Your {1} now stands in {2}.', 'Ряду ремісників у місті {0} більше немає. {1} тепер у місті {2}.', 'There is no Craftsmen''s Row in {0} any more. Your {1} now stands in {2}.'),
  ('There is no Home Street in {0} any more. Your house now stands in {1}, with everything in it.', 'Вулиці осель у місті {0} більше немає. Ваш дім тепер у місті {1}, з усім, що в ньому є.', 'There is no Home Street in {0} any more. Your house now stands in {1}, with everything in it.'),
  ('You sleep in the Guest room of {0}. For {1} hours you learn {2}% more from fights and work.', 'Ви спите в гостьовій кімнаті героя {0}. Протягом {1} годин ви вчитеся на {2}% краще в боях і в роботі.', 'You sleep in the Guest room of {0}. For {1} hours you learn {2}% more from fights and work.'),
  ('You sleep in the Guest room of {0}. You are still better rested from your own bed.', 'Ви спите в гостьовій кімнаті героя {0}. Ви все ще краще відпочили у власному ліжку.', 'You sleep in the Guest room of {0}. You are still better rested from your own bed.'),
  ('You take {0} gold out of the till of your workshops in {1}.', 'Ви забираєте {0} золота з каси своїх майстерень. Місто: {1}.', 'You take {0} gold out of the till of your workshops in {1}.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.37.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (6)
with t(k, uk, src) as (values
  ('e_book_length', 'Рядок у книзі гостей має від 1 до 140 символів', 'A line in the guest book has 1 to 140 characters'),
  ('e_door_choice', 'Такого вибору немає', 'Unknown choice'),
  ('e_door_closed', 'Ці двері зачинені', 'This door is closed'),
  ('e_door_own', 'Це ваш власний дім', 'This is your own house'),
  ('e_guest_full', 'Сьогодні в гостьовій кімнаті всі ліжка зайняті', 'Every bed in the Guest room is taken today'),
  ('e_till_empty', 'У касі немає золота', 'There is no gold in the till')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.37.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (2)
with t(k, uk, src) as (values
  ('Guest room', 'Гостьова кімната', 'Guest room'),
  ('Clean sheets, a jug of water, and a door that closes from the inside.', 'Чиста постіль, глек води й двері, що замикаються зсередини.', 'Clean sheets, a jug of water, and a door that closes from the inside.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.37.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
