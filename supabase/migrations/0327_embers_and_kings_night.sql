-- The Day's Embers and the King's Night.
--
--   1. Strikes on the Briar King are told only to those who look at him (topic tv:boss, joined while the Boss page is open): one message
--      every two seconds at most, and one when he falls. boss_now() has everything the page shows, also what his fall would pay.
--   2. The Day's Embers: ten kinds of deeds, each counts once a day. Any three light the ember of the day, five embers in a week open the
--      hearth chest. Day and week are those of the Royal Court (Kyiv time).
--   3. The King's Night: one hour a week (Saturday, 20:00 to 21:00 in Kyiv) in which he falls about every six minutes. Whoever strikes ten
--      times or more gets a chest at the end, the fuller the more often he fell.
--
-- The numbers are in combat_tune (ember_*, king_*); king_mins = 0 switches the nights off. Old tabs hear nothing of the king until they are
-- loaded again. It runs in one transaction and may be run again.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val) values
  ('ember_need', 3),          -- deeds that light the ember of the day
  ('ember_week', 5),          -- embers that fill the hearth chest
  ('ember_day_w', 6),         -- what an ember pays, in fights of the hero's level
  ('ember_chest_w', 40),      -- what the hearth chest holds, in fights
  ('king_dow', 6),            -- the King's Night: day of the week (1 = Monday), hour (20.5 = half past eight) and length in minutes, Kyiv time
  ('king_from', 20),
  ('king_mins', 60),
  ('king_hits', 10),          -- strikes that earn a chest
  ('king_strikes', 12),       -- his health when he rises: so many strikes of everybody who is here
  ('king_stand', 6),          -- minutes on his feet after which he tires
  ('king_tired', 4),          -- strikes of everybody that he can still take then
  ('king_least', 1500),       -- the least health he rises with
  ('king_chest_w', 10),       -- the night chest in fights: this much, more for every fall, and never more than king_chest_max
  ('king_chest_fall', 3),
  ('king_chest_max', 40),
  ('king_piece', 0.2),        -- chance of a rare piece in it, and what every fall adds
  ('king_piece_fall', 0.1),
  ('king_cipher', 3)          -- falls from which on it holds a Guild Cipher
on conflict (key) do nothing;

-- ------------------------------------------------------------------------------------------------
-- Tables
-- ------------------------------------------------------------------------------------------------

-- One row per hero, written over and over.
create table if not exists public.hero_embers (
  character_id uuid primary key references public.characters(id) on delete cascade,
  day date not null,                          -- the day of the deeds in done
  done integer not null default 0,            -- the deeds of that day, one bit each (ember_bit)
  week date not null,                         -- the Monday of the week in days
  days integer not null default 0,            -- the days of that week whose ember is lit: Monday 1, Tuesday 2, Wednesday 4 ...
  chest date,                                 -- the week whose hearth chest was opened last
  total integer not null default 0            -- embers lit ever
);
create table if not exists public.king_nights (
  day date primary key,                       -- the court day on which it begins
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  falls integer not null default 0,
  rung_at timestamptz,                        -- the bells have told everybody
  begun_at timestamptz,                       -- the king has been fitted to those who are here
  paid_at timestamptz                         -- it is closed: the chests are given out from here on
);
create table if not exists public.king_night_hits (
  day date not null references public.king_nights(day) on delete cascade,
  character_id uuid not null references public.characters(id) on delete cascade,
  hits integer not null default 0,
  damage bigint not null default 0,
  sure boolean not null default false,        -- has had the piece that is certain for the hardest hitter
  paid jsonb,                                 -- what the chest held
  primary key (day, character_id)
);
create index if not exists king_night_hits_hero on public.king_night_hits (character_id, day desc);
create index if not exists zone_loot_item on public.zone_loot (item_id);     -- boss_drop() asks for every piece whether it is found anywhere
alter table public.hero_embers enable row level security;
alter table public.king_nights enable row level security;
alter table public.king_night_hits enable row level security;
revoke all on public.hero_embers, public.king_nights, public.king_night_hits from public, anon, authenticated;
alter table public.world_boss add column if not exists told_at timestamptz not null default 'epoch';   -- when those who look at him were told last
alter table public.boss_damage add column if not exists night integer not null default 0;               -- how many of the hits fell in a King's Night

-- What so many fights of a level are worth: as gold with everything they bring, and two thirds of the wins' XP. (plpgsql: with every answer of the
-- hero's state this is asked twice, and a function in sql that gives a row is planned anew each time: 90 microseconds instead of 9.)
create or replace function public.fights_worth(p_level integer, p_fights numeric, out gold integer, out xp integer) returns record
language plpgsql immutable set search_path to 'public' as $function$
begin
  gold := round(public.fight_income(p_level) * p_fights);
  xp := round((12 * p_level + 6) * p_fights * 2 / 3);
