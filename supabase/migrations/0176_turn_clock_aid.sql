-- v0.22.24 "Steady turns": no more instant defeats, a fixed turn clock, and monsters that come to each other's aid.
--
-- Arsen's ask (2026-12-15): a player could win a fight and at once see a defeat screen, because another monster
-- appeared (or attacked on its own) and killed them before they could act. Turns should have a clear minimum and
-- maximum length everywhere, Auto-Battle may run a little faster than manual combat, and monsters should be able
-- to come to each other's aid during a fight, not only step up after one dies.
--
-- 1. No knockout before you can act.
--    * An ambusher's opening strike (after a win, on arrival, on the road) can wound but never knocks you out:
--      battle_hurt spares the last hit point while tv.spare = '1', and battle_new sets it around that strike.
--    * A breath after a kill: when the monster in front of you falls and the next one steps up (pack, split,
--      helper), nothing strikes you for the rest of that turn (m_state.fresh = turn). Solo and party fights.
-- 2. The turn clock (combat_tune turn_min / turn_max, 2 s / 30 s).
--    * battles.turn_at: when the current turn of a solo fight began (trigger battle_turn_clock).
--    * Acting sooner than turn_min after a turn began is refused (e_turn_too_soon); the client waits for it.
--    * A turn left longer than turn_max is played on instinct with the hero's Auto-Battle settings
--      (battle_overdue): on the next action, on fight_action('tick') that the client sends at the deadline, and
--      in sync() for a fight left open while away. Each overdue turn counts turn_max seconds.
--    * Party fights, live duels and land battles: every turn lasts turn_max at most (was 15 s - 2 min for parties,
--      30 s duels, 60 s land battles) and actions are refused in the first turn_min.
--    * Auto-Battle and Group Auto-Battle fights take auto_turn seconds a turn (2 s): the next search starts when
--      the fight is over, and battles.ended_at is the fight's end. Slightly faster than the fastest manual play.
-- 3. Monsters come to each other's aid (combat_tune aid_*).
--    * From turn 3 of a solo fight against an ordinary monster or ambusher (hero level 4+), each turn has a 6%
--      chance that another monster of the same place hears the fight and joins next turn (at most 1 per fight,
--      packmates of the monster first). It is a pack member: flanks you, pays 60% on top, adds 10 turns.
--    * Switch targets: fight_action('target:N') turns you on the N-th enemy at your flank (free, solo only). The
--      one you leave keeps its wounds, stuns and burns and strikes from the flank.
-- 4. Codes and Ukrainian for the new lines.
--
-- Needs 0175. Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 0. Dials
-- ---------------------------------------------------------------------------------------------------------------
insert into public.combat_tune (key, val, note) values
  ('turn_min', 2, 'Seconds a turn lasts at least: actions sooner than this after a turn begins are refused'),
  ('turn_max', 30, 'Seconds a turn lasts at most: then the hero acts on instinct (solo, party, duels, land battles)'),
  ('auto_turn', 2, 'Seconds one turn of an Auto-Battle or Group Auto-Battle fight takes'),
  ('aid_chance', 0.06, 'Chance each turn that another monster of the place comes to help (solo fights)'),
  ('aid_max', 1, 'Monsters that can come to help in one fight'),
  ('aid_from_turn', 3, 'First turn on which a monster can come to help'),
  ('aid_min_level', 4, 'Heroes below this level never see monsters come to help')
on conflict (key) do nothing;

create or replace function public.turn_now() returns timestamptz language sql stable as $$
  select coalesce(nullif(current_setting('tv.turn_at', true), '')::timestamptz, now())
$$;

-- How long an Auto-Battle fight of n turns takes, in seconds.
create or replace function public.fight_secs(n int) returns numeric language plpgsql stable as $$
begin
  return round(greatest(1, coalesce(n, 1)) * public.ct('auto_turn'), 1);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. No knockout before you can act
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.battle_hurt(public.battles,numeric,text,boolean)'::regprocedure,
  $$begin
  if cm is null then return public.battle_hurt_v0170(b, raw, dt, p_kill); end if;$$,
  $$begin
  p_kill := p_kill and coalesce(current_setting('tv.spare', true), '') <> '1';   /* v02224 no knockout */
  if cm is null then return public.battle_hurt_v0170(b, raw, dt, p_kill); end if;$$);

select pg_temp.patch('public.battle_new(uuid,text,text,timestamp with time zone,boolean)'::regprocedure,
  $$  if p_ambush then
    b := public.battle_monster_strike(b);
  end if;$$,
  $$  if p_ambush then
    -- v02224: the opening strike wounds but never knocks you out before you can act.
    perform set_config('tv.spare', '1', true);
    b := public.battle_monster_strike(b);
    perform set_config('tv.spare', '', true);
  end if;$$);

-- Whether the monster in front stepped up this very turn (nothing strikes for the rest of it).
create or replace function public.m_breath(ms jsonb, p_turn int) returns boolean language sql immutable as $$
  select coalesce((ms ->> 'fresh')::int = p_turn, false)
$$;

