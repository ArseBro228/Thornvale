-- v0.20.5: open-world PvP (world overhaul, stage 6). Re-runnable.
--
-- Where a hero may attack another hero standing in the same area:
--   * cities, towns, guild cities, settlements and Hearthmoor Isle: nobody, ever;
--   * kingdom lands and the Thornwild: anyone except your own kingdom and your own guild, and not 8 or more levels below you;
--   * the neutral lands of Ashcross: everyone, guildmates and kingdom-mates too, with no level limit. Attacking a hero
--     10 or more levels below you there wins no gold and puts a bounty on your head.
-- The fight is the live ring fight (30 s turns; a defender who does not act fights on instinct). Nobody is hurt for
-- real, but the loser drops 5% of the gold they carry to the winner and is safe from attacks for 10 minutes. The same
-- attacker cannot hit the same hero again for 30 minutes. Ranked duels (rating, ladder) only count in the six capitals
-- and Ashcross. Kaldmark's Shieldwall (+5% damage and health) and bounty, and Sunreach's hired armies (-5% health),
-- now work in open-world fights. No new cron: open fights use the pvp_fights table and its settle job.

alter table public.pvp_fights add column if not exists open boolean not null default false;
alter table public.pvp_fights add column if not exists gank boolean not null default false;
alter table public.characters add column if not exists pvp_safe_until timestamptz;
alter table public.characters add column if not exists pvp_bounty integer not null default 0;
create index if not exists pvp_fights_open_pair on public.pvp_fights (challenger, target, created_at) where open;

create or replace function public.pvp_attack_cd() returns interval language sql immutable as $$ select interval '30 minutes' $$;
create or replace function public.pvp_safe_for() returns interval language sql immutable as $$ select interval '10 minutes' $$;
create or replace function public.pvp_drop_pct() returns numeric language sql immutable as $$ select 0.05 $$;
create or replace function public.pvp_level_gap() returns int language sql immutable as $$ select 8 $$;
create or replace function public.pvp_gank_gap() returns int language sql immutable as $$ select 10 $$;

create or replace function public.on_isle(p_region text) returns boolean language sql immutable as $$
  select p_region in ('hearthmoor_vale', 'hollin_farm', 'quarry_road', 'millbrook', 'eastmarch')
$$;

-- 'none' (safe), 'kingdom' (enemies only) or 'open' (everyone).
create or replace function public.pvp_area(p_zone text) returns text
language sql stable security definer set search_path = public as $$
  select coalesce((
    select case when z.city or z.settlement is not null or r.id is null or public.on_isle(r.id) or r.water then 'none'
                when r.side = 'ashcross' then 'open'
                else 'kingdom' end
      from public.zones z left join public.regions r on r.id = z.region
     where z.id = p_zone), 'none')
$$;

-- Ranked duels count only in the six capitals and Ashcross.
create or replace function public.pvp_ranked_at(p_zone text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.zones z join public.sides s on s.capital = z.name where z.id = p_zone and z.city)
$$;

create or replace function public.pvp_kingdom(p_side text) returns boolean language sql immutable as $$
  select p_side is not null and p_side <> 'ashcross'
$$;

create or replace function public.pvp_side_fx(cid uuid, k text) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce((s.fx ->> k)::numeric, 0) from public.characters c join public.sides s on s.id = c.side where c.id = cid
$$;