end $function$;
-- The same for what a fall of the king pays: the numbers of 0308, asked three times for his page.
create or replace function public.boss_pay(p_level integer, p_share numeric, out xp integer, out gold integer) returns record
language plpgsql immutable set search_path to 'public' as $function$
begin
  xp := greatest(40 + round(p_share * 2000), round((12 * p_level + 6) * (1 + 9 * p_share)));
  gold := greatest(20 + round(p_share * 800), round((1.5 * p_level + 2) * (1 + 9 * p_share)));
end $function$;

-- ------------------------------------------------------------------------------------------------
-- 1. The Day's Embers
-- ------------------------------------------------------------------------------------------------

-- The ten kinds of deeds (src/lib/deeds.ts names them for the player). Anything else is no deed.
create or replace function public.ember_bit(p_act text) returns integer language sql immutable as $function$
  select case p_act when 'bounty' then 1 when 'court' then 2 when 'ruler' then 4 when 'make' then 8 when 'cook' then 16 when 'gather' then 32
                    when 'town' then 64 when 'king' then 128 when 'company' then 256 when 'duel' then 256 when 'perk' then 512 when 'auction' then 512 else 0 end
$function$;

-- A hearth chest that is full and not opened yet.
create or replace function public.ember_waits(e public.hero_embers) returns boolean
language plpgsql stable set search_path to 'public' as $function$
begin
  return e.week is not null and bit_count(e.days::bit(7)) >= public.ct('ember_week') and e.chest is distinct from e.week;
end $function$;

-- What the hero's page shows. days and done are those of today and of this week, whatever the row still holds.
create or replace function public.embers_json(c public.characters) returns jsonb
language plpgsql stable set search_path to 'public' as $function$
declare e public.hero_embers; d date := public.court_day(); w date := public.court_key('weekly'); p record; h record;
begin
  if c.id is null or c.side is null then return null; end if;
  select * into e from public.hero_embers x where x.character_id = c.id;
  select * into p from public.fights_worth(c.level, public.ct('ember_day_w'));
  select * into h from public.fights_worth(c.level, public.ct('ember_chest_w'));
  return jsonb_build_object(
    'done', case when e.day = d then e.done else 0 end, 'need', public.ct('ember_need')::int,
    'days', case when e.week = w then e.days else 0 end, 'week', public.ct('ember_week')::int, 'today', extract(isodow from d)::int,
    'waits', public.ember_waits(e), 'opened', coalesce(e.chest = w, false),
    'pay', jsonb_build_array(p.gold, p.xp), 'chest', jsonb_build_array(h.gold, h.xp),
    'day_ends', public.court_ends('daily'), 'week_ends', public.court_ends('weekly'));
end $function$;

-- Pays the hearth chest of a week. The caller holds the hero and the row, and has seen that it is due. By itself (nobody opened it in time)
-- it opens also when the bags are full: what finds no room is paid in gold.
create or replace function public.ember_chest_pay(cid uuid, lv integer, w date) returns jsonb
language plpgsql security definer set search_path to 'public' as $function$
declare p record; it public.item_templates; tid text; inv public.inventory; id_ bigint; g int; bits text[]; got int; piece text;
begin
  update public.hero_embers set chest = w where character_id = cid;
  select * into p from public.fights_worth(lv, public.ct('ember_chest_w'));
  g := p.gold;
  tid := public.court_item(cid, lv);                                -- it rolls dice: asked once, not once per row
  select * into it from public.item_templates where id = tid;
  if it.id is not null and public.bag_used(cid) < public.bag_capacity(cid) then
    id_ := public.roll_item(cid, it.id);
    select * into inv from public.inventory where id = id_;
    piece := public.inv_name(inv, it);
  elsif it.id is not null then
    g := g + it.value;
  end if;
  got := public.res_add(cid, 'charter_1', 1);
  if got = 0 then g := g + (select value from public.resources where id = 'charter_1'); end if;
  update public.characters set gold = least(2000000000, gold::bigint + g)::int where id = cid;
  bits := array[format('%s gold', g), format('%s XP', p.xp)];
  if piece is not null then bits := bits || piece; end if;
  if got > 0 then bits := bits || format('%s %s', got, (select name from public.resources where id = 'charter_1')); end if;
  perform public.write_log(cid, 'level', format('You open the hearth chest of the week: %s.', array_to_string(bits, ', ')));
  perform public.give_xp(cid, p.xp);
  return jsonb_build_object('gold', g, 'xp', p.xp, 'item', piece, 'cipher', got);
