-- ---------------------------------------------------------------------------------------------------------------
-- 1. No sun: on the Sunless Coast it is always night, except where a lamp burns. Rules in docs/DEVELOPMENT.md "The Sunless Coast".
-- ---------------------------------------------------------------------------------------------------------------
insert into public.combat_tune (key, val, note) values
  ('lamp_secs', 360, 'how long a log keeps a lamp of the Sunless Coast burning'),
  ('lamp_hours', 12, 'a lamp takes wood for this many hours at most'),
  ('dark_rich', 0.5, 'how much more the monsters leave in a land of the Sunless Coast whose lamp is out'),
  ('giant_dark', 0.35, 'what a hero''s blows lose when a giant has swallowed the light (two turns)'),
  ('giant_stare', 1.3, 'the hungry eye, in parts of a hero''s health, times that hero''s part of the damage of the turn')
on conflict (key) do nothing;

-- When and for how long the lamp of a land has burned. The rows of the last days stay: the hours of a hero who was away are counted afterwards, and they must find the light that was there.
create table if not exists public.lamp_lights (
  id bigint generated always as identity primary key,
  region text not null references public.regions (id) on delete cascade,
  lit_from timestamptz not null,
  lit_until timestamptz not null,
  by_id uuid references public.characters (id) on delete set null,
  by_name text not null,
  logs int not null default 0
);
create index if not exists lamp_lights_region on public.lamp_lights (region, lit_until);
alter table public.lamp_lights enable row level security;

create or replace function public.sunless(p_region text) returns boolean language sql immutable set search_path to 'public' as $$ select coalesce(p_region like 'sl\_%', false) $$;

-- Is it night in this land, and until when? The one place that knows about lamps: gloom, prowling, ambushes and the XP of the night all ask here.
create or replace function public.sun_phase(p_region text, t timestamptz, out night boolean, out until timestamptz) language plpgsql stable security definer set search_path to 'public' as $$
declare l record;
begin
  if not public.sunless(p_region) or not public.clime_on() then select p.night, p.until into night, until from public.clime_phase(t) p; return; end if;
  select x.lit_from, x.lit_until into l from public.lamp_lights x where x.region = p_region and x.lit_until > t order by x.lit_until limit 1;
  if l.lit_from is null then night := true; until := t + interval '1 day';
  elsif l.lit_from > t then night := true; until := l.lit_from;
  else night := false; until := l.lit_until; end if;
end $$;
create or replace function public.sun_night(p_region text, t timestamptz) returns boolean language plpgsql stable security definer set search_path to 'public' as $$
begin
  return (select p.night from public.sun_phase(p_region, t) p);
end $$;
-- The same for a hero, wherever they stand.
create or replace function public.hero_night(cid uuid, t timestamptz) returns boolean language plpgsql stable security definer set search_path to 'public' as $$
begin
  return public.sun_night((select z.region from public.characters c join public.zones z on z.id = c.location where c.id = cid), t);
end $$;
-- A land without a sun and without a burning lamp.
create or replace function public.lamp_dark(p_region text, t timestamptz) returns boolean language plpgsql stable security definer set search_path to 'public' as $$
begin
  return public.sunless(p_region) and public.sun_night(p_region, t);
end $$;

