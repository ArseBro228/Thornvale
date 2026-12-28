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

-- In the middle of a fight neither its state nor its end is named, so what belongs to the end (sixteen triggers) is not asked at every blow.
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

-- Its work is done by fight_step() now.
drop function if exists public.fight_action_v0177(text);
-- ------------------------------------------------------------------------------------------------
-- 3. Asked only when it counts, and small things that were planned anew at every call
-- ------------------------------------------------------------------------------------------------

-- One skill as this hero has it now: what battle_skills() says of it, without the others.
create or replace function public.battle_skill(b public.battles, p_id text) returns public.skills
 language plpgsql stable security definer set search_path to 'public' as $$
declare r public.skills; lv int := (b.hero ->> 'level')::int; sg text[]; hl int; may boolean; rules text[];
begin
  if current_setting('tv.cs_on', true) = '1' then   -- a replay has the list already
    select s.* into r from public.battle_skills(b) s where s.id = p_id; return r;
  end if;
  select s.* into r from public.skills s where s.id = p_id;
  select x.sigils into sg from public.character_skills x where x.character_id = b.character_id and x.skill_id = p_id and x.equipped;
  if not found and r.scope = 'kit' and r.class = b.hero ->> 'class' then sg := '{}'; elsif not found then return null; end if;
  select c.level, public.skill_open(c, r) into hl, may from public.characters c where c.id = b.character_id;
  if may is not true or r.min_level > coalesce(lv, 1) then return null; end if;
  -- step by step, as in battle_skills(): one statement with all steps side by side kept 0.6 MB in every connection, this keeps half of it
  hl := coalesce(lv, hl); rules := public.hero_rules(b.character_id);
  r := public.skill_written(b.character_id, r, hl);
  r := public.skill_sigiled(r, sg, case when cardinality(sg) > 0 then public.sigils_owned(b.character_id) end, hl);
  r := public.skill_ruled(r, rules);
  return public.skill_tune(r, b.hero -> 'web' -> 'w');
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
-- ------------------------------------------------------------------------------------------------
-- 4. One way through a blow: whose class it is is asked once, in front
-- ------------------------------------------------------------------------------------------------

-- What a hero does with a turn. Five classes do something of their own first; what all have in common begins with battle_act_v0354().
create or replace function public.battle_act(b public.battles, act text) returns public.battles
 language plpgsql security definer set search_path to 'public' as $$
declare k text := b.hero ->> 'class';
begin
  if k = 'unwritten' then
    if b.status <> 'active' or public.b_cm(b) is null or act like 'target:%' then return public.battle_act_v0354(b, act); end if;
    if act like 'rewrite:%' then return public.page_rewrite(b, substr(act, 9)); end if;
    if act in ('skill:refrain', 'skill:strike_it_out') then return public.page_kit(b, substr(act, 7)); end if;
    if b.mode = 'auto' and act not like '%@%' and act <> 'flee' then
      b := public.page_instinct(b);
      if b.status <> 'active' then return b; end if;
    end if;
    return public.battle_act_v0354(b, act);
  end if;
  return case k when 'tidecaller' then public.battle_act_v0358(b, act) when 'deathless' then public.battle_act_v0357(b, act)
                when 'augur' then public.battle_act_v0356(b, act) when 'hourkeeper' then public.battle_act_v0355(b, act) else public.battle_act_v0354(b, act) end;
end $$;

select pg_temp.patch('public.battle_act_v0358(public.battles, text)', $a$public.battle_act_v0357(b, act)$a$, $b$public.battle_act_v0354(b, act)$b$);
select pg_temp.patch('public.battle_act_v0357(public.battles, text)', $a$public.battle_act_v0356(b, act)$a$, $b$public.battle_act_v0354(b, act)$b$);
select pg_temp.patch('public.battle_act_v0356(public.battles, text)', $a$public.battle_act_v0355(b, act)$a$, $b$public.battle_act_v0354(b, act)$b$);
-- The twinsoul and the oathsworn come after the plan and the focus of a marshal, as before; everybody else goes straight on.
select pg_temp.patch('public.battle_act_v0354(public.battles, text)', $a$  b := public.battle_act_v0353(b, act);$a$, $b$  if b.hero ->> 'class' = 'twinsoul' then b := public.battle_act_v0353(b, act);
  elsif b.hero ->> 'class' = 'oathsworn' then b := public.battle_act_v0352(b, act);
  elsif act like 'swear:%' then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb);
  else b := public.battle_act_v0351(b, act); end if;$b$);
