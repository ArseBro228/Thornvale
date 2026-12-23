-- ---------------------------------------------------------------------------------------------------------------
-- 1. Worldsend has broken to pieces. Chains hold them together, and the wind decides who gets across. Rules in docs/DEVELOPMENT.md "Worldsend".
-- ---------------------------------------------------------------------------------------------------------------
insert into public.combat_tune (key, val, note) values
  ('chain_turns', 3, 'Worldsend: somebody who waits at a chain waits for at most so many turns of the wind (90 minutes each)'),
  ('chain_behind', 0.75, 'the way over a chain with the wind behind, in parts of the usual time'),
  ('chain_against', 1.25, 'the way over a chain with the wind in the face, in parts of the usual time'),
  ('giant_chain', 0.45, 'two heroes chained together: what each of them loses when not exactly one of the two defends, in parts of their health'),
  ('giant_ledge', 0.5, 'the ground breaks: what everybody loses who does not defend when fewer than half of the heroes do, in parts of their health')
on conflict (key) do nothing;

-- chain: the way it leads from a to b, 0 to 7 as the wind (0 = towards greater x, 2 = towards greater y); null = a road like any other. rim: a land at the edge of the world, and where nothing lies.
alter table public.region_roads add column if not exists chain int;
alter table public.region_roads drop constraint if exists region_roads_chain_check;
alter table public.region_roads add constraint region_roads_chain_check check (chain between 0 and 7);
alter table public.regions add column if not exists rim int;
alter table public.regions drop constraint if exists regions_rim_check;
alter table public.regions add constraint regions_rim_check check (rim between 0 and 7);

-- When this wind turns (or goes on for another hour and a half).
create or replace function public.wind_until(t timestamptz) returns timestamptz language sql immutable set search_path to 'public' as $$
  select to_timestamp((floor(extract(epoch from t) / 5400) + 1) * 5400)
$$;
-- 1 = the wind is behind somebody who walks this way, -1 = in the face, 0 = it blows across. Mirror: src/lib/chains.ts.
create or replace function public.chain_course(p_chain int, p_wind int) returns int language sql immutable set search_path to 'public' as $$
  select case (p_chain - p_wind + 16) % 8 when 0 then 1 when 1 then 1 when 7 then 1 when 2 then 0 when 6 then 0 else -1 end
$$;
-- How many seconds somebody waits at a chain until the wind no longer blows across it. After three turns of the wind they go anyway, on their hands and knees.
create or replace function public.chain_wait(p_chain int, t timestamptz) returns numeric language plpgsql stable security definer set search_path to 'public' as $$
declare a timestamptz := t;
begin
  if p_chain is null then return 0; end if;
  for i in 1 .. public.ct('chain_turns')::int loop
    exit when public.chain_course(p_chain, public.sea_wind(a)) <> 0;
    a := public.wind_until(a);
  end loop;
  return extract(epoch from a - t);
end $$;
create or replace function public.chain_pace(p_chain int, t timestamptz) returns numeric language plpgsql stable security definer set search_path to 'public' as $$
begin
  if p_chain is null then return 1; end if;
  return case public.chain_course(p_chain, public.sea_wind(t)) when 1 then public.ct('chain_behind') else public.ct('chain_against') end;
end $$;
-- While the wind blows in over the edge, it throws up what has ever fallen off: twice as much is dug, cut, picked and fished in the lands of the rim.
create or replace function public.rim_open(p_rim int, p_wind int) returns boolean language sql immutable set search_path to 'public' as $$
  select coalesce((p_wind - p_rim + 16) % 8 in (3, 4, 5), false)
$$;

select pg_temp.patch('public.journey_leg_untolled(uuid, text, timestamptz)', 'bt int; hold numeric', 'bt int; ch int; hold numeric');
select pg_temp.patch('public.journey_leg_untolled(uuid, text, timestamptz)', 'select rr.seconds, rr.beat into secs, bt from', 'select rr.seconds, rr.beat, case when rr.a = cur then rr.chain else (rr.chain + 4) % 8 end into secs, bt, ch from');
select pg_temp.patch('public.journey_leg_untolled(uuid, text, timestamptz)', 'hold := public.beat_wait(bt, p_at); secs := secs + hold;',
  'hold := public.beat_wait(bt, p_at) + public.chain_wait(ch, p_at); secs := secs * public.chain_pace(ch, p_at + make_interval(secs => hold)) + hold;');
