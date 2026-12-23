-- v0.36.0 "The test pass": what a long random play through all eighteen classes found, and the Ukrainian texts that were still missing. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. One key, three meanings
-- ---------------------------------------------------------------------------------------------------------------
-- 'fb' on a fighter was the round from which they may fall back again (a number). The first blow taken (0258, true) and the Oathsworn's "every skill is forbidden" (0262, an object)
-- were written under the same key: a duel with one of them stopped with an error at every move, and a hero who had fallen back was refused. The first blow is 'fst' now, the ban 'fbn'.
select pg_temp.patch('public.battle_hurt(public.battles, numeric, text, boolean)', '(b.h_state ->> ''fb'')::boolean', '(b.h_state ->> ''fst'')::boolean');
select pg_temp.patch('public.battle_hurt(public.battles, numeric, text, boolean)', '''{"fb": true}''', '''{"fst": true}''');
select pg_temp.patch('public.pvp_hit_v0345(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)', '(t ->> ''fb'')::boolean', '(t ->> ''fst'')::boolean');
select pg_temp.patch('public.pvp_hit_v0345(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)', '''{"fb": true}''', '''{"fst": true}''');
select pg_temp.patch('public.pvp_use_skill_v0352(public.pvp_fights, integer, integer, public.skills)', 'fb jsonb := a -> ''fb'';', 'fb jsonb := a -> ''fbn'';');
select pg_temp.patch('public.pvp_use_skill_v0352(public.pvp_fights, integer, integer, public.skills)', 'jsonb_build_object(''fb'', jsonb_build_object(', 'jsonb_build_object(''fbn'', jsonb_build_object(');
select pg_temp.patch('public.pvp_live_json(public.pvp_fights, uuid)', '''fb'', e.f -> ''fb'' /* v0352 */', '''fbn'', e.f -> ''fbn'' /* v0352 */');
-- The same with 'last': the damage of a blow (a number) wrote over the last skill a fighter used (0260), so a rival who struck once after a skill could not be met or copied by a Mimic.
select pg_temp.patch('public.ring_clash(public.pvp_fights, integer, public.skills)', 'ti -> ''last''', 'ti -> ''lmv''');
select pg_temp.patch('public.pvp_use_skill_v0350(public.pvp_fights, integer, integer, public.skills)', 'ls := t -> ''last'';', 'ls := t -> ''lmv'';');
select pg_temp.patch('public.pvp_use_skill_v0350(public.pvp_fights, integer, integer, public.skills)', 'jsonb_build_object(''last'', jsonb_strip_nulls(', 'jsonb_build_object(''lmv'', jsonb_strip_nulls(');
select pg_temp.patch('public.pvp_use_skill_v0350(public.pvp_fights, integer, integer, public.skills)', 'a -> ''last'' ->> ''a''', 'a -> ''lmv'' ->> ''a''');
select pg_temp.patch('public.pvp_live_json(public.pvp_fights, uuid)', '''last'', e.f -> ''last''', '''lmv'', e.f -> ''lmv''');
-- ---------------------------------------------------------------------------------------------------------------
-- 2. A fight starts faster
-- ---------------------------------------------------------------------------------------------------------------
-- A hero with a big tree was added up again some 25 times while one fight began (a quarter of a second at level 65). The numbers are kept while the fight is being set up,
-- as get_my_state and Auto-Battle do already; the triggers *_forget still drop them the moment gear, nodes or meals change.
create or replace function public.stats_keep(p_on boolean) returns void language plpgsql set search_path to 'public' as $$
begin
  perform set_config('tv.cs_on', case when p_on then '1' else '0' end, true);
  perform public.stats_forget();
end $$;
revoke all on function public.stats_keep(boolean) from public, anon, authenticated;
select pg_temp.patch('public.start_fight(text)', '  b := public.battle_new(c.id, m.id, ''manual'');', '  perform public.stats_keep(true);
  b := public.battle_new(c.id, m.id, ''manual'');
  perform public.stats_keep(false);   /* v0360 */');
select pg_temp.patch('public.party_start_fight(text)', '        res := public.party_start_fight_v0215(p_monster);', '        perform public.stats_keep(true);
        res := public.party_start_fight_v0215(p_monster);
        perform public.stats_keep(false);   /* v0360 */');
select pg_temp.patch('public.pvp_accept(bigint)', '  foreach u in array a loop f := f || jsonb_build_array(public.pvp_fighter_live(u, ''a'')); end loop;
  foreach u in array b loop f := f || jsonb_build_array(public.pvp_fighter_live(u, ''b'')); end loop;', '  perform public.stats_keep(true);
  foreach u in array a loop f := f || jsonb_build_array(public.pvp_fighter_live(u, ''a'')); end loop;
  foreach u in array b loop f := f || jsonb_build_array(public.pvp_fighter_live(u, ''b'')); end loop;
  perform public.stats_keep(false);   /* v0360 */');

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The ring's log
-- ---------------------------------------------------------------------------------------------------------------
-- Lines about a class were turned from "You" into "they" word by word ("they root yourself", "The blow staggers you: their Momentum is lost").
-- Now they are put right, and the line also carries the fighter's name (n) and the sentence as that fighter reads it (y).
create or replace function public.they_say(x text) returns text language sql immutable set search_path to 'public' as $$
  select regexp_replace(regexp_replace(regexp_replace(regexp_replace(x,
    '\m(staggers|follows|past|to|for|at|on|with) you\M', '\1 them', 'g'), '\myourself\M', 'themselves', 'g'), '\m[Yy]our\M', 'their', 'g'), '\m[Yy]ou\M', 'they', 'g')
$$;
revoke all on function public.they_say(text) from public, anon, authenticated;
create or replace function public.p_log(p public.pvp_fights, i int, lg jsonb) returns public.pvp_fights
language plpgsql set search_path to 'public' as $$
declare x text; nm text := p.state -> 'f' -> i ->> 'name';
begin
  for x in select jsonb_array_elements_text(coalesce(lg, '[]'::jsonb)) loop
    p.log := p.log || jsonb_build_array(jsonb_build_object('r', coalesce((p.state ->> 'round')::int, 0), 's', p.state -> 'f' -> i ->> 'side',
               'x', nm || ': ' || public.they_say(x), 'n', nm, 'y', x));
  end loop;
  return p;
end $$;
-- "Liss's Your Zeal bursts: Purge hits Orek", "Liss's Blight (3) Orek for 90", "Liss's Atonement Orek for 40": a word was missing or too many.
select pg_temp.patch('public.cm_apply_p(pvp_fights,integer,integer,jsonb)', 'format(''%s''''s %s'', nm, coalesce(x ->> ''label'', ''strike''))',
  'format(''%s''''s %s%s'', nm, regexp_replace(coalesce(x ->> ''label'', ''blow''), ''^Your '', ''''), case when coalesce(x ->> ''label'', '''') ~ ''(hits?|strikes?|bites)$'' then '''' else '' hits'' end)');
select pg_temp.patch('public.pvp_use_skill_v0344(pvp_fights,integer,integer,skills)', 'format(''%s''''s Atonement'', a ->> ''name'')', 'format(''%s''''s Atonement hits'', a ->> ''name'')');

-- A party's log keeps the code and the values of a line, so that every member reads it in their own language (before: English for everybody).
create or replace function public.party_copy_log(g public.party_fights, b public.battles, n0 integer) returns public.party_fights
language plpgsql security definer set search_path to 'public' as $$
declare e jsonb; nm text := coalesce(b.hero ->> 'name', 'A hero');
begin
  for e in select value from jsonb_array_elements(b.log) with ordinality where ordinality > n0 order by ordinality loop
    g.log := g.log || (jsonb_build_object('t', g.turn, 'w', e ->> 'w', 'x', public.party_text(e ->> 'x', nm), 'n', b.character_id)
                       || case when e ? 'k' then jsonb_strip_nulls(jsonb_build_object('k', e -> 'k', 'p', e -> 'p'))
                               else jsonb_build_object('y', e ->> 'x') end);   -- y: as that hero reads it
  end loop;
  return g;
end $$;

select pg_temp.patch('public.party_text(text,text)', '  txt := replace(txt, ''You use a'', n || '' uses a'');', '  txt := replace(txt, ''You use a'', n || '' uses a'');
  txt := replace(txt, ''You drink a'', n || '' drinks a'');');

-- ---------------------------------------------------------------------------------------------------------------
-- 4. The same Ukrainian word for the same thing
-- ---------------------------------------------------------------------------------------------------------------
-- The texts of v0.34.5 to v0.35.9 called some things differently from everything written before them. Players keep the words they know:
-- Vitality is Витривалість, a Ranger is a Слідопит, a Sigil a Печатка, the Fletcher the Стрілороб, reach досяжність, the element shadow темрява, the Trickster a Пройдисвіт.
create or replace function pg_temp.reword(keys text, old text, new text) returns void language plpgsql as $$
declare n int;
begin
  update public.translations t set text = regexp_replace(t.text, old, new, 'g'), updated_at = now()
   where t.lang in (select code from public.languages where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%')
     and t.source ~ keys and t.text ~ old;
  get diagnostics n = row_count;
  if n > 0 then
    update public.languages set rev = rev + 1, updated_at = now() where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%';
  end if;
end $$;
select pg_temp.reword('Vitality', 'Живуч(ість|ості|істю)', 'Витривал\1');
select pg_temp.reword('Vitality', 'живуч(ість|ості|істю)', 'витривал\1');
select pg_temp.reword('Ranger', 'Рейнджер', 'Слідопит');
select pg_temp.reword('Fletcher', 'Лучник', 'Стрілороб');
select pg_temp.reword('Sigil|Сигил|e_sigil', 'Сигілі(?![а-яіїєґ])', 'Печатці');
select pg_temp.reword('Sigil|Сигил|e_sigil', 'Сигіл(?=[а-яіїєґ])', 'Печатк');
select pg_temp.reword('Sigil|Сигил|e_sigil', 'Сигіл(?![а-яіїєґ])', 'Печаток');
select pg_temp.reword('[Rr]each', 'Дальн(ість|ості|істю)', 'Досяжн\1');
select pg_temp.reword('[Rr]each', 'дальн(ість|ості|істю)', 'досяжн\1');
select pg_temp.reword('^☾ Shadow$', 'Тінь', 'Темрява');
select pg_temp.reword('^❄ Frost$', 'Мороз', 'Холод');
select pg_temp.reword('fire, frost, lightning, shadow', 'блискавки, тіні', 'блискавки, темряви');
select pg_temp.reword('fire, frost, lightning, shadow', 'блискавці, тіні', 'блискавці, темряві');
select pg_temp.reword('^The Trickster''s bargain$', 'штукарки', 'Пройдисвіта');
select pg_temp.reword('^Word of the Trickster$', 'Шахрая', 'Пройдисвіта');
update public.translations t set text = 'Ви ще не знаєте цієї Печатки', source = 'You do not know that Sigil yet', updated_at = now()
 where t.section = 'code' and t.key = 'e_sigil_not_unlocked' and t.lang in (select code from public.languages where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%')
   and t.text is distinct from 'Ви ще не знаєте цієї Печатки';

-- Texts that were never on the translation list: the second phase of a boss, and the improvements of a settlement.
select pg_temp.patch('public.tr_content_rows()', '    union all select ''Monsters'', flavor, ''Monster flavor: '' || name from public.monsters
', '    union all select ''Monsters'', flavor, ''Monster flavor: '' || name from public.monsters
    union all select distinct ''Monsters'', phase2 ->> ''text'', ''Second phase of a boss'' from public.monsters where phase2 ? ''text''
    union all select distinct ''Places'', x.v, ''Settlement improvement'' from public.settlement_types s, jsonb_each(coalesce(s.tracks, ''{}''::jsonb)) e(k, t), lateral (values (t ->> ''name''), (t ->> ''blurb'')) x(v)
');

-- Lines of a fight whose Ukrainian did not fit together ("Молодий вовк кусає завдає йому 259", "Ваш Піднятий мрець за fades від вас", "влучає в: 72").
with t(section, k, old, uk) as (values
  ('code', 'l_for_2', '{0} {1} завдає йому {2}{3}{4}.', '{0} {1} його: {2}{3}{4}.'),
  ('code', 'l_on', '{0} {1} на ньому.', '{0} {1}.'),
  ('code', 'l_not_alone_more_close', 'Воно не саме: поблизу ще {0} {1}, які відгукнуться на його поклик.', 'Воно не саме: поблизу є ще такі ({0}), і вони прийдуть на його поклик.'),
  ('code', 'l_away_2', 'Ваш {0} за {1} від вас.', '{0} {1}.'),
  ('code', 'l_held_up_by', '{0} утримується завдяки {1}.', '{0} не може пройти: дорогу заступає {1}.'),
  ('code', 'l_will_miss_its_next', '{0} перебуває під дією ефекту «{1}»: воно пропустить наступну атаку.', '{0}: {1}, наступну атаку буде пропущено.'),
  ('ui', '{0} {1} to fight for {2} turns ({3} HP)', '{0} {1} — бій протягом {2} ход. ({3} ОЗ)', '{0} {1} до бою, ходів: {2} ({3} ОЗ)'),
  ('ui', 'step|steps', 'крок|кроків', 'крок|кроки|кроків|кроку'),
  ('ui', '{0}''s riposte hits', '{0}: рипост влучає в', '{0}: рипост б''є'),
  ('ui', '{0}''s parting shot strikes', '{0}: прощальний постріл влучає в', '{0}: прощальний постріл б''є'),
  ('ui', '{0}''s {1} bursts on', '{0}: {1} вибухає на', '{0}: {1} вибухає й б''є'),
  ('ui', 'Your arcane bolt strikes', 'Твій таємний заряд влучає в', 'Ваш таємний заряд б''є'),
  ('ui', 'A parting bolt strikes', 'Прощальний заряд влучає в', 'Прощальний заряд б''є'),
  ('ui', 'A parting arrow strikes', 'Прощальна стріла влучає в', 'Прощальна стріла б''є'),
  ('ui', 'Your Zeal bursts: Purge hits', 'Твій Запал вибухає: Очищення влучає в', 'Ваш Запал вибухає: Очищення б''є'),
  ('ui', 'Riposte: you answer the blow and hit', 'Рипост: ти відповідаєш на удар і влучаєш у', 'Рипост: ви відповідаєте на удар і б''єте'),
  ('ui', '{0} takes {1}{2} every turn for {3} turns', '{0} отримує {1}{2} щоходу протягом {3} ход.', '{0} отримує {1}{2} щоходу, ходів: {3}'),
  ('ui', '{0} hits {1}% weaker for {2} turns', '{0} б''є на {1}% слабше протягом {2} ход.', '{0} б''є на {1}% слабше, ходів: {2}'),
  ('ui', '{0} is stunned and will lose a turn', '{0} приголомшено, хід буде втрачено', '{0} через приголомшення втратить хід'),
  ('ui', 'stunned', 'приголомшений', 'приголомшення')
), up as (
  update public.translations x set text = t.uk, updated_by = 'v0.36.0 migration', updated_at = now()
    from t where x.section = t.section and x.key = t.k and x.text = t.old
     and x.lang in (select code from public.languages where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%')
  returning x.lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from up);

-- ---- Ukrainian (written by scripts/l10n0270/gen.mjs) ----
-- Interface, patch notes and journal lines (262)
with t(k, uk, src) as (values
  ('We sent a letter to', 'Ми надіслали листа на', 'We sent a letter to'),
  ('. Press the', '. Натисніть у ньому кнопку', '. Press the'),
  ('Confirm my email', 'Confirm my email («Підтвердити пошту»)', 'Confirm my email'),
  ('button in it and you come back here, logged in. Check your spam folder too.', 'і повернетеся сюди вже у своєму записі. Перевірте й папку «Спам».', 'button in it and you come back here, logged in. Check your spam folder too.'),
  ('Man', 'Чоловік', 'Man'),
  ('({0} quality', '(якість: {0}', '({0} quality'),
  ('No answer', 'Сервер не відповів', 'No answer'),
  ('No answer for this call', 'На цей запит немає відповіді', 'No answer for this call'),
  ('Skipped: an earlier step failed', 'Пропущено: попередній крок не вдався', 'Skipped: an earlier step failed'),
  ('[Thornvale] {0} failed to draw:', '[Thornvale] {0}: не вдалося намалювати:', '[Thornvale] {0} failed to draw:'),
  ('answers for {0}:', 'відповідає за {0}:', 'answers for {0}:'),
  ('answers for you:', 'відповідає за вас:', 'answers for you:'),
  ('You answer', 'Ви відповідаєте', 'You answer'),
  ('A smoother map', 'Плавніша карта', 'A smoother map'),
  ('The world map is drawn in a new way. Zooming with the wheel, the buttons or two fingers is smooth from the whole world down to one street, and so is dragging: the map keeps sliding a little when you let go.', 'Карта світу малюється по-новому. Наближення колесом, кнопками чи двома пальцями плавне від цілого світу до однієї вулиці, і перетягування теж: коли відпускаєте, карта ще трохи ковзає.', 'The world map is drawn in a new way. Zooming with the wheel, the buttons or two fingers is smooth from the whole world down to one street, and so is dragging: the map keeps sliding a little when you let go.'),
  ('The map opens faster and uses less memory. A slow phone draws it a little softer while it moves and sharp again when it stops.', 'Карта відкривається швидше й займає менше пам’яті. Повільний телефон під час руху малює її трохи м’якше, а коли рух спиняється, знову чітко.', 'The map opens faster and uses less memory. A slow phone draws it a little softer while it moves and sharp again when it stops.'),
  ('You can zoom out until the whole world fits on the screen. From there you see kingdoms, capitals and towns; the other lands get their markers and names as you come closer.', 'Карту можна віддалити так, щоб увесь світ умістився на екрані. Звідти видно королівства, столиці й міста, а решта земель отримує позначки й назви, коли ви наближаєтеся.', 'You can zoom out until the whole world fits on the screen. From there you see kingdoms, capitals and towns; the other lands get their markers and names as you come closer.'),
  ('Markers and names keep a readable size at every zoom, and names make room for each other instead of piling up.', 'Позначки й назви лишаються читабельними за будь-якого масштабу, а назви дають одна одній місце й не громадяться.', 'Markers and names keep a readable size at every zoom, and names make room for each other instead of piling up.'),
  ('A tidier look: roads are pale tracks that bend instead of dotted lines, travel times sit on small plates, borders are fine ink lines with a soft band of the kingdom''s colour, coasts have engraved shorelines, and trees and hills stand in groves.', 'Охайніший вигляд: дороги тепер бліді звивисті стежки, а не пунктир, час у дорозі стоїть на маленьких табличках, кордони проведено тонким чорнилом із м’якою смугою кольору королівства, узбережжя мають гравіровану берегову лінію, а дерева й пагорби стоять гаями.', 'A tidier look: roads are pale tracks that bend instead of dotted lines, travel times sit on small plates, borders are fine ink lines with a soft band of the kingdom''s colour, coasts have engraved shorelines, and trees and hills stand in groves.'),
  ('While you travel, your portrait moves along the road on the map.', 'Поки ви в дорозі, ваш портрет рухається дорогою на карті.', 'While you travel, your portrait moves along the road on the map.'),
  ('Less clutter: the shield on a marker now means that a guild or a hero holds the land (monster rulers are named in the panel), and the title, the compass and the stray river line are gone.', 'Менше зайвого: щит на позначці тепер означає, що землею володіє гільдія чи герой (володарі з-поміж монстрів названі на панелі), а заголовок, компас і випадкова лінія річки зникли.', 'Less clutter: the shield on a marker now means that a guild or a hero holds the land (monster rulers are named in the panel), and the title, the compass and the stray river line are gone.'),
  ('Keeping watch', 'На варті', 'Keeping watch'),
  ('Behind the scenes: the team''s new-hero alert page is now for admins only, and it also shows who was online last, for the players'' server and the testers'' server side by side.', 'За лаштунками: сторінка команди зі сповіщеннями про нових героїв тепер лише для адміністраторів, і на ній також видно, хто був у грі останнім, поруч для сервера гравців і сервера тестувальників.', 'Behind the scenes: the team''s new-hero alert page is now for admins only, and it also shows who was online last, for the players'' server and the testers'' server side by side.'),
  ('Welcoming new heroes', 'Вітаємо нових героїв', 'Welcoming new heroes'),
  ('Behind the scenes: the team now gets an alert the moment a new hero is created, so newcomers can be greeted (and helped) quickly.', 'За лаштунками: команда тепер отримує сповіщення тієї ж миті, коли з’являється новий герой, тож новачків можна швидко привітати й допомогти їм.', 'Behind the scenes: the team now gets an alert the moment a new hero is created, so newcomers can be greeted (and helped) quickly.'),
  ('Painted skill trees', 'Мальовані дерева навичок', 'Painted skill trees'),
  ('Painted skill trees: the Thornweb now sits over a painting of the great thorn tree under the night sky, and every subclass branch has its own picture, from the Guardian''s fortress gate and the Elementalist''s storm tower to the Bonelord''s crypt and the Trickster''s masquerade. The picture stays still while you drag the tree and is dimmed so every node stays easy to read.', 'Мальовані дерева навичок: Тернова Мережа тепер лежить на картині з великим терновим деревом під нічним небом, а кожна гілка підкласу має власну картину: від фортечної брами Охоронця й грозової вежі Стихійника до склепу Володаря кісток і маскараду Пройдисвіта. Картина не рухається, коли ви тягнете дерево, і вона притемнена, щоб кожен вузол легко читався.', 'Painted skill trees: the Thornweb now sits over a painting of the great thorn tree under the night sky, and every subclass branch has its own picture, from the Guardian''s fortress gate and the Elementalist''s storm tower to the Bonelord''s crypt and the Trickster''s masquerade. The picture stays still while you drag the tree and is dimmed so every node stays easy to read.'),
  ('Pick an amount', 'Вкажіть кількість', 'Pick an amount'),
  ('Buying or selling 0 goods at a trade post now asks you to pick an amount, instead of saying that your Resource Bag is full.', 'Якщо купувати чи продавати 0 товарів на торговому посту, гра тепер просить вказати кількість, а не каже, що ваша торба ресурсів повна.', 'Buying or selling 0 goods at a trade post now asks you to pick an amount, instead of saying that your Resource Bag is full.'),
  ('physical', 'фізичний', 'physical'),
  ('always', 'завжди', 'always'),
  ('drop|drops', 'трофей|трофеї|трофеїв|трофея', 'drop|drops'),
  ('section|sections', 'розділ|розділи|розділів|розділу', 'section|sections'),
  ('bid|bids', 'ставка|ставки|ставок|ставки', 'bid|bids'),
  ('kind|kinds', 'вид|види|видів|виду', 'kind|kinds'),
  ('quest|quests', 'завдання|завдання|завдань|завдання', 'quest|quests'),
  ('building|buildings', 'будівля|будівлі|будівель|будівлі', 'building|buildings'),
  ('road|roads', 'шлях|шляхи|шляхів|шляху', 'road|roads'),
  ('savory', 'пікантне', 'savory'),
  ('sweet', 'солодке', 'sweet'),
  ('sour', 'кисле', 'sour'),
  ('bitter', 'гірке', 'bitter'),
  ('spicy', 'гостре', 'spicy'),
  ('salty', 'солоне', 'salty'),
  ('{0}''s Zeal bursts: Purge hits', '{0}: Запал вибухає, Очищення б''є', '{0}''s Zeal bursts: Purge hits'),
  ('{0}''s {1}{2} hits', '{0}: «{1}»{2} б''є', '{0}''s {1}{2} hits'),
  ('defends', 'стає в захист', 'defends'),
  ('charges', 'кидається вперед', 'charges'),
  ('{0} {1} for {2}{3}{4}.', '{0} {1}: {2}{3}{4}.', '{0} {1} for {2}{3}{4}.'),
  ('{0}, but {1} dodges.', '{0}, але {1} ухиляється.', '{0}, but {1} dodges.'),
  ('{0} takes {1}{2} from {3}.', '{0} отримує {1}{2}: «{3}».', '{0} takes {1}{2} from {3}.'),
  ('{0} win{1}!{2}', 'Перемога: {0}!{2}', '{0} win{1}!{2}'),
  ('{0} {1} ({2} {3} apart).', '{0} {1} (відстань: {2} {3}).', '{0} {1} ({2} {3} apart).'),
  ('{0} uses {1}.', '{0} застосовує: {1}.', '{0} uses {1}.'),
  ('{0} attacks {1}!', '{0} нападає на {1}!', '{0} attacks {1}!'),
  ('{0} defends.', '{0} стає в захист.', '{0} defends.'),
  ('{0} drains {1} HP.', '{0} висмоктує {1} ОЗ.', '{0} drains {1} HP.'),
  ('{0} for {1} turns', '{0}, ходів: {1}', '{0} for {1} turns'),
  ('{0} leaves it to instinct.', '{0} покладається на інстинкт.', '{0} leaves it to instinct.'),
  ('{0} looses an arrow at', '{0} пускає стрілу й б''є', '{0} looses an arrow at'),
  ('{0} recovers {1} HP', '{0} відновлює {1} ОЗ', '{0} recovers {1} HP'),
  ('{0} strikes', '{0} б''є', '{0} strikes'),
  ('{0} takes command again.', '{0} знову бере керування.', '{0} takes command again.'),
  ('{0} waits.', '{0} чекає.', '{0} waits.'),
  ('{0} yields.', '{0} здається.', '{0} yields.'),
  ('{0}''s {1} hits', '{0}: «{1}» б''є', '{0}''s {1} hits'),
  ('{0}''s arcane bolt strikes', '{0}: таємний заряд б''є', '{0}''s arcane bolt strikes'),
  ('{0}''s Atonement hits', '{0}: Спокута б''є', '{0}''s Atonement hits'),
  ('{0}''s fists strike', '{0}: кулаки б''ють', '{0}''s fists strike'),
  ('drains {0} HP', 'висмоктує {0} ОЗ', 'drains {0} HP'),
  ('gains {0} for {1} turns{2}', 'отримує {0}, ходів: {1}{2}', 'gains {0} for {1} turns{2}'),
  ('grants {0} {1} for {2} turns', 'дає {0} {1}, ходів: {2}', 'grants {0} {1} for {2} turns'),
  ('heals {0} for {1} HP', 'лікує {0} на {1} ОЗ', 'heals {0} for {1} HP'),
  ('recovers {0} HP', 'відновлює {0} ОЗ', 'recovers {0} HP'),
  ('recovers {0} mana', 'відновлює {0} мани', 'recovers {0} mana'),
  ('shields {0} for {1}', 'прикриває {0} щитом на {1}', 'shields {0} for {1}'),
  ('{0} Shifting sheds their bleeding, burning and poison.', '{0} Перевтілення знімає кровотечу, горіння й отруєння.', '{0} Shifting sheds their bleeding, burning and poison.'),
  ('A drop was enough: their vials stay full.', 'Вистачило краплі: склянки лишаються повними.', 'A drop was enough: their vials stay full.'),
  ('A finisher: their Momentum ({0}) is spent (+{1}%).', 'Добивання: Розгін ({0}) витрачено (+{1}%).', 'A finisher: their Momentum ({0}) is spent (+{1}%).'),
  ('In harmony: their support lands 40% stronger and they recover 5% mana.', 'У гармонії: підтримка діє на 40% сильніше й відновлює 5% мани.', 'In harmony: their support lands 40% stronger and they recover 5% mana.'),
  ('One of their candles goes out, and its light goes into the blow.', 'Одна зі свічок гасне, і її світло йде в удар.', 'One of their candles goes out, and its light goes into the blow.'),
  ('The blow staggers them, but they keep their feet: Momentum {0}.', 'Удар хитає, але не валить з ніг: Розгін {0}.', 'The blow staggers them, but they keep their feet: Momentum {0}.'),
  ('The blow staggers them: their Momentum is lost.', 'Удар вибиває з рівноваги: Розгін утрачено.', 'The blow staggers them: their Momentum is lost.'),
  ('their {0} breaks off.', '«{0}» обривається.', 'their {0} breaks off.'),
  ('their blight burns out.', 'скверна вигорає.', 'their blight burns out.'),
  ('their oath goes with the blow: {0} Weight.', 'клятва летить разом з ударом: {0} Ваги.', 'their oath goes with the blow: {0} Weight.'),
  ('their Zeal bursts: Purge hits', 'Запал вибухає: Очищення б''є', 'their Zeal bursts: Purge hits'),
  ('they burn {0} Hex into the blow (+{1}%).', 'вкладає в удар Порчу: {0} (+{1}%).', 'they burn {0} Hex into the blow (+{1}%).'),
  ('they let the steam out: {0} Pressure in one blow.', 'випускає пару: {0} Тиску одним ударом.', 'they let the steam out: {0} Pressure in one blow.'),
  ('they pour {0} Chi into it (+{1}%{2}).', 'вкладає Ці: {0} (+{1}%{2}).', 'they pour {0} Chi into it (+{1}%{2}).'),
  ('they return to their own shape.', 'повертає собі власну подобу.', 'they return to their own shape.'),
  ('they root themselves and bark closes over their skin.', 'пускає коріння, і шкіру вкриває кора.', 'they root themselves and bark closes over their skin.'),
  ('they shift into a great bear.', 'перевтілюється у величезного ведмедя.', 'they shift into a great bear.'),
  ('they shift into a wolf.', 'перевтілюється у вовка.', 'they shift into a wolf.'),
  ('they strike up {0}.', 'заводить «{0}».', 'they strike up {0}.'),
  ('they take their time: {0} Aim (+{1}% damage).', 'не поспішає: Приціл {0} (+{1}% шкоди).', 'they take their time: {0} Aim (+{1}% damage).'),
  ('they unleash {0} Grit (+{1}% damage).', 'вивільняє Завзяття: {0} (+{1}% шкоди).', 'they unleash {0} Grit (+{1}% damage).'),
  ('Companion', 'Супутник', 'Companion'),
  ('your {0}', '{0}', 'your {0}'),
  ('Lesser {0}', '{0} (половинка)', 'Lesser {0}'),
  ('(it is guarding)', '(він у захисті)', '(it is guarding)'),
  ('(its shell takes the first blow of the turn)', '(панцир бере на себе перший удар ходу)', '(its shell takes the first blow of the turn)'),
  ('(unbreakable: the rest is blunted)', '(непохитність: решту притлумлено)', '(unbreakable: the rest is blunted)'),
  ('advances', 'підступає до ворога', 'advances'),
  ('advance', 'підступають до ворога', 'advance'),
  ('fades', 'розвіюється', 'fades'),
  ('fade', 'розвіюються', 'fade'),
  ('rises', 'стає', 'rises'),
  ('rise', 'стають', 'rise'),
  ('charmed', 'зачарування', 'charmed'),
  ('bashes', 'гатить', 'bashes'),
  ('blasts', 'обпалює', 'blasts'),
  ('calls the hour at', 'оглушує', 'calls the hour at'),
  ('crosses the path of', 'зурочує', 'crosses the path of'),
  ('cuts', 'ріже', 'cuts'),
  ('drums on', 'гамселить', 'drums on'),
  ('fetches', 'хапає', 'fetches'),
  ('freezes', 'морозить', 'freezes'),
  ('hexes', 'проклинає', 'hexes'),
  ('mocks', 'висміює', 'mocks'),
  ('pinches', 'щипає', 'pinches'),
  ('reaches for', 'торкає', 'reaches for'),
  ('scorches', 'обпікає', 'scorches'),
  ('shoots', 'підстрілює', 'shoots'),
  ('smites', 'карає', 'smites'),
  ('splashes', 'обливає', 'splashes'),
  ('stabs', 'коле', 'stabs'),
  ('swings', 'рубає', 'swings'),
  ('thumps', 'товче', 'thumps'),
  ('withers', 'висушує', 'withers'),
  ('A Calm Look Round', 'Спокійний погляд навколо', 'A Calm Look Round'),
  ('Before the big update reaches everybody, all eighteen classes were sent through tens of thousands of moves of fights, parties, duels and Auto-Battle. This is what came to light and is put right now.', 'Перш ніж велике оновлення дійде до всіх, усі вісімнадцять класів зробили десятки тисяч ходів у боях, групах, дуелях і автобою. Ось що виявилося й тепер виправлено.', 'Before the big update reaches everybody, all eighteen classes were sent through tens of thousands of moves of fights, parties, duels and Auto-Battle. This is what came to light and is put right now.'),
  ('Duels: a duel no longer stops when an Oathsworn forbids a skill, and a hero with an enchantment on the first blow can fall back again.', 'Дуелі: дуель більше не зупиняється, коли Клятвеник забороняє навичку, а герой із зачаруванням на перший удар знову може відступити.', 'Duels: a duel no longer stops when an Oathsworn forbids a skill, and a hero with an enchantment on the first blow can fall back again.'),
  ('Duels: a Mimic still knows your last skill after you have struck a plain blow.', 'Дуелі: Мімік пам’ятає вашу останню навичку й після того, як ви завдали звичайного удару.', 'Duels: a Mimic still knows your last skill after you have struck a plain blow.'),
  ('A fight begins two to three times faster for a hero with a big skill tree. The numbers are the same.', 'Бій починається у два-три рази швидше для героя з великим деревом навичок. Числа ті самі.', 'A fight begins two to three times faster for a hero with a big skill tree. The numbers are the same.'),
  ('The log of a party fight names the heroes properly: your own lines speak to you, the others'' lines tell you who did what.', 'Журнал групового бою правильно називає героїв: ваші рядки звертаються до вас, а з рядків інших видно, хто що зробив.', 'The log of a party fight names the heroes properly: your own lines speak to you, the others'' lines tell you who did what.'),
  ('The log of a duel puts its sentences together correctly for every class.', 'Журнал дуелі правильно складає речення для кожного класу.', 'The log of a duel puts its sentences together correctly for every class.'),
  ('In other languages than English: the logs of duels and of party fights can be read in your language now, down to the last line. Until today they were mostly English.', 'Іншими мовами, крім англійської: журнали дуелей і групових боїв тепер можна читати своєю мовою до останнього рядка. Досі вони були здебільшого англійською.', 'In other languages than English: the logs of duels and of party fights can be read in your language now, down to the last line. Until today they were mostly English.'),
  ('The Ukrainian game has about 300 more texts, from the map and the market to the item database, and the newest classes use the words you already know from the rest of the game.', 'В українській грі побільшало текстів, приблизно на 300: від карти й ринку до бази предметів, а найновіші класи говорять словами, які ви вже знаєте з решти гри.', 'The Ukrainian game has about 300 more texts, from the map and the market to the item database, and the newest classes use the words you already know from the rest of the game.'),
  ('old path', 'попередній шлях', 'old path'),
  (' (at the foe''s side)', ' (поруч із ворогом)', ' (at the foe''s side)'),
  ('{0} stun', '{0} приголомшення', '{0} stun'),
  ('{0} found', 'знайдено: {0}', '{0} found'),
  ('{0} min', '{0} хв', '{0} min'),
  ('{0} s', '{0} с', '{0} s'),
  ('{0} h {1} min', '{0} год {1} хв', '{0} h {1} min'),
  ('on group auto', 'у груповому автобою', 'on group auto'),
  ('in town', 'у місті', 'in town'),
  ('{0} hold {1}', '{0} утримують землю: {1}', '{0} hold {1}'),
  ('your capital', 'ваша столиця', 'your capital'),
  ('an item', 'предмет', 'an item'),
  ('its garrison of {0}', 'його гарнізон ({0})', 'its garrison of {0}'),
  ('Your guild needs {0}+ members.', 'Вашій гільдії потрібно щонайменше {0} учасників.', 'Your guild needs {0}+ members.'),
  ('needs level {0}', 'потрібен рівень {0}', 'needs level {0}'),
  ('{0} ahead', 'попереду {0}', '{0} ahead'),
  (' · wild', ' · дике', ' · wild'),
  (' · safe', ' · безпечне', ' · safe'),
  (' · cleared', ' · зачищене', ' · cleared'),
  ('{0} hits for {1}{2}', '{0} завдає {1} шкоди{2}', '{0} hits for {1}{2}'),
  (' in {0} hits', ' (ударів: {0})', ' in {0} hits'),
  (' through your shield', ' крізь ваш щит', ' through your shield'),
  (' (makes {0})', ' (виходить {0})', ' (makes {0})'),
  (', from level {0}', ', від {0} рівня', ', from level {0}'),
  (' from level {0}', ' від {0} рівня', ' from level {0}'),
  ('two hands', 'дві руки', 'two hands'),
  ('one hand', 'одна рука', 'one hand'),
  (', enchanting and rune sockets (1 for common and uncommon, 2 for rare, 3 for epic and better)', ', зачарування й гнізда для рун (1 у звичайних і незвичайних, 2 у рідкісних, 3 в епічних і кращих)', ', enchanting and rune sockets (1 for common and uncommon, 2 for rare, 3 for epic and better)'),
  (', repeatable', ', можна повторювати', ', repeatable'),
  ('your destination', 'місця призначення', 'your destination'),
  (' and shields', ' і щитів', ' and shields'),
  (' The walls hit back: -{0} HP.', ' Стіни б''ють у відповідь: -{0} ОЗ.', ' The walls hit back: -{0} HP.'),
  ('timber', 'деревина', 'timber'),
  ('luxuries', 'розкіш', 'luxuries'),
  ('Thornweb point|Thornweb points', 'очко Тернової Мережі|очки Тернової Мережі|очок Тернової Мережі|очка Тернової Мережі', 'Thornweb point|Thornweb points'),
  ('attribute point|attribute points', 'очко характеристик|очки характеристик|очок характеристик|очка характеристик', 'attribute point|attribute points'),
  ('Enemy', 'Ворог', 'Enemy'),
  ('Ally', 'Союзник', 'Ally'),
  ('day|days', 'день|дні|днів|дня', 'day|days'),
  ('You use {0}.', 'Ви застосовуєте: {0}.', 'You use {0}.'),
  ('{2} advances ({0} {1} to go).', '{2} наближається (лишилося: {0} {1}).', '{2} advances ({0} {1} to go).'),
  ('{2} answers: {0}! {1}', '{2} відповідає: {0}! {1}', '{2} answers: {0}! {1}'),
  ('{0} answers for {3}: {1}! {2}', '{0} відповідає за {3}: {1}! {2}', '{0} answers for {3}: {1}! {2}'),
  ('{1} lands out of the way. Steps between them: {0}.', '{1} відскакує вбік. Кроків між ними: {0}.', '{1} lands out of the way. Steps between them: {0}.'),
  ('{1} recovers {0} HP.', '{1} відновлює {0} ОЗ.', '{1} recovers {0} HP.'),
  ('{1} recovers {0} mana.', '{1} відновлює {0} мани.', '{1} recovers {0} mana.'),
  ('A shield of {0} stands around {1}.', '{1} має навколо себе щит: {0}.', 'A shield of {0} stands around {1}.'),
  ('{0} answers the blow of {3} for {1}{2}.', '{0} відповідає на удар ({3}): {1}{2}.', '{0} answers the blow of {3} for {1}{2}.'),
  ('{1} is bleeding: {0} a turn for 3 turns.', '{1} стікає кров''ю: {0} за хід, ходів: 3.', '{1} is bleeding: {0} a turn for 3 turns.'),
  ('{0} is dazed: no attack or skill on the next turn.', '{0}: запаморочення, наступного ходу ні атаки, ні вміння.', '{0} is dazed: no attack or skill on the next turn.'),
  ('{0} is hexed and takes 20% more damage for 3 turns.', '{0} під прокляттям і отримує на 20% більше шкоди, ходів: 3.', '{0} is hexed and takes 20% more damage for 3 turns.'),
  ('{2} is poisoned{0}: {1} a turn for 4 turns.', '{2} отримує отруєння{0}: {1} за хід, ходів: 4.', '{2} is poisoned{0}: {1} a turn for 4 turns.'),
  ('{1} is set alight: {0} a turn for 3 turns.', '{1} горить: {0} за хід, ходів: 3.', '{1} is set alight: {0} a turn for 3 turns.'),
  ('The armor of {0} holds again.', '{0}: броня знову тримає.', 'The armor of {0} holds again.'),
  ('The armor of {0} is torn open: 30% less physical resistance for 3 turns.', '{0}: броню розірвано, фізичний опір менший на 30%, ходів: 3.', 'The armor of {0} is torn open: 30% less physical resistance for 3 turns.'),
  ('{0} attacks. {1} dodges.', '{0} атакує. {1} ухиляється.', '{0} attacks. {1} dodges.'),
  ('{1} binds their wounds (+{0} HP).', '{1} перев''язує рани (+{0} ОЗ).', '{1} binds their wounds (+{0} HP).'),
  ('{1} bleeds for {0}.', '{1} втрачає кров: {0}.', '{1} bleeds for {0}.'),
  ('The blow of {1} stuns {0}.', '{1} б''є й приголомшує: {0}.', 'The blow of {1} stuns {0}.'),
  ('The boiler of {1} bursts! It costs them {0} HP.', '{1}: котел вибухає! Ціна: {0} ОЗ.', 'The boiler of {1} bursts! It costs them {0} HP.'),
  ('Braced behind the guard, {0} keeps their wits.', '{0} тримається за захистом і зберігає ясну голову.', 'Braced behind the guard, {0} keeps their wits.'),
  ('{1} burns for {0}.', '{1} горить: {0}.', '{1} burns for {0}.'),
  ('It burns away {0} of the mana of {1}.', '{1} втрачає спалену ману: {0}.', 'It burns away {0} of the mana of {1}.'),
  ('{0} bursts as it dies and tears {1} HP from {2}.', '{0} вибухає наостанок і вириває {1} ОЗ ({2}).', '{0} bursts as it dies and tears {1} HP from {2}.'),
  ('{1} charges in on {0}.', '{1} кидається на ворога: {0}.', '{1} charges in on {0}.'),
  ('{1} closes in on {0}.', '{1} підступає до ворога: {0}.', '{1} closes in on {0}.'),
  ('{0} closes in. It can reach {1} now.', '{0} підступає. Тепер {1} в межах досяжності.', '{0} closes in. It can reach {1} now.'),
  ('A new page in the Combo book of {2}: {0} ({1} found).', '{2}: нова сторінка в Книзі комбо, {0} (знайдено: {1}).', 'A new page in the Combo book of {2}: {0} ({1} found).'),
  ('The jolt carries {0} on: one more attack this turn.', '{0}: поштовх несе далі, ще одна атака цього ходу.', 'The jolt carries {0} on: one more attack this turn.'),
  ('{0} devours {1} HP from the wound of {2}.', '{0} висмоктує {1} ОЗ із рани ({2}).', '{0} devours {1} HP from the wound of {2}.'),
  ('{0}: {2} does what it does. {1}.', '{2} робить те саме, що й ворог: {0}. {1}.', '{0}: {2} does what it does. {1}.'),
  ('{0} falls.', '{0} падає.', '{0} falls.'),
  ('{2} falls back ({0} {1} apart).', '{2} відступає (відстань: {0} {1}).', '{2} falls back ({0} {1} apart).'),
  ('{0} flanks {5} for {1}{2}{3}{4}.', '{0} б''є збоку, {5}: {1}{2}{3}{4}.', '{0} flanks {5} for {1}{2}{3}{4}.'),
  ('{0} {1} {8} for {2}{3}{4}{5}{6}{7}.', '{0} {1} {8}: {2}{3}{4}{5}{6}{7}.', '{0} {1} {8} for {2}{3}{4}{5}{6}{7}.'),
  ('Enough Breath for one more life. The body of {1} gets up with {0} HP and a new scar.', 'Подиху вистачило ще на одне життя. Тіло ({1}) підводиться: {0} ОЗ і новий шрам.', 'Enough Breath for one more life. The body of {1} gets up with {0} HP and a new scar.'),
  ('The last candle goes out. {0} is back in the body.', 'Остання свічка гасне. {0} знову в тілі.', 'The last candle goes out. {0} is back in the body.'),
  ('The body of {0} falls. {0} does not.', '{0}: тіло падає. {0} не падає.', 'The body of {0} falls. {0} does not.'),
  ('{0} strikes, and the blow goes right through {1}.', '{0} б''є, і удар проходить просто крізь {1}.', '{0} strikes, and the blow goes right through {1}.'),
  ('Its thorned hide tears {1} for {0}.', 'Його колюча шкура ранить {1}: {0}.', 'Its thorned hide tears {1} for {0}.'),
  ('{0} lets out a chilling roar: {2} deals {1}% less damage for 2 turns.', '{0} видає крижаний рев: {2} завдає на {1}% менше шкоди, ходів: 2.', '{0} lets out a chilling roar: {2} deals {1}% less damage for 2 turns.'),
  ('{0} lunges from the flank. {1} dodges.', '{0} кидається збоку. {1} ухиляється.', '{0} lunges from the flank. {1} dodges.'),
  ('{0}{1} (lv {2}) blocks the path of {3}.', '{3} зустрічає ворога: {0}{1} (рів. {2}).', '{0}{1} (lv {2}) blocks the path of {3}.'),
  ('{0} mends {2} (+{1} HP).', '{0} лікує {2} (+{1} ОЗ).', '{0} mends {2} (+{1} HP).'),
  ('The oath of {3} is broken: {1}. It costs them {2} HP.', '{3} порушує клятву: {1}. Ціна: {2} ОЗ.', 'The oath of {3} is broken: {1}. It costs them {2} HP.'),
  ('{1} lands a duet with {0}: it hits harder, and mana comes back to both.', '{1} проводить дует із {0}: удар сильніший, і мана повертається обом.', '{1} lands a duet with {0}: it hits harder, and mana comes back to both.'),
  ('The word holds {1} up (+{0} HP).', '{1} тримається на слові (+{0} ОЗ).', 'The word holds {1} up (+{0} HP).'),
  ('{2} swears an oath, {0}: "{1}"', '{2} складає клятву «{0}»: "{1}"', '{2} swears an oath, {0}: "{1}"'),
  ('{2} crosses out {0} and writes {1} over it.', '{2} викреслює «{0}» і пише зверху «{1}».', '{2} crosses out {0} and writes {1} over it.'),
  ('{1} pays {0} HP in blood.', '{1} платить кров''ю: {0} ОЗ.', '{1} pays {0} HP in blood.'),
  ('Poison eats at {1} for {0}.', 'Отрута роз''їдає {1}: {0}.', 'Poison eats at {1} for {0}.'),
  ('{1} breaks the rally: {0} staggers.', '{1} ламає другий подих: {0} хитається.', '{1} breaks the rally: {0} staggers.'),
  ('{1} recovers {0} HP.', '{1} відновлює {0} ОЗ.', '{1} recovers {0} HP.'),
  ('Regrowth mends {1} (+{0} HP).', '{1} відростає (+{0} ОЗ).', 'Regrowth mends {1} (+{0} HP).'),
  ('The resolve of {0} holds: they shake it off.', '{0} скидає це з себе самою волею.', 'The resolve of {0} holds: they shake it off.'),
  ('Retribution: {0} of their own blow is thrown back at {1}.', 'Відплата: {1} отримує назад частину власного удару: {0}.', 'Retribution: {0} of their own blow is thrown back at {1}.'),
  ('The skills of {0} are sealed for the next turn.', '{0}: уміння запечатано на наступний хід.', 'The skills of {0} are sealed for the next turn.'),
  ('{0} slips away into the thorns.', '{0} зникає в тернині.', '{0} slips away into the thorns.'),
  ('It snatches {0} gold from the purse of {1}.', '{1} втрачає гроші з гаманця: {0} золота.', 'It snatches {0} gold from the purse of {1}.'),
  ('{0} steps out twice. For a moment there are two of them.', '{0}: виходять обоє. На мить їх двоє.', '{0} steps out twice. For a moment there are two of them.'),
  ('The strength of {0} returns.', '{0}: сили повертаються.', 'The strength of {0} returns.'),
  ('It suffers {0}{1} from the lingering spell of {3}{2}.', 'Воно потерпає від чарів, що діють далі ({3}): {0}{1}{2}.', 'It suffers {0}{1} from the lingering spell of {3}{2}.'),
  ('The thorns of {1} tear it for {0}.', '{1}: шипи ранять ворога на {0}.', 'The thorns of {1} tear it for {0}.'),
  ('The water takes the wounds of {1} along (+{0} HP).', '{1}: вода забирає рани з собою (+{0} ОЗ).', 'The water takes the wounds of {1} along (+{0} HP).'),
  ('Time is up: {0} fights on instinct.', 'Час минув: {0} б''ється інстинктивно.', 'Time is up: {0} fights on instinct.'),
  ('{0} tries to run, but it cuts them off.', '{0} намагається втекти, але ворог перетинає шлях.', '{0} tries to run, but it cuts them off.'),
  ('{1} turns on {0}.', '{1} береться за іншого ворога: {0}.', '{1} turns on {0}.'),
  ('Undying: {2} refuses to fall. {0} souls burn to hold them here (+{1} HP).', 'Невмирущість: {2} не падає. Згоряє душ: {0} (+{1} ОЗ).', 'Undying: {2} refuses to fall. {0} souls burn to hold them here (+{1} HP).'),
  ('{3} uses a {0} (+{1} HP{2}).', '{3} застосовує: {0} (+{1} ОЗ{2}).', '{3} uses a {0} (+{1} HP{2}).'),
  ('The {0} of {1} wears off.', '{1}: «{0}», дія минає.', 'The {0} of {1} wears off.'),
  ('Strength comes back to {2}: +{0} HP, +{1} mana.', '{2} відновлює сили: +{0} ОЗ, +{1} мани.', 'Strength comes back to {2}: +{0} HP, +{1} mana.'),
  ('Strength comes back to {1}: +{0} HP.', '{1} відновлює сили: +{0} ОЗ.', 'Strength comes back to {1}: +{0} HP.'),
  ('Strength comes back to {1}: +{0} mana.', '{1} відновлює сили: +{0} мани.', 'Strength comes back to {1}: +{0} mana.'),
  ('A shield of {0} closes around {1}.', '{1} отримує щит: {0}.', 'A shield of {0} closes around {1}.'),
  ('{1} chose the moment: {0} starts Off balance.', '{1} нападає вчасно: {0} починає бій без рівноваги.', '{1} chose the moment: {0} starts Off balance.'),
  ('{1} walks in behind a shield of {0}.', '{1} входить за щитом: {0}.', '{1} walks in behind a shield of {0}.'),
  ('{0} strikes again', '{0} б''є знову', '{0} strikes again'),
  ('Braced, {0} strikes as it steps in', '{0} стоїть міцно й б''є, щойно ворог підступає', 'Braced, {0} strikes as it steps in'),
  (', the shield absorbs {0}', ', щит поглинає {0}', ', the shield absorbs {0}'),
  (', much of it is resisted', ', більшу частину відбито опором', ', much of it is resisted'),
  ('uses {0}.', 'застосовує: {0}.', 'uses {0}.'),
  ('{0} drinks a', '{0} випиває', '{0} drinks a'),
  ('You drink a', 'Ви випиваєте', 'You drink a')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.36.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (14)
with t(k, uk, src) as (values
  ('e_no_such_land', 'Такої землі немає', 'No such land'),
  ('e_place_spots_none', 'Нічого зберігати', 'Nothing to save'),
  ('e_portrait_unknown', 'Невідомий портрет', 'Unknown portrait'),
  ('e_lab_full', 'Тестових героїв стало б більше за {0}. Спершу приберіть частину.', 'That would be more than {0} test heroes. Remove some first.'),
  ('e_lab_name', 'Ім’я має бути з 2–10 літер або цифр і починатися з літери', 'The name must be 2 to 10 letters or numbers and start with a letter'),
  ('e_lab_no_action', 'Жодна дія гравця «{0}» не приймає таких даних', 'No player action "{0}" takes these arguments'),
  ('e_lab_not_bot', 'Це не тестовий герой', 'That is not a test hero'),
  ('e_lab_off', 'Тестову лабораторію на цьому сервері вимкнено', 'The test lab is switched off on this server'),
  ('e_lab_scenario_name', 'Назва сценарію має бути від 2 до 60 символів', 'Give the scenario a name of 2 to 60 characters'),
  ('e_lab_scenario_steps', 'У сценарії від 1 до 200 кроків', 'A scenario has 1 to 200 steps'),
  ('e_lab_spawn_count', 'Створюйте від 1 до 25 героїв за раз', 'Make 1 to 25 heroes at a time'),
  ('e_lab_too_many', 'Щонайбільше 100 героїв на один наказ', 'At most 100 heroes per order'),
  ('e_lab_too_many_setup', 'Щонайбільше 60 героїв на одне налаштування', 'At most 60 heroes per set-up'),
  ('e_lab_warp_range', 'Перемотати можна від 1 секунди до 30 днів', 'Skip between 1 second and 30 days')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.36.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (52)
with t(k, uk, src) as (values
  ('Merchant Embassy', 'Купецьке посольство', 'Merchant Embassy'),
  ('A tall house with the scales of the merchants'' league over the door. Register here as an independent merchant, buy pack beasts and take delivery contracts.', 'Високий дім із терезами купецької ліги над дверима. Тут можна записатися незалежним купцем, купити в’ючних тварин і взяти контракти на доставку.', 'A tall house with the scales of the merchants'' league over the door. Register here as an independent merchant, buy pack beasts and take delivery contracts.'),
  ('Unwritten', 'Неписаний', 'Unwritten'),
  ('Skill', 'Уміння', 'Skill'),
  ('Flame pours from its wounds. The air itself begins to burn.', 'З його ран ллється полум''я. Займається саме повітря.', 'Flame pours from its wounds. The air itself begins to burn.'),
  ('It casts its guard aside and comes at you with everything it has left.', 'Воно відкидає захист і йде на вас з усім, що в нього лишилося.', 'It casts its guard aside and comes at you with everything it has left.'),
  ('It catches fire from within and burns brighter with every wound.', 'Воно займається зсередини й з кожною раною палає яскравіше.', 'It catches fire from within and burns brighter with every wound.'),
  ('Its blood turns to venom. Every cut it takes smokes.', 'Його кров стає отрутою. Кожна рана на ньому димить.', 'Its blood turns to venom. Every cut it takes smokes.'),
  ('Its eyes go white. Something older is moving it now.', 'Його очі біліють. Тепер ним рухає щось давніше.', 'Its eyes go white. Something older is moving it now.'),
  ('Its shadow peels free and stands beside it.', 'Його тінь відривається й стає поруч.', 'Its shadow peels free and stands beside it.'),
  ('It stops holding back. Every blow lands twice as hard.', 'Воно більше не стримується. Кожен удар удвічі важчий.', 'It stops holding back. Every blow lands twice as hard.'),
  ('Its wounds knit shut with green rot, and its bite runs black.', 'Його рани затягує зелена гниль, а з пащі тече чорне.', 'Its wounds knit shut with green rot, and its bite runs black.'),
  ('The air crackles. It moves faster than the eye can follow.', 'Повітря тріщить. Воно рухається швидше, ніж встигає око.', 'The air crackles. It moves faster than the eye can follow.'),
  ('The cold deepens around it. Its wounds freeze shut.', 'Холод довкола густішає. Його рани замерзають.', 'The cold deepens around it. Its wounds freeze shut.'),
  ('The cold deepens. Frost closes over every wound you gave it.', 'Холод густішає. Кожну завдану вами рану затягує крига.', 'The cold deepens. Frost closes over every wound you gave it.'),
  ('The light dims around it. It feeds on the dark.', 'Світло довкола тьмяніє. Воно живиться темрявою.', 'The light dims around it. It feeds on the dark.'),
  ('The runes on its hide flare. It has stopped holding back.', 'Руни на його шкурі спалахують. Воно більше не стримується.', 'The runes on its hide flare. It has stopped holding back.'),
  ('The storm inside it breaks loose.', 'Буря всередині нього виривається на волю.', 'The storm inside it breaks loose.'),
  ('+10% garrison damage', '+10% до шкоди гарнізону', '+10% garrison damage'),
  ('+15% garrison HP', '+15% до ОЗ гарнізону', '+15% garrison HP'),
  ('+15% land taxes', '+15% податків із землі', '+15% land taxes'),
  ('+20% land taxes', '+20% податків із землі', '+20% land taxes'),
  ('+15% to its guards', '+15% до сили його варти', '+15% to its guards'),
  ('+20% to its guards', '+20% до сили його варти', '+20% to its guards'),
  ('+20% food', '+20% їжі', '+20% food'),
  ('+20% herbs and food', '+20% трав і їжі', '+20% herbs and food'),
  ('+20% logs', '+20% колод', '+20% logs'),
  ('+20% ore', '+20% руди', '+20% ore'),
  ('+25% gold an hour', '+25% золота за годину', '+25% gold an hour'),
  ('+25% housing', '+25% житла', '+25% housing'),
  ('+2 soldiers', '+2 солдати', '+2 soldiers'),
  ('+3 stability', '+3 до стабільності', '+3 stability'),
  ('+50% food storage in the land', '+50% місця для їжі в цій землі', '+50% food storage in the land'),
  ('+50% storage', '+50% місця на складі', '+50% storage'),
  ('Better saws', 'Кращі пилки', 'Better saws'),
  ('City walls', 'Міські мури', 'City walls'),
  ('Deeper shafts', 'Глибші шахти', 'Deeper shafts'),
  ('Fountains', 'Фонтани', 'Fountains'),
  ('Fruit cellar', 'Фруктовий льох', 'Fruit cellar'),
  ('Granary', 'Зерносховище', 'Granary'),
  ('Herb beds', 'Грядки з травами', 'Herb beds'),
  ('Hunters', 'Мисливці', 'Hunters'),
  ('Irrigation', 'Зрошення', 'Irrigation'),
  ('Longbows', 'Довгі луки', 'Longbows'),
  ('Lumber yard', 'Лісовий склад', 'Lumber yard'),
  ('More houses', 'Більше будинків', 'More houses'),
  ('Nets', 'Сіті', 'Nets'),
  ('Ore carts', 'Вагонетки для руди', 'Ore carts'),
  ('Palisade', 'Частокіл', 'Palisade'),
  ('Smokehouse', 'Коптильня', 'Smokehouse'),
  ('Thicker walls', 'Товстіші мури', 'Thicker walls'),
  ('Village market', 'Сільський ринок', 'Village market')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.36.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