select pg_temp.patch('public.battle_act_v0354(public.battles, text)', $a$    b := public.order_act(b, act);$a$, $b$    -- What belongs to the augur and the hourkeeper has been answered before.
    if act ~ '^(omen:|back:|call$|skill:(it_is_written|double_or_nothing|another_three|stop_the_clock|borrow_a_turn|paid_in_sand)$)' then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
    b := public.order_act(b, act);$b$);
select pg_temp.patch('public.battle_act_v0351(public.battles, text)', $a$  return public.battle_act_core(b, act);$a$, $b$  if act in ('attack', 'guard', 'defend') then return public.battle_act_core(b, act); end if;
  return public.battle_act_core_v0170(b, act);$b$);

-- One skill is asked for by its name.
select pg_temp.patch('public.battle_act_core_v0170(public.battles, text)', $a$select * into sk from public.battle_skills(b) s where s.id = sid;$a$, $b$sk := public.battle_skill(b, sid);$b$);
select pg_temp.patch('public.battle_act_v0352(public.battles, text)', $a$select * into sk from public.battle_skills(b) s where s.id = substr(act, 7);$a$, $b$sk := public.battle_skill(b, substr(act, 7));$b$);
select pg_temp.patch('public.battle_act_v0353(public.battles, text)', $a$select * into sk from public.battle_skills(b) s where s.id = substr(act, 7);$a$, $b$sk := public.battle_skill(b, substr(act, 7));$b$);
select pg_temp.patch('public.battle_act_v0354(public.battles, text)', $a$select * into sk from public.battle_skills(b) s where s.id = substr(act, 7);$a$, $b$sk := public.battle_skill(b, substr(act, 7));$b$);
select pg_temp.patch('public.battle_act_v0356(public.battles, text)', $a$select * into s from public.battle_skills(b) x where x.id = cid;$a$, $b$s := public.battle_skill(b, cid);$b$);
select pg_temp.patch('public.battle_act_v0357(public.battles, text)', $a$select * into s from public.battle_skills(b) x where x.id = split_part(substr(act, 7), '@', 1);$a$, $b$s := public.battle_skill(b, split_part(substr(act, 7), '@', 1));$b$);
select pg_temp.patch('public.ghost_kit(public.battles, text)', $a$select * into s from public.battle_skills(b) k where k.id = p_id;$a$, $b$s := public.battle_skill(b, p_id);$b$);
select pg_temp.patch('public.hour_act(public.battles, text)', $a$select * into s from public.battle_skills(b) x where x.id = substr(act, 7);$a$, $b$s := public.battle_skill(b, substr(act, 7));$b$);
select pg_temp.patch('public.oath_word(public.battles)', $a$select * into s from public.battle_skills(b) k where k.id = 'my_word';$a$, $b$s := public.battle_skill(b, 'my_word');$b$);
select pg_temp.patch('public.omen_act(public.battles, text)', $a$select * into s from public.battle_skills(b) x where x.id = cid;$a$, $b$s := public.battle_skill(b, cid);$b$);
select pg_temp.patch('public.omen_act(public.battles, text)', $a$select * into s from public.battle_skills(b) x where x.id = substr(act, 7);$a$, $b$s := public.battle_skill(b, substr(act, 7));$b$);
select pg_temp.patch('public.order_act(public.battles, text)', $a$select * into s from public.battle_skills(b) x where x.id = substr(act, 7);$a$, $b$s := public.battle_skill(b, substr(act, 7));$b$);
select pg_temp.patch('public.page_kit(public.battles, text)', $a$select * into k from public.battle_skills(b) x where x.id = p_id;$a$, $b$k := public.battle_skill(b, p_id);$b$);
select pg_temp.patch('public.page_kit(public.battles, text)', $a$select * into s from public.battle_skills(b) x where x.id = cm ->> 'us';$a$, $b$s := public.battle_skill(b, cm ->> 'us');$b$);
select pg_temp.patch('public.soul_kit(public.battles, text)', $a$select * into s from public.battle_skills(b) k where k.id = p_id;$a$, $b$s := public.battle_skill(b, p_id);$b$);
select pg_temp.patch('public.tide_kit(public.battles, text)', $a$select * into s from public.battle_skills(b) k where k.id = p_id;$a$, $b$s := public.battle_skill(b, p_id);$b$);

-- What a skill does: each of the last five additions looks at skills of its own, so it is asked here who has anything to do.
create or replace function public.battle_use_skill(b public.battles, sk public.skills) returns public.battles
 language plpgsql security definer set search_path to 'public' as $$