select pg_temp.patch('public.journey_leg_untolled(uuid, text, timestamptz)', $a$perform public.write_log(cid, 'info', format('The way to %s is closed. You sit down and wait for the next beat of the heart.', r.name));$a$,
  $b$perform public.write_log(cid, 'info', case when ch is null then format('The way to %s is closed. You sit down and wait for the next beat of the heart.', r.name)
      else format('The wind blows across the chain to %s. You hold on to something and wait until it turns.', r.name) end);$b$);
create or replace function public.beat_rich(p_region text, t timestamptz) returns numeric language plpgsql stable security definer set search_path to 'public' as $$
declare r record;
begin
  select x.beat, x.rim into r from public.regions x where x.id = p_region;
  return case when public.beat_open(r.beat, t) or (r.rim is not null and public.rim_open(r.rim, public.sea_wind(t))) then public.ct('beat_rich') else 0 end;
end $$;
select pg_temp.patch('public.gather_finish_v0206(uuid)', 'and rb.beat is not null) then public.beat_until(at) end);', 'and rb.beat is not null) then public.beat_until(at) end,
                case when exists (select 1 from public.regions rb where rb.id = z.region and rb.rim is not null) then public.wind_until(at) end);');
-- The map shows which chains swing: this wind and the next four.
select pg_temp.patch('public.clime_map()', $a$'season', public.season_at(now()),$a$, $b$'season', public.season_at(now()),
    'winds', (select jsonb_agg(public.sea_wind(now() + make_interval(secs => 5400 * i)) order by i) from generate_series(0, 4) i), 'wind_until', public.wind_until(now()),$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Two more things a giant can do: it chains two heroes together, and it breaks the ground under the party.
-- ---------------------------------------------------------------------------------------------------------------
alter table public.monsters drop constraint if exists monsters_tricks_check;
alter table public.monsters add constraint monsters_tricks_check check (tricks <@ array['grip', 'blow', 'sweep', 'snuff', 'stare', 'chain', 'ledge']);

-- gi.cn: the turn of the chain, gi.ch: who is chained to whom, [[hero, hero], …] · gi.lg: the turn the ground breaks.
-- A giant that knows both the long breath and the chain (or the eye and the ledge) takes turns: only the Last Titan does.
select pg_temp.patch('public.giant_plan(public.party_fights)', $a$elsif k = 3 and tr ? 'snuff' then$a$, $b$elsif k = 3 and tr ? 'chain' and not (tr ? 'snuff' and g.turn / 6 % 2 = 1) then g := public.giant_chain(g, nm);   /* Worldsend */
  elsif k = 0 and tr ? 'ledge' and not (tr ? 'stare' and g.turn / 6 % 2 = 1) then
    g.m_state := public.gi_set(g.m_state - 'next' - 'counter', jsonb_build_object('lg', g.turn));
    g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_crack', jsonb_build_array(nm, public.gi_stand(g)), format('%s stamps, and the ground cracks from one end to the other. Heroes who must Defend this turn to hold it together: %s.', nm, public.gi_stand(g)));
  elsif k = 3 and tr ? 'snuff' then$b$);
select pg_temp.patch('public.giant_act(public.party_fights)', '"sn":null,"st":null}', '"sn":null,"st":null,"cn":null,"ch":null,"lg":null}');
select pg_temp.patch('public.giant_act(public.party_fights)', $a$  if (gi ->> 'sn')::int = g.turn or$a$, $b$  if (gi ->> 'cn')::int = g.turn or (gi ->> 'lg')::int = g.turn then g := public.giant_break(g, nm, soft); return g; end if;   /* Worldsend */
  if (gi ->> 'sn')::int = g.turn or$b$);

-- Half of the heroes, rounded down, have to hold the ground.
create or replace function public.gi_stand(g public.party_fights) returns int language plpgsql stable security definer set search_path to 'public' as $$
begin
  return (select count(*) / 2 from public.battles b where b.group_id = g.id and b.status = 'active')::int;
end $$;
-- One pair for every five heroes; a hero alone is chained to nobody.
create or replace function public.giant_chain(g public.party_fights, nm text) returns public.party_fights language plpgsql security definer set search_path to 'public' as $$
declare ids uuid[]; who text[]; n int; pairs jsonb := '[]'::jsonb;
begin
  select array_agg(q.character_id order by q.r), array_agg(q.w order by q.r) into ids, who from (select b.character_id, b.hero ->> 'name' w, public.rnd() r from public.battles b where b.group_id = g.id and b.status = 'active' order by b.id) q;
  n := least(coalesce(cardinality(ids), 0) / 2, ceil(coalesce(cardinality(ids), 0) / 5.0)::int);
  if n < 1 then return g; end if;
  for i in 1 .. n loop
    pairs := pairs || jsonb_build_array(jsonb_build_array(ids[2 * i - 1], ids[2 * i]));
    g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_chain', jsonb_build_array(nm, who[2 * i - 1], who[2 * i]),
      format('%s throws a chain round %s and %s, and pulls. One of the two must Defend, and the other must not.', nm, who[2 * i - 1], who[2 * i]));
  end loop;
  g.m_state := public.gi_set(g.m_state, jsonb_build_object('cn', g.turn, 'ch', pairs));
  return g;
