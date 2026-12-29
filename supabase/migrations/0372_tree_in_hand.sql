-- Ukrainian texts, and nothing else. It may be run again.

-- ---- Ukrainian (written by npm run l10n -- 0372) ----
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

-- Interface, patch notes and journal lines (6)
with t(k, uk, src) as (values
  ('Show on the tree', 'Показати на дереві', 'Show on the tree'),
  ('The Tree in Your Hand', 'Дерево в долоні', 'The Tree in Your Hand'),
  ('On phones the skill tree now fills the whole screen. The arrow at the top takes you back to your skills.', 'На телефонах дерево умінь тепер займає весь екран. Стрілка вгорі повертає до твоїх умінь.', 'On phones the skill tree now fills the whole screen. The arrow at the top takes you back to your skills.'),
  ('A node you tap opens in a card at the bottom. Its button is always in sight and the tree stays visible above it. Tap an empty spot to close the card.', 'Вузол, якого ти торкаєшся, відкривається в картці внизу. Її кнопка завжди на виду, а дерево видно над нею. Торкнися порожнього місця, щоб закрити картку.', 'A node you tap opens in a card at the bottom. Its button is always in sight and the tree stays visible above it. Tap an empty spot to close the card.'),
  ('Search, filters and your effects open from the magnifier button.', 'Пошук, фільтри та твої ефекти відкриваються кнопкою з лупою.', 'Search, filters and your effects open from the magnifier button.'),
  ('The explanations behind the small i no longer run off the side of a phone screen.', 'Пояснення за маленькою літерою «i» більше не виходять за край екрана телефона.', 'The explanations behind the small i no longer run off the side of a phone screen.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0372 migration'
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
