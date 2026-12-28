-- 0346: a fight costs the server less, and answers as before.
--   A blow by hand went through up to nine layers, one for every class that came later, and each of them carried the whole fight along: the sheet of the hero, every line that was ever
--   said. The answer was made three times over (a row, a json, a jsonb, a json, its parts), and what a skill does was worked out for all twelve of them to use one.
-- Nothing here changes a rule, a number or the order of the dice: `npm run test:golden` and tests/db/lighter_blows.test.mjs compare it with the way it was.
-- One transaction, may be run again, no row of a player is touched.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. The answer to a blow: from the row to the parts, without a stop in between
-- ------------------------------------------------------------------------------------------------

-- What play_parts() says of a fight, for a fight alone: which fields are large is known here, so nothing has to be taken apart to find that out.
-- p_from: the log begins with this line (the player has the ones before it). tests/db/lighter_blows.test.mjs compares the two at every step of a fight.
create or replace function public.fight_parts(b public.battles, p_from int, p_held jsonb) returns json
 language plpgsql stable set search_path to 'public' as $$
declare s public.battles := b; p jsonb; c json; x json;
begin
  if jsonb_typeof(p_held) is distinct from 'object' or length(p_held::text) > 60000 then
    return public.play_parts((to_jsonb(b) || case when p_from is null then '{}'::jsonb else jsonb_build_object('log_from', p_from) end)::json, p_held);
  end if;
  s.hero := null; s.log := null; s.skill_cds := null; s.m_res := null; s.pets := null; s.m_state := null; s.h_state := null; s.variant := null;
  p := to_jsonb(s) || case when p_from is null then '{}'::jsonb else jsonb_build_object('log_from', p_from) end;
  select json_object_agg(z.k, z.o), (select json_agg(k) from jsonb_object_keys(p_held) k where not p ? k) into c, x from (
    -- numbers, yes or no, short texts: as they are
    select e.key k, case when e.long then json_build_array(left(encode(decode(md5(e.value::text), 'hex'), 'base64'), 7), e.value) else e.value::json end o
      from (select j.key, j.value, jsonb_typeof(j.value) = 'string' and length(j.value::text) > 42 long from jsonb_each(p) j) e
     where e.key not in ('hero', 'log', 'skill_cds', 'm_res', 'pets', 'm_state', 'h_state', 'variant')
       and case when e.long then left(p_held ->> e.key, 7) is distinct from left(encode(decode(md5(e.value::text), 'hex'), 'base64'), 7) else p_held -> e.key -> 0 is distinct from e.value end
    union all
    -- the large ones: as a whole, or what changed in them when the player held them before
    select f.k, case when f.v is null then 'null'::json
                     when f.had is null or length(f.t) <= 160 then json_build_array(f.h, f.v)
                     when jsonb_typeof(f.v) = 'object' then (
                       select json_build_array(f.h, coalesce(json_agg(json_build_array(q.p, q.h, q.value) order by q.n) filter (where q.h <> all (o.l)), '[]'),
                                               coalesce((select json_agg(g - 1 order by g) from unnest(o.l) with ordinality u(h, g) where u.h <> all (array_agg(q.h))), '[]'), count(*))
                         from (select '.' || d.key p, d.value, d.n, left(encode(decode(md5('.' || d.key || '=' || d.value::text), 'hex'), 'base64'), 7) h from jsonb_each(f.v) with ordinality d(key, value, n)) q)
                     when f.v -> 0 ? 'id' then public.play_parts(json_build_object(f.k, f.v), jsonb_build_object(f.k, f.had)) -> 'c' -> f.k
                     else json_build_array(f.h, f.v) end
      from (select y.k, y.v, y.t, y.h, case when jsonb_typeof(p_held -> y.k) = 'string' then p_held ->> y.k end had
              from (select w.k, w.v, w.t, left(encode(decode(md5(w.t), 'hex'), 'base64'), 7) h
                      from (select a.k, a.v, a.v::text t from (values ('hero', b.hero), ('log', b.log), ('skill_cds', b.skill_cds), ('m_res', b.m_res), ('pets', b.pets), ('m_state', b.m_state), ('h_state', b.h_state), ('variant', b.variant)) a(k, v)) w) y) f
      cross join lateral (select array(select substr(f.had, 8 + g * 7, 7) from generate_series(0, length(f.had) / 7 - 2) g) l) o
     where case when f.v is null then p_held -> f.k -> 0 is distinct from 'null'::jsonb else left(f.had, 7) is distinct from f.h end) z;
  if c is null and x is null then return '{"u":1}'::json; end if;
  return ('{"c":' || coalesce(c::text, '{}') || case when x is not null then ',"x":' || x::text else '' end || '}')::json;