end $$;
create or replace function public.giant_break(g public.party_fights, nm text, soft numeric) returns public.party_fights language plpgsql security definer set search_path to 'public' as $$
declare gi jsonb := g.m_state -> 'gi'; chain boolean := (gi ->> 'cn')::int = g.turn; b public.battles; p jsonb; hit uuid[] := '{}'; who text; n int; n0 int; hp0 int; sh0 int; two int;
begin
  if chain then
    for p in select value from jsonb_array_elements(coalesce(gi -> 'ch', '[]'::jsonb)) loop
      select count(*), count(*) filter (where x.guarding), string_agg(x.hero ->> 'name', ' & ' order by x.id) into two, n, who
        from public.battles x where x.group_id = g.id and x.status = 'active' and x.character_id in ((p ->> 0)::uuid, (p ->> 1)::uuid);
      if two < 2 then g.log := g.log || public.log_ev(g.turn, 'info', 'l_gi_chain_off', '[]'::jsonb, 'The chain falls to the ground. There is nobody at the other end.');
      elsif n = 1 then g.log := g.log || public.log_ev(g.turn, 'hero', 'l_gi_chain_ok', jsonb_build_array(who), format('%s: one holds, the other strikes. The chain breaks.', who));
      else
        hit := hit || array[(p ->> 0)::uuid, (p ->> 1)::uuid];
        g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_chain_bad', jsonb_build_array(who), format('%s pull the same way. The chain drags both of them over the stones.', who));
      end if;
    end loop;
  else
    select count(*), string_agg(x.hero ->> 'name', ', ' order by x.id) into n, who from public.battles x where x.group_id = g.id and x.status = 'active' and x.guarding;
    if n >= public.gi_stand(g) then
      g.log := g.log || case when n = 0 then public.log_ev(g.turn, 'info', 'l_gi_ledge_one', '[]'::jsonb, 'The ground carries one. It would not carry two.')
                             else public.log_ev(g.turn, 'hero', 'l_gi_ledge_ok', jsonb_build_array(who), format('The ground holds. On their knees: %s.', who)) end;
    else
      select coalesce(array_agg(x.character_id), '{}') into hit from public.battles x where x.group_id = g.id and x.status = 'active' and not x.guarding;
      g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_ledge_bad', '[]'::jsonb, 'Too many of you are on their feet. The ground breaks, and everybody who stands falls with it.');
    end if;
  end if;
  for b in select * from public.battles x where x.group_id = g.id and x.status = 'active' and x.character_id = any(hit) order by x.id for update loop
    b := public.party_pull(b, g); n0 := jsonb_array_length(b.log); hp0 := b.hero_hp; sh0 := b.shield;
    b := public.giant_hurt(b, public.ct(case when chain then 'giant_chain' else 'giant_ledge' end) * soft);
    g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_hit', jsonb_build_array(b.hero ->> 'name', hp0 - b.hero_hp + sh0 - b.shield), format('%s takes %s.', b.hero ->> 'name', hp0 - b.hero_hp + sh0 - b.shield));
    g := public.party_copy_log(g, b, n0); g := public.party_push(g, b);
    if b.status = 'lost' then perform public.battle_conclude(b); else perform public.battle_save(b); end if;
  end loop;
  if chain then g.m_state := public.gi_set(g.m_state, '{"cn":null,"ch":null}');
  else
    if g.stunned then g.stunned := false; g.m_state := g.m_state || jsonb_build_object('stun_ok', g.turn + 1 + public.ct('stun_guard')::int); end if;
    g.m_state := public.gi_set(g.m_state - 'next' - 'counter', jsonb_build_object('lg', null, 'did', g.turn));
  end if;
  return g;
