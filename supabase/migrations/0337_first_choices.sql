-- The first choices of a new hero.
--
--   1. sides_people(): how many heroes of each side were here in the last two weeks, how many guilds they keep going, and how many of
--      those take newcomers at once. Numbers only: it names no hero and no guild. The choice of a side asks for it once, when it opens.
--
-- It runs in one transaction and may be run again.

create or replace function public.sides_people() returns jsonb
 language plpgsql stable security definer set search_path to 'public'
as $function$
begin
  return (with seen as materialized (   -- heroes of players, not those of the Test lab
      select c.id, c.side from public.hero_visits v join public.characters c on c.id = v.character_id
       where v.last_at > now() - interval '14 days' and c.side is not null
         and not exists (select 1 from public.lab_bots b where b.character_id = c.id)),
    halls as (   -- guilds of a side with somebody of them in it; `takes` as guild_join_now() decides it
      select g.id, g.side, g.open and (select count(*) from public.guild_members a where a.guild_id = g.id) < public.guild_max_members() as takes
        from public.guilds g
       where g.side is not null and exists (select 1 from public.guild_members m join seen s on s.id = m.character_id where m.guild_id = g.id))
    select coalesce(jsonb_object_agg(side, jsonb_build_object('heroes', coalesce(x.heroes, 0), 'guilds', coalesce(y.guilds, 0), 'open', coalesce(y.open, 0)) order by side), '{}'::jsonb)
      from (select side, count(*) as heroes from seen group by side) x
      full join (select side, count(*) as guilds, count(*) filter (where takes) as open from halls group by side) y using (side));
end $function$;
revoke all on function public.sides_people() from public, anon, authenticated;
grant execute on function public.sides_people() to authenticated, service_role;

insert into public.play_rules (fn, kind) values ('sides_people', 'read') on conflict (fn) do nothing;
-- ---- Ukrainian (written by npm run l10n -- 0337) ----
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

