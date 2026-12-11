-- v0.16.8: the battle for the land is a LIVE, hand-played fight (Arsen's ask, 2026-12-11). Safe to run twice.
-- All numbers are guesses to tune.
--
-- Until now the battle after the walls fell was worked out at once by the server. Now, when the
-- muster ends, every hero of both guilds standing in the land enters one live turn-based fight
-- built on the PvP ring (v0.15.0):
--   * the besiegers are side A, the defenders side B, and every building of the land with soldiers
--     joins side B as a GARRISON COMPANY: one fighter with the HP of all its soldiers, played by
--     the server, striking with as many soldiers as can reach (frontage);
--   * every hero acts on their own turn: attack the foe they pick, skills, belt items, defend, wait;
--   * turns are 60 seconds (the ring has 30);
--   * a hero who is offline when the battle starts, or misses three turns in a row, fights on
--     instinct (played by the server) until they press "Take command" again;
--   * 30 rounds, then the side in better shape takes it; a draw means the defenders hold;
--   * surviving soldiers stay in their buildings if the defenders hold; if the besiegers win the
--     land changes hands and the old garrisons scatter, as before.
-- Heroes on Auto-Battle, Group Auto-Battle or gathering in the land are called to the battle
-- (those runs stop). Heroes travelling, crafting, in a monster fight or in the ring are left out.

alter table public.pvp_fights add column if not exists siege_id bigint;
create index if not exists pvp_fights_siege on public.pvp_fights (siege_id) where siege_id is not null;

create or replace function public.siege_turn_secs() returns int language sql immutable as $$ select 60 $$;
-- A hero not seen for this long when the battle starts fights on instinct.
create or replace function public.siege_away_after() returns interval language sql immutable as $$ select interval '3 minutes' $$;

-- ---------------------------------------------------------------------------------------------
-- 1. Starting the battle (replaces the instant simulation of v0.16.6)
-- ---------------------------------------------------------------------------------------------
create or replace function public.siege_company_fighter(co jsonb, sold_hp numeric, sold_atk numeric, lvl int) returns jsonb
language sql immutable as $$
  select jsonb_build_object(
    'id', 'stl:' || (co ->> 'id'), 'name', 'Garrison of ' || (co ->> 'name'), 'side', 'b', 'class', null, 'level', lvl,
    'ai', true, 'company', (co ->> 'id')::bigint, 'icon', co ->> 'icon', 'men', (co ->> 'soldiers')::int,
    'shp', round(sold_hp), 'sa', round(sold_atk, 2),
    'hp', round((co ->> 'soldiers')::int * sold_hp), 'max', round((co ->> 'soldiers')::int * sold_hp),
    'mana', 0, 'mmax', 0, 'shield', 0, 'atk', round(sold_atk, 2), 'def', 0, 'magic', 0,
    'crit', 0.05, 'critd', 0, 'dodge', 0, 'block', 0, 'speed', 1, 'dbl', 0, 'steal', 0, 'first', 0,
    'thorns', 0, 'crown', false, 'weaken', 0, 'res', '{}'::jsonb, 'acc', 0, 'pen', 0, 'spen', 0, 'pierce', 0,
    'tenacity', 0.3) || jsonb_build_object('regen', 0, 'mregen', 0, 'healpow', 0, 'reach', 1, 'atype', 'physical', 'grip', null,
    'unarmed', false, 'noatk', false, 'stunc', 0, 'far', 0, 'near', 0, 'parting', 0, 'move', 1,
    'uses', 0, 'used', '{}'::jsonb, 'meter', 0, 'swings', 0, 'guard', false, 'stun', 0, 'steady', 0, 'weak', null,
    'dots', '[]'::jsonb, 'buffs', '[]'::jsonb, 'cds', '{}'::jsonb, 'fb', 0, 'charged', false, 'hits', 0, 'afk', 0,
    'out', null, 'dealt', 0, 'taken', 0, 'pets', '[]'::jsonb)
$$;

-- Who of a guild is called to the field: in the land, standing, and not tied up elsewhere.
create or replace function public.siege_callable(p_region text, p_guild uuid) returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(h order by c.level desc, c.name), '{}')
    from public.siege_heroes(p_region, p_guild) h join public.characters c on c.id = h
   where coalesce(c.action, '') not in ('fight', 'pvp', 'travel', 'craft', 'walk')
     and not exists (select 1 from public.battles b where b.character_id = c.id and b.ended_at is null)