-- An open-world fighter: the ring fighter with the side's open-PvP perks.
create or replace function public.pvp_open_fighter(cid uuid, p_side text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare f jsonb := public.pvp_fighter_live(cid, p_side); dm numeric; hm numeric;
begin
  dm := 1 + public.pvp_side_fx(cid, 'pvp_pct');
  hm := 1 + public.pvp_side_fx(cid, 'pvp_pct') + public.pvp_side_fx(cid, 'pvp_hp_pct');
  if dm <> 1 then f := f || jsonb_build_object('atk', round(public.pvp_fn(f, 'atk') * dm, 2)); end if;
  if hm <> 1 then
    f := f || jsonb_build_object('hp', greatest(1, round(public.pvp_fn(f, 'hp') * hm)), 'max', greatest(1, round(public.pvp_fn(f, 'max') * hm)));
  end if;
  return f;
end $$;

-- Why c may not attack t here, as an error; null when the attack is allowed. Same checks the client shows.
create or replace function public.pvp_attack_check(c public.characters, t public.characters) returns void
language plpgsql stable security definer set search_path = public as $$
declare area text := public.pvp_area(c.location); gc uuid; gt uuid;
begin
  if t.id = c.id then raise exception 'You cannot challenge yourself' using detail = public.err_ev('e_cannot_challenge_yourself', '[]'::jsonb); end if;
  if t.location is distinct from c.location or t.seen_at < now() - public.nearby_window() then
    raise exception '% is not here', t.name using detail = public.err_ev('e_not_here', jsonb_build_array(t.name));
  end if;
  if area = 'none' then raise exception 'Nobody may fight here: this is a safe place' using detail = public.err_ev('e_pvp_safe_place', '[]'::jsonb); end if;
  if area = 'kingdom' then
    if c.side is null or t.side is null then
      raise exception 'Heroes who have not chosen a side can only fight in the neutral lands' using detail = public.err_ev('e_pvp_no_side', '[]'::jsonb);
    end if;
    if c.side = t.side then raise exception '% serves your own side', t.name using detail = public.err_ev('e_pvp_same_side', jsonb_build_array(t.name)); end if;
    select guild_id into gc from public.guild_members where character_id = c.id;
    select guild_id into gt from public.guild_members where character_id = t.id;
    if gc is not null and gc = gt then raise exception '% is in your guild', t.name using detail = public.err_ev('e_pvp_same_guild', jsonb_build_array(t.name)); end if;
    if t.level <= c.level - public.pvp_level_gap() then
      raise exception '% is too far below your level to attack outside the neutral lands', t.name using detail = public.err_ev('e_pvp_too_low', jsonb_build_array(t.name));
    end if;
  end if;
  if t.pvp_safe_until > now() then
    raise exception '% was beaten a moment ago and cannot be attacked yet', t.name using detail = public.err_ev('e_pvp_target_safe', jsonb_build_array(t.name));
  end if;
  if exists (select 1 from public.pvp_fights where open and challenger = c.id and target = t.id and created_at > now() - public.pvp_attack_cd()) then
    raise exception 'You attacked % less than 30 minutes ago', t.name using detail = public.err_ev('e_pvp_attack_again', jsonb_build_array(t.name));
  end if;
end $$;

-- Free enough to be attacked or to attack: idle, hunting, gathering or walking. Not in a fight, a group hunt or on the road.
create or replace function public.pvp_free(a text) returns boolean language sql immutable as $$
  select a is null or a in ('hunt', 'gather', 'walk')
$$;

create or replace function public.pvp_attack(p_target uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); t public.characters; p public.pvp_fights; f jsonb := '[]'::jsonb;
  ord jsonb; u uuid; rid bigint; gank boolean;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  -- Lock both heroes in a fixed order so two attacks at once cannot both start.
  perform 1 from public.characters where id in (c.id, p_target) order by id for update;
  select * into c from public.characters where id = c.id;
  select * into t from public.characters where id = p_target;
  if t.id is null then raise exception 'No such hero' using detail = public.err_ev('e_no_such_hero', '[]'::jsonb); end if;
  perform public.pvp_attack_check(c, t);
  if not public.pvp_free(c.action) then raise exception 'Finish what you are doing first' using detail = public.err_ev('e_finish_what_are_doing', '[]'::jsonb); end if;
  if not public.pvp_free(t.action) or exists (select 1 from public.pvp_fights where status = 'active' and t.id = any(side_a || side_b)) then
    raise exception '% is busy', t.name using detail = public.err_ev('e_busy', jsonb_build_array(t.name));
  end if;
  gank := public.pvp_area(c.location) = 'open' and t.level <= c.level - public.pvp_gank_gap();

  -- Both are pulled out of Auto-Battle, Group Auto-Battle, gathering and walking.
  foreach u in array array[c.id, t.id] loop
    select group_auto into rid from public.characters where id = u;
    if rid is not null then
      perform public.party_auto_release(u, rid, 'attacked by another hero');
      if (select count(*) from public.characters where group_auto = rid) < 2 then perform public.party_auto_end(rid, 'alone'); end if;
    end if;
    update public.characters set auto_monster = null, gather_auto = false, gather_left = 0, walk_route = '{}' where id = u;
  end loop;
  -- Attacking ends your own protection. A gank puts a price on your head.
  update public.characters set pvp_safe_until = null,
         pvp_bounty = least(100000000, pvp_bounty + case when gank then 25 * c.level else 0 end)
   where id = c.id;

  insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, open, gank, status)
    values (c.location, c.id, t.id, array[c.id], array[t.id], '1v1', 0, true, gank, 'pending') returning * into p;
  f := jsonb_build_array(public.pvp_open_fighter(c.id, 'a'), public.pvp_open_fighter(t.id, 'b'));
  select jsonb_agg(e.ord - 1 order by public.pvp_fn(e.f, 'speed') desc, random()) into ord
    from jsonb_array_elements(f) with ordinality e(f, ord);
  update public.characters set action = 'pvp', action_zone = p.location, action_ends_at = null, action_started_at = now()
   where id in (c.id, t.id);
  update public.pvp_fights set status = 'cancelled', ended_at = now()
   where status = 'pending' and id <> p.id and (challenger in (c.id, t.id) or target in (c.id, t.id));
  p.live := true; p.status := 'active'; p.started_at := now(); p.log := '[]'::jsonb;
  p.state := jsonb_build_object('f', f, 'order', ord, 'pos', 0, 'round', 1, 'dist', 3, 'actor', null);
  p := public.pvp_say(p, 'info', format('%s attacks %s!', c.name, t.name));
  if gank then p := public.pvp_say(p, 'info', format('%s is far below %s. There is no gold in this fight, and a bounty is now on %s.', t.name, c.name, c.name)); end if;
  p := public.pvp_say(p, 'info', format('%s is quicker and moves first.', f -> (ord ->> 0)::int ->> 'name'));
  p := public.pvp_begin(p, now());
  update public.pvp_fights set live = true, started_at = p.started_at where id = p.id;
  perform public.pvp_save(p);
  perform public.write_log(t.id, 'info', format('%s attacks you! The fight is on.', c.name));
  return public.pvp_live_json(p, c.id);
