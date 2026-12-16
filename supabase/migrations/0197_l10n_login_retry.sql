-- v0.26.5: login retries when the server is busy (client only). This migration only adds Ukrainian texts. Re-runnable.

with t(k, uk) as (values
  ('Login no longer gets stuck', 'Вхід більше не зависає'),
  ('If the server is busy while you log in, the game now asks again a few times by itself instead of staying on the loading screen. If it still cannot load your hero, you get a Try again button (your progress is always safe).', 'Якщо під час входу сервер зайнятий, гра тепер сама пробує ще кілька разів, а не лишається на екрані завантаження. Якщо героя все одно не вдається завантажити, з''являється кнопка «Спробувати знову» (ваш поступ завжди в безпеці).'),
  ('The road is blocked', 'Дорогу перекрито'),
  ('The server is busy and could not load your hero. Your progress is safe.', 'Сервер зайнятий і не зміг завантажити вашого героя. Ваш поступ у безпеці.'),
  ('Try again', 'Спробувати знову')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.k, 'v0.26.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
