-- Ukrainian texts, and nothing else. It may be run again.

-- ---- Ukrainian (written by npm run l10n -- 0333) ----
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

-- Interface, patch notes and journal lines (52)
with t(k, uk, src) as (values
  ('No winner', 'Без переможця', 'No winner'),
  ('You got away', 'Втеча вдалася', 'You got away'),
  ('▲ better than yours', '▲ краще за твоє', '▲ better than yours'),
  ('Compare', 'Порівняти', 'Compare'),
  ('Party fight: full XP, 75% gold.', 'Бій загону: повний досвід, 75% золота.', 'Party fight: full XP, 75% gold.'),
  ('Two bars beaten: +50% XP and gold.', 'Дві смуги здолано: +50% досвіду й золота.', 'Two bars beaten: +50% XP and gold.'),
  ('Go on to {0}', 'Далі до місця: {0}', 'Go on to {0}'),
  ('Back to {0}', 'Назад: {0}', 'Back to {0}'),
  ('Tend your wounds', 'Перев''язати рани', 'Tend your wounds'),
  ('Take me there', 'Відвести мене туди', 'Take me there'),
  ('Your party won without you.', 'Твій загін переміг без тебе.', 'Your party won without you.'),
  ('Open the whole card', 'Відкрити всю картку', 'Open the whole card'),
  ('Mix two', 'Змішати два', 'Mix two'),
  ('about to burst', 'ось-ось вибухне', 'about to burst'),
  ('it bursts next turn', 'вибухне наступного ходу', 'it bursts next turn'),
  ('What each button does', 'Що робить кожна кнопка', 'What each button does'),
  ('no oath yet', 'ще без клятви', 'no oath yet'),
  ('order given', 'наказ віддано', 'order given'),
  ('it comes for its turn', 'прийшли по свій хід', 'it comes for its turn'),
  ('spend some', 'час витрачати', 'spend some'),
  ('Owed: {0}', 'Борг: {0}', 'Owed: {0}'),
  ('Omens: {0} of {1}', 'Прикмети: {0} з {1}', 'Omens: {0} of {1}'),
  ('Who fights beside you', 'Хто б’ється поруч', 'Who fights beside you'),
  ('Blessings on you', 'Благословення на тобі', 'Blessings on you'),
  ('Step back', 'Назад', 'Step back'),
  ('Pass turn', 'Пропуск', 'Pass turn'),
  ('Items {0}', 'Речі {0}', 'Items {0}'),
  ('📣 Get help', '📣 Допомога', '📣 Get help'),
  ('📣 Help called', '📣 Покликано', '📣 Help called'),
  ('▁ Map', '▁ Мапа', '▁ Map'),
  ('turn +{0}', 'хід +{0}', 'turn +{0}'),
  ('Give up this fight and your {0} gold?', 'Здатися й віддати свої {0} золота?', 'Give up this fight and your {0} gold?'),
  ('Give up this fight', 'Здатися в цьому бою', 'Give up this fight'),
  ('Give up this fight?', 'Здатися в цьому бою?', 'Give up this fight?'),
  ('click to aim', 'клацни, щоб прицілитися', 'click to aim'),
  ('click to help with heals and shields', 'клацни, щоб лікувати й прикривати', 'click to help with heals and shields'),
  ('Fight on instinct: the server plays your hero until you take command again', 'Бій на чутті: сервер веде твого героя, доки ти знову не візьмеш його', 'Fight on instinct: the server plays your hero until you take command again'),
  ('Auto-Battle: {0}', 'Автобій: {0}', 'Auto-Battle: {0}'),
  ('Auto-Battle so far: {0}', 'Автобій триває: {0}', 'Auto-Battle so far: {0}'),
  ('{0} of {1}', '{0} з {1}', '{0} of {1}'),
  ('fights won', 'боїв виграно', 'fights won'),
  ('finds', 'знахідки', 'finds'),
  ('Better than what you wear', 'Краще за те, що на тобі', 'Better than what you wear'),
  ('More in your bag', 'Ще в сумці', 'More in your bag'),
  ('In your bag', 'У сумці', 'In your bag'),
  ('Left behind', 'Залишено', 'Left behind'),
  ('Your bag was full. On the ground where you fought: {0}, for {1} more min at most', 'Сумка була повна. На місці бою лежить: {0}, ще щонайбільше {1} хв', 'Your bag was full. On the ground where you fought: {0}, for {1} more min at most'),
  ('Your bag was full. Left on the ground, and gone by now: {0}', 'Сумка була повна. Лишилося на землі, і вже зникло: {0}', 'Your bag was full. Left on the ground, and gone by now: {0}'),
  ('{0} lost', 'програно: {0}', '{0} lost'),
  ('ambushes: {0}', 'засідок: {0}', 'ambushes: {0}'),
  ('Open the bag', 'Відкрити сумку', 'Open the bag'),
  ('Fight on', 'Битися далі', 'Fight on')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0333 migration'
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
