-- v0.41.4 All at Once: every monster of a group acts in every round.
--
-- Until now the ones at the flank struck each round too, but there were rounds in which they did nothing:
--   - a pack came one by one, every second round, so the third monster of a fight stood by until round 6 or 7;
--   - when the one in front fell, nobody struck for the rest of that round.
-- Now the whole pack is there in round 1, and whoever has arrived acts in every round: it strikes, or, while the group is
-- still out of reach, it comes closer together with the one in front. What stays is that the round of a kill cannot
-- knock a hero out: its blows leave at least 1 HP.
-- Safe to run again.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. The pack is there from the first round
-- ------------------------------------------------------------------------------------------------
-- Round 1: they come out and take their places. From round 2 on they strike, and you can turn on them.
select pg_temp.patch('public.m_with_pack(jsonb, public.monsters)', '2 * i + floor(public.rnd() * 2)::int', '1 /* v0414 all at once */');

-- ------------------------------------------------------------------------------------------------
-- 2. What those at the flank do
-- ------------------------------------------------------------------------------------------------
-- p_idx: null = all of them, 0.. = this one, -1 = the one that has just stepped over the body of the last: in that round
-- it still strikes as it did a moment ago, from the flank.
create or replace function public.battle_pack_strike_v0345(b public.battles, p_idx integer default null) returns public.battles
language plpgsql security definer set search_path = public as $$
declare pk jsonb := coalesce(b.m_state -> 'pack', '[]'::jsonb); n int := jsonb_array_length(coalesce(b.m_state -> 'pack', '[]'::jsonb));
        e jsonb; raw numeric; nm text;
        f numeric := case when public.ms_has(b.m_state, 'pack_leader') then public.pack_flank_led() else public.pack_flank() end;
begin
  if b.status <> 'active' or (n = 0 and p_idx is distinct from -1) then return b; end if;
  for i in coalesce(p_idx, 0) .. least(coalesce(p_idx, n - 1), n - 1) loop
    e := case when i < 0 then (b.m_state -> 'cur') || '{"in": true}'::jsonb else pk -> i end;
    continue when e is null or coalesce((e ->> 'arrive')::int, 0) > b.turn;
    nm := public.m_an(e ->> 'name');
    if not coalesce((e ->> 'in')::boolean, false) then
      pk := jsonb_set(pk, array[i::text, 'in'], 'true'::jsonb);
      b.log := b.log || (public.log_ev(b.turn, 'monster', 'l_lv_answers_call_circles', jsonb_build_array(nm, e ->> 'level'), format('%s (lv %s) answers the call and circles to the flank.', nm, e ->> 'level')));
      continue;
    end if;
    if b.h_state -> 'cm' ? 'gh' then   /* v0357 */
      b.log := b.log || public.log_ev(b.turn, 'monster', 'l_ghost_through', jsonb_build_array(nm), format('%s strikes, and the blow goes right through you.', nm));
      continue;
    end if;
    if public.rnd() < public.hn(b, 'dodge') then
      b.log := b.log || (public.log_ev(b.turn, 'monster', 'l_lunges_from_flank_dodge', jsonb_build_array(nm), format('%s lunges from the flank. You dodge.', nm)));
      continue;
    end if;
    raw := (e ->> 'atk')::numeric * (1 - public.hn(b, 'weaken')) * (0.85 + public.rnd() * 0.3) * f;
    b := public.battle_hurt(b, raw, e ->> 'dtype', true);
    b.log := b.log || (public.log_ev(b.turn, 'monster', 'l_flanks_for', jsonb_build_array(nm, (b.h_state ->> 'last')::int, public.dmg_word(coalesce(e ->> 'dtype', 'physical')), case when b.guarding then ' (defended, half)' else '' end, case when coalesce((b.h_state ->> 'soak')::int, 0) > 0 then format(', your shield absorbs %s', b.h_state ->> 'soak') else '' end), format('%s flanks you for %s%s%s%s.', nm, (b.h_state ->> 'last')::int,
      public.dmg_word(coalesce(e ->> 'dtype', 'physical')),
      case when b.guarding then ' (defended, half)' else '' end,
      case when coalesce((b.h_state ->> 'soak')::int, 0) > 0 then format(', your shield absorbs %s', b.h_state ->> 'soak') else '' end)));
    if b.hero_hp <= 0 then
      b.status := 'lost';
      b.log := b.log || (public.log_ev(b.turn, 'info', 'l_fall', '[]'::jsonb, 'You fall.'));
      exit;
    end if;
  end loop;
  if n > 0 then b.m_state := b.m_state || jsonb_build_object('pack', pk); end if;
  return b;
