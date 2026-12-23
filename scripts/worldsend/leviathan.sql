-- ---------------------------------------------------------------------------------------------------------------
-- 4. The Leviathan of the Maw: one beast, one body, and as many ships as come. Rules in docs/DEVELOPMENT.md "The Leviathan".
-- ---------------------------------------------------------------------------------------------------------------
insert into public.combat_tune (key, val, note) values
  ('maw_water', 420, 'the water where the Leviathan comes up'),
  ('maw_full', 0.1, 'a ship that has taken this part of the health of the Leviathan gets a whole share'),
  ('maw_piece', 0.2, 'the chance of every hero aboard for one of the pieces of the Maw, for a whole share')
on conflict (key) do nothing;

-- The water has had a name of its own for as long as there have been sailors. Nobody who drew the maps wanted to write it down.
update public.zones set name = 'The Maw' where id = 'sea_420' and name <> 'The Maw';

-- One row for every time it comes up: id = the number of the six hours. Its health is the same for all ships.
create table if not exists public.leviathans (
  id bigint primary key,
  rises_at timestamptz not null,
  dives_at timestamptz not null,
  hp numeric not null,
  hp_max numeric not null,
  killed_at timestamptz
);
-- Who was there, how much of it they took, and whether they have had their share.
create table if not exists public.leviathan_ships (
  leviathan_id bigint not null references public.leviathans (id) on delete cascade,
  ship_id bigint not null references public.ships (id) on delete cascade,
  hurt numeric not null default 0,
  crew uuid[] not null default '{}',
  paid boolean not null default false,
  primary key (leviathan_id, ship_id)
);
create index if not exists leviathan_ships_owed on public.leviathan_ships (ship_id) where not paid;
alter table public.leviathans enable row level security;
alter table public.leviathan_ships enable row level security;

insert into public.sea_foes (id, sort, name, blurb, limb, lo, hi, kinds, hull, sails, crew, might, speed, haul, plans) values
  ('leviathan', 'beast', 'Leviathan', 'It has swallowed two islands and a lighthouse. The lighthouse still works: that is what you see when it yawns.', 'Fins', 101, 101, '{}', 3500, 150, 999, 2.6, 1.1, 12,
   '{"0": {"maw": 30, "crush": 34, "bite": 20, "ram": 16}, "1": {"maw": 32, "grab": 26, "ram": 22, "wave": 20}, "2": {"maw": 18, "rise": 32, "breach": 26, "wave": 24}, "3": {"rise": 55, "breach": 25, "wave": 20}}')
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, hull = excluded.hull, sails = excluded.sails, crew = excluded.crew, might = excluded.might, speed = excluded.speed, haul = excluded.haul, plans = excluded.plans;

-- It comes up every six hours and stays for two.
create or replace function public.leviathan_no(t timestamptz) returns bigint language sql immutable set search_path to 'public' as $$
  select case when mod(floor(extract(epoch from t))::bigint, 21600) < 7200 then floor(extract(epoch from t) / 21600)::bigint end
$$;
create or replace function public.leviathan_up(t timestamptz) returns boolean language plpgsql stable security definer set search_path to 'public' as $$
begin
  return public.leviathan_no(t) is not null and not exists (select 1 from public.leviathans l where l.id = public.leviathan_no(t) and l.killed_at <= t);
end $$;
create or replace function public.leviathan_get(t timestamptz) returns public.leviathans language plpgsql security definer set search_path to 'public' as $$
declare l public.leviathans; n bigint := public.leviathan_no(t);
begin
  insert into public.leviathans (id, rises_at, dives_at, hp, hp_max) select n, to_timestamp(n * 21600.0), to_timestamp(n * 21600.0 + 7200), f.hull, f.hull from public.sea_foes f where f.id = 'leviathan' and n is not null on conflict (id) do nothing;
  select * into l from public.leviathans where id = n;
  return l;
end $$;
create or replace function public.leviathan_tick() returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if public.leviathan_no(now()) is null or exists (select 1 from public.leviathans where id = public.leviathan_no(now())) then return; end if;
  perform public.leviathan_get(now());
  delete from public.leviathans where dives_at < now() - interval '30 days';
  perform public.system_chat('The Leviathan has come up in the Maw, before the coast of Worldsend. It stays for two hours, and no ship has ever killed it alone.');
end $$;
select pg_temp.patch('public.minute_tick()', $a$  begin perform public.party_fights_sweep();$a$, $b$  begin perform public.leviathan_tick(); exception when others then raise warning 'minute_tick leviathan_tick: %', sqlerrm; end;
  begin perform public.party_fights_sweep();$b$);

