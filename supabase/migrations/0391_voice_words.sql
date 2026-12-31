-- v0.45.5: Ukrainian texts of the storyteller (scripts/l10n0391/uk.mjs), and nothing else. It may be run again.
-- ---- Ukrainian (written by npm run l10n -- 0391) ----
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

-- Interface, patch notes and journal lines (8)
with t(k, uk, src) as (values
  ('Begin', 'Почати', 'Begin'),
  ('Begin without sound', 'Почати без звуку', 'Begin without sound'),
  ('Sound', 'Звук', 'Sound'),
  ('A Voice in the Dark', 'Голос у темряві', 'A Voice in the Dark'),
  ('The night the rivers came back has a storyteller now. A deep voice reads it aloud in English, and the pictures wait for it. In every other language you read along.', 'Ніч, коли повернулися річки, тепер має оповідача. Глибокий голос читає її вголос англійською, а картинки чекають на нього. Текст іде твоєю мовою.', 'The night the rivers came back has a storyteller now. A deep voice reads it aloud in English, and the pictures wait for it. In every other language you read along.'),
  ('It sounds, too: wind over the dry land, one beat of the Heartstone, thorns that let go, water, the sea, and hammers at dawn.', 'Вона ще й звучить: вітер над сухою землею, один удар Серцекаменя, терни, що розтискаються, вода, море і молотки на світанку.', 'It sounds, too: wind over the dry land, one beat of the Heartstone, thorns that let go, water, the sea, and hammers at dawn.'),
  ('The button in the upper corner turns voice and sounds off, and the game remembers it. Want to hear it again? Guide, Chronicle, “Watch that night again”.', 'Кнопка у верхньому кутку вимикає голос і звуки, і гра це пам’ятає. Хочеш послухати ще раз? Посібник, «Хроніка», «Подивитися на ту ніч ще раз».', 'The button in the upper corner turns voice and sounds off, and the game remembers it. Want to hear it again? Guide, Chronicle, “Watch that night again”.'),
  ('The Heartstone under Ashcross beat once, and the rivers came back. At your first login a moving map shows how the old world became the new one, in about a minute. You can skip it and watch it again in the guide, under Chronicle.', 'Серцекамінь під Попелохрестям ударив один раз, і річки повернулися. Коли ти вперше зайдеш у гру, рухома мапа десь за хвилину покаже, як старий світ став новим. Її можна пропустити й подивитися ще раз у посібнику, у вкладці «Хроніка».', 'The Heartstone under Ashcross beat once, and the rivers came back. At your first login a moving map shows how the old world became the new one, in about a minute. You can skip it and watch it again in the guide, under Chronicle.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0391 migration'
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
