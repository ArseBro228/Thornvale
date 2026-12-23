-- v0.37.9: robbery at sea. Two ships of players meet, and both crews give orders at the same time. Rules in docs/DEVELOPMENT.md "Robbery at sea".
-- Re-runnable. The battles against corsairs and beasts (0283) stay as they are.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare d text := pg_get_functiondef(fn);
begin
  if position(b in d) > 0 then return; end if;
  if position(a in d) = 0 then raise exception 'patch: text not found in %: %', fn, a; end if;
  execute replace(d, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. What a battle between two ships is made of
-- ---------------------------------------------------------------------------------------------------------------
insert into public.combat_tune (key, val) values
  ('ship_calm', 2),             -- hours a beaten ship is left alone by other players
  ('ship_again', 1),            -- hours before the same ship may be attacked again
  ('duel_turns', 20)            -- then it gets dark
on conflict (key) do nothing;
alter table public.ships add column if not exists calm_until timestamptz;

-- One battle. a: the ship that attacked. Its number comes from the same row as those of sea_battles, so that a window can tell which of all battles was the last.
create table if not exists public.sea_duels (
  id bigint primary key default nextval('public.sea_battles_id_seq'),
  a_ship bigint not null references public.ships (id) on delete cascade, b_ship bigint not null references public.ships (id) on delete cascade,
  water int not null references public.sea_waters (id), level int not null,
  status text not null default 'active' check (status in ('active', 'boarding', 'over')),
  st jsonb not null,                              -- how it stands: see sea_clash()
  a_posts jsonb not null default '{}'::jsonb, b_posts jsonb not null default '{}'::jsonb,
  a_orders jsonb not null default '{}'::jsonb, b_orders jsonb not null default '{}'::jsonb,
  a_missed int not null default 0, b_missed int not null default 0, ready uuid[] not null default '{}',
  turn_ends_at timestamptz, fight_id bigint, a_sailors int not null, b_sailors int not null,
  route int[] not null default '{}', dock_at text,           -- where the ship that was attacked was going
  crime boolean not null default false, gank boolean not null default false, b_away boolean not null default false,
  loot jsonb not null default '{}'::jsonb, started_at timestamptz not null, ended_at timestamptz,
  check (a_ship <> b_ship)
);
create unique index if not exists sea_duels_live_a on public.sea_duels (a_ship) where status <> 'over';
create unique index if not exists sea_duels_live_b on public.sea_duels (b_ship) where status <> 'over';
create index if not exists sea_duels_ended_a on public.sea_duels (a_ship, started_at desc);
create index if not exists sea_duels_ended_b on public.sea_duels (b_ship, started_at desc);
alter table public.sea_duels enable row level security;
revoke all on public.sea_duels from public, anon, authenticated;

-- One ship as it goes into the battle. h, s, c: hull, sails, crew (h0, c0: at the start) · gun, tk: how hard its guns hit and how much it suffers, beside a usual ship of this level · pace: how fast it is ·
-- load: what is in the guns · sk: how good the people at the posts are · burn: turns of fire · save: the figurehead can still save it.
create or replace function public.sea_side(s public.ships, p_level int, p_posts jsonb, p_heroes int) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare sp jsonb := public.ship_spec(s.hull, s.build, s.parts); g jsonb := public.ship_broadside(s); pb numeric; ph numeric; fill numeric; h numeric; c numeric;
begin
  select blow, hp into pb, ph from public.sea_par(p_level);
  fill := least(1, s.sailors::numeric / greatest(1, (sp ->> 'sailors')::int));
  h := greatest(1, round(100 * public.ship_hp(s, sp, now()) / greatest(1, (sp ->> 'hp')::numeric)));
  c := round(greatest(4, 40 * fill) + 3 * p_heroes);
  return jsonb_build_object('h', h, 'h0', h, 's', 100, 'c', c, 'c0', c, 'men', (sp ->> 'sailors')::int, 'fill', round(fill, 3),
    'gun', case when g is null then 0 else round(least(2.2, greatest(0.4, sqrt((g ->> 'blow')::numeric / pb))), 3) end, 'tk', round(least(2, greatest(0.5, sqrt(ph / greatest(1, (sp ->> 'hp')::numeric)))), 3),
    'pace', round(2.2 / (sp ->> 'pace')::numeric * (0.5 + 0.5 * fill), 3), 'far', g -> 'far', 'fx', coalesce(g -> 'fx', '{}'::jsonb), 'load', case when g is not null then 'round' end, 'burn', 0,
    'sk', public.sea_skills(p_posts, p_level), 'save', sp -> 'fx' ? 'save' and coalesce((s.used ->> 'save')::timestamptz, '-infinity') < now() - interval '1 day');
end $$;

-- How two ships compare, seen from the first: 1 = equal.
create or replace function public.sea_worth(a public.ships, b public.ships, p_level int) returns numeric language plpgsql stable security definer set search_path to 'public' as $$
declare x jsonb := public.sea_side(a, p_level, '{}'::jsonb, 1); y jsonb := public.sea_side(b, p_level, '{}'::jsonb, 1);
begin
  return round(greatest(0.2, (x ->> 'gun')::numeric) / (x ->> 'tk')::numeric * (0.3 + 0.7 * (x ->> 'h')::numeric / 100) * (0.6 + 0.4 * (x ->> 'fill')::numeric)
       / (greatest(0.2, (y ->> 'gun')::numeric) / (y ->> 'tk')::numeric * (0.3 + 0.7 * (y ->> 'h')::numeric / 100) * (0.6 + 0.4 * (y ->> 'fill')::numeric)), 2);
end $$;

-- What a volley of this ship does to the other one before anybody weaves, turns or braces. p_twice: 1, 2, or null for what it does on average.
create or replace function public.sea_blow(me jsonb, foe jsonb, p_kind text, d int, t int, p_twice numeric default null) returns numeric language sql immutable set search_path to 'public' as $$
  select case when jsonb_typeof(me -> 'far') is distinct from 'array' then 0 else
    case p_kind when 'round' then 13 when 'chain' then 19 else 4.8 * case when d > 1 then 0.25 else 1 end end * (me -> 'far' ->> d)::numeric * (me ->> 'gun')::numeric * (1 + coalesce((me -> 'sk' ->> 'guns')::numeric, 0))
    * (1 + coalesce((me -> 'fx' ->> 'dmg')::numeric, 0) + coalesce((me -> 'fx' ->> p_kind)::numeric, 0) + coalesce((me -> 'fx' ->> case when d <= 1 then 'near' else 'far' end)::numeric, 0)
         + case when t = 1 then coalesce((me -> 'fx' ->> 'first')::numeric, 0) else 0 end)
    * coalesce(p_twice, 1 + coalesce((me -> 'fx' ->> 'twice')::numeric, 0)) * (1 - coalesce((foe -> 'fx' ->> 'blind')::numeric, 0))
    * case p_kind when 'round' then (foe ->> 'tk')::numeric when 'chain' then sqrt((foe ->> 'tk')::numeric) else 1 end end
$$;

-- The battle as one side sees it, in the letters that sea_mates(), sea_cannot() and the window know from the battles against corsairs. plan: what the others have in their guns.
create or replace function public.sea_view(st jsonb, p_side text) returns jsonb language plpgsql immutable set search_path to 'public' as $$
declare i jsonb := st -> p_side; j jsonb := st -> case p_side when 'a' then 'b' else 'a' end; d int := (st ->> 'd')::int; t int := (st ->> 'turn')::int; fin text := st ->> 'end'; win text := st ->> 'win';
begin
  return jsonb_build_object('d', d, 'turn', t, 'mh', i -> 'h', 'ms', i -> 's', 'mc', i -> 'c', 'm0', i -> 'c0', 'fh', j -> 'h', 'fs', j -> 's', 'fc', j -> 'c', 'xh', 100, 'xs', 100, 'xc', j -> 'c0',
    'plan', case when fin is null then coalesce(j ->> 'load', 'idle') end, 'sort', 'ship', 'ink', false, 'dive', false, 'shell', false, 'held', false, 'hook', st -> 'hook', 'burn', j -> 'burn', 'sleep', false,
    'might', 1, 'give', i -> 'gun', 'take', i -> 'tk', 'pace', round((i ->> 'pace')::numeric * (35 + 0.65 * (i ->> 's')::numeric) / ((j ->> 'pace')::numeric * (35 + 0.65 * (j ->> 's')::numeric)), 2), 'far', i -> 'far', 'fx', i -> 'fx', 'sk', i -> 'sk', 'load', i -> 'load',
    'blow', (select jsonb_object_agg(k, (select jsonb_agg(round(public.sea_blow(i, j, k, x, t), 1) order by x) from generate_series(0, 3) x)) from unnest(array['round', 'chain', 'grape']) k),
    'threat', (select jsonb_agg(round(public.sea_blow(j, i, coalesce(j ->> 'load', 'round'), x, t), 1) order by x) from generate_series(0, 3) x),
    'end', case when fin is null then null when fin = 'apart' then case st ->> 'ran' when p_side then 'fled' when 'ab' then 'apart' else 'gone' end when win = p_side then fin else 'lost' end,
    'shots', coalesce((select jsonb_agg(jsonb_build_array(case x ->> 0 when p_side then 'me' else 'foe' end, x -> 1) order by o) from jsonb_array_elements(st -> 'shots') with ordinality q(x, o)), '[]'::jsonb),
    'did', st -> 'did' -> p_side, 'log', coalesce(st -> ('log_' || p_side), '[]'::jsonb));
end $$;

-- One turn of two crews. st: d distance, turn, hook (the ships are tied together), a and b (sea_side()), log_a and log_b (what each of them saw), storm: who swings over (a, b, ab) ·
-- end: taken, struck, sunk (win: who won), or apart (ran: who got away; ab: both lost each other).
create or replace function public.sea_clash(st jsonb, oa jsonb, ob jsonb) returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare
  me jsonb[] := array[st -> 'a', st -> 'b']; o jsonb[] := array[oa, ob]; nm text[] := array['a', 'b'];
  d int := (st ->> 'd')::int; t int := (st ->> 'turn')::int; hook boolean := (st ->> 'hook')::boolean; tied boolean := (st ->> 'hook')::boolean;
  l jsonb[] := array['[]'::jsonb, '[]'::jsonb]; h text[]; g text[]; k text[]; m text[]; mv int[] := '{0,0}'; run numeric[]; hurt numeric[] := '{0,0}'; torn numeric[] := '{0,0}'; men numeric[] := '{0,0}';
  shots jsonb := '[]'::jsonb; fin text; win text; ran text; storm text := ''; i int; j int; n numeric; x numeric; load text; twice boolean; net int; down boolean[] := '{f,f}';
begin
  h := array[coalesce(oa ->> 'helm', 'side'), coalesce(ob ->> 'helm', 'side')]; g := array[coalesce(oa ->> 'guns', 'round'), coalesce(ob ->> 'guns', 'round')];
  k := array[coalesce(oa ->> 'deck', 'fix'), coalesce(ob ->> 'deck', 'fix')]; m := array[coalesce(oa ->> 'board', 'shoot'), coalesce(ob ->> 'board', 'shoot')];

  -- 1. The helms. If one ship wants to come nearer and the other wants to get away, the faster one gets its way.
  for i in 1 .. 2 loop
    j := 3 - i;
    if h[i] = 'away' and hook then h[i] := 'side'; l[i] := l[i] || public.log_ev(t, 'loss', 'l_sea_tied', '[]'::jsonb, 'You pull, but the ropes hold.'); l[j] := l[j] || public.log_ev(t, 'info', 'l_sea_f_stuck', '[]'::jsonb, 'They want to run, but your ropes hold.');
    elsif h[i] in ('close', 'away') and (me[i] ->> 's')::numeric < 30 and public.rnd() < 0.5 then
      l[i] := l[i] || public.log_ev(t, 'loss', 'l_sea_rags', '[]'::jsonb, 'Your sails are in rags. The ship does not answer the helm.');
      l[j] := l[j] || public.log_ev(t, 'info', 'l_sea_d_rags', '[]'::jsonb, 'Their sails are in rags. The ship does not answer their helm.');
    elsif h[i] = 'close' then mv[i] := -1; elsif h[i] = 'away' then mv[i] := 1;
    elsif h[i] = 'side' then l[i] := l[i] || public.log_ev(t, 'hero', 'l_sea_side', '[]'::jsonb, 'You turn the side to them.'); l[j] := l[j] || public.log_ev(t, 'foe', 'l_sea_d_side', '[]'::jsonb, 'They turn the side to you.');
    else l[i] := l[i] || public.log_ev(t, 'hero', 'l_sea_weave', '[]'::jsonb, 'You weave through the waves.'); l[j] := l[j] || public.log_ev(t, 'foe', 'l_sea_d_weave', '[]'::jsonb, 'They weave through the waves.'); end if;
  end loop;
  net := mv[1] + mv[2];
  if mv[1] * mv[2] < 0 then
    for i in 1 .. 2 loop run[i] := (35 + 0.65 * (me[i] ->> 's')::numeric) * (me[i] ->> 'pace')::numeric * (0.9 + 0.2 * public.rnd()) * (1 + 0.5 * coalesce((me[i] -> 'sk' ->> 'helm')::numeric, 0)); end loop;
    if run[1] > run[2] * 1.05 then net := mv[1]; mv[2] := 0; elsif run[2] > run[1] * 1.05 then net := mv[2]; mv[1] := 0; else net := 0; mv := '{0,0}'; end if;
    if net = 0 then for i in 1 .. 2 loop l[i] := l[i] || public.log_ev(t, 'info', 'l_sea_d_even', '[]'::jsonb, 'One of you pulls away and the other follows, and nobody gains on anybody.'); end loop; end if;
  end if;
  for i in 1 .. 2 loop
    j := 3 - i;
    if mv[i] = -1 and d = 0 then   -- stays alongside
      if net < 0 and mv[j] = 0 and h[j] = 'away' then l[i] := l[i] || public.log_ev(t, 'hero', 'l_sea_d_cling', '[]'::jsonb, 'They try to leave, and you stay beside them.'); l[j] := l[j] || public.log_ev(t, 'foe', 'l_sea_d_clung', '[]'::jsonb, 'You try to leave, and they stay beside you.'); end if;
    elsif mv[i] = -1 then l[i] := l[i] || public.log_ev(t, 'hero', 'l_sea_close', '[]'::jsonb, 'You close in.'); l[j] := l[j] || public.log_ev(t, 'foe', 'l_sea_d_close', '[]'::jsonb, 'They close in.');
    elsif mv[i] = 1 then l[i] := l[i] || public.log_ev(t, 'hero', 'l_sea_away', '[]'::jsonb, 'You pull away.'); l[j] := l[j] || public.log_ev(t, 'info', 'l_sea_d_away', '[]'::jsonb, 'They pull away.'); end if;
  end loop;
  if d + net > 3 then
    fin := 'apart'; ran := case when mv[1] = 1 and mv[2] = 1 then 'ab' when mv[1] = 1 then 'a' else 'b' end;
  end if;
  d := greatest(0, least(3, d + net));

  if fin is null then
    -- 2. The boarders: hooks and knives first, then whoever wants to go over.
    for i in 1 .. 2 loop
      j := 3 - i;
      if m[i] = 'hook' and d <= 1 and not tied then
        if m[j] = 'repel' and public.rnd() < 0.6 + coalesce((me[j] -> 'sk' ->> 'board')::numeric, 0) - coalesce((me[i] -> 'sk' ->> 'board')::numeric, 0) then
          l[i] := l[i] || public.log_ev(t, 'loss', 'l_sea_d_hook_cut', '[]'::jsonb, 'Your hooks fly, and their boarders cut every rope.'); l[j] := l[j] || public.log_ev(t, 'hero', 'l_sea_d_cut', '[]'::jsonb, 'Hooks fly, and your boarders cut every rope.');
        else
          d := 0; hook := true;
          l[i] := l[i] || public.log_ev(t, 'hero', 'l_sea_hook', '[]'::jsonb, 'Hooks fly, ropes creak: they are not going anywhere.'); l[j] := l[j] || public.log_ev(t, 'foe', 'l_sea_d_hooked', '[]'::jsonb, 'Hooks bite into your rail: they hold the ship.');
        end if;
      elsif m[i] = 'repel' and tied and m[j] <> 'board' then
        hook := false;
        l[i] := l[i] || public.log_ev(t, 'hero', 'l_sea_d_free', '[]'::jsonb, 'Your boarders cut the ropes: the ship is free.'); l[j] := l[j] || public.log_ev(t, 'info', 'l_sea_d_freed', '[]'::jsonb, 'They cut the ropes: their ship is free.');
      elsif m[i] = 'shoot' and d <= 1 then
        n := round(2.6 * (1 + 2 * coalesce((me[i] -> 'sk' ->> 'board')::numeric, 0)) * (0.7 + 0.6 * public.rnd())); men[j] := men[j] + n;
        l[i] := l[i] || public.log_ev(t, 'hero', 'l_sea_muskets', jsonb_build_array(n), format('Muskets from the rigging: they lose %s sailors.', n));
      end if;
    end loop;
    for i in 1 .. 2 loop
      j := 3 - i;
      if m[i] = 'board' then
        if d > 0 then l[i] := l[i] || public.log_ev(t, 'info', 'l_sea_d_slip', '[]'::jsonb, 'They slip away before your boarders can jump.');
        elsif m[j] = 'repel' then
          n := round(9 * (1 + coalesce((me[j] -> 'sk' ->> 'board')::numeric, 0)) * (0.8 + 0.4 * public.rnd())); men[i] := men[i] + n; men[j] := men[j] + 3; hook := false; storm := '-';
          l[i] := l[i] || public.log_ev(t, 'loss', 'l_sea_d_wall', jsonb_build_array(n), format('They were waiting for you: %s of your people do not come back over the rail.', n));
          l[j] := l[j] || public.log_ev(t, 'hero', 'l_sea_repel', jsonb_build_array(n), format('They swing over, and your boarders are waiting: they lose %s sailors.', n));
        else storm := storm || nm[i]; end if;
      end if;
    end loop;
    if storm = '-' then d := 1; storm := ''; end if;

    -- 3. The decks, then what was loaded in the turn before. Both volleys fly at the same moment.
    for i in 1 .. 2 loop
      x := 1 + 2 * coalesce((me[i] -> 'sk' ->> 'deck')::numeric, 0);
      if k[i] = 'fix' then n := least(100 - (me[i] ->> 'h')::numeric, round(6 * x)); if n > 0 then me[i] := me[i] || jsonb_build_object('h', (me[i] ->> 'h')::numeric + n); l[i] := l[i] || public.log_ev(t, 'heal', 'l_sea_fix', jsonb_build_array(n), format('Planks and tar: +%s hull.', n)); end if;
      elsif k[i] = 'mend' then n := least(100 - (me[i] ->> 's')::numeric, round(10 * x)); if n > 0 then me[i] := me[i] || jsonb_build_object('s', (me[i] ->> 's')::numeric + n); l[i] := l[i] || public.log_ev(t, 'heal', 'l_sea_mend', jsonb_build_array(n), format('Needles and canvas: +%s sails.', n)); end if;
      end if;
      if me[i] -> 'fx' ? 'mend' then me[i] := me[i] || jsonb_build_object('h', least(100, (me[i] ->> 'h')::numeric + (me[i] -> 'fx' ->> 'mend')::numeric)); end if;
    end loop;
    for i in 1 .. 2 loop
      j := 3 - i;
      if (me[j] ->> 'burn')::int > 0 then
        n := coalesce((me[i] -> 'fx' ->> 'burn')::numeric, 3); hurt[j] := hurt[j] + n; me[j] := me[j] || jsonb_build_object('burn', (me[j] ->> 'burn')::int - 1);
        l[i] := l[i] || public.log_ev(t, 'hero', 'l_sea_burn', jsonb_build_array(n), format('The fire in their hull eats on: %s.', n));
      end if;
      load := me[i] ->> 'load';
      if load is not null then
        twice := me[i] -> 'fx' ? 'twice' and public.rnd() < (me[i] -> 'fx' ->> 'twice')::numeric;
        n := public.sea_blow(me[i], me[j], load, d, t, case when twice then 2 else 1 end) * (0.85 + 0.3 * public.rnd())
             * case when h[i] = 'side' then 1.45 + coalesce((me[i] -> 'fx' ->> 'side')::numeric, 0) + 0.5 * coalesce((me[i] -> 'sk' ->> 'helm')::numeric, 0) when h[i] = 'close' then 0.75 when h[i] = 'dodge' then 0.6 else 0.45 end   -- the bow has few guns, the stern fewer, and from a ship that dances on the waves nobody aims well
             * case when h[j] = 'dodge' then 0.6 * (1 - coalesce((me[j] -> 'sk' ->> 'helm')::numeric, 0)) when h[j] = 'side' then 1.22 else 1 end
             * case when k[j] = 'brace' then 0.65 * (1 - coalesce((me[j] -> 'sk' ->> 'deck')::numeric, 0)) else 1 end;
        n := greatest(1, round(n)); shots := shots || jsonb_build_array(jsonb_build_array(nm[i], load));
        if load = 'round' then
          hurt[j] := hurt[j] + n; l[i] := l[i] || public.log_ev(t, 'hero', 'l_sea_round', jsonb_build_array(n), format('Round shot: %s off their hull.', n));
          if me[i] -> 'fx' ? 'fear' then men[j] := men[j] + 1; end if;
          if me[i] -> 'fx' ? 'burn' then me[j] := me[j] || '{"burn": 2}'::jsonb; end if;
        elsif load = 'chain' then torn[j] := torn[j] + n; l[i] := l[i] || public.log_ev(t, 'hero', 'l_sea_chain', jsonb_build_array(n), format('Chain shot: %s off their sails.', n));
        else men[j] := men[j] + n; l[i] := l[i] || public.log_ev(t, 'hero', 'l_sea_grape', jsonb_build_array(n), format('Grapeshot: they lose %s sailors.', n)); end if;
        if twice then l[i] := l[i] || public.log_ev(t, 'hero', 'l_sea_twice', '[]'::jsonb, 'The gunners are quick today: that was two volleys.'); end if;
        me[i] := me[i] || jsonb_build_object('load', g[i]);
      end if;
    end loop;
    for i in 1 .. 2 loop
      hurt[i] := least(hurt[i], (me[i] ->> 'h')::numeric); torn[i] := least(torn[i], (me[i] ->> 's')::numeric); men[i] := least(men[i], (me[i] ->> 'c')::numeric);
      if hurt[i] > 0 then l[i] := l[i] || public.log_ev(t, 'loss', 'l_sea_lost_hull', jsonb_build_array(round(hurt[i])), format('You lose %s hull.', round(hurt[i]))); end if;
      if torn[i] > 0 then l[i] := l[i] || public.log_ev(t, 'loss', 'l_sea_lost_sails', jsonb_build_array(round(torn[i])), format('You lose %s sails.', round(torn[i]))); end if;
      if men[i] > 0 then l[i] := l[i] || public.log_ev(t, 'loss', 'l_sea_lost_crew', jsonb_build_array(round(men[i])), format('You lose %s crew.', round(men[i]))); end if;
      me[i] := me[i] || jsonb_build_object('h', (me[i] ->> 'h')::numeric - hurt[i], 's', (me[i] ->> 's')::numeric - torn[i], 'c', (me[i] ->> 'c')::numeric - men[i]);
      if (me[i] ->> 'h')::numeric <= 0 and (me[i] ->> 'save')::boolean then
        me[i] := me[i] || '{"h": 10, "save": false}'::jsonb; l[i] := l[i] || public.log_ev(t, 'heal', 'l_sea_save', '[]'::jsonb, 'The last plank holds. The figurehead looks pleased with itself.');
      end if;
      down[i] := (me[i] ->> 'h')::numeric <= 0 or (me[i] ->> 'c')::numeric <= 0;
    end loop;
    if down[1] and down[2] then   -- both at once: the one that is less broken stays afloat
      i := case when (me[1] ->> 'h')::numeric + (me[1] ->> 'c')::numeric > (me[2] ->> 'h')::numeric + (me[2] ->> 'c')::numeric then 1 else 2 end;
      down[i] := false; me[i] := me[i] || jsonb_build_object('h', greatest(1, (me[i] ->> 'h')::numeric), 'c', greatest(1, (me[i] ->> 'c')::numeric));
    end if;
    for i in 1 .. 2 loop
      if down[i] then win := nm[3 - i]; fin := case when (me[i] ->> 'h')::numeric <= 0 then 'sunk' else 'struck' end; storm := ''; end if;
    end loop;
    if fin is null and storm = '' and t >= public.ct('duel_turns') then fin := 'apart'; ran := 'ab'; end if;
  end if;

  st := st || jsonb_build_object('d', d, 'hook', hook and d = 0, 'turn', t + case when fin is null then 1 else 0 end, 'a', me[1], 'b', me[2], 'storm', storm, 'shots', shots, 'did', jsonb_build_object(
    'a', jsonb_build_object('helm', h[1], 'guns', g[1], 'deck', k[1], 'board', m[1]), 'b', jsonb_build_object('helm', h[2], 'guns', g[2], 'deck', k[2], 'board', m[2])),
    'log_a', public.sea_tail(coalesce(st -> 'log_a', '[]'::jsonb) || l[1]), 'log_b', public.sea_tail(coalesce(st -> 'log_b', '[]'::jsonb) || l[2]));
  return case when fin is null then st else public.sea_clash_end(st, fin, win, ran) end;
end $$;

-- The last sixty lines are enough for every window.
create or replace function public.sea_tail(l jsonb) returns jsonb language sql immutable set search_path to 'public' as $$
  select coalesce((select jsonb_agg(e order by i) from (select e, i, count(*) over () c from jsonb_array_elements(l) with ordinality z(e, i)) z where i > c - 60), '[]'::jsonb)
$$;

-- How it ended, and what each side reads about it.
create or replace function public.sea_clash_end(st jsonb, p_end text, p_win text, p_ran text) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare t int := (st ->> 'turn')::int; x text; k text; l jsonb;
begin
  foreach x in array array['a', 'b'] loop
    k := st -> case x when 'a' then 'b' else 'a' end ->> 'name';
    l := case when p_end = 'apart' and p_ran = x then public.log_ev(t, 'info', 'l_sea_fled', '[]'::jsonb, 'You slip over the horizon. No loot, and nothing worse either.')
              when p_end = 'apart' and p_ran <> 'ab' then public.log_ev(t, 'info', 'l_sea_f_gone', jsonb_build_array(k), format('%s runs, and gets away.', k))
              when p_end = 'apart' then public.log_ev(t, 'info', 'l_sea_d_apart', jsonb_build_array(k), format('You and %s lose sight of each other.', k))
              when p_win <> x and p_end = 'struck' then public.log_ev(t, 'loss', 'l_sea_nobody', '[]'::jsonb, 'Nobody is left to hold a rope. They take what they like.')
              when p_win <> x then public.log_ev(t, 'loss', 'l_sea_beaten', '[]'::jsonb, 'The ship is beaten. She lies on her side, and they take what they like.')
              when p_end = 'taken' then public.log_ev(t, 'win', 'l_sea_d_taken', jsonb_build_array(k), format('Your people hold the deck of %s. What you can carry is yours.', k))
              when p_end = 'struck' then public.log_ev(t, 'win', 'l_sea_d_struck', jsonb_build_array(k), format('%s strikes her flag. What you can carry is yours.', k))
              else public.log_ev(t, 'win', 'l_sea_d_sunk', jsonb_build_array(k), format('%s lies on her side. Part of what falls overboard is yours.', k)) end;
    st := st || jsonb_build_object('log_' || x, (st -> ('log_' || x)) || l);
  end loop;
  return st || jsonb_build_object('end', p_end, 'win', p_win, 'ran', p_ran, 'storm', '');
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. From the first shot to the last
-- ---------------------------------------------------------------------------------------------------------------
-- The battle a ship is in now.
create or replace function public.duel_of(sid bigint) returns bigint language sql stable security definer set search_path to 'public' as $$
  select d.id from public.sea_duels d where d.status <> 'over' and sid in (d.a_ship, d.b_ship) limit 1
$$;

-- Why the captain may not attack this ship; null when they may. The window says it before anybody tries.
create or replace function public.sea_rob_no(c public.characters, s public.ships, p_kind int) returns text language plpgsql stable security definer set search_path to 'public' as $$
declare t public.characters; own bigint := (select a.ship_id from public.ship_aboard a where a.character_id = c.id); bad boolean;
begin
  select * into t from public.characters where id = s.owner_id;
  if s.state not in ('anchored', 'sailing') then return 'busy'; end if;
  if not exists (select 1 from public.ship_aboard a where a.ship_id = s.id) then return 'empty'; end if;
  if public.guild_of(c.id) = public.guild_of(t.id) then return 'guild'; end if;
  if public.party_of(c.id) = public.party_of(t.id) then return 'party'; end if;
  if s.calm_until > now() then return 'calm'; end if;
  if exists (select 1 from public.sea_duels d where d.a_ship = own and d.b_ship = s.id and d.started_at > now() - make_interval(mins => (60 * public.ct('ship_again'))::int)) then return 'again'; end if;
  -- In home waters the watch keeps an eye on beginners and on sleeping ships, but not on robbers.
  if p_kind = 1 and not public.wanted(t.id) then
    if t.level <= c.level - public.pvp_level_gap() then return 'low'; end if;
    if cardinality(public.sea_awake(s.id)) = 0 then return 'asleep'; end if;
  end if;
  return null;
end $$;

-- Both ships are locked and in the same water. a attacks.
create or replace function public.duel_begin(a public.ships, b public.ships, c public.characters, w public.sea_waters) returns bigint language plpgsql security definer set search_path to 'public' as $$
declare t public.characters; did bigint; awake uuid[]; pa jsonb := '{}'::jsonb; pb jsonb := '{}'::jsonb; cid uuid; i int; sa jsonb; sb jsonb; na int; nb int; r numeric; v_crime boolean; v_gank boolean; wn text; price int;
begin
  select * into t from public.characters where id = b.owner_id;
  select name into wn from public.zones where id = 'sea_' || w.id;
  v_crime := w.kind = 1 and not public.wanted(t.id) and not public.war_foes(c.id, t.id);
  v_gank := not v_crime and not public.wanted(t.id) and t.level <= c.level - public.pvp_gank_gap();
  i := 0; foreach cid in array public.sea_awake(a.id) loop i := i + 1; if i <= 4 then pa := pa || jsonb_build_object((array['helm', 'guns', 'deck', 'board'])[i], cid); end if; end loop;
  awake := public.sea_awake(b.id);
  i := 0; foreach cid in array awake loop i := i + 1; if i <= 4 then pb := pb || jsonb_build_object((array['helm', 'guns', 'deck', 'board'])[i], cid); end if; end loop;
  select count(*) into na from public.ship_aboard where ship_id = a.id; select count(*) into nb from public.ship_aboard where ship_id = b.id;
  -- Whoever attacks comes with chain shot in the guns: a ship that cannot run is half taken.
  sa := public.sea_side(a, w.level, pa, na) || jsonb_build_object('name', a.name); if sa ->> 'load' is not null then sa := sa || '{"load": "chain"}'::jsonb; end if;
  sb := public.sea_side(b, w.level, pb, nb) || jsonb_build_object('name', b.name);
  -- A big ship has more people to lose than a small one.
  r := least(1.35, greatest(0.75, power((sa ->> 'men')::numeric / greatest(1, (sb ->> 'men')::numeric), 0.25)));
  sa := sa || jsonb_build_object('c', round((sa ->> 'c')::numeric * r), 'c0', round((sa ->> 'c')::numeric * r)); sb := sb || jsonb_build_object('c', round((sb ->> 'c')::numeric / r), 'c0', round((sb ->> 'c')::numeric / r));
  insert into public.sea_duels (a_ship, b_ship, water, level, st, a_posts, b_posts, turn_ends_at, a_sailors, b_sailors, route, dock_at, crime, gank, b_away, started_at)
  values (a.id, b.id, w.id, w.level, jsonb_build_object('d', 2, 'turn', 1, 'hook', false, 'a', sa, 'b', sb, 'log_a', '[]'::jsonb, 'log_b', '[]'::jsonb, 'storm', '', 'shots', '[]'::jsonb), pa, pb,
          now() + make_interval(secs => public.ct('ship_turn') + 15), a.sailors, b.sailors, case when b.state = 'sailing' then b.to_water || b.route else '{}'::int[] end, case when b.state = 'sailing' then b.dock_at end,
          v_crime, v_gank, cardinality(awake) = 0, now())
  returning id into did;
  update public.ships set state = 'battle', water = w.id, city = null, to_water = null, from_x = null, from_y = null, started_at = null, arrives_at = null, route = '{}', dock_at = null, calm_until = case when id = a.id then null else calm_until end where id in (a.id, b.id);
  for cid in select x.character_id from public.ship_aboard x where x.ship_id in (a.id, b.id) order by 1 loop
    perform public.gather_stop_for(cid);
    update public.characters set action = 'sail', action_zone = 'sea_' || w.id, action_started_at = now(), action_ends_at = null where id = cid;
    perform public.write_log(cid, 'info', case when exists (select 1 from public.ship_aboard y where y.character_id = cid and y.ship_id = a.id)
      then format('%s goes after %s, the ship of %s, at %s.', a.name, b.name, t.name, wn) else format('Robbers! %s, the ship of %s, comes straight at %s at %s.', a.name, c.name, b.name, wn) end);
  end loop;
  price := public.rob_bounty(c.level);
  if v_crime then
    update public.characters set wanted_until = least(now() + make_interval(hours => public.wanted_cap_hours()), greatest(now(), coalesce(wanted_until, now())) + make_interval(hours => public.rob_wanted_hours())),
           pvp_bounty = least(100000000, pvp_bounty + price) where id = c.id;
    perform public.write_log(c.id, 'info', format('Robbery in home waters is a crime: you are Wanted, a bounty of %s gold is on your head, and no city will let you in.', price));
    perform public.system_chat(format('%s is Wanted for robbery at sea, at %s. Bounty: %s gold.', c.name, wn, (select pvp_bounty from public.characters where id = c.id)));
  elsif v_gank then
    update public.characters set pvp_bounty = least(100000000, pvp_bounty + 25 * c.level) where id = c.id;
    perform public.write_log(c.id, 'info', format('%s is far below you. There is nothing to win here, and a bounty of %s gold is on your head.', t.name, 25 * c.level));
  end if;
  perform public.sea_poke(a.id, null), public.sea_poke(b.id, null);
  return did;
end $$;

-- The heroes of both crews who can fight meet on the deck, in the ring that all duels use. False if one side has nobody.
create or replace function public.duel_storm(did bigint) returns boolean language plpgsql security definer set search_path to 'public' as $$
declare d public.sea_duels; ids uuid[][]; a uuid[]; b uuid[]; f jsonb := '[]'::jsonb; p public.pvp_fights; u uuid; ord jsonb; sides text[] := array['a', 'b']; x text; k numeric; y jsonb;
begin
  select * into d from public.sea_duels where id = did;
  select coalesce(array_agg(c.id order by c.id) filter (where o.ship_id = d.a_ship), '{}'), coalesce(array_agg(c.id order by c.id) filter (where o.ship_id = d.b_ship), '{}') into a, b
    from public.characters c join public.ship_aboard o on o.character_id = c.id
   where c.id = any(public.sea_awake(d.a_ship) || public.sea_awake(d.b_ship)) and c.action = 'sail' and c.auto_monster is null and not exists (select 1 from public.battles z where z.character_id = c.id and z.status = 'active');
  if cardinality(a) = 0 or cardinality(b) = 0 then return false; end if;
  perform public.stats_keep(true);
  foreach x in array sides loop
    -- Every sailor who is left on the deck covers their heroes a little.
    k := 0.55 + 0.45 * least(1, (d.st -> x ->> 'c')::numeric / greatest(1, (d.st -> x ->> 'c0')::numeric));
    foreach u in array case x when 'a' then a else b end loop
      y := public.pvp_fighter_live(u, x);
      f := f || jsonb_build_array(y || jsonb_build_object('hp', greatest(1, round((y ->> 'hp')::numeric * k))));
    end loop;
  end loop;
  perform public.stats_keep(false);
  select jsonb_agg(e.ord - 1 order by public.pvp_fn(e.f, 'speed') desc, public.rnd()) into ord from jsonb_array_elements(f) with ordinality e(f, ord);
  update public.pvp_fights set status = 'cancelled', ended_at = now() where status = 'pending' and (challenger = any(a || b) or target = any(a || b));
  update public.characters set action = 'pvp', action_zone = 'sea_' || d.water, action_ends_at = null, action_started_at = now() where id = any(a || b);
  insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status) values ('sea_' || d.water, a[1], b[1], a, b, public.pvp_kind(a, b), 0, 'pending') returning * into p;
  p.live := true; p.status := 'active'; p.started_at := now(); p.log := '[]'::jsonb;
  p.state := jsonb_build_object('f', f, 'order', ord, 'pos', 0, 'round', 1, 'dist', case when jsonb_array_length(f) = 2 then 3 else 0 end, 'actor', null, 'sea', true);
  p := public.pvp_say(p, 'info', format('The crews of %s and %s meet on the deck.', d.st -> 'a' ->> 'name', d.st -> 'b' ->> 'name'));
  p := public.pvp_begin(p, now());
  update public.pvp_fights set live = true, started_at = p.started_at where id = p.id;
  perform public.pvp_save(p);
  update public.sea_duels set status = 'boarding', fight_id = p.id, turn_ends_at = null, a_orders = '{}', b_orders = '{}', ready = '{}' where id = did;
  perform public.sea_poke(d.a_ship, null), public.sea_poke(d.b_ship, null);
  return true;