select pg_temp.patch('public.gloom_hp(public.characters, integer, integer, timestamptz)', 'ph := public.clime_phase(a);', 'ph := public.sun_phase(z.region, a);');
select pg_temp.patch('public.clime_until(text, timestamptz)', '(public.clime_phase(t)).until', '(public.sun_phase(z.region, t)).until');
select pg_temp.patch('public.clime_sig(text, timestamptz)', 'public.world_night(t)', 'public.sun_night(z.region, t)');
select pg_temp.patch('public.clime_xp(public.battles)', 'public.world_night(t)', 'public.sun_night(z.region, t)');
select pg_temp.patch('public.clime_road_ambush(text, text, timestamptz)', 'public.world_night(t)', 'public.sun_night(p_to, t)');
select pg_temp.patch('public.ambush_pick_at(uuid, text, numeric, timestamptz)', 'public.world_night(t)', 'public.sun_night((select zz.region from public.zones zz where zz.id = z), t)');
select pg_temp.patch('public.gather_finish_v0206(uuid)', 'public.world_night(public.play_now())', 'public.sun_night(z.region, public.play_now())');
select pg_temp.patch('public.night_watch(uuid)', 'public.world_night(now())', 'public.hero_night(cid, now())');
select pg_temp.patch('public.night_watch(uuid)', 'public.world_night(at)', 'public.hero_night(cid, at)');
select pg_temp.patch(p.oid::regprocedure, 'public.world_night(t)', 'public.sun_night(z.region, t)') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'rest_secs';
select pg_temp.patch('public.web_dmg(uuid)', 'public.world_night(public.play_now())', 'public.hero_night(cid, public.play_now())');
select pg_temp.patch('public.battle_cm_on_insert()', 'public.world_night(coalesce(new.started_at, now()))', 'public.hero_night(new.character_id, coalesce(new.started_at, now()))');
select pg_temp.patch('public.battle_aid(public.battles)', 'public.world_night(public.play_now())', 'public.hero_night(b.character_id, public.play_now())');
select pg_temp.patch('public.battle_deed_of(public.battles, timestamptz)', 'public.world_night(t)', 'public.hero_night(b.character_id, t)');
select pg_temp.patch('public.secret_deed(public.battles, public.monster_records)', 'public.world_night(b.started_at) or public.world_night(now())', 'public.hero_night(b.character_id, b.started_at) or public.hero_night(b.character_id, now())');
select pg_temp.patch('public.auto_ff(uuid, timestamptz)', 'public.world_night(t)', 'public.hero_night(cid, t)');
select pg_temp.patch('public.play_at(uuid[], timestamptz)', 'public.world_night(t), (select', '(select string_agg(public.hero_night(i, t)::text, '','' order by i) from unnest(ids) i), (select');
-- Skills that are stronger at night, and the souls of the ring, look at the sky the hero stands under.
create or replace function public.skill_moment(sk public.skills, tn int, last int, p_night boolean) returns public.skills language plpgsql stable set search_path to 'public' as $$
declare x numeric := 1;
begin
  if sk.fx ? 'wait' then x := x * (1 + (sk.fx ->> 'wait')::numeric * least(8, greatest(0, tn - coalesce(last, 0)))); end if;
  if sk.fx ? 'moon' then x := x * case when p_night then 1 + (sk.fx ->> 'moon')::numeric else 0.95 end; end if;
  if x <> 1 then
    sk.mult := round(sk.mult * x, 4); sk.exec_mult := round(sk.exec_mult * x, 4);
    sk.heal_pct := round(sk.heal_pct * x, 4); sk.shield_pct := round(sk.shield_pct * x, 4);
  end if;
  return sk;
end $$;
create or replace function public.skill_moment(sk public.skills, tn int, last int) returns public.skills language plpgsql stable set search_path to 'public' as $$
begin
  return public.skill_moment(sk, tn, last, public.world_night(public.play_now()));