end $$;

-- What a hero does about it when nobody plays by hand: 'hold' = Defend, 'free' = anything but Defend, null = it is not about them.
-- Of two who are chained together the one holds who already does, then whoever is in its grip (they can do nothing else), then the one with more health.
create or replace function public.gi_duty(g public.party_fights, cid uuid) returns text language plpgsql stable security definer set search_path to 'public' as $$
declare gi jsonb := g.m_state -> 'gi'; p jsonb;
begin
  if (gi ->> 'cn')::int = g.turn then
    select value into p from jsonb_array_elements(coalesce(gi -> 'ch', '[]'::jsonb)) where value ? cid::text;
    if p is null or (select count(*) from public.battles b where b.group_id = g.id and b.status = 'active' and p ? b.character_id::text) < 2 then return null; end if;
    return (select case when b.character_id = cid then 'hold' else 'free' end from public.battles b where b.group_id = g.id and b.status = 'active' and p ? b.character_id::text
             order by b.guarding desc, b.h_state ? 'grip' desc, b.hero_max_hp desc, b.id limit 1);
  elsif (gi ->> 'lg')::int = g.turn then
    return (select case when q.k <= public.gi_stand(g) then 'hold' end
              from (select b.character_id, row_number() over (order by b.guarding desc, b.h_state ? 'grip' desc, b.hero_max_hp desc, b.id) k
                      from public.battles b where b.group_id = g.id and b.status = 'active') q where q.character_id = cid);
  end if;
  return null;
end $$;
select pg_temp.patch('public.party_auto_pick(public.battles, public.party_fights, jsonb)', $a$ who text; bare boolean; sealed boolean; sid text;$a$, $b$ who text; bare boolean; sealed boolean; sid text; duty text := public.gi_duty(g, b.character_id);$b$);
select pg_temp.patch('public.party_auto_pick(public.battles, public.party_fights, jsonb)', $a$or ((g.m_state -> 'gi' ->> 'sn')::int = g.turn and public.gi_keeps(g, b.character_id))) and not b.guarding and ($a$,
  $b$or ((g.m_state -> 'gi' ->> 'sn')::int = g.turn and public.gi_keeps(g, b.character_id)) or duty is not distinct from 'hold') and not b.guarding and (duty is not distinct from 'hold' or $b$);
-- Somebody who must not Defend does not do it for a friend either.
select pg_temp.patch('public.party_auto_pick(public.battles, public.party_fights, jsonb)', $a$  if role = 'tank' then$a$, $b$  if role = 'tank' and duty is distinct from 'free' then$b$);
select pg_temp.patch('public.party_auto_pick(public.battles, public.party_fights, jsonb)', $a$    if sid is not null then return 'skill:' || sid; end if;
  end if;
  return 'attack';$a$, $b$    if sid is not null and not (duty is not distinct from 'free' and exists (select 1 from public.skills k where k.id = split_part(sid, '@', 1) and k.guard)) then return 'skill:' || sid; end if;
  end if;
  return 'attack';$b$);
