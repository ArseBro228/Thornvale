-- ---------------------------------------------------------------------------------------------------------------
-- 1. Giants: monsters that are fought by a party. Rules in docs/DEVELOPMENT.md "Giants".
-- ---------------------------------------------------------------------------------------------------------------
insert into public.combat_tune (key, val, note) values
  ('giant_min', 3, 'a giant is counted for at least this many heroes'),
  ('giant_free', 0.03, 'part of its health the others must take in one turn to tear a hero loose'),
  ('giant_crush', 0.12, 'part of the hero''s health a turn in its grip costs'),
  ('giant_blow', 2.2, 'the great blow, in parts of a hero''s health, before it is shared'),
  ('giant_sweep', 0.5, 'the sweep, in parts of a hero''s health, for everybody'),
  ('giant_up', 0.15, 'health it gets up with when only one hero struck it down'),
  ('giant_pay', 2.5, 'coins and spoils, beside a usual monster of its level')
on conflict (key) do nothing;

-- What a giant can do besides striking: 'grip', 'blow', 'sweep'. Any monster with one of them is a giant.
alter table public.monsters add column if not exists tricks text[] not null default '{}';
do $$ begin
  alter table public.monsters add constraint monsters_tricks_check check (tricks <@ array['grip', 'blow', 'sweep']);
exception when duplicate_object then null; end $$;

create or replace function public.is_giant(p_monster text) returns boolean language plpgsql stable security definer set search_path to 'public' as $$
begin
  return coalesce((select cardinality(m.tricks) > 0 from public.monsters m where m.id = p_monster), false);
end $$;

-- Health and strikes of a monster that meets n heroes at once.
create or replace function public.group_hp(m public.monsters, n int) returns int language plpgsql stable set search_path to 'public' as $$
begin
  return least(2000000000, round(m.hp * (1 + 0.75 * (case when cardinality(m.tricks) > 0 then greatest(n, public.ct('giant_min')::int) else n end - 1))))::int;
end $$;
create or replace function public.group_strikes(m public.monsters, n int) returns int language sql immutable set search_path to 'public' as $$
  select case when n >= 3 or cardinality(m.tricks) > 0 then 2 else 1 end
$$;

-- gi, the part of m_state that only giants have. tr: its tricks · t, h: the turn and what each hero has done to it in that turn · hold, hu: the hero in its grip and the last turn of it ·
-- lh: whom it held last · blow, bt: over whom it stands and the turn the blow falls · sw: the turn it sweeps · up: it has got up already.
select pg_temp.patch('public.m_state_new(public.monsters)', $a$'p2', m.phase2)) end$a$, $b$'p2', m.phase2, 'gi', case when cardinality(m.tricks) > 0 then jsonb_build_object('tr', to_jsonb(m.tricks)) end)) end$b$);

create or replace function public.gi_set(ms jsonb, x jsonb) returns jsonb language sql immutable set search_path to 'public' as $$
  select ms || jsonb_build_object('gi', jsonb_strip_nulls(coalesce(ms -> 'gi', '{}'::jsonb) || x))
$$;
-- A hero (or what fights for them) has hurt it.
create or replace function public.gi_hit(ms jsonb, cid uuid, p_turn int, d numeric) returns jsonb language sql immutable set search_path to 'public' as $$
  select case when d <= 0 or not ms ? 'gi' then ms else
    public.gi_set(ms, jsonb_build_object('t', p_turn, 'h', case when (ms -> 'gi' ->> 't')::int = p_turn then coalesce(ms -> 'gi' -> 'h', '{}'::jsonb) else '{}'::jsonb end
      || jsonb_build_object(cid::text, coalesce(case when (ms -> 'gi' ->> 't')::int = p_turn then (ms -> 'gi' -> 'h' ->> cid::text)::numeric end, 0) + d))) end
$$;
-- How many heroes besides this one have struck it this turn, and what they did.
create or replace function public.gi_others(ms jsonb, cid uuid, p_turn int, out n int, out d numeric) language sql immutable set search_path to 'public' as $$
  select count(*)::int, coalesce(sum(value::numeric), 0) from jsonb_each_text(case when (ms -> 'gi' ->> 't')::int = p_turn then coalesce(ms -> 'gi' -> 'h', '{}'::jsonb) else '{}'::jsonb end) where key is distinct from cid::text
