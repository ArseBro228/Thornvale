-- v0.40.4: the windows that open by themselves wait until a fight is over. All of it lives in the client: this migration
-- only brings the Ukrainian texts. Safe to run again.
with t(k, uk, src) as (values
  ('Steady Watch', 'Надійна варта', 'Steady Watch'),
  ('"While you were away", the summary of an Auto-Battle run and the patch notes no longer open over a fight, a duel or a battle at sea. They wait until it is over and you have closed its result.', '«Поки вас не було», підсумок автобою і список змін більше не відкриваються поверх бою, дуелі чи морської битви. Вони чекають, доки все скінчиться і ви закриєте результат.', '"While you were away", the summary of an Auto-Battle run and the patch notes no longer open over a fight, a duel or a battle at sea. They wait until it is over and you have closed its result.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.40.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
