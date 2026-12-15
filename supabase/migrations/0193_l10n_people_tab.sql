-- v0.26.1: the People tab stays open (client fix). This migration only adds the Ukrainian patch notes. Re-runnable.

with t(k, uk, src) as (values
  ('The People tab stays open', 'Вкладка «Люди» не закривається', 'The People tab stays open'),
  ('Opening the People tab of a place (or Here now, Ground or Journal) could throw you back to the first tab a moment later, so the People button seemed to do nothing. The map rebuilt its places whenever any guild building changed anywhere, and the open panel took that as a new place. Tabs now stay where you put them until you open another place, and dungeon floors you picked stay picked too.',
   'Вкладка «Люди» місця (а також «Зараз тут», «Земля» чи «Журнал») могла за мить перекинути вас назад на першу вкладку, тож здавалося, що кнопка «Люди» не працює. Мапа перебудовувала свої місця щоразу, коли будь-де змінювалася гільдійна будівля, і відкрита панель сприймала це як нове місце. Тепер вкладки лишаються там, де ви їх відкрили, доки ви не відкриєте інше місце, а вибраний поверх підземелля теж не скидається.',
   'Opening the People tab of a place (or Here now, Ground or Journal) could throw you back to the first tab a moment later, so the People button seemed to do nothing. The map rebuilt its places whenever any guild building changed anywhere, and the open panel took that as a new place. Tabs now stay where you put them until you open another place, and dungeon floors you picked stay picked too.'),
  ('The game no longer downloads every place and road of the world again each time a guild building changes.',
   'Гра більше не завантажує заново всі місця й дороги світу щоразу, коли змінюється гільдійна будівля.',
   'The game no longer downloads every place and road of the world again each time a guild building changes.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.26.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