$$;
-- Struck down by one hero alone, it gets up, once. (Its second strength, if it has one, comes first.)
create or replace function public.gi_rises(ms jsonb, cid uuid, p_turn int) returns boolean language sql immutable set search_path to 'public' as $$
  select ms ? 'gi' and not coalesce((ms -> 'gi' ->> 'up')::boolean, false)
     and not (coalesce((ms ->> 'phase')::int, 1) = 1 and coalesce(jsonb_typeof(ms -> 'p2'), 'null') = 'object')
     and (select n from public.gi_others(ms, cid, p_turn)) < case when cid is null then 2 else 1 end
$$;

-- What a trick does to a hero: a part of their health. Half of the armour counts, no shield in the hand stops it, bracing halves it.
create or replace function public.giant_hurt(b public.battles, p_part numeric) returns public.battles language plpgsql security definer set search_path to 'public' as $$
begin
  b.h_state := coalesce(b.h_state, '{}'::jsonb) || '{"pierce": true}';
  b := public.battle_hurt(b, b.hero_max_hp * p_part, 'physical', true);
  b.h_state := b.h_state - 'pierce';
  if b.h_state ? 'sf' then b := public.soul_fell(b); end if;
  if b.hero_hp <= 0 and b.status = 'active' then
    b.status := 'lost';
    b.log := b.log || public.log_ev(b.turn, 'info', 'l_fall', '[]'::jsonb, 'You fall.');
  end if;
  return b;
end $$;

-- The hero is out of its grip: they can act again, in this very turn if they have not used it.
create or replace function public.giant_let_go(g public.party_fights) returns public.party_fights language plpgsql security definer set search_path to 'public' as $$
declare cid uuid := (g.m_state -> 'gi' ->> 'hold')::uuid;
begin
  if cid is null then return g; end if;
  update public.battles set h_state = h_state - 'grip' - 'daze' where group_id = g.id and character_id = cid and h_state ? 'grip';
  g.m_state := public.gi_set(g.m_state, jsonb_build_object('hold', null, 'hu', null, 'lh', cid));
  return g;
end $$;

-- After every blow: have the others hurt it enough to tear the hero loose?
create or replace function public.giant_free(g public.party_fights) returns public.party_fights language plpgsql security definer set search_path to 'public' as $$
declare cid uuid := (g.m_state -> 'gi' ->> 'hold')::uuid; x record; nm text;
begin
  if cid is null or g.status <> 'active' then return g; end if;
  select * into x from public.gi_others(g.m_state, cid, g.turn);
  if x.d < g.monster_max_hp * public.ct('giant_free') then return g; end if;
  nm := (select b.hero ->> 'name' from public.battles b where b.group_id = g.id and b.character_id = cid);
  g.log := g.log || public.log_ev(g.turn, 'hero', 'l_gi_free', jsonb_build_array(nm), format('It lets go! %s is free.', nm));
  return public.giant_let_go(g);
end $$;

