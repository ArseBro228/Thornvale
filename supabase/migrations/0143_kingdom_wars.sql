-- v0.20.6: the endless kingdom wars (world overhaul, stage 7). Re-runnable.
--
-- Seven fronts: five between neighbouring kingdoms and two against the Thornwild. A front's lands are the open lands
-- of either side that touch the other side by road (no city lands, no guild-held lands, never the isle).
-- Each front has a war meter from -100 to 100 (plus = side a winning). Every 6 hours one cron tick moves it by a small
-- random push plus what players did since the last tick: monsters killed in front lands, open-world PvP wins over the
-- other side, and finished war contracts (the Thornwild pushes on its own: the Briar King is waking). At 100 the
-- loser's front land nearest the line flips to the winner, the meter goes back to 0 and world chat hears of it.
-- A war board (Hero > Side) shows every front; in your own capital you can take one war contract at a time.
-- All numbers are guesses awaiting tuning.

create table if not exists public.war_fronts (
  id text primary key,
  a text not null,            -- a side id
  b text not null,            -- a side id, or 'thornwild'
  name text not null,
  why text not null,
  meter int not null default 0,
  pending numeric not null default 0,
  sort int not null default 0,
  ticked_at timestamptz,
  flipped_at timestamptz
);
create table if not exists public.war_front_lands (
  front text not null references public.war_fronts(id) on delete cascade,
  region text not null references public.regions(id) on delete cascade,
  primary key (front, region)
);
create index if not exists war_front_lands_region on public.war_front_lands (region);
create table if not exists public.war_flips (
  id bigint generated always as identity primary key,
  front text not null references public.war_fronts(id) on delete cascade,
  region text not null,
  from_side text not null,
  to_side text not null,
  at timestamptz not null default now()
);
create table if not exists public.war_contracts (
  character_id uuid primary key references public.characters(id) on delete cascade,
  front text not null references public.war_fronts(id) on delete cascade,
  need int not null,
  done int not null default 0,
  reward int not null,
  taken_at timestamptz not null default now(),
  expires_at timestamptz not null
);
alter table public.war_fronts enable row level security;
alter table public.war_front_lands enable row level security;
alter table public.war_flips enable row level security;
alter table public.war_contracts enable row level security;

insert into public.war_fronts (id, a, b, name, why, sort) values
  ('drowned_raids', 'kaldmark', 'duskmere', 'The Drowned Raids', 'Duskmere''s dead crews sink Kaldmark longships and keep the sailors.', 1),
  ('pearl_war', 'duskmere', 'sunreach', 'The Pearl War', 'Both claim the reefs and wrecks of the north-east coast.', 2),
  ('debt_war', 'sunreach', 'varnholt', 'The Debt War', 'Varnholt forged Sunreach''s weapons on credit for fifty years, then Sunreach refused to pay in crystal.', 3),
  ('grove_war', 'sylvarran', 'valdremar', 'The Grove War', 'Valdremar''s knights burn living forests as heresy; the Covenant hangs them from the trees.', 4),
  ('crown_war', 'valdremar', 'kaldmark', 'The Crown War', 'Both claim the last imperial regalia, the Iron Diadem, held by whoever won the last battle.', 5),
  ('ember_line', 'varnholt', 'thornwild', 'The Ember Line', 'Varnholt holds the eastern edge of the Thornwild against the Briar King.', 6),
  ('green_line', 'sylvarran', 'thornwild', 'The Green Line', 'The Covenant holds the western edge of the Thornwild, sure the thorns can be tamed.', 7)
on conflict (id) do update set a = excluded.a, b = excluded.b, name = excluded.name, why = excluded.why, sort = excluded.sort;

create or replace function public.war_land_side(r public.regions) returns text language sql immutable as $$
  select coalesce(r.side, 'thornwild')
$$;
create or replace function public.war_side_name(s text) returns text
language sql stable security definer set search_path = public as $$
  select case when s = 'thornwild' then 'the Thornwild' else coalesce((select name from public.sides where id = s), s) end
$$;
create or replace function public.war_tick_push() returns int language sql immutable as $$ select 8 $$;      -- random part, each way
create or replace function public.war_thorn_push() returns int language sql immutable as $$ select 3 $$;     -- the Briar King, every tick
create or replace function public.war_kill_push() returns numeric language sql immutable as $$ select 0.1 $$;
create or replace function public.war_pvp_push() returns numeric language sql immutable as $$ select 2 $$;
create or replace function public.war_contract_push() returns numeric language sql immutable as $$ select 5 $$;

-- Lands that may flip: open, on land, not the isle, no city, not held by a guild.
create or replace function public.war_land_ok(r public.regions) returns boolean language sql stable security definer set search_path = public as $$
  select r.open and not coalesce(r.water, false) and not public.on_isle(r.id) and coalesce(r.owner_kind, '') <> 'guild'
     and not exists (select 1 from public.zones z where z.region = r.id and (z.city or z.settlement is not null))
