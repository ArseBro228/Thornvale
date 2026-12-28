-- Ukrainian texts, and nothing else. It may be run again.

-- ---- Ukrainian (written by npm run l10n -- 0334) ----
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

-- Interface, patch notes and journal lines (50)
with t(k, uk, src) as (values
  ('Walk here first.', 'Спершу прийди сюди.', 'Walk here first.'),
  ('Nobody in your party is here and free, so you fight alone.', 'Тут немає вільних учасників твого загону, тож битимешся наодинці.', 'Nobody in your party is here and free, so you fight alone.'),
  ('Only the leader of your party starts a fight with a giant.', 'Бій із велетнем починає лише лідер твого загону.', 'Only the leader of your party starts a fight with a giant.'),
  ('No room for another hero.', 'Місця для ще одного героя немає.', 'No room for another hero.'),
  ('The guild treasury is {0} gold short.', 'У скарбниці гільдії бракує золота: {0}.', 'The guild treasury is {0} gold short.'),
  ('{0} here', 'тут: {0}', '{0} here'),
  ('nobody here', 'тут нікого', 'nobody here'),
  ('Go to {0} first.', 'Спершу піди сюди: {0}.', 'Go to {0} first.'),
  ('Next', 'Далі', 'Next'),
  ('Take me there: {0}', 'Веди мене сюди: {0}', 'Take me there: {0}'),
  ('🚶 Go{0}', '🚶 Іти{0}', '🚶 Go{0}'),
  ('Show the whole step', 'Показати весь крок', 'Show the whole step'),
  ('Level {0}. It lives here: {1}.', 'Рівень: {0}. Живе тут: {1}.', 'Level {0}. It lives here: {1}.'),
  ('Group run over', 'Серію боїв завершено', 'Group run over'),
  ('· +{0} XP · +{1} gold', '· +{0} досвіду · +{1} золота', '· +{0} XP · +{1} gold'),
  ('{0} of {1} won', 'перемог: {0} з {1}', '{0} of {1} won'),
  ('Details', 'Докладніше', 'Details'),
  ('Put away', 'Прибрати', 'Put away'),
  ('✓ comes along, unless they have switched joining off. ✕ stays behind.', '✓ вирушає з тобою, якщо не вимкнено приєднання. ✕ лишається.', '✓ comes along, unless they have switched joining off. ✕ stays behind.'),
  ('elsewhere', 'деінде', 'elsewhere'),
  ('busy', 'зайнято', 'busy'),
  ('level {0} needed', 'потрібен рівень: {0}', 'level {0} needed'),
  ('It takes two heroes at least: call one of your party here.', 'Потрібно щонайменше двоє героїв: поклич сюди когось із загону.', 'It takes two heroes at least: call one of your party here.'),
  ('{0} more wins and it can start.', 'До запуску лишилося перемог: {0}.', '{0} more wins and it can start.'),
  ('Which gear', 'Яке спорядження', 'Which gear'),
  ('To +{0}', 'До +{0}', 'To +{0}'),
  ('Upgrade {0} to +{1}', 'Покращити до +{1}: {0}', 'Upgrade {0} to +{1}'),
  ('+{0} changes no number yet. At +{1}: {2} {3}.', '+{0} ще не змінює жодного числа. На +{1}: {2} {3}.', '+{0} changes no number yet. At +{1}: {2} {3}.'),
  ('Nothing on it grows with an upgrade.', 'Покращення нічого на ньому не збільшує.', 'Nothing on it grows with an upgrade.'),
  ('Repair', 'Відремонтувати', 'Repair'),
  ('Repair {0}', 'Відремонтувати: {0}', 'Repair {0}'),
  ('Repair all', 'Відремонтувати все', 'Repair all'),
  ('☠ Lift curse', '☠ Зняти прокляття', '☠ Lift curse'),
  ('The smith does nothing while you are in a fight: finish it first.', 'Поки триває твій бій, коваль нічого не робить: спершу заверши його.', 'The smith does nothing while you are in a fight: finish it first.'),
  ('You carry {0} quests, and that is all you can: finish one, or give one up.', 'У тебе вже стільки завдань, скільки можна мати: {0}. Заверши одне або відмовся від нього.', 'You carry {0} quests, and that is all you can: finish one, or give one up.'),
  ('Nothing is spent yet.', 'Ще нічого не витрачено.', 'Nothing is spent yet.'),
  ('{0} is busy right now.', '{0}: зараз має інші справи.', '{0} is busy right now.'),
  ('They are in a party already.', 'Цей герой уже в загоні.', 'They are in a party already.'),
  ('Only the leader of your party can invite.', 'Запрошувати може лише лідер твого загону.', 'Only the leader of your party can invite.'),
  ('Your party is full.', 'У твоєму загоні немає місця.', 'Your party is full.'),
  ('Finish your open trade first.', 'Спершу заверши поточний обмін.', 'Finish your open trade first.'),
  ('Click places on the map to pass through them, in the order you click. Click one again to take it out. Each leg takes the shortest path.', 'Клацай місця на мапі, щоб пройти через них у порядку клацання. Клацни ще раз, щоб прибрати. Кожен відрізок іде найкоротшим шляхом.', 'Click places on the map to pass through them, in the order you click. Click one again to take it out. Each leg takes the shortest path.'),
  ('You are in a fight: finish it first.', 'Ти в бою: спершу заверши його.', 'You are in a fight: finish it first.'),
  ('Auto-Battle is running: stop it first.', 'Триває автобій: спершу зупини його.', 'Auto-Battle is running: stop it first.'),
  ('You are gathering: stop that first.', 'Ти збираєш ресурси: спершу припини.', 'You are gathering: stop that first.'),
  ('Your group is on Auto-Battle: leave the run first.', 'Триває груповий автобій: спершу покинь серію.', 'Your group is on Auto-Battle: leave the run first.'),
  ('You are at a workbench until the piece is done.', 'Ти за верстатом, доки річ не буде готова.', 'You are at a workbench until the piece is done.'),
  ('You are at sea.', 'Ти в морі.', 'You are at sea.'),
  ('You are in the middle of something else.', 'У тебе зараз інша справа.', 'You are in the middle of something else.'),
  ('You are {0} gold short.', 'Бракує золота: {0}.', 'You are {0} gold short.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0334 migration'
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