$$;

create or replace function public.siege_battle(p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.sieges; land text; g public.monsters; castle numeric; tower numeric; sold_hp numeric; sold_atk numeric;
  a uuid[]; b uuid[] := '{}'; u uuid; f jsonb := '[]'::jsonb; co jsonb; comps jsonb := '[]'::jsonb; ord jsonb;
  p public.pvp_fights; sold_n int := 0; fx jsonb; rid bigint;
begin
  select * into s from public.sieges where id = p_id for update;
  if s.id is null or s.status <> 'pending' or s.breached_at is null or s.battle is not null then return null; end if;
  select name into land from public.regions where id = s.region;
  a := public.siege_callable(s.region, s.attacker);
  if s.defender_kind = 'guild' and s.defender_ref is not null then
    b := public.siege_callable(s.region, s.defender_ref::uuid);
    comps := public.siege_companies(s.region);
  end if;
  select coalesce(sum((x ->> 'soldiers')::int), 0) into sold_n from jsonb_array_elements(comps) x;

  if cardinality(a) = 0 then
    update public.sieges set battle = jsonb_build_object('live', true, 'winner', 'd', 'units', '[]'::jsonb, 'rounds', '[]'::jsonb,
           'how', 'The walls fell, but no besieger stood on the field when the battle was called.', 'soldiers', sold_n, 'fought_at', now())
     where id = s.id;
    perform public.siege_lost(s.id, 'The walls fell, but no besieger stood on the field when the battle was called.');
    return null;
  elsif cardinality(b) = 0 and sold_n = 0 then
    update public.sieges set battle = jsonb_build_object('live', true, 'winner', 'a', 'units', '[]'::jsonb, 'rounds', '[]'::jsonb,
           'how', 'Nobody was left to defend the land.', 'soldiers', 0, 'fought_at', now())
     where id = s.id;
    perform public.siege_won(s.id, 'Nobody was left to defend the land.');
    return null;
  end if;

  select * into g from public.monsters where id = 'guard_' || s.region;
  castle := public.land_castle_mult(s.region);
  tower := public.land_tower_mult(s.region);
  sold_hp := greatest(20, coalesce(g.hp, 400) * public.siege_soldier_hp() * castle);
  sold_atk := greatest(2, coalesce(g.atk, 20) * public.siege_soldier_atk() * tower);

  -- Called away from Auto-Battle, Group Auto-Battle and gathering.
  foreach u in array a || b loop
    select group_auto into rid from public.characters where id = u;
    if rid is not null then
      perform public.party_auto_release(u, rid, 'called to the battle for the land');
      if (select count(*) from public.characters where group_auto = rid) < 2 then
        perform public.party_auto_end(rid, 'alone');
      end if;
    end if;
    update public.characters set auto_monster = null, gather_auto = false, gather_left = 0 where id = u;
  end loop;

  foreach u in array a loop
    fx := public.pvp_fighter_live(u, 'a');
    if (select seen_at from public.characters where id = u) < now() - public.siege_away_after() then
      fx := fx || jsonb_build_object('ai', true, 'away', true);
    end if;
    f := f || jsonb_build_array(fx);
  end loop;
  foreach u in array b loop
    fx := public.pvp_fighter_live(u, 'b');
    if (select seen_at from public.characters where id = u) < now() - public.siege_away_after() then
      fx := fx || jsonb_build_object('ai', true, 'away', true);
    end if;
    f := f || jsonb_build_array(fx);
  end loop;
  for co in select * from jsonb_array_elements(comps) loop
    f := f || jsonb_build_array(public.siege_company_fighter(co, sold_hp, sold_atk, coalesce(g.level, 1)));
  end loop;
  -- The quicker move first, every round.
  select jsonb_agg(e.ord - 1 order by public.pvp_fn(e.f, 'speed') desc, random()) into ord
    from jsonb_array_elements(f) with ordinality e(f, ord);

  update public.pvp_fights set status = 'cancelled', ended_at = now()
   where status = 'pending' and (challenger = any(a || b) or target = any(a || b));
  update public.characters set action = 'pvp', action_zone = location, action_ends_at = null, action_started_at = now()
   where id = any(a || b);

  insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, siege_id, state, log)
  values (s.region, a[1], coalesce(b[1], a[1]), a, b, 'siege', 0, 'active', true, now(), s.id,
          jsonb_build_object('f', f, 'order', ord, 'pos', 0, 'round', 1, 'dist', 0, 'actor', null), '[]'::jsonb)
  returning * into p;
  p := public.pvp_say(p, 'info', format('The battle for %s begins: %s against %s%s.', land,
         public.pvp_names(a), coalesce(nullif(public.pvp_names(b), ''), 'nobody'),
         case when sold_n > 0 then format(' and %s soldiers of the regional garrison', sold_n) else '' end));
  p := public.pvp_say(p, 'info', format('%s moves first.', f -> (ord ->> 0)::int ->> 'name'));
  p := public.pvp_begin(p, now());
  perform public.pvp_save(p);

  update public.sieges set battle = jsonb_build_object('live', true, 'pvp_id', p.id, 'started_at', now(), 'soldiers', sold_n)
   where id = s.id and battle is null;
  perform public.system_chat(format('The battle for %s has begun!', land));
  insert into public.adventure_log (character_id, kind, body)
    select x, 'info', format('The battle for %s begins. You are on the field: it is your turn when your name glows.', land)
      from unnest(a || b) x;
  return jsonb_build_object('pvp_id', p.id);