end $$;

-- The deck is decided. p_win: a, b, or null when they were thrown back.
create or replace function public.duel_boarded(st jsonb, p_storm text, p_win text) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare t int := (st ->> 'turn')::int - 1; x text; y text;   -- the turn in which they jumped
begin
  -- Whoever swung over and lost goes home; whoever is beaten on their own deck has lost the ship.
  if p_win is not null and position(p_win in p_storm) > 0 then return public.sea_clash_end(st || jsonb_build_object('turn', t), 'taken', p_win, null); end if;
  foreach x in array array['a', 'b'] loop
    if position(x in p_storm) > 0 then
      y := case x when 'a' then 'b' else 'a' end;
      st := jsonb_set(jsonb_set(st, array[x, 'c'], to_jsonb(greatest(1, (st -> x ->> 'c')::numeric - 9))), array[y, 'c'], to_jsonb(greatest(1, (st -> y ->> 'c')::numeric - 4)));
      st := st || jsonb_build_object('log_' || x, (st -> ('log_' || x)) || public.log_ev(t, 'loss', 'l_sea_thrown', '[]'::jsonb, 'Thrown back! The ropes are cut, and the ships drift apart.'),
                                     'log_' || y, coalesce(st -> ('log_' || y), '[]'::jsonb) || public.log_ev(t, 'win', 'l_sea_d_threw', '[]'::jsonb, 'You throw them back over the rail. The ropes are cut, and the ships drift apart.'));
    end if;
  end loop;
  return st || jsonb_build_object('d', 1, 'hook', false, 'storm', '', 'shots', '[]'::jsonb);
