-- Ukrainian texts, and nothing else. It may be run again.

-- ---- Ukrainian (written by npm run l10n -- 0375) ----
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
  ('No shop sells bolts: make them at the Ranged Workshop (Woodworking).', 'Болтів не продають у крамницях: зроби їх у Стрілецькій майстерні (Обробка деревини).', 'No shop sells bolts: make them at the Ranged Workshop (Woodworking).'),
  ('No shop sells shot: make it at the Ranged Workshop (Smithing).', 'Куль не продають у крамницях: зроби їх у Стрілецькій майстерні (Ковальство).', 'No shop sells shot: make it at the Ranged Workshop (Smithing).'),
  ('<strong>Ammunition</strong> has a slot of its own on the Hero tab, so it never takes bag space. Bows shoot <strong>arrows</strong>, crossbows <strong>bolts</strong>, pistols, muskets and blunderbusses <strong>shot</strong>. Arrows are sold at the Fletcher or made at the Ranged Workshop; bolts (Woodworking) and shot (Smithing) are only made there: each hero makes their own. Pick which to shoot, or let the game use your strongest. Each hit uses one; the fight screen shows how many are left. The attack of the ammunition adds to the weapon, and a better made weapon gets more out of it. With none left the weapon hits for 60%.', '<strong>Боєприпаси</strong> мають власну комірку на вкладці «Герой», тож ніколи не займають місця в сумці. Луки стріляють <strong>стрілами</strong>, арбалети <strong>болтами</strong>, пістолі, мушкети й мушкетони <strong>кулями</strong>. Стріли продає Стрілороб або їх роблять у Стрілецькій майстерні; болти (Обробка деревини) й кулі (Ковальство) роблять лише там: кожен герой виготовляє їх собі сам. Обери, чим стріляти, або хай гра бере найсильніші. Кожне влучання витрачає одну штуку; на екрані бою видно, скільки лишилося. Атака боєприпасів додається до зброї, і що краще зроблена зброя, то більше вона з них бере. Коли запас скінчився, зброя б’є на 60%.', '<strong>Ammunition</strong> has a slot of its own on the Hero tab, so it never takes bag space. Bows shoot <strong>arrows</strong>, crossbows <strong>bolts</strong>, pistols, muskets and blunderbusses <strong>shot</strong>. Arrows are sold at the Fletcher or made at the Ranged Workshop; bolts (Woodworking) and shot (Smithing) are only made there: each hero makes their own. Pick which to shoot, or let the game use your strongest. Each hit uses one; the fight screen shows how many are left. The attack of the ammunition adds to the weapon, and a better made weapon gets more out of it. With none left the weapon hits for 60%.'),
  ('Bolts and Shot on the Bench', 'Болти й кулі на верстаку', 'Bolts and Shot on the Bench'),
  ('The Ranged Workshop''s Ammunition tab showed an error, and bolts and shot were mixed in with the arrows. Arrows, bolts and shot now each have their own button there, and choosing the metal works again.', 'Вкладка боєприпасів у Стрілецькій майстерні показувала помилку, а болти й кулі були змішані зі стрілами. Тепер стріли, болти й кулі мають там окремі кнопки, і вибір металу знову працює.', 'The Ranged Workshop''s Ammunition tab showed an error, and bolts and shot were mixed in with the arrows. Arrows, bolts and shot now each have their own button there, and choosing the metal works again.'),
  ('A correction: the game said that other players could sell you bolts and shot. They can''t yet, so each hero makes their own.', 'Виправлення: гра казала, що болти й кулі тобі можуть продати інші гравці. Поки що це неможливо, тож кожен герой виготовляє їх собі сам.', 'A correction: the game said that other players could sell you bolts and shot. They can''t yet, so each hero makes their own.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0375 migration'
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