end $$;

-- Is this the round in which the one in front stepped over the body of the last, having fought at the flank until then?
create or replace function public.m_stepped(ms jsonb, p_turn integer) returns boolean language sql immutable set search_path = public as $$
  select public.m_breath(ms, p_turn) and coalesce((ms ->> 'fresh_in')::boolean, false)
$$;

-- The round of a kill: whoever was in the fight already strikes from the flank, but knocks nobody out (tv.spare).
create or replace function public.battle_pack_round(b public.battles, p_idx integer default null) returns public.battles
language plpgsql security definer set search_path = public as $$
declare spare boolean := public.m_breath(b.m_state, b.turn); was text := coalesce(current_setting('tv.spare', true), '');
begin
  if spare then perform set_config('tv.spare', '1', true); end if;
  b := public.battle_pack_strike(b, p_idx);
  if spare then perform set_config('tv.spare', was, true); end if;
  return b;
end $$;

-- Out of reach they come closer together: the newcomers take their places, the others keep step with the one in front.
create or replace function public.battle_pack_walk(b public.battles, d0 integer) returns public.battles
language plpgsql security definer set search_path = public as $$
declare pk jsonb := coalesce(b.m_state -> 'pack', '[]'::jsonb); here int; e jsonb; nm text;
begin
  if b.status <> 'active' or jsonb_array_length(pk) = 0 then return b; end if;
  select count(*)::int into here from jsonb_array_elements(pk) x where coalesce((x ->> 'in')::boolean, false);
  for i in 0 .. jsonb_array_length(pk) - 1 loop
    e := pk -> i;
    continue when coalesce((e ->> 'in')::boolean, false) or coalesce((e ->> 'arrive')::int, 0) > b.turn;
    nm := public.m_an(e ->> 'name');
    pk := jsonb_set(pk, array[i::text, 'in'], 'true'::jsonb);
    b.log := b.log || (public.log_ev(b.turn, 'monster', 'l_lv_answers_call_circles', jsonb_build_array(nm, e ->> 'level'), format('%s (lv %s) answers the call and circles to the flank.', nm, e ->> 'level')));
  end loop;
  if here > 0 and b.distance < d0 then
    b.log := b.log || public.log_ev(b.turn, 'monster', 'l_pack_keeps_step', '[]'::jsonb, 'Those at the flank close in with it.');
  end if;
  b.m_state := b.m_state || jsonb_build_object('pack', pk);
  return b;
end $$;

-- ------------------------------------------------------------------------------------------------
-- 3. A fight alone
-- ------------------------------------------------------------------------------------------------
-- 'fresh_in' stands beside 'fresh': did the one that stepped up fight at the flank before?
select pg_temp.patch('public.battle_pack_next(public.battles)', $a$jsonb_build_object('fresh', b.turn);$a$,
  $b$jsonb_build_object('fresh', b.turn, 'fresh_in', coalesce((nx ->> 'in')::boolean, false) /* v0414 */);$b$);
select pg_temp.patch('public.party_m_down(public.party_fights)', $a$jsonb_build_object('fresh', g.turn);$a$,
  $b$jsonb_build_object('fresh', g.turn, 'fresh_in', coalesce((nx ->> 'in')::boolean, false) /* v0414 */);$b$);