-- What everybody at sea may know: is it up, for how long, how much of it is left, and who is there.
create or replace function public.leviathan_json(p_id bigint default null) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare n bigint := coalesce(p_id, public.leviathan_no(now())); l public.leviathans; hull numeric := (select f.hull from public.sea_foes f where f.id = 'leviathan');
begin
  select * into l from public.leviathans where id = coalesce(n, floor(extract(epoch from now()) / 21600)::bigint);
  return jsonb_build_object('water', public.ct('maw_water')::int, 'up', public.leviathan_no(now()) is not null and l.killed_at is null, 'killed_at', l.killed_at,
    'until', case when n is not null then to_timestamp(n * 21600.0 + 7200) end, 'next', to_timestamp((floor(extract(epoch from now()) / 21600) + 1) * 21600),
    'hp', coalesce(l.hp, hull), 'hp_max', coalesce(l.hp_max, hull),
    'ships', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'hurt', x.hurt, 'fights', s.state = 'battle') order by x.hurt desc, s.id) from public.leviathan_ships x join public.ships s on s.id = x.ship_id where x.leviathan_id = l.id), '[]'::jsonb));
end $$;

-- It is seen from far away, and it waits: nobody has to fight it who does not want to.
select pg_temp.patch('public.sea_sight(integer, timestamptz, numeric)', $a$  select * into w from public.sea_waters where id = p_water;$a$, $b$  select * into w from public.sea_waters where id = p_water;
  if p_water = public.ct('maw_water') and public.leviathan_up(t) then return 'maw'; end if;$b$);
select pg_temp.patch('public.sea_watch(integer[], integer, numeric, uuid)', $a$from public.sea_foe_at(q.id, now(), q.k) f) else$a$, $b$from public.sea_foe_at(q.id, now(), q.k) f)
                               when q.k = 'maw' then jsonb_build_object('foe', 'leviathan', 'lv', 100, 'name', 'Leviathan', 'until', to_timestamp(public.leviathan_no(now()) * 21600.0 + 7200),
                                 'worth', case when own.id is not null then public.sea_match(own, 100, 'leviathan') -> 'worth' end) else$b$);
select pg_temp.patch('public.sea_attack()', $a$if k is null or k not in ('sail', 'beast') or exists$a$, $b$if k is null or k not in ('sail', 'beast', 'maw') or k <> 'maw' and exists$b$);
select pg_temp.patch('public.sea_attack()', 'select * into f from public.sea_foe_at(s.water, now(), k);',
  'if k = ''maw'' then select ''leviathan'' as foe, 100 as level, ''Leviathan'' as name into f; else select * into f from public.sea_foe_at(s.water, now(), k); end if;');

-- Every ship has its own battle with it (its own distance, its own turn), and all of them have the same body before them.
create or replace function public.leviathan_join(sid bigint, ids uuid[], t timestamptz) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare l public.leviathans := public.leviathan_get(t); n int;
begin
  if l.id is null or l.killed_at is not null then raise exception 'There is nobody here to fight' using detail = public.err_ev('e_sea_nobody', '[]'::jsonb); end if;
  insert into public.leviathan_ships (leviathan_id, ship_id, crew) values (l.id, sid, ids)
  on conflict (leviathan_id, ship_id) do update set crew = (select array_agg(distinct x) from unnest(leviathan_ships.crew || excluded.crew) x);
  select count(*) into n from public.sea_battles where ship_id = sid and foe = 'leviathan' and (st ->> 'lev')::bigint = l.id;
  return jsonb_build_object('lev', l.id, 'fh', l.hp, 'xh', l.hp_max, 'go', n + 1);
end $$;
select pg_temp.patch('public.sea_begin(bigint, text, integer, text, timestamptz, boolean, integer[], text)', $a$  st := st || jsonb_build_object('plan', public.sea_plan(st));$a$,
  $b$  if f.id = 'leviathan' then st := st || public.leviathan_join(sid, ids, t); end if;
  st := st || jsonb_build_object('plan', public.sea_plan(st));$b$);
select pg_temp.patch('public.sea_begin(bigint, text, integer, text, timestamptz, boolean, integer[], text)', 'values (sid, s.water, public.sea_block(s.water, t), f.id,',
  'values (sid, s.water, case when f.id = ''leviathan'' then -((st ->> ''lev'')::bigint * 1000 + (st ->> ''go'')::int) else public.sea_block(s.water, t) end, f.id,');