$$;

create or replace function public.war_refresh_lands() returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from public.war_front_lands;
  insert into public.war_front_lands (front, region)
  select distinct f.id, rx.id
    from public.war_fronts f
    join public.region_roads rr on rr.kind = 'road'
    join public.regions rx on rx.id in (rr.a, rr.b)
    join public.regions ry on ry.id = case when rx.id = rr.a then rr.b else rr.a end
   where public.war_land_ok(rx) and ry.open and not coalesce(ry.water, false) and not public.on_isle(ry.id) and not public.on_isle(rx.id)
     and ((public.war_land_side(rx) = f.a and public.war_land_side(ry) = f.b) or (public.war_land_side(rx) = f.b and public.war_land_side(ry) = f.a))
     and (rx.side is not null or f.b = 'thornwild')
  on conflict do nothing;
end $$;

-- Player pushes, added up until the next tick. amt > 0 helps side win_side.
create or replace function public.war_push_sides(win_side text, lose_side text, amt numeric) returns void
language sql security definer set search_path = public as $$
  update public.war_fronts set pending = pending + case when a = win_side then amt else -amt end
   where (a = win_side and b = lose_side) or (a = lose_side and b = win_side)
$$;

-- A monster killed: pushes for the killer's side on every front the land belongs to, and counts for a contract.
create or replace function public.war_kill(cid uuid, p_zone text) returns void
language plpgsql security definer set search_path = public as $$
declare s text; f record; k public.war_contracts;
begin
  select side into s from public.characters where id = cid;
  if s is null or s = 'ashcross' then return; end if;
  for f in select fr.* from public.zones z join public.war_front_lands l on l.region = z.region join public.war_fronts fr on fr.id = l.front
            where z.id = p_zone and s in (fr.a, fr.b) loop
    update public.war_fronts set pending = pending + case when f.a = s then public.war_kill_push() else -public.war_kill_push() end where id = f.id;
    update public.war_contracts set done = done + 1 where character_id = cid and front = f.id and expires_at > now() and done < need
      returning * into k;
    if k.character_id is not null and k.done >= k.need then
      update public.characters set gold = least(2000000000, gold::bigint + k.reward)::int where id = cid;
      update public.war_fronts set pending = pending + case when f.a = s then public.war_contract_push() else -public.war_contract_push() end where id = f.id;
      delete from public.war_contracts where character_id = cid;
      perform public.write_log(cid, 'info', format('War contract done on %s: the crown pays you %s gold.', f.name, k.reward));
    end if;
  end loop;
end $$;

-- Every 6 hours.
create or replace function public.war_tick() returns void
language plpgsql security definer set search_path = public as $$
declare f public.war_fronts; m int; win text; lose text; pick public.regions;
begin
  for f in select * from public.war_fronts order by sort for update loop
    m := f.meter + round((random() * 2 - 1) * public.war_tick_push())::int
         + round(greatest(-40, least(40, f.pending)))::int
         - case when f.b = 'thornwild' then public.war_thorn_push() else 0 end;
    m := greatest(-100, least(100, m));
    update public.war_fronts set meter = m, pending = 0, ticked_at = now() where id = f.id;
    if abs(m) >= 100 then
      win := case when m > 0 then f.a else f.b end;
      lose := case when m > 0 then f.b else f.a end;
      -- The loser's front land with the most winner neighbours falls first.
      select rx.* into pick from public.war_front_lands l join public.regions rx on rx.id = l.region
       where l.front = f.id and public.war_land_side(rx) = lose and public.war_land_ok(rx)
       order by (select count(*) from public.region_roads rr join public.regions ry on ry.id = case when rr.a = rx.id then rr.b else rr.a end
                  where rr.kind = 'road' and rx.id in (rr.a, rr.b) and public.war_land_side(ry) = win) desc, rx.min_level, rx.id
       limit 1;
      if pick.id is not null then
        update public.regions set side = case when win = 'thornwild' then null else win end where id = pick.id;
        insert into public.war_flips (front, region, from_side, to_side) values (f.id, pick.id, lose, win);
        update public.war_fronts set meter = 0, flipped_at = now() where id = f.id;
        perform public.system_chat(format('War news from %s: %s falls to %s.', f.name, pick.name, public.war_side_name(win)));
        perform public.war_refresh_lands();
      else
        update public.war_fronts set meter = case when m > 0 then 99 else -99 end where id = f.id;
      end if;
    end if;
  end loop;
  delete from public.war_flips where at < now() - interval '30 days';
end $$;

create or replace function public.war_contract_need() returns int language sql immutable as $$ select 25 $$;

