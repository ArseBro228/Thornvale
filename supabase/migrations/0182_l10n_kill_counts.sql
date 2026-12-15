-- v0.22.30 "Fifth test pass: honest kill counts": Ukrainian for the new texts only (no schema change).
-- Since v0.22.29 a monster record's kills include the packmates and helpers of its kind you kill, so the place
-- list says "Kills" instead of "Won", and the Auto-Battle setup says kills unlock auto-combat.
--
-- Re-runnable.

with t(k, uk) as (values
  ('Kills {0} · Lost {1}{2}',
   'Убито {0} · Програно {1}{2}'),
  ('Kill the {0} {1} times to unlock auto-combat for it ({2} so far; helpers and packmates of its kind count too). You can set up the style now.',
   'Убий {0} {1} разів, щоб відкрити для нього автобій (уже {2}; члени його зграї та помічники того ж виду теж рахуються). Стиль можна налаштувати вже зараз.'),
  ('Fifth test pass: honest kill counts',
   'П''ята перевірка: чесний лік убивств'),
  ('A monster''s line in a place now says "Kills" instead of "Won", because the packmates and helpers of its kind you kill count there too. A monster you have only killed as a helper shows its kills instead of "Never fought".',
   'Рядок монстра в місці тепер показує вбивства замість перемог, бо там рахуються й убиті тобою члени зграї та помічники того ж виду. Монстр, якого ти вбивав лише як помічника, показує свої вбивства, а не напис, що ти з ним ще не бився.'),
  ('The Auto-Battle setup says how many kills of a monster unlock auto-combat for it, and that its packmates and helpers count.',
   'Налаштування автобою кажуть, скільки вбивств монстра відкриває для нього автобій і що члени його зграї та помічники теж рахуються.'),
  ('The hero card you open by tapping your name now also covers the tab bar on phones, so the screen can''t change underneath it. Tap outside the card to close it.',
   'Картка героя, що відкривається дотиком до імені, тепер на телефонах накриває й нижню панель вкладок, тож екран під нею не зміниться. Торкнися поза карткою, щоб її закрити.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.k, 'v0.22.30 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