create or replace function public.leviathan_step(bid bigint, o jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare b public.sea_battles; l public.leviathans; v jsonb; n numeric; tn int;
begin
  select * into b from public.sea_battles where id = bid; tn := (b.st ->> 'turn')::int;
  select * into l from public.leviathans where id = (b.st ->> 'lev')::bigint for update;
  if l.killed_at is not null then
    return b.st || jsonb_build_object('fh', 0, 'end', 'dead', 'plan', null, 'log', (b.st -> 'log') || public.log_ev(tn, 'win', 'l_lev_dead', '[]'::jsonb, 'The Leviathan is dead. It takes a while until the sea believes it.'));
  elsif l.dives_at < now() then
    return b.st || jsonb_build_object('fh', l.hp, 'end', 'gone', 'plan', null, 'log', (b.st -> 'log') || public.log_ev(tn, 'info', 'l_lev_dive', '[]'::jsonb, 'The Leviathan closes its mouth and sinks. In six hours it will be hungry again.'));
  end if;
  v := public.sea_play(b.st || jsonb_build_object('fh', l.hp), o);
  n := greatest(0, l.hp - (v ->> 'fh')::numeric);
  update public.leviathans set hp = greatest(0, hp - n), killed_at = case when hp - n <= 0 then now() end where id = l.id returning * into l;
  update public.leviathan_ships set hurt = hurt + n where leviathan_id = l.id and ship_id = b.ship_id;
  if l.killed_at is not null then
    -- The others see it at once; a ship that is in the middle of its own turn sees it at the end of it.
    update public.sea_battles set turn_ends_at = now() where id in (select x.id from public.sea_battles x where x.foe = 'leviathan' and x.status = 'active' and x.id <> bid and (x.st ->> 'lev')::bigint = l.id for update skip locked);
    perform public.sea_poke(x.ship_id, null) from public.sea_battles x where x.foe = 'leviathan' and x.status = 'active' and x.id <> bid and (x.st ->> 'lev')::bigint = l.id;
    perform public.system_chat(format('The Leviathan of the Maw is dead! The ships that did it: %s.', (select string_agg(q.name, ', ') from (select s.name from public.leviathan_ships x join public.ships s on s.id = x.ship_id where x.leviathan_id = l.id and x.hurt > 0 order by x.hurt desc limit 8) q)));
  end if;
  return v;
end $$;
select pg_temp.patch('public.sea_step(bigint, timestamptz)', 'v := public.sea_play(b.st, o);', 'v := case when b.foe = ''leviathan'' then public.leviathan_step(b.id, o) else public.sea_play(b.st, o) end;');
-- Without orders the mates turn away from it, however brave they are.
select pg_temp.patch('public.sea_alone(bigint, timestamptz)', $a$  v := b.st;$a$, $b$  v := b.st || case when b.foe = 'leviathan' then '{"end": "fled"}'::jsonb else '{}'::jsonb end;$b$);

-- The Maw opens: whoever is close goes in; whoever is far enough is only drawn nearer. Mirror: src/lib/seabattle.ts.
select pg_temp.patch('public.sea_play(jsonb, jsonb)', $a$    elsif p = 'sing' then sleep := true;$a$, $b$    elsif p = 'maw' then
      if d <= 1 then hits := array['hull:34:sea', 'crew:6:sea']; l := l || public.log_ev(t, 'foe', 'l_sea_f_maw', '[]'::jsonb, 'It opens its mouth, and the sea runs in, and you with it. You come out again, somehow, between two teeth.');
      else l := l || public.log_ev(t, 'info', 'l_sea_f_pull', '[]'::jsonb, 'It opens its mouth. The water pulls at the ship, but she is far enough away.'); end if;
      d := greatest(0, d - 1);
    elsif p = 'sing' then sleep := true;$b$);
select pg_temp.patch('public.sea_mates(jsonb, text)', $a$h := case when held or (hard and aimed and d < 3 and ms < 60) then$a$, $b$h := case when p = 'maw' and not held then 'away' when held or (hard and aimed and d < 3 and ms < 60) then$b$);
select pg_temp.patch('public.sea_mates(jsonb, text)', $a$h := case when held or (hard and aimed) then$a$, $b$h := case when p = 'maw' and not held then 'away' when held or (hard and aimed) then$b$);
select pg_temp.patch('public.sea_mates(jsonb, text)', $a$'boardme', 'grab'); aimed$a$, $b$'boardme', 'grab', 'maw'); aimed$b$);

-- Its spoils: every ship that hurt it has a share, also one that had to run or was towed away before the end.
create or replace function public.leviathan_part(p_id bigint, sid bigint) returns numeric language plpgsql stable security definer set search_path to 'public' as $$
begin
  return coalesce((select case when x.hurt > 0 then least(1, greatest(0.1, x.hurt / (l.hp_max * public.ct('maw_full')))) else 0 end
                     from public.leviathan_ships x join public.leviathans l on l.id = x.leviathan_id where x.leviathan_id = p_id and x.ship_id = sid), 0);