-- Interface, patch notes and journal lines (53)
with t(k, uk, src) as (values
  ('Who are you? Any race can take any class.', 'Хто ти? Кожна раса може взяти будь-який клас.', 'Who are you? Any race can take any class.'),
  ('The world of Thornvale is growing: its peoples now differ. Choose the race of {0}.', 'Світ Торнвейлу росте: його народи тепер різняться. Обери расу героя: {0}.', 'The world of Thornvale is growing: its peoples now differ. Choose the race of {0}.'),
  ('Each race has a few strengths and a few weaknesses. Click one to see what it gives, what it costs and which classes it fits best.', 'Кожна раса має кілька переваг і кілька вад. Натисни на неї, щоб побачити, що вона дає, чого коштує і яким класам пасує найкраще.', 'Each race has a few strengths and a few weaknesses. Click one to see what it gives, what it costs and which classes it fits best.'),
  ('What do the stats mean?', 'Що означають характеристики?', 'What do the stats mean?'),
  ('Gives', 'Дає', 'Gives'),
  ('Costs', 'Забирає', 'Costs'),
  ('Fits every class, for example:', 'Пасує кожному класу, наприклад:', 'Fits every class, for example:'),
  ('Fits these classes best:', 'Найкраще пасує цим класам:', 'Fits these classes best:'),
  ('Any class. Levels up a little faster.', 'Будь-який клас. Рівні ростуть трохи швидше.', 'Any class. Levels up a little faster.'),
  ('Archers, monks and bards.', 'Лучники, монахи й барди.', 'Archers, monks and bards.'),
  ('Heavy fighters who take the blows.', 'Важкі бійці, що тримають удар.', 'Heavy fighters who take the blows.'),
  ('Heavy fighters who strike hard.', 'Важкі бійці, що б’ють сильно.', 'Heavy fighters who strike hard.'),
  ('Quick fighters who dodge the blows.', 'Швидкі бійці, що ухиляються від ударів.', 'Quick fighters who dodge the blows.'),
  ('Mages and necromancers.', 'Маги й некроманти.', 'Mages and necromancers.'),
  ('Choose a race', 'Обери расу', 'Choose a race'),
  ('You choose once: your race cannot be changed later.', 'Раса обирається один раз: згодом її не змінити.', 'You choose once: your race cannot be changed later.'),
  ('Six kingdoms fight over the ruins of the Empire of Vael, and the Free City of Ashcross stands between them, bound to no crown. Swear to a kingdom for its protection and its perks, or stay free in Ashcross.', 'Шість королівств б’ються за руїни Імперії Ваель, а між ними стоїть Вільне місто Попелохрестя, не підвладне жодній короні. Присягни королівству заради його захисту й переваг або лишися вільним у Попелохресті.', 'Six kingdoms fight over the ruins of the Empire of Vael, and the Free City of Ashcross stands between them, bound to no crown. Swear to a kingdom for its protection and its perks, or stay free in Ashcross.'),
  ('Your home, your guild and your enemies follow from this choice.', 'Від цього вибору залежать твій дім, твоя гільдія і твої вороги.', 'Your home, your guild and your enemies follow from this choice.'),
  ('You belong to {0}. A guild of another side is left behind.', 'Твоя сторона: {0}. З гільдії іншої сторони доведеться вийти.', 'You belong to {0}. A guild of another side is left behind.'),
  ('You can change sides later: at your level for {0} gold, once in 7 days.', 'Сторону можна змінити згодом: на твоєму рівні за {0} золота, раз на 7 днів.', 'You can change sides later: at your level for {0} gold, once in 7 days.'),
  ('Your kingdom has fallen, so this change is free. It works only in a city, and the next one waits 7 days.', 'Твоє королівство впало, тож ця зміна безкоштовна. Вона можлива лише в місті, а наступна буде через 7 днів.', 'Your kingdom has fallen, so this change is free. It works only in a city, and the next one waits 7 days.'),
  ('Changing sides costs {0} gold (500 per level). It works only in a city, and the next one waits 7 days.', 'Зміна сторони коштує {0} золота (500 за рівень). Вона можлива лише в місті, а наступна буде через 7 днів.', 'Changing sides costs {0} gold (500 per level). It works only in a city, and the next one waits 7 days.'),
  ('Choose a side', 'Обери сторону', 'Choose a side'),
  ('Sail to {0}', 'Плисти сюди: {0}', 'Sail to {0}'),
  ('Stay free in {0}', 'Лишитися вільним: {0}', 'Stay free in {0}'),
  ('Swear to {0}', 'Присягнути: {0}', 'Swear to {0}'),
  ('Swear to {0} and sail', 'Присягнути й відплисти: {0}', 'Swear to {0} and sail'),
  ('Full: it takes more heroes when it holds more lands.', 'Місць немає: більше героїв воно прийме, коли матиме більше земель.', 'Full: it takes more heroes when it holds more lands.'),
  ('A kingdom of players', 'Королівство гравців', 'A kingdom of players'),
  ('your side', 'твоя сторона', 'your side'),
  ('Ruled by', 'Правителі', 'Ruled by'),
  ('{0} [{1}] · heroes {2}/{3}', '{0} [{1}] · героїв {2}/{3}', '{0} [{1}] · heroes {2}/{3}'),
  ('Good for', 'Кому пасує', 'Good for'),
  ('The way of the story', 'Дорога сюжету', 'The way of the story'),
  ('About {0} of road for all of the steward''s tasks together. Up to level {1} the crown''s post carries you for free.', 'Близько {0} дороги на всі завдання управителя разом. До рівня {1} тебе безкоштовно возить коронна пошта.', 'About {0} of road for all of the steward''s tasks together. Up to level {1} the crown''s post carries you for free.'),
  ('Lands of other crowns', 'Землі інших корон', 'Lands of other crowns'),
  ('A border writ of {0} gold at your level opens them for 24 hours.', 'Їх на 24 години відчиняє прикордонна грамота: на твоєму рівні {0} золота.', 'A border writ of {0} gold at your level opens them for 24 hours.'),
  ('hero was here in the last two weeks|heroes were here in the last two weeks', 'герой був тут за останні два тижні|герої були тут за останні два тижні|героїв були тут за останні два тижні', 'hero was here in the last two weeks|heroes were here in the last two weeks'),
  ('Nobody was here in the last two weeks', 'За останні два тижні тут не було нікого', 'Nobody was here in the last two weeks'),
  ('guild takes newcomers|guilds take newcomers', 'гільдія приймає новачків|гільдії приймають новачків|гільдій приймають новачків', 'guild takes newcomers|guilds take newcomers'),
  ('guild you can ask to join|guilds you can ask to join', 'гільдія, куди можна попроситися|гільдії, куди можна попроситися|гільдій, куди можна попроситися', 'guild you can ask to join|guilds you can ask to join'),
  ('no guild yet', 'гільдій ще немає', 'no guild yet'),
  ('Choose your class', 'Обери свій клас', 'Choose your class'),
  ('How do you want to fight? Compare them here; the trainer in the town takes you in.', 'Як ти хочеш битися? Порівняй класи тут, а прийме тебе наставник у місті.', 'How do you want to fight? Compare them here; the trainer in the town takes you in.'),
  ('Choose a class', 'Обери клас', 'Choose a class'),
  ('Go to {0}', 'Іти сюди: {0}', 'Go to {0}'),
  ('First finish what you are doing.', 'Спершу заверши те, що робиш.', 'First finish what you are doing.'),
  ('You can change your class later, but that costs a lot of gold.', 'Клас можна змінити згодом, але це коштує багато золота.', 'You can change your class later, but that costs a lot of gold.'),
  ('First skill', 'Перше уміння', 'First skill'),
  ('At level 10', 'На 10 рівні', 'At level 10'),
  ('You choose a path: {0}.', 'Ти обереш шлях: {0}.', 'You choose a path: {0}.'),
  ('To join', 'Щоб вступити', 'To join'),
  ('{0}: {1} easy fights in Mossy Hollow.', '{0}: легких боїв у Моховій Улоговині {1}.', '{0}: {1} easy fights in Mossy Hollow.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0337 migration'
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