end $$;
revoke all on function public.skill_moment(public.skills, int, int, boolean) from public, anon, authenticated;
select pg_temp.patch('public.battle_use_skill_v0348(public.battles, public.skills)', $a$public.skill_moment(sk, tn, (b.h_state -> 'lu' ->> sk.id)::int)$a$, $b$public.skill_moment(sk, tn, (b.h_state -> 'lu' ->> sk.id)::int, public.hero_night(b.character_id, public.play_now()))$b$);
select pg_temp.patch('public.pvp_use_skill_v0348(public.pvp_fights, integer, integer, public.skills)', $a$public.skill_moment(sk, rnd, (a -> 'lu' ->> sk.id)::int)$a$, $b$public.skill_moment(sk, rnd, (a -> 'lu' ->> sk.id)::int, public.hero_night(case when a ->> 'id' ~ '^[0-9a-f-]{36}$' then (a ->> 'id')::uuid end, public.play_now()))$b$);
select pg_temp.patch('public.pvp_fighter_live_v0345(uuid, text)', 'public.world_night(now())', 'public.hero_night(cid, now())');
select pg_temp.patch('public.clime_state(uuid)', 'ph := public.clime_phase(now());', 'ph := public.sun_phase(z.region, now());');
select pg_temp.patch('public.clime_state(uuid)', '''underground'', z.dungeon is not null,', '''underground'', z.dungeon is not null,
    ''lamp'', case when public.sunless(z.region) and z.dungeon is null then public.lamp_json(z.region) end,');
select pg_temp.patch('public.clime_map()', '''season'', public.season_at(now()),', '''season'', public.season_at(now()),
    ''lamps'', coalesce((select jsonb_object_agg(l.region, l.lit_until) from public.lamp_lights l where l.lit_from <= now() and l.lit_until > now()), ''{}''::jsonb),');

-- The lamp of a land: does it burn, until when, and who fed it last.
create or replace function public.lamp_json(p_region text) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  return coalesce((select jsonb_build_object('until', l.lit_until, 'by', l.by_name) from public.lamp_lights l
                    where l.region = p_region and l.lit_from <= now() and l.lit_until > now() order by l.lit_until desc limit 1), '{}'::jsonb);
end $$;

-- Wood for the lamp of the land the hero is in. It makes day for everybody there.
create or replace function public.lamp_feed(p_logs int) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); r public.regions; l public.lamp_lights; per numeric := public.ct('lamp_secs'); room numeric; n int; ends timestamptz;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select x.* into r from public.regions x join public.zones z on z.region = x.id where z.id = c.location;
  if not public.sunless(r.id) then raise exception 'There is no lamp here' using detail = public.err_ev('e_lamp_none', '[]'::jsonb); end if;
  if c.action in ('travel', 'fight', 'pvp') then raise exception 'You are busy' using detail = public.err_ev('e_lamp_busy', '[]'::jsonb); end if;
  perform pg_advisory_xact_lock(hashtext('lamp:' || r.id));
  select * into l from public.lamp_lights x where x.region = r.id and x.lit_until > now() order by x.lit_until desc limit 1 for update;
  room := public.ct('lamp_hours') * 3600 - coalesce(extract(epoch from l.lit_until - now()), 0);
  n := least(greatest(coalesce(p_logs, 0), 0), floor(room / per)::int);
  if n <= 0 then
    raise exception 'The lamp has wood for % hours already', public.ct('lamp_hours')::int using detail = public.err_ev('e_lamp_full', jsonb_build_array(public.ct('lamp_hours')::int));
  end if;
  perform public.camp_burn(c.id, n);
  if l.id is null then
    insert into public.lamp_lights (region, lit_from, lit_until, by_id, by_name, logs) values (r.id, now(), now() + make_interval(secs => n * per), c.id, c.name, n) returning lit_until into ends;
    delete from public.lamp_lights x where x.region = r.id and x.lit_until < now() - interval '8 days';
    perform public.write_log(c.id, 'info', format('You climb the post and light the lamp of %s. For a while there is a day here.', r.name));
  else
    update public.lamp_lights x set lit_until = x.lit_until + make_interval(secs => n * per), logs = x.logs + n, by_id = c.id, by_name = c.name where x.id = l.id returning lit_until into ends;
    perform public.write_log(c.id, 'info', format('You feed the lamp of %s with %s logs.', r.name, n));
  end if;
  perform public.quest_do(c.id, 'lamp', n);
  return public.lamp_json(r.id);
end $$;
insert into public.play_rules (fn, kind) values ('lamp_feed', 'act') on conflict (fn) do nothing;
revoke all on function public.lamp_feed(int) from public, anon;
grant execute on function public.lamp_feed(int) to authenticated;

-- What lives in the dark has more on it.
create or replace function public.dark_tries(n int, p_monster text, t timestamptz) returns int language plpgsql security definer set search_path to 'public' as $$
begin
  if not public.lamp_dark((select z.region from public.monsters m join public.zones z on z.id = m.zone_id where m.id = p_monster), t) then return n; end if;
  return floor(n * (1 + public.ct('dark_rich')) + public.rnd())::int;
end $$;
select pg_temp.patch('public.battle_material_drop()', $a$case when new.m_state ? 'gi' then 3 else 1 end$a$, $b$public.dark_tries(case when new.m_state ? 'gi' then 3 else 1 end, new.monster_id, coalesce(new.started_at, now()))$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Two more things a giant can do: it swallows the light, and it looks for whoever shines the most.
-- ---------------------------------------------------------------------------------------------------------------
alter table public.monsters drop constraint if exists monsters_tricks_check;
alter table public.monsters add constraint monsters_tricks_check check (tricks <@ array['grip', 'blow', 'sweep', 'snuff', 'stare']);

-- gi.sn: the turn it swallows the light, if nobody defends in it · gi.st: the turn of the hungry eye.
select pg_temp.patch('public.giant_plan(public.party_fights)', $a$ format('%s crouches low: at the end of this turn it sweeps the whole field. Defend!', nm));
  end if;$a$, $b$ format('%s crouches low: at the end of this turn it sweeps the whole field. Defend!', nm));
  elsif k = 3 and tr ? 'snuff' then
    g.m_state := public.gi_set(g.m_state, jsonb_build_object('sn', g.turn));
    g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_breath', jsonb_build_array(nm, public.gi_flame(g)), format('%s draws a long breath, and every flame leans towards it. Heroes who must Defend this turn to shelter the light: %s.', nm, public.gi_flame(g)));
  elsif k = 0 and tr ? 'stare' then
    g.m_state := public.gi_set(g.m_state - 'next' - 'counter', jsonb_build_object('st', g.turn));
    g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_eye', jsonb_build_array(nm), format('%s opens its hungry eye. At the end of this turn it strikes whoever has hurt it the most in it. Strike it evenly!', nm));
  end if;$b$);
