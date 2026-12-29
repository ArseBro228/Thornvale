-- Ukrainian texts, and nothing else. It may be run again.

-- ---- Ukrainian (written by npm run l10n -- 0370) ----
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

-- Interface, patch notes and journal lines (5)
with t(k, uk, src) as (values
  ('Tick it in the sale list, then press Sell.', 'Познач це в списку продажу й натисни «Продати».', 'Tick it in the sale list, then press Sell.'),
  ('Press Buy in the shop list.', 'Натисни «Купити» в списку крамниці.', 'Press Buy in the shop list.'),
  ('Out From Underfoot', 'Подалі від пальця', 'Out From Underfoot'),
  ('The card with the next step of the story now stands at the bottom of the screen, so you no longer press its button by accident right after walking somewhere. While you look at another place, Walk here is the gold button.', 'Картка з наступним кроком сюжету тепер стоїть унизу екрана, тож її кнопку вже не натиснеш випадково, щойно кудись дійшовши. Коли дивишся на інше місце, золотою стає кнопка «Іти сюди».', 'The card with the next step of the story now stands at the bottom of the screen, so you no longer press its button by accident right after walking somewhere. While you look at another place, Walk here is the gold button.'),
  ('On phones the card is a single line there. Tap ▾ to read the whole step.', 'На телефонах картка там займає один рядок. Торкнися ▾, щоб прочитати весь крок.', 'On phones the card is a single line there. Tap ▾ to read the whole step.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0370 migration'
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