end $$;

-- Ranked rating only for challenges in a capital or Ashcross; never for open-world attacks.
do $$ begin
  if not exists (select 1 from pg_proc where proname = 'pvp_finish_v0204') then
    alter function public.pvp_finish(public.pvp_fights, text) rename to pvp_finish_v0204;
  end if;
end $$;

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.pvp_finish_v0204(public.pvp_fights,text)'::regprocedure,
  $a$if cardinality(a) = 1 and cardinality(b) = 1 and p.siege_id is null then   /* v0168 */$a$,
  $b$if cardinality(a) = 1 and cardinality(b) = 1 and p.siege_id is null and not p.open and public.pvp_ranked_at(p.location) then   /* v0168 v0205 */$b$);

create or replace function public.pvp_finish(p public.pvp_fights, win text) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare w public.characters; l public.characters; drop_g int := 0; bonus int := 0; claim int := 0;
begin
  p := public.pvp_finish_v0204(p, win);
  if not p.open or win not in ('a', 'b') then return p; end if;
  select * into w from public.characters where id = case win when 'a' then p.side_a[1] else p.side_b[1] end for update;
  select * into l from public.characters where id = case win when 'a' then p.side_b[1] else p.side_a[1] end for update;
  -- A ganker who wins gets nothing from it.
  if not (p.gank and w.id = p.challenger) then
    drop_g := floor(greatest(0, l.gold) * public.pvp_drop_pct())::int;
    if public.pvp_side_fx(w.id, 'pvp_bounty') > 0 and public.pvp_kingdom(l.side) and l.side is distinct from w.side then
      bonus := 10 * l.level;
    end if;
    claim := l.pvp_bounty;
  end if;
  update public.characters set gold = gold - drop_g, pvp_safe_until = now() + public.pvp_safe_for(),
         pvp_bounty = case when claim > 0 then 0 else pvp_bounty end
   where id = l.id;
  update public.characters set gold = least(2000000000, gold::bigint + drop_g + bonus + claim)::int where id = w.id;
  if drop_g > 0 then p := public.pvp_say(p, 'info', format('%s drops %s gold, and %s picks it up.', l.name, drop_g, w.name)); end if;
  if bonus > 0 then p := public.pvp_say(p, 'info', format('The crown pays %s a bounty of %s gold for an enemy of the realm.', w.name, bonus)); end if;
  if claim > 0 then p := public.pvp_say(p, 'info', format('%s claims the %s gold bounty on %s.', w.name, claim, l.name)); end if;
  p := public.pvp_say(p, 'info', format('%s is safe from attacks for 10 minutes.', l.name));
  perform public.write_log(l.id, 'info', case when drop_g > 0
    then format('%s beat you and took %s gold. Nobody can attack you for 10 minutes.', w.name, drop_g)
    else format('%s beat you. Nobody can attack you for 10 minutes.', w.name) end);
  if drop_g + bonus + claim > 0 then
    perform public.write_log(w.id, 'info', format('You beat %s and won %s gold.', l.name, drop_g + bonus + claim));
  end if;
  return p;