end $function$;

-- A hero did something. It answers nothing and refuses nothing: whatever the hero did goes on as if it were not here.
create or replace function public.ember_do(cid uuid, p_act text) returns void
language plpgsql security definer set search_path to 'public' as $function$
declare b int := public.ember_bit(p_act); d date := public.court_day(); w date; e public.hero_embers; lv int; p record; today int;
begin
  if b = 0 or exists (select 1 from public.hero_embers h where h.character_id = cid and h.day = d and h.done & b <> 0) then return; end if;   -- the usual case: one look by key
  select c.level into lv from public.characters c where c.id = cid and c.side is not null for no key update;   -- one deed of a hero after another
  if lv is null or exists (select 1 from public.lab_bots l where l.character_id = cid) then return; end if;
  w := public.court_key('weekly');
  insert into public.hero_embers (character_id, day, week) values (cid, d, w) on conflict (character_id) do nothing;
  select * into e from public.hero_embers h where h.character_id = cid for update;
  d := greatest(d, e.day); w := greatest(w, e.week);                -- a request from before midnight that had to wait for one from after it
  if e.week < w then
    if public.ember_waits(e) then perform public.ember_chest_pay(cid, lv, e.week); end if;     -- nobody opened it: the first deed of the new week does
    e.week := w; e.days := 0;
  end if;
  if e.day < d then e.day := d; e.done := 0; end if;
  e.done := e.done | b;
  today := 1 << (extract(isodow from d)::int - 1);
  if bit_count(e.done::bit(16)) < public.ct('ember_need') or e.days & today <> 0 then
    update public.hero_embers set day = e.day, done = e.done, week = e.week, days = e.days where character_id = cid;
    return;
  end if;
  e.days := e.days | today;
  update public.hero_embers set day = e.day, done = e.done, week = e.week, days = e.days, total = total + 1 where character_id = cid;
  select * into p from public.fights_worth(lv, public.ct('ember_day_w'));
  update public.characters set gold = least(2000000000, gold::bigint + p.gold)::int where id = cid;
  perform public.write_log(cid, 'level', format('Three deeds, one ember. +%s gold, +%s XP. Embers this week: %s of %s.', p.gold, p.xp,
    least(bit_count(e.days::bit(7)), public.ct('ember_week')::int), public.ct('ember_week')::int));
  perform public.give_xp(cid, p.xp);
end $function$;

create or replace function public.ember_chest() returns jsonb
language plpgsql security definer set search_path to 'public' as $function$
declare c public.characters := public.my_hero(); e public.hero_embers;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into e from public.hero_embers where character_id = c.id for update;
  if not coalesce(public.ember_waits(e), false) then
    raise exception 'The hearth chest opens when % embers burn in one week', public.ct('ember_week')::int using detail = public.err_ev('e_ember_chest', jsonb_build_array(public.ct('ember_week')::int));
  end if;
  if public.bag_used(c.id) >= public.bag_capacity(c.id) then raise exception 'Make room in your bag first' using detail = public.err_ev('e_make_room_in_bag', '[]'::jsonb); end if;
  if public.res_used(c.id) >= public.res_cap(c.id) then raise exception 'Make room in your Resource Bag first' using detail = public.err_ev('e_make_room_in_resource_2', '[]'::jsonb); end if;
  return public.ember_chest_pay(c.id, c.level, e.week);
end $function$;

-- Where deeds are done. quest_do() hears of most of them; a pot is reported there as something made and as something cooked, so what the
-- benches make is told by craft_finish() itself.
select pg_temp.patch('public.quest_do(uuid, text, integer)'::regprocedure,
$a$  perform public.court_do(cid, acts, n);   /* v0252 royal court */$a$,
$b$  perform public.court_do(cid, acts, n);   /* v0252 royal court */
  perform public.ember_do(cid, act);   /* v0327 */$b$);
select pg_temp.patch('public.craft_finish(uuid, boolean)'::regprocedure,
$a$      perform public.quest_do(cid, 'craft', done);   -- v0342: what is made counts, aimed or not$a$,
$b$      perform public.quest_do(cid, 'craft', done);   -- v0342: what is made counts, aimed or not
      perform public.ember_do(cid, 'make');   /* v0327 */$b$);
