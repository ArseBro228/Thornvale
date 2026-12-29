-- Ukrainian of the v0.43.1 patch notes.
--
-- Texts only. It may be run again.
-- ---- Ukrainian (written by npm run l10n -- 0366) ----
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

-- Interface, patch notes and journal lines (9)
with t(k, uk, src) as (values
  ('Nothing Lost', 'Нічого не пропадає', 'Nothing Lost'),
  ('What you craft, win at the Junk Dealer or earn from a Royal task is no longer lost when there is no room for it. It waits, and arrives by itself once you have room. Your bag shows what is waiting, and the workbench shows how many places are free.', 'Те, що ти майструєш, виграєш у Лахмітника чи заробляєш королівським завданням, більше не пропадає, коли для нього немає місця. Воно чекає й приходить саме, щойно місце з''явиться. Сумка показує, що чекає, а верстат показує, скільки місць вільно.', 'What you craft, win at the Junk Dealer or earn from a Royal task is no longer lost when there is no room for it. It waits, and arrives by itself once you have room. Your bag shows what is waiting, and the workbench shows how many places are free.'),
  ('Tools can be reforged at the General Workshop, by the same rules as other gear.', 'Інструменти можна перекувати в Загальній майстерні за тими самими правилами, що й інше спорядження.', 'Tools can be reforged at the General Workshop, by the same rules as other gear.'),
  ('The upgrade arrow of a tool now counts its tier and power, and a tool''s card compares it with the one in your tool slot.', 'Стрілка покращення в інструмента тепер зважає на його ранг і силу, а картка інструмента порівнює його з тим, що в тебе в комірці.', 'The upgrade arrow of a tool now counts its tier and power, and a tool''s card compares it with the one in your tool slot.'),
  ('On phones a conversation shows more of the talk, the top of the Hero screen tucks away as you scroll, and long item names no longer break in the middle of a word.', 'На телефоні в розмові видно більше реплік, верх екрана героя ховається, коли гортаєш, а довгі назви речей більше не розриваються посеред слова.', 'On phones a conversation shows more of the talk, the top of the Hero screen tucks away as you scroll, and long item names no longer break in the middle of a word.'),
  ('The workbench shows the experience a running job will give you when it ends.', 'Верстат показує, скільки досвіду дасть поточна робота, коли закінчиться.', 'The workbench shows the experience a running job will give you when it ends.'),
  ('Towns now order only what you can get in the lands you have reached. An order that could not be filled is swapped, at no cost to you.', 'Міста тепер замовляють лише те, що можна дістати в землях, до яких ти вже дійшов. Замовлення, яке неможливо виконати, замінюється без жодних втрат для тебе.', 'Towns now order only what you can get in the lands you have reached. An order that could not be filled is swapped, at no cost to you.'),
  ('An item''s card shows in numbers what its rarity changes.', 'Картка речі показує числами, що дає її рідкісність.', 'An item''s card shows in numbers what its rarity changes.'),
  ('In Ukrainian, a work line of tools no longer reads as giving up, and the line about what you are wearing under a comparison is worded correctly.', 'Рядок інструмента про вихід більше не читається як «Здатися», а напис про вдягнене під порівнянням тепер узгоджений.', 'In Ukrainian, a work line of tools no longer reads as giving up, and the line about what you are wearing under a comparison is worded correctly.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0366 migration'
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
