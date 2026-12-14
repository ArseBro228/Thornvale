-- v0.22.6: monster intents (combat rebalance, part 2 of 2).
--
-- Every monster now shows what it will do this turn (the fight screen reads battles.m_state ->> 'next'; no
-- move means a plain attack), and monsters use a move every 2nd turn instead of every 3rd or 4th.
-- Three new moves make those turns decisions:
--   Guard    it raises its guard: your hits do 40% this turn and it does not attack. Damage over time,
--            buffs, heals and shields are worth it now; big skills are not.
--   Wind-up  it does not attack this turn, then unleashes a blow for 250% next turn. Stun it on the
--            next turn to waste it, or Defend to halve it.
--   Rally    it gathers itself: deal 15% of its health this turn or it heals 15% of its bar.
-- Auto-Battle reads intents: it saves its big skills while the monster guards, defends against an
-- unleashed blow (or stuns it) and bursts into a rally.
-- Re-runnable: the kit change runs once (flag v0226_intents); patches skip themselves when applied.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('guard_take', 0.4, 'Share of your damage that lands while a monster guards'),
  ('unleash_mult', 2.5, 'Strength of the blow after a wind-up'),
  ('rally_break', 0.15, 'Share of its bar you must deal in a rally turn to break it'),
  ('rally_heal', 0.15, 'Share of its bar a monster heals when its rally is not broken')
on conflict (key) do nothing;

insert into public.monster_moves (id, name, blurb, warned, sort)
select v.id, v.name, v.blurb, true, coalesce((select max(sort) from public.monster_moves), 0) + v.n
  from (values
    (1, 'guard', 'Guard', 'Announced as the turn begins. It does not attack, and your hits do only 40% this turn. Damage over time, buffs, heals and shields are worth it now.'),
    (2, 'windup', 'Wind-up', 'Announced as the turn begins. It does not attack this turn, then unleashes a blow for 250% the next. Stun it on that turn to waste it, or Defend to halve it.'),
    (3, 'unleash', 'Unleashed blow', 'The blow after a wind-up: 250% damage. Defend halves it; a stun wastes it.'),
    (4, 'rally', 'Rally', 'Announced as the turn begins. Deal 15% of its health this turn to break it, or it heals 15% of its bar.')) v(n, id, name, blurb)
 where not exists (select 1 from public.monster_moves x where x.id = v.id);

-- ------------------------------------------------------------------------------- kits
do $$
declare h int;
begin
  if exists (select 1 from public.migration_flags where id = 'v0226_intents') then return; end if;
  -- Wind-up for every kit; Guard for about half; Rally for bosses and about a third of the rest.
  update public.monsters m
     set moves = m.moves || array['windup']
               || case when ('x' || substr(md5(m.id), 1, 2))::bit(8)::int % 2 = 0 then array['guard'] else '{}'::text[] end
               || case when m.kind = 'boss' or ('x' || substr(md5(m.id), 3, 2))::bit(8)::int % 3 = 0 then array['rally'] else '{}'::text[] end,
         move_every = least(m.move_every, 2)
   where cardinality(m.moves) > 0;
  update public.monsters m
     set phase2 = jsonb_set(phase2, '{moves}', (phase2 -> 'moves') || '["windup", "rally"]'::jsonb)
   where phase2 ? 'moves' and jsonb_typeof(phase2 -> 'moves') = 'array' and not (phase2 -> 'moves') ? 'windup';
  insert into public.migration_flags (id) values ('v0226_intents');
end $$;

-- ------------------------------------------------------------------------------- planning
-- After a wind-up the next turn is always the unleashed blow.
create or replace function public.m_plan(ms jsonb, p_turn integer) returns jsonb language plpgsql immutable as $$
declare ev int := coalesce((ms ->> 'every')::int, 0); n int := jsonb_array_length(coalesce(ms -> 'moves', '[]'::jsonb));
        mv text; since int;
begin
  if ms is null or ms = '{}'::jsonb then return coalesce(ms, '{}'::jsonb); end if;
  ms := ms - 'next' - 'counter' - 'rally_hp';
  if coalesce((ms ->> 'unleash')::boolean, false) then   /* v0226 */
    ms := (ms - 'unleash') || jsonb_build_object('next', 'unleash');
  elsif ev > 0 and n > 0 and p_turn > 0 and p_turn % ev = 0 then
    mv := ms -> 'moves' ->> (((p_turn / ev) - 1) % n);
    ms := ms || jsonb_build_object('next', mv);
    if mv = 'counter' then ms := ms || jsonb_build_object('counter', true); end if;
  end if;
  if public.ms_has(ms, 'enrage') then
    since := case when ms ? 'p2_turn' then (ms ->> 'p2_turn')::int + 12 else 25 end;
    if p_turn >= since then
      ms := ms || jsonb_build_object('rage', least(2.0, round(0.1 * (p_turn - since + 1), 2)));
    end if;
  end if;
  return ms;