end $$;

-- What the mates of a side would do. The dice hang on the battle and the turn, so that the window can say it before it happens; the other side never sees it.
create or replace function public.duel_mates(st jsonb, p_side text, p_mood text, did bigint) returns jsonb language plpgsql immutable set search_path to 'public' as $$
declare
  v jsonb := public.sea_view(st, p_side); d int := (v ->> 'd')::int; mh numeric := (v ->> 'mh')::numeric; ms numeric := (v ->> 'ms')::numeric; fs numeric := (v ->> 'fs')::numeric; p text := v ->> 'plan';
  far numeric[] := coalesce((select array_agg(x::numeric) from jsonb_array_elements_text(nullif(v -> 'far', 'null'::jsonb)) x), '{1,1,1,1}'); hook boolean := (v ->> 'hook')::boolean;
  best int := case when far[3] > far[1] then 2 else 1 end; r numeric[]; h text; g text; k text; m text;
begin
  select array_agg(('x' || substr(md5(format('%s %s %s %s', did, v ->> 'turn', p_side, i)), 1, 7))::bit(28)::int / 268435456.0 order by i) into r from generate_series(1, 4) i;
  if p_mood = 'run' then
    h := case when hook then 'dodge' else 'away' end; g := case when fs > 25 then 'chain' else 'round' end; k := case when ms < 60 then 'mend' when p = 'round' and mh < 70 then 'brace' else 'fix' end;
    m := case when hook or (d <= 1 and r[4] < 0.6) then 'repel' else 'shoot' end;
  else
    h := case when d > best and r[1] < 0.65 then 'close' when r[1] < 0.55 and mh > 35 then 'side' else 'dodge' end;
    g := case when d >= 2 and fs > 60 and r[2] < 0.4 then 'chain' when d <= 1 and ((v ->> 'fc')::numeric < (v ->> 'xc')::numeric * 0.45 or r[2] < 0.15) then 'grape' else 'round' end;
    k := case when p = 'round' and mh < 75 and r[3] < 0.55 then 'brace' when ms < 40 then 'mend' when mh < 93 then 'fix' when ms < 85 then 'mend' else 'brace' end;
    -- Side by side somebody may come over any moment. Nobody storms a ship without being asked.
    m := case when d = 0 and r[4] < 0.55 then 'repel' when d = 1 and r[4] < 0.15 then 'repel' else 'shoot' end;
  end if;
  return jsonb_build_object('helm', h, 'guns', g, 'deck', k, 'board', m);