select pg_temp.patch('public.giant_act(public.party_fights)', '{"blow":null,"bt":null,"sw":null}', '{"blow":null,"bt":null,"sw":null,"sn":null,"st":null}');
select pg_temp.patch('public.giant_act(public.party_fights)', $a$  heavy := (gi ->> 'bt')::int = g.turn;$a$, $b$  if (gi ->> 'sn')::int = g.turn or (gi ->> 'st')::int = g.turn then g := public.giant_light(g, nm, soft); return g; end if;   /* the Sunless Coast */
  heavy := (gi ->> 'bt')::int = g.turn;$b$);

-- A big party has more work with one monster than four heroes have, and each of them has more of it: it gets more turns. Mirror: PARTY.turns in src/lib/bigparty.ts.
insert into public.combat_tune (key, val, note) values ('party_turns', 5, 'turns more before a monster slinks away, for every hero past party_full') on conflict (key) do nothing;
create or replace function public.party_turns(p_group bigint) returns int language plpgsql stable security definer set search_path to 'public' as $$
begin
  if p_group is null then return 0; end if;
  return (select public.ct('party_turns') * greatest(0, count(*) - public.ct('party_full')) from public.battles b where b.group_id = p_group)::int;
end $$;
revoke all on function public.party_turns(bigint) from public, anon, authenticated;
select pg_temp.patch('public.party_monster_turn(public.party_fights)', $a$+ public.pack_turns() * coalesce((g.m_state ->> 'pack_n')::int, 0)$a$, $b$+ public.party_turns(g.id) + public.pack_turns() * coalesce((g.m_state ->> 'pack_n')::int, 0)$b$);
select pg_temp.patch('public.battle_begin_turn(public.battles)', $a$+ public.pack_turns() * coalesce((b.m_state ->> 'pack_n')::int, 0)$a$, $b$+ public.party_turns(b.group_id) + public.pack_turns() * coalesce((b.m_state ->> 'pack_n')::int, 0)$b$);

-- One of five heroes has to stand over the flame.
create or replace function public.gi_flame(g public.party_fights) returns int language plpgsql stable security definer set search_path to 'public' as $$
begin
  return (select greatest(1, ceil(count(*) / 5.0))::int from public.battles b where b.group_id = g.id and b.status = 'active');