end $$;
create or replace function public.leviathan_paid(p_id bigint, sid bigint, ids uuid[], p_part numeric) returns void language plpgsql security definer set search_path to 'public' as $$
declare cid uuid; it public.item_templates; inv public.inventory;
begin
  update public.leviathan_ships set paid = true where leviathan_id = p_id and ship_id = sid;
  foreach cid in array ids loop
    continue when public.rnd() >= public.ct('maw_piece') * p_part or not exists (select 1 from public.characters where id = cid);
    select i.* into it from public.maw_pieces p join public.item_templates i on i.id = p.item_id order by public.rnd() limit 1;
    continue when it.id is null;
    select * into inv from public.inventory where id = public.roll_item(cid, it.id);
    perform public.write_log(cid, 'loot', format('Between its teeth you find something: %s (%s).', public.inv_name(inv, it), public.rarity_label(coalesce(inv.rarity, it.rarity))));
  end loop;
end $$;
create table if not exists public.maw_pieces (item_id text primary key references public.item_templates (id) on delete cascade);
alter table public.maw_pieces enable row level security;
create or replace function public.leviathan_owed(sid bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare x record; part numeric; s public.ships; r record; n int; room int; cid uuid; got int := 0; haul numeric := (select f.haul from public.sea_foes f where f.id = 'leviathan');
begin
  for x in select o.*, l.killed_at from public.leviathan_ships o join public.leviathans l on l.id = o.leviathan_id
            where o.ship_id = sid and not o.paid and (l.killed_at is not null or l.dives_at < now()) and not exists (select 1 from public.sea_battles b where b.ship_id = sid and b.status <> 'over') for update of o loop
    part := case when x.killed_at is not null then public.leviathan_part(x.leviathan_id, sid) else 0 end;
    if part <= 0 then update public.leviathan_ships set paid = true where leviathan_id = x.leviathan_id and ship_id = sid; continue; end if;
    select * into s from public.ships where id = sid; room := public.ship_room(s);
    for r in select q.id, round((case when q.kind in ('hide', 'gem', 'herb') then 15 else 5 end) * haul * part * (0.8 + 0.4 * public.rnd()))::int n
               from (select y.id, y.kind from public.resources y where y.tier = 18 and y.kind in ('hide', 'gem', 'herb', 'leather', 'cutgem') order by public.rnd() limit 3) q loop
      n := least(room, r.n); room := room - n; got := got + n;
      if n > 0 then insert into public.ship_goods (ship_id, resource_id, qty) values (sid, r.id, n) on conflict (ship_id, resource_id) do update set qty = ship_goods.qty + excluded.qty; end if;
    end loop;
    perform public.leviathan_paid(x.leviathan_id, sid, x.crew, part);
    foreach cid in array x.crew loop
      if exists (select 1 from public.characters where id = cid) then perform public.write_log(cid, 'loot', format('The Leviathan is dead, and %s had a part in it. The other ships have put %s units of it into her hold for you.', s.name, got)); end if;
    end loop;
  end loop;
end $$;
-- Whoever is owed a share gets it at the next look at the game, wherever the ship is by then.
select pg_temp.patch('public.ship_settle_hero(uuid)', $a$               and ((s.state in ('building', 'coming') and s.ready_at <= now())$a$, $b$               and (exists (select 1 from public.leviathan_ships x join public.leviathans l on l.id = x.leviathan_id where x.ship_id = s.id and not x.paid and s.state <> 'battle' and (l.killed_at is not null or l.dives_at < now()))
                    or (s.state in ('building', 'coming') and s.ready_at <= now())$b$);
select pg_temp.patch('public.ship_settle(bigint)', $a$  select * into s from public.ships where id = sid;
  return s;$a$, $b$  if exists (select 1 from public.leviathan_ships x where x.ship_id = sid and not x.paid) then perform public.leviathan_owed(sid); end if;
  select * into s from public.ships where id = sid;
  return s;$b$);
select pg_temp.patch('public.sea_finish(bigint, timestamptz)', 'else 0 end; won := part > 0;', 'else 0 end;
  if b.foe = ''leviathan'' then part := case when fin = ''dead'' then public.leviathan_part((b.st ->> ''lev'')::bigint, s.id) else 0 end; end if;
  won := part > 0;');
select pg_temp.patch('public.sea_finish(bigint, timestamptz)', $a$  if fin = 'dead' and b.level >= 50 then$a$, $b$  if b.foe = 'leviathan' then
    if won then perform public.leviathan_paid((b.st ->> 'lev')::bigint, s.id, ids, part); end if;
  elsif fin = 'dead' and b.level >= 50 then$b$);

select pg_temp.patch('public.sea_battle_json(public.sea_battles, uuid)', $a$'loot', b.loot, 'started_at'$a$, $b$'leviathan', case when b.foe = 'leviathan' then public.leviathan_json((b.st ->> 'lev')::bigint) end, 'loot', b.loot, 'started_at'$b$);
select pg_temp.patch('public.ship_state()', $a$    'eyes', coalesce(eyes, '{}'),$a$, $b$    'leviathan', public.leviathan_json(),
    'eyes', coalesce(eyes, '{}'),$b$);
