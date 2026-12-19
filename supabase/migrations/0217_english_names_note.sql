-- v0.30.4: Ukrainian for the "names must be in English" note (hero creation, guild founding,
-- guild buildings, works on cleared resource sites) and its patch note. Texts only; re-runnable.
with t(k, uk, src) as (values
  ('Names must be written in English (Latin letters A-Z).', 'Назви треба писати англійською (латинськими літерами A-Z).', 'Names must be written in English (Latin letters A-Z).'),
  ('English names', 'Англійські назви', 'English names'),
  ('When you name a new hero, found a guild, raise a guild building or found works on a cleared resource site, a note now says that names must be written in English (Latin letters A-Z).', 'Коли ви називаєте нового героя, засновуєте гільдію, зводите будівлю гільдії чи засновуєте промисел на очищеному ресурсному місці, примітка тепер нагадує, що назви треба писати англійською (латинськими літерами A-Z).', 'When you name a new hero, found a guild, raise a guild building or found works on a cleared resource site, a note now says that names must be written in English (Latin letters A-Z).')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.30.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