-- Rulers and guardians, before court_kills() asks whether the hero has a task of the court at all.
select pg_temp.patch('public.court_kills(uuid, jsonb)'::regprocedure, $a$
begin
$a$, $b$
begin
  if exists (select 1 from jsonb_object_keys(coalesce(ks, '{}'::jsonb)) x(id) join public.monsters bm on bm.id = x.id where bm.kind = 'boss') then perform public.ember_do(cid, 'ruler'); end if;   /* v0327 */
$b$);
select pg_temp.patch('public.court_claim(text)'::regprocedure,
$a$  return public.court_state();$a$,
$b$  perform public.ember_do(c.id, 'court');   /* v0327 */
  return public.court_state();$b$);
select pg_temp.patch('public.town_order_fill(bigint)'::regprocedure,
$a$  return public.town_orders_state() || $a$,
$b$  perform public.ember_do(c.id, 'town');   /* v0327 */
  return public.town_orders_state() || $b$);
-- A fight side by side counts for everybody who was in it, won or lost.
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
$a$  perform public.battle_save(b);$a$,
$b$  if b.group_id is not null and b.status in ('won', 'lost') and exists (select 1 from public.battles o where o.group_id = b.group_id and o.character_id <> c.id) then perform public.ember_do(c.id, 'company'); end if;   /* v0327 */
  perform public.battle_save(b);$b$);
-- Whoever buys at the auction house trades there as well as whoever sells.
select pg_temp.patch('public.auction_buy(bigint)'::regprocedure,
$a$  perform public.city_tax(c.id, g0 - (select gold from public.characters where id = c.id), 'auction_tax');$a$,
$b$  perform public.city_tax(c.id, g0 - (select gold from public.characters where id = c.id), 'auction_tax');
  perform public.ember_do(c.id, 'auction');   /* v0327 */$b$);
select pg_temp.patch('public.auction_buy_resource(bigint, integer)'::regprocedure,
$a$  perform public.city_tax(c.id, g0 - (select gold from public.characters where id = c.id), 'auction_tax');$a$,
$b$  perform public.city_tax(c.id, g0 - (select gold from public.characters where id = c.id), 'auction_tax');
  perform public.ember_do(c.id, 'auction');   /* v0327 */$b$);

-- ------------------------------------------------------------------------------------------------
-- 2. The King's Night
-- ------------------------------------------------------------------------------------------------

-- The night that is on at the moment t, or the next one to come. All empty when there are none.
create or replace function public.king_night(t timestamptz default now(), out day date, out starts_at timestamptz, out ends_at timestamptz) returns record
language plpgsql stable set search_path to 'public' as $function$
declare f numeric := public.ct('king_from'); m numeric := public.ct('king_mins'); d date := (t at time zone 'Europe/Kyiv')::date;
begin
  if m <= 0 then return; end if;
  d := d - (extract(isodow from d)::int - public.ct('king_dow')::int + 7) % 7;      -- the last such weekday, today included: a night may run past midnight
  for i in 0 .. 1 loop
    day := d + 7 * i;
    starts_at := (day + f * interval '1 hour') at time zone 'Europe/Kyiv';
    ends_at := starts_at + m * interval '1 minute';
    exit when t < ends_at;
  end loop;
end $function$;

-- The night that has begun and is not over (an empty row otherwise). It keeps its own hours, whatever happens to the settings.
create or replace function public.king_tonight() returns public.king_nights
language plpgsql stable set search_path to 'public' as $function$
declare n public.king_nights;
begin
  select * into n from public.king_nights k where k.begun_at is not null and k.paid_at is null and now() < k.ends_at order by k.day desc limit 1;
  return n;
end $function$;

-- For the card on the Boss page and the "Next step": this night or the next one.
create or replace function public.king_when() returns jsonb
language plpgsql stable set search_path to 'public' as $function$
declare k public.king_nights := public.king_tonight(); n record;
begin
  if k.day is null then
    select * into n from public.king_night(now());
    k.starts_at := n.starts_at; k.ends_at := n.ends_at;
  end if;
  return case when k.starts_at is not null then jsonb_build_object('starts_at', k.starts_at, 'ends_at', k.ends_at) end;
end $function$;

-- What one strike of each hero does who struck him lately. All strikes of this night count, and what the hero did to him in the three days
-- before like five more: so he is made for what those who are here really do tonight.
create or replace function public.king_strike_each(p_since interval) returns setof numeric
language plpgsql stable set search_path to 'public' as $function$
declare n date := (public.king_tonight()).day;
begin
  return query select (coalesce(h.damage, 0) + x.dmg * least(5, x.hits) / greatest(1, x.hits)) / greatest(1, coalesce(h.hits, 0) + least(5, x.hits))
    from (select d.character_id, sum(d.damage) as dmg, sum(d.hits) as hits from public.boss_damage d where d.last_at > now() - interval '3 days'
           group by d.character_id having max(d.last_at) > now() - p_since) a
    left join public.king_night_hits h on h.day = n and h.character_id = a.character_id
    cross join lateral (select greatest(0, a.dmg - coalesce(h.damage, 0)) as dmg, greatest(0, a.hits - coalesce(h.hits, 0))::numeric as hits) x;