-- The war board: every front, its meter and lands, recent flips, my contract and what I may take.
create or replace function public.war_board() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character(); cap text;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select z.id into cap from public.sides s join public.zones z on z.name = s.capital and z.city where s.id = c.side;
  return jsonb_build_object(
    'side', c.side, 'at_capital', cap is not null and c.location = cap, 'capital', cap,
    'need', public.war_contract_need(), 'reward', 20 * greatest(1, c.level),
    'fronts', (select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'a', f.a, 'b', f.b, 'name', f.name, 'why', f.why,
        'meter', f.meter, 'ticked_at', f.ticked_at, 'mine', c.side in (f.a, f.b),
        'lands', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'name', r.name, 'side', public.war_land_side(r), 'level', r.min_level)
                                            order by public.war_land_side(r) = f.a desc, r.min_level), '[]'::jsonb)
                    from public.war_front_lands l join public.regions r on r.id = l.region where l.front = f.id)
      ) order by f.sort), '[]'::jsonb) from public.war_fronts f),
    'flips', (select coalesce(jsonb_agg(jsonb_build_object('front', w.front, 'region', w.region, 'name', r.name,
        'from', w.from_side, 'to', w.to_side, 'at', w.at) order by w.at desc), '[]'::jsonb)
      from (select * from public.war_flips order by at desc limit 12) w left join public.regions r on r.id = w.region),
    'contract', (select to_jsonb(k) from public.war_contracts k where k.character_id = c.id and k.expires_at > now()),
    'next_tick', date_trunc('hour', now()) + make_interval(hours => 6 - extract(hour from now())::int % 6));
end $$;

create or replace function public.war_take(p_front text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); f public.war_fronts; cap text;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into f from public.war_fronts where id = p_front;
  if f.id is null or c.side is null or c.side not in (f.a, f.b) then
    raise exception 'Your side does not fight on that front' using detail = public.err_ev('e_war_not_your_front', '[]'::jsonb);
  end if;
  select z.id into cap from public.sides s join public.zones z on z.name = s.capital and z.city where s.id = c.side;
  if cap is null or c.location is distinct from cap then
    raise exception 'War contracts are taken at the war board in your capital' using detail = public.err_ev('e_war_at_capital', '[]'::jsonb);
  end if;
  delete from public.war_contracts where character_id = c.id and expires_at <= now();
  if exists (select 1 from public.war_contracts where character_id = c.id) then
    raise exception 'You already have a war contract' using detail = public.err_ev('e_war_have_contract', '[]'::jsonb);
  end if;
  insert into public.war_contracts (character_id, front, need, reward, expires_at)
    values (c.id, f.id, public.war_contract_need(), 20 * greatest(1, c.level), now() + interval '24 hours');
end $$;

create or replace function public.war_drop() returns void
language sql security definer set search_path = public as $$
  delete from public.war_contracts where character_id = (select id from public.my_character())
$$;

-- Hooks: monster kills (solo fights) and open-world PvP wins over the other side of a front.
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  $a$    update public.characters set gold = gold + b.gold, kills = kills + 1 where id = c.id;$a$,
  $b$    update public.characters set gold = gold + b.gold, kills = kills + 1 where id = c.id;
    perform public.war_kill(c.id, c.location);   /* v0206 wars */$b$);

select pg_temp.patch('public.pvp_finish(public.pvp_fights,text)'::regprocedure,
  $a$  p := public.pvp_say(p, 'info', format('%s is safe from attacks for 10 minutes.', l.name));$a$,
  $b$  perform public.war_push_sides(w.side, l.side, public.war_pvp_push());   /* v0206 wars */
  p := public.pvp_say(p, 'info', format('%s is safe from attacks for 10 minutes.', l.name));$b$);

select pg_temp.patch('public.admin_tr_content()'::regprocedure,
$a$      union all select 'NPCs & quests', name, 'Tavern companion' from public.mercenaries$a$,
$b$      union all select 'Hero & races', name, 'War front: ' || id from public.war_fronts
      union all select 'Hero & races', why, 'War front: ' || name from public.war_fronts
      union all select 'NPCs & quests', name, 'Tavern companion' from public.mercenaries$b$);

select public.war_refresh_lands();

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'tv-war-tick';
    perform cron.schedule('tv-war-tick', '0 */6 * * *', 'select public.war_tick()');
  end if;
end $$;

revoke execute on function public.war_land_side(public.regions), public.war_side_name(text), public.war_tick_push(), public.war_thorn_push(),
  public.war_kill_push(), public.war_pvp_push(), public.war_contract_push(), public.war_land_ok(public.regions), public.war_refresh_lands(),
  public.war_push_sides(text, text, numeric), public.war_kill(uuid, text), public.war_tick(), public.war_contract_need()
  from public, anon, authenticated;
revoke execute on function public.war_board(), public.war_take(text), public.war_drop() from public, anon;
grant execute on function public.war_board(), public.war_take(text), public.war_drop() to authenticated;