select pg_temp.patch('public.battle_monster_turn_v0170(public.battles)', 'declare dmg int; r numeric; heal int;', 'declare dmg int; r numeric; heal int; d0 int := b.distance; /* v0414 */');
select pg_temp.patch('public.battle_monster_turn_v0170(public.battles)',
$a$  if b.group_id is null and public.m_breath(b.m_state, b.turn) then   /* v02224 a breath after the kill */$a$,
$b$  d0 := b.distance;
  if b.group_id is null and public.m_stepped(b.m_state, b.turn) and not b.stunned then   /* v0414: it was in the fight already, so it goes on */
    if b.distance > b.m_reach then
      b := public.battle_pack_walk(public.battle_monster_advance(b), d0);
    else
      b := public.battle_pack_round(public.battle_pack_round(b, -1));
    end if;
  elsif b.group_id is null and public.m_breath(b.m_state, b.turn) then   /* v02224 a breath after the kill */$b$);
select pg_temp.patch('public.battle_monster_turn_v0170(public.battles)',
$a$format('%s sizes you up and does not strike this turn.', public.mthe(b))));
$a$,
$b$format('%s sizes you up and does not strike this turn.', public.mthe(b))));
    b := case when b.distance > b.m_reach then public.battle_pack_walk(b, d0) else public.battle_pack_round(b) end;   /* v0414 */
$b$);
select pg_temp.patch('public.battle_monster_turn_v0170(public.battles)',
$a$    b.m_state := b.m_state - 'next' - 'counter';
$a$,
$b$    b.m_state := b.m_state - 'next' - 'counter';
    b := public.battle_pack_walk(b, d0);   /* v0414 */
$b$);
select pg_temp.patch('public.battle_monster_turn_v0170(public.battles)',
  'if b.status = ''active'' and b.group_id is null then b := public.battle_pack_strike(b); end if;',
  'if b.status = ''active'' and b.group_id is null then b := public.battle_pack_round(b); end if;   /* v0414 */');

-- ------------------------------------------------------------------------------------------------
-- 4. A party's fight
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.party_monster_turn(public.party_fights)',
  'if public.m_breath(g.m_state, g.turn) then   /* v02224 a breath after the kill */',
  'if public.m_breath(g.m_state, g.turn) and not public.m_stepped(g.m_state, g.turn) /* v0414 */ then   /* v02224 a breath after the kill */');
select pg_temp.patch('public.party_monster_turn(public.party_fights)',
  'for i in 0 .. case when public.m_breath(g.m_state, g.turn) then -1 else public.m_pack_left(g.m_state) - 1 end loop   -- v0158 flank, v02224 breath',
  'for i in case when public.m_stepped(g.m_state, g.turn) and not g.stunned then -1 else 0 end .. public.m_pack_left(g.m_state) - 1 loop   -- v0158 flank, v0414 every one of them, every turn');
select pg_temp.patch('public.party_monster_turn(public.party_fights)', 'b := public.battle_pack_strike(b, i);', 'b := public.battle_pack_round(b, i);   /* v0414 */');

-- ------------------------------------------------------------------------------------------------
-- 5. The same danger as before
-- ------------------------------------------------------------------------------------------------
-- More rounds with blows in them would make a pack about a quarter harder (npm run sim -- --packs), so each blow from the
-- flank is a little lighter: 30% of a monster's strength (was 35%), 50% under a pack leader (was 60%).
create or replace function public.pack_flank() returns numeric language sql immutable as $$ select 0.30::numeric $$;
create or replace function public.pack_flank_led() returns numeric language sql immutable as $$ select 0.50::numeric $$;
update public.monster_traits
   set blurb = 'It always brings its pack, and while it stands the pack strikes from your flank at 50% strength instead of 30%. Kill the leader first: it is the one in front of you.'
 where id = 'pack_leader';

-- Time away is worked out from the last real fights: those of the old rules do not count any more.
update public.auto_sessions set sample = '[]'::jsonb, sample_sig = null where ended_at is null;

revoke all on function public.m_stepped(jsonb, integer), public.battle_pack_round(public.battles, integer),
  public.battle_pack_walk(public.battles, integer) from public, anon, authenticated;