-- The end of a turn: the grip closes, the great blow falls, the sweep comes. Returns with gi.did = this turn when it has no strikes left.
create or replace function public.giant_act(g public.party_fights) returns public.party_fights language plpgsql security definer set search_path to 'public' as $$
declare gi jsonb := g.m_state -> 'gi'; b public.battles; nm text; n0 int; hp0 int; sh0 int; part numeric; soft numeric; aim uuid; who uuid[]; heavy boolean;
begin
  if gi is null or g.status <> 'active' then return g; end if;
  nm := case when g.kind = 'boss' or g.monster_name like 'The %' then g.monster_name else 'The ' || g.monster_name end;
  if coalesce((g.m_state ->> 'rising')::boolean, false) then   -- it has just stood up again: whatever it was about to do is forgotten
    g := public.giant_let_go(g);
    g.m_state := public.gi_set(g.m_state, '{"blow":null,"bt":null,"sw":null}');
    return g;
  end if;
  if gi ? 'hold' then g := public.giant_free(g); gi := g.m_state -> 'gi'; end if;   -- what fights for the heroes has had its turn too
  -- Stunned, broken or weakened, it is not stopped, but there is less behind it.
  soft := (1 - case when g.m_weak_turns > 0 then g.m_weak_pct * 0.5 else 0 end)
          * case when g.stunned or coalesce((g.m_state -> 'po' ->> 'k')::int, -1) = g.turn then 0.7 else 1 end;

  if gi ? 'hold' then
    select * into b from public.battles where group_id = g.id and character_id = (gi ->> 'hold')::uuid and status = 'active' for update;
    if b.id is null then g := public.giant_let_go(g);
    else
      b := public.party_pull(b, g); n0 := jsonb_array_length(b.log); hp0 := b.hero_hp; sh0 := b.shield;
      b := public.giant_hurt(b, public.ct('giant_crush') * soft);
      g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_crush', jsonb_build_array(nm, b.hero ->> 'name', hp0 - b.hero_hp + sh0 - b.shield), format('%s tightens its grip on %s: %s damage.', nm, b.hero ->> 'name', hp0 - b.hero_hp + sh0 - b.shield));
      g := public.party_copy_log(g, b, n0); g := public.party_push(g, b);
      if b.status = 'lost' then perform public.battle_conclude(b); else perform public.battle_save(b); end if;
      if b.status = 'lost' or (gi ->> 'hu')::int <= g.turn then
        g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_drop', jsonb_build_array(nm, b.hero ->> 'name'), format('%s throws %s aside.', nm, b.hero ->> 'name'));
        g := public.giant_let_go(g);
      end if;
    end if;
  end if;

  heavy := (gi ->> 'bt')::int = g.turn;
  if heavy or (gi ->> 'sw')::int = g.turn then
    if heavy then
      aim := (gi ->> 'blow')::uuid;
      if not exists (select 1 from public.battles x where x.group_id = g.id and x.character_id = aim and x.status = 'active') then   -- it had somebody in mind who is gone
        select x.character_id into aim from public.battles x where x.group_id = g.id and x.status = 'active' order by public.rnd() limit 1;
      end if;
      select array_agg(x.character_id order by x.character_id = aim desc, x.id) into who from public.battles x where x.group_id = g.id and x.status = 'active' and (x.character_id = aim or x.guarding);
      part := public.ct('giant_blow') * soft / greatest(1, cardinality(who));
      if cardinality(who) > 1 then
        g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_share', jsonb_build_array(nm, cardinality(who)), format('The great blow of %s falls, and %s of you stand under it together.', nm, cardinality(who)));
      else
        g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_alone', jsonb_build_array(nm, (select x.hero ->> 'name' from public.battles x where x.group_id = g.id and x.character_id = aim)),
          format('The great blow of %s falls, and %s stands under it alone.', nm, (select x.hero ->> 'name' from public.battles x where x.group_id = g.id and x.character_id = aim)));
      end if;
    else
      select array_agg(x.character_id order by x.id) into who from public.battles x where x.group_id = g.id and x.status = 'active';
      part := public.ct('giant_sweep') * soft;
      g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_sweep', jsonb_build_array(nm), format('%s sweeps the whole field.', nm));
    end if;
    for b in select * from public.battles x where x.group_id = g.id and x.status = 'active' and x.character_id = any(who) order by x.id for update loop
      b := public.party_pull(b, g); n0 := jsonb_array_length(b.log); hp0 := b.hero_hp; sh0 := b.shield;
      b := public.giant_hurt(b, part);
      g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_hit', jsonb_build_array(b.hero ->> 'name', hp0 - b.hero_hp + sh0 - b.shield), format('%s takes %s.', b.hero ->> 'name', hp0 - b.hero_hp + sh0 - b.shield));
      g := public.party_copy_log(g, b, n0); g := public.party_push(g, b);
      if b.status = 'lost' then perform public.battle_conclude(b); else perform public.battle_save(b); end if;
    end loop;
    if g.stunned then g.stunned := false; g.m_state := g.m_state || jsonb_build_object('stun_ok', g.turn + 1 + public.ct('stun_guard')::int); end if;
    g.m_state := public.gi_set(g.m_state - 'next' - 'counter', jsonb_build_object('blow', null, 'bt', null, 'sw', null, 'did', g.turn));
  end if;
  return g;
end $$;