begin
  if sk.fx ? 'flag' and b.m_state ? 'ba' then
    sk.mult := round(sk.mult + (sk.fx ->> 'flag')::numeric * public.banner_n(b.m_state -> 'ba', b.turn) / greatest(1, sk.hits), 4);
  end if;
  return case when public.cm_x(public.b_cm(b), 'soul:both') > 0 then public.battle_use_skill_v0353(b, sk)
              when b.status <> 'active' then public.battle_use_skill_v0348(b, sk)
              when sk.fx ?| '{machine,fit,work,scrap,burst,wind,mix,forbid}'::text[] then public.battle_use_skill_v0352(b, sk)
              when sk.fx ?| '{echo,borrow,pierce,seal,mark,counter,hold,rewind,feed,cleanse}'::text[] then public.battle_use_skill_v0350(b, sk)
              else public.battle_use_skill_v0349(b, sk) end;
end $$;

-- A skill aimed at one ally is the exception.
select pg_temp.patch('public.battle_use_skill_v0348(public.battles, public.skills)', $a$public.battle_use_skill_v0344(b, sk)$a$, $b$case when coalesce(current_setting('tv.ally_pve', true), '') = '' then public.battle_use_skill_v0188(b, sk) else public.battle_use_skill_v0344 (b, sk) end$b$);

-- The strike of the monster: broken it reels, a blow is answered with a riposte, an evasion fills what lives of evasions. Three layers that were always passed together.
create or replace function public.battle_monster_strike_v0345(b public.battles) returns public.battles
 language plpgsql security definer set search_path to 'public' as $$
declare n0 int := jsonb_array_length(b.log); cm jsonb;
begin
  if b.status = 'active' and coalesce((b.m_state -> 'po' ->> 'k')::int, -1) = b.turn and not coalesce((b.m_state ->> 'rising')::boolean, false) then
    if not coalesce((b.m_state -> 'po' ->> 's')::boolean, false) then
      b.log := b.log || public.log_ev(b.turn, 'monster', 'l_poise_reels', jsonb_build_array(public.mthe(b)), format('%s reels, broken, and cannot strike.', public.mthe(b)));
      b.m_state := jsonb_set(b.m_state, '{po,s}', 'true');
    end if;
    b.stunned := false;
    if b.m_weak_turns > 0 then b.m_weak_turns := b.m_weak_turns - 1; end if;
    b.m_state := b.m_state - 'next' - 'counter' - 'hold';
    return b;
  end if;
  b := public.battle_monster_strike_v0170(b);
  cm := public.b_cm(b);
  -- Grit: the blows you took are answered now, from within reach.
  if cm is not null and coalesce((cm ->> 'rip')::numeric, 0) > 0 then
    b := public.b_cm_set(b, cm - 'rip');
    if b.status = 'active' and (b.group_id is not null or public.in_melee(b)) then
      b := public.battle_hit_v0170(b, public.soft_log((cm ->> 'rip')::numeric, 2.5), false, 'Riposte: you answer the blow and hit', 'physical');
    end if;
    cm := public.b_cm(b);
  end if;
  if cm is not null and cm ->> 'k' in ('opening', 'chi') then
    for i in 1 .. (select count(*) from jsonb_array_elements(b.log) with ordinality e(x, i) where e.i > n0 and e.x ->> 'x' like '%You dodge.') loop cm := public.cm_dodged(cm); end loop;
    b := public.b_cm_set(b, cm);
  end if;
  if b.h_state ? 'pierce' then b.h_state := b.h_state - 'pierce'; end if;
  return b;
end $$;
drop function if exists public.battle_monster_strike_v0344(public.battles);
drop function if exists public.battle_monster_strike_v0225(public.battles);