end $$;

-- How a crew fights when nobody tells it: somebody awake is a reason to stay; without anybody the captain's word counts, until the hull is a sieve.
create or replace function public.duel_mood(sid bigint, p_hull numeric) returns text language sql stable security definer set search_path to 'public' as $$
  select case when cardinality(public.sea_awake(sid)) > 0 then 'fight' when p_hull < 30 then 'run' else (select mood from public.ships where id = sid) end
$$;

-- One turn is played with the orders that were given; the mates see to the rest.
create or replace function public.duel_step(did bigint, t timestamptz) returns void language plpgsql security definer set search_path to 'public' as $$
declare d public.sea_duels; o jsonb[]; v jsonb; sides text[] := array['a', 'b']; k text; given jsonb; view jsonb; w text; ids int; odds numeric; storm text;
begin
  select * into d from public.sea_duels where id = did;
  for i in 1 .. 2 loop
    given := case i when 1 then d.a_orders else d.b_orders end; view := public.sea_view(d.st, sides[i]);
    o[i] := public.duel_mates(d.st, sides[i], public.duel_mood(case i when 1 then d.a_ship else d.b_ship end, (view ->> 'mh')::numeric), did);
    for k in select key from jsonb_each_text(given) loop
      if public.duel_cannot(view, k, given ->> k) is null then o[i] := o[i] || jsonb_build_object(k, given ->> k); end if;
    end loop;
  end loop;
  v := public.sea_clash(d.st, o[1], o[2]); storm := v ->> 'storm';
  update public.sea_duels set st = v, a_orders = '{}', b_orders = '{}', ready = '{}', a_missed = case when d.a_orders = '{}'::jsonb then a_missed + 1 else 0 end, b_missed = case when d.b_orders = '{}'::jsonb then b_missed + 1 else 0 end,
         turn_ends_at = t + make_interval(secs => public.ct('ship_turn')) where id = did;
  if v ->> 'end' is null and storm <> '' then
    if t > now() - interval '1 minute' and public.duel_storm(did) then return; end if;
    -- Nobody is awake on one of the ships: the sailors settle it among themselves, and a hero is worth several of them.
    w := case when storm = 'ab' then case when public.rnd() < 0.5 then 'a' else 'b' end else storm end;
    select count(*) into ids from unnest(public.sea_awake(case w when 'a' then d.a_ship else d.b_ship end)) x;
    odds := least(0.95, greatest(0.05, (public.sea_odds(public.sea_view(v, w))) + 0.12 * ids));
    v := public.duel_boarded(v, w, case when public.rnd() < odds then w end);
    update public.sea_duels set st = v where id = did;
  end if;
  if v ->> 'end' is not null then perform public.duel_finish(did, t);
  else perform public.sea_poke(d.a_ship, null), public.sea_poke(d.b_ship, null); end if;
end $$;

-- As sea_cannot(), with four differences: the guns are loaded for the next turn, muskets are ready two steps away (the ships may come nearer first), ropes hold a ship, and side by side the helm can stay at the other ship (who wants to leave has to be faster).
create or replace function public.duel_cannot(v jsonb, p_post text, p_order text) returns text language sql immutable set search_path to 'public' as $$
  select case when p_post = 'helm' and p_order = 'close' or p_post = 'guns' and p_order = 'grape' and jsonb_typeof(v -> 'far') = 'array' or p_post = 'board' and p_order = 'shoot' and (v ->> 'd')::int = 2 then null when p_post = 'helm' and p_order = 'away' and (v ->> 'hook')::boolean then 'tied' else public.sea_cannot(v, p_post, p_order) end
$$;

-- Nobody is watching any more, on either ship.
create or replace function public.duel_alone(did bigint, t timestamptz) returns void language plpgsql security definer set search_path to 'public' as $$
declare d public.sea_duels; v jsonb; ma text; mb text;
begin
  select * into d from public.sea_duels where id = did;
  select mood into ma from public.ships where id = d.a_ship; select mood into mb from public.ships where id = d.b_ship;
  v := d.st;
  for i in 1 .. 60 loop
    exit when v ->> 'end' is not null;
    v := public.sea_clash(v, public.duel_mates(v, 'a', case when (v -> 'a' ->> 'h')::numeric >= 30 then ma else 'run' end, did), public.duel_mates(v, 'b', case when (v -> 'b' ->> 'h')::numeric >= 30 then mb else 'run' end, did));
  end loop;
  update public.sea_duels set st = v where id = did;
  perform public.duel_finish(did, t);
end $$;

-- It is over. The beaten ship is towed away, the other one takes what it can carry.
create or replace function public.duel_finish(did bigint, t timestamptz) returns void language plpgsql security definer set search_path to 'public' as $$
declare d public.sea_duels; s public.ships; o public.ships; sp jsonb; x text; y text; sid bigint; mh numeric; m0 int; dead int; ids uuid[]; cid uuid; gain int; before int; after int; fin text; win text; won boolean; lost boolean; part numeric; room int; n int; r record;
  res jsonb := '{}'::jsonb; got int := 0; gone int := 0; spoil jsonb := '{}'::jsonb; w public.characters; l public.characters; claim int := 0; go boolean; hold jsonb;
begin
  select * into d from public.sea_duels where id = did;
  fin := d.st ->> 'end'; win := d.st ->> 'win';
  foreach x in array array['a', 'b'] loop
    y := case x when 'a' then 'b' else 'a' end; sid := case x when 'a' then d.a_ship else d.b_ship end; won := win is not distinct from x; m0 := case x when 'a' then d.a_sailors else d.b_sailors end;
    select * into s from public.ships where id = sid;
    sp := public.ship_spec(s.hull, s.build, s.parts); mh := (d.st -> x ->> 'h')::numeric;
    if won and mh < (d.st -> x ->> 'h0')::numeric then mh := mh + ((d.st -> x ->> 'h0')::numeric - mh) * 0.35; end if;   -- time for the worst holes
    dead := round(m0 * (1 - least(1, (d.st -> x ->> 'c')::numeric / greatest(1, (d.st -> x ->> 'c0')::numeric))) * case when win = y then 0.6 else 1 end);
    update public.ships set state = 'anchored', hp = (sp ->> 'hp')::numeric * mh / 100, hp_at = t, sailors = greatest(0, sailors - dead),
           used = case when sp -> 'fx' ? 'save' and not (d.st -> x ->> 'save')::boolean and coalesce((used ->> 'save')::timestamptz, '-infinity') < d.started_at - interval '1 day' then used || jsonb_build_object('save', d.started_at) else used end where id = sid;
    select coalesce(array_agg(a.character_id order by a.character_id), '{}') into ids from public.ship_aboard a where a.ship_id = sid;
    gain := case when d.gank then 0 else round((case when won then 70 when win is not null then 30 else 15 end) * (1 + coalesce((sp -> 'fx' ->> 'xp')::numeric, 0))) end;
    foreach cid in array ids loop
      select q.xp into before from public.sea_log q where q.character_id = cid; before := coalesce(before, 0);
      insert into public.sea_log (character_id, xp, fights, wins) values (cid, gain, 1, won::int)
      on conflict (character_id) do update set xp = least(public.prof_xp_for(100), sea_log.xp + gain), fights = sea_log.fights + 1, wins = sea_log.wins + excluded.wins returning xp into after;
      if public.prof_level_of(after) > public.prof_level_of(before) then perform public.write_log(cid, 'info', format('Sailing rises to %s.', public.prof_level_of(after))); end if;
      update public.characters set action = null, action_zone = null, action_started_at = null, action_ends_at = null where id = cid and action = 'sail';
    end loop;
    spoil := spoil || jsonb_build_object(x, jsonb_build_object('men', dead, 'sailing', gain));
  end loop;

  if win is not null then
    sid := case win when 'a' then d.b_ship else d.a_ship end;
    select * into s from public.ships where id = case win when 'a' then d.a_ship else d.b_ship end; select * into o from public.ships where id = sid;
    select coalesce(jsonb_object_agg(g.resource_id, g.qty), '{}'::jsonb) into hold from public.ship_goods g where g.ship_id = sid;
    gone := public.ship_towed(sid, t, case when d.gank and win = 'a' then 'gank' else 'battle' end);
    update public.ships set calm_until = now() + make_interval(mins => (60 * public.ct('ship_calm'))::int) where id = sid;
    -- What she lost and the sea did not keep.
    part := case fin when 'sunk' then 0.5 else 1 end; room := public.ship_room(s);
    for r in select k.key id, floor((k.value::int - coalesce((select g.qty from public.ship_goods g where g.ship_id = sid and g.resource_id = k.key), 0)) * part)::int n from jsonb_each_text(hold) k order by 2 desc loop
      n := least(room, r.n); room := room - n;
      if n > 0 then
        insert into public.ship_goods (ship_id, resource_id, qty) values (s.id, r.id, n) on conflict (ship_id, resource_id) do update set qty = ship_goods.qty + excluded.qty;
        res := res || jsonb_build_object(r.id, n); got := got + n;
      end if;
    end loop;
    -- The price on the head of the captain who lost.
    select * into w from public.characters where id = s.owner_id; select * into l from public.characters where id = o.owner_id;
    if l.pvp_bounty > 0 and not (d.gank and win = 'a') then
      claim := l.pvp_bounty;
      update public.characters set pvp_bounty = 0 where id = l.id;
      update public.characters set gold = least(2000000000, gold::bigint + claim)::int where id = w.id;
      perform public.write_log(w.id, 'win', format('The bounty of %s gold on %s is yours.', claim, l.name));
    end if;
    spoil := jsonb_set(jsonb_set(spoil, array[win], spoil -> win || jsonb_build_object('res', res, 'gold', claim)), array[case win when 'a' then 'b' else 'a' end],
                      spoil -> (case win when 'a' then 'b' else 'a' end) || jsonb_build_object('gone', gone, 'port', (select city from public.ships where id = sid)));
    for cid in select a.character_id from public.ship_aboard a where a.ship_id = s.id order by 1 loop
      perform public.write_log(cid, 'win', case when d.gank and win = 'a' then format('%s is beaten (%s turns). There was nothing to win.', o.name, d.st ->> 'turn')
                                                else format('%s is beaten (%s turns). %s pieces of her cargo are in your hold now.', o.name, d.st ->> 'turn', got) end);
    end loop;
  else
    foreach x in array array['a', 'b'] loop
      y := d.st -> case x when 'a' then 'b' else 'a' end ->> 'name';
      for cid in select a.character_id from public.ship_aboard a where a.ship_id = case x when 'a' then d.a_ship else d.b_ship end order by 1 loop
        perform public.write_log(cid, 'info', case when d.st ->> 'ran' = x then format('You get away from %s.', y) when d.st ->> 'ran' = 'ab' then format('You and %s lose sight of each other.', y) else format('%s gets away from you.', y) end);
      end loop;
    end loop;
  end if;
  select * into s from public.ships where id = d.b_ship;
  go := s.state = 'anchored' and cardinality(d.route) > 0 and s.hp >= 0.25 * (public.ship_spec(s.hull, s.build, s.parts) ->> 'hp')::numeric;
  update public.sea_duels set status = 'over', ended_at = t, turn_ends_at = null, a_orders = '{}', b_orders = '{}', ready = '{}', loot = jsonb_set(spoil, '{b}', spoil -> 'b' || jsonb_build_object('on', go)) where id = did;
  delete from public.sea_duels where status = 'over' and ended_at < t - interval '2 days' and (a_ship in (d.a_ship, d.b_ship) or b_ship in (d.a_ship, d.b_ship));
  if go then
    update public.ships set route = d.route, dock_at = d.dock_at where id = s.id;
    perform public.ship_leg(s.id, t);
  end if;
  perform public.sea_poke(d.a_ship, null), public.sea_poke(d.b_ship, null);
  -- Whoever was towed is no longer aboard, and still wants to know.
  for cid in select distinct p.value::uuid from jsonb_each_text(d.a_posts || jsonb_build_object('o1', w.id, 'o2', l.id)) p where p.value is not null union select p.value::uuid from jsonb_each_text(d.b_posts) p order by 1 loop perform public.poke(cid, 'ship'); end loop;
end $$;