end $$;

-- ---------------------------------------------------------------------------------------------
-- 2. Fighters played by the server: garrison companies and heroes on instinct
-- ---------------------------------------------------------------------------------------------
create or replace function public.siege_ai_turn(p public.pvp_fights, i int) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; side text := f ->> 'side'; alive int; foes int; comps int; men int;
  ti int; sid text; sk record;
begin
  if coalesce((f ->> 'company')::bigint, 0) > 0 then
    -- As many soldiers strike as can reach: frontage per standing foe, shared by the companies.
    alive := ceil(public.pvp_fn(f, 'hp') / greatest(1, public.pvp_fn(f, 'shp')))::int;
    select count(*) filter (where x ->> 'side' <> side), count(*) filter (where x ->> 'side' = side and (x ->> 'company') is not null)
      into foes, comps
      from jsonb_array_elements(p.state -> 'f') x where x ->> 'out' is null;
    men := greatest(1, least(alive, ceil(public.siege_frontage() * foes::numeric / greatest(1, comps))::int));
    p := public.pvp_put(p, i, jsonb_build_object('atk', round(public.pvp_fn(f, 'sa') * men, 2)));
  end if;
  for n in 1 .. 4 loop
    f := p.state -> 'f' -> i;
    exit when p.status <> 'active' or public.pvp_fn(f, 'swings') <= 0 or f ->> 'out' is not null;
    -- The weakest foe standing (by share of HP), heroes before companies.
    select (e.ord - 1)::int into ti from jsonb_array_elements(p.state -> 'f') with ordinality e(x, ord)
     where e.x ->> 'side' <> side and e.x ->> 'out' is null
     order by (e.x ->> 'company') is not null, public.pvp_fn(e.x, 'hp') / greatest(1, public.pvp_fn(e.x, 'max')), e.ord limit 1;
    exit when ti is null;
    sid := null;
    if (f ->> 'company') is null then
      -- A hero on instinct: heals when low, otherwise the hardest-hitting skill that is ready.
      select s.id, s.mult into sk from public.pvp_skills((f ->> 'id')::uuid) s
       where coalesce((f -> 'cds' ->> s.id)::int, 0) = 0 and s.mana <= public.pvp_fn(f, 'mana')
         and ((s.heal_pct > 0 and public.pvp_fn(f, 'hp') < public.pvp_fn(f, 'max') * 0.4) or s.mult > 0)
       order by (s.heal_pct > 0 and public.pvp_fn(f, 'hp') < public.pvp_fn(f, 'max') * 0.4) desc, s.mult * s.hits desc limit 1;
      sid := sk.id;
    end if;
    begin
      p := public.pvp_do(p, i, case when sid is not null then 'skill:' || sid else 'attack' end, ti);
    exception when others then
      p := public.pvp_do(p, i, 'attack', ti);
    end;
    if sid is not null then
      p := public.pvp_put(p, i, jsonb_build_object('swings', 0));
    end if;
  end loop;
  return p;