-- A blow: what the class adds to it (cm_hit) stands where the rest is worked out.
select pg_temp.patch('public.battle_hit(public.battles, numeric, boolean, text, text)', $a$declare w jsonb := b.hero -> 'web'; c text[]; cr0 int := b.crits; h1 int := b.hits; hc jsonb;$a$, $b$declare w jsonb := b.hero -> 'web'; c text[]; cr0 int := b.crits; h1 int := b.hits; hc jsonb; x numeric; r jsonb;$b$);
select pg_temp.patch('public.battle_hit(public.battles, numeric, boolean, text, text)', $a$  b := public.battle_hit_v0185(b, case when public.poise_broken(b.m_state, b.turn) then public.ct('broken_x') else 1 end /* v0345 */ * public.foe_marked(b.m_state, b.turn) /* v0350 */ * mult * public.web_mult(w, dtype, public.hero_reach(b) >= 3), force_crit, label, dtype);$a$, $b$  x := case when public.poise_broken(b.m_state, b.turn) then public.ct('broken_x') else 1 end /* v0345 */ * public.foe_marked(b.m_state, b.turn) /* v0350 */ * mult * public.web_mult(w, dtype, public.hero_reach(b) >= 3);
  hc := public.b_cm(b);
  if hc is not null then
    r := public.cm_hit(hc, jsonb_build_object('dtype', coalesce(dtype, 'physical'), 'magic', coalesce((b.hero ->> 'magic')::numeric, 1)));
    b := public.b_cm_set(b, r -> 'cm');
  end if;
  b := public.battle_hit_v0170(b, x * coalesce((r ->> 'm')::numeric, 1), force_crit or coalesce((r ->> 'crit')::boolean, false), label, dtype);$b$);
drop function if exists public.battle_hit_v0185(public.battles, numeric, boolean, text, text);

