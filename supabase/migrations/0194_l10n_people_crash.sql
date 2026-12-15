-- v0.26.2: the People tab crash in Ukrainian (client fix). This migration only adds Ukrainian texts. Re-runnable.

with t(k, uk) as (values
  ('The People tab shows its people', 'Вкладка «Люди» показує людей'),
  ('In Ukrainian the People tab of Central Square stayed empty, and the town panel could go blank: a word used inside the game to link one conversation topic to the next was translated by mistake, the topic could not be found and the panel stopped drawing. Links like that are never translated now.', 'Українською вкладка «Люди» на Центральній площі лишалася порожньою, а панель міста могла зникнути: слово, яким гра пов''язує одну тему розмови з наступною, помилково перекладалося, тему не вдавалося знайти, і панель переставала малюватися. Такі зв''язки більше ніколи не перекладаються.'),
  ('If one part of a screen ever fails to draw, only that part shows a short notice with Try again; the rest of the game keeps working.', 'Якщо якась частина екрана не зможе намалюватися, лише вона покаже коротке повідомлення з кнопкою «Спробувати ще», а решта гри працюватиме далі.'),
  ('This part of the screen could not be shown.', 'Цю частину екрана не вдалося показати.'),
  ('Try again', 'Спробувати ще')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.k, 'v0.26.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