end $$;

-- ---------------------------------------------------------------------------------------------
-- 3. The ring engine learns about sieges
-- ---------------------------------------------------------------------------------------------
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn); n int;
begin
  if position(b in src) > 0 then return; end if;          -- already patched
  n := (length(src) - length(replace(src, a, ''))) / length(a);
  if n <> 1 then raise exception 'patch: % contains the anchor % times: %', fn, n, a; end if;
  execute replace(src, a, b);
end $$;

-- Turns: server-played fighters act at once; heroes get 60 s in a siege.
select pg_temp.patch('public.pvp_begin(public.pvp_fights, timestamptz)'::regprocedure,
'  for guard_i in 1 .. 4 * n + 4 loop',
'  for guard_i in 1 .. case when p.siege_id is null then 4 * n + 4 else n * (public.pvp_live_rounds() + 2) + 4 end loop   /* v0168 */');
select pg_temp.patch('public.pvp_begin(public.pvp_fights, timestamptz)'::regprocedure,
'    p.state := p.state || jsonb_build_object(''actor'', i);
    p.turn_ends_at := greatest(p_at, now() - interval ''1 hour'') + make_interval(secs => public.pvp_turn_secs());',
'    p.state := p.state || jsonb_build_object(''actor'', i);
    if coalesce((p.state -> ''f'' -> i ->> ''ai'')::boolean, false) then   /* v0168: played by the server */
      p := public.siege_ai_turn(p, i);
      if p.status <> ''active'' then return p; end if;
      p := public.pvp_turn_over(p, i);
      p := public.pvp_check_end(p);
      if p.status <> ''active'' then return p; end if;
      p.state := p.state || jsonb_build_object(''pos'', pos + 1);
      continue;
    end if;
    p.turn_ends_at := greatest(p_at, now() - interval ''1 hour'')
      + make_interval(secs => case when p.siege_id is not null then public.siege_turn_secs() else public.pvp_turn_secs() end);');

-- A siege is never a duel (no distance), even one hero against one.
create or replace function public.pvp_is_duel(p public.pvp_fights) returns boolean language sql immutable as $$
  select jsonb_array_length(p.state -> 'f') = 2 and p.siege_id is null
$$;

-- Three missed turns: in a siege you fight on instinct instead of yielding.
select pg_temp.patch('public.pvp_timeout(public.pvp_fights)'::regprocedure,
'  if afk >= 3 then',
'  if afk >= 3 and p.siege_id is not null then   /* v0168 */
    p := public.pvp_put(p, i, jsonb_build_object(''ai'', true, ''away'', true));
    p := public.pvp_say(p, ''info'', format(''%s has not answered for three turns and fights on instinct until they take command again.'', f ->> ''name''));
    p := public.siege_ai_turn(p, i);
  elsif afk >= 3 then');

-- "Take command" / "Fight on instinct" in a siege.
select pg_temp.patch('public.pvp_act(bigint, text, integer)'::regprocedure,
'  if p_action = ''yield'' and (p.state ->> ''actor'')::int <> i then',
'  if p_action in (''control'', ''instinct'') then   /* v0168 */
    if p.siege_id is null then raise exception ''Only in the battle for a land''; end if;
    p := public.pvp_put(p, i, jsonb_build_object(''ai'', p_action = ''instinct'', ''away'', false, ''afk'', 0));
    p := public.pvp_say(p, ''info'', format(case when p_action = ''control'' then ''%s takes command again.'' else ''%s leaves it to instinct.'' end, c.name));
    if p_action = ''instinct'' and (p.state ->> ''actor'')::int = i then
      p := public.siege_ai_turn(p, i);
      if p.status = ''active'' then p := public.pvp_pass(p, now()); end if;
    end if;
    perform public.pvp_save(p);
    return public.pvp_live_json(p, c.id);
  end if;
  if p_action = ''yield'' and (p.state ->> ''actor'')::int <> i then');

-- No duel rating, no ring chat line, and the siege is settled when the fight ends.
select pg_temp.patch('public.pvp_finish(public.pvp_fights, text)'::regprocedure,
'  if cardinality(a) = 1 and cardinality(b) = 1 then',
'  if cardinality(a) = 1 and cardinality(b) = 1 and p.siege_id is null then   /* v0168 */');
select pg_temp.patch('public.pvp_finish(public.pvp_fights, text)'::regprocedure,
'  if win <> ''draw'' and (p.kind <> ''1v1'' or p.stake >= 1000) then',
'  if p.siege_id is not null then   /* v0168 */
    p := public.siege_field_end(p, win);
  elsif win <> ''draw'' and (p.kind <> ''1v1'' or p.stake >= 1000) then');

-- Anyone standing in the land may watch the battle.
select pg_temp.patch('public.pvp_state(bigint)'::regprocedure,
'  if not (c.id = any(p.side_a || p.side_b)) and p.location is distinct from c.location then',
'  if not (c.id = any(p.side_a || p.side_b)) and p.location is distinct from c.location
     and not (p.siege_id is not null and exists (select 1 from public.zones z where z.id = c.location and z.region = p.location)) then   /* v0168 */');

-- The fight as the client sees it: who is played by the server, companies, the siege.
select pg_temp.patch('public.pvp_live_json(public.pvp_fights, uuid)'::regprocedure,
'''dealt'', e.f -> ''dealt'', ''grip'', e.f -> ''grip'')',
'''dealt'', e.f -> ''dealt'', ''grip'', e.f -> ''grip'',
        ''ai'', coalesce(e.f -> ''ai'', ''false''::jsonb), ''away'', coalesce(e.f -> ''away'', ''false''::jsonb), ''company'', e.f -> ''company'',
        ''icon'', e.f -> ''icon'', ''men'', e.f -> ''men'', ''shp'', e.f -> ''shp'')   /* v0168 */');
select pg_temp.patch('public.pvp_live_json(public.pvp_fights, uuid)'::regprocedure,
'''turn_secs'', public.pvp_turn_secs(),',
'''turn_secs'', case when p.siege_id is not null then public.siege_turn_secs() else public.pvp_turn_secs() end,   /* v0168 */
    ''siege'', case when p.siege_id is null then null else (select jsonb_build_object(''id'', s.id, ''region'', s.region,
        ''land'', (select r.name from public.regions r where r.id = s.region),
        ''attacker'', s.attacker_name, ''attacker_tag'', s.attacker_tag, ''defender'', s.defender_name) from public.sieges s where s.id = p.siege_id) end,');

-- ---------------------------------------------------------------------------------------------
-- 4. The end of the battle
-- ---------------------------------------------------------------------------------------------
create or replace function public.siege_field_end(p public.pvp_fights, win text) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare s public.sieges; land text; fx jsonb; units jsonb := '[]'::jsonb; left_n int; sold_n int := 0; sold_left int := 0;
  how text; lines jsonb;
begin
  select * into s from public.sieges where id = p.siege_id for update;
  if s.id is null or s.status <> 'pending' then return p; end if;
  select name into land from public.regions where id = s.region;
  for fx in select * from jsonb_array_elements(p.state -> 'f') loop
    if (fx ->> 'company') is not null then
      left_n := case when fx ->> 'out' is not null then 0 else ceil(public.pvp_fn(fx, 'hp') / greatest(1, public.pvp_fn(fx, 'shp')))::int end;
      left_n := least(left_n, public.pvp_fn(fx, 'men')::int);
      sold_n := sold_n + public.pvp_fn(fx, 'men')::int; sold_left := sold_left + left_n;
      update public.settlements set soldiers = left_n where id = (fx ->> 'company')::bigint;
    else
      left_n := case when fx ->> 'out' is null then 1 else 0 end;
    end if;
    units := units || jsonb_build_array(jsonb_build_object(
      'name', fx ->> 'name', 'side', case when fx ->> 'side' = 'a' then 'a' else 'd' end,
      'kind', case when (fx ->> 'company') is not null then 'company' else 'hero' end, 'level', public.pvp_fn(fx, 'level')::int,
      'men', coalesce((fx ->> 'men')::int, 1), 'left', left_n, 'max', public.pvp_fn(fx, 'max'), 'hp', public.pvp_fn(fx, 'hp'),
      'dealt', public.pvp_fn(fx, 'dealt'), 'fell', case when fx ->> 'out' is not null then 1 else 0 end,
      'out', fx ->> 'out', 'ai', coalesce((fx ->> 'ai')::boolean, false)));
  end loop;
  how := case win
    when 'a' then format('The besiegers swept the field after %s rounds.', least((p.state ->> 'round')::int, public.pvp_live_rounds()))
    when 'b' then format('The defenders held the field after %s rounds%s.', least((p.state ->> 'round')::int, public.pvp_live_rounds()),
                         case when sold_n > 0 then format(' (%s of %s soldiers left standing)', sold_left, sold_n) else '' end)
    else 'Neither side broke. The defenders hold the land.' end;
  select coalesce(jsonb_agg(e -> 'x' order by o), '[]'::jsonb) into lines
    from jsonb_array_elements(p.log) with ordinality l(e, o) where o > jsonb_array_length(p.log) - 200;
  update public.sieges set battle = jsonb_build_object('live', true, 'pvp_id', p.id, 'winner', case when win = 'a' then 'a' else 'd' end,
         'how', how, 'units', units, 'rounds', '[]'::jsonb, 'log', lines, 'soldiers', sold_n,
         'a_max', 0, 'd_max', 0, 'fought_at', now(), 'round', least((p.state ->> 'round')::int, public.pvp_live_rounds()))
   where id = s.id;
  if win = 'a' then
    perform public.siege_won(s.id, how);
  else
    perform public.siege_lost(s.id, how);
  end if;
  return p;
end $$;

-- ---------------------------------------------------------------------------------------------
-- 5. Rights
-- ---------------------------------------------------------------------------------------------
revoke all on function public.siege_company_fighter(jsonb, numeric, numeric, int) from public, anon, authenticated;
revoke all on function public.siege_callable(text, uuid) from public, anon, authenticated;
revoke all on function public.siege_battle(bigint) from public, anon, authenticated;
revoke all on function public.siege_ai_turn(public.pvp_fights, int) from public, anon, authenticated;
revoke all on function public.siege_field_end(public.pvp_fights, text) from public, anon, authenticated;

insert into public.migration_flags (id) values ('v0168_siege_live') on conflict do nothing;