-- The enemy at the head of the queue comes to the front. It may be a helper that never fought you yet, or one
-- you turned away from (mx = its full health, st = its wounds and afflictions, main = the monster you attacked).
create or replace function public.battle_take_front(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare nx jsonb := b.m_state -> 'pack' -> 0; st jsonb;
begin
  if nx is null then return b; end if;
  st := coalesce(nx -> 'st', '{}'::jsonb);
  b.m_state := public.m_pack_next(b.m_state, b.monster_name, b.monster_level);
  b.m_state := jsonb_set(b.m_state, '{cur}', (b.m_state -> 'cur') - array['st', 'mx', 'main']);
  if coalesce((nx ->> 'main')::boolean, false) then b.m_state := b.m_state - 'main'; end if;
  if st ? 'ms' then b.m_state := b.m_state || (st -> 'ms'); end if;
  b.monster_max_hp := coalesce((nx ->> 'mx')::int, (nx ->> 'hp')::int);
  b.monster_hp := least(b.monster_max_hp, (nx ->> 'hp')::int);
  b.stunned := coalesce((st ->> 'stunned')::boolean, false);
  b.m_weak_turns := coalesce((st ->> 'wt')::int, 0); b.m_weak_pct := coalesce((st ->> 'wp')::numeric, 0);
  b.dot_turns := coalesce((st ->> 'dt')::int, 0); b.dot_dmg := coalesce((st ->> 'dd')::int, 0);
  b.dot_type := coalesce(st ->> 'dy', b.dot_type);
  return public.battle_apply_cur(b);
end $$;

create or replace function public.battle_pack_next(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare nx jsonb := b.m_state -> 'pack' -> 0; old text := public.mthe(b);
begin
  b := public.battle_take_front(b);
  b.m_state := b.m_state || jsonb_build_object('fresh', b.turn);   -- v02224: a breath after the kill
  b.status := 'active';
  b.log := b.log || (public.log_ev(b.turn, 'info', 'l_falls_lv', jsonb_build_array(old, public.m_an(nx ->> 'name'), nx ->> 'level', case when coalesce((nx ->> 'in')::boolean, false) then 'steps over the body and comes at you'
         else 'bursts out of cover to take its place' end), format('%s falls. %s (lv %s) %s.', old, public.m_an(nx ->> 'name'), nx ->> 'level',
    case when coalesce((nx ->> 'in')::boolean, false) then 'steps over the body and comes at you'
         else 'bursts out of cover to take its place' end)));
  return b;
end $$;

-- Solo: after the hero's action the newcomer and its pack hold for the rest of the turn.
select pg_temp.patch('public.battle_monster_turn_v0170(public.battles)'::regprocedure,
  $$  b := public.pet_hold(b);   /* v0176 */
  if b.group_id is null and b.distance > b.m_reach$$,
  $$  b := public.pet_hold(b);   /* v0176 */
  if b.group_id is null and public.m_breath(b.m_state, b.turn) then   /* v02224 a breath after the kill */
    b.log := b.log || (public.log_ev(b.turn, 'monster', 'l_breath_sizes_up', jsonb_build_array(public.mthe(b)), format('%s sizes you up and does not strike this turn.', public.mthe(b))));
  elsif b.group_id is null and b.distance > b.m_reach$$);

-- Party: the same breath.
select pg_temp.patch('public.party_m_down(public.party_fights)'::regprocedure,
  $$    g.m_state := public.m_pack_next(g.m_state, g.monster_name, g.monster_level);$$,
  $$    g.m_state := public.m_pack_next(g.m_state, g.monster_name, g.monster_level) || jsonb_build_object('fresh', g.turn);   /* v02224 */$$);
select pg_temp.patch('public.party_monster_turn(public.party_fights)'::regprocedure,
  $$  for i in 1 .. g.strikes loop$$,
  $$  if public.m_breath(g.m_state, g.turn) then   /* v02224 a breath after the kill */
    g.log := g.log || (public.log_ev(g.turn, 'monster', 'l_breath_sizes_up', jsonb_build_array(nm), format('%s sizes you up and does not strike this turn.', nm)));
  end if;
  for i in 1 .. case when public.m_breath(g.m_state, g.turn) then 0 else g.strikes end loop$$);
select pg_temp.patch('public.party_monster_turn(public.party_fights)'::regprocedure,
  $$  for i in 0 .. public.m_pack_left(g.m_state) - 1 loop   -- v0158 flank$$,
  $$  for i in 0 .. case when public.m_breath(g.m_state, g.turn) then -1 else public.m_pack_left(g.m_state) - 1 end loop   -- v0158 flank, v02224 breath$$);

-- ---------------------------------------------------------------------------------------------------------------
-- 2. The turn clock
-- ---------------------------------------------------------------------------------------------------------------
alter table public.battles add column if not exists turn_at timestamptz;
update public.battles set turn_at = now() where status = 'active' and turn_at is null;

create or replace function public.battle_turn_clock() returns trigger
language plpgsql as $$
begin
  if new.group_id is not null then return new; end if;
  if tg_op = 'INSERT' then
    new.turn_at := coalesce(new.turn_at, public.turn_now());
  elsif new.turn is distinct from old.turn and new.turn_at is not distinct from old.turn_at then
    new.turn_at := public.turn_now();
  end if;
  return new;
end $$;
drop trigger if exists battle_turn_clock on public.battles;
create trigger battle_turn_clock before insert or update on public.battles
  for each row execute function public.battle_turn_clock();

-- battle_save writes the clock too, so a turn played on instinct keeps its own start.
select pg_temp.patch('public.battle_save_core(public.battles)'::regprocedure,
  $$pets = coalesce(b.pets, '[]'::jsonb), distance = b.distance$$,
  $$pets = coalesce(b.pets, '[]'::jsonb), distance = b.distance, turn_at = b.turn_at$$);

-- What Auto-Battle (and instinct) does next: one action, from the hero's Auto-Battle settings s.
create or replace function public.battle_auto_pick(b public.battles, s jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare pct numeric := b.hero_hp * 100.0 / greatest(1, b.hero_max_hp); sid text; nx text := coalesce(b.m_state ->> 'next', '');
        k_dmg boolean := false; k_def boolean := false;   -- the picked skill: plain damage / guard or stun
begin
  sid := case when (s ->> 'skill')::boolean then public.pick_skill(b) end;
  -- An unleashed blow: a ready stun wastes it.
  if nx = 'unleash' and (s ->> 'skill')::boolean and not b.guarding then
    sid := coalesce((select x.id from public.battle_skills(b) x
                      where x.stun and coalesce((b.skill_cds ->> x.id)::int, 0) = 0 and x.mana <= b.mana
                        and (b.group_id is not null or public.skill_in_reach(b, x.kind))
                        and coalesce((b.m_state ->> 'stun_ok')::int, 0) <= b.turn
                        and public.cm_refuse(public.b_cm(b), x, b.turn, b.hero_hp, b.hero_max_hp) is null
                      order by x.mult desc limit 1), sid);
  end if;
  select coalesce(bool_or(x.mult > 0 and x.dot_turns = 0 and x.summon is null and not x.stun), false),
         coalesce(bool_or(x.guard or x.stun), false)
    into k_dmg, k_def from public.skills x where x.id = sid;
  if (s ->> 'flee_below')::int > 0 and pct < (s ->> 'flee_below')::int then return 'flee';
  elsif (s ->> 'heal_below')::int > 0 and pct < (s ->> 'heal_below')::int and b.bandages > 0 then return 'bandage';
  elsif (s ->> 'skill')::boolean and b.potions > 0 and b.max_mana > 0
        and b.mana * 100.0 / b.max_mana < 30 and coalesce((b.h_state ->> 'reserve')::int, 0) = 0 then return 'potion';   /* v0226: reserve first */
  elsif nx = 'guard' and k_dmg then return 'attack';   /* v0226: no big skill into a guard */
  elsif public.m_heavy_now(b) and b.swings_left = b.swings_total and not b.guarding and b.shield < b.hero_max_hp * 0.25
        and not k_def then return 'guard';
  elsif sid is not null then return 'skill:' || sid;
  end if;
  return 'attack';
end $$;

create or replace function public.battle_autoplay(b public.battles, s jsonb) returns public.battles
language plpgsql security definer set search_path = public as $$
declare steps int := 0;
begin
  while b.status = 'active' and steps < 400 loop
    steps := steps + 1;
    b := public.battle_act(b, public.battle_auto_pick(b, s));
  end loop;
  return b;
end $$;

-- Plays every turn of a solo fight whose clock ran out, on instinct, each counted as turn_max seconds.
create or replace function public.battle_overdue(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare s jsonb; dl timestamptz; t0 int; n int := 0; k int; mx interval := make_interval(secs => public.ct('turn_max'));
begin
  if b.status <> 'active' or b.group_id is not null or b.mode <> 'manual' or b.turn_at is null then return b; end if;
  while b.status = 'active' and b.turn_at + mx <= now() and n < 400 loop
    n := n + 1;
    dl := b.turn_at + mx;
    if s is null then s := public.auto_style(b.character_id, b.monster_id); end if;
    b.log := b.log || (public.log_ev(b.turn, 'info', 'l_time_up_instinct', '[]'::jsonb, 'Time is up: you fight on instinct.'));
    t0 := b.turn; k := 0;
    b.mode := 'auto';   -- dazed or sealed: instinct defends or attacks instead of failing
    while b.status = 'active' and b.turn = t0 and k < 12 loop
      k := k + 1;
      begin
        b := public.battle_act(b, public.battle_auto_pick(b, s));
      exception when others then
        b := public.battle_act(b, 'skip');
      end;
    end loop;
    b.mode := 'manual';
    b.turn_at := dl;
  end loop;
  return b;
end $$;

-- Saves or ends a solo fight after battle_overdue (also used by sync).
create or replace function public.battle_settle_overdue(cid uuid) returns public.battles
language plpgsql security definer set search_path = public as $$
declare b public.battles; t0 int;
begin
  select * into b from public.battles where character_id = cid and status = 'active' and group_id is null for update;
  if b.id is null then return b; end if;
  t0 := b.turn;
  b := public.battle_overdue(b);
  if b.status = 'active' then
    if b.turn <> t0 then perform public.battle_save(b); end if;
  else
    b := public.battle_conclude(b);
  end if;
  return b;
end $$;

create or replace function public.fight_action_v0177(p_action text) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; b public.battles; amb text; gid bigint; g public.party_fights; t0 int;
        mn interval := make_interval(secs => public.ct('turn_min')) - interval '300 milliseconds';
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select group_id into gid from public.battles where character_id = c.id and status = 'active';
  if gid is not null then
    -- Lock order for party fights: the shared row first, then hero rows.
    select * into g from public.party_fights where id = gid for update;
    select * into b from public.battles where character_id = c.id and status = 'active' for update;
    if b.id is null or b.group_id is distinct from gid then raise exception 'You are not in a fight' using detail = public.err_ev('e_are_not_in_fight', '[]'::jsonb); end if;
    if g.status = 'active' and g.turn_ends_at <= now() then
      g := public.party_timeout(g);
      select * into b from public.battles where id = b.id;
    elsif p_action <> 'tick' and g.status = 'active' and b.status = 'active' and b.swings_left = b.swings_total
          and now() < g.turn_ends_at - make_interval(secs => public.ct('turn_max')) + mn then   /* v02224 turn clock */
      raise exception 'The turn has only just begun' using detail = public.err_ev('e_turn_too_soon', '[]'::jsonb);
    end if;
    if p_action <> 'tick' and g.status = 'active' and b.status = 'active' then
      g := public.party_hero_act(g, b, p_action);
      g := public.party_after_action(g);
    end if;
    perform public.party_fight_save(g);
    select * into b from public.battles where id = b.id;
    return public.battle_json(b);
  end if;

  select * into b from public.battles where character_id = c.id and status = 'active' for update;
  if b.id is null then raise exception 'You are not in a fight' using detail = public.err_ev('e_are_not_in_fight', '[]'::jsonb); end if;
  -- v02224: a turn left past its time was played on instinct; the click that arrives late is not used.
  t0 := b.turn;
  b := public.battle_overdue(b);
  if b.turn = t0 and b.status = 'active' and p_action <> 'tick' then
    if p_action not like 'target:%' and b.swings_left = b.swings_total and now() < b.turn_at + mn then
      raise exception 'The turn has only just begun' using detail = public.err_ev('e_turn_too_soon', '[]'::jsonb);
    end if;
    b := public.battle_act(b, p_action);
    if b.turn <> t0 then b.turn_at := now(); end if;   -- the next turn's clock starts now (and goes back in the answer)
    if b.status <> 'active' then
      b := public.battle_conclude(b);
      -- A fresh kill draws attention. Its first strike can no longer knock you out (battle_new).
      if b.status = 'won' and b.kind <> 'boss' and not b.ambush then
        amb := public.ambush_pick(c.id, c.location, b.hero_hp::numeric / b.hero_max_hp);
        if amb is not null then
          update public.characters set action = 'fight', action_zone = c.location where id = c.id;
          perform public.battle_new(c.id, amb, 'manual', now(), true);
        end if;
      end if;
      return public.battle_json(b);
    end if;
  end if;
  if b.status = 'active' then
    perform public.battle_save(b);
  else
    b := public.battle_conclude(b);
  end if;
  return public.battle_json(b);
end $$;

-- sync(): a solo fight left open past its clock is played on instinct.
select pg_temp.patch('public.sync_core_v0166()'::regprocedure,
  $$    elsif c.action = 'fight' and not exists
            (select 1 from public.battles where character_id = c.id and status = 'active') then$$,
  $$    elsif c.action = 'fight' and exists (select 1 from public.battles x where x.character_id = c.id and x.status = 'active'
            and x.group_id is null and x.mode = 'manual' and x.turn_at + make_interval(secs => public.ct('turn_max')) <= now()) then
      perform public.battle_settle_overdue(c.id);   /* v02224 turn clock */

    elsif c.action = 'fight' and not exists
            (select 1 from public.battles where character_id = c.id and status = 'active') then$$);

-- Party fights, duels and land battles: the same longest turn.
create or replace function public.party_turn_secs(n integer) returns integer language plpgsql stable as $$
begin
  return public.ct('turn_max')::int;   -- v02224: one turn clock for every fight (was 15 s - 2 min by size)
end $$;
create or replace function public.pvp_turn_secs() returns integer language plpgsql stable as $$
begin
  return public.ct('turn_max')::int;
end $$;
create or replace function public.siege_turn_secs() returns integer language plpgsql stable as $$
begin
  return public.ct('turn_max')::int;
end $$;

select pg_temp.patch('public.pvp_act(bigint,text,integer)'::regprocedure,
  $$  p := public.pvp_put(p, i, jsonb_build_object('afk', 0));
  p := public.pvp_do(p, i, p_action, p_target);$$,
  $$  if public.pvp_fn(p.state -> 'f' -> i, 'swings') >= public.pvp_fn(p.state -> 'f' -> i, 'swings_total')
     and now() < p.turn_ends_at - make_interval(secs => public.ct('turn_max'))
                 + make_interval(secs => public.ct('turn_min')) - interval '300 milliseconds' then   /* v02224 turn clock */
    raise exception 'The turn has only just begun' using detail = public.err_ev('e_turn_too_soon', '[]'::jsonb);
  end if;
  p := public.pvp_put(p, i, jsonb_build_object('afk', 0));
  p := public.pvp_do(p, i, p_action, p_target);$$);

-- Auto-Battle: a fight takes auto_turn seconds a turn; the next search starts when it is over.
select pg_temp.patch('public.sync_core_v0166()'::regprocedure,
  $$ff jsonb; nx timestamptz; fresh int := 0;$$,
  $$ff jsonb; nx timestamptz; fresh int := 0; te timestamptz;$$);
select pg_temp.patch('public.sync_core_v0166()'::regprocedure,
  $$      update public.battles set started_at = t, ended_at = t where id = b.id;
      update public.characters set hp_updated_at = least(now(), t) where id = c.id;$$,
  $$      te := t + make_interval(secs => public.fight_secs(b.turn));   /* v02224 fights take time */
      update public.battles set started_at = t, ended_at = te where id = b.id;
      update public.characters set hp_updated_at = least(now(), te) where id = c.id;$$);
select pg_temp.patch('public.sync_core_v0166()'::regprocedure,
  $$      nx := public.auto_schedule(c.id, t);  /* v02219 sample */$$,
  $$      nx := public.auto_schedule(c.id, te);  /* v02219 sample, v02224 from the fight's end */$$);

select pg_temp.patch('public.party_auto_fight(public.party_autos,timestamp with time zone)'::regprocedure,
  $$  update public.battles set started_at = t, ended_at = t where group_id = g.id;
  update public.party_fights set created_at = t, ended_at = t where id = g.id;
  update public.characters set hp_updated_at = least(now(), t) where id = any(ids);$$,
  $$  update public.battles set started_at = t, ended_at = t + make_interval(secs => public.fight_secs(g.turn)) where group_id = g.id;   /* v02224 */
  update public.party_fights set created_at = t, ended_at = t + make_interval(secs => public.fight_secs(g.turn)) where id = g.id;
  update public.characters set hp_updated_at = least(now(), t + make_interval(secs => public.fight_secs(g.turn))) where id = any(ids);$$);
select pg_temp.patch('public.party_auto_run(bigint,boolean)'::regprocedure,
  $$    perform public.party_auto_schedule(r, t);$$,
  $$    perform public.party_auto_schedule(r, coalesce((select pf.ended_at from public.party_autos pa join public.party_fights pf on pf.id = pa.last_fight
                                                    where pa.id = rid), t));   /* v02224 from the fight's end */$$);

-- Old fast-forward samples have fights that took no time: start them over.
update public.auto_sessions set sample = '[]'::jsonb, sample_sig = null where ended_at is null;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Monsters come to each other's aid
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.battle_aid(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare m public.monsters; h public.monsters; ms jsonb := coalesce(b.m_state, '{}'::jsonb); nm text;
begin
  if b.status <> 'active' or b.group_id is not null or b.settlement_id is not null
     or b.turn < public.ct('aid_from_turn')::int
     or coalesce((b.hero ->> 'level')::int, 1) < public.ct('aid_min_level')::int
     or coalesce((ms ->> 'aid')::int, 0) >= public.ct('aid_max')::int
     or public.m_pack_left(ms) >= 3 or coalesce((ms ->> 'phases')::int, 1) > 1 then return b; end if;
  if random() >= public.ct('aid_chance') then return b; end if;
  select * into m from public.monsters where id = b.monster_id;
  if m.id is null or m.kind not in ('normal', 'aggressive') or m.phase2 is not null then return b; end if;
  select x.* into h from public.monsters x
   where x.zone_id = m.zone_id and x.kind in ('normal', 'aggressive') and x.level <= m.level + 1 and x.level >= m.level - 6
     and x.phase2 is null and not (x.traits && array['pack_leader', 'hoarder'])
   order by (m.pack is not null and x.pack is not distinct from m.pack) desc, random() limit 1;
  if h.id is null then return b; end if;
  if ms = '{}'::jsonb then
    ms := jsonb_build_object('phase', 1, 'phases', 1, 'traits', to_jsonb(m.traits), 'moves', to_jsonb(m.moves), 'every', m.move_every);
  end if;
  ms := public.m_add_member(ms, public.m_member(h, public.pack_helper_hp(), b.turn + 1), public.pack_helper_pay());
  b.m_state := ms || jsonb_build_object('aid', coalesce((ms ->> 'aid')::int, 0) + 1);
  nm := public.m_an(h.name);
  b.log := b.log || (public.log_ev(b.turn, 'monster', 'l_aid_hears_fight', jsonb_build_array(nm, h.level),
    format('%s (lv %s) hears the fight and comes running to help. It joins next turn.', nm, h.level)));
  return b;
end $$;

select pg_temp.patch('public.battle_begin_turn(public.battles)'::regprocedure,
  $$  -- In a party fight the shared state is planned once by the group engine.$$,
  $$  if b.group_id is null then b := public.battle_aid(b); end if;   /* v02224 monsters come to help */
  -- In a party fight the shared state is planned once by the group engine.$$);

-- Turn on another enemy at your flank (free). The one you leave keeps its wounds and strikes from the flank.
create or replace function public.battle_target(b public.battles, p_idx int) returns public.battles
language plpgsql security definer set search_path = public as $$
declare ms jsonb := coalesce(b.m_state, '{}'::jsonb); pk jsonb := coalesce(b.m_state -> 'pack', '[]'::jsonb);
        e jsonb; front jsonb; keep jsonb; wk numeric := public.hn(b, 'weaken');
begin
  if b.status <> 'active' then raise exception 'This fight is over' using detail = public.err_ev('e_this_fight_over', '[]'::jsonb); end if;
  if b.group_id is not null then
    raise exception 'In a party fight everyone faces the same foe' using detail = public.err_ev('e_target_in_party', '[]'::jsonb);
  end if;
  e := case when p_idx >= 0 then pk -> p_idx end;
  if e is null or not coalesce((e ->> 'in')::boolean, false) then
    raise exception 'That one has not reached you yet' using detail = public.err_ev('e_target_not_here', '[]'::jsonb);
  end if;
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) into keep from jsonb_each(ms)
   where key in ('adapt', 'barrier', 'next', 'counter', 'rage', 'stun_ok', 'shell_t', 'atk');
  front := jsonb_strip_nulls(jsonb_build_object(
    'id', coalesce(ms -> 'cur' ->> 'id', b.monster_id), 'name', b.monster_name, 'level', b.monster_level,
    'hp', b.monster_hp, 'mx', b.monster_max_hp,
    'atk', coalesce((ms -> 'cur' ->> 'atk')::numeric, round(b.monster_atk / greatest(0.05, 1 - wk), 2)),
    'dtype', b.m_dmg_type, 'res', b.m_res, 'kind', coalesce(ms -> 'cur' ->> 'kind', b.kind), 'heavy', b.monster_heavy,
    'traits', coalesce(ms -> 'traits', '[]'::jsonb), 'moves', coalesce(ms -> 'moves', '[]'::jsonb),
    'every', coalesce((ms ->> 'every')::int, 0), 'arrive', 0, 'in', true,
    'main', case when not ms ? 'main' then true end,
    'st', jsonb_strip_nulls(jsonb_build_object('stunned', case when b.stunned then true end,
            'wt', nullif(b.m_weak_turns, 0), 'wp', nullif(b.m_weak_pct, 0), 'dt', nullif(b.dot_turns, 0),
            'dd', nullif(b.dot_dmg, 0), 'dy', case when b.dot_turns > 0 then b.dot_type end,
            'ms', nullif(keep, '{}'::jsonb)))));
  b.m_state := (ms - array['adapt', 'barrier', 'next', 'counter', 'rage', 'stun_ok', 'shell_t', 'atk'])
               || jsonb_build_object('pack', jsonb_build_array(e) || (pk - p_idx) || jsonb_build_array(front));
  b := public.battle_take_front(b);
  -- Plan the newcomer's turn the way battle_begin_turn would.
  if b.m_state <> '{}'::jsonb then b.m_state := public.m_intent_mark(public.m_plan(b.m_state, b.turn), b.monster_hp); end if;
  b.log := b.log || (public.log_ev(b.turn, 'hero', 'l_turn_on', jsonb_build_array(public.mthe_in(b)), format('You turn on %s.', public.mthe_in(b))));
  return b;
end $$;

select pg_temp.patch('public.battle_act(public.battles,text)'::regprocedure,
  $$begin
  if b.status = 'active' and jsonb_array_length(coalesce(b.hero -> 'buffs', '[]'::jsonb)) > 0 then$$,
  $$begin
  if act like 'target:%' then   /* v02224 switch targets */
    if substr(act, 8) !~ '^[0-9]{1,2}$' then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
    return public.battle_target(b, substr(act, 8)::int);
  end if;
  if b.status = 'active' and jsonb_array_length(coalesce(b.hero -> 'buffs', '[]'::jsonb)) > 0 then$$);

revoke execute on function public.battle_target(public.battles, int), public.battle_aid(public.battles),
  public.battle_overdue(public.battles), public.battle_settle_overdue(uuid), public.battle_take_front(public.battles),
  public.battle_auto_pick(public.battles, jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Ukrainian
-- ---------------------------------------------------------------------------------------------------------------
with t(k, uk, src) as (values
  ('⚔ Fighting {0} · turn {1} of {2}', '⚔ Бій: {0} · хід {1} з {2}', '⚔ Fighting {0} · turn {1} of {2}'),
  ('Victory over {0}: +{1} XP, +{2} gold. But the noise drew something else.', 'Перемога ({0}): +{1} досвіду, +{2} золота. Але шум привабив когось іще.', 'Victory over {0}: +{1} XP, +{2} gold. But the noise drew something else.'),
  (', but a first strike never knocks you out', ', але перший удар ніколи не збиває тебе з ніг', ', but a first strike never knocks you out'),
  ('Ambush! It struck first{0}. Fight, or try to flee.', 'Засідка! Монстр ударив першим{0}. Бийся або спробуй утекти.', 'Ambush! It struck first{0}. Fight, or try to flee.'),
  ('{0} has just stepped up: nothing strikes you for the rest of this turn.', '{0} щойно вийшов уперед: до кінця цього ходу тебе ніхто не б''є.', '{0} has just stepped up: nothing strikes you for the rest of this turn.'),
  ('Enemies at your flank strike at {0}% strength every turn; the one in front strikes in full. When the one in front falls, the next steps up.', 'Вороги з флангу щоходу б''ють на {0}% сили; той, що перед тобою, б''є на повну. Коли він падає, вперед виходить наступний.', 'Enemies at your flank strike at {0}% strength every turn; the one in front strikes in full. When the one in front falls, the next steps up.'),
  ('Also in this fight ({0}):', 'Також у цьому бою ({0}):', 'Also in this fight ({0}):'),
  ('The monster you attacked', 'Монстр, на якого ти напав', 'The monster you attacked'),
  ('at your flank · {0}% hits', 'з флангу · б''є на {0}%', 'at your flank · {0}% hits'),
  ('on its way · turn {0}', 'уже біжить · хід {0}', 'on its way · turn {0}'),
  (' · stunned', ' · оглушений', ' · stunned'),
  (' · burning', ' · горить', ' · burning'),
  ('Turn on it: it comes in front of you and strikes in full, while {0} keeps its wounds and strikes from the flank. Free: it does not use your turn.', 'Взятися за нього: він стане перед тобою й битиме на повну, а {0} збереже свої рани й битиме з флангу. Безкоштовно: хід не витрачається.', 'Turn on it: it comes in front of you and strikes in full, while {0} keeps its wounds and strikes from the flank. Free: it does not use your turn.'),
  ('🎯 Target', '🎯 Ціль', '🎯 Target'),
  ('Turn ends', 'Хід закінчується', 'Turn ends'),
  ('Everyone acts, then the monster strikes (it goes for Wardens and defenders more often).', 'Усі діють, потім б''є монстр (частіше він цілить у Вартових і тих, хто захищається).', 'Everyone acts, then the monster strikes (it goes for Wardens and defenders more often).'),
  ('A turn lasts at least {0} s and at most {1} s; when the time runs out, you fight on instinct with your Auto-Battle settings.', 'Хід триває щонайменше {0} с і щонайбільше {1} с; коли час вийде, ти б''єшся інстинктивно за налаштуваннями автобою.', 'A turn lasts at least {0} s and at most {1} s; when the time runs out, you fight on instinct with your Auto-Battle settings.'),
  ('Does not wait', 'Не чекає', 'Does not wait'),
  ('Fights: a turn lasts 30 seconds at most, then your hero acts on instinct with your Auto-Battle settings, also while you are away. Trades wait for you.', 'Бої: хід триває щонайбільше 30 секунд, потім твій герой діє інстинктивно за налаштуваннями автобою, навіть коли тебе немає. Обміни чекають на тебе.', 'Fights: a turn lasts 30 seconds at most, then your hero acts on instinct with your Auto-Battle settings, also while you are away. Trades wait for you.'),
  ('<strong>The turn clock.</strong> Every turn lasts at least <strong>2 seconds</strong> and at most <strong>30 seconds</strong>, in every kind of fight: solo, party, the ring and the battle for a land. The bar above the buttons empties as the turn runs; for the first moments of a turn it says <em>Get ready</em> and the buttons wait. When the 30 seconds run out your hero <strong>fights on instinct</strong> with your Auto-Battle settings for that monster, and the next turn begins. A fight you leave open goes on the same way while you are away, one instinct turn every 30 seconds.', '<strong>Годинник ходу.</strong> Кожен хід триває щонайменше <strong>2 секунди</strong> і щонайбільше <strong>30 секунд</strong> у будь-якому бою: сам на сам, у загоні, на арені й у битві за землю. Смуга над кнопками спорожнюється, поки хід триває; у перші миті ходу вона каже <em>Приготуйся</em>, і кнопки чекають. Коли 30 секунд минуть, твій герой <strong>б''ється інстинктивно</strong> за налаштуваннями автобою для цього монстра, і починається наступний хід. Бій, який ти залишив відкритим, іде так само, поки тебе немає: один інстинктивний хід кожні 30 секунд.', '<strong>The turn clock.</strong> Every turn lasts at least <strong>2 seconds</strong> and at most <strong>30 seconds</strong>, in every kind of fight: solo, party, the ring and the battle for a land. The bar above the buttons empties as the turn runs; for the first moments of a turn it says <em>Get ready</em> and the buttons wait. When the 30 seconds run out your hero <strong>fights on instinct</strong> with your Auto-Battle settings for that monster, and the next turn begins. A fight you leave open goes on the same way while you are away, one instinct turn every 30 seconds.'),
  ('<strong>No knockout before you can act.</strong> An ambusher''s first strike can wound you but never knocks you out, so every fight gives you at least one turn: fight, drink, or flee. When the monster in front of you falls and another steps up, <strong>nothing strikes you for the rest of that turn</strong>.', '<strong>Ніякої поразки, поки ти не діяв.</strong> Перший удар засідника може поранити, але ніколи не збиває тебе з ніг, тож кожен бій дає тобі принаймні один хід: битися, полікуватися чи втекти. Коли монстр перед тобою падає і вперед виходить інший, <strong>до кінця цього ходу тебе ніхто не б''є</strong>.', '<strong>No knockout before you can act.</strong> An ambusher''s first strike can wound you but never knocks you out, so every fight gives you at least one turn: fight, drink, or flee. When the monster in front of you falls and another steps up, <strong>nothing strikes you for the rest of that turn</strong>.'),
  ('<strong>Ambush</strong> chance (level 3 and up): 4%, raised by how far below the ambusher''s level you are and how wounded you are, never above 35%. Its first strike never knocks you out.', 'Шанс <strong>засідки</strong> (з 3 рівня): 4%, більший, що нижчий ти за рівень засідника і що сильніше поранений, але не понад 35%. Його перший удар ніколи не збиває тебе з ніг.', '<strong>Ambush</strong> chance (level 3 and up): 4%, raised by how far below the ambusher''s level you are and how wounded you are, never above 35%. Its first strike never knocks you out.'),
  ('<strong>Help that comes running</strong>: from the 3rd turn of a fight against an ordinary monster or an ambusher (heroes of level 4 and up), each turn there is a 6% chance that another monster of the same place hears the noise and comes to help, its packmates first. The log says so, and it joins at your flank the next turn. At most one comes per fight. It counts as a pack helper: 60% of its health, it pays 60% of its XP and gold on top, and the fight gets 10 more turns.', '<strong>Допомога, що прибігає</strong>: з 3-го ходу бою зі звичайним монстром чи засідником (для героїв від 4 рівня) щоходу є 6% шансу, що інший монстр того самого місця почує шум і прибіжить на допомогу, спершу з його зграї. Журнал бою про це скаже, а наступного ходу він стане з флангу. Щонайбільше один на бій. Він рахується як помічник зграї: 60% свого здоров''я, дає зверху 60% свого досвіду й золота, а бій отримує ще 10 ходів.', '<strong>Help that comes running</strong>: from the 3rd turn of a fight against an ordinary monster or an ambusher (heroes of level 4 and up), each turn there is a 6% chance that another monster of the same place hears the noise and comes to help, its packmates first. The log says so, and it joins at your flank the next turn. At most one comes per fight. It counts as a pack helper: 60% of its health, it pays 60% of its XP and gold on top, and the fight gets 10 more turns.'),
  ('<strong>Choose your target</strong>: every enemy at your flank has a card with its health and a <strong>🎯 Target</strong> button. Turning on it is free and does not use your turn: it comes in front of you and strikes in full, and the one you leave keeps its wounds, stuns and burns and strikes from the flank. The monster you attacked is marked ★; the fight is won when all of them fall.', '<strong>Обери ціль</strong>: кожен ворог з флангу має картку з його здоров''ям і кнопкою <strong>🎯 Ціль</strong>. Узятися за нього безкоштовно й хід не витрачає: він стає перед тобою й б''є на повну, а той, кого ти лишив, зберігає рани, оглушення й опіки та б''є з флангу. Монстр, на якого ти напав, позначений ★; бій виграно, коли впадуть усі.', '<strong>Choose your target</strong>: every enemy at your flank has a card with its health and a <strong>🎯 Target</strong> button. Turning on it is free and does not use your turn: it comes in front of you and strikes in full, and the one you leave keeps its wounds, stuns and burns and strikes from the flank. The monster you attacked is marked ★; the fight is won when all of them fall.'),
  ('<strong>A breath after each kill</strong>: when the one in front falls and the next steps up, nothing strikes you for the rest of that turn.', '<strong>Перепочинок після кожного вбивства</strong>: коли той, що перед тобою, падає і вперед виходить наступний, до кінця цього ходу тебе ніхто не б''є.', '<strong>A breath after each kill</strong>: when the one in front falls and the next steps up, nothing strikes you for the rest of that turn.'),
  ('<strong>Tactics</strong>: kill the one in front quickly, above all a leader, or turn on a wounded helper to thin the flank; Defend on the turns the whole pack is on you; splitters and callers add to the queue mid-fight.', '<strong>Тактика</strong>: швидко вбивай того, хто перед тобою, особливо ватажка, або візьмися за пораненого помічника, щоб зменшити тиск із флангу; захищайся в ходи, коли на тебе йде вся зграя; ті, хто ділиться, і ті, хто кличе, додають ворогів до черги посеред бою.', '<strong>Tactics</strong>: kill the one in front quickly, above all a leader, or turn on a wounded helper to thin the flank; Defend on the turns the whole pack is on you; splitters and callers add to the queue mid-fight.'),
  ('(⚠) are rare monsters you cannot hunt. They find you: when you arrive somewhere, after you win a fight, and between auto fights. They strike first, but that first strike never knocks you out: you always get a turn to fight, heal or flee.', '(⚠) — рідкісні монстри, на яких не можна полювати. Вони самі тебе знаходять: коли ти кудись прибуваєш, після виграного бою і між боями автобою. Вони б''ють першими, але цей перший удар ніколи не збиває тебе з ніг: ти завжди маєш хід, щоб битися, полікуватися чи втекти.', '(⚠) are rare monsters you cannot hunt. They find you: when you arrive somewhere, after you win a fight, and between auto fights. They strike first, but that first strike never knocks you out: you always get a turn to fight, heal or flee.'),
  ('Auto fights follow the same rules as yours, one fight per search (10 to 28 seconds) plus rest. A fight takes <strong>2 seconds a turn</strong>, about as fast as the quickest hand can play; open the Auto-Battle window to watch it turn by turn.', 'Автобої йдуть за тими самими правилами, що й твої: один бій на кожен пошук (від 10 до 28 секунд) плюс відпочинок. Бій триває <strong>2 секунди на хід</strong>, приблизно так швидко, як грає найспритніша рука; відкрий вікно автобою, щоб дивитися бій хід за ходом.', 'Auto fights follow the same rules as yours, one fight per search (10 to 28 seconds) plus rest. A fight takes <strong>2 seconds a turn</strong>, about as fast as the quickest hand can play; open the Auto-Battle window to watch it turn by turn.'),
  ('Each turn every hero acts with their own attacks, skills and belt items. When everyone is done, the monster strikes. Every turn lasts at least 2 and at most 30 seconds, whatever the size of the fight. When the time runs out, anyone who has not acted fights on instinct.', 'Кожного ходу кожен герой діє своїми атаками, уміннями й речами з пояса. Коли всі закінчать, б''є монстр. Кожен хід триває щонайменше 2 і щонайбільше 30 секунд, хоч би яким великим був бій. Коли час вийде, кожен, хто не діяв, б''ється інстинктивно.', 'Each turn every hero acts with their own attacks, skills and belt items. When everyone is done, the monster strikes. Every turn lasts at least 2 and at most 30 seconds, whatever the size of the fight. When the time runs out, anyone who has not acted fights on instinct.'),
  ('You have <strong>30 seconds</strong> for a turn (and at least 2: your first action waits a moment as the turn begins). The clock at the top counts down; the card of the hero whose turn it is glows. When your turn begins the browser tab is renamed <strong>Your turn!</strong> and a phone buzzes briefly.', 'На хід у тебе <strong>30 секунд</strong> (і щонайменше 2: твоя перша дія на початку ходу трохи чекає). Годинник угорі відлічує час; картка героя, чий зараз хід, світиться. Коли починається твій хід, вкладка браузера зветься <strong>Твій хід!</strong>, а телефон коротко вібрує.', 'You have <strong>30 seconds</strong> for a turn (and at least 2: your first action waits a moment as the turn begins). The clock at the top counts down; the card of the hero whose turn it is glows. When your turn begins the browser tab is renamed <strong>Your turn!</strong> and a phone buzzes briefly.'),
  ('<strong>A live battle, played by hand.</strong> When the muster ends, the battle opens on every fighter''s screen as a live turn-based fight, like the ring (see Party & PvP): the quicker move first each round, and on your turn you <strong>pick your target</strong> (tap an enemy card), then attack, use your skills and belt items, defend or wait. Each hero has <strong>30 seconds</strong> a turn (at least 2). Everyone stands in reach, so there is no distance to close. Anyone standing in the land can watch from the siege panel.', '<strong>Жива битва, яку ведуть вручну.</strong> Коли збір закінчується, битва відкривається на екрані кожного бійця як живий покроковий бій, як на арені (див. Загін і PvP): у кожному раунді першим ходить швидший, а у свій хід ти <strong>обираєш ціль</strong> (торкнися картки ворога), потім атакуєш, застосовуєш уміння й речі з пояса, захищаєшся чи чекаєш. Кожен герой має <strong>30 секунд</strong> на хід (щонайменше 2). Усі стоять на відстані удару, тож відстань долати не треба. Хто стоїть на цій землі, може дивитися з панелі облоги.', '<strong>A live battle, played by hand.</strong> When the muster ends, the battle opens on every fighter''s screen as a live turn-based fight, like the ring (see Party & PvP): the quicker move first each round, and on your turn you <strong>pick your target</strong> (tap an enemy card), then attack, use your skills and belt items, defend or wait. Each hero has <strong>30 seconds</strong> a turn (at least 2). Everyone stands in reach, so there is no distance to close. Anyone standing in the land can watch from the siege panel.'),
  ('Group Auto-Battle · fighting{0}', 'Груповий автобій · бій{0}', 'Group Auto-Battle · fighting{0}'),
  ('Auto-Battle · fighting{0}', 'Автобій · бій{0}', 'Auto-Battle · fighting{0}'),
  ('⏱ Get ready…', '⏱ Приготуйся…', '⏱ Get ready…'),
  ('Everyone of both guilds standing in {0} when the countdown ends is called to a live, hand-played battle (30 seconds a turn). Heroes who are away fight on instinct until they come back. No more soldiers can be hired.', 'Кожен з обох гільдій, хто стоїть у {0}, коли закінчиться відлік, іде в живу битву, яку ведуть вручну (30 секунд на хід). Ті, кого немає, б''ються інстинктивно, доки не повернуться. Наймати нових вояків більше не можна.', 'Everyone of both guilds standing in {0} when the countdown ends is called to a live, hand-played battle (30 seconds a turn). Heroes who are away fight on instinct until they come back. No more soldiers can be hired.'),
  ('A turn lasts at least {0} s and at most {1} s. When the time runs out, your hero acts on instinct with your Auto-Battle settings.', 'Хід триває щонайменше {0} с і щонайбільше {1} с. Коли час вийде, твій герой діє інстинктивно за налаштуваннями автобою.', 'A turn lasts at least {0} s and at most {1} s. When the time runs out, your hero acts on instinct with your Auto-Battle settings.'),
  ('⏱ Get ready… {0}s', '⏱ Приготуйся… {0} с', '⏱ Get ready… {0}s'),
  ('Your move', 'Твій хід', 'Your move'),
  (', then instinct', ', потім інстинкт', ', then instinct'),
  ('Steady turns', 'Рівні ходи', 'Steady turns'),
  ('Fix: you could win a fight and at once see a defeat screen. Two things did it. A win can draw an ambusher, and its free first strike could finish a wounded hero before they could act. And when the monster in front fell, the next one of its pack stepped up and struck, with the rest of the pack, in that same turn.', 'Виправлено: можна було виграти бій і одразу побачити екран поразки. Причин було дві. Перемога може привабити засідника, і його вільний перший удар міг добити пораненого героя, перш ніж той устигав діяти. А коли монстр перед тобою падав, наступний з його зграї виходив уперед і бив разом з рештою зграї в тому самому ході.', 'Fix: you could win a fight and at once see a defeat screen. Two things did it. A win can draw an ambusher, and its free first strike could finish a wounded hero before they could act. And when the monster in front fell, the next one of its pack stepped up and struck, with the rest of the pack, in that same turn.'),
  ('An ambusher''s first strike now wounds but never knocks you out: every fight gives you at least one turn to fight, heal or flee. When the monster in front of you falls and the next steps up, nothing strikes you for the rest of that turn. If a win draws an ambusher, the fight window says how the win went before the new fight.', 'Перший удар засідника тепер ранить, але ніколи не збиває тебе з ніг: кожен бій дає принаймні один хід, щоб битися, полікуватися чи втекти. Коли монстр перед тобою падає і вперед виходить наступний, до кінця цього ходу тебе ніхто не б''є. Якщо перемога привабила засідника, вікно бою спершу скаже, як пройшла перемога.', 'An ambusher''s first strike now wounds but never knocks you out: every fight gives you at least one turn to fight, heal or flee. When the monster in front of you falls and the next steps up, nothing strikes you for the rest of that turn. If a win draws an ambusher, the fight window says how the win went before the new fight.'),
  ('A turn clock for every fight. A turn lasts at least 2 seconds and at most 30, in solo fights, party fights, the ring and the battle for a land (party turns were 15 seconds to 2 minutes by size, land battles 60 seconds). A bar above the buttons shows the time left. When it runs out your hero fights on instinct with your Auto-Battle settings, also while you are away, so no fight hangs forever.', 'Годинник ходу в кожному бою. Хід триває щонайменше 2 секунди і щонайбільше 30 — сам на сам, у загоні, на арені й у битві за землю (ходи загону тривали від 15 секунд до 2 хвилин залежно від розміру, битви за землю — 60 секунд). Смуга над кнопками показує, скільки часу лишилося. Коли час вийде, твій герой б''ється інстинктивно за налаштуваннями автобою, навіть коли тебе немає, тож жоден бій не зависає назавжди.', 'A turn clock for every fight. A turn lasts at least 2 seconds and at most 30, in solo fights, party fights, the ring and the battle for a land (party turns were 15 seconds to 2 minutes by size, land battles 60 seconds). A bar above the buttons shows the time left. When it runs out your hero fights on instinct with your Auto-Battle settings, also while you are away, so no fight hangs forever.'),
  ('Auto-Battle fights now take 2 seconds a turn instead of no time at all, a little faster than the quickest hand. The next search starts when the fight is over. Open the Auto-Battle window to watch the fight turn by turn; the bar at the top says Fighting while it lasts. Group Auto-Battle works the same way.', 'Бої автобою тепер тривають 2 секунди на хід замість миті, трохи швидше за найспритнішу руку. Наступний пошук починається, коли бій закінчиться. Відкрий вікно автобою, щоб дивитися бій хід за ходом; поки він триває, смуга вгорі каже «бій». Груповий автобій працює так само.', 'Auto-Battle fights now take 2 seconds a turn instead of no time at all, a little faster than the quickest hand. The next search starts when the fight is over. Open the Auto-Battle window to watch the fight turn by turn; the bar at the top says Fighting while it lasts. Group Auto-Battle works the same way.'),
  ('Monsters come to each other''s aid. From the 3rd turn of a fight against an ordinary monster or an ambusher (heroes of level 4 and up), another monster of the same place may hear the noise and come running to help, packmates first: a 6% chance each turn, at most one per fight. It joins at your flank and pays 60% of its XP and gold on top.', 'Монстри приходять один одному на допомогу. З 3-го ходу бою зі звичайним монстром чи засідником (для героїв від 4 рівня) інший монстр того самого місця може почути шум і прибігти на допомогу, спершу з тієї ж зграї: 6% шансу щоходу, щонайбільше один на бій. Він стає з флангу й дає зверху 60% свого досвіду й золота.', 'Monsters come to each other''s aid. From the 3rd turn of a fight against an ordinary monster or an ambusher (heroes of level 4 and up), another monster of the same place may hear the noise and come running to help, packmates first: a 6% chance each turn, at most one per fight. It joins at your flank and pays 60% of its XP and gold on top.'),
  ('Choose your target: every enemy at your flank now has a card with its health and a 🎯 Target button. Turning on one is free; the one you leave keeps its wounds, stuns and burns and strikes from the flank. The monster you attacked is marked ★.', 'Обери ціль: кожен ворог з флангу тепер має картку з його здоров''ям і кнопку 🎯 Ціль. Узятися за нього безкоштовно; той, кого ти лишив, зберігає рани, оглушення й опіки та б''є з флангу. Монстр, на якого ти напав, позначений ★.', 'Choose your target: every enemy at your flank now has a card with its health and a 🎯 Target button. Turning on one is free; the one you leave keeps its wounds, stuns and burns and strikes from the flank. The monster you attacked is marked ★.'),
  ('Guide: the turn clock, no knockout before you can act, help that comes running and choosing a target.', 'Посібник: годинник ходу, ніякої поразки, поки ти не діяв, допомога, що прибігає, і вибір цілі.', 'Guide: the turn clock, no knockout before you can act, help that comes running and choosing a target.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.22.24 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

with t(k, uk, src) as (values
  ('e_target_in_party', 'У бою загону всі б''ються з тим самим ворогом', 'In a party fight everyone faces the same foe'),
  ('e_target_not_here', 'Він ще не дістався до тебе', 'That one has not reached you yet'),
  ('e_turn_too_soon', 'Хід щойно почався', 'The turn has only just begun'),
  ('l_aid_hears_fight', '{0} (рів. {1}) чує бій і біжить на допомогу. Приєднається наступного ходу.', '{0} (lv {1}) hears the fight and comes running to help. It joins next turn.'),
  ('l_breath_sizes_up', '{0} придивляється до тебе й цього ходу не б''є.', '{0} sizes you up and does not strike this turn.'),
  ('l_time_up_instinct', 'Час вийшов: ти б''єшся інстинктивно.', 'Time is up: you fight on instinct.'),
  ('l_turn_on', 'Ти береш на себе {0}.', 'You turn on {0}.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.22.24 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);


notify pgrst, 'reload schema';
