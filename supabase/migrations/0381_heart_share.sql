-- v0.44.6: a heart in a weapon no longer strikes by chance. Every blow that lands also deals a part of its damage with the element.
--
-- * The part is a fifth of what a flare was (4% with a two-handed weapon of the first tier, 9% with one of the last), so a
--   weapon deals on average what it dealt before, without the luck.
-- * One blow in five still leaves the foe open for a combo. In the heart's own weather the part and that chance are doubled.
-- * In the ring the part is not dodged on its own, the flat defense counts only for that share of it, and it is not a second
--   blow for the other hero's class (Grit, Aim).
-- * Every line 'strike:<element>' that exists, in bags, on the market, in chests and in fights under way, becomes a fifth.
--
-- It runs in one transaction and may be run again. How it works: docs/DEVELOPMENT.md, "The six hearts".
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. The lines that are there already. Only while heart_line() still has the old numbers: a second run must not
--    divide them again. So this comes before the new heart_line().
-- ---------------------------------------------------------------------------------------------------------------
create or replace function pg_temp.restrike(j jsonb) returns jsonb language plpgsql immutable as $$
begin
  if jsonb_typeof(j) = 'object' then
    return (select coalesce(jsonb_object_agg(e.key,
              case when e.key ~ '^strike:(fire|frost|lightning|poison|shadow|arcane)$' and jsonb_typeof(e.value) = 'number'
                   then to_jsonb(round((e.value #>> '{}')::numeric / 5, 4)) else pg_temp.restrike(e.value) end), '{}'::jsonb)
              from jsonb_each(j) e);
  elsif jsonb_typeof(j) = 'array' then
    return (select coalesce(jsonb_agg(pg_temp.restrike(x.v) order by x.n), '[]'::jsonb) from jsonb_array_elements(j) with ordinality x(v, n));
  end if;
  return j;
end $$;
do $$
declare r record; re constant text := '"strike:(fire|frost|lightning|poison|shadow|arcane)"';
begin
  if position('0.2 + 0.2 * g' in pg_get_functiondef('public.heart_line(text, public.item_templates)'::regprocedure)) = 0 then return; end if;
  -- a piece lies in many places: the bag, market lots, mail, chests, the ground, forge designs, the sheet of a fighter
  for r in select c.table_name t, c.column_name c from information_schema.columns c
             join information_schema.tables x on x.table_schema = c.table_schema and x.table_name = c.table_name and x.table_type = 'BASE TABLE'
            where c.table_schema = 'public' and c.data_type = 'jsonb' order by 1, 2 loop
    execute format('update public.%I set %I = pg_temp.restrike(%I) where %I::text ~ $1', r.t, r.c, r.c, r.c) using re;
  end loop;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What a heart gives a piece
-- ---------------------------------------------------------------------------------------------------------------
/** What a heart gives a piece. A weapon: a part of every blow again, as damage of the element. Armor and shields: resistance, and a little more damage of the element.
    It grows with the tier of the piece. One-handed weapons get 60%, small pieces of armor half, the same shares a temper has. */
create or replace function public.heart_line(p_heart text, t public.item_templates) returns jsonb language plpgsql stable set search_path to 'public' as $$
declare h public.hearts; g numeric := (public.tier_pow(public.level_tier(greatest(1, t.min_level))) - 1) / 9.0; x numeric;
begin
  select * into h from public.hearts where id = p_heart;
  if h.id is null or not public.takes_heart(t) then return '{}'::jsonb; end if;
  if t.slot = 'weapon' then
    x := case when (select w.hands from public.weapon_types w where w.id = t.wtype) = 2 then 1 else 0.6 end;
    return jsonb_build_object('strike:' || h.element, round((0.04 + 0.04 * g) * x, 4));
  end if;
  if t.slot = 'ring' then return jsonb_build_object('dmg_' || h.element, round((0.006 + 0.009 * g) * 1.4, 4)); end if;   /* v0383 */
  if t.slot = 'necklace' then return jsonb_build_object('res_' || h.element, round((0.05 + 0.09 * g) * 0.8, 4)); end if;
  if t.slot = 'artifact' then return jsonb_build_object('res_' || h.element, round((0.05 + 0.09 * g) * 0.4, 4), 'dmg_' || h.element, round((0.006 + 0.009 * g) * 0.7, 4)); end if;
  x := case when t.slot in ('chest', 'legs', 'shield') then 1 else 0.5 end;
  return jsonb_build_object('res_' || h.element, round((0.05 + 0.09 * g) * x, 4), 'dmg_' || h.element, round((0.006 + 0.009 * g) * x, 4));
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. What it does in a fight
-- ---------------------------------------------------------------------------------------------------------------
-- Only the six elements: the key 'strike:dmg' of the skill tree (Strike It Out) is not a heart.
/** Every blow that lands: a part of it again as damage of the element, twice as much in the heart's own weather. One blow in
    five (two in five in that weather) leaves a foe with no open state with the one of the element. */
create or replace function public.heart_strike(b public.battles, mult numeric) returns public.battles language plpgsql security definer set search_path to 'public' as $$
declare w jsonb := b.hero -> 'web'; el text; v numeric; r numeric; dmg int; st text; sn text; hn text; hot boolean;
begin
  for el, v in select substr(e.key, 8), e.value::numeric from jsonb_each_text(w -> 'w') e
                where e.key = any (array['strike:fire', 'strike:frost', 'strike:lightning', 'strike:poison', 'strike:shadow', 'strike:arcane']) order by e.key loop
    exit when b.status <> 'active' or b.monster_hp <= 0;
    continue when v <= 0;
    hot := coalesce(w -> 'hx' ? el, false);
    r := public.m_res(b, el);
    if r > 0 then r := r * (1 - public.soft_up(public.hn(b, 'spen'), 0.9)); end if;
    dmg := greatest(1, round(least(1e9, public.hn(b, 'atk') * mult * v * case when hot then 2 else 1 end
                                        * public.web_mult(w, el, public.hero_reach(b) >= 3) * public.hero_range_mult(b) * (0.85 + public.rnd() * 0.3) * (1 - r)
                                        * (1 - least(0.9, public.hs_n(b, 'enfeeble_p'))))))::int;
    if public.ms_has(b.m_state, 'unbreakable') then dmg := least(dmg, greatest(1, ceil(b.monster_max_hp * 0.12))::int); end if;
    dmg := least(dmg, b.monster_hp);
    b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + dmg)::int;
    b.monster_hp := b.monster_hp - dmg;
    select x.name into hn from public.hearts h join public.resources x on x.id = h.id where h.element = el;
    sn := null;
    if b.monster_hp > 0 and public.rnd() < (case when hot then 0.4 else 0.2 end) and public.combo_live(b.m_state -> 'cs', b.turn) is null then
      st := public.combo_state_of(el);
      select s.name into sn from public.combo_states s where s.id = st;
      b.m_state := coalesce(b.m_state, '{}'::jsonb) || jsonb_build_object('cs', coalesce(b.m_state -> 'cs', '{}'::jsonb)
        || jsonb_build_object(st, jsonb_build_object('t', b.turn + public.ct('combo_turns')::int, 'by', b.character_id)));
    end if;
    if sn is null then
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_heart', jsonb_build_array(hn, dmg, public.dmg_word(el), public.res_note(r)), format('%s adds %s%s%s.', hn, dmg, public.dmg_word(el), public.res_note(r)));
    else
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_heart_opens', jsonb_build_array(hn, dmg, public.dmg_word(el), public.res_note(r), public.mthe(b), sn),
        format('%s adds %s%s%s. %s is left %s.', hn, dmg, public.dmg_word(el), public.res_note(r), public.mthe(b), sn));
    end if;
    if b.monster_hp <= 0 then b := public.battle_m_down(b); end if;
  end loop;
  return b;
end $$;

/** The same in the ring. While the part of the heart lands, the striker carries 'hsh', the share of a blow it is:
    pvp_hit_v0170() counts that share of the flat defense, and pvp_hit_v0185() does not take it for a second blow. */
create or replace function public.heart_strike_p(p public.pvp_fights, ai integer, ti integer, mult numeric) returns public.pvp_fights language plpgsql security definer set search_path to 'public' as $$
declare w jsonb := p.state -> 'f' -> ai -> 'web'; rd int := coalesce((p.state ->> 'round')::int, 0); el text; v numeric; t jsonb; st text; hn text; hot boolean;
begin
  for el, v in select substr(e.key, 8), e.value::numeric from jsonb_each_text(w -> 'w') e
                where e.key = any (array['strike:fire', 'strike:frost', 'strike:lightning', 'strike:poison', 'strike:shadow', 'strike:arcane']) order by e.key loop
    t := p.state -> 'f' -> ti;
    exit when p.status <> 'active' or t ->> 'out' is not null;
    continue when v <= 0;
    hot := coalesce(w -> 'hx' ? el, false);
    if hot then v := v * 2; end if;
    select x.name into hn from public.hearts h join public.resources x on x.id = h.id where h.element = el;
    p := public.pvp_put(p, ai, jsonb_build_object('hsh', least(1, v)));
    -- force_crit: the blow has landed, so this part is not dodged again (a blow that is not the hero's own never turns critical)
    p := public.pvp_hit_v0345(p, ai, ti, mult * v * public.web_mult(w, el, coalesce(public.pvp_fn(p.state -> 'f' -> ai, 'reach'), 1) >= 3), true, format('%s strikes', hn), el, true);
    p := public.pvp_put(p, ai, '{"hsh": null}');
    t := p.state -> 'f' -> ti;
    if p.status = 'active' and t ->> 'out' is null and public.rnd() < (case when hot then 0.4 else 0.2 end)
       and public.combo_live(case when jsonb_typeof(t -> 'cs') = 'object' then t -> 'cs' end, rd) is null then
      st := public.combo_state_of(el);
      p := public.pvp_put(p, ti, jsonb_build_object('cs', coalesce(case when jsonb_typeof(t -> 'cs') = 'object' then t -> 'cs' end, '{}'::jsonb)
        || jsonb_build_object(st, jsonb_build_object('t', rd + public.ct('combo_turns')::int, 'by', p.state -> 'f' -> ai ->> 'id'))));
    end if;
  end loop;
  return p;
end $$;
revoke all on function public.heart_strike(public.battles, numeric), public.heart_strike_p(public.pvp_fights, integer, integer, numeric) from public, anon, authenticated;

select pg_temp.patch('public.pvp_hit_v0170(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)',
  $a$public.pvp_fn(t, 'def') / 4.0 * public.pvp_scale_vs(a, t)))::int;$a$,
  $b$public.pvp_fn(t, 'def') / 4.0 * public.pvp_scale_vs(a, t) * coalesce((a ->> 'hsh')::numeric, 1)))::int;   /* hearts v0446 */$b$);