end $$;
revoke all on function public.fight_parts(public.battles, int, jsonb) from public, anon, authenticated;

create or replace function public.fight_action(p_action text, p_since int default null, p_battle bigint default null, p_held jsonb default null) returns json
 language plpgsql security definer set search_path to 'public' as $$
declare b public.battles := public.fight_step(p_action); n int;
begin
  if b.id = p_battle and b.group_id is null and p_since between 0 and jsonb_array_length(b.log) then   -- only the lines the player does not have yet
    n := p_since; b.log := jsonb_path_query_array(b.log, '$[$n to last]', jsonb_build_object('n', n));
  end if;
  if p_held is not null then return public.fight_parts(b, n, p_held); end if;
  return (to_jsonb(b) || case when n is null then '{}'::jsonb else jsonb_build_object('log_from', n) end)::json;
end $$;
-- ------------------------------------------------------------------------------------------------
-- 2. One step of a fight: the row is read once and written once, and only what changed goes through the layers
-- ------------------------------------------------------------------------------------------------

-- The body of fight_action(): one step of the caller's fight, and the fight as it is after it.
create or replace function public.fight_step(p_action text) returns public.battles
 language plpgsql security definer set search_path to 'public' as $$
declare c public.characters; b public.battles; amb text; gid bigint; g public.party_fights; t0 int; past jsonb;
        mn interval := make_interval(secs => public.ct('turn_min')) - interval '300 milliseconds';
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into b from public.battles where character_id = c.id and status = 'active' and group_id is null for update;
  if b.id is null then
    select group_id into gid from public.battles where character_id = c.id and status = 'active';
    if gid is null then raise exception 'You are not in a fight' using detail = public.err_ev('e_are_not_in_fight', '[]'::jsonb); end if;
    -- Lock order for party fights: the shared row first, then hero rows.
    select * into g from public.party_fights where id = gid for update;
    select * into b from public.battles where character_id = c.id and status = 'active' for update;
    if b.id is null or b.group_id is distinct from gid then raise exception 'You are not in a fight' using detail = public.err_ev('e_are_not_in_fight', '[]'::jsonb); end if;
    t0 := g.turn;
    if g.status = 'active' and g.turn_ends_at <= now() then
      g := public.party_catch_up(g);   /* v0408 */
      select * into b from public.battles where id = b.id;
    elsif p_action <> 'tick' and p_action not like 'swear:%' /* v0352 */ and p_action <> 'swap' /* v0353 */ and not public.act_free(p_action) /* v0354 */ and g.status = 'active' and b.status = 'active' and b.swings_left = b.swings_total
          and now() < g.turn_ends_at - make_interval(secs => public.ct('turn_max')) + mn then   /* v02224 turn clock */
      raise exception 'The turn has only just begun' using detail = public.err_ev('e_turn_too_soon', '[]'::jsonb);
    end if;
    if p_action <> 'tick' and b.h_state ? 'away' then   /* v0408: back again */
      update public.battles set h_state = h_state - 'away' where id = b.id returning * into b;
    end if;
    if p_action <> 'tick' and g.status = 'active' and b.status = 'active' and g.turn = t0 /* v0408: a click that comes too late is not the next turn's */ then
      g := public.party_hero_act(g, b, p_action);
      g := public.party_after_action(g);
    end if;
    perform public.party_fight_save(g);
    select * into b from public.battles where id = b.id;
    return b;
  end if;

  -- What was said before waits here: no layer looks further back than its own lines, and every one of them would carry it along.
  -- The three states are unpacked once (`|| '{}'` does no more than that), not at every look at one of their numbers.
  past := b.log || '[]'::jsonb; b.log := '[]'; b.hero := b.hero || '{}'::jsonb; b.m_state := b.m_state || '{}'::jsonb; b.h_state := b.h_state || '{}'::jsonb;
  -- v02224: a turn left past its time was played on instinct; the click that arrives late is not used.
  t0 := b.turn;
  b := public.battle_overdue(b);
  if b.turn = t0 and b.status = 'active' and p_action <> 'tick' then
    if p_action not like 'target:%' and p_action not like 'swear:%' /* v0352 */ and p_action <> 'swap' /* v0353 */ and not public.act_free(p_action) /* v0354 */ and b.swings_left = b.swings_total and now() < b.turn_at + mn then
      raise exception 'The turn has only just begun' using detail = public.err_ev('e_turn_too_soon', '[]'::jsonb);
    end if;
    b := public.battle_act(b, p_action);
    if b.turn <> t0 then b.turn_at := now(); end if;   -- the next turn's clock starts now (and goes back in the answer)
    if b.status <> 'active' then
      b.log := past || b.log;
      b := public.battle_conclude(b);
      -- A fresh kill draws attention. Its first strike can no longer knock you out (battle_new).
      if b.status = 'won' and b.kind <> 'boss' and not b.ambush then
        amb := public.ambush_pick(c.id, c.location, b.hero_hp::numeric / b.hero_max_hp);
        if amb is not null then
          update public.characters set action = 'fight', action_zone = c.location where id = c.id;
          perform public.battle_new(c.id, amb, 'manual', now(), true);
        end if;
      end if;
      return b;
    end if;
  end if;
  b.log := past || b.log;
  if b.status = 'active' then
    perform public.battle_save(b);
  else
    b := public.battle_conclude(b);
  end if;
  return b;