end $$;

-- What the monster had when a rally began.
create or replace function public.m_intent_mark(ms jsonb, hp int) returns jsonb language sql immutable as $$
  select case when ms ->> 'next' = 'rally' then ms || jsonb_build_object('rally_hp', hp) else ms end
$$;
select pg_temp.patch('public.battle_begin_turn(battles)'::regprocedure,
  $a$    b.m_state := public.m_plan(b.m_state, b.turn);$a$,
  $b$    b.m_state := public.m_intent_mark(public.m_plan(b.m_state, b.turn), b.monster_hp);   /* v0226 */$b$);
select pg_temp.patch('public.party_monster_turn(party_fights)'::regprocedure,
  $a$    g.m_state := public.m_plan(g.m_state, g.turn);$a$,
  $b$    g.m_state := public.m_intent_mark(public.m_plan(g.m_state, g.turn), g.monster_hp);   /* v0226 */$b$);

create or replace function public.m_warning(mv text, nm text) returns text language sql immutable as $$
  select case mv
    when 'heavy' then format('%s gathers itself for a crushing blow. Defend!', nm)
    when 'counter' then format('%s drops into a counter stance: every blow you land this turn will be answered. Defend, wait or use your belt.', nm)
    when 'daze' then format('%s winds up a stunning blow. Defend, or lose your next attack!', nm)
    when 'silence' then format('%s draws breath for a sealing shriek. Defend to keep your skills!', nm)
    when 'mana_burn' then format('%s reaches for your mana. Defend to hold on to it!', nm)
    when 'pierce' then format('%s lines up a piercing blow that armor will not stop. Defend!', nm)
    when 'guard' then format('%s raises its guard: your hits do 40%% this turn. Time for buffs, heals and lingering damage.', nm)
    when 'windup' then format('%s winds up a devastating blow. It lands next turn: stun it then, or Defend.', nm)
    when 'unleash' then format('%s unleashes its blow. Defend!', nm)
    when 'rally' then format('%s rallies. Deal 15%% of its health this turn, or it heals.', nm)
    else null end
$$;
create or replace function public.m_heavy_now(b battles) returns boolean language sql immutable as $$
  select (b.monster_heavy is not null and b.turn > 0 and b.turn % b.monster_heavy = 0)
      or coalesce(b.m_state ->> 'next', '') in ('heavy', 'daze', 'pierce', 'unleash')
$$;

-- ------------------------------------------------------------------------------- the moves
-- Guard: your hits land at 40% (damage over time is not a hit and lands in full).
select pg_temp.patch('public.battle_hit_v0170(battles,numeric,boolean,text,text)'::regprocedure,
  $a$  if public.ms_has(ms, 'shell') and$a$,
  $b$  if ms ->> 'next' = 'guard' then   /* v0226 */
    dmg := greatest(1, round(dmg * public.ct('guard_take')))::int;
    note := note || ' (it is guarding)';
  end if;
  if public.ms_has(ms, 'shell') and$b$);

select pg_temp.patch('public.battle_monster_strike_v0170(battles)'::regprocedure,
  $a$  elsif mv = 'mend' and b.monster_hp < b.monster_max_hp then$a$,
  $b$  elsif mv = 'guard' then   /* v0226 intents */
    b.log := b.log || (public.log_ev(b.turn, 'monster', 'l_holds_its_guard', jsonb_build_array(nm), format('%s holds its guard.', nm)));
  elsif mv = 'windup' then
    ms := ms || jsonb_build_object('unleash', true);
    b.log := b.log || (public.log_ev(b.turn, 'monster', 'l_draws_back_for_blow', jsonb_build_array(nm), format('%s draws back for a terrible blow.', nm)));
  elsif mv = 'rally' then
    if coalesce((ms ->> 'rally_hp')::int, b.monster_hp) - b.monster_hp >= b.monster_max_hp * public.ct('rally_break') then
      b.log := b.log || (public.log_ev(b.turn, 'monster', 'l_rally_broken', jsonb_build_array(nm), format('You break the rally: %s staggers.', nm)));
    else
      heal := least(b.monster_max_hp - b.monster_hp, greatest(1, round(b.monster_max_hp * public.ct('rally_heal'))))::int;
      b.monster_hp := b.monster_hp + heal;
      b.log := b.log || (public.log_ev(b.turn, 'monster', 'l_rallies_recovers', jsonb_build_array(nm, heal), format('%s rallies and recovers %s HP.', nm, heal)));
    end if;
  elsif mv = 'mend' and b.monster_hp < b.monster_max_hp then$b$);
select pg_temp.patch('public.battle_monster_strike_v0170(battles)'::regprocedure,
  $a$    elsif mv = 'pierce' then$a$,
  $b$    elsif mv = 'unleash' then mult := public.ct('unleash_mult'); verb := 'unleashes its blow on';   /* v0226 */
    elsif mv = 'pierce' then$b$);

