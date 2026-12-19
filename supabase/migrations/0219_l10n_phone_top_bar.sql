-- v0.30.6: Ukrainian for the patch note of the tidier phone top bar. Texts only; re-runnable.
with t(k, uk, src) as (values
  ('Tidier top bar on phones', 'Охайніша верхня панель на телефонах', 'Tidier top bar on phones'),
  ('Phones: the top bar is tidier. Gold sits above your Royal Reputation, and the warnings, the sky and the Consumables button sit together in one small group, so your hero''s name has room again.', 'Телефони: верхня панель стала охайнішою. Золото тепер над Королівською репутацією, а попередження, небо й кнопка витратних матеріалів зібрані в одну невелику групу, тож ім''я героя знову має місце.', 'Phones: the top bar is tidier. Gold sits above your Royal Reputation, and the warnings, the sky and the Consumables button sit together in one small group, so your hero''s name has room again.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.30.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
