-- Ukrainian texts, and nothing else. It may be run again.

-- ---- Ukrainian (written by npm run l10n -- 0383) ----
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

-- Interface, patch notes and journal lines (7)
with t(k, uk, src) as (values
  ('Damage dealt', 'Завдана шкода', 'Damage dealt'),
  ('Health you lost', 'Втрачене здоров''я', 'Health you lost'),
  ('Health you got back', 'Відновлене здоров''я', 'Health you got back'),
  ('A Clearer Fight Log', 'Зрозуміліший журнал бою', 'A Clearer Fight Log'),
  ('The fight log is redrawn. Every turn is a card of its own, with what your side dealt and what you lost at the top, and each line stands beside a sign that says who it is about: you, your companions or the foe. The foe''s name heads its lines and is no longer repeated in each of them.', 'Журнал бою перемальовано. Кожен хід тепер окрема картка, угорі якої видно, скільки шкоди завдала твоя сторона і скільки здоров''я втрачено, а біля кожного рядка стоїть знак, про кого він: про тебе, твоїх супутників чи ворога. Ім''я ворога стоїть над його рядками й більше не повторюється в кожному з них.', 'The fight log is redrawn. Every turn is a card of its own, with what your side dealt and what you lost at the top, and each line stands beside a sign that says who it is about: you, your companions or the foe. The foe''s name heads its lines and is no longer repeated in each of them.'),
  ('The numbers that matter are set in colour: your damage in gold or in the colour of its element, damage you take in red, healing in green. Critical hits are larger, and warnings of a special move and combos stand out.', 'Важливі числа виділено кольором: твоя шкода золотим або кольором її стихії, шкода по тобі червоним, лікування зеленим. Критичні удари більші, а попередження про особливий прийом і комбо помітні одразу.', 'The numbers that matter are set in colour: your damage in gold or in the colour of its element, damage you take in red, healing in green. Critical hits are larger, and warnings of a special move and combos stand out.'),
  ('Battle history in the Journal is easier to read: one row for each fight, marked with how it ended, and its report opens under it.', 'Історію боїв у Журналі легше читати: по рядку на кожен бій із позначкою, чим він закінчився, а звіт відкривається під ним.', 'Battle history in the Journal is easier to read: one row for each fight, marked with how it ended, and its report opens under it.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0383 migration'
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