end $$;
revoke all on function public.fight_step(text) from public, anon, authenticated;

-- A replay carries the lines of a turn, not those of the whole fight.
create or replace function public.battle_autoplay(b public.battles, s jsonb) returns public.battles
 language plpgsql set search_path to 'public' as $$
declare steps int := 0; past jsonb := b.log;
begin
  while b.status = 'active' and steps < 400 loop
    steps := steps + 1; b.log := '[]';
    b := public.battle_act(b, public.battle_auto_pick(b, s));
    past := past || b.log;
  end loop;
  b.log := past;
  return b;
end $$;

-- In the middle of a fight neither its state nor its end is named, so what happens at the end (seventeen triggers) is not asked at every blow.
create or replace function public.battle_save(b public.battles) returns void
 language plpgsql security definer set search_path to 'public' as $$
#variable_conflict use_column
begin
  if b.status = 'active' and b.ended_at is null then
    update public.battles x set
      turn = b.turn, hero_hp = b.hero_hp, monster_hp = b.monster_hp, monster_max_hp = b.monster_max_hp,
      swings_left = b.swings_left, swings_total = b.swings_total, speed_meter = b.speed_meter,
      skill_cd = b.skill_cd, skill_cds = b.skill_cds, bandages = b.bandages, guarding = b.guarding,
      stunned = b.stunned, m_weak_turns = b.m_weak_turns, m_weak_pct = b.m_weak_pct,
      mana = b.mana, shield = b.shield, dot_dmg = b.dot_dmg, dot_turns = b.dot_turns, dot_type = b.dot_type,
      log = b.log, hits = b.hits, crits = b.crits, dmg_dealt = b.dmg_dealt, dmg_taken = b.dmg_taken,
      best_hit = b.best_hit, xp = b.xp, gold = b.gold, loot_item = b.loot_item,
      pets = coalesce(b.pets, '[]'::jsonb), distance = b.distance, turn_at = b.turn_at, potions = b.potions,
      hero = case when x.hero is distinct from b.hero then b.hero else x.hero end,
      m_state = case when x.m_state is distinct from coalesce(b.m_state, '{}'::jsonb) then coalesce(b.m_state, '{}'::jsonb) else x.m_state end,
      h_state = case when x.h_state is distinct from coalesce(b.h_state, '{}'::jsonb) then coalesce(b.h_state, '{}'::jsonb) else x.h_state end,
      monster_name = b.monster_name, monster_level = b.monster_level, monster_atk = b.monster_atk,
      m_dmg_type = b.m_dmg_type, m_res = b.m_res, monster_heavy = b.monster_heavy
    where x.id = b.id and x.status = 'active' and x.ended_at is null;
    if found then return; end if;
  end if;
  update public.battles x set
    status = b.status, turn = b.turn, hero_hp = b.hero_hp, monster_hp = b.monster_hp, monster_max_hp = b.monster_max_hp,
    swings_left = b.swings_left, swings_total = b.swings_total, speed_meter = b.speed_meter,
    skill_cd = b.skill_cd, skill_cds = b.skill_cds, bandages = b.bandages, guarding = b.guarding,
    stunned = b.stunned, m_weak_turns = b.m_weak_turns, m_weak_pct = b.m_weak_pct,
    mana = b.mana, shield = b.shield, dot_dmg = b.dot_dmg, dot_turns = b.dot_turns, dot_type = b.dot_type,
    log = b.log, hits = b.hits, crits = b.crits, dmg_dealt = b.dmg_dealt, dmg_taken = b.dmg_taken,
    best_hit = b.best_hit, xp = b.xp, gold = b.gold, loot_item = b.loot_item, ended_at = b.ended_at,
    pets = coalesce(b.pets, '[]'::jsonb), distance = b.distance, turn_at = b.turn_at, potions = b.potions,
    -- the big ones keep their stored form when nothing changed
    hero = case when x.hero is distinct from b.hero then b.hero else x.hero end,
    m_state = case when x.m_state is distinct from coalesce(b.m_state, '{}'::jsonb) then coalesce(b.m_state, '{}'::jsonb) else x.m_state end,
    h_state = case when x.h_state is distinct from coalesce(b.h_state, '{}'::jsonb) then coalesce(b.h_state, '{}'::jsonb) else x.h_state end,
    -- the next of a pack steps up
    monster_name = b.monster_name, monster_level = b.monster_level, monster_atk = b.monster_atk,
    m_dmg_type = b.m_dmg_type, m_res = b.m_res, monster_heavy = b.monster_heavy
  where x.id = b.id;