-- ---- Ukrainian (written by scripts/l10n0319/gen.mjs) ----
drop function if exists pg_temp.names(text, text);
create function pg_temp.names(p_lang text, t text) returns text language plpgsql as $$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(t, '\{\{([^}]+)\}\}', 'g') x loop
    t := replace(t, '{{' || m || '}}', coalesce((select tr.text from public.translations tr
           where tr.lang = p_lang and tr.section = 'content' and tr.key = m and tr.text <> ''), m));
  end loop;
  return t;
end $$;

-- Interface, patch notes and journal lines (13)
with t(k, uk, src) as (values
  ('{0} has just stepped up. Until this turn ends the others strike only from the flank and cannot knock you out.', 'Уперед щойно вийшов новий ворог: {0}. До кінця цього ходу вороги б’ють лише з флангу й не можуть збити вас із ніг.', '{0} has just stepped up. Until this turn ends the others strike only from the flank and cannot knock you out.'),
  ('All of them act every turn: those at your flank strike at {0}% strength, the one in front strikes in full. When the one in front falls, the next steps up.', 'Усі вони діють щоходу: ті, що з флангу, б’ють на {0}% сили, а той, що попереду, на повну. Коли він падає, уперед виходить наступний.', 'All of them act every turn: those at your flank strike at {0}% strength, the one in front strikes in full. When the one in front falls, the next steps up.'),
  ('{0}, {1} more from this place answer its call. They are there from the first turn, strike you from the flank every turn at {2}% strength, and step up one by one with {3}% of their health when the one in front falls. Each adds {4}% of its own XP and gold to the reward and {5} turns to the limit.', '{0} на його поклик відгукуються інші монстри цього місця: {1}. Вони поруч із першого ходу, щоходу б’ють вас із флангу на {2}% сили й по одному виходять уперед із {3}% свого здоров’я, коли той, що попереду, падає. Кожен додає до нагороди {4}% свого досвіду й золота, а до ліміту ще стільки ходів: {5}.', '{0}, {1} more from this place answer its call. They are there from the first turn, strike you from the flank every turn at {2}% strength, and step up one by one with {3}% of their health when the one in front falls. Each adds {4}% of its own XP and gold to the reward and {5} turns to the limit.'),
  ('<strong>No knockout before you can act.</strong> An ambusher''s first strike can wound you but never knocks you out, so every fight gives you at least one turn: fight, drink, or flee. When the monster in front of you falls and others fight on, <strong>nothing they do knocks you out until that turn is over</strong>.', '<strong>Ніякої поразки, поки ви не діяли.</strong> Перший удар засідника може поранити, але ніколи не збиває вас із ніг, тож кожен бій дає вам принаймні один хід: битися, полікуватися чи втекти. Коли монстр перед вами падає, а інші б’ються далі, <strong>до кінця цього ходу вони не можуть збити вас із ніг</strong>.', '<strong>No knockout before you can act.</strong> An ambusher''s first strike can wound you but never knocks you out, so every fight gives you at least one turn: fight, drink, or flee. When the monster in front of you falls and others fight on, <strong>nothing they do knocks you out until that turn is over</strong>.'),
  ('<strong>All at once</strong>: the fight says at once how many there are, and in turn 1 all of them take their places around you. Only those who hear the noise later, or are called, come in the turn the fight screen shows.', '<strong>Усі разом</strong>: бій одразу каже, скільки їх, і в 1-й хід усі вони займають місця навколо вас. Лише ті, хто почув шум пізніше або кого покликали, приходять у той хід, який показує екран бою.', '<strong>All at once</strong>: the fight says at once how many there are, and in turn 1 all of them take their places around you. Only those who hear the noise later, or are called, come in the turn the fight screen shows.'),
  ('<strong>Every monster acts every turn</strong>: the one in front strikes in full or does what it has announced, and each one at your flank strikes at <strong>30%</strong> of its strength (50% while a pack leader stands in front of you). Dodge, Defend, shields and armor all work on these blows. While they are still out of reach of you, they come closer together with the one in front, and what stops that one stops them all.', '<strong>Кожен монстр діє щоходу</strong>: той, що попереду, б’є на повну або робить те, про що попередив, а кожен із флангу б’є на <strong>30%</strong> своєї сили (50%, доки перед вами стоїть ватажок зграї). Ухилення, захист, щити й обладунок діють і проти цих ударів. Поки вони до вас не дістають, то підходять разом із тим, що попереду, а що зупиняє його, зупиняє їх усіх.', '<strong>Every monster acts every turn</strong>: the one in front strikes in full or does what it has announced, and each one at your flank strikes at <strong>30%</strong> of its strength (50% while a pack leader stands in front of you). Dodge, Defend, shields and armor all work on these blows. While they are still out of reach of you, they come closer together with the one in front, and what stops that one stops them all.'),
  ('<strong>The turn of a kill</strong>: when the one in front falls, the others go on. The one that steps up still strikes as if from the flank that turn, one that bursts out of cover does not strike yet, and nothing knocks you out until the turn is over.', '<strong>Хід убивства</strong>: коли той, що попереду, падає, інші б’ються далі. Той, хто виходить уперед, цього ходу ще б’є, як із флангу, а той, хто вискочив зі сховку, ще не б’є. До кінця ходу ніщо не збиває вас із ніг.', '<strong>The turn of a kill</strong>: when the one in front falls, the others go on. The one that steps up still strikes as if from the flank that turn, one that bursts out of cover does not strike yet, and nothing knocks you out until the turn is over.'),
  ('All at Once', 'Усі разом', 'All at Once'),
  ('In a fight with several monsters, every one of them now acts every turn, alone and in a party. Before, a pack came one by one, and after a kill the others stood still until the next turn.', 'У бою з кількома монстрами кожен із них тепер діє щоходу, і наодинці, і в загоні. Раніше зграя сходилася по одному, а після вбивства інші стояли без діла до наступного ходу.', 'In a fight with several monsters, every one of them now acts every turn, alone and in a party. Before, a pack came one by one, and after a kill the others stood still until the next turn.'),
  ('The whole pack takes its places around you in turn 1 and strikes from turn 2. So you can turn on any of them, and your splashing combos reach them, from the start.', 'Уся зграя займає місця навколо вас у 1-й хід і б’є з 2-го. Тож від самого початку ви можете взяти за ціль будь-кого з них, і ваші комбо, що перекидаються на інших, до них дістають.', 'The whole pack takes its places around you in turn 1 and strikes from turn 2. So you can turn on any of them, and your splashing combos reach them, from the start.'),
  ('Blows from the flank are a little lighter for it: 30% of a monster''s strength, 50% while a pack leader stands (before: 35% and 60%).', 'Зате удари з флангу трохи легші: 30% сили монстра, 50%, доки стоїть ватажок зграї (раніше 35% і 60%).', 'Blows from the flank are a little lighter for it: 30% of a monster''s strength, 50% while a pack leader stands (before: 35% and 60%).'),
  ('In the turn of a kill the others can wound you, but not knock you out.', 'У хід убивства інші можуть вас поранити, але не збити з ніг.', 'In the turn of a kill the others can wound you, but not knock you out.'),
  ('The picture shows it: each monster at your flank leaps at you when it strikes.', 'Це видно й на картині: кожен монстр із флангу кидається на вас, коли б’є.', 'The picture shows it: each monster at your flank leaps at you when it strikes.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.41.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (1)
with t(k, uk, src) as (values
  ('l_pack_keeps_step', 'Ті, що з флангу, підходять разом із ним.', 'Those at the flank close in with it.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.41.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (1)
with t(k, uk, src) as (values
  ('It always brings its pack, and while it stands the pack strikes from your flank at 50% strength instead of 30%. Kill the leader first: it is the one in front of you.', 'Він завжди приводить свою зграю, і доки він стоїть, зграя б’є з флангу на 50% сили замість 30%. Спершу вбийте ватажка: це той, що перед вами.', 'It always brings its pack, and while it stands the pack strikes from your flank at 50% strength instead of 30%. Kill the leader first: it is the one in front of you.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.41.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