-- Goes on with a battle whose clock has run out or whose fight on the deck is over. The rows of the battle, of both ships and of everybody aboard are locked by the one who calls.
create or replace function public.duel_play(did bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare d public.sea_duels; g public.pvp_fights; v jsonb;
begin
  for i in 1 .. 8 loop
    select * into d from public.sea_duels where id = did;
    if d.id is null or d.status = 'over' then return; end if;
    if d.status = 'boarding' then
      select * into g from public.pvp_fights where id = d.fight_id;
      if g.status = 'active' then return; end if;
      update public.characters c set action = 'sail', action_zone = 'sea_' || d.water, action_started_at = now(), action_ends_at = null
        from public.ship_aboard a where a.ship_id in (d.a_ship, d.b_ship) and c.id = a.character_id and c.action is null;
      v := public.duel_boarded(d.st, d.st ->> 'storm', case when g.winner in ('a', 'b') then g.winner end);
      update public.sea_duels set st = v, status = 'active', fight_id = null, turn_ends_at = now() + make_interval(secs => public.ct('ship_turn')) where id = did;
      if v ->> 'end' is not null then perform public.duel_finish(did, now()); else perform public.sea_poke(d.a_ship, null), public.sea_poke(d.b_ship, null); end if;
      return;
    end if;
    if d.turn_ends_at > now() then return; end if;
    if d.a_missed >= 2 and d.b_missed >= 2 then perform public.duel_alone(did, d.turn_ends_at); return; end if;
    perform public.duel_step(did, d.turn_ends_at);
  end loop;
end $$;

-- For everybody who only looks: if somebody else is busy with this battle, let them. (They hold its row and wait for ships and people; to wait for them here could tie a knot.)
create or replace function public.duel_settle(did bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare d public.sea_duels; n int;
begin
  select * into d from public.sea_duels where id = did and status <> 'over' for update skip locked;
  if d.id is null then return; end if;
  perform 1 from public.ships where id in (d.a_ship, d.b_ship) order by id for update skip locked;
  get diagnostics n = row_count;
  if n < 2 then return; end if;
  perform 1 from public.characters c join public.ship_aboard a on a.character_id = c.id where a.ship_id in (d.a_ship, d.b_ship) order by c.id for update of c;
  perform public.duel_play(did);
end $$;

-- The battle of the hero's ship, locked and up to date.
create or replace function public.duel_open(did bigint) returns public.sea_duels language plpgsql security definer set search_path to 'public' as $$
declare d public.sea_duels;
begin
  select * into d from public.sea_duels where id = did for update;
  if d.status <> 'over' then
    perform 1 from public.ships where id in (d.a_ship, d.b_ship) order by id for update;
    perform 1 from public.characters c join public.ship_aboard a on a.character_id = c.id where a.ship_id in (d.a_ship, d.b_ship) order by c.id for update of c;
    perform public.duel_play(did);
    select * into d from public.sea_duels where id = did;
  end if;
  return d;
end $$;

-- On which side a hero is (or was).
create or replace function public.duel_side(d public.sea_duels, cid uuid) returns text language sql stable security definer set search_path to 'public' as $$
  select case (select a.ship_id from public.ship_aboard a where a.character_id = cid) when d.a_ship then 'a' when d.b_ship then 'b' else
    case when exists (select 1 from jsonb_each_text(d.a_posts) p where p.value = cid::text) then 'a' when exists (select 1 from jsonb_each_text(d.b_posts) p where p.value = cid::text) then 'b'
         when exists (select 1 from public.ships s where s.id = d.a_ship and s.owner_id = cid) then 'a' when exists (select 1 from public.ships s where s.id = d.b_ship and s.owner_id = cid) then 'b' end end
$$;

-- The battle in the shape of sea_battle_json(), so that one window shows both.
create or replace function public.duel_json(d public.sea_duels, cid uuid) returns json language plpgsql stable security definer set search_path to 'public' as $$
declare x text := public.duel_side(d, cid); s public.ships; o public.ships; v jsonb; posts jsonb; t public.characters; theirs uuid[]; n int;
begin
  if d.id is null or x is null then return null; end if;
  select * into s from public.ships where id = case x when 'a' then d.a_ship else d.b_ship end; select * into o from public.ships where id = case x when 'a' then d.b_ship else d.a_ship end;
  select * into t from public.characters where id = o.owner_id;
  v := public.sea_view(d.st, x); posts := case x when 'a' then d.a_posts else d.b_posts end; theirs := public.sea_awake(o.id); n := (v ->> 'turn')::int;
  return json_build_object('id', d.id, 'status', d.status, 'duel', true, 'ship', s.id, 'ship_name', s.name, 'captain', s.owner_id, 'water', d.water, 'level', d.level, 'mine', x = 'a', 'away', case x when 'b' then d.b_away else false end,
    'crime', d.crime, 'gank', d.gank,
    'foe', json_build_object('id', 'ship', 'sort', 'ship', 'title', (select h.name from public.ship_hulls h where h.id = o.hull), 'name', o.name, 'limb', 'Sails', 'blurb', '', 'captain', t.name, 'captain_id', t.id, 'level', t.level, 'class', t.class,
      'guild', (select g.tag from public.guild_members m join public.guilds g on g.id = m.guild_id where m.character_id = t.id), 'hull', o.hull, 'build', o.build, 'parts', o.parts, 'guns', (select g.name from public.ship_guns g where g.id = o.guns),
      'awake', cardinality(theirs), 'ready', cardinality(theirs) > 0 and theirs <@ d.ready),
    'st', (v - 'sk') || jsonb_build_object('log', coalesce((select jsonb_agg(e order by i) from jsonb_array_elements(v -> 'log') with ordinality z(e, i) where (e ->> 't')::int >= n - 2), '[]'::jsonb), 'odds', public.sea_odds(v)),
    'skill', v -> 'sk', 'mates', case when d.status = 'active' then public.duel_mates(d.st, x, 'fight', d.id) end, 'armed', jsonb_typeof(v -> 'far') is not distinct from 'array', 'guns', (select g.name from public.ship_guns g where g.id = s.guns),
    'posts', coalesce((select json_object_agg(p.key, json_build_object('id', c.id, 'name', c.name, 'ready', c.id = any(d.ready), 'awake', c.seen_at > now() - interval '3 minutes')) from jsonb_each_text(posts) p join public.characters c on c.id = p.value::uuid), '{}'::json),
    'orders', case x when 'a' then d.a_orders else d.b_orders end, 'ready', cid = any(d.ready), 'turn_ends_at', d.turn_ends_at, 'fight', d.fight_id,
    'fighting', exists (select 1 from public.pvp_fights p where p.id = d.fight_id and p.status = 'active' and cid = any(p.side_a || p.side_b)),
    'loot', coalesce(d.loot -> x, '{}'::jsonb), 'started_at', d.started_at, 'ended_at', d.ended_at);
end $$;

create or replace function public.duel_order(c public.characters, did bigint, p_turn int, p_orders jsonb) returns json language plpgsql security definer set search_path to 'public' as $$
declare d public.sea_duels := public.duel_open(did); x text; sid bigint; cap boolean; k text; v text; no text; holder uuid; awake uuid[]; posts jsonb; given jsonb; everybody uuid[];
begin
  if d.status <> 'active' or (d.st ->> 'turn')::int <> p_turn then return public.duel_json(d, c.id); end if;   -- that turn has been played
  x := public.duel_side(d, c.id); sid := case x when 'a' then d.a_ship else d.b_ship end; posts := case x when 'a' then d.a_posts else d.b_posts end; given := case x when 'a' then d.a_orders else d.b_orders end;
  cap := exists (select 1 from public.ships where id = sid and owner_id = c.id);
  update public.characters set seen_at = now() where id = c.id;
  awake := public.sea_awake(sid) || c.id;
  for k, v in select key, value from jsonb_each_text(coalesce(p_orders, '{}'::jsonb)) loop
    holder := (posts ->> k)::uuid;
    if not (coalesce(holder = c.id, false) or (cap and (holder is null or holder <> all(awake)))) then raise exception 'Somebody else stands at that post' using detail = public.err_ev('e_sea_post', '[]'::jsonb); end if;
    no := public.duel_cannot(public.sea_view(d.st, x), k, v);
    if no is not null and no <> 'unarmed' then raise exception 'That order cannot be given now' using detail = public.err_ev('e_sea_order', '[]'::jsonb); end if;
    if no is null then given := given || jsonb_build_object(k, v); end if;
  end loop;
  update public.sea_duels set a_orders = case x when 'a' then given else a_orders end, b_orders = case x when 'b' then given else b_orders end, ready = array_append(array_remove(ready, c.id), c.id) where id = did returning * into d;
  -- The turn is played when everybody at a post has spoken, on both ships.
  everybody := public.sea_awake(d.a_ship) || public.sea_awake(d.b_ship);
  if not exists (select 1 from unnest(everybody) a where a <> all(d.ready) and (exists (select 1 from jsonb_each_text(d.a_posts) p where p.value = a::text) or exists (select 1 from jsonb_each_text(d.b_posts) p where p.value = a::text)
                                                                               or exists (select 1 from public.ships s where s.id in (d.a_ship, d.b_ship) and s.owner_id = a))) then
    perform public.duel_step(did, now());
    select * into d from public.sea_duels where id = did;
  end if;
  perform public.sea_poke(d.a_ship, c.id), public.sea_poke(d.b_ship, c.id);
  return public.duel_json(d, c.id);
end $$;

create or replace function public.duel_post(c public.characters, did bigint, p_post text) returns json language plpgsql security definer set search_path to 'public' as $$
declare d public.sea_duels := public.duel_open(did); x text; sid bigint; v jsonb; k text;
begin
  if d.status = 'over' then return public.duel_json(d, c.id); end if;
  x := public.duel_side(d, c.id); sid := case x when 'a' then d.a_ship else d.b_ship end; v := case x when 'a' then d.a_posts else d.b_posts end;
  if (v ->> p_post)::uuid <> c.id and (v ->> p_post)::uuid = any(public.sea_awake(sid)) then raise exception 'Somebody else stands at that post' using detail = public.err_ev('e_sea_post', '[]'::jsonb); end if;
  for k in select key from jsonb_each_text(v) where value = c.id::text loop v := v - k; end loop;
  v := v || jsonb_build_object(p_post, c.id);
  update public.sea_duels set st = jsonb_set(st, array[x, 'sk'], public.sea_skills(v, level)), a_posts = case x when 'a' then v else a_posts end, b_posts = case x when 'b' then v else b_posts end,
         a_orders = case x when 'a' then a_orders - p_post else a_orders end, b_orders = case x when 'b' then b_orders - p_post else b_orders end, ready = array_remove(ready, c.id) where id = did returning * into d;
  perform public.sea_poke(sid, c.id);
  return public.duel_json(d, c.id);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The other ships on the water
-- ---------------------------------------------------------------------------------------------------------------
-- In which water a ship is now; halfway between two it changes from one to the other.
create or replace function public.sea_place(s public.ships) returns int language sql stable set search_path to 'public' as $$
  select case when s.state = 'sailing' and (s.water is null or now() > s.started_at + (s.arrives_at - s.started_at) / 2) then s.to_water else s.water end
$$;

-- The ships of other players that the lookout sees. Voyages whose clock has run out are caught up first, a few at a time.
create or replace function public.sea_ships() returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); own public.ships; a int[]; b int[]; r int; x bigint;
begin
  if c.id is null then return '[]'::json; end if;
  select s.* into own from public.ship_aboard o join public.ships s on s.id = o.ship_id where o.character_id = c.id and s.state in ('anchored', 'sailing', 'battle');
  if own.id is not null then a := array[public.sea_place(own)]; r := 1 + coalesce((public.ship_fx(own.parts) ->> 'sight')::int, 0);
  else a := (select array_agg(w.id) from public.sea_waters w join public.zones z on z.id = c.location and z.region = any(w.shore)); r := 0; end if;   -- from the beach only what lies before it
  if a is null then return '[]'::json; end if;
  b := a;
  for i in 1 .. least(4, r) loop
    b := coalesce((select array_agg(distinct n) from public.sea_waters w, unnest(w.near) n where w.id = any(b) and n <> all(a)), '{}'); a := a || b;
  end loop;
  for x in select s.id from public.ships s where s.state = 'sailing' and s.arrives_at <= now() and s.id is distinct from own.id and (s.to_water = any(a) or s.route && a) order by s.arrives_at limit 5 for update skip locked loop
    perform public.ship_settle(x);
  end loop;
  return coalesce((select json_agg(json_build_object('id', q.id, 'name', q.name, 'hull', q.hull, 'build', q.build, 'parts', q.parts, 'state', q.state, 'water', q.water, 'to_water', q.to_water, 'at', q.at,
      'from', case when q.from_x is not null then json_build_array(q.from_x, q.from_y) end, 'started_at', q.started_at, 'arrives_at', q.arrives_at,
      'captain', q.cname, 'captain_id', q.owner_id, 'level', q.clevel, 'class', q.cclass, 'guild', q.tag, 'aboard', q.n, 'awake', q.awake, 'wanted', q.wanted, 'bounty', q.bounty, 'war', q.war,
      'worth', case when own.id is not null and own.owner_id = c.id and q.n > 0 then public.sea_worth(own, q.s, (select w.level from public.sea_waters w where w.id = q.at)) end,
      'no', q.no, 'crime', q.kind = 1 and not q.wanted and not q.war, 'gank', q.kind > 1 and not q.wanted and q.clevel <= c.level - public.pvp_gank_gap()) order by (q.at = a[1]) desc, q.id desc)
    from (select s.*, s s, t.name cname, t.level clevel, t.class cclass, t.pvp_bounty bounty, public.wanted(t.id) wanted, public.war_foes(c.id, t.id) war, public.sea_place(s) at, k.kind,
                 (select g.tag from public.guild_members m join public.guilds g on g.id = m.guild_id where m.character_id = t.id) tag, (select count(*) from public.ship_aboard o where o.ship_id = s.id) n, cardinality(public.sea_awake(s.id)) awake,
                 public.sea_rob_no(c, s, k.kind) no
            from public.ships s join public.characters t on t.id = s.owner_id join public.sea_waters k on k.id = public.sea_place(s)
           where s.state in ('anchored', 'sailing', 'battle') and s.id is distinct from own.id and public.sea_place(s) = any(a) and not public.blocked_between(s.owner_id, c.id)
           order by (public.sea_place(s) = a[1]) desc, s.id desc limit 30) q), '[]'::json);
end $$;

-- The captain attacks another ship in the same water.
create or replace function public.sea_rob(p_ship bigint) returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); s public.ships; o public.ships; own bigint; x bigint; w public.sea_waters; no text; did bigint; d public.sea_duels;
begin
  select a.ship_id into own from public.ship_aboard a where a.character_id = c.id;
  -- Always the ship with the smaller number first, so that two captains who attack each other do not wait for each other for ever.
  for x in select q from unnest(array[own, p_ship]) q where q is not null order by 1 loop perform public.ship_settle(x); end loop;
  c := public.sea_hero();
  select * into s from public.ships where id = own; select * into o from public.ships where id = p_ship;
  if s.id is null or s.owner_id <> c.id then raise exception 'That is not your ship' using detail = public.err_ev('e_ship_not_yours', '[]'::jsonb); end if;
  if s.state <> 'anchored' then raise exception 'You are not at anchor' using detail = public.err_ev('e_ship_not_anchored', '[]'::jsonb); end if;
  if o.id is null or o.id = s.id or o.state not in ('anchored', 'sailing') or public.sea_place(o) is distinct from s.water then raise exception 'That ship is not here any more' using detail = public.err_ev('e_rob_gone', '[]'::jsonb); end if;
  select * into w from public.sea_waters where id = s.water;
  perform 1 from public.characters y join public.ship_aboard a on a.character_id = y.id where a.ship_id in (s.id, o.id) order by y.id for update of y;
  if exists (select 1 from public.ship_aboard a join public.battles y on y.character_id = a.character_id and y.status = 'active' where a.ship_id = s.id) then
    raise exception 'Somebody aboard is in a fight' using detail = public.err_ev('e_sea_busy', '[]'::jsonb);
  end if;
  if public.ship_hp(s, public.ship_spec(s.hull, s.build, s.parts), now()) < 0.25 * (public.ship_spec(s.hull, s.build, s.parts) ->> 'hp')::numeric then
    raise exception 'The hull will not stand a fight' using detail = public.err_ev('e_rob_hull', '[]'::jsonb);
  end if;
  no := public.sea_rob_no(c, o, w.kind);
  if no = 'empty' then raise exception 'There is nobody aboard, and an empty ship is left alone' using detail = public.err_ev('e_rob_empty', '[]'::jsonb);
  elsif no = 'guild' then raise exception 'You do not attack your own guild' using detail = public.err_ev('e_rob_guild', '[]'::jsonb);
  elsif no = 'party' then raise exception 'You do not attack your own party' using detail = public.err_ev('e_rob_party', '[]'::jsonb);
  elsif no = 'calm' then raise exception 'That ship was beaten a short while ago and is left alone' using detail = public.err_ev('e_rob_calm', '[]'::jsonb);
  elsif no = 'again' then raise exception 'You have attacked that ship within the last hour' using detail = public.err_ev('e_rob_again', '[]'::jsonb);
  elsif no = 'low' then raise exception 'In home waters the watch protects captains so far below your level' using detail = public.err_ev('e_rob_low', '[]'::jsonb);
  elsif no = 'asleep' then raise exception 'In home waters the watch protects ships whose crew is asleep' using detail = public.err_ev('e_rob_asleep', '[]'::jsonb);
  elsif no is not null then raise exception 'That ship is not here any more' using detail = public.err_ev('e_rob_gone', '[]'::jsonb); end if;
  update public.characters set seen_at = now() where id = c.id;
  did := public.duel_begin(s, o, c, w);
  select * into d from public.sea_duels where id = did;
  return public.duel_json(d, c.id);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Where the older rules meet the new battle
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.sea_battle() returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); sid bigint; b public.sea_battles; d public.sea_duels;
begin
  if c.id is null then return null; end if;
  perform public.ship_settle_hero(c.id);
  select ship_id into sid from public.ship_aboard where character_id = c.id;
  select * into d from public.sea_duels where id = public.duel_of(sid);
  if d.id is not null then return public.duel_json(d, c.id); end if;
  select * into b from public.sea_battles where ship_id = sid and status <> 'over';
  if b.id is null then
    select x.* into b from public.sea_battles x join public.ships s on s.id = x.ship_id
     where x.status = 'over' and x.ended_at > now() - interval '6 hours' and (x.ship_id = sid or s.owner_id = c.id or x.posts @> any (select jsonb_build_object(p, c.id) from unnest(array['helm', 'guns', 'deck', 'board']) p))
     order by x.ended_at desc limit 1;
    select x.* into d from public.sea_duels x where x.status = 'over' and x.ended_at > now() - interval '6 hours' and (b.id is null or x.ended_at >= b.ended_at) and public.duel_side(x, c.id) is not null order by x.ended_at desc limit 1;
    if d.id is not null then return public.duel_json(d, c.id); end if;
  end if;
  return public.sea_battle_json(b, c.id);