-- The beginning of a turn: what it is up to. Six turns make a round: 2 and 3 the grip, 4 the great blow is announced, 5 it falls, 1 (of the next round) the sweep.
create or replace function public.giant_plan(g public.party_fights) returns public.party_fights language plpgsql security definer set search_path to 'public' as $$
declare gi jsonb := g.m_state -> 'gi'; tr jsonb := coalesce(g.m_state -> 'gi' -> 'tr', '[]'::jsonb); k int := g.turn % 6; nm text; cid uuid; who text; need int;
begin
  if gi is null or g.status <> 'active' or coalesce((g.m_state ->> 'rising')::boolean, false) then return g; end if;
  nm := case when g.kind = 'boss' or g.monster_name like 'The %' then g.monster_name else 'The ' || g.monster_name end;
  if k = 2 and tr ? 'grip' then
    select b.character_id, b.hero ->> 'name' into cid, who from public.battles b where b.group_id = g.id and b.status = 'active'
     order by b.character_id::text = coalesce(gi ->> 'lh', ''), public.rnd() limit 1;
    need := ceil(g.monster_max_hp * public.ct('giant_free'))::int;
    g.m_state := public.gi_set(g.m_state, jsonb_build_object('hold', cid, 'hu', g.turn + 1));
    g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_grip', jsonb_build_array(nm, who, need), format('%s seizes %s! Deal %s damage in one turn to tear them loose.', nm, who, need));
  elsif k = 4 and tr ? 'blow' then
    select b.character_id, b.hero ->> 'name' into cid, who from public.battles b where b.group_id = g.id and b.status = 'active' order by public.rnd() limit 1;
    g.m_state := public.gi_set(g.m_state, jsonb_build_object('blow', cid, 'bt', g.turn + 1));
    g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_warn', jsonb_build_array(nm, who), format('%s rears up over %s. Next turn the great blow falls: everybody who defends then takes a share of it.', nm, who));
  elsif k = 5 and (gi ->> 'bt')::int = g.turn then
    select b.hero ->> 'name' into who from public.battles b where b.group_id = g.id and b.character_id = (gi ->> 'blow')::uuid;
    g.m_state := g.m_state - 'next' - 'counter';
    g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_warn2', jsonb_build_array(who), format('The great blow falls on %s at the end of this turn. Defend with them!', who));
  elsif k = 1 and tr ? 'sweep' then
    g.m_state := public.gi_set(g.m_state - 'next' - 'counter', jsonb_build_object('sw', g.turn));
    g.log := g.log || public.log_ev(g.turn, 'monster', 'l_gi_low', jsonb_build_array(nm), format('%s crouches low: at the end of this turn it sweeps the whole field. Defend!', nm));
  end if;
  return g;
end $$;

