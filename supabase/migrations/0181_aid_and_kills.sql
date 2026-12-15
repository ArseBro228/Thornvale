-- v0.22.29 "Every kill counts": monsters come to help while the first one still stands, and every monster you
-- kill in a fight is counted on its own.
--
-- Arsen's ask (2026-12-15): other monsters should join a fight BEFORE the one you fight is killed (in v0.22.24 a
-- helper came only rarely: 6% a turn from turn 3, heroes of level 4+, at most one, so short fights almost never saw
-- one). Killing two monsters of the same kind in one fight must count 2 for a quest, not 1, and every kill must be
-- tracked on its own, quest or not.
--
-- 1. Helpers come sooner and more often: from turn 2, 15% a turn (half that for a second one), up to two, heroes of
--    level 3+. They join next turn at your flank and strike every turn while the one in front still stands.
-- 2. Every kill is written down as it happens (m_state.slain = {monster id: kills}): the one you attacked, each
--    packmate and helper, the one you turned on. Split halves ("Lesser ...") are pieces of one kill, not kills.
--    When the fight ends, kill_credit() gives each of those kills to the monster's record, to every kill / place /
--    land quest that counts it and to the hero's kill tally, won, lost or fled.
-- 3. Auto-Battle's fast-forward keeps those extra kills with each sampled fight (sample key 'x') and credits them
--    the same way for every worked-out fight.
--
-- Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Helpers come sooner
-- ---------------------------------------------------------------------------------------------------------------
update public.combat_tune set val = 0.15, note = 'Chance each turn that another monster of the place comes to help (solo fights); half for the second'
 where key = 'aid_chance' and val = 0.06;
update public.combat_tune set val = 2 where key = 'aid_max' and val = 1;
update public.combat_tune set val = 2 where key = 'aid_from_turn' and val = 3;
update public.combat_tune set val = 3 where key = 'aid_min_level' and val = 4;

select pg_temp.patch('public.battle_aid(public.battles)'::regprocedure,
  $$  if random() >= public.ct('aid_chance') then return b; end if;$$,
  $$  if random() >= public.ct('aid_chance') * power(0.5, coalesce((ms ->> 'aid')::int, 0)) then return b; end if;   /* v02229 */$$);

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Every kill is written down
-- ---------------------------------------------------------------------------------------------------------------
-- The monster in front: the one you attacked until another stepped up (then m_state.cur, which has no id for a
-- split half).
create or replace function public.m_cur_id(ms jsonb, p_monster text) returns text
language sql immutable set search_path = public as $$
  select case when coalesce(ms, '{}'::jsonb) ? 'cur' then ms -> 'cur' ->> 'id' else p_monster end
$$;

create or replace function public.m_slain_add(ms jsonb, p_monster text) returns jsonb
language plpgsql immutable set search_path = public as $$
declare id text := public.m_cur_id(ms, p_monster); sl jsonb;
begin
  ms := coalesce(ms, '{}'::jsonb);
  if id is null then return ms; end if;
  sl := coalesce(ms -> 'slain', '{}'::jsonb);
  return ms || jsonb_build_object('slain', sl || jsonb_build_object(id, coalesce((sl ->> id)::int, 0) + 1));
end $$;

-- The kills of a fight that the old one-kill-per-fight bookkeeping does not cover: every slain monster, less the
-- one kill a won fight already gives the monster you attacked.
create or replace function public.m_kill_extra(ms jsonb, p_monster text, p_won boolean) returns jsonb
language sql immutable set search_path = public as $$
  select coalesce(jsonb_object_agg(k, n), '{}'::jsonb)
    from (select e.key as k, e.value::int - case when p_won and e.key = p_monster then 1 else 0 end as n
            from jsonb_each_text(coalesce(ms -> 'slain', '{}'::jsonb)) e) x
   where n > 0
$$;

-- Gives kills ({monster id: n}) to the monster records, the quests that count them and the hero's tally.
-- p_skip: a monster whose "Auto-combat unlocked" line the caller writes itself.
create or replace function public.kill_credit(cid uuid, ks jsonb, p_skip text default null) returns int
language plpgsql security definer set search_path = public as $$
declare tot int; r record; need int;
begin
  if ks is null or ks = '{}'::jsonb then return 0; end if;
  select coalesce(sum(value::int), 0) into tot from jsonb_each_text(ks) where value::int > 0;
  if tot <= 0 then return 0; end if;
  for r in
    insert into public.monster_records as mr (character_id, monster_id, kills, last_win_at)
    select cid, e.key, e.value::int, now() from jsonb_each_text(ks) e
      join public.monsters m on m.id = e.key
     where e.value::int > 0
    on conflict (character_id, monster_id) do update set
      kills = mr.kills + excluded.kills, last_win_at = now()
    returning mr.monster_id, mr.kills
  loop
    continue when r.monster_id is not distinct from p_skip;
    select public.auto_unlock_kills(m.id) into need from public.monsters m where m.id = r.monster_id and m.kind = 'normal';
    if need is not null and r.kills >= need and r.kills - (ks ->> r.monster_id)::int < need then
      perform public.write_log(cid, 'level', format('Auto-combat unlocked against the %s.', (select name from public.monsters where id = r.monster_id)));
    end if;
  end loop;
  update public.character_quests cq
     set progress = least(q.need, cq.progress + x.n),
         status = case when cq.progress + x.n >= q.need then 'ready' else 'active' end
    from public.quests q,
         (select q2.id as qid, sum(e.value::int)::int as n
            from jsonb_each_text(ks) e
            join public.monsters m on m.id = e.key
            join public.zones z on z.id = m.zone_id
            join public.quests q2 on (q2.kind = 'kill' and q2.target = m.id) or (q2.kind = 'zone' and q2.target = z.id)
                                  or (q2.kind = 'land' and q2.target = z.region)
           where e.value::int > 0
           group by q2.id) x
   where q.id = x.qid and cq.quest_id = q.id and cq.character_id = cid and cq.status = 'active';
  update public.characters set kills = kills + tot where id = cid;
  return tot;