end $$;

-- nearby(): where you stand (safe, kingdom rules or open), whether duels are ranked here, your protection and bounty,
-- and per hero their side, bounty, protection and how long until you may attack them again.
do $$ begin
  if not exists (select 1 from pg_proc where proname = 'nearby_v0204') then
    alter function public.nearby() rename to nearby_v0204;
  end if;
end $$;

create or replace function public.nearby() returns jsonb
language plpgsql security definer set search_path = public as $$
declare r jsonb; c public.characters;
begin
  r := public.nearby_v0204();
  if r is null then return r; end if;
  c := public.my_character();
  return r || jsonb_build_object(
    'here', (select coalesce(jsonb_agg(h || jsonb_build_object('side', o.side, 'bounty', o.pvp_bounty,
                'safe_until', case when o.pvp_safe_until > now() then o.pvp_safe_until end,
                'hit_again', (select max(f.created_at) + public.pvp_attack_cd() from public.pvp_fights f
                               where f.open and f.challenger = c.id and f.target = o.id and f.created_at > now() - public.pvp_attack_cd()))
              order by ord), '[]'::jsonb)
               from jsonb_array_elements(r -> 'here') with ordinality e(h, ord)
               left join public.characters o on o.id = (h ->> 'id')::uuid),
    'pvp', jsonb_build_object('area', public.pvp_area(c.location), 'ranked', public.pvp_ranked_at(c.location),
      'side', c.side, 'safe_until', case when c.pvp_safe_until > now() then c.pvp_safe_until end, 'bounty', c.pvp_bounty,
      'level_gap', public.pvp_level_gap(), 'gank_gap', public.pvp_gank_gap()));
end $$;

revoke execute on function public.pvp_attack_cd(), public.pvp_safe_for(), public.pvp_drop_pct(), public.pvp_level_gap(),
  public.pvp_gank_gap(), public.on_isle(text), public.pvp_area(text), public.pvp_ranked_at(text), public.pvp_kingdom(text),
  public.pvp_side_fx(uuid, text), public.pvp_open_fighter(uuid, text), public.pvp_attack_check(public.characters, public.characters),
  public.pvp_free(text), public.pvp_finish(public.pvp_fights, text), public.pvp_finish_v0204(public.pvp_fights, text),
  public.nearby_v0204()
  from public, anon, authenticated;
revoke execute on function public.pvp_attack(uuid), public.nearby() from public, anon;
grant execute on function public.pvp_attack(uuid), public.nearby() to authenticated;