end $$;
create or replace function public.giant_light(g public.party_fights, nm text, soft numeric) returns public.party_fights language plpgsql security definer set search_path to 'public' as $$
declare gi jsonb := g.m_state -> 'gi'; b public.battles; who text; dealt jsonb; total numeric; share numeric; n int; n0 int; hp0 int; sh0 int;
begin
  if (gi ->> 'sn')::int = g.turn then
    select string_agg(x.hero ->> 'name', ', ' order by x.id), count(*) into who, n from public.battles x where x.group_id = g.id and x.status = 'active' and x.guarding;
    if n >= public.gi_flame(g) then
      g.log := g.log || public.log_ev(g.turn, 'hero', 'l_gi_flame', jsonb_build_array(who), format('The light holds. Over the flame: %s.', who));
    else
      g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_dark', jsonb_build_array(nm, round(public.ct('giant_dark') * 100)::int), format('%s swallows the light. For two turns you strike at shadows: %s%% less damage.', nm, round(public.ct('giant_dark') * 100)::int));
      for b in select * from public.battles x where x.group_id = g.id and x.status = 'active' order by x.id for update loop
        update public.battles set h_state = coalesce(h_state, '{}'::jsonb) || jsonb_build_object('enfeeble', 3, 'enfeeble_p', greatest(public.hs_n(b, 'enfeeble_p'), public.ct('giant_dark'))) where id = b.id;
      end loop;
    end if;
    g.m_state := public.gi_set(g.m_state, '{"sn":null}');
    return g;
  end if;

  dealt := case when (gi ->> 't')::int = g.turn then coalesce(gi -> 'h', '{}'::jsonb) else '{}'::jsonb end;
  select sum(value::numeric) into total from jsonb_each_text(dealt);
  if coalesce(total, 0) > 0 then
    select x.* into b from public.battles x where x.group_id = g.id and x.status = 'active' and dealt ? x.character_id::text order by (dealt ->> x.character_id::text)::numeric desc, x.id limit 1 for update;
  end if;
  if b.id is null then
    g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_blind', jsonb_build_array(nm), format('The eye of %s goes round and finds nobody.', nm));
  else
    share := (dealt ->> b.character_id::text)::numeric / total;
    n := (select count(*) from public.battles x where x.group_id = g.id and x.status = 'active');
    g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_stare', jsonb_build_array(nm, b.hero ->> 'name', round(share * 100)::int), format('The eye of %s finds %s: %s%% of what it took this turn.', nm, b.hero ->> 'name', round(share * 100)::int));
    b := public.party_pull(b, g); n0 := jsonb_array_length(b.log); hp0 := b.hero_hp; sh0 := b.shield;
    b := public.giant_hurt(b, public.ct('giant_stare') * share * greatest(1, n / 4.0) * soft);
    g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_hit', jsonb_build_array(b.hero ->> 'name', hp0 - b.hero_hp + sh0 - b.shield), format('%s takes %s.', b.hero ->> 'name', hp0 - b.hero_hp + sh0 - b.shield));
    g := public.party_copy_log(g, b, n0); g := public.party_push(g, b);
    if b.status = 'lost' then perform public.battle_conclude(b); else perform public.battle_save(b); end if;
  end if;
  if g.stunned then g.stunned := false; g.m_state := g.m_state || jsonb_build_object('stun_ok', g.turn + 1 + public.ct('stun_guard')::int); end if;
  g.m_state := public.gi_set(g.m_state - 'next' - 'counter', jsonb_build_object('st', null, 'did', g.turn));
  return g;
end $$;

-- Does this hero stand over the flame when nobody plays by hand? First whoever is in its grip (they can do nothing else), then those with the most health, until there are enough.
create or replace function public.gi_keeps(g public.party_fights, cid uuid) returns boolean language plpgsql stable security definer set search_path to 'public' as $$
begin
  return coalesce((select q.k <= public.gi_flame(g) and not q.guarding
                     from (select b.character_id, b.guarding, row_number() over (order by b.guarding desc, b.h_state ? 'grip' desc, b.hero_max_hp desc, b.id) k
                             from public.battles b where b.group_id = g.id and b.status = 'active') q where q.character_id = cid), false);
end $$;
select pg_temp.patch('public.party_auto_pick(public.battles, public.party_fights, jsonb)', $a$if ((g.m_state -> 'gi' ->> 'bt')::int = g.turn or (g.m_state -> 'gi' ->> 'sw')::int = g.turn) and not b.guarding$a$,
  $b$if ((g.m_state -> 'gi' ->> 'bt')::int = g.turn or (g.m_state -> 'gi' ->> 'sw')::int = g.turn or ((g.m_state -> 'gi' ->> 'st')::int = g.turn and me < 50)
      or ((g.m_state -> 'gi' ->> 'sn')::int = g.turn and public.gi_keeps(g, b.character_id))) and not b.guarding$b$);
select pg_temp.patch('public.m_heavy_now(public.battles)', $a$(b.m_state -> 'gi' ->> 'sw')::int), false)$a$, $b$(b.m_state -> 'gi' ->> 'sw')::int, (b.m_state -> 'gi' ->> 'st')::int), false)$b$);
