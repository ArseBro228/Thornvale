-- Ukrainian texts, and nothing else. It may be run again.

-- ---- Ukrainian (written by npm run l10n -- 0368) ----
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
  ('Random bonuses: {0}.', 'Випадкових бонусів: {0}.', 'Random bonuses: {0}.'),
  ('Base stats +{0}%, random bonuses: {1}.', 'Основні показники +{0}%, випадкових бонусів: {1}.', 'Base stats +{0}%, random bonuses: {1}.'),
  ('Base stats +{0}%, random bonuses: {1}, each {2}% stronger.', 'Основні показники +{0}%, випадкових бонусів: {1}, кожен на {2}% сильніший.', 'Base stats +{0}%, random bonuses: {1}, each {2}% stronger.'),
  ('Aim and See', 'Видно, у що цілишся', 'Aim and See'),
  ('In a workshop, picking a rarity to aim for now changes the card of the piece: it shows that rarity, the numbers the piece gets at it and how many random bonuses come with it.', 'У майстерні вибір рідкості, в яку ти цілишся, тепер змінює картку речі: на ній видно цю рідкість, показники речі за неї та скільки випадкових бонусів вона дає.', 'In a workshop, picking a rarity to aim for now changes the card of the piece: it shows that rarity, the numbers the piece gets at it and how many random bonuses come with it.'),
  ('In All details, a tool aimed at a higher rarity now speaks of its work lines, not of stronger base stats.', 'У «Всіх подробицях» для інструмента з вищою рідкістю тепер ідеться про робочі рядки, а не про сильніші основні показники.', 'In All details, a tool aimed at a higher rarity now speaks of its work lines, not of stronger base stats.'),
  ('Camp gear no longer offers a rarity to aim for. It always comes out plain, so there was nothing to aim at.', 'Спорядження для табору більше не пропонує цілитися в рідкість. Воно завжди виходить звичайним, тож цілитися не було в що.', 'Camp gear no longer offers a rarity to aim for. It always comes out plain, so there was nothing to aim at.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0368 migration'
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
