-- Ukrainian texts, and nothing else. It may be run again.

-- ---- Ukrainian (written by npm run l10n -- 0374) ----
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

-- Interface, patch notes and journal lines (20)
with t(k, uk, src) as (values
  ('⚖ The classes side by side', '⚖ Класи поруч', '⚖ The classes side by side'),
  ('Tap a class to see it with your own hero in its gear. Tap a column to sort by it.', 'Торкнися класу, щоб побачити свого героя в його спорядженні. Торкнися заголовка стовпця, щоб відсортувати за ним.', 'Tap a class to see it with your own hero in its gear. Tap a column to sort by it.'),
  ('Tap a class to read about it. Tap a column to sort by it.', 'Торкнися класу, щоб прочитати про нього. Торкнися заголовка стовпця, щоб відсортувати за ним.', 'Tap a class to read about it. Tap a column to sort by it.'),
  ('+10 to main stat', '+10 до атрибута', '+10 to main stat'),
  ('damage dealt', 'шкоди', 'damage dealt'),
  ('spell damage dealt', 'шкоди заклять', 'spell damage dealt'),
  ('The first number is what 10 more points of the class''s main stat add: before the monster''s armor and your bonuses. Above 20 + 4 per level a point counts half. Classes also differ in skills and speed. ½ marks a second stat that adds half as much.', 'Перше число: скільки додають ще 10 очок головної характеристики класу, без урахування броні монстра та твоїх бонусів. Понад 20 + 4 за рівень очко рахується наполовину. Класи відрізняються ще й уміннями та швидкістю. Знак ½ позначає другу характеристику, яка додає вдвічі менше.', 'The first number is what 10 more points of the class''s main stat add: before the monster''s armor and your bonuses. Above 20 + 4 per level a point counts half. Classes also differ in skills and speed. ½ marks a second stat that adds half as much.'),
  ('Compare the classes', 'Порівняння класів', 'Compare the classes'),
  ('Look at them side by side. A class trainer can take you into another one.', 'Подивися на них поруч. Наставник класу може прийняти тебе в інший.', 'Look at them side by side. A class trainer can take you into another one.'),
  ('This is your class', 'Це твій клас', 'This is your class'),
  ('Your class', 'Твій клас', 'Your class'),
  ('Changing your class costs {0} gold, paid when you hand in the trial.', 'Зміна класу коштує {0} золота: платиш, коли здаєш випробування.', 'Changing your class costs {0} gold, paid when you hand in the trial.'),
  ('Changing your class costs a lot of gold.', 'Зміна класу коштує багато золота.', 'Changing your class costs a lot of gold.'),
  ('<strong>Your class multiplies it.</strong> Attack and spell attack are then multiplied by your class''s own factor, so a point of your main attribute adds more or less than 1.5 damage. The comparison in the Classes chapter shows how much.', '<strong>Твій клас це множить.</strong> Атаку й магічну атаку потім множить власний коефіцієнт класу, тож очко головного атрибута додає більше чи менше ніж 1,5 шкоди. Скільки саме, показує порівняння в розділі «Класи».', '<strong>Your class multiplies it.</strong> Attack and spell attack are then multiplied by your class''s own factor, so a point of your main attribute adds more or less than 1.5 damage. The comparison in the Classes chapter shows how much.'),
  ('Max HP is 40 + 8 per level + 10 per Vitality, plus a class bonus (see the comparison in the Classes chapter).', 'Найбільше ОЗ: 40 + 8 за рівень + 10 за кожне очко Живучості, плюс класовий бонус (дивись порівняння в розділі «Класи»).', 'Max HP is 40 + 8 per level + 10 per Vitality, plus a class bonus (see the comparison in the Classes chapter).'),
  ('<strong>Mana</strong> (the right half of your bar) pays for skills. Max mana is 30, plus 2 per level, plus 4 per Spirit, plus a class bonus (see the comparison in the Classes chapter). Mana is <strong>not</strong> refilled when a fight ends: you start the next fight with what you had left. In a fight it recovers 4% each turn (more with Spirit and gear), counted on your bar only up to 100 + 5 per level (150 at level 10, 450 at 70): a bigger bar is a reserve to spend, not a faster spring. A blow that lands on you gives 4% of the same. Between fights it refills slowly, from empty to full in 5 minutes (HP takes 2). Mana potions, Focus, Meditation and belt tonics restore mana, and leveling up refills it.', '<strong>Мана</strong> (права половина вашої смуги) оплачує вміння. Найбільше мани: 30, плюс 2 за рівень, плюс 4 за кожне очко Духу, плюс класовий бонус (дивись порівняння в розділі «Класи»). Мана <strong>не</strong> поповнюється після бою: наступний бій ви починаєте з тим, що лишилося. У бою вона відновлюється на 4% щоходу (більше з Духом і спорядженням), рахуючи смугу лише до 100 + 5 за рівень (150 на 10 рівні, 450 на 70): більша смуга це запас, який можна витратити, а не швидше джерело. Удар, що влучає у вас, дає 4% тієї самої смуги. Між боями мана повільно відновлюється, від нуля до повної за 5 хвилин (здоров''я за 2). Зілля мани, Зосередження, Медитація й тоніки з пояса відновлюють ману, а новий рівень заповнює її.', '<strong>Mana</strong> (the right half of your bar) pays for skills. Max mana is 30, plus 2 per level, plus 4 per Spirit, plus a class bonus (see the comparison in the Classes chapter). Mana is <strong>not</strong> refilled when a fight ends: you start the next fight with what you had left. In a fight it recovers 4% each turn (more with Spirit and gear), counted on your bar only up to 100 + 5 per level (150 at level 10, 450 at 70): a bigger bar is a reserve to spend, not a faster spring. A blow that lands on you gives 4% of the same. Between fights it refills slowly, from empty to full in 5 minutes (HP takes 2). Mana potions, Focus, Meditation and belt tonics restore mana, and leveling up refills it.'),
  ('Class by Class', 'Клас за класом', 'Class by Class'),
  ('The guide''s Classes page now begins with all the classes side by side: what 10 more points of the main stat add in damage, extra HP and mana, weapons and the starting weapon. It fits a phone without sliding sideways, and a tap on a column sorts it.', 'Сторінка «Класи» в посібнику тепер починається з усіх класів поруч: скільки шкоди додають ще 10 очок головної характеристики, додаткові ОЗ та мана, зброя й початкова зброя. На телефоні все вміщується без прокручування вбік, а дотик до заголовка стовпця сортує таблицю.', 'The guide''s Classes page now begins with all the classes side by side: what 10 more points of the main stat add in damage, extra HP and mana, weapons and the starting weapon. It fits a phone without sliding sideways, and a tap on a column sorts it.'),
  ('The story card''s Compare the classes window now opens from there too: press the button above the table, or tap a class to see that one.', 'Вікно порівняння класів із картки сюжету тепер відкривається й звідти: натисни кнопку над таблицею або торкнися класу, щоб побачити саме його.', 'The story card''s Compare the classes window now opens from there too: press the button above the table, or tap a class to see that one.'),
  ('That window now shows extra HP, extra mana and the starting weapon. If you already have a class, it marks yours, says what changing costs and leads you to the nearest trainer.', 'У цьому вікні тепер видно додаткові ОЗ, додаткову ману та початкову зброю. Якщо клас у тебе вже є, вікно позначає його, каже, скільки коштує зміна, і веде до найближчого наставника.', 'That window now shows extra HP, extra mana and the starting weapon. If you already have a class, it marks yours, says what changing costs and leads you to the nearest trainer.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0374 migration'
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