end $$;

-- Solo: the monster in front falls (not when it rises for a second bar).
select pg_temp.patch('public.battle_m_down_v0170(public.battles)'::regprocedure,
  $$  if public.ms_has(b.m_state, 'martyr') and b.hero_hp > 1 then$$,
  $$  b.m_state := public.m_slain_add(b.m_state, b.monster_id);   /* v02229 every kill counts */
  if public.ms_has(b.m_state, 'martyr') and b.hero_hp > 1 then$$);

-- Party fights: the same, on the shared fight (every hero's battle row copies its m_state).
select pg_temp.patch('public.party_m_down(public.party_fights)'::regprocedure,
  $$  if public.ms_has(g.m_state, 'splitter') and not coalesce((g.m_state ->> 'split')::boolean, false) then$$,
  $$  g.m_state := public.m_slain_add(g.m_state, g.monster_id);   /* v02229 every kill counts */
  if public.ms_has(g.m_state, 'splitter') and not coalesce((g.m_state ->> 'split')::boolean, false) then$$);

-- Turning on another monster parks the one in front with its real id (a split half has none).
select pg_temp.patch('public.battle_target(public.battles, int)'::regprocedure,
  $$'id', coalesce(ms -> 'cur' ->> 'id', b.monster_id),$$,
  $$'id', public.m_cur_id(ms, b.monster_id),$$);

-- The end of a fight credits every kill.
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  $$inv_id bigint; inv public.inventory; w record;$$,
  $$inv_id bigint; inv public.inventory; w record; kq jsonb; kx int := 0;   /* v02229 */$$);
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  $$  returning * into rec;$$,
  $$  returning * into rec;
  kq := public.m_kill_extra(b.m_state, b.monster_id, b.status = 'won');   /* v02229 every kill counts */
  kx := coalesce((kq ->> b.monster_id)::int, 0);
  perform public.kill_credit(c.id, kq, b.monster_id);$$);
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  $$rec.kills = public.auto_unlock_kills(b.monster_id)$$,
  $$rec.kills + kx >= public.auto_unlock_kills(b.monster_id) and rec.kills - 1 < public.auto_unlock_kills(b.monster_id)$$);

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Auto-Battle fast-forward
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.auto_sample_add(uuid, public.battles, timestamptz, timestamptz, jsonb)'::regprocedure,
  $$'m', b.monster_id, 'st', b.status,$$,
  $$'m', b.monster_id, 'st', b.status, 'x', nullif(public.m_kill_extra(b.m_state, b.monster_id, b.status = 'won'), '{}'::jsonb),   /* v02229 */$$);

select pg_temp.patch('public.auto_ff(uuid, timestamptz)'::regprocedure,
  $$    update public.characters set gold = least(2000000000, gold::bigint + gold_sum)::int, kills = kills + n_won where id = cid;$$,
  $$    update public.characters set gold = least(2000000000, gold::bigint + gold_sum)::int, kills = kills + n_won where id = cid;
    -- v02229: packmates and helpers slain in the worked-out fights count too.
    perform public.kill_credit(cid, (select coalesce(jsonb_object_agg(kk.k, kk.n), '{}'::jsonb)
                                       from (select xe.key as k, sum(xe.value::int) as n
                                               from unnest(idx) u(i)
                                               cross join lateral jsonb_each_text(coalesce(s.sample -> u.i -> 'x', '{}'::jsonb)) xe
                                              group by 1) kk));$$);

