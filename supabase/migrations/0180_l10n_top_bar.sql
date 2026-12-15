-- v0.22.28: Ukrainian for the patch notes of the phone top bar redesign (every label it shows already had one).
-- Texts only: no tables, functions or game data change. Re-runnable.
-- Goes to any language that looks Ukrainian (code uk/ua or the name). Rows an admin already wrote are kept.
with t(k, uk) as (values
  ('A cleaner top bar on phones', 'Охайніша верхня панель на телефонах'),
  ('Tap your name (on PC too) to open your hero card: level, race and class, XP, gold and anything that blocks you, with buttons to the Hero screen, Skills and Settings.', 'Торкнись свого імені (і на ПК теж), щоб відкрити картку героя: рівень, раса й клас, досвід, золото та все, що тобі заважає, з кнопками до екрана «Герой», «Уміння» та «Налаштування».'),
  ('The new texts are in Ukrainian too.', 'Нові тексти є й українською.'),
  ('The status line on phones is quieter: its progress is a thin line along the bottom instead of a block behind the words.', 'Рядок стану на телефонах став спокійнішим: його поступ — тонка лінія внизу, а не блок за словами.'),
  ('The top bar on phones is redesigned. Your level sits in a round badge whose ring fills with XP, your name and class are under each other so neither gets cut off, gold is a coin and a number, and a full bag shows as a red bag icon instead of a squeezed label.', 'Верхню панель на телефонах перероблено. Твій рівень тепер у круглому значку, кільце якого заповнюється досвідом, ім’я та клас стоять одне під одним, тож нічого не обрізається, золото — це монета й число, а повна сумка показується червоним значком сумки замість стиснутого напису.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.k, 'v0.22.28 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