end $$;
-- ------------------------------------------------------------------------------------------------
-- 3. Asked only when it counts, and small things that were planned anew at every call
-- ------------------------------------------------------------------------------------------------

-- One skill as this hero has it now: what battle_skills() says of it, without the others.
create or replace function public.battle_skill(b public.battles, p_id text) returns public.skills
 language plpgsql stable security definer set search_path to 'public' as $$
#variable_conflict use_column
declare r public.skills; lv int := (b.hero ->> 'level')::int;
begin
  if current_setting('tv.cs_on', true) = '1' then   -- a replay has the list already
    select s.* into r from public.battle_skills(b) s where s.id = p_id; return r;
  end if;
  select u.* into r from (select x.sigils from public.character_skills x where x.character_id = b.character_id and x.skill_id = p_id and x.equipped
            union all select '{}' from public.skills k where k.id = p_id and k.scope = 'kit' and k.class = b.hero ->> 'class') cs
    join public.skills s on s.id = p_id
    join public.characters c on c.id = b.character_id
    cross join lateral public.skill_sigiled(public.skill_written(b.character_id, s, coalesce(lv, c.level)), cs.sigils,
                                            case when cardinality(cs.sigils) > 0 then public.sigils_owned(b.character_id) end, coalesce(lv, c.level)) k
    cross join lateral public.skill_ruled(k, public.hero_rules(b.character_id)) x
    cross join lateral public.skill_tune(x, b.hero -> 'web' -> 'w') u
   where public.skill_open(c, s) and s.min_level <= coalesce(lv, 1) limit 1;
  return r;
end $$;
revoke all on function public.battle_skill(public.battles, text) from public, anon, authenticated;

-- Which of the hero's passives bring a rule: asked at every skill, and there are ten such passives in all, not the hundred the hero has.
create index if not exists perks_rules on public.perks (id) where rule_key is not null;
create index if not exists perks_sigils on public.perks (id) where sigil is not null;

-- Plain expressions instead of queries that were planned anew at every call: these three are built into whoever asks.
create or replace function public.b_summons(b public.battles) returns int language sql immutable as $$
  select jsonb_array_length(jsonb_path_query_array(coalesce(b.pets, '[]'::jsonb), '$[*] ? (@.kind == "summon")'))