-- 1a. The party fight knows giants.
select pg_temp.patch('public.party_hero_act(public.party_fights, public.battles, text)', 'declare n0 int;
begin', 'declare n0 int; d0 int := b.dmg_dealt;
begin');
select pg_temp.patch('public.party_hero_act(public.party_fights, public.battles, text)', '  b := public.battle_act(b, act);
', '  b := public.battle_act(b, act);
  if b.m_state ? ''gi'' then b.m_state := public.gi_hit(b.m_state, b.character_id, g.turn, b.dmg_dealt - d0); end if;   /* giants */
');
select pg_temp.patch('public.party_hero_act(public.party_fights, public.battles, text)', '  perform public.battle_save(b);
  if b.status = ''fled'' then', '  perform public.battle_save(b);
  if g.m_state -> ''gi'' ? ''hold'' then g := public.giant_free(g); end if;   /* giants */
  if b.status = ''fled'' then');
select pg_temp.patch('public.battle_pets_act(public.battles)', '  return b;
end', '  if b.dmg_dealt > d and b.m_state ? ''gi'' then b.m_state := public.gi_hit(b.m_state, b.character_id, b.turn, b.dmg_dealt - d); end if;   /* giants */
  return b;
end');
select pg_temp.patch('public.battle_m_down(public.battles)', 'begin
', 'begin
  if b.m_state ? ''gi'' and public.gi_rises(b.m_state, b.character_id, b.turn) then   /* giants */
    b.monster_hp := greatest(1, round(b.monster_max_hp * public.ct(''giant_up'')))::int;
    b.m_state := public.gi_set(b.m_state, ''{"up": true}'');
    b.log := b.log || public.log_ev(b.turn, ''monster'', ''l_gi_up'', jsonb_build_array(public.mthe(b)), format(''%s goes down under one hero and gets up again. Two of you must strike it in the same turn!'', public.mthe(b)));
    return b;
  end if;
');
select pg_temp.patch('public.party_m_down(public.party_fights)', '  g.m_state := public.m_slain_add(g.m_state, g.monster_id);', '  if g.m_state ? ''gi'' and public.gi_rises(g.m_state, null, g.turn) then   /* giants */
    g.monster_hp := greatest(1, round(g.monster_max_hp * public.ct(''giant_up'')))::int;
    g.m_state := public.gi_set(g.m_state, ''{"up": true}'');
    g.log := g.log || public.log_ev(g.turn, ''monster'', ''l_gi_up'', jsonb_build_array(nm), format(''%s goes down under one hero and gets up again. Two of you must strike it in the same turn!'', nm));
    return g;
  end if;
  g.m_state := public.m_slain_add(g.m_state, g.monster_id);');
select pg_temp.patch('public.party_monster_turn(public.party_fights)', '  weak := g.m_weak_turns;
', '  if g.m_state ? ''gi'' then g := public.giant_act(g); end if;   /* giants */
  weak := g.m_weak_turns;
');
select pg_temp.patch('public.party_monster_turn(public.party_fights)', 'for i in 1 .. case when public.m_breath(g.m_state, g.turn) then 0 else g.strikes end loop', 'for i in 1 .. case when public.m_breath(g.m_state, g.turn) or (g.m_state -> ''gi'' ->> ''did'')::int = g.turn /* giants */ then 0 else g.strikes end loop');
select pg_temp.patch('public.party_monster_turn(public.party_fights)', '    if rage0 = 0 and coalesce((g.m_state ->> ''rage'')::numeric, 0) > 0 then
      g.log := g.log || (public.log_ev(g.turn, ''monster'', ''l_flies_into_rage_hits'', jsonb_build_array(nm), format(''%s flies into a rage. It hits harder every turn now!'', nm)));
    end if;
', '    if rage0 = 0 and coalesce((g.m_state ->> ''rage'')::numeric, 0) > 0 then
      g.log := g.log || (public.log_ev(g.turn, ''monster'', ''l_flies_into_rage_hits'', jsonb_build_array(nm), format(''%s flies into a rage. It hits harder every turn now!'', nm)));
    end if;
    if g.m_state ? ''gi'' then g := public.giant_plan(g); end if;   /* giants */
');
select pg_temp.patch('public.party_monster_turn(public.party_fights)', '    b.log := lg;
    perform public.battle_save(b);
  end loop;
  if g.monster_heavy', '    b.log := lg;
    if b.h_state ? ''grip'' or g.m_state -> ''gi'' ->> ''hold'' = b.character_id::text then   /* giants */
      b.h_state := case when g.m_state -> ''gi'' ->> ''hold'' = b.character_id::text then b.h_state || jsonb_build_object(''grip'', 1, ''daze'', greatest(1, public.hs_n(b, ''daze'')::int)) else b.h_state - ''grip'' end;
    end if;
    perform public.battle_save(b);
  end loop;
  if g.monster_heavy');
-- A blow that is about to fall is a heavy blow for everything that waits for one.
select pg_temp.patch('public.m_heavy_now(public.battles)', $a$in ('heavy', 'daze', 'pierce', 'unleash')$a$, $b$in ('heavy', 'daze', 'pierce', 'unleash')
      or coalesce(b.turn in ((b.m_state -> 'gi' ->> 'bt')::int, (b.m_state -> 'gi' ->> 'sw')::int), false)   /* giants */$b$);

-- 1b. How such a fight begins. Alone it is a party fight as well.
select pg_temp.patch('public.start_fight(text)', $a$  select * into z from public.zones where id = m.zone_id;
$a$, $b$  if cardinality(m.tricks) > 0 then raise exception '% is a giant. It takes a party, or somebody who goes at it like one', m.name using detail = public.err_ev('e_giant_party', jsonb_build_array(m.name)); end if;
  select * into z from public.zones where id = m.zone_id;
$b$);
select pg_temp.patch('public.start_auto_v0215(text)', $a$  select * into z from public.zones where id = m.zone_id;
$a$, $b$  if cardinality(m.tricks) > 0 then raise exception 'A giant takes a party. Use Group Auto-Battle' using detail = public.err_ev('e_giant_auto', '[]'::jsonb); end if;
  select * into z from public.zones where id = m.zone_id;
$b$);
select pg_temp.patch('public.party_start_fight(text)', $a$  perform public.quest_do(cid, 'party');$a$, $b$  if public.party_of(cid) is not null then perform public.quest_do(cid, 'party'); end if;$b$);
select pg_temp.patch('public.party_start_fight_v0215(text)', $a$  if pid is null then raise$a$, $b$  if pid is null and not public.is_giant(p_monster) then raise$b$);
select pg_temp.patch('public.party_start_fight_v0215(text)', $a$  select array_agg(ch.id order by ch.id = c.id desc, pm.joined_at) into ids
    from public.party_members pm join public.characters ch on ch.id = pm.character_id
   where pm.party_id = pid and ch.location$a$, $b$  select array_agg(ch.id order by ch.id = c.id desc, pm.joined_at) into ids
    from public.characters ch left join public.party_members pm on pm.character_id = ch.id
   where (pm.party_id = pid or ch.id = c.id) and ch.location$b$);
select pg_temp.patch('public.party_start_fight_v0215(text)', $a$  if n < 2 then$a$, $b$  if n < 2 and cardinality(m.tricks) = 0 then$b$);
select pg_temp.patch('public.party_start_fight_v0215(text)', $a$  hp := least(2000000000, round(m.hp * (1 + 0.75 * (n - 1))))::int;$a$, $b$  hp := public.group_hp(m, n);   /* giants */$b$);
select pg_temp.patch('public.party_start_fight_v0215(text)', $a$case when n >= 3 then 2 else 1 end, 1,$a$, $b$public.group_strikes(m, n), 1,$b$);
select pg_temp.patch('public.party_start_fight_v0215(text)', $a$  returning * into g;
$a$, $b$  returning * into g;
  if cardinality(m.tricks) > 0 then   /* giants */
    g.log := jsonb_build_array(public.log_ev(1, 'info', 'l_gi_faces', jsonb_build_array(m.name, m.level, n, case when left_out is not null then format('. Not here or busy: %s', left_out) else '' end),
      format('A giant: %s (lv %s). It fights as if at least three heroes had come, and you are %s%s.', m.name, m.level, n, case when left_out is not null then format('. Not here or busy: %s', left_out) else '' end)));
    update public.party_fights set log = g.log where id = g.id;
  end if;
$b$);
select pg_temp.patch('public.join_fight_v0215(bigint)', $a$round(m.hp * 0.75))::int;$a$, $b$public.group_hp(m, n + 1) - public.group_hp(m, n))::int;   /* giants */$b$);
select pg_temp.patch('public.join_fight_v0215(bigint)', $a$g.strikes := case when n + 1 >= 3 then 2 else 1 end;$a$, $b$g.strikes := public.group_strikes(m, n + 1);$b$);

-- 1c. Group Auto-Battle.
select pg_temp.patch('public.party_auto_fight(public.party_autos, timestamptz)', $a$  hp := least(2000000000, round(m.hp * (1 + 0.75 * (n - 1))))::int;$a$, $b$  hp := public.group_hp(m, n);   /* giants */$b$);
select pg_temp.patch('public.party_auto_fight(public.party_autos, timestamptz)', $a$case when n >= 3 then 2 else 1 end, 1, now() + interval '1 hour'$a$, $b$public.group_strikes(m, n), 1, now() + interval '1 hour'$b$);
select pg_temp.patch('public.party_auto_fight(public.party_autos, timestamptz)', $a$and m.phase2 is null then$a$, $b$and m.phase2 is null and cardinality(m.tricks) = 0 then$b$);
select pg_temp.patch('public.party_auto_fight(public.party_autos, timestamptz)', $a$order by case styles$a$, $b$order by x.h_state ? 'grip' /* giants: the one it holds waits for the others */, case styles$b$);
select pg_temp.patch('public.party_auto_pick(public.battles, public.party_fights, jsonb)', $a$  if role = 'support' and not sealed then$a$, $b$  /* giants: the great blow is shared by everybody, the sweep hits everybody. Supports heal first if somebody could not bear it. */
  if ((g.m_state -> 'gi' ->> 'bt')::int = g.turn or (g.m_state -> 'gi' ->> 'sw')::int = g.turn) and not b.guarding and (role <> 'support' or sealed or low >= 45) then
    if not sealed then
      select k.id into sid from public.battle_skills(b) k
       where k.guard and public.cm_refuse(public.b_cm(b), k, b.turn, b.hero_hp, b.hero_max_hp) is null and coalesce((b.skill_cds ->> k.id)::int, 0) = 0 and k.mana <= b.mana
       order by k.shield_pct desc, k.min_level desc limit 1;
      if sid is not null then return 'skill:' || sid; end if;
    end if;
    return 'guard';
  end if;

  if role = 'support' and not sealed then$b$);