end $function$;
create or replace function public.king_strikes(p_since interval) returns numeric
language plpgsql stable set search_path to 'public' as $function$
begin
  return (select coalesce(sum(x.one), 0) from public.king_strike_each(p_since) x(one));
end $function$;

-- The health he rises with in this night; nothing on any other day. When it begins nobody knows who will come: twelve strikes of the
-- hero who hits hardest, so that the first fall is quick.
create or replace function public.king_night_health() returns bigint
language plpgsql stable set search_path to 'public' as $function$
declare n public.king_nights := public.king_tonight(); one numeric;
begin
  if n.day is null then return null; end if;
  one := public.king_strikes(interval '10 minutes');
  if n.falls = 0 then one := greatest(one, (select max(x.one) from public.king_strike_each(interval '3 days') x(one))); end if;
  return greatest(public.ct('king_least'), round(coalesce(one, 0) * public.ct('king_strikes')))::bigint;
end $function$;

-- Begins the night that is due, once: by the clock (king_night_tick) or by the first strike, whichever comes first. What was done to him
-- before counts for the first fall.
create or replace function public.king_night_begin() returns void
language plpgsql security definer set search_path to 'public' as $function$
declare n record; h bigint;
begin
  select * into n from public.king_night(now());
  if n.day is null or now() < n.starts_at then return; end if;
  perform 1 from public.world_boss where id = 1 for update;
  insert into public.king_nights as k (day, starts_at, ends_at, begun_at) values (n.day, n.starts_at, n.ends_at, now())
  on conflict (day) do update set starts_at = excluded.starts_at, ends_at = excluded.ends_at, begun_at = excluded.begun_at where k.begun_at is null;
  if not found then return; end if;
  h := public.king_night_health();
  update public.world_boss set max_hp = h, hp = h, fitted_at = now() where id = 1;
  perform public.system_chat('The King''s Night has begun. Strike the Briar King: he will not stay down, so do not stop.');
end $function$;

-- A strike of this night. Every strike is marked, so that the king of the next days is not made for the crowd of one evening (boss_health).
create or replace function public.king_night_strike(cid uuid, p_generation integer, p_damage bigint, p_fell boolean) returns void
language plpgsql security definer set search_path to 'public' as $function$
declare n public.king_nights := public.king_tonight();
begin
  if n.day is null then return; end if;
  update public.boss_damage set night = night + 1 where generation = p_generation and character_id = cid;
  if p_fell then update public.king_nights set falls = falls + 1 where day = n.day; end if;
  if exists (select 1 from public.lab_bots where character_id = cid) then return; end if;
  insert into public.king_night_hits as h (day, character_id, hits, damage) values (n.day, cid, 1, p_damage)
  on conflict (day, character_id) do update set hits = h.hits + 1, damage = h.damage + excluded.damage;
end $function$;

-- Who hit him hardest and finds a piece for certain. In a King's Night each hero is that hero once, so that the pieces go round.
create or replace function public.boss_top(p_generation integer) returns uuid
language plpgsql security definer set search_path to 'public' as $function$
declare n public.king_nights := public.king_tonight(); top uuid;
begin
  select d.character_id into top from public.boss_damage d left join public.king_night_hits h on h.day = n.day and h.character_id = d.character_id
   where d.generation = p_generation and not coalesce(h.sure, false) order by d.damage desc limit 1;
  update public.king_night_hits set sure = true where day = n.day and character_id = top;
  return top;
end $function$;

-- What the night chest holds for a level after so many falls: gold, XP, the chance of a rare piece, and whether a Guild Cipher lies in it.
create or replace function public.king_chest(p_level integer, p_falls integer, out gold integer, out xp integer, out piece numeric, out cipher boolean) returns record
language plpgsql stable set search_path to 'public' as $function$
begin
  select w.gold, w.xp into gold, xp from public.fights_worth(p_level, least(public.ct('king_chest_max'), public.ct('king_chest_w') + public.ct('king_chest_fall') * p_falls)) w;
  piece := least(1, public.ct('king_piece') + public.ct('king_piece_fall') * p_falls);
  cipher := p_falls >= public.ct('king_cipher');
end $function$;

