-- v0.45.6: Ukrainian texts of the night the rivers came back as a text (scripts/l10n0392/uk.mjs), and nothing else. It may be run again.

-- ---- Ukrainian (written by npm run l10n -- 0392) ----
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

-- Interface, patch notes and journal lines (10)
with t(k, uk, src) as (values
  ('Forty years ago, in the Thornfall, the thorns drank the rivers of the empire dry. The lands behind them were lost, and one by one we crossed them out on our maps.', 'Сорок років тому, під час Тернопаду, терни випили річки імперії до дна. Краї за ними пропали, і один за одним ми викреслили їх зі своїх мап.', 'Forty years ago, in the Thornfall, the thorns drank the rivers of the empire dry. The lands behind them were lost, and one by one we crossed them out on our maps.'),
  ('This winter, at 3:00 at night, the dead Heartstone under Ashcross beat. Once, one single time. The night watch of every city wrote the same hour in its book.', 'Цієї зими, о 3:00 ночі, мертвий Серцекамінь під Попелохрестям ударив. Раз, один-єдиний раз. Нічна варта кожного міста записала у свою книгу ту саму годину.', 'This winter, at 3:00 at night, the dead Heartstone under Ashcross beat. Once, one single time. The night watch of every city wrote the same hour in its book.'),
  ('From the crater to the coast the thorns let go. The water ran back into its old beds along the borders and around the crater, and out of the dark beside it rose 150 lost lands, wet and silent, 18 of them close around each capital.', 'Від кратера до узбережжя терни розтиснулися. Вода повернулася у свої старі русла вздовж кордонів і довкола кратера, а поруч із нею з темряви піднялися 150 загублених країв, мокрі й тихі, по 18 біля кожної столиці.', 'From the crater to the coast the thorns let go. The water ran back into its old beds along the borders and around the crater, and out of the dark beside it rose 150 lost lands, wet and silent, 18 of them close around each capital.'),
  ('The sea drew back from every shore. Hearthmoor Isle slipped away from the coast, with four lands of its own that nobody had walked since the Thornfall, and the far continents are further now.', 'Море відступило від усіх берегів. Острів Гартмур відсунувся від узбережжя разом із чотирма власними краями, де ніхто не ходив від самого Тернопаду, і далекі континенти тепер ще далі.', 'The sea drew back from every shore. Hearthmoor Isle slipped away from the coast, with four lands of its own that nobody had walked since the Thornfall, and the far continents are further now.'),
  ('By morning the masons were out, and every border has one great bridge again. Nobody knows why the thorns let go. But since that night, many people wake at three and listen.', 'На ранок мулярі вже були при ділі, і кожен кордон знову має один великий міст. Ніхто не знає, чому терни розтиснулися. Але від тієї ночі багато хто прокидається о третій і прислухається.', 'By morning the masons were out, and every border has one great bridge again. Nobody knows why the thorns let go. But since that night, many people wake at three and listen.'),
  ('3:00 at night', '3:00 ночі', '3:00 at night'),
  ('Three at Night', 'Третя ночі', 'Three at Night'),
  ('The storyteller of the night the rivers came back speaks Ukrainian now, too, for everybody who plays in Ukrainian.', 'Оповідач ночі, коли повернулися річки, тепер говорить українською для всіх, хто грає українською.', 'The storyteller of the night the rivers came back speaks Ukrainian now, too, for everybody who plays in Ukrainian.'),
  ('After the moving map, the whole story stands in a window as a text, to read at your own pace. Whoever skips the pictures gets there at once, and it is in the guide under Chronicle as well.', 'Після рухомої мапи вся історія стоїть у вікні текстом, щоб прочитати її не поспішаючи. Хто пропустить картинки, одразу потрапить туди, а ще вона є в посібнику, у розділі «Хроніка».', 'After the moving map, the whole story stands in a window as a text, to read at your own pace. Whoever skips the pictures gets there at once, and it is in the guide under Chronicle as well.'),
  ('The night has its hour now: it happened at 3:00.', 'Тепер та ніч має свою годину: усе сталося о 3:00.', 'The night has its hour now: it happened at 3:00.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0392 migration'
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