select pg_temp.patch('public.pvp_hit_v0185(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)',
  $a$  else
    r := public.cm_hurt(tcm, $a$,
  $b$  elsif a0 ->> 'hsh' is null then   /* hearts v0446 */
    r := public.cm_hurt(tcm, $b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Weapons with a heart get the exact numbers of the new heart_line(). (May run any number of times.)
-- ---------------------------------------------------------------------------------------------------------------
do $$ begin
  perform public.heart_sync(i.id) from public.inventory i join public.item_templates t on t.id = i.item_id where i.heart is not null and t.slot = 'weapon';
end $$;
-- ---- Ukrainian (written by npm run l10n -- 0381) ----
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
-- Twenty texts and more by one hand within a second came with a file (Localization tab): they are corrected like those of a migration.
drop table if exists pg_temp.came_in_bulk;
create temp table came_in_bulk as
  select lang, updated_by as who, date_trunc('second', updated_at) as at from public.translations where updated_by is null or updated_by not like '%migration'
   group by 1, 2, 3 having count(*) >= 20;

-- Interface, patch notes and journal lines (10)
with t(k, uk, src) as (values
  ('every blow also strikes {1} for {0} of its damage', 'кожен удар б''є ще й {1} на {0} своєї сили', 'every blow also strikes {1} for {0} of its damage'),
  ('Set it into a weapon at the Melee, Ranged or Arcane Workshop: every blow also deals a part of its damage with the element, and one in five leaves the foe open for a combo. Both are doubled {0}.', 'Вставте його у зброю в майстерні ближнього бою, дальнього бою чи чародійства: кожен удар завдає ще й частину своєї шкоди цією стихією, а кожен п''ятий залишає ворога відкритим для комбо. І те, й інше подвоюється {0}.', 'Set it into a weapon at the Melee, Ranged or Arcane Workshop: every blow also deals a part of its damage with the element, and one in five leaves the foe open for a combo. Both are doubled {0}.'),
  ('Hearts are rare finds without a tier: any of them goes into any weapon, shield, piece of armor or jewelry. A weapon with a heart adds damage of its element to every blow and now and then leaves the foe open for a combo. Armor with a heart resists the element and makes your own blows of it a little stronger. A ring does only the second, a necklace only the first, an artifact a little of both.', 'Серця: це рідкісні знахідки без рангу, і будь-яке можна вставити в будь-яку зброю, щит, частину броні чи прикрасу. Зброя із серцем додає шкоду своєї стихії до кожного удару й інколи залишає ворога відкритим для комбо. Броня із серцем опирається стихії та трохи посилює твої власні удари нею. Каблучка лише посилює удари, намисто лише захищає, артефакт робить потроху те й інше.', 'Hearts are rare finds without a tier: any of them goes into any weapon, shield, piece of armor or jewelry. A weapon with a heart adds damage of its element to every blow and now and then leaves the foe open for a combo. Armor with a heart resists the element and makes your own blows of it a little stronger. A ring does only the second, a necklace only the first, an artifact a little of both.'),
  ('You find them while you gather, about one in 40 finds, and on the monsters of the same lands. In its own weather a heart is found twice as often, and in a weapon it deals twice as much.', 'Вони трапляються під час збирання, приблизно в одній знахідці з 40, і на монстрах тих самих країв. За своєї погоди серце трапляється вдвічі частіше, а у зброї завдає вдвічі більше шкоди.', 'You find them while you gather, about one in 40 finds, and on the monsters of the same lands. In its own weather a heart is found twice as often, and in a weapon it deals twice as much.'),
  ('<strong>In a weapon:</strong> every blow that lands also deals a part of its damage with the element: 4% with a two-handed weapon of the first tier and 9% with one of the last (one-handed weapons 60% of that). The resistance or the weak spot of the foe counts for it. One blow in five also opens a state on a foe that has none, which your next skill can cash in: see Combat, Skill combos.', '<strong>У зброї:</strong> кожен влучний удар завдає ще й частину своєї шкоди цією стихією: 4% з дворучною зброєю першого рангу й 9% з останньою (одноручна отримує 60% від цього). Для цієї шкоди враховується опір або слабке місце ворога. Кожен п''ятий удар ще й відкриває стан на ворогові, якщо жодного немає, і ваше наступне вміння може його розрядити: див. «Бій», «Комбо вмінь».', '<strong>In a weapon:</strong> every blow that lands also deals a part of its damage with the element: 4% with a two-handed weapon of the first tier and 9% with one of the last (one-handed weapons 60% of that). The resistance or the weak spot of the foe counts for it. One blow in five also opens a state on a foe that has none, which your next skill can cash in: see Combat, Skill combos.'),
  ('<strong>Weather:</strong> in its own weather a heart in a weapon deals twice as much and opens a state twice as often, and you find that heart twice as often. Underground and in dungeons there is no weather.', '<strong>Погода:</strong> за своєї погоди серце у зброї завдає вдвічі більше шкоди й удвічі частіше відкриває стан, а знаходите ви його теж удвічі частіше. Під землею та в підземеллях погоди немає.', '<strong>Weather:</strong> in its own weather a heart in a weapon deals twice as much and opens a state twice as often, and you find that heart twice as often. Underground and in dungeons there is no weather.'),
  ('Hearts in Every Blow', 'Серця в кожному ударі', 'Hearts in Every Blow'),
  ('A heart in a weapon no longer strikes by chance. Every blow that lands now also deals a part of its damage with the heart''s element: 4% with a two-handed weapon of the first tier up to 9% with one of the last (one-handed weapons 60% of that). On average it is as strong as before, without the luck.', 'Серце у зброї більше не б''є навмання. Кожен влучний удар тепер завдає ще й частину своєї шкоди стихією серця: від 4% з дворучною зброєю першого рангу до 9% з останньою (одноручна отримує 60% від цього). У середньому серце таке ж сильне, як і раніше, але без гри випадку.', 'A heart in a weapon no longer strikes by chance. Every blow that lands now also deals a part of its damage with the heart''s element: 4% with a two-handed weapon of the first tier up to 9% with one of the last (one-handed weapons 60% of that). On average it is as strong as before, without the luck.'),
  ('One blow in five still leaves the foe open for a combo, and in its own weather a heart deals twice as much. Weapons that already have a heart work this way too. In duels the heart''s damage can no longer be dodged apart from the blow.', 'Кожен п''ятий удар, як і раніше, залишає ворога відкритим для комбо, а за своєї погоди серце завдає вдвічі більше шкоди. Зброя, яка вже має серце, теж діє по-новому. У дуелях від шкоди серця більше не можна ухилитися окремо від удару.', 'One blow in five still leaves the foe open for a combo, and in its own weather a heart deals twice as much. Weapons that already have a heart work this way too. In duels the heart''s damage can no longer be dodged apart from the blow.'),
  ('Fixed: a hero with the Proofreader''s Strike It Out perks and a heart in the weapon could get a second, nameless strike.', 'Виправлено: герой із вміннями Коректора для прийому «Викреслити» та серцем у зброї міг отримати другий, безіменний удар.', 'Fixed: a hero with the Proofreader''s Strike It Out perks and a heart in the weapon could get a second, nameless strike.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0381 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (2)
with t(k, uk, src) as (values
  ('l_heart', '{0} додає шкоди: {1}{2}{3}.', '{0} adds {1}{2}{3}.'),
  ('l_heart_opens', '{0} додає шкоди: {1}{2}{3}. {4}: стан «{5}».', '{0} adds {1}{2}{3}. {4} is left {5}.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, pg_temp.names(l.code, t.uk), t.src, '0381 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

drop table if exists pg_temp.came_in_bulk;
notify pgrst, 'reload schema';