-- One hero's chest, once. A cipher that finds no room is paid in gold.
create or replace function public.king_chest_pay(p_day date, cid uuid) returns void
language plpgsql security definer set search_path to 'public' as $function$
declare c public.characters; h public.king_night_hits; x record; id_ bigint; bits text[]; piece text; got int := 0;
begin
  select * into c from public.characters where id = cid for no key update;
  select * into h from public.king_night_hits where day = p_day and character_id = cid for update;
  if c.id is null or h.day is null or h.paid is not null or h.hits < public.ct('king_hits') then return; end if;
  select * into x from public.king_chest(c.level, (select falls from public.king_nights where day = p_day));
  if x.cipher then
    got := public.res_add(cid, 'charter_1', 1);
    if got = 0 then x.gold := x.gold + (select value from public.resources where id = 'charter_1'); end if;
  end if;
  bits := array[format('%s gold', x.gold), format('%s XP', x.xp)];
  if public.rnd() < x.piece then
    id_ := public.boss_drop(cid);
    select public.inv_name(i, t) into piece from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = id_;
    bits := bits || piece;
  end if;
  if got > 0 then bits := bits || format('%s %s', got, (select name from public.resources where id = 'charter_1')); end if;
  update public.king_night_hits set paid = jsonb_build_object('gold', x.gold, 'xp', x.xp, 'item', piece, 'cipher', got) where day = p_day and character_id = cid;
  update public.characters set gold = least(2000000000, gold::bigint + x.gold)::int where id = cid;
  perform public.write_log(cid, 'boss', format('The King''s Night is over. Your chest: %s.', array_to_string(bits, ', ')));
  perform public.give_xp(cid, x.xp);
end $function$;

-- Tells those who look at him how he stands (topic tv:boss): once in two seconds at most, or at once (p_now) when he falls. A strike that was
-- not told goes with the next message; the page also looks by itself with every heartbeat.
create or replace function public.boss_tell(p_now boolean default false) returns void
language plpgsql security definer set search_path to 'public' as $function$
declare w public.world_boss; t timestamptz := clock_timestamp();
begin
  select * into w from public.world_boss where id = 1 for update;
  if w.id is null or (not p_now and t < w.told_at + interval '2 seconds') then return; end if;
  update public.world_boss set told_at = t where id = 1;
  perform public.rt_send('tv:boss', 'boss', jsonb_build_object(
    'hp', w.hp, 'max_hp', w.max_hp, 'generation', w.generation, 'falls', (select n.falls from public.king_tonight() n),
    'all', (select coalesce(sum(d.damage), 0) from public.boss_damage d where d.generation = w.generation),
    -- ten seconds more than needed: a strike is dated when it was asked for, and may have waited
    'rows', (select coalesce(jsonb_agg(r), '[]'::jsonb) from (select d.character_id, d.name, d.damage, d.hits from public.boss_damage d
              where d.generation = w.generation and d.last_at > w.told_at - interval '10 seconds' order by d.last_at desc limit 30) r)));
end $function$;

-- Every minute: the bells a quarter of an hour before, the beginning, a king who stood too long, and the chests at the end.
create or replace function public.king_night_tick() returns void
language plpgsql security definer set search_path to 'public' as $function$
declare n record; k public.king_nights; w public.world_boss; want bigint; ids uuid[]; hero uuid; e text; bad text; got int;
begin
  select * into n from public.king_night(now());
  if now() >= n.starts_at then
    perform public.king_night_begin();
  elsif now() >= n.starts_at - interval '15 minutes' then
    insert into public.king_nights as x (day, starts_at, ends_at, rung_at) values (n.day, n.starts_at, n.ends_at, now())
    on conflict (day) do update set starts_at = excluded.starts_at, ends_at = excluded.ends_at, rung_at = excluded.rung_at where x.rung_at is null and x.begun_at is null;
    if found and now() < n.starts_at - interval '10 minutes' then
      perform public.system_chat('The bells of every city ring: in a quarter of an hour the Briar King wakes hungry.');
    end if;
  end if;

  -- He has stood too long for those who are here (some of them went home): what is left of him is cut, what was done to him is not.
  k := public.king_tonight();
  if k.day is not null then
    select * into w from public.world_boss where id = 1 for update;
    want := round(public.king_strikes(interval '10 minutes') * public.ct('king_tired'));
    if now() > greatest(w.spawned_at, k.begun_at) + public.ct('king_stand') * interval '1 minute' and want > 0 and w.hp > want then
      update public.world_boss set max_hp = w.max_hp - w.hp + want, hp = want where id = 1;
      perform public.boss_tell(true);
    end if;
  end if;

  -- What is over is closed, once.
  if exists (select 1 from public.king_nights x where x.begun_at is not null and x.paid_at is null and x.ends_at <= now()) then
    perform 1 from public.world_boss where id = 1 for update;               -- strikes that are under way still count
    for k in update public.king_nights x set paid_at = now() where x.begun_at is not null and x.paid_at is null and x.ends_at <= now() returning * loop
      select count(*) into got from public.king_night_hits h where h.day = k.day and h.hits >= public.ct('king_hits');
      if k.falls > 0 or got > 0 then
        perform public.system_chat(format('The King''s Night is over. Falls of the King: %s. Chests carried home: %s.', k.falls, got));
      end if;
    end loop;
  end if;
  -- Its chests: sixty at a time. One that failed takes no other with it and is tried again every minute for a day.
  for k in select * from public.king_nights x where x.paid_at > now() - interval '1 day' order by x.day loop
    ids := array(select h.character_id from public.king_night_hits h where h.day = k.day and h.paid is null and h.hits >= public.ct('king_hits') order by h.character_id limit 60);
    perform public.heroes_lock(ids);
    foreach hero in array ids loop
      e := public.tick_try(format('select public.king_chest_pay(%L, %L)', k.day, hero));
      bad := coalesce(bad, hero || ': ' || e);
    end loop;
  end loop;
  if bad is not null then perform set_config('tv.tick_err', bad, true); end if;