end $$;

select pg_temp.patch('public.sea_order(int, jsonb)', 'b public.sea_battles := public.sea_my_battle(c); cap boolean;', 'b public.sea_battles; did bigint; cap boolean;');
select pg_temp.patch('public.sea_order(int, jsonb)', E'begin\n  if b.status <> ''active''', E'begin\n  select public.duel_of(a.ship_id) into did from public.ship_aboard a where a.character_id = c.id;\n  if did is not null then return public.duel_order(c, did, p_turn, p_orders); end if;\n  b := public.sea_my_battle(c);\n  if b.status <> ''active''');
select pg_temp.patch('public.sea_post(text)', 'b public.sea_battles := public.sea_my_battle(c); v jsonb;', 'b public.sea_battles; did bigint; v jsonb;');
select pg_temp.patch('public.sea_post(text)', '  if (b.posts ->> p_post)::uuid <> c.id and', E'  select public.duel_of(a.ship_id) into did from public.ship_aboard a where a.character_id = c.id;\n  if did is not null then return public.duel_post(c, did, p_post); end if;\n  b := public.sea_my_battle(c);\n  if (b.posts ->> p_post)::uuid <> c.id and');
select pg_temp.patch('public.sea_settle(bigint)', 'if b.id is null then update public.ships set state = ''anchored'' where id = sid and state = ''battle''; return; end if;', 'if b.id is null then update public.ships set state = ''anchored'' where id = sid and state = ''battle'' and public.duel_of(sid) is null; return; end if;');
select pg_temp.patch('public.ship_settle(bigint)', E'begin\n  select * into s from public.ships where id = sid for update;', E'begin\n  if public.duel_of(sid) is not null then perform public.duel_settle(public.duel_of(sid)); end if;\n  select * into s from public.ships where id = sid for update;');
select pg_temp.patch('public.ship_settle_hero(uuid)', 'or g.turn_ends_at < now() - interval ''3 minutes'')))))) order by 1 loop',
  E'or g.turn_ends_at < now() - interval ''3 minutes'')))))\n                    or (s.state = ''battle'' and exists (select 1 from public.sea_duels d left join public.pvp_fights p on p.id = d.fight_id where s.id in (d.a_ship, d.b_ship) and d.status <> ''over''\n                                                         and (d.turn_ends_at <= now() or (d.status = ''boarding'' and (p.id is null or p.status <> ''active'')))))) order by 1 loop');
select pg_temp.patch('public.ship_towed(bigint, timestamptz, text)', 'x := public.ct(''ship_tow'')', 'x := case when p_why = ''gank'' then 0 else 1 end * public.ct(''ship_tow'')');
select pg_temp.patch('public.ship_towed(bigint, timestamptz, text)', 'perform public.write_log(cid, ''loss'', case when p_why = ''battle''',
  'perform public.write_log(cid, ''loss'', case when p_why = ''gank'' then format(''%s is beaten by a far stronger captain. Fishermen tow her to %s, and nothing of the cargo is missing.'', s.name, (select name from public.zones where id = port)) when p_why = ''battle''');