-- A stun on the unleash turn wastes the blow (the stunned branch never strikes); a stun in the wind-up
-- turn leaves the blow coming, so the flag is kept.

-- ------------------------------------------------------------------------------- Auto-Battle
-- Reads the monster's intent: no big skills into a guard, Defend (or stun) an unleashed blow.
create or replace function public.battle_autoplay(b battles, s jsonb) returns battles language plpgsql security definer set search_path = public as $$
declare pct numeric; act text; steps int := 0; sid text; nx text;
        k_dmg boolean := false; k_def boolean := false;   -- the picked skill: plain damage / guard or stun
begin
  while b.status = 'active' and steps < 400 loop
    steps := steps + 1;
    pct := b.hero_hp * 100.0 / b.hero_max_hp;
    nx := coalesce(b.m_state ->> 'next', '');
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
    if (s ->> 'flee_below')::int > 0 and pct < (s ->> 'flee_below')::int then act := 'flee';
    elsif (s ->> 'heal_below')::int > 0 and pct < (s ->> 'heal_below')::int and b.bandages > 0 then act := 'bandage';
    elsif (s ->> 'skill')::boolean and b.potions > 0 and b.max_mana > 0
          and b.mana * 100.0 / b.max_mana < 30 and coalesce((b.h_state ->> 'reserve')::int, 0) = 0 then act := 'potion';   /* v0226: reserve first */
    elsif nx = 'guard' and k_dmg then act := 'attack';   /* v0226: no big skill into a guard */
    elsif public.m_heavy_now(b) and b.swings_left = b.swings_total and not b.guarding and b.shield < b.hero_max_hp * 0.25
          and not k_def then act := 'guard';
    elsif sid is not null then act := 'skill:' || sid;
    else act := 'attack';
    end if;
    b := public.battle_act(b, act);
  end loop;
  return b;
end $$;

-- ------------------------------------------------------------------------------- coded warnings
-- The warning as the turn begins now carries a code, so the client can show it in any language.
create or replace function public.m_warn_ev(t int, mv text, nm text) returns jsonb language sql immutable as $$
  select case mv
    when 'heavy' then public.log_ev(t, 'monster', 'l_w_heavy', jsonb_build_array(nm), format('%s gathers itself for a crushing blow. Defend!', nm))
    when 'counter' then public.log_ev(t, 'monster', 'l_w_counter', jsonb_build_array(nm), format('%s drops into a counter stance: every blow you land this turn will be answered. Defend, wait or use your belt.', nm))
    when 'daze' then public.log_ev(t, 'monster', 'l_w_daze', jsonb_build_array(nm), format('%s winds up a stunning blow. Defend, or lose your next attack!', nm))
    when 'silence' then public.log_ev(t, 'monster', 'l_w_silence', jsonb_build_array(nm), format('%s draws breath for a sealing shriek. Defend to keep your skills!', nm))
    when 'mana_burn' then public.log_ev(t, 'monster', 'l_w_mana_burn', jsonb_build_array(nm), format('%s reaches for your mana. Defend to hold on to it!', nm))
    when 'pierce' then public.log_ev(t, 'monster', 'l_w_pierce', jsonb_build_array(nm), format('%s lines up a piercing blow that armor will not stop. Defend!', nm))
    when 'guard' then public.log_ev(t, 'monster', 'l_w_guard', jsonb_build_array(nm), format('%s raises its guard: your hits do 40%% this turn. Time for buffs, heals and lingering damage.', nm))
    when 'windup' then public.log_ev(t, 'monster', 'l_w_windup', jsonb_build_array(nm), format('%s winds up a devastating blow. It lands next turn: stun it then, or Defend.', nm))
    when 'unleash' then public.log_ev(t, 'monster', 'l_w_unleash', jsonb_build_array(nm), format('%s unleashes its blow. Defend!', nm))
    when 'rally' then public.log_ev(t, 'monster', 'l_w_rally', jsonb_build_array(nm), format('%s rallies. Deal 15%% of its health this turn, or it heals.', nm))
    else '[]'::jsonb end
$$;
select pg_temp.patch('public.battle_begin_turn(battles)'::regprocedure,
  $a$      if w is not null then b.log := b.log || public.log_entry(b.turn, 'monster', w); end if;$a$,
  $b$      if w is not null then b.log := b.log || public.m_warn_ev(b.turn, b.m_state ->> 'next', public.mthe(b)); end if;   /* v0226 coded */$b$);
select pg_temp.patch('public.party_monster_turn(party_fights)'::regprocedure,
  $a$      if w is not null then g.log := g.log || public.log_entry(g.turn, 'monster', w); end if;$a$,
  $b$      if w is not null then g.log := g.log || public.m_warn_ev(g.turn, g.m_state ->> 'next', nm); end if;   /* v0226 coded */$b$);