end $function$;

-- Everything the Boss page shows, in one question: the king, the twenty who hurt him most, what his fall would pay this hero now, the night
-- (this one or the next) with the chest as it is now, and how the last one went.
create or replace function public.boss_now() returns jsonb
language plpgsql stable security definer set search_path to 'public' as $function$
declare c public.characters := public.my_character(); w public.world_boss; m public.boss_damage; p record; lo record; hi record; n jsonb := public.king_when();
        k public.king_nights; h public.king_night_hits; x record; everybody numeric; share numeric; night jsonb; past jsonb;
begin
  select * into w from public.world_boss where id = 1;
  if c.id is null or w.id is null then return null; end if;
  select * into m from public.boss_damage where generation = w.generation and character_id = c.id;
  select coalesce(sum(damage), 0) into everybody from public.boss_damage where generation = w.generation;
  share := least(1, coalesce(m.damage, 0) / greatest(1, w.max_hp, everybody));      -- as attack_boss() pays it
  select * into p from public.boss_pay(c.level, share);
  select * into lo from public.boss_pay(c.level, 0);
  select * into hi from public.boss_pay(c.level, 1);
  if n is not null then
    select * into k from public.king_nights where starts_at = (n ->> 'starts_at')::timestamptz;
    select * into h from public.king_night_hits where day = k.day and character_id = c.id;
    select * into x from public.king_chest(c.level, coalesce(k.falls, 0));
    night := n || jsonb_build_object('falls', coalesce(k.falls, 0), 'hits', coalesce(h.hits, 0), 'need', public.ct('king_hits')::int,
      'gold', x.gold, 'xp', x.xp, 'piece', x.piece, 'cipher', x.cipher, 'cipher_from', public.ct('king_cipher')::int);
  end if;
  select jsonb_build_object('ends_at', o.ends_at, 'falls', o.falls, 'hits', coalesce(i.hits, 0), 'chest', i.paid) into past
    from public.king_nights o left join public.king_night_hits i on i.day = o.day and i.character_id = c.id
   where o.begun_at is not null and o.ends_at <= now() and o.ends_at > now() - interval '6 days' order by o.day desc limit 1;
  return jsonb_build_object('name', w.name, 'level', w.level, 'hp', w.hp, 'max_hp', w.max_hp, 'generation', w.generation, 'spawned_at', w.spawned_at,
    'board', (select coalesce(jsonb_agg(r), '[]'::jsonb) from (select d.character_id, d.name, d.damage, d.hits from public.boss_damage d
               where d.generation = w.generation order by d.damage desc, d.character_id limit 20) r),
    'all', everybody, 'least', jsonb_build_array(lo.gold, lo.xp), 'most', jsonb_build_array(hi.gold, hi.xp), 'mine', case when m.hits > 0 then jsonb_build_object('damage', m.damage, 'hits', m.hits, 'xp', p.xp, 'gold', p.gold) end,
    'night', night, 'past', past);
end $function$;

-- The strike itself.
select pg_temp.patch('public.attack_boss(text)'::regprocedure,
$a$  perform public.boss_refit();   /* v0400 */$a$,
$b$  perform public.boss_refit();   /* v0400 */
  perform public.king_night_begin();   /* v0327 */$b$);