-- Whether help comes: the dice first. Whether it is night and in the wild counts only for a throw that lies between the two chances.
select pg_temp.patch('public.battle_aid(public.battles)', $a$declare m public.monsters; h public.monsters; ms jsonb := coalesce(b.m_state, '{}'::jsonb); nm text;$a$, $b$declare m public.monsters; h public.monsters; ms jsonb := coalesce(b.m_state, '{}'::jsonb); nm text; r double precision; ch numeric;$b$);
select pg_temp.patch('public.battle_aid(public.battles)', $a$  if public.rnd() >= public.ct('aid_chance') * power(0.5, coalesce((ms ->> 'aid')::int, 0))
                 * (case when$a$, $b$  r := public.rnd(); ch := public.ct('aid_chance') * power(0.5, coalesce((ms ->> 'aid')::int, 0));
  if r >= ch * greatest(1, public.ct('night_aid')) then return b; end if;   /* v0346 */
  if r >= ch * (case when$b$);
-- ------------------------------------------------------------------------------------------------
-- 5. An exchange in a duel: five functions were planned anew at every call, one of them the list of all skills
-- ------------------------------------------------------------------------------------------------

create or replace function public.pvp_skills(cid uuid) returns setof public.skills
 language plpgsql stable security definer set search_path to 'public' as $$
#variable_conflict use_column
declare v_own text[] := public.sigils_owned(cid); v_rules text[] := public.hero_rules(cid); w jsonb := public.when_map(cid); l public.skills[];   -- once, not for every skill
begin
  l := array(select public.skill_tune(public.skill_ruled(public.skill_sigiled(public.skill_written(c.id, s, c.level) /* v0359 */, cs.sigils, v_own, c.level), v_rules), w)
    from (select x.skill_id, x.sigils from public.character_skills x where x.character_id = cid and x.equipped
          union all select k.id, '{}' from public.characters h join public.skills k on k.class = h.class and k.scope = 'kit' where h.id = cid) cs   /* v0351 */
    join public.skills s on s.id = cs.skill_id
    join public.characters c on c.id = cid
   where public.skill_open(c, s) and s.min_level <= c.level
   order by s.scope = 'universal', s.min_level, s.sort);
  return query select * from unnest(l);
end $$;

create or replace function public.pvp_save(p public.pvp_fights) returns void
 language plpgsql security definer set search_path to 'public' as $$
begin
  update public.pvp_fights x set status = p.status, winner = p.winner, rounds = p.rounds, state = p.state, result = p.result,
         log = case when jsonb_array_length(p.log) > 400 then (select jsonb_agg(e order by o) from jsonb_array_elements(p.log) with ordinality y(e, o) where o > jsonb_array_length(p.log) - 400) else p.log end,
         turn_ends_at = p.turn_ends_at, ended_at = p.ended_at, seq = x.seq + 1
   where x.id = p.id;
end $$;

-- How many of a side still stand: an expression that is built into whoever asks.
create or replace function public.pvp_standing(p public.pvp_fights, p_side text) returns int language sql immutable as $$
  select jsonb_array_length(jsonb_path_query_array(p.state -> 'f', '$[*] ? (@.side == $s && (!exists (@.out) || @.out == null))', jsonb_build_object('s', p_side)))
$$;

-- Whom a blow meets: the one who is wanted, or the first of the others who still stands.
create or replace function public.pvp_target(p public.pvp_fights, ai int, want int) returns int
 language plpgsql immutable as $$
declare f jsonb := p.state -> 'f'; s text := f -> ai ->> 'side';
begin
  if want >= 0 and f -> want ->> 'side' <> s and f -> want ->> 'out' is null then return want; end if;
  for i in 0 .. jsonb_array_length(f) - 1 loop
    if f -> i ->> 'side' <> s and f -> i ->> 'out' is null then return i; end if;
  end loop;
  return null;
end $$;

create or replace function public.pvp_stakers(p public.pvp_fights) returns uuid[]
 language plpgsql immutable set search_path to 'public' as $$
begin
  if p.state -> 'stakers' is null then return p.side_a || p.side_b; end if;
  return (select array_agg(x::uuid) from jsonb_array_elements_text(p.state -> 'stakers') x);
end $$;
-- ------------------------------------------------------------------------------------------------
-- 6. Small functions of the start, the blow and the end that were planned anew at every call
-- ------------------------------------------------------------------------------------------------

create or replace function public.rested_work_x(cid uuid, t timestamptz) returns numeric language plpgsql stable security definer set search_path to 'public' as $$
begin
  return 1 + coalesce((select c.rested_pct + coalesce(c.rested_work, 0) from public.characters c where c.id = cid and c.rested_since <= t and c.rested_until > t), 0);
end $$;
create or replace function public.rested_fight_x(cid uuid, t timestamptz) returns numeric language plpgsql stable security definer set search_path to 'public' as $$
begin
  return 1 + coalesce((select c.rested_pct + coalesce(c.rested_fight, 0) from public.characters c where c.id = cid and c.rested_since <= t and c.rested_until > t), 0);
end $$;
create or replace function public.tier_xp(p_tier int) returns int language sql immutable as $$ select round(public.tier_pow(p_tier))::int $$;   -- built into whoever asks

-- One roll of the dice for each of n, as ever.
create or replace function public.binom(n int, p numeric) returns int language plpgsql as $$
begin
  return case when n <= 0 or p <= 0 then 0 when p >= 1 then n
              else (select count(*)::int from generate_series(1, n) g where public.rnd() < p) end;
end $$;
create or replace function public.spoil_chance(cid uuid, p_base numeric, p_prof text) returns numeric language plpgsql stable security definer set search_path to 'public' as $$
begin
  return least(1, p_base + case when p_prof is null then 0 else
    0.003 * public.prof_level(cid, p_prof) + 0.02 * public.tier_pow(public.tool_tier(cid, public.prof_tool(p_prof)))
    + case when p_prof = 'skinning' then public.train_bonus(cid, 'gather_extra', 'skinning') else 0 end end);
end $$;
create or replace function public.cm_new(cls text, p_role text) returns jsonb language plpgsql immutable as $$
begin
  return jsonb_strip_nulls(jsonb_build_object('k', public.cm_kind(cls, p_role), 'c', cls, 'n', case cls when 'marshal' then 2 when 'hourkeeper' then 1 else 0 end /* v0354, v0355 */, 'uw', case when cls = 'unwritten' then 1 end /* v0359 */, 'wa', case when cls = 'tidecaller' then 'l' end /* v0358 */, 'wk', case when cls = 'deathless' then public.ct('ghost_candles')::int end, 'wm', case when cls = 'deathless' then public.ct('ghost_candles')::int end /* v0357 */, 'v', case when p_role = 'flaskmaster' then '{"e":2,"h":2,"b":2,"q":2}'::jsonb end /* v0351 */));
end $$;

-- These two are built into whoever asks: jsonb_build_object() and concat_ws() are not "immutable" to Postgres, so the functions that said they were could not be.
create or replace function public.m_intent_mark(ms jsonb, hp int) returns jsonb language sql immutable as $$
  select case when ms ->> 'next' = 'rally' then ms || ('{"rally_hp": ' || coalesce(hp::text, 'null') || '}')::jsonb else ms end
$$;
create or replace function public.battle_front_sig(b public.battles) returns text language sql immutable as $$
  select coalesce(b.m_state -> 'cur' ->> 'id' || '|', '') || coalesce(b.monster_name || '|', '') || jsonb_array_length(coalesce(b.m_state -> 'pack', '[]'::jsonb))::text || '|' || coalesce(b.m_state ->> 'phase', '1')
$$;
create or replace function public.m_warning(mv text, nm text) returns text language plpgsql immutable as $$
begin
  return case mv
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
    else null end;
end $$;