revoke execute on function public.kill_credit(uuid, jsonb, text) from public, anon, authenticated;
revoke execute on function public.m_slain_add(jsonb, text), public.m_kill_extra(jsonb, text, boolean), public.m_cur_id(jsonb, text)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Ukrainian
-- ---------------------------------------------------------------------------------------------------------------
with t(k, uk, src) as (values
  ('Slain in this fight: {0} (each counts for quests)', 'Убито в цьому бою: {0} (кожен рахується для завдань)', 'Slain in this fight: {0} (each counts for quests)'),
  ('<strong>Reward</strong>: loot comes from the monster you attacked, and each helper adds 60% of its own XP and gold on top. <strong>Every monster you kill counts on its own</strong>: two beetles killed in one fight count 2 for a beetle quest, a place quest counts every one, and each kind gets the kill on its record and in your tally, even if you lose the fight after. Halves of a monster that splits are pieces of one kill. The turn limit grows by 10 turns per helper.', '<strong>Нагорода</strong>: здобич дає монстр, на якого ти напав, а кожен помічник додає зверху 60% свого досвіду й золота. <strong>Кожен убитий монстр рахується окремо</strong>: два жуки, убиті в одному бою, дають 2 для завдання на жуків, завдання на місце рахує кожного, і кожен вид отримує вбивство у своєму записі та у твоєму лічильнику, навіть якщо після цього ти програєш бій. Половинки монстра, що ділиться, — це частини одного вбивства. Ліміт ходів зростає на 10 за кожного помічника.', '<strong>Reward</strong>: loot comes from the monster you attacked, and each helper adds 60% of its own XP and gold on top. <strong>Every monster you kill counts on its own</strong>: two beetles killed in one fight count 2 for a beetle quest, a place quest counts every one, and each kind gets the kill on its record and in your tally, even if you lose the fight after. Halves of a monster that splits are pieces of one kill. The turn limit grows by 10 turns per helper.'),
  ('<strong>Help that comes running</strong>: from the 2nd turn of a fight against an ordinary monster or an ambusher (heroes of level 3 and up), each turn there is a 15% chance that another monster of the same place hears the noise and comes to help, its packmates first, while the one you fight still stands. The log says so, and it joins at your flank the next turn and strikes from there. Up to two come per fight (the second half as often). Each counts as a pack helper: 60% of its health, it pays 60% of its XP and gold on top, and the fight gets 10 more turns.', '<strong>Допомога, що прибігає</strong>: з 2-го ходу бою зі звичайним монстром чи засідником (для героїв від 3 рівня) щоходу є 15% шансу, що інший монстр того самого місця почує шум і прибіжить на допомогу, спершу з його зграї, поки той, з ким ти б''єшся, ще стоїть. Журнал бою про це скаже, а наступного ходу він стане з флангу й битиме звідти. На бій приходять щонайбільше двоє (другий удвічі рідше). Кожен рахується як помічник зграї: 60% свого здоров''я, дає зверху 60% свого досвіду й золота, а бій отримує ще 10 ходів.', '<strong>Help that comes running</strong>: from the 2nd turn of a fight against an ordinary monster or an ambusher (heroes of level 3 and up), each turn there is a 15% chance that another monster of the same place hears the noise and comes to help, its packmates first, while the one you fight still stands. The log says so, and it joins at your flank the next turn and strikes from there. Up to two come per fight (the second half as often). Each counts as a pack helper: 60% of its health, it pays 60% of its XP and gold on top, and the fight gets 10 more turns.'),
  ('Every kill counts', 'Кожне вбивство рахується', 'Every kill counts'),
  ('Monsters come to each other''s help much more often, while the one you fight is still standing: from the 2nd turn, 15% a turn (half that for a second one), up to two per fight, for heroes of level 3 and up. A helper joins at your flank the next turn and strikes from there; you can turn on it with 🎯 Target.', 'Монстри приходять один одному на допомогу набагато частіше, поки той, з ким ти б''єшся, ще стоїть: з 2-го ходу, 15% щоходу (удвічі менше для другого), до двох на бій, для героїв від 3 рівня. Помічник стає з флангу наступного ходу й б''є звідти; узятися за нього можна кнопкою 🎯 Ціль.', 'Monsters come to each other''s help much more often, while the one you fight is still standing: from the 2nd turn, 15% a turn (half that for a second one), up to two per fight, for heroes of level 3 and up. A helper joins at your flank the next turn and strikes from there; you can turn on it with 🎯 Target.'),
  ('Every monster you kill counts on its own. Two beetles killed in one fight count 2 for a beetle quest, place and land quests count every monster, and each kind gets the kill on its record and in your kill tally, even when you lose the fight afterwards. Halves of a monster that splits are pieces of one kill.', 'Кожен убитий монстр рахується окремо. Два жуки, убиті в одному бою, дають 2 для завдання на жуків, завдання на місце й землю рахують кожного монстра, і кожен вид отримує вбивство у своєму записі та у твоєму лічильнику вбивств, навіть коли ти потім програєш бій. Половинки монстра, що ділиться, — це частини одного вбивства.', 'Every monster you kill counts on its own. Two beetles killed in one fight count 2 for a beetle quest, place and land quests count every monster, and each kind gets the kill on its record and in your kill tally, even when you lose the fight afterwards. Halves of a monster that splits are pieces of one kill.'),
  ('Auto-Battle, Group fights and the fast-forward for time away count every kill the same way.', 'Автобій, бої загону й прискорення для часу, коли тебе немає, рахують кожне вбивство так само.', 'Auto-Battle, Group fights and the fast-forward for time away count every kill the same way.'),
  ('The fight result lists everyone slain when more than one fell.', 'Результат бою показує всіх убитих, коли їх упало більше одного.', 'The fight result lists everyone slain when more than one fell.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.22.29 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
