-- v0.22.17: Ukrainian for the labels of the new phone interface, the Text size setting and the patch notes.
-- Texts only: no tables, functions or game data change. Re-runnable.
-- Goes to any language that looks Ukrainian (code uk/ua or the name). Rows an admin already wrote are kept.
with t(k, uk) as (values
  ('A fight fills the whole phone screen, and the action buttons stay at the bottom where your thumb is.', 'Бій займає весь екран телефона, а кнопки дій лишаються внизу, під великим пальцем.'),
  ('A phone screen you can read', 'Екран телефона, який можна читати'),
  ('Bigger', 'Більший'),
  ('Biggest', 'Найбільший'),
  ('First steps {0}/{1}', 'Перші кроки {0}/{1}'),
  ('Hide the list ▴', 'Сховати список ▴'),
  ('Long explanations show only their first lines on phones. Tap one to read all of it.', 'Довгі пояснення на телефонах показують лише перші рядки. Торкнись пояснення, щоб прочитати його повністю.'),
  ('More', 'Ще'),
  ('On phones the game has a new look. Text is bigger and clearer everywhere, and the smallest labels are no longer tiny. The PC layout has not changed.', 'На телефонах гра має новий вигляд. Текст усюди більший і чіткіший, а найдрібніші підписи більше не крихітні. Вигляд на ПК не змінився.'),
  ('Other buildings ▾', 'Інші будівлі ▾'),
  ('Settings has a Text size choice (Standard, Bigger, Biggest). It works on phones and on PC.', 'У Налаштуваннях з''явився вибір розміру тексту (Звичайний, Більший, Найбільший). Він працює і на телефонах, і на ПК.'),
  ('Standard', 'Звичайний'),
  ('Text size', 'Розмір тексту'),
  ('The map has more room on phones. The floating Auto-Battle and travel strips are gone (tap the status line in the top bar instead), monsters are cards with big buttons, the list of first steps folds into one line, and in town the building you stand in opens first, with the other buildings one tap away.', 'На телефонах мапа має більше місця. Плавучі смужки автобою та подорожі зникли (натомість торкнись рядка стану у верхній панелі), монстри стали картками з великими кнопками, список перших кроків згортається в один рядок, а в місті першою відкривається будівля, в якій ти стоїш; інші будівлі — за один дотик.'),
  ('The new labels are in Ukrainian too.', 'Нові підписи є й українською.'),
  ('The top bar is shorter on phones: name, level, gold and pouch on one line, thicker health and mana bars with a thin XP line under them, and one line for what your hero is doing. Tap your name to open the Hero tab.', 'Верхня панель на телефонах стала нижчою: ім''я, рівень, золото й торбинка в одному рядку, товщі смуги здоров''я та мани з тонкою лінією досвіду під ними і один рядок про те, що робить твій герой. Торкнись імені, щоб відкрити вкладку «Герой».'),
  ('The two rows of text tabs at the bottom of a phone screen are now one row of icons: Adventure, Quests, Hero, Skills and More. More opens Guild, Social, Boss, Chat, Pouch, Guide, Settings and What''s new.', 'Два ряди текстових вкладок унизу екрана телефона стали одним рядом значків: Пригода, Завдання, Герой, Уміння та Ще. «Ще» відкриває Гільдію, Спілкування, Боса, Чат, Торбинку, Посібник, Налаштування та «Що нового».'),
  ('XP {0} / {1}', 'Досвід {0} / {1}')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.k, 'v0.22.17 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