select pg_temp.patch('public.attack_boss(text)'::regprocedure,
$a$  update public.world_boss w set hp = w.hp - dmg where w.id = 1;$a$,
$b$  update public.world_boss w set hp = w.hp - dmg where w.id = 1;
  perform public.king_night_strike(c.id, b.generation, dmg, dmg >= b.hp), public.ember_do(c.id, 'king');   /* v0327 */$b$);
select pg_temp.patch('public.attack_boss(text)'::regprocedure,
$a$    select character_id into top from public.boss_damage
     where generation = b.generation order by damage desc limit 1;$a$,
$b$    top := public.boss_top(b.generation);   /* v0327 */$b$);
select pg_temp.patch('public.attack_boss(text)'::regprocedure,
$a$    fresh := public.boss_health();$a$,
$b$    fresh := coalesce(public.king_night_health(), public.boss_health());   /* v0327 */$b$);
select pg_temp.patch('public.attack_boss(text)'::regprocedure,
$a$  return json_build_object('damage', dmg, 'crit', any_crit,$a$,
$b$  perform public.boss_tell(killed);   /* v0327 */
  return json_build_object('now', public.boss_now(), 'damage', dmg, 'crit', any_crit,$b$);
-- The king of the other days is made for those who strike him on the other days.
select pg_temp.patch('public.boss_health()'::regprocedure, $a$sum(d.hits) as hits$a$, $b$sum(d.hits - d.night) as hits$b$);
select pg_temp.patch('public.boss_health()'::regprocedure, $a$group by c.id, c.level) s$a$, $b$group by c.id, c.level having sum(d.hits - d.night) > 0) s$b$);

-- Nobody but those who look at him hears of him.
drop trigger if exists rt_boss on public.world_boss;
drop trigger if exists rt_boss on public.boss_damage;
drop function if exists public.rt_boss_row();
select pg_temp.patch('public.rt_can_listen(text)'::regprocedure,
$a$if p_topic in ('tv:world', 'tv:settlements', 'tv:sieges') then$a$,
$b$if p_topic in ('tv:world', 'tv:settlements', 'tv:sieges', 'tv:boss') then$b$);

-- ------------------------------------------------------------------------------------------------
-- 3. The hero's state, the minute, the sweep, the export
-- ------------------------------------------------------------------------------------------------

select pg_temp.patch('public.get_my_state_core()'::regprocedure,
$a$    public.answer_of(c.id) as answer,   /* v0346 */$a$,
$b$    public.answer_of(c.id) as answer,   /* v0346 */
    public.embers_json(c) as embers,   /* v0327 */$b$);
select pg_temp.patch('public.get_city_state()'::regprocedure,
$a$  return (j || jsonb_build_object('belt_mana',$a$,
$b$  return (j || jsonb_build_object('king', public.king_when() /* v0327 */, 'belt_mana',$b$);
select pg_temp.patch('public.tick_parts()'::regprocedure,
$a$['leviathan', 'select public.leviathan_tick()'],$a$,
$b$['leviathan', 'select public.leviathan_tick()'], ['king', 'select public.king_night_tick()'],$b$);
select pg_temp.patch('public.retention_sweep(integer)'::regprocedure, $a$
  ] loop
    begin
      execute x[2] using p_max;$a$, $b$,
    ['king_nights', $q$delete from public.king_nights where day in (select day from public.king_nights where ends_at < now() - interval '60 days' limit $1)$q$]   /* v0327 */
  ] loop
    begin
      execute x[2] using p_max;$b$);
select pg_temp.patch('public.export_tables()'::regprocedure,
$a$['boss_damage', 'boss_damage', 'character_id'],$a$,
$b$['boss_damage', 'boss_damage', 'character_id'], ['king_nights', 'king_night_hits', 'character_id'], ['embers', 'hero_embers', 'character_id'],$b$);

insert into public.play_rules (fn, kind) values ('ember_chest', 'act'), ('boss_now', 'read') on conflict (fn) do update set kind = excluded.kind;

revoke all on function public.fights_worth(integer, numeric), public.ember_bit(text), public.ember_waits(public.hero_embers), public.embers_json(public.characters), public.ember_chest_pay(uuid, integer, date),
  public.ember_do(uuid, text), public.ember_chest(), public.king_night(timestamptz), public.king_tonight(), public.king_when(), public.king_strike_each(interval), public.king_strikes(interval), public.king_night_health(), public.king_night_begin(),
  public.king_night_strike(uuid, integer, bigint, boolean), public.boss_top(integer), public.king_chest(integer, integer), public.king_chest_pay(date, uuid), public.boss_tell(boolean), public.king_night_tick(),
  public.boss_now() from public, anon, authenticated;
grant execute on function public.ember_chest(), public.boss_now() to authenticated;