$$;
create or replace function public.m_stepped(ms jsonb, p_turn int) returns boolean language sql immutable as $$
  select public.m_breath(ms, p_turn) and coalesce((ms ->> 'fresh_in')::boolean, false)
$$;
alter function public.m_stepped(jsonb, int) reset all;

-- The part of a blow that reaches the hero. It reads combat_tune, so as a function in sql it was planned at every blow.
create or replace function public.cm_taken(cm jsonb) returns numeric language plpgsql stable as $$
declare k text := cm ->> 'k'; f text := cm ->> 'form'; x numeric := coalesce((cm ->> 'fs')::numeric, 1);
begin
  if cm ? 'um' then x := x * greatest(0.5, 1 - (public.ct('red_soft') + public.cm_x(cm, 'red:soft')) * public.cm_i(cm, 'um'));   /* v0359 */
  elsif cm ? 'wa' then x := x * public.tide_calm(cm);   /* v0358 */
  elsif cm ? 'gh' then x := x * public.ct('ghost_ring_taken');   /* v0357: only the ring asks this of somebody outside */
  elsif cm ? 'oh' then x := x * (case when cm ->> 'a' = 'n' or public.cm_i(cm, 'sd') > 0 then greatest(0.5, 1 - (cm ->> 'nn')::numeric) else 1 end) * (case when public.cm_i(cm, 'sd') > 0 then 0.5 else 1 end);   /* v0353 */
  elsif k = 'vow' and cm ? 'ob' then x := x * greatest(0.5, 1 - (0.01 + public.cm_x(cm, 'oath:calm')) * public.cm_i(cm, 'n') * case when public.cm_i(cm, 'sw') > 0 then 2 else 1 end);   /* v0352 */
  elsif k = 'likeness' or k = 'grit' then x := x * (1 - 0.03 * public.cm_i(cm, 'n'));   /* v0350 */
  end if;
  if f is null or f = 'human' then return x; end if;
  return x * case f when 'bear' then 0.75 when 'wolf' then 1.1 when 'tree' then 0.85 else 1 end;
end $$;

-- Healing power is only asked for when the skill heals or shields; whether the hero wears the Crown of Thorns only when there are thorns.
select pg_temp.patch('public.battle_use_skill_v0188(public.battles, public.skills)', $a$  hp := public.perk_bonus(b.character_id, 'heal_power') + (hm - 1);$a$,
 $b$  hp := case when sk.heal_pct > 0 or sk.shield_pct > 0 then public.perk_bonus(b.character_id, 'heal_power') else 0 end + (hm - 1);   /* v0346: nothing else asks for it */$b$);
select pg_temp.patch('public.battle_monster_strike_v0170(public.battles)', $a$        refl := round(least(1e9, case when public.has_crown_of_thorns(b.character_id) then raw else taken end$a$,
 $b$        refl := round(least(1e9, case when public.hn(b, 'thorns') > 0 /* v0346 */ and public.has_crown_of_thorns(b.character_id) then raw else taken end$b$);

-- Only the new lines are looked at for a dodge.
select pg_temp.patch('public.answer_after(public.battles, integer, integer)', $a$tr text[] := '{}'; low boolean;$a$, $b$tr text[] := '{}'; low boolean; dodge boolean;$b$);
select pg_temp.patch('public.answer_after(public.battles, integer, integer)', $a$  if b.hero -> 'web' ? 'w' and exists (select 1 from jsonb_array_elements(b.log) with ordinality e(x, i) where e.i > n0 and e.x ->> 'k' in ('l_attacks_dodge', 'l_lunges_from_flank_dodge')) then$a$,
 $b$  dodge := jsonb_path_exists(b.log, '$[$n to last] ? (@.k == "l_attacks_dodge" || @.k == "l_lunges_from_flank_dodge")', jsonb_build_object('n', n0));   /* v0346 */
  if dodge and b.hero -> 'web' ? 'w' then$b$);
select pg_temp.patch('public.answer_after(public.battles, integer, integer)', $a$  if exists (select 1 from jsonb_array_elements(b.log) with ordinality e(x, i) where e.i > n0 and e.x ->> 'k' in ('l_attacks_dodge', 'l_lunges_from_flank_dodge')) then$a$,
 $b$  if dodge then   -- what the evasion itself says is no dodge$b$);
