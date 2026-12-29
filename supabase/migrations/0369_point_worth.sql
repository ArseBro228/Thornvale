-- Ukrainian texts, and nothing else. It may be run again.

-- ---- Ukrainian (written by npm run l10n -- 0369) ----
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

-- Interface, patch notes and journal lines (11)
with t(k, uk, src) as (values
  ('Each point of {0} adds <strong>{1}</strong> damage to a hit ({2} for 10 points).', 'Кожне очко характеристики «{0}» додає <strong>{1}</strong> шкоди до удару (за 10 очок: {2}).', 'Each point of {0} adds <strong>{1}</strong> damage to a hit ({2} for 10 points).'),
  ('Each point of {0} adds <strong>{1}</strong> damage to a spell ({2} for 10 points).', 'Кожне очко характеристики «{0}» додає <strong>{1}</strong> шкоди до закляття (за 10 очок: {2}).', 'Each point of {0} adds <strong>{1}</strong> damage to a spell ({2} for 10 points).'),
  ('The mace you start with strikes with {0} instead.', 'Булава, з якою ти починаєш, б''є натомість від характеристики «{0}».', 'The mace you start with strikes with {0} instead.'),
  ('A point of {0} adds half as much.', 'Очко характеристики «{0}» додає вдвічі менше.', 'A point of {0} adds half as much.'),
  ('Before the monster''s armor and your bonuses. Above 20 + 4 per level a point counts half. Classes also differ in skills and speed.', 'Без урахування броні монстра та твоїх бонусів. Понад 20 + 4 за рівень очко рахується наполовину. Класи відрізняються ще й уміннями та швидкістю.', 'Before the monster''s armor and your bonuses. Above 20 + 4 per level a point counts half. Classes also differ in skills and speed.'),
  ('The number under the attribute is the damage that one point of it adds to a hit on a monster with no armor, before bonuses. A Priest''s point of Intellect adds it to spells.', 'Число під атрибутом: скільки шкоди одне очко додає до удару по монстру без броні, без урахування бонусів. У Жерця очко Інтелекту додає це до заклять.', 'The number under the attribute is the damage that one point of it adds to a hit on a monster with no armor, before bonuses. A Priest''s point of Intellect adds it to spells.'),
  ('<strong>Your class multiplies it.</strong> Attack and spell attack are then multiplied by your class''s own factor, so a point of your main attribute adds more or less than 1.5 damage. The table under Classes, Joining a class, shows how much.', '<strong>Твій клас це множить.</strong> Атаку й магічну атаку потім множить власний коефіцієнт класу, тож очко головного атрибута додає більше чи менше ніж 1,5 шкоди. Скільки саме, показує таблиця в розділі «Класи», де йдеться про здобуття класу.', '<strong>Your class multiplies it.</strong> Attack and spell attack are then multiplied by your class''s own factor, so a point of your main attribute adds more or less than 1.5 damage. The table under Classes, Joining a class, shows how much.'),
  ('The attack numbers below are before your class. Yours multiplies them by {0}, so a point of {1} adds {2} damage.', 'Числа атаки нижче ще без урахування класу. Твій клас множить їх на {0}, тож очко характеристики «{1}» додає {2} шкоди.', 'The attack numbers below are before your class. Yours multiplies them by {0}, so a point of {1} adds {2} damage.'),
  ('What a Point Is Worth', 'Скільки дає одне очко', 'What a Point Is Worth'),
  ('When you compare classes, and at a class trainer, you now see how much damage one point of the class''s main attribute adds.', 'Коли порівнюєш класи, а також у наставника класу тепер видно, скільки шкоди додає одне очко головного атрибута класу.', 'When you compare classes, and at a class trainer, you now see how much damage one point of the class''s main attribute adds.'),
  ('The guide shows the same number for every class, and the Hero screen says by how much your class multiplies attack.', 'Посібник показує це число для кожного класу, а на екрані «Герой» написано, у скільки разів твій клас множить атаку.', 'The guide shows the same number for every class, and the Hero screen says by how much your class multiplies attack.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0369 migration'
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