select pg_temp.patch('public.pvp_live_json(public.pvp_fights, uuid)', '''rating'', p.state -> ''rating'',', '''rating'', p.state -> ''rating'', ''sea'', coalesce((p.state ->> ''sea'')::boolean, false),');

-- Nobody calls the helpers from outside.
do $do$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('sea_side', 'sea_worth', 'sea_blow', 'sea_view', 'sea_clash', 'sea_clash_end', 'sea_tail', 'duel_of', 'sea_rob_no', 'duel_begin', 'duel_storm', 'duel_boarded',
               'duel_mates', 'duel_mood', 'duel_step', 'duel_cannot', 'duel_alone', 'duel_finish', 'duel_play', 'duel_settle', 'duel_open', 'duel_side', 'duel_json', 'duel_order', 'duel_post', 'sea_place', 'sea_ships', 'sea_rob') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $do$;
grant execute on function public.sea_ships(), public.sea_rob(bigint), public.sea_battle() to authenticated;
-- ---- Ukrainian (written by scripts/l10n0287/gen.mjs) ----
-- Interface, patch notes and journal lines (115)
with t(k, uk, src) as (values
  ('🏴‍☠️ Robbery at sea', '🏴‍☠️ Розбій на морі', '🏴‍☠️ Robbery at sea'),
  ('<strong>Other ships.</strong> The chart shows the ships of other players in your water and in the waters next to it, with the captain''s name and level. The Ship tab says how strong each one is beside yours. To attack, drop anchor in the same water and press <strong>Attack this ship</strong>. A ship that sails through can be caught too. Only the captain gives that order.', '<strong>Чужі кораблі.</strong> Карта показує кораблі інших гравців у вашій воді та в сусідніх водах, з іменем і рівнем капітана. На вкладці «Корабель» видно, наскільки сильний кожен із них проти вашого. Щоб напасти, киньте якір у тій самій воді й натисніть <strong>Напасти на цей корабель</strong>. Корабель, що пропливає повз, теж можна перехопити. Такий наказ віддає лише капітан.', '<strong>Other ships.</strong> The chart shows the ships of other players in your water and in the waters next to it, with the captain''s name and level. The Ship tab says how strong each one is beside yours. To attack, drop anchor in the same water and press <strong>Attack this ship</strong>. A ship that sails through can be caught too. Only the captain gives that order.'),
  ('<strong>Home waters.</strong> Robbery is a crime there, just as in the kingdom lands. The captain is Wanted for 6 hours (more robberies add up, to 24 at most), a bounty of 50 gold × their level goes on their head, and no harbour lets them in. The watch protects captains 8 levels below you or more, and ships whose crew is asleep. None of this counts for a Wanted captain: anyone may attack, and whoever wins gets the bounty. A guild at war with yours may be attacked without becoming Wanted.', '<strong>Домашні води.</strong> Розбій там злочин, так само як у землях королівств. Капітана розшукують 6 годин (нові грабунки додаються, але не понад 24), за його голову призначають нагороду 50 золота × його рівень, і жодна гавань його не впускає. Варта захищає капітанів, що на 8 рівнів нижчі за вас або ще нижчі, і кораблі, де команда спить. Для капітана в розшуку все це не діє: напасти може будь-хто, а переможець забирає нагороду. На гільдію, з якою воює ваша, можна нападати, не потрапляючи в розшук.', '<strong>Home waters.</strong> Robbery is a crime there, just as in the kingdom lands. The captain is Wanted for 6 hours (more robberies add up, to 24 at most), a bounty of 50 gold × their level goes on their head, and no harbour lets them in. The watch protects captains 8 levels below you or more, and ships whose crew is asleep. None of this counts for a Wanted captain: anyone may attack, and whoever wins gets the bounty. A guild at war with yours may be attacked without becoming Wanted.'),
  ('<strong>The outer ocean and the dark water</strong> belong to nobody. Every ship may be attacked there, also one whose crew is asleep, so drop anchor in home waters or in a harbour before you go to bed. But if the captain is 10 levels below you or more, there is nothing to win, they lose nothing of their cargo, and a bounty goes on your head.', '<strong>Зовнішній океан і темна вода</strong> не належать нікому. Там можна напасти на будь-який корабель, навіть коли його команда спить, тож перш ніж іти спати, киньте якір у домашніх водах або в гавані. Але якщо капітан на 10 рівнів нижчий за вас або ще нижчий, здобичі не буде, його вантаж лишиться цілим, а за вашу голову призначать нагороду.', '<strong>The outer ocean and the dark water</strong> belong to nobody. Every ship may be attacked there, also one whose crew is asleep, so drop anchor in home waters or in a harbour before you go to bed. But if the captain is 10 levels below you or more, there is nothing to win, they lose nothing of their cargo, and a bounty goes on your head.'),
  ('<strong>Who is left alone:</strong> your own guild and party, a ship with nobody aboard, a ship in a harbour, and a ship that was beaten in the last two hours. You cannot attack the same ship twice within an hour.', '<strong>Кого не чіпають:</strong> вашу гільдію й ваш гурт, корабель, де нікого немає на борту, корабель у гавані та корабель, який перемогли за останні дві години. На той самий корабель не можна напасти двічі за годину.', '<strong>Who is left alone:</strong> your own guild and party, a ship with nobody aboard, a ship in a harbour, and a ship that was beaten in the last two hours. You cannot attack the same ship twice within an hour.'),
  ('<strong>Turns.</strong> Both crews give their orders at the same time, and then everything happens at once. When everybody is ready, the turn does not wait for the clock. The rules are those of a battle against corsairs, with one difference: what you load now is fired in the <em>next</em> turn, and the others can see it. You see theirs too.', '<strong>Ходи.</strong> Обидві команди віддають накази одночасно, а потім усе стається разом. Коли всі готові, хід не чекає на годинник. Правила ті самі, що й у битві з корсарами, з однією різницею: те, що ви заряджаєте зараз, вистрілить <em>наступного</em> ходу, і противник це бачить. Ви теж бачите, що в нього.', '<strong>Turns.</strong> Both crews give their orders at the same time, and then everything happens at once. When everybody is ready, the turn does not wait for the clock. The rules are those of a battle against corsairs, with one difference: what you load now is fired in the <em>next</em> turn, and the others can see it. You see theirs too.'),
  ('<strong>Speed.</strong> If one ship closes in while the other pulls away, the faster one gets its way. Slim hulls and good sails are fast, torn sails and a thin crew are slow. That is what chain shot is for.', '<strong>Швидкість.</strong> Якщо один корабель підходить ближче, а інший відходить, виходить так, як хоче швидший. Вузький корпус і добрі вітрила роблять корабель швидким, подерті вітрила й мала команда повільним. Для цього й потрібні ланцюги.', '<strong>Speed.</strong> If one ship closes in while the other pulls away, the faster one gets its way. Slim hulls and good sails are fast, torn sails and a thin crew are slow. That is what chain shot is for.'),
  ('<strong>Storming</strong> needs both ships side by side. Then the heroes of both ships fight on the deck, turn by turn as in the ring, and nobody loses health for good. The side that wins has the other ship. If nobody over there is awake, the crews settle it among themselves.', '<strong>Штурм</strong> можливий, лише коли кораблі борт до борту. Тоді герої обох кораблів б’ються на палубі, хід за ходом, як на арені, і здоров’я ніхто насправді не втрачає. Хто переміг, той узяв чужий корабель. Якщо там ніхто не в грі, команди вирішують це між собою.', '<strong>Storming</strong> needs both ships side by side. Then the heroes of both ships fight on the deck, turn by turn as in the ring, and nobody loses health for good. The side that wins has the other ship. If nobody over there is awake, the crews settle it among themselves.'),
  ('<strong>What it is about.</strong> The beaten ship is towed to the nearest port and loses a quarter of its cargo. The winner gets all of that quarter, or half of it if the ship was sunk, as much as the hold has room for. From a ship with a hidden hold it is only a tenth of the cargo. Nobody loses the ship, gear, gold or anything from their bag.', '<strong>Що на кону.</strong> Переможений корабель буксирують до найближчого порту, і він втрачає чверть вантажу. Переможець забирає всю цю чверть, а якщо корабель потопили, то половину її, скільки вміститься в трюм. З корабля зі схованим трюмом це лише десята частина вантажу. Корабля, спорядження, золота чи речей із торби ніхто не втрачає.', '<strong>What it is about.</strong> The beaten ship is towed to the nearest port and loses a quarter of its cargo. The winner gets all of that quarter, or half of it if the ship was sunk, as much as the hold has room for. From a ship with a hidden hold it is only a tenth of the cargo. Nobody loses the ship, gear, gold or anything from their bag.'),
  ('<strong>If you are away,</strong> the mates give the orders, and they run or fight as you told them on the Ship tab. After twenty turns it gets dark, and both ships go their own way.', '<strong>Якщо вас немає,</strong> накази віддають матроси: вони тікають або б’ються, як ви сказали їм на вкладці «Корабель». Після двадцяти ходів темніє, і кораблі розходяться.', '<strong>If you are away,</strong> the mates give the orders, and they run or fight as you told them on the Ship tab. After twenty turns it gets dark, and both ships go their own way.'),
  ('On the deck', 'На палубі', 'On the deck'),
  ('crew against crew', 'команда проти команди', 'crew against crew'),
  ('The fight on the deck', 'Бій на палубі', 'The fight on the deck'),
  ('Whoever wins the deck of the other ship has beaten it. Nobody is hurt for real.', 'Хто здобуде палубу чужого корабля, той його переміг. Насправді ніхто не постраждає.', 'Whoever wins the deck of the other ship has beaten it. Nobody is hurt for real.'),
  ('{0}, captain {1}, lv {2}', '{0}, капітан {1}, рів. {2}', '{0}, captain {1}, lv {2}'),
  ('Both crews give their orders at the same time.', 'Обидві команди віддають накази одночасно.', 'Both crews give their orders at the same time.'),
  ('You see what they have in their guns, and they see what is in yours. What their helmsman and their boarders do you only see when it happens.', 'Ви бачите, що в їхніх гарматах, а вони бачать, що у ваших. Що роблять їхній стерновий та абордажники, видно лише тоді, коли це стається.', 'You see what they have in their guns, and they see what is in yours. What their helmsman and their boarders do you only see when it happens.'),
  ('The guns fire what was loaded in the turn before.', 'Гармати стріляють тим, що зарядили минулого ходу.', 'The guns fire what was loaded in the turn before.'),
  ('What you order now is fired in the next turn.', 'Те, що ви накажете зараз, вистрілить наступного.', 'What you order now is fired in the next turn.'),
  ('The faster ship decides', 'Швидший корабель вирішує,', 'The faster ship decides'),
  ('whether you come nearer or not. Torn sails make a ship slow. From more than three steps away a ship is gone.', 'зблизитеся ви чи ні. З подертими вітрилами корабель повільний. Хто відійшов далі ніж на три кроки, той утік.', 'whether you come nearer or not. Torn sails make a ship slow. From more than three steps away a ship is gone.'),
  ('The winner takes a quarter of the cargo', 'Переможець забирає чверть вантажу', 'The winner takes a quarter of the cargo'),
  (', as much as fits, and the bounty on the captain. A ship beaten with the guns leaves half of that to the sea. The beaten ship is towed to a port and is safe for two hours.', ', скільки вміститься, і нагороду за голову капітана. Якщо корабель здолали гарматами, половина цього дістається морю. Переможений корабель буксирують до порту, і дві години його ніхто не чіпає.', ', as much as fits, and the bounty on the captain. A ship beaten with the guns leaves half of that to the sea. The beaten ship is towed to a port and is safe for two hours.'),
  ('Heroes at a post do better than the mates. Whoever says nothing in time leaves it to them. After twenty turns it gets dark, and everybody goes home.', 'Герої на постах справляються краще за матросів. Хто не встиг сказати вчасно, лишає справу їм. Після двадцяти ходів темніє, і всі розпливаються по домівках.', 'Heroes at a post do better than the mates. Whoever says nothing in time leaves it to them. After twenty turns it gets dark, and everybody goes home.'),
  ('Their captain was so far below you that there was nothing to win.', 'Їхній капітан був настільки нижчий за вас рівнем, що здобичі не було.', 'Their captain was so far below you that there was nothing to win.'),
  ('{0}Your guns:', '{0}Ваші гармати:', '{0}Your guns:'),
  ('{0}Nobody over there is awake.', '{0}У них зараз ніхто не в грі.', '{0}Nobody over there is awake.'),
  ('{0}They have given their orders and wait for you.', '{0}Вони вже віддали накази й чекають на вас.', '{0}They have given their orders and wait for you.'),
  ('the crew of {0}', 'команда корабля {0}', 'the crew of {0}'),
  ('less harm', 'менше шкоди', 'less harm'),
  ('stay with them', 'не відставати', 'stay with them'),
  ('if near enough', 'якщо досить близько', 'if near enough'),
  ('hold them', 'втримати їх', 'hold them'),
  ('cut the ropes', 'перерізати канати', 'cut the ropes'),
  ('if they come', 'якщо прийдуть', 'if they come'),
  ('Your ship is faster.', 'Ваш корабель швидший.', 'Your ship is faster.'),
  ('Their ship is faster.', 'Їхній корабель швидший.', 'Their ship is faster.'),
  ('Both ships are equally fast.', 'Обидва кораблі однаково швидкі.', 'Both ships are equally fast.'),
  ('Bounty: {0} gold', 'Нагорода: {0} золота', 'Bounty: {0} gold'),
  ('The heroes of both ships fight on the deck. The ships lie side by side until that is over.', 'Герої обох кораблів б’ються на палубі. Доки це триває, кораблі стоять борт до борту.', 'The heroes of both ships fight on the deck. The ships lie side by side until that is over.'),
  ('Load next', 'Зарядити далі', 'Load next'),
  ('{0}: {1}, lv {2}', '{0}: {1}, рів. {2}', '{0}: {1}, lv {2}'),
  ('{0}{1}captain {2}, lv {3}', '{0}{1}капітан {2}, рів. {3}', '{0}{1}captain {2}, lv {3}'),
  ('The guns are firing.', 'Гримлять гармати.', 'The guns are firing.'),
  ('Sails through this water.', 'Пливе через цю воду.', 'Sails through this water.'),
  ('Lies at anchor.', 'Стоїть на якорі.', 'Lies at anchor.'),
  ('Nobody is aboard.', 'На борту нікого.', 'Nobody is aboard.'),
  ('{0} aboard', 'На борту {0}', '{0} aboard'),
  (', all of them asleep', ', усі сплять', ', all of them asleep'),
  ('⚠ Wanted for robbery', '⚠ У розшуку за розбій', '⚠ Wanted for robbery'),
  (': {0} gold for whoever beats the captain', ': {0} золота тому, хто здолає капітана', ': {0} gold for whoever beats the captain'),
  ('Your guilds are at war.', 'Ваші гільдії воюють.', 'Your guilds are at war.'),
  ('⚔ Attack this ship', '⚔ Напасти на цей корабель', '⚔ Attack this ship'),
  ('Here this is a crime.', 'Тут це злочин.', 'Here this is a crime.'),
  ('Far below you: nothing to win.', 'Набагато нижчий рівень: здобичі не буде.', 'Far below you: nothing to win.'),
  ('Win, and a quarter of the cargo is yours.', 'Переможете, і чверть вантажу ваша.', 'Win, and a quarter of the cargo is yours.'),
  ('{0}{1}{2}, lv {3}', '{0}{1}{2}, рів. {3}', '{0}{1}{2}, lv {3}'),
  ('Robbery at Sea', 'Розбій на морі', 'Robbery at Sea'),
  ('Other players'' ships are on the chart now, with the name and level of the captain, and the Ship tab says how strong each one is beside yours. Drop anchor in the same water, and you can attack.', 'Тепер на карті видно кораблі інших гравців з іменем і рівнем капітана, а вкладка «Корабель» каже, наскільки сильний кожен із них проти вашого. Киньте якір у тій самій воді, і можна нападати.', 'Other players'' ships are on the chart now, with the name and level of the captain, and the Ship tab says how strong each one is beside yours. Drop anchor in the same water, and you can attack.'),
  ('Both crews give their orders at the same time. What you load is fired in the next turn, and the others can see it, just as you see theirs. If one ship closes in and the other pulls away, the faster one gets its way.', 'Обидві команди віддають накази одночасно. Те, що ви заряджаєте, вистрілить наступного ходу, і противник це бачить, так само як ви бачите його гармати. Якщо один корабель підходить ближче, а інший відходить, виходить так, як хоче швидший.', 'Both crews give their orders at the same time. What you load is fired in the next turn, and the others can see it, just as you see theirs. If one ship closes in and the other pulls away, the faster one gets its way.'),
  ('Side by side you can storm their ship. The heroes of both ships then fight on the deck, turn by turn as in the ring, and the winners have the ship.', 'Борт до борту можна взяти чужий корабель штурмом. Тоді герої обох кораблів б’ються на палубі, хід за ходом, як на арені, і хто переміг, той узяв корабель.', 'Side by side you can storm their ship. The heroes of both ships then fight on the deck, turn by turn as in the ring, and the winners have the ship.'),
  ('The beaten ship is towed to the nearest port and loses a quarter of its cargo. The winner gets it, or half of it if the ship was sunk. Nobody loses the ship, gear or gold.', 'Переможений корабель буксирують до найближчого порту, і він втрачає чверть вантажу. Її забирає переможець, а якщо корабель потопили, то лише половину її. Корабля, спорядження чи золота ніхто не втрачає.', 'The beaten ship is towed to the nearest port and loses a quarter of its cargo. The winner gets it, or half of it if the ship was sunk. Nobody loses the ship, gear or gold.'),
  ('In home waters robbery is a crime: the captain is Wanted, a bounty goes on their head, and no harbour lets them in. The watch there protects captains far below your level and ships whose crew is asleep.', 'У домашніх водах розбій злочин: капітана розшукують, за його голову призначають нагороду, і жодна гавань його не впускає. Варта захищає там капітанів набагато нижчого рівня і кораблі, де команда спить.', 'In home waters robbery is a crime: the captain is Wanted, a bounty goes on their head, and no harbour lets them in. The watch there protects captains far below your level and ships whose crew is asleep.'),
  ('In the outer ocean and the dark water every ship may be attacked, also one whose crew is asleep. Drop anchor in home waters or in a harbour before you go to bed.', 'У зовнішньому океані й темній воді можна напасти на будь-який корабель, навіть коли його команда спить. Перш ніж іти спати, киньте якір у домашніх водах або в гавані.', 'In the outer ocean and the dark water every ship may be attacked, also one whose crew is asleep. Drop anchor in home waters or in a harbour before you go to bed.'),
  ('A beaten ship is left alone for two hours. Your own guild and party cannot be attacked, and against captains far below your level there is nothing to win.', 'Переможений корабель дві години ніхто не чіпає. На свою гільдію і свій гурт напасти не можна, а капітани набагато нижчого рівня не дають здобичі.', 'A beaten ship is left alone for two hours. Your own guild and party cannot be attacked, and against captains far below your level there is nothing to win.'),
  ('New page in the guide, under World & travel: Robbery at sea.', 'Нова сторінка в довіднику, у розділі «Світ і подорожі»: Розбій на морі.', 'New page in the guide, under World & travel: Robbery at sea.'),
  ('It is in a battle already.', 'Цей корабель уже в битві.', 'It is in a battle already.'),
  ('Nobody is aboard. An empty ship is left alone.', 'На борту нікого. Порожній корабель не чіпають.', 'Nobody is aboard. An empty ship is left alone.'),
  ('The captain is in your guild.', 'Капітан із вашої гільдії.', 'The captain is in your guild.'),
  ('The captain is in your party.', 'Капітан у вашому гурті.', 'The captain is in your party.'),
  ('It was beaten a short while ago and is left alone.', 'Корабель нещодавно перемогли, і його не чіпають.', 'It was beaten a short while ago and is left alone.'),
  ('You have attacked it within the last hour.', 'Ви вже нападали на цей корабель за останню годину.', 'You have attacked it within the last hour.'),
  ('The watch protects captains so far below your level in home waters.', 'У домашніх водах варта захищає капітанів, що настільки нижчі за вас рівнем.', 'The watch protects captains so far below your level in home waters.'),
  ('The crew is asleep, and in home waters the watch protects them.', 'Команда спить, а в домашніх водах її захищає варта.', 'The crew is asleep, and in home waters the watch protects them.'),
  ('Robbery in home waters is a crime: you will be Wanted for 6 hours, a bounty goes on your head, and no harbour will let you in.', 'Розбій у домашніх водах злочин: вас розшукуватимуть 6 годин, за вашу голову призначать нагороду, і жодна гавань вас не впустить.', 'Robbery in home waters is a crime: you will be Wanted for 6 hours, a bounty goes on your head, and no harbour will let you in.'),
  ('{0} is far below you: there is nothing to win, and a bounty goes on your head.', '{0} набагато нижче за вас рівнем: здобичі не буде, а за вашу голову призначать нагороду.', '{0} is far below you: there is nothing to win, and a bounty goes on your head.'),
  ('{0} is much stronger than your ship. If you are beaten, the ship is towed to a port and a part of the cargo is gone.', '{0} набагато сильніший за ваш корабель. Якщо ви програєте, корабель відбуксирують до порту, а частина вантажу зникне.', '{0} is much stronger than your ship. If you are beaten, the ship is towed to a port and a part of the cargo is gone.'),
  ('Attack all the same?', 'Усе одно напасти?', 'Attack all the same?'),
  ('It goes for your hull. Weaving helps, bracing too.', 'Вони цілять у корпус. Помагає петляти, і триматися теж.', 'It goes for your hull. Weaving helps, bracing too.'),
  ('It goes for your sails. A ship with torn sails is slower and can neither flee nor follow.', 'Вони цілять у вітрила. З подертими вітрилами корабель повільніший і не може ні втекти, ні наздогнати.', 'It goes for your sails. A ship with torn sails is slower and can neither flee nor follow.'),
  ('It goes for your crew, but only from near.', 'Вони цілять у команду, але лише зблизька.', 'It goes for your crew, but only from near.'),
  ('Only their boarders can hurt you.', 'Нашкодити вам можуть лише їхні абордажники.', 'Only their boarders can hurt you.'),
  ('Their deck is yours', 'Їхня палуба ваша', 'Their deck is yours'),
  ('Your people take what they find. Fishermen tow the beaten ship away.', 'Ваші люди беруть, що знайдуть. Рибалки буксирують переможений корабель геть.', 'Your people take what they find. Fishermen tow the beaten ship away.'),
  ('Nobody is left over there who wants to go on. Your people take what they find, and fishermen tow the ship away.', 'Там не лишилося нікого, хто хотів би битися далі. Ваші люди беруть, що знайдуть, а рибалки буксирують корабель геть.', 'Nobody is left over there who wants to go on. Your people take what they find, and fishermen tow the ship away.'),
  ('She lies on her side', 'Корабель ліг на бік', 'She lies on her side'),
  ('Half of what falls overboard is yours. Fishermen tow the beaten ship away.', 'Половина того, що падає за борт, ваша. Рибалки буксирують переможений корабель геть.', 'Half of what falls overboard is yours. Fishermen tow the beaten ship away.'),
  ('You have lost each other', 'Ви загубили одне одного', 'You have lost each other'),
  ('It is over, and nobody has won.', 'Усе скінчилося, і ніхто не переміг.', 'It is over, and nobody has won.'),
  ('Fishermen tow what is left of the ship to the nearest port. For two hours nobody may attack her.', 'Рибалки буксирують те, що лишилося від корабля, до найближчого порту. Дві години на нього ніхто не нападе.', 'Fishermen tow what is left of the ship to the nearest port. For two hours nobody may attack her.'),
  ('Their guns do much less to you, and yours do less to them.', 'Їхні гармати шкодять вам набагато менше, а ваші їм теж менше.', 'Their guns do much less to you, and yours do less to them.'),
  ('One step nearer, and side by side you stay with them. If they pull away at the same time, the faster ship gets its way. Only the guns at the bow fire.', 'На крок ближче, а борт до борту ви від них не відстанете. Якщо вони водночас відходять, виходить так, як хоче швидший корабель. Стріляють лише гармати на носі.', 'One step nearer, and side by side you stay with them. If they pull away at the same time, the faster ship gets its way. Only the guns at the bow fire.'),
  ('One step further, and from three steps away you escape. If they come after you, the faster ship gets its way. Only the guns at the stern fire.', 'На крок далі, а з трьох кроків ви втечете. Якщо вони йдуть за вами, виходить так, як хоче швидший корабель. Стріляють лише гармати на кормі.', 'One step further, and from three steps away you escape. If they come after you, the faster ship gets its way. Only the guns at the stern fire.'),
  ('For the hull. What you load now is fired in the next turn, and they can see it.', 'По корпусу. Те, що ви заряджаєте зараз, вистрілить наступного ходу, і вони це бачать.', 'For the hull. What you load now is fired in the next turn, and they can see it.'),
  ('For the sails. A ship with torn sails is slower and can neither flee nor follow.', 'По вітрилах. З подертими вітрилами корабель повільніший і не може ні втекти, ні наздогнати.', 'For the sails. A ship with torn sails is slower and can neither flee nor follow.'),
  ('For the crew, from one step away or nearer. A ship without a crew strikes its flag, and you take as much as from a stormed one.', 'По команді, за крок або ближче. Корабель без команди спускає прапор, і ви берете стільки ж, як після штурму.', 'For the crew, from one step away or nearer. A ship without a crew strikes its flag, and you take as much as from a stormed one.'),
  ('A few of their sailors, from one step away or nearer.', 'Кілька їхніх матросів, за крок або ближче.', 'A few of their sailors, from one step away or nearer.'),
  ('Stops everybody who swings over, most of the hooks that fly, and cuts the ropes that hold you.', 'Зупиняє всіх, хто перестрибує до вас, більшість гаків на льоту й перерізає канати, що вас тримають.', 'Stops everybody who swings over, most of the hooks that fly, and cuts the ropes that hold you.'),
  ('Ties the ships together, from one step away or nearer. Nobody leaves until somebody cuts the ropes.', 'Зв’язує кораблі докупи, за крок або ближче. Ніхто не втече, доки хтось не переріже канати.', 'Ties the ships together, from one step away or nearer. Nobody leaves until somebody cuts the ropes.'),
  ('Side by side only. The heroes of both ships fight on the deck, turn by turn. Win, and the ship is beaten. If nobody over there is awake, the crews settle it among themselves.', 'Лише борт до борту. Герої обох кораблів б’ються на палубі, хід за ходом. Переможете, і корабель здолано. Якщо там ніхто не в грі, команди вирішують це між собою.', 'Side by side only. The heroes of both ships fight on the deck, turn by turn. Win, and the ship is beaten. If nobody over there is awake, the crews settle it among themselves.'),
  ('Tied together', 'Зв’язані канатами', 'Tied together'),
  ('They have round shot in their guns.', 'У їхніх гарматах ядра.', 'They have round shot in their guns.'),
  ('They have chain shot in their guns.', 'У їхніх гарматах ланцюги.', 'They have chain shot in their guns.'),
  ('They have grapeshot in their guns.', 'У їхніх гарматах картеч.', 'They have grapeshot in their guns.'),
  ('They have no guns.', 'У них немає гармат.', 'They have no guns.'),
  ('{0} goes after {1}, the ship of {2}, at {3}.', '{0} женеться за кораблем {1} (капітан {2}), місце: {3}.', '{0} goes after {1}, the ship of {2}, at {3}.'),
  ('{0} is beaten ({1} turns). {2} pieces of her cargo are in your hold now.', '{0} переможено (ходів: {1}). У вашому трюмі тепер ще {2} од. його вантажу.', '{0} is beaten ({1} turns). {2} pieces of her cargo are in your hold now.'),
  ('{0} is beaten ({1} turns). There was nothing to win.', '{0} переможено (ходів: {1}). Здобичі не було.', '{0} is beaten ({1} turns). There was nothing to win.'),
  ('{0} is beaten by a far stronger captain. Fishermen tow her to {1}, and nothing of the cargo is missing.', '{0}: корабель здолав набагато сильніший капітан. Рибалки буксирують його сюди: {1}, і весь вантаж на місці.', '{0} is beaten by a far stronger captain. Fishermen tow her to {1}, and nothing of the cargo is missing.'),
  ('{0} is far below you. There is nothing to win here, and a bounty of {1} gold is on your head.', '{0} набагато нижче за вас рівнем. Здобичі тут немає, а за вашу голову призначено нагороду {1} золота.', '{0} is far below you. There is nothing to win here, and a bounty of {1} gold is on your head.'),
  ('{0} is Wanted for robbery at sea, at {1}. Bounty: {2} gold.', '{0} у розшуку за розбій на морі, місце: {1}. Нагорода: {2} золота.', '{0} is Wanted for robbery at sea, at {1}. Bounty: {2} gold.'),
  ('Robbers! {0}, the ship of {1}, comes straight at {2} at {3}.', 'Розбійники! {0}, корабель капітана {1}, пливе просто на вас. Ваш корабель: {2}, місце: {3}.', 'Robbers! {0}, the ship of {1}, comes straight at {2} at {3}.'),
  ('Robbery in home waters is a crime: you are Wanted, a bounty of {0} gold is on your head, and no city will let you in.', 'Розбій у домашніх водах злочин: вас розшукують, за вашу голову призначено нагороду {0} золота, і жодне місто вас не впустить.', 'Robbery in home waters is a crime: you are Wanted, a bounty of {0} gold is on your head, and no city will let you in.'),
  ('The bounty of {0} gold on {1} is yours.', 'Нагорода {0} золота за голову героя {1} ваша.', 'The bounty of {0} gold on {1} is yours.'),
  ('The crews of {0} and {1} meet on the deck.', 'Команди кораблів {0} і {1} зійшлися на палубі.', 'The crews of {0} and {1} meet on the deck.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.37.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (30)
with t(k, uk, src) as (values
  ('e_rob_again', 'Ви вже нападали на цей корабель за останню годину', 'You have attacked that ship within the last hour'),
  ('e_rob_asleep', 'У домашніх водах варта захищає кораблі, де команда спить', 'In home waters the watch protects ships whose crew is asleep'),
  ('e_rob_calm', 'Цей корабель нещодавно перемогли, і його не чіпають', 'That ship was beaten a short while ago and is left alone'),
  ('e_rob_empty', 'На борту нікого, а порожній корабель не чіпають', 'There is nobody aboard, and an empty ship is left alone'),
  ('e_rob_gone', 'Цього корабля тут уже немає', 'That ship is not here any more'),
  ('e_rob_guild', 'На свою гільдію не нападають', 'You do not attack your own guild'),
  ('e_rob_hull', 'Корпус не витримає бою', 'The hull will not stand a fight'),
  ('e_rob_low', 'У домашніх водах варта захищає капітанів, що настільки нижчі за вас рівнем', 'In home waters the watch protects captains so far below your level'),
  ('e_rob_party', 'На свій гурт не нападають', 'You do not attack your own party'),
  ('l_sea_d_apart', 'Ви й {0} губите одне одного з очей.', 'You and {0} lose sight of each other.'),
  ('l_sea_d_away', 'Вони відходять далі.', 'They pull away.'),
  ('l_sea_d_cling', 'Вони хочуть піти, а ви не відстаєте.', 'They try to leave, and you stay beside them.'),
  ('l_sea_d_close', 'Вони підходять ближче.', 'They close in.'),
  ('l_sea_d_clung', 'Ви хочете піти, а вони не відстають.', 'You try to leave, and they stay beside you.'),
  ('l_sea_d_cut', 'Летять гаки, і ваші абордажники перерізають усі канати.', 'Hooks fly, and your boarders cut every rope.'),
  ('l_sea_d_even', 'Один відходить, інший іде слідом, і ніхто нікого не наздоганяє.', 'One of you pulls away and the other follows, and nobody gains on anybody.'),
  ('l_sea_d_free', 'Ваші абордажники перерізають канати: корабель вільний.', 'Your boarders cut the ropes: the ship is free.'),
  ('l_sea_d_freed', 'Вони перерізають канати: їхній корабель вільний.', 'They cut the ropes: their ship is free.'),
  ('l_sea_d_hook_cut', 'Ваші гаки летять, і їхні абордажники перерізають усі канати.', 'Your hooks fly, and their boarders cut every rope.'),
  ('l_sea_d_hooked', 'Гаки вгризаються у ваш борт: вони тримають корабель.', 'Hooks bite into your rail: they hold the ship.'),
  ('l_sea_d_rags', 'Їхні вітрила подерті. Корабель не слухається їхнього стерна.', 'Their sails are in rags. The ship does not answer their helm.'),
  ('l_sea_d_side', 'Вони стають до вас бортом.', 'They turn the side to you.'),
  ('l_sea_d_slip', 'Вони вислизають, перш ніж ваші абордажники встигають стрибнути.', 'They slip away before your boarders can jump.'),
  ('l_sea_d_struck', '{0} спускає прапор. Що зможете забрати, те ваше.', '{0} strikes her flag. What you can carry is yours.'),
  ('l_sea_d_sunk', '{0} лягає на бік. Частина того, що падає за борт, ваша.', '{0} lies on her side. Part of what falls overboard is yours.'),
  ('l_sea_d_taken', 'Ваші люди тримають палубу корабля {0}. Що зможете забрати, те ваше.', 'Your people hold the deck of {0}. What you can carry is yours.'),
  ('l_sea_d_threw', 'Ви скидаєте їх назад за борт. Канати перерізано, і кораблі розходяться.', 'You throw them back over the rail. The ropes are cut, and the ships drift apart.'),
  ('l_sea_d_wall', 'На вас там чекали: ви втрачаєте матросів, {0}.', 'They were waiting for you: {0} of your people do not come back over the rail.'),
  ('l_sea_d_weave', 'Вони петляють між хвилями.', 'They weave through the waves.'),
  ('l_sea_tied', 'Ви тягнете, але канати тримають.', 'You pull, but the ropes hold.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.37.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
